class_name EspionageCouncilProcessor
extends RefCounted
## Mod-agnostic mid/late-game depth engine for Modciv v0.4.1+:
## - Plunderable live Trade Caravans on the hex map
## - Lightweight Covert Ops / Royal Agents (Gather Intel, Steal Eureka, Sabotage Defenses, Incite Unrest)
## - Council of Sovereigns (City-State Suzerainty voting power & global 12-turn decrees)
## - Turn 42+ Global Crises
## - Compact per-turn Campaign History & RLE Border Timelapse recording.

const MISSION_DEFS: Array[Dictionary] = [
	{
		"id": "intel",
		"name": "Gather Intel",
		"icon": "btn_explore",
		"cost": 25,
		"turns": 3,
		"risk_pct": 15,
		"desc": "Reveals target city & 3-hex ring fog for 8 turns.",
	},
	{
		"id": "steal_eureka",
		"name": "Steal Eureka",
		"icon": "tech",
		"cost": 40,
		"turns": 4,
		"risk_pct": 25,
		"desc": "Steals a 40% Eureka boost for a tech the rival unlocked (or +35 Science).",
	},
	{
		"id": "sabotage",
		"name": "Sabotage Defenses",
		"icon": "ic_artillery",
		"cost": 45,
		"turns": 4,
		"risk_pct": 30,
		"desc": "Cuts target city DEF -25% & disables City Artillery for 4 turns.",
	},
	{
		"id": "incite_unrest",
		"name": "Incite Unrest",
		"icon": "ic_dilemma",
		"cost": 35,
		"turns": 3,
		"risk_pct": 25,
		"desc": "Inflicts -3 City Stability for 5 turns, slowing growth & production.",
	},
]

const COUNCIL_RESOLUTIONS: Array[Dictionary] = [
	{
		"id": "grand_scholars",
		"title": "Patronage of the Grand Academy",
		"desc": "The Council debates whether to fund continental scholarship or heavy foundry expansion for the next 12 turns.",
		"options": [
			{
				"id": "scholars",
				"label": "Enact Grand Scholarship",
				"summary": "+20% Science across all empires (12T)",
				"focus": "science",
				"modifiers": {"science": 20},
			},
			{
				"id": "industry",
				"label": "Subsidize Imperial Foundries",
				"summary": "+15% Production across all empires (12T)",
				"focus": "domination",
				"modifiers": {"production": 15},
			},
		],
	},
	{
		"id": "trade_charter",
		"title": "Continental Trade Charter",
		"desc": "Envoys weigh open international caravans against inward agrarian self-sufficiency.",
		"options": [
			{
				"id": "free_trade",
				"label": "Open Free Trade Lanes",
				"summary": "+20% Gold across all empires (12T)",
				"focus": "culture",
				"modifiers": {"gold": 20},
			},
			{
				"id": "agrarian_pact",
				"label": "Agrarian Harvest Compact",
				"summary": "+15% Food & -10% Gold across all empires (12T)",
				"focus": "science",
				"modifiers": {"food": 15, "gold": -10},
			},
		],
	},
	{
		"id": "civic_accord",
		"title": "Sovereign Civic & Arms Accord",
		"desc": "Rulers decide between a golden cultural renaissance or hardened martial preparedness.",
		"options": [
			{
				"id": "renaissance",
				"label": "Patronize Civic Renaissance",
				"summary": "+20% Culture across all empires (12T)",
				"focus": "culture",
				"modifiers": {"culture": 20},
			},
			{
				"id": "mobilization",
				"label": "Decree Martial Mobilization",
				"summary": "+15% Production & +10% Gold (12T)",
				"focus": "domination",
				"modifiers": {"production": 15, "gold": 10},
			},
		],
	},
]

const GLOBAL_CRISES: Array[Dictionary] = [
	{
		"id": "crimson_horde",
		"title": "The Crimson Raider Horde",
		"desc": "Nomadic warbands surge across unguarded frontiers! All empires fight through a 10-turn raider storm (+15% Production war footing).",
		"duration": 10,
		"modifiers": {"production": 15},
	},
	{
		"id": "great_blight",
		"title": "The Continental Blight",
		"desc": "A harsh blight sweeps harvests worldwide (-15% Food for 10T), spurring urgent royal scholarship (+15% Science).",
		"duration": 10,
		"modifiers": {"food": -15, "science": 15},
	},
	{
		"id": "maritime_tempest",
		"title": "The Great Tempest",
		"desc": "Relentless storms disrupt commerce (-15% Gold for 10T) while turning citizens toward civic resilience (+15% Culture).",
		"duration": 10,
		"modifiers": {"gold": -15, "culture": 15},
	},
]


static func get_mission_catalog() -> Array[Dictionary]:
	return MISSION_DEFS


static func get_mission_def(mission_type: String) -> Dictionary:
	for d: Dictionary in MISSION_DEFS:
		if str(d["id"]) == mission_type:
			return d
	return {}


static func _det_roll(seed_val: int, turn_val: int, salt: String) -> int:
	var h: int = abs((seed_val * 1103515245 + turn_val * 12345 + salt.hash()) & 0x7fffffff)
	return h % 100


