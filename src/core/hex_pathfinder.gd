class_name HexPathfinder
extends RefCounted
## Fully data-driven hex movement cost calculator, reachable-tile Dijkstra, and A* pathfinder.
## Supports Small Tactical Army stacking capacity, Roads, River crossings, and Zone of Control (ZoC).


static func get_step_cost(
	state: GameState,
	ruleset: Ruleset,
	unit: Dictionary,
	to_cell: Vector2i,
	from_cell: Vector2i = Vector2i(-1, -1),
	moving_army_count: int = 1,
	exclude_unit_ids: Array[String] = []
) -> float:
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

	# Friendly stacking check:
	# - Civilians: max 1 civilian per hex
	# - Combat units: up to nation's Tactical Army capacity (1..max_army_capacity)
	var unit_role: String = str(unit_def.get("role", "combat"))
	var is_civilian: bool = (unit_role == "civilian")
	var self_id: String = str(unit.get("id", ""))
	var existing_same_role: int = 0
	for other: Dictionary in state.get_units_at(to_cell):
		var oid: String = str(other.get("id", ""))
		if oid == self_id or exclude_unit_ids.has(oid):
			continue
		if str(other.get("nation_id", "")) == nid:
			var other_def: Dictionary = ruleset.get_unit(str(other.get("type_id", "")))
			var other_civ: bool = (str(other_def.get("role", "combat")) == "civilian")
			if other_civ == is_civilian:
				existing_same_role += 1

	if is_civilian:
		if existing_same_role >= 1:
			return -1.0
	else:
		var army_cap: int = CommandProcessor.get_nation_army_capacity(state, ruleset, nid)
		if existing_same_role + maxi(1, moving_army_count) > army_cap:
			return -1.0

	# Road bonus (tile.has_road OR road_speed improvement)
	var has_road: bool = bool(tile.get("has_road", false))
	var imp_id: String = str(tile.get("improvement", ""))
	if not has_road and not imp_id.is_empty():
		var imp_def: Dictionary = ruleset.get_improvement(imp_id)
		if AbilitiesDSL.has_flag(imp_def.get("abilities", []), "road_speed"):
			has_road = true

	var from_has_road: bool = from_cell.x >= 0 and bool(state.get_tile(from_cell).get("has_road", false))
	var road_mult: float = float(ruleset.config.get("road_move_multiplier", 0.5))
	if has_road and (from_cell.x < 0 or from_has_road or not state.has_river_between(from_cell, to_cell)):
		return clampf(road_mult, 0.25, 1.0)

	var base_cost: float = float(terrain_def.get("move_cost", 1))
	var feature_id: String = str(tile.get("feature", ""))
	if not feature_id.is_empty():
		var feat_def: Dictionary = ruleset.get_feature(feature_id)
		base_cost += float(feat_def.get("move_cost_delta", 0))

	if AbilitiesDSL.has_flag(all_abilities, "ignore_terrain_cost") or override_passable:
		return 1.0

	return maxf(1.0, base_cost)


