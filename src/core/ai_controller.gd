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
	if skill == "tactician":
		skill = "tactical"
	var vis: GameState = state.create_visible_snapshot_for_ai(nid)
	var victory_focus: String = choose_victory_focus(state, ruleset, nid)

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

	# 1. Pick research if idle (Eureka-aware, Victory-focused & embarkation-aware on coastal/archipelago worlds)
	if str(nation.get("current_tech_id", "")).is_empty():
		var best_tech: String = _pick_available_tech(state, ruleset, nation, skill, victory_focus)
		if not best_tech.is_empty():
			var res: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "set_research",
				"tech_id": best_tech,
			})
			all_events.append_array(res.get("events", []))

	# 2. Adopt policy if affordable (scored by victory focus & ruler archetype)
	var affordable_policy: String = _pick_affordable_policy(state, ruleset, nation, victory_focus)
	if not affordable_policy.is_empty():
		var pol_res: Dictionary = CommandProcessor.execute(state, ruleset, {
			"type": "adopt_policy",
			"policy_id": affordable_policy,
		})
		if bool(pol_res["ok"]):
			all_events.append_array(pol_res["events"])

	# 3. Sensible diplomacy evaluation (respects Truces & Loyal Alliances; stages army before offensive wars)
	_evaluate_diplomacy(state, vis, ruleset, nid, all_events, skill == "novice")

	# 3b. Establish fog-honest Trade Routes up to nation capacity
	_manage_trade_routes(state, vis, ruleset, nid, all_events)

	# 3c. Deliberately contest discovered City-States (aligns with victory focus & challenges rival Suzerains!)
	_manage_city_states(state, vis, ruleset, nid, all_events, skill == "novice", victory_focus)

	# 3d. Cast World Council votes & deploy Royal Covert Ops (v0.4.1)
	_manage_council_and_espionage(state, vis, ruleset, nid, all_events, skill)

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
			var needs_vis_refresh: bool = false
			for ev_i: int in range(last_vis_ev_cnt, all_events.size()):
				var et_v: String = str((all_events[ev_i] as Dictionary).get("type", ""))
				if et_v != "unit_promoted" and et_v != "unit_fortified" and et_v != "unit_upgraded" and et_v != "unit_stance_changed" and et_v != "eureka_triggered":
					needs_vis_refresh = true
					break
			if needs_vis_refresh:
				state.refresh_visible_snapshot_for_ai(vis, nid)
			last_vis_ev_cnt = all_events.size()
		var unit: Dictionary = state.units[uid] as Dictionary
		var udef: Dictionary = ruleset.get_unit(str(unit["type_id"]))
		var abilities: Array = CommandProcessor.collect_unit_abilities(state, ruleset, unit)

		# Opportunistic enemy Trade Caravan Raid when at war (v0.4.1)
		var raid_routes: Array[Dictionary] = EspionageCouncilProcessor.get_plunderable_routes_for_unit(state, ruleset, unit)
		if not raid_routes.is_empty():
			var raid_res: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "plunder_trade_route",
				"unit_id": uid,
				"route_id": str((raid_routes[0] as Dictionary).get("id", "")),
			})
			if bool(raid_res.get("ok", false)):
				all_events.append_array(raid_res.get("events", []))
				continue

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

		# Combat units: tactical preview, ranged/siege screening, siege staging, wounded retreat, focus fire, naval escort
		if int(udef.get("strength", 0)) > 0 or int(udef.get("ranged_strength", 0)) > 0:
			_run_combat_ai(state, vis, ruleset, unit, skill, all_events)

	# 6. Assign city production with combined-arms, victory-focus, naval escort & Wonder awareness
	for city: Dictionary in state.get_nation_cities(nid):
		if bool(city.get("is_puppet", false)):
			continue
		if (city.get("current_production", {}) as Dictionary).is_empty():
			var choice: Dictionary = _pick_city_production(state, ruleset, nation, city, skill, victory_focus)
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


