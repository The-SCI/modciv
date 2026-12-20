class_name AIController
extends RefCounted
## Headless AI controller that works seamlessly with ANY total-conversion ruleset.


static func play_turn(state: GameState, ruleset: Ruleset) -> Array[Dictionary]:
	var all_events: Array[Dictionary] = []
	var nid: String = state.get_active_nation_id()
	if nid.is_empty() or not state.winner_nation_id.is_empty():
		return all_events

	var nation: Dictionary = state.nations[nid] as Dictionary
	if not bool(nation.get("is_ai", false)):
		return all_events

	# 1. Pick research if idle
	if str(nation.get("current_tech_id", "")).is_empty():
		var best_tech: String = _pick_available_tech(ruleset, nation)
		if not best_tech.is_empty():
			var res: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "set_research",
				"tech_id": best_tech,
			})
			all_events.append_array(res.get("events", []))

	# 2. Adopt policy if affordable
	var affordable_policy: String = _pick_affordable_policy(ruleset, nation)
	if not affordable_policy.is_empty():
		var pol_res: Dictionary = CommandProcessor.execute(state, ruleset, {
			"type": "adopt_policy",
			"policy_id": affordable_policy,
		})
		if bool(pol_res["ok"]):
			all_events.append_array(pol_res["events"])

	# 3. City bombardments against nearby hostile units
	for city: Dictionary in state.get_nation_cities(nid):
		var cstats: Dictionary = CommandProcessor.get_city_combat_stats(state, ruleset, city)
		if int(cstats["ranged_strength"]) <= 0 or bool(city.get("attacked_this_turn", false)):
			continue
		var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
		for cell: Vector2i in HexMath.get_spiral(cpos, int(cstats["attack_range"]), state.map_width, state.map_height, state.wrap_x):
			var enemies: Array[Dictionary] = state.get_enemy_units_at(cell, nid)
			if not enemies.is_empty() and state.are_at_war(nid, str(enemies[0]["nation_id"])):
				var bres: Dictionary = CommandProcessor.execute(state, ruleset, {
					"type": "city_bombard",
					"city_id": str(city["id"]),
					"defender_id": str(enemies[0]["id"]),
				})
				if bool(bres["ok"]):
					all_events.append_array(bres["events"])
					break

	# 4. Act with units
	var unit_ids: Array[String] = []
	for u: Dictionary in state.get_nation_units(nid):
		unit_ids.append(str(u["id"]))

	for uid: String in unit_ids:
		if not state.units.has(uid) or not state.winner_nation_id.is_empty():
			continue
		var unit: Dictionary = state.units[uid] as Dictionary
		var udef: Dictionary = ruleset.get_unit(str(unit["type_id"]))
		var abilities: Array = CommandProcessor.collect_unit_abilities(state, ruleset, unit)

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

		# Settler logic
		if AbilitiesDSL.has_flag(abilities, "can_found_city"):
			var found_res: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "found_city",
				"unit_id": uid,
			})
			if bool(found_res["ok"]):
				all_events.append_array(found_res["events"])
				continue
			_move_towards_best_reachable(state, ruleset, unit, all_events, false)
			if state.units.has(uid):
				var retry: Dictionary = CommandProcessor.execute(state, ruleset, {
					"type": "found_city",
					"unit_id": uid,
				})
				if bool(retry["ok"]):
					all_events.append_array(retry["events"])
			continue

		# Worker logic
		if AbilitiesDSL.has_flag(abilities, "can_build_improvements"):
			var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
			var tile: Dictionary = state.get_tile(pos)
			if str(tile.get("improvement", "")).is_empty() and str(tile.get("city_id", "")).is_empty():
				var imp_id: String = _pick_valid_improvement(ruleset, nation, tile)
				if not imp_id.is_empty():
					var bres: Dictionary = CommandProcessor.execute(state, ruleset, {
						"type": "build_improvement",
						"unit_id": uid,
						"improvement_id": imp_id,
					})
					if bool(bres["ok"]):
						all_events.append_array(bres["events"])
						continue
			_move_towards_best_reachable(state, ruleset, unit, all_events, false)
			continue

		# Combat units: attack enemy unit or hostile city in range if at war, else explore
		if int(udef.get("strength", 0)) > 0 or int(udef.get("ranged_strength", 0)) > 0:
			var target_enemy: Dictionary = _find_hostile_enemy_in_range(state, ruleset, unit)
			if not target_enemy.is_empty():
				var ares: Dictionary = CommandProcessor.execute(state, ruleset, {
					"type": "attack_unit",
					"attacker_id": uid,
					"defender_id": str(target_enemy["id"]),
				})
				if bool(ares["ok"]):
					all_events.append_array(ares["events"])
					continue
			var target_city: Dictionary = _find_hostile_city_in_range(state, ruleset, unit)
			if not target_city.is_empty():
				var cres: Dictionary = CommandProcessor.execute(state, ruleset, {
					"type": "attack_city",
					"attacker_id": uid,
					"city_id": str(target_city["id"]),
				})
				if bool(cres["ok"]):
					all_events.append_array(cres["events"])
					continue
			_move_towards_best_reachable(state, ruleset, unit, all_events, true)

	# 5. Assign city production dynamically from whatever units/buildings exist in the active ruleset!
	for city: Dictionary in state.get_nation_cities(nid):
		if (city.get("current_production", {}) as Dictionary).is_empty():
			var choice: Dictionary = _pick_city_production(state, ruleset, nation, city)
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


