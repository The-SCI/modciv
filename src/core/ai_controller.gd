class_name AIController
extends RefCounted
## Fair, Fog-Honest, Role-Driven AI Controller that works across ANY total-conversion ruleset.
## Strictly reads world perception through state.create_visible_snapshot_for_ai(nid) so hidden
## unexplored tiles and unseen enemy units NEVER influence AI decisions.


static func play_turn(state: GameState, ruleset: Ruleset) -> Array[Dictionary]:
	var all_events: Array[Dictionary] = []
	var nid: String = state.get_active_nation_id()
	if nid.is_empty() or not state.winner_nation_id.is_empty():
		return all_events

	var nation: Dictionary = state.nations[nid] as Dictionary
	if not bool(nation.get("is_ai", false)):
		return all_events

	var skill: String = state.ai_skill # "novice" | "standard" | "tactical"
	var vis: GameState = state.create_visible_snapshot_for_ai(nid)

	# 0. Resolve pending Narrative Era Dilemma (W4.2)
	var pend_dilemma: Dictionary = CommandProcessor.get_pending_dilemma(state, ruleset, nid)
	if not pend_dilemma.is_empty():
		var best_ci: int = _pick_dilemma_choice(state, ruleset, nid, pend_dilemma)
		var dres: Dictionary = CommandProcessor.execute(state, ruleset, {
			"type": "choose_dilemma",
			"choice_index": best_ci,
		})
		if bool(dres.get("ok", false)):
			all_events.append_array(dres.get("events", []))

	# 1. Pick research if idle (prioritizing embarkation tech on coastal/archipelago worlds)
	if str(nation.get("current_tech_id", "")).is_empty():
		var best_tech: String = _pick_available_tech(state, ruleset, nation, skill)
		if not best_tech.is_empty():
			var res: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "set_research",
				"tech_id": best_tech,
			})
			all_events.append_array(res.get("events", []))

	# 2. Adopt policy if affordable
	var affordable_policy: String = _pick_affordable_policy(state, ruleset, nation)
	if not affordable_policy.is_empty():
		var pol_res: Dictionary = CommandProcessor.execute(state, ruleset, {
			"type": "adopt_policy",
			"policy_id": affordable_policy,
		})
		if bool(pol_res["ok"]):
			all_events.append_array(pol_res["events"])

	# 3. Sensible diplomacy evaluation (respects Truces & Loyal Alliances! Explorer still responds diplomatically!)
	_evaluate_diplomacy(state, vis, ruleset, nid, all_events, skill == "novice")

	# 3b. Establish fog-honest Trade Routes up to nation capacity
	_manage_trade_routes(state, vis, ruleset, nid, all_events)

	# 3c. Contest discovered City-States (Explorer engages lightly when flush with treasury!)
	_manage_city_states(state, vis, ruleset, nid, all_events, skill == "novice")

	# 4. City bombardments against visible hostile units (supports multi-volley Artillery Batteries & Range-3 Bastions!)
	for city: Dictionary in state.get_nation_cities(nid):
		var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
		for _volley_i: int in range(3):
			var cstats: Dictionary = CommandProcessor.get_city_combat_stats(state, ruleset, city)
			if int(cstats["ranged_strength"]) <= 0 or int(cstats.get("attacks_remaining", 0)) <= 0:
				break
			var best_target_id: String = ""
			var best_hp: int = 999999
			for cell: Vector2i in HexMath.get_spiral(cpos, int(cstats["attack_range"]), vis.map_width, vis.map_height, vis.wrap_x, vis.wrap_y):
				for enemy: Dictionary in vis.get_enemy_units_at(cell, nid):
					if not state.units.has(str(enemy["id"])):
						continue
					if state.are_at_war(nid, str(enemy["nation_id"])):
						var live_hp: int = int((state.units[str(enemy["id"])] as Dictionary).get("hp", 999))
						if live_hp < best_hp:
							best_hp = live_hp
							best_target_id = str(enemy["id"])
			if best_target_id.is_empty():
				break
			var bres: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "city_bombard",
				"city_id": str(city["id"]),
				"defender_id": best_target_id,
			})
			if bool(bres["ok"]):
				all_events.append_array(bres["events"])
			else:
				break

	# 5. Act with units in W4.5 Siege-First tactical order (refreshing fog-honest vis snapshot after each move!)
	var unit_ids: Array[String] = []
	for u: Dictionary in state.get_nation_units(nid):
		unit_ids.append(str(u["id"]))
	unit_ids = sort_unit_ids_tactical(state, ruleset, unit_ids)

	var last_vis_ev_cnt: int = all_events.size()
	for uid: String in unit_ids:
		if not state.units.has(uid) or not state.winner_nation_id.is_empty():
			continue
		if all_events.size() != last_vis_ev_cnt:
			vis = state.create_visible_snapshot_for_ai(nid)
			last_vis_ev_cnt = all_events.size()
		var unit: Dictionary = state.units[uid] as Dictionary
		var udef: Dictionary = ruleset.get_unit(str(unit["type_id"]))
		var abilities: Array = CommandProcessor.collect_unit_abilities(state, ruleset, unit)

		# Great Hero unique power trigger (v0.3.5)
		if bool(unit.get("is_hero", false)) and int(unit.get("hero_power_cd", 0)) <= 0 and int(unit.get("hero_power_charges", -1)) != 0 and not bool(unit.get("acted_this_turn", false)):
			var hp_res: Dictionary = CommandProcessor.execute(state, ruleset, {"type": "use_hero_power", "unit_id": uid})
			if bool(hp_res.get("ok", false)):
				all_events.append_array(hp_res.get("events", []))
				if not state.units.has(uid):
					continue

		# Auto-promote if ready
		var promo_id: String = _pick_available_promotion(ruleset, unit)
		if not promo_id.is_empty():
			var pr_res: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "choose_promotion",
				"unit_id": uid,
				"promotion_id": promo_id,
			})
			if bool(pr_res["ok"]):
				all_events.append_array(pr_res["events"])

		# Upgrade veteran/obsolete unit if affordable (even Explorer upgrades once flush so armies stay lively!)
		var upg_buf: int = 45 if skill == "novice" else 20
		var up_info: Dictionary = CommandProcessor.get_unit_upgrade_info(state, ruleset, unit)
		if bool(up_info.get("ok", false)) and int(nation["treasury"]) >= int(up_info["gold_cost"]) + upg_buf:
			var up_res: Dictionary = CommandProcessor.execute(state, ruleset, {"type": "upgrade_unit", "unit_id": uid})
			if bool(up_res["ok"]):
				all_events.append_array(up_res["events"])
				continue

		# Settler logic: city-site fertility scoring on visible tiles
		if AbilitiesDSL.has_flag(abilities, "can_found_city"):
			_run_settler_ai(state, vis, ruleset, unit, skill, all_events)
			continue

		# Builder logic: prioritize improving resources & owned city tiles
		if AbilitiesDSL.has_flag(abilities, "can_build_improvements"):
			_run_builder_ai(state, vis, ruleset, nation, unit, all_events)
			continue

		# Combat units: tactical preview, wounded retreat, focus fire, raider clearing, naval/embarked advances
		if int(udef.get("strength", 0)) > 0 or int(udef.get("ranged_strength", 0)) > 0:
			_run_combat_ai(state, vis, ruleset, unit, skill, all_events)

	# 6. Assign city production with combined-arms, naval escort & Wonder awareness
	for city: Dictionary in state.get_nation_cities(nid):
		if bool(city.get("is_puppet", false)):
			continue
		if (city.get("current_production", {}) as Dictionary).is_empty():
			var choice: Dictionary = _pick_city_production(state, ruleset, nation, city, skill)
			if not choice.is_empty():
				var pres: Dictionary = CommandProcessor.execute(state, ruleset, {
					"type": "set_city_production",
					"city_id": str(city["id"]),
					"item_type": str(choice["item_type"]),
					"item_id": str(choice["item_id"]),
				})
				if bool(pres["ok"]):
					all_events.append_array(pres["events"])

	if state.winner_nation_id.is_empty():
		var end_res: Dictionary = CommandProcessor.execute(state, ruleset, {"type": "end_turn"})
		all_events.append_array(end_res.get("events", []))
	return all_events