static func choose_victory_focus(state: GameState, ruleset: Ruleset, nid: String) -> String:
	## v0.4.0 Strategic Victory Commitment: aligns ruler archetype with live standings (especially post-Turn-45 pivots).
	var arch: String = str(ruleset.get_nation(nid).get("personality_archetype", ""))
	var nation: Dictionary = state.nations.get(nid, {}) as Dictionary
	var sci_score: float = 10.0
	var cul_score: float = 10.0
	var dom_score: float = 10.0

	match arch:
		"inventor":
			sci_score += 22.0
		"statesman", "trader":
			cul_score += 20.0
		"conqueror":
			dom_score += 24.0
		"defender":
			sci_score += 10.0
			dom_score += 12.0
		"explorer":
			sci_score += 12.0
			cul_score += 10.0

	var sci_enabled: bool = not state.disabled_victory_ids.has("science")
	var cul_enabled: bool = not state.disabled_victory_ids.has("culture")
	var dom_enabled: bool = not state.disabled_victory_ids.has("domination")
	if not ruleset.victories.is_empty():
		sci_enabled = false
		cul_enabled = false
		dom_enabled = false
		for vv_e: Variant in ruleset.victories.values():
			var vd_e: Dictionary = vv_e as Dictionary
			if not bool(vd_e.get("enabled", true)):
				continue
			var vid_e: String = str(vd_e.get("id", str(vd_e.get("type", ""))))
			if state.disabled_victory_ids.has(vid_e):
				continue
			var vt_e: String = str(vd_e.get("type", "")).to_lower()
			if vt_e.find("tech") >= 0 or vid_e.to_lower().find("sci") >= 0:
				sci_enabled = true
			elif vt_e.find("cultur") >= 0 or vt_e.find("polic") >= 0 or vid_e.to_lower().find("cultur") >= 0:
				cul_enabled = true
			elif vt_e == "domination" or vid_e.to_lower().find("dom") >= 0:
				dom_enabled = true
	if not sci_enabled:
		sci_score = -999.0
	if not cul_enabled:
		cul_score = -999.0
	if not dom_enabled:
		dom_score = -999.0

	# Live strategic momentum & post-Turn-45 victory commitment
	var my_techs: int = (nation.get("unlocked_techs", []) as Array).size()
	var my_pols: int = (nation.get("active_policies", []) as Array).size()
	var my_pow: float = CommandProcessor._compute_military_power(state, ruleset, nid)
	var max_other_techs: int = 0
	var max_other_pols: int = 0
	var max_other_pow: float = 1.0
	var at_war_now: bool = false
	for other: String in state.nation_order:
		if other == nid or state.is_raider_nation(other):
			continue
		var on: Dictionary = state.nations.get(other, {}) as Dictionary
		if bool(on.get("eliminated", false)):
			continue
		if state.are_at_war(nid, other):
			at_war_now = true
		if state.has_met(nid, other):
			max_other_techs = maxi(max_other_techs, (on.get("unlocked_techs", []) as Array).size())
			max_other_pols = maxi(max_other_pols, (on.get("active_policies", []) as Array).size())
			max_other_pow = maxf(max_other_pow, CommandProcessor._compute_military_power(state, ruleset, other))

	var late_mult: float = 1.65 if state.turn >= 45 else 1.0
	if sci_enabled:
		sci_score += float(my_techs) * 1.4 * late_mult
		if my_techs >= max_other_techs and state.turn >= 35:
			sci_score += 14.0 * late_mult
	if cul_enabled:
		cul_score += float(my_pols) * 2.1 * late_mult
		if my_pols >= max_other_pols and state.turn >= 35:
			cul_score += 14.0 * late_mult
	if dom_enabled:
		if my_pow >= max_other_pow * 1.15:
			dom_score += 18.0 * late_mult
		if at_war_now:
			dom_score += 14.0

	if sci_score >= cul_score and sci_score >= dom_score:
		return "science"
	if cul_score >= dom_score:
		return "culture"
	return "domination"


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


