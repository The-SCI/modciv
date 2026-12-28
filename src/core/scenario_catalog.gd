class_name ScenarioCatalog
extends RefCounted
## Curated 1-Tap Scenarios for Modciv (v0.4.1).
## 100% mod-safe: every tech, unit, and building reference is validated against the active Ruleset
## before application so Scenarios work seamlessly across Base Empire, Extensions, and Total Conversions.

const SCENARIOS: Array[Dictionary] = [
	{
		"id": "shattered_archipelago",
		"title": "Shattered Archipelago",
		"subtitle": "Island Armada • Naval Raiders & Sea Lanes",
		"icon": "ic_world",
		"badge_color": "#38bdf8",
		"description": "Every sovereign begins with Sailing mastery, a ready Galley at the coast, and war-chest gold to contest island channels and raid rival maritime caravans.",
		"map_type": "archipelago",
		"width": 22,
		"height": 16,
		"ai_count": 3,
		"difficulty_preset": "strategist",
		"ai_skill": "standard",
		"ai_handicap_pct": 0,
		"speed_multiplier": 1.0,
		"turn_limit": 0,
		"resource_density": "standard",
		"wrap_x": true,
		"wrap_y": true,
		"enable_ruins": true,
		"enable_raiders": true,
		"campaign_twists": {},
		"bonus_techs": ["sailing"],
		"bonus_currency": 35,
		"bonus_naval_unit": "galley",
		"prefound_capital": false,
		"capital_pop": 1,
		"capital_buildings": [],
		"bonus_land_units": [],
		"bonus_xp": 0,
		"early_council_turn": 0,
	},
	{
		"id": "iron_pass",
		"title": "Siege of the Iron Pass",
		"subtitle": "Frontier Bastion • Fortified Highlands",
		"icon": "ic_fortress",
		"badge_color": "#f97316",
		"description": "Every empire starts with a walled highland capital, Masonry & Bronze Working unlocked, and a veteran garrison ready for immediate border warfare.",
		"map_type": "highlands",
		"width": 22,
		"height": 16,
		"ai_count": 3,
		"difficulty_preset": "commander",
		"ai_skill": "tactical",
		"ai_handicap_pct": 0,
		"speed_multiplier": 1.0,
		"turn_limit": 0,
		"resource_density": "standard",
		"wrap_x": true,
		"wrap_y": true,
		"enable_ruins": true,
		"enable_raiders": true,
		"campaign_twists": {},
		"bonus_techs": ["mining", "bronze_working", "masonry"],
		"bonus_currency": 45,
		"bonus_naval_unit": "",
		"prefound_capital": true,
		"capital_pop": 2,
		"capital_buildings": ["walls"],
		"bonus_land_units": ["archer", "spearman"],
		"bonus_xp": 15,
		"early_council_turn": 0,
	},
	{
		"id": "golden_metropolis",
		"title": "The Golden Metropolis",
		"subtitle": "One-City Ascendancy • Wonder Mania",
		"icon": "ic_wonder",
		"badge_color": "#facc15",
		"description": "No Settlers allowed, +2 extra Natural Wonders across the globe. Begin with a thriving Pop-2 capital, Granary, Builder, and Writing to chase towering Victory.",
		"map_type": "continents",
		"width": 22,
		"height": 16,
		"ai_count": 3,
		"difficulty_preset": "strategist",
		"ai_skill": "standard",
		"ai_handicap_pct": 0,
		"speed_multiplier": 1.0,
		"turn_limit": 0,
		"resource_density": "abundant",
		"wrap_x": true,
		"wrap_y": true,
		"enable_ruins": true,
		"enable_raiders": true,
		"campaign_twists": {"one_city": true, "wonder_mania": true},
		"bonus_techs": ["pottery", "writing"],
		"bonus_currency": 55,
		"bonus_naval_unit": "",
		"prefound_capital": true,
		"capital_pop": 2,
		"capital_buildings": ["granary"],
		"bonus_land_units": ["worker"],
		"bonus_xp": 0,
		"early_council_turn": 0,
	},
	{
		"id": "twilight_empires",
		"title": "Twilight of Empires",
		"subtitle": "Medieval Showdown • Early Council & Crises",
		"icon": "ic_crown",
		"badge_color": "#c084fc",
		"description": "Skip the Ancient prelude: launch at Blitz pace with Classical/Medieval techs unlocked, fortified Pop-3 capitals, veteran field armies, Turn-6 World Council, and early Global Crises.",
		"map_type": "pangaea",
		"width": 28,
		"height": 20,
		"ai_count": 4,
		"difficulty_preset": "sovereign",
		"ai_skill": "tactical",
		"ai_handicap_pct": 20,
		"speed_multiplier": 0.6,
		"turn_limit": 0,
		"resource_density": "abundant",
		"wrap_x": true,
		"wrap_y": true,
		"enable_ruins": true,
		"enable_raiders": true,
		"campaign_twists": {"blitz": true},
		"bonus_techs": [
			"agriculture", "mining", "pottery", "animal_husbandry",
			"archery", "bronze_working", "masonry", "writing",
			"currency", "iron_working"
		],
		"bonus_currency": 95,
		"bonus_naval_unit": "",
		"prefound_capital": true,
		"capital_pop": 3,
		"capital_buildings": ["granary", "library", "walls"],
		"bonus_land_units": ["swordsman", "archer", "worker"],
		"bonus_xp": 25,
		"early_council_turn": 6,
	},
]


