class_name GameState
extends RefCounted
## Pure, deterministic, JSON-serializable state of a Modciv match.
## Supports dynamic yields, species, small tactical armies, rivers, roads, ruins,
## citizen tile working, production queues, diplomacy memory/vassals, and fog-honest AI snapshots.

var map_width: int = 24
var map_height: int = 16
var wrap_x: bool = true
var wrap_y: bool = true
var rng_seed: int = 1337
var turn: int = 1
var active_nation_index: int = 0
var nation_order: Array[String] = []
var next_unit_id: int = 1
var next_city_id: int = 1
var next_trade_route_id: int = 1
var winner_nation_id: String = ""
var victory_reason: String = ""
var active_mod_ids: Array[String] = []

## Dynamic Match Pacing, World Style & Fair AI Config
var speed_multiplier: float = 1.0
var turn_limit: int = 0
var ai_skill: String = "standard" # "novice" | "standard" | "tactical"
var ai_handicap_pct: int = 0 # 0 | 20 | 40 (strictly decoupled from AI skill)
var difficulty_preset: String = "strategist" # "explorer" | "adaptive" | "strategist" | "commander" | "sovereign" | "deity" | "custom"
var adaptive_difficulty: bool = false
var adaptive_ai_bonus_pct: int = 0 # dynamically tuned (-10..+25) when adaptive_difficulty is true
var map_type: String = "continents" # "continents" | "pangaea" | "archipelago" | "highlands"
var enable_raiders: bool = true
var disabled_victory_ids: Array[String] = []

## Flat array of length map_width * map_height; index = y * map_width + x.
var tiles: Array[Dictionary] = []
## nation_id -> NationState dict
var nations: Dictionary = {}
## unit_id -> UnitState dict
var units: Dictionary = {}
## city_id -> CityState dict
var cities: Dictionary = {}
## Symmetric sorted pair key "a|b" -> "peace" | "war" | "alliance"
var diplomacy: Dictionary = {}
## Symmetric pair key "a|b" -> {"truce_until": int, "modifiers": Array[Dictionary], "war_start_turn": int}
var diplomacy_meta: Dictionary = {}
## Symmetric sorted pair key "a|b" -> true once two civilizations have discovered each other
var met_pairs: Dictionary = {}
## Active Domestic & International Trade Routes
var trade_routes: Array[Dictionary] = []
## Active Multi-Turn Diplomatic Resource Deals
var resource_deals: Array[Dictionary] = []
## Unique World Wonders already completed: building_id -> {"nation_id", "city_id", "city_name", "turn"}
var completed_wonders: Dictionary = {}
## Structured turn event history for Turn Event Feed & "Previously On..." Resume Recap
var turn_events: Array[Dictionary] = []
## Active Multi-Turn Diplomatic Treaties: [{"type": "open_borders"|"research_pact"|"defensive_pact", "a", "b", "start_turn", "expires_turn"}]
var treaties: Array[Dictionary] = []
## Closed Borders rule: military units cannot enter a met peaceful civ's territory without Open Borders or Alliance
var closed_borders_enabled: bool = true
## Match-level mechanics toggles (overrides ruleset.config.enabled_mechanics; legacy v0/v1 saves default new mechanics off)
var enabled_mechanics: Dictionary = {}
## Wave 4.2 Narrative Era Dilemmas runtime state
var dilemma_state: Dictionary = {}
## Wave 4.3 Independent City-States runtime state
var city_states: Dictionary = {}
## v0.3.5 Spawned Natural Wonders: nw_id -> {"id", "def_id", "name", "x", "y", "discovered_by": Array[String]}
var natural_wonders: Dictionary = {}
## v0.3.5 Great Heroes runtime state (spawned hero IDs globally + per-nation momentum/cooldown)
var hero_state: Dictionary = {}
## v0.3.5 Random post-Turn-20 World Events runtime state + active adaptive crisis effects
var world_event_state: Dictionary = {}
## v0.3.5 Pending AI Surrender / Peace / Vassalage Offers for human player
var pending_surrender_offer: Dictionary = {}
## v0.3.5 Optional Campaign Twists (e.g. {"raider_surge": false, "one_city": false, "wonder_mania": false, "blitz": false})
var campaign_twists: Dictionary = {}
## v0.4.1 Curated Scenario ID (empty for standard match)
var scenario_id: String = ""
## v0.4.1 Royal Covert Operations (active missions & resolved timed effects)
var spy_missions: Array[Dictionary] = []
var spy_effects: Array[Dictionary] = []
## v0.4.1 Council of Sovereigns (voting sessions & active 12-turn world decrees)
var world_council: Dictionary = {}
## v0.4.1 Mid/Late-Game Global Crisis (Turn 42+)
var active_crisis: Dictionary = {}
## v0.4.1 Per-turn Campaign History & compact RLE border ownership timelapse
var turn_history: Array[Dictionary] = []


func tile_index(cell: Vector2i) -> int:
	return cell.y * map_width + cell.x


func is_valid_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < map_width and cell.y >= 0 and cell.y < map_height


func get_tile(cell: Vector2i) -> Dictionary:
	if not is_valid_cell(cell):
		return {}
	return tiles[tile_index(cell)]


func has_river_between(a: Vector2i, b: Vector2i) -> bool:
	if not is_valid_cell(a) or not is_valid_cell(b):
		return false
	var dir_idx: int = HexMath.get_direction(a, b, map_width, map_height, wrap_x, wrap_y)
	if dir_idx < 0:
		return false
	var edges: int = int(get_tile(a).get("river_edges", 0))
	return (edges & (1 << dir_idx)) != 0


func tile_has_river(cell: Vector2i) -> bool:
	if not is_valid_cell(cell):
		return false
	return int(get_tile(cell).get("river_edges", 0)) != 0