static func _manage_trade_routes(state: GameState, vis: GameState, ruleset: Ruleset, nid: String, events: Array[Dictionary]) -> void:
	## Establishes high-value International or Domestic trade routes using ONLY explored cities from vis!
	var cap: int = CommandProcessor.get_nation_trade_route_cap(state, ruleset, nid)
	var existing_pairs: Dictionary = {}
	var active_count: int = 0
	for tr: Dictionary in state.trade_routes:
		if str(tr.get("owner_nation_id", "")) == nid:
			active_count += 1
			existing_pairs["%s>%s" % [str(tr.get("from_city_id", "")), str(tr.get("to_city_id", ""))]] = true
	if active_count >= cap:
		return

	var my_cities: Array[Dictionary] = vis.get_nation_cities(nid)
	if my_cities.is_empty():
		return

	var yids: Array[String] = ruleset.get_yield_ids()
	while active_count < cap:
		var best_from: String = ""
		var best_to: String = ""
		var best_score: float = -1.0
		for fc: Dictionary in my_cities:
			var fcid: String = str(fc["id"])
			for tc_v: Variant in vis.cities.values():
				var tc: Dictionary = tc_v as Dictionary
				var tcid: String = str(tc["id"])
				if fcid == tcid or existing_pairs.has("%s>%s" % [fcid, tcid]):
					continue
				var tnid: String = str(tc["nation_id"])
				if vis.is_raider_nation(tnid):
					continue
				if tnid != nid and state.are_at_war(nid, tnid):
					continue
				var calc: Dictionary = CommandProcessor.compute_trade_route_yields(vis, ruleset, fc, tc)
				var sy: Dictionary = calc.get("sender_yields", {}) as Dictionary
				var sc: float = 4.0 if str(calc.get("kind", "")) == "international" else 0.0
				for yk: String in yids:
					sc += float(int(sy.get(yk, 0))) * 1.5
				if sc > best_score:
					best_score = sc
					best_from = fcid
					best_to = tcid
		if best_from.is_empty() or best_to.is_empty():
			break
		var rres: Dictionary = CommandProcessor.execute(state, ruleset, {
			"type": "establish_trade_route",
			"from_city_id": best_from,
			"to_city_id": best_to,
		})
		if bool(rres.get("ok", false)):
			events.append_array(rres.get("events", []))
			existing_pairs["%s>%s" % [best_from, best_to]] = true
			active_count += 1
		else:
			break


static func sort_unit_ids_tactical(state: GameState, ruleset: Ruleset, unit_ids: Array[String]) -> Array[String]:
	## W4.5 Siege-First Tactical Ordering: Siege (0) -> Ranged (1) -> Naval (2) -> Melee/Cav (3) -> Civilian/Recon (4).
	var sorted: Array[String] = unit_ids.duplicate()
	sorted.sort_custom(func(a_id: String, b_id: String) -> bool:
		var pa: int = _unit_tactical_priority(state, ruleset, a_id)
		var pb: int = _unit_tactical_priority(state, ruleset, b_id)
		if pa != pb:
			return pa < pb
		return a_id < b_id
	)
	return sorted


static func _unit_tactical_priority(state: GameState, ruleset: Ruleset, uid: String) -> int:
	if not state.units.has(uid):
		return 5
	var u: Dictionary = state.units[uid] as Dictionary
	var udef: Dictionary = ruleset.get_unit(str(u.get("type_id", "")))
	if str(udef.get("role", "combat")) == "civilian":
		return 4
	var cc: String = CombatResolver.get_unit_combat_class(ruleset, u)
	if cc == "siege":
		return 0
	if cc == "ranged" or (str(udef.get("domain", "land")) == "land" and int(udef.get("ranged_strength", 0)) > 0 and int(udef.get("attack_range", 1)) > 1):
		return 1
	if str(udef.get("domain", "land")) == "naval" or cc == "naval":
		return 2
	if cc == "recon":
		return 4
	return 3


static func detect_runaway_leader(state: GameState, ruleset: Ruleset) -> String:
	return CommandProcessor.detect_runaway_leader(state, ruleset)


