class_name HexPathfinder
extends RefCounted
## Fully data-driven hex movement cost calculator, reachable-tile Dijkstra, and A* pathfinder.
## Zero hardcoded terrain IDs or tech IDs — reads ruleset config, species, promotions, and DSL abilities.


static func get_step_cost(state: GameState, ruleset: Ruleset, unit: Dictionary, to_cell: Vector2i) -> float:
	if not state.is_valid_cell(to_cell):
		return -1.0
	var tile: Dictionary = state.get_tile(to_cell)
	var terrain_id: String = str(tile.get("terrain", ""))
	var terrain_def: Dictionary = ruleset.get_terrain(terrain_id)
	if terrain_def.is_empty():
		return -1.0

	var nid: String = str(unit.get("nation_id", ""))
	var unit_def: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	var unit_domain: String = str(unit_def.get("domain", "land"))
	var terrain_domain: String = str(terrain_def.get("domain", "land"))
	var all_abilities: Array = CommandProcessor.collect_unit_abilities(state, ruleset, unit)
	var nation: Dictionary = state.nations.get(nid, {}) as Dictionary
	var unlocked_techs: Array = nation.get("unlocked_techs", []) as Array

	var passable_overrides: Array[String] = AbilitiesDSL.get_passable_terrain_overrides(all_abilities)
	var override_passable: bool = passable_overrides.has(terrain_id)

	if not bool(terrain_def.get("passable", true)) and not override_passable:
		return -1.0

	# Domain checks (fully configurable via config.enabled_mechanics & unit domains)
	var mech: Dictionary = ruleset.config.get("enabled_mechanics", {}) as Dictionary
	var embark_tech: String = str(mech.get("embarkation_tech", ""))
	var deep_water_tech: String = str(mech.get("deep_water_tech", ""))

	if not override_passable and unit_domain != "all" and unit_domain != "air" and unit_domain != "space":
		if unit_domain == "land":
			if terrain_domain != "land":
				var can_embark: bool = AbilitiesDSL.has_flag(all_abilities, "can_embark") or (not embark_tech.is_empty() and unlocked_techs.has(embark_tech))
				var is_deep: bool = AbilitiesDSL.has_flag(terrain_def.get("abilities", []), "deep_water")
				if not can_embark:
					return -1.0
				if is_deep and not AbilitiesDSL.has_flag(all_abilities, "ocean_capable") and (deep_water_tech.is_empty() or not unlocked_techs.has(deep_water_tech)):
					return -1.0
		elif unit_domain == "naval":
			if terrain_domain != "naval":
				var city: Dictionary = state.get_city_at(to_cell)
				if city.is_empty() or (str(city.get("nation_id", "")) != nid and not state.are_allied(nid, str(city.get("nation_id", "")))):
					return -1.0
			var is_deep: bool = AbilitiesDSL.has_flag(terrain_def.get("abilities", []), "deep_water")
			if is_deep and AbilitiesDSL.has_flag(all_abilities, "coastal_only") and not AbilitiesDSL.has_flag(all_abilities, "ocean_capable"):
				return -1.0
		elif unit_domain != terrain_domain:
			return -1.0

	# Enemy units block passing through (combat is attack_unit)
	if not state.get_enemy_units_at(to_cell, nid).is_empty():
		return -1.0

	# Non-allied cities block passing through (capture via attack_city)
	var target_city: Dictionary = state.get_city_at(to_cell)
	if not target_city.is_empty():
		var city_owner: String = str(target_city["nation_id"])
		if city_owner != nid and not state.are_allied(nid, city_owner):
			return -1.0

	# Same-role friendly stacking limit (1 combat + 1 civilian allowed per tile)
	var unit_role: String = str(unit_def.get("role", "combat"))
	var is_civilian: bool = (unit_role == "civilian")
	for other: Dictionary in state.get_units_at(to_cell):
		if str(other.get("id", "")) == str(unit.get("id", "")):
			continue
		if str(other.get("nation_id", "")) == nid:
			var other_def: Dictionary = ruleset.get_unit(str(other.get("type_id", "")))
			var other_civ: bool = (str(other_def.get("role", "combat")) == "civilian")
			if other_civ == is_civilian:
				return -1.0

	# Road bonus
	var imp_id: String = str(tile.get("improvement", ""))
	if not imp_id.is_empty():
		var imp_def: Dictionary = ruleset.get_improvement(imp_id)
		if AbilitiesDSL.has_flag(imp_def.get("abilities", []), "road_speed"):
			return 0.5

	var base_cost: float = float(terrain_def.get("move_cost", 1))
	var feature_id: String = str(tile.get("feature", ""))
	if not feature_id.is_empty():
		var feat_def: Dictionary = ruleset.get_feature(feature_id)
		base_cost += float(feat_def.get("move_cost_delta", 0))

	if AbilitiesDSL.has_flag(all_abilities, "ignore_terrain_cost") or override_passable:
		return 1.0

	return maxf(1.0, base_cost)