# ==============================================================================
# 1. LIVE TRADE CARAVAN TRACKING & RAIDING / PLUNDERING
# ==============================================================================
static func ensure_route_caravan_cell(state: GameState, route: Dictionary) -> Vector2i:
	var fc: Dictionary = state.cities.get(str(route.get("from_city_id", "")), {}) as Dictionary
	var tc: Dictionary = state.cities.get(str(route.get("to_city_id", "")), {}) as Dictionary
	if fc.is_empty() or tc.is_empty():
		return Vector2i(-1, -1)
	var a: Vector2i = Vector2i(int(fc["x"]), int(fc["y"]))
	var b: Vector2i = Vector2i(int(tc["x"]), int(tc["y"]))
	if route.has("caravan_x") and route.has("caravan_y"):
		var cur: Vector2i = Vector2i(int(route["caravan_x"]), int(route["caravan_y"]))
		if state.is_valid_cell(cur):
			return cur
	var prog: float = clampf(float(route.get("caravan_progress", 0.5)), 0.0, 1.0)
	var mid: Vector2i = _lerp_wrapped_cell(state, a, b, prog)
	route["caravan_x"] = mid.x
	route["caravan_y"] = mid.y
	route["caravan_progress"] = prog
	route["caravan_dir"] = int(route.get("caravan_dir", 1))
	return mid


static func advance_trade_caravans(state: GameState) -> void:
	for route: Dictionary in state.trade_routes:
		var fc: Dictionary = state.cities.get(str(route.get("from_city_id", "")), {}) as Dictionary
		var tc: Dictionary = state.cities.get(str(route.get("to_city_id", "")), {}) as Dictionary
		if fc.is_empty() or tc.is_empty():
			continue
		var a: Vector2i = Vector2i(int(fc["x"]), int(fc["y"]))
		var b: Vector2i = Vector2i(int(tc["x"]), int(tc["y"]))
		var dist: int = maxi(1, HexMath.hex_distance_map(a, b, state.map_width, state.wrap_x, state.map_height, state.wrap_y))
		var step: float = clampf(1.5 / float(dist), 0.14, 0.38)
		var dir_v: int = int(route.get("caravan_dir", 1))
		var prog: float = float(route.get("caravan_progress", 0.35)) + step * float(dir_v)
		if prog >= 0.88:
			prog = 0.88
			dir_v = -1
		elif prog <= 0.12:
			prog = 0.12
			dir_v = 1
		var cell: Vector2i = _lerp_wrapped_cell(state, a, b, prog)
		route["caravan_progress"] = prog
		route["caravan_dir"] = dir_v
		route["caravan_x"] = cell.x
		route["caravan_y"] = cell.y


static func _lerp_wrapped_cell(state: GameState, a: Vector2i, b: Vector2i, t: float) -> Vector2i:
	var dx: float = float(b.x - a.x)
	if state.wrap_x:
		if dx > float(state.map_width) * 0.5:
			dx -= float(state.map_width)
		elif dx < -float(state.map_width) * 0.5:
			dx += float(state.map_width)
	var dy: float = float(b.y - a.y)
	if state.wrap_y:
		if dy > float(state.map_height) * 0.5:
			dy -= float(state.map_height)
		elif dy < -float(state.map_height) * 0.5:
			dy += float(state.map_height)
	var rx: int = int(roundf(float(a.x) + dx * t))
	var ry: int = int(roundf(float(a.y) + dy * t))
	rx = wrapi(rx, 0, state.map_width) if state.wrap_x else clampi(rx, 0, state.map_width - 1)
	ry = wrapi(ry, 0, state.map_height) if state.wrap_y else clampi(ry, 0, state.map_height - 1)
	return Vector2i(rx, ry)