static func _manage_city_states(state: GameState, vis: GameState, ruleset: Ruleset, nid: String, events: Array[Dictionary], is_novice: bool = false) -> void:
	## W4.3 + v0.3.5 Fog-Honest City-State Diplomacy: AI gifts discovered City-States for Suzerain bonuses
	## and peacefully annexes them upon reaching 100 Influence (Explorer engages lightly when flush).
	if not state.is_mechanic_enabled("city_states", ruleset, true):
		return
	if vis.city_states.is_empty():
		return
	var nation: Dictionary = state.nations[nid] as Dictionary
	var arch: String = str(ruleset.get_nation(nid).get("personality_archetype", ""))
	var annex_req: int = int(ruleset.config.get("city_state_annex_threshold", 100))

	# 1. Peacefully annex any met City-State where AI is already Suzerain with >=100 Influence
	var cs_ids: Array[String] = []
	for k: Variant in vis.city_states.keys():
		cs_ids.append(str(k))
	cs_ids.sort()
	for cs_id: String in cs_ids:
		var cs: Dictionary = vis.city_states[cs_id] as Dictionary
		if bool(cs.get("annexed", false)):
			continue
		var my_inf: int = int((cs.get("influence", {}) as Dictionary).get(nid, 0))
		if str(cs.get("suzerain_id", "")) == nid and my_inf >= annex_req:
			var ares: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "city_state_annex",
				"city_state_id": cs_id,
			})
			if bool(ares.get("ok", false)):
				events.append_array(ares.get("events", []))
				return

	# 2. Contest a discovered City-State when AI holds a healthy Gold surplus (max 1 gift per turn)
	var treasury: int = int(nation.get("treasury", 0))
	var gold_buf: int = 160 if is_novice else 80
	var best_cs_id: String = ""
	var best_score: int = -999
	for cs_id: String in cs_ids:
		var cs: Dictionary = vis.city_states[cs_id] as Dictionary
		if bool(cs.get("annexed", false)):
			continue
		var cs_cost: int = int(CommandProcessor.get_city_state_gift_terms(ruleset, cs)["cost"])
		if treasury < cs_cost + gold_buf:
			continue
		var my_inf: int = int((cs.get("influence", {}) as Dictionary).get(nid, 0))
		var suz_id: String = str(cs.get("suzerain_id", ""))
		if suz_id == nid and (my_inf >= annex_req or treasury < cs_cost + gold_buf + 50):
			continue
		var sc: int = my_inf + (20 if suz_id.is_empty() else 10)
		var ctype: String = str(cs.get("cs_type", ""))
		if (arch == "trader" and ctype == "mercantile") or (arch == "inventor" and ctype == "scholarly") or (arch == "conqueror" and ctype == "militaristic") or (arch == "explorer" and ctype == "maritime"):
			sc += 25
		if sc > best_score:
			best_score = sc
			best_cs_id = cs_id
	if not best_cs_id.is_empty():
		var gres: Dictionary = CommandProcessor.execute(state, ruleset, {
			"type": "city_state_gift",
			"city_state_id": best_cs_id,
		})
		if bool(gres.get("ok", false)):
			events.append_array(gres.get("events", []))


static func _evaluate_diplomacy(state: GameState, vis: GameState, ruleset: Ruleset, nid: String, events: Array[Dictionary], is_novice: bool = false) -> void:
	## Fair diplomacy with Living Leader Agendas: loyal allies NEVER betray solely for score;
	## respects active truces; forms Anti-Runaway Coalitions & Defensive Pacts;
	## Explorer (is_novice) signs friendly pacts & only declares war if deeply provoked (op <= -35) after T22.
	var nation: Dictionary = state.nations[nid] as Dictionary
	if not str(nation.get("vassal_of", "")).is_empty():
		return
	var arch: String = str(ruleset.get_nation(nid).get("personality_archetype", ""))
	var my_power: float = CommandProcessor._compute_military_power(state, ruleset, nid)
	var raw_runaway: String = detect_runaway_leader(state, ruleset)
	var runaway_nid: String = raw_runaway if (not raw_runaway.is_empty() and raw_runaway != nid and state.has_met(nid, raw_runaway)) else ""
	var declared_war_this_turn: bool = false

	for other: String in state.nation_order:
		if other == nid or state.is_raider_nation(other) or bool((state.nations[other] as Dictionary).get("eliminated", false)):
			continue

		# W4.5 Anti-Runaway Coalition: make peace with fellow non-leaders if distracted by a side war
		if not is_novice and not runaway_nid.is_empty() and other != runaway_nid and state.are_at_war(nid, other) and state.has_met(nid, other):
			var pres: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "set_diplomacy",
				"target_nation_id": other,
				"status": "peace",
			})
			if bool(pres.get("ok", false)):
				events.append_array(pres.get("events", []))
			continue

		if state.are_allied(nid, other) or state.is_truce_active(nid, other):
			continue
		if state.are_at_war(nid, other):
			continue

		# Must have met or visibly encountered the rival (fog-honest!)
		var seen_other: bool = state.has_met(nid, other)
		if not seen_other:
			for c: Dictionary in vis.get_nation_cities(other):
				seen_other = true
				break
		if not seen_other:
			for u: Dictionary in vis.get_nation_units(other):
				seen_other = true
				break
		if not seen_other:
			continue

		var op: int = int(state.get_diplomacy_opinion(nid, other, ruleset).get("score", 0))

		# W4.5 Anti-Runaway Coalition Defensive Pact with fellow non-leader rivals
		if not runaway_nid.is_empty() and other != runaway_nid and op >= -25 and not state.has_treaty("defensive_pact", nid, other):
			var dp_res: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "diplomacy_treaty",
				"treaty": "defensive_pact",
				"target_nation_id": other,
			})
			if bool(dp_res.get("ok", false)):
				events.append_array(dp_res.get("events", []))
		elif runaway_nid.is_empty() and op >= (8 if arch == "defender" else 15) and not state.has_treaty("defensive_pact", nid, other):
			var dp_res2: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "diplomacy_treaty",
				"treaty": "defensive_pact",
				"target_nation_id": other,
			})
			if bool(dp_res2.get("ok", false)):
				events.append_array(dp_res2.get("events", []))

		if op >= 0 and state.closed_borders_enabled and not state.has_treaty("open_borders", nid, other):
			var ob_res: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "diplomacy_treaty",
				"treaty": "open_borders",
				"target_nation_id": other,
			})
			if bool(ob_res["ok"]):
				events.append_array(ob_res.get("events", []))
		if op >= 10 and int(nation.get("treasury", 0)) >= 80 and not state.has_treaty("research_pact", nid, other):
			var other_n: Dictionary = state.nations[other] as Dictionary
			if int(other_n.get("treasury", 0)) >= 60:
				var rp_res: Dictionary = CommandProcessor.execute(state, ruleset, {
					"type": "diplomacy_treaty",
					"treaty": "research_pact",
					"target_nation_id": other,
				})
				if bool(rp_res["ok"]):
					events.append_array(rp_res.get("events", []))

		var war_op_thresh: int = -12 if arch == "conqueror" else (-30 if arch == "statesman" else -20)
		var min_war_pow: float = 22.0 if arch == "conqueror" else 28.0
		if is_novice:
			war_op_thresh = -35
			min_war_pow = 36.0
		var coalition_war: bool = (not is_novice and other == runaway_nid and my_power >= 20.0 and op <= 25)
		var can_declare_now: bool = (not is_novice or state.turn >= 22)
		if can_declare_now and not declared_war_this_turn and ((op <= war_op_thresh and my_power >= min_war_pow) or coalition_war):
			var wres: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "set_diplomacy",
				"target_nation_id": other,
				"status": "war",
			})
			if bool(wres["ok"]):
				events.append_array(wres["events"])
				declared_war_this_turn = true


