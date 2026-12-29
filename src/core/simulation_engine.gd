class_name SimulationEngine
extends RefCounted
## High-level headless facade coordinating GameState, Ruleset, MapGenerator,
## CommandProcessor, CombatResolver, and AIController across any total-conversion ruleset.
## Includes 1-Tap Safe Undo stack, Smart Primary Action cycling, Policy Impact Preview,
## Victory Progress tracking, and "Previously On..." Session Resume Recap.

signal events_emitted(events: Array[Dictionary])

const MAX_UNDO_DEPTH: int = 12

var ruleset: Ruleset
var state: GameState
var _undo_stack: Array[Dictionary] = []
var strict_undo: bool = false


func _init(p_ruleset: Ruleset = null) -> void:
	ruleset = p_ruleset if p_ruleset != null else Ruleset.new()


func new_game(
	width: int,
	height: int,
	seed_value: int,
	human_nation_id: String,
	ai_count: int = 3,
	wrap_x: bool = true,
	match_config: Dictionary = {}
) -> void:
	var all_nations: Array[String] = []
	for k: Variant in ruleset.nations.keys():
		all_nations.append(str(k))
	all_nations.sort()

	var picked: Array[String] = []
	if ruleset.nations.has(human_nation_id):
		picked.append(human_nation_id)
	elif not all_nations.is_empty():
		human_nation_id = all_nations[0]
		picked.append(human_nation_id)

	for nid: String in all_nations:
		if picked.size() >= ai_count + 1:
			break
		if nid != human_nation_id:
			picked.append(nid)

	state = MapGenerator.generate(ruleset, width, height, seed_value, picked, human_nation_id, wrap_x, match_config)
	_undo_stack.clear()
	var scen_id: String = str(match_config.get("scenario_id", ""))
	if not scen_id.is_empty():
		ScenarioCatalog.apply_scenario_to_state(state, ruleset, scen_id)
	for nid: String in state.nation_order:
		CommandProcessor.recompute_visibility(state, ruleset, nid)
	EspionageCouncilProcessor.record_turn_history_snapshot(state, ruleset, true)


func dispatch(command: Dictionary, record_undo: bool = true) -> Dictionary:
	if state == null:
		return {"ok": false, "error": "No active match.", "events": [] as Array[Dictionary]}

	var cmd_type: String = str(command.get("type", ""))
	var active_n: Dictionary = state.get_active_nation()
	var is_human_turn: bool = not bool(active_n.get("is_ai", false))
	var pre_snapshot: Dictionary = {}
	var pre_explored_count: int = 0
	if record_undo and is_human_turn and cmd_type != "end_turn":
		pre_snapshot = state.to_dict()
		if strict_undo:
			pre_explored_count = _count_explored_tiles(state.get_active_nation_id())

	var result: Dictionary = CommandProcessor.execute(state, ruleset, command)
	if bool(result.get("ok", false)):
		if cmd_type == "end_turn":
			_undo_stack.clear()
		elif not pre_snapshot.is_empty():
			var revealed_new_fog: bool = strict_undo and _count_explored_tiles(state.get_active_nation_id()) > pre_explored_count
			var is_combat: bool = strict_undo and (cmd_type in ["attack_unit", "attack_city", "city_bombard"])
			if revealed_new_fog or is_combat:
				_undo_stack.clear()
			else:
				_undo_stack.append({"label": cmd_type, "state": pre_snapshot})
				if _undo_stack.size() > MAX_UNDO_DEPTH:
					_undo_stack.pop_front()

		var evs: Array[Dictionary] = result.get("events", [])
		if not evs.is_empty():
			events_emitted.emit(evs)
	return result


func can_undo() -> bool:
	return state != null and not _undo_stack.is_empty() and state.winner_nation_id.is_empty()


func undo_last_action() -> Dictionary:
	if not can_undo():
		return {"ok": false, "error": "Nothing to undo.", "events": [] as Array[Dictionary]}
	var entry: Dictionary = _undo_stack.pop_back() as Dictionary
	state = GameState.from_dict(entry["state"] as Dictionary)
	var evs: Array[Dictionary] = [{"type": "action_undone", "undone_command": str(entry.get("label", ""))}]
	events_emitted.emit(evs)
	return {"ok": true, "error": "", "events": evs}


func clear_undo_stack() -> void:
	_undo_stack.clear()


func _count_explored_tiles(nid: String) -> int:
	var c: int = 0
	for t: Dictionary in state.tiles:
		if (t["explored_by"] as Array).has(nid):
			c += 1
	return c


func has_pending_ai_turn() -> bool:
	if state == null or not state.winner_nation_id.is_empty():
		return false
	var active: Dictionary = state.get_active_nation()
	return not active.is_empty() and bool(active.get("is_ai", false))


func get_pending_ai_turn_info(viewer_nid: String = "") -> Dictionary:
	## Returns active AI nation's display name, leader, colors, emblem, and 1-based AI turn index for HUD banner.
	## Masks undiscovered civilizations to neutral anonymous 'Unmet Civilization' until discovered!
	if not has_pending_ai_turn():
		return {}
	var active_nid: String = state.get_active_nation_id()
	var v_nid: String = _resolve_viewer_nation_id(viewer_nid)
	var dinfo: Dictionary = state.get_display_nation_info(v_nid, active_nid)
	var ai_ids: Array[String] = []
	for nid: String in state.nation_order:
		var nd: Dictionary = state.nations.get(nid, {}) as Dictionary
		if bool(nd.get("is_ai", false)) and not bool(nd.get("eliminated", false)):
			ai_ids.append(nid)
	var ai_idx: int = ai_ids.find(active_nid) + 1
	if ai_idx <= 0:
		ai_idx = 1
	return {
		"nation_id": active_nid,
		"name": str(dinfo["name"]),
		"leader": str(dinfo["leader"]),
		"color": str(dinfo["color"]),
		"accent_color": str(dinfo["accent_color"]),
		"emblem": str(dinfo["emblem"]),
		"met": bool(dinfo["met"]),
		"is_raider": state.is_raider_nation(active_nid),
		"ai_index": ai_idx,
		"ai_total": maxi(1, ai_ids.size()),
		"turn": state.turn,
	}