static func _manage_city_states(
	state: GameState,
	vis: GameState,
	ruleset: Ruleset,
	nid: String,
	events: Array[Dictionary],
	is_novice: bool = false,
	victory_focus: String = "science"
) -> void:
	## W4.3 + v0.4.0 Deliberate Fog-Honest City-State Contesting: AI flips rival/leader Suzerainties
	## aligned with its victory path and peacefully annexes at >= 100 Influence.
	if not state.is_mechanic_enabled("city_states", ruleset, true):
		return
	if vis.city_states.is_empty():
		return
	var nation: Dictionary = state.nations[nid] as Dictionary
	var arch: String = str(ruleset.get_nation(nid).get("personality_archetype", ""))
	var annex_req: int = int(ruleset.config.get("city_state_annex_threshold", 100))
	var runaway_nid: String = detect_runaway_leader(state, ruleset)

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
	var gold_buf: int = 160 if is_novice else 65
	var best_cs_id: String = ""
	var best_score: int = -999
	for cs_id: String in cs_ids:
		var cs: Dictionary = vis.city_states[cs_id] as Dictionary
		if bool(cs.get("annexed", false)):
			continue
		var terms: Dictionary = CommandProcessor.get_city_state_gift_terms(ruleset, cs)
		var cs_cost: int = int(terms["cost"])
		var cs_gain: int = maxi(15, int(terms.get("influence_gain", 25)))
		if treasury < cs_cost + gold_buf:
			continue
		var inf_map: Dictionary = cs.get("influence", {}) as Dictionary
		var my_inf: int = int(inf_map.get(nid, 0))
		var suz_id: String = str(cs.get("suzerain_id", ""))
		if suz_id == nid and (my_inf >= annex_req or treasury < cs_cost + gold_buf + 50):
			continue
		var sc: int = my_inf + (22 if suz_id.is_empty() else 12)
		if not suz_id.is_empty() and suz_id != nid and not is_novice:
			var suz_inf: int = int(inf_map.get(suz_id, 30))
			# Strongly contest City-States we can flip within 1-2 gifts (especially held by runaway or rival leader!)
			if my_inf + cs_gain * 2 > suz_inf:
				sc += 34
			if suz_id == runaway_nid or (state.nations.has(suz_id) and bool((state.nations[suz_id] as Dictionary).get("is_human", false))):
				sc += 24
		var ctype: String = str(cs.get("cs_type", ""))
		if (arch == "trader" and ctype == "mercantile") or (arch == "inventor" and (ctype == "scholarly" or ctype == "scientific")) or (arch == "conqueror" and ctype == "militaristic") or (arch == "explorer" and ctype == "maritime"):
			sc += 25
		if (victory_focus == "science" and (ctype == "scholarly" or ctype == "scientific")) or (victory_focus == "domination" and ctype == "militaristic") or (victory_focus == "culture" and ctype == "mercantile"):
			sc += 20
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
	## requires a staged combat force before declaring non-coalition offensive wars.
	var nation: Dictionary = state.nations[nid] as Dictionary
	if not str(nation.get("vassal_of", "")).is_empty():
		return
	var arch: String = str(ruleset.get_nation(nid).get("personality_archetype", ""))
	var my_power: float = CommandProcessor._compute_military_power(state, ruleset, nid)
	var combat_units: int = 0
	for u_c: Dictionary in state.get_nation_units(nid):
		var ud_c: Dictionary = ruleset.get_unit(str(u_c.get("type_id", "")))
		if str(ud_c.get("role", "combat")) != "civilian" and (int(ud_c.get("strength", 0)) > 0 or int(ud_c.get("ranged_strength", 0)) > 0):
			combat_units += 1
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
			var other_n_war: Dictionary = state.nations[other] as Dictionary
			var other_is_ai: bool = bool(other_n_war.get("is_ai", false))
			# Overwhelming AI victor demands Tributary Vassalage from beaten AI rivals instead of grinding to extinction!
			if other_is_ai and state.get_nation_cities(other).size() <= 1:
				var cap_chk: Dictionary = CommandProcessor.can_demand_capitulation(state, ruleset, nid, other)
				if bool(cap_chk.get("ok", false)):
					var cap_res: Dictionary = CommandProcessor.execute(state, ruleset, {
						"type": "demand_capitulation",
						"target_nation_id": other,
					})
					if bool(cap_res.get("ok", false)):
						events.append_array(cap_res.get("events", []))
						continue
			# Battered 1-city AI losing badly before T60 negotiates a 10-turn Truce with an AI attacker to survive & rebuild
			if other_is_ai and state.turn < 60 and state.get_nation_cities(nid).size() <= 1 and other != runaway_nid:
				var other_pow_w: float = CommandProcessor._compute_military_power(state, ruleset, other)
				if other_pow_w >= maxf(30.0, my_power * 2.1):
					var tr_res: Dictionary = CommandProcessor.execute(state, ruleset, {
						"type": "propose_truce",
						"target_nation_id": other,
						"turns": 10,
					})
					if bool(tr_res.get("ok", false)):
						events.append_array(tr_res.get("events", []))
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
		var min_war_units: int = 2 if arch == "conqueror" else 3
		if is_novice:
			war_op_thresh = -35
			min_war_pow = 36.0
			min_war_units = 3
		var coalition_war: bool = (not is_novice and other == runaway_nid and my_power >= 20.0 and combat_units >= 2 and op <= 25)
		var min_war_turn: int = 22 if is_novice else (14 if arch == "conqueror" else 18)
		var can_declare_now: bool = (state.turn >= min_war_turn) or coalition_war
		var offensive_ready: bool = (op <= war_op_thresh and my_power >= min_war_pow and combat_units >= min_war_units)
		if can_declare_now and not declared_war_this_turn and (offensive_ready or coalition_war):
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


static func _is_ranged_support_unit(state: GameState, ruleset: Ruleset, unit: Dictionary) -> bool:
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	if str(udef.get("domain", "land")) != "land":
		return false
	var rng: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "range"))))
	if rng < 2:
		return false
	var cls: String = CombatResolver.get_unit_combat_class(ruleset, unit)
	return cls == "ranged" or cls == "siege" or int(udef.get("ranged_strength", 0)) > 0


static func _nearest_hostile_unit_info(state: GameState, vis: GameState, ruleset: Ruleset, nid: String, cell: Vector2i) -> Dictionary:
	var best_d: int = 9999
	var best_pos: Vector2i = Vector2i(-1, -1)
	for eu_v: Variant in vis.units.values():
		var eu: Dictionary = eu_v as Dictionary
		if not state.are_at_war(nid, str(eu.get("nation_id", ""))):
			continue
		var eud: Dictionary = ruleset.get_unit(str(eu.get("type_id", "")))
		if str(eud.get("role", "combat")) == "civilian":
			continue
		var ep: Vector2i = Vector2i(int(eu["x"]), int(eu["y"]))
		var d: int = HexMath.hex_distance_map(cell, ep, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)
		if d < best_d:
			best_d = d
			best_pos = ep
	return {"dist": best_d, "pos": best_pos}