static func _run_settler_ai(state: GameState, vis: GameState, ruleset: Ruleset, unit: Dictionary, skill: String, events: Array[Dictionary]) -> void:
	var uid: String = str(unit["id"])
	var curr_pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var curr_score: float = _score_city_site(vis, ruleset, curr_pos)

	if skill != "novice":
		var reachable: Dictionary = HexPathfinder.get_reachable_tiles(vis, ruleset, unit)
		var best_cell: Vector2i = curr_pos
		var best_score: float = curr_score
		for cell_var: Variant in reachable.keys():
			var cell: Vector2i = cell_var as Vector2i
			var sc: float = _score_city_site(vis, ruleset, cell)
			if sc > best_score + 4.0:
				best_score = sc
				best_cell = cell
		if best_cell != curr_pos:
			var mres: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "move_unit",
				"unit_id": uid,
				"x": best_cell.x,
				"y": best_cell.y,
			})
			if bool(mres["ok"]):
				events.append_array(mres["events"])

	if state.units.has(uid):
		var found_res: Dictionary = CommandProcessor.execute(state, ruleset, {"type": "found_city", "unit_id": uid})
		if bool(found_res["ok"]):
			events.append_array(found_res["events"])
			return
		_move_towards_best_reachable(state, vis, ruleset, unit, events, false, Vector2i(-1, -1))
		if state.units.has(uid):
			var retry: Dictionary = CommandProcessor.execute(state, ruleset, {"type": "found_city", "unit_id": uid})
			if bool(retry["ok"]):
				events.append_array(retry["events"])


static func _score_city_site(vis: GameState, ruleset: Ruleset, cell: Vector2i) -> float:
	var tile: Dictionary = vis.get_tile(cell)
	var tid: String = str(tile.get("terrain", ""))
	if tid.is_empty():
		return -999.0
	var tdef: Dictionary = ruleset.get_terrain(tid)
	if not bool(tdef.get("settleable", str(tdef.get("domain", "land")) == "land" and bool(tdef.get("passable", true)))):
		return -999.0
	var min_dist: int = int(ruleset.config.get("min_city_distance", 3))
	for c_var: Variant in vis.cities.values():
		var c: Dictionary = c_var as Dictionary
		if HexMath.hex_distance_map(cell, Vector2i(int(c["x"]), int(c["y"])), vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y) < min_dist:
			return -999.0
	var yids: Array[String] = ruleset.get_yield_ids()
	var score: float = 0.0
	if vis.tile_has_fresh_water(cell, ruleset):
		score += 8.0
	for sc_cell: Vector2i in HexMath.get_spiral(cell, 1, vis.map_width, vis.map_height, vis.wrap_x, vis.wrap_y):
		var t: Dictionary = vis.get_tile(sc_cell)
		if str(t.get("terrain", "")).is_empty():
			continue
		var ty: Dictionary = CommandProcessor.compute_tile_yields(ruleset, t)
		for yk: String in yids:
			score += float(int(ty.get(yk, 0))) * 1.5
		if not str(t.get("resource", "")).is_empty():
			score += 5.0
	return score


static func _run_builder_ai(state: GameState, vis: GameState, ruleset: Ruleset, nation: Dictionary, unit: Dictionary, events: Array[Dictionary]) -> void:
	var uid: String = str(unit["id"])
	var nid: String = str(unit["nation_id"])
	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var tile: Dictionary = vis.get_tile(pos)
	if str(tile.get("owner_nation_id", "")) == nid and str(tile.get("improvement", "")).is_empty() and str(tile.get("city_id", "")).is_empty():
		var imp_id: String = _pick_valid_improvement(ruleset, nation, tile)
		if not imp_id.is_empty():
			var bres: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "build_improvement",
				"unit_id": uid,
				"improvement_id": imp_id,
			})
			if bool(bres["ok"]):
				events.append_array(bres["events"])
				return

	# Move toward nearest unimproved owned resource/yield tile
	var target_tile: Vector2i = Vector2i(-1, -1)
	var best_score: float = -1e9
	for c: Dictionary in state.get_nation_cities(nid):
		var cpos: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
		for cell: Vector2i in HexMath.get_spiral(cpos, int(c.get("border_radius", 1)), vis.map_width, vis.map_height, vis.wrap_x, vis.wrap_y):
			var t: Dictionary = vis.get_tile(cell)
			if str(t.get("owner_nation_id", "")) != nid or not str(t.get("improvement", "")).is_empty() or not str(t.get("city_id", "")).is_empty():
				continue
			if _pick_valid_improvement(ruleset, nation, t).is_empty():
				continue
			var sc: float = (12.0 if not str(t.get("resource", "")).is_empty() else 4.0) - float(HexMath.hex_distance_map(pos, cell, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)) * 2.0
			if sc > best_score:
				best_score = sc
				target_tile = cell
	_move_towards_best_reachable(state, vis, ruleset, unit, events, false, target_tile)