func tile_has_fresh_water(cell: Vector2i, ruleset: Ruleset) -> bool:
	if not is_valid_cell(cell):
		return false
	if tile_has_river(cell):
		return true
	for n: Vector2i in HexMath.get_neighbors(cell, map_width, map_height, wrap_x, wrap_y):
		var nt: Dictionary = get_tile(n)
		var tdef: Dictionary = ruleset.get_terrain(str(nt.get("terrain", "")))
		if str(tdef.get("domain", "land")) == "naval":
			return true
	return false


func get_active_nation_id() -> String:
	if nation_order.is_empty():
		return ""
	return nation_order[active_nation_index % nation_order.size()]


func get_active_nation() -> Dictionary:
	var nid: String = get_active_nation_id()
	return nations.get(nid, {}) as Dictionary


static func diplomacy_key(a: String, b: String) -> String:
	return ("%s|%s" % [a, b]) if a < b else ("%s|%s" % [b, a])


func is_raider_nation(nid: String) -> bool:
	if nid == "__raiders__":
		return true
	return bool((nations.get(nid, {}) as Dictionary).get("is_raider", false))


func has_met(a: String, b: String) -> bool:
	## Returns true once nations a and b have discovered each other (always true for self or neutral raiders).
	if a.is_empty() or b.is_empty() or a == b:
		return true
	if is_raider_nation(a) or is_raider_nation(b):
		return true
	return bool(met_pairs.get(diplomacy_key(a, b), false))


func mark_met(a: String, b: String) -> bool:
	## Marks two distinct non-raider nations as discovered; returns true only on first contact!
	if a.is_empty() or b.is_empty() or a == b:
		return false
	if is_raider_nation(a) or is_raider_nation(b):
		return false
	if not nations.has(a) or not nations.has(b):
		return false
	var key: String = diplomacy_key(a, b)
	if bool(met_pairs.get(key, false)):
		return false
	met_pairs[key] = true
	return true


func get_unmet_slot_number(viewer_nid: String, target_nid: String) -> int:
	var idx: int = 0
	for nid: String in nation_order:
		if nid == viewer_nid or is_raider_nation(nid):
			continue
		idx += 1
		if nid == target_nid:
			return idx
	return 1


func get_display_nation_info(viewer_nid: String, target_nid: String) -> Dictionary:
	## Single source of truth for displaying any civilization to viewer_nid:
	## hides name, leader, color, accent, and emblem completely until discovered!
	var n: Dictionary = nations.get(target_nid, {}) as Dictionary
	if has_met(viewer_nid, target_nid):
		return {
			"met": true,
			"name": str(n.get("name", target_nid.capitalize())),
			"leader": str(n.get("leader", "")),
			"color": str(n.get("color", "#64748b")),
			"accent_color": str(n.get("accent_color", "#1e293b")),
			"emblem": str(n.get("emblem", target_nid.substr(0, 2).to_upper())),
		}
	var unmet_count: int = 0
	for nid: String in nation_order:
		if nid != viewer_nid and not is_raider_nation(nid) and not has_met(viewer_nid, nid):
			unmet_count += 1
	var label_name: String = "Unmet Civ #%d" % get_unmet_slot_number(viewer_nid, target_nid) if unmet_count > 1 else "Unmet Civilization"
	return {
		"met": false,
		"name": label_name,
		"leader": "",
		"color": "#64748b",
		"accent_color": "#1e293b",
		"emblem": "?",
	}


func get_display_nation_name(viewer_nid: String, target_nid: String) -> String:
	return str(get_display_nation_info(viewer_nid, target_nid).get("name", "Unmet Civilization"))


func get_relation(a: String, b: String) -> String:
	if a == b:
		return "self"
	if is_raider_nation(a) or is_raider_nation(b):
		return "war"
	return str(diplomacy.get(diplomacy_key(a, b), "peace"))


func set_relation(a: String, b: String, status: String) -> void:
	if a == b:
		return
	diplomacy[diplomacy_key(a, b)] = status
	if status != "peace":
		mark_met(a, b)
	if status == "war":
		cancel_treaties_between(a, b)


func is_mechanic_enabled(key: String, ruleset: Ruleset = null, default_val: bool = true) -> bool:
	if enabled_mechanics.has(key):
		return bool(enabled_mechanics[key])
	if ruleset != null:
		var rm: Dictionary = ruleset.config.get("enabled_mechanics", {}) as Dictionary
		if rm.has(key):
			return bool(rm[key])
	return default_val


func has_treaty(t_type: String, a: String, b: String) -> bool:
	return not get_treaty(t_type, a, b).is_empty()


func get_treaty(t_type: String, a: String, b: String) -> Dictionary:
	if a == b or a.is_empty() or b.is_empty():
		return {}
	var pair: String = diplomacy_key(a, b)
	for td: Dictionary in treaties:
		if str(td.get("type", "")) == t_type and diplomacy_key(str(td.get("a", "")), str(td.get("b", ""))) == pair:
			if int(td.get("expires_turn", 0)) >= turn:
				return td
	return {}


