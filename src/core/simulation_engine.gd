class_name SimulationEngine
extends RefCounted
## High-level headless facade coordinating GameState, Ruleset, MapGenerator,
## CommandProcessor, and AIController across any total-conversion ruleset.

signal events_emitted(events: Array[Dictionary])

var ruleset: Ruleset
var state: GameState


func _init(p_ruleset: Ruleset = null) -> void:
	ruleset = p_ruleset if p_ruleset != null else Ruleset.new()


func new_game(width: int, height: int, seed_value: int, human_nation_id: String, ai_count: int = 3, wrap_x: bool = true) -> void:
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

	state = MapGenerator.generate(ruleset, width, height, seed_value, picked, human_nation_id, wrap_x)
	for nid: String in state.nation_order:
		CommandProcessor.recompute_visibility(state, ruleset, nid)


func dispatch(command: Dictionary) -> Dictionary:
	if state == null:
		return {"ok": false, "error": "No active match.", "events": [] as Array[Dictionary]}
	var result: Dictionary = CommandProcessor.execute(state, ruleset, command)
	if bool(result.get("ok", false)):
		var evs: Array[Dictionary] = result.get("events", [])
		if not evs.is_empty():
			events_emitted.emit(evs)
	return result


func run_ai_turns_until_human() -> Array[Dictionary]:
	var collected: Array[Dictionary] = []
	if state == null:
		return collected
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
	for city: Dictionary in state.get_nation_cities(nation_id):
		var cy: Dictionary = CommandProcessor.compute_city_yields(state, ruleset, city)
		for k: String in yids:
			totals[k] = int(totals.get(k, 0)) + int(cy.get(k, 0))
	return totals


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


func save_to_json_string() -> String:
	if state == null:
		return "{}"
	return JSON.stringify(state.to_dict(), "\t")


func load_from_json_string(json_text: String) -> bool:
	var parsed: Variant = JSON.parse_string(json_text)
	if not (parsed is Dictionary):
		return false
	state = GameState.from_dict(parsed as Dictionary)
	return true