static func _run_combat_ai(state: GameState, vis: GameState, ruleset: Ruleset, unit: Dictionary, skill: String, events: Array[Dictionary]) -> void:
	var uid: String = str(unit["id"])
	var nid: String = str(unit["nation_id"])
	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var hp_ratio: float = float(unit["hp"]) / float(maxi(1, int(unit["max_hp"])))

	# Retreat critically wounded veteran units toward friendly city/territory on standard/tactical
	var retreat_threshold: float = 0.38 if skill == "tactical" else (0.28 if skill == "standard" else 0.0)
	if hp_ratio < retreat_threshold:
		var my_cities: Array[Dictionary] = state.get_nation_cities(nid)
		if not my_cities.is_empty():
			var home: Vector2i = Vector2i(int(my_cities[0]["x"]), int(my_cities[0]["y"]))
			if pos != home:
				_move_towards_best_reachable(state, vis, ruleset, unit, events, false, home)
			if state.units.has(uid) and float((state.units[uid] as Dictionary)["moves_left"]) > 0.001:
				var fres: Dictionary = CommandProcessor.execute(state, ruleset, {"type": "fortify_unit", "unit_id": uid})
				if bool(fres["ok"]):
					events.append_array(fres["events"])
			return

	# Check best visible hostile target in range using CombatResolver preview (focus-fire kills!)
	var best_enemy_id: String = _pick_best_visible_enemy_target(state, vis, ruleset, unit, skill)
	if not best_enemy_id.is_empty():
		var ares: Dictionary = CommandProcessor.execute(state, ruleset, {
			"type": "attack_unit",
			"attacker_id": uid,
			"defender_id": best_enemy_id,
		})
		if bool(ares["ok"]):
			events.append_array(ares["events"])
			return

	var best_city_id: String = _pick_best_visible_city_target(state, vis, ruleset, unit, skill)
	if not best_city_id.is_empty():
		var cres: Dictionary = CommandProcessor.execute(state, ruleset, {
			"type": "attack_city",
			"attacker_id": uid,
			"city_id": best_city_id,
		})
		if bool(cres["ok"]):
			events.append_array(cres["events"])
			return

	# Strategic Goal: visible war enemy/city, Raider Camp bounty, Ancient Ruin, else explore fog/seas!
	var goal: Vector2i = _find_nearest_visible_objective(vis, nid, pos)
	_move_towards_best_reachable(state, vis, ruleset, unit, events, goal.x < 0, goal)

	# Re-check attack after advancing
	if state.units.has(uid) and float((state.units[uid] as Dictionary)["moves_left"]) > 0.001 and not bool((state.units[uid] as Dictionary).get("acted_this_turn", false)):
		var vis2: GameState = state.create_visible_snapshot_for_ai(nid)
		var post_enemy: String = _pick_best_visible_enemy_target(state, vis2, ruleset, state.units[uid] as Dictionary, skill)
		if not post_enemy.is_empty():
			var ares2: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "attack_unit",
				"attacker_id": uid,
				"defender_id": post_enemy,
			})
			if bool(ares2["ok"]):
				events.append_array(ares2["events"])


static func _pick_best_visible_enemy_target(state: GameState, vis: GameState, ruleset: Ruleset, unit: Dictionary, skill: String) -> String:
	var rng: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "range"))))
	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var nid: String = str(unit["nation_id"])
	var uid: String = str(unit["id"])
	var best_id: String = ""
	var best_score: float = -1e9

	for cell: Vector2i in HexMath.get_spiral(pos, rng, vis.map_width, vis.map_height, vis.wrap_x, vis.wrap_y):
		if cell == pos:
			continue
		for e: Dictionary in vis.get_enemy_units_at(cell, nid):
			if not state.are_at_war(nid, str(e["nation_id"])):
				continue
			var eid: String = str(e["id"])
			if skill == "novice":
				return eid
			var prev: Dictionary = CombatResolver.preview_unit_combat(vis, ruleset, [uid], eid)
			if not bool(prev.get("ok", false)):
				continue
			if bool(prev["attacker_lethal"]) and not bool(prev["defender_lethal"]):
				continue # Avoid suicidal attacks!
			var score: float = float(int(prev["dmg_to_defender"])) * 1.4 - float(int(prev["dmg_to_attacker"]))
			if bool(prev["defender_lethal"]):
				score += 45.0 # Focus-fire lethal kills!
			if bool(vis.get_tile(cell).get("raider_camp", false)):
				score += 18.0 # Clear camp defenders to take the camp bounty!
			if skill == "tactical" and score < -12.0:
				continue
			if score > best_score:
				best_score = score
				best_id = eid
	return best_id


static func _pick_best_visible_city_target(state: GameState, vis: GameState, ruleset: Ruleset, unit: Dictionary, skill: String) -> String:
	var rng: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "range"))))
	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var nid: String = str(unit["nation_id"])
	var uid: String = str(unit["id"])
	for cell: Vector2i in HexMath.get_spiral(pos, rng, vis.map_width, vis.map_height, vis.wrap_x, vis.wrap_y):
		if cell == pos:
			continue
		var c: Dictionary = vis.get_city_at(cell)
		if c.is_empty() or not state.are_at_war(nid, str(c["nation_id"])):
			continue
		var cid: String = str(c["id"])
		if skill == "novice":
			return cid
		var prev: Dictionary = CombatResolver.preview_city_combat(vis, ruleset, [uid], cid)
		if bool(prev.get("ok", false)) and (bool(prev["defender_lethal"]) or not bool(prev["attacker_lethal"])):
			return cid
	return ""


