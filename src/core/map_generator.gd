class_name MapGenerator
extends RefCounted
## 100% data-driven deterministic procedural hex map generator.
## Reads biome bands, adjacency replacements, procedural hex-edge rivers, ancient ruins,
## feature weights, resource density, and species-compatible starts from ruleset.map_gen.


static func generate(
	ruleset: Ruleset,
	width: int,
	height: int,
	seed_value: int,
	nation_ids: Array[String],
	human_nation_id: String,
	wrap_x: bool = true,
	match_config: Dictionary = {}
) -> GameState:
	var wrap_y: bool = bool(match_config.get("wrap_y", wrap_x))
	if wrap_y and (height & 1) == 1:
		height += 1
	var state: GameState = GameState.new()
	state.map_width = width
	state.map_height = height
	state.wrap_x = wrap_x
	state.wrap_y = wrap_y
	state.rng_seed = seed_value
	state.turn = 1
	state.active_nation_index = 0
	state.nation_order = nation_ids.duplicate()
	state.speed_multiplier = clampf(float(match_config.get("speed_multiplier", 1.0)), 0.35, 3.0)
	state.turn_limit = maxi(0, int(match_config.get("turn_limit", 0)))
	state.ai_skill = str(match_config.get("ai_skill", "standard"))
	state.ai_handicap_pct = clampi(int(match_config.get("ai_handicap_pct", 0)), 0, 100)
	state.difficulty_preset = str(match_config.get("difficulty_preset", "strategist"))
	state.adaptive_difficulty = bool(match_config.get("adaptive_difficulty", state.difficulty_preset == "adaptive"))
	state.adaptive_ai_bonus_pct = 0
	var raw_twists: Variant = match_config.get("campaign_twists", {})
	state.campaign_twists = (raw_twists as Dictionary).duplicate(true) if raw_twists is Dictionary else {}
	state.map_type = str(match_config.get("map_type", "continents"))
	var raider_cfg_d: Dictionary = ruleset.config.get("raiders", {}) as Dictionary
	var raiders_default: bool = bool(raider_cfg_d.get("enabled", true))
	state.enable_raiders = bool(match_config.get("enable_raiders", raiders_default)) or state.is_twist_enabled("raider_surge")
	state.disabled_victory_ids = []
	for dvid_v: Variant in match_config.get("disabled_victory_ids", []):
		state.disabled_victory_ids.append(str(dvid_v))
	var rs_mech: Dictionary = ruleset.config.get("enabled_mechanics", {}) as Dictionary
	var cfg_mech: Dictionary = match_config.get("enabled_mechanics", {}) as Dictionary
	state.enabled_mechanics = rs_mech.duplicate(true)
	for mk: Variant in cfg_mech.keys():
		state.enabled_mechanics[str(mk)] = cfg_mech[mk]
	state.closed_borders_enabled = bool(state.enabled_mechanics.get("closed_borders", match_config.get("closed_borders", true)))
	for m: Dictionary in ruleset.loaded_mods:
		state.active_mod_ids.append(str(m.get("id", "")))

	var mg: Dictionary = _resolve_map_gen(ruleset)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value

	var freq_mult: float = 1.0
	var bias_delta: float = 0.0
	if state.map_type == "pangaea":
		freq_mult = 0.80
		bias_delta = 0.14
	elif state.map_type == "archipelago":
		freq_mult = 1.48
		bias_delta = -0.18
	elif state.map_type == "highlands":
		freq_mult = 1.24
		bias_delta = 0.28

	var elev_noise: FastNoiseLite = FastNoiseLite.new()
	elev_noise.seed = seed_value
	elev_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	elev_noise.frequency = float(mg.get("elevation_frequency", 0.085)) * freq_mult
	elev_noise.fractal_octaves = int(mg.get("elevation_octaves", 3))

	var moist_noise: FastNoiseLite = FastNoiseLite.new()
	moist_noise.seed = seed_value + 7919
	moist_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	moist_noise.frequency = float(mg.get("moisture_frequency", 0.11))
	moist_noise.fractal_octaves = int(mg.get("moisture_octaves", 2))

	var elev_bias: float = float(mg.get("elevation_bias", 0.14)) + bias_delta
	var polar_bias_val: float = float(mg.get("polar_bias", -0.22))
	var terrain_rules: Array = mg.get("terrain_rules", []) as Array
	var default_terrain: String = str(mg.get("default_terrain", ""))
	if default_terrain.is_empty() or not ruleset.terrains.has(default_terrain):
		default_terrain = _fallback_terrain_id(ruleset, true)

	# 1. Generate base terrain tiles purely from map_gen terrain_rules (+ map_type shaping)
	state.tiles.resize(width * height)
	var elev_grid: PackedFloat32Array = PackedFloat32Array()
	elev_grid.resize(width * height)

	for y: int in range(height):
		var ty: float = (float(y) / maxf(1.0, float(height))) * TAU
		var lat: float = absf(cos(ty)) if wrap_y else absf((float(y) / maxf(1.0, float(height - 1))) * 2.0 - 1.0)
		for x: int in range(width):
			var elev: float = 0.0
			var moist: float = 0.0
			if wrap_x and wrap_y:
				# Seamless 3D torus sampling: zero discontinuity across Left<->Right AND Top<->Bottom!
				var tx: float = (float(x) / maxf(1.0, float(width))) * TAU
				var r_minor: float = float(height) / TAU
				var r_major: float = maxf(float(width) / TAU, r_minor * 1.45)
				var ring_r: float = r_major + r_minor * cos(ty)
				var nx: float = ring_r * cos(tx)
				var ny: float = ring_r * sin(tx)
				var nz: float = r_minor * sin(ty)
				elev = elev_noise.get_noise_3d(nx, ny, nz)
				moist = moist_noise.get_noise_3d(nx, ny, nz)
			elif wrap_x:
				var angle: float = (float(x) / float(width)) * TAU
				var radius: float = float(width) / TAU
				var nx: float = cos(angle) * radius
				var nz: float = sin(angle) * radius
				elev = elev_noise.get_noise_3d(nx, float(y), nz)
				moist = moist_noise.get_noise_3d(nx, float(y), nz)
			else:
				elev = elev_noise.get_noise_2d(float(x), float(y))
				moist = moist_noise.get_noise_2d(float(x), float(y))

			var polar: float = 0.0 if wrap_y else (polar_bias_val if (y == 0 or y == height - 1) else 0.0)
			var shape_mod: float = 0.0
			if state.map_type == "pangaea":
				var dx_n: float = (float(x) / maxf(1.0, float(width - 1))) * 2.0 - 1.0
				var dy_n: float = (float(y) / maxf(1.0, float(height - 1))) * 2.0 - 1.0
				var dist_center: float = sqrt(dx_n * dx_n * 0.65 + dy_n * dy_n)
				shape_mod = 0.24 - dist_center * 0.42
			var e: float = elev + polar + elev_bias + shape_mod
			elev_grid[y * width + x] = e
			var terrain_id: String = _evaluate_terrain_rules(ruleset, terrain_rules, e, moist, lat, default_terrain)

			state.tiles[y * width + x] = {
				"x": x,
				"y": y,
				"terrain": terrain_id,
				"feature": "",
				"resource": "",
				"improvement": "",
				"natural_wonder": "",
				"river_edges": 0,
				"has_road": false,
				"ruin": "",
				"raider_camp": false,
				"owner_nation_id": "",
				"owner_city_id": "",
				"city_id": "",
				"explored_by": [],
				"visible_by": [],
			}

	# 2. Apply data-driven adjacency replacements (e.g. ocean -> coast, deep_void -> star_lane)
	var adj_rules: Array = mg.get("adjacency_replacements", []) as Array
	for rule_var: Variant in adj_rules:
		if not (rule_var is Dictionary):
			continue
		var rule: Dictionary = rule_var as Dictionary
		var from_t: String = str(rule.get("from_terrain", ""))
		var to_t: String = str(rule.get("to_terrain", ""))
		var adj_domain: String = str(rule.get("adjacent_domain", ""))
		var adj_terrain: String = str(rule.get("adjacent_terrain", ""))
		if from_t.is_empty() or to_t.is_empty() or not ruleset.terrains.has(to_t):
			continue

		var to_convert: Array[int] = []
		for y: int in range(height):
			for x: int in range(width):
				var idx: int = y * width + x
				if str(state.tiles[idx]["terrain"]) != from_t:
					continue
				for n: Vector2i in HexMath.get_neighbors(Vector2i(x, y), width, height, wrap_x, wrap_y):
					var nt_id: String = str(state.get_tile(n)["terrain"])
					var nt_def: Dictionary = ruleset.get_terrain(nt_id)
					var match_dom: bool = not adj_domain.is_empty() and str(nt_def.get("domain", "")) == adj_domain
					var match_ter: bool = not adj_terrain.is_empty() and nt_id == adj_terrain
					if match_dom or match_ter:
						to_convert.append(idx)
						break
		for idx: int in to_convert:
			state.tiles[idx]["terrain"] = to_t

	# 2b. Generate procedural hex-edge Rivers (if enabled in map_gen/config)
	var rivers_enabled: bool = bool(mg.get("enable_rivers", ruleset.config.get("enable_rivers", true)))
	if rivers_enabled:
		_generate_rivers(state, ruleset, elev_grid, mg, rng)

	# 3. Scatter features & resources purely from map_gen & ruleset definitions
	var feat_chance: float = float(mg.get("feature_chance", 0.26))
	var feat_rules: Array = mg.get("feature_rules", []) as Array
	var res_chance: float = float(mg.get("resource_chance", 0.14))
	var res_density: String = str(match_config.get("resource_density", "standard"))
	if res_density == "scarce":
		res_chance *= 0.60
	elif res_density == "abundant":
		res_chance = minf(0.45, res_chance * 1.70)
	var resource_ids: Array = ruleset.resources.keys()

	for y: int in range(height):
		var lat: float = absf((float(y) / maxf(1.0, float(height - 1))) * 2.0 - 1.0)
		for x: int in range(width):
			var tile: Dictionary = state.tiles[y * width + x]
			var tid: String = str(tile["terrain"])
			var tdef: Dictionary = ruleset.get_terrain(tid)
			if not bool(tdef.get("passable", true)):
				continue

			if rng.randf() < feat_chance:
				var picked_feat: String = _pick_feature_for_tile(ruleset, feat_rules, tid, lat, rng)
				if not picked_feat.is_empty():
					tile["feature"] = picked_feat

			if rng.randf() < res_chance and not resource_ids.is_empty():
				var valid_res: Array[String] = []
				for rid_var: Variant in resource_ids:
					var rid: String = str(rid_var)
					var rdef: Dictionary = ruleset.get_resource(rid)
					var v_terrains: Array = rdef.get("valid_terrains", [])
					var v_features: Array = rdef.get("valid_features", [])
					var terrain_ok: bool = v_terrains.is_empty() or v_terrains.has(tid)
					var feature_ok: bool = v_features.is_empty() or v_features.has(str(tile["feature"]))
					if terrain_ok and feature_ok:
						valid_res.append(rid)
				if not valid_res.is_empty():
					tile["resource"] = valid_res[rng.randi_range(0, valid_res.size() - 1)]

	# 4. Pick well-spaced settleable starting spots (respecting map_gen start domains & species!)
	var start_domains: Array = mg.get("start_preferred_domains", ["land"]) as Array
	var candidates: Array[Vector2i] = _collect_start_candidates(state, ruleset, start_domains)
	if candidates.size() < nation_ids.size():
		_ensure_habitable_patches(state, ruleset, nation_ids.size(), default_terrain)
		candidates = _collect_start_candidates(state, ruleset, start_domains)

	var chosen_starts: Array[Vector2i] = []
	for i: int in range(nation_ids.size()):
		var nid: String = nation_ids[i]
		var sp_def: Dictionary = ruleset.get_nation_species(nid)
		var sp_candidates: Array[Vector2i] = _filter_candidates_for_species(state, ruleset, candidates, sp_def)
		var pool: Array[Vector2i] = sp_candidates if not sp_candidates.is_empty() else candidates
		var pick: Vector2i = _pick_furthest_candidate(pool, chosen_starts, width, height, wrap_x, wrap_y, rng)
		chosen_starts.append(pick)
		var start_tile: Dictionary = state.get_tile(pick)
		if not bool(ruleset.get_terrain(str(start_tile["terrain"])).get("settleable", true)):
			start_tile["terrain"] = default_terrain
		start_tile["feature"] = ""

	# 4b. Scatter Ancient Ruins / Anomalies away from starting spots
	var ruins_default: bool = bool(mg.get("enable_ruins", ruleset.config.get("enable_ruins", true)))
	var ruins_enabled: bool = bool(match_config.get("enable_ruins", ruins_default))
	if ruins_enabled:
		_scatter_ruins(state, ruleset, chosen_starts, mg, rng)

	# 5. Initialize diplomacy matrix (all pairs start at peace)
	for i: int in range(nation_ids.size()):
		for j: int in range(i + 1, nation_ids.size()):
			state.set_relation(nation_ids[i], nation_ids[j], "peace")

	# 6. Initialize Nations, Species, Stockpiles & Starting Units
	var starting_treasury: int = int(ruleset.config.get("starting_treasury", 50))
	for i: int in range(nation_ids.size()):
		var nid: String = nation_ids[i]
		var ndef: Dictionary = ruleset.get_nation(nid)
		var sp_id: String = str(ndef.get("species_id", ""))
		var start_techs: Array[String] = []
		for t_var: Variant in ndef.get("starting_techs", []):
			if ruleset.technologies.has(str(t_var)):
				start_techs.append(str(t_var))

		var stockpiles: Dictionary = ruleset.make_zero_yields()
		var currency_id: String = ruleset.get_yield_id_for_role("currency", "gold")
		stockpiles[currency_id] = starting_treasury

		state.nations[nid] = {
			"id": nid,
			"name": str(ndef.get("name", nid.capitalize())),
			"leader": str(ndef.get("leader", "Leader")),
			"species_id": sp_id,
			"color": str(ndef.get("color", "#eab308")),
			"accent_color": str(ndef.get("accent_color", "#1e293b")),
			"emblem": str(ndef.get("emblem", str(ndef.get("name", nid)).substr(0, 2).to_upper())),
			"is_ai": nid != human_nation_id,
			"eliminated": false,
			"vassal_of": "",
			"trust": 75,
			"deficit_turns": 0,
			"treasury": starting_treasury,
			"science_progress": 0,
			"policy_points": 0,
			"current_tech_id": "",
			"research_queue": [],
			"unlocked_techs": start_techs,
			"active_policies": [],
			"era_id": _determine_initial_era(ruleset),
			"next_city_name_index": 0,
			"goods": {},
			"yield_stockpiles": stockpiles,
			"hero_momentum": 0,
			"worker_auto_priorities": ["farm", "mine", "lumber_mill"],
		}

		var is_ai_nation: bool = (nid != human_nation_id)
		var origin: Vector2i = chosen_starts[i]
		var start_units: Array = ndef.get("starting_units", []) as Array
		if start_units.is_empty() and not ruleset.units.is_empty():
			for uid_fb_v: Variant in ruleset.units.keys():
				var uid_fb: String = str(uid_fb_v)
				if is_ai_nation and ruleset.is_unit_player_only(uid_fb):
					continue
				start_units = [uid_fb]
				break
		var spawn_ring: Array[Vector2i] = HexMath.get_spiral(origin, 1, width, height, wrap_x, wrap_y)
		var spawned_combat: bool = false
		var spawned_civ: bool = false

		for u_type_var: Variant in start_units:
			var u_type: String = str(u_type_var)
			if is_ai_nation and ruleset.is_unit_player_only(u_type):
				continue
			var udef: Dictionary = ruleset.get_unit(u_type)
			if udef.is_empty():
				continue
			var is_civ: bool = str(udef.get("role", "combat")) == "civilian"
			var spawn_pos: Vector2i = origin
			if (is_civ and spawned_civ) or (not is_civ and spawned_combat):
				spawn_pos = _find_open_spawn_tile(state, ruleset, spawn_ring, origin, nid, is_civ, str(udef.get("domain", "land")))
			if is_civ:
				spawned_civ = true
			else:
				spawned_combat = true
			CommandProcessor.spawn_unit_instance(state, ruleset, nid, u_type, spawn_pos, 0)

	# 7. Optional Neutral Raiders / Barbarian Camps (isolated outside nation_order!)
	if state.enable_raiders:
		_init_raiders_and_camps(state, ruleset, chosen_starts, rng)

	# 7b. Optional Independent City-States (W4.3, 100% data-driven & fog-honest)
	if state.is_mechanic_enabled("city_states", ruleset, true) and not ruleset.city_states.is_empty():
		_init_city_states(state, ruleset, chosen_starts, rng)

	# 7c. Terrain-Aware Natural Wonders (v0.3.5: scaled by map size, AI count, difficulty & RNG)
	var ai_count_mg: int = maxi(0, nation_ids.size() - 1)
	WorldSystems.spawn_natural_wonders(state, ruleset, chosen_starts, ai_count_mg, rng)

	# 8. Automatic Jersey Collision Resolver (guarantees zero duplicate/colliding empire colors even with 8-20+ modded civs!)
	resolve_nation_jerseys(state)

	return state