static func _has_allied_frontline_screen(vis: GameState, ruleset: Ruleset, nid: String, cell: Vector2i, enemy_pos: Vector2i) -> bool:
	var self_d: int = HexMath.hex_distance_map(cell, enemy_pos, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)
	for au: Dictionary in vis.get_nation_units(nid):
		var cls: String = CombatResolver.get_unit_combat_class(ruleset, au)
		if not CombatResolver.is_frontline_class(cls):
			continue
		var ap: Vector2i = Vector2i(int(au["x"]), int(au["y"]))
		if ap == cell:
			return true
		var dc: int = HexMath.hex_distance_map(cell, ap, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)
		var de: int = HexMath.hex_distance_map(ap, enemy_pos, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)
		if dc <= 1 and de <= self_d:
			return true
	return false


static func _count_nearby_allied_combat(vis: GameState, ruleset: Ruleset, nid: String, center: Vector2i, radius: int) -> int:
	var cnt: int = 0
	for au: Dictionary in vis.get_nation_units(nid):
		var ud: Dictionary = ruleset.get_unit(str(au.get("type_id", "")))
		if str(ud.get("role", "combat")) == "civilian":
			continue
		if int(ud.get("strength", 0)) <= 0 and int(ud.get("ranged_strength", 0)) <= 0:
			continue
		var ap: Vector2i = Vector2i(int(au["x"]), int(au["y"]))
		if HexMath.hex_distance_map(center, ap, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y) <= radius:
			cnt += 1
	return cnt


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
				_move_towards_best_reachable(state, vis, ruleset, unit, events, false, home, skill)
			if state.units.has(uid) and float((state.units[uid] as Dictionary)["moves_left"]) > 0.001:
				var fres: Dictionary = CommandProcessor.execute(state, ruleset, {"type": "fortify_unit", "unit_id": uid})
				if bool(fres["ok"]):
					events.append_array(fres["events"])
			return

	# v0.4.0 Combined-Arms Ranged/Siege Protection: if exposed adjacent to enemy melee with no lethal kill, kite back behind frontline first!
	var is_ranged_sup: bool = _is_ranged_support_unit(state, ruleset, unit)
	if is_ranged_sup and skill != "novice":
		var threat_info: Dictionary = _nearest_hostile_unit_info(state, vis, ruleset, nid, pos)
		var t_dist: int = int(threat_info["dist"])
		var t_pos: Vector2i = threat_info["pos"] as Vector2i
		if t_dist == 1 and t_pos.x >= 0 and not _has_allied_frontline_screen(vis, ruleset, nid, pos, t_pos):
			var pre_enemy: String = _pick_best_visible_enemy_target(state, vis, ruleset, unit, skill)
			var is_lethal_shot: bool = false
			if not pre_enemy.is_empty():
				var pv: Dictionary = CombatResolver.preview_unit_combat(vis, ruleset, [uid], pre_enemy)
				is_lethal_shot = bool(pv.get("ok", false)) and bool(pv.get("defender_lethal", false))
			if not is_lethal_shot:
				_move_towards_best_reachable(state, vis, ruleset, unit, events, false, t_pos, skill)
				if state.units.has(uid) and float((state.units[uid] as Dictionary)["moves_left"]) > 0.001 and not bool((state.units[uid] as Dictionary).get("acted_this_turn", false)):
					state.refresh_visible_snapshot_for_ai(vis, nid)
					var kite_enemy: String = _pick_best_visible_enemy_target(state, vis, ruleset, state.units[uid] as Dictionary, skill)
					if not kite_enemy.is_empty():
						var ares_k: Dictionary = CommandProcessor.execute(state, ruleset, {
							"type": "attack_unit",
							"attacker_id": uid,
							"defender_id": kite_enemy,
						})
						if bool(ares_k["ok"]):
							events.append_array(ares_k["events"])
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
	_move_towards_best_reachable(state, vis, ruleset, unit, events, goal.x < 0, goal, skill)

	# Re-check attack after advancing
	if state.units.has(uid) and float((state.units[uid] as Dictionary)["moves_left"]) > 0.001 and not bool((state.units[uid] as Dictionary).get("acted_this_turn", false)):
		state.refresh_visible_snapshot_for_ai(vis, nid)
		var post_enemy: String = _pick_best_visible_enemy_target(state, vis, ruleset, state.units[uid] as Dictionary, skill)
		if not post_enemy.is_empty():
			var ares2: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "attack_unit",
				"attacker_id": uid,
				"defender_id": post_enemy,
			})
			if bool(ares2["ok"]):
				events.append_array(ares2["events"])
				return
		var post_city: String = _pick_best_visible_city_target(state, vis, ruleset, state.units[uid] as Dictionary, skill)
		if not post_city.is_empty():
			var cres2: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "attack_city",
				"attacker_id": uid,
				"city_id": post_city,
			})
			if bool(cres2["ok"]):
				events.append_array(cres2["events"])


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
	var is_ranged_sup: bool = _is_ranged_support_unit(state, ruleset, unit)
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
		if not bool(prev.get("ok", false)):
			continue
		if bool(prev["defender_lethal"]):
			return cid
		if bool(prev["attacker_lethal"]):
			continue
		# v0.4.0 Coherent Siege Staging: tactical melee units wait for a staged force (>=2 units) unless city is already softened!
		if skill == "tactical" and not is_ranged_sup:
			var city_hp_ratio: float = float(int(c.get("hp", 100))) / float(maxi(1, int(c.get("max_hp", 100))))
			if city_hp_ratio > 0.72 and _count_nearby_allied_combat(vis, ruleset, nid, cell, 3) < 2 and int(prev.get("dmg_to_attacker", 0)) > int(prev.get("dmg_to_defender", 0)):
				continue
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
	# Priority 1b & 2: Single-pass scan for visible Raider Camps (higher priority) and Ancient Ruins!
	var best_ruin: Vector2i = Vector2i(-1, -1)
	var best_ruin_d: int = 999999
	for t: Dictionary in vis.tiles:
		if bool(t.get("raider_camp", false)):
			var p: Vector2i = Vector2i(int(t["x"]), int(t["y"]))
			var d: int = HexMath.hex_distance_map(from_pos, p, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)
			if d < best_d:
				best_d = d
				best = p
		elif best.x < 0 and not str(t.get("ruin", "")).is_empty():
			var pr: Vector2i = Vector2i(int(t["x"]), int(t["y"]))
			var dr: int = HexMath.hex_distance_map(from_pos, pr, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)
			if dr < best_ruin_d:
				best_ruin_d = dr
				best_ruin = pr
	return best if best.x >= 0 else best_ruin


