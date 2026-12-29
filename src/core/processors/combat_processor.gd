class_name CombatProcessor
extends RefCounted
## Unit movement, tactical army movement, combat resolution, city siege/bombard, promotions, upgrades, stances & automation.

static func get_city_combat_stats(state: GameState, ruleset: Ruleset, city: Dictionary, precomputed_nat_abilities: Array = [], precomputed_enc: Dictionary = {}) -> Dictionary:
	var ct: Dictionary = ruleset.get_city_type(str(city.get("city_type_id", "")))
	var nid: String = str(city.get("nation_id", ""))
	var nation: Dictionary = state.nations.get(nid, {}) as Dictionary
	var sp_def: Dictionary = ruleset.get_species(str(nation.get("species_id", "")))
	var sp_city: Dictionary = sp_def.get("city_stat_mods", {}) as Dictionary

	var all_ab: Array = []
	if not precomputed_nat_abilities.is_empty():
		all_ab.append_array(precomputed_nat_abilities)
	else:
		all_ab = CommandProcessor.collect_nation_abilities(state, ruleset, nid)
	all_ab.append_array(ct.get("abilities", []))
	for bid_var: Variant in city.get("buildings", []):
		all_ab.append_array(ruleset.get_building(str(bid_var)).get("abilities", []))

	var dsl_bonus: Dictionary = AbilitiesDSL.evaluate_city_combat_bonuses(all_ab)
	var pop: int = int(city.get("population", 1))
	var max_hp: int = maxi(50, int(ct.get("max_hp", 150)) + int(sp_city.get("max_hp_add", 0)) + int(dsl_bonus["hp"]))
	var defense: int = maxi(4, int(ct.get("base_defense", 10)) + pop * int(ct.get("defense_per_pop", 1)) + int(sp_city.get("defense_add", 0)) + int(dsl_bonus["defense"]))
	var enc: Dictionary = precomputed_enc if not precomputed_enc.is_empty() else WorldSystems.get_city_encirclement_info(state, ruleset, city)
	var enc_pen: int = int(enc.get("defense_penalty_pct", 0))
	if enc_pen > 0:
		defense = maxi(4, int(round(float(defense) * (1.0 - float(enc_pen) / 100.0))))
	if int(city.get("siege_breach_turns", 0)) > 0:
		defense = maxi(4, defense - 6)
	var is_sabotaged: bool = EspionageCouncilProcessor.is_city_sabotaged(state, str(city.get("id", "")))
	if is_sabotaged:
		defense = maxi(4, int(round(float(defense) * 0.75)))
	var ranged: int = maxi(0, int(ct.get("ranged_strength", 10)) + int(sp_city.get("ranged_add", 0)) + int(dsl_bonus["ranged"]))
	var atk_range: int = clampi(int(ct.get("attack_range", 2)) + int(sp_city.get("attack_range_add", 0)) + int(dsl_bonus.get("attack_range", 0)), 1, 4)
	var attacks_per_turn: int = clampi(1 + int(dsl_bonus.get("attacks_per_turn", 0)), 1, 3)
	var attacks_used: int = int(city.get("attacks_used_this_turn", 1 if bool(city.get("attacked_this_turn", false)) else 0))
	var attacks_remaining: int = 0 if is_sabotaged else maxi(0, attacks_per_turn - attacks_used)
	var splash_pct: int = clampi(int(dsl_bonus.get("splash_pct", 0)), 0, 75)
	return {
		"max_hp": max_hp,
		"defense": defense,
		"ranged_strength": ranged,
		"attack_range": atk_range,
		"attacks_per_turn": attacks_per_turn,
		"attacks_used": attacks_used,
		"attacks_remaining": attacks_remaining,
		"splash_pct": splash_pct,
		"besieged": bool(enc.get("besieged", false)),
		"hostile_sides": int(enc.get("hostile_sides", 0)),
		"breached": bool(enc.get("breached", false)),
		"sabotaged": is_sabotaged,
	}


static func is_city_besieged(state: GameState, ruleset: Ruleset, city: Dictionary, precomputed_enc: Dictionary = {}) -> bool:
	## A city is Besieged when encircled on 3+ sides (2+ narrow coast) OR every passable adjacent tile is contested.
	var enc: Dictionary = precomputed_enc if not precomputed_enc.is_empty() else WorldSystems.get_city_encirclement_info(state, ruleset, city)
	if bool(enc.get("besieged", false)):
		return true
	var nid: String = str(city["nation_id"])
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var mw: int = state.map_width
	var mh: int = state.map_height
	var wx: bool = state.wrap_x
	var wy: bool = state.wrap_y

	# Single-pass collection of hostile combat units within distance 2 (early-out in O(U) when none are nearby!)
	var nearby_hostile_cells: Dictionary = {} # Vector2i -> true (dist == 1 or 2)
	var nearby_zoc_emitters: Array[Vector2i] = []
	for u_v: Variant in state.units.values():
		var u: Dictionary = u_v as Dictionary
		var unid: String = str(u["nation_id"])
		if unid == nid:
			continue
		var upos: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
		var d: int = HexMath.hex_distance_map(cpos, upos, mw, wx, mh, wy)
		if d < 1 or d > 2:
			continue
		if not state.are_at_war(nid, unid):
			continue
		var edef: Dictionary = ruleset.get_unit(str(u["type_id"]))
		var is_civ: bool = (str(edef.get("role", "combat")) == "civilian")
		if (not is_civ) or bool(u.get("is_hero", false)):
			if d == 1:
				nearby_hostile_cells[upos] = true
			if not is_civ and (int(edef.get("strength", 0)) > 0 or int(edef.get("ranged_strength", 0)) > 0):
				nearby_zoc_emitters.append(upos)

	if nearby_hostile_cells.is_empty() and nearby_zoc_emitters.is_empty():
		return false

	var passable_count: int = 0
	var contested_count: int = 0
	for n: Vector2i in HexMath.get_neighbors(cpos, mw, mh, wx, wy):
		var tdef: Dictionary = ruleset.get_terrain(str(state.get_tile(n).get("terrain", "")))
		if not bool(tdef.get("passable", true)):
			continue
		passable_count += 1
		if nearby_hostile_cells.has(n):
			contested_count += 1
			continue
		var in_zoc: bool = false
		for zp: Vector2i in nearby_zoc_emitters:
			if HexMath.hex_distance_map(n, zp, mw, wx, mh, wy) == 1:
				in_zoc = true
				break
		if in_zoc:
			contested_count += 1
	return passable_count > 0 and contested_count >= passable_count


static func get_unit_upgrade_info(state: GameState, ruleset: Ruleset, unit: Dictionary) -> Dictionary:
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	var raw_next_id: String = str(udef.get("upgrades_to", ""))
	if raw_next_id.is_empty():
		return {"ok": false, "error": "Unit has no upgrade."}
	var nid: String = str(unit["nation_id"])
	var next_id: String = ruleset.resolve_unit_for_nation(raw_next_id, nid)
	if not ruleset.units.has(next_id):
		return {"ok": false, "error": "Unit has no upgrade."}
	var nation: Dictionary = state.nations.get(nid, {}) as Dictionary
	if bool(nation.get("is_ai", false)) and ruleset.is_unit_player_only(next_id):
		return {"ok": false, "error": "Upgrade unit is reserved for human players only."}
	var next_def: Dictionary = ruleset.get_unit(next_id)
	var req_tech: String = str(next_def.get("required_tech", ""))
	if not req_tech.is_empty() and not (nation.get("unlocked_techs", []) as Array).has(req_tech):
		return {"ok": false, "error": "Requires technology '%s'." % req_tech}
	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	if str(state.get_tile(pos).get("owner_nation_id", "")) != nid:
		return {"ok": false, "error": "Must be inside friendly territory to upgrade."}
	var diff: int = maxi(10, int(next_def.get("cost", 50)) - int(udef.get("cost", 30)))
	var gold_cost: int = maxi(20, int(round(float(CommandProcessor.get_scaled_cost(state, diff)) * 1.4)))
	return {
		"ok": true,
		"next_type_id": next_id,
		"next_name": str(next_def.get("name", next_id)),
		"gold_cost": gold_cost,
	}


static func unit_has_infinite_charges(udef: Dictionary, extra_abilities: Array = []) -> bool:
	if udef.is_empty():
		return false
	var ab: Array = (udef.get("abilities", []) as Array).duplicate()
	for ea: Variant in extra_abilities:
		ab.append(ea)
	if not AbilitiesDSL.has_flag(ab, "can_build_improvements") and not AbilitiesDSL.has_flag(ab, "can_build_road"):
		return false
	if bool(udef.get("infinite_charges", false)):
		return true
	if udef.has("charges") and int(udef.get("charges", 0)) < 0:
		return true
	return AbilitiesDSL.has_flag(ab, "infinite_charges")