static func _pick_available_tech(ruleset: Ruleset, nation: Dictionary) -> String:
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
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


static func _pick_affordable_policy(ruleset: Ruleset, nation: Dictionary) -> String:
	var active: Array = nation.get("active_policies", []) as Array
	var pts: int = int(nation.get("policy_points", 0))
	for pid_var: Variant in ruleset.policies.keys():
		var pid: String = str(pid_var)
		if active.has(pid):
			continue
		var pdef: Dictionary = ruleset.get_policy(pid)
		if int(pdef.get("cost", 20)) > pts:
			continue
		var ok: bool = true
		for pre: Variant in pdef.get("prerequisites", []):
			if not active.has(str(pre)):
				ok = false
				break
		if ok:
			return pid
	return ""


static func _pick_available_promotion(ruleset: Ruleset, unit: Dictionary) -> String:
	var xp_need: int = CommandProcessor.get_xp_for_next_level(ruleset, int(unit.get("level", 1)))
	if int(unit.get("xp", 0)) < xp_need:
		return ""
	var owned: Array = unit.get("promotions", []) as Array
	var u_tags: Array = ruleset.get_unit(str(unit["type_id"])).get("tags", []) as Array
	for pid_var: Variant in ruleset.promotions.keys():
		var pid: String = str(pid_var)
		if owned.has(pid):
			continue
		var pdef: Dictionary = ruleset.get_promotion(pid)
		var req: Array = pdef.get("required_tags", []) as Array
		if req.is_empty():
			return pid
		for rt: Variant in req:
			if u_tags.has(str(rt)):
				return pid
	return ""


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


static func _find_hostile_enemy_in_range(state: GameState, ruleset: Ruleset, unit: Dictionary) -> Dictionary:
	var rng: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "range"))))
	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var nid: String = str(unit["nation_id"])
	for cell: Vector2i in HexMath.get_spiral(pos, rng, state.map_width, state.map_height, state.wrap_x):
		if cell == pos:
			continue
		for e: Dictionary in state.get_enemy_units_at(cell, nid):
			if state.are_at_war(nid, str(e["nation_id"])):
				return e
	return {}