static func _move_towards_best_reachable(
	state: GameState,
	vis: GameState,
	ruleset: Ruleset,
	unit: Dictionary,
	events: Array[Dictionary],
	prefer_unexplored: bool,
	goal: Vector2i,
	skill: String = "standard"
) -> void:
	var reachable: Dictionary = HexPathfinder.get_reachable_tiles(vis, ruleset, unit)
	if reachable.is_empty():
		return
	var nid: String = str(unit["nation_id"])
	var best_cell: Vector2i = Vector2i(-1, -1)
	var is_ranged_sup: bool = _is_ranged_support_unit(state, ruleset, unit)
	var eff_rng: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "range"))))
	var cur_pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var cur_goal_dist: int = HexMath.hex_distance_map(cur_pos, goal, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y) if goal.x >= 0 else 9999

	# If a regional goal exists (far from ranged standoff zone), try A* over explored tiles first so units cross coastal straits / round mountains cleanly!
	var allow_direct_astar: bool = (not is_ranged_sup) or skill == "novice" or cur_goal_dist > eff_rng + 2
	if allow_direct_astar and goal.x >= 0 and cur_goal_dist <= 14 and not reachable.has(goal):
		var astar: Array[Vector2i] = HexPathfinder.find_multi_turn_path(vis, ruleset, unit, goal, true, 16)
		for i: int in range(astar.size() - 1, -1, -1):
			if reachable.has(astar[i]):
				best_cell = astar[i]
				break

	if best_cell.x < 0:
		var best_score: float = -1e9
		var udef: Dictionary = ruleset.get_unit(str(unit["type_id"]))
		var udom: String = str(udef.get("domain", "land"))
		var cur_tdom: String = str(ruleset.get_terrain(str(vis.get_tile(cur_pos).get("terrain", ""))).get("domain", "land"))
		var mech_cfg: Dictionary = ruleset.config.get("enabled_mechanics", {}) as Dictionary
		var embark_tech: String = str(mech_cfg.get("embarkation_tech", ""))
		var unlocked_t: Array = (state.nations.get(nid, {}) as Dictionary).get("unlocked_techs", []) as Array
		var can_embark: bool = (udom == "land") and ((not embark_tech.is_empty() and unlocked_t.has(embark_tech)) or AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(state, ruleset, unit), "can_embark"))

		# Pre-extract hostile & allied frontline positions ONCE per unit (eliminates O(reachable * units) dict/ruleset churn!)
		var hostile_positions: Array[Vector2i] = []
		var allied_frontline_positions: Array[Vector2i] = []
		if is_ranged_sup and skill != "novice":
			for eu_v: Variant in vis.units.values():
				var eu: Dictionary = eu_v as Dictionary
				var e_nid: String = str(eu.get("nation_id", ""))
				if e_nid == nid:
					if CombatResolver.is_frontline_class(CombatResolver.get_unit_combat_class(ruleset, eu)):
						allied_frontline_positions.append(Vector2i(int(eu["x"]), int(eu["y"])))
				elif state.are_at_war(nid, e_nid):
					var eud: Dictionary = ruleset.get_unit(str(eu.get("type_id", "")))
					if str(eud.get("role", "combat")) != "civilian":
						hostile_positions.append(Vector2i(int(eu["x"]), int(eu["y"])))

		# Collect embarked friendly high-value units for Naval Escort awareness on water maps
		var embarked_vips: Array[Vector2i] = []
		if udom == "naval" and skill != "novice":
			for au_n: Dictionary in vis.get_nation_units(nid):
				if str(au_n["id"]) == str(unit["id"]):
					continue
				var aud: Dictionary = ruleset.get_unit(str(au_n.get("type_id", "")))
				if str(aud.get("domain", "land")) != "land":
					continue
				var ap: Vector2i = Vector2i(int(au_n["x"]), int(au_n["y"]))
				var atdom: String = str(ruleset.get_terrain(str(vis.get_tile(ap).get("terrain", ""))).get("domain", "land"))
				if atdom == "naval":
					embarked_vips.append(ap)

		for cell_var: Variant in reachable.keys():
			var cell: Vector2i = cell_var as Vector2i
			var tile: Dictionary = vis.get_tile(cell)
			var t_id: String = str(tile.get("terrain", ""))
			var tdef_c: Dictionary = ruleset.get_terrain(t_id)
			var tdom: String = str(tdef_c.get("domain", "land"))
			var score: float = 0.0
			if bool(tile.get("raider_camp", false)):
				score += 36.0
			if not str(tile.get("ruin", "")).is_empty():
				score += 25.0
			if goal.x >= 0:
				var c_dist: int = HexMath.hex_distance_map(cell, goal, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)
				if is_ranged_sup and skill != "novice":
					# Ranged & Siege standoff envelope: love exact firing range (dist == rng), fear unscreened dist == 1!
					score -= float(abs(c_dist - eff_rng)) * 7.5
					if c_dist == eff_rng:
						score += 22.0
					var th_d: int = 9999
					var th_p: Vector2i = Vector2i(-1, -1)
					for hp_v: Vector2i in hostile_positions:
						var hd: int = HexMath.hex_distance_map(cell, hp_v, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)
						if hd < th_d:
							th_d = hd
							th_p = hp_v
					var screened: bool = false
					if th_p.x >= 0 and not allied_frontline_positions.is_empty():
						for afp: Vector2i in allied_frontline_positions:
							if afp == cell:
								screened = true
								break
							if HexMath.hex_distance_map(cell, afp, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y) <= 1 and HexMath.hex_distance_map(afp, th_p, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y) <= th_d:
								screened = true
								break
					if th_d == 1:
						score += -34.0 if not screened else -8.0
					elif th_d >= 2 and th_d <= eff_rng:
						score += 18.0 + (10.0 if screened else 0.0)
					if int(tdef_c.get("defense_bonus", 0)) > 0 or str(tile.get("feature", "")) == "forest":
						score += 8.0
				else:
					score -= float(c_dist) * 5.0
				# W4.5 Amphibious Ops: encourage embarking across water & landing on enemy shores
				if can_embark and tdom == "naval" and c_dist < cur_goal_dist:
					score += 14.0
				elif can_embark and cur_tdom == "naval" and tdom == "land" and c_dist <= cur_goal_dist:
					score += 16.0
			elif is_ranged_sup and skill != "novice" and not hostile_positions.is_empty():
				for hp_v0: Vector2i in hostile_positions:
					if HexMath.hex_distance_map(cell, hp_v0, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y) == 1:
						score -= 26.0
						break
			if not embarked_vips.is_empty():
				for vp: Vector2i in embarked_vips:
					var vd: int = HexMath.hex_distance_map(cell, vp, vis.map_width, vis.wrap_x, vis.map_height, vis.wrap_y)
					if vd >= 1 and vd <= 2:
						score += 16.0
						break
			if prefer_unexplored:
				for n: Vector2i in HexMath.get_neighbors(cell, vis.map_width, vis.map_height, vis.wrap_x, vis.wrap_y):
					if not (vis.get_tile(n)["explored_by"] as Array).has(nid):
						score += 4.5
				if tdom == "naval" and (udom == "naval" or can_embark or state.map_type == "archipelago"):
					score += 5.0 if state.map_type == "archipelago" else 3.0
			if not t_id.is_empty():
				var ysum: int = 0
				for yv_t: Variant in (tdef_c.get("yields", {}) as Dictionary).values():
					ysum += int(yv_t)
				var fid_c: String = str(tile.get("feature", ""))
				if not fid_c.is_empty():
					for yv_f: Variant in (ruleset.get_feature(fid_c).get("yields", {}) as Dictionary).values():
						ysum += int(yv_f)
				var rid_c: String = str(tile.get("resource", ""))
				if not rid_c.is_empty():
					for yv_r: Variant in (ruleset.get_resource(rid_c).get("yields", {}) as Dictionary).values():
						ysum += int(yv_r)
				score += float(ysum) * 0.6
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