static func get_builder_initial_charges(state: GameState, ruleset: Ruleset, nation_id: String, type_id: String) -> int:
	var udef: Dictionary = ruleset.get_unit(type_id)
	var ab: Array = udef.get("abilities", []) as Array
	if not AbilitiesDSL.has_flag(ab, "can_build_improvements") and not AbilitiesDSL.has_flag(ab, "can_build_road"):
		return -1
	var nation_ab: Array = CommandProcessor.collect_nation_abilities(state, ruleset, nation_id)
	if unit_has_infinite_charges(udef, nation_ab):
		return -1
	if CommandProcessor.get_improvement_mode(ruleset) != "builder_charges":
		return -1
	var base_ch: int = int(udef.get("charges", ruleset.config.get("default_builder_charges", 3)))
	var bonus: int = AbilitiesDSL.get_builder_charges_bonus(nation_ab)
	return maxi(1, base_ch + bonus)


static func spawn_unit_instance(state: GameState, ruleset: Ruleset, nation_id: String, type_id: String, pos: Vector2i, bonus_xp: int = 0) -> Dictionary:
	var uid: String = state.allocate_unit_id()
	var unit: Dictionary = {
		"id": uid,
		"type_id": type_id,
		"nation_id": nation_id,
		"x": pos.x,
		"y": pos.y,
		"hp": 100,
		"max_hp": 100,
		"moves_left": 2.0,
		"max_moves": 2.0,
		"xp": bonus_xp,
		"level": 1,
		"promotions": [],
		"fortified": false,
		"fortify_turns": 0,
		"stance": "balanced",
		"charges": get_builder_initial_charges(state, ruleset, nation_id, type_id),
		"acted_this_turn": false,
		"sleeping": false,
		"skipped_turn": false,
		"auto_explore": false,
		"auto_explore_goal": [],
		"move_target": [],
		"cargo": {},
	}
	var eff_hp: int = maxi(10, int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "max_hp"))))
	var eff_moves: float = maxf(1.0, CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "moves"))
	unit["hp"] = eff_hp
	unit["max_hp"] = eff_hp
	unit["moves_left"] = eff_moves
	unit["max_moves"] = eff_moves
	state.units[uid] = unit
	return unit


