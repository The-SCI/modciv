class_name CityProcessor
extends RefCounted
## City founding, production queues, rush-buy, wonders, governors, rally points, templates, tile yields, improvement takeovers & stability.

static func get_rush_buy_cost(state: GameState, ruleset: Ruleset, city: Dictionary, item_type: String, item_id: String) -> int:
	var nid: String = str(city["nation_id"])
	var prod_cost: int = get_item_production_cost(state, ruleset, nid, item_type, item_id)
	var mult: float = float(ruleset.config.get("rush_buy_gold_mult", 2.2))
	return maxi(25, int(round(float(prod_cost) * mult)))


static func get_item_production_cost(state: GameState, ruleset: Ruleset, nation_id: String, item_type: String, item_id: String) -> int:
	var raw_cost: int = 40
	var strat_discount: int = 0
	if item_type == "unit":
		var udef: Dictionary = ruleset.get_unit(item_id)
		raw_cost = int(udef.get("cost", 40))
		var sres: String = str(udef.get("strategic_resource", ""))
		if not sres.is_empty() and CommandProcessor.nation_has_resource_access(state, ruleset, nation_id, sres):
			strat_discount = -20
	elif item_type == "building":
		raw_cost = int(ruleset.get_building(item_id).get("cost", 50))
	elif item_type == "project":
		raw_cost = 45
	var nation_ab: Array = CommandProcessor.collect_nation_abilities(state, ruleset, nation_id)
	var suz_b: Dictionary = CommandProcessor.get_nation_suzerain_bonuses(state, ruleset, nation_id)
	var cs_unit_mod: int = int(suz_b.get("unit_cost_mod_pct", 0)) if item_type == "unit" else 0
	var cost_pct: int = AbilitiesDSL.evaluate_build_cost_pct(nation_ab, item_type) + strat_discount + cs_unit_mod
	var mod_cost: float = float(raw_cost) * maxf(0.25, 1.0 + float(cost_pct) / 100.0)
	return maxi(5, int(round(mod_cost * state.speed_multiplier)))