func step_single_ai_turn() -> Array[Dictionary]:
	## Executes exactly ONE active AI nation's turn and returns emitted events for live visual playback.
	if not has_pending_ai_turn():
		return []
	_undo_stack.clear()
	var evs: Array[Dictionary] = AIController.play_turn(state, ruleset)
	if not evs.is_empty():
		events_emitted.emit(evs)
	return evs


func run_ai_turns_until_human() -> Array[Dictionary]:
	var collected: Array[Dictionary] = []
	if state == null:
		return collected
	_undo_stack.clear()
	var safety: int = state.nation_order.size() + 2
	while safety > 0 and has_pending_ai_turn():
		var evs: Array[Dictionary] = AIController.play_turn(state, ruleset)
		collected.append_array(evs)
		safety -= 1
	if not collected.is_empty():
		events_emitted.emit(collected)
	return collected


func get_nation_income(nation_id: String) -> Dictionary:
	var totals: Dictionary = ruleset.make_zero_yields()
	if state == null:
		return totals
	var yids: Array[String] = ruleset.get_yield_ids()
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	var sci_yid: String = ruleset.get_yield_id_for_role("research", "science")
	var nat_ab: Array = CommandProcessor.collect_nation_abilities(state, ruleset, nation_id)
	var acc_res: Dictionary = CommandProcessor.get_nation_accessible_resources(state, ruleset, nation_id)
	for city: Dictionary in state.get_nation_cities(nation_id):
		var cy: Dictionary = CityProcessor.compute_city_yields(state, ruleset, city, nat_ab, acc_res)
		var is_puppet: bool = bool(city.get("is_puppet", false))
		for k: String in yids:
			var val: int = int(cy.get(k, 0))
			if is_puppet and (k == curr_yid or k == sci_yid):
				val = int(round(float(val) * 0.75))
			totals[k] = int(totals.get(k, 0)) + val
	totals[curr_yid] = int(totals.get(curr_yid, 0)) - CommandProcessor.compute_nation_unit_upkeep(state, ruleset, nation_id)
	var intl_trade: Dictionary = CommandProcessor.get_nation_international_trade_yields(state, ruleset, nation_id)
	var lux_bonus: Dictionary = CommandProcessor.get_nation_luxury_bonus_yields(state, ruleset, nation_id)
	var cs_bonus: Dictionary = CommandProcessor.get_nation_suzerain_yields(state, ruleset, nation_id)
	for k: String in yids:
		totals[k] = int(totals.get(k, 0)) + int(intl_trade.get(k, 0)) + int(lux_bonus.get(k, 0)) + int(cs_bonus.get(k, 0))
	var rp_mult: float = CommandProcessor.get_research_pact_bonus_mult(state, nation_id)
	if rp_mult > 1.0 and int(totals.get(sci_yid, 0)) > 0:
		totals[sci_yid] = int(round(float(totals[sci_yid]) * rp_mult))
	return totals


func get_nation_trade_summary(nation_id: String) -> Dictionary:
	## Returns Trade Route capacity, active routes (with computed yields), candidate new routes,
	## and Strategic/Luxury supply status for the Empire Trade Hub.
	if state == null or not state.nations.has(nation_id):
		return {"cap": 1, "active_routes": [], "candidates": [], "accessible": {}, "active_deals": []}
	var cap: int = CommandProcessor.get_nation_trade_route_cap(state, ruleset, nation_id)
	var active_routes: Array[Dictionary] = []
	var existing_pairs: Dictionary = {}
	for r: Dictionary in state.trade_routes:
		if str(r.get("owner_nation_id", "")) != nation_id:
			continue
		var fcid: String = str(r.get("from_city_id", ""))
		var tcid: String = str(r.get("to_city_id", ""))
		if not state.cities.has(fcid) or not state.cities.has(tcid):
			continue
		var fc: Dictionary = state.cities[fcid] as Dictionary
		var tc: Dictionary = state.cities[tcid] as Dictionary
		var calc: Dictionary = CommandProcessor.compute_trade_route_yields(state, ruleset, fc, tc)
		existing_pairs["%s>%s" % [fcid, tcid]] = true
		active_routes.append({
			"id": str(r.get("id", "")),
			"from_city_id": fcid,
			"to_city_id": tcid,
			"from_name": str(fc.get("name", fcid)),
			"to_name": str(tc.get("name", tcid)),
			"to_nation_name": state.get_display_nation_name(nation_id, str(tc["nation_id"])),
			"kind": str(calc["kind"]),
			"sender_yields": calc["sender_yields"],
		})

	var candidates: Array[Dictionary] = []
	var my_cities: Array[Dictionary] = state.get_nation_cities(nation_id)
	for fc: Dictionary in my_cities:
		var fcid: String = str(fc["id"])
		for tc_v: Variant in state.cities.values():
			var tc: Dictionary = tc_v as Dictionary
			var tcid: String = str(tc["id"])
			if fcid == tcid or existing_pairs.has("%s>%s" % [fcid, tcid]):
				continue
			var tnid: String = str(tc["nation_id"])
			if state.is_raider_nation(tnid):
				continue
			if tnid != nation_id and (state.are_at_war(nation_id, tnid) or not state.has_met(nation_id, tnid)):
				continue
			var calc: Dictionary = CommandProcessor.compute_trade_route_yields(state, ruleset, fc, tc)
			candidates.append({
				"from_city_id": fcid,
				"to_city_id": tcid,
				"from_name": str(fc.get("name", fcid)),
				"to_name": str(tc.get("name", tcid)),
				"to_nation_id": tnid,
				"to_nation_name": state.get_display_nation_name(nation_id, tnid),
				"kind": str(calc["kind"]),
				"sender_yields": calc["sender_yields"],
			})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_intl: int = 1 if str(a["kind"]) == "international" else 0
		var b_intl: int = 1 if str(b["kind"]) == "international" else 0
		if a_intl != b_intl:
			return a_intl > b_intl
		return str(a["to_name"]) < str(b["to_name"])
	)

	var active_deals: Array[Dictionary] = []
	for d: Dictionary in state.resource_deals:
		if str(d.get("from_nation_id", "")) == nation_id or str(d.get("to_nation_id", "")) == nation_id:
			active_deals.append(d.duplicate(true))

	return {
		"cap": cap,
		"active_routes": active_routes,
		"candidates": candidates,
		"accessible": CommandProcessor.get_nation_accessible_resources(state, ruleset, nation_id),
		"luxury_yields": CommandProcessor.get_nation_luxury_bonus_yields(state, ruleset, nation_id),
		"active_deals": active_deals,
	}