static func _cmd_move_unit(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return CommandProcessor._fail("Unit '%s' does not exist." % uid)
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return CommandProcessor._fail("Unit does not belong to active nation.")

	var target: Vector2i = Vector2i(int(cmd.get("x", -1)), int(cmd.get("y", -1)))
	if not state.is_valid_cell(target):
		return CommandProcessor._fail("Target tile out of bounds.")

	var move_cost: float = HexPathfinder.get_reachable_tile_cost(state, ruleset, unit, target)
	if move_cost < 0.0:
		return CommandProcessor._fail("Target tile is not reachable this turn.")

	var from_pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	unit["x"] = target.x
	unit["y"] = target.y
	unit["moves_left"] = maxf(0.0, float(unit["moves_left"]) - move_cost)
	unit["fortified"] = false
	unit["fortify_turns"] = 0
	unit["sleeping"] = false
	unit["skipped_turn"] = false
	unit["auto_explore"] = false
	unit["auto_explore_goal"] = []
	if not bool(cmd.get("_keep_auto_improve", false)):
		unit["auto_improve"] = false
	unit["move_target"] = []
	if str(unit.get("stance", "balanced")) == "fortify":
		unit["stance"] = "balanced"

	var events: Array[Dictionary] = [{
		"type": "unit_moved",
		"unit_id": uid,
		"from": [from_pos.x, from_pos.y],
		"to": [target.x, target.y],
	}]

	_claim_ruin_if_present(state, ruleset, unit, target, events)
	_check_clear_raider_camp(state, ruleset, unit, target, events)
	CommandProcessor.recompute_visibility(state, ruleset, active_nid)
	return CommandProcessor._ok(events)


static func _cmd_move_army(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	## Moves multiple combat units sharing a hex together as a single Tactical Army.
	var active_nid: String = state.get_active_nation_id()
	var unit_ids: Array[String] = []
	for uid_var: Variant in cmd.get("unit_ids", []):
		var uid: String = str(uid_var)
		if state.units.has(uid) and str((state.units[uid] as Dictionary)["nation_id"]) == active_nid:
			unit_ids.append(uid)

	if unit_ids.is_empty():
		var from_cell: Vector2i = Vector2i(int(cmd.get("from_x", -1)), int(cmd.get("from_y", -1)))
		if state.is_valid_cell(from_cell):
			for u: Dictionary in state.get_combat_units_at(from_cell, ruleset, active_nid):
				if float(u.get("moves_left", 0.0)) > 0.001:
					unit_ids.append(str(u["id"]))

	if unit_ids.is_empty():
		return CommandProcessor._fail("No actionable combat units in army.")
	if unit_ids.size() == 1:
		return _cmd_move_unit(state, ruleset, {"unit_id": unit_ids[0], "x": int(cmd.get("x", -1)), "y": int(cmd.get("y", -1))})

	var target: Vector2i = Vector2i(int(cmd.get("x", -1)), int(cmd.get("y", -1)))
	if not state.is_valid_cell(target):
		return CommandProcessor._fail("Target tile out of bounds.")

	var reachable: Dictionary = HexPathfinder.get_army_reachable_tiles(state, ruleset, unit_ids)
	if not reachable.has(target):
		return CommandProcessor._fail("Target tile is not reachable by the full army this turn.")

	var cost: float = float((reachable[target] as Dictionary)["cost"])
	var first_u: Dictionary = state.units[unit_ids[0]] as Dictionary
	var from_pos: Vector2i = Vector2i(int(first_u["x"]), int(first_u["y"]))
	var events: Array[Dictionary] = []

	for uid: String in unit_ids:
		var u: Dictionary = state.units[uid] as Dictionary
		u["x"] = target.x
		u["y"] = target.y
		u["moves_left"] = maxf(0.0, float(u["moves_left"]) - cost)
		u["fortified"] = false
		u["fortify_turns"] = 0
		u["sleeping"] = false
		u["skipped_turn"] = false
		u["auto_explore"] = false
		u["auto_explore_goal"] = []
		u["move_target"] = []
		if str(u.get("stance", "balanced")) == "fortify":
			u["stance"] = "balanced"
		events.append({
			"type": "unit_moved",
			"unit_id": uid,
			"from": [from_pos.x, from_pos.y],
			"to": [target.x, target.y],
		})

	_claim_ruin_if_present(state, ruleset, state.units[unit_ids[0]] as Dictionary, target, events)
	_check_clear_raider_camp(state, ruleset, state.units[unit_ids[0]] as Dictionary, target, events)
	CommandProcessor.recompute_visibility(state, ruleset, active_nid)
	return CommandProcessor._ok(events)


static func _claim_ruin_if_present(state: GameState, ruleset: Ruleset, unit: Dictionary, cell: Vector2i, events: Array[Dictionary]) -> void:
	var tile: Dictionary = state.get_tile(cell)
	var ruin_id: String = str(tile.get("ruin", ""))
	if ruin_id.is_empty():
		return
	tile["ruin"] = ""
	var nid: String = str(unit["nation_id"])
	var nation: Dictionary = state.nations[nid] as Dictionary
	var roll: int = posmod(state.rng_seed + cell.x * 31 + cell.y * 17 + state.turn * 13, 5)
	var reward_desc: String = ""
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")

	match roll:
		0:
			var gold_amt: int = 35
			nation["treasury"] = int(nation["treasury"]) + gold_amt
			var sp: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
			sp[curr_yid] = int(nation["treasury"])
			nation["yield_stockpiles"] = sp
			reward_desc = "+%d %s" % [gold_amt, ruleset.get_yield_short(curr_yid)]
		1:
			var sci_amt: int = 25
			nation["science_progress"] = int(nation.get("science_progress", 0)) + sci_amt
			reward_desc = "+%d Research" % sci_amt
		2:
			var udef_r: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
			if str(udef_r.get("role", "combat")) == "civilian":
				var civ_gold: int = 30
				nation["treasury"] = int(nation["treasury"]) + civ_gold
				var sp2: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
				sp2[curr_yid] = int(nation["treasury"])
				nation["yield_stockpiles"] = sp2
				reward_desc = "+%d %s" % [civ_gold, ruleset.get_yield_short(curr_yid)]
			else:
				unit["xp"] = int(unit.get("xp", 0)) + 15
				reward_desc = "+15 Veteran XP"
		3:
			var my_cities: Array[Dictionary] = state.get_nation_cities(nid)
			if not my_cities.is_empty():
				my_cities[0]["population"] = int(my_cities[0]["population"]) + 1
				reward_desc = "+1 Pop in %s" % str(my_cities[0]["name"])
			else:
				nation["treasury"] = int(nation["treasury"]) + 30
				reward_desc = "+30 %s" % ruleset.get_yield_short(curr_yid)
		_:
			for c: Vector2i in HexMath.get_spiral(cell, 4, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
				var exp_arr: Array = state.get_tile(c)["explored_by"] as Array
				if not exp_arr.has(nid):
					exp_arr.append(nid)
			reward_desc = "Ancient Maps Revealed"

	events.append({
		"type": "ruin_discovered",
		"nation_id": nid,
		"unit_id": str(unit["id"]),
		"ruin_id": ruin_id,
		"reward": reward_desc,
		"pos": [cell.x, cell.y],
	})
	state.record_turn_event(nid, "ruin", "Discovered Ruin: %s" % reward_desc, cell)


static func _check_clear_raider_camp(state: GameState, ruleset: Ruleset, unit: Dictionary, cell: Vector2i, events: Array[Dictionary]) -> void:
	var nid: String = str(unit["nation_id"])
	if state.is_raider_nation(nid):
		return
	var tile: Dictionary = state.get_tile(cell)
	if not bool(tile.get("raider_camp", false)):
		return
	tile["raider_camp"] = false
	var raider_cfg: Dictionary = ruleset.config.get("raiders", {}) as Dictionary
	var gold_bounty: int = maxi(10, int(raider_cfg.get("clear_bounty_gold", 35)))
	var xp_bounty: int = maxi(5, int(raider_cfg.get("clear_bounty_xp", 15)))
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	var nation: Dictionary = state.nations[nid] as Dictionary
	nation["treasury"] = int(nation["treasury"]) + gold_bounty
	var sp: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
	sp[curr_yid] = int(nation["treasury"])
	nation["yield_stockpiles"] = sp
	unit["xp"] = int(unit.get("xp", 0)) + xp_bounty
	var r_name: String = str(raider_cfg.get("name", "Raider"))
	events.append({
		"type": "raider_camp_cleared",
		"nation_id": nid,
		"unit_id": str(unit["id"]),
		"gold_bounty": gold_bounty,
		"xp_bounty": xp_bounty,
		"raider_name": r_name,
		"pos": [cell.x, cell.y],
	})
	state.record_turn_event(nid, "combat", "Cleared %s Camp! +%d %s, +%d XP" % [r_name, gold_bounty, ruleset.get_yield_short(curr_yid), xp_bounty], cell)
	CommandProcessor.trigger_eureka_check(state, ruleset, nid, "clear_camp", "", events)
	CommandProcessor._check_city_state_quests(state, ruleset, nid, "clear_camp", events)


static func _cmd_attack_unit(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var atk_id: String = str(cmd.get("attacker_id", ""))
	var def_id: String = str(cmd.get("defender_id", ""))
	if not state.units.has(atk_id) or not state.units.has(def_id):
		return CommandProcessor._fail("Attacker or defender does not exist.")
	var atk: Dictionary = state.units[atk_id] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(atk["nation_id"]) != active_nid:
		return CommandProcessor._fail("Attacker does not belong to active nation.")

	var attacker_ids: Array[String] = []
	if cmd.has("attacker_unit_ids") and cmd["attacker_unit_ids"] is Array:
		for u_var: Variant in cmd["attacker_unit_ids"]:
			attacker_ids.append(str(u_var))
	elif bool(cmd.get("use_army", true)):
		var atk_pos: Vector2i = Vector2i(int(atk["x"]), int(atk["y"]))
		attacker_ids.append(atk_id)
		for co: Dictionary in state.get_combat_units_at(atk_pos, ruleset, active_nid):
			var co_id: String = str(co["id"])
			if co_id != atk_id and float(co.get("moves_left", 0.0)) > 0.001 and not bool(co.get("acted_this_turn", false)):
				attacker_ids.append(co_id)
	else:
		attacker_ids = [atk_id]

	var preview: Dictionary = CombatResolver.preview_unit_combat(state, ruleset, attacker_ids, def_id)
	if not bool(preview.get("ok", false)):
		return CommandProcessor._fail(str(preview.get("error", "Attack failed.")))

	var primary_atk_id: String = str(preview["primary_attacker_id"])
	var primary_def_id: String = str(preview["primary_defender_id"])
	var primary_atk: Dictionary = state.units[primary_atk_id] as Dictionary
	var primary_def: Dictionary = state.units[primary_def_id] as Dictionary
	var def_nid: String = str(primary_def["nation_id"])
	var def_pos: Vector2i = Vector2i(int(primary_def["x"]), int(primary_def["y"]))
	var is_ranged: bool = bool(preview["is_ranged"])
	var dmg_to_def: int = int(preview["dmg_to_defender"])
	var dmg_to_atk: int = int(preview["dmg_to_attacker"])
	var events: Array[Dictionary] = []

	if bool(preview["will_declare_war"]):
		CommandProcessor._apply_war_declaration(state, active_nid, def_nid, events)

	primary_def["hp"] = maxi(0, int(primary_def["hp"]) - dmg_to_def)
	if int(primary_def["hp"]) > 0 or not is_ranged:
		primary_atk["hp"] = maxi(0, int(primary_atk["hp"]) - dmg_to_atk)

	var atk_xp_pct: int = int(CommandProcessor.get_nation_suzerain_bonuses(state, ruleset, active_nid).get("unit_xp_pct", 0))
	var def_xp_pct: int = int(CommandProcessor.get_nation_suzerain_bonuses(state, ruleset, def_nid).get("unit_xp_pct", 0))
	var atk_xp_gain: int = maxi(1, int(round(5.0 * (1.0 + float(atk_xp_pct) / 100.0))))
	var def_xp_gain: int = maxi(1, int(round(3.0 * (1.0 + float(def_xp_pct) / 100.0))))
	var used_ids: Array = preview.get("attacker_unit_ids", [primary_atk_id]) as Array
	for uid_var: Variant in used_ids:
		var uid: String = str(uid_var)
		if not state.units.has(uid):
			continue
		var au: Dictionary = state.units[uid] as Dictionary
		var au_ab: Array = CommandProcessor.collect_unit_abilities(state, ruleset, au)
		var max_atks: int = 1 + AbilitiesDSL.get_attacks_per_turn_bonus(au_ab)
		var cur_atks: int = int(au.get("attacks_this_turn", 0)) + 1
		au["attacks_this_turn"] = cur_atks
		var can_move_after: bool = AbilitiesDSL.has_flag(au_ab, "hit_and_run") or AbilitiesDSL.has_flag(au_ab, "move_after_attack") or CombatResolver.get_unit_combat_class(ruleset, au) == "cavalry"
		if cur_atks < max_atks:
			au["moves_left"] = maxf(1.0, float(au["moves_left"]) - 1.0)
			au["acted_this_turn"] = false
		else:
			if can_move_after:
				au["moves_left"] = minf(1.0, maxf(0.0, float(au["moves_left"]) - 1.0))
			else:
				au["moves_left"] = 0.0
			au["acted_this_turn"] = true
		au["fortified"] = false
		au["fortify_turns"] = 0
		au["xp"] = int(au.get("xp", 0)) + atk_xp_gain
	primary_def["xp"] = int(primary_def.get("xp", 0)) + def_xp_gain

	var def_destroyed: bool = int(primary_def["hp"]) <= 0
	var atk_destroyed: bool = int(primary_atk["hp"]) <= 0
	var atk_xp_need: int = get_xp_for_next_level(ruleset, int(primary_atk.get("level", 1)))
	var atk_ready_promo: bool = (not atk_destroyed) and str(ruleset.get_unit(str(primary_atk["type_id"])).get("role", "combat")) != "civilian" and int(primary_atk.get("xp", 0)) >= atk_xp_need and int(primary_atk.get("xp", 0)) - atk_xp_gain < atk_xp_need
	var def_xp_need: int = get_xp_for_next_level(ruleset, int(primary_def.get("level", 1)))
	var def_ready_promo: bool = (not def_destroyed) and str(ruleset.get_unit(str(primary_def["type_id"])).get("role", "combat")) != "civilian" and int(primary_def.get("xp", 0)) >= def_xp_need and int(primary_def.get("xp", 0)) - def_xp_gain < def_xp_need

	events.append({
		"type": "combat_resolved",
		"attacker_id": primary_atk_id,
		"defender_id": primary_def_id,
		"attacker_type": str(primary_atk["type_id"]),
		"defender_type": str(primary_def["type_id"]),
		"attacker_nation_id": active_nid,
		"defender_nation_id": def_nid,
		"attacker_pos": [int(primary_atk["x"]), int(primary_atk["y"])],
		"dmg_to_defender": dmg_to_def,
		"dmg_to_attacker": dmg_to_atk,
		"defender_destroyed": def_destroyed,
		"attacker_destroyed": atk_destroyed,
		"attacker_xp_gain": atk_xp_gain,
		"defender_xp_gain": def_xp_gain,
		"attacker_leveled_up": atk_ready_promo,
		"defender_leveled_up": def_ready_promo,
		"is_ranged": is_ranged,
		"attacker_count": int(preview.get("attacker_count", used_ids.size())),
		"has_combined_arms": bool(preview.get("has_combined_arms", false)),
		"support_ranged_types": preview.get("support_ranged_types", []),
		"atk_bonus_pct": int(preview["atk_bonus_pct"]),
		"def_bonus_pct": int(preview["def_bonus_pct"]),
		"target_pos": [def_pos.x, def_pos.y],
		"attacker_modifiers": preview["attacker_modifiers"],
		"defender_modifiers": preview["defender_modifiers"],
	})
	state.record_turn_event(def_nid, "combat", "Unit took %d dmg from %s" % [dmg_to_def, str((state.nations[active_nid] as Dictionary).get("name", active_nid))], def_pos)

	var primary_atk_ab: Array = CommandProcessor.collect_unit_abilities(state, ruleset, primary_atk)
	if int(primary_def["hp"]) <= 0:
		var win_effects: Dictionary = AbilitiesDSL.evaluate_on_win_effects(primary_atk_ab)
		if bool(win_effects.get("steal_cargo", false)):
			var cap: int = int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, primary_atk, "cargo_capacity")))
			var stolen: Dictionary = _transfer_cargo(primary_def, primary_atk, cap)
			if not stolen.is_empty():
				events.append({"type": "cargo_stolen", "unit_id": primary_atk_id, "cargo": stolen})

		var win_yields: Dictionary = win_effects.get("yields", {}) as Dictionary
		var currency_id: String = ruleset.get_yield_id_for_role("currency", "gold")
		for yk_var: Variant in win_yields.keys():
			var yk: String = str(yk_var)
			var yamt: int = int(win_yields[yk])
			if yamt > 0:
				var n: Dictionary = state.nations[active_nid] as Dictionary
				var sp: Dictionary = n.get("yield_stockpiles", {}) as Dictionary
				sp[yk] = int(sp.get(yk, 0)) + yamt
				n["yield_stockpiles"] = sp
				if yk == currency_id or yk == "gold":
					n["treasury"] = int(n["treasury"]) + yamt
				events.append({"type": "yield_gained", "nation_id": active_nid, "yield": yk, "amount": yamt, "pos": [def_pos.x, def_pos.y]})

		var def_type_id: String = str(primary_def.get("type_id", ""))
		state.units.erase(primary_def_id)
		events.append({"type": "unit_destroyed", "unit_id": primary_def_id})
		CommandProcessor.trigger_eureka_check(state, ruleset, active_nid, "kill_unit", def_type_id, events)

		# Advance surviving melee army if target hex is now clear of enemies & enemy cities
		var atk_stance: String = str(primary_atk.get("stance", "balanced"))
		if not is_ranged and atk_stance != "skirmish" and int(primary_atk["hp"]) > 0 and state.get_enemy_units_at(def_pos, active_nid).is_empty():
			var c_at: Dictionary = state.get_city_at(def_pos)
			if c_at.is_empty() or str(c_at["nation_id"]) == active_nid:
				var survivors: Array[String] = []
				for uid_var: Variant in used_ids:
					var uid: String = str(uid_var)
					if state.units.has(uid) and int((state.units[uid] as Dictionary)["hp"]) > 0:
						survivors.append(uid)
				if HexPathfinder.get_step_cost(state, ruleset, primary_atk, def_pos, Vector2i(-1, -1), survivors.size(), survivors) > 0.0:
					for uid: String in survivors:
						var su: Dictionary = state.units[uid] as Dictionary
						su["x"] = def_pos.x
						su["y"] = def_pos.y
					_claim_ruin_if_present(state, ruleset, primary_atk, def_pos, events)
					_check_clear_raider_camp(state, ruleset, primary_atk, def_pos, events)

	if int(primary_atk["hp"]) <= 0:
		state.units.erase(primary_atk_id)
		events.append({"type": "unit_destroyed", "unit_id": primary_atk_id})

	CommandProcessor.recompute_visibility(state, ruleset, active_nid)
	CommandProcessor._check_victory(state, ruleset, events)
	return CommandProcessor._ok(events)


static func _cmd_attack_city(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var atk_id: String = str(cmd.get("attacker_id", ""))
	var cid: String = str(cmd.get("city_id", ""))
	if not state.units.has(atk_id) or not state.cities.has(cid):
		return CommandProcessor._fail("Attacker or city does not exist.")
	var atk: Dictionary = state.units[atk_id] as Dictionary
	var city: Dictionary = state.cities[cid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(atk["nation_id"]) != active_nid:
		return CommandProcessor._fail("Unit does not belong to active nation.")

	var attacker_ids: Array[String] = []
	if cmd.has("attacker_unit_ids") and cmd["attacker_unit_ids"] is Array:
		for u_var: Variant in cmd["attacker_unit_ids"]:
			attacker_ids.append(str(u_var))
	elif bool(cmd.get("use_army", true)):
		var atk_pos: Vector2i = Vector2i(int(atk["x"]), int(atk["y"]))
		attacker_ids.append(atk_id)
		for co: Dictionary in state.get_combat_units_at(atk_pos, ruleset, active_nid):
			var co_id: String = str(co["id"])
			if co_id != atk_id and float(co.get("moves_left", 0.0)) > 0.001 and not bool(co.get("acted_this_turn", false)):
				attacker_ids.append(co_id)
	else:
		attacker_ids = [atk_id]

	var preview: Dictionary = CombatResolver.preview_city_combat(state, ruleset, attacker_ids, cid)
	if not bool(preview.get("ok", false)):
		return CommandProcessor._fail(str(preview.get("error", "City assault failed.")))

	var primary_atk_id: String = str(preview["primary_attacker_id"])
	var primary_atk: Dictionary = state.units[primary_atk_id] as Dictionary
	var city_nid: String = str(city["nation_id"])
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var is_ranged: bool = bool(preview["is_ranged"])
	var dmg_to_city: int = int(preview["dmg_to_defender"])
	var dmg_to_atk: int = int(preview["dmg_to_attacker"])
	var cstats: Dictionary = get_city_combat_stats(state, ruleset, city)
	var events: Array[Dictionary] = []

	if bool(preview["will_declare_war"]):
		CommandProcessor._apply_war_declaration(state, active_nid, city_nid, events)

	city["hp"] = maxi(0, int(city["hp"]) - dmg_to_city)
	if not is_ranged:
		primary_atk["hp"] = maxi(0, int(primary_atk["hp"]) - dmg_to_atk)

	var atk_xp_pct_c: int = int(CommandProcessor.get_nation_suzerain_bonuses(state, ruleset, active_nid).get("unit_xp_pct", 0))
	var atk_xp_gain_c: int = maxi(1, int(round(5.0 * (1.0 + float(atk_xp_pct_c) / 100.0))))
	var used_ids: Array = preview.get("attacker_unit_ids", [primary_atk_id]) as Array
	for uid_var: Variant in used_ids:
		var uid: String = str(uid_var)
		if not state.units.has(uid):
			continue
		var au: Dictionary = state.units[uid] as Dictionary
		var au_ab: Array = CommandProcessor.collect_unit_abilities(state, ruleset, au)
		var max_atks: int = 1 + AbilitiesDSL.get_attacks_per_turn_bonus(au_ab)
		var cur_atks: int = int(au.get("attacks_this_turn", 0)) + 1
		au["attacks_this_turn"] = cur_atks
		var can_move_after: bool = AbilitiesDSL.has_flag(au_ab, "hit_and_run") or AbilitiesDSL.has_flag(au_ab, "move_after_attack")
		if cur_atks < max_atks:
			au["moves_left"] = maxf(1.0, float(au["moves_left"]) - 1.0)
			au["acted_this_turn"] = false
		else:
			if can_move_after:
				au["moves_left"] = minf(1.0, maxf(0.0, float(au["moves_left"]) - 1.0))
			else:
				au["moves_left"] = 0.0
			au["acted_this_turn"] = true
		au["fortified"] = false
		au["fortify_turns"] = 0
		au["xp"] = int(au.get("xp", 0)) + atk_xp_gain_c

	var atk_destroyed_c: bool = int(primary_atk["hp"]) <= 0
	var atk_xp_need_c: int = get_xp_for_next_level(ruleset, int(primary_atk.get("level", 1)))
	var atk_ready_promo_c: bool = (not atk_destroyed_c) and str(ruleset.get_unit(str(primary_atk["type_id"])).get("role", "combat")) != "civilian" and int(primary_atk.get("xp", 0)) >= atk_xp_need_c and int(primary_atk.get("xp", 0)) - atk_xp_gain_c < atk_xp_need_c

	events.append({
		"type": "city_combat_resolved",
		"attacker_id": primary_atk_id,
		"attacker_type": str(primary_atk["type_id"]),
		"attacker_nation_id": active_nid,
		"defender_nation_id": city_nid,
		"city_nation_id": city_nid,
		"city_name": str(city.get("name", cid)),
		"attacker_pos": [int(primary_atk["x"]), int(primary_atk["y"])],
		"is_ranged": is_ranged,
		"attacker_count": int(preview.get("attacker_count", used_ids.size())),
		"has_combined_arms": bool(preview.get("has_combined_arms", false)),
		"support_ranged_types": preview.get("support_ranged_types", []),
		"city_id": cid,
		"dmg_to_city": dmg_to_city,
		"dmg_to_attacker": dmg_to_atk,
		"attacker_destroyed": atk_destroyed_c,
		"attacker_xp_gain": atk_xp_gain_c,
		"attacker_leveled_up": atk_ready_promo_c,
		"city_hp_remaining": int(city["hp"]),
		"target_pos": [cpos.x, cpos.y],
	})
	state.record_turn_event(city_nid, "combat", "%s took %d siege damage!" % [str(city["name"]), dmg_to_city], cpos)

	var atk_stance: String = str(primary_atk.get("stance", "balanced"))
	if int(city["hp"]) <= 0 and not is_ranged and atk_stance != "skirmish" and int(primary_atk["hp"]) > 0:
		for eu: Dictionary in state.get_enemy_units_at(cpos, active_nid):
			state.units.erase(str(eu["id"]))
			events.append({"type": "unit_destroyed", "unit_id": str(eu["id"])})
		_transfer_city_ownership(state, ruleset, city, active_nid)
		city["hp"] = maxi(25, int(cstats["max_hp"]) / 2)
		var cap_mode: String = str(cmd.get("capture_mode", "annex"))
		if cap_mode == "puppet":
			city["is_puppet"] = true
			city["unrest_turns"] = 0
		elif cap_mode == "raze" and not bool(city.get("is_capital", false)):
			_raze_city(state, cid)
		else:
			city["is_puppet"] = false
			city["unrest_turns"] = 4
		for uid_var: Variant in used_ids:
			var uid: String = str(uid_var)
			if state.units.has(uid) and int((state.units[uid] as Dictionary)["hp"]) > 0:
				(state.units[uid] as Dictionary)["x"] = cpos.x
				(state.units[uid] as Dictionary)["y"] = cpos.y
		events.append({
			"type": "city_captured",
			"city_id": cid,
			"old_nation_id": city_nid,
			"new_nation_id": active_nid,
			"capture_mode": cap_mode,
			"pos": [cpos.x, cpos.y],
		})
		state.record_turn_event(active_nid, "capture", "Captured %s!" % str(city.get("name", cid)), cpos)
		state.record_turn_event(city_nid, "capture", "Lost %s to enemy!" % str(city.get("name", cid)), cpos)
	elif int(city["hp"]) <= 0:
		city["hp"] = 1

	if int(primary_atk["hp"]) <= 0:
		state.units.erase(primary_atk_id)
		events.append({"type": "unit_destroyed", "unit_id": primary_atk_id})

	CommandProcessor.recompute_visibility(state, ruleset, active_nid)
	CommandProcessor._check_victory(state, ruleset, events)
	return CommandProcessor._ok(events)


static func _cmd_capture_city_decision(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var mode: String = str(cmd.get("mode", "annex"))
	if not state.cities.has(cid):
		return CommandProcessor._fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(city["nation_id"]) != active_nid:
		return CommandProcessor._fail("City does not belong to active nation.")
	if mode == "annex":
		city["is_puppet"] = false
		return CommandProcessor._ok([{"type": "city_status_changed", "city_id": cid, "mode": "annex"}])
	elif mode == "puppet":
		city["is_puppet"] = true
		city["current_production"] = {}
		city["production_queue"] = []
		return CommandProcessor._ok([{"type": "city_status_changed", "city_id": cid, "mode": "puppet"}])
	elif mode == "raze":
		if bool(city.get("is_capital", false)):
			return CommandProcessor._fail("Original capitals cannot be razed.")
		var cname: String = str(city.get("name", cid))
		var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
		_raze_city(state, cid)
		CommandProcessor.recompute_visibility(state, ruleset, active_nid)
		state.record_turn_event(active_nid, "capture", "Razed %s" % cname, cpos)
		var raze_evs: Array[Dictionary] = [{"type": "city_razed", "city_id": cid, "name": cname}]
		CommandProcessor._check_victory(state, ruleset, raze_evs)
		return CommandProcessor._ok(raze_evs)
	return CommandProcessor._fail("Mode must be annex, puppet, or raze.")


static func _raze_city(state: GameState, cid: String) -> void:
	if not state.cities.has(cid):
		return
	var city: Dictionary = state.cities[cid] as Dictionary
	var nid: String = str(city["nation_id"])
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var ctile: Dictionary = state.get_tile(cpos)
	ctile["city_id"] = ""
	state.cities.erase(cid)
	# Release owned tiles not close to another city of same nation, and reassign remaining tiles' owner_city_id
	var other_cities: Array[Dictionary] = state.get_nation_cities(nid)
	for i: int in range(state.tiles.size()):
		var t: Dictionary = state.tiles[i]
		if str(t.get("owner_nation_id", "")) != nid:
			continue
		var cell: Vector2i = Vector2i(int(t["x"]), int(t["y"]))
		var owned_by_razed: bool = (str(t.get("owner_city_id", "")) == cid)
		if not owned_by_razed and HexMath.hex_distance_map(cell, cpos, state.map_width, state.wrap_x, state.map_height, state.wrap_y) > int(city.get("border_radius", 1)) + 1:
			continue
		var best_other_cid: String = ""
		var best_dist: int = 999999
		for other: Dictionary in other_cities:
			var opos: Vector2i = Vector2i(int(other["x"]), int(other["y"]))
			var d: int = HexMath.hex_distance_map(cell, opos, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
			if d <= int(other.get("border_radius", 1)) and d < best_dist:
				best_dist = d
				best_other_cid = str(other["id"])
		if best_other_cid.is_empty():
			t["owner_nation_id"] = ""
			t["owner_city_id"] = ""
		elif owned_by_razed or str(t.get("owner_city_id", "")).is_empty():
			t["owner_city_id"] = best_other_cid


static func _cmd_city_bombard(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var def_id: String = str(cmd.get("defender_id", ""))
	if not state.cities.has(cid) or not state.units.has(def_id):
		return CommandProcessor._fail("City or target unit does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	var def: Dictionary = state.units[def_id] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(city["nation_id"]) != active_nid:
		return CommandProcessor._fail("City does not belong to active nation.")
	var cstats: Dictionary = get_city_combat_stats(state, ruleset, city)
	if int(cstats.get("attacks_remaining", 0)) <= 0:
		return CommandProcessor._fail("City has already used all bombardment volleys this turn.")
	var def_nid: String = str(def["nation_id"])
	if def_nid == active_nid or state.are_allied(active_nid, def_nid):
		return CommandProcessor._fail("Cannot bombard friendly or allied unit.")

	if int(cstats["ranged_strength"]) <= 0:
		return CommandProcessor._fail("This city type cannot perform ranged bombardment.")

	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var dpos: Vector2i = Vector2i(int(def["x"]), int(def["y"]))
	if HexMath.hex_distance_map(cpos, dpos, state.map_width, state.wrap_x, state.map_height, state.wrap_y) > int(cstats["attack_range"]):
		return CommandProcessor._fail("Target is out of city bombardment range.")

	var events: Array[Dictionary] = []
	if not state.are_at_war(active_nid, def_nid):
		CommandProcessor._apply_war_declaration(state, active_nid, def_nid, events)

	var eff_def: float = maxf(2.0, CommandProcessor.get_effective_unit_stat(state, ruleset, def, "strength"))
	var ratio: float = float(cstats["ranged_strength"]) / eff_def
	var dmg: int = clampi(int(round(20.0 * pow(ratio, 0.85))), 5, int(def["max_hp"]))
	def["hp"] = maxi(0, int(def["hp"]) - dmg)
	var used_now: int = int(cstats.get("attacks_used", 0)) + 1
	city["attacks_used_this_turn"] = used_now
	city["attacked_this_turn"] = (used_now >= int(cstats.get("attacks_per_turn", 1)))

	# Artillery Splash Damage (Trebuchet Keep / Artillery Battery) hits adjacent enemy units!
	var splash_pct: int = int(cstats.get("splash_pct", 0))
	var splash_hits: Array = []
	var splash_destroyed: Array[String] = []
	if splash_pct > 0:
		var sp_dmg_base: int = maxi(4, int(round(float(dmg) * float(splash_pct) / 100.0)))
		var adj_cells: Array[Vector2i] = HexMath.get_neighbors(dpos, state.map_width, state.map_height, state.wrap_x, state.wrap_y)
		for u_id_v: Variant in state.units.keys():
			var uid_s: String = str(u_id_v)
			if uid_s == def_id:
				continue
			var adj_u: Dictionary = state.units[uid_s] as Dictionary
			var adj_nid: String = str(adj_u.get("nation_id", ""))
			if adj_nid == active_nid or state.are_allied(active_nid, adj_nid):
				continue
			if not state.are_at_war(active_nid, adj_nid):
				continue
			var upos: Vector2i = Vector2i(int(adj_u["x"]), int(adj_u["y"]))
			if adj_cells.has(upos):
				var dealt: int = mini(sp_dmg_base, int(adj_u["hp"]))
				adj_u["hp"] = maxi(0, int(adj_u["hp"]) - dealt)
				splash_hits.append({
					"unit_id": uid_s,
					"damage": dealt,
					"pos": [upos.x, upos.y],
				})
				if int(adj_u["hp"]) <= 0:
					splash_destroyed.append(uid_s)

	events.append({
		"type": "city_bombarded",
		"city_id": cid,
		"city_pos": [cpos.x, cpos.y],
		"defender_id": def_id,
		"damage": dmg,
		"target_pos": [dpos.x, dpos.y],
		"attacks_remaining": maxi(0, int(cstats.get("attacks_per_turn", 1)) - used_now),
		"splash_hits": splash_hits,
	})
	if int(def["hp"]) <= 0:
		state.units.erase(def_id)
		events.append({"type": "unit_destroyed", "unit_id": def_id})
	for sd_id: String in splash_destroyed:
		if state.units.has(sd_id):
			state.units.erase(sd_id)
			events.append({"type": "unit_destroyed", "unit_id": sd_id})

	CommandProcessor._check_victory(state, ruleset, events)
	return CommandProcessor._ok(events)


static func _cmd_fortify_unit(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return _cmd_set_unit_stance(state, ruleset, {
		"unit_id": str(cmd.get("unit_id", "")),
		"stance": "fortify",
		"apply_to_army": bool(cmd.get("apply_to_army", false)),
	})


static func _cmd_set_unit_stance(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	var stance: String = str(cmd.get("stance", "balanced"))
	if not state.units.has(uid):
		return CommandProcessor._fail("Unit does not exist.")
	if not (stance in ["balanced", "fortify", "assault", "skirmish"]):
		return CommandProcessor._fail("Invalid stance '%s'." % stance)
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return CommandProcessor._fail("Unit does not belong to active nation.")

	var targets: Array[Dictionary] = [unit]
	if bool(cmd.get("apply_to_army", false)):
		var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
		var army: Array[Dictionary] = state.get_combat_units_at(pos, ruleset, active_nid)
		if not army.is_empty():
			targets = army

	var events: Array[Dictionary] = []
	for u: Dictionary in targets:
		u["stance"] = stance
		u["sleeping"] = false
		u["auto_explore"] = false
		u["auto_explore_goal"] = []
		u["move_target"] = []
		if stance == "fortify":
			u["fortified"] = true
			u["fortify_turns"] = maxi(1, int(u.get("fortify_turns", 0)))
			u["moves_left"] = 0.0
			u["acted_this_turn"] = true
			events.append({"type": "unit_fortified", "unit_id": str(u["id"])})
		else:
			u["fortified"] = false
			u["fortify_turns"] = 0
			events.append({"type": "unit_stance_changed", "unit_id": str(u["id"]), "stance": stance})
	return CommandProcessor._ok(events)


static func _cmd_set_unit_sleep(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return CommandProcessor._fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	if str(unit["nation_id"]) != state.get_active_nation_id():
		return CommandProcessor._fail("Unit does not belong to active nation.")
	var do_sleep: bool = bool(cmd.get("sleeping", true))
	unit["sleeping"] = do_sleep
	unit["skipped_turn"] = false
	if do_sleep:
		unit["auto_explore"] = false
		unit["auto_explore_goal"] = []
		unit["move_target"] = []
	return CommandProcessor._ok([{"type": "unit_sleep_changed", "unit_id": uid, "sleeping": do_sleep}])


static func _cmd_skip_unit_turn(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return CommandProcessor._fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	if str(unit["nation_id"]) != state.get_active_nation_id():
		return CommandProcessor._fail("Unit does not belong to active nation.")
	unit["skipped_turn"] = true
	return CommandProcessor._ok([{"type": "unit_skipped", "unit_id": uid}])


static func _cmd_set_unit_auto_explore(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return CommandProcessor._fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return CommandProcessor._fail("Unit does not belong to active nation.")
	var enabled: bool = bool(cmd.get("enabled", true))
	unit["auto_explore"] = enabled
	if not enabled:
		unit["auto_explore_goal"] = []
	var events: Array[Dictionary] = [{"type": "unit_auto_explore_changed", "unit_id": uid, "enabled": enabled}]
	if enabled:
		unit["sleeping"] = false
		unit["skipped_turn"] = false
		unit["fortified"] = false
		unit["fortify_turns"] = 0
		unit["move_target"] = []
		unit["auto_explore_goal"] = []
		if str(unit.get("stance", "balanced")) == "fortify":
			unit["stance"] = "balanced"
		if float(unit.get("moves_left", 0.0)) > 0.001 and not bool(unit.get("acted_this_turn", false)):
			var claimed: Array[Vector2i] = []
			_execute_auto_explore_turn(state, ruleset, unit, events, claimed)
	return CommandProcessor._ok(events)


static func _cmd_set_unit_move_target(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return CommandProcessor._fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return CommandProcessor._fail("Unit does not belong to active nation.")
	var tx: int = int(cmd.get("x", -1))
	var ty: int = int(cmd.get("y", -1))
	if tx < 0 or ty < 0:
		unit["move_target"] = []
		return CommandProcessor._ok([{"type": "unit_move_target_cleared", "unit_id": uid}])

	var target: Vector2i = Vector2i(tx, ty)
	if not state.is_valid_cell(target):
		return CommandProcessor._fail("Target tile out of bounds.")
	if Vector2i(int(unit["x"]), int(unit["y"])) == target:
		unit["move_target"] = []
		return CommandProcessor._ok([{"type": "unit_arrived", "unit_id": uid, "pos": [target.x, target.y]}])
	if not (state.get_tile(target).get("explored_by", []) as Array).has(active_nid):
		return CommandProcessor._fail("Cannot set waypoint on an unexplored tile.")

	var path: Array[Vector2i] = HexPathfinder.find_multi_turn_path(state, ruleset, unit, target, true, 36)
	if path.is_empty():
		return CommandProcessor._fail("No valid path to destination.")

	unit["move_target"] = [target.x, target.y]
	unit["sleeping"] = false
	unit["skipped_turn"] = false
	unit["auto_explore"] = false
	unit["auto_explore_goal"] = []
	unit["fortified"] = false
	unit["fortify_turns"] = 0
	if str(unit.get("stance", "balanced")) == "fortify":
		unit["stance"] = "balanced"

	var events: Array[Dictionary] = [{
		"type": "unit_move_target_set",
		"unit_id": uid,
		"target": [target.x, target.y],
		"turns_est": HexPathfinder.estimate_path_turns(state, ruleset, unit, path),
	}]
	if float(unit.get("moves_left", 0.0)) > 0.001 and not bool(unit.get("acted_this_turn", false)):
		_execute_waypoint_turn(state, ruleset, unit, events)
	return CommandProcessor._ok(events)


static func _has_nearby_hostile(state: GameState, ruleset: Ruleset, unit: Dictionary, radius: int = 2) -> bool:
	var nid: String = str(unit["nation_id"])
	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	for cell: Vector2i in HexMath.get_spiral(pos, radius, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
		if cell == pos:
			continue
		if not (state.get_tile(cell).get("visible_by", []) as Array).has(nid):
			continue
		for eu: Dictionary in state.get_enemy_units_at(cell, nid):
			if state.are_at_war(nid, str(eu["nation_id"])):
				var edef: Dictionary = ruleset.get_unit(str(eu["type_id"]))
				if str(edef.get("role", "combat")) != "civilian":
					return true
	return false


static func _step_unit_automated(state: GameState, ruleset: Ruleset, unit: Dictionary, dest: Vector2i, move_cost: float, events: Array[Dictionary]) -> void:
	var from_pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var uid: String = str(unit["id"])
	var nid: String = str(unit["nation_id"])
	unit["x"] = dest.x
	unit["y"] = dest.y
	unit["moves_left"] = maxf(0.0, float(unit["moves_left"]) - move_cost)
	unit["fortified"] = false
	unit["fortify_turns"] = 0
	if str(unit.get("stance", "balanced")) == "fortify":
		unit["stance"] = "balanced"
	events.append({
		"type": "unit_moved",
		"unit_id": uid,
		"from": [from_pos.x, from_pos.y],
		"to": [dest.x, dest.y],
		"automated": true,
	})
	_claim_ruin_if_present(state, ruleset, unit, dest, events)
	_check_clear_raider_camp(state, ruleset, unit, dest, events)
	CommandProcessor.recompute_visibility(state, ruleset, nid)


static func _execute_waypoint_turn(state: GameState, ruleset: Ruleset, unit: Dictionary, events: Array[Dictionary]) -> void:
	var mt: Array = unit.get("move_target", []) as Array
	if mt.size() != 2:
		return
	var goal: Vector2i = Vector2i(int(mt[0]), int(mt[1]))
	var uid: String = str(unit["id"])
	var nid: String = str(unit["nation_id"])
	var uname: String = str(ruleset.get_unit(str(unit["type_id"])).get("name", unit["type_id"]))

	if Vector2i(int(unit["x"]), int(unit["y"])) == goal:
		unit["move_target"] = []
		events.append({"type": "unit_arrived", "unit_id": uid, "pos": [goal.x, goal.y]})
		return

	var path: Array[Vector2i] = HexPathfinder.find_multi_turn_path(state, ruleset, unit, goal, true, 36)
	if path.is_empty():
		unit["move_target"] = []
		events.append({"type": "unit_automation_paused", "unit_id": uid, "reason": "blocked"})
		state.record_turn_event(nid, "unit", "%s path blocked — awaiting orders" % uname, Vector2i(int(unit["x"]), int(unit["y"])))
		return

	var reach: Dictionary = HexPathfinder.get_reachable_tiles(state, ruleset, unit)
	var furthest_idx: int = -1
	for i: int in range(path.size()):
		if reach.has(path[i]):
			furthest_idx = i
		else:
			break
	if furthest_idx < 0:
		return

	var dest: Vector2i = path[furthest_idx]
	var cost: float = float((reach[dest] as Dictionary)["cost"])
	_step_unit_automated(state, ruleset, unit, dest, cost, events)

	if dest == goal:
		unit["move_target"] = []
		events.append({"type": "unit_arrived", "unit_id": uid, "pos": [goal.x, goal.y]})
	elif _has_nearby_hostile(state, ruleset, unit, 2):
		unit["move_target"] = []
		events.append({"type": "unit_automation_paused", "unit_id": uid, "reason": "hostile_spotted"})
		state.record_turn_event(nid, "unit", "%s halted — enemy spotted!" % uname, dest)


static func _should_pause_auto_explore_for_danger(state: GameState, ruleset: Ruleset, unit: Dictionary) -> bool:
	## Only interrupt auto-explore if a hostile combat unit is DIRECTLY adjacent (distance 1),
	## or within distance 2 while this unit is already wounded (< 60% HP).
	if _has_nearby_hostile(state, ruleset, unit, 1):
		return true
	var hp_ratio: float = float(unit.get("hp", 100)) / float(maxi(1, int(unit.get("max_hp", 100))))
	if hp_ratio < 0.60 and _has_nearby_hostile(state, ruleset, unit, 2):
		return true
	return false


static func _execute_auto_explore_turn(
	state: GameState,
	ruleset: Ruleset,
	unit: Dictionary,
	events: Array[Dictionary],
	claimed_targets: Array[Vector2i] = []
) -> void:
	if not bool(unit.get("auto_explore", false)):
		return
	var uid: String = str(unit["id"])
	var nid: String = str(unit["nation_id"])
	var uname: String = str(ruleset.get_unit(str(unit["type_id"])).get("name", unit["type_id"]))
	var max_m: float = float(unit.get("max_moves", 2.0))
	var stepped_this_turn: bool = false
	var safety: int = 6
	while safety > 0 and float(unit.get("moves_left", 0.0)) > 0.001 and bool(unit.get("auto_explore", false)):
		safety -= 1
		var next_cell: Vector2i = HexPathfinder.find_auto_explore_step(state, ruleset, unit, claimed_targets)
		if next_cell.x < 0:
			var still_has_frontier: bool = HexPathfinder.has_reachable_unexplored_frontier(state, ruleset, unit)
			var is_partial_moves: bool = stepped_this_turn or (float(unit.get("moves_left", 0.0)) < max_m - 0.001)
			if still_has_frontier and is_partial_moves:
				# Simply out of usable movement points for this turn (e.g., 0.5 move left on road or before rough terrain) —
				# KEEP auto_explore = true so the unit seamlessly resumes next turn without nagging the player!
				break
			unit["auto_explore"] = false
			unit["auto_explore_goal"] = []
			events.append({"type": "unit_auto_explore_finished", "unit_id": uid})
			state.record_turn_event(nid, "unit", "%s finished exploring reachable map" % uname, Vector2i(int(unit["x"]), int(unit["y"])))
			break
		var reach: Dictionary = HexPathfinder.get_reachable_tiles(state, ruleset, unit)
		if not reach.has(next_cell):
			break
		var cost: float = float((reach[next_cell] as Dictionary)["cost"])
		_step_unit_automated(state, ruleset, unit, next_cell, cost, events)
		stepped_this_turn = true
		if _should_pause_auto_explore_for_danger(state, ruleset, unit):
			unit["auto_explore"] = false
			unit["auto_explore_goal"] = []
			events.append({"type": "unit_automation_paused", "unit_id": uid, "reason": "hostile_spotted"})
			state.record_turn_event(nid, "unit", "%s paused auto-explore — hostile right beside unit!" % uname, next_cell)
			break
	if bool(unit.get("auto_explore", false)):
		var g_arr: Array = unit.get("auto_explore_goal", []) as Array
		if g_arr.size() == 2:
			var gc: Vector2i = Vector2i(int(g_arr[0]), int(g_arr[1]))
			if not claimed_targets.has(gc):
				claimed_targets.append(gc)
		else:
			var upos_end: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
			if not claimed_targets.has(upos_end):
				claimed_targets.append(upos_end)


static func _cmd_upgrade_unit(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return CommandProcessor._fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return CommandProcessor._fail("Unit does not belong to active nation.")
	if float(unit["moves_left"]) <= 0.001 or bool(unit.get("acted_this_turn", false)):
		return CommandProcessor._fail("Unit has already acted this turn.")

	var info: Dictionary = get_unit_upgrade_info(state, ruleset, unit)
	if not bool(info.get("ok", false)):
		return CommandProcessor._fail(str(info.get("error", "Cannot upgrade.")))

	var gold_cost: int = int(info["gold_cost"])
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	if int(nation["treasury"]) < gold_cost:
		return CommandProcessor._fail("Need %d treasury to upgrade (have %d)." % [gold_cost, int(nation["treasury"])])

	var old_type: String = str(unit["type_id"])
	var old_hp_ratio: float = float(unit["hp"]) / float(maxi(1, int(unit["max_hp"])))
	var next_id: String = str(info["next_type_id"])

	nation["treasury"] = int(nation["treasury"]) - gold_cost
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	(nation["yield_stockpiles"] as Dictionary)[curr_yid] = int(nation["treasury"])

	unit["type_id"] = next_id
	var new_max_hp: int = maxi(10, int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "max_hp"))))
	unit["max_hp"] = new_max_hp
	unit["hp"] = clampi(int(round(float(new_max_hp) * old_hp_ratio)), 1, new_max_hp)
	unit["max_moves"] = maxf(1.0, CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "moves"))
	unit["moves_left"] = 0.0
	unit["acted_this_turn"] = true
	var eff_str: int = int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "strength")))
	var eff_rng: int = int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "ranged_strength")))
	var kept_promos: Array[Dictionary] = []
	var promo_names: PackedStringArray = PackedStringArray()
	for pr_v: Variant in unit.get("promotions", []):
		var pid: String = str(pr_v)
		var pdef: Dictionary = ruleset.get_promotion(pid)
		var pname: String = str(pdef.get("name", pid.capitalize()))
		var pdesc: String = str(pdef.get("description", ""))
		kept_promos.append({"id": pid, "name": pname, "description": pdesc})
		promo_names.append(pname)
	var old_name: String = str(ruleset.get_unit(old_type).get("name", old_type.capitalize()))
	var next_name: String = str(ruleset.get_unit(next_id).get("name", next_id.capitalize()))
	var promo_note: String = (" (kept ★ %s)" % ", ".join(promo_names)) if not promo_names.is_empty() else ""
	state.record_turn_event(active_nid, "unit", "Upgraded %s → %s%s" % [old_name, next_name, promo_note], Vector2i(int(unit["x"]), int(unit["y"])))
	return CommandProcessor._ok([{
		"type": "unit_upgraded",
		"unit_id": uid,
		"from_type": old_type,
		"to_type": next_id,
		"to_name": next_name,
		"gold_spent": gold_cost,
		"strength": eff_str,
		"ranged_strength": eff_rng,
		"max_moves": float(unit["max_moves"]),
		"max_hp": new_max_hp,
		"promotions": kept_promos,
		"pos": [int(unit["x"]), int(unit["y"])],
	}])


static func _cmd_choose_promotion(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	var pid: String = str(cmd.get("promotion_id", ""))
	if not state.units.has(uid):
		return CommandProcessor._fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return CommandProcessor._fail("Unit does not belong to active nation.")
	var pdef: Dictionary = ruleset.get_promotion(pid)
	if pdef.is_empty():
		return CommandProcessor._fail("Unknown promotion '%s'." % pid)

	var xp_need: int = get_xp_for_next_level(ruleset, int(unit.get("level", 1)))
	if int(unit.get("xp", 0)) < xp_need:
		return CommandProcessor._fail("Need %d XP to promote (have %d)." % [xp_need, int(unit.get("xp", 0))])

	var existing: Array = unit.get("promotions", []) as Array
	if existing.has(pid):
		return CommandProcessor._fail("Unit already has promotion '%s'." % pid)

	var udef: Dictionary = ruleset.get_unit(str(unit["type_id"]))
	if str(udef.get("role", "combat")) == "civilian" or (int(udef.get("strength", 0)) <= 0 and int(udef.get("ranged_strength", 0)) <= 0):
		return CommandProcessor._fail("Civilian units cannot receive combat promotions.")
	var req_err: String = _check_promotion_eligibility(ruleset, unit, pdef)
	if not req_err.is_empty():
		return CommandProcessor._fail(req_err)

	existing.append(pid)
	unit["promotions"] = existing
	unit["level"] = int(unit.get("level", 1)) + 1
	var new_max_hp: int = maxi(10, int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "max_hp"))))
	unit["max_hp"] = new_max_hp
	unit["hp"] = mini(new_max_hp, int(unit["hp"]) + 25)
	unit["max_moves"] = maxf(1.0, CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "moves"))

	return CommandProcessor._ok([{
		"type": "unit_promoted",
		"unit_id": uid,
		"promotion_id": pid,
		"promotion_name": str(ruleset.get_promotion(pid).get("name", pid.capitalize())),
		"level": int(unit["level"]),
		"pos": [int(unit["x"]), int(unit["y"])],
	}])


static func _cmd_set_army_move_target(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	## Sets a multi-turn march waypoint for an entire selected combat stack at once!
	var active_nid: String = state.get_active_nation_id()
	var raw_ids: Array = cmd.get("unit_ids", []) as Array
	var tx: int = int(cmd.get("x", -1))
	var ty: int = int(cmd.get("y", -1))
	var target: Vector2i = Vector2i(tx, ty)
	if not state.is_valid_cell(target):
		return CommandProcessor._fail("Invalid destination.")
	var events: Array[Dictionary] = []
	var moved_any: bool = false
	for uid_v: Variant in raw_ids:
		var uid: String = str(uid_v)
		if not state.units.has(uid):
			continue
		var u: Dictionary = state.units[uid] as Dictionary
		if str(u.get("nation_id", "")) != active_nid:
			continue
		var r1: Dictionary = _cmd_set_unit_move_target(state, ruleset, {"unit_id": uid, "x": tx, "y": ty})
		if bool(r1.get("ok", false)):
			moved_any = true
			events.append_array(r1.get("events", []))
	if not moved_any:
		return CommandProcessor._fail("No units in army could chart path to destination.")
	return CommandProcessor._ok(events)


static func get_xp_for_next_level(ruleset: Ruleset, current_level: int) -> int:
	var step: int = int(ruleset.config.get("xp_per_level", 15))
	return step * maxi(1, current_level)


static func _check_promotion_eligibility(ruleset: Ruleset, unit: Dictionary, pdef: Dictionary) -> String:
	var pid: String = str(pdef.get("id", ""))
	var raw_owned: Variant = unit.get("promotions", [])
	var owned: Array = raw_owned as Array if raw_owned is Array else []
	var req_promo: String = str(pdef.get("requires_promotion", ""))
	if not req_promo.is_empty() and not owned.has(req_promo):
		var req_name: String = str(ruleset.get_promotion(req_promo).get("name", req_promo))
		return "Requires promotion '%s' first." % req_name
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	var u_tags: Array = udef.get("tags", []) as Array
	var u_cls: String = CombatResolver.get_unit_combat_class(ruleset, unit)
	var classes: Array = pdef.get("classes", []) as Array
	if not classes.is_empty():
		var cls_match: bool = classes.has(u_cls) or (classes.has("recon") and (u_tags.has("recon") or str(udef.get("role", "")) == "recon"))
		if not cls_match:
			return "Unit class '%s' is not eligible for '%s'." % [u_cls, pid]
		return ""
	var req_tags: Array = pdef.get("required_tags", []) as Array
	if not req_tags.is_empty():
		var matched: bool = false
		for rt: Variant in req_tags:
			if u_tags.has(str(rt)):
				matched = true
				break
		if not matched:
			return "Unit does not meet tag requirement for '%s'." % pid
	return ""


static func get_available_promotions_for_unit(ruleset: Ruleset, unit: Dictionary) -> Array[Dictionary]:
	## Single source of truth for promotion eligibility across SimulationEngine, HexMapView, GameHUD, and AIController.
	var out: Array[Dictionary] = []
	if ruleset == null or unit.is_empty():
		return out
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	if udef.is_empty():
		return out
	if str(udef.get("role", "combat")) == "civilian" or (int(udef.get("strength", 0)) <= 0 and int(udef.get("ranged_strength", 0)) <= 0):
		return out
	var xp_need: int = get_xp_for_next_level(ruleset, int(unit.get("level", 1)))
	if int(unit.get("xp", 0)) < xp_need:
		return out
	var raw_owned: Variant = unit.get("promotions", [])
	var owned: Array = raw_owned as Array if raw_owned is Array else []
	for pid_var: Variant in ruleset.promotions.keys():
		var pid: String = str(pid_var)
		if owned.has(pid):
			continue
		var pdef: Dictionary = ruleset.get_promotion(pid)
		if pdef.is_empty():
			continue
		if _check_promotion_eligibility(ruleset, unit, pdef).is_empty():
			out.append(pdef)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta: int = int(a.get("tier", 1))
		var tb: int = int(b.get("tier", 1))
		if ta != tb:
			return ta > tb # Surface newly unlocked Tier III/II upgrades cleanly at top!
		return str(a.get("name", "")) < str(b.get("name", ""))
	)
	return out


static func _spawn_trained_unit(state: GameState, ruleset: Ruleset, city: Dictionary, type_id: String) -> Dictionary:
	var udef: Dictionary = ruleset.get_unit(type_id)
	var nid: String = str(city["nation_id"])
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var is_naval: bool = str(udef.get("domain", "land")) == "naval"
	var is_civ: bool = str(udef.get("role", "combat")) == "civilian"
	var spawn_pos: Vector2i = cpos

	if is_naval:
		for n: Vector2i in HexMath.get_neighbors(cpos, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
			var ntdef: Dictionary = ruleset.get_terrain(str(state.get_tile(n)["terrain"]))
			if str(ntdef.get("domain", "land")) == "naval":
				spawn_pos = n
				break
	elif is_civ and not state.get_civilian_units_at(cpos, ruleset, nid).is_empty():
		for n: Vector2i in HexMath.get_neighbors(cpos, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
			var ntdef: Dictionary = ruleset.get_terrain(str(state.get_tile(n)["terrain"]))
			if bool(ntdef.get("passable", true)) and str(ntdef.get("domain", "land")) == "land" and state.get_civilian_units_at(n, ruleset, nid).is_empty() and state.get_enemy_units_at(n, nid).is_empty():
				spawn_pos = n
				break
	elif not is_civ:
		var cap: int = CommandProcessor.get_nation_army_capacity(state, ruleset, nid)
		if state.get_combat_units_at(cpos, ruleset, nid).size() >= cap:
			for n: Vector2i in HexMath.get_neighbors(cpos, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
				var ntdef: Dictionary = ruleset.get_terrain(str(state.get_tile(n)["terrain"]))
				if bool(ntdef.get("passable", true)) and str(ntdef.get("domain", "land")) == "land" and state.get_combat_units_at(n, ruleset, nid).size() < cap and state.get_enemy_units_at(n, nid).is_empty():
					spawn_pos = n
					break

	var bonus_xp: int = 0
	if not is_civ:
		for bid_var: Variant in city.get("buildings", []):
			bonus_xp += AbilitiesDSL.get_new_unit_xp_bonus(ruleset.get_building(str(bid_var)).get("abilities", []))
		bonus_xp += AbilitiesDSL.get_new_unit_xp_bonus(CommandProcessor.collect_nation_abilities(state, ruleset, nid))

	var spawned_u: Dictionary = spawn_unit_instance(state, ruleset, nid, type_id, spawn_pos, bonus_xp)
	if not is_civ:
		var rp: Array = city.get("rally_point", []) as Array
		if rp.size() == 2:
			var rcell: Vector2i = Vector2i(int(rp[0]), int(rp[1]))
			if state.is_valid_cell(rcell) and rcell != spawn_pos:
				spawned_u["move_target"] = [rcell.x, rcell.y]
	return spawned_u


static func _transfer_city_ownership(state: GameState, ruleset: Ruleset, city: Dictionary, new_nid: String) -> void:
	var old_nid: String = str(city["nation_id"])
	var captured_cid: String = str(city.get("id", ""))
	city["nation_id"] = new_nid
	city["current_production"] = {}
	city["production_queue"] = []
	city["production_stored"] = 0
	city["locked_tiles"] = []
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var ctile: Dictionary = state.get_tile(cpos)
	ctile["owner_nation_id"] = new_nid
	ctile["owner_city_id"] = captured_cid
	var rad: int = int(city.get("border_radius", 1))
	for i: int in range(state.tiles.size()):
		var t: Dictionary = state.tiles[i]
		if str(t.get("owner_nation_id", "")) != old_nid:
			continue
		var tc: String = str(t.get("owner_city_id", ""))
		if tc == captured_cid:
			t["owner_nation_id"] = new_nid
			t["owner_city_id"] = captured_cid
		elif tc.is_empty():
			var cell: Vector2i = Vector2i(int(t["x"]), int(t["y"]))
			if HexMath.hex_distance_map(cell, cpos, state.map_width, state.wrap_x, state.map_height, state.wrap_y) <= rad:
				t["owner_nation_id"] = new_nid
				t["owner_city_id"] = captured_cid
	var kept_routes: Array[Dictionary] = []
	for r: Dictionary in state.trade_routes:
		if str(r.get("from_city_id", "")) != captured_cid and str(r.get("to_city_id", "")) != captured_cid:
			kept_routes.append(r)
	state.trade_routes = kept_routes
	CommandProcessor.compute_city_yields(state, ruleset, city)
	CommandProcessor.recompute_visibility(state, ruleset, new_nid)


static func _transfer_cargo(from_unit: Dictionary, to_unit: Dictionary, max_cap: int) -> Dictionary:
	var stolen: Dictionary = {}
	if max_cap <= 0:
		return stolen
	var src_cargo: Dictionary = from_unit.get("cargo", {}) as Dictionary
	var dst_cargo: Dictionary = to_unit.get("cargo", {}) as Dictionary
	var used: int = 0
	for v: Variant in dst_cargo.values():
		used += int(v)
	var free_space: int = maxi(0, max_cap - used)
	for gid_var: Variant in src_cargo.keys():
		if free_space <= 0:
			break
		var gid: String = str(gid_var)
		var amt: int = mini(int(src_cargo[gid]), free_space)
		if amt > 0:
			dst_cargo[gid] = int(dst_cargo.get(gid, 0)) + amt
			stolen[gid] = amt
			free_space -= amt
	to_unit["cargo"] = dst_cargo
	return stolen