static func _find_nearest_visible_objective(vis: GameState, nid: String, from_pos: Vector2i) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_d: int = 999999

	# Priority 1: Visible enemy units/cities we are AT WAR with (includes Raiders!)
	for u_var: Variant in vis.units.values():
		var u: Dictionary = u_var as Dictionary
		if vis.are_at_war(nid, str(u["nation_id"])):
			var p: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
			var d: int = HexMath.hex_distance_map(from_pos, p, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)
			if d < best_d:
				best_d = d
				best = p
	for c_var: Variant in vis.cities.values():
		var c: Dictionary = c_var as Dictionary
		if vis.are_at_war(nid, str(c["nation_id"])):
			var p: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
			var d: int = HexMath.hex_distance_map(from_pos, p, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)
			if d < best_d:
				best_d = d
				best = p
	# Priority 1b: Visible Raider Camps for Gold + XP clearing bounty!
	for t: Dictionary in vis.tiles:
		if bool(t.get("raider_camp", false)):
			var p: Vector2i = Vector2i(int(t["x"]), int(t["y"]))
			var d: int = HexMath.hex_distance_map(from_pos, p, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)
			if d < best_d:
				best_d = d
				best = p
	if best.x >= 0:
		return best

	# Priority 2: Visible Ancient Ruins
	for t: Dictionary in vis.tiles:
		if not str(t.get("ruin", "")).is_empty():
			var p: Vector2i = Vector2i(int(t["x"]), int(t["y"]))
			var d: int = HexMath.hex_distance_map(from_pos, p, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)
			if d < best_d:
				best_d = d
				best = p
	return best


static func _move_towards_best_reachable(
	state: GameState,
	vis: GameState,
	ruleset: Ruleset,
	unit: Dictionary,
	events: Array[Dictionary],
	prefer_unexplored: bool,
	goal: Vector2i
) -> void:
	var reachable: Dictionary = HexPathfinder.get_reachable_tiles(vis, ruleset, unit)
	if reachable.is_empty():
		return
	var nid: String = str(unit["nation_id"])
	var yids: Array[String] = ruleset.get_yield_ids()
	var best_cell: Vector2i = Vector2i(-1, -1)

	# If a distant goal exists, try A* over explored tiles first so units cross coastal straits / round mountains cleanly!
	if goal.x >= 0 and not reachable.has(goal):
		var astar: Array[Vector2i] = HexPathfinder.find_multi_turn_path(vis, ruleset, unit, goal, true, 24)
		for i: int in range(astar.size() - 1, -1, -1):
			if reachable.has(astar[i]):
				best_cell = astar[i]
				break

	if best_cell.x < 0:
		var best_score: float = -1e9
		var udef: Dictionary = ruleset.get_unit(str(unit["type_id"]))
		var udom: String = str(udef.get("domain", "land"))
		var cur_pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
		var cur_tdom: String = str(ruleset.get_terrain(str(vis.get_tile(cur_pos).get("terrain", ""))).get("domain", "land"))
		var cur_goal_dist: int = HexMath.hex_distance_map(cur_pos, goal, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y) if goal.x >= 0 else 9999
		var mech_cfg: Dictionary = ruleset.config.get("enabled_mechanics", {}) as Dictionary
		var embark_tech: String = str(mech_cfg.get("embarkation_tech", ""))
		var unlocked_t: Array = (state.nations.get(nid, {}) as Dictionary).get("unlocked_techs", []) as Array
		var can_embark: bool = (udom == "land") and ((not embark_tech.is_empty() and unlocked_t.has(embark_tech)) or AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(state, ruleset, unit), "can_embark"))
		for cell_var: Variant in reachable.keys():
			var cell: Vector2i = cell_var as Vector2i
			var tile: Dictionary = vis.get_tile(cell)
			var tdom: String = str(ruleset.get_terrain(str(tile.get("terrain", ""))).get("domain", "land"))
			var score: float = 0.0
			if bool(tile.get("raider_camp", false)):
				score += 36.0
			if not str(tile.get("ruin", "")).is_empty():
				score += 25.0
			if goal.x >= 0:
				var c_dist: int = HexMath.hex_distance_map(cell, goal, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)
				score -= float(c_dist) * 5.0
				# W4.5 Amphibious Ops: encourage embarking across water & landing on enemy shores
				if can_embark and tdom == "naval" and c_dist < cur_goal_dist:
					score += 14.0
				elif can_embark and cur_tdom == "naval" and tdom == "land" and c_dist <= cur_goal_dist:
					score += 16.0
			if prefer_unexplored:
				for n: Vector2i in HexMath.get_neighbors(cell, vis.map_width, vis.map_height, vis.wrap_x, vis.wrap_y):
					if not (vis.get_tile(n)["explored_by"] as Array).has(nid):
						score += 4.5
				if tdom == "naval" and (udom == "naval" or can_embark or state.map_type == "archipelago"):
					score += 5.0 if state.map_type == "archipelago" else 3.0
			if not str(tile.get("terrain", "")).is_empty():
				var ty: Dictionary = CommandProcessor.compute_tile_yields(ruleset, tile)
				for yk: String in yids:
					score += float(int(ty.get(yk, 0))) * 0.6
			if score > best_score:
				best_score = score
				best_cell = cell

	if best_cell.x >= 0:
		var mres: Dictionary = CommandProcessor.execute(state, ruleset, {
			"type": "move_unit",
			"unit_id": str(unit["id"]),
			"x": best_cell.x,
			"y": best_cell.y,
		})
		if bool(mres["ok"]):
			events.append_array(mres["events"])


static func _pick_available_tech(state: GameState, ruleset: Ruleset, nation: Dictionary, _skill: String) -> String:
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var nid: String = str(nation["id"])

	# Prioritize embarkation tech on archipelago or when the empire has coastal cities!
	var mech: Dictionary = ruleset.config.get("enabled_mechanics", {}) as Dictionary
	var embark_tech: String = str(mech.get("embarkation_tech", ""))
	if not embark_tech.is_empty() and ruleset.technologies.has(embark_tech) and not unlocked.has(embark_tech):
		var has_coastal_city: bool = false
		for c: Dictionary in state.get_nation_cities(nid):
			if CommandProcessor._is_city_coastal(state, ruleset, c):
				has_coastal_city = true
				break
		if has_coastal_city and (state.map_type == "archipelago" or unlocked.size() >= 1):
			var epath: Array[String] = CommandProcessor.compute_ordered_tech_path(ruleset, unlocked, embark_tech)
			if not epath.is_empty():
				return epath[0]

	var best_id: String = ""
	var best_cost: int = 999999
	for tid_var: Variant in ruleset.technologies.keys():
		var tid: String = str(tid_var)
		if unlocked.has(tid):
			continue
		var tdef: Dictionary = ruleset.get_tech(tid)
		var ok: bool = true
		for pre: Variant in tdef.get("prerequisites", []):
			if not unlocked.has(str(pre)):
				ok = false
				break
		if ok:
			var c: int = int(tdef.get("cost", 50))
			if c < best_cost:
				best_cost = c
				best_id = tid
	return best_id