func get_diplomacy_trade_options(human_nid: String, rival_nid: String) -> Dictionary:
	## Lists resources human can buy from rival or sell to rival while not at war.
	var can_buy: Array[Dictionary] = []
	var can_sell: Array[Dictionary] = []
	if state == null or state.are_at_war(human_nid, rival_nid) or state.is_raider_nation(rival_nid):
		return {"can_buy": can_buy, "can_sell": can_sell}
	var rkeys: Array[String] = []
	for k: Variant in ruleset.resources.keys():
		rkeys.append(str(k))
	rkeys.sort()
	for rid: String in rkeys:
		var rdef: Dictionary = ruleset.get_resource(rid)
		var rname: String = str(rdef.get("name", rid.capitalize()))
		var rcat: String = str(rdef.get("category", "bonus"))
		if CommandProcessor.nation_owns_improved_resource(state, rival_nid, rid) and not CommandProcessor.nation_has_resource_access(state, ruleset, human_nid, rid):
			can_buy.append({"id": rid, "name": rname, "category": rcat, "cost": 60, "duration": 10})
		if CommandProcessor.nation_owns_improved_resource(state, human_nid, rid) and not CommandProcessor.nation_has_resource_access(state, ruleset, rival_nid, rid):
			var rival_gold: int = int((state.nations.get(rival_nid, {}) as Dictionary).get("treasury", 0))
			if rival_gold >= 20:
				can_sell.append({"id": rid, "name": rname, "category": rcat, "price": mini(55, rival_gold), "duration": 10})
	return {"can_buy": can_buy, "can_sell": can_sell}


func get_nation_resources_summary(nation_id: String) -> Dictionary:
	## Returns controlled map resources (owned & improved counts + coordinates),
	## trade goods stockpiles across cities, and unit upkeep for the HUD Resources Ledger.
	var res_map: Dictionary = {} # res_id -> {"id", "name", "owned", "improved", "cells": Array[Vector2i], "unimproved_cells": Array[Vector2i]}
	var total_owned: int = 0
	var total_improved: int = 0
	if state != null:
		for t: Dictionary in state.tiles:
			if str(t.get("owner_nation_id", "")) != nation_id:
				continue
			var rid: String = str(t.get("resource", ""))
			if rid.is_empty():
				continue
			var cell: Vector2i = Vector2i(int(t["x"]), int(t["y"]))
			var is_imp: bool = not str(t.get("improvement", "")).is_empty() or not str(t.get("city_id", "")).is_empty()
			if not res_map.has(rid):
				var rdef: Dictionary = ruleset.get_resource(rid)
				res_map[rid] = {
					"id": rid,
					"name": str(rdef.get("name", rid.capitalize())),
					"owned": 0,
					"improved": 0,
					"yields": rdef.get("yields", {}),
					"cells": [] as Array[Vector2i],
					"unimproved_cells": [] as Array[Vector2i],
				}
			var entry: Dictionary = res_map[rid] as Dictionary
			entry["owned"] = int(entry["owned"]) + 1
			(entry["cells"] as Array).append(cell)
			total_owned += 1
			if is_imp:
				entry["improved"] = int(entry["improved"]) + 1
				total_improved += 1
			else:
				(entry["unimproved_cells"] as Array).append(cell)

	var goods_totals: Dictionary = {}
	if state != null:
		for city: Dictionary in state.get_nation_cities(nation_id):
			var stock: Dictionary = city.get("goods", {}) as Dictionary
			for gid_var: Variant in stock.keys():
				var gid: String = str(gid_var)
				var qty: int = int(stock[gid])
				if qty > 0:
					goods_totals[gid] = int(goods_totals.get(gid, 0)) + qty

	var resources_list: Array[Dictionary] = []
	var rkeys: Array[String] = []
	for k: Variant in res_map.keys():
		rkeys.append(str(k))
	rkeys.sort()
	for rk: String in rkeys:
		resources_list.append(res_map[rk] as Dictionary)

	return {
		"resources": resources_list,
		"total_owned": total_owned,
		"total_improved": total_improved,
		"goods": goods_totals,
		"unit_upkeep": CommandProcessor.compute_nation_unit_upkeep(state, ruleset, nation_id) if state != null else 0,
	}


func get_available_techs(nation_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state == null or not state.nations.has(nation_id):
		return out
	var unlocked: Array = (state.nations[nation_id] as Dictionary).get("unlocked_techs", []) as Array
	for tid_var: Variant in ruleset.technologies.keys():
		var tid: String = str(tid_var)
		if unlocked.has(tid):
			continue
		var tdef: Dictionary = ruleset.get_tech(tid)
		var ready: bool = true
		for pre: Variant in tdef.get("prerequisites", []):
			if not unlocked.has(str(pre)):
				ready = false
				break
		if ready:
			out.append(tdef)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("cost", 0)) < int(b.get("cost", 0))
	)
	return out


