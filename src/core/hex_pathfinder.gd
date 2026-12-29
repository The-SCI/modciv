class_name HexPathfinder
extends RefCounted
## Fully data-driven hex movement cost calculator, reachable-tile Dijkstra, and A* pathfinder.
## Supports Small Tactical Army stacking capacity, Roads, River crossings, and Zone of Control (ZoC).


static func _make_step_ctx(state: GameState, ruleset: Ruleset, unit: Dictionary) -> Dictionary:
	var nid: String = str(unit.get("nation_id", ""))
	var unit_def: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	var unit_domain: String = str(unit_def.get("domain", "land"))
	var all_abilities: Array = CommandProcessor.collect_unit_abilities(state, ruleset, unit)
	var nation: Dictionary = state.nations.get(nid, {}) as Dictionary
	var unlocked_techs: Array = nation.get("unlocked_techs", []) as Array
	var mech: Dictionary = ruleset.config.get("enabled_mechanics", {}) as Dictionary
	var embark_tech: String = str(mech.get("embarkation_tech", ""))
	var deep_water_tech: String = str(mech.get("deep_water_tech", ""))
	var unit_role: String = str(unit_def.get("role", "combat"))
	var is_civilian: bool = (unit_role == "civilian")
	var u_tags: Array = unit_def.get("tags", []) as Array
	var is_recon: bool = u_tags.has("recon") or u_tags.has("scout") or str(unit_def.get("class", "")) == "recon"

	# Single-pass extraction of all movement flags, passable overrides & army capacity bonus!
	var passable_overrides: Array[String] = []
	var flag_embark: bool = false
	var flag_ocean: bool = false
	var flag_coastal_only: bool = false
	var flag_ignore_terrain: bool = false
	var flag_bridge_rivers: bool = false
	var flag_ignore_zoc: bool = false
	var army_cap_bonus: int = 0
	for raw_ab: Variant in all_abilities:
		var spec: Dictionary = AbilitiesDSL.parse_ability(raw_ab)
		if not spec.get("ok", false):
			continue
		var kind: String = str(spec.get("kind", ""))
		if kind == "flag":
			var fl: String = str((spec.get("params", {}) as Dictionary).get("flag", ""))
			match fl:
				"can_embark": flag_embark = true
				"ocean_capable": flag_ocean = true
				"coastal_only": flag_coastal_only = true
				"ignore_terrain_cost": flag_ignore_terrain = true
				"bridge_rivers": flag_bridge_rivers = true
				"ignore_zoc": flag_ignore_zoc = true
		elif kind == "terrain_passable":
			var pt: String = str((spec.get("params", {}) as Dictionary).get("terrain", ""))
			if not pt.is_empty() and not passable_overrides.has(pt):
				passable_overrides.append(pt)
		elif kind == "army_capacity":
			army_cap_bonus += int((spec.get("params", {}) as Dictionary).get("amount", 0))

	var base_cap: int = maxi(1, int(ruleset.config.get("base_army_capacity", 2)))
	var max_cap: int = maxi(base_cap, int(ruleset.config.get("max_army_capacity", 4)))
	var army_cap: int = 1 if is_civilian else clampi(base_cap + army_cap_bonus, 1, max_cap)

	var units_by_cell: Dictionary = {} # Vector2i -> Array[Dictionary]
	var zoc_cells: Dictionary = {} # Vector2i -> true
	for u_v: Variant in state.units.values():
		var u_d: Dictionary = u_v as Dictionary
		var uc: Vector2i = Vector2i(int(u_d["x"]), int(u_d["y"]))
		if not units_by_cell.has(uc):
			units_by_cell[uc] = []
		(units_by_cell[uc] as Array).append(u_d)
		var unid: String = str(u_d.get("nation_id", ""))
		if unid != nid and state.are_at_war(nid, unid):
			var udef_o: Dictionary = ruleset.get_unit(str(u_d.get("type_id", "")))
			if str(udef_o.get("role", "combat")) != "civilian" and (int(udef_o.get("strength", 0)) > 0 or int(udef_o.get("ranged_strength", 0)) > 0):
				for zn: Vector2i in HexMath.get_neighbors(uc, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
					zoc_cells[zn] = true
	var cities_by_cell: Dictionary = {} # Vector2i -> Dictionary
	for c_v: Variant in state.cities.values():
		var c_d: Dictionary = c_v as Dictionary
		cities_by_cell[Vector2i(int(c_d["x"]), int(c_d["y"]))] = c_d
	return {
		"nid": nid,
		"self_id": str(unit.get("id", "")),
		"unit_def": unit_def,
		"unit_domain": unit_domain,
		"all_abilities": all_abilities,
		"passable_overrides": passable_overrides,
		"can_embark": flag_embark or (not embark_tech.is_empty() and unlocked_techs.has(embark_tech)),
		"ocean_capable": flag_ocean or (not deep_water_tech.is_empty() and unlocked_techs.has(deep_water_tech)),
		"naval_ocean_capable": flag_ocean,
		"coastal_only": flag_coastal_only,
		"ignore_terrain_cost": flag_ignore_terrain,
		"bridge_rivers": flag_bridge_rivers,
		"ignore_zoc": flag_ignore_zoc,
		"is_civilian": is_civilian,
		"is_recon": is_recon,
		"has_combat_str": int(unit_def.get("strength", 0)) > 0 or int(unit_def.get("ranged_strength", 0)) > 0,
		"is_raider": state.is_raider_nation(nid),
		"army_cap": army_cap,
		"road_mult": float(ruleset.config.get("road_move_multiplier", 0.5)),
		"units_by_cell": units_by_cell,
		"zoc_cells": zoc_cells,
		"cities_by_cell": cities_by_cell,
	}


static func get_step_cost(
	state: GameState,
	ruleset: Ruleset,
	unit: Dictionary,
	to_cell: Vector2i,
	from_cell: Vector2i = Vector2i(-1, -1),
	moving_army_count: int = 1,
	exclude_unit_ids: Array[String] = [],
	ctx: Dictionary = {}
) -> float:
	if not state.is_valid_cell(to_cell):
		return -1.0
	var tile: Dictionary = state.get_tile(to_cell)
	var terrain_id: String = str(tile.get("terrain", ""))
	var terrain_def: Dictionary = ruleset.get_terrain(terrain_id)
	if terrain_def.is_empty():
		return -1.0

	var c: Dictionary = ctx if not ctx.is_empty() else _make_step_ctx(state, ruleset, unit)
	var nid: String = str(c["nid"])
	var unit_domain: String = str(c["unit_domain"])
	var terrain_domain: String = str(terrain_def.get("domain", "land"))
	var passable_overrides: Array[String] = c["passable_overrides"] as Array[String]
	var override_passable: bool = passable_overrides.has(terrain_id)

	if not bool(terrain_def.get("passable", true)) and not override_passable:
		return -1.0

	var cbc: Dictionary = c["cities_by_cell"] as Dictionary
	var target_city: Dictionary = cbc.get(to_cell, {}) as Dictionary

	if not override_passable and unit_domain != "all" and unit_domain != "air" and unit_domain != "space":
		if unit_domain == "land":
			if terrain_domain != "land":
				if not bool(c["can_embark"]):
					return -1.0
				if ruleset.is_terrain_deep_water(terrain_id) and not bool(c["ocean_capable"]):
					return -1.0
		elif unit_domain == "naval":
			if terrain_domain != "naval":
				if target_city.is_empty() or (str(target_city.get("nation_id", "")) != nid and not state.are_allied(nid, str(target_city.get("nation_id", "")))):
					return -1.0
			if bool(c["coastal_only"]) and not bool(c["naval_ocean_capable"]) and ruleset.is_terrain_deep_water(terrain_id):
				return -1.0
		elif unit_domain != terrain_domain:
			return -1.0

	# Enemy units block passing through (combat is attack_unit)
	var ubc: Dictionary = c["units_by_cell"] as Dictionary
	var units_here: Array = ubc.get(to_cell, []) as Array
	var self_id: String = str(c["self_id"])
	var is_civilian: bool = bool(c["is_civilian"])
	var existing_same_role: int = 0
	for other_v: Variant in units_here:
		var other: Dictionary = other_v as Dictionary
		var onid: String = str(other.get("nation_id", ""))
		if onid != nid and not state.are_allied(nid, onid):
			return -1.0
		var oid: String = str(other.get("id", ""))
		if oid == self_id or exclude_unit_ids.has(oid):
			continue
		if onid == nid:
			var other_def: Dictionary = ruleset.get_unit(str(other.get("type_id", "")))
			var other_civ: bool = (str(other_def.get("role", "combat")) == "civilian")
			if other_civ == is_civilian:
				existing_same_role += 1

	# Non-allied cities block passing through (capture via attack_city)
	if not target_city.is_empty():
		var city_owner: String = str(target_city["nation_id"])
		if city_owner != nid and not state.are_allied(nid, city_owner):
			return -1.0

	# Closed Borders rule (W3.2): military units (excluding civilians & recon/scouts) cannot enter
	# territory owned by a met peaceful civilization without Open Borders or an Alliance.
	if state.closed_borders_enabled and not is_civilian and not bool(c["is_raider"]):
		if not bool(c["is_recon"]) and bool(c["has_combat_str"]):
			var tile_owner: String = str(tile.get("owner_nation_id", ""))
			if not tile_owner.is_empty() and tile_owner != nid and not state.is_raider_nation(tile_owner):
				if state.has_met(nid, tile_owner) and not state.can_enter_territory_at_peace(nid, tile_owner):
					return -1.0

	# Friendly stacking check:
	if is_civilian:
		if existing_same_role >= 1:
			return -1.0
	else:
		var army_cap: int = int(c["army_cap"])
		if existing_same_role + maxi(1, moving_army_count) > army_cap:
			return -1.0

	# Road bonus (tile.has_road OR road_speed improvement)
	var has_road: bool = bool(tile.get("has_road", false))
	var imp_id: String = str(tile.get("improvement", ""))
	if not has_road and not imp_id.is_empty() and ruleset.is_improvement_road_speed(imp_id):
		has_road = true

	var from_has_road: bool = from_cell.x >= 0 and bool(state.get_tile(from_cell).get("has_road", false))
	var road_mult: float = float(c["road_mult"])
	if has_road and (from_cell.x < 0 or from_has_road or not state.has_river_between(from_cell, to_cell)):
		return clampf(road_mult, 0.25, 1.0)

	var base_cost: float = float(terrain_def.get("move_cost", 1))
	var feature_id: String = str(tile.get("feature", ""))
	if not feature_id.is_empty():
		var feat_def: Dictionary = ruleset.get_feature(feature_id)
		base_cost += float(feat_def.get("move_cost_delta", 0))

	if bool(c["ignore_terrain_cost"]) or override_passable:
		return 1.0

	return maxf(1.0, base_cost)


static func is_river_stop(state: GameState, ruleset: Ruleset, unit: Dictionary, from_cell: Vector2i, to_cell: Vector2i, ctx: Dictionary = {}) -> bool:
	if from_cell.x < 0 or not state.has_river_between(from_cell, to_cell):
		return false
	if not ctx.is_empty():
		if str(ctx["unit_domain"]) != "land":
			return false
		if bool(ctx["ignore_terrain_cost"]) or bool(ctx["bridge_rivers"]):
			return false
	else:
		var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
		if str(udef.get("domain", "land")) != "land":
			return false
		var all_abilities: Array = CommandProcessor.collect_unit_abilities(state, ruleset, unit)
		if AbilitiesDSL.has_flag(all_abilities, "ignore_terrain_cost") or AbilitiesDSL.has_flag(all_abilities, "bridge_rivers"):
			return false
	if bool(state.get_tile(from_cell).get("has_road", false)) and bool(state.get_tile(to_cell).get("has_road", false)):
		return false
	return true


static func get_reachable_tile_cost(
	state: GameState,
	ruleset: Ruleset,
	unit: Dictionary,
	target: Vector2i,
	moving_army_count: int = 1,
	exclude_unit_ids: Array[String] = [],
	budget_override: float = -1.0
) -> float:
	## Authoritative single-target reachability check for _cmd_move_unit:
	## returns exact movement cost (>= 0.0) if reachable this turn, or -1.0 if unreachable.
	## Stops Dijkstra the instant target is settled and skips reconstructing unused paths!
	var start: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	if start == target or not state.is_valid_cell(target):
		return -1.0
	var budget: float = budget_override if budget_override >= 0.0 else float(unit.get("moves_left", 0.0))
	if budget <= 0.001:
		return -1.0
	var ctx: Dictionary = _make_step_ctx(state, ruleset, unit)
	# Instant target passability check before running Dijkstra
	if get_step_cost(state, ruleset, unit, target, Vector2i(-1, -1), moving_army_count, exclude_unit_ids, ctx) < 0.0:
		return -1.0
	var ignores_zoc: bool = bool(ctx["ignore_zoc"])
	var zoc_cells: Dictionary = ctx["zoc_cells"] as Dictionary
	var best_cost: Dictionary = {start: 0.0}
	var stops_here: Dictionary = {}
	var open: Array[Vector2i] = [start]
	var in_open: Dictionary = {start: true}
	var mw: int = state.map_width
	var mh: int = state.map_height
	var wx: bool = state.wrap_x
	var wy: bool = state.wrap_y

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
		in_open.erase(curr)

		if curr == target:
			return lowest
		if bool(stops_here.get(curr, false)):
			continue

		var curr_cost: float = lowest
		var curr_in_zoc: bool = (not ignores_zoc) and zoc_cells.has(curr)

		for neighbor: Vector2i in HexMath.get_neighbors(curr, mw, mh, wx, wy):
			var step: float = get_step_cost(state, ruleset, unit, neighbor, curr, moving_army_count, exclude_unit_ids, ctx)
			if step < 0.0:
				continue
			var forced_stop: bool = false
			var next_cost: float = curr_cost + step
			if is_river_stop(state, ruleset, unit, curr, neighbor, ctx):
				next_cost = budget
				forced_stop = true
			if curr_in_zoc and zoc_cells.has(neighbor):
				next_cost = budget
				forced_stop = true
			if curr == start and next_cost > budget and budget >= 1.0:
				next_cost = budget
				forced_stop = true
			if next_cost > budget + 0.001:
				continue
			if not best_cost.has(neighbor) or next_cost < float(best_cost[neighbor]) - 0.001:
				best_cost[neighbor] = next_cost
				stops_here[neighbor] = forced_stop
				if not in_open.has(neighbor):
					in_open[neighbor] = true
					open.append(neighbor)
	return float(best_cost.get(target, -1.0))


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

	var ctx: Dictionary = _make_step_ctx(state, ruleset, unit)
	var ignores_zoc: bool = bool(ctx["ignore_zoc"])
	var zoc_cells: Dictionary = ctx["zoc_cells"] as Dictionary

	var best_cost: Dictionary = {start: 0.0}
	var parent: Dictionary = {}
	var stops_here: Dictionary = {}
	var open: Array[Vector2i] = [start]
	var in_open: Dictionary = {start: true}
	var mw: int = state.map_width
	var mh: int = state.map_height
	var wx: bool = state.wrap_x
	var wy: bool = state.wrap_y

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
		in_open.erase(curr)

		if bool(stops_here.get(curr, false)):
			continue

		var curr_cost: float = lowest
		var curr_in_zoc: bool = (not ignores_zoc) and zoc_cells.has(curr)

		for neighbor: Vector2i in HexMath.get_neighbors(curr, mw, mh, wx, wy):
			var step: float = get_step_cost(state, ruleset, unit, neighbor, curr, moving_army_count, exclude_unit_ids, ctx)
			if step < 0.0:
				continue

			var forced_stop: bool = false
			var next_cost: float = curr_cost + step

			# River crossing consumes remaining movement unless bridged
			if is_river_stop(state, ruleset, unit, curr, neighbor, ctx):
				next_cost = budget
				forced_stop = true

			# Zone of Control: moving from enemy ZoC to enemy ZoC ends movement immediately
			if curr_in_zoc and zoc_cells.has(neighbor):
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
				if not in_open.has(neighbor):
					in_open[neighbor] = true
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

	var ctx: Dictionary = _make_step_ctx(state, ruleset, unit)
	if get_step_cost(state, ruleset, unit, goal, Vector2i(-1, -1), 1, [], ctx) < 0.0:
		return []
	var g_score: Dictionary = {start: 0.0}
	var f_score: Dictionary = {start: float(HexMath.hex_distance_map(start, goal, state.map_width, state.wrap_x, state.map_height, state.wrap_y))}
	var parent: Dictionary = {}
	var open: Array[Vector2i] = [start]
	var in_open: Dictionary = {start: true}
	var closed: Dictionary = {}
	var expanded: int = 0
	var mw: int = state.map_width
	var mh: int = state.map_height
	var wx: bool = state.wrap_x
	var wy: bool = state.wrap_y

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
		in_open.erase(curr)
		expanded += 1

		if curr == goal:
			return _reconstruct_path(parent, start, goal)

		closed[curr] = true
		for neighbor: Vector2i in HexMath.get_neighbors(curr, mw, mh, wx, wy):
			if closed.has(neighbor):
				continue
			var step: float = get_step_cost(state, ruleset, unit, neighbor, curr, 1, [], ctx)
			if step < 0.0:
				continue
			var tentative_g: float = float(g_score[curr]) + step
			if not g_score.has(neighbor) or tentative_g < float(g_score[neighbor]):
				parent[neighbor] = curr
				g_score[neighbor] = tentative_g
				var h: float = float(HexMath.hex_distance_map(neighbor, goal, mw, wx, mh, wy))
				f_score[neighbor] = tentative_g + h
				if not in_open.has(neighbor):
					in_open[neighbor] = true
					open.append(neighbor)

	return []


static func find_multi_turn_path(
	state: GameState,
	ruleset: Ruleset,
	unit: Dictionary,
	goal: Vector2i,
	require_explored: bool = true,
	max_steps: int = 36
) -> Array[Vector2i]:
	var start: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	if start == goal or not state.is_valid_cell(goal):
		return []
	var nid: String = str(unit.get("nation_id", ""))
	if require_explored and not (state.get_tile(goal).get("explored_by", []) as Array).has(nid):
		return []

	var ctx: Dictionary = _make_step_ctx(state, ruleset, unit)
	# Instant early-out if goal itself cannot be stepped onto (prevents 224-node fruitless A* across oceans/occupied enemy tiles!)
	if get_step_cost(state, ruleset, unit, goal, Vector2i(-1, -1), 1, [], ctx) < 0.0:
		return []
	var mw: int = state.map_width
	var mh: int = state.map_height
	var wx: bool = state.wrap_x
	var wy: bool = state.wrap_y
	var g_score: Dictionary = {start: 0.0}
	var f_score: Dictionary = {start: float(HexMath.hex_distance_map(start, goal, mw, wx, mh, wy))}
	var parent: Dictionary = {}
	var open: Array[Vector2i] = [start]
	var in_open: Dictionary = {start: true}
	var closed: Dictionary = {}
	var expanded: int = 0

	while not open.is_empty() and expanded < max_steps * 14:
		var best_idx: int = 0
		var best_f: float = float(f_score.get(open[0], 1e9))
		for i: int in range(1, open.size()):
			var fi: float = float(f_score.get(open[i], 1e9))
			if fi < best_f:
				best_f = fi
				best_idx = i
		var curr: Vector2i = open[best_idx]
		open.remove_at(best_idx)
		in_open.erase(curr)
		expanded += 1

		if curr == goal:
			return _reconstruct_path(parent, start, goal)

		closed[curr] = true
		for neighbor: Vector2i in HexMath.get_neighbors(curr, mw, mh, wx, wy):
			if closed.has(neighbor):
				continue
			if require_explored and not (state.get_tile(neighbor).get("explored_by", []) as Array).has(nid):
				continue
			var step: float = get_step_cost(state, ruleset, unit, neighbor, curr, 1, [], ctx)
			if step < 0.0:
				continue
			var tentative_g: float = float(g_score[curr]) + step
			if not g_score.has(neighbor) or tentative_g < float(g_score[neighbor]):
				parent[neighbor] = curr
				g_score[neighbor] = tentative_g
				var h: float = float(HexMath.hex_distance_map(neighbor, goal, mw, wx, mh, wy))
				f_score[neighbor] = tentative_g + h
				if not in_open.has(neighbor):
					in_open[neighbor] = true
					open.append(neighbor)

	return []


static func estimate_path_turns(state: GameState, ruleset: Ruleset, unit: Dictionary, path: Array[Vector2i]) -> int:
	if path.is_empty():
		return 0
	var max_m: float = maxf(1.0, float(unit.get("max_moves", 2.0)))
	var rem: float = float(unit.get("moves_left", 0.0))
	var turns: int = 1 if rem > 0.001 else 2
	if rem <= 0.001:
		rem = max_m
	var prev: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var ctx: Dictionary = _make_step_ctx(state, ruleset, unit)
	for step_cell: Vector2i in path:
		var cost: float = maxf(0.5, get_step_cost(state, ruleset, unit, step_cell, prev, 1, [], ctx))
		if cost > rem + 0.001:
			if rem >= max_m - 0.001:
				rem = 0.0
			else:
				turns += 1
				rem = maxf(0.0, max_m - cost)
		else:
			rem = maxf(0.0, rem - cost)
		if is_river_stop(state, ruleset, unit, prev, step_cell, ctx):
			rem = 0.0
		prev = step_cell
	return maxi(1, turns)


static func _cell_reveals_fog_or_ruin(state: GameState, cell: Vector2i, nid: String, sight: int) -> bool:
	var tile: Dictionary = state.get_tile(cell)
	if not str(tile.get("ruin", "")).is_empty():
		return true
	var check_r: int = clampi(sight, 1, 2)
	for sc: Vector2i in HexMath.get_spiral(cell, check_r, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
		if not (state.get_tile(sc).get("explored_by", []) as Array).has(nid):
			return true
	return false


static func has_reachable_unexplored_frontier(state: GameState, ruleset: Ruleset, unit: Dictionary) -> bool:
	## Full-map BFS (ignoring remaining moves_left this turn) to test whether ANY passable
	## unexplored fog or unclaimed ruin is still reachable by this unit on future turns.
	var nid: String = str(unit.get("nation_id", ""))
	var sight: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "sight"))))
	var start: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var ctx: Dictionary = _make_step_ctx(state, ruleset, unit)
	var visited: Dictionary = {start: true}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	var limit: int = maxi(600, state.map_width * state.map_height)
	var mw: int = state.map_width
	var mh: int = state.map_height
	var wx: bool = state.wrap_x
	var wy: bool = state.wrap_y
	while head < queue.size() and head < limit:
		var curr: Vector2i = queue[head]
		head += 1
		if curr != start and _cell_reveals_fog_or_ruin(state, curr, nid, sight):
			return true
		for nb: Vector2i in HexMath.get_neighbors(curr, mw, mh, wx, wy):
			if visited.has(nb):
				continue
			if not (state.get_tile(nb).get("explored_by", []) as Array).has(nid):
				return true
			if get_step_cost(state, ruleset, unit, nb, curr, 1, [], ctx) < 0.0:
				continue
			visited[nb] = true
			queue.append(nb)
	return false