static func _pick_available_tech(state: GameState, ruleset: Ruleset, nation: Dictionary, skill: String, victory_focus: String = "science") -> String:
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

	var sci_yid: String = ruleset.get_yield_id_for_role("research", "science")
	var cul_yid: String = ruleset.get_yield_id_for_role("expansion", "culture")
	var at_war: bool = false
	for other: String in state.nation_order:
		if other != nid and not state.is_raider_nation(other) and state.are_at_war(nid, other):
			at_war = true
			break

	# Identify any Victory target tech dynamically from ruleset.victories (100% mod-safe!)
	var victory_tech_ids: Dictionary = {}
	for vv: Variant in ruleset.victories.values():
		var vd: Dictionary = vv as Dictionary
		if not bool(vd.get("enabled", true)):
			continue
		var rtid: String = str(vd.get("required_tech", ""))
		if not rtid.is_empty():
			victory_tech_ids[rtid] = str(vd.get("id", ""))

	var best_id: String = ""
	var best_score: float = -1e9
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
		if not ok:
			continue
		var eff_cost: int = CommandProcessor.get_tech_research_cost(state, ruleset, nid, tid)
		var sc: float = 120.0 - float(eff_cost) * 0.45
		if skill != "novice":
			# Reward Eureka-boosted techs (-30% cost efficiency)
			if CommandProcessor.is_tech_boosted(state, ruleset, nid, tid):
				sc += 34.0
			# Score unlocked buildings/units dynamically by victory focus & war urgency
			for b_v: Variant in ruleset.buildings.values():
				var bd: Dictionary = b_v as Dictionary
				if str(bd.get("required_tech", "")) != tid or ruleset.is_building_player_only(str(bd.get("id", ""))):
					continue
				var by: Dictionary = bd.get("yields", {}) as Dictionary
				if victory_focus == "science" and int(by.get(sci_yid, 0)) > 0:
					sc += 28.0
				if victory_focus == "culture" and (int(by.get(cul_yid, 0)) > 0 or bool(bd.get("is_wonder", false))):
					sc += 26.0
				if victory_focus == "domination" or at_war:
					var ccb_t: Dictionary = AbilitiesDSL.evaluate_city_combat_bonuses(bd.get("abilities", []))
					if int(ccb_t["defense"]) > 0 or int(ccb_t["ranged"]) > 0:
						sc += 20.0
			for u_v: Variant in ruleset.units.values():
				var ud: Dictionary = u_v as Dictionary
				if str(ud.get("required_tech", "")) != tid or ruleset.is_unit_player_only(str(ud.get("id", ""))):
					continue
				var pwr: int = maxi(int(ud.get("strength", 0)), int(ud.get("ranged_strength", 0)))
				if pwr > 0 and (victory_focus == "domination" or at_war):
					sc += 24.0 + float(pwr) * 0.6
			if victory_tech_ids.has(tid):
				sc += 55.0
		if sc > best_score:
			best_score = sc
			best_id = tid
	return best_id