func get_available_policies(nation_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state == null or not state.nations.has(nation_id):
		return out
	var active: Array = (state.nations[nation_id] as Dictionary).get("active_policies", []) as Array
	for pid_var: Variant in ruleset.policies.keys():
		var pid: String = str(pid_var)
		if active.has(pid):
			continue
		var pdef: Dictionary = ruleset.get_policy(pid)
		var ready: bool = true
		for pre: Variant in pdef.get("prerequisites", []):
			if not active.has(str(pre)):
				ready = false
				break
		if ready:
			for excl: Variant in pdef.get("mutually_exclusive", []):
				if active.has(str(excl)):
					ready = false
					break
		if ready:
			out.append(pdef)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("cost", 0)) < int(b.get("cost", 0))
	)
	return out


func preview_policy_impact(nation_id: String, policy_id: String) -> String:
	## Computes exact live empire yield delta if the player adopts policy_id right now.
	if state == null or not state.nations.has(nation_id) or not ruleset.policies.has(policy_id):
		return ""
	var before: Dictionary = get_nation_income(nation_id)
	var clone_state: GameState = GameState.from_dict(state.to_dict())
	var cn: Dictionary = clone_state.nations[nation_id] as Dictionary
	var pols: Array = cn.get("active_policies", []) as Array
	if not pols.has(policy_id):
		pols.append(policy_id)
	cn["active_policies"] = pols
	var tmp_eng: SimulationEngine = SimulationEngine.new(ruleset)
	tmp_eng.state = clone_state
	var after: Dictionary = tmp_eng.get_nation_income(nation_id)
	var parts: PackedStringArray = PackedStringArray()
	for yid: String in ruleset.get_yield_ids():
		var d: int = int(after.get(yid, 0)) - int(before.get(yid, 0))
		if d != 0:
			parts.append("%s%d %s/t" % ["+" if d > 0 else "", d, ruleset.get_yield_short(yid)])
	return ", ".join(parts)


func get_available_promotions(unit: Dictionary) -> Array[Dictionary]:
	return CommandProcessor.get_available_promotions_for_unit(ruleset, unit)


func get_next_actionable_unit(nation_id: String) -> Dictionary:
	if state == null:
		return {}
	for u: Dictionary in state.get_nation_units(nation_id):
		if float(u.get("moves_left", 0.0)) > 0.001 and not bool(u.get("fortified", false)) and not bool(u.get("acted_this_turn", false)) and not bool(u.get("sleeping", false)) and not bool(u.get("skipped_turn", false)) and not bool(u.get("auto_explore", false)) and not bool(u.get("auto_improve", false)) and (u.get("move_target", []) as Array).is_empty():
			return u
	return {}


func has_affordable_policy(nation_id: String) -> bool:
	if state == null or not state.nations.has(nation_id):
		return false
	var nation: Dictionary = state.nations[nation_id] as Dictionary
	var pts: int = int(nation.get("policy_points", 0))
	for pdef: Dictionary in get_available_policies(nation_id):
		if pts >= CommandProcessor.get_scaled_cost(state, int(pdef.get("cost", 20))):
			return true
	return false


func get_pending_dilemma(nation_id: String) -> Dictionary:
	if state == null:
		return {}
	return CommandProcessor.get_pending_dilemma(state, ruleset, nation_id)


func get_next_pending_action(nation_id: String) -> Dictionary:
	## Smart FAB cycle: Pending Event/Surrender -> Promotions -> Actionable Units -> Idle Cities -> Pick Tech -> End Turn.
	## Note: Policies NEVER block End Turn so players can freely save Policy Points for stronger doctrines!
	if state == null or not state.nations.has(nation_id):
		return {"kind": "end_turn", "label": "✓ Turn"}
	if not state.winner_nation_id.is_empty():
		return {"kind": "victory", "label": "🏆 End" if state.winner_nation_id == nation_id else "☠ Defeat"}

	# 0a. Pending AI Surrender / Peace Offer (v0.3.5)
	if not state.pending_surrender_offer.is_empty() and str(state.pending_surrender_offer.get("to_nation_id", "")) == nation_id:
		return {
			"kind": "surrender_offer",
			"from_nation_id": str(state.pending_surrender_offer.get("from_nation_id", "")),
			"label": "🏳 Terms",
		}

	# 0b. Pending Narrative Era Dilemma / World Event (W4.2 + v0.3.5)
	var pend_d: Dictionary = get_pending_dilemma(nation_id)
	if not pend_d.is_empty():
		return {
			"kind": "dilemma",
			"dilemma_id": str(pend_d.get("id", "")),
			"label": "⚖ Event",
		}

	# 1. Ready promotions
	for u: Dictionary in state.get_nation_units(nation_id):
		if not get_available_promotions(u).is_empty():
			return {
				"kind": "promote",
				"unit_id": str(u["id"]),
				"cell": Vector2i(int(u["x"]), int(u["y"])),
				"label": "★ Promo",
			}

	# 2. Actionable units
	var next_u: Dictionary = get_next_actionable_unit(nation_id)
	if not next_u.is_empty():
		return {
			"kind": "unit",
			"unit_id": str(next_u["id"]),
			"cell": Vector2i(int(next_u["x"]), int(next_u["y"])),
			"label": "▶ Unit",
		}

	# 3. Idle non-puppet, non-governed cities
	for c: Dictionary in state.get_nation_cities(nation_id):
		if not bool(c.get("is_puppet", false)) and not bool(c.get("governor", false)) and (c.get("current_production", {}) as Dictionary).is_empty():
			return {
				"kind": "city",
				"city_id": str(c["id"]),
				"cell": Vector2i(int(c["x"]), int(c["y"])),
				"label": "🏛 City",
			}

	# 4. Unpicked tech
	var nation: Dictionary = state.nations[nation_id] as Dictionary
	if str(nation.get("current_tech_id", "")).is_empty() and not get_available_techs(nation_id).is_empty():
		return {"kind": "tech", "label": "🔬 Tech"}

	return {"kind": "end_turn", "label": "✓ Turn"}


