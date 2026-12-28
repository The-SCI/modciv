class_name EventProcessor
extends RefCounted
## Technology research, ordered tech pathing, Eureka boosts, Policies, and Era/World/Hero Dilemmas.

static func _cmd_set_research(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var tech_id: String = str(cmd.get("tech_id", ""))
	var tdef: Dictionary = ruleset.get_tech(tech_id)
	if tdef.is_empty():
		return CommandProcessor._fail("Unknown technology '%s'." % tech_id)

	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	if unlocked.has(tech_id):
		return CommandProcessor._fail("Technology already researched.")
	for pre_var: Variant in tdef.get("prerequisites", []):
		if not unlocked.has(str(pre_var)):
			return CommandProcessor._fail("Missing prerequisite '%s'." % str(pre_var))

	nation["current_tech_id"] = tech_id
	nation["research_queue"] = []
	return CommandProcessor._ok([{"type": "research_changed", "nation_id": active_nid, "tech_id": tech_id}])


static func compute_ordered_tech_path(ruleset: Ruleset, unlocked: Array, target_tech_id: String) -> Array[String]:
	## Returns topologically ordered unresearched prerequisites ending with target_tech_id.
	if not ruleset.technologies.has(target_tech_id) or unlocked.has(target_tech_id):
		return []
	var order: Array[String] = []
	var visiting: Dictionary = {}
	var visited: Dictionary = {}
	_dfs_tech_path(ruleset, unlocked, target_tech_id, visiting, visited, order)
	return order


static func _dfs_tech_path(
	ruleset: Ruleset,
	unlocked: Array,
	tid: String,
	visiting: Dictionary,
	visited: Dictionary,
	order: Array[String]
) -> void:
	if visited.has(tid) or visiting.has(tid) or unlocked.has(tid) or not ruleset.technologies.has(tid):
		return
	visiting[tid] = true
	var prereqs: Array[String] = []
	for p_v: Variant in ruleset.get_tech(tid).get("prerequisites", []):
		var pid: String = str(p_v)
		if ruleset.technologies.has(pid) and not unlocked.has(pid):
			prereqs.append(pid)
	prereqs.sort_custom(func(a: String, b: String) -> bool:
		var ta: Dictionary = ruleset.get_tech(a)
		var tb: Dictionary = ruleset.get_tech(b)
		var ea: int = ruleset.get_era_order(str(ta.get("era", "")))
		var eb: int = ruleset.get_era_order(str(tb.get("era", "")))
		if ea != eb:
			return ea < eb
		var ca: int = int(ta.get("cost", 30))
		var cb: int = int(tb.get("cost", 30))
		if ca != cb:
			return ca < cb
		return a < b
	)
	for pid: String in prereqs:
		_dfs_tech_path(ruleset, unlocked, pid, visiting, visited, order)
	visiting.erase(tid)
	visited[tid] = true
	order.append(tid)


static func _cmd_set_research_path(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var target_id: String = str(cmd.get("tech_id", ""))
	var tdef: Dictionary = ruleset.get_tech(target_id)
	if tdef.is_empty():
		return CommandProcessor._fail("Unknown technology '%s'." % target_id)

	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	if unlocked.has(target_id):
		return CommandProcessor._fail("Technology already researched.")

	var path: Array[String] = compute_ordered_tech_path(ruleset, unlocked, target_id)
	if path.is_empty():
		return CommandProcessor._fail("Could not build valid research path to '%s'." % target_id)

	nation["current_tech_id"] = path[0]
	var q: Array[String] = []
	for i: int in range(1, path.size()):
		q.append(path[i])
	nation["research_queue"] = q
	return CommandProcessor._ok([{"type": "research_path_set", "nation_id": active_nid, "tech_id": path[0], "target_tech_id": target_id, "path": path}])


static func _cmd_adopt_policy(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var pid: String = str(cmd.get("policy_id", ""))
	var pdef: Dictionary = ruleset.get_policy(pid)
	if pdef.is_empty():
		return CommandProcessor._fail("Unknown policy '%s'." % pid)

	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var active_policies: Array = nation.get("active_policies", []) as Array
	if active_policies.has(pid):
		return CommandProcessor._fail("Policy '%s' already adopted." % pid)

	for pre: Variant in pdef.get("prerequisites", []):
		if not active_policies.has(str(pre)):
			return CommandProcessor._fail("Requires policy '%s' first." % str(pre))

	for excl: Variant in pdef.get("mutually_exclusive", []):
		var excl_id: String = str(excl)
		if active_policies.has(excl_id):
			var excl_name: String = str(ruleset.get_policy(excl_id).get("name", excl_id))
			return CommandProcessor._fail("Mutually exclusive with adopted doctrine '%s'." % excl_name)

	var cost: int = CommandProcessor.get_scaled_cost(state, int(pdef.get("cost", 20)))
	if int(nation.get("policy_points", 0)) < cost:
		return CommandProcessor._fail("Need %d policy points (have %d)." % [cost, int(nation.get("policy_points", 0))])

	nation["policy_points"] = int(nation["policy_points"]) - cost
	active_policies.append(pid)
	nation["active_policies"] = active_policies
	var events: Array[Dictionary] = [{
		"type": "policy_adopted",
		"nation_id": active_nid,
		"policy_id": pid,
	}]
	CommandProcessor._apply_city_state_passive_influence(state, ruleset, active_nid, "passive_policy_inf", "adopted a Policy", events)
	return CommandProcessor._ok(events)


static func is_tech_boosted(state: GameState, ruleset: Ruleset, nation_id: String, tech_id: String) -> bool:
	if state == null or ruleset == null or tech_id.is_empty():
		return false
	if not state.is_mechanic_enabled("eureka_boosts", ruleset, true):
		return false
	var nation: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	return (nation.get("boosted_techs", []) as Array).has(tech_id)


static func get_tech_research_cost(state: GameState, ruleset: Ruleset, nation_id: String, tech_id: String) -> int:
	var tdef: Dictionary = ruleset.get_tech(tech_id)
	var raw_cost: int = maxi(1, CommandProcessor.get_scaled_cost(state, int(tdef.get("cost", 30))))
	if is_tech_boosted(state, ruleset, nation_id, tech_id):
		var disc_pct: float = clampf(float(ruleset.config.get("eureka_discount_pct", 30)), 0.0, 80.0) / 100.0
		return maxi(1, int(roundf(float(raw_cost) * (1.0 - disc_pct))))
	return raw_cost


static func trigger_eureka_check(
	state: GameState,
	ruleset: Ruleset,
	nation_id: String,
	trigger_type: String,
	target: String,
	events: Array[Dictionary]
) -> void:
	if state == null or ruleset == null or nation_id.is_empty() or state.is_raider_nation(nation_id):
		return
	if not state.is_mechanic_enabled("eureka_boosts", ruleset, true):
		return
	if not state.nations.has(nation_id):
		return
	var nation: Dictionary = state.nations[nation_id] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var boosted: Array = nation.get("boosted_techs", []) as Array
	var disc_pct: int = int(ruleset.config.get("eureka_discount_pct", 30))

	var tids: Array[String] = []
	for k: Variant in ruleset.technologies.keys():
		tids.append(str(k))
	tids.sort()
	for tid: String in tids:
		if unlocked.has(tid) or boosted.has(tid):
			continue
		var tdef: Dictionary = ruleset.get_tech(tid)
		var bt_v: Variant = tdef.get("boost_trigger", null)
		if not (bt_v is Dictionary):
			continue
		var bt: Dictionary = bt_v as Dictionary
		if str(bt.get("type", "")) != trigger_type:
			continue
		var bt_tgt: String = str(bt.get("target", ""))
		var matched: bool = false
		if bt_tgt.is_empty():
			matched = true
		elif trigger_type == "pop_reached" or trigger_type == "city_count":
			matched = int(target) >= int(bt_tgt)
		else:
			matched = (target == bt_tgt)
		if not matched:
			continue
		boosted.append(tid)
		nation["boosted_techs"] = boosted
		var tname: String = str(tdef.get("name", tid.capitalize()))
		events.append({
			"type": "eureka_triggered",
			"nation_id": nation_id,
			"tech_id": tid,
			"tech_name": tname,
			"discount_pct": disc_pct,
		})
		state.record_turn_event(nation_id, "tech", "⚡ Eureka! %s boosted (-%d%% Science)" % [tname, disc_pct])


static func get_pending_dilemma(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	if state == null or ruleset == null or nation_id.is_empty():
		return {}
	if not state.is_mechanic_enabled("dilemmas", ruleset, true):
		return {}
	if ruleset.dilemmas.is_empty() and ruleset.world_events.is_empty() and ruleset.heroes.is_empty():
		return {}
	var drec: Dictionary = state.dilemma_state.get(nation_id, {}) as Dictionary
	var pid: String = str(drec.get("pending", ""))
	if pid.is_empty():
		return {}
	var ev: Dictionary = ruleset.get_cinematic_event(pid)
	if ev.is_empty():
		return {}
	if bool(ev.get("is_hero_arrival", false)):
		var out: Dictionary = ev.duplicate(true)
		var ctx: Dictionary = state.hero_state.get("pending_arrival_" + nation_id, {}) as Dictionary
		var hid: String = str(ctx.get("hero_id", out.get("hero_id", "")))
		var cap_name: String = str(ctx.get("capital_name", "your capital"))
		var chance_pct: float = float(ctx.get("chance_pct", 3.5))
		var one_in_n: int = int(ctx.get("one_in_n", 28))
		var reason: String = str(ctx.get("reason", WorldSystems.build_hero_arrival_reason(state, ruleset, nation_id, hid, cap_name)))
		var tmpl: String = str(out.get("flavor_template", out.get("flavor", "")))
		out["flavor"] = tmpl.replace("{capital}", cap_name).replace("{reason}", reason).replace("{chance_pct}", "%.1f" % chance_pct).replace("{one_in_n}", str(one_in_n))
		out["arrival_chance_pct"] = chance_pct
		out["arrival_one_in_n"] = one_in_n
		out["rarity_badge_text"] = "★ MYTHIC HERO ARRIVAL  •  %.1f%% RARE CHANCE (1-IN-%d TURNS)" % [chance_pct, one_in_n]
		return out
	return ev


static func format_dilemma_effects_preview(ruleset: Ruleset, nation_id: String, eff: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var sp_hero: String = str(eff.get("spawn_specific_hero", ""))
	if not sp_hero.is_empty() and ruleset != null:
		var hdef_p: Dictionary = ruleset.get_hero(sp_hero)
		var hname_p: String = str(hdef_p.get("name", sp_hero))
		var hmode: String = str(eff.get("hero_bonus_mode", "standard"))
		var has_ch: bool = int(hdef_p.get("power_charges", -1)) > 0
		if hmode == "empowered":
			parts.append("★ Recruit %s (%s)" % [hname_p, "+1 Charge & +20 HP" if has_ch else "+3 STR & +20 HP"])
		elif hmode == "iron":
			parts.append("★ Recruit %s (%s)" % [hname_p, "+1 Charge" if has_ch else "+4 STR"])
		else:
			parts.append("★ Recruit %s" % hname_p)
	var g: int = int(eff.get("gold", 0))
	if g != 0:
		parts.append("%s%d 🪙" % ["+" if g > 0 else "", g])
	var sci: int = int(eff.get("science_progress", 0))
	if sci != 0:
		parts.append("%s%d 🔬" % ["+" if sci > 0 else "", sci])
	var pol: int = int(eff.get("policy_points", 0))
	if pol != 0:
		parts.append("%s%d 🎭" % ["+" if pol > 0 else "", pol])
	var prod_b: int = int(eff.get("production_boost_capital", 0))
	if prod_b > 0:
		parts.append("+%d ⚒ Capital Prod" % prod_b)
	var pop: int = int(eff.get("free_pop_capital", 0))
	if pop > 0:
		parts.append("+%d Capital Pop" % pop)
	var fu: String = str(eff.get("free_unit", ""))
	if not fu.is_empty() and ruleset != null:
		var res_u: String = ruleset.resolve_unit_for_nation(fu, nation_id)
		var uname: String = str(ruleset.get_unit(res_u).get("name", res_u.capitalize()))
		parts.append("Free %s" % uname)
	var heal: int = int(eff.get("heal_all_units", 0))
	if heal > 0:
		parts.append("+%d HP all units" % heal)
	var stab_d: int = int(eff.get("stability_delta", 0))
	var stab_t: int = maxi(1, int(eff.get("stability_turns", 6)))
	if stab_d != 0:
		parts.append("%s%d Stability (%dT)" % ["+" if stab_d > 0 else "", stab_d, stab_t])
	var ga: int = int(eff.get("golden_age_turns", 0))
	if ga > 0:
		parts.append("+%dT 🌟 Golden Age" % ga)
	var op: int = int(eff.get("opinion_all", 0))
	if op != 0:
		parts.append("%s%d Opinion (met civs)" % ["+" if op > 0 else "", op])
	var cs_inf: int = int(eff.get("city_state_inf_all", 0))
	if cs_inf != 0:
		parts.append("%s%d 🏰 City-State Inf" % ["+" if cs_inf > 0 else "", cs_inf])
	if bool(eff.get("free_eureka", false)):
		parts.append("⚡ Free Tech Eureka")
	var h_ch: int = int(eff.get("spawn_hero_chance", 0))
	if h_ch > 0:
		parts.append("★ Summons Great Hero Event" if h_ch >= 100 else "★ %d%% Hero Arrival Omen" % h_ch)
	var sr: int = int(eff.get("spawn_raiders", 0))
	if sr > 0:
		parts.append("⚠ %d Frontier Raider%s" % [sr, "s" if sr > 1 else ""])
	return "  •  ".join(parts) if not parts.is_empty() else "No immediate effect"


static func _dilemma_trigger_met(state: GameState, nation_id: String, trig: Dictionary) -> bool:
	var ttype: String = str(trig.get("type", ""))
	var ttgt: String = str(trig.get("target", ""))
	var nation: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	var cities: Array[Dictionary] = state.get_nation_cities(nation_id)
	match ttype:
		"era_entered":
			return str(nation.get("era_id", "ancient")) == ttgt
		"tech_unlocked":
			return (nation.get("unlocked_techs", []) as Array).has(ttgt)
		"city_count":
			return cities.size() >= int(ttgt)
		"pop_reached":
			var req_pop: int = int(ttgt)
			for c: Dictionary in cities:
				if int(c.get("population", 1)) >= req_pop:
					return true
			return false
		"first_war":
			for other: String in state.nation_order:
				if other != nation_id and not state.is_raider_nation(other) and state.are_at_war(nation_id, other):
					return true
			return false
		"wonder_built":
			for w_v: Variant in state.completed_wonders.values():
				if w_v is Dictionary and str((w_v as Dictionary).get("nation_id", "")) == nation_id:
					return true
			return false
		"golden_age":
			return int(nation.get("golden_age_turns", 0)) > 0
		_:
			return false


static func _evaluate_nation_dilemmas(state: GameState, ruleset: Ruleset, nation_id: String, events: Array[Dictionary]) -> void:
	if state == null or ruleset == null or nation_id.is_empty() or state.is_raider_nation(nation_id):
		return
	if not state.is_mechanic_enabled("dilemmas", ruleset, true) or ruleset.dilemmas.is_empty():
		return
	if state.get_nation_cities(nation_id).is_empty():
		return
	var drec: Dictionary = state.dilemma_state.get(nation_id, {"last_turn": -999, "seen": [], "pending": ""}) as Dictionary
	if not str(drec.get("pending", "")).is_empty():
		return
	var cooldown: int = maxi(1, int(ruleset.config.get("dilemma_cooldown_turns", 12)))
	var last_t: int = int(drec.get("last_turn", -999))
	if last_t >= 0 and (state.turn - last_t) < cooldown:
		return
	var seen: Array = drec.get("seen", []) as Array

	var dids: Array[String] = []
	for k: Variant in ruleset.dilemmas.keys():
		dids.append(str(k))
	dids.sort()
	for did: String in dids:
		if seen.has(did):
			continue
		var d: Dictionary = ruleset.get_dilemma(did)
		var trig: Dictionary = d.get("trigger", {}) as Dictionary
		if _dilemma_trigger_met(state, nation_id, trig):
			drec["pending"] = did
			state.dilemma_state[nation_id] = drec
			events.append({
				"type": "dilemma_triggered",
				"nation_id": nation_id,
				"dilemma_id": did,
				"title": str(d.get("title", did)),
				"rarity": str(d.get("rarity", "common")),
				"is_world_event": false,
			})
			state.record_turn_event(nation_id, "diplomacy", "⚖ Era Dilemma: %s" % str(d.get("title", did)))
			return


static func _cmd_choose_dilemma(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var d: Dictionary = get_pending_dilemma(state, ruleset, active_nid)
	if d.is_empty():
		return CommandProcessor._fail("No pending dilemma to resolve.")
	var choices: Array = d.get("choices", []) as Array
	var idx: int = int(cmd.get("choice_index", -1))
	if idx < 0 or idx >= choices.size():
		return CommandProcessor._fail("Invalid dilemma choice index.")

	var ch: Dictionary = choices[idx] as Dictionary
	var raw_eff: Dictionary = ch.get("effects", {}) as Dictionary
	var is_world_ev: bool = ruleset.world_events.has(str(d.get("id", "")))
	var is_hero_arr: bool = bool(d.get("is_hero_arrival", false))
	var eff: Dictionary = WorldSystems.compute_adaptive_event_effects(state, active_nid, raw_eff) if (is_world_ev or is_hero_arr) else raw_eff
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	var g_delta: int = int(eff.get("gold", 0))
	if g_delta < 0 and int(nation.get("treasury", 0)) < -g_delta:
		if is_world_ev or is_hero_arr:
			g_delta = -int(nation.get("treasury", 0))
		else:
			return CommandProcessor._fail("Insufficient treasury (%d needed)." % (-g_delta))

	var events: Array[Dictionary] = []
	if g_delta != 0:
		nation["treasury"] = maxi(0, int(nation.get("treasury", 0)) + g_delta)
		var sp_g: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
		sp_g[curr_yid] = int(nation["treasury"])
		nation["yield_stockpiles"] = sp_g

	var sci_d: int = int(eff.get("science_progress", 0))
	if sci_d > 0:
		nation["science_progress"] = int(nation.get("science_progress", 0)) + sci_d
		var sci_yid: String = ruleset.get_yield_id_for_role("research", "science")
		var sp_s: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
		sp_s[sci_yid] = int(sp_s.get(sci_yid, 0)) + sci_d
		nation["yield_stockpiles"] = sp_s

	var pol_d: int = int(eff.get("policy_points", 0))
	if pol_d != 0:
		nation["policy_points"] = maxi(0, int(nation.get("policy_points", 0)) + pol_d)
		if pol_d > 0:
			var exp_yid: String = ruleset.get_yield_id_for_role("expansion", "culture")
			var sp_c: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
			sp_c[exp_yid] = int(sp_c.get(exp_yid, 0)) + pol_d
			nation["yield_stockpiles"] = sp_c

	# Capital city lookup for population / unit / production boosts
	var cap_city: Dictionary = {}
	var my_cities: Array[Dictionary] = state.get_nation_cities(active_nid)
	for c: Dictionary in my_cities:
		if bool(c.get("is_capital", false)):
			cap_city = c
			break
	if cap_city.is_empty() and not my_cities.is_empty():
		cap_city = my_cities[0]

	var prod_b: int = int(eff.get("production_boost_capital", 0))
	if prod_b > 0 and not cap_city.is_empty():
		cap_city["production_stored"] = int(cap_city.get("production_stored", 0)) + prod_b

	var pop_d: int = int(eff.get("free_pop_capital", 0))
	if pop_d > 0 and not cap_city.is_empty():
		cap_city["population"] = int(cap_city.get("population", 1)) + pop_d
		CommandProcessor.compute_city_yields(state, ruleset, cap_city)
		trigger_eureka_check(state, ruleset, active_nid, "pop_reached", str(int(cap_city["population"])), events)

	var fu: String = str(eff.get("free_unit", ""))
	if not fu.is_empty() and not cap_city.is_empty() and ruleset.units.has(fu):
		var resolved_u: String = ruleset.resolve_unit_for_nation(fu, active_nid)
		if not (bool(nation.get("is_ai", false)) and ruleset.is_unit_player_only(resolved_u)):
			var spawned: Dictionary = CommandProcessor._spawn_trained_unit(state, ruleset, cap_city, resolved_u)
			CommandProcessor.recompute_visibility(state, ruleset, active_nid)
			events.append({"type": "unit_trained", "city_id": str(cap_city["id"]), "unit_id": str(spawned["id"]), "type_id": resolved_u, "from_dilemma": true})

	var sp_hero: String = str(eff.get("spawn_specific_hero", ""))
	if not sp_hero.is_empty():
		var hmode: String = str(eff.get("hero_bonus_mode", "standard"))
		WorldSystems.complete_hero_arrival_spawn(state, ruleset, active_nid, sp_hero, hmode, events)

	var heal_amt: int = int(eff.get("heal_all_units", 0))
	if heal_amt > 0:
		for u: Dictionary in state.get_nation_units(active_nid):
			u["hp"] = mini(int(u.get("max_hp", 100)), int(u.get("hp", 100)) + heal_amt)

	var stab_d: int = int(eff.get("stability_delta", 0))
	var stab_t: int = maxi(1, int(eff.get("stability_turns", 6)))
	if stab_d != 0:
		nation["dilemma_stability_delta"] = stab_d
		nation["dilemma_stability_until"] = state.turn + stab_t - 1
		for c2: Dictionary in my_cities:
			CommandProcessor.compute_city_stability(state, ruleset, c2)

	var ga_d: int = int(eff.get("golden_age_turns", 0))
	if ga_d > 0:
		nation["golden_age_turns"] = int(nation.get("golden_age_turns", 0)) + ga_d

	var op_d: int = int(eff.get("opinion_all", 0))
	if op_d != 0:
		for other: String in state.nation_order:
			if other != active_nid and not state.is_raider_nation(other) and state.has_met(active_nid, other):
				state.add_diplomacy_modifier(active_nid, other, "dilemma_edict", "Imperial Edict", op_d, state.turn + 20)

	var cs_inf_d: int = int(eff.get("city_state_inf_all", 0))
	if cs_inf_d != 0:
		for cs_v: Variant in state.city_states.values():
			var cs: Dictionary = cs_v as Dictionary
			if bool(cs.get("annexed", false)) or not (cs.get("met_by", []) as Array).has(active_nid):
				continue
			var inf_m: Dictionary = cs.get("influence", {}) as Dictionary
			inf_m[active_nid] = maxi(0, int(inf_m.get(active_nid, 0)) + cs_inf_d)
			cs["influence"] = inf_m
			CommandProcessor._recompute_city_state_suzerain(state, ruleset, cs, events)

	if bool(eff.get("free_eureka", false)):
		var unl_e: Array = nation.get("unlocked_techs", []) as Array
		var bst_e: Array = nation.get("boosted_techs", []) as Array
		for tid_v: Variant in ruleset.technologies.keys():
			var tid_s: String = str(tid_v)
			if not unl_e.has(tid_s) and not bst_e.has(tid_s):
				bst_e.append(tid_s)
				nation["boosted_techs"] = bst_e
				break

	var sr_cnt: int = int(eff.get("spawn_raiders", 0))
	if sr_cnt > 0 and not cap_city.is_empty() and state.nations.has("__raiders__"):
		var cpos_r: Vector2i = Vector2i(int(cap_city["x"]), int(cap_city["y"]))
		var r_type: String = "warrior"
		if str(nation.get("era_id", "ancient")) == "medieval" and ruleset.units.has("horseman"):
			r_type = "horseman"
		elif str(nation.get("era_id", "ancient")) == "renaissance" and ruleset.units.has("swordsman"):
			r_type = "swordsman"
		if not ruleset.units.has(r_type) or ruleset.is_unit_player_only(r_type):
			r_type = ""
			for uid_r_v: Variant in ruleset.units.keys():
				var uid_r: String = str(uid_r_v)
				if not ruleset.is_unit_player_only(uid_r) and float(ruleset.get_unit(uid_r).get("strength", 0)) > 0.0:
					r_type = uid_r
					break
		if not r_type.is_empty():
			var spawned_r: int = 0
			for ring_cell: Vector2i in HexMath.get_spiral(cpos_r, 4, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
				if spawned_r >= sr_cnt:
					break
				if HexMath.hex_distance_map(cpos_r, ring_cell, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < 3:
					continue
				var rt: Dictionary = state.get_tile(ring_cell)
				var rtd: Dictionary = ruleset.get_terrain(str(rt.get("terrain", "")))
				if bool(rtd.get("passable", true)) and str(rtd.get("domain", "land")) == "land" and state.get_units_at(ring_cell).is_empty() and str(rt.get("city_id", "")).is_empty():
					CommandProcessor.spawn_unit_instance(state, ruleset, "__raiders__", r_type, ring_cell, 0)
					spawned_r += 1

	var did: String = str(d.get("id", ""))
	var drec: Dictionary = state.dilemma_state.get(active_nid, {"last_turn": state.turn, "seen": [], "pending": ""}) as Dictionary
	var seen: Array = drec.get("seen", []) as Array
	if not seen.has(did):
		seen.append(did)
	drec["seen"] = seen
	if not is_world_ev and not is_hero_arr:
		drec["last_turn"] = state.turn
	drec["pending"] = ""
	state.dilemma_state[active_nid] = drec

	# Trigger any World Event Hero summon AFTER clearing pending so its Hero Arrival Event queues cleanly!
	var hero_ch: int = int(eff.get("spawn_hero_chance", 0))
	if hero_ch > 0:
		var hrng: RandomNumberGenerator = RandomNumberGenerator.new()
		hrng.seed = int(hash("%d|%s|%d|ev_hero" % [state.rng_seed, active_nid, state.turn]))
		if hero_ch >= 100 or hrng.randi_range(1, 100) <= hero_ch:
			WorldSystems.try_spawn_random_hero(state, ruleset, active_nid, events, true)
		else:
			WorldSystems.grant_hero_momentum(state, active_nid, 22)

	var summary_eff: String = format_dilemma_effects_preview(ruleset, active_nid, eff)
	events.append({
		"type": "dilemma_resolved",
		"nation_id": active_nid,
		"dilemma_id": did,
		"title": str(d.get("title", did)),
		"mysterious_title": str(d.get("mysterious_title", d.get("title", did))),
		"rarity": str(d.get("rarity", "common")),
		"is_world_event": is_world_ev,
		"is_hero_arrival": is_hero_arr,
		"hero_id": str(d.get("hero_id", "")),
		"scene_bg": str(d.get("scene_bg", "")),
		"flavor": str(d.get("flavor", "")),
		"rarity_badge_text": str(d.get("rarity_badge_text", "")),
		"arrival_chance_pct": float(d.get("arrival_chance_pct", 0.0)),
		"choice_index": idx,
		"choice_label": str(ch.get("label", "")),
		"choice_tone": str(ch.get("tone", "")),
		"moral_mark": str(ch.get("moral_mark", "")),
		"chronicle_verb": str(ch.get("chronicle_verb", "")),
		"summary": summary_eff,
	})
	state.record_turn_event(active_nid, "diplomacy", "⚖ %s → %s (%s)" % [str(d.get("title", did)), str(ch.get("label", "")), summary_eff])
	CommandProcessor._check_victory(state, ruleset, events)
	return CommandProcessor._ok(events)


# ==============================================================================
# W4.3 INDEPENDENT CITY-STATES & W4.5 ANTI-RUNAWAY COALITION DETECTION
# ==============================================================================