const BACKUP_JERSEYS: Array = [
	["#facc15", "#1e3a8a"], # Sun Gold / Navy
	["#dc2626", "#1f2937"], # Crimson / Charcoal
	["#16a34a", "#fef08a"], # Emerald / Pale Gold
	["#2563eb", "#f8fafc"], # Cobalt / Ivory
	["#06b6d4", "#fbbf24"], # Turquoise / Gold
	["#a855f7", "#fde047"], # Violet / Amber
	["#f1f5f9", "#d97706"], # Ivory White / Sun Gold
	["#f97316", "#18181b"], # Ember Orange / Obsidian
	["#ec4899", "#1e1b4b"], # Vivid Magenta / Deep Indigo
	["#84cc16", "#14532d"], # Lime / Forest Dark
	["#14b8a6", "#111827"], # Jade Teal / Jet Black
	["#38bdf8", "#0c4a6e"], # Sky Cyan / Deep Ocean
	["#f43f5e", "#fef3c7"], # Rose Coral / Cream
	["#eab308", "#7c2d12"], # Warm Ochre / Rust
	["#c084fc", "#3b0764"], # Lavender / Plum
	["#64748b", "#facc15"], # Steel Slate / Gold
]


static func _perceptual_color_dist(a: Color, b: Color) -> float:
	## Weighted Redmean perceptual RGB distance (~0.0 identical .. ~3.0 black-vs-white).
	var rmean: float = (a.r + b.r) * 0.5
	var dr: float = a.r - b.r
	var dg: float = a.g - b.g
	var db: float = a.b - b.b
	return sqrt((2.0 + rmean) * dr * dr + 4.0 * dg * dg + (3.0 - rmean) * db * db)