func get_tech_chain_ids(target_tech_ids: Array[String]) -> Array[String]:
	## Collects target technologies plus all transitive prerequisite technologies needed to unlock them.
	var visited: Dictionary = {}
	var stack: Array[String] = []
	for tid: String in target_tech_ids:
		if ruleset.technologies.has(tid) and not visited.has(tid):
			visited[tid] = true
			stack.append(tid)
	while not stack.is_empty():
		var cur: String = stack.pop_back()
		var tdef: Dictionary = ruleset.get_tech(cur)
		for pre_v: Variant in tdef.get("prerequisites", []):
			var pre_id: String = str(pre_v)
			if ruleset.technologies.has(pre_id) and not visited.has(pre_id):
				visited[pre_id] = true
				stack.append(pre_id)
	var out: Array[String] = []
	for k: Variant in visited.keys():
		out.append(str(k))
	return out


func get_ordered_tech_path(nation_id: String, target_tech_id: String) -> Array[String]:
	if state == null or not state.nations.has(nation_id):
		return []
	var unlocked: Array = (state.nations[nation_id] as Dictionary).get("unlocked_techs", []) as Array
	return CommandProcessor.compute_ordered_tech_path(ruleset, unlocked, target_tech_id)


func _resolve_viewer_nation_id(viewer_nid: String = "") -> String:
	if not viewer_nid.is_empty():
		return viewer_nid
	if state == null:
		return ""
	for nid: String in state.nation_order:
		var n: Dictionary = state.nations.get(nid, {}) as Dictionary
		if not bool(n.get("is_ai", false)) and not state.is_raider_nation(nid):
			return nid
	return ""