static func get_all_scenarios() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sc: Dictionary in SCENARIOS:
		out.append(sc.duplicate(true))
	return out


static func get_scenario(scenario_id: String) -> Dictionary:
	for sc: Dictionary in SCENARIOS:
		if str(sc.get("id", "")) == scenario_id:
			return sc.duplicate(true)
	return {}


static func build_match_config(scenario_id: String, enabled_mechanics: Dictionary = {}) -> Dictionary:
	var sc: Dictionary = get_scenario(scenario_id)
	if sc.is_empty():
		return {}
	var mech: Dictionary = enabled_mechanics.duplicate(true)
	if mech.is_empty():
		mech = {
			"closed_borders": true,
			"stability": true,
			"dilemmas": true,
			"eureka_boosts": true,
			"city_states": true,
			"natural_wonders": true,
			"heroes": true,
		}
	return {
		"scenario_id": scenario_id,
		"ai_skill": str(sc.get("ai_skill", "standard")),
		"ai_handicap_pct": int(sc.get("ai_handicap_pct", 0)),
		"difficulty_preset": str(sc.get("difficulty_preset", "strategist")),
		"adaptive_difficulty": false,
		"speed_multiplier": float(sc.get("speed_multiplier", 1.0)),
		"turn_limit": int(sc.get("turn_limit", 0)),
		"map_type": str(sc.get("map_type", "continents")),
		"resource_density": str(sc.get("resource_density", "standard")),
		"wrap_x": bool(sc.get("wrap_x", true)),
		"wrap_y": bool(sc.get("wrap_y", true)),
		"enable_ruins": bool(sc.get("enable_ruins", true)),
		"enable_raiders": bool(sc.get("enable_raiders", true)),
		"enabled_mechanics": mech,
		"campaign_twists": (sc.get("campaign_twists", {}) as Dictionary).duplicate(true),
	}