static func get_tile_purchase_cost(state: GameState, ruleset: Ruleset, city: Dictionary, cell: Vector2i) -> int:
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var dist: int = HexMath.hex_distance_map(cpos, cell, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
	var tile: Dictionary = state.get_tile(cell)
	var base: int = int(ruleset.config.get("base_tile_buy_cost", 30)) + maxi(0, dist - 1) * 18
	if not str(tile.get("resource", "")).is_empty():
		base += 15
	if int(tile.get("river_edges", 0)) != 0:
		base += 8
	base += int(city.get("tiles_purchased", 0)) * 5
	return maxi(15, int(round(float(base) * state.speed_multiplier)))


static func get_buyable_tiles_with_costs(state: GameState, ruleset: Ruleset, city_id: String) -> Dictionary:
	## Returns every currently purchasable border hex around city_id mapped to its live dynamic Gold cost.
	var out: Dictionary = {}
	if not state.cities.has(city_id):
		return out
	var city: Dictionary = state.cities[city_id] as Dictionary
	var nid: String = str(city["nation_id"])
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var max_rad: int = maxi(2, int(ruleset.get_city_type(str(city.get("city_type_id", ""))).get("max_work_radius", ruleset.config.get("max_city_work_radius", 2))))
	for cell: Vector2i in HexMath.get_spiral(cpos, max_rad, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
		if not str(state.get_tile(cell).get("owner_nation_id", "")).is_empty():
			continue
		for nb: Vector2i in HexMath.get_neighbors(cell, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
			if str(state.get_tile(nb).get("owner_nation_id", "")) == nid:
				out[cell] = get_tile_purchase_cost(state, ruleset, city, cell)
				break
	return out


static func _cmd_found_city(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return CommandProcessor._fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return CommandProcessor._fail("Unit does not belong to active nation.")

	var all_ab: Array = CommandProcessor.collect_unit_abilities(state, ruleset, unit)
	if not AbilitiesDSL.has_flag(all_ab, "can_found_city"):
		return CommandProcessor._fail("This unit cannot found a settlement.")
	if state.is_twist_enabled("one_city") and not state.get_nation_cities(active_nid).is_empty():
		return CommandProcessor._fail("One-City Challenge: cannot found a second settlement.")

	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var tile: Dictionary = state.get_tile(pos)
	var tid: String = str(tile["terrain"])
	var tdef: Dictionary = ruleset.get_terrain(tid)
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var sp_def: Dictionary = ruleset.get_species(str(nation.get("species_id", "")))
	var sp_habitable: Array = sp_def.get("habitable_terrains", []) as Array
	var dsl_settle: Array[String] = AbilitiesDSL.get_allowed_settle_terrains(all_ab)

	var can_settle_here: bool = bool(tdef.get("settleable", str(tdef.get("domain", "land")) == "land" and bool(tdef.get("passable", true))))
	if sp_habitable.has(tid) or dsl_settle.has(tid):
		can_settle_here = true
	if not can_settle_here:
		return CommandProcessor._fail("Cannot settle on '%s'." % str(tdef.get("name", tid)))

	var city_type_id: String = str(cmd.get("city_type_id", ruleset.get_default_city_type_id(sp_def)))
	var ct: Dictionary = ruleset.get_city_type(city_type_id)
	var min_dist: int = int(ct.get("min_distance", ruleset.config.get("min_city_distance", 3)))
	for existing_var: Variant in state.cities.values():
		var existing: Dictionary = existing_var as Dictionary
		var epos: Vector2i = Vector2i(int(existing["x"]), int(existing["y"]))
		if HexMath.hex_distance_map(pos, epos, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < min_dist:
			return CommandProcessor._fail("Too close to another settlement (minimum distance %d)." % min_dist)
	for cs_v: Variant in state.city_states.values():
		var cs: Dictionary = cs_v as Dictionary
		if bool(cs.get("annexed", false)):
			continue
		var cs_pos: Vector2i = Vector2i(int(cs.get("x", 0)), int(cs.get("y", 0)))
		if HexMath.hex_distance_map(pos, cs_pos, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < 2:
			return CommandProcessor._fail("Too close to Independent City-State %s." % str(cs.get("name", cs.get("id", ""))))

	var custom_name: String = str(cmd.get("city_name", "")).strip_edges()
	var city_name: String = custom_name if not custom_name.is_empty() else _next_city_name(ruleset, nation)
	var cid: String = state.allocate_city_id()
	var is_capital: bool = state.get_nation_cities(active_nid).is_empty()
	var initial_buildings: Array[String] = []
	var cap_bldg: String = str(ruleset.config.get("capital_building_id", "palace"))
	if is_capital and not cap_bldg.is_empty() and ruleset.buildings.has(cap_bldg):
		initial_buildings.append(cap_bldg)

	var sp_city: Dictionary = sp_def.get("city_stat_mods", {}) as Dictionary
	var border_radius: int = int(ct.get("border_radius", ruleset.config.get("initial_border_radius", 1))) + int(sp_city.get("border_radius_add", 0))
	var city: Dictionary = {
		"id": cid,
		"name": city_name,
		"nation_id": active_nid,
		"city_type_id": city_type_id,
		"x": pos.x,
		"y": pos.y,
		"is_capital": is_capital,
		"is_puppet": false,
		"focus": "balanced",
		"population": 1,
		"food_stored": 0,
		"production_stored": 0,
		"culture_stored": 0,
		"border_radius": border_radius,
		"hp": 150,
		"max_hp": 150,
		"attacked_this_turn": false,
		"buildings": initial_buildings,
		"current_production": {},
		"production_queue": [],
		"locked_tiles": [],
		"worked_tiles": [],
		"goods": {},
	}
	var cstats: Dictionary = CommandProcessor.get_city_combat_stats(state, ruleset, city)
	city["hp"] = int(cstats["max_hp"])
	city["max_hp"] = int(cstats["max_hp"])

	state.cities[cid] = city
	tile["city_id"] = cid
	tile["owner_nation_id"] = active_nid
	tile["owner_city_id"] = cid
	tile["feature"] = ""
	tile["has_road"] = true

	for claim_cell: Vector2i in HexMath.get_spiral(pos, border_radius, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
		var ct_tile: Dictionary = state.get_tile(claim_cell)
		if str(ct_tile.get("owner_nation_id", "")).is_empty():
			ct_tile["owner_nation_id"] = active_nid
			ct_tile["owner_city_id"] = cid

	compute_city_yields(state, ruleset, city)
	state.units.erase(uid)
	CommandProcessor.recompute_visibility(state, ruleset, active_nid)
	state.record_turn_event(active_nid, "city", "Founded %s" % city_name, pos)

	var found_events: Array[Dictionary] = [{
		"type": "city_founded",
		"city_id": cid,
		"nation_id": active_nid,
		"name": city_name,
		"city_type_id": city_type_id,
		"pos": [pos.x, pos.y],
	}]
	if _is_city_coastal(state, ruleset, city):
		CommandProcessor.trigger_eureka_check(state, ruleset, active_nid, "found_coastal_city", "", found_events)
	CommandProcessor.trigger_eureka_check(state, ruleset, active_nid, "city_count", str(state.get_nation_cities(active_nid).size()), found_events)
	return CommandProcessor._ok(found_events)


static func _cmd_build_improvement(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	var imp_id: String = str(cmd.get("improvement_id", ""))
	if not state.units.has(uid):
		return CommandProcessor._fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return CommandProcessor._fail("Unit does not belong to active nation.")
	if float(unit["moves_left"]) <= 0.001:
		return CommandProcessor._fail("Unit has no movement points remaining.")

	if not AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(state, ruleset, unit), "can_build_improvements"):
		return CommandProcessor._fail("Unit cannot build tile improvements.")

	var imp_def: Dictionary = ruleset.get_improvement(imp_id)
	if imp_def.is_empty():
		return CommandProcessor._fail("Unknown improvement '%s'." % imp_id)

	var req_tech: String = str(imp_def.get("required_tech", ""))
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	if not req_tech.is_empty() and not (nation.get("unlocked_techs", []) as Array).has(req_tech):
		return CommandProcessor._fail("Requires technology '%s'." % req_tech)

	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var tile: Dictionary = state.get_tile(pos)
	if not str(tile.get("city_id", "")).is_empty():
		return CommandProcessor._fail("Cannot build improvement directly on a settlement tile.")
	var vt: Array = imp_def.get("valid_terrains", []) as Array
	if not vt.is_empty() and not vt.has(str(tile["terrain"])):
		return CommandProcessor._fail("Invalid terrain for '%s'." % imp_id)
	var vf: Array = imp_def.get("valid_features", []) as Array
	if not vf.is_empty() and not vf.has(str(tile["feature"])):
		return CommandProcessor._fail("Invalid feature for '%s'." % imp_id)

	tile["improvement"] = imp_id
	if str(tile.get("owner_nation_id", "")) == active_nid:
		var ctrl_cid: String = get_controlling_city_id(state, pos)
		if not ctrl_cid.is_empty() and state.cities.has(ctrl_cid):
			tile["owner_city_id"] = ctrl_cid
			compute_city_yields(state, ruleset, state.cities[ctrl_cid] as Dictionary)
	unit["moves_left"] = 0.0
	unit["acted_this_turn"] = true
	var events: Array[Dictionary] = [{
		"type": "improvement_built",
		"unit_id": uid,
		"unit_type": str(unit["type_id"]),
		"improvement_id": imp_id,
		"pos": [pos.x, pos.y],
		"nation_id": active_nid,
	}]

	CommandProcessor.trigger_eureka_check(state, ruleset, active_nid, "build_improvement", imp_id, events)
	var tile_res: String = str(tile.get("resource", ""))
	if not tile_res.is_empty():
		CommandProcessor.trigger_eureka_check(state, ruleset, active_nid, "improve_resource", tile_res, events)

	var consumed: bool = _consume_builder_charge(state, ruleset, unit, events)
	if consumed:
		CommandProcessor.recompute_visibility(state, ruleset, active_nid)
	return CommandProcessor._ok(events)


static func _cmd_build_road(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return CommandProcessor._fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return CommandProcessor._fail("Unit does not belong to active nation.")
	if float(unit["moves_left"]) <= 0.001:
		return CommandProcessor._fail("Unit has no movement points remaining.")
	var ab: Array = CommandProcessor.collect_unit_abilities(state, ruleset, unit)
	if not AbilitiesDSL.has_flag(ab, "can_build_improvements") and not AbilitiesDSL.has_flag(ab, "can_build_road"):
		return CommandProcessor._fail("Unit cannot build roads.")

	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var tile: Dictionary = state.get_tile(pos)
	if bool(tile.get("has_road", false)):
		return CommandProcessor._fail("Tile already has a road.")
	var tdef: Dictionary = ruleset.get_terrain(str(tile["terrain"]))
	if str(tdef.get("domain", "land")) != "land" or not bool(tdef.get("passable", true)):
		return CommandProcessor._fail("Cannot build a road on this terrain.")

	tile["has_road"] = true
	unit["moves_left"] = 0.0
	unit["acted_this_turn"] = true
	var events: Array[Dictionary] = [{
		"type": "road_built",
		"unit_id": uid,
		"unit_type": str(unit["type_id"]),
		"pos": [pos.x, pos.y],
		"nation_id": active_nid,
	}]
	var consumed: bool = _consume_builder_charge(state, ruleset, unit, events)
	if consumed:
		CommandProcessor.recompute_visibility(state, ruleset, active_nid)
	return CommandProcessor._ok(events)


static func _consume_builder_charge(state: GameState, ruleset: Ruleset, unit: Dictionary, events: Array[Dictionary]) -> bool:
	if CommandProcessor.get_improvement_mode(ruleset) != "builder_charges":
		return false
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	var u_ab: Array = CommandProcessor.collect_unit_abilities(state, ruleset, unit)
	if CombatProcessor.unit_has_infinite_charges(udef, u_ab):
		unit["charges"] = -1
		return false
	var ch: int = int(unit.get("charges", -1))
	if ch <= 0:
		return false
	ch -= 1
	unit["charges"] = ch
	if ch <= 0:
		var uid: String = str(unit["id"])
		state.units.erase(uid)
		events.append({"type": "unit_consumed", "unit_id": uid, "reason": "charges_depleted"})
		return true
	return false


static func _cmd_city_build_improvement(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	## Supports improvement_mode == "city_direct" (Polytopia/Civ 7 style direct tile building for mods!).
	if CommandProcessor.get_improvement_mode(ruleset) != "city_direct":
		return CommandProcessor._fail("Direct city tile building requires improvement_mode = 'city_direct'.")
	var active_nid: String = state.get_active_nation_id()
	var cell: Vector2i = Vector2i(int(cmd.get("x", -1)), int(cmd.get("y", -1)))
	var imp_id: String = str(cmd.get("improvement_id", ""))
	if not state.is_valid_cell(cell):
		return CommandProcessor._fail("Tile out of bounds.")
	var tile: Dictionary = state.get_tile(cell)
	if str(tile.get("owner_nation_id", "")) != active_nid:
		return CommandProcessor._fail("Tile must be inside your territory.")
	if not str(tile.get("city_id", "")).is_empty():
		return CommandProcessor._fail("Cannot improve a city center directly.")

	var imp_def: Dictionary = ruleset.get_improvement(imp_id)
	if imp_def.is_empty():
		return CommandProcessor._fail("Unknown improvement '%s'." % imp_id)
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var req_tech: String = str(imp_def.get("required_tech", ""))
	if not req_tech.is_empty() and not (nation.get("unlocked_techs", []) as Array).has(req_tech):
		return CommandProcessor._fail("Requires technology '%s'." % req_tech)
	var vt: Array = imp_def.get("valid_terrains", []) as Array
	if not vt.is_empty() and not vt.has(str(tile["terrain"])):
		return CommandProcessor._fail("Invalid terrain for '%s'." % imp_id)
	var vf: Array = imp_def.get("valid_features", []) as Array
	if not vf.is_empty() and not vf.has(str(tile["feature"])):
		return CommandProcessor._fail("Invalid feature for '%s'." % imp_id)

	var gold_cost: int = int(imp_def.get("direct_cost", ruleset.config.get("city_direct_improvement_cost", 25)))
	if int(nation["treasury"]) < gold_cost:
		return CommandProcessor._fail("Need %d treasury to construct '%s'." % [gold_cost, imp_id])

	nation["treasury"] = int(nation["treasury"]) - gold_cost
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	(nation["yield_stockpiles"] as Dictionary)[curr_yid] = int(nation["treasury"])
	tile["improvement"] = imp_id
	var ctrl_cid: String = get_controlling_city_id(state, cell)
	if not ctrl_cid.is_empty() and state.cities.has(ctrl_cid):
		tile["owner_city_id"] = ctrl_cid
		compute_city_yields(state, ruleset, state.cities[ctrl_cid] as Dictionary)
	var events: Array[Dictionary] = [{
		"type": "improvement_built",
		"improvement_id": imp_id,
		"pos": [cell.x, cell.y],
		"nation_id": active_nid,
		"gold_spent": gold_cost,
	}]
	CommandProcessor.trigger_eureka_check(state, ruleset, active_nid, "build_improvement", imp_id, events)
	var tile_res: String = str(tile.get("resource", ""))
	if not tile_res.is_empty():
		CommandProcessor.trigger_eureka_check(state, ruleset, active_nid, "improve_resource", tile_res, events)
	return CommandProcessor._ok(events)


static func is_building_wonder(ruleset: Ruleset, building_id: String) -> bool:
	return bool(ruleset.get_building(building_id).get("is_wonder", false))


static func get_wonder_builders(state: GameState, building_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c_var: Variant in state.cities.values():
		var c: Dictionary = c_var as Dictionary
		var cp: Dictionary = c.get("current_production", {}) as Dictionary
		if str(cp.get("item_type", "")) == "building" and str(cp.get("item_id", "")) == building_id:
			out.append(c)
	return out


static func _on_wonder_started_if_applicable(state: GameState, ruleset: Ruleset, city: Dictionary, item_type: String, item_id: String, events: Array[Dictionary]) -> void:
	if item_type != "building" or not is_building_wonder(ruleset, item_id):
		return
	var nid: String = str(city["nation_id"])
	var bname: String = str(ruleset.get_building(item_id).get("name", item_id))
	var nname: String = str((state.nations.get(nid, {}) as Dictionary).get("name", nid))
	events.append({
		"type": "wonder_started",
		"nation_id": nid,
		"city_id": str(city["id"]),
		"building_id": item_id,
		"wonder_name": bname,
	})
	for other_nid: String in state.nation_order:
		if other_nid == nid:
			continue
		var on: Dictionary = state.nations.get(other_nid, {}) as Dictionary
		if bool(on.get("eliminated", false)) or state.is_raider_nation(other_nid):
			continue
		var start_who: String = nname if state.has_met(other_nid, nid) else "An Unmet Civilization"
		state.record_turn_event(other_nid, "wonder", "🌟 %s began building World Wonder: %s!" % [start_who, bname])


static func _complete_wonder_if_applicable(state: GameState, ruleset: Ruleset, city: Dictionary, building_id: String, events: Array[Dictionary]) -> void:
	if not is_building_wonder(ruleset, building_id):
		return
	var nid: String = str(city["nation_id"])
	var cid: String = str(city["id"])
	var cname: String = str(city.get("name", cid))
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var bname: String = str(ruleset.get_building(building_id).get("name", building_id))
	var nname: String = str((state.nations.get(nid, {}) as Dictionary).get("name", nid))
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	var curr_short: String = ruleset.get_yield_short(curr_yid)

	state.completed_wonders[building_id] = {
		"nation_id": nid,
		"city_id": cid,
		"city_name": cname,
		"turn": state.turn,
	}
	events.append({
		"type": "wonder_completed",
		"nation_id": nid,
		"city_id": cid,
		"city_name": cname,
		"building_id": building_id,
		"wonder_name": bname,
		"pos": [cpos.x, cpos.y],
	})

	for other_nid: String in state.nation_order:
		var on: Dictionary = state.nations.get(other_nid, {}) as Dictionary
		if bool(on.get("eliminated", false)) or state.is_raider_nation(other_nid):
			continue
		if other_nid == nid:
			state.record_turn_event(other_nid, "wonder", "🏆 %s completed World Wonder: %s!" % [cname, bname], cpos)
		elif state.has_met(other_nid, nid):
			state.record_turn_event(other_nid, "wonder", "🏆 %s built World Wonder: %s (in %s)" % [nname, bname, cname])
		else:
			state.record_turn_event(other_nid, "wonder", "🏆 An Unmet Civilization built World Wonder: %s!" % bname)

	# Cancel the Wonder in every other city and grant 50% Production refunded as Gold!
	for oc_var: Variant in state.cities.values():
		var oc: Dictionary = oc_var as Dictionary
		var ocid: String = str(oc["id"])
		if ocid == cid:
			continue
		var onid: String = str(oc["nation_id"])
		var ocpos: Vector2i = Vector2i(int(oc["x"]), int(oc["y"]))
		var ocp: Dictionary = oc.get("current_production", {}) as Dictionary
		if str(ocp.get("item_type", "")) == "building" and str(ocp.get("item_id", "")) == building_id:
			var refund: int = maxi(10, int(round(float(oc.get("production_stored", 0)) * 0.5)))
			oc["production_stored"] = 0
			oc["current_production"] = {}
			if state.nations.has(onid):
				var onat: Dictionary = state.nations[onid] as Dictionary
				onat["treasury"] = int(onat.get("treasury", 0)) + refund
				var osp: Dictionary = onat.get("yield_stockpiles", {}) as Dictionary
				osp[curr_yid] = int(onat["treasury"])
				onat["yield_stockpiles"] = osp
			events.append({
				"type": "wonder_race_lost",
				"nation_id": onid,
				"city_id": ocid,
				"building_id": building_id,
				"wonder_name": bname,
				"gold_refund": refund,
				"pos": [ocpos.x, ocpos.y],
			})
			state.record_turn_event(onid, "wonder", "⚠ Beaten to %s! %s refunded +%d %s" % [bname, str(oc.get("name", ocid)), refund, curr_short], ocpos)
			# Pop next valid queued item if any
			var oq: Array = oc.get("production_queue", []) as Array
			var kept_q: Array = []
			for qv: Variant in oq:
				var qd: Dictionary = qv as Dictionary
				if not (str(qd.get("item_type", "")) == "building" and str(qd.get("item_id", "")) == building_id):
					kept_q.append(qd)
			while not kept_q.is_empty():
				var nxt: Dictionary = kept_q.pop_front() as Dictionary
				if _validate_production_item(state, ruleset, oc, str(nxt.get("item_type", "")), str(nxt.get("item_id", ""))).is_empty():
					oc["current_production"] = nxt
					break
			oc["production_queue"] = kept_q
		else:
			var oq2: Array = oc.get("production_queue", []) as Array
			if not oq2.is_empty():
				var kept2: Array = []
				for qv: Variant in oq2:
					var qd: Dictionary = qv as Dictionary
					if not (str(qd.get("item_type", "")) == "building" and str(qd.get("item_id", "")) == building_id):
						kept2.append(qd)
				oc["production_queue"] = kept2


static func _validate_production_item(state: GameState, ruleset: Ruleset, city: Dictionary, item_type: String, item_id: String) -> String:
	var cid: String = str(city["id"])
	var nid: String = str(city["nation_id"])
	var nation: Dictionary = state.nations[nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	if item_type == "unit":
		var udef: Dictionary = ruleset.get_unit(item_id)
		if udef.is_empty():
			return "Unknown unit '%s'." % item_id
		if bool(nation.get("is_ai", false)) and ruleset.is_unit_player_only(item_id):
			return "Unit '%s' is reserved for human players only." % str(udef.get("name", item_id))
		if not ruleset.is_unit_available_to_nation(item_id, nid):
			return "Unit '%s' is not available to your civilization." % str(udef.get("name", item_id))
		if state.is_twist_enabled("one_city") and AbilitiesDSL.has_flag(udef.get("abilities", []) as Array, "can_found_city") and not state.get_nation_cities(nid).is_empty():
			return "One-City Challenge active — additional Settlers disabled."
		var req_tech: String = str(udef.get("required_tech", ""))
		if not req_tech.is_empty() and not unlocked.has(req_tech):
			return "Technology '%s' required to train '%s'." % [req_tech, item_id]
		if str(udef.get("domain", "land")) == "naval" and not _is_city_coastal(state, ruleset, city):
			return "Naval units require a coastal settlement."
		return ""
	elif item_type == "building":
		var bdef: Dictionary = ruleset.get_building(item_id)
		if bdef.is_empty() or not bool(bdef.get("buildable", true)):
			return "Building '%s' is not buildable." % item_id
		if bool(nation.get("is_ai", false)) and ruleset.is_building_player_only(item_id):
			return "Building '%s' is reserved for human players only." % str(bdef.get("name", item_id))
		if not ruleset.is_building_available_to_nation(item_id, nid):
			return "Building '%s' is not available to your civilization." % str(bdef.get("name", item_id))
		if (city.get("buildings", []) as Array).has(item_id):
			return "Settlement already has '%s'." % item_id
		var req_tech: String = str(bdef.get("required_tech", ""))
		if not req_tech.is_empty() and not unlocked.has(req_tech):
			return "Technology '%s' required to build '%s'." % [req_tech, item_id]
		var req_cs: String = str(bdef.get("requires_city_state", ""))
		if not req_cs.is_empty() and not CommandProcessor.nation_has_city_state_building_access(state, nid, req_cs):
			var cs_nm: String = str(ruleset.get_city_state(req_cs).get("name", req_cs.capitalize()))
			return "Building '%s' requires Suzerain status or peaceful annexation of %s." % [str(bdef.get("name", item_id)), cs_nm]
		if bool(bdef.get("requires_coastal", false)) and not _is_city_coastal(state, ruleset, city):
			return "Building '%s' requires a coastal settlement (adjacent to Coast)." % str(bdef.get("name", item_id))
		if bool(bdef.get("is_wonder", false)):
			if state.completed_wonders.has(item_id):
				var winfo: Dictionary = state.completed_wonders[item_id] as Dictionary
				var w_nid_chk: String = str(winfo.get("nation_id", ""))
				var w_nname: String = state.get_display_nation_name(nid, w_nid_chk)
				return "World Wonder '%s' was already built by %s." % [str(bdef.get("name", item_id)), w_nname]
			for oc: Dictionary in state.get_nation_cities(nid):
				if str(oc["id"]) == cid:
					continue
				var ocp: Dictionary = oc.get("current_production", {}) as Dictionary
				if str(ocp.get("item_type", "")) == "building" and str(ocp.get("item_id", "")) == item_id:
					return "%s is already building World Wonder '%s'." % [str(oc["name"]), str(bdef.get("name", item_id))]
				for qv: Variant in oc.get("production_queue", []):
					var qd: Dictionary = qv as Dictionary
					if str(qd.get("item_type", "")) == "building" and str(qd.get("item_id", "")) == item_id:
						return "%s already queued World Wonder '%s'." % [str(oc["name"]), str(bdef.get("name", item_id))]
		return ""
	elif item_type == "project":
		if item_id in ["project_gold", "project_science", "project_culture"]:
			return ""
		return "Unknown project '%s'." % item_id
	return "item_type must be 'unit', 'building', or 'project'."


static func _cmd_set_city_production(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var item_type: String = str(cmd.get("item_type", ""))
	var item_id: String = str(cmd.get("item_id", ""))
	if not state.cities.has(cid):
		return CommandProcessor._fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city["nation_id"]) != state.get_active_nation_id():
		return CommandProcessor._fail("City does not belong to active nation.")
	if bool(city.get("is_puppet", false)):
		return CommandProcessor._fail("Puppet cities manage their own production. Annex first to take direct control.")

	var err: String = _validate_production_item(state, ruleset, city, item_type, item_id)
	if not err.is_empty():
		return CommandProcessor._fail(err)

	var prev_p: Dictionary = city.get("current_production", {}) as Dictionary
	var already_building_same: bool = (str(prev_p.get("item_type", "")) == item_type and str(prev_p.get("item_id", "")) == item_id)
	city["current_production"] = {"item_type": item_type, "item_id": item_id}
	var events: Array[Dictionary] = [{
		"type": "production_changed",
		"city_id": cid,
		"item_type": item_type,
		"item_id": item_id,
	}]
	if not already_building_same:
		_on_wonder_started_if_applicable(state, ruleset, city, item_type, item_id, events)
	return CommandProcessor._ok(events)


static func _cmd_queue_city_production(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var item_type: String = str(cmd.get("item_type", ""))
	var item_id: String = str(cmd.get("item_id", ""))
	if not state.cities.has(cid):
		return CommandProcessor._fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city["nation_id"]) != state.get_active_nation_id():
		return CommandProcessor._fail("City does not belong to active nation.")
	if bool(city.get("is_puppet", false)):
		return CommandProcessor._fail("Puppet cities cannot be manually queued.")

	var err: String = _validate_production_item(state, ruleset, city, item_type, item_id)
	if not err.is_empty():
		return CommandProcessor._fail(err)

	if (city.get("current_production", {}) as Dictionary).is_empty():
		city["current_production"] = {"item_type": item_type, "item_id": item_id}
		var start_evs: Array[Dictionary] = [{"type": "production_changed", "city_id": cid, "item_type": item_type, "item_id": item_id}]
		_on_wonder_started_if_applicable(state, ruleset, city, item_type, item_id, start_evs)
		return CommandProcessor._ok(start_evs)

	var q: Array = city.get("production_queue", []) as Array
	if q.size() >= 5:
		return CommandProcessor._fail("Production queue is full (max 5 items).")
	if item_type == "building":
		if str((city["current_production"] as Dictionary).get("item_id", "")) == item_id:
			return CommandProcessor._fail("Building is already under construction.")
		for qv: Variant in q:
			if str((qv as Dictionary).get("item_id", "")) == item_id:
				return CommandProcessor._fail("Building is already in queue.")
	q.append({"item_type": item_type, "item_id": item_id})
	city["production_queue"] = q
	return CommandProcessor._ok([{"type": "production_queued", "city_id": cid, "item_type": item_type, "item_id": item_id, "queue_size": q.size()}])


static func _cmd_remove_queued_production(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var idx: int = int(cmd.get("index", -1))
	if not state.cities.has(cid):
		return CommandProcessor._fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city["nation_id"]) != state.get_active_nation_id():
		return CommandProcessor._fail("City does not belong to active nation.")
	var q: Array = city.get("production_queue", []) as Array
	if idx < 0 or idx >= q.size():
		return CommandProcessor._fail("Invalid queue index.")
	q.remove_at(idx)
	city["production_queue"] = q
	return CommandProcessor._ok([{"type": "production_queue_updated", "city_id": cid, "queue_size": q.size()}])


static func _cmd_rush_buy(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var item_type: String = str(cmd.get("item_type", ""))
	var item_id: String = str(cmd.get("item_id", ""))
	if not state.cities.has(cid):
		return CommandProcessor._fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(city["nation_id"]) != active_nid:
		return CommandProcessor._fail("City does not belong to active nation.")
	if bool(city.get("is_puppet", false)):
		return CommandProcessor._fail("Cannot rush-buy in a puppet city.")
	if not (item_type in ["unit", "building"]):
		return CommandProcessor._fail("Can only rush-buy units or buildings.")
	if item_type == "building" and is_building_wonder(ruleset, item_id):
		return CommandProcessor._fail("World Wonders must be constructed with Production and cannot be rush-bought.")

	var err: String = _validate_production_item(state, ruleset, city, item_type, item_id)
	if not err.is_empty():
		return CommandProcessor._fail(err)

	var gold_cost: int = get_rush_buy_cost(state, ruleset, city, item_type, item_id)
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	if int(nation["treasury"]) < gold_cost:
		return CommandProcessor._fail("Need %d treasury to rush-buy (have %d)." % [gold_cost, int(nation["treasury"])])

	nation["treasury"] = int(nation["treasury"]) - gold_cost
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	(nation["yield_stockpiles"] as Dictionary)[curr_yid] = int(nation["treasury"])

	var events: Array[Dictionary] = []
	if item_type == "building":
		var blist: Array = city.get("buildings", []) as Array
		blist.append(item_id)
		city["buildings"] = blist
		var updated_stats: Dictionary = CommandProcessor.get_city_combat_stats(state, ruleset, city)
		city["max_hp"] = int(updated_stats["max_hp"])
		city["hp"] = mini(int(city["max_hp"]), int(city["hp"]) + 25)
		events.append({"type": "building_completed", "city_id": cid, "building_id": item_id, "rushed": true, "gold_spent": gold_cost})
		CommandProcessor.trigger_eureka_check(state, ruleset, active_nid, "build_building", item_id, events)
	else:
		var u_spawn: Dictionary = CommandProcessor._spawn_trained_unit(state, ruleset, city, item_id)
		CommandProcessor.recompute_visibility(state, ruleset, active_nid)
		events.append({"type": "unit_trained", "city_id": cid, "unit_id": str(u_spawn["id"]), "type_id": item_id, "rushed": true, "gold_spent": gold_cost})
		CommandProcessor.trigger_eureka_check(state, ruleset, active_nid, "train_unit", item_id, events)
		if str(ruleset.get_unit(item_id).get("role", "combat")) != "civilian":
			CommandProcessor._check_city_state_quests(state, ruleset, active_nid, "train_units", events)
	return CommandProcessor._ok(events)


static func _cmd_set_city_focus(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var focus: String = str(cmd.get("focus", "balanced"))
	if not state.cities.has(cid):
		return CommandProcessor._fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city["nation_id"]) != state.get_active_nation_id():
		return CommandProcessor._fail("City does not belong to active nation.")
	if not (focus in ["balanced", "food", "production", "gold", "science", "culture"]):
		return CommandProcessor._fail("Invalid focus '%s'." % focus)
	city["focus"] = focus
	compute_city_yields(state, ruleset, city)
	return CommandProcessor._ok([{"type": "city_focus_changed", "city_id": cid, "focus": focus}])


static func _cmd_buy_tile(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var cell: Vector2i = Vector2i(int(cmd.get("x", -1)), int(cmd.get("y", -1)))
	if not state.cities.has(cid) or not state.is_valid_cell(cell):
		return CommandProcessor._fail("Invalid city or tile.")
	var city: Dictionary = state.cities[cid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(city["nation_id"]) != active_nid:
		return CommandProcessor._fail("City does not belong to active nation.")
	var tile: Dictionary = state.get_tile(cell)
	if not str(tile.get("owner_nation_id", "")).is_empty():
		return CommandProcessor._fail("Tile is already owned.")
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var max_rad: int = maxi(2, int(ruleset.get_city_type(str(city.get("city_type_id", ""))).get("max_work_radius", ruleset.config.get("max_city_work_radius", 2))))
	if HexMath.hex_distance_map(cpos, cell, state.map_width, state.wrap_x, state.map_height, state.wrap_y) > max_rad:
		return CommandProcessor._fail("Tile is beyond purchase radius.")

	var adjacent_owned: bool = false
	for nb: Vector2i in HexMath.get_neighbors(cell, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
		if str(state.get_tile(nb).get("owner_nation_id", "")) == active_nid:
			adjacent_owned = true
			break
	if not adjacent_owned:
		return CommandProcessor._fail("Tile must border your territory.")

	var cost: int = get_tile_purchase_cost(state, ruleset, city, cell)
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	if int(nation["treasury"]) < cost:
		return CommandProcessor._fail("Need %d treasury to purchase tile (have %d)." % [cost, int(nation["treasury"])])

	nation["treasury"] = int(nation["treasury"]) - cost
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	(nation["yield_stockpiles"] as Dictionary)[curr_yid] = int(nation["treasury"])
	tile["owner_nation_id"] = active_nid
	tile["owner_city_id"] = cid
	city["tiles_purchased"] = int(city.get("tiles_purchased", 0)) + 1
	var d: int = HexMath.hex_distance_map(cpos, cell, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
	if d > int(city.get("border_radius", 1)):
		city["border_radius"] = d
	compute_city_yields(state, ruleset, city)
	CommandProcessor.recompute_visibility(state, ruleset, active_nid)
	return CommandProcessor._ok([{"type": "tile_purchased", "city_id": cid, "pos": [cell.x, cell.y], "gold_spent": cost}])


static func pick_governor_production(state: GameState, ruleset: Ruleset, city: Dictionary) -> Dictionary:
	## Deterministic Personality-aware auto-production selector for City Governor (W3.4 + v0.3.5).
	return WorldSystems.pick_governor_production_with_personality(state, ruleset, city)


static func _cmd_city_set_governor(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var cid: String = str(cmd.get("city_id", ""))
	if not state.cities.has(cid):
		return CommandProcessor._fail("City not found.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city.get("nation_id", "")) != active_nid:
		return CommandProcessor._fail("Cannot toggle governor on another nation's city.")
	var enabled: bool = bool(cmd.get("enabled", not bool(city.get("governor", false))))
	if enabled:
		var gate: Dictionary = WorldSystems.is_governors_unlocked(state, ruleset, active_nid)
		if not bool(gate.get("unlocked", true)):
			return CommandProcessor._fail("Research %s to unlock City Governors." % str(gate.get("required_tech_name", "Writing")))
	city["governor"] = enabled
	var pers_id: String = str(cmd.get("personality_id", "")).strip_edges()
	if not pers_id.is_empty():
		city["governor_personality"] = pers_id
	elif enabled and str(city.get("governor_personality", "")).is_empty():
		city["governor_personality"] = WorldSystems.default_governor_for_focus(str(city.get("focus", "balanced")))
	var events: Array[Dictionary] = [{
		"type": "city_governor_changed",
		"city_id": cid,
		"enabled": enabled,
		"personality_id": str(city.get("governor_personality", "")),
	}]
	if enabled and (city.get("current_production", {}) as Dictionary).is_empty() and not bool(city.get("is_puppet", false)):
		var pick: Dictionary = pick_governor_production(state, ruleset, city)
		if not pick.is_empty():
			city["current_production"] = pick
			events.append({"type": "governor_queued", "city_id": cid, "item_type": str(pick["item_type"]), "item_id": str(pick["item_id"])})
	return CommandProcessor._ok(events)


static func _cmd_city_set_rally_point(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var cid: String = str(cmd.get("city_id", ""))
	if not state.cities.has(cid):
		return CommandProcessor._fail("City not found.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city.get("nation_id", "")) != active_nid:
		return CommandProcessor._fail("Cannot set rally point on another nation's city.")
	var clear_rp: bool = bool(cmd.get("clear", false))
	if clear_rp:
		city["rally_point"] = []
		return CommandProcessor._ok([{"type": "city_rally_point_changed", "city_id": cid, "rally_point": []}])
	var rx: int = int(cmd.get("x", -1))
	var ry: int = int(cmd.get("y", -1))
	var cell: Vector2i = Vector2i(rx, ry)
	if not state.is_valid_cell(cell):
		return CommandProcessor._fail("Invalid rally tile.")
	var tdef: Dictionary = ruleset.get_terrain(str(state.get_tile(cell).get("terrain", "")))
	if not bool(tdef.get("passable", true)):
		return CommandProcessor._fail("Cannot place Rally Point on impassable terrain.")
	city["rally_point"] = [rx, ry]
	return CommandProcessor._ok([{"type": "city_rally_point_changed", "city_id": cid, "rally_point": [rx, ry]}])


static func _cmd_set_unit_auto_improve(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return CommandProcessor._fail("Unit not found.")
	var unit: Dictionary = state.units[uid] as Dictionary
	if str(unit.get("nation_id", "")) != active_nid:
		return CommandProcessor._fail("Unit does not belong to active nation.")
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	if not AbilitiesDSL.has_flag(udef.get("abilities", []) as Array, "can_build_improvements"):
		return CommandProcessor._fail("Only Builders/Workers can use Auto-Improve.")
	var enabled: bool = bool(cmd.get("enabled", true))
	if enabled:
		var gate: Dictionary = WorldSystems.is_auto_workers_unlocked(state, ruleset, active_nid)
		if not bool(gate.get("unlocked", true)):
			return CommandProcessor._fail("Research %s to unlock Auto-Improve Workers." % str(gate.get("required_tech_name", "Masonry")))
	unit["auto_improve"] = enabled
	unit["auto_explore"] = false
	unit["auto_explore_goal"] = []
	unit["sleeping"] = false
	var raw_prios: Variant = cmd.get("priorities", [])
	if raw_prios is Array and not (raw_prios as Array).is_empty():
		var norm: Array[String] = []
		for pv: Variant in (raw_prios as Array):
			var ps: String = str(pv).strip_edges()
			if not ps.is_empty() and ruleset.improvements.has(ps) and not norm.has(ps):
				norm.append(ps)
		if not norm.is_empty():
			unit["auto_improve_priorities"] = norm
			var nation: Dictionary = state.nations[active_nid] as Dictionary
			nation["worker_auto_priorities"] = norm.duplicate()
	var events: Array[Dictionary] = [{
		"type": "unit_auto_improve_changed",
		"unit_id": uid,
		"enabled": enabled,
		"priorities": (unit.get("auto_improve_priorities", []) as Array).duplicate(),
	}]
	if enabled and float(unit.get("moves_left", 0.0)) > 0.001:
		WorldSystems.execute_auto_improve_turn(state, ruleset, unit, events)
	return CommandProcessor._ok(events)


static func _cmd_city_apply_template(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var cid: String = str(cmd.get("city_id", ""))
	if not state.cities.has(cid):
		return CommandProcessor._fail("City not found.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city.get("nation_id", "")) != active_nid:
		return CommandProcessor._fail("Cannot apply template to another nation's city.")
	var raw_steps: Array = cmd.get("steps", []) as Array
	var added: Array[String] = []
	var skipped: Array[String] = []
	var q: Array = (city.get("production_queue", []) as Array).duplicate(true)
	var cur_p: Dictionary = city.get("current_production", {}) as Dictionary
	for sv: Variant in raw_steps:
		if not (sv is Dictionary):
			continue
		var sd: Dictionary = sv as Dictionary
		var itype: String = str(sd.get("item_type", ""))
		var iid: String = str(sd.get("item_id", ""))
		var err: String = _validate_production_item(state, ruleset, city, itype, iid)
		if not err.is_empty():
			skipped.append("%s (%s)" % [iid, err])
			continue
		# Avoid duplicate building in current_production or queue
		if itype == "building":
			var dup: bool = (str(cur_p.get("item_type", "")) == "building" and str(cur_p.get("item_id", "")) == iid)
			if not dup:
				for qv: Variant in q:
					var qd: Dictionary = qv as Dictionary
					if str(qd.get("item_type", "")) == "building" and str(qd.get("item_id", "")) == iid:
						dup = true
						break
			if dup:
				skipped.append("%s (already queued)" % iid)
				continue
		if cur_p.is_empty():
			cur_p = {"item_type": itype, "item_id": iid}
			city["current_production"] = cur_p
		else:
			q.append({"item_type": itype, "item_id": iid})
		added.append(iid)
	city["production_queue"] = q
	return CommandProcessor._ok([{"type": "template_applied", "city_id": cid, "added": added, "skipped": skipped}])


static func _pick_best_border_expansion_tile(state: GameState, ruleset: Ruleset, city: Dictionary, max_rad: int) -> Vector2i:
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var nid: String = str(city["nation_id"])
	var yids: Array[String] = ruleset.get_yield_ids()
	var best_cell: Vector2i = Vector2i(-1, -1)
	var best_score: float = -1e9
	for cell: Vector2i in HexMath.get_spiral(cpos, max_rad, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
		var t: Dictionary = state.get_tile(cell)
		if not str(t.get("owner_nation_id", "")).is_empty():
			continue
		var adj: bool = false
		for nb: Vector2i in HexMath.get_neighbors(cell, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
			if str(state.get_tile(nb).get("owner_nation_id", "")) == nid:
				adj = true
				break
		if not adj:
			continue
		var ty: Dictionary = compute_tile_yields(ruleset, t)
		var sc: float = 0.0
		for yk: String in yids:
			sc += float(int(ty.get(yk, 0))) * 2.0
		if not str(t.get("resource", "")).is_empty():
			sc += 8.0
		if int(t.get("river_edges", 0)) != 0:
			sc += 3.0
		var dist: int = HexMath.hex_distance_map(cpos, cell, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
		sc -= float(dist) * 2.5
		if sc > best_score:
			best_score = sc
			best_cell = cell
	return best_cell


static func _pick_puppet_building(ruleset: Ruleset, nation: Dictionary, city: Dictionary) -> String:
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var built: Array = city.get("buildings", []) as Array
	var best_bid: String = ""
	var best_cost: int = 999999
	for bid_var: Variant in ruleset.buildings.keys():
		var bid: String = str(bid_var)
		if built.has(bid):
			continue
		var bdef: Dictionary = ruleset.get_building(bid)
		if not bool(bdef.get("buildable", true)) or bool(bdef.get("is_wonder", false)):
			continue
		if not str(bdef.get("requires_city_state", "")).is_empty() or bool(bdef.get("requires_coastal", false)):
			continue
		var req: String = str(bdef.get("required_tech", ""))
		if not req.is_empty() and not unlocked.has(req):
			continue
		var c: int = int(bdef.get("cost", 50))
		if c < best_cost:
			best_cost = c
			best_bid = bid
	return best_bid


static func _tick_city_goods(state: GameState, ruleset: Ruleset, city: Dictionary, events: Array[Dictionary]) -> void:
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var cid: String = str(city.get("id", ""))
	var rad: int = maxi(int(city.get("border_radius", 1)), get_city_influence_radius(ruleset, city))
	var stock: Dictionary = city.get("goods", {}) as Dictionary

	for cell: Vector2i in HexMath.get_spiral(cpos, rad, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
		var tile: Dictionary = state.get_tile(cell)
		if str(tile.get("owner_nation_id", "")) != str(city["nation_id"]):
			continue
		if not cid.is_empty() and get_controlling_city_id(state, cell) != cid:
			continue
		var imp_id: String = str(tile.get("improvement", ""))
		if imp_id.is_empty():
			continue
		var imp_def: Dictionary = ruleset.get_improvement(imp_id)
		var prod_good: Variant = imp_def.get("produces_good", null)
		if prod_good is Dictionary:
			var gid: String = str((prod_good as Dictionary).get("id", ""))
			var amt: int = int((prod_good as Dictionary).get("amount", 0))
			if not gid.is_empty() and amt > 0 and ruleset.goods.has(gid):
				stock[gid] = int(stock.get(gid, 0)) + amt

	for bid_var: Variant in city.get("buildings", []):
		var bdef: Dictionary = ruleset.get_building(str(bid_var))
		for conv: Dictionary in AbilitiesDSL.get_good_conversions(bdef.get("abilities", [])):
			var in_g: String = str(conv["input_good"])
			var out_g: String = str(conv["output_good"])
			var in_q: int = int(conv["input_amount"])
			var out_q: int = int(conv["output_amount"])
			var have: int = int(stock.get(in_g, 0))
			if have >= in_q and ruleset.goods.has(out_g):
				stock[in_g] = have - in_q
				stock[out_g] = int(stock.get(out_g, 0)) + out_q
				events.append({
					"type": "goods_converted",
					"city_id": str(city["id"]),
					"input_good": in_g,
					"output_good": out_g,
					"output_amount": out_q,
				})

	city["goods"] = stock


static func get_city_influence_radius(ruleset: Ruleset, city: Dictionary) -> int:
	## Base work radius expands as a city grows into a Metropolis (Pop 5+ -> 3 hexes, Pop 8+ -> 4 hexes).
	var ct: Dictionary = ruleset.get_city_type(str(city.get("city_type_id", "")))
	var base_rad: int = maxi(2, int(ct.get("max_work_radius", ruleset.config.get("max_city_work_radius", 2))))
	var pop: int = int(city.get("population", 1))
	var min_pop: int = int(ruleset.config.get("takeover_min_pop", 5))
	var mega_pop: int = int(ruleset.config.get("takeover_mega_pop", 8))
	if pop >= mega_pop:
		return maxi(base_rad + 2, 4)
	if pop >= min_pop:
		return maxi(base_rad + 1, 3)
	return base_rad


static func get_controlling_city_id(state: GameState, cell: Vector2i) -> String:
	## Returns the city_id controlling this owned tile (falling back deterministically to nearest same-nation city for legacy saves).
	if not state.is_valid_cell(cell):
		return ""
	var tile: Dictionary = state.get_tile(cell)
	var nid: String = str(tile.get("owner_nation_id", ""))
	if nid.is_empty():
		return ""
	var center_cid: String = str(tile.get("city_id", ""))
	if not center_cid.is_empty() and state.cities.has(center_cid):
		return center_cid
	var explicit_cid: String = str(tile.get("owner_city_id", ""))
	if not explicit_cid.is_empty() and state.cities.has(explicit_cid):
		var ec: Dictionary = state.cities[explicit_cid] as Dictionary
		if str(ec.get("nation_id", "")) == nid:
			return explicit_cid
	var best_cid: String = ""
	var best_dist: int = 999999
	var best_pop: int = -1
	for c: Dictionary in state.get_nation_cities(nid):
		var cid: String = str(c["id"])
		var cpos: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
		var d: int = HexMath.hex_distance_map(cell, cpos, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
		var cpop: int = int(c.get("population", 1))
		if d < best_dist or (d == best_dist and (cpop > best_pop or (cpop == best_pop and (best_cid.is_empty() or cid < best_cid)))):
			best_dist = d
			best_pop = cpop
			best_cid = cid
	return best_cid


static func compute_improvement_pop_bonus(ruleset: Ruleset, tile: Dictionary, city_pop: int) -> Dictionary:
	## Scales tile improvement yields upward with the controlling city's Population,
	## guaranteeing stronger Production output on larger cities (100% config.json tunable).
	var bonus: Dictionary = {}
	var imp_id: String = str(tile.get("improvement", ""))
	if imp_id.is_empty() or city_pop <= 1:
		return bonus
	var imp_def: Dictionary = ruleset.get_improvement(imp_id)
	if imp_def.is_empty():
		return bonus
	var imp_yields: Dictionary = imp_def.get("yields", {}) as Dictionary
	var scale_pct: int = int(ruleset.config.get("improvement_pop_scale_pct", 25))
	var yids: Array[String] = ruleset.get_yield_ids()
	if scale_pct > 0:
		var mult: float = float(city_pop - 1) * float(scale_pct) / 100.0
		for yk: String in yids:
			var base_v: int = int(imp_yields.get(yk, 0))
			if base_v > 0:
				var add_v: int = int(round(float(base_v) * mult))
				if add_v > 0:
					bonus[yk] = add_v
	var prod_step: int = int(ruleset.config.get("improvement_prod_per_pop_step", 3))
	if prod_step > 0:
		var prod_yid: String = ruleset.get_yield_id_for_role("production", "production")
		if yids.has(prod_yid):
			var min_prod: int = int(city_pop / prod_step)
			if min_prod > int(bonus.get(prod_yid, 0)):
				bonus[prod_yid] = min_prod
	return bonus


static func compute_tile_yields(ruleset: Ruleset, tile: Dictionary, owner_abilities: Array = []) -> Dictionary:
	var yids: Array[String] = ruleset.get_yield_ids()
	var out: Dictionary = ruleset.make_zero_yields()
	var tid: String = str(tile.get("terrain", ""))
	var fid: String = str(tile.get("feature", ""))
	var rid: String = str(tile.get("resource", ""))
	var imp_id: String = str(tile.get("improvement", ""))

	var tdef: Dictionary = ruleset.get_terrain(tid)
	CommandProcessor._add_yields(out, tdef.get("yields", {}), yids)
	if not fid.is_empty():
		CommandProcessor._add_yields(out, ruleset.get_feature(fid).get("yields", {}), yids)
	if not rid.is_empty():
		CommandProcessor._add_yields(out, ruleset.get_resource(rid).get("yields", {}), yids)
	if not imp_id.is_empty():
		CommandProcessor._add_yields(out, ruleset.get_improvement(imp_id).get("yields", {}), yids)
	var nw_id: String = str(tile.get("natural_wonder", ""))
	if not nw_id.is_empty():
		CommandProcessor._add_yields(out, ruleset.get_natural_wonder(nw_id).get("yields", {}), yids)
	# River adjacency bonus (+1 growth yield on passable land)
	if int(tile.get("river_edges", 0)) != 0 and str(tdef.get("domain", "land")) == "land" and bool(tdef.get("passable", true)):
		var growth_y: String = ruleset.get_yield_id_for_role("growth", "food")
		if out.has(growth_y):
			out[growth_y] = int(out[growth_y]) + 1
	if not owner_abilities.is_empty():
		CommandProcessor._add_yields(out, AbilitiesDSL.evaluate_tile_yield_bonus(owner_abilities, tid, fid, rid, yids), yids)
	return out


static func compute_tile_yields_with_city_pop(ruleset: Ruleset, tile: Dictionary, city_pop: int, owner_abilities: Array = []) -> Dictionary:
	var out: Dictionary = compute_tile_yields(ruleset, tile, owner_abilities)
	var pop_bonus: Dictionary = compute_improvement_pop_bonus(ruleset, tile, city_pop)
	if not pop_bonus.is_empty():
		CommandProcessor._add_yields(out, pop_bonus, ruleset.get_yield_ids())
	return out


static func compute_effective_tile_yields(state: GameState, ruleset: Ruleset, cell: Vector2i, owner_abilities: Array = []) -> Dictionary:
	var tile: Dictionary = state.get_tile(cell)
	var ctrl_cid: String = get_controlling_city_id(state, cell)
	var ctrl_pop: int = 1
	if not ctrl_cid.is_empty() and state.cities.has(ctrl_cid):
		ctrl_pop = int((state.cities[ctrl_cid] as Dictionary).get("population", 1))
	return compute_tile_yields_with_city_pop(ruleset, tile, ctrl_pop, owner_abilities)


static func _process_city_improvement_takeovers(state: GameState, ruleset: Ruleset, nation_id: String, events: Array[Dictionary]) -> void:
	## Large cities (Metropolises) automatically absorb adjacent improvements controlled by smaller friendly or rival cities!
	if not bool(ruleset.config.get("enable_improvement_takeover", true)):
		return
	var min_pop: int = int(ruleset.config.get("takeover_min_pop", 5))
	var friendly_lead: int = int(ruleset.config.get("takeover_friendly_pop_lead", 2))
	var rival_lead: int = int(ruleset.config.get("takeover_rival_pop_lead", 3))
	var max_per_turn: int = maxi(1, int(ruleset.config.get("takeover_max_per_city_per_turn", 1)))
	var yids: Array[String] = ruleset.get_yield_ids()

	var nation_cities: Array[Dictionary] = state.get_nation_cities(nation_id)
	nation_cities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = int(a.get("population", 1))
		var pb: int = int(b.get("population", 1))
		if pa != pb:
			return pa > pb
		return str(a["id"]) < str(b["id"])
	)

	var vis_dirty_nations: Dictionary = {}
	for city: Dictionary in nation_cities:
		if bool(city.get("is_puppet", false)):
			continue
		var c_pop: int = int(city.get("population", 1))
		if c_pop < min_pop:
			continue
		var cid: String = str(city["id"])
		var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
		var inf_rad: int = get_city_influence_radius(ruleset, city)

		var taken: int = 0
		while taken < max_per_turn:
			var candidates: Array[Dictionary] = []
			for cell: Vector2i in HexMath.get_spiral(cpos, inf_rad, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
				if cell == cpos:
					continue
				var tile: Dictionary = state.get_tile(cell)
				var imp_id: String = str(tile.get("improvement", ""))
				if imp_id.is_empty() or not str(tile.get("city_id", "")).is_empty():
					continue
				var tile_nid: String = str(tile.get("owner_nation_id", ""))
				if tile_nid.is_empty():
					continue
				var old_cid: String = get_controlling_city_id(state, cell)
				if old_cid.is_empty() or old_cid == cid or not state.cities.has(old_cid):
					continue
				var old_city: Dictionary = state.cities[old_cid] as Dictionary
				var old_nid: String = str(old_city["nation_id"])
				var old_pop: int = int(old_city.get("population", 1))
				var is_rival: bool = (old_nid != nation_id)

				if is_rival:
					if state.are_allied(nation_id, old_nid):
						continue
					if c_pop < old_pop + rival_lead:
						continue
					var old_pos: Vector2i = Vector2i(int(old_city["x"]), int(old_city["y"]))
					var dist_old: int = HexMath.hex_distance_map(cell, old_pos, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
					if dist_old <= 1 and c_pop < old_pop + rival_lead + 1:
						continue
					var borders_nation: bool = false
					for nb: Vector2i in HexMath.get_neighbors(cell, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
						if str(state.get_tile(nb).get("owner_nation_id", "")) == nation_id:
							borders_nation = true
							break
					if not borders_nation:
						continue
				else:
					if c_pop < old_pop + friendly_lead:
						continue
					var borders_city: bool = false
					for nb: Vector2i in HexMath.get_neighbors(cell, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
						if get_controlling_city_id(state, nb) == cid:
							borders_city = true
							break
					if not borders_city:
						continue

				var dist_c: int = HexMath.hex_distance_map(cpos, cell, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
				var imp_y: Dictionary = ruleset.get_improvement(imp_id).get("yields", {}) as Dictionary
				var imp_sum: int = 0
				for yk: String in yids:
					imp_sum += int(imp_y.get(yk, 0))
				candidates.append({
					"cell": cell,
					"dist": dist_c,
					"yield_sum": imp_sum,
					"old_cid": old_cid,
					"old_nid": old_nid,
					"is_rival": is_rival,
					"imp_id": imp_id,
				})

			if candidates.is_empty():
				break

			candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var da: int = int(a["dist"])
				var db: int = int(b["dist"])
				if da != db:
					return da < db
				var ya: int = int(a["yield_sum"])
				var yb: int = int(b["yield_sum"])
				if ya != yb:
					return ya > yb
				var ca: Vector2i = a["cell"] as Vector2i
				var cb: Vector2i = b["cell"] as Vector2i
				return (ca.y * state.map_width + ca.x) < (cb.y * state.map_width + cb.x)
			)

			var pick: Dictionary = candidates[0]
			var tcell: Vector2i = pick["cell"] as Vector2i
			var t_tile: Dictionary = state.get_tile(tcell)
			var old_cid: String = str(pick["old_cid"])
			var old_nid: String = str(pick["old_nid"])
			var is_rival: bool = bool(pick["is_rival"])
			var imp_id: String = str(pick["imp_id"])
			var old_city: Dictionary = state.cities[old_cid] as Dictionary

			t_tile["owner_nation_id"] = nation_id
			t_tile["owner_city_id"] = cid
			var lock_key: String = "%d,%d" % [tcell.x, tcell.y]
			var old_locks: Array = old_city.get("locked_tiles", []) as Array
			if old_locks.has(lock_key):
				old_locks.erase(lock_key)
				old_city["locked_tiles"] = old_locks

			var dist_taken: int = int(pick["dist"])
			if dist_taken > int(city.get("border_radius", 1)):
				city["border_radius"] = dist_taken

			compute_city_yields(state, ruleset, city)
			compute_city_yields(state, ruleset, old_city)

			var imp_name: String = str(ruleset.get_improvement(imp_id).get("name", imp_id))
			events.append({
				"type": "improvement_taken_over",
				"city_id": cid,
				"from_city_id": old_cid,
				"nation_id": nation_id,
				"from_nation_id": old_nid,
				"improvement_id": imp_id,
				"pos": [tcell.x, tcell.y],
				"is_rival": is_rival,
			})
			state.record_turn_event(
				nation_id,
				"city",
				"%s (Pop %d) took over %s from %s!" % [str(city["name"]), c_pop, imp_name, str(old_city["name"])],
				tcell
			)
			if is_rival:
				state.mark_met(nation_id, old_nid)
				vis_dirty_nations[nation_id] = true
				vis_dirty_nations[old_nid] = true
				state.add_diplomacy_modifier(
					old_nid,
					nation_id,
					"border_takeover",
					"Metropolis absorbed border improvement",
					-8,
					state.turn + 15
				)
				state.record_turn_event(
					old_nid,
					"threat",
					"%s (Pop %d) absorbed your %s from %s!" % [str(city["name"]), c_pop, imp_name, str(old_city["name"])],
					tcell
				)
			taken += 1

	for vnid_v: Variant in vis_dirty_nations.keys():
		CommandProcessor.recompute_visibility(state, ruleset, str(vnid_v))


static func _compute_tile_yields_fast_specs(
	ruleset: Ruleset,
	tile: Dictionary,
	yids: Array[String],
	growth_y: String,
	city_pop: int,
	yield_specs: Array[Dictionary]
) -> Dictionary:
	var out: Dictionary = ruleset.make_zero_yields()
	var tid: String = str(tile.get("terrain", ""))
	var fid: String = str(tile.get("feature", ""))
	var rid: String = str(tile.get("resource", ""))
	var imp_id: String = str(tile.get("improvement", ""))
	var tdef: Dictionary = ruleset.get_terrain(tid)
	CommandProcessor._add_yields(out, tdef.get("yields", {}), yids)
	if not fid.is_empty():
		CommandProcessor._add_yields(out, ruleset.get_feature(fid).get("yields", {}), yids)
	if not rid.is_empty():
		CommandProcessor._add_yields(out, ruleset.get_resource(rid).get("yields", {}), yids)
	if not imp_id.is_empty():
		CommandProcessor._add_yields(out, ruleset.get_improvement(imp_id).get("yields", {}), yids)
	var nw_id: String = str(tile.get("natural_wonder", ""))
	if not nw_id.is_empty():
		CommandProcessor._add_yields(out, ruleset.get_natural_wonder(nw_id).get("yields", {}), yids)
	if int(tile.get("river_edges", 0)) != 0 and str(tdef.get("domain", "land")) == "land" and bool(tdef.get("passable", true)):
		if out.has(growth_y):
			out[growth_y] = int(out[growth_y]) + 1
	if not yield_specs.is_empty():
		AbilitiesDSL.add_tile_yield_bonus_from_specs(out, yield_specs, tid, fid, rid)
	if not imp_id.is_empty() and city_pop > 1:
		var pop_bonus: Dictionary = compute_improvement_pop_bonus(ruleset, tile, city_pop)
		if not pop_bonus.is_empty():
			CommandProcessor._add_yields(out, pop_bonus, yids)
	return out


static func compute_city_yields(state: GameState, ruleset: Ruleset, city: Dictionary, precomputed_nat_abilities: Array = [], precomputed_acc_res: Dictionary = {}) -> Dictionary:
	var yids: Array[String] = ruleset.get_yield_ids()
	var out: Dictionary = ruleset.make_zero_yields()

	var ct: Dictionary = ruleset.get_city_type(str(city.get("city_type_id", "")))
	var base_city_y: Dictionary = ct.get("base_yields", ruleset.config.get("base_city_yields", {})) as Dictionary
	CommandProcessor._add_yields(out, base_city_y, yids)

	var nid: String = str(city["nation_id"])
	var cid_self: String = str(city.get("id", ""))
	var pop: int = int(city.get("population", 1))
	var nat_abilities: Array = precomputed_nat_abilities if not precomputed_nat_abilities.is_empty() else CommandProcessor.collect_nation_abilities(state, ruleset, nid)
	var all_abilities: Array = nat_abilities.duplicate(false)
	all_abilities.append_array(ct.get("abilities", []))

	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	var sci_yid: String = ruleset.get_yield_id_for_role("research", "science")
	var growth_yid: String = ruleset.get_yield_id_for_role("growth", "food")
	var focus_yid: String = _focus_to_yield_id(ruleset, str(city.get("focus", "balanced")))

	var maintenance_cost: int = 0
	for bid_var: Variant in city.get("buildings", []):
		var bdef: Dictionary = ruleset.get_building(str(bid_var))
		CommandProcessor._add_yields(out, bdef.get("yields", {}), yids)
		maintenance_cost += int(bdef.get("maintenance", 0))
		all_abilities.append_array(bdef.get("abilities", []))

	var yield_bonus_specs: Array[Dictionary] = AbilitiesDSL.filter_parsed_by_kind(all_abilities, "yield_bonus")
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	CommandProcessor._add_yields(out, _compute_tile_yields_fast_specs(ruleset, state.get_tile(cpos), yids, growth_yid, 1, yield_bonus_specs), yids)

	var auto_work_imp: bool = bool(ruleset.config.get("auto_work_improvements", true))
	var auto_worked_entries: Array[Dictionary] = []
	var free_entries: Array[Dictionary] = []
	var work_rad: int = maxi(int(city.get("border_radius", 1)), get_city_influence_radius(ruleset, city))
	for cell: Vector2i in HexMath.get_spiral(cpos, work_rad, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
		if cell == cpos:
			continue
		var t: Dictionary = state.get_tile(cell)
		if str(t.get("owner_nation_id", "")) != nid:
			continue
		if not cid_self.is_empty():
			var own_cid_fast: String = str(t.get("owner_city_id", ""))
			if own_cid_fast != cid_self and get_controlling_city_id(state, cell) != cid_self:
				continue
		var ty: Dictionary = _compute_tile_yields_fast_specs(ruleset, t, yids, growth_yid, pop, yield_bonus_specs)
		var has_imp: bool = not str(t.get("improvement", "")).is_empty()
		if auto_work_imp and has_imp:
			auto_worked_entries.append({"cell": cell, "yields": ty})
			continue
		var score: int = 0
		for yk: String in yids:
			var weight: int = 5 if (not focus_yid.is_empty() and yk == focus_yid) else 2
			score += int(ty.get(yk, 0)) * weight
		free_entries.append({"cell": cell, "yields": ty, "score": score})

	free_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["score"]) > int(b["score"])
	)
	var chosen: Array[Dictionary] = []
	for fe: Dictionary in free_entries:
		if chosen.size() < pop:
			chosen.append(fe)

	var worked_coords: Array = []
	for awe: Dictionary in auto_worked_entries:
		CommandProcessor._add_yields(out, awe["yields"] as Dictionary, yids)
		var awc: Vector2i = awe["cell"] as Vector2i
		worked_coords.append([awc.x, awc.y])
	for ch: Dictionary in chosen:
		CommandProcessor._add_yields(out, ch["yields"] as Dictionary, yids)
		var cc: Vector2i = ch["cell"] as Vector2i
		worked_coords.append([cc.x, cc.y])
	city["worked_tiles"] = worked_coords
	city["auto_worked_count"] = auto_worked_entries.size()

	if out.has(sci_yid):
		out[sci_yid] = int(out[sci_yid]) + pop
	CommandProcessor._add_yields(out, AbilitiesDSL.evaluate_yield_per_pop(all_abilities, pop, yids), yids)

	var mods: Dictionary = AbilitiesDSL.evaluate_city_yield_modifiers(all_abilities, yids)
	for yk: String in yids:
		var pct: int = int(mods.get(yk, 0))
		if state.is_twist_enabled("one_city") and bool(city.get("is_capital", false)):
			pct += 50
		if pct != 0:
			out[yk] = int(floor(float(out[yk]) * maxf(0.1, 1.0 + float(pct) / 100.0)))

	if out.has(curr_yid):
		out[curr_yid] = int(out[curr_yid]) - maintenance_cost

	# Domestic Trade Route boost for origin city
	if not cid_self.is_empty():
		for r: Dictionary in state.trade_routes:
			if str(r.get("from_city_id", "")) != cid_self:
				continue
			var to_cid: String = str(r.get("to_city_id", ""))
			if not state.cities.has(to_cid):
				continue
			var tc: Dictionary = state.cities[to_cid] as Dictionary
			if str(tc["nation_id"]) == nid:
				var calc: Dictionary = CommandProcessor.compute_trade_route_yields(state, ruleset, city, tc)
				CommandProcessor._add_yields(out, calc["sender_yields"], yids)

	# W4.3 Maritime City-State Suzerain Food bonus
	var cs_bon: Dictionary = CommandProcessor.get_nation_suzerain_bonuses(state, ruleset, nid)
	var cs_food: int = int(cs_bon.get("capital_food", 0)) if bool(city.get("is_capital", false)) else int(cs_bon.get("other_city_food", 0))
	if cs_food > 0:
		if out.has(growth_yid):
			out[growth_yid] = int(out[growth_yid]) + cs_food

	# W4.1 City Stability & Golden Age yield modifiers (skipped when stability mechanic is disabled)
	if state.is_mechanic_enabled("stability", ruleset, true):
		var prod_yid_s: String = ruleset.get_yield_id_for_role("production", "production")
		var exp_yid_s: String = ruleset.get_yield_id_for_role("expansion", "culture")
		var net_food_s: int = int(out.get(growth_yid, 0)) - pop
		var stab: Dictionary = compute_city_stability(state, ruleset, city, net_food_s, nat_abilities, precomputed_acc_res)
		var band: String = str(stab.get("band", "stable"))
		var stab_cfg: Dictionary = ruleset.config.get("stability", {}) as Dictionary
		if band == "golden":
			var g_pct: float = float(stab_cfg.get("golden_yield_bonus_pct", 15)) / 100.0
			for yk: String in yids:
				var v_cur: int = int(out.get(yk, 0))
				if v_cur > 0:
					out[yk] = v_cur + maxi(1 if v_cur >= 4 else 0, int(round(float(v_cur) * g_pct)))
		elif band == "unrest":
			var u_pct: float = float(stab_cfg.get("unrest_yield_penalty_pct", 20)) / 100.0
			if out.has(prod_yid_s) and int(out[prod_yid_s]) > 1:
				out[prod_yid_s] = maxi(1, int(floor(float(out[prod_yid_s]) * (1.0 - u_pct))))
			if out.has(curr_yid) and int(out[curr_yid]) > 0:
				out[curr_yid] = int(floor(float(out[curr_yid]) * (1.0 - u_pct)))
		var nat_d: Dictionary = state.nations.get(nid, {}) as Dictionary
		if int(nat_d.get("golden_age_turns", 0)) > 0 and not bool(city.get("is_puppet", false)):
			if out.has(exp_yid_s):
				out[exp_yid_s] = int(out[exp_yid_s]) + 1
			if out.has(curr_yid) and int(out[curr_yid]) > 0:
				out[curr_yid] = int(out[curr_yid]) + maxi(1, int(round(float(out[curr_yid]) * 0.10)))

	# Active Council of Sovereigns decree & Global Crisis empire-wide yield modifiers (v0.4.1)
	var g_mods: Dictionary = EspionageCouncilProcessor.get_active_global_yield_modifiers(state, ruleset)
	if not g_mods.is_empty():
		for gyk_v: Variant in g_mods.keys():
			var gyk: String = str(gyk_v)
			var g_pct: int = int(g_mods[gyk_v])
			if g_pct != 0 and out.has(gyk):
				var base_gv: int = int(out[gyk])
				if base_gv > 0:
					var delta_gv: int = int(round(float(base_gv) * (float(g_pct) / 100.0)))
					if delta_gv == 0 and abs(g_pct) >= 15 and base_gv >= 3:
						delta_gv = 1 if g_pct > 0 else -1
					out[gyk] = maxi(0, base_gv + delta_gv)
	return out


static func compute_city_stability(state: GameState, ruleset: Ruleset, city: Dictionary, net_food_opt: int = -9999, precomputed_nat_abilities: Array = [], precomputed_acc_res: Dictionary = {}) -> Dictionary:
	## Deterministic City Stability (-10..+10) with itemized positive/negative reasons (W4.1).
	var reasons: Array[Dictionary] = []
	if state == null or ruleset == null or city.is_empty():
		return {"score": 0, "band": "stable", "reasons": reasons}
	var nid: String = str(city.get("nation_id", ""))
	var cpos: Vector2i = Vector2i(int(city.get("x", 0)), int(city.get("y", 0)))
	var stab_cfg: Dictionary = ruleset.config.get("stability", {}) as Dictionary
	var score: int = 0

	# 1. Unique accessible Luxury resources (+2 each, cap +6)
	var acc_res: Dictionary = precomputed_acc_res if not precomputed_acc_res.is_empty() else CommandProcessor.get_nation_accessible_resources(state, ruleset, nid)
	var lux_cnt: int = (acc_res.get("luxury", []) as Array).size()
	if lux_cnt > 0:
		var lux_b: int = mini(6, lux_cnt * 2)
		score += lux_b
		reasons.append({"label": "Unique Luxuries (%d)" % lux_cnt, "delta": lux_b})

	# 2. Friendly military garrison (+2)
	if not state.get_combat_units_at(cpos, ruleset, nid).is_empty():
		score += 2
		reasons.append({"label": "Military Garrison", "delta": 2})

	# 3. Fresh Water (River or Coast) (+1)
	if state.tile_has_fresh_water(cpos, ruleset):
		score += 1
		reasons.append({"label": "Fresh Water", "delta": 1})

	# 4. Civic buildings, Wonders & Empire policies (city_stability:+N abilities)
	var nat_ab_s: Array = precomputed_nat_abilities if not precomputed_nat_abilities.is_empty() else CommandProcessor.collect_nation_abilities(state, ruleset, nid)
	var b_stab: int = AbilitiesDSL.get_city_stability_bonus(nat_ab_s)
	for bid_var: Variant in city.get("buildings", []):
		b_stab += AbilitiesDSL.get_city_stability_bonus(ruleset.get_building(str(bid_var)).get("abilities", []))
	if b_stab != 0:
		score += b_stab
		reasons.append({"label": "Civic Buildings & Policies", "delta": b_stab})

	# 5. Food surplus / Starvation
	var net_f: int = net_food_opt
	if net_f <= -9000:
		var growth_yid: String = ruleset.get_yield_id_for_role("growth", "food")
		var ct_f: Dictionary = ruleset.get_city_type(str(city.get("city_type_id", "")))
		var base_f: int = int((ct_f.get("base_yields", ruleset.config.get("base_city_yields", {})) as Dictionary).get(growth_yid, 2))
		net_f = base_f + int(compute_tile_yields(ruleset, state.get_tile(cpos)).get(growth_yid, 0)) - int(city.get("population", 1))
	if net_f > 0:
		score += 1
		reasons.append({"label": "Food Surplus", "delta": 1})
	elif net_f < 0:
		score -= 3
		reasons.append({"label": "Starvation", "delta": -3})

	# 6. Overextension (non-puppet cities beyond map-size threshold: -2 each)
	var map_tiles: int = state.map_width * state.map_height
	var over_thresh: int = int(stab_cfg.get("overextension_base", 4))
	if map_tiles <= 200:
		over_thresh = maxi(2, over_thresh - 1)
	elif map_tiles >= 520:
		over_thresh += 1
	elif map_tiles >= 700:
		over_thresh += 2
	var non_puppet_cnt: int = 0
	for oc: Dictionary in state.get_nation_cities(nid):
		if not bool(oc.get("is_puppet", false)):
			non_puppet_cnt += 1
	if non_puppet_cnt > over_thresh:
		var over_pen: int = -2 * (non_puppet_cnt - over_thresh)
		score += over_pen
		reasons.append({"label": "Overextension (%d/%d cities)" % [non_puppet_cnt, over_thresh], "delta": over_pen})

	# 7. Conquest Unrest (decays -1/t, -2/t with garrison)
	var unrest_t: int = int(city.get("unrest_turns", 0))
	if unrest_t > 0:
		score -= unrest_t
		reasons.append({"label": "Conquest Unrest (%dT)" % unrest_t, "delta": -unrest_t})

	# 8. War Weariness (-2 per active war against a major civ, cap -4)
	var wars_cnt: int = 0
	for other_nid: String in state.nation_order:
		if other_nid != nid and not state.is_raider_nation(other_nid) and state.are_at_war(nid, other_nid):
			var on: Dictionary = state.nations.get(other_nid, {}) as Dictionary
			if not bool(on.get("eliminated", false)):
				wars_cnt += 1
	if wars_cnt > 0:
		var ww_pen: int = -mini(4, wars_cnt * 2)
		score += ww_pen
		reasons.append({"label": "War Weariness (%d %s)" % [wars_cnt, "war" if wars_cnt == 1 else "wars"], "delta": ww_pen})

	# 9. Active Narrative Dilemma Edict stability modifier (W4.2)
	var nation_s: Dictionary = state.nations.get(nid, {}) as Dictionary
	var edict_d: int = int(nation_s.get("dilemma_stability_delta", 0))
	var edict_until: int = int(nation_s.get("dilemma_stability_until", 0))
	if edict_d != 0 and state.turn <= edict_until:
		score += edict_d
		reasons.append({"label": "Era Edict (%dT left)" % maxi(1, edict_until - state.turn + 1), "delta": edict_d})

	# 10. Covert Agent Unrest (v0.4.1)
	var spy_pen: int = EspionageCouncilProcessor.get_city_spy_unrest_penalty(state, str(city.get("id", "")))
	if spy_pen < 0:
		score += spy_pen
		reasons.append({"label": "Covert Agitation", "delta": spy_pen})

	score = clampi(score, -10, 10)
	var gold_th: int = int(stab_cfg.get("golden_threshold", 6))
	var unr_th: int = int(stab_cfg.get("unrest_threshold", -4))
	var band: String = "golden" if score >= gold_th else ("unrest" if score <= unr_th else "stable")
	city["stability_score"] = score
	city["stability_band"] = band
	return {"score": score, "band": band, "reasons": reasons}


static func _focus_to_yield_id(ruleset: Ruleset, focus: String) -> String:
	match focus:
		"food":
			return ruleset.get_yield_id_for_role("growth", "food")
		"production":
			return ruleset.get_yield_id_for_role("production", "production")
		"gold":
			return ruleset.get_yield_id_for_role("currency", "gold")
		"science":
			return ruleset.get_yield_id_for_role("research", "science")
		"culture":
			return ruleset.get_yield_id_for_role("expansion", "culture")
		_:
			return ""


static func food_needed_for_growth(ruleset: Ruleset, population: int, speed_mult: float = 1.0) -> int:
	var base: float = float(ruleset.config.get("base_city_food_for_growth", 15))
	var exp_val: float = float(ruleset.config.get("city_growth_exponent", 1.45))
	return maxi(5, int(round(base * pow(float(maxi(1, population)), exp_val) * speed_mult)))


static func _is_city_coastal(state: GameState, ruleset: Ruleset, city: Dictionary) -> bool:
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	for n: Vector2i in HexMath.get_neighbors(cpos, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
		var ntdef: Dictionary = ruleset.get_terrain(str(state.get_tile(n)["terrain"]))
		if str(ntdef.get("domain", "land")) == "naval":
			return true
	return false


static func _next_city_name(ruleset: Ruleset, nation: Dictionary) -> String:
	var ndef: Dictionary = ruleset.get_nation(str(nation["id"]))
	var names: Array = ndef.get("city_names", []) as Array
	var idx: int = int(nation.get("next_city_name_index", 0))
	nation["next_city_name_index"] = idx + 1
	if idx < names.size():
		return str(names[idx])
	return "%s %d" % [str(nation.get("name", "Outpost")), idx + 1]