func get_victory_progress(viewer_nid: String = "") -> Array[Dictionary]:
	## Returns all active victory conditions with full per-empire ranked standings and threat levels.
	## Undiscovered civilizations remain anonymous (masked name, slate color, '?' emblem) until met!
	var rows: Array[Dictionary] = []
	if state == null:
		return rows
	var v_nid: String = _resolve_viewer_nation_id(viewer_nid)

	var total_cities: int = maxi(1, state.cities.size())
	var sovereign_alive: int = 0
	var display_info_cache: Dictionary = {}
	var income_cache: Dictionary = {}
	for nid: String in state.nation_order:
		var n: Dictionary = state.nations[nid] as Dictionary
		display_info_cache[nid] = state.get_display_nation_info(v_nid, nid)
		if not bool(n.get("eliminated", false)) and str(n.get("vassal_of", "")).is_empty():
			sovereign_alive += 1

	var victory_list: Array = ruleset.victories.values()
	if victory_list.is_empty():
		victory_list = [
			{"id": "domination", "name": "Domination Victory", "description": "Be the last sovereign empire standing.", "type": "domination", "enabled": true},
			{"id": "science", "name": "Science Victory", "description": "Research all final-era technologies.", "type": "tech_era", "era_id": str(ruleset.config.get("victory_science_era", "enlightenment")), "enabled": true},
		]

	for v_var: Variant in victory_list:
		var v: Dictionary = v_var as Dictionary
		if not bool(v.get("enabled", true)):
			continue
		var vid: String = str(v.get("id", str(v.get("type", "victory"))))
		if state.disabled_victory_ids.has(vid):
			continue
		var vtype: String = str(v.get("type", ""))
		var vname: String = str(v.get("name", "Victory"))
		var vdesc: String = str(v.get("description", ""))
		var summary: String = vdesc
		var standings: Array[Dictionary] = []

		if vtype == "domination":
			summary = "%d sovereign empires left — conquer or vassalize rivals" % sovereign_alive
			for nid: String in state.nation_order:
				var n: Dictionary = state.nations[nid] as Dictionary
				var dinfo: Dictionary = display_info_cache[nid] as Dictionary
				var elim: bool = bool(n.get("eliminated", false))
				var is_vassal: bool = not str(n.get("vassal_of", "")).is_empty()
				var owned_c: int = state.get_nation_cities(nid).size()
				var vassal_c: int = 0
				for other_id: String in state.nation_order:
					if state.is_vassal_of(other_id, nid):
						vassal_c += state.get_nation_cities(other_id).size()
				var mil: int = int(round(CommandProcessor._compute_military_power(state, ruleset, nid)))
				var dom_pct: int = 0 if (elim or is_vassal) else clampi(int(round(float(owned_c + vassal_c) * 100.0 / float(total_cities))), 0, 100)
				if not elim and not is_vassal and sovereign_alive == 1:
					dom_pct = 100
				var lvl: String = "none"
				if not elim and not is_vassal and state.nation_order.size() > 1:
					if dom_pct >= 75 or (sovereign_alive <= 2 and owned_c + vassal_c > total_cities / 2):
						lvl = "critical"
					elif dom_pct >= 55:
						lvl = "warning"
				standings.append({
					"nation_id": nid,
					"nation_name": str(dinfo["name"]),
					"color": str(dinfo["color"]),
					"accent_color": str(dinfo["accent_color"]),
					"emblem": str(dinfo["emblem"]),
					"met": bool(dinfo["met"]),
					"is_ai": bool(n.get("is_ai", false)),
					"eliminated": elim,
					"vassal": is_vassal,
					"pct": dom_pct,
					"detail": "ELIMINATED" if elim else ("Vassal" if is_vassal else "%d Cities • ⚔%d Power (%d%% map)" % [owned_c, mil, dom_pct]),
					"alert_level": lvl,
				})

		elif vtype == "tech_era" or vtype == "tech_id":
			var target_techs: Array[String] = []
			var era_id: String = str(v.get("era_id", ""))
			if vtype == "tech_era":
				for tid_var: Variant in ruleset.technologies.keys():
					if str(ruleset.get_tech(str(tid_var)).get("era", "")) == era_id:
						target_techs.append(str(tid_var))
			else:
				var req_tid: String = str(v.get("tech_id", ""))
				if not req_tid.is_empty():
					target_techs.append(req_tid)
			var chain: Array[String] = get_tech_chain_ids(target_techs)
			var chain_total: int = maxi(1, chain.size())
			var sci_yid: String = ruleset.get_yield_id_for_role("research", "science")

			for nid: String in state.nation_order:
				var n: Dictionary = state.nations[nid] as Dictionary
				var dinfo: Dictionary = display_info_cache[nid] as Dictionary
				var elim: bool = bool(n.get("eliminated", false))
				var unl: Array = n.get("unlocked_techs", []) as Array
				var done_chain: int = 0
				for cid: String in chain:
					if unl.has(cid):
						done_chain += 1
				var done_target: int = 0
				for tid: String in target_techs:
					if unl.has(tid):
						done_target += 1
				var cur_tid: String = str(n.get("current_tech_id", ""))
				var researching_final: bool = (not cur_tid.is_empty()) and target_techs.has(cur_tid)
				var bonus_frac: float = 0.0
				if not cur_tid.is_empty() and chain.has(cur_tid) and not unl.has(cur_tid):
					var ccost: int = maxi(1, CommandProcessor.get_scaled_cost(state, int(ruleset.get_tech(cur_tid).get("cost", 20))))
					bonus_frac = clampf(float(n.get("science_progress", 0)) / float(ccost), 0.0, 0.95)
				var pct: int = 0 if elim else clampi(int(round((float(done_chain) + bonus_frac) * 100.0 / float(chain_total))), 0, 100)
				if not elim and not target_techs.is_empty() and done_target >= target_techs.size():
					pct = 100
				if not elim and not income_cache.has(nid):
					income_cache[nid] = get_nation_income(nid)
				var sci_inc: int = 0 if elim else int((income_cache[nid] as Dictionary).get(sci_yid, 0))
				var lvl: String = "none"
				if not elim:
					if researching_final or pct >= 75:
						lvl = "critical"
					elif pct >= 55:
						lvl = "warning"
				var active_note: String = ""
				if researching_final:
					var cname: String = str(ruleset.get_tech(cur_tid).get("name", cur_tid))
					var ccost2: int = maxi(1, CommandProcessor.get_scaled_cost(state, int(ruleset.get_tech(cur_tid).get("cost", 20))))
					var rem_s: int = maxi(1, ccost2 - int(n.get("science_progress", 0)))
					var est_t: int = maxi(1, int(ceil(float(rem_s) / float(maxi(1, sci_inc)))))
					active_note = " • ⚠ Researching %s (~%dT!)" % [cname, est_t]
				standings.append({
					"nation_id": nid,
					"nation_name": str(dinfo["name"]),
					"color": str(dinfo["color"]),
					"accent_color": str(dinfo["accent_color"]),
					"emblem": str(dinfo["emblem"]),
					"met": bool(dinfo["met"]),
					"is_ai": bool(n.get("is_ai", false)),
					"eliminated": elim,
					"vassal": not str(n.get("vassal_of", "")).is_empty(),
					"pct": pct,
					"detail": "ELIMINATED" if elim else "%d/%d Tech Path (%d total) • +%d Sci/t%s" % [done_chain, chain_total, unl.size(), sci_inc, active_note],
					"alert_level": lvl,
				})

		elif vtype == "yield_threshold":
			var yid: String = str(v.get("yield_id", ""))
			var thr: int = maxi(1, CommandProcessor.get_scaled_cost(state, int(v.get("threshold", 1000))))
			var yshort: String = ruleset.get_yield_short(yid)
			for nid: String in state.nation_order:
				var n: Dictionary = state.nations[nid] as Dictionary
				var dinfo: Dictionary = display_info_cache[nid] as Dictionary
				var elim: bool = bool(n.get("eliminated", false))
				var val: int = int((n.get("yield_stockpiles", {}) as Dictionary).get(yid, 0))
				if not elim and not income_cache.has(nid):
					income_cache[nid] = get_nation_income(nid)
				var inc: int = 0 if elim else maxi(0, int((income_cache[nid] as Dictionary).get(yid, 0)))
				var pct: int = 0 if elim else clampi(int(round(float(val) * 100.0 / float(thr))), 0, 100)
				var eta: String = ""
				if not elim and val < thr and inc > 0:
					eta = " (~%dT)" % maxi(1, int(ceil(float(thr - val) / float(inc))))
				var lvl: String = "none"
				if not elim:
					if pct >= 75:
						lvl = "critical"
					elif pct >= 55:
						lvl = "warning"
				standings.append({
					"nation_id": nid,
					"nation_name": str(dinfo["name"]),
					"color": str(dinfo["color"]),
					"accent_color": str(dinfo["accent_color"]),
					"emblem": str(dinfo["emblem"]),
					"met": bool(dinfo["met"]),
					"is_ai": bool(n.get("is_ai", false)),
					"eliminated": elim,
					"vassal": not str(n.get("vassal_of", "")).is_empty(),
					"pct": pct,
					"detail": "ELIMINATED" if elim else "%d / %d %s (+%d/t)%s" % [val, thr, yshort, inc, eta],
					"alert_level": lvl,
				})

		elif vtype == "building_built":
			var req_bid: String = str(v.get("building_id", ""))
			var bdef: Dictionary = ruleset.get_building(req_bid)
			var bname: String = str(bdef.get("name", req_bid.capitalize()))
			var req_tech: String = str(bdef.get("required_tech", ""))
			var chain_b: Array[String] = get_tech_chain_ids([req_tech]) if not req_tech.is_empty() else ([] as Array[String])
			for nid: String in state.nation_order:
				var n: Dictionary = state.nations[nid] as Dictionary
				var dinfo: Dictionary = display_info_cache[nid] as Dictionary
				var elim: bool = bool(n.get("eliminated", false))
				var pct: int = 0
				var det: String = "ELIMINATED"
				if not elim:
					var built_it: bool = false
					var build_pct: int = 0
					for c: Dictionary in state.get_nation_cities(nid):
						if (c.get("buildings", []) as Array).has(req_bid):
							built_it = true
							break
						var cp: Dictionary = c.get("current_production", {}) as Dictionary
						if str(cp.get("item_type", "")) == "building" and str(cp.get("item_id", "")) == req_bid:
							var bc: int = maxi(1, CommandProcessor.get_item_production_cost(state, ruleset, nid, "building", req_bid))
							build_pct = maxi(build_pct, clampi(int(round(float(c.get("production_stored", 0)) * 100.0 / float(bc))), 1, 99))
					if built_it:
						pct = 100
						det = "Completed %s!" % bname
					elif build_pct > 0:
						pct = 50 + int(round(float(build_pct) * 0.5))
						det = "⚠ Constructing %s (%d%%)!" % [bname, build_pct]
					elif req_tech.is_empty() or (n.get("unlocked_techs", []) as Array).has(req_tech):
						pct = 50
						det = "Unlocked %s (ready to construct)" % bname
					else:
						var done_b: int = 0
						var unl_b: Array = n.get("unlocked_techs", []) as Array
						for cid: String in chain_b:
							if unl_b.has(cid):
								done_b += 1
						pct = clampi(int(round(float(done_b) * 45.0 / float(maxi(1, chain_b.size())))), 0, 45)
						det = "Tech Path %d/%d toward %s" % [done_b, maxi(1, chain_b.size()), bname]
				var lvl: String = "critical" if (not elim and pct >= 70) else ("warning" if (not elim and pct >= 50) else "none")
				standings.append({
					"nation_id": nid,
					"nation_name": str(dinfo["name"]),
					"color": str(dinfo["color"]),
					"accent_color": str(dinfo["accent_color"]),
					"emblem": str(dinfo["emblem"]),
					"met": bool(dinfo["met"]),
					"is_ai": bool(n.get("is_ai", false)),
					"eliminated": elim,
					"vassal": not str(n.get("vassal_of", "")).is_empty(),
					"pct": pct,
					"detail": det,
					"alert_level": lvl,
				})

		standings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if bool(a["eliminated"]) != bool(b["eliminated"]):
				return not bool(a["eliminated"])
			return int(a["pct"]) > int(b["pct"])
		)
		if not standings.is_empty() and vtype != "domination":
			var leader: Dictionary = standings[0]
			summary = "Leader: %s (%d%% — %s)" % [str(leader["nation_name"]), int(leader["pct"]), str(leader["detail"])]

		rows.append({
			"id": vid,
			"name": vname,
			"type": vtype,
			"description": vdesc,
			"summary": summary,
			"standings": standings,
		})

	if state.turn_limit > 0:
		var score_standings: Array[Dictionary] = []
		var score_cache: Dictionary = {}
		var max_sc: int = 1
		for nid: String in state.nation_order:
			var sc_n: int = CommandProcessor.compute_nation_score(state, nid)
			score_cache[nid] = sc_n
			max_sc = maxi(max_sc, sc_n)
		for nid: String in state.nation_order:
			var n: Dictionary = state.nations[nid] as Dictionary
			var dinfo: Dictionary = display_info_cache[nid] as Dictionary
			var sc: int = int(score_cache[nid])
			score_standings.append({
				"nation_id": nid,
				"nation_name": str(dinfo["name"]),
				"color": str(dinfo["color"]),
				"accent_color": str(dinfo["accent_color"]),
				"emblem": str(dinfo["emblem"]),
				"met": bool(dinfo["met"]),
				"is_ai": bool(n.get("is_ai", false)),
				"eliminated": bool(n.get("eliminated", false)),
				"vassal": not str(n.get("vassal_of", "")).is_empty(),
				"pct": clampi(int(round(float(sc) * 100.0 / float(max_sc))), 0, 100),
				"detail": "Score %d (%d cities, %d techs)" % [sc, state.get_nation_cities(nid).size(), (n.get("unlocked_techs", []) as Array).size()],
				"alert_level": "none",
				"_raw_score": sc,
			})
		score_standings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["_raw_score"]) > int(b["_raw_score"])
		)
		rows.append({
			"id": "turn_limit",
			"name": "Turn Limit Score",
			"type": "turn_limit",
			"description": "Highest Empire Score when Turn %d is reached." % state.turn_limit,
			"summary": "Turn %d / %d — Highest score wins" % [state.turn, state.turn_limit],
			"standings": score_standings,
		})
	return rows