func get_active_treaties_for(a: String, b: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for td: Dictionary in treaties:
		if int(td.get("expires_turn", 0)) < turn:
			continue
		var ta: String = str(td.get("a", ""))
		var tb: String = str(td.get("b", ""))
		if b.is_empty():
			if ta == a or tb == a:
				out.append(td)
		elif diplomacy_key(ta, tb) == diplomacy_key(a, b):
			out.append(td)
	return out


func add_treaty(t_type: String, a: String, b: String, duration: int) -> Dictionary:
	var pair: String = diplomacy_key(a, b)
	var kept: Array[Dictionary] = []
	for td: Dictionary in treaties:
		if str(td.get("type", "")) == t_type and diplomacy_key(str(td.get("a", "")), str(td.get("b", ""))) == pair:
			continue
		kept.append(td)
	var entry: Dictionary = {
		"type": t_type,
		"a": a if a < b else b,
		"b": b if a < b else a,
		"start_turn": turn,
		"expires_turn": turn + maxi(1, duration),
	}
	kept.append(entry)
	treaties = kept
	mark_met(a, b)
	return entry


func cancel_treaties_between(a: String, b: String) -> void:
	var pair: String = diplomacy_key(a, b)
	var kept: Array[Dictionary] = []
	for td: Dictionary in treaties:
		if diplomacy_key(str(td.get("a", "")), str(td.get("b", ""))) == pair:
			continue
		kept.append(td)
	treaties = kept


func tick_treaties() -> Array[Dictionary]:
	var kept: Array[Dictionary] = []
	var expired: Array[Dictionary] = []
	for td: Dictionary in treaties:
		if int(td.get("expires_turn", 0)) < turn:
			expired.append(td)
		else:
			kept.append(td)
	treaties = kept
	return expired


func can_enter_territory_at_peace(mover_nid: String, owner_nid: String) -> bool:
	if not closed_borders_enabled or owner_nid.is_empty() or owner_nid == mover_nid:
		return true
	if are_allied(mover_nid, owner_nid) or are_at_war(mover_nid, owner_nid):
		return true
	return has_treaty("open_borders", mover_nid, owner_nid)


func get_diplomacy_meta(a: String, b: String) -> Dictionary:
	var key: String = diplomacy_key(a, b)
	if not diplomacy_meta.has(key):
		diplomacy_meta[key] = {
			"truce_until": 0,
			"war_start_turn": 0,
			"modifiers": [],
		}
	return diplomacy_meta[key] as Dictionary


func add_diplomacy_modifier(a: String, b: String, code: String, label: String, delta: int, expires_turn: int = 0) -> void:
	if a == b:
		return
	var meta: Dictionary = get_diplomacy_meta(a, b)
	var mods: Array = meta.get("modifiers", []) as Array
	for m_var: Variant in mods:
		var m: Dictionary = m_var as Dictionary
		if str(m.get("code", "")) == code:
			m["delta"] = delta
			m["label"] = label
			m["expires_turn"] = expires_turn
			return
	mods.append({
		"code": code,
		"label": label,
		"delta": delta,
		"expires_turn": expires_turn,
	})
	meta["modifiers"] = mods


func get_diplomacy_opinion(a: String, b: String, ruleset: Ruleset = null) -> Dictionary:
	## Returns transparent opinion score and itemized reason breakdown (including Living Leader Agendas!).
	if a == b:
		return {"score": 100, "reasons": []}
	var meta: Dictionary = get_diplomacy_meta(a, b)
	var reasons: Array[Dictionary] = []
	var total: int = 0
	var rel: String = get_relation(a, b)
	if rel == "alliance":
		reasons.append({"label": "Loyal Alliance", "delta": 35})
		total += 35
	elif rel == "war":
		reasons.append({"label": "At War", "delta": -50})
		total -= 50
	if is_vassal_of(a, b) or is_vassal_of(b, a):
		reasons.append({"label": "Tributary Vassal Pact", "delta": 25})
		total += 25
	if has_treaty("open_borders", a, b):
		reasons.append({"label": "Open Borders", "delta": 10})
		total += 10
	if has_treaty("research_pact", a, b):
		reasons.append({"label": "Research Pact", "delta": 12})
		total += 12
	if has_treaty("defensive_pact", a, b):
		reasons.append({"label": "Defensive Pact", "delta": 18})
		total += 18
	if int(meta.get("truce_until", 0)) >= turn:
		reasons.append({"label": "Active Truce (until T%d)" % int(meta["truce_until"]), "delta": 10})
		total += 10
	var b_trust: int = int((nations.get(b, {}) as Dictionary).get("trust", 75))
	if b_trust < 55:
		var pen: int = -int((55 - b_trust) / 2)
		reasons.append({"label": "Low Global Trust (%d/100)" % b_trust, "delta": pen})
		total += pen
	elif b_trust >= 85:
		reasons.append({"label": "Honorable Reputation", "delta": 10})
		total += 10
	for m_var: Variant in meta.get("modifiers", []):
		var m: Dictionary = m_var as Dictionary
		var exp_t: int = int(m.get("expires_turn", 0))
		if exp_t > 0 and turn > exp_t:
			continue
		var d: int = int(m.get("delta", 0))
		reasons.append({"label": str(m.get("label", m.get("code", "Event"))), "delta": d})
		total += d
	if ruleset != null:
		var ag: Dictionary = WorldSystems.get_leader_agenda_opinion_modifier(self, ruleset, a, b)
		var ag_d: int = int(ag.get("delta", 0))
		if ag_d != 0:
			reasons.append({"label": str(ag.get("label", "Leader Agenda")), "delta": ag_d})
			total += ag_d
	return {"score": clampi(total, -100, 100), "reasons": reasons}


func is_truce_active(a: String, b: String) -> bool:
	var meta: Dictionary = get_diplomacy_meta(a, b)
	return int(meta.get("truce_until", 0)) >= turn


func is_vassal_of(vassal_nid: String, overlord_nid: String) -> bool:
	if vassal_nid == overlord_nid:
		return false
	var n: Dictionary = nations.get(vassal_nid, {}) as Dictionary
	return str(n.get("vassal_of", "")) == overlord_nid


func are_at_war(a: String, b: String) -> bool:
	return get_relation(a, b) == "war"


func are_allied(a: String, b: String) -> bool:
	return get_relation(a, b) == "alliance" or is_vassal_of(a, b) or is_vassal_of(b, a)


func get_units_at(cell: Vector2i) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for u_var: Variant in units.values():
		var u: Dictionary = u_var as Dictionary
		if int(u["x"]) == cell.x and int(u["y"]) == cell.y:
			found.append(u)
	return found


func get_combat_units_at(cell: Vector2i, ruleset: Ruleset, nation_id: String = "") -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for u: Dictionary in get_units_at(cell):
		if not nation_id.is_empty() and str(u["nation_id"]) != nation_id:
			continue
		var udef: Dictionary = ruleset.get_unit(str(u["type_id"]))
		if str(udef.get("role", "combat")) != "civilian":
			found.append(u)
	return found


func get_civilian_units_at(cell: Vector2i, ruleset: Ruleset, nation_id: String = "") -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for u: Dictionary in get_units_at(cell):
		if not nation_id.is_empty() and str(u["nation_id"]) != nation_id:
			continue
		var udef: Dictionary = ruleset.get_unit(str(u["type_id"]))
		if str(udef.get("role", "combat")) == "civilian":
			found.append(u)
	return found


func get_unit_at_for_nation(cell: Vector2i, nation_id: String) -> Dictionary:
	for u: Dictionary in get_units_at(cell):
		if str(u["nation_id"]) == nation_id:
			return u
	return {}


func get_enemy_units_at(cell: Vector2i, nation_id: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for u: Dictionary in get_units_at(cell):
		var other_nid: String = str(u["nation_id"])
		if other_nid != nation_id and not are_allied(nation_id, other_nid):
			found.append(u)
	return found


func is_tile_in_enemy_zoc(cell: Vector2i, nation_id: String, ruleset: Ruleset) -> bool:
	## Hostile combat units belonging to nations AT WAR exert Zone of Control on adjacent hexes.
	for u_var: Variant in units.values():
		var u: Dictionary = u_var as Dictionary
		var other_nid: String = str(u["nation_id"])
		if other_nid == nation_id:
			continue
		var upos: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
		if HexMath.hex_distance_map(cell, upos, map_width, wrap_x, map_height, wrap_y) != 1:
			continue
		if not are_at_war(nation_id, other_nid):
			continue
		var udef: Dictionary = ruleset.get_unit(str(u["type_id"]))
		if str(udef.get("role", "combat")) != "civilian" and (int(udef.get("strength", 0)) > 0 or int(udef.get("ranged_strength", 0)) > 0):
			return true
	return false


func get_city_at(cell: Vector2i) -> Dictionary:
	if is_valid_cell(cell):
		var cid_t: String = str(tiles[cell.y * map_width + cell.x].get("city_id", ""))
		if not cid_t.is_empty() and cities.has(cid_t):
			return cities[cid_t] as Dictionary
	for c_var: Variant in cities.values():
		var c: Dictionary = c_var as Dictionary
		if int(c["x"]) == cell.x and int(c["y"]) == cell.y:
			return c
	return {}


func get_nation_units(nation_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for u_var: Variant in units.values():
		var u: Dictionary = u_var as Dictionary
		if str(u["nation_id"]) == nation_id:
			out.append(u)
	return out


func get_nation_cities(nation_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c_var: Variant in cities.values():
		var c: Dictionary = c_var as Dictionary
		if str(c["nation_id"]) == nation_id:
			out.append(c)
	return out


func record_turn_event(nation_id: String, category: String, summary: String, cell: Vector2i = Vector2i(-1, -1)) -> void:
	turn_events.append({
		"turn": turn,
		"nation_id": nation_id,
		"category": category,
		"summary": summary,
		"x": cell.x,
		"y": cell.y,
	})
	if turn_events.size() > 80:
		turn_events = turn_events.slice(turn_events.size() - 80)


func is_twist_enabled(twist_id: String) -> bool:
	return bool(campaign_twists.get(twist_id, false))


func get_effective_ai_handicap_pct() -> int:
	if adaptive_difficulty:
		return clampi(ai_handicap_pct + adaptive_ai_bonus_pct, -10, 45)
	return ai_handicap_pct


func create_visible_snapshot_for_ai(ai_nid: String) -> GameState:
	## Fog-Honest AI Isolation: returns a GameState containing ONLY tiles explored/visible
	## to ai_nid and ONLY enemy units currently on visible_by tiles (plus ai_nid's own empire).
	## Unexplored tiles are scrubbed so AI heuristics cannot peek at hidden information.
	var snap: GameState = GameState.new()
	snap.map_width = map_width
	snap.map_height = map_height
	snap.wrap_x = wrap_x
	snap.wrap_y = wrap_y
	snap.rng_seed = rng_seed
	snap.turn = turn
	snap.active_nation_index = active_nation_index
	snap.next_unit_id = 1
	snap.next_city_id = 1
	snap.winner_nation_id = winner_nation_id
	snap.victory_reason = victory_reason
	snap.speed_multiplier = speed_multiplier
	snap.ai_skill = ai_skill
	snap.ai_handicap_pct = ai_handicap_pct
	snap.difficulty_preset = difficulty_preset
	snap.adaptive_difficulty = adaptive_difficulty
	snap.adaptive_ai_bonus_pct = adaptive_ai_bonus_pct
	snap.map_type = map_type
	snap.turn_limit = turn_limit
	snap.enable_raiders = enable_raiders
	snap.closed_borders_enabled = closed_borders_enabled
	snap.enabled_mechanics = enabled_mechanics
	snap.campaign_twists = campaign_twists
	snap.disabled_victory_ids = disabled_victory_ids
	snap.nation_order = nation_order
	snap.nations = nations
	snap.diplomacy = diplomacy
	snap.diplomacy_meta = diplomacy_meta
	snap.met_pairs = met_pairs
	snap.trade_routes = trade_routes
	snap.resource_deals = resource_deals
	snap.completed_wonders = completed_wonders
	snap.treaties = treaties
	snap.world_council = world_council
	snap.active_crisis = active_crisis
	var ai_spies: Array[Dictionary] = []
	for sm_i: Dictionary in spy_missions:
		if str(sm_i.get("owner_nid", "")) == ai_nid:
			ai_spies.append(sm_i)
	snap.spy_missions = ai_spies
	snap.spy_effects = spy_effects
	var vis_cs: Dictionary = {}
	for csid_v: Variant in city_states.keys():
		var csd: Dictionary = city_states[csid_v] as Dictionary
		if not bool(csd.get("annexed", false)) and (csd.get("met_by", []) as Array).has(ai_nid):
			vis_cs[csid_v] = csd
	snap.city_states = vis_cs
	var vis_nw: Dictionary = {}
	for nwid_v: Variant in natural_wonders.keys():
		var nwd: Dictionary = natural_wonders[nwid_v] as Dictionary
		if (nwd.get("discovered_by", []) as Array).has(ai_nid):
			vis_nw[nwid_v] = nwd
	snap.natural_wonders = vis_nw

	var snap_tiles: Array[Dictionary] = []
	var n_tiles: int = tiles.size()
	snap_tiles.resize(n_tiles)
	var ai_arr: Array = [ai_nid]
	var empty_arr: Array = []
	var fog_template: Dictionary = {
		"x": 0,
		"y": 0,
		"terrain": "",
		"feature": "",
		"resource": "",
		"improvement": "",
		"natural_wonder": "",
		"ruin": "",
		"raider_camp": false,
		"river_edges": 0,
		"has_road": false,
		"owner_nation_id": "",
		"owner_city_id": "",
		"city_id": "",
		"explored_by": empty_arr,
		"visible_by": empty_arr,
	}
	for i: int in range(n_tiles):
		var t: Dictionary = tiles[i]
		if not (t["explored_by"] as Array).has(ai_nid):
			var ft: Dictionary = fog_template.duplicate(false)
			ft["x"] = t["x"]
			ft["y"] = t["y"]
			snap_tiles[i] = ft
		else:
			var visible_now: bool = (t["visible_by"] as Array).has(ai_nid)
			var tc: Dictionary = t.duplicate(false)
			tc["explored_by"] = ai_arr
			tc["visible_by"] = ai_arr if visible_now else empty_arr
			snap_tiles[i] = tc
	snap.tiles = snap_tiles

	for uid_var: Variant in units.keys():
		var uid: String = str(uid_var)
		var u: Dictionary = units[uid] as Dictionary
		if str(u["nation_id"]) == ai_nid:
			snap.units[uid] = u
		else:
			var ucell: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
			if (get_tile(ucell).get("visible_by", []) as Array).has(ai_nid):
				snap.units[uid] = u

	for cid_var: Variant in cities.keys():
		var cid: String = str(cid_var)
		var c: Dictionary = cities[cid] as Dictionary
		if str(c["nation_id"]) == ai_nid:
			snap.cities[cid] = c
		else:
			var ccell: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
			if (get_tile(ccell).get("explored_by", []) as Array).has(ai_nid):
				snap.cities[cid] = c

	var filtered_events: Array[Dictionary] = []
	for ev: Dictionary in turn_events:
		if str(ev.get("nation_id", "")) == ai_nid:
			filtered_events.append(ev)
	snap.turn_events = filtered_events
	return snap


func refresh_visible_snapshot_for_ai(snap: GameState, ai_nid: String) -> void:
	## Fast in-place fog-honest refresh for an AI nation's existing snapshot between unit actions
	## (strictly hides unexplored tiles and non-visible enemy units without re-allocating the whole map).
	if snap == null or snap.tiles.size() != tiles.size():
		return
	var ai_arr: Array = [ai_nid]
	var empty_arr: Array = []
	for i: int in range(tiles.size()):
		var t: Dictionary = tiles[i]
		var explored: bool = (t["explored_by"] as Array).has(ai_nid)
		if not explored:
			continue
		var visible_now: bool = (t["visible_by"] as Array).has(ai_nid)
		var st_tile: Dictionary = snap.tiles[i]
		if str(st_tile.get("terrain", "")).is_empty():
			var tc: Dictionary = t.duplicate(false)
			tc["explored_by"] = ai_arr
			tc["visible_by"] = ai_arr if visible_now else empty_arr
			snap.tiles[i] = tc
		else:
			st_tile["visible_by"] = ai_arr if visible_now else empty_arr
			st_tile["improvement"] = t["improvement"]
			st_tile["ruin"] = t["ruin"]
			st_tile["raider_camp"] = t["raider_camp"]
			st_tile["owner_nation_id"] = t["owner_nation_id"]
			st_tile["owner_city_id"] = t["owner_city_id"]
			st_tile["city_id"] = t["city_id"]
			st_tile["has_road"] = t["has_road"]

	snap.units.clear()
	for uid_var: Variant in units.keys():
		var uid: String = str(uid_var)
		var u: Dictionary = units[uid] as Dictionary
		if str(u["nation_id"]) == ai_nid:
			snap.units[uid] = u
		else:
			var ucell: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
			if (get_tile(ucell).get("visible_by", []) as Array).has(ai_nid):
				snap.units[uid] = u

	snap.cities.clear()
	for cid_var: Variant in cities.keys():
		var cid: String = str(cid_var)
		var c: Dictionary = cities[cid] as Dictionary
		if str(c["nation_id"]) == ai_nid:
			snap.cities[cid] = c
		else:
			var ccell: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
			if (get_tile(ccell).get("explored_by", []) as Array).has(ai_nid):
				snap.cities[cid] = c


func allocate_unit_id() -> String:
	var id: String = "u_%d" % next_unit_id
	next_unit_id += 1
	return id


func allocate_city_id() -> String:
	var id: String = "c_%d" % next_city_id
	next_city_id += 1
	return id


func allocate_trade_route_id() -> String:
	var id: String = "tr_%d" % next_trade_route_id
	next_trade_route_id += 1
	return id


func to_dict() -> Dictionary:
	return {
		"format_version": 7,
		"map_width": map_width,
		"map_height": map_height,
		"wrap_x": wrap_x,
		"wrap_y": wrap_y,
		"rng_seed": rng_seed,
		"turn": turn,
		"active_nation_index": active_nation_index,
		"nation_order": nation_order.duplicate(),
		"next_unit_id": next_unit_id,
		"next_city_id": next_city_id,
		"next_trade_route_id": next_trade_route_id,
		"winner_nation_id": winner_nation_id,
		"victory_reason": victory_reason,
		"active_mod_ids": active_mod_ids.duplicate(),
		"speed_multiplier": speed_multiplier,
		"turn_limit": turn_limit,
		"ai_skill": ai_skill,
		"ai_handicap_pct": ai_handicap_pct,
		"difficulty_preset": difficulty_preset,
		"adaptive_difficulty": adaptive_difficulty,
		"adaptive_ai_bonus_pct": adaptive_ai_bonus_pct,
		"map_type": map_type,
		"enable_raiders": enable_raiders,
		"disabled_victory_ids": disabled_victory_ids.duplicate(),
		"tiles": tiles.duplicate(true),
		"nations": nations.duplicate(true),
		"units": units.duplicate(true),
		"cities": cities.duplicate(true),
		"diplomacy": diplomacy.duplicate(true),
		"diplomacy_meta": diplomacy_meta.duplicate(true),
		"met_pairs": met_pairs.duplicate(true),
		"trade_routes": trade_routes.duplicate(true),
		"resource_deals": resource_deals.duplicate(true),
		"completed_wonders": completed_wonders.duplicate(true),
		"turn_events": turn_events.duplicate(true),
		"treaties": treaties.duplicate(true),
		"closed_borders_enabled": closed_borders_enabled,
		"enabled_mechanics": enabled_mechanics.duplicate(true),
		"dilemma_state": dilemma_state.duplicate(true),
		"city_states": city_states.duplicate(true),
		"natural_wonders": natural_wonders.duplicate(true),
		"hero_state": hero_state.duplicate(true),
		"world_event_state": world_event_state.duplicate(true),
		"pending_surrender_offer": pending_surrender_offer.duplicate(true),
		"campaign_twists": campaign_twists.duplicate(true),
		"scenario_id": scenario_id,
		"spy_missions": spy_missions.duplicate(true),
		"spy_effects": spy_effects.duplicate(true),
		"world_council": world_council.duplicate(true),
		"active_crisis": active_crisis.duplicate(true),
		"turn_history": turn_history.duplicate(true),
	}


static func from_dict(data: Dictionary) -> GameState:
	var s: GameState = GameState.new()
	s.map_width = int(data.get("map_width", 24))
	s.map_height = int(data.get("map_height", 16))
	s.wrap_x = bool(data.get("wrap_x", true))
	s.wrap_y = bool(data.get("wrap_y", false))
	s.rng_seed = int(data.get("rng_seed", 1337))
	s.turn = int(data.get("turn", 1))
	s.active_nation_index = int(data.get("active_nation_index", 0))
	s.next_unit_id = int(data.get("next_unit_id", 1))
	s.next_city_id = int(data.get("next_city_id", 1))
	s.next_trade_route_id = int(data.get("next_trade_route_id", 1))
	s.winner_nation_id = str(data.get("winner_nation_id", ""))
	s.victory_reason = str(data.get("victory_reason", ""))
	s.speed_multiplier = float(data.get("speed_multiplier", 1.0))
	s.turn_limit = int(data.get("turn_limit", 0))
	s.ai_skill = str(data.get("ai_skill", "standard"))
	s.ai_handicap_pct = int(data.get("ai_handicap_pct", 0))
	s.difficulty_preset = str(data.get("difficulty_preset", "strategist"))
	s.adaptive_difficulty = bool(data.get("adaptive_difficulty", false))
	s.adaptive_ai_bonus_pct = int(data.get("adaptive_ai_bonus_pct", 0))
	s.map_type = str(data.get("map_type", "continents"))
	s.enable_raiders = bool(data.get("enable_raiders", true))
	s.closed_borders_enabled = bool(data.get("closed_borders_enabled", false))
	s.enabled_mechanics = (data.get("enabled_mechanics", {}) as Dictionary).duplicate(true) if data.get("enabled_mechanics") is Dictionary else {}
	s.dilemma_state = (data.get("dilemma_state", {}) as Dictionary).duplicate(true) if data.get("dilemma_state") is Dictionary else {}
	s.city_states = (data.get("city_states", {}) as Dictionary).duplicate(true) if data.get("city_states") is Dictionary else {}
	s.natural_wonders = (data.get("natural_wonders", {}) as Dictionary).duplicate(true) if data.get("natural_wonders") is Dictionary else {}
	s.hero_state = (data.get("hero_state", {}) as Dictionary).duplicate(true) if data.get("hero_state") is Dictionary else {}
	s.world_event_state = (data.get("world_event_state", {}) as Dictionary).duplicate(true) if data.get("world_event_state") is Dictionary else {}
	s.pending_surrender_offer = (data.get("pending_surrender_offer", {}) as Dictionary).duplicate(true) if data.get("pending_surrender_offer") is Dictionary else {}
	s.campaign_twists = (data.get("campaign_twists", {}) as Dictionary).duplicate(true) if data.get("campaign_twists") is Dictionary else {}
	s.scenario_id = str(data.get("scenario_id", ""))
	s.world_council = (data.get("world_council", {}) as Dictionary).duplicate(true) if data.get("world_council") is Dictionary else {}
	s.active_crisis = (data.get("active_crisis", {}) as Dictionary).duplicate(true) if data.get("active_crisis") is Dictionary else {}
	s.spy_missions = []
	for sm_v: Variant in data.get("spy_missions", []):
		if sm_v is Dictionary:
			s.spy_missions.append((sm_v as Dictionary).duplicate(true))
	s.spy_effects = []
	for se_v: Variant in data.get("spy_effects", []):
		if se_v is Dictionary:
			s.spy_effects.append((se_v as Dictionary).duplicate(true))
	s.turn_history = []
	for th_v: Variant in data.get("turn_history", []):
		if th_v is Dictionary:
			s.turn_history.append((th_v as Dictionary).duplicate(true))
	s.disabled_victory_ids = []
	for dvid_v: Variant in data.get("disabled_victory_ids", []):
		s.disabled_victory_ids.append(str(dvid_v))

	s.nation_order = []
	for nid: Variant in data.get("nation_order", []):
		s.nation_order.append(str(nid))

	s.active_mod_ids = []
	for mid: Variant in data.get("active_mod_ids", []):
		s.active_mod_ids.append(str(mid))

	s.tiles = []
	for t_var: Variant in data.get("tiles", []):
		var t: Dictionary = (t_var as Dictionary).duplicate(true)
		t["x"] = int(t.get("x", 0))
		t["y"] = int(t.get("y", 0))
		t["river_edges"] = int(t.get("river_edges", 0))
		t["has_road"] = bool(t.get("has_road", false))
		t["ruin"] = str(t.get("ruin", ""))
		t["natural_wonder"] = str(t.get("natural_wonder", ""))
		t["raider_camp"] = bool(t.get("raider_camp", false))
		t["owner_city_id"] = str(t.get("owner_city_id", ""))
		s.tiles.append(t)

	s.nations = {}
	for k: Variant in (data.get("nations", {}) as Dictionary).keys():
		var n: Dictionary = (data["nations"][k] as Dictionary).duplicate(true)
		n["species_id"] = str(n.get("species_id", ""))
		n["is_raider"] = bool(n.get("is_raider", str(k) == "__raiders__"))
		n["emblem"] = str(n.get("emblem", "☠" if bool(n["is_raider"]) else str(n.get("name", str(k))).substr(0, 2).to_upper()))
		n["treasury"] = int(n.get("treasury", 0))
		n["science_progress"] = int(n.get("science_progress", 0))
		n["policy_points"] = int(n.get("policy_points", 0))
		n["next_city_name_index"] = int(n.get("next_city_name_index", 0))
		n["vassal_of"] = str(n.get("vassal_of", ""))
		n["trust"] = int(n.get("trust", 75))
		n["deficit_turns"] = int(n.get("deficit_turns", 0))
		n["goods"] = _normalize_int_dict(n.get("goods", {}))
		n["yield_stockpiles"] = _normalize_int_dict(n.get("yield_stockpiles", {}))
		n["golden_age_turns"] = int(n.get("golden_age_turns", 0))
		n["stability_streak"] = int(n.get("stability_streak", 0))
		n["hero_momentum"] = int(n.get("hero_momentum", 0))
		if not n.has("active_policies"):
			n["active_policies"] = []
		if not n.has("research_queue"):
			n["research_queue"] = []
		if not n.has("boosted_techs"):
			n["boosted_techs"] = []
		if not n.has("worker_auto_priorities"):
			n["worker_auto_priorities"] = ["farm", "mine", "lumber_mill"]
		s.nations[str(k)] = n

	s.units = {}
	for k: Variant in (data.get("units", {}) as Dictionary).keys():
		var u: Dictionary = (data["units"][k] as Dictionary).duplicate(true)
		u["x"] = int(u.get("x", 0))
		u["y"] = int(u.get("y", 0))
		u["hp"] = int(u.get("hp", 100))
		u["max_hp"] = int(u.get("max_hp", 100))
		u["moves_left"] = float(u.get("moves_left", 0.0))
		u["max_moves"] = float(u.get("max_moves", 2.0))
		u["xp"] = int(u.get("xp", 0))
		u["level"] = int(u.get("level", 1))
		u["fortify_turns"] = int(u.get("fortify_turns", 1 if bool(u.get("fortified", false)) else 0))
		u["stance"] = str(u.get("stance", "fortify" if bool(u.get("fortified", false)) else "balanced"))
		u["charges"] = int(u.get("charges", -1))
		u["sleeping"] = bool(u.get("sleeping", false))
		u["skipped_turn"] = bool(u.get("skipped_turn", false))
		u["auto_explore"] = bool(u.get("auto_explore", false))
		var raw_aeg: Variant = u.get("auto_explore_goal", [])
		var norm_aeg: Array = []
		if raw_aeg is Array and (raw_aeg as Array).size() == 2:
			norm_aeg = [int((raw_aeg as Array)[0]), int((raw_aeg as Array)[1])]
		u["auto_explore_goal"] = norm_aeg
		u["auto_improve"] = bool(u.get("auto_improve", false))
		var raw_ap: Variant = u.get("auto_improve_priorities", [])
		var norm_ap: Array = []
		if raw_ap is Array:
			for apv: Variant in (raw_ap as Array):
				var aps: String = str(apv).strip_edges()
				if not aps.is_empty():
					norm_ap.append(aps)
		u["auto_improve_priorities"] = norm_ap
		u["is_hero"] = bool(u.get("is_hero", false))
		u["hero_id"] = str(u.get("hero_id", ""))
		u["hero_power_cd"] = int(u.get("hero_power_cd", 0))
		u["hero_power_charges"] = int(u.get("hero_power_charges", -1))
		var raw_mt: Variant = u.get("move_target", [])
		var norm_mt: Array = []
		if raw_mt is Array and (raw_mt as Array).size() == 2:
			norm_mt = [int((raw_mt as Array)[0]), int((raw_mt as Array)[1])]
		u["move_target"] = norm_mt
		var raw_promos: Variant = u.get("promotions", [])
		var norm_promos: Array = []
		if raw_promos is Array:
			for pv: Variant in (raw_promos as Array):
				var ps: String = str(pv).strip_edges()
				if not ps.is_empty() and not norm_promos.has(ps):
					norm_promos.append(ps)
		u["promotions"] = norm_promos
		u["cargo"] = _normalize_int_dict(u.get("cargo", {}))
		s.units[str(k)] = u

	s.cities = {}
	for k: Variant in (data.get("cities", {}) as Dictionary).keys():
		var c: Dictionary = (data["cities"][k] as Dictionary).duplicate(true)
		c["x"] = int(c.get("x", 0))
		c["y"] = int(c.get("y", 0))
		c["city_type_id"] = str(c.get("city_type_id", "default_city"))
		c["population"] = int(c.get("population", 1))
		c["food_stored"] = int(c.get("food_stored", 0))
		c["production_stored"] = int(c.get("production_stored", 0))
		c["culture_stored"] = int(c.get("culture_stored", 0))
		c["border_radius"] = int(c.get("border_radius", 1))
		c["hp"] = int(c.get("hp", 100))
		c["max_hp"] = int(c.get("max_hp", 100))
		c["attacked_this_turn"] = bool(c.get("attacked_this_turn", false))
		c["attacks_used_this_turn"] = int(c.get("attacks_used_this_turn", 1 if bool(c["attacked_this_turn"]) else 0))
		c["is_puppet"] = bool(c.get("is_puppet", false))
		c["governor"] = bool(c.get("governor", false))
		c["governor_personality"] = str(c.get("governor_personality", ""))
		c["siege_breach_turns"] = int(c.get("siege_breach_turns", 0))
		var raw_rp: Variant = c.get("rally_point", [])
		var norm_rp: Array = []
		if raw_rp is Array and (raw_rp as Array).size() == 2:
			norm_rp = [int((raw_rp as Array)[0]), int((raw_rp as Array)[1])]
		c["rally_point"] = norm_rp
		c["unrest_turns"] = int(c.get("unrest_turns", 0))
		c["focus"] = str(c.get("focus", "balanced"))
		if not c.has("production_queue"):
			c["production_queue"] = []
		if not c.has("locked_tiles"):
			c["locked_tiles"] = []
		if not c.has("worked_tiles"):
			c["worked_tiles"] = []
		c["goods"] = _normalize_int_dict(c.get("goods", {}))
		s.cities[str(k)] = c

	s.diplomacy = {}
	if data.has("diplomacy") and data["diplomacy"] is Dictionary:
		for dk: Variant in (data["diplomacy"] as Dictionary).keys():
			s.diplomacy[str(dk)] = str((data["diplomacy"] as Dictionary)[dk])

	s.diplomacy_meta = {}
	if data.has("diplomacy_meta") and data["diplomacy_meta"] is Dictionary:
		for dk: Variant in (data["diplomacy_meta"] as Dictionary).keys():
			s.diplomacy_meta[str(dk)] = ((data["diplomacy_meta"] as Dictionary)[dk] as Dictionary).duplicate(true)

	s.met_pairs = {}
	if data.has("met_pairs") and data["met_pairs"] is Dictionary:
		for mk: Variant in (data["met_pairs"] as Dictionary).keys():
			if bool((data["met_pairs"] as Dictionary)[mk]):
				s.met_pairs[str(mk)] = true
	else:
		# Legacy save migration: infer discovered civs from explored borders/cities or active treaties/wars
		for t: Dictionary in s.tiles:
			var own_id: String = str(t.get("owner_nation_id", ""))
			if own_id.is_empty():
				continue
			for exp_v: Variant in t.get("explored_by", []):
				var enid: String = str(exp_v)
				if enid != own_id:
					s.mark_met(enid, own_id)
		for dk_m: Variant in s.diplomacy.keys():
			var parts_m: PackedStringArray = str(dk_m).split("|")
			if parts_m.size() == 2 and str(s.diplomacy[dk_m]) != "peace":
				s.mark_met(parts_m[0], parts_m[1])

	s.trade_routes = []
	for tr_var: Variant in data.get("trade_routes", []):
		if tr_var is Dictionary:
			s.trade_routes.append((tr_var as Dictionary).duplicate(true))

	s.resource_deals = []
	for rd_var: Variant in data.get("resource_deals", []):
		if rd_var is Dictionary:
			var rd: Dictionary = (rd_var as Dictionary).duplicate(true)
			rd["turns_left"] = int(rd.get("turns_left", 1))
			s.resource_deals.append(rd)

	s.completed_wonders = {}
	if data.has("completed_wonders") and data["completed_wonders"] is Dictionary:
		for wk: Variant in (data["completed_wonders"] as Dictionary).keys():
			var wv: Variant = (data["completed_wonders"] as Dictionary)[wk]
			if wv is Dictionary:
				s.completed_wonders[str(wk)] = (wv as Dictionary).duplicate(true)

	s.turn_events = []
	for ev_var: Variant in data.get("turn_events", []):
		if ev_var is Dictionary:
			s.turn_events.append((ev_var as Dictionary).duplicate(true))

	s.treaties = []
	for tv_var: Variant in data.get("treaties", []):
		if tv_var is Dictionary:
			var td: Dictionary = (tv_var as Dictionary).duplicate(true)
			td["start_turn"] = int(td.get("start_turn", 1))
			td["expires_turn"] = int(td.get("expires_turn", 1))
			s.treaties.append(td)

	return s


static func _normalize_int_dict(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if raw is Dictionary:
		for k: Variant in (raw as Dictionary).keys():
			out[str(k)] = int((raw as Dictionary)[k])
	return out
