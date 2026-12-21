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
	for nid: String in state.nation_order:
		CommandProcessor.recompute_visibility(state, ruleset, nid)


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


func run_ai_turns_until_human() -> Array[Dictionary]:
	var collected: Array[Dictionary] = []
	if state == null:
		return collected
	_undo_stack.clear()
	var safety: int = state.nation_order.size() + 2
	while safety > 0 and state.winner_nation_id.is_empty():
		var active: Dictionary = state.get_active_nation()
		if not bool(active.get("is_ai", false)):
			break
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
	for city: Dictionary in state.get_nation_cities(nation_id):
		var cy: Dictionary = CommandProcessor.compute_city_yields(state, ruleset, city)
		var is_puppet: bool = bool(city.get("is_puppet", false))
		for k: String in yids:
			var val: int = int(cy.get(k, 0))
			if is_puppet and (k == curr_yid or k == sci_yid):
				val = int(round(float(val) * 0.75))
			totals[k] = int(totals.get(k, 0)) + val
	totals[curr_yid] = int(totals.get(curr_yid, 0)) - CommandProcessor.compute_nation_unit_upkeep(state, ruleset, nation_id)
	return totals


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
	var out: Array[Dictionary] = []
	var xp_need: int = CommandProcessor.get_xp_for_next_level(ruleset, int(unit.get("level", 1)))
	if int(unit.get("xp", 0)) < xp_need:
		return out
	var owned: Array = unit.get("promotions", []) as Array
	var u_tags: Array = ruleset.get_unit(str(unit["type_id"])).get("tags", []) as Array
	for pid_var: Variant in ruleset.promotions.keys():
		var pid: String = str(pid_var)
		if owned.has(pid):
			continue
		var pdef: Dictionary = ruleset.get_promotion(pid)
		var req: Array = pdef.get("required_tags", []) as Array
		if req.is_empty():
			out.append(pdef)
		else:
			for rt: Variant in req:
				if u_tags.has(str(rt)):
					out.append(pdef)
					break
	return out


func get_next_actionable_unit(nation_id: String) -> Dictionary:
	if state == null:
		return {}
	for u: Dictionary in state.get_nation_units(nation_id):
		if float(u.get("moves_left", 0.0)) > 0.001 and not bool(u.get("fortified", false)) and not bool(u.get("acted_this_turn", false)):
			return u
	return {}


func get_next_pending_action(nation_id: String) -> Dictionary:
	## Complete Smart FAB cycle: Promotions -> Actionable Units -> Idle Cities -> Pick Tech -> Affordable Policy -> End Turn.
	if state == null or not state.nations.has(nation_id):
		return {"kind": "end_turn", "label": "End Turn ✓"}
	if not state.winner_nation_id.is_empty():
		return {"kind": "victory", "label": "Victory!"}

	# 1. Ready promotions
	for u: Dictionary in state.get_nation_units(nation_id):
		if not get_available_promotions(u).is_empty():
			return {
				"kind": "promote",
				"unit_id": str(u["id"]),
				"cell": Vector2i(int(u["x"]), int(u["y"])),
				"label": "★ Promote Unit",
			}

	# 2. Actionable units
	var next_u: Dictionary = get_next_actionable_unit(nation_id)
	if not next_u.is_empty():
		return {
			"kind": "unit",
			"unit_id": str(next_u["id"]),
			"cell": Vector2i(int(next_u["x"]), int(next_u["y"])),
			"label": "Next Unit ▶",
		}

	# 3. Idle non-puppet cities
	for c: Dictionary in state.get_nation_cities(nation_id):
		if not bool(c.get("is_puppet", false)) and (c.get("current_production", {}) as Dictionary).is_empty():
			return {
				"kind": "city",
				"city_id": str(c["id"]),
				"cell": Vector2i(int(c["x"]), int(c["y"])),
				"label": "Idle City ▶",
			}

	# 4. Unpicked tech
	var nation: Dictionary = state.nations[nation_id] as Dictionary
	if str(nation.get("current_tech_id", "")).is_empty() and not get_available_techs(nation_id).is_empty():
		return {"kind": "tech", "label": "Pick %s ▶" % ruleset.get_term("tech", "Tech")}

	# 5. Affordable policy
	var pts: int = int(nation.get("policy_points", 0))
	for pdef: Dictionary in get_available_policies(nation_id):
		if pts >= CommandProcessor.get_scaled_cost(state, int(pdef.get("cost", 20))):
			return {"kind": "policy", "label": "Adopt Policy ★"}

	return {"kind": "end_turn", "label": "End %s ✓" % ruleset.get_term("turn", "Turn")}