func get_rival_victory_threats(human_nid: String, cached_progress: Array[Dictionary] = []) -> Array[Dictionary]:
	## Returns active rival threats ONLY when a rival civilization is actively overtaking
	## (ahead of) the human player in that victory track and meaningfully close to winning.
	var threats: Array[Dictionary] = []
	var progress_rows: Array[Dictionary] = cached_progress if not cached_progress.is_empty() else get_victory_progress(human_nid)
	for row: Dictionary in progress_rows:
		var vtype: String = str(row.get("type", ""))
		if vtype == "turn_limit":
			continue
		var standings: Array = row.get("standings", []) as Array
		var human_pct: int = 0
		for hs_var: Variant in standings:
			var hs: Dictionary = hs_var as Dictionary
			if str(hs.get("nation_id", "")) == human_nid:
				human_pct = int(hs.get("pct", 0))
				break
		for s_var: Variant in standings:
			var s: Dictionary = s_var as Dictionary
			var nid: String = str(s["nation_id"])
			if nid == human_nid or bool(s["eliminated"]) or bool(s["vassal"]):
				continue
			var rival_pct: int = int(s["pct"])
			var lvl: String = str(s.get("alert_level", "none"))
			if lvl != "none" and rival_pct > human_pct:
				threats.append({
					"victory_id": str(row["id"]),
					"victory_name": str(row["name"]),
					"victory_type": vtype,
					"nation_id": nid,
					"nation_name": str(s["nation_name"]),
					"pct": rival_pct,
					"human_pct": human_pct,
					"detail": str(s["detail"]),
					"alert_level": lvl,
				})
	threats.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_crit: int = 1 if str(a["alert_level"]) == "critical" else 0
		var b_crit: int = 1 if str(b["alert_level"]) == "critical" else 0
		if a_crit != b_crit:
			return a_crit > b_crit
		return int(a["pct"]) > int(b["pct"])
	)
	return threats