static func get_plunderable_routes_for_unit(state: GameState, ruleset: Ruleset, unit: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state == null or ruleset == null or unit.is_empty():
		return out
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	if str(udef.get("role", "combat")) == "civilian" and not bool(unit.get("is_hero", false)):
		return out
	if float(unit.get("moves_left", 0.0)) <= 0.0 or bool(unit.get("acted_this_turn", false)):
		return out
	var unid: String = str(unit.get("nation_id", ""))
	var upos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	for route: Dictionary in state.trade_routes:
		var owner_id: String = str(route.get("owner_nation_id", ""))
		if owner_id.is_empty() or owner_id == unid:
			continue
		if not state.are_at_war(unid, owner_id):
			continue
		var ccell: Vector2i = ensure_route_caravan_cell(state, route)
		if not state.is_valid_cell(ccell):
			continue
		var dist: int = HexMath.hex_distance_map(upos, ccell, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
		if dist <= 1:
			out.append(route)
	return out


static func cmd_plunder_trade_route(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	var route_id: String = str(cmd.get("route_id", ""))
	if not state.units.has(uid):
		return CommandProcessor._fail("Unit not found.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var unid: String = str(unit["nation_id"])
	if unid != state.get_active_nation_id():
		return CommandProcessor._fail("Not this unit's turn.")
	var avail: Array[Dictionary] = get_plunderable_routes_for_unit(state, ruleset, unit)
	if avail.is_empty():
		return CommandProcessor._fail("No hostile trade caravan within raiding range.")

	var target_route: Dictionary = avail[0]
	if not route_id.is_empty():
		var matched: bool = false
		for r_item: Dictionary in avail:
			if str(r_item.get("id", "")) == route_id:
				target_route = r_item
				matched = true
				break
		if not matched:
			return CommandProcessor._fail("Target trade caravan is not in raiding range.")

	var victim_nid: String = str(target_route.get("owner_nation_id", ""))
	var is_intl: bool = str(target_route.get("kind", "domestic")) == "international"
	var ccell: Vector2i = ensure_route_caravan_cell(state, target_route)
	var era_idx: int = 0
	for tv_r: Variant in (state.nations.get(unid, {}) as Dictionary).get("unlocked_techs", []):
		var e_ord: int = ruleset.get_era_order(str(ruleset.get_tech(str(tv_r)).get("era", "")))
		if e_ord > era_idx:
			era_idx = e_ord
	var bounty: int = mini(95, (55 if is_intl else 40) + era_idx * 8)

	# Remove plundered route
	var rid_str: String = str(target_route.get("id", ""))
	for i: int in range(state.trade_routes.size() - 1, -1, -1):
		if str((state.trade_routes[i] as Dictionary).get("id", "")) == rid_str:
			state.trade_routes.remove_at(i)
			break

	var raider_n: Dictionary = state.nations[unid] as Dictionary
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	raider_n["treasury"] = int(raider_n.get("treasury", 0)) + bounty
	if raider_n.has("yield_stockpiles") and raider_n["yield_stockpiles"] is Dictionary:
		(raider_n["yield_stockpiles"] as Dictionary)[curr_yid] = int(raider_n["treasury"])
	unit["hp"] = mini(int(unit.get("max_hp", 100)), int(unit.get("hp", 100)) + 10)
	unit["moves_left"] = maxf(0.0, float(unit.get("moves_left", 0.0)) - 1.0)
	unit["acted_this_turn"] = true
	unit["xp"] = int(unit.get("xp", 0)) + 4

	var curr_short: String = ruleset.get_yield_short(ruleset.get_yield_id_for_role("currency", "gold"))
	var vic_name: String = state.get_display_nation_name(unid, victim_nid)
	var raid_name: String = state.get_display_nation_name(victim_nid, unid)
	state.record_turn_event(unid, "trade", "Plundered %s's trade caravan for +%d %s & +10 HP!" % [vic_name, bounty, curr_short], ccell)
	if state.nations.has(victim_nid):
		state.record_turn_event(victim_nid, "trade", "%s raided and destroyed your trade caravan!" % raid_name, ccell)

	return CommandProcessor._ok([{
		"type": "trade_route_plundered",
		"route_id": rid_str,
		"raider_nation_id": unid,
		"victim_nation_id": victim_nid,
		"unit_id": uid,
		"bounty": bounty,
		"pos": [ccell.x, ccell.y],
	}])


# ==============================================================================
# 2. COVERT OPS / ROYAL AGENTS
# ==============================================================================
static func get_spy_cap(state: GameState, _ruleset: Ruleset, nation_id: String) -> int:
	if state == null or not state.nations.has(nation_id):
		return 0
	var nation: Dictionary = state.nations[nation_id] as Dictionary
	var tech_cnt: int = (nation.get("unlocked_techs", []) as Array).size()
	return 2 if tech_cnt >= 6 else 1


static func get_nation_active_missions(state: GameState, nation_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in state.spy_missions:
		if str(m.get("owner_nid", "")) == nation_id:
			out.append(m)
	return out


static func is_city_sabotaged(state: GameState, city_id: String) -> bool:
	if state == null or city_id.is_empty():
		return false
	for eff: Dictionary in state.spy_effects:
		if str(eff.get("kind", "")) == "sabotage_defenses" and str(eff.get("target_city_id", "")) == city_id and int(eff.get("expires_turn", 0)) >= state.turn:
			return true
	return false


static func get_city_spy_unrest_penalty(state: GameState, city_id: String) -> int:
	if state == null or city_id.is_empty():
		return 0
	for eff: Dictionary in state.spy_effects:
		if str(eff.get("kind", "")) == "incite_unrest" and str(eff.get("target_city_id", "")) == city_id and int(eff.get("expires_turn", 0)) >= state.turn:
			return -3
	return 0


static func get_intel_reveal_sources(state: GameState, nation_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state == null or nation_id.is_empty():
		return out
	for eff: Dictionary in state.spy_effects:
		if str(eff.get("kind", "")) == "intel_reveal" and str(eff.get("owner_nid", "")) == nation_id and int(eff.get("expires_turn", 0)) >= state.turn:
			var cid: String = str(eff.get("target_city_id", ""))
			if state.cities.has(cid):
				var c: Dictionary = state.cities[cid] as Dictionary
				out.append({"pos": Vector2i(int(c["x"]), int(c["y"])), "sight": 3})
	return out


static func cmd_deploy_spy_mission(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var owner_nid: String = state.get_active_nation_id()
	var target_nid: String = str(cmd.get("target_nation_id", ""))
	var target_cid: String = str(cmd.get("target_city_id", ""))
	var mtype: String = str(cmd.get("mission_type", "intel"))

	if not state.nations.has(owner_nid) or not state.nations.has(target_nid) or owner_nid == target_nid or state.is_raider_nation(target_nid):
		return CommandProcessor._fail("Invalid covert target empire.")
	if not state.has_met(owner_nid, target_nid):
		return CommandProcessor._fail("You must meet an empire before sending Royal Agents.")
	var tn: Dictionary = state.nations[target_nid] as Dictionary
	if bool(tn.get("eliminated", false)):
		return CommandProcessor._fail("Target empire is eliminated.")
	var mdef: Dictionary = get_mission_def(mtype)
	if mdef.is_empty():
		return CommandProcessor._fail("Unknown covert mission type.")

	var cap: int = get_spy_cap(state, ruleset, owner_nid)
	var active_m: Array[Dictionary] = get_nation_active_missions(state, owner_nid)
	if active_m.size() >= cap:
		return CommandProcessor._fail("All Royal Agents (%d/%d) are already deployed." % [active_m.size(), cap])

	# Resolve target city (default to rival capital / first city)
	var rival_cities: Array[Dictionary] = state.get_nation_cities(target_nid)
	if rival_cities.is_empty():
		return CommandProcessor._fail("Target empire has no cities to infiltrate.")
	if target_cid.is_empty() or not state.cities.has(target_cid) or str((state.cities[target_cid] as Dictionary).get("nation_id", "")) != target_nid:
		target_cid = str(rival_cities[0]["id"])
		for rc: Dictionary in rival_cities:
			if bool(rc.get("is_capital", false)):
				target_cid = str(rc["id"])
				break

	var cost: int = int(mdef["cost"])
	var owner_n: Dictionary = state.nations[owner_nid] as Dictionary
	if int(owner_n.get("treasury", 0)) < cost:
		return CommandProcessor._fail("Need %d Gold to fund %s." % [cost, str(mdef["name"])])

	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	owner_n["treasury"] = int(owner_n.get("treasury", 0)) - cost
	if owner_n.has("yield_stockpiles") and owner_n["yield_stockpiles"] is Dictionary:
		(owner_n["yield_stockpiles"] as Dictionary)[curr_yid] = int(owner_n["treasury"])
	var total_t: int = int(mdef["turns"])
	var mid: String = "spy_%d_%s_%d" % [state.turn, owner_nid, state.spy_missions.size() + 1]
	var entry: Dictionary = {
		"id": mid,
		"owner_nid": owner_nid,
		"target_nid": target_nid,
		"target_city_id": target_cid,
		"mission_type": mtype,
		"turns_left": total_t,
		"total_turns": total_t,
		"cost": cost,
	}
	state.spy_missions.append(entry)
	var cname: String = str((state.cities[target_cid] as Dictionary).get("name", "Capital"))
	state.record_turn_event(owner_nid, "espionage", "Royal Agent dispatched to %s: %s (%dT)." % [cname, str(mdef["name"]), total_t])
	return CommandProcessor._ok([{
		"type": "spy_mission_deployed",
		"mission": entry.duplicate(true),
	}])


static func process_spy_missions_for_nation(state: GameState, ruleset: Ruleset, nid: String, events: Array[Dictionary]) -> void:
	# 1. Purge expired effects
	var keep_eff: Array[Dictionary] = []
	for eff: Dictionary in state.spy_effects:
		if int(eff.get("expires_turn", 0)) >= state.turn:
			keep_eff.append(eff)
	state.spy_effects = keep_eff

	# 2. Tick & resolve active missions owned by nid
	var keep_m: Array[Dictionary] = []
	for m: Dictionary in state.spy_missions:
		if str(m.get("owner_nid", "")) != nid:
			keep_m.append(m)
			continue
		var target_cid: String = str(m.get("target_city_id", ""))
		var target_nid: String = str(m.get("target_nid", ""))
		if not state.cities.has(target_cid) or not state.nations.has(target_nid) or bool((state.nations[target_nid] as Dictionary).get("eliminated", false)):
			continue
		var tl: int = int(m.get("turns_left", 1)) - 1
		m["turns_left"] = tl
		if tl > 0:
			keep_m.append(m)
			continue
		_resolve_spy_mission(state, ruleset, m, events)
	state.spy_missions = keep_m


static func _resolve_spy_mission(state: GameState, ruleset: Ruleset, m: Dictionary, events: Array[Dictionary]) -> void:
	var owner_nid: String = str(m["owner_nid"])
	var target_nid: String = str(m["target_nid"])
	var target_cid: String = str(m["target_city_id"])
	var mtype: String = str(m["mission_type"])
	var mdef: Dictionary = get_mission_def(mtype)
	var risk: int = int(mdef.get("risk_pct", 20))
	var roll: int = _det_roll(state.rng_seed, state.turn, str(m["id"]))
	var caught: bool = roll < risk
	var succeeded: bool = roll >= int(risk / 2)

	var city: Dictionary = state.cities[target_cid] as Dictionary
	var cname: String = str(city.get("name", "City"))
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var owner_n: Dictionary = state.nations[owner_nid] as Dictionary
	var target_n: Dictionary = state.nations[target_nid] as Dictionary
	var outcome_s: String = ""

	if succeeded:
		match mtype:
			"intel":
				state.spy_effects.append({
					"kind": "intel_reveal",
					"owner_nid": owner_nid,
					"target_nid": target_nid,
					"target_city_id": target_cid,
					"expires_turn": state.turn + 8,
				})
				outcome_s = "Intel network established in %s (3-hex vision for 8T)!" % cname
			"steal_eureka":
				var my_t: Array = owner_n.get("unlocked_techs", []) as Array
				var my_b: Array = owner_n.get("boosted_techs", []) as Array
				var stolen_tid: String = ""
				for tid_v: Variant in target_n.get("unlocked_techs", []):
					var tid: String = str(tid_v)
					if not my_t.has(tid) and not my_b.has(tid) and ruleset.technologies.has(tid):
						stolen_tid = tid
						break
				if not stolen_tid.is_empty():
					my_b.append(stolen_tid)
					owner_n["boosted_techs"] = my_b
					var tname: String = str(ruleset.get_tech(stolen_tid).get("name", stolen_tid.capitalize()))
					outcome_s = "Stole Eureka blueprints for %s (-40%% cost) from %s!" % [tname, cname]
				else:
					owner_n["science_progress"] = int(owner_n.get("science_progress", 0)) + 35
					outcome_s = "Extracted +35 Science research notes from %s!" % cname
			"sabotage":
				state.spy_effects.append({
					"kind": "sabotage_defenses",
					"owner_nid": owner_nid,
					"target_nid": target_nid,
					"target_city_id": target_cid,
					"expires_turn": state.turn + 4,
				})
				outcome_s = "Sabotaged %s defenses (-25%% DEF & City Artillery disabled for 4T)!" % cname
			"incite_unrest":
				state.spy_effects.append({
					"kind": "incite_unrest",
					"owner_nid": owner_nid,
					"target_nid": target_nid,
					"target_city_id": target_cid,
					"expires_turn": state.turn + 5,
				})
				outcome_s = "Incited civil unrest in %s (-3 Stability for 5T)!" % cname
	else:
		outcome_s = "Covert operation (%s) in %s failed before completion." % [str(mdef.get("name", mtype)), cname]

	if caught:
		state.add_diplomacy_modifier(target_nid, owner_nid, "caught_espionage", "Caught Espionage", -15, state.turn + 15)
		outcome_s += " (Agent spotted: -15 Diplomacy Opinion)"
		var oname: String = state.get_display_nation_name(target_nid, owner_nid)
		state.record_turn_event(target_nid, "espionage", "Counter-intelligence caught %s's spy in %s!" % [oname, cname], cpos)

	state.record_turn_event(owner_nid, "espionage", outcome_s, ccell_or(cpos))
	events.append({
		"type": "spy_mission_resolved",
		"owner_nid": owner_nid,
		"target_nid": target_nid,
		"target_city_id": target_cid,
		"mission_type": mtype,
		"succeeded": succeeded,
		"caught": caught,
		"summary": outcome_s,
	})


static func ccell_or(c: Vector2i) -> Vector2i:
	return c


# ==============================================================================
# 3. COUNCIL OF SOVEREIGNS & TURN 42+ GLOBAL CRISES
# ==============================================================================
static func get_council_voting_power(state: GameState, nation_id: String) -> int:
	if state == null or not state.nations.has(nation_id):
		return 0
	var n: Dictionary = state.nations[nation_id] as Dictionary
	if bool(n.get("eliminated", false)) or state.is_raider_nation(nation_id):
		return 0
	var votes: int = 1
	for cs_v: Variant in state.city_states.values():
		var cs: Dictionary = cs_v as Dictionary
		if not bool(cs.get("annexed", false)) and str(cs.get("suzerain_id", "")) == nation_id:
			votes += 1
	if int(n.get("golden_age_turns", 0)) > 0:
		votes += 1
	return votes


static func ensure_council_initialized(state: GameState) -> void:
	if state.world_council.is_empty():
		state.world_council = {
			"next_session_turn": 26,
			"session_num": 0,
			"active_vote": {},
			"active_decree": {},
			"history": [],
			"crisis_triggered": false,
		}


static func open_council_session(state: GameState, events: Array[Dictionary]) -> void:
	ensure_council_initialized(state)
	var sess_num: int = int(state.world_council.get("session_num", 0))
	var res_idx: int = (abs(state.rng_seed) + sess_num) % COUNCIL_RESOLUTIONS.size()
	var rdef: Dictionary = (COUNCIL_RESOLUTIONS[res_idx] as Dictionary).duplicate(true)
	var vote_obj: Dictionary = {
		"id": str(rdef["id"]),
		"session": sess_num + 1,
		"title": str(rdef["title"]),
		"desc": str(rdef["desc"]),
		"options": (rdef["options"] as Array).duplicate(true),
		"votes": {},
		"votes_weight": {},
		"deadline_turn": state.turn + 2,
	}
	state.world_council["session_num"] = sess_num + 1
	state.world_council["active_vote"] = vote_obj
	state.world_council["next_session_turn"] = state.turn + 16
	state.record_turn_event("global", "council", "Council of Sovereigns Convened: %s — cast your votes in World & Rivals → Council!" % str(rdef["title"]))
	events.append({"type": "council_session_opened", "title": str(rdef["title"]), "session": sess_num + 1})


static func cmd_cast_council_vote(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	ensure_council_initialized(state)
	var voter_nid: String = str(cmd.get("nation_id", state.get_active_nation_id()))
	var opt_id: String = str(cmd.get("option_id", ""))
	var av: Dictionary = state.world_council.get("active_vote", {}) as Dictionary
	if av.is_empty():
		return CommandProcessor._fail("No Council of Sovereigns session is currently open.")
	var weight: int = get_council_voting_power(state, voter_nid)
	if weight <= 0:
		return CommandProcessor._fail("Nation is not eligible to vote.")

	var valid_opt: bool = false
	for ov: Variant in av.get("options", []):
		if str((ov as Dictionary).get("id", "")) == opt_id:
			valid_opt = true
			break
	if not valid_opt:
		return CommandProcessor._fail("Invalid council resolution option.")

	var votes_d: Dictionary = av.get("votes", {}) as Dictionary
	var weights_d: Dictionary = av.get("votes_weight", {}) as Dictionary
	votes_d[voter_nid] = opt_id
	weights_d[voter_nid] = weight
	av["votes"] = votes_d
	av["votes_weight"] = weights_d
	state.world_council["active_vote"] = av

	var events: Array[Dictionary] = [{
		"type": "council_vote_cast",
		"nation_id": voter_nid,
		"option_id": opt_id,
		"weight": weight,
	}]

	# Check if all living major civs have cast their ballots -> resolve immediately!
	var all_voted: bool = true
	for nid: String in state.nation_order:
		if state.is_raider_nation(nid):
			continue
		if not bool((state.nations[nid] as Dictionary).get("eliminated", false)) and not votes_d.has(nid):
			all_voted = false
			break
	if all_voted:
		_resolve_council_vote(state, ruleset, events)
	return CommandProcessor._ok(events)


static func choose_ai_council_vote(state: GameState, ruleset: Ruleset, nid: String) -> String:
	var av: Dictionary = state.world_council.get("active_vote", {}) as Dictionary
	var opts: Array = av.get("options", []) as Array
	if opts.is_empty():
		return ""
	var focus: String = AIController.choose_victory_focus(state, ruleset, nid)
	for ov: Variant in opts:
		var od: Dictionary = ov as Dictionary
		if str(od.get("focus", "")) == focus:
			return str(od["id"])
	return str((opts[0] as Dictionary)["id"])


static func _resolve_council_vote(state: GameState, ruleset: Ruleset, events: Array[Dictionary]) -> void:
	var av: Dictionary = state.world_council.get("active_vote", {}) as Dictionary
	if av.is_empty():
		return
	var votes_d: Dictionary = av.get("votes", {}) as Dictionary
	var weights_d: Dictionary = av.get("votes_weight", {}) as Dictionary

	# Auto-fill any unvoted AI ballots at deadline
	for nid: String in state.nation_order:
		if state.is_raider_nation(nid):
			continue
		var n: Dictionary = state.nations[nid] as Dictionary
		if bool(n.get("eliminated", false)) or votes_d.has(nid):
			continue
		if bool(n.get("is_ai", false)):
			var pick: String = choose_ai_council_vote(state, ruleset, nid)
			if not pick.is_empty():
				votes_d[nid] = pick
				weights_d[nid] = get_council_voting_power(state, nid)

	var tally: Dictionary = {}
	for ov: Variant in av.get("options", []):
		tally[str((ov as Dictionary)["id"])] = 0
	for vid_v: Variant in votes_d.keys():
		var oid: String = str(votes_d[vid_v])
		var wv: int = int(weights_d.get(vid_v, 1))
		tally[oid] = int(tally.get(oid, 0)) + wv

	var win_opt: Dictionary = (av.get("options", []) as Array)[0] as Dictionary
	var best_v: int = -1
	for ov: Variant in av.get("options", []):
		var od: Dictionary = ov as Dictionary
		var tv: int = int(tally.get(str(od["id"]), 0))
		if tv > best_v:
			best_v = tv
			win_opt = od

	var decree: Dictionary = {
		"id": str(av["id"]),
		"option_id": str(win_opt["id"]),
		"title": str(win_opt["label"]),
		"summary": str(win_opt["summary"]),
		"expires_turn": state.turn + 12,
		"modifiers": (win_opt.get("modifiers", {}) as Dictionary).duplicate(true),
		"winning_votes": best_v,
	}
	state.world_council["active_decree"] = decree
	state.world_council["active_vote"] = {}
	var hist: Array = state.world_council.get("history", []) as Array
	hist.append({"turn": state.turn, "title": str(decree["title"]), "summary": str(decree["summary"]), "votes": best_v})
	state.world_council["history"] = hist
	state.record_turn_event("global", "council", "Council Decree Passed (%d votes): %s — %s" % [best_v, str(decree["title"]), str(decree["summary"])])
	events.append({"type": "council_decree_passed", "decree": decree.duplicate(true)})


static func process_world_council_and_crisis(state: GameState, ruleset: Ruleset, events: Array[Dictionary]) -> void:
	ensure_council_initialized(state)
	# Count living non-raider civs
	var living: int = 0
	for nid: String in state.nation_order:
		if not state.is_raider_nation(nid) and not bool((state.nations[nid] as Dictionary).get("eliminated", false)):
			living += 1
	if living < 2:
		return

	# Expire active decree
	var ad: Dictionary = state.world_council.get("active_decree", {}) as Dictionary
	if not ad.is_empty() and int(ad.get("expires_turn", 0)) < state.turn:
		state.world_council["active_decree"] = {}

	# Check active council vote deadline or open next session
	var av: Dictionary = state.world_council.get("active_vote", {}) as Dictionary
	if not av.is_empty():
		if state.turn >= int(av.get("deadline_turn", 0)):
			_resolve_council_vote(state, ruleset, events)
	elif state.turn >= int(state.world_council.get("next_session_turn", 26)):
		open_council_session(state, events)

	# Expire or trigger Global Crisis (Turn 42+, once per campaign)
	var crisis_min_turn: int = 20 if state.scenario_id == "twilight_empires" else 42
	if not state.active_crisis.is_empty() and int(state.active_crisis.get("expires_turn", 0)) < state.turn:
		var old_title: String = str(state.active_crisis.get("title", "Global Crisis"))
		state.active_crisis = {}
		state.record_turn_event("global", "crisis", "%s has subsided across the realm." % old_title)
	elif state.active_crisis.is_empty() and not bool(state.world_council.get("crisis_triggered", false)) and state.turn >= crisis_min_turn:
		trigger_global_crisis(state, ruleset, events)


static func trigger_global_crisis(state: GameState, ruleset: Ruleset, events: Array[Dictionary], force_crisis_id: String = "") -> void:
	ensure_council_initialized(state)
	var cdef: Dictionary = GLOBAL_CRISES[abs(state.rng_seed + state.turn * 7) % GLOBAL_CRISES.size()]
	if not force_crisis_id.is_empty():
		for gc: Dictionary in GLOBAL_CRISES:
			if str(gc["id"]) == force_crisis_id:
				cdef = gc
				break
	var dur: int = int(cdef.get("duration", 10))
	state.active_crisis = {
		"id": str(cdef["id"]),
		"title": str(cdef["title"]),
		"desc": str(cdef["desc"]),
		"start_turn": state.turn,
		"expires_turn": state.turn + dur,
		"modifiers": (cdef.get("modifiers", {}) as Dictionary).duplicate(true),
	}
	state.world_council["crisis_triggered"] = true
	# Crimson Raider Horde spawns 2 frontier raider units if raiders are enabled
	if str(cdef["id"]) == "crimson_horde" and state.enable_raiders and state.nations.has("__raiders__"):
		var spawned: int = 0
		for tile: Dictionary in state.tiles:
			if spawned >= 2:
				break
			var cell: Vector2i = Vector2i(int(tile["x"]), int(tile["y"]))
			if not str(tile.get("owner_nation_id", "")).is_empty():
				continue
			var tdef: Dictionary = ruleset.get_terrain(str(tile.get("terrain", "")))
			if bool(tdef.get("passable", true)) and str(tdef.get("domain", "land")) == "land" and state.get_units_at(cell).is_empty() and state.get_city_at(cell).is_empty():
				var utype: String = TurnProcessor._pick_raider_unit_for_turn(state, ruleset, ruleset.config.get("raiders", {}) as Dictionary, "land")
				if not utype.is_empty():
					CommandProcessor.spawn_unit_instance(state, ruleset, "__raiders__", utype, cell, 15)
					spawned += 1
	state.record_turn_event("global", "crisis", "GLOBAL CRISIS: %s — %s" % [str(cdef["title"]), str(cdef["desc"])])
	events.append({"type": "global_crisis_started", "crisis": state.active_crisis.duplicate(true)})


static func get_active_global_yield_modifiers(state: GameState, ruleset: Ruleset) -> Dictionary:
	## Returns role-mapped yield percentage deltas {"science": int, "production": int, "gold": int, "food": int, "culture": int}.
	var out: Dictionary = {}
	if state == null or ruleset == null:
		return out
	var sources: Array[Dictionary] = []
	var ad: Dictionary = state.world_council.get("active_decree", {}) as Dictionary
	if not ad.is_empty() and int(ad.get("expires_turn", 0)) >= state.turn:
		sources.append(ad.get("modifiers", {}) as Dictionary)
	if not state.active_crisis.is_empty() and int(state.active_crisis.get("expires_turn", 0)) >= state.turn:
		sources.append(state.active_crisis.get("modifiers", {}) as Dictionary)
	if sources.is_empty():
		return out
	var role_to_yid: Dictionary = {
		"food": ruleset.get_yield_id_for_role("growth", "food"),
		"production": ruleset.get_yield_id_for_role("production", "production"),
		"gold": ruleset.get_yield_id_for_role("currency", "gold"),
		"science": ruleset.get_yield_id_for_role("research", "science"),
		"culture": ruleset.get_yield_id_for_role("expansion", "culture"),
	}
	for mod_d: Dictionary in sources:
		for k_v: Variant in mod_d.keys():
			var rk: String = str(k_v)
			var yid: String = str(role_to_yid.get(rk, rk))
			out[yid] = int(out.get(yid, 0)) + int(mod_d[k_v])
	return out


# ==============================================================================
# 4. COMPACT CAMPAIGN TURN HISTORY & RLE BORDER TIMELAPSE
# ==============================================================================
static func encode_owner_rle(state: GameState) -> Array:
	var idx_map: Dictionary = {}
	for i: int in range(state.nation_order.size()):
		idx_map[state.nation_order[i]] = i
	var runs: Array = []
	var cur_val: int = -999
	var cur_len: int = 0
	for tile: Dictionary in state.tiles:
		var own: String = str(tile.get("owner_nation_id", ""))
		var oi: int = int(idx_map.get(own, -1)) if not own.is_empty() else -1
		if oi == cur_val:
			cur_len += 1
		else:
			if cur_len > 0:
				runs.append([cur_val, cur_len])
			cur_val = oi
			cur_len = 1
	if cur_len > 0:
		runs.append([cur_val, cur_len])
	return runs


static func decode_owner_rle(runs: Array, total_tiles: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(maxi(0, total_tiles))
	out.fill(-1)
	var pos: int = 0
	for r_v: Variant in runs:
		if not (r_v is Array):
			continue
		var pair: Array = r_v as Array
		if pair.size() < 2:
			continue
		var val: int = int(pair[0])
		var cnt: int = int(pair[1])
		for _i: int in range(cnt):
			if pos >= out.size():
				return out
			out[pos] = val
			pos += 1
	return out


static func record_turn_history_snapshot(state: GameState, ruleset: Ruleset, force_rle: bool = false) -> void:
	if state == null or ruleset == null or state.nation_order.is_empty():
		return
	# Avoid duplicate entries for the same turn unless overwriting with force_rle (victory turn)
	var replace_idx: int = -1
	if not state.turn_history.is_empty():
		var last: Dictionary = state.turn_history[state.turn_history.size() - 1]
		if int(last.get("turn", -1)) == state.turn:
			if not force_rle:
				return
			replace_idx = state.turn_history.size() - 1

	var sci_yid: String = ruleset.get_yield_id_for_role("research", "science")
	var cul_yid: String = ruleset.get_yield_id_for_role("expansion", "culture")
	var tile_counts: Dictionary = {}
	for tile: Dictionary in state.tiles:
		var own: String = str(tile.get("owner_nation_id", ""))
		if not own.is_empty():
			tile_counts[own] = int(tile_counts.get(own, 0)) + 1

	var nat_stats: Dictionary = {}
	for nid: String in state.nation_order:
		if state.is_raider_nation(nid):
			continue
		var n: Dictionary = state.nations.get(nid, {}) as Dictionary
		var sci_rate: int = 0
		var cul_rate: int = 0
		var cities: Array[Dictionary] = state.get_nation_cities(nid)
		var nat_ab_h: Array = CommandProcessor.collect_nation_abilities(state, ruleset, nid) if not cities.is_empty() else []
		var acc_res_h: Dictionary = CommandProcessor.get_nation_accessible_resources(state, ruleset, nid) if not cities.is_empty() else {}
		for c: Dictionary in cities:
			var cy: Dictionary = CityProcessor.compute_city_yields(state, ruleset, c, nat_ab_h, acc_res_h)
			sci_rate += int(cy.get(sci_yid, 0))
			cul_rate += int(cy.get(cul_yid, 0))
		var mil: int = 0
		for u: Dictionary in state.get_nation_units(nid):
			var udef: Dictionary = ruleset.get_unit(str(u.get("type_id", "")))
			mil += maxi(int(udef.get("strength", 0)), int(udef.get("ranged_strength", 0)))
		nat_stats[nid] = {
			"s": CommandProcessor.compute_nation_score(state, nid),
			"m": mil,
			"sci": sci_rate,
			"cul": cul_rate,
			"c": cities.size(),
			"t": int(tile_counts.get(nid, 0)),
			"elim": bool(n.get("eliminated", false)),
		}

	var entry: Dictionary = {
		"turn": state.turn,
		"nations": nat_stats,
	}
	if force_rle or state.turn == 1 or (state.turn % 2) == 0:
		entry["owner_rle"] = encode_owner_rle(state)

	if replace_idx >= 0:
		state.turn_history[replace_idx] = entry
	else:
		state.turn_history.append(entry)
