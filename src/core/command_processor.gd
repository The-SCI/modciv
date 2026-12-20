class_name CommandProcessor
extends RefCounted
## Sole state-mutation gateway for Modciv.
## Supports dynamic mod-defined yields, species overrides, city types & city combat,
## diplomacy, unit promotions, empire policies, goods conversion/trading, and data-driven victories.


static func execute(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	if not state.winner_nation_id.is_empty():
		return _fail("Match has already ended.")

	var cmd_type: String = str(cmd.get("type", ""))
	match cmd_type:
		"move_unit":
			return _cmd_move_unit(state, ruleset, cmd)
		"attack_unit":
			return _cmd_attack_unit(state, ruleset, cmd)
		"attack_city":
			return _cmd_attack_city(state, ruleset, cmd)
		"city_bombard":
			return _cmd_city_bombard(state, ruleset, cmd)
		"found_city":
			return _cmd_found_city(state, ruleset, cmd)
		"build_improvement":
			return _cmd_build_improvement(state, ruleset, cmd)
		"set_city_production":
			return _cmd_set_city_production(state, ruleset, cmd)
		"set_research":
			return _cmd_set_research(state, ruleset, cmd)
		"fortify_unit":
			return _cmd_fortify_unit(state, ruleset, cmd)
		"choose_promotion":
			return _cmd_choose_promotion(state, ruleset, cmd)
		"adopt_policy":
			return _cmd_adopt_policy(state, ruleset, cmd)
		"set_diplomacy":
			return _cmd_set_diplomacy(state, ruleset, cmd)
		"trade_goods":
			return _cmd_trade_goods(state, ruleset, cmd)
		"end_turn":
			return _cmd_end_turn(state, ruleset, cmd)
		_:
			return _fail("Unknown command type '%s'." % cmd_type)


# --- Ability & Effective Stat Aggregation (Nation + Species + Policies + Techs + Promotions) ---

static func collect_nation_abilities(state: GameState, ruleset: Ruleset, nation_id: String) -> Array:
	var out: Array = []
	var ndef: Dictionary = ruleset.get_nation(nation_id)
	out.append_array(ndef.get("abilities", []))

	var nation: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	var sp_id: String = str(nation.get("species_id", ndef.get("species_id", "")))
	if not sp_id.is_empty():
		out.append_array(ruleset.get_species(sp_id).get("abilities", []))

	for pid_var: Variant in nation.get("active_policies", []):
		out.append_array(ruleset.get_policy(str(pid_var)).get("abilities", []))

	for tid_var: Variant in nation.get("unlocked_techs", []):
		out.append_array(ruleset.get_tech(str(tid_var)).get("abilities", []))

	return out


static func collect_unit_abilities(state: GameState, ruleset: Ruleset, unit: Dictionary) -> Array:
	var out: Array = []
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	out.append_array(udef.get("abilities", []))
	for pr_var: Variant in unit.get("promotions", []):
		out.append_array(ruleset.get_promotion(str(pr_var)).get("abilities", []))
	out.append_array(collect_nation_abilities(state, ruleset, str(unit.get("nation_id", ""))))
	return out


static func get_effective_unit_stat(state: GameState, ruleset: Ruleset, unit: Dictionary, stat_name: String) -> float:
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	var base: float = float(udef.get(stat_name, 0))
	if stat_name == "max_hp" and base <= 0.0:
		base = 100.0
	var nid: String = str(unit.get("nation_id", ""))
	var nation: Dictionary = state.nations.get(nid, {}) as Dictionary
	var sp_def: Dictionary = ruleset.get_species(str(nation.get("species_id", "")))
	var sp_mods: Dictionary = sp_def.get("base_unit_stat_mods", {}) as Dictionary

	if sp_mods.has(stat_name + "_add"):
		base += float(sp_mods[stat_name + "_add"])
	if sp_mods.has(stat_name + "_pct"):
		base *= maxf(0.1, 1.0 + float(sp_mods[stat_name + "_pct"]) / 100.0)

	var all_ab: Array = collect_unit_abilities(state, ruleset, unit)
	return AbilitiesDSL.evaluate_unit_stat(all_ab, stat_name, base, udef.get("tags", []))


static func get_city_combat_stats(state: GameState, ruleset: Ruleset, city: Dictionary) -> Dictionary:
	var ct: Dictionary = ruleset.get_city_type(str(city.get("city_type_id", "")))
	var nid: String = str(city.get("nation_id", ""))
	var nation: Dictionary = state.nations.get(nid, {}) as Dictionary
	var sp_def: Dictionary = ruleset.get_species(str(nation.get("species_id", "")))
	var sp_city: Dictionary = sp_def.get("city_stat_mods", {}) as Dictionary

	var all_ab: Array = collect_nation_abilities(state, ruleset, nid)
	all_ab.append_array(ct.get("abilities", []))
	for bid_var: Variant in city.get("buildings", []):
		all_ab.append_array(ruleset.get_building(str(bid_var)).get("abilities", []))

	var dsl_bonus: Dictionary = AbilitiesDSL.evaluate_city_combat_bonuses(all_ab)
	var pop: int = int(city.get("population", 1))
	var max_hp: int = maxi(50, int(ct.get("max_hp", 150)) + int(sp_city.get("max_hp_add", 0)) + int(dsl_bonus["hp"]))
	var defense: int = maxi(4, int(ct.get("base_defense", 10)) + pop * int(ct.get("defense_per_pop", 1)) + int(sp_city.get("defense_add", 0)) + int(dsl_bonus["defense"]))
	var ranged: int = maxi(0, int(ct.get("ranged_strength", 10)) + int(sp_city.get("ranged_add", 0)) + int(dsl_bonus["ranged"]))
	var atk_range: int = maxi(1, int(ct.get("attack_range", 2)))
	return {
		"max_hp": max_hp,
		"defense": defense,
		"ranged_strength": ranged,
		"attack_range": atk_range,
	}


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
		"acted_this_turn": false,
		"cargo": {},
	}
	var eff_hp: int = maxi(10, int(round(get_effective_unit_stat(state, ruleset, unit, "max_hp"))))
	var eff_moves: float = maxf(1.0, get_effective_unit_stat(state, ruleset, unit, "moves"))
	unit["hp"] = eff_hp
	unit["max_hp"] = eff_hp
	unit["moves_left"] = eff_moves
	unit["max_moves"] = eff_moves
	state.units[uid] = unit
	return unit


# --- Commands ---