static func _pick_affordable_policy(state: GameState, ruleset: Ruleset, nation: Dictionary) -> String:
	var active: Array = nation.get("active_policies", []) as Array
	var pts: int = int(nation.get("policy_points", 0))
	for pid_var: Variant in ruleset.policies.keys():
		var pid: String = str(pid_var)
		if active.has(pid):
			continue
		var pdef: Dictionary = ruleset.get_policy(pid)
		if CommandProcessor.get_scaled_cost(state, int(pdef.get("cost", 20))) > pts:
			continue
		var ok: bool = true
		for pre: Variant in pdef.get("prerequisites", []):
			if not active.has(str(pre)):
				ok = false
				break
		if ok:
			for excl: Variant in pdef.get("mutually_exclusive", []):
				if active.has(str(excl)):
					ok = false
					break
		if ok:
			return pid
	return ""


static func _pick_available_promotion(ruleset: Ruleset, unit: Dictionary) -> String:
	var avail: Array[Dictionary] = CommandProcessor.get_available_promotions_for_unit(ruleset, unit)
	if avail.is_empty():
		return ""
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	var ucls: String = CombatResolver.get_unit_combat_class(ruleset, unit)
	if str(udef.get("domain", "land")) == "naval":
		ucls = "naval"
	var best_id: String = str(avail[0].get("id", ""))
	var best_score: float = -1.0
	for pdef: Dictionary in avail:
		var pid: String = str(pdef.get("id", ""))
		var tier: int = int(pdef.get("tier", 1))
		var sc: float = float(tier) * 40.0
		var ab: Array = pdef.get("abilities", []) as Array
		if AbilitiesDSL.get_attacks_per_turn_bonus(ab) > 0:
			sc += 35.0
		if AbilitiesDSL.has_flag(ab, "move_after_attack"):
			sc += 20.0
		if AbilitiesDSL.has_flag(ab, "heals_every_turn"):
			sc += 22.0
		if AbilitiesDSL.get_adjacent_heal_bonus(ab) > 0:
			sc += 18.0
		if AbilitiesDSL.get_flanking_bonus_mod(ab) > 0.0:
			sc += 16.0
		match ucls:
			"siege":
				if pid in ["siege_craft", "city_breaker", "logistics"]:
					sc += 30.0
			"ranged":
				if pid in ["volley", "volley_2", "long_range"]:
					sc += 30.0
			"cavalry", "recon":
				if pid in ["raider", "shock", "shock_2", "blitz", "swift_march"]:
					sc += 24.0
			"naval":
				if pid in ["boarding_party", "drill", "drill_2", "march"]:
					sc += 26.0
			_:
				if pid in ["shock", "shock_2", "blitz", "drill", "drill_2", "march"]:
					sc += 22.0
		if sc > best_score:
			best_score = sc
			best_id = pid
	return best_id


static func _pick_valid_improvement(ruleset: Ruleset, nation: Dictionary, tile: Dictionary) -> String:
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	for iid_var: Variant in ruleset.improvements.keys():
		var iid: String = str(iid_var)
		var idef: Dictionary = ruleset.get_improvement(iid)
		var req: String = str(idef.get("required_tech", ""))
		if not req.is_empty() and not unlocked.has(req):
			continue
		var vt: Array = idef.get("valid_terrains", []) as Array
		if not vt.is_empty() and not vt.has(str(tile["terrain"])):
			continue
		var vf: Array = idef.get("valid_features", []) as Array
		if not vf.is_empty() and not vf.has(str(tile["feature"])):
			continue
		return iid
	return ""