static func _pick_affordable_policy(state: GameState, ruleset: Ruleset, nation: Dictionary, victory_focus: String = "science") -> String:
	var active: Array = nation.get("active_policies", []) as Array
	var pts: int = int(nation.get("policy_points", 0))
	var best_pid: String = ""
	var best_score: float = -1e9
	for pid_var: Variant in ruleset.policies.keys():
		var pid: String = str(pid_var)
		if active.has(pid):
			continue
		var pdef: Dictionary = ruleset.get_policy(pid)
		var pcost: int = CommandProcessor.get_scaled_cost(state, int(pdef.get("cost", 20)))
		if pcost > pts:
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
		if not ok:
			continue
		var sc: float = 40.0 + float(pcost) * 0.25
		var br: String = str(pdef.get("branch", "Civic")).to_lower()
		var ab_joined: String = " ".join(PackedStringArray(pdef.get("abilities", []))).to_lower()
		if victory_focus == "science":
			if ab_joined.find("science") >= 0 or ab_joined.find("research") >= 0 or br == "ideology" and ab_joined.find("sci") >= 0:
				sc += 34.0
		elif victory_focus == "culture":
			if ab_joined.find("culture") >= 0 or ab_joined.find("gold") >= 0 or br == "commerce" or br == "civic":
				sc += 28.0
		elif victory_focus == "domination":
			if br == "military" or ab_joined.find("combat") >= 0 or ab_joined.find("attack") >= 0 or ab_joined.find("unit_cost") >= 0:
				sc += 34.0
		if sc > best_score:
			best_score = sc
			best_pid = pid
	return best_pid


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