static func _find_hostile_city_in_range(state: GameState, ruleset: Ruleset, unit: Dictionary) -> Dictionary:
	var rng: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "range"))))
	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var nid: String = str(unit["nation_id"])
	for cell: Vector2i in HexMath.get_spiral(pos, rng, state.map_width, state.map_height, state.wrap_x):
		if cell == pos:
			continue
		var c: Dictionary = state.get_city_at(cell)
		if not c.is_empty() and state.are_at_war(nid, str(c["nation_id"])):
			return c
	return {}


static func _move_towards_best_reachable(state: GameState, ruleset: Ruleset, unit: Dictionary, events: Array[Dictionary], prefer_unexplored: bool) -> void:
	var reachable: Dictionary = HexPathfinder.get_reachable_tiles(state, ruleset, unit)
	if reachable.is_empty():
		return
	var nid: String = str(unit["nation_id"])
	var yids: Array[String] = ruleset.get_yield_ids()
	var best_cell: Vector2i = Vector2i(-1, -1)
	var best_score: float = -1e9
	for cell_var: Variant in reachable.keys():
		var cell: Vector2i = cell_var as Vector2i
		var score: float = 0.0
		if prefer_unexplored:
			for n: Vector2i in HexMath.get_neighbors(cell, state.map_width, state.map_height, state.wrap_x):
				if not (state.get_tile(n)["explored_by"] as Array).has(nid):
					score += 4.0
		var ty: Dictionary = CommandProcessor.compute_tile_yields(ruleset, state.get_tile(cell))
		for yk: String in yids:
			score += float(int(ty.get(yk, 0)))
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


static func _pick_city_production(state: GameState, ruleset: Ruleset, nation: Dictionary, city: Dictionary) -> Dictionary:
	var nid: String = str(nation["id"])
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var built: Array = city.get("buildings", []) as Array
	var unit_count: int = state.get_nation_units(nid).size()
	var city_count: int = state.get_nation_cities(nid).size()

	# Dynamically pick strongest available combat unit if army is small
	if unit_count < city_count * 2 + 1:
		var best_uid: String = ""
		var best_str: int = 0
		for uid_var: Variant in ruleset.units.keys():
			var uid: String = str(uid_var)
			var udef: Dictionary = ruleset.get_unit(uid)
			var req: String = str(udef.get("required_tech", ""))
			if not req.is_empty() and not unlocked.has(req):
				continue
			if str(udef.get("domain", "land")) == "naval" and not CommandProcessor._is_city_coastal(state, ruleset, city):
				continue
			var s: int = maxi(int(udef.get("strength", 0)), int(udef.get("ranged_strength", 0)))
			if s > best_str:
				best_str = s
				best_uid = uid
		if not best_uid.is_empty():
			return {"item_type": "unit", "item_id": best_uid}

	# Dynamically pick cheapest unbuilt buildable building
	var best_bid: String = ""
	var best_cost: int = 999999
	for bid_var: Variant in ruleset.buildings.keys():
		var bid: String = str(bid_var)
		if built.has(bid):
			continue
		var bdef: Dictionary = ruleset.get_building(bid)
		if not bool(bdef.get("buildable", true)):
			continue
		var req: String = str(bdef.get("required_tech", ""))
		if not req.is_empty() and not unlocked.has(req):
			continue
		var c: int = int(bdef.get("cost", 50))
		if c < best_cost:
			best_cost = c
			best_bid = bid
	if not best_bid.is_empty():
		return {"item_type": "building", "item_id": best_bid}

	# Expand with any settler-flagged unit if < 3 cities
	if city_count < 3:
		for uid_var: Variant in ruleset.units.keys():
			var uid: String = str(uid_var)
			var udef: Dictionary = ruleset.get_unit(uid)
			var req: String = str(udef.get("required_tech", ""))
			if (req.is_empty() or unlocked.has(req)) and AbilitiesDSL.has_flag(udef.get("abilities", []), "can_found_city"):
				return {"item_type": "unit", "item_id": uid}
	return {}