func get_victory_progress() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if state == null:
		return rows
	var sovereign_alive: int = 0
	for nid: String in state.nation_order:
		var n: Dictionary = state.nations[nid] as Dictionary
		if not bool(n.get("eliminated", false)) and str(n.get("vassal_of", "")).is_empty():
			sovereign_alive += 1

	for v_var: Variant in ruleset.victories.values():
		var v: Dictionary = v_var as Dictionary
		if not bool(v.get("enabled", true)):
			continue
		var vtype: String = str(v.get("type", ""))
		var summary: String = str(v.get("description", ""))
		if vtype == "domination":
			summary = "%d sovereign empires remaining (eliminate or vassalize rivals)" % sovereign_alive
		elif vtype == "tech_era":
			var era_id: String = str(v.get("era_id", ""))
			var total_t: int = 0
			for tid_var: Variant in ruleset.technologies.keys():
				if str(ruleset.get_tech(str(tid_var)).get("era", "")) == era_id:
					total_t += 1
			var best_n: String = ""
			var best_c: int = -1
			for nid: String in state.nation_order:
				var unl: Array = (state.nations[nid] as Dictionary).get("unlocked_techs", []) as Array
				var cnt: int = 0
				for tid_var: Variant in ruleset.technologies.keys():
					if str(ruleset.get_tech(str(tid_var)).get("era", "")) == era_id and unl.has(str(tid_var)):
						cnt += 1
				if cnt > best_c:
					best_c = cnt
					best_n = str((state.nations[nid] as Dictionary).get("name", nid))
			summary = "Leader: %s (%d/%d %s techs)" % [best_n, best_c, total_t, era_id.capitalize()]
		elif vtype == "yield_threshold":
			var yid: String = str(v.get("yield_id", ""))
			var thr: int = CommandProcessor.get_scaled_cost(state, int(v.get("threshold", 1000)))
			var best_n: String = ""
			var best_v: int = -1
			for nid: String in state.nation_order:
				var val: int = int(((state.nations[nid] as Dictionary).get("yield_stockpiles", {}) as Dictionary).get(yid, 0))
				if val > best_v:
					best_v = val
					best_n = str((state.nations[nid] as Dictionary).get("name", nid))
			summary = "Leader: %s (%d / %d %s)" % [best_n, best_v, thr, ruleset.get_yield_short(yid)]
		rows.append({"name": str(v.get("name", "Victory")), "type": vtype, "summary": summary})

	if state.turn_limit > 0:
		rows.append({
			"name": "Turn Limit Score",
			"type": "turn_limit",
			"summary": "Turn %d / %d — Highest empire score wins" % [state.turn, state.turn_limit],
		})
	return rows


func get_resume_recap(human_nid: String) -> Dictionary:
	## Builds the "Previously On..." Short-Session Resume Recap card.
	if state == null or not state.nations.has(human_nid):
		return {}
	var nation: Dictionary = state.nations[human_nid] as Dictionary
	var wars: Array[String] = []
	var allies: Array[String] = []
	var vassals: Array[String] = []
	for other: String in state.nation_order:
		if other == human_nid:
			continue
		var oname: String = str((state.nations[other] as Dictionary).get("name", other))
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