static func _pick_city_production(state: GameState, ruleset: Ruleset, nation: Dictionary, city: Dictionary, skill: String) -> Dictionary:
	var nid: String = str(nation["id"])
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var built: Array = city.get("buildings", []) as Array
	var my_units: Array[Dictionary] = state.get_nation_units(nid)
	var city_count: int = state.get_nation_cities(nid).size()
	var is_coastal: bool = CommandProcessor._is_city_coastal(state, ruleset, city)

	var ranged_count: int = 0
	var frontline_count: int = 0
	var siege_count: int = 0
	var naval_count: int = 0
	var at_war: bool = false
	for other: String in state.nation_order:
		if other != nid and state.are_at_war(nid, other):
			at_war = true
			break
	for u: Dictionary in my_units:
		var udef_u: Dictionary = ruleset.get_unit(str(u["type_id"]))
		if str(udef_u.get("domain", "land")) == "naval":
			naval_count += 1
		var cls: String = CombatResolver.get_unit_combat_class(ruleset, u)
		if cls == "ranged":
			ranged_count += 1
		elif cls == "siege":
			siege_count += 1
		elif CombatResolver.is_frontline_class(cls):
			frontline_count += 1

	# W4.1 Stability Rescue: if city stability is negative, prioritize cheapest valid stability building
	if state.is_mechanic_enabled("stability", ruleset, true):
		var stab_now: Dictionary = CommandProcessor.compute_city_stability(state, ruleset, city)
		if int(stab_now.get("score", 0)) < 0 and (not at_war or my_units.size() >= city_count):
			var best_stab_bid: String = ""
			var best_stab_cost: int = 999999
			for sbid_var: Variant in ruleset.buildings.keys():
				var sbid: String = str(sbid_var)
				if built.has(sbid) or not ruleset.is_building_available_to_nation(sbid, nid):
					continue
				var sbdef: Dictionary = ruleset.get_building(sbid)
				if not bool(sbdef.get("buildable", true)) or bool(sbdef.get("is_wonder", false)):
					continue
				if AbilitiesDSL.get_city_stability_bonus(sbdef.get("abilities", [])) <= 0:
					continue
				if not CommandProcessor._validate_production_item(state, ruleset, city, "building", sbid).is_empty():
					continue
				var scost: int = int(sbdef.get("cost", 50))
				if scost < best_stab_cost:
					best_stab_cost = scost
					best_stab_bid = sbid
			if not best_stab_bid.is_empty():
				return {"item_type": "building", "item_id": best_stab_bid}

	# Combined-arms military + coastal naval escort production
	var want_naval_escort: bool = is_coastal and ((state.map_type == "archipelago" and naval_count < maxi(2, city_count)) or (naval_count == 0 and my_units.size() >= 2))
	if my_units.size() < city_count * 2 + (3 if at_war else 1) or want_naval_escort:
		var want_class: String = "melee"
		if skill != "novice":
			if at_war and siege_count == 0 and frontline_count >= 2:
				want_class = "siege"
			elif frontline_count > ranged_count + 1:
				want_class = "ranged"
		var best_uid: String = ""
		var best_score: float = -1.0
		for uid_var: Variant in ruleset.units.keys():
			var uid: String = str(uid_var)
			if not ruleset.is_unit_available_to_nation(uid, nid):
				continue
			var udef: Dictionary = ruleset.get_unit(uid)
			if str(udef.get("role", "combat")) == "civilian":
				continue
			var req: String = str(udef.get("required_tech", ""))
			if not req.is_empty() and not unlocked.has(req):
				continue
			var udom: String = str(udef.get("domain", "land"))
			if udom == "naval" and not is_coastal:
				continue
			var s: float = float(maxi(int(udef.get("strength", 0)), int(udef.get("ranged_strength", 0))))
			if ruleset.is_unit_unique(uid):
				s *= 1.18
			var ucls: String = str(udef.get("combat_class", "melee"))
			if want_naval_escort and udom == "naval":
				s *= 1.85
			elif ucls == want_class:
				s *= 1.45
			if s > best_score:
				best_score = s
				best_uid = uid
		if not best_uid.is_empty():
			return {"item_type": "unit", "item_id": best_uid}

	# Pick cheapest unbuilt valid building (regular buildings first, or an unlocked Wonder in a thriving capital!)
	var best_bid: String = ""
	var best_cost: int = 999999
	var best_wonder_id: String = ""
	var best_wonder_cost: int = 999999
	for bid_var: Variant in ruleset.buildings.keys():
		var bid: String = str(bid_var)
		if built.has(bid) or not ruleset.is_building_available_to_nation(bid, nid):
			continue
		var bdef: Dictionary = ruleset.get_building(bid)
		if not bool(bdef.get("buildable", true)):
			continue
		if not CommandProcessor._validate_production_item(state, ruleset, city, "building", bid).is_empty():
			continue
		var c: int = int(bdef.get("cost", 50))
		if bool(bdef.get("is_wonder", false)):
			if c < best_wonder_cost:
				best_wonder_cost = c
				best_wonder_id = bid
		elif c < best_cost:
			best_cost = c
			best_bid = bid
	if skill != "novice" and not at_war and bool(city.get("is_capital", false)) and int(city.get("population", 1)) >= 3 and built.size() >= 3 and not best_wonder_id.is_empty():
		return {"item_type": "building", "item_id": best_wonder_id}
	if not best_bid.is_empty():
		return {"item_type": "building", "item_id": best_bid}
	if not best_wonder_id.is_empty():
		return {"item_type": "building", "item_id": best_wonder_id}

	# Expand with any settler-flagged unit if < 3 cities
	if city_count < 3:
		for uid_var: Variant in ruleset.units.keys():
			var uid: String = str(uid_var)
			if not ruleset.is_unit_available_to_nation(uid, nid):
				continue
			var udef: Dictionary = ruleset.get_unit(uid)
			var req: String = str(udef.get("required_tech", ""))
			if (req.is_empty() or unlocked.has(req)) and AbilitiesDSL.has_flag(udef.get("abilities", []), "can_found_city"):
				return {"item_type": "unit", "item_id": uid}
	return {"item_type": "project", "item_id": "project_science"}


static func _pick_dilemma_choice(state: GameState, ruleset: Ruleset, nid: String, dilemma: Dictionary) -> int:
	## Situational + Personality-driven dilemma scoring: AI kings weigh situational needs AND their unique personality preferences.
	var choices: Array = dilemma.get("choices", []) as Array
	if choices.is_empty():
		return 0
	var nation: Dictionary = state.nations.get(nid, {}) as Dictionary
	var ndef: Dictionary = ruleset.get_nation(nid) if ruleset != null else {}
	var prefers: Array = ndef.get("personality_prefers", []) as Array
	var treasury: int = int(nation.get("treasury", 0))
	var at_war: bool = false
	for other: String in state.nation_order:
		if other != nid and state.are_at_war(nid, other):
			at_war = true
			break
	var avg_stab: float = 0.0
	var my_cities: Array[Dictionary] = state.get_nation_cities(nid)
	for c: Dictionary in my_cities:
		avg_stab += float(int(c.get("stability_score", 0)))
	if not my_cities.is_empty():
		avg_stab /= float(my_cities.size())

	var best_idx: int = 0
	var best_score: float = -1e9
	for i: int in range(choices.size()):
		var ch: Dictionary = choices[i] as Dictionary
		var eff: Dictionary = ch.get("effects", {}) as Dictionary
		var g: int = int(eff.get("gold", 0))
		if g < 0 and treasury < -g:
			continue # Skip choices we can't afford if others exist
		var sc: float = 0.0
		var tone: String = str(ch.get("tone", ""))
		if not tone.is_empty() and prefers.has(tone):
			sc += 24.0 # Ruler personality alignment bonus
		sc += float(g) * (0.9 if treasury < 60 else 0.35)
		sc += float(int(eff.get("science_progress", 0))) * 0.95
		sc += float(int(eff.get("policy_points", 0))) * 0.85
		sc += float(int(eff.get("free_pop_capital", 0))) * 45.0
		sc += float(int(eff.get("golden_age_turns", 0))) * 22.0
		sc += float(int(eff.get("opinion_all", 0))) * 1.2
		var stab_d: int = int(eff.get("stability_delta", 0))
		sc += float(stab_d) * (18.0 if avg_stab < 1.0 else 7.0)
		if not str(eff.get("free_unit", "")).is_empty():
			sc += 65.0 if at_war else 32.0
		var heal_u: int = int(eff.get("heal_all_units", 0))
		if heal_u > 0:
			sc += float(heal_u) * (1.8 if at_war else 0.3)
		if sc > best_score:
			best_score = sc
			best_idx = i
	return best_idx