static func resolve_nation_jerseys(state: GameState, min_dist: float = 0.52) -> Array[Dictionary]:
	## Automatically resolves overly similar nation colors at match start (just like Civ VI's Jersey System):
	## Human player always keeps their signature primary color; colliding AI/modded civs flip to their
	## accent jersey or pick the maximally separated backup jersey so every empire stays unmistakable!
	var adjustments: Array[Dictionary] = []
	var used_colors: Array[Color] = []
	var order: Array[String] = []
	for nid: String in state.nation_order:
		if state.nations.has(nid) and not bool((state.nations[nid] as Dictionary).get("is_ai", true)):
			order.append(nid)
	for nid: String in state.nation_order:
		if not order.has(nid):
			order.append(nid)
	if state.nations.has("__raiders__") and not order.has("__raiders__"):
		order.append("__raiders__")

	for nid: String in order:
		if not state.nations.has(nid):
			continue
		var n: Dictionary = state.nations[nid] as Dictionary
		var orig_hex: String = str(n.get("color", "#eab308"))
		var acc_hex: String = str(n.get("accent_color", "#1e293b"))
		var c_orig: Color = Color.from_string(orig_hex, Color.YELLOW)
		var c_acc: Color = Color.from_string(acc_hex, Color(0.12, 0.16, 0.23))

		var min_d_orig: float = 99.0
		for ucol: Color in used_colors:
			min_d_orig = minf(min_d_orig, _perceptual_color_dist(c_orig, ucol))

		if used_colors.is_empty() or min_d_orig >= min_dist:
			used_colors.append(c_orig)
			continue

		# Collision detected! Try flipping primary <-> accent first if accent is well separated
		var best_prim: String = orig_hex
		var best_acc: String = acc_hex
		var best_score: float = min_d_orig

		var min_d_acc: float = 99.0
		for ucol: Color in used_colors:
			min_d_acc = minf(min_d_acc, _perceptual_color_dist(c_acc, ucol))
		if min_d_acc >= min_dist and min_d_acc > best_score:
			best_prim = acc_hex
			best_acc = orig_hex
			best_score = min_d_acc
		else:
			for jp_v: Variant in BACKUP_JERSEYS:
				var jp: Array = jp_v as Array
				var cand_p: Color = Color.from_string(str(jp[0]), Color.WHITE)
				var d_min: float = 99.0
				for ucol: Color in used_colors:
					d_min = minf(d_min, _perceptual_color_dist(cand_p, ucol))
				if d_min > best_score:
					best_score = d_min
					best_prim = str(jp[0])
					best_acc = str(jp[1])

		if best_prim != orig_hex:
			n["color"] = best_prim
			n["accent_color"] = best_acc
			n["jersey_adjusted"] = true
			adjustments.append({"nation_id": nid, "from": orig_hex, "to": best_prim, "accent": best_acc})
		used_colors.append(Color.from_string(str(n["color"]), c_orig))

	return adjustments