static func get_reachable_tiles(state: GameState, ruleset: Ruleset, unit: Dictionary) -> Dictionary:
	var start: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var budget: float = float(unit.get("moves_left", 0.0))
	var results: Dictionary = {}
	if budget <= 0.001:
		return results

	var best_cost: Dictionary = {start: 0.0}
	var parent: Dictionary = {}
	var open: Array[Vector2i] = [start]

	while not open.is_empty():
		var best_idx: int = 0
		var lowest: float = float(best_cost[open[0]])
		for i: int in range(1, open.size()):
			var c: float = float(best_cost[open[i]])
			if c < lowest:
				lowest = c
				best_idx = i
		var curr: Vector2i = open[best_idx]
		open.remove_at(best_idx)

		var curr_cost: float = float(best_cost[curr])
		for neighbor: Vector2i in HexMath.get_neighbors(curr, state.map_width, state.map_height, state.wrap_x):
			var step: float = get_step_cost(state, ruleset, unit, neighbor)
			if step < 0.0:
				continue
			var next_cost: float = curr_cost + step
			if curr == start and next_cost > budget and budget >= 1.0:
				next_cost = budget
			if next_cost > budget + 0.001:
				continue
			if not best_cost.has(neighbor) or next_cost < float(best_cost[neighbor]) - 0.001:
				best_cost[neighbor] = next_cost
				parent[neighbor] = curr
				if not open.has(neighbor):
					open.append(neighbor)

	for cell_var: Variant in best_cost.keys():
		var cell: Vector2i = cell_var as Vector2i
		if cell == start:
			continue
		var path: Array[Vector2i] = _reconstruct_path(parent, start, cell)
		results[cell] = {
			"cost": float(best_cost[cell]),
			"path": path,
		}
	return results


static func find_path(state: GameState, ruleset: Ruleset, unit: Dictionary, goal: Vector2i, max_steps: int = 24) -> Array[Vector2i]:
	var start: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	if start == goal or not state.is_valid_cell(goal):
		return []

	var g_score: Dictionary = {start: 0.0}
	var f_score: Dictionary = {start: float(HexMath.hex_distance_map(start, goal, state.map_width, state.wrap_x))}
	var parent: Dictionary = {}
	var open: Array[Vector2i] = [start]
	var closed: Dictionary = {}
	var expanded: int = 0

	while not open.is_empty() and expanded < max_steps * 12:
		var best_idx: int = 0
		var best_f: float = float(f_score.get(open[0], 1e9))
		for i: int in range(1, open.size()):
			var fi: float = float(f_score.get(open[i], 1e9))
			if fi < best_f:
				best_f = fi
				best_idx = i
		var curr: Vector2i = open[best_idx]
		open.remove_at(best_idx)
		expanded += 1

		if curr == goal:
			return _reconstruct_path(parent, start, goal)

		closed[curr] = true
		for neighbor: Vector2i in HexMath.get_neighbors(curr, state.map_width, state.map_height, state.wrap_x):
			if closed.has(neighbor):
				continue
			var step: float = get_step_cost(state, ruleset, unit, neighbor)
			if step < 0.0:
				continue
			var tentative_g: float = float(g_score[curr]) + step
			if not g_score.has(neighbor) or tentative_g < float(g_score[neighbor]):
				parent[neighbor] = curr
				g_score[neighbor] = tentative_g
				var h: float = float(HexMath.hex_distance_map(neighbor, goal, state.map_width, state.wrap_x))
				f_score[neighbor] = tentative_g + h
				if not open.has(neighbor):
					open.append(neighbor)

	return []


static func _reconstruct_path(parent: Dictionary, start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var rev: Array[Vector2i] = []
	var curr: Vector2i = goal
	while curr != start and parent.has(curr):
		rev.append(curr)
		curr = parent[curr] as Vector2i
	rev.reverse()
	return rev