static func _cmd_move_unit(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return _fail("Unit '%s' does not exist." % uid)
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return _fail("Unit does not belong to active nation.")

	var target: Vector2i = Vector2i(int(cmd.get("x", -1)), int(cmd.get("y", -1)))
	if not state.is_valid_cell(target):
		return _fail("Target tile out of bounds.")

	var reachable: Dictionary = HexPathfinder.get_reachable_tiles(state, ruleset, unit)
	if not reachable.has(target):
		return _fail("Target tile is not reachable this turn.")

	var info: Dictionary = reachable[target] as Dictionary
	var from_pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	unit["x"] = target.x
	unit["y"] = target.y
	unit["moves_left"] = maxf(0.0, float(unit["moves_left"]) - float(info["cost"]))
	unit["fortified"] = false

	var events: Array[Dictionary] = [{
		"type": "unit_moved",
		"unit_id": uid,
		"from": [from_pos.x, from_pos.y],
		"to": [target.x, target.y],
	}]

	recompute_visibility(state, ruleset, active_nid)
	return _ok(events)


static func _cmd_attack_unit(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var atk_id: String = str(cmd.get("attacker_id", ""))
	var def_id: String = str(cmd.get("defender_id", ""))
	if not state.units.has(atk_id) or not state.units.has(def_id):
		return _fail("Attacker or defender does not exist.")
	var atk: Dictionary = state.units[atk_id] as Dictionary
	var def: Dictionary = state.units[def_id] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	var def_nid: String = str(def["nation_id"])
	if str(atk["nation_id"]) != active_nid:
		return _fail("Attacker does not belong to active nation.")
	if def_nid == active_nid or state.are_allied(active_nid, def_nid):
		return _fail("Cannot attack friendly or allied unit.")
	if float(atk["moves_left"]) <= 0.001 or bool(atk.get("acted_this_turn", false)):
		return _fail("Attacker cannot act again this turn.")

	var atk_def: Dictionary = ruleset.get_unit(str(atk["type_id"]))
	var def_def: Dictionary = ruleset.get_unit(str(def["type_id"]))
	var atk_pos: Vector2i = Vector2i(int(atk["x"]), int(atk["y"]))
	var def_pos: Vector2i = Vector2i(int(def["x"]), int(def["y"]))
	var dist: int = HexMath.hex_distance_map(atk_pos, def_pos, state.map_width, state.wrap_x)

	var atk_range: int = maxi(1, int(round(get_effective_unit_stat(state, ruleset, atk, "range"))))
	var eff_ranged_base: float = get_effective_unit_stat(state, ruleset, atk, "ranged_strength")
	var eff_melee_base: float = get_effective_unit_stat(state, ruleset, atk, "strength")
	var is_ranged: bool = eff_ranged_base > 0.0 and dist > 1
	if dist > atk_range or dist == 0:
		return _fail("Target is out of attack range.")
	if eff_melee_base <= 0.0 and eff_ranged_base <= 0.0:
		return _fail("Civilian units cannot attack.")

	var atk_all_abilities: Array = collect_unit_abilities(state, ruleset, atk)
	var def_all_abilities: Array = collect_unit_abilities(state, ruleset, def)
	var events: Array[Dictionary] = []

	# Auto-declare war on attack unless attacker has hidden_nationality (e.g. Privateer!)
	if not state.are_at_war(active_nid, def_nid) and not AbilitiesDSL.has_flag(atk_all_abilities, "hidden_nationality"):
		state.set_relation(active_nid, def_nid, "war")
		events.append({"type": "diplomacy_changed", "a": active_nid, "b": def_nid, "status": "war"})

	var def_tile: Dictionary = state.get_tile(def_pos)
	var atk_tile: Dictionary = state.get_tile(atk_pos)
	var atk_ctx: Dictionary = {
		"is_attacking": true,
		"is_defending": false,
		"vs_city": false,
		"target_tags": def_def.get("tags", []),
		"target_domain": str(def_def.get("domain", "land")),
		"terrain": str(atk_tile.get("terrain", "")),
		"feature": str(atk_tile.get("feature", "")),
		"species": str((state.nations[active_nid] as Dictionary).get("species_id", "")),
	}
	var def_ctx: Dictionary = {
		"is_attacking": false,
		"is_defending": true,
		"vs_city": false,
		"target_tags": atk_def.get("tags", []),
		"target_domain": str(atk_def.get("domain", "land")),
		"terrain": str(def_tile.get("terrain", "")),
		"feature": str(def_tile.get("feature", "")),
		"species": str((state.nations[def_nid] as Dictionary).get("species_id", "")),
	}

	var base_atk: float = eff_ranged_base if is_ranged else eff_melee_base
	var def_melee_base: float = get_effective_unit_stat(state, ruleset, def, "strength")
	var base_def: float = maxf(2.0, def_melee_base)

	var atk_bonus_pct: int = AbilitiesDSL.evaluate_combat_bonus_pct(atk_all_abilities, atk_ctx)
	var def_bonus_pct: int = AbilitiesDSL.evaluate_combat_bonus_pct(def_all_abilities, def_ctx)

	var terrain_def_bonus: int = int(ruleset.get_terrain(str(def_tile.get("terrain", ""))).get("defense_bonus", 0))
	var feat_id: String = str(def_tile.get("feature", ""))
	if not feat_id.is_empty():
		terrain_def_bonus += int(ruleset.get_feature(feat_id).get("defense_bonus", 0))
	if bool(def.get("fortified", false)):
		terrain_def_bonus += int(ruleset.config.get("fortify_defense_bonus", 25))
	def_bonus_pct += terrain_def_bonus

	var atk_hp_factor: float = 0.5 + 0.5 * (float(atk["hp"]) / float(maxi(1, int(atk["max_hp"]))))
	var def_hp_factor: float = 0.5 + 0.5 * (float(def["hp"]) / float(maxi(1, int(def["max_hp"]))))

	var eff_atk: float = base_atk * (1.0 + float(atk_bonus_pct) / 100.0) * atk_hp_factor
	var eff_def: float = base_def * (1.0 + float(def_bonus_pct) / 100.0) * def_hp_factor

	var ratio: float = eff_atk / maxf(1.0, eff_def)
	var dmg_to_def: int = clampi(int(round(30.0 * pow(ratio, 0.85))), 8, int(def["max_hp"]))
	var dmg_to_atk: int = 0
	if not is_ranged and def_melee_base > 0.0:
		dmg_to_atk = clampi(int(round(26.0 * pow(1.0 / maxf(0.2, ratio), 0.85))), 5, int(atk["max_hp"]))

	if def_melee_base <= 0.0:
		dmg_to_def = int(def["hp"])
		dmg_to_atk = 0

	def["hp"] = maxi(0, int(def["hp"]) - dmg_to_def)
	if int(def["hp"]) > 0 or not is_ranged:
		atk["hp"] = maxi(0, int(atk["hp"]) - dmg_to_atk)
	atk["moves_left"] = 0.0
	atk["acted_this_turn"] = true
	atk["fortified"] = false
	atk["xp"] = int(atk.get("xp", 0)) + 5
	def["xp"] = int(def.get("xp", 0)) + 3

	events.append({
		"type": "combat_resolved",
		"attacker_id": atk_id,
		"defender_id": def_id,
		"dmg_to_defender": dmg_to_def,
		"dmg_to_attacker": dmg_to_atk,
		"is_ranged": is_ranged,
		"atk_bonus_pct": atk_bonus_pct,
		"def_bonus_pct": def_bonus_pct,
	})

	if int(def["hp"]) <= 0:
		var win_effects: Dictionary = AbilitiesDSL.evaluate_on_win_effects(atk_all_abilities)
		if bool(win_effects.get("steal_cargo", false)):
			var cap: int = int(round(get_effective_unit_stat(state, ruleset, atk, "cargo_capacity")))
			var stolen: Dictionary = _transfer_cargo(def, atk, cap)
			if not stolen.is_empty():
				events.append({"type": "cargo_stolen", "unit_id": atk_id, "cargo": stolen})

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
				events.append({"type": "yield_gained", "nation_id": active_nid, "yield": yk, "amount": yamt})

		state.units.erase(def_id)
		events.append({"type": "unit_destroyed", "unit_id": def_id})

		# Advance melee victor if tile has no remaining enemy unit or enemy city
		if not is_ranged and int(atk["hp"]) > 0 and state.get_enemy_units_at(def_pos, active_nid).is_empty():
			var c_at: Dictionary = state.get_city_at(def_pos)
			if c_at.is_empty() or str(c_at["nation_id"]) == active_nid:
				if HexPathfinder.get_step_cost(state, ruleset, atk, def_pos) > 0.0:
					atk["x"] = def_pos.x
					atk["y"] = def_pos.y

	if int(atk["hp"]) <= 0:
		state.units.erase(atk_id)
		events.append({"type": "unit_destroyed", "unit_id": atk_id})

	recompute_visibility(state, ruleset, active_nid)
	_check_victory(state, ruleset, events)
	return _ok(events)


static func _cmd_attack_city(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var atk_id: String = str(cmd.get("attacker_id", ""))
	var cid: String = str(cmd.get("city_id", ""))
	if not state.units.has(atk_id) or not state.cities.has(cid):
		return _fail("Attacker or city does not exist.")
	var atk: Dictionary = state.units[atk_id] as Dictionary
	var city: Dictionary = state.cities[cid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	var city_nid: String = str(city["nation_id"])

	if str(atk["nation_id"]) != active_nid:
		return _fail("Unit does not belong to active nation.")
	if city_nid == active_nid or state.are_allied(active_nid, city_nid):
		return _fail("Cannot attack friendly or allied city.")
	if float(atk["moves_left"]) <= 0.001 or bool(atk.get("acted_this_turn", false)):
		return _fail("Unit cannot act again this turn.")

	var atk_pos: Vector2i = Vector2i(int(atk["x"]), int(atk["y"]))
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var dist: int = HexMath.hex_distance_map(atk_pos, cpos, state.map_width, state.wrap_x)
	var atk_range: int = maxi(1, int(round(get_effective_unit_stat(state, ruleset, atk, "range"))))
	var eff_ranged: float = get_effective_unit_stat(state, ruleset, atk, "ranged_strength")
	var eff_melee: float = get_effective_unit_stat(state, ruleset, atk, "strength")
	var is_ranged: bool = eff_ranged > 0.0 and dist > 1

	if dist > atk_range or dist == 0:
		return _fail("City is out of attack range.")
	if eff_melee <= 0.0 and eff_ranged <= 0.0:
		return _fail("Civilian units cannot assault cities.")

	var events: Array[Dictionary] = []
	var atk_all_ab: Array = collect_unit_abilities(state, ruleset, atk)
	if not state.are_at_war(active_nid, city_nid):
		state.set_relation(active_nid, city_nid, "war")
		events.append({"type": "diplomacy_changed", "a": active_nid, "b": city_nid, "status": "war"})

	var cstats: Dictionary = get_city_combat_stats(state, ruleset, city)
	var atk_ctx: Dictionary = {
		"is_attacking": true,
		"is_defending": false,
		"vs_city": true,
		"terrain": str(state.get_tile(cpos).get("terrain", "")),
		"feature": str(state.get_tile(cpos).get("feature", "")),
	}
	var atk_bonus_pct: int = AbilitiesDSL.evaluate_combat_bonus_pct(atk_all_ab, atk_ctx)
	var atk_hp_factor: float = 0.5 + 0.5 * (float(atk["hp"]) / float(maxi(1, int(atk["max_hp"]))))
	var eff_atk: float = (eff_ranged if is_ranged else eff_melee) * (1.0 + float(atk_bonus_pct) / 100.0) * atk_hp_factor
	var eff_def: float = maxf(4.0, float(cstats["defense"]))

	var ratio: float = eff_atk / eff_def
	var dmg_to_city: int = clampi(int(round(32.0 * pow(ratio, 0.9))), 6, int(cstats["max_hp"]))
	var dmg_to_atk: int = 0 if is_ranged else clampi(int(round(24.0 * pow(1.0 / maxf(0.25, ratio), 0.85))), 4, int(atk["max_hp"]))

	city["hp"] = maxi(0, int(city["hp"]) - dmg_to_city)
	if not is_ranged:
		atk["hp"] = maxi(0, int(atk["hp"]) - dmg_to_atk)
	atk["moves_left"] = 0.0
	atk["acted_this_turn"] = true
	atk["fortified"] = false
	atk["xp"] = int(atk.get("xp", 0)) + 5

	events.append({
		"type": "city_combat_resolved",
		"attacker_id": atk_id,
		"city_id": cid,
		"dmg_to_city": dmg_to_city,
		"dmg_to_attacker": dmg_to_atk,
		"city_hp_remaining": int(city["hp"]),
	})

	if int(city["hp"]) <= 0 and not is_ranged and int(atk["hp"]) > 0:
		# Clear any enemy garrison on capture
		for eu: Dictionary in state.get_enemy_units_at(cpos, active_nid):
			state.units.erase(str(eu["id"]))
			events.append({"type": "unit_destroyed", "unit_id": str(eu["id"])})
		_transfer_city_ownership(state, ruleset, city, active_nid)
		city["hp"] = maxi(25, int(cstats["max_hp"]) / 2)
		atk["x"] = cpos.x
		atk["y"] = cpos.y
		events.append({
			"type": "city_captured",
			"city_id": cid,
			"old_nation_id": city_nid,
			"new_nation_id": active_nid,
		})
	elif int(city["hp"]) <= 0 and is_ranged:
		# Ranged units reduce cities to 1 HP; a melee unit must enter to capture
		city["hp"] = 1

	if int(atk["hp"]) <= 0:
		state.units.erase(atk_id)
		events.append({"type": "unit_destroyed", "unit_id": atk_id})

	recompute_visibility(state, ruleset, active_nid)
	_check_victory(state, ruleset, events)
	return _ok(events)


static func _cmd_city_bombard(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var def_id: String = str(cmd.get("defender_id", ""))
	if not state.cities.has(cid) or not state.units.has(def_id):
		return _fail("City or target unit does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	var def: Dictionary = state.units[def_id] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(city["nation_id"]) != active_nid:
		return _fail("City does not belong to active nation.")
	if bool(city.get("attacked_this_turn", false)):
		return _fail("City has already bombarded this turn.")
	var def_nid: String = str(def["nation_id"])
	if def_nid == active_nid or state.are_allied(active_nid, def_nid):
		return _fail("Cannot bombard friendly or allied unit.")

	var cstats: Dictionary = get_city_combat_stats(state, ruleset, city)
	if int(cstats["ranged_strength"]) <= 0:
		return _fail("This city type cannot perform ranged bombardment.")

	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var dpos: Vector2i = Vector2i(int(def["x"]), int(def["y"]))
	if HexMath.hex_distance_map(cpos, dpos, state.map_width, state.wrap_x) > int(cstats["attack_range"]):
		return _fail("Target is out of city bombardment range.")

	var events: Array[Dictionary] = []
	if not state.are_at_war(active_nid, def_nid):
		state.set_relation(active_nid, def_nid, "war")
		events.append({"type": "diplomacy_changed", "a": active_nid, "b": def_nid, "status": "war"})

	var eff_def: float = maxf(2.0, get_effective_unit_stat(state, ruleset, def, "strength"))
	var ratio: float = float(cstats["ranged_strength"]) / eff_def
	var dmg: int = clampi(int(round(26.0 * pow(ratio, 0.85))), 6, int(def["max_hp"]))
	def["hp"] = maxi(0, int(def["hp"]) - dmg)
	city["attacked_this_turn"] = true

	events.append({
		"type": "city_bombarded",
		"city_id": cid,
		"defender_id": def_id,
		"damage": dmg,
	})
	if int(def["hp"]) <= 0:
		state.units.erase(def_id)
		events.append({"type": "unit_destroyed", "unit_id": def_id})

	_check_victory(state, ruleset, events)
	return _ok(events)


static func _cmd_found_city(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return _fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return _fail("Unit does not belong to active nation.")

	var all_ab: Array = collect_unit_abilities(state, ruleset, unit)
	if not AbilitiesDSL.has_flag(all_ab, "can_found_city"):
		return _fail("This unit cannot found a settlement.")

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
		return _fail("Cannot settle on '%s'." % str(tdef.get("name", tid)))

	var city_type_id: String = str(cmd.get("city_type_id", ruleset.get_default_city_type_id(sp_def)))
	var ct: Dictionary = ruleset.get_city_type(city_type_id)
	var min_dist: int = int(ct.get("min_distance", ruleset.config.get("min_city_distance", 3)))
	for existing_var: Variant in state.cities.values():
		var existing: Dictionary = existing_var as Dictionary
		var epos: Vector2i = Vector2i(int(existing["x"]), int(existing["y"]))
		if HexMath.hex_distance_map(pos, epos, state.map_width, state.wrap_x) < min_dist:
			return _fail("Too close to another settlement (minimum distance %d)." % min_dist)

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
		"goods": {},
	}
	var cstats: Dictionary = get_city_combat_stats(state, ruleset, city)
	city["hp"] = int(cstats["max_hp"])
	city["max_hp"] = int(cstats["max_hp"])

	state.cities[cid] = city
	tile["city_id"] = cid
	tile["feature"] = ""

	for claim_cell: Vector2i in HexMath.get_spiral(pos, border_radius, state.map_width, state.map_height, state.wrap_x):
		var ct_tile: Dictionary = state.get_tile(claim_cell)
		if str(ct_tile.get("owner_nation_id", "")).is_empty():
			ct_tile["owner_nation_id"] = active_nid

	state.units.erase(uid)
	recompute_visibility(state, ruleset, active_nid)

	return _ok([{
		"type": "city_founded",
		"city_id": cid,
		"nation_id": active_nid,
		"name": city_name,
		"city_type_id": city_type_id,
		"pos": [pos.x, pos.y],
	}])


static func _cmd_build_improvement(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	var imp_id: String = str(cmd.get("improvement_id", ""))
	if not state.units.has(uid):
		return _fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return _fail("Unit does not belong to active nation.")
	if float(unit["moves_left"]) <= 0.001:
		return _fail("Unit has no movement points remaining.")

	if not AbilitiesDSL.has_flag(collect_unit_abilities(state, ruleset, unit), "can_build_improvements"):
		return _fail("Unit cannot build tile improvements.")

	var imp_def: Dictionary = ruleset.get_improvement(imp_id)
	if imp_def.is_empty():
		return _fail("Unknown improvement '%s'." % imp_id)

	var req_tech: String = str(imp_def.get("required_tech", ""))
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	if not req_tech.is_empty() and not (nation.get("unlocked_techs", []) as Array).has(req_tech):
		return _fail("Requires technology '%s'." % req_tech)

	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var tile: Dictionary = state.get_tile(pos)
	if not str(tile.get("city_id", "")).is_empty():
		return _fail("Cannot build improvement directly on a settlement tile.")
	var vt: Array = imp_def.get("valid_terrains", []) as Array
	if not vt.is_empty() and not vt.has(str(tile["terrain"])):
		return _fail("Invalid terrain for '%s'." % imp_id)
	var vf: Array = imp_def.get("valid_features", []) as Array
	if not vf.is_empty() and not vf.has(str(tile["feature"])):
		return _fail("Invalid feature for '%s'." % imp_id)

	tile["improvement"] = imp_id
	unit["moves_left"] = 0.0
	unit["acted_this_turn"] = true
	return _ok([{
		"type": "improvement_built",
		"improvement_id": imp_id,
		"pos": [pos.x, pos.y],
		"nation_id": active_nid,
	}])


static func _cmd_set_city_production(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var item_type: String = str(cmd.get("item_type", ""))
	var item_id: String = str(cmd.get("item_id", ""))
	if not state.cities.has(cid):
		return _fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(city["nation_id"]) != active_nid:
		return _fail("City does not belong to active nation.")

	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array

	if item_type == "unit":
		var udef: Dictionary = ruleset.get_unit(item_id)
		if udef.is_empty():
			return _fail("Unknown unit '%s'." % item_id)
		var req_tech: String = str(udef.get("required_tech", ""))
		if not req_tech.is_empty() and not unlocked.has(req_tech):
			return _fail("Technology '%s' required to train '%s'." % [req_tech, item_id])
		if str(udef.get("domain", "land")) == "naval" and not _is_city_coastal(state, ruleset, city):
			return _fail("Naval units require a coastal settlement.")
	elif item_type == "building":
		var bdef: Dictionary = ruleset.get_building(item_id)
		if bdef.is_empty() or not bool(bdef.get("buildable", true)):
			return _fail("Building '%s' is not buildable." % item_id)
		if (city.get("buildings", []) as Array).has(item_id):
			return _fail("Settlement already has '%s'." % item_id)
		var req_tech: String = str(bdef.get("required_tech", ""))
		if not req_tech.is_empty() and not unlocked.has(req_tech):
			return _fail("Technology '%s' required to build '%s'." % [req_tech, item_id])
	else:
		return _fail("item_type must be 'unit' or 'building'.")

	city["current_production"] = {"item_type": item_type, "item_id": item_id}
	return _ok([{
		"type": "production_changed",
		"city_id": cid,
		"item_type": item_type,
		"item_id": item_id,
	}])


static func _cmd_set_research(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var tech_id: String = str(cmd.get("tech_id", ""))
	var tdef: Dictionary = ruleset.get_tech(tech_id)
	if tdef.is_empty():
		return _fail("Unknown technology '%s'." % tech_id)

	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	if unlocked.has(tech_id):
		return _fail("Technology already researched.")
	for pre_var: Variant in tdef.get("prerequisites", []):
		if not unlocked.has(str(pre_var)):
			return _fail("Missing prerequisite '%s'." % str(pre_var))

	nation["current_tech_id"] = tech_id
	return _ok([{"type": "research_changed", "nation_id": active_nid, "tech_id": tech_id}])


static func _cmd_fortify_unit(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return _fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	if str(unit["nation_id"]) != state.get_active_nation_id():
		return _fail("Unit does not belong to active nation.")
	unit["fortified"] = true
	unit["moves_left"] = 0.0
	unit["acted_this_turn"] = true
	return _ok([{"type": "unit_fortified", "unit_id": uid}])


static func _cmd_choose_promotion(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	var pid: String = str(cmd.get("promotion_id", ""))
	if not state.units.has(uid):
		return _fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return _fail("Unit does not belong to active nation.")
	var pdef: Dictionary = ruleset.get_promotion(pid)
	if pdef.is_empty():
		return _fail("Unknown promotion '%s'." % pid)

	var xp_need: int = get_xp_for_next_level(ruleset, int(unit.get("level", 1)))
	if int(unit.get("xp", 0)) < xp_need:
		return _fail("Need %d XP to promote (have %d)." % [xp_need, int(unit.get("xp", 0))])

	var existing: Array = unit.get("promotions", []) as Array
	if existing.has(pid):
		return _fail("Unit already has promotion '%s'." % pid)

	var udef: Dictionary = ruleset.get_unit(str(unit["type_id"]))
	var req_tags: Array = pdef.get("required_tags", []) as Array
	if not req_tags.is_empty():
		var u_tags: Array = udef.get("tags", []) as Array
		var matched: bool = false
		for rt: Variant in req_tags:
			if u_tags.has(str(rt)):
				matched = true
				break
		if not matched:
			return _fail("Unit does not meet tag requirement for '%s'." % pid)

	existing.append(pid)
	unit["promotions"] = existing
	unit["level"] = int(unit.get("level", 1)) + 1
	var new_max_hp: int = maxi(10, int(round(get_effective_unit_stat(state, ruleset, unit, "max_hp"))))
	unit["max_hp"] = new_max_hp
	unit["hp"] = mini(new_max_hp, int(unit["hp"]) + 25)
	unit["max_moves"] = maxf(1.0, get_effective_unit_stat(state, ruleset, unit, "moves"))

	return _ok([{
		"type": "unit_promoted",
		"unit_id": uid,
		"promotion_id": pid,
		"level": int(unit["level"]),
	}])


static func _cmd_adopt_policy(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var pid: String = str(cmd.get("policy_id", ""))
	var pdef: Dictionary = ruleset.get_policy(pid)
	if pdef.is_empty():
		return _fail("Unknown policy '%s'." % pid)

	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var active_policies: Array = nation.get("active_policies", []) as Array
	if active_policies.has(pid):
		return _fail("Policy '%s' already adopted." % pid)

	for pre: Variant in pdef.get("prerequisites", []):
		if not active_policies.has(str(pre)):
			return _fail("Requires policy '%s' first." % str(pre))

	var cost: int = int(pdef.get("cost", 20))
	if int(nation.get("policy_points", 0)) < cost:
		return _fail("Need %d policy points (have %d)." % [cost, int(nation.get("policy_points", 0))])

	nation["policy_points"] = int(nation["policy_points"]) - cost
	active_policies.append(pid)
	nation["active_policies"] = active_policies
	return _ok([{
		"type": "policy_adopted",
		"nation_id": active_nid,
		"policy_id": pid,
	}])


static func _cmd_set_diplomacy(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var target_nid: String = str(cmd.get("target_nation_id", ""))
	var status: String = str(cmd.get("status", "peace"))
	if not state.nations.has(target_nid) or target_nid == active_nid:
		return _fail("Invalid diplomacy target.")
	if not (status in ["peace", "war", "alliance"]):
		return _fail("Diplomacy status must be peace, war, or alliance.")
	state.set_relation(active_nid, target_nid, status)
	return _ok([{
		"type": "diplomacy_changed",
		"a": active_nid,
		"b": target_nid,
		"status": status,
	}])


static func _cmd_trade_goods(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	if not ruleset.is_mechanic_enabled("home_market", collect_nation_abilities(state, ruleset, active_nid)):
		return _fail("Home market trading is not enabled in the active ruleset.")

	var cid: String = str(cmd.get("city_id", ""))
	var good_id: String = str(cmd.get("good_id", ""))
	var amount: int = maxi(1, int(cmd.get("amount", 1)))
	var action: String = str(cmd.get("action", "sell"))

	if not state.cities.has(cid):
		return _fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city["nation_id"]) != active_nid:
		return _fail("City does not belong to active nation.")
	var gdef: Dictionary = ruleset.get_good(good_id)
	if gdef.is_empty():
		return _fail("Unknown good '%s'." % good_id)

	var stock: Dictionary = city.get("goods", {}) as Dictionary
	var current_qty: int = int(stock.get(good_id, 0))
	var currency_id: String = ruleset.get_yield_id_for_role("currency", "gold")

	if action == "sell":
		if current_qty < amount:
			return _fail("Insufficient '%s' in settlement stockpile." % good_id)
		var revenue: int = amount * int(gdef.get("base_sell_price", 2))
		stock[good_id] = current_qty - amount
		city["goods"] = stock
		nation["treasury"] = int(nation["treasury"]) + revenue
		var sp: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
		sp[currency_id] = int(nation["treasury"])
		nation["yield_stockpiles"] = sp
		return _ok([{
			"type": "goods_traded",
			"nation_id": active_nid,
			"city_id": cid,
			"good_id": good_id,
			"action": "sell",
			"amount": amount,
			"gold_delta": revenue,
		}])
	elif action == "buy":
		var cost: int = amount * int(gdef.get("base_buy_price", 4))
		if int(nation["treasury"]) < cost:
			return _fail("Insufficient treasury (need %d)." % cost)
		nation["treasury"] = int(nation["treasury"]) - cost
		var sp: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
		sp[currency_id] = int(nation["treasury"])
		nation["yield_stockpiles"] = sp
		stock[good_id] = current_qty + amount
		city["goods"] = stock
		return _ok([{
			"type": "goods_traded",
			"nation_id": active_nid,
			"city_id": cid,
			"good_id": good_id,
			"action": "buy",
			"amount": amount,
			"gold_delta": -cost,
		}])
	return _fail("Invalid trade action '%s'." % action)


static func _cmd_end_turn(state: GameState, ruleset: Ruleset, _cmd: Dictionary) -> Dictionary:
	var events: Array[Dictionary] = []
	var finished_nid: String = state.get_active_nation_id()
	events.append({"type": "turn_ended", "nation_id": finished_nid, "turn": state.turn})

	var count: int = state.nation_order.size()
	if count == 0:
		return _fail("No nations in game.")

	var steps: int = 0
	while steps < count:
		state.active_nation_index += 1
		if state.active_nation_index >= count:
			state.active_nation_index = 0
			state.turn += 1
		var next_nid: String = state.get_active_nation_id()
		var next_n: Dictionary = state.nations[next_nid] as Dictionary
		if not bool(next_n.get("eliminated", false)):
			break
		steps += 1

	var curr_nid: String = state.get_active_nation_id()
	_process_nation_turn_start(state, ruleset, curr_nid, events)
	recompute_visibility(state, ruleset, curr_nid)
	_check_victory(state, ruleset, events)
	return _ok(events)


static func _process_nation_turn_start(state: GameState, ruleset: Ruleset, nation_id: String, events: Array[Dictionary]) -> void:
	var nation: Dictionary = state.nations[nation_id] as Dictionary
	var sp_def: Dictionary = ruleset.get_species(str(nation.get("species_id", "")))
	var nation_ab: Array = collect_nation_abilities(state, ruleset, nation_id)

	var growth_yid: String = str(sp_def.get("growth_yield_id", ""))
	if growth_yid.is_empty():
		growth_yid = ruleset.get_yield_id_for_role("growth", "food")
	var prod_yid: String = ruleset.get_yield_id_for_role("production", "production")
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	var sci_yid: String = ruleset.get_yield_id_for_role("research", "science")
	var exp_yid: String = ruleset.get_yield_id_for_role("expansion", "culture")

	var empire_totals: Dictionary = ruleset.make_zero_yields()

	# 1. Process cities
	for city: Dictionary in state.get_nation_cities(nation_id):
		var cyields: Dictionary = compute_city_yields(state, ruleset, city)
		for yk: String in ruleset.get_yield_ids():
			empire_totals[yk] = int(empire_totals.get(yk, 0)) + int(cyields.get(yk, 0))

		# Heal damaged city slightly each turn & reset bombard flag
		var cstats: Dictionary = get_city_combat_stats(state, ruleset, city)
		city["max_hp"] = int(cstats["max_hp"])
		city["hp"] = mini(int(city["max_hp"]), int(city["hp"]) + 10)
		city["attacked_this_turn"] = false

		# Population growth using dynamic growth_yid (supports species overrides like Energy/Mana!)
		var pop: int = int(city["population"])
		var upkeep_per_pop: int = 1
		var sp_upkeep: Dictionary = sp_def.get("pop_upkeep", {}) as Dictionary
		if sp_upkeep.has(growth_yid):
			upkeep_per_pop = int(sp_upkeep[growth_yid])
		elif not ruleset.get_yield(growth_yid).is_empty():
			upkeep_per_pop = int(ruleset.get_yield(growth_yid).get("upkeep_per_pop", 1))

		var net_growth: int = int(cyields.get(growth_yid, 0)) - pop * upkeep_per_pop
		city["food_stored"] = maxi(0, int(city["food_stored"]) + net_growth)
		var growth_need: int = food_needed_for_growth(ruleset, pop)
		if int(city["food_stored"]) >= growth_need:
			city["food_stored"] = int(city["food_stored"]) - growth_need
			city["population"] = pop + 1
			events.append({"type": "city_grew", "city_id": str(city["id"]), "population": int(city["population"])})

		# Border expansion via dynamic expansion yield
		city["culture_stored"] = int(city.get("culture_stored", 0)) + maxi(0, int(cyields.get(exp_yid, 0)))
		var ct: Dictionary = ruleset.get_city_type(str(city.get("city_type_id", "")))
		var border_rad: int = int(city.get("border_radius", 1))
		var max_rad: int = int(ct.get("max_work_radius", ruleset.config.get("max_city_work_radius", 2)))
		if border_rad < max_rad and int(city["culture_stored"]) >= 25 * border_rad:
			city["border_radius"] = border_rad + 1
			var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
			for cell: Vector2i in HexMath.get_spiral(cpos, border_rad + 1, state.map_width, state.map_height, state.wrap_x):
				var t: Dictionary = state.get_tile(cell)
				if str(t.get("owner_nation_id", "")).is_empty():
					t["owner_nation_id"] = nation_id
			events.append({"type": "borders_expanded", "city_id": str(city["id"]), "radius": border_rad + 1})

		_tick_city_goods(state, ruleset, city, events)

		# Production progress (with build_cost_mod DSL support!)
		var prod_order: Dictionary = city.get("current_production", {}) as Dictionary
		if not prod_order.is_empty():
			city["production_stored"] = int(city["production_stored"]) + maxi(1, int(cyields.get(prod_yid, 1)))
			var item_type: String = str(prod_order.get("item_type", ""))
			var item_id: String = str(prod_order.get("item_id", ""))
			var raw_cost: int = int(ruleset.get_unit(item_id).get("cost", 40)) if item_type == "unit" else int(ruleset.get_building(item_id).get("cost", 50))
			var cost_pct: int = AbilitiesDSL.evaluate_build_cost_pct(nation_ab, item_type)
			var final_cost: int = maxi(5, int(round(float(raw_cost) * maxf(0.25, 1.0 + float(cost_pct) / 100.0))))

			if int(city["production_stored"]) >= final_cost:
				city["production_stored"] = int(city["production_stored"]) - final_cost
				city["current_production"] = {}
				if item_type == "building":
					var blist: Array = city.get("buildings", []) as Array
					if not blist.has(item_id):
						blist.append(item_id)
					city["buildings"] = blist
					var updated_stats: Dictionary = get_city_combat_stats(state, ruleset, city)
					city["max_hp"] = int(updated_stats["max_hp"])
					city["hp"] = mini(int(city["max_hp"]), int(city["hp"]) + 25)
					events.append({"type": "building_completed", "city_id": str(city["id"]), "building_id": item_id})
				elif item_type == "unit":
					var u_spawn: Dictionary = _spawn_trained_unit(state, ruleset, city, item_id)
					events.append({"type": "unit_trained", "city_id": str(city["id"]), "unit_id": str(u_spawn["id"]), "type_id": item_id})

	# 2. Update empire treasury, custom yield stockpiles, policy points, and research
	var stockpiles: Dictionary = nation.get("yield_stockpiles", ruleset.make_zero_yields()) as Dictionary
	for yk: String in ruleset.get_yield_ids():
		stockpiles[yk] = maxi(0, int(stockpiles.get(yk, 0)) + int(empire_totals.get(yk, 0)))
	nation["treasury"] = maxi(0, int(nation["treasury"]) + int(empire_totals.get(curr_yid, 0)))
	stockpiles[curr_yid] = int(nation["treasury"])
	nation["yield_stockpiles"] = stockpiles
	nation["policy_points"] = int(nation.get("policy_points", 0)) + maxi(0, int(empire_totals.get(exp_yid, 0)))

	var curr_tech: String = str(nation.get("current_tech_id", ""))
	if not curr_tech.is_empty() and ruleset.technologies.has(curr_tech):
		var tdef: Dictionary = ruleset.get_tech(curr_tech)
		nation["science_progress"] = int(nation.get("science_progress", 0)) + maxi(1, int(empire_totals.get(sci_yid, 1)))
		var tcost: int = int(tdef.get("cost", 30))
		if int(nation["science_progress"]) >= tcost:
			nation["science_progress"] = int(nation["science_progress"]) - tcost
			var unlocked: Array = nation.get("unlocked_techs", []) as Array
			if not unlocked.has(curr_tech):
				unlocked.append(curr_tech)
			nation["unlocked_techs"] = unlocked
			nation["current_tech_id"] = ""
			var new_era: String = str(tdef.get("era", nation.get("era_id", "ancient")))
			if ruleset.get_era_order(new_era) > ruleset.get_era_order(str(nation.get("era_id", "ancient"))):
				nation["era_id"] = new_era
			events.append({"type": "tech_completed", "nation_id": nation_id, "tech_id": curr_tech, "era_id": str(nation["era_id"])})

	# 3. Reset unit moves & apply healing
	var friendly_heal: int = int(ruleset.config.get("base_heal_friendly", 15))
	var neutral_heal: int = int(ruleset.config.get("base_heal_neutral", 10))
	for unit: Dictionary in state.get_nation_units(nation_id):
		var eff_moves: float = maxf(1.0, get_effective_unit_stat(state, ruleset, unit, "moves"))
		unit["max_moves"] = eff_moves
		unit["moves_left"] = eff_moves
		unit["acted_this_turn"] = false
		if int(unit["hp"]) < int(unit["max_hp"]):
			var u_ab: Array = collect_unit_abilities(state, ruleset, unit)
			var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
			var tile: Dictionary = state.get_tile(pos)
			var heal_amt: int = 0
			if bool(unit.get("fortified", false)) or AbilitiesDSL.has_flag(u_ab, "heals_every_turn"):
				heal_amt = friendly_heal if str(tile.get("owner_nation_id", "")) == nation_id else neutral_heal
			heal_amt += AbilitiesDSL.get_turn_start_heal_bonus(u_ab)
			if heal_amt > 0:
				unit["hp"] = mini(int(unit["max_hp"]), int(unit["hp"]) + heal_amt)

	events.append({
		"type": "turn_started",
		"nation_id": nation_id,
		"turn": state.turn,
		"yields": empire_totals,
	})


static func _tick_city_goods(state: GameState, ruleset: Ruleset, city: Dictionary, events: Array[Dictionary]) -> void:
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var rad: int = int(city.get("border_radius", 1))
	var stock: Dictionary = city.get("goods", {}) as Dictionary

	for cell: Vector2i in HexMath.get_spiral(cpos, rad, state.map_width, state.map_height, state.wrap_x):
		var tile: Dictionary = state.get_tile(cell)
		if str(tile.get("owner_nation_id", "")) != str(city["nation_id"]):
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


static func compute_tile_yields(ruleset: Ruleset, tile: Dictionary, owner_abilities: Array = []) -> Dictionary:
	var yids: Array[String] = ruleset.get_yield_ids()
	var out: Dictionary = ruleset.make_zero_yields()
	var tid: String = str(tile.get("terrain", ""))
	var fid: String = str(tile.get("feature", ""))
	var rid: String = str(tile.get("resource", ""))
	var imp_id: String = str(tile.get("improvement", ""))

	_add_yields(out, ruleset.get_terrain(tid).get("yields", {}), yids)
	if not fid.is_empty():
		_add_yields(out, ruleset.get_feature(fid).get("yields", {}), yids)
	if not rid.is_empty():
		_add_yields(out, ruleset.get_resource(rid).get("yields", {}), yids)
	if not imp_id.is_empty():
		_add_yields(out, ruleset.get_improvement(imp_id).get("yields", {}), yids)
	if not owner_abilities.is_empty():
		_add_yields(out, AbilitiesDSL.evaluate_tile_yield_bonus(owner_abilities, tid, fid, rid, yids), yids)
	return out


static func compute_city_yields(state: GameState, ruleset: Ruleset, city: Dictionary) -> Dictionary:
	var yids: Array[String] = ruleset.get_yield_ids()
	var out: Dictionary = ruleset.make_zero_yields()

	var ct: Dictionary = ruleset.get_city_type(str(city.get("city_type_id", "")))
	var base_city_y: Dictionary = ct.get("base_yields", ruleset.config.get("base_city_yields", {})) as Dictionary
	_add_yields(out, base_city_y, yids)

	var nid: String = str(city["nation_id"])
	var all_abilities: Array = collect_nation_abilities(state, ruleset, nid)
	all_abilities.append_array(ct.get("abilities", []))

	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	var sci_yid: String = ruleset.get_yield_id_for_role("research", "science")

	var maintenance_cost: int = 0
	for bid_var: Variant in city.get("buildings", []):
		var bdef: Dictionary = ruleset.get_building(str(bid_var))
		_add_yields(out, bdef.get("yields", {}), yids)
		maintenance_cost += int(bdef.get("maintenance", 0))
		all_abilities.append_array(bdef.get("abilities", []))

	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	_add_yields(out, compute_tile_yields(ruleset, state.get_tile(cpos), all_abilities), yids)

	var surrounding_yields: Array[Dictionary] = []
	var rad: int = int(city.get("border_radius", 1))
	for cell: Vector2i in HexMath.get_spiral(cpos, rad, state.map_width, state.map_height, state.wrap_x):
		if cell == cpos:
			continue
		var t: Dictionary = state.get_tile(cell)
		if str(t.get("owner_nation_id", "")) != nid:
			continue
		var ty: Dictionary = compute_tile_yields(ruleset, t, all_abilities)
		var score: int = 0
		for yk: String in yids:
			score += int(ty.get(yk, 0)) * 2
		surrounding_yields.append({"yields": ty, "score": score})

	surrounding_yields.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["score"]) > int(b["score"])
	)
	var pop: int = int(city.get("population", 1))
	var work_slots: int = mini(pop, surrounding_yields.size())
	for i: int in range(work_slots):
		_add_yields(out, surrounding_yields[i]["yields"] as Dictionary, yids)

	# Population base research + DSL yield_per_pop hooks
	if out.has(sci_yid):
		out[sci_yid] = int(out[sci_yid]) + pop
	_add_yields(out, AbilitiesDSL.evaluate_yield_per_pop(all_abilities, pop, yids), yids)

	# Apply city_yield_modifier percentages for every dynamic yield
	var mods: Dictionary = AbilitiesDSL.evaluate_city_yield_modifiers(all_abilities, yids)
	for yk: String in yids:
		var pct: int = int(mods.get(yk, 0))
		if pct != 0:
			out[yk] = int(floor(float(out[yk]) * (1.0 + float(pct) / 100.0)))

	if out.has(curr_yid):
		out[curr_yid] = int(out[curr_yid]) - maintenance_cost
	return out


static func food_needed_for_growth(ruleset: Ruleset, population: int) -> int:
	var base: float = float(ruleset.config.get("base_city_food_for_growth", 15))
	var exp_val: float = float(ruleset.config.get("city_growth_exponent", 1.45))
	return int(round(base * pow(float(maxi(1, population)), exp_val)))


static func get_xp_for_next_level(ruleset: Ruleset, current_level: int) -> int:
	var step: int = int(ruleset.config.get("xp_per_level", 15))
	return step * maxi(1, current_level)


static func recompute_visibility(state: GameState, ruleset: Ruleset, nation_id: String) -> void:
	for tile: Dictionary in state.tiles:
		var vis: Array = tile["visible_by"] as Array
		if vis.has(nation_id):
			vis.erase(nation_id)

	var reveal_sources: Array[Dictionary] = []
	for u: Dictionary in state.get_nation_units(nation_id):
		var sight: int = maxi(1, int(round(get_effective_unit_stat(state, ruleset, u, "sight"))))
		reveal_sources.append({
			"pos": Vector2i(int(u["x"]), int(u["y"])),
			"sight": sight,
		})
	for c: Dictionary in state.get_nation_cities(nation_id):
		reveal_sources.append({
			"pos": Vector2i(int(c["x"]), int(c["y"])),
			"sight": maxi(2, int(c.get("border_radius", 1)) + 1),
		})

	for src: Dictionary in reveal_sources:
		for cell: Vector2i in HexMath.get_spiral(src["pos"] as Vector2i, int(src["sight"]), state.map_width, state.map_height, state.wrap_x):
			var t: Dictionary = state.get_tile(cell)
			var vis: Array = t["visible_by"] as Array
			var exp_arr: Array = t["explored_by"] as Array
			if not vis.has(nation_id):
				vis.append(nation_id)
			if not exp_arr.has(nation_id):
				exp_arr.append(nation_id)


static func _spawn_trained_unit(state: GameState, ruleset: Ruleset, city: Dictionary, type_id: String) -> Dictionary:
	var udef: Dictionary = ruleset.get_unit(type_id)
	var nid: String = str(city["nation_id"])
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var is_naval: bool = str(udef.get("domain", "land")) == "naval"
	var spawn_pos: Vector2i = cpos

	if is_naval:
		for n: Vector2i in HexMath.get_neighbors(cpos, state.map_width, state.map_height, state.wrap_x):
			var ntdef: Dictionary = ruleset.get_terrain(str(state.get_tile(n)["terrain"]))
			if str(ntdef.get("domain", "land")) == "naval":
				spawn_pos = n
				break

	var bonus_xp: int = 0
	for bid_var: Variant in city.get("buildings", []):
		bonus_xp += AbilitiesDSL.get_new_unit_xp_bonus(ruleset.get_building(str(bid_var)).get("abilities", []))
	bonus_xp += AbilitiesDSL.get_new_unit_xp_bonus(collect_nation_abilities(state, ruleset, nid))

	return spawn_unit_instance(state, ruleset, nid, type_id, spawn_pos, bonus_xp)


static func _transfer_city_ownership(state: GameState, ruleset: Ruleset, city: Dictionary, new_nid: String) -> void:
	var old_nid: String = str(city["nation_id"])
	city["nation_id"] = new_nid
	city["current_production"] = {}
	city["production_stored"] = 0
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	for cell: Vector2i in HexMath.get_spiral(cpos, int(city.get("border_radius", 1)), state.map_width, state.map_height, state.wrap_x):
		var t: Dictionary = state.get_tile(cell)
		if str(t.get("owner_nation_id", "")) == old_nid:
			t["owner_nation_id"] = new_nid
	recompute_visibility(state, ruleset, new_nid)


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


static func _check_victory(state: GameState, ruleset: Ruleset, events: Array[Dictionary]) -> void:
	if not state.winner_nation_id.is_empty():
		return

	var alive: Array[String] = []
	for nid: String in state.nation_order:
		var n: Dictionary = state.nations[nid] as Dictionary
		if state.get_nation_cities(nid).is_empty() and state.get_nation_units(nid).is_empty():
			n["eliminated"] = true
		if not bool(n.get("eliminated", false)):
			alive.append(nid)

	# Data-driven victory evaluator from victories.json
	var victory_list: Array = ruleset.victories.values()
	if victory_list.is_empty():
		victory_list = [
			{"id": "domination", "name": "Domination Victory", "type": "domination"},
			{"id": "science", "name": "Science Victory", "type": "tech_era", "era_id": str(ruleset.config.get("victory_science_era", "renaissance"))},
		]

	for v_var: Variant in victory_list:
		var v: Dictionary = v_var as Dictionary
		if not bool(v.get("enabled", true)):
			continue
		var vtype: String = str(v.get("type", ""))
		var vname: String = str(v.get("name", "Victory"))

		match vtype:
			"domination":
				if alive.size() == 1 and state.nation_order.size() > 1:
					_award_victory(state, alive[0], vname, events)
					return

			"tech_era":
				var target_era: String = str(v.get("era_id", ""))
				var era_techs: Array[String] = []
				for tid_var: Variant in ruleset.technologies.keys():
					if str(ruleset.get_tech(str(tid_var)).get("era", "")) == target_era:
						era_techs.append(str(tid_var))
				if not era_techs.is_empty():
					for nid: String in alive:
						var unlocked: Array = (state.nations[nid] as Dictionary).get("unlocked_techs", []) as Array
						var all_done: bool = true
						for et: String in era_techs:
							if not unlocked.has(et):
								all_done = false
								break
						if all_done:
							_award_victory(state, nid, vname, events)
							return

			"tech_id":
				var req_tid: String = str(v.get("tech_id", ""))
				for nid: String in alive:
					if ((state.nations[nid] as Dictionary).get("unlocked_techs", []) as Array).has(req_tid):
						_award_victory(state, nid, vname, events)
						return

			"building_built":
				var req_bid: String = str(v.get("building_id", ""))
				for c_var: Variant in state.cities.values():
					var c: Dictionary = c_var as Dictionary
					if (c.get("buildings", []) as Array).has(req_bid):
						_award_victory(state, str(c["nation_id"]), vname, events)
						return

			"yield_threshold":
				var req_yid: String = str(v.get("yield_id", ""))
				var threshold: int = int(v.get("threshold", 1000))
				for nid: String in alive:
					var sp: Dictionary = (state.nations[nid] as Dictionary).get("yield_stockpiles", {}) as Dictionary
					if int(sp.get(req_yid, 0)) >= threshold:
						_award_victory(state, nid, vname, events)
						return

			"turn_limit_score":
				var max_turn: int = int(v.get("max_turn", 250))
				if state.turn >= max_turn and not alive.is_empty():
					var best_nid: String = alive[0]
					var best_score: int = -1
					for nid: String in alive:
						var sc: int = state.get_nation_cities(nid).size() * 20 + ((state.nations[nid] as Dictionary).get("unlocked_techs", []) as Array).size() * 10
						if sc > best_score:
							best_score = sc
							best_nid = nid
					_award_victory(state, best_nid, vname, events)
					return


static func _award_victory(state: GameState, nation_id: String, reason: String, events: Array[Dictionary]) -> void:
	state.winner_nation_id = nation_id
	state.victory_reason = reason
	events.append({"type": "victory_achieved", "nation_id": nation_id, "reason": reason})


static func _is_city_coastal(state: GameState, ruleset: Ruleset, city: Dictionary) -> bool:
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	for n: Vector2i in HexMath.get_neighbors(cpos, state.map_width, state.map_height, state.wrap_x):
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


static func _add_yields(target: Dictionary, delta: Variant, yids: Array[String]) -> void:
	if not (delta is Dictionary):
		return
	var d: Dictionary = delta as Dictionary
	for k: String in yids:
		if d.has(k):
			target[k] = int(target.get(k, 0)) + int(d[k])


static func _ok(events: Array[Dictionary]) -> Dictionary:
	return {"ok": true, "error": "", "events": events}


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "error": message, "events": [] as Array[Dictionary]}