static func _init_raiders_and_camps(state: GameState, ruleset: Ruleset, chosen_starts: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	var raider_cfg: Dictionary = ruleset.config.get("raiders", {}) as Dictionary
	var raider_id: String = "__raiders__"
	state.nations[raider_id] = {
		"id": raider_id,
		"name": str(raider_cfg.get("name", "Wildland Raiders")),
		"leader": str(raider_cfg.get("leader", "Raider Warlord")),
		"species_id": "",
		"color": str(raider_cfg.get("color", "#27272a")),
		"accent_color": str(raider_cfg.get("accent_color", "#ef4444")),
		"emblem": str(raider_cfg.get("emblem", "☠")),
		"is_ai": true,
		"is_raider": true,
		"eliminated": false,
		"vassal_of": "",
		"trust": 0,
		"deficit_turns": 0,
		"treasury": 0,
		"science_progress": 0,
		"policy_points": 0,
		"current_tech_id": "",
		"research_queue": [],
		"unlocked_techs": [],
		"active_policies": [],
		"era_id": _determine_initial_era(ruleset),
		"next_city_name_index": 0,
		"goods": {},
		"yield_stockpiles": ruleset.make_zero_yields(),
	}

	var camp_target: int = clampi(int((state.map_width * state.map_height) / 95), 2, 5)
	var pool: Array[Vector2i] = []
	for y: int in range(1, maxi(2, state.map_height - 1)):
		for x: int in range(state.map_width):
			var c: Vector2i = Vector2i(x, y)
			var t: Dictionary = state.get_tile(c)
			var tdef: Dictionary = ruleset.get_terrain(str(t["terrain"]))
			if not bool(tdef.get("passable", true)) or not bool(tdef.get("settleable", true)):
				continue
			if not str(t.get("ruin", "")).is_empty():
				continue
			if not state.get_units_at(c).is_empty():
				continue
			var far_from_starts: bool = true
			for s: Vector2i in chosen_starts:
				if HexMath.hex_distance_map(c, s, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < 4:
					far_from_starts = false
					break
			if far_from_starts:
				pool.append(c)

	var placed: Array[Vector2i] = []
	for _i: int in range(camp_target):
		if pool.is_empty():
			break
		for _try: int in range(16):
			var idx: int = rng.randi_range(0, pool.size() - 1)
			var cand: Vector2i = pool[idx]
			var spaced: bool = true
			for p: Vector2i in placed:
				if HexMath.hex_distance_map(cand, p, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < 4:
					spaced = false
					break
			if spaced:
				var camp_tile: Dictionary = state.get_tile(cand)
				var tdom: String = str(ruleset.get_terrain(str(camp_tile["terrain"])).get("domain", "land"))
				var unit_type: String = _pick_raider_unit_type(ruleset, raider_cfg, tdom)
				if not unit_type.is_empty():
					camp_tile["raider_camp"] = true
					CommandProcessor.spawn_unit_instance(state, ruleset, raider_id, unit_type, cand, 0)
					placed.append(cand)
				pool.remove_at(idx)
				break


static func _pick_raider_unit_type(ruleset: Ruleset, raider_cfg: Dictionary, tile_domain: String) -> String:
	for explicit_v: Variant in raider_cfg.get("unit_types", []):
		var eid: String = str(explicit_v)
		if ruleset.units.has(eid) and not ruleset.is_unit_player_only(eid):
			return eid
	var best_id: String = ""
	var best_cost: int = 999999
	for uid_v: Variant in ruleset.units.keys():
		var uid: String = str(uid_v)
		if ruleset.is_unit_player_only(uid):
			continue
		var udef: Dictionary = ruleset.get_unit(uid)
		if str(udef.get("role", "combat")) == "civilian":
			continue
		if float(udef.get("strength", 0)) <= 0.0:
			continue
		var udom: String = str(udef.get("domain", "land"))
		if udom != tile_domain and udom != "all" and udom != "space" and udom != "air":
			continue
		var c: int = int(udef.get("cost", 30))
		if c < best_cost:
			best_cost = c
			best_id = uid
	return best_id


static func _init_city_states(state: GameState, ruleset: Ruleset, chosen_starts: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	## Places 2-4 well-spaced Independent City-States on passable settleable tiles outside major civ starts.
	var cs_keys: Array[String] = []
	for k: Variant in ruleset.city_states.keys():
		cs_keys.append(str(k))
	cs_keys.sort()
	if cs_keys.is_empty():
		return
	var target_cnt: int = mini(cs_keys.size(), clampi(int((state.map_width * state.map_height) / 115), 2, 4))
	var pool: Array[Vector2i] = []
	for y: int in range(1, maxi(2, state.map_height - 1)):
		for x: int in range(state.map_width):
			var c: Vector2i = Vector2i(x, y)
			var t: Dictionary = state.get_tile(c)
			var tdef: Dictionary = ruleset.get_terrain(str(t["terrain"]))
			if not bool(tdef.get("passable", true)) or not bool(tdef.get("settleable", true)):
				continue
			if not str(t.get("ruin", "")).is_empty() or bool(t.get("raider_camp", false)) or not str(t.get("city_id", "")).is_empty():
				continue
			if not state.get_units_at(c).is_empty():
				continue
			var far: bool = true
			for s: Vector2i in chosen_starts:
				if HexMath.hex_distance_map(c, s, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < 4:
					far = false
					break
			if far:
				pool.append(c)

	# Deterministic Fisher-Yates shuffle of City-State definitions
	var shuffled_defs: Array[String] = cs_keys.duplicate()
	for i: int in range(shuffled_defs.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: String = shuffled_defs[i]
		shuffled_defs[i] = shuffled_defs[j]
		shuffled_defs[j] = tmp

	var placed: Array[Vector2i] = []
	for i: int in range(target_cnt):
		if pool.is_empty():
			break
		var picked_cell: Vector2i = Vector2i(-1, -1)
		for _try: int in range(24):
			var idx: int = rng.randi_range(0, pool.size() - 1)
			var cand: Vector2i = pool[idx]
			var spaced: bool = true
			for p: Vector2i in placed:
				if HexMath.hex_distance_map(cand, p, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < 4:
					spaced = false
					break
			if spaced:
				picked_cell = cand
				pool.remove_at(idx)
				break
		if picked_cell.x < 0:
			continue
		var def_id: String = shuffled_defs[i]
		var cs_def: Dictionary = ruleset.get_city_state(def_id)
		var cs_id: String = "cs_%s" % def_id
		var qpool: Array = cs_def.get("quest_pool", ["clear_camp"]) as Array
		var qtype: String = str(qpool[rng.randi_range(0, qpool.size() - 1)]) if not qpool.is_empty() else "clear_camp"
		var ctile: Dictionary = state.get_tile(picked_cell)
		ctile["city_state_id"] = cs_id
		ctile["feature"] = ""
		state.city_states[cs_id] = {
			"id": cs_id,
			"def_id": def_id,
			"name": str(cs_def.get("name", def_id.capitalize())),
			"cs_type": str(cs_def.get("cs_type", "mercantile")),
			"color": str(cs_def.get("color", "#eab308")),
			"emblem": str(cs_def.get("emblem", "🏰")),
			"x": picked_cell.x,
			"y": picked_cell.y,
			"population": 1,
			"growth_progress": 0,
			"hp": 140,
			"max_hp": 140,
			"defense": 12,
			"met_by": [],
			"influence": {},
			"suzerain_id": "",
			"active_quest": {"type": qtype, "label": CommandProcessor.get_city_state_quest_label(qtype)},
			"annexed": false,
		}
		placed.append(picked_cell)


static func _generate_rivers(state: GameState, ruleset: Ruleset, elev_grid: PackedFloat32Array, mg: Dictionary, rng: RandomNumberGenerator) -> void:
	## Deterministic downhill river carving on hex edges between land tiles.
	var river_count: int = int(mg.get("river_count", maxi(2, int((state.map_width * state.map_height) / 65))))
	var sources: Array[Vector2i] = []
	for y: int in range(1, maxi(2, state.map_height - 1)):
		for x: int in range(state.map_width):
			var c: Vector2i = Vector2i(x, y)
			var tdef: Dictionary = ruleset.get_terrain(str(state.get_tile(c)["terrain"]))
			if str(tdef.get("domain", "land")) == "land" and elev_grid[y * state.map_width + x] >= 0.22:
				sources.append(c)
	if sources.is_empty():
		return

	var used_starts: Array[Vector2i] = []
	for _r: int in range(river_count):
		var start: Vector2i = Vector2i(-1, -1)
		for _attempt: int in range(12):
			var cand: Vector2i = sources[rng.randi_range(0, sources.size() - 1)]
			var far_enough: bool = true
			for prev: Vector2i in used_starts:
				if HexMath.hex_distance_map(cand, prev, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < 4:
					far_enough = false
					break
			if far_enough:
				start = cand
				break
		if start.x < 0:
			continue
		used_starts.append(start)

		var curr: Vector2i = start
		var visited: Dictionary = {curr: true}
		var max_len: int = maxi(4, int(mini(state.map_width, state.map_height) / 2))
		for _step: int in range(max_len):
			var best_next: Vector2i = Vector2i(-1, -1)
			var best_elev: float = 999.0
			var hit_water: bool = false
			for dir_i: int in range(6):
				var nb: Vector2i = HexMath.get_neighbor_in_dir(curr, dir_i, state.map_width, state.map_height, state.wrap_x, state.wrap_y)
				if nb.x < 0 or visited.has(nb):
					continue
				var ntdef: Dictionary = ruleset.get_terrain(str(state.get_tile(nb)["terrain"]))
				if str(ntdef.get("domain", "land")) != "land":
					hit_water = true
					break
				var ne: float = elev_grid[nb.y * state.map_width + nb.x]
				if ne < best_elev:
					best_elev = ne
					best_next = nb
			if hit_water or best_next.x < 0:
				break
			# Carve river edge between curr and a side neighbor perpendicular to flow so two land tiles share the river!
			var flow_dir: int = HexMath.get_direction(curr, best_next, state.map_width, state.map_height, state.wrap_x, state.wrap_y)
			var side_dir: int = (flow_dir + 1) % 6
			var side_nb: Vector2i = HexMath.get_neighbor_in_dir(curr, side_dir, state.map_width, state.map_height, state.wrap_x, state.wrap_y)
			if side_nb.x >= 0 and str(ruleset.get_terrain(str(state.get_tile(side_nb)["terrain"])).get("domain", "land")) == "land":
				_set_river_edge(state, curr, side_dir)
			else:
				_set_river_edge(state, curr, flow_dir)
			visited[best_next] = true
			curr = best_next


static func _set_river_edge(state: GameState, cell: Vector2i, dir_idx: int) -> void:
	var nb: Vector2i = HexMath.get_neighbor_in_dir(cell, dir_idx, state.map_width, state.map_height, state.wrap_x, state.wrap_y)
	if nb.x < 0:
		return
	var t_a: Dictionary = state.get_tile(cell)
	var t_b: Dictionary = state.get_tile(nb)
	t_a["river_edges"] = int(t_a.get("river_edges", 0)) | (1 << dir_idx)
	t_b["river_edges"] = int(t_b.get("river_edges", 0)) | (1 << HexMath.opposite_dir(dir_idx))


static func _scatter_ruins(state: GameState, ruleset: Ruleset, chosen_starts: Array[Vector2i], mg: Dictionary, rng: RandomNumberGenerator) -> void:
	var ruin_id: String = str(mg.get("ruin_id", "ancient_ruin"))
	var target_count: int = int(mg.get("ruin_count", maxi(4, int((state.map_width * state.map_height) / 38))))
	var pool: Array[Vector2i] = []
	for y: int in range(1, maxi(2, state.map_height - 1)):
		for x: int in range(state.map_width):
			var c: Vector2i = Vector2i(x, y)
			var t: Dictionary = state.get_tile(c)
			var tdef: Dictionary = ruleset.get_terrain(str(t["terrain"]))
			if not bool(tdef.get("passable", true)) or not bool(tdef.get("settleable", true)):
				continue
			var too_close: bool = false
			for s: Vector2i in chosen_starts:
				if HexMath.hex_distance_map(c, s, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < 2:
					too_close = true
					break
			if not too_close:
				pool.append(c)

	var placed: Array[Vector2i] = []
	for _i: int in range(target_count):
		if pool.is_empty():
			break
		for _try: int in range(10):
			var idx: int = rng.randi_range(0, pool.size() - 1)
			var cand: Vector2i = pool[idx]
			var spaced: bool = true
			for p: Vector2i in placed:
				if HexMath.hex_distance_map(cand, p, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < 3:
					spaced = false
					break
			if spaced:
				state.get_tile(cand)["ruin"] = ruin_id
				placed.append(cand)
				pool.remove_at(idx)
				break


static func _resolve_map_gen(ruleset: Ruleset) -> Dictionary:
	if not ruleset.map_gen.is_empty():
		return ruleset.map_gen
	return {
		"elevation_frequency": 0.085,
		"moisture_frequency": 0.11,
		"elevation_bias": 0.14,
		"polar_bias": -0.22,
		"enable_rivers": true,
		"enable_ruins": true,
		"ruin_id": "ancient_ruin",
		"default_terrain": _fallback_terrain_id(ruleset, true),
		"terrain_rules": [
			{"terrain": "ocean", "max_elev": -0.04},
			{"terrain": "mountain", "min_elev": 0.50},
			{"terrain": "hills", "min_elev": 0.34},
			{"terrain": "tundra", "min_lat": 0.78},
			{"terrain": "desert", "max_lat": 0.28, "max_moist": -0.15},
			{"terrain": "grassland", "min_moist": 0.04},
			{"terrain": "plains"},
		],
		"adjacency_replacements": [
			{"from_terrain": "ocean", "adjacent_domain": "land", "to_terrain": "coast"},
		],
		"feature_chance": 0.26,
		"feature_rules": [
			{"feature": "jungle", "max_lat": 0.30, "weight": 3},
			{"feature": "forest", "weight": 3},
			{"feature": "marsh", "weight": 1},
		],
		"resource_chance": 0.14,
		"start_preferred_domains": ["land"],
	}


static func _evaluate_terrain_rules(ruleset: Ruleset, rules: Array, elev: float, moist: float, lat: float, fallback: String) -> String:
	for r_var: Variant in rules:
		if not (r_var is Dictionary):
			continue
		var r: Dictionary = r_var as Dictionary
		var tid: String = str(r.get("terrain", ""))
		if not ruleset.terrains.has(tid):
			continue
		if r.has("min_elev") and elev < float(r["min_elev"]):
			continue
		if r.has("max_elev") and elev > float(r["max_elev"]):
			continue
		if r.has("min_moist") and moist < float(r["min_moist"]):
			continue
		if r.has("max_moist") and moist > float(r["max_moist"]):
			continue
		if r.has("min_lat") and lat < float(r["min_lat"]):
			continue
		if r.has("max_lat") and lat > float(r["max_lat"]):
			continue
		return tid
	return fallback


static func _pick_feature_for_tile(ruleset: Ruleset, feat_rules: Array, terrain_id: String, lat: float, rng: RandomNumberGenerator) -> String:
	var candidates: Array[String] = []
	var weights: Array[int] = []
	var total_w: int = 0

	if not feat_rules.is_empty():
		for r_var: Variant in feat_rules:
			if not (r_var is Dictionary):
				continue
			var r: Dictionary = r_var as Dictionary
			var fid: String = str(r.get("feature", ""))
			if not ruleset.features.has(fid):
				continue
			if r.has("min_lat") and lat < float(r["min_lat"]):
				continue
			if r.has("max_lat") and lat > float(r["max_lat"]):
				continue
			var fdef: Dictionary = ruleset.get_feature(fid)
			var vt: Array = fdef.get("valid_terrains", []) as Array
			if not vt.is_empty() and not vt.has(terrain_id):
				continue
			var w: int = maxi(1, int(r.get("weight", 1)))
			candidates.append(fid)
			weights.append(w)
			total_w += w
	else:
		for fid_var: Variant in ruleset.features.keys():
			var fid: String = str(fid_var)
			var fdef: Dictionary = ruleset.get_feature(fid)
			var vt: Array = fdef.get("valid_terrains", []) as Array
			if vt.is_empty() or vt.has(terrain_id):
				candidates.append(fid)
				weights.append(1)
				total_w += 1

	if total_w <= 0:
		return ""
	var roll: int = rng.randi_range(1, total_w)
	var acc: int = 0
	for i: int in range(candidates.size()):
		acc += weights[i]
		if roll <= acc:
			return candidates[i]
	return candidates[0]


static func _fallback_terrain_id(ruleset: Ruleset, want_passable: bool) -> String:
	for tid_var: Variant in ruleset.terrains.keys():
		var tid: String = str(tid_var)
		var tdef: Dictionary = ruleset.get_terrain(tid)
		var passable: bool = bool(tdef.get("passable", true))
		var settleable: bool = bool(tdef.get("settleable", str(tdef.get("domain", "land")) == "land"))
		if want_passable and passable and settleable:
			return tid
		if not want_passable and not settleable:
			return tid
	return str(ruleset.terrains.keys()[0]) if not ruleset.terrains.is_empty() else "grassland"


static func _collect_start_candidates(state: GameState, ruleset: Ruleset, preferred_domains: Array) -> Array[Vector2i]:
	var list: Array[Vector2i] = []
	for y: int in range(1, maxi(2, state.map_height - 1)):
		for x: int in range(state.map_width):
			var cell: Vector2i = Vector2i(x, y)
			var tile: Dictionary = state.get_tile(cell)
			var tdef: Dictionary = ruleset.get_terrain(str(tile["terrain"]))
			if not bool(tdef.get("passable", true)):
				continue
			var settleable: bool = bool(tdef.get("settleable", preferred_domains.has(str(tdef.get("domain", "land")))))
			if not settleable:
				continue
			var passable_neighbors: int = 0
			for n: Vector2i in HexMath.get_neighbors(cell, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
				var ntdef: Dictionary = ruleset.get_terrain(str(state.get_tile(n)["terrain"]))
				if bool(ntdef.get("passable", true)):
					passable_neighbors += 1
			if passable_neighbors >= 3:
				list.append(cell)
	return list


static func _filter_candidates_for_species(state: GameState, _ruleset: Ruleset, candidates: Array[Vector2i], sp_def: Dictionary) -> Array[Vector2i]:
	var pref: Array = sp_def.get("preferred_terrains", []) as Array
	if pref.is_empty():
		return candidates
	var out: Array[Vector2i] = []
	for c: Vector2i in candidates:
		if pref.has(str(state.get_tile(c)["terrain"])):
			out.append(c)
	return out


static func _ensure_habitable_patches(state: GameState, _ruleset: Ruleset, count: int, terrain_id: String) -> void:
	for i: int in range(count):
		var cx: int = int(floor((float(i) + 0.5) * float(state.map_width) / float(maxi(1, count))))
		var cy: int = clampi(state.map_height / 2 + ((i % 2) * 2 - 1) * 2, 2, state.map_height - 3)
		for cell: Vector2i in HexMath.get_spiral(Vector2i(cx, cy), 2, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
			state.get_tile(cell)["terrain"] = terrain_id


static func _pick_furthest_candidate(candidates: Array[Vector2i], chosen: Array[Vector2i], width: int, height: int, wrap_x: bool, wrap_y: bool, rng: RandomNumberGenerator) -> Vector2i:
	if candidates.is_empty():
		return Vector2i(2, 2)
	if chosen.is_empty():
		return candidates[rng.randi_range(0, candidates.size() - 1)]
	var best_cell: Vector2i = candidates[0]
	var best_min_dist: int = -1
	for c: Vector2i in candidates:
		var min_d: int = 999999
		for existing: Vector2i in chosen:
			min_d = mini(min_d, HexMath.hex_distance_map(c, existing, width, wrap_x, height, wrap_y))
		if min_d > best_min_dist:
			best_min_dist = min_d
			best_cell = c
	return best_cell


static func _find_open_spawn_tile(state: GameState, ruleset: Ruleset, ring: Array[Vector2i], fallback: Vector2i, nation_id: String, is_civ: bool, unit_domain: String) -> Vector2i:
	for c: Vector2i in ring:
		var tdef: Dictionary = ruleset.get_terrain(str(state.get_tile(c)["terrain"]))
		if not bool(tdef.get("passable", true)):
			continue
		var tdom: String = str(tdef.get("domain", "land"))
		if unit_domain != "all" and unit_domain != "space" and unit_domain != "air" and tdom != unit_domain:
			continue
		var occupied: bool = false
		for u: Dictionary in state.get_units_at(c):
			if str(u["nation_id"]) == nation_id:
				var udef: Dictionary = ruleset.get_unit(str(u["type_id"]))
				if (str(udef.get("role", "combat")) == "civilian") == is_civ:
					occupied = true
					break
		if not occupied:
			return c
	return fallback


static func _determine_initial_era(ruleset: Ruleset) -> String:
	var sorted: Array[Dictionary] = ruleset.get_sorted_eras()
	if sorted.is_empty():
		return "ancient"
	return str(sorted[0].get("id", "ancient"))