static func apply_scenario_to_state(state: GameState, ruleset: Ruleset, scenario_id: String) -> void:
	if state == null or ruleset == null or scenario_id.is_empty():
		return
	var sc: Dictionary = get_scenario(scenario_id)
	if sc.is_empty():
		return

	state.scenario_id = scenario_id
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	var bonus_curr: int = int(sc.get("bonus_currency", 0))
	var bonus_techs: Array = sc.get("bonus_techs", []) as Array
	var prefound: bool = bool(sc.get("prefound_capital", false))
	var cap_pop: int = maxi(1, int(sc.get("capital_pop", 1)))
	var cap_bldgs: Array = sc.get("capital_buildings", []) as Array
	var land_units: Array = sc.get("bonus_land_units", []) as Array
	var naval_pref: String = str(sc.get("bonus_naval_unit", ""))
	var bonus_xp: int = int(sc.get("bonus_xp", 0))
	var early_council: int = int(sc.get("early_council_turn", 0))

	if early_council > 0:
		state.world_council["next_session_turn"] = early_council

	var prev_active_idx: int = state.active_nation_index
	for n_idx: int in range(state.nation_order.size()):
		var nid: String = state.nation_order[n_idx]
		if state.is_raider_nation(nid) or not state.nations.has(nid):
			continue
		var nation: Dictionary = state.nations[nid] as Dictionary
		if bonus_curr > 0:
			nation["treasury"] = int(nation.get("treasury", 0)) + bonus_curr
			if nation.has("yield_stockpiles") and nation["yield_stockpiles"] is Dictionary:
				(nation["yield_stockpiles"] as Dictionary)[curr_yid] = int(nation["treasury"])

		var unlocked: Array = nation.get("unlocked_techs", []) as Array
		for tv: Variant in bonus_techs:
			var tid: String = str(tv)
			if ruleset.technologies.has(tid) and not unlocked.has(tid):
				unlocked.append(tid)
		nation["unlocked_techs"] = unlocked

		# Anchor position from starting Settler or first unit
		var anchor_pos: Vector2i = Vector2i(-1, -1)
		var settler_uid: String = ""
		for u: Dictionary in state.get_nation_units(nid):
			var udef: Dictionary = ruleset.get_unit(str(u.get("type_id", "")))
			var upos: Vector2i = Vector2i(int(u.get("x", 0)), int(u.get("y", 0)))
			if anchor_pos.x < 0:
				anchor_pos = upos
			if AbilitiesDSL.has_flag(udef.get("abilities", []), "can_found_city"):
				settler_uid = str(u.get("id", ""))
				anchor_pos = upos
				break

		if prefound and not settler_uid.is_empty():
			state.active_nation_index = n_idx
			var res: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "found_city",
				"unit_id": settler_uid,
			})
			if bool(res.get("ok", false)):
				var cities: Array[Dictionary] = state.get_nation_cities(nid)
				if not cities.is_empty():
					var cap: Dictionary = cities[0]
					cap["population"] = maxi(int(cap.get("population", 1)), cap_pop)
					var bldgs: Array = cap.get("buildings", []) as Array
					for bv: Variant in cap_bldgs:
						var bid: String = str(bv)
						if ruleset.buildings.has(bid) and not bldgs.has(bid):
							bldgs.append(bid)
					cap["buildings"] = bldgs
					var cstats: Dictionary = CommandProcessor.get_city_combat_stats(state, ruleset, cap)
					cap["max_hp"] = int(cstats.get("max_hp", cap.get("max_hp", 100)))
					cap["hp"] = int(cap["max_hp"])
					anchor_pos = Vector2i(int(cap["x"]), int(cap["y"]))

		if anchor_pos.x >= 0:
			for lu_v: Variant in land_units:
				var luid: String = _resolve_unit_for_ruleset(ruleset, str(lu_v))
				if luid.is_empty():
					continue
				var spawn_pos: Vector2i = _find_spawn_hex(state, ruleset, anchor_pos, false)
				if spawn_pos.x >= 0:
					CommandProcessor.spawn_unit_instance(state, ruleset, nid, luid, spawn_pos, bonus_xp)

			if not naval_pref.is_empty():
				var nuid: String = _resolve_naval_unit_for_ruleset(ruleset, naval_pref)
				if not nuid.is_empty():
					var water_pos: Vector2i = _find_spawn_hex(state, ruleset, anchor_pos, true)
					if water_pos.x >= 0:
						CommandProcessor.spawn_unit_instance(state, ruleset, nid, nuid, water_pos, bonus_xp)

	state.active_nation_index = prev_active_idx
	state.record_turn_event("global", "scenario", "Scenario Activated: %s — %s" % [str(sc.get("title", scenario_id)), str(sc.get("subtitle", ""))])


static func _resolve_unit_for_ruleset(ruleset: Ruleset, preferred_id: String) -> String:
	if ruleset.units.has(preferred_id) and not ruleset.is_unit_player_only(preferred_id):
		return preferred_id
	# Mod-safe fallback for Total Conversions
	var want_worker: bool = (preferred_id == "worker")
	for uid_v: Variant in ruleset.units.keys():
		var uid: String = str(uid_v)
		if ruleset.is_unit_player_only(uid):
			continue
		var udef: Dictionary = ruleset.get_unit(uid)
		if want_worker and AbilitiesDSL.has_flag(udef.get("abilities", []), "can_build_improvements"):
			return uid
		if not want_worker and int(udef.get("strength", 0)) > 0 and str(udef.get("domain", "land")) == "land":
			return uid
	return ""


static func _resolve_naval_unit_for_ruleset(ruleset: Ruleset, preferred_id: String) -> String:
	if ruleset.units.has(preferred_id) and not ruleset.is_unit_player_only(preferred_id):
		return preferred_id
	for uid_v: Variant in ruleset.units.keys():
		var uid: String = str(uid_v)
		if ruleset.is_unit_player_only(uid):
			continue
		var udef: Dictionary = ruleset.get_unit(uid)
		if str(udef.get("domain", "land")) == "water":
			return uid
	return ""


static func _find_spawn_hex(state: GameState, ruleset: Ruleset, center: Vector2i, want_water: bool) -> Vector2i:
	for radius: int in range(1, 5):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				var p: Vector2i = HexMath.wrap_cell(Vector2i(center.x + dx, center.y + dy), state.map_width, state.map_height, state.wrap_x, state.wrap_y)
				if not state.is_valid_cell(p):
					continue
				if HexMath.hex_distance_map(center, p, state.map_width, state.wrap_x, state.map_height, state.wrap_y) != radius:
					continue
				var t: Dictionary = state.get_tile(p)
				var tdef: Dictionary = ruleset.get_terrain(str(t.get("terrain", "")))
				var dom: String = str(tdef.get("domain", "land"))
				if want_water:
					if dom != "water":
						continue
				else:
					if dom != "land" or not bool(tdef.get("passable", true)):
						continue
				if state.get_units_at(p).size() < 2:
					return p
	return center if not want_water else Vector2i(-1, -1)