func get_victory_explanation(viewer_nid: String = "") -> String:
	## Explains clearly WHY the match ended (victory OR empire defeat when all cities & settlers are lost).
	if state == null or state.winner_nation_id.is_empty():
		return ""
	var v_nid: String = _resolve_viewer_nation_id(viewer_nid)
	var wid: String = state.winner_nation_id
	var reason: String = state.victory_reason
	if wid == "__defeat__" or reason.begins_with("Defeat"):
		var city_term: String = ruleset.get_term("city", "City")
		var d_txt: String = "Your empire was defeated on Turn %d — you lost all %ss and had no Settlers left on the map to rebuild." % [state.turn, city_term]
		if wid != "__defeat__" and state.nations.has(wid):
			var wn_d: Dictionary = state.nations[wid] as Dictionary
			d_txt += "\nLeading Rival: %s (%d %ss • %d Techs • Score %d)" % [
				state.get_display_nation_name(v_nid, wid),
				state.get_nation_cities(wid).size(),
				city_term,
				(wn_d.get("unlocked_techs", []) as Array).size(),
				CommandProcessor.compute_nation_score(state, wid),
			]
		return d_txt
	var wn: Dictionary = state.nations.get(wid, {}) as Dictionary
	var wname: String = state.get_display_nation_name(v_nid, wid)
	var how: String = ""
	for v_var: Variant in ruleset.victories.values():
		var v: Dictionary = v_var as Dictionary
		if str(v.get("name", "")) == reason:
			how = str(v.get("description", ""))
			if str(v.get("type", "")) == "tech_era":
				var era_id: String = str(v.get("era_id", ""))
				var era_names: PackedStringArray = PackedStringArray()
				for tid_var: Variant in ruleset.technologies.keys():
					var td: Dictionary = ruleset.get_tech(str(tid_var))
					if str(td.get("era", "")) == era_id:
						era_names.append(str(td.get("name", str(tid_var))))
				if not era_names.is_empty():
					how += " (%s)" % ", ".join(era_names)
			break
	var detail: String = "%s won %s on Turn %d!" % [wname, reason, state.turn]
	if not how.is_empty():
		detail += "\nHow: %s" % how
	detail += "\nWinner Stats: %d Cities • %d Techs • Score %d" % [
		state.get_nation_cities(wid).size(),
		(wn.get("unlocked_techs", []) as Array).size(),
		CommandProcessor.compute_nation_score(state, wid),
	]
	return detail


func get_resume_recap(human_nid: String) -> Dictionary:
	## Builds the "Previously On..." Short-Session Resume Recap card.
	if state == null or not state.nations.has(human_nid):
		return {}
	var nation: Dictionary = state.nations[human_nid] as Dictionary
	var wars: Array[String] = []
	var allies: Array[String] = []
	var vassals: Array[String] = []
	for other: String in state.nation_order:
		if other == human_nid or not state.has_met(human_nid, other):
			continue
		var oname: String = state.get_display_nation_name(human_nid, other)
		if state.is_vassal_of(other, human_nid):
			vassals.append(oname)
		elif state.are_at_war(human_nid, other):
			wars.append(oname)
		elif state.get_relation(human_nid, other) == "alliance":
			allies.append(oname)

	var recent: Array[Dictionary] = []
	for ev: Dictionary in state.turn_events:
		if int(ev.get("turn", 0)) >= maxi(1, state.turn - 2) and str(ev.get("nation_id", "")) == human_nid:
			recent.append(ev)

	var curr_tech: String = str(nation.get("current_tech_id", ""))
	var tech_txt: String = "None selected" if curr_tech.is_empty() else str(ruleset.get_tech(curr_tech).get("name", curr_tech))
	return {
		"turn": state.turn,
		"nation_name": str(nation.get("name", human_nid)),
		"city_count": state.get_nation_cities(human_nid).size(),
		"unit_count": state.get_nation_units(human_nid).size(),
		"army_cap": CommandProcessor.get_nation_army_capacity(state, ruleset, human_nid),
		"research": tech_txt,
		"wars": wars,
		"allies": allies,
		"vassals": vassals,
		"recent_events": recent,
		"next_action": get_next_pending_action(human_nid),
	}


func save_to_json_string() -> String:
	if state == null:
		return "{}"
	return JSON.stringify(state.to_dict(), "\t")


func load_from_json_string(json_text: String) -> bool:
	var parsed: Variant = JSON.parse_string(json_text)
	if not (parsed is Dictionary):
		return false
	state = GameState.from_dict(parsed as Dictionary)
	_undo_stack.clear()
	return true