static func _wrapped_hex_vec(
	a: Vector2i,
	b: Vector2i,
	width: int,
	height: int,
	wrap_x: bool,
	wrap_y: bool
) -> Vector2:
	## Shortest wrapped 2D displacement vector from hex a to hex b in odd-r plane coordinates.
	var ax: float = float(a.x) + (0.5 if (a.y & 1) == 1 else 0.0)
	var ay: float = float(a.y) * 0.8660254
	var bx: float = float(b.x) + (0.5 if (b.y & 1) == 1 else 0.0)
	var by: float = float(b.y) * 0.8660254
	var dx: float = bx - ax
	var dy: float = by - ay
	if wrap_x and width > 0:
		var fw: float = float(width)
		if dx > fw * 0.5:
			dx -= fw
		elif dx < -fw * 0.5:
			dx += fw
	if wrap_y and height >= 2 and (height & 1) == 0:
		var fh: float = float(height) * 0.8660254
		if dy > fh * 0.5:
			dy -= fh
		elif dy < -fh * 0.5:
			dy += fh
	return Vector2(dx, dy)


static func find_auto_explore_step(
	state: GameState,
	ruleset: Ruleset,
	unit: Dictionary,
	claimed_targets: Array[Vector2i] = []
) -> Vector2i:
	## Picks the highest-value reachable exploration step while coordinating with all other
	## friendly auto-exploring units (masking peer-claimed fog, repelling from peer positions/goals,
	## fanning out angular headings, steering clear of visible hostiles, and scoring multiple BFS
	## frontier candidates so 2+ explorers split into distinct directions instead of clumping).
	var reach: Dictionary = get_reachable_tiles(state, ruleset, unit)
	if reach.is_empty():
		return Vector2i(-1, -1)

	var uid: String = str(unit.get("id", ""))
	var nid: String = str(unit.get("nation_id", ""))
	var start: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	var sight: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "sight"))))
	var unit_str: float = float(udef.get("strength", 0))

	# Gather peer auto-explorers (positions, stored goals, shared same-turn claimed targets & heading vectors)
	var peer_positions: Array[Vector2i] = []
	var peer_goals: Array[Vector2i] = []
	var peer_headings: Array[Vector2] = []
	var claimed_fog_mask: Dictionary = {}

	for ct: Vector2i in claimed_targets:
		if state.is_valid_cell(ct) and not peer_goals.has(ct):
			peer_goals.append(ct)

	for other: Dictionary in state.get_nation_units(nid):
		var oid: String = str(other.get("id", ""))
		if oid == uid:
			continue
		if not bool(other.get("auto_explore", false)):
			continue
		var opos: Vector2i = Vector2i(int(other["x"]), int(other["y"]))
		peer_positions.append(opos)
		var og: Array = other.get("auto_explore_goal", []) as Array
		var has_goal: bool = false
		if og.size() == 2:
			var gcell: Vector2i = Vector2i(int(og[0]), int(og[1]))
			if state.is_valid_cell(gcell):
				has_goal = true
				if not peer_goals.has(gcell):
					peer_goals.append(gcell)
				var gv: Vector2 = _wrapped_hex_vec(start, gcell, state.map_width, state.map_height, state.wrap_x, state.wrap_y)
				if gv.length_squared() > 0.01:
					peer_headings.append(gv.normalized())
		if not has_goal and opos != start:
			var d_op: int = HexMath.hex_distance_map(start, opos, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
			if d_op <= sight * 3 + 4:
				var pv: Vector2 = _wrapped_hex_vec(start, opos, state.map_width, state.map_height, state.wrap_x, state.wrap_y)
				if pv.length_squared() > 0.01:
					peer_headings.append(pv.normalized())

	for ct_g: Vector2i in claimed_targets:
		if state.is_valid_cell(ct_g) and ct_g != start:
			var cgv: Vector2 = _wrapped_hex_vec(start, ct_g, state.map_width, state.map_height, state.wrap_x, state.wrap_y)
			if cgv.length_squared() > 0.01:
				var cg_norm: Vector2 = cgv.normalized()
				var dup_h: bool = false
				for eh: Vector2 in peer_headings:
					if eh.dot(cg_norm) > 0.98:
						dup_h = true
						break
				if not dup_h:
					peer_headings.append(cg_norm)

	# Mark unexplored tiles already inside a peer goal's sight radius so we prefer fresh uncontested fog!
	for pg: Vector2i in peer_goals:
		for sc_p: Vector2i in HexMath.get_spiral(pg, sight, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
			if not (state.get_tile(sc_p).get("explored_by", []) as Array).has(nid):
				claimed_fog_mask[sc_p] = true

	var has_peers: bool = (not peer_positions.is_empty()) or (not peer_goals.is_empty())
	var best_cell: Vector2i = Vector2i(-1, -1)
	var best_score: float = -1e9
	var best_unique_fog: int = 0
	var best_unclaimed_ruin: bool = false
	var any_fog_gain: bool = false

	for cell_var: Variant in reach.keys():
		var cell: Vector2i = cell_var as Vector2i
		var tile: Dictionary = state.get_tile(cell)
		var score: float = 0.0

		# Count unexplored hexes this step would reveal, prioritizing uncontested fog
		var raw_fog: int = 0
		var unique_fog: int = 0
		for sc: Vector2i in HexMath.get_spiral(cell, sight, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
			if not (state.get_tile(sc).get("explored_by", []) as Array).has(nid):
				raw_fog += 1
				if not claimed_fog_mask.has(sc):
					unique_fog += 1
		if raw_fog > 0:
			any_fog_gain = true
		score += float(unique_fog) * 18.0 + float(raw_fog - unique_fog) * 2.0

		# High value for ancient ruins / anomalies (unless already claimed/closer to a peer explorer)
		var is_unclaimed_ruin: bool = false
		if not str(tile.get("ruin", "")).is_empty():
			any_fog_gain = true
			var my_d_ruin: int = HexMath.hex_distance_map(start, cell, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
			var peer_owns_ruin: bool = peer_goals.has(cell)
			if not peer_owns_ruin:
				for pp_r: Vector2i in peer_positions:
					if HexMath.hex_distance_map(pp_r, cell, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < my_d_ruin:
						peer_owns_ruin = true
						break
			if not peer_owns_ruin:
				score += 85.0
				is_unclaimed_ruin = true

		# Avoid stepping adjacent to visible hostile combat units (and softly steer away from radius 2)
		var danger_adj: int = 0
		var danger_near: int = 0
		for sc_d: Vector2i in HexMath.get_spiral(cell, 2, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
			if sc_d == cell or not (state.get_tile(sc_d).get("visible_by", []) as Array).has(nid):
				continue
			for eu: Dictionary in state.get_enemy_units_at(sc_d, nid):
				if state.are_at_war(nid, str(eu["nation_id"])):
					var edef: Dictionary = ruleset.get_unit(str(eu["type_id"]))
					if str(edef.get("role", "combat")) == "civilian":
						continue
					var d_eu: int = HexMath.hex_distance_map(cell, sc_d, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
					if d_eu <= 1:
						danger_adj += 1
					else:
						danger_near += 1
		if danger_adj > 0:
			score -= float(danger_adj) * (75.0 if unit_str <= 10.0 else 30.0)
		if danger_near > 0:
			score -= float(danger_near) * (14.0 if unit_str <= 10.0 else 6.0)

		# Peer explorer anti-clumping & radial heading divergence
		if has_peers:
			for ppos: Vector2i in peer_positions:
				var d_now: int = HexMath.hex_distance_map(start, ppos, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
				var d_cand: int = HexMath.hex_distance_map(cell, ppos, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
				var min_sep: int = sight * 2 + 1
				if d_cand <= min_sep:
					score -= float(min_sep + 1 - d_cand) * 18.0
				if d_now <= sight * 2 + 3:
					score += float(d_cand - d_now) * 24.0
			for pgoal: Vector2i in peer_goals:
				var d_g: int = HexMath.hex_distance_map(cell, pgoal, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
				if d_g <= sight * 2 + 2:
					score -= float(sight * 2 + 3 - d_g) * 24.0
			if not peer_headings.is_empty():
				var step_v: Vector2 = _wrapped_hex_vec(start, cell, state.map_width, state.map_height, state.wrap_x, state.wrap_y)
				if step_v.length_squared() > 0.001:
					var step_n: Vector2 = step_v.normalized()
					for ph: Vector2 in peer_headings:
						score -= step_n.dot(ph) * 40.0

		# Prefer hills for elevation sight bonus
		if str(tile.get("terrain", "")) == "hills":
			score += 3.0

		if score > best_score:
			best_score = score
			best_cell = cell
			best_unique_fog = unique_fog
			best_unclaimed_ruin = is_unclaimed_ruin

	var can_take_immediate: bool = false
	if not has_peers:
		can_take_immediate = (any_fog_gain and best_cell.x >= 0 and best_score > -20.0)
	else:
		can_take_immediate = (best_cell.x >= 0 and (best_unique_fog > 0 or best_unclaimed_ruin) and best_score > 14.0)

	if can_take_immediate:
		unit["auto_explore_goal"] = [best_cell.x, best_cell.y]
		if not claimed_targets.has(best_cell):
			claimed_targets.append(best_cell)
		return best_cell

	# Multi-candidate full-map BFS frontier search:
	# Evaluates up to 48 distinct reachable frontier cells so 2+ explorers immediately fan out
	# toward separate unexplored regions instead of chasing the single nearest frontier cell!
	var bfs_ctx: Dictionary = _make_step_ctx(state, ruleset, unit)
	var mw_b: int = state.map_width
	var mh_b: int = state.map_height
	var wx_b: bool = state.wrap_x
	var wy_b: bool = state.wrap_y
	var visited: Dictionary = {start: true}
	var bfs_parent: Dictionary = {}
	var bfs_dist: Dictionary = {start: 0}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	var limit: int = maxi(600, mw_b * mh_b)
	var candidates: Array[Dictionary] = []
	var first_hit_dist: int = -1
	var max_candidates: int = 48 if has_peers else 12

	while head < queue.size() and head < limit:
		var curr: Vector2i = queue[head]
		head += 1
		var cdist: int = int(bfs_dist.get(curr, 0))
		if first_hit_dist >= 0 and candidates.size() >= (16 if has_peers else 4) and cdist > first_hit_dist + 10:
			break
		if curr != start and _cell_reveals_fog_or_ruin(state, curr, nid, sight):
			if first_hit_dist < 0:
				first_hit_dist = cdist
			candidates.append({"cell": curr, "dist": cdist})
			if candidates.size() >= max_candidates:
				break
		for nb: Vector2i in HexMath.get_neighbors(curr, mw_b, mh_b, wx_b, wy_b):
			if visited.has(nb):
				continue
			if not (state.get_tile(nb).get("explored_by", []) as Array).has(nid):
				continue
			if get_step_cost(state, ruleset, unit, nb, curr, 1, [], bfs_ctx) < 0.0:
				continue
			visited[nb] = true
			bfs_parent[nb] = curr
			bfs_dist[nb] = cdist + 1
			queue.append(nb)

	if candidates.is_empty():
		# Fallback to immediate step if a peer-penalized 1-turn step was the ONLY fog left on the map
		if any_fog_gain and best_cell.x >= 0 and best_score > -180.0:
			unit["auto_explore_goal"] = [best_cell.x, best_cell.y]
			if not claimed_targets.has(best_cell):
				claimed_targets.append(best_cell)
			return best_cell
		return Vector2i(-1, -1)

	var frontier_goal: Vector2i = Vector2i(-1, -1)
	var best_goal_score: float = -1e9
	for cand: Dictionary in candidates:
		var ccell: Vector2i = cand["cell"] as Vector2i
		var cdist: int = int(cand["dist"])
		var raw_fg: int = 0
		var uniq_fg: int = 0
		for sc_f: Vector2i in HexMath.get_spiral(ccell, sight, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
			if not (state.get_tile(sc_f).get("explored_by", []) as Array).has(nid):
				raw_fg += 1
				if not claimed_fog_mask.has(sc_f):
					uniq_fg += 1
		var c_score: float = float(uniq_fg) * 18.0 + float(raw_fg - uniq_fg) * 2.0 - float(cdist) * 5.0
		var ctile: Dictionary = state.get_tile(ccell)
		if not str(ctile.get("ruin", "")).is_empty() and not peer_goals.has(ccell):
			c_score += 80.0
		# Soft hostile check at frontier candidate
		for sc_h: Vector2i in HexMath.get_spiral(ccell, 1, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
			if sc_h == ccell or not (state.get_tile(sc_h).get("visible_by", []) as Array).has(nid):
				continue
			for eu_h: Dictionary in state.get_enemy_units_at(sc_h, nid):
				if state.are_at_war(nid, str(eu_h["nation_id"])):
					var ed_h: Dictionary = ruleset.get_unit(str(eu_h["type_id"]))
					if str(ed_h.get("role", "combat")) != "civilian":
						c_score -= 60.0
						break
		if has_peers:
			for ppos: Vector2i in peer_positions:
				var dp: int = HexMath.hex_distance_map(ccell, ppos, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
				if dp <= sight * 2 + 2:
					c_score -= float(sight * 2 + 3 - dp) * 26.0
			for pgoal: Vector2i in peer_goals:
				var dg: int = HexMath.hex_distance_map(ccell, pgoal, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
				if dg <= sight * 3 + 2:
					c_score -= float(sight * 3 + 3 - dg) * 34.0
			if not peer_headings.is_empty():
				var cv: Vector2 = _wrapped_hex_vec(start, ccell, state.map_width, state.map_height, state.wrap_x, state.wrap_y)
				if cv.length_squared() > 0.001:
					var cn: Vector2 = cv.normalized()
					for ph: Vector2 in peer_headings:
						c_score -= cn.dot(ph) * 46.0
		if c_score > best_goal_score:
			best_goal_score = c_score
			frontier_goal = ccell

	if frontier_goal.x < 0:
		return Vector2i(-1, -1)

	unit["auto_explore_goal"] = [frontier_goal.x, frontier_goal.y]
	if not claimed_targets.has(frontier_goal):
		claimed_targets.append(frontier_goal)

	# Prefer lowest-cost multi-turn A* path, falling back directly to the guaranteed BFS path!
	var path: Array[Vector2i] = find_multi_turn_path(state, ruleset, unit, frontier_goal, true, 64)
	if path.is_empty():
		path = _reconstruct_path(bfs_parent, start, frontier_goal)
	if not path.is_empty():
		# Pick the furthest step along path that is reachable with current moves_left
		for i: int in range(path.size() - 1, -1, -1):
			if reach.has(path[i]):
				return path[i]

	# Fallback: reachable tile closest to frontier_goal (only if no path step fit current partial moves)
	var curr_d: int = HexMath.hex_distance_map(start, frontier_goal, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
	var fallback: Vector2i = Vector2i(-1, -1)
	var best_d: int = curr_d
	for cell_var: Variant in reach.keys():
		var c: Vector2i = cell_var as Vector2i
		var d: int = HexMath.hex_distance_map(c, frontier_goal, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
		if d < best_d:
			best_d = d
			fallback = c
	return fallback


static func _reconstruct_path(parent: Dictionary, start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var rev: Array[Vector2i] = []
	var curr: Vector2i = goal
	while curr != start and parent.has(curr):
		rev.append(curr)
		curr = parent[curr] as Vector2i
	rev.reverse()
	return rev