static func _pick_city_production(
	state: GameState,
	ruleset: Ruleset,
	nation: Dictionary,
	city: Dictionary,
	skill: String,
	victory_focus: String = "science"
) -> Dictionary:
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
				if built.has(sbid) or not ruleset.is_building_available_to_nation(sbid, nid) or ruleset.is_building_player_only(sbid):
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

	# Combined-arms military + coastal naval escort production (domination focus trains slightly larger field armies!)
	var want_naval_escort: bool = is_coastal and ((state.map_type == "archipelago" and naval_count < maxi(2, city_count)) or (naval_count == 0 and my_units.size() >= 2))
	var target_unit_cap: int = city_count * 2 + (4 if (at_war or victory_focus == "domination") else 1)
	if my_units.size() < target_unit_cap or want_naval_escort:
		var want_class: String = "melee"
		if skill != "novice":
			if (at_war or victory_focus == "domination") and siege_count == 0 and frontline_count >= 2:
				want_class = "siege"
			elif frontline_count > ranged_count + 1:
				want_class = "ranged"
		var best_uid: String = ""
		var best_score: float = -1.0
		for uid_var: Variant in ruleset.units.keys():
			var uid: String = str(uid_var)
			if not ruleset.is_unit_available_to_nation(uid, nid) or ruleset.is_unit_player_only(uid):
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

	# Score unbuilt valid buildings by Victory Focus + Cost Efficiency + War Defense!
	var sci_yid: String = ruleset.get_yield_id_for_role("research", "science")
	var cul_yid: String = ruleset.get_yield_id_for_role("expansion", "culture")
	var prod_yid: String = ruleset.get_yield_id_for_role("production", "production")
	var best_bid: String = ""
	var best_b_score: float = -1e9
	var best_wonder_id: String = ""
	var best_wonder_cost: int = 999999
	for bid_var: Variant in ruleset.buildings.keys():
		var bid: String = str(bid_var)
		if built.has(bid) or not ruleset.is_building_available_to_nation(bid, nid) or ruleset.is_building_player_only(bid):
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
			continue
		var by: Dictionary = bdef.get("yields", {}) as Dictionary
		var b_sc: float = 100.0 - float(c) * 0.40 + float(int(by.get(prod_yid, 0))) * 6.0
		if skill != "novice":
			if victory_focus == "science":
				b_sc += float(int(by.get(sci_yid, 0))) * 14.0
			elif victory_focus == "culture":
				b_sc += float(int(by.get(cul_yid, 0))) * 14.0
			elif victory_focus == "domination" or at_war:
				var ccb_b: Dictionary = AbilitiesDSL.evaluate_city_combat_bonuses(bdef.get("abilities", []))
				b_sc += float(int(ccb_b["defense"])) * 4.5 + float(int(ccb_b["ranged"])) * 3.5
		if b_sc > best_b_score:
			best_b_score = b_sc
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
			if not ruleset.is_unit_available_to_nation(uid, nid) or ruleset.is_unit_player_only(uid):
				continue
			var udef: Dictionary = ruleset.get_unit(uid)
			var req: String = str(udef.get("required_tech", ""))
			if (req.is_empty() or unlocked.has(req)) and AbilitiesDSL.has_flag(udef.get("abilities", []), "can_found_city"):
				return {"item_type": "unit", "item_id": uid}

	# Victory-aligned repeatable conversion project
	if int(nation.get("treasury", 0)) < 35:
		return {"item_type": "project", "item_id": "project_gold"}
	if victory_focus == "culture":
		return {"item_type": "project", "item_id": "project_culture"}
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


static func _manage_council_and_espionage(state: GameState, vis: GameState, ruleset: Ruleset, nid: String, events: Array[Dictionary], skill: String) -> void:
	# 1. Cast ballot if a Council of Sovereigns vote is open
	var av: Dictionary = state.world_council.get("active_vote", {}) as Dictionary
	if not av.is_empty():
		var votes_d: Dictionary = av.get("votes", {}) as Dictionary
		if not votes_d.has(nid):
			var pick: String = EspionageCouncilProcessor.choose_ai_council_vote(state, ruleset, nid)
			if not pick.is_empty():
				var vres: Dictionary = CommandProcessor.execute(state, ruleset, {
					"type": "cast_council_vote",
					"nation_id": nid,
					"option_id": pick,
				})
				if bool(vres.get("ok", false)):
					events.append_array(vres.get("events", []))

	# 2. Deploy a Royal Agent if flush with Gold and not on Novice difficulty
	if skill == "novice" or state.turn < 14:
		return
	var nation: Dictionary = state.nations.get(nid, {}) as Dictionary
	var treas: int = int(nation.get("treasury", 0))
	if treas < 95:
		return
	var cap: int = EspionageCouncilProcessor.get_spy_cap(state, ruleset, nid)
	var active_m: Array[Dictionary] = EspionageCouncilProcessor.get_nation_active_missions(state, nid)
	if active_m.size() >= cap:
		return

	# Pick a met rival (prefer wartime foe for Sabotage, else tech leader for Steal Eureka / Intel)
	var war_target: String = ""
	var tech_target: String = ""
	var best_techs: int = (nation.get("unlocked_techs", []) as Array).size()
	for other: String in state.nation_order:
		if other == nid or state.is_raider_nation(other) or not state.has_met(nid, other):
			continue
		var on: Dictionary = state.nations.get(other, {}) as Dictionary
		if bool(on.get("eliminated", false)) or state.get_nation_cities(other).is_empty():
			continue
		if state.are_at_war(nid, other) and war_target.is_empty():
			war_target = other
		var ot_cnt: int = (on.get("unlocked_techs", []) as Array).size()
		if ot_cnt > best_techs:
			best_techs = ot_cnt
			tech_target = other

	var chosen_target: String = ""
	var chosen_mission: String = ""
	if not war_target.is_empty() and treas >= 110:
		chosen_target = war_target
		chosen_mission = "sabotage"
	elif not tech_target.is_empty() and treas >= 100:
		chosen_target = tech_target
		chosen_mission = "steal_eureka"
	if chosen_target.is_empty():
		return

	# Fog-honest: target first explored rival city if known (otherwise skip!)
	var target_cid: String = ""
	for c: Dictionary in vis.get_nation_cities(chosen_target):
		target_cid = str(c["id"])
		break
	if target_cid.is_empty():
		return
	var sres: Dictionary = CommandProcessor.execute(state, ruleset, {
		"type": "deploy_spy_mission",
		"target_nation_id": chosen_target,
		"target_city_id": target_cid,
		"mission_type": chosen_mission,
	})
	if bool(sres.get("ok", false)):
		events.append_array(sres.get("events", []))