static func is_river_stop(state: GameState, ruleset: Ruleset, unit: Dictionary, from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if from_cell.x < 0 or not state.has_river_between(from_cell, to_cell):
		return false
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	if str(udef.get("domain", "land")) != "land":
		return false
	var all_abilities: Array = CommandProcessor.collect_unit_abilities(state, ruleset, unit)
	if AbilitiesDSL.has_flag(all_abilities, "ignore_terrain_cost") or AbilitiesDSL.has_flag(all_abilities, "bridge_rivers"):
		return false
	if bool(state.get_tile(from_cell).get("has_road", false)) and bool(state.get_tile(to_cell).get("has_road", false)):
		return false
	return true


static func get_reachable_tiles(
	state: GameState,
	ruleset: Ruleset,
	unit: Dictionary,
	moving_army_count: int = 1,
	exclude_unit_ids: Array[String] = [],
	budget_override: float = -1.0
) -> Dictionary:
	var start: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var budget: float = budget_override if budget_override >= 0.0 else float(unit.get("moves_left", 0.0))
	var results: Dictionary = {}
	if budget <= 0.001:
		return results

	var nid: String = str(unit.get("nation_id", ""))
	var all_abilities: Array = CommandProcessor.collect_unit_abilities(state, ruleset, unit)
	var ignores_zoc: bool = AbilitiesDSL.has_flag(all_abilities, "ignore_zoc")

	var best_cost: Dictionary = {start: 0.0}
	var parent: Dictionary = {}
	var stops_here: Dictionary = {}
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

		if bool(stops_here.get(curr, false)):
			continue

		var curr_cost: float = float(best_cost[curr])
		var curr_in_zoc: bool = (not ignores_zoc) and state.is_tile_in_enemy_zoc(curr, nid, ruleset)

		for neighbor: Vector2i in HexMath.get_neighbors(curr, state.map_width, state.map_height, state.wrap_x):
			var step: float = get_step_cost(state, ruleset, unit, neighbor, curr, moving_army_count, exclude_unit_ids)
			if step < 0.0:
				continue

			var forced_stop: bool = false
			var next_cost: float = curr_cost + step

			# River crossing consumes remaining movement unless bridged
			if is_river_stop(state, ruleset, unit, curr, neighbor):
				next_cost = budget
				forced_stop = true

			# Zone of Control: moving from enemy ZoC to enemy ZoC ends movement immediately
			if curr_in_zoc and state.is_tile_in_enemy_zoc(neighbor, nid, ruleset):
				next_cost = budget
				forced_stop = true

			# Allow stepping into adjacent rough terrain when starting with >= 1.0 move
			if curr == start and next_cost > budget and budget >= 1.0:
				next_cost = budget
				forced_stop = true

			if next_cost > budget + 0.001:
				continue
			if not best_cost.has(neighbor) or next_cost < float(best_cost[neighbor]) - 0.001:
				best_cost[neighbor] = next_cost
				parent[neighbor] = curr
				stops_here[neighbor] = forced_stop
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


static func get_army_reachable_tiles(state: GameState, ruleset: Ruleset, unit_ids: Array[String]) -> Dictionary:
	## Computes shared reachable tiles for a multi-unit Tactical Army moving together.
	if unit_ids.is_empty():
		return {}
	if unit_ids.size() == 1:
		var u0: Dictionary = state.units.get(unit_ids[0], {}) as Dictionary
		return get_reachable_tiles(state, ruleset, u0) if not u0.is_empty() else {}

	var min_moves: float = 999.0
	var lead_unit: Dictionary = {}
	for uid: String in unit_ids:
		if not state.units.has(uid):
			return {}
		var u: Dictionary = state.units[uid] as Dictionary
		var ml: float = float(u.get("moves_left", 0.0))
		if ml < min_moves:
			min_moves = ml
			lead_unit = u
	if min_moves <= 0.001 or lead_unit.is_empty():
		return {}

	var common: Dictionary = get_reachable_tiles(state, ruleset, lead_unit, unit_ids.size(), unit_ids, min_moves)
	for uid: String in unit_ids:
		var u: Dictionary = state.units[uid] as Dictionary
		if str(u["id"]) == str(lead_unit["id"]):
			continue
		var each_reach: Dictionary = get_reachable_tiles(state, ruleset, u, unit_ids.size(), unit_ids, min_moves)
		for cell_var: Variant in common.keys():
			if not each_reach.has(cell_var):
				common.erase(cell_var)
			else:
				var c1: float = float((common[cell_var] as Dictionary)["cost"])
				var c2: float = float((each_reach[cell_var] as Dictionary)["cost"])
				if c2 > c1:
					(common[cell_var] as Dictionary)["cost"] = c2
	return common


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
			var step: float = get_step_cost(state, ruleset, unit, neighbor, curr)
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
