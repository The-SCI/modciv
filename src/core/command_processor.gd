class_name CommandProcessor
extends RefCounted
## Sole state-mutation gateway for Modciv.
## Supports Small Tactical Armies, Combined-Arms Combat Preview, Rivers/Roads/ZoC/Ruins,
## Hybrid Builders, Citizen Tile Working, Organic Culture Borders, Production Queues,
## Gold Rush-Buy, Unit Upgrades, City Siege, Annex/Puppet/Raze, Diplomacy Memory/Truces/Vassals,
## dynamic yields, species overrides, policies, promotions, goods trading, and data-driven victories.


static func execute(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	if not state.winner_nation_id.is_empty():
		return _fail("Match has already ended.")

	var cmd_type: String = str(cmd.get("type", ""))
	match cmd_type:
		"move_unit":
			return _cmd_move_unit(state, ruleset, cmd)
		"move_army":
			return _cmd_move_army(state, ruleset, cmd)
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
		"build_road":
			return _cmd_build_road(state, ruleset, cmd)
		"city_build_improvement":
			return _cmd_city_build_improvement(state, ruleset, cmd)
		"set_city_production":
			return _cmd_set_city_production(state, ruleset, cmd)
		"queue_city_production":
			return _cmd_queue_city_production(state, ruleset, cmd)
		"remove_queued_production":
			return _cmd_remove_queued_production(state, ruleset, cmd)
		"rush_buy":
			return _cmd_rush_buy(state, ruleset, cmd)
		"set_city_focus":
			return _cmd_set_city_focus(state, ruleset, cmd)
		"buy_tile":
			return _cmd_buy_tile(state, ruleset, cmd)
		"capture_city_decision":
			return _cmd_capture_city_decision(state, ruleset, cmd)
		"set_research":
			return _cmd_set_research(state, ruleset, cmd)
		"set_research_path":
			return _cmd_set_research_path(state, ruleset, cmd)
		"fortify_unit":
			return _cmd_fortify_unit(state, ruleset, cmd)
		"set_unit_stance":
			return _cmd_set_unit_stance(state, ruleset, cmd)
		"set_unit_sleep":
			return _cmd_set_unit_sleep(state, ruleset, cmd)
		"skip_unit_turn":
			return _cmd_skip_unit_turn(state, ruleset, cmd)
		"set_unit_auto_explore":
			return _cmd_set_unit_auto_explore(state, ruleset, cmd)
		"set_unit_move_target":
			return _cmd_set_unit_move_target(state, ruleset, cmd)
		"upgrade_unit":
			return _cmd_upgrade_unit(state, ruleset, cmd)
		"choose_promotion":
			return _cmd_choose_promotion(state, ruleset, cmd)
		"adopt_policy":
			return _cmd_adopt_policy(state, ruleset, cmd)
		"set_diplomacy":
			return _cmd_set_diplomacy(state, ruleset, cmd)
		"propose_truce":
			return _cmd_propose_truce(state, ruleset, cmd)
		"demand_capitulation":
			return _cmd_demand_capitulation(state, ruleset, cmd)
		"trade_goods":
			return _cmd_trade_goods(state, ruleset, cmd)
		"establish_trade_route":
			return _cmd_establish_trade_route(state, ruleset, cmd)
		"cancel_trade_route":
			return _cmd_cancel_trade_route(state, ruleset, cmd)
		"diplomacy_trade":
			return _cmd_diplomacy_trade(state, ruleset, cmd)
		"diplomacy_treaty":
			return _cmd_diplomacy_treaty(state, ruleset, cmd)
		"city_set_governor":
			return _cmd_city_set_governor(state, ruleset, cmd)
		"city_apply_template":
			return _cmd_city_apply_template(state, ruleset, cmd)
		"city_set_rally_point":
			return _cmd_city_set_rally_point(state, ruleset, cmd)
		"set_unit_auto_improve":
			return _cmd_set_unit_auto_improve(state, ruleset, cmd)
		"set_army_move_target":
			return _cmd_set_army_move_target(state, ruleset, cmd)
		"use_hero_power":
			var h_evs: Array[Dictionary] = []
			return WorldSystems.execute_hero_power(state, ruleset, str(cmd.get("unit_id", "")), h_evs)
		"resolve_surrender_offer":
			var s_evs: Array[Dictionary] = []
			return WorldSystems.resolve_surrender_offer(state, ruleset, str(cmd.get("choice", "reject")), s_evs)
		"choose_dilemma":
			return _cmd_choose_dilemma(state, ruleset, cmd)
		"city_state_gift":
			return _cmd_city_state_gift(state, ruleset, cmd)
		"city_state_annex":
			return _cmd_city_state_annex(state, ruleset, cmd)
		"end_turn":
			return _cmd_end_turn(state, ruleset, cmd)
		_:
			return _fail("Unknown command type '%s'." % cmd_type)


# --- Ability, Capacity & Effective Stat Aggregation ---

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

	out.append_array(WorldSystems.collect_nation_natural_wonder_abilities(state, ruleset, nation_id))
	return out


static func collect_unit_abilities(state: GameState, ruleset: Ruleset, unit: Dictionary) -> Array:
	var out: Array = []
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	out.append_array(udef.get("abilities", []))
	if bool(udef.get("can_embark", false)):
		out.append("can_embark")
	for pr_var: Variant in unit.get("promotions", []):
		out.append_array(ruleset.get_promotion(str(pr_var)).get("abilities", []))
	out.append_array(collect_nation_abilities(state, ruleset, str(unit.get("nation_id", ""))))
	return out


static func get_nation_army_capacity(state: GameState, ruleset: Ruleset, nation_id: String) -> int:
	var base_cap: int = maxi(1, int(ruleset.config.get("base_army_capacity", 2)))
	var max_cap: int = maxi(base_cap, int(ruleset.config.get("max_army_capacity", 4)))
	var bonus: int = AbilitiesDSL.get_army_capacity_bonus(collect_nation_abilities(state, ruleset, nation_id))
	return clampi(base_cap + bonus, 1, max_cap)


static func get_improvement_mode(ruleset: Ruleset) -> String:
	var mode: String = str(ruleset.config.get("improvement_mode", "builder_charges"))
	if mode in ["builder_charges", "classic_worker", "city_direct"]:
		return mode
	return "builder_charges"


static func get_scaled_cost(state: GameState, raw_cost: int) -> int:
	return maxi(5, int(round(float(raw_cost) * state.speed_multiplier)))


static func get_effective_unit_stat(state: GameState, ruleset: Ruleset, unit: Dictionary, stat_name: String) -> float:
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	var base: float = float(udef.get(stat_name, 0))
	if stat_name == "max_hp" and base <= 0.0:
		base = float(unit.get("max_hp", 120 if bool(unit.get("is_hero", false)) else 100))
	if (stat_name == "strength" or stat_name == "ranged_strength") and base > 0.0:
		base += float(unit.get("hero_bonus_str", 0))
	if stat_name == "moves" and state.is_twist_enabled("blitz") and str(udef.get("role", "combat")) != "civilian":
		base += 1.0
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
	var enc: Dictionary = WorldSystems.get_city_encirclement_info(state, ruleset, city)
	var enc_pen: int = int(enc.get("defense_penalty_pct", 0))
	if enc_pen > 0:
		defense = maxi(4, int(round(float(defense) * (1.0 - float(enc_pen) / 100.0))))
	if int(city.get("siege_breach_turns", 0)) > 0:
		defense = maxi(4, defense - 6)
	var ranged: int = maxi(0, int(ct.get("ranged_strength", 10)) + int(sp_city.get("ranged_add", 0)) + int(dsl_bonus["ranged"]))
	var atk_range: int = clampi(int(ct.get("attack_range", 2)) + int(sp_city.get("attack_range_add", 0)) + int(dsl_bonus.get("attack_range", 0)), 1, 4)
	var attacks_per_turn: int = clampi(1 + int(dsl_bonus.get("attacks_per_turn", 0)), 1, 3)
	var attacks_used: int = int(city.get("attacks_used_this_turn", 1 if bool(city.get("attacked_this_turn", false)) else 0))
	var attacks_remaining: int = maxi(0, attacks_per_turn - attacks_used)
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
	}


static func is_city_besieged(state: GameState, ruleset: Ruleset, city: Dictionary) -> bool:
	## A city is Besieged when encircled on 3+ sides (2+ narrow coast) OR every passable adjacent tile is contested.
	if bool(WorldSystems.get_city_encirclement_info(state, ruleset, city).get("besieged", false)):
		return true
	var nid: String = str(city["nation_id"])
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var passable_count: int = 0
	var contested_count: int = 0
	for n: Vector2i in HexMath.get_neighbors(cpos, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
		var tdef: Dictionary = ruleset.get_terrain(str(state.get_tile(n).get("terrain", "")))
		if not bool(tdef.get("passable", true)):
			continue
		passable_count += 1
		var has_hostile_at: bool = false
		for eu: Dictionary in state.get_enemy_units_at(n, nid):
			if state.are_at_war(nid, str(eu["nation_id"])):
				var edef: Dictionary = ruleset.get_unit(str(eu["type_id"]))
				if str(edef.get("role", "combat")) != "civilian" or bool(eu.get("is_hero", false)):
					has_hostile_at = true
					break
		if has_hostile_at or state.is_tile_in_enemy_zoc(n, nid, ruleset):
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
	var next_def: Dictionary = ruleset.get_unit(next_id)
	var req_tech: String = str(next_def.get("required_tech", ""))
	if not req_tech.is_empty() and not (nation.get("unlocked_techs", []) as Array).has(req_tech):
		return {"ok": false, "error": "Requires technology '%s'." % req_tech}
	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	if str(state.get_tile(pos).get("owner_nation_id", "")) != nid:
		return {"ok": false, "error": "Must be inside friendly territory to upgrade."}
	var diff: int = maxi(10, int(next_def.get("cost", 50)) - int(udef.get("cost", 30)))
	var gold_cost: int = maxi(20, int(round(float(get_scaled_cost(state, diff)) * 1.4)))
	return {
		"ok": true,
		"next_type_id": next_id,
		"next_name": str(next_def.get("name", next_id)),
		"gold_cost": gold_cost,
	}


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
		if not sres.is_empty() and nation_has_resource_access(state, ruleset, nation_id, sres):
			strat_discount = -20
	elif item_type == "building":
		raw_cost = int(ruleset.get_building(item_id).get("cost", 50))
	elif item_type == "project":
		raw_cost = 45
	var nation_ab: Array = collect_nation_abilities(state, ruleset, nation_id)
	var suz_b: Dictionary = get_nation_suzerain_bonuses(state, ruleset, nation_id)
	var cs_unit_mod: int = int(suz_b.get("unit_cost_mod_pct", 0)) if item_type == "unit" else 0
	var cost_pct: int = AbilitiesDSL.evaluate_build_cost_pct(nation_ab, item_type) + strat_discount + cs_unit_mod
	var mod_cost: float = float(raw_cost) * maxf(0.25, 1.0 + float(cost_pct) / 100.0)
	return maxi(5, int(round(mod_cost * state.speed_multiplier)))


static func nation_owns_improved_resource(state: GameState, nation_id: String, res_id: String) -> bool:
	if res_id.is_empty():
		return false
	for t: Dictionary in state.tiles:
		if str(t.get("owner_nation_id", "")) == nation_id and str(t.get("resource", "")) == res_id:
			if not str(t.get("improvement", "")).is_empty() or not str(t.get("city_id", "")).is_empty():
				return true
	return false


static func nation_has_resource_access(state: GameState, ruleset: Ruleset, nation_id: String, res_id: String) -> bool:
	if res_id.is_empty() or not ruleset.resources.has(res_id):
		return false
	if nation_owns_improved_resource(state, nation_id, res_id):
		return true
	for deal: Dictionary in state.resource_deals:
		if str(deal.get("to_nation_id", "")) == nation_id and str(deal.get("resource_id", "")) == res_id and int(deal.get("turns_left", 0)) > 0:
			return true
	return false


static func get_nation_accessible_resources(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	var owned_res: Dictionary = {}
	for t: Dictionary in state.tiles:
		if str(t.get("owner_nation_id", "")) == nation_id:
			var trid: String = str(t.get("resource", ""))
			if not trid.is_empty():
				if not str(t.get("improvement", "")).is_empty() or not str(t.get("city_id", "")).is_empty():
					owned_res[trid] = true
	var deal_res: Dictionary = {}
	for deal: Dictionary in state.resource_deals:
		if str(deal.get("to_nation_id", "")) == nation_id and int(deal.get("turns_left", 0)) > 0:
			var drid: String = str(deal.get("resource_id", ""))
			if not drid.is_empty():
				deal_res[drid] = true

	var strategic: Array[String] = []
	var luxury: Array[String] = []
	var bonus: Array[String] = []
	var imported: Array[String] = []
	var all_list: Array[String] = []
	for rid_v: Variant in ruleset.resources.keys():
		var rid: String = str(rid_v)
		var is_owned: bool = owned_res.has(rid)
		if is_owned or deal_res.has(rid):
			all_list.append(rid)
			var cat: String = str(ruleset.get_resource(rid).get("category", "bonus"))
			if cat == "strategic":
				strategic.append(rid)
			elif cat == "luxury":
				luxury.append(rid)
			else:
				bonus.append(rid)
			if not is_owned:
				imported.append(rid)
	strategic.sort()
	luxury.sort()
	bonus.sort()
	imported.sort()
	all_list.sort()
	return {
		"strategic": strategic,
		"luxury": luxury,
		"bonus": bonus,
		"imported": imported,
		"all": all_list,
	}


static func get_nation_luxury_bonus_yields(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	var out: Dictionary = ruleset.make_zero_yields()
	var acc: Dictionary = get_nation_accessible_resources(state, ruleset, nation_id)
	var lux_count: int = (acc.get("luxury", []) as Array).size()
	if lux_count <= 0:
		return out
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	var exp_yid: String = ruleset.get_yield_id_for_role("expansion", "culture")
	if out.has(curr_yid):
		out[curr_yid] = int(out[curr_yid]) + lux_count * 2
	if out.has(exp_yid):
		out[exp_yid] = int(out[exp_yid]) + lux_count * 2
	return out


static func get_nation_trade_route_cap(state: GameState, ruleset: Ruleset, nation_id: String) -> int:
	var base_cap: int = maxi(1, int(ruleset.config.get("base_trade_route_capacity", 1)))
	var all_ab: Array = collect_nation_abilities(state, ruleset, nation_id)
	for city: Dictionary in state.get_nation_cities(nation_id):
		for bid_v: Variant in city.get("buildings", []):
			all_ab.append_array(ruleset.get_building(str(bid_v)).get("abilities", []))
	var bonus: int = AbilitiesDSL.get_trade_route_cap_bonus(all_ab)
	var suz_cap: int = int(get_nation_suzerain_bonuses(state, ruleset, nation_id).get("trade_route_cap", 0))
	return maxi(1, base_cap + bonus + suz_cap)


static func compute_trade_route_yields(state: GameState, ruleset: Ruleset, from_city: Dictionary, to_city: Dictionary) -> Dictionary:
	var from_nid: String = str(from_city["nation_id"])
	var to_nid: String = str(to_city["nation_id"])
	var from_pos: Vector2i = Vector2i(int(from_city["x"]), int(from_city["y"]))
	var to_pos: Vector2i = Vector2i(int(to_city["x"]), int(to_city["y"]))
	var dist: int = HexMath.hex_distance_map(from_pos, to_pos, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
	var sender_y: Dictionary = ruleset.make_zero_yields()
	var receiver_y: Dictionary = ruleset.make_zero_yields()
	var growth_yid: String = ruleset.get_yield_id_for_role("growth", "food")
	var prod_yid: String = ruleset.get_yield_id_for_role("production", "production")
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	var sci_yid: String = ruleset.get_yield_id_for_role("research", "science")

	if from_nid == to_nid:
		if sender_y.has(growth_yid):
			sender_y[growth_yid] = 3
		if sender_y.has(prod_yid):
			sender_y[prod_yid] = 2 + mini(2, int(dist / 8))
		return {
			"kind": "domestic",
			"distance": dist,
			"sender_yields": sender_y,
			"receiver_yields": receiver_y,
		}
	var is_ally: bool = state.are_allied(from_nid, to_nid)
	var dist_bonus: int = mini(3, int(dist / 6))
	if sender_y.has(curr_yid):
		sender_y[curr_yid] = 5 + dist_bonus + (2 if is_ally else 0)
	if sender_y.has(sci_yid):
		sender_y[sci_yid] = 2 + (1 if is_ally else 0)
	if receiver_y.has(curr_yid):
		receiver_y[curr_yid] = 2 + (1 if is_ally else 0)
	if receiver_y.has(sci_yid):
		receiver_y[sci_yid] = 1
	return {
		"kind": "international",
		"distance": dist,
		"sender_yields": sender_y,
		"receiver_yields": receiver_y,
	}


static func get_nation_trade_route_yields(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	var totals: Dictionary = ruleset.make_zero_yields()
	var yids: Array[String] = ruleset.get_yield_ids()
	for r: Dictionary in state.trade_routes:
		var from_cid: String = str(r.get("from_city_id", ""))
		var to_cid: String = str(r.get("to_city_id", ""))
		if not state.cities.has(from_cid) or not state.cities.has(to_cid):
			continue
		var fc: Dictionary = state.cities[from_cid] as Dictionary
		var tc: Dictionary = state.cities[to_cid] as Dictionary
		var fnid: String = str(fc["nation_id"])
		var tnid: String = str(tc["nation_id"])
		if fnid != tnid and state.are_at_war(fnid, tnid):
			continue
		var calc: Dictionary = compute_trade_route_yields(state, ruleset, fc, tc)
		if fnid == nation_id:
			_add_yields(totals, calc["sender_yields"], yids)
		elif tnid == nation_id and str(calc["kind"]) == "international":
			_add_yields(totals, calc["receiver_yields"], yids)
	return totals


static func get_nation_international_trade_yields(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	var totals: Dictionary = ruleset.make_zero_yields()
	var yids: Array[String] = ruleset.get_yield_ids()
	for r: Dictionary in state.trade_routes:
		var from_cid: String = str(r.get("from_city_id", ""))
		var to_cid: String = str(r.get("to_city_id", ""))
		if not state.cities.has(from_cid) or not state.cities.has(to_cid):
			continue
		var fc: Dictionary = state.cities[from_cid] as Dictionary
		var tc: Dictionary = state.cities[to_cid] as Dictionary
		var fnid: String = str(fc["nation_id"])
		var tnid: String = str(tc["nation_id"])
		if fnid == tnid or state.are_at_war(fnid, tnid):
			continue
		var calc: Dictionary = compute_trade_route_yields(state, ruleset, fc, tc)
		if fnid == nation_id:
			_add_yields(totals, calc["sender_yields"], yids)
		elif tnid == nation_id:
			_add_yields(totals, calc["receiver_yields"], yids)
	return totals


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


static func get_builder_initial_charges(state: GameState, ruleset: Ruleset, nation_id: String, type_id: String) -> int:
	var udef: Dictionary = ruleset.get_unit(type_id)
	var ab: Array = udef.get("abilities", []) as Array
	if not AbilitiesDSL.has_flag(ab, "can_build_improvements") and not AbilitiesDSL.has_flag(ab, "can_build_road"):
		return -1
	if get_improvement_mode(ruleset) != "builder_charges":
		return -1
	var base_ch: int = int(udef.get("charges", ruleset.config.get("default_builder_charges", 3)))
	var bonus: int = AbilitiesDSL.get_builder_charges_bonus(collect_nation_abilities(state, ruleset, nation_id))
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
		"move_target": [],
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
	unit["fortify_turns"] = 0
	unit["sleeping"] = false
	unit["skipped_turn"] = false
	unit["auto_explore"] = false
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
	recompute_visibility(state, ruleset, active_nid)
	return _ok(events)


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
		return _fail("No actionable combat units in army.")
	if unit_ids.size() == 1:
		return _cmd_move_unit(state, ruleset, {"unit_id": unit_ids[0], "x": int(cmd.get("x", -1)), "y": int(cmd.get("y", -1))})

	var target: Vector2i = Vector2i(int(cmd.get("x", -1)), int(cmd.get("y", -1)))
	if not state.is_valid_cell(target):
		return _fail("Target tile out of bounds.")

	var reachable: Dictionary = HexPathfinder.get_army_reachable_tiles(state, ruleset, unit_ids)
	if not reachable.has(target):
		return _fail("Target tile is not reachable by the full army this turn.")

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
	recompute_visibility(state, ruleset, active_nid)
	return _ok(events)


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
	trigger_eureka_check(state, ruleset, nid, "clear_camp", "", events)
	_check_city_state_quests(state, ruleset, nid, "clear_camp", events)


static func _cmd_attack_unit(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var atk_id: String = str(cmd.get("attacker_id", ""))
	var def_id: String = str(cmd.get("defender_id", ""))
	if not state.units.has(atk_id) or not state.units.has(def_id):
		return _fail("Attacker or defender does not exist.")
	var atk: Dictionary = state.units[atk_id] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(atk["nation_id"]) != active_nid:
		return _fail("Attacker does not belong to active nation.")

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
		return _fail(str(preview.get("error", "Attack failed.")))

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
		_apply_war_declaration(state, active_nid, def_nid, events)

	primary_def["hp"] = maxi(0, int(primary_def["hp"]) - dmg_to_def)
	if int(primary_def["hp"]) > 0 or not is_ranged:
		primary_atk["hp"] = maxi(0, int(primary_atk["hp"]) - dmg_to_atk)

	var atk_xp_pct: int = int(get_nation_suzerain_bonuses(state, ruleset, active_nid).get("unit_xp_pct", 0))
	var def_xp_pct: int = int(get_nation_suzerain_bonuses(state, ruleset, def_nid).get("unit_xp_pct", 0))
	var atk_xp_gain: int = maxi(1, int(round(5.0 * (1.0 + float(atk_xp_pct) / 100.0))))
	var def_xp_gain: int = maxi(1, int(round(3.0 * (1.0 + float(def_xp_pct) / 100.0))))
	var used_ids: Array = preview.get("attacker_unit_ids", [primary_atk_id]) as Array
	for uid_var: Variant in used_ids:
		var uid: String = str(uid_var)
		if not state.units.has(uid):
			continue
		var au: Dictionary = state.units[uid] as Dictionary
		var au_ab: Array = collect_unit_abilities(state, ruleset, au)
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

	var primary_atk_ab: Array = collect_unit_abilities(state, ruleset, primary_atk)
	if int(primary_def["hp"]) <= 0:
		var win_effects: Dictionary = AbilitiesDSL.evaluate_on_win_effects(primary_atk_ab)
		if bool(win_effects.get("steal_cargo", false)):
			var cap: int = int(round(get_effective_unit_stat(state, ruleset, primary_atk, "cargo_capacity")))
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
		trigger_eureka_check(state, ruleset, active_nid, "kill_unit", def_type_id, events)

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
	if str(atk["nation_id"]) != active_nid:
		return _fail("Unit does not belong to active nation.")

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
		return _fail(str(preview.get("error", "City assault failed.")))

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
		_apply_war_declaration(state, active_nid, city_nid, events)

	city["hp"] = maxi(0, int(city["hp"]) - dmg_to_city)
	if not is_ranged:
		primary_atk["hp"] = maxi(0, int(primary_atk["hp"]) - dmg_to_atk)

	var atk_xp_pct_c: int = int(get_nation_suzerain_bonuses(state, ruleset, active_nid).get("unit_xp_pct", 0))
	var atk_xp_gain_c: int = maxi(1, int(round(5.0 * (1.0 + float(atk_xp_pct_c) / 100.0))))
	var used_ids: Array = preview.get("attacker_unit_ids", [primary_atk_id]) as Array
	for uid_var: Variant in used_ids:
		var uid: String = str(uid_var)
		if not state.units.has(uid):
			continue
		var au: Dictionary = state.units[uid] as Dictionary
		var au_ab: Array = collect_unit_abilities(state, ruleset, au)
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

	recompute_visibility(state, ruleset, active_nid)
	_check_victory(state, ruleset, events)
	return _ok(events)


static func _cmd_capture_city_decision(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var mode: String = str(cmd.get("mode", "annex"))
	if not state.cities.has(cid):
		return _fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(city["nation_id"]) != active_nid:
		return _fail("City does not belong to active nation.")
	if mode == "annex":
		city["is_puppet"] = false
		return _ok([{"type": "city_status_changed", "city_id": cid, "mode": "annex"}])
	elif mode == "puppet":
		city["is_puppet"] = true
		city["current_production"] = {}
		city["production_queue"] = []
		return _ok([{"type": "city_status_changed", "city_id": cid, "mode": "puppet"}])
	elif mode == "raze":
		if bool(city.get("is_capital", false)):
			return _fail("Original capitals cannot be razed.")
		var cname: String = str(city.get("name", cid))
		var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
		_raze_city(state, cid)
		recompute_visibility(state, ruleset, active_nid)
		state.record_turn_event(active_nid, "capture", "Razed %s" % cname, cpos)
		var raze_evs: Array[Dictionary] = [{"type": "city_razed", "city_id": cid, "name": cname}]
		_check_victory(state, ruleset, raze_evs)
		return _ok(raze_evs)
	return _fail("Mode must be annex, puppet, or raze.")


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
		return _fail("City or target unit does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	var def: Dictionary = state.units[def_id] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(city["nation_id"]) != active_nid:
		return _fail("City does not belong to active nation.")
	var cstats: Dictionary = get_city_combat_stats(state, ruleset, city)
	if int(cstats.get("attacks_remaining", 0)) <= 0:
		return _fail("City has already used all bombardment volleys this turn.")
	var def_nid: String = str(def["nation_id"])
	if def_nid == active_nid or state.are_allied(active_nid, def_nid):
		return _fail("Cannot bombard friendly or allied unit.")

	if int(cstats["ranged_strength"]) <= 0:
		return _fail("This city type cannot perform ranged bombardment.")

	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var dpos: Vector2i = Vector2i(int(def["x"]), int(def["y"]))
	if HexMath.hex_distance_map(cpos, dpos, state.map_width, state.wrap_x, state.map_height, state.wrap_y) > int(cstats["attack_range"]):
		return _fail("Target is out of city bombardment range.")

	var events: Array[Dictionary] = []
	if not state.are_at_war(active_nid, def_nid):
		_apply_war_declaration(state, active_nid, def_nid, events)

	var eff_def: float = maxf(2.0, get_effective_unit_stat(state, ruleset, def, "strength"))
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
	if state.is_twist_enabled("one_city") and not state.get_nation_cities(active_nid).is_empty():
		return _fail("One-City Challenge: cannot found a second settlement.")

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
		if HexMath.hex_distance_map(pos, epos, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < min_dist:
			return _fail("Too close to another settlement (minimum distance %d)." % min_dist)
	for cs_v: Variant in state.city_states.values():
		var cs: Dictionary = cs_v as Dictionary
		if bool(cs.get("annexed", false)):
			continue
		var cs_pos: Vector2i = Vector2i(int(cs.get("x", 0)), int(cs.get("y", 0)))
		if HexMath.hex_distance_map(pos, cs_pos, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < 2:
			return _fail("Too close to Independent City-State %s." % str(cs.get("name", cs.get("id", ""))))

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
	var cstats: Dictionary = get_city_combat_stats(state, ruleset, city)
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
	recompute_visibility(state, ruleset, active_nid)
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
		trigger_eureka_check(state, ruleset, active_nid, "found_coastal_city", "", found_events)
	trigger_eureka_check(state, ruleset, active_nid, "city_count", str(state.get_nation_cities(active_nid).size()), found_events)
	return _ok(found_events)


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

	trigger_eureka_check(state, ruleset, active_nid, "build_improvement", imp_id, events)
	var tile_res: String = str(tile.get("resource", ""))
	if not tile_res.is_empty():
		trigger_eureka_check(state, ruleset, active_nid, "improve_resource", tile_res, events)

	var consumed: bool = _consume_builder_charge(state, ruleset, unit, events)
	if consumed:
		recompute_visibility(state, ruleset, active_nid)
	return _ok(events)


static func _cmd_build_road(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return _fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return _fail("Unit does not belong to active nation.")
	if float(unit["moves_left"]) <= 0.001:
		return _fail("Unit has no movement points remaining.")
	var ab: Array = collect_unit_abilities(state, ruleset, unit)
	if not AbilitiesDSL.has_flag(ab, "can_build_improvements") and not AbilitiesDSL.has_flag(ab, "can_build_road"):
		return _fail("Unit cannot build roads.")

	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var tile: Dictionary = state.get_tile(pos)
	if bool(tile.get("has_road", false)):
		return _fail("Tile already has a road.")
	var tdef: Dictionary = ruleset.get_terrain(str(tile["terrain"]))
	if str(tdef.get("domain", "land")) != "land" or not bool(tdef.get("passable", true)):
		return _fail("Cannot build a road on this terrain.")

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
		recompute_visibility(state, ruleset, active_nid)
	return _ok(events)


static func _consume_builder_charge(state: GameState, ruleset: Ruleset, unit: Dictionary, events: Array[Dictionary]) -> bool:
	if get_improvement_mode(ruleset) != "builder_charges":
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
	if get_improvement_mode(ruleset) != "city_direct":
		return _fail("Direct city tile building requires improvement_mode = 'city_direct'.")
	var active_nid: String = state.get_active_nation_id()
	var cell: Vector2i = Vector2i(int(cmd.get("x", -1)), int(cmd.get("y", -1)))
	var imp_id: String = str(cmd.get("improvement_id", ""))
	if not state.is_valid_cell(cell):
		return _fail("Tile out of bounds.")
	var tile: Dictionary = state.get_tile(cell)
	if str(tile.get("owner_nation_id", "")) != active_nid:
		return _fail("Tile must be inside your territory.")
	if not str(tile.get("city_id", "")).is_empty():
		return _fail("Cannot improve a city center directly.")

	var imp_def: Dictionary = ruleset.get_improvement(imp_id)
	if imp_def.is_empty():
		return _fail("Unknown improvement '%s'." % imp_id)
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var req_tech: String = str(imp_def.get("required_tech", ""))
	if not req_tech.is_empty() and not (nation.get("unlocked_techs", []) as Array).has(req_tech):
		return _fail("Requires technology '%s'." % req_tech)
	var vt: Array = imp_def.get("valid_terrains", []) as Array
	if not vt.is_empty() and not vt.has(str(tile["terrain"])):
		return _fail("Invalid terrain for '%s'." % imp_id)
	var vf: Array = imp_def.get("valid_features", []) as Array
	if not vf.is_empty() and not vf.has(str(tile["feature"])):
		return _fail("Invalid feature for '%s'." % imp_id)

	var gold_cost: int = int(imp_def.get("direct_cost", ruleset.config.get("city_direct_improvement_cost", 25)))
	if int(nation["treasury"]) < gold_cost:
		return _fail("Need %d treasury to construct '%s'." % [gold_cost, imp_id])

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
	trigger_eureka_check(state, ruleset, active_nid, "build_improvement", imp_id, events)
	var tile_res: String = str(tile.get("resource", ""))
	if not tile_res.is_empty():
		trigger_eureka_check(state, ruleset, active_nid, "improve_resource", tile_res, events)
	return _ok(events)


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
		if not ruleset.is_building_available_to_nation(item_id, nid):
			return "Building '%s' is not available to your civilization." % str(bdef.get("name", item_id))
		if (city.get("buildings", []) as Array).has(item_id):
			return "Settlement already has '%s'." % item_id
		var req_tech: String = str(bdef.get("required_tech", ""))
		if not req_tech.is_empty() and not unlocked.has(req_tech):
			return "Technology '%s' required to build '%s'." % [req_tech, item_id]
		var req_cs: String = str(bdef.get("requires_city_state", ""))
		if not req_cs.is_empty() and not nation_has_city_state_building_access(state, nid, req_cs):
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
		return _fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city["nation_id"]) != state.get_active_nation_id():
		return _fail("City does not belong to active nation.")
	if bool(city.get("is_puppet", false)):
		return _fail("Puppet cities manage their own production. Annex first to take direct control.")

	var err: String = _validate_production_item(state, ruleset, city, item_type, item_id)
	if not err.is_empty():
		return _fail(err)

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
	return _ok(events)


static func _cmd_queue_city_production(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var item_type: String = str(cmd.get("item_type", ""))
	var item_id: String = str(cmd.get("item_id", ""))
	if not state.cities.has(cid):
		return _fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city["nation_id"]) != state.get_active_nation_id():
		return _fail("City does not belong to active nation.")
	if bool(city.get("is_puppet", false)):
		return _fail("Puppet cities cannot be manually queued.")

	var err: String = _validate_production_item(state, ruleset, city, item_type, item_id)
	if not err.is_empty():
		return _fail(err)

	if (city.get("current_production", {}) as Dictionary).is_empty():
		city["current_production"] = {"item_type": item_type, "item_id": item_id}
		var start_evs: Array[Dictionary] = [{"type": "production_changed", "city_id": cid, "item_type": item_type, "item_id": item_id}]
		_on_wonder_started_if_applicable(state, ruleset, city, item_type, item_id, start_evs)
		return _ok(start_evs)

	var q: Array = city.get("production_queue", []) as Array
	if q.size() >= 5:
		return _fail("Production queue is full (max 5 items).")
	if item_type == "building":
		if str((city["current_production"] as Dictionary).get("item_id", "")) == item_id:
			return _fail("Building is already under construction.")
		for qv: Variant in q:
			if str((qv as Dictionary).get("item_id", "")) == item_id:
				return _fail("Building is already in queue.")
	q.append({"item_type": item_type, "item_id": item_id})
	city["production_queue"] = q
	return _ok([{"type": "production_queued", "city_id": cid, "item_type": item_type, "item_id": item_id, "queue_size": q.size()}])


static func _cmd_remove_queued_production(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var idx: int = int(cmd.get("index", -1))
	if not state.cities.has(cid):
		return _fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city["nation_id"]) != state.get_active_nation_id():
		return _fail("City does not belong to active nation.")
	var q: Array = city.get("production_queue", []) as Array
	if idx < 0 or idx >= q.size():
		return _fail("Invalid queue index.")
	q.remove_at(idx)
	city["production_queue"] = q
	return _ok([{"type": "production_queue_updated", "city_id": cid, "queue_size": q.size()}])


static func _cmd_rush_buy(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var item_type: String = str(cmd.get("item_type", ""))
	var item_id: String = str(cmd.get("item_id", ""))
	if not state.cities.has(cid):
		return _fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(city["nation_id"]) != active_nid:
		return _fail("City does not belong to active nation.")
	if bool(city.get("is_puppet", false)):
		return _fail("Cannot rush-buy in a puppet city.")
	if not (item_type in ["unit", "building"]):
		return _fail("Can only rush-buy units or buildings.")
	if item_type == "building" and is_building_wonder(ruleset, item_id):
		return _fail("World Wonders must be constructed with Production and cannot be rush-bought.")

	var err: String = _validate_production_item(state, ruleset, city, item_type, item_id)
	if not err.is_empty():
		return _fail(err)

	var gold_cost: int = get_rush_buy_cost(state, ruleset, city, item_type, item_id)
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	if int(nation["treasury"]) < gold_cost:
		return _fail("Need %d treasury to rush-buy (have %d)." % [gold_cost, int(nation["treasury"])])

	nation["treasury"] = int(nation["treasury"]) - gold_cost
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	(nation["yield_stockpiles"] as Dictionary)[curr_yid] = int(nation["treasury"])

	var events: Array[Dictionary] = []
	if item_type == "building":
		var blist: Array = city.get("buildings", []) as Array
		blist.append(item_id)
		city["buildings"] = blist
		var updated_stats: Dictionary = get_city_combat_stats(state, ruleset, city)
		city["max_hp"] = int(updated_stats["max_hp"])
		city["hp"] = mini(int(city["max_hp"]), int(city["hp"]) + 25)
		events.append({"type": "building_completed", "city_id": cid, "building_id": item_id, "rushed": true, "gold_spent": gold_cost})
		trigger_eureka_check(state, ruleset, active_nid, "build_building", item_id, events)
	else:
		var u_spawn: Dictionary = _spawn_trained_unit(state, ruleset, city, item_id)
		recompute_visibility(state, ruleset, active_nid)
		events.append({"type": "unit_trained", "city_id": cid, "unit_id": str(u_spawn["id"]), "type_id": item_id, "rushed": true, "gold_spent": gold_cost})
		trigger_eureka_check(state, ruleset, active_nid, "train_unit", item_id, events)
		if str(ruleset.get_unit(item_id).get("role", "combat")) != "civilian":
			_check_city_state_quests(state, ruleset, active_nid, "train_units", events)
	return _ok(events)


static func _cmd_set_city_focus(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var focus: String = str(cmd.get("focus", "balanced"))
	if not state.cities.has(cid):
		return _fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city["nation_id"]) != state.get_active_nation_id():
		return _fail("City does not belong to active nation.")
	if not (focus in ["balanced", "food", "production", "gold", "science", "culture"]):
		return _fail("Invalid focus '%s'." % focus)
	city["focus"] = focus
	compute_city_yields(state, ruleset, city)
	return _ok([{"type": "city_focus_changed", "city_id": cid, "focus": focus}])


static func _cmd_buy_tile(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var cid: String = str(cmd.get("city_id", ""))
	var cell: Vector2i = Vector2i(int(cmd.get("x", -1)), int(cmd.get("y", -1)))
	if not state.cities.has(cid) or not state.is_valid_cell(cell):
		return _fail("Invalid city or tile.")
	var city: Dictionary = state.cities[cid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(city["nation_id"]) != active_nid:
		return _fail("City does not belong to active nation.")
	var tile: Dictionary = state.get_tile(cell)
	if not str(tile.get("owner_nation_id", "")).is_empty():
		return _fail("Tile is already owned.")
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var max_rad: int = maxi(2, int(ruleset.get_city_type(str(city.get("city_type_id", ""))).get("max_work_radius", ruleset.config.get("max_city_work_radius", 2))))
	if HexMath.hex_distance_map(cpos, cell, state.map_width, state.wrap_x, state.map_height, state.wrap_y) > max_rad:
		return _fail("Tile is beyond purchase radius.")

	var adjacent_owned: bool = false
	for nb: Vector2i in HexMath.get_neighbors(cell, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
		if str(state.get_tile(nb).get("owner_nation_id", "")) == active_nid:
			adjacent_owned = true
			break
	if not adjacent_owned:
		return _fail("Tile must border your territory.")

	var cost: int = get_tile_purchase_cost(state, ruleset, city, cell)
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	if int(nation["treasury"]) < cost:
		return _fail("Need %d treasury to purchase tile (have %d)." % [cost, int(nation["treasury"])])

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
	recompute_visibility(state, ruleset, active_nid)
	return _ok([{"type": "tile_purchased", "city_id": cid, "pos": [cell.x, cell.y], "gold_spent": cost}])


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
	nation["research_queue"] = []
	return _ok([{"type": "research_changed", "nation_id": active_nid, "tech_id": tech_id}])


static func compute_ordered_tech_path(ruleset: Ruleset, unlocked: Array, target_tech_id: String) -> Array[String]:
	## Returns topologically ordered unresearched prerequisites ending with target_tech_id.
	if not ruleset.technologies.has(target_tech_id) or unlocked.has(target_tech_id):
		return []
	var order: Array[String] = []
	var visiting: Dictionary = {}
	var visited: Dictionary = {}
	_dfs_tech_path(ruleset, unlocked, target_tech_id, visiting, visited, order)
	return order


static func _dfs_tech_path(
	ruleset: Ruleset,
	unlocked: Array,
	tid: String,
	visiting: Dictionary,
	visited: Dictionary,
	order: Array[String]
) -> void:
	if visited.has(tid) or visiting.has(tid) or unlocked.has(tid) or not ruleset.technologies.has(tid):
		return
	visiting[tid] = true
	var prereqs: Array[String] = []
	for p_v: Variant in ruleset.get_tech(tid).get("prerequisites", []):
		var pid: String = str(p_v)
		if ruleset.technologies.has(pid) and not unlocked.has(pid):
			prereqs.append(pid)
	prereqs.sort_custom(func(a: String, b: String) -> bool:
		var ta: Dictionary = ruleset.get_tech(a)
		var tb: Dictionary = ruleset.get_tech(b)
		var ea: int = ruleset.get_era_order(str(ta.get("era", "")))
		var eb: int = ruleset.get_era_order(str(tb.get("era", "")))
		if ea != eb:
			return ea < eb
		var ca: int = int(ta.get("cost", 30))
		var cb: int = int(tb.get("cost", 30))
		if ca != cb:
			return ca < cb
		return a < b
	)
	for pid: String in prereqs:
		_dfs_tech_path(ruleset, unlocked, pid, visiting, visited, order)
	visiting.erase(tid)
	visited[tid] = true
	order.append(tid)


static func _cmd_set_research_path(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var target_id: String = str(cmd.get("tech_id", ""))
	var tdef: Dictionary = ruleset.get_tech(target_id)
	if tdef.is_empty():
		return _fail("Unknown technology '%s'." % target_id)

	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	if unlocked.has(target_id):
		return _fail("Technology already researched.")

	var path: Array[String] = compute_ordered_tech_path(ruleset, unlocked, target_id)
	if path.is_empty():
		return _fail("Could not build valid research path to '%s'." % target_id)

	nation["current_tech_id"] = path[0]
	var q: Array[String] = []
	for i: int in range(1, path.size()):
		q.append(path[i])
	nation["research_queue"] = q
	return _ok([{"type": "research_path_set", "nation_id": active_nid, "tech_id": path[0], "target_tech_id": target_id, "path": path}])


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
		return _fail("Unit does not exist.")
	if not (stance in ["balanced", "fortify", "assault", "skirmish"]):
		return _fail("Invalid stance '%s'." % stance)
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return _fail("Unit does not belong to active nation.")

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
	return _ok(events)


static func _cmd_set_unit_sleep(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return _fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	if str(unit["nation_id"]) != state.get_active_nation_id():
		return _fail("Unit does not belong to active nation.")
	var do_sleep: bool = bool(cmd.get("sleeping", true))
	unit["sleeping"] = do_sleep
	unit["skipped_turn"] = false
	if do_sleep:
		unit["auto_explore"] = false
		unit["move_target"] = []
	return _ok([{"type": "unit_sleep_changed", "unit_id": uid, "sleeping": do_sleep}])


static func _cmd_skip_unit_turn(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return _fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	if str(unit["nation_id"]) != state.get_active_nation_id():
		return _fail("Unit does not belong to active nation.")
	unit["skipped_turn"] = true
	return _ok([{"type": "unit_skipped", "unit_id": uid}])


static func _cmd_set_unit_auto_explore(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return _fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return _fail("Unit does not belong to active nation.")
	var enabled: bool = bool(cmd.get("enabled", true))
	unit["auto_explore"] = enabled
	var events: Array[Dictionary] = [{"type": "unit_auto_explore_changed", "unit_id": uid, "enabled": enabled}]
	if enabled:
		unit["sleeping"] = false
		unit["skipped_turn"] = false
		unit["fortified"] = false
		unit["fortify_turns"] = 0
		unit["move_target"] = []
		if str(unit.get("stance", "balanced")) == "fortify":
			unit["stance"] = "balanced"
		if float(unit.get("moves_left", 0.0)) > 0.001 and not bool(unit.get("acted_this_turn", false)):
			_execute_auto_explore_turn(state, ruleset, unit, events)
	return _ok(events)


static func _cmd_set_unit_move_target(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return _fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return _fail("Unit does not belong to active nation.")
	var tx: int = int(cmd.get("x", -1))
	var ty: int = int(cmd.get("y", -1))
	if tx < 0 or ty < 0:
		unit["move_target"] = []
		return _ok([{"type": "unit_move_target_cleared", "unit_id": uid}])

	var target: Vector2i = Vector2i(tx, ty)
	if not state.is_valid_cell(target):
		return _fail("Target tile out of bounds.")
	if Vector2i(int(unit["x"]), int(unit["y"])) == target:
		unit["move_target"] = []
		return _ok([{"type": "unit_arrived", "unit_id": uid, "pos": [target.x, target.y]}])
	if not (state.get_tile(target).get("explored_by", []) as Array).has(active_nid):
		return _fail("Cannot set waypoint on an unexplored tile.")

	var path: Array[Vector2i] = HexPathfinder.find_multi_turn_path(state, ruleset, unit, target, true, 36)
	if path.is_empty():
		return _fail("No valid path to destination.")

	unit["move_target"] = [target.x, target.y]
	unit["sleeping"] = false
	unit["skipped_turn"] = false
	unit["auto_explore"] = false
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
	return _ok(events)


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
	recompute_visibility(state, ruleset, nid)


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


static func _execute_auto_explore_turn(state: GameState, ruleset: Ruleset, unit: Dictionary, events: Array[Dictionary]) -> void:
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
		var next_cell: Vector2i = HexPathfinder.find_auto_explore_step(state, ruleset, unit)
		if next_cell.x < 0:
			var still_has_frontier: bool = HexPathfinder.has_reachable_unexplored_frontier(state, ruleset, unit)
			var is_partial_moves: bool = stepped_this_turn or (float(unit.get("moves_left", 0.0)) < max_m - 0.001)
			if still_has_frontier and is_partial_moves:
				# Simply out of usable movement points for this turn (e.g., 0.5 move left on road or before rough terrain) —
				# KEEP auto_explore = true so the unit seamlessly resumes next turn without nagging the player!
				break
			unit["auto_explore"] = false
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
			events.append({"type": "unit_automation_paused", "unit_id": uid, "reason": "hostile_spotted"})
			state.record_turn_event(nid, "unit", "%s paused auto-explore — hostile right beside unit!" % uname, next_cell)
			break


static func _cmd_upgrade_unit(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return _fail("Unit does not exist.")
	var unit: Dictionary = state.units[uid] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit["nation_id"]) != active_nid:
		return _fail("Unit does not belong to active nation.")
	if float(unit["moves_left"]) <= 0.001 or bool(unit.get("acted_this_turn", false)):
		return _fail("Unit has already acted this turn.")

	var info: Dictionary = get_unit_upgrade_info(state, ruleset, unit)
	if not bool(info.get("ok", false)):
		return _fail(str(info.get("error", "Cannot upgrade.")))

	var gold_cost: int = int(info["gold_cost"])
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	if int(nation["treasury"]) < gold_cost:
		return _fail("Need %d treasury to upgrade (have %d)." % [gold_cost, int(nation["treasury"])])

	var old_type: String = str(unit["type_id"])
	var old_hp_ratio: float = float(unit["hp"]) / float(maxi(1, int(unit["max_hp"])))
	var next_id: String = str(info["next_type_id"])

	nation["treasury"] = int(nation["treasury"]) - gold_cost
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	(nation["yield_stockpiles"] as Dictionary)[curr_yid] = int(nation["treasury"])

	unit["type_id"] = next_id
	var new_max_hp: int = maxi(10, int(round(get_effective_unit_stat(state, ruleset, unit, "max_hp"))))
	unit["max_hp"] = new_max_hp
	unit["hp"] = clampi(int(round(float(new_max_hp) * old_hp_ratio)), 1, new_max_hp)
	unit["max_moves"] = maxf(1.0, get_effective_unit_stat(state, ruleset, unit, "moves"))
	unit["moves_left"] = 0.0
	unit["acted_this_turn"] = true
	var eff_str: int = int(round(get_effective_unit_stat(state, ruleset, unit, "strength")))
	var eff_rng: int = int(round(get_effective_unit_stat(state, ruleset, unit, "ranged_strength")))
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
	return _ok([{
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
	if str(udef.get("role", "combat")) == "civilian" or (int(udef.get("strength", 0)) <= 0 and int(udef.get("ranged_strength", 0)) <= 0):
		return _fail("Civilian units cannot receive combat promotions.")
	var req_err: String = _check_promotion_eligibility(ruleset, unit, pdef)
	if not req_err.is_empty():
		return _fail(req_err)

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
		"promotion_name": str(ruleset.get_promotion(pid).get("name", pid.capitalize())),
		"level": int(unit["level"]),
		"pos": [int(unit["x"]), int(unit["y"])],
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

	for excl: Variant in pdef.get("mutually_exclusive", []):
		var excl_id: String = str(excl)
		if active_policies.has(excl_id):
			var excl_name: String = str(ruleset.get_policy(excl_id).get("name", excl_id))
			return _fail("Mutually exclusive with adopted doctrine '%s'." % excl_name)

	var cost: int = get_scaled_cost(state, int(pdef.get("cost", 20)))
	if int(nation.get("policy_points", 0)) < cost:
		return _fail("Need %d policy points (have %d)." % [cost, int(nation.get("policy_points", 0))])

	nation["policy_points"] = int(nation["policy_points"]) - cost
	active_policies.append(pid)
	nation["active_policies"] = active_policies
	var events: Array[Dictionary] = [{
		"type": "policy_adopted",
		"nation_id": active_nid,
		"policy_id": pid,
	}]
	_apply_city_state_passive_influence(state, ruleset, active_nid, "passive_policy_inf", "adopted a Policy", events)
	return _ok(events)


static func _apply_war_declaration(state: GameState, attacker_nid: String, target_nid: String, events: Array[Dictionary], is_defensive_pact_trigger: bool = false) -> void:
	state.mark_met(attacker_nid, target_nid)
	var broke_truce: bool = state.is_truce_active(attacker_nid, target_nid)
	var was_ally: bool = state.get_relation(attacker_nid, target_nid) == "alliance"

	# Snapshot Defensive Pact guarantors for target_nid BEFORE set_relation cancels bilateral treaties
	var pact_guarantors: Array[String] = []
	if not is_defensive_pact_trigger and not state.is_raider_nation(attacker_nid) and not state.is_raider_nation(target_nid):
		for td: Dictionary in state.get_active_treaties_for(target_nid):
			if str(td.get("type", "")) != "defensive_pact":
				continue
			var partner: String = str(td["b"]) if str(td["a"]) == target_nid else str(td["a"])
			if partner == attacker_nid or partner == target_nid or state.is_raider_nation(partner):
				continue
			if not state.nations.has(partner) or bool((state.nations[partner] as Dictionary).get("eliminated", false)):
				continue
			if not state.are_at_war(partner, attacker_nid) and not pact_guarantors.has(partner):
				pact_guarantors.append(partner)

	state.set_relation(attacker_nid, target_nid, "war")
	var meta: Dictionary = state.get_diplomacy_meta(attacker_nid, target_nid)
	meta["war_start_turn"] = state.turn
	meta["truce_until"] = 0
	state.add_diplomacy_modifier(attacker_nid, target_nid, "declared_war", "Declared War", -25, state.turn + 30)

	# Sever international trade routes & resource deals between warring empires
	var kept_routes: Array[Dictionary] = []
	for r: Dictionary in state.trade_routes:
		var fc: Dictionary = state.cities.get(str(r.get("from_city_id", "")), {}) as Dictionary
		var tc: Dictionary = state.cities.get(str(r.get("to_city_id", "")), {}) as Dictionary
		var fnid: String = str(fc.get("nation_id", ""))
		var tnid: String = str(tc.get("nation_id", ""))
		var severed: bool = (fnid == attacker_nid and tnid == target_nid) or (fnid == target_nid and tnid == attacker_nid)
		if severed:
			events.append({"type": "trade_route_cancelled", "route_id": str(r.get("id", "")), "reason": "war"})
		else:
			kept_routes.append(r)
	state.trade_routes = kept_routes

	var kept_deals: Array[Dictionary] = []
	for d: Dictionary in state.resource_deals:
		var dn1: String = str(d.get("from_nation_id", ""))
		var dn2: String = str(d.get("to_nation_id", ""))
		var severed_d: bool = (dn1 == attacker_nid and dn2 == target_nid) or (dn1 == target_nid and dn2 == attacker_nid)
		if severed_d:
			events.append({"type": "resource_deal_ended", "resource_id": str(d.get("resource_id", "")), "reason": "war"})
		else:
			kept_deals.append(d)
	state.resource_deals = kept_deals

	var atk_n: Dictionary = state.nations[attacker_nid] as Dictionary
	if broke_truce or was_ally:
		atk_n["trust"] = maxi(0, int(atk_n.get("trust", 75)) - 25)
		state.add_diplomacy_modifier(attacker_nid, target_nid, "broke_truce", "Treacherous Betrayal", -35, state.turn + 50)
		for other_nid: String in state.nation_order:
			if other_nid != attacker_nid and other_nid != target_nid:
				state.add_diplomacy_modifier(attacker_nid, other_nid, "treachery_rep", "Broke Treaty With Rival", -15, state.turn + 25)

	events.append({
		"type": "diplomacy_changed",
		"a": attacker_nid,
		"b": target_nid,
		"status": "war",
		"broke_truce": broke_truce,
		"defensive_pact_trigger": is_defensive_pact_trigger,
	})
	if not is_defensive_pact_trigger:
		state.record_turn_event(target_nid, "diplomacy", "%s declared war!" % str(atk_n.get("name", attacker_nid)))

	# W4.5 Defensive Pact auto-trigger: guarantors honor their pact and join war against aggressor
	for partner_nid: String in pact_guarantors:
		if state.are_at_war(partner_nid, attacker_nid):
			continue
		var g_name: String = str((state.nations[partner_nid] as Dictionary).get("name", partner_nid))
		var d_name: String = str((state.nations[target_nid] as Dictionary).get("name", target_nid))
		var a_name: String = str(atk_n.get("name", attacker_nid))
		_apply_war_declaration(state, partner_nid, attacker_nid, events, true)
		events.append({
			"type": "defensive_pact_triggered",
			"guarantor": partner_nid,
			"defender": target_nid,
			"aggressor": attacker_nid,
		})
		state.record_turn_event(partner_nid, "diplomacy", "🛡 Defensive Pact honored! Joined war against %s to defend %s!" % [a_name, d_name])
		state.record_turn_event(target_nid, "diplomacy", "🛡 %s honored your Defensive Pact and declared war on %s!" % [g_name, a_name])
		state.record_turn_event(attacker_nid, "diplomacy", "🛡 Defensive Pact triggered! %s declared war to defend %s!" % [g_name, d_name])


static func _cmd_set_diplomacy(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var target_nid: String = str(cmd.get("target_nation_id", ""))
	var status: String = str(cmd.get("status", "peace"))
	if not state.nations.has(target_nid) or target_nid == active_nid or state.is_raider_nation(target_nid):
		return _fail("Invalid diplomacy target.")
	if not (status in ["peace", "war", "alliance"]):
		return _fail("Diplomacy status must be peace, war, or alliance.")
	state.mark_met(active_nid, target_nid)
	var events: Array[Dictionary] = []
	if status == "war":
		if state.are_at_war(active_nid, target_nid):
			return _fail("Already at war.")
		_apply_war_declaration(state, active_nid, target_nid, events)
		return _ok(events)
	elif status == "alliance":
		var op: Dictionary = state.get_diplomacy_opinion(active_nid, target_nid)
		if bool((state.nations[target_nid] as Dictionary).get("is_ai", false)) and int(op["score"]) < -15:
			return _fail("Rival refuses alliance (Opinion %d too low)." % int(op["score"]))
		state.set_relation(active_nid, target_nid, "alliance")
		state.add_diplomacy_modifier(active_nid, target_nid, "shared_pact", "Signed Alliance", 15, state.turn + 40)
	else:
		if state.are_at_war(active_nid, target_nid):
			var meta: Dictionary = state.get_diplomacy_meta(active_nid, target_nid)
			meta["truce_until"] = state.turn + 10
		state.set_relation(active_nid, target_nid, "peace")
	events.append({
		"type": "diplomacy_changed",
		"a": active_nid,
		"b": target_nid,
		"status": status,
	})
	return _ok(events)


static func _cmd_propose_truce(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var target_nid: String = str(cmd.get("target_nation_id", ""))
	var duration: int = clampi(int(cmd.get("turns", 10)), 5, 25)
	if not state.nations.has(target_nid) or target_nid == active_nid or state.is_raider_nation(target_nid):
		return _fail("Invalid truce target.")
	state.set_relation(active_nid, target_nid, "peace")
	var meta: Dictionary = state.get_diplomacy_meta(active_nid, target_nid)
	meta["truce_until"] = state.turn + duration
	var active_n: Dictionary = state.nations[active_nid] as Dictionary
	active_n["trust"] = mini(100, int(active_n.get("trust", 75)) + 5)
	return _ok([{
		"type": "truce_signed",
		"a": active_nid,
		"b": target_nid,
		"truce_until": int(meta["truce_until"]),
	}])


static func can_demand_capitulation(state: GameState, ruleset: Ruleset, overlord_nid: String, target_nid: String) -> Dictionary:
	if not state.nations.has(target_nid) or overlord_nid == target_nid or state.is_raider_nation(target_nid):
		return {"ok": false, "reason": "Invalid target."}
	var tn: Dictionary = state.nations[target_nid] as Dictionary
	if bool(tn.get("eliminated", false)) or not str(tn.get("vassal_of", "")).is_empty():
		return {"ok": false, "reason": "Target is already defeated or a vassal."}
	if not state.are_at_war(overlord_nid, target_nid):
		return {"ok": false, "reason": "Must be at war to demand capitulation."}

	var my_power: float = _compute_military_power(state, ruleset, overlord_nid)
	var target_power: float = _compute_military_power(state, ruleset, target_nid)
	var my_cities: int = state.get_nation_cities(overlord_nid).size()
	var target_cities: int = state.get_nation_cities(target_nid).size()
	var overwhelmed: bool = (my_power >= maxf(20.0, target_power * 2.0)) and (my_cities >= target_cities)
	if not overwhelmed:
		return {"ok": false, "reason": "Enemy still has %.0f military power vs your %.0f (need 2x dominance)." % [target_power, my_power]}
	return {"ok": true, "reason": "Enemy is overwhelmed and will accept Tributary Vassalage."}


static func _cmd_demand_capitulation(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var target_nid: String = str(cmd.get("target_nation_id", ""))
	var check: Dictionary = can_demand_capitulation(state, ruleset, active_nid, target_nid)
	if not bool(check.get("ok", false)):
		return _fail(str(check.get("reason", "Target refuses capitulation.")))

	var tn: Dictionary = state.nations[target_nid] as Dictionary
	tn["vassal_of"] = active_nid
	state.set_relation(active_nid, target_nid, "alliance")
	var meta: Dictionary = state.get_diplomacy_meta(active_nid, target_nid)
	meta["truce_until"] = state.turn + 20
	var events: Array[Dictionary] = [{
		"type": "nation_capitulated",
		"vassal_id": target_nid,
		"overlord_id": active_nid,
	}]
	state.record_turn_event(active_nid, "diplomacy", "%s capitulated as your Tributary Vassal!" % str(tn.get("name", target_nid)))
	_check_victory(state, ruleset, events)
	return _ok(events)


static func _compute_military_power(state: GameState, ruleset: Ruleset, nation_id: String) -> float:
	var power: float = 0.0
	for u: Dictionary in state.get_nation_units(nation_id):
		var s: float = maxf(get_effective_unit_stat(state, ruleset, u, "strength"), get_effective_unit_stat(state, ruleset, u, "ranged_strength"))
		var hp_r: float = float(u["hp"]) / float(maxi(1, int(u["max_hp"])))
		power += s * (0.4 + 0.6 * hp_r)
	return power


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


static func _cmd_establish_trade_route(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var from_cid: String = str(cmd.get("from_city_id", ""))
	var to_cid: String = str(cmd.get("to_city_id", ""))
	if from_cid.is_empty() or to_cid.is_empty() or from_cid == to_cid:
		return _fail("Select two distinct cities for a trade route.")
	if not state.cities.has(from_cid) or not state.cities.has(to_cid):
		return _fail("Origin or destination city does not exist.")
	var from_c: Dictionary = state.cities[from_cid] as Dictionary
	var to_c: Dictionary = state.cities[to_cid] as Dictionary
	if str(from_c["nation_id"]) != active_nid:
		return _fail("Origin city must belong to your empire.")
	var to_nid: String = str(to_c["nation_id"])
	if state.is_raider_nation(to_nid):
		return _fail("Cannot trade with raiders.")
	if to_nid != active_nid and state.are_at_war(active_nid, to_nid):
		return _fail("Cannot establish a trade route while at war.")

	var cap: int = get_nation_trade_route_cap(state, ruleset, active_nid)
	var owned_count: int = 0
	for r: Dictionary in state.trade_routes:
		if str(r.get("owner_nation_id", "")) == active_nid:
			owned_count += 1
			if str(r.get("from_city_id", "")) == from_cid and str(r.get("to_city_id", "")) == to_cid:
				return _fail("This trade route is already active.")
	if owned_count >= cap:
		return _fail("Trade route capacity reached (%d/%d). Unlock Currency, Compass, Banking, or Mercantile Charter." % [owned_count, cap])

	var calc: Dictionary = compute_trade_route_yields(state, ruleset, from_c, to_c)
	var rid: String = state.allocate_trade_route_id()
	var route: Dictionary = {
		"id": rid,
		"owner_nation_id": active_nid,
		"from_city_id": from_cid,
		"to_city_id": to_cid,
		"kind": str(calc["kind"]),
		"created_turn": state.turn,
	}
	state.trade_routes.append(route)
	if to_nid != active_nid:
		state.mark_met(active_nid, to_nid)
		state.add_diplomacy_modifier(active_nid, to_nid, "active_trade", "Active Trade Route", 8, state.turn + 20)
	state.record_turn_event(active_nid, "economy", "Established %s trade route: %s → %s" % [str(calc["kind"]).capitalize(), str(from_c["name"]), str(to_c["name"])])
	var tr_events: Array[Dictionary] = [{
		"type": "trade_route_established",
		"route_id": rid,
		"owner_nation_id": active_nid,
		"from_city_id": from_cid,
		"to_city_id": to_cid,
		"kind": str(calc["kind"]),
	}]
	trigger_eureka_check(state, ruleset, active_nid, "trade_route", "", tr_events)
	_check_city_state_quests(state, ruleset, active_nid, "establish_trade_route", tr_events)
	return _ok(tr_events)


static func _cmd_cancel_trade_route(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var rid: String = str(cmd.get("route_id", ""))
	for i: int in range(state.trade_routes.size()):
		var r: Dictionary = state.trade_routes[i]
		if str(r.get("id", "")) == rid and str(r.get("owner_nation_id", "")) == active_nid:
			state.trade_routes.remove_at(i)
			return _ok([{"type": "trade_route_cancelled", "route_id": rid, "reason": "cancelled"}])
	return _fail("Trade route not found.")


static func get_research_pact_bonus_mult(state: GameState, nation_id: String) -> float:
	if state == null or nation_id.is_empty():
		return 1.0
	for td: Dictionary in state.get_active_treaties_for(nation_id):
		if str(td.get("type", "")) != "research_pact":
			continue
		var other: String = str(td["b"]) if str(td["a"]) == nation_id else str(td["a"])
		if state.nations.has(other) and not bool((state.nations[other] as Dictionary).get("eliminated", false)) and not state.are_at_war(nation_id, other):
			return 1.15
	return 1.0


static func _cmd_diplomacy_treaty(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var target_nid: String = str(cmd.get("target_nation_id", ""))
	var t_type: String = str(cmd.get("treaty", ""))
	if not state.nations.has(target_nid) or target_nid == active_nid or state.is_raider_nation(target_nid):
		return _fail("Invalid treaty partner.")
	if not state.has_met(active_nid, target_nid):
		return _fail("You have not yet met this civilization.")
	if state.are_at_war(active_nid, target_nid):
		return _fail("Cannot sign treaties while at war.")
	if not (t_type in ["open_borders", "research_pact", "defensive_pact"]):
		return _fail("Unknown treaty type '%s'." % t_type)
	if state.has_treaty(t_type, active_nid, target_nid):
		return _fail("This treaty is already active.")

	var active_n: Dictionary = state.nations[active_nid] as Dictionary
	var target_n: Dictionary = state.nations[target_nid] as Dictionary
	var target_is_ai: bool = bool(target_n.get("is_ai", false))
	var op_score: int = int(state.get_diplomacy_opinion(active_nid, target_nid).get("score", 0))
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")

	if t_type == "open_borders":
		if target_is_ai and op_score < -10:
			return _fail("Partner refuses Open Borders (Opinion %d too low)." % op_score)
		var entry: Dictionary = state.add_treaty("open_borders", active_nid, target_nid, 20)
		state.record_turn_event(active_nid, "diplomacy", "Signed Open Borders with %s (20T)" % str(target_n.get("name", target_nid)))
		return _ok([{"type": "treaty_signed", "treaty": "open_borders", "a": active_nid, "b": target_nid, "expires_turn": int(entry["expires_turn"])}])

	if t_type == "research_pact":
		var cost: int = 40
		if int(active_n.get("treasury", 0)) < cost:
			return _fail("Need %d %s to fund a Research Pact." % [cost, ruleset.get_yield_short(curr_yid)])
		if int(target_n.get("treasury", 0)) < cost:
			return _fail("Partner cannot afford the %d %s Research Pact fee." % [cost, ruleset.get_yield_short(curr_yid)])
		if target_is_ai:
			if op_score < 0:
				return _fail("Partner refuses Research Pact (Opinion %d too low)." % op_score)
			var my_techs: int = (active_n.get("unlocked_techs", []) as Array).size()
			var their_techs: int = maxi(1, (target_n.get("unlocked_techs", []) as Array).size())
			if float(my_techs) > float(their_techs) * 1.25 + 2.0:
				return _fail("Partner declines Research Pact (you lead significantly in technology).")
		active_n["treasury"] = int(active_n["treasury"]) - cost
		target_n["treasury"] = int(target_n["treasury"]) - cost
		var entry2: Dictionary = state.add_treaty("research_pact", active_nid, target_nid, 25)
		state.record_turn_event(active_nid, "diplomacy", "Signed Research Pact (+15%% Science, 25T) with %s" % str(target_n.get("name", target_nid)))
		return _ok([{"type": "treaty_signed", "treaty": "research_pact", "a": active_nid, "b": target_nid, "cost": cost, "expires_turn": int(entry2["expires_turn"])}])

	# defensive_pact
	var runaway_nid: String = detect_runaway_leader(state, ruleset)
	var coalition_threat: bool = not runaway_nid.is_empty() and runaway_nid != active_nid and runaway_nid != target_nid
	var min_dp_op: int = -25 if coalition_threat else 0
	if target_is_ai and op_score < min_dp_op:
		return _fail("Partner refuses Defensive Pact (Opinion %d too low; need ≥ %d)." % [op_score, min_dp_op])
	var entry3: Dictionary = state.add_treaty("defensive_pact", active_nid, target_nid, 25)
	state.record_turn_event(active_nid, "diplomacy", "🛡 Signed Defensive Pact (25T) with %s" % str(target_n.get("name", target_nid)))
	state.record_turn_event(target_nid, "diplomacy", "🛡 Signed Defensive Pact (25T) with %s" % str(active_n.get("name", active_nid)))
	return _ok([{"type": "treaty_signed", "treaty": "defensive_pact", "a": active_nid, "b": target_nid, "expires_turn": int(entry3["expires_turn"])}])


static func pick_governor_production(state: GameState, ruleset: Ruleset, city: Dictionary) -> Dictionary:
	## Deterministic Personality-aware auto-production selector for City Governor (W3.4 + v0.3.5).
	return WorldSystems.pick_governor_production_with_personality(state, ruleset, city)


static func _cmd_city_set_governor(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var cid: String = str(cmd.get("city_id", ""))
	if not state.cities.has(cid):
		return _fail("City not found.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city.get("nation_id", "")) != active_nid:
		return _fail("Cannot toggle governor on another nation's city.")
	var enabled: bool = bool(cmd.get("enabled", not bool(city.get("governor", false))))
	if enabled:
		var gate: Dictionary = WorldSystems.is_governors_unlocked(state, ruleset, active_nid)
		if not bool(gate.get("unlocked", true)):
			return _fail("Research %s to unlock City Governors." % str(gate.get("required_tech_name", "Writing")))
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
	return _ok(events)


static func _cmd_city_set_rally_point(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var cid: String = str(cmd.get("city_id", ""))
	if not state.cities.has(cid):
		return _fail("City not found.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city.get("nation_id", "")) != active_nid:
		return _fail("Cannot set rally point on another nation's city.")
	var clear_rp: bool = bool(cmd.get("clear", false))
	if clear_rp:
		city["rally_point"] = []
		return _ok([{"type": "city_rally_point_changed", "city_id": cid, "rally_point": []}])
	var rx: int = int(cmd.get("x", -1))
	var ry: int = int(cmd.get("y", -1))
	var cell: Vector2i = Vector2i(rx, ry)
	if not state.is_valid_cell(cell):
		return _fail("Invalid rally tile.")
	var tdef: Dictionary = ruleset.get_terrain(str(state.get_tile(cell).get("terrain", "")))
	if not bool(tdef.get("passable", true)):
		return _fail("Cannot place Rally Point on impassable terrain.")
	city["rally_point"] = [rx, ry]
	return _ok([{"type": "city_rally_point_changed", "city_id": cid, "rally_point": [rx, ry]}])


static func _cmd_set_unit_auto_improve(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var uid: String = str(cmd.get("unit_id", ""))
	if not state.units.has(uid):
		return _fail("Unit not found.")
	var unit: Dictionary = state.units[uid] as Dictionary
	if str(unit.get("nation_id", "")) != active_nid:
		return _fail("Unit does not belong to active nation.")
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	if not AbilitiesDSL.has_flag(udef.get("abilities", []) as Array, "can_build_improvements"):
		return _fail("Only Builders/Workers can use Auto-Improve.")
	var enabled: bool = bool(cmd.get("enabled", true))
	if enabled:
		var gate: Dictionary = WorldSystems.is_auto_workers_unlocked(state, ruleset, active_nid)
		if not bool(gate.get("unlocked", true)):
			return _fail("Research %s to unlock Auto-Improve Workers." % str(gate.get("required_tech_name", "Masonry")))
	unit["auto_improve"] = enabled
	unit["auto_explore"] = false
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
	return _ok(events)


static func _cmd_set_army_move_target(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	## Sets a multi-turn march waypoint for an entire selected combat stack at once!
	var active_nid: String = state.get_active_nation_id()
	var raw_ids: Array = cmd.get("unit_ids", []) as Array
	var tx: int = int(cmd.get("x", -1))
	var ty: int = int(cmd.get("y", -1))
	var target: Vector2i = Vector2i(tx, ty)
	if not state.is_valid_cell(target):
		return _fail("Invalid destination.")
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
		return _fail("No units in army could chart path to destination.")
	return _ok(events)


static func _cmd_city_apply_template(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var cid: String = str(cmd.get("city_id", ""))
	if not state.cities.has(cid):
		return _fail("City not found.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city.get("nation_id", "")) != active_nid:
		return _fail("Cannot apply template to another nation's city.")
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
	return _ok([{"type": "template_applied", "city_id": cid, "added": added, "skipped": skipped}])


static func _cmd_diplomacy_trade(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var target_nid: String = str(cmd.get("target_nation_id", ""))
	var deal_kind: String = str(cmd.get("deal_kind", ""))
	if not state.nations.has(target_nid) or target_nid == active_nid or state.is_raider_nation(target_nid):
		return _fail("Invalid trade partner.")
	var target_n: Dictionary = state.nations[target_nid] as Dictionary
	if bool(target_n.get("eliminated", false)):
		return _fail("Cannot trade with an eliminated empire.")
	if state.are_at_war(active_nid, target_nid):
		return _fail("Cannot trade while at war.")

	var active_n: Dictionary = state.nations[active_nid] as Dictionary
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")

	if deal_kind == "gift_gold":
		var amount: int = clampi(int(cmd.get("amount", 50)), 25, 250)
		if int(active_n["treasury"]) < amount:
			return _fail("Need %d %s to send a gift (have %d)." % [amount, ruleset.get_yield_short(curr_yid), int(active_n["treasury"])])
		active_n["treasury"] = int(active_n["treasury"]) - amount
		target_n["treasury"] = int(target_n["treasury"]) + amount
		(active_n["yield_stockpiles"] as Dictionary)[curr_yid] = int(active_n["treasury"])
		(target_n["yield_stockpiles"] as Dictionary)[curr_yid] = int(target_n["treasury"])
		state.add_diplomacy_modifier(active_nid, target_nid, "gold_gift", "Diplomatic Gift", 15, state.turn + 25)
		state.record_turn_event(active_nid, "diplomacy", "Gifted %d %s to %s (+15 Opinion)" % [amount, ruleset.get_yield_short(curr_yid), str(target_n.get("name", target_nid))])
		return _ok([{"type": "diplomacy_trade_completed", "deal_kind": "gift_gold", "target_nation_id": target_nid, "amount": amount}])

	elif deal_kind == "buy_resource":
		var res_id: String = str(cmd.get("resource_id", ""))
		if not ruleset.resources.has(res_id):
			return _fail("Unknown resource '%s'." % res_id)
		if not nation_owns_improved_resource(state, target_nid, res_id):
			return _fail("%s does not have an improved %s deposit." % [str(target_n.get("name", target_nid)), str(ruleset.get_resource(res_id).get("name", res_id))])
		for d: Dictionary in state.resource_deals:
			if str(d.get("to_nation_id", "")) == active_nid and str(d.get("resource_id", "")) == res_id and int(d.get("turns_left", 0)) > 0:
				return _fail("Already importing %s." % str(ruleset.get_resource(res_id).get("name", res_id)))
		var cost: int = clampi(int(cmd.get("gold_cost", 60)), 20, 200)
		var duration: int = clampi(int(cmd.get("duration", 10)), 5, 25)
		if int(active_n["treasury"]) < cost:
			return _fail("Need %d %s to import %s (have %d)." % [cost, ruleset.get_yield_short(curr_yid), str(ruleset.get_resource(res_id).get("name", res_id)), int(active_n["treasury"])])
		active_n["treasury"] = int(active_n["treasury"]) - cost
		target_n["treasury"] = int(target_n["treasury"]) + cost
		(active_n["yield_stockpiles"] as Dictionary)[curr_yid] = int(active_n["treasury"])
		(target_n["yield_stockpiles"] as Dictionary)[curr_yid] = int(target_n["treasury"])
		state.resource_deals.append({
			"from_nation_id": target_nid,
			"to_nation_id": active_nid,
			"resource_id": res_id,
			"turns_left": duration,
			"gold_paid": cost,
		})
		state.add_diplomacy_modifier(active_nid, target_nid, "resource_trade", "Resource Trade Pact", 10, state.turn + duration)
		var rname: String = str(ruleset.get_resource(res_id).get("name", res_id))
		state.record_turn_event(active_nid, "diplomacy", "Imported %s from %s (%dT)" % [rname, str(target_n.get("name", target_nid)), duration])
		return _ok([{"type": "diplomacy_trade_completed", "deal_kind": "buy_resource", "target_nation_id": target_nid, "resource_id": res_id, "turns": duration, "gold_delta": -cost}])

	elif deal_kind == "sell_resource":
		var res_id: String = str(cmd.get("resource_id", ""))
		if not ruleset.resources.has(res_id):
			return _fail("Unknown resource '%s'." % res_id)
		if not nation_owns_improved_resource(state, active_nid, res_id):
			return _fail("You must control an improved %s deposit to export it." % str(ruleset.get_resource(res_id).get("name", res_id)))
		if nation_has_resource_access(state, ruleset, target_nid, res_id):
			return _fail("%s already has access to %s." % [str(target_n.get("name", target_nid)), str(ruleset.get_resource(res_id).get("name", res_id))])
		var target_gold: int = int(target_n.get("treasury", 0))
		var price: int = mini(55, target_gold)
		if price < 20:
			return _fail("%s cannot afford to import %s right now." % [str(target_n.get("name", target_nid)), str(ruleset.get_resource(res_id).get("name", res_id))])
		var duration: int = clampi(int(cmd.get("duration", 10)), 5, 25)
		target_n["treasury"] = target_gold - price
		active_n["treasury"] = int(active_n["treasury"]) + price
		(active_n["yield_stockpiles"] as Dictionary)[curr_yid] = int(active_n["treasury"])
		(target_n["yield_stockpiles"] as Dictionary)[curr_yid] = int(target_n["treasury"])
		state.resource_deals.append({
			"from_nation_id": active_nid,
			"to_nation_id": target_nid,
			"resource_id": res_id,
			"turns_left": duration,
			"gold_paid": price,
		})
		state.add_diplomacy_modifier(active_nid, target_nid, "resource_trade", "Resource Trade Pact", 10, state.turn + duration)
		var rname2: String = str(ruleset.get_resource(res_id).get("name", res_id))
		state.record_turn_event(active_nid, "diplomacy", "Exported %s to %s (+%d %s, %dT)" % [rname2, str(target_n.get("name", target_nid)), price, ruleset.get_yield_short(curr_yid), duration])
		return _ok([{"type": "diplomacy_trade_completed", "deal_kind": "sell_resource", "target_nation_id": target_nid, "resource_id": res_id, "turns": duration, "gold_delta": price}])

	return _fail("Unknown diplomacy trade kind '%s'." % deal_kind)


static func process_raider_round(state: GameState, ruleset: Ruleset, events: Array[Dictionary]) -> void:
	if not state.enable_raiders or not state.nations.has("__raiders__"):
		return
	var raider_id: String = "__raiders__"
	var raider_cfg: Dictionary = ruleset.config.get("raiders", {}) as Dictionary
	var interval: int = maxi(2, int(raider_cfg.get("spawn_interval_turns", 6)))

	# 1. Periodic camp spawning
	var camps: Array[Vector2i] = []
	for t: Dictionary in state.tiles:
		if bool(t.get("raider_camp", false)):
			camps.append(Vector2i(int(t["x"]), int(t["y"])))

	var active_raiders: Array[Dictionary] = state.get_nation_units(raider_id)
	var max_raiders: int = maxi(2, camps.size() * 2)
	if state.turn > 1 and (state.turn % interval) == 0 and not camps.is_empty():
		var count_now: int = active_raiders.size()
		for camp_cell: Vector2i in camps:
			if count_now >= max_raiders:
				break
			var spawn_cell: Vector2i = Vector2i(-1, -1)
			if state.get_enemy_units_at(camp_cell, raider_id).is_empty() and state.get_units_at(camp_cell).size() < 2:
				spawn_cell = camp_cell
			else:
				for nb: Vector2i in HexMath.get_neighbors(camp_cell, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
					var ntdef: Dictionary = ruleset.get_terrain(str(state.get_tile(nb).get("terrain", "")))
					if bool(ntdef.get("passable", true)) and state.get_units_at(nb).is_empty() and state.get_city_at(nb).is_empty():
						spawn_cell = nb
						break
			if spawn_cell.x >= 0:
				var tdom: String = str(ruleset.get_terrain(str(state.get_tile(spawn_cell).get("terrain", ""))).get("domain", "land"))
				var utype: String = _pick_raider_unit_for_turn(state, ruleset, raider_cfg, tdom)
				if not utype.is_empty():
					var su: Dictionary = spawn_unit_instance(state, ruleset, raider_id, utype, spawn_cell, 0)
					count_now += 1
					events.append({"type": "raider_spawned", "unit_id": str(su["id"]), "pos": [spawn_cell.x, spawn_cell.y]})

	# 2. Raider unit actions (attack adjacent prey or patrol near camps)
	var raider_ids: Array[String] = []
	for ru: Dictionary in state.get_nation_units(raider_id):
		raider_ids.append(str(ru["id"]))

	for ruid: String in raider_ids:
		if not state.units.has(ruid):
			continue
		var ru: Dictionary = state.units[ruid] as Dictionary
		var eff_m: float = maxf(1.0, get_effective_unit_stat(state, ruleset, ru, "moves"))
		ru["max_moves"] = eff_m
		ru["moves_left"] = eff_m
		ru["acted_this_turn"] = false
		var rpos: Vector2i = Vector2i(int(ru["x"]), int(ru["y"]))

		# Attack adjacent enemy unit if any
		var prey_id: String = ""
		for nb: Vector2i in HexMath.get_neighbors(rpos, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
			for eu: Dictionary in state.get_enemy_units_at(nb, raider_id):
				prey_id = str(eu["id"])
				break
			if not prey_id.is_empty():
				break

		if not prey_id.is_empty() and state.units.has(prey_id):
			var prev: Dictionary = CombatResolver.preview_unit_combat(state, ruleset, [ruid], prey_id)
			if bool(prev.get("ok", false)):
				var pdef: Dictionary = state.units[str(prev["primary_defender_id"])] as Dictionary
				var def_nid: String = str(pdef["nation_id"])
				var def_pos: Vector2i = Vector2i(int(pdef["x"]), int(pdef["y"]))
				var d_def: int = int(prev["dmg_to_defender"])
				var d_atk: int = int(prev["dmg_to_attacker"])
				pdef["hp"] = maxi(0, int(pdef["hp"]) - d_def)
				ru["hp"] = maxi(0, int(ru["hp"]) - d_atk)
				ru["moves_left"] = 0.0
				ru["acted_this_turn"] = true
				pdef["xp"] = int(pdef.get("xp", 0)) + 3
				var def_dead_r: bool = int(pdef["hp"]) <= 0
				var atk_dead_r: bool = int(ru["hp"]) <= 0
				var def_xp_need_r: int = get_xp_for_next_level(ruleset, int(pdef.get("level", 1)))
				var def_promo_r: bool = (not def_dead_r) and str(ruleset.get_unit(str(pdef["type_id"])).get("role", "combat")) != "civilian" and int(pdef.get("xp", 0)) >= def_xp_need_r and int(pdef.get("xp", 0)) - 3 < def_xp_need_r
				events.append({
					"type": "combat_resolved",
					"attacker_id": ruid,
					"defender_id": str(pdef["id"]),
					"attacker_type": str(ru["type_id"]),
					"defender_type": str(pdef["type_id"]),
					"attacker_nation_id": raider_id,
					"defender_nation_id": def_nid,
					"attacker_pos": [rpos.x, rpos.y],
					"dmg_to_defender": d_def,
					"dmg_to_attacker": d_atk,
					"defender_destroyed": def_dead_r,
					"attacker_destroyed": atk_dead_r,
					"attacker_xp_gain": 0,
					"defender_xp_gain": 3,
					"defender_leveled_up": def_promo_r,
					"is_ranged": bool(prev["is_ranged"]),
					"target_pos": [def_pos.x, def_pos.y],
				})
				state.record_turn_event(def_nid, "combat", "%s attacked your unit (-%d HP)!" % [str(raider_cfg.get("name", "Raiders")), d_def], def_pos)
				if int(pdef["hp"]) <= 0:
					state.units.erase(str(pdef["id"]))
					events.append({"type": "unit_destroyed", "unit_id": str(pdef["id"])})
				if int(ru["hp"]) <= 0:
					state.units.erase(ruid)
					events.append({"type": "unit_destroyed", "unit_id": ruid})
			continue

		# Camp garrison stays on its camp unless an extra raider is present or prey is within 3 tiles
		var on_camp: bool = bool(state.get_tile(rpos).get("raider_camp", false))
		var camp_guards: int = state.get_combat_units_at(rpos, ruleset, raider_id).size()
		var nearest_prey: Vector2i = Vector2i(-1, -1)
		var best_dist: int = 5
		for u_v: Variant in state.units.values():
			var ou: Dictionary = u_v as Dictionary
			if state.is_raider_nation(str(ou["nation_id"])):
				continue
			var opos: Vector2i = Vector2i(int(ou["x"]), int(ou["y"]))
			var d: int = HexMath.hex_distance_map(rpos, opos, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
			if d < best_dist:
				best_dist = d
				nearest_prey = opos
		if on_camp and camp_guards <= 1 and best_dist > 2:
			continue
		if nearest_prey.x >= 0:
			var reach: Dictionary = HexPathfinder.get_reachable_tiles(state, ruleset, ru)
			var step_cell: Vector2i = Vector2i(-1, -1)
			var step_best_d: int = best_dist
			for c_v: Variant in reach.keys():
				var cell: Vector2i = c_v as Vector2i
				if not state.get_city_at(cell).is_empty():
					continue
				var cd: int = HexMath.hex_distance_map(cell, nearest_prey, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
				if cd < step_best_d:
					step_best_d = cd
					step_cell = cell
			if step_cell.x >= 0:
				ru["x"] = step_cell.x
				ru["y"] = step_cell.y
				ru["moves_left"] = 0.0
				events.append({"type": "unit_moved", "unit_id": ruid, "from": [rpos.x, rpos.y], "to": [step_cell.x, step_cell.y]})


static func _pick_raider_unit_for_turn(state: GameState, ruleset: Ruleset, raider_cfg: Dictionary, tile_domain: String) -> String:
	for explicit_v: Variant in raider_cfg.get("unit_types", []):
		var eid: String = str(explicit_v)
		if ruleset.units.has(eid):
			return eid
	var candidates: Array[Dictionary] = []
	for uid_v: Variant in ruleset.units.keys():
		var uid: String = str(uid_v)
		var udef: Dictionary = ruleset.get_unit(uid)
		if str(udef.get("role", "combat")) == "civilian" or float(udef.get("strength", 0)) <= 0.0:
			continue
		var udom: String = str(udef.get("domain", "land"))
		if udom != tile_domain and udom != "all" and udom != "space" and udom != "air":
			continue
		candidates.append(udef)
	if candidates.is_empty():
		return ""
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("cost", 30)) < int(b.get("cost", 30))
	)
	var tier_idx: int = mini(candidates.size() - 1, int(state.turn / 25))
	return str(candidates[tier_idx].get("id", ""))


static func _cmd_end_turn(state: GameState, ruleset: Ruleset, _cmd: Dictionary) -> Dictionary:
	var events: Array[Dictionary] = []
	var finished_nid: String = state.get_active_nation_id()
	events.append({"type": "turn_ended", "nation_id": finished_nid, "turn": state.turn})

	var count: int = state.nation_order.size()
	if count == 0:
		return _fail("No nations in game.")

	var wrapped_round: bool = false
	var steps: int = 0
	while steps < count:
		state.active_nation_index += 1
		if state.active_nation_index >= count:
			state.active_nation_index = 0
			state.turn += 1
			wrapped_round = true
		var next_nid: String = state.get_active_nation_id()
		var next_n: Dictionary = state.nations[next_nid] as Dictionary
		if not bool(next_n.get("eliminated", false)):
			break
		steps += 1

	if wrapped_round:
		var expired_t: Array[Dictionary] = state.tick_treaties()
		for et: Dictionary in expired_t:
			events.append({"type": "treaty_expired", "treaty": str(et.get("type", "")), "a": str(et.get("a", "")), "b": str(et.get("b", ""))})
		# Tick down active diplomatic resource deals
		var remaining_deals: Array[Dictionary] = []
		for d: Dictionary in state.resource_deals:
			var tl: int = int(d.get("turns_left", 0)) - 1
			if tl > 0:
				d["turns_left"] = tl
				remaining_deals.append(d)
			else:
				events.append({"type": "resource_deal_ended", "resource_id": str(d.get("resource_id", "")), "reason": "expired"})
		state.resource_deals = remaining_deals
		# Run neutral raider camp spawning & raider tactical moves
		process_raider_round(state, ruleset, events)
		_tick_city_state_population_growth(state, ruleset)
		_check_victory(state, ruleset, events)
		if not state.winner_nation_id.is_empty():
			return _ok(events)

	var curr_nid: String = state.get_active_nation_id()
	if not bool((state.nations.get(curr_nid, {}) as Dictionary).get("eliminated", false)):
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
	var yids: Array[String] = ruleset.get_yield_ids()

	# 1. Process cities
	var stability_enabled: bool = state.is_mechanic_enabled("stability", ruleset, true)
	var stab_sum: int = 0
	var stab_city_cnt: int = 0
	for city: Dictionary in state.get_nation_cities(nation_id):
		var cpos_u: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
		if int(city.get("siege_breach_turns", 0)) > 0:
			city["siege_breach_turns"] = maxi(0, int(city["siege_breach_turns"]) - 1)
		if int(city.get("unrest_turns", 0)) > 0:
			var has_garr: bool = not state.get_combat_units_at(cpos_u, ruleset, nation_id).is_empty()
			city["unrest_turns"] = maxi(0, int(city["unrest_turns"]) - (2 if has_garr else 1))
		var cyields: Dictionary = compute_city_yields(state, ruleset, city)
		var is_puppet: bool = bool(city.get("is_puppet", false))
		if stability_enabled and not is_puppet:
			stab_sum += int(city.get("stability_score", 0))
			stab_city_cnt += 1
		for yk: String in yids:
			var val: int = int(cyields.get(yk, 0))
			if is_puppet and (yk == curr_yid or yk == sci_yid):
				val = int(round(float(val) * 0.75))
			empire_totals[yk] = int(empire_totals.get(yk, 0)) + val

		# City healing (blocked when Besieged!)
		var cstats: Dictionary = get_city_combat_stats(state, ruleset, city)
		city["max_hp"] = int(cstats["max_hp"])
		if not is_city_besieged(state, ruleset, city):
			city["hp"] = mini(int(city["max_hp"]), int(city["hp"]) + 8)
		city["attacked_this_turn"] = false
		city["attacks_used_this_turn"] = 0

		# Population growth (fresh water grants +15% faster growth)
		var pop: int = int(city["population"])
		var upkeep_per_pop: int = 1
		var sp_upkeep: Dictionary = sp_def.get("pop_upkeep", {}) as Dictionary
		if sp_upkeep.has(growth_yid):
			upkeep_per_pop = int(sp_upkeep[growth_yid])
		elif not ruleset.get_yield(growth_yid).is_empty():
			upkeep_per_pop = int(ruleset.get_yield(growth_yid).get("upkeep_per_pop", 1))

		var net_growth: int = int(cyields.get(growth_yid, 0)) - pop * upkeep_per_pop
		var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
		if net_growth > 0 and state.tile_has_fresh_water(cpos, ruleset):
			net_growth = maxi(net_growth + 1, int(round(float(net_growth) * 1.15)))
		city["food_stored"] = maxi(0, int(city["food_stored"]) + net_growth)
		var growth_need: int = food_needed_for_growth(ruleset, pop, state.speed_multiplier)
		if int(city["food_stored"]) >= growth_need:
			city["food_stored"] = int(city["food_stored"]) - growth_need
			city["population"] = pop + 1
			events.append({"type": "city_grew", "city_id": str(city["id"]), "population": int(city["population"])})
			state.record_turn_event(nation_id, "city", "%s grew to Pop %d" % [str(city["name"]), int(city["population"])], cpos)
			trigger_eureka_check(state, ruleset, nation_id, "pop_reached", str(int(city["population"])), events)

		# Organic single-tile Culture Border expansion (preferring resources & rivers)
		city["culture_stored"] = int(city.get("culture_stored", 0)) + maxi(0, int(cyields.get(exp_yid, 0)))
		var ct: Dictionary = ruleset.get_city_type(str(city.get("city_type_id", "")))
		var max_rad: int = maxi(2, int(ct.get("max_work_radius", ruleset.config.get("max_city_work_radius", 2))))
		if state.is_twist_enabled("one_city") and bool(city.get("is_capital", false)):
			max_rad += 1
		var border_need: int = get_scaled_cost(state, 18 + int(city.get("border_radius", 1)) * 10)
		if int(city["culture_stored"]) >= border_need:
			var claimed_cell: Vector2i = _pick_best_border_expansion_tile(state, ruleset, city, max_rad)
			if claimed_cell.x >= 0:
				city["culture_stored"] = int(city["culture_stored"]) - border_need
				var claimed_tile: Dictionary = state.get_tile(claimed_cell)
				claimed_tile["owner_nation_id"] = nation_id
				claimed_tile["owner_city_id"] = str(city["id"])
				var d: int = HexMath.hex_distance_map(cpos, claimed_cell, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
				if d > int(city.get("border_radius", 1)):
					city["border_radius"] = d
				events.append({"type": "borders_expanded", "city_id": str(city["id"]), "pos": [claimed_cell.x, claimed_cell.y], "radius": int(city["border_radius"])})

		_tick_city_goods(state, ruleset, city, events)

		# Puppet cities auto-pick cheap unbuilt economic buildings
		if is_puppet and (city.get("current_production", {}) as Dictionary).is_empty():
			var auto_b: String = _pick_puppet_building(ruleset, nation, city)
			if not auto_b.is_empty():
				city["current_production"] = {"item_type": "building", "item_id": auto_b}

		# Production progress + Queue Auto-Pop + Repeatable Projects
		var prod_order: Dictionary = city.get("current_production", {}) as Dictionary
		if not prod_order.is_empty():
			var prod_gain: int = maxi(1, int(cyields.get(prod_yid, 1)))
			var item_type: String = str(prod_order.get("item_type", ""))
			var item_id: String = str(prod_order.get("item_id", ""))
			if item_type == "project":
				var conv_amt: int = maxi(1, int(round(float(prod_gain) * 0.6)))
				if item_id == "project_gold":
					empire_totals[curr_yid] = int(empire_totals.get(curr_yid, 0)) + conv_amt
				elif item_id == "project_science":
					empire_totals[sci_yid] = int(empire_totals.get(sci_yid, 0)) + conv_amt
				elif item_id == "project_culture":
					empire_totals[exp_yid] = int(empire_totals.get(exp_yid, 0)) + conv_amt
			else:
				city["production_stored"] = int(city["production_stored"]) + prod_gain
				var final_cost: int = get_item_production_cost(state, ruleset, nation_id, item_type, item_id)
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
						trigger_eureka_check(state, ruleset, nation_id, "build_building", item_id, events)
						if is_building_wonder(ruleset, item_id):
							_complete_wonder_if_applicable(state, ruleset, city, item_id, events)
							trigger_eureka_check(state, ruleset, nation_id, "build_wonder", item_id, events)
							_check_city_state_quests(state, ruleset, nation_id, "build_wonder", events)
							WorldSystems.grant_hero_momentum(state, nation_id, 25)
						else:
							state.record_turn_event(nation_id, "build", "%s completed %s" % [str(city["name"]), str(ruleset.get_building(item_id).get("name", item_id))], cpos)
					elif item_type == "unit":
						var u_spawn: Dictionary = _spawn_trained_unit(state, ruleset, city, item_id)
						events.append({"type": "unit_trained", "city_id": str(city["id"]), "unit_id": str(u_spawn["id"]), "type_id": item_id})
						state.record_turn_event(nation_id, "build", "%s trained %s" % [str(city["name"]), str(ruleset.get_unit(item_id).get("name", item_id))], cpos)
						trigger_eureka_check(state, ruleset, nation_id, "train_unit", item_id, events)
						if str(ruleset.get_unit(item_id).get("role", "combat")) != "civilian":
							_check_city_state_quests(state, ruleset, nation_id, "train_units", events)
					# Pop next queued item automatically
					var q: Array = city.get("production_queue", []) as Array
					while not q.is_empty():
						var nxt: Dictionary = q.pop_front() as Dictionary
						var nxt_t: String = str(nxt.get("item_type", ""))
						var nxt_id: String = str(nxt.get("item_id", ""))
						if _validate_production_item(state, ruleset, city, nxt_t, nxt_id).is_empty():
							city["current_production"] = nxt
							_on_wonder_started_if_applicable(state, ruleset, city, nxt_t, nxt_id, events)
							break
					city["production_queue"] = q
					if (city.get("current_production", {}) as Dictionary).is_empty() and bool(city.get("governor", false)) and not bool(city.get("is_puppet", false)):
						var gov_pick: Dictionary = pick_governor_production(state, ruleset, city)
						if not gov_pick.is_empty():
							city["current_production"] = gov_pick
							events.append({"type": "governor_queued", "city_id": str(city["id"]), "item_type": str(gov_pick["item_type"]), "item_id": str(gov_pick["item_id"])})

	# 1a. Metropolis Improvement Takeover: large cities absorb improvements from smaller neighbors
	_process_city_improvement_takeovers(state, ruleset, nation_id, events)

	# 1b. International Trade Route, Luxury Resource & City-State Suzerain Empire Bonuses
	_add_yields(empire_totals, get_nation_international_trade_yields(state, ruleset, nation_id), yids)
	_add_yields(empire_totals, get_nation_luxury_bonus_yields(state, ruleset, nation_id), yids)
	_add_yields(empire_totals, get_nation_suzerain_yields(state, ruleset, nation_id), yids)

	# 1c. Active Research Pact (+15% Science while at peace)
	var rp_mult: float = get_research_pact_bonus_mult(state, nation_id)
	if rp_mult > 1.0 and int(empire_totals.get(sci_yid, 0)) > 0:
		empire_totals[sci_yid] = int(round(float(empire_totals[sci_yid]) * rp_mult))

	# 2. Optional transparent AI Handicap (supports Adaptive Difficulty dynamic scaling!)
	WorldSystems.update_adaptive_difficulty(state, ruleset)
	var eff_ai_hc: int = state.get_effective_ai_handicap_pct()
	if bool(nation.get("is_ai", false)) and eff_ai_hc != 0:
		var mult: float = maxf(0.8, 1.0 + float(eff_ai_hc) / 100.0)
		for yk: String in ruleset.get_yield_ids():
			if int(empire_totals.get(yk, 0)) > 0:
				empire_totals[yk] = int(round(float(empire_totals[yk]) * mult))

	# 3. Unit Gold Upkeep & Vassal Tribute (25% Gold & Science to Overlord)
	var unit_upkeep: int = compute_nation_unit_upkeep(state, ruleset, nation_id)
	empire_totals[curr_yid] = int(empire_totals.get(curr_yid, 0)) - unit_upkeep

	var overlord_id: String = str(nation.get("vassal_of", ""))
	if not overlord_id.is_empty() and state.nations.has(overlord_id) and not bool((state.nations[overlord_id] as Dictionary).get("eliminated", false)):
		var gold_trib: int = maxi(0, int(floor(float(maxi(0, int(empire_totals.get(curr_yid, 0)))) * 0.25)))
		var sci_trib: int = maxi(0, int(floor(float(maxi(0, int(empire_totals.get(sci_yid, 0)))) * 0.25)))
		empire_totals[curr_yid] = int(empire_totals[curr_yid]) - gold_trib
		empire_totals[sci_yid] = int(empire_totals[sci_yid]) - sci_trib
		var ov: Dictionary = state.nations[overlord_id] as Dictionary
		ov["treasury"] = int(ov["treasury"]) + gold_trib
		ov["science_progress"] = int(ov.get("science_progress", 0)) + sci_trib

	# 4. Update treasury, deficit rule, stockpiles, policy points, and research
	var stockpiles: Dictionary = nation.get("yield_stockpiles", ruleset.make_zero_yields()) as Dictionary
	for yk: String in ruleset.get_yield_ids():
		if yk != curr_yid:
			stockpiles[yk] = maxi(0, int(stockpiles.get(yk, 0)) + int(empire_totals.get(yk, 0)))

	var next_treasury: int = int(nation["treasury"]) + int(empire_totals.get(curr_yid, 0))
	var sci_gain: int = maxi(0, int(empire_totals.get(sci_yid, 0)))
	if next_treasury < 0:
		var deficit: int = -next_treasury
		nation["treasury"] = 0
		sci_gain = maxi(0, sci_gain - deficit)
		nation["deficit_turns"] = int(nation.get("deficit_turns", 0)) + 1
	else:
		nation["treasury"] = next_treasury
		nation["deficit_turns"] = 0
	stockpiles[curr_yid] = int(nation["treasury"])
	nation["yield_stockpiles"] = stockpiles
	nation["policy_points"] = int(nation.get("policy_points", 0)) + maxi(0, int(empire_totals.get(exp_yid, 0)))

	var curr_tech: String = str(nation.get("current_tech_id", ""))
	if not curr_tech.is_empty() and ruleset.technologies.has(curr_tech):
		var tdef: Dictionary = ruleset.get_tech(curr_tech)
		nation["science_progress"] = int(nation.get("science_progress", 0)) + maxi(1, sci_gain)
		var tcost: int = get_tech_research_cost(state, ruleset, nation_id, curr_tech)
		if int(nation["science_progress"]) >= tcost:
			nation["science_progress"] = int(nation["science_progress"]) - tcost
			var unlocked: Array = nation.get("unlocked_techs", []) as Array
			if not unlocked.has(curr_tech):
				unlocked.append(curr_tech)
			nation["unlocked_techs"] = unlocked
			nation["current_tech_id"] = ""
			var rq: Array = nation.get("research_queue", []) as Array
			while not rq.is_empty():
				var nxt_tid: String = str(rq.pop_front())
				if unlocked.has(nxt_tid) or not ruleset.technologies.has(nxt_tid):
					continue
				var prereqs_met: bool = true
				for pv: Variant in ruleset.get_tech(nxt_tid).get("prerequisites", []):
					if not unlocked.has(str(pv)):
						prereqs_met = false
						break
				if prereqs_met:
					nation["current_tech_id"] = nxt_tid
					break
			nation["research_queue"] = rq
			var new_era: String = str(tdef.get("era", nation.get("era_id", "ancient")))
			if ruleset.get_era_order(new_era) > ruleset.get_era_order(str(nation.get("era_id", "ancient"))):
				nation["era_id"] = new_era
				WorldSystems.grant_hero_momentum(state, nation_id, 18)
			events.append({"type": "tech_completed", "nation_id": nation_id, "tech_id": curr_tech, "era_id": str(nation["era_id"])})
			state.record_turn_event(nation_id, "tech", "Researched %s!" % str(tdef.get("name", curr_tech)))
			_apply_city_state_passive_influence(state, ruleset, nation_id, "passive_tech_inf", "researched a Tech", events)

	# 4b. Empire Stability Streak & Golden Age countdown (W4.1)
	if stability_enabled:
		var stab_cfg: Dictionary = ruleset.config.get("stability", {}) as Dictionary
		var ga_thresh: float = float(stab_cfg.get("golden_age_avg_threshold", 5))
		var ga_streak_req: int = maxi(1, int(stab_cfg.get("golden_age_streak_turns", 3)))
		var ga_dur: int = maxi(1, int(stab_cfg.get("golden_age_duration", 10)))
		var ga_left: int = int(nation.get("golden_age_turns", 0))
		if ga_left > 0:
			nation["golden_age_turns"] = ga_left - 1
			if ga_left - 1 == 0:
				events.append({"type": "golden_age_ended", "nation_id": nation_id})
				state.record_turn_event(nation_id, "city", "Your Golden Age has concluded.")
		elif stab_city_cnt > 0:
			var avg_stab: float = float(stab_sum) / float(stab_city_cnt)
			if avg_stab >= ga_thresh:
				var streak: int = int(nation.get("stability_streak", 0)) + 1
				if streak >= ga_streak_req:
					nation["stability_streak"] = 0
					nation["golden_age_turns"] = ga_dur
					WorldSystems.grant_hero_momentum(state, nation_id, 20)
					events.append({"type": "golden_age_started", "nation_id": nation_id, "turns": ga_dur})
					state.record_turn_event(nation_id, "wonder", "🌟 Golden Age begun (%dT: +1 Culture/city, +10%% Gold)!" % ga_dur)
				else:
					nation["stability_streak"] = streak
			else:
				nation["stability_streak"] = 0

	# 4c. Narrative Era Dilemmas + Post-Turn-20 Random Adaptive World Events (W4.2 + v0.3.5)
	_evaluate_nation_dilemmas(state, ruleset, nation_id, events)
	WorldSystems.try_roll_world_event(state, ruleset, nation_id, events)
	# 4d. Random Great Hero Recruitment (v0.3.5, Turn >= 12) + Active AI Surrender Offers
	WorldSystems.try_spawn_random_hero(state, ruleset, nation_id, events, false)
	if not bool(nation.get("is_ai", false)):
		WorldSystems.check_ai_surrender_offer(state, ruleset, nation_id, events)

	# 5. Reset unit moves, advance fortify ramp, apply healing (incl. Field Medic aura), auto-wake & run automated orders
	var friendly_heal: int = int(ruleset.config.get("base_heal_friendly", 15))
	var neutral_heal: int = int(ruleset.config.get("base_heal_neutral", 10))
	var nation_units: Array[Dictionary] = state.get_nation_units(nation_id)
	# Precompute adjacent_heal aura cells from friendly Field Medics
	var medic_aura_by_cell: Dictionary = {} # Vector2i -> max heal bonus
	for mu: Dictionary in nation_units:
		var mu_ab: Array = collect_unit_abilities(state, ruleset, mu)
		var adj_h: int = AbilitiesDSL.get_adjacent_heal_bonus(mu_ab)
		if adj_h > 0:
			var mpos: Vector2i = Vector2i(int(mu["x"]), int(mu["y"]))
			var mcells: Array[Vector2i] = [mpos]
			mcells.append_array(HexMath.get_neighbors(mpos, state.map_width, state.map_height, state.wrap_x, state.wrap_y))
			for mc: Vector2i in mcells:
				if adj_h > int(medic_aura_by_cell.get(mc, 0)):
					medic_aura_by_cell[mc] = adj_h
	for unit: Dictionary in nation_units:
		var eff_moves: float = maxf(1.0, get_effective_unit_stat(state, ruleset, unit, "moves"))
		unit["max_moves"] = eff_moves
		unit["moves_left"] = eff_moves
		unit["acted_this_turn"] = false
		unit["attacks_this_turn"] = 0
		unit["skipped_turn"] = false
		if int(unit.get("hero_power_cd", 0)) > 0:
			unit["hero_power_cd"] = maxi(0, int(unit["hero_power_cd"]) - 1)
		if bool(unit.get("fortified", false)):
			unit["fortify_turns"] = mini(2, int(unit.get("fortify_turns", 1)) + 1)
		if int(unit["hp"]) < int(unit["max_hp"]):
			var u_ab: Array = collect_unit_abilities(state, ruleset, unit)
			var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
			var tile: Dictionary = state.get_tile(pos)
			var heal_amt: int = 0
			var in_city: bool = not str(tile.get("city_id", "")).is_empty() and str(tile.get("owner_nation_id", "")) == nation_id
			if bool(unit.get("fortified", false)) or AbilitiesDSL.has_flag(u_ab, "heals_every_turn") or in_city:
				if in_city:
					heal_amt = friendly_heal + 10
				else:
					heal_amt = friendly_heal if str(tile.get("owner_nation_id", "")) == nation_id else neutral_heal
			heal_amt += AbilitiesDSL.get_turn_start_heal_bonus(u_ab)
			# Adjacent Field Medic aura (do not double-count unit's own self-heal if already counted via on_turn_start:heal)
			var aura_h: int = int(medic_aura_by_cell.get(pos, 0))
			if aura_h > 0 and AbilitiesDSL.get_adjacent_heal_bonus(u_ab) <= 0:
				heal_amt += aura_h
			if heal_amt > 0:
				unit["hp"] = mini(int(unit["max_hp"]), int(unit["hp"]) + heal_amt)

	recompute_visibility(state, ruleset, nation_id)
	var is_ai_turn: bool = bool(nation.get("is_ai", false))
	for unit: Dictionary in nation_units:
		var uid: String = str(unit["id"])
		if not state.units.has(uid):
			continue
		var upos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
		var uname: String = str(ruleset.get_unit(str(unit["type_id"])).get("name", unit["type_id"]))
		if bool(unit.get("sleeping", false)) and _has_nearby_hostile(state, ruleset, unit, 2):
			unit["sleeping"] = false
			events.append({"type": "unit_woken", "unit_id": uid, "pos": [upos.x, upos.y]})
			state.record_turn_event(nation_id, "unit", "%s woke — enemy nearby!" % uname, upos)
		elif not is_ai_turn:
			if not (unit.get("move_target", []) as Array).is_empty():
				if _has_nearby_hostile(state, ruleset, unit, 2):
					unit["move_target"] = []
					events.append({"type": "unit_automation_paused", "unit_id": uid, "reason": "hostile_spotted"})
					state.record_turn_event(nation_id, "unit", "%s halted — enemy nearby!" % uname, upos)
				else:
					_execute_waypoint_turn(state, ruleset, unit, events)
			elif bool(unit.get("auto_improve", false)):
				WorldSystems.execute_auto_improve_turn(state, ruleset, unit, events)
			elif bool(unit.get("auto_explore", false)):
				if _should_pause_auto_explore_for_danger(state, ruleset, unit):
					unit["auto_explore"] = false
					events.append({"type": "unit_automation_paused", "unit_id": uid, "reason": "hostile_spotted"})
					state.record_turn_event(nation_id, "unit", "%s paused explore — hostile right beside unit!" % uname, upos)
				else:
					_execute_auto_explore_turn(state, ruleset, unit, events)

	events.append({
		"type": "turn_started",
		"nation_id": nation_id,
		"turn": state.turn,
		"yields": empire_totals,
	})


static func compute_nation_unit_upkeep(state: GameState, ruleset: Ruleset, nation_id: String) -> int:
	var upkeep: int = 0
	var free_units: int = int(ruleset.config.get("free_unit_upkeep_count", 2))
	var combat_count: int = 0
	for u: Dictionary in state.get_nation_units(nation_id):
		var udef: Dictionary = ruleset.get_unit(str(u["type_id"]))
		if str(udef.get("role", "combat")) == "civilian":
			continue
		combat_count += 1
		if combat_count > free_units:
			upkeep += int(udef.get("upkeep", 1))
	return upkeep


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
	_add_yields(out, tdef.get("yields", {}), yids)
	if not fid.is_empty():
		_add_yields(out, ruleset.get_feature(fid).get("yields", {}), yids)
	if not rid.is_empty():
		_add_yields(out, ruleset.get_resource(rid).get("yields", {}), yids)
	if not imp_id.is_empty():
		_add_yields(out, ruleset.get_improvement(imp_id).get("yields", {}), yids)
	var nw_id: String = str(tile.get("natural_wonder", ""))
	if not nw_id.is_empty():
		_add_yields(out, ruleset.get_natural_wonder(nw_id).get("yields", {}), yids)
	# River adjacency bonus (+1 growth yield on passable land)
	if int(tile.get("river_edges", 0)) != 0 and str(tdef.get("domain", "land")) == "land" and bool(tdef.get("passable", true)):
		var growth_y: String = ruleset.get_yield_id_for_role("growth", "food")
		if out.has(growth_y):
			out[growth_y] = int(out[growth_y]) + 1
	if not owner_abilities.is_empty():
		_add_yields(out, AbilitiesDSL.evaluate_tile_yield_bonus(owner_abilities, tid, fid, rid, yids), yids)
	return out


static func compute_tile_yields_with_city_pop(ruleset: Ruleset, tile: Dictionary, city_pop: int, owner_abilities: Array = []) -> Dictionary:
	var out: Dictionary = compute_tile_yields(ruleset, tile, owner_abilities)
	var pop_bonus: Dictionary = compute_improvement_pop_bonus(ruleset, tile, city_pop)
	if not pop_bonus.is_empty():
		_add_yields(out, pop_bonus, ruleset.get_yield_ids())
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
		recompute_visibility(state, ruleset, str(vnid_v))


static func compute_city_yields(state: GameState, ruleset: Ruleset, city: Dictionary) -> Dictionary:
	var yids: Array[String] = ruleset.get_yield_ids()
	var out: Dictionary = ruleset.make_zero_yields()

	var ct: Dictionary = ruleset.get_city_type(str(city.get("city_type_id", "")))
	var base_city_y: Dictionary = ct.get("base_yields", ruleset.config.get("base_city_yields", {})) as Dictionary
	_add_yields(out, base_city_y, yids)

	var nid: String = str(city["nation_id"])
	var cid_self: String = str(city.get("id", ""))
	var pop: int = int(city.get("population", 1))
	var all_abilities: Array = collect_nation_abilities(state, ruleset, nid)
	all_abilities.append_array(ct.get("abilities", []))

	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	var sci_yid: String = ruleset.get_yield_id_for_role("research", "science")
	var focus_yid: String = _focus_to_yield_id(ruleset, str(city.get("focus", "balanced")))

	var maintenance_cost: int = 0
	for bid_var: Variant in city.get("buildings", []):
		var bdef: Dictionary = ruleset.get_building(str(bid_var))
		_add_yields(out, bdef.get("yields", {}), yids)
		maintenance_cost += int(bdef.get("maintenance", 0))
		all_abilities.append_array(bdef.get("abilities", []))

	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	_add_yields(out, compute_tile_yields(ruleset, state.get_tile(cpos), all_abilities), yids)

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
		if not cid_self.is_empty() and get_controlling_city_id(state, cell) != cid_self:
			continue
		var ty: Dictionary = compute_tile_yields_with_city_pop(ruleset, t, pop, all_abilities)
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
		_add_yields(out, awe["yields"] as Dictionary, yids)
		var awc: Vector2i = awe["cell"] as Vector2i
		worked_coords.append([awc.x, awc.y])
	for ch: Dictionary in chosen:
		_add_yields(out, ch["yields"] as Dictionary, yids)
		var cc: Vector2i = ch["cell"] as Vector2i
		worked_coords.append([cc.x, cc.y])
	city["worked_tiles"] = worked_coords
	city["auto_worked_count"] = auto_worked_entries.size()

	if out.has(sci_yid):
		out[sci_yid] = int(out[sci_yid]) + pop
	_add_yields(out, AbilitiesDSL.evaluate_yield_per_pop(all_abilities, pop, yids), yids)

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
				var calc: Dictionary = compute_trade_route_yields(state, ruleset, city, tc)
				_add_yields(out, calc["sender_yields"], yids)

	# W4.3 Maritime City-State Suzerain Food bonus
	var cs_bon: Dictionary = get_nation_suzerain_bonuses(state, ruleset, nid)
	var cs_food: int = int(cs_bon.get("capital_food", 0)) if bool(city.get("is_capital", false)) else int(cs_bon.get("other_city_food", 0))
	if cs_food > 0:
		var growth_yid_cs: String = ruleset.get_yield_id_for_role("growth", "food")
		if out.has(growth_yid_cs):
			out[growth_yid_cs] = int(out[growth_yid_cs]) + cs_food

	# W4.1 City Stability & Golden Age yield modifiers (skipped when stability mechanic is disabled)
	if state.is_mechanic_enabled("stability", ruleset, true):
		var growth_yid_s: String = ruleset.get_yield_id_for_role("growth", "food")
		var prod_yid_s: String = ruleset.get_yield_id_for_role("production", "production")
		var exp_yid_s: String = ruleset.get_yield_id_for_role("expansion", "culture")
		var net_food_s: int = int(out.get(growth_yid_s, 0)) - pop
		var stab: Dictionary = compute_city_stability(state, ruleset, city, net_food_s)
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
	return out


static func compute_city_stability(state: GameState, ruleset: Ruleset, city: Dictionary, net_food_opt: int = -9999) -> Dictionary:
	## Deterministic City Stability (-10..+10) with itemized positive/negative reasons (W4.1).
	var reasons: Array[Dictionary] = []
	if state == null or ruleset == null or city.is_empty():
		return {"score": 0, "band": "stable", "reasons": reasons}
	var nid: String = str(city.get("nation_id", ""))
	var cpos: Vector2i = Vector2i(int(city.get("x", 0)), int(city.get("y", 0)))
	var stab_cfg: Dictionary = ruleset.config.get("stability", {}) as Dictionary
	var score: int = 0

	# 1. Unique accessible Luxury resources (+2 each, cap +6)
	var acc_res: Dictionary = get_nation_accessible_resources(state, ruleset, nid)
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
	var b_stab: int = AbilitiesDSL.get_city_stability_bonus(collect_nation_abilities(state, ruleset, nid))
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


static func recompute_visibility(state: GameState, ruleset: Ruleset, nation_id: String) -> void:
	for tile: Dictionary in state.tiles:
		var vis: Array = tile["visible_by"] as Array
		if vis.has(nation_id):
			vis.erase(nation_id)

	var reveal_sources: Array[Dictionary] = []
	for u: Dictionary in state.get_nation_units(nation_id):
		var sight: int = maxi(1, int(round(get_effective_unit_stat(state, ruleset, u, "sight"))))
		var upos: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
		if str(state.get_tile(upos).get("terrain", "")) == "hills":
			sight += 1
		reveal_sources.append({"pos": upos, "sight": sight})
	for c: Dictionary in state.get_nation_cities(nation_id):
		reveal_sources.append({
			"pos": Vector2i(int(c["x"]), int(c["y"])),
			"sight": maxi(2, int(c.get("border_radius", 1)) + 1),
		})

	for src: Dictionary in reveal_sources:
		for cell: Vector2i in HexMath.get_spiral(src["pos"] as Vector2i, int(src["sight"]), state.map_width, state.map_height, state.wrap_x, state.wrap_y):
			var t: Dictionary = state.get_tile(cell)
			var vis: Array = t["visible_by"] as Array
			var exp_arr: Array = t["explored_by"] as Array
			if not vis.has(nation_id):
				vis.append(nation_id)
			if not exp_arr.has(nation_id):
				exp_arr.append(nation_id)
			if not str(t.get("natural_wonder", "")).is_empty():
				var nw_evs: Array[Dictionary] = []
				WorldSystems.check_natural_wonder_discovery(state, ruleset, nation_id, cell, nw_evs)

	discover_nations_in_visibility(state, nation_id, ruleset)


static func discover_nations_in_visibility(state: GameState, nation_id: String, ruleset: Ruleset = null) -> void:
	## Marks any foreign non-raider civilization or independent City-State met as soon as it
	## enters nation_id's live vision, logging First Contact (and granting City-State Gold).
	if state == null or nation_id.is_empty() or state.is_raider_nation(nation_id):
		return
	var newly_seen: Dictionary = {} # other_nid -> Vector2i
	for tile: Dictionary in state.tiles:
		if not (tile.get("visible_by", []) as Array).has(nation_id):
			continue
		var cell: Vector2i = Vector2i(int(tile["x"]), int(tile["y"]))
		var own_nid: String = str(tile.get("owner_nation_id", ""))
		if not own_nid.is_empty() and own_nid != nation_id and not state.is_raider_nation(own_nid) and not newly_seen.has(own_nid):
			newly_seen[own_nid] = cell
	for u_var: Variant in state.units.values():
		var u: Dictionary = u_var as Dictionary
		var unid: String = str(u.get("nation_id", ""))
		if unid.is_empty() or unid == nation_id or state.is_raider_nation(unid) or newly_seen.has(unid):
			continue
		var ucell: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
		if (state.get_tile(ucell).get("visible_by", []) as Array).has(nation_id):
			newly_seen[unid] = ucell
	for c_var: Variant in state.cities.values():
		var c: Dictionary = c_var as Dictionary
		var cnid: String = str(c.get("nation_id", ""))
		if cnid.is_empty() or cnid == nation_id or state.is_raider_nation(cnid) or newly_seen.has(cnid):
			continue
		var ccell: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
		if (state.get_tile(ccell).get("visible_by", []) as Array).has(nation_id):
			newly_seen[cnid] = ccell

	var my_n: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	var my_name: String = str(my_n.get("name", nation_id))
	var my_leader: String = str(my_n.get("leader", ""))
	for other_v: Variant in newly_seen.keys():
		var other_nid: String = str(other_v)
		if state.mark_met(nation_id, other_nid):
			var spot: Vector2i = newly_seen[other_nid] as Vector2i
			var on: Dictionary = state.nations.get(other_nid, {}) as Dictionary
			var oname: String = str(on.get("name", other_nid))
			var oleader: String = str(on.get("leader", ""))
			var o_tag: String = "%s (%s)" % [oname, oleader] if not oleader.is_empty() else oname
			var m_tag: String = "%s (%s)" % [my_name, my_leader] if not my_leader.is_empty() else my_name
			state.record_turn_event(nation_id, "diplomacy", "🧭 First Contact: Met %s!" % o_tag, spot)
			state.record_turn_event(other_nid, "diplomacy", "🧭 First Contact: Met %s!" % m_tag, spot)

	# Fog-honest City-State First Contact discovery
	if not state.city_states.is_empty() and state.is_mechanic_enabled("city_states", ruleset, true):
		var fc_gold: int = int(ruleset.config.get("city_state_first_contact_gold", 15)) if ruleset != null else 15
		var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold") if ruleset != null else "gold"
		for cs_v: Variant in state.city_states.values():
			var cs: Dictionary = cs_v as Dictionary
			if bool(cs.get("annexed", false)):
				continue
			var met_arr: Array = cs.get("met_by", []) as Array
			if met_arr.has(nation_id):
				continue
			var cs_cell: Vector2i = Vector2i(int(cs.get("x", 0)), int(cs.get("y", 0)))
			var cs_tile: Dictionary = state.get_tile(cs_cell)
			if not cs_tile.is_empty() and (cs_tile.get("visible_by", []) as Array).has(nation_id):
				met_arr.append(nation_id)
				cs["met_by"] = met_arr
				if fc_gold > 0 and state.nations.has(nation_id):
					my_n["treasury"] = int(my_n.get("treasury", 0)) + fc_gold
					var sp_cs: Dictionary = my_n.get("yield_stockpiles", {}) as Dictionary
					sp_cs[curr_yid] = int(my_n["treasury"])
					my_n["yield_stockpiles"] = sp_cs
				state.record_turn_event(nation_id, "diplomacy", "🏰 Discovered City-State %s (%s)! +%d 🪙 First Contact" % [
					str(cs.get("name", cs.get("id", ""))),
					str(cs.get("cs_type", "mercantile")).capitalize(),
					fc_gold,
				], cs_cell)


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
		var cap: int = get_nation_army_capacity(state, ruleset, nid)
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
		bonus_xp += AbilitiesDSL.get_new_unit_xp_bonus(collect_nation_abilities(state, ruleset, nid))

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
	compute_city_yields(state, ruleset, city)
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


static func compute_nation_score(state: GameState, nation_id: String) -> int:
	var n: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	var cities: Array[Dictionary] = state.get_nation_cities(nation_id)
	var pop_total: int = 0
	for c: Dictionary in cities:
		pop_total += int(c.get("population", 1))
	var vassal_bonus: int = 0
	for other: String in state.nation_order:
		if state.is_vassal_of(other, nation_id):
			vassal_bonus += 40
	return cities.size() * 20 + pop_total * 5 + (n.get("unlocked_techs", []) as Array).size() * 12 + (n.get("active_policies", []) as Array).size() * 10 + vassal_bonus


static func nation_has_city_founder(state: GameState, ruleset: Ruleset, nation_id: String) -> bool:
	## Data-driven check: returns true if the nation still has any unit capable of founding a settlement (e.g. Settler, Colony Ship, Pioneer).
	for u: Dictionary in state.get_nation_units(nation_id):
		if AbilitiesDSL.has_flag(collect_unit_abilities(state, ruleset, u), "can_found_city"):
			return true
	return false


static func _eliminate_nation(state: GameState, nation_id: String, events: Array[Dictionary]) -> void:
	if not state.nations.has(nation_id):
		return
	var n: Dictionary = state.nations[nation_id] as Dictionary
	if bool(n.get("eliminated", false)):
		return
	n["eliminated"] = true
	# Remove stranded units of the fallen empire so they do not block map tiles
	var stray_ids: Array[String] = []
	for u: Dictionary in state.get_nation_units(nation_id):
		stray_ids.append(str(u["id"]))
	for suid: String in stray_ids:
		state.units.erase(suid)
		events.append({"type": "unit_destroyed", "unit_id": suid})
	# Release stray un-citied border tiles owned by the eliminated nation
	for t: Dictionary in state.tiles:
		if str(t.get("owner_nation_id", "")) == nation_id and str(t.get("city_id", "")).is_empty():
			t["owner_nation_id"] = ""
			t["owner_city_id"] = ""
	# Clean up trade routes & resource deals involving this nation
	var kept_routes: Array[Dictionary] = []
	for r: Dictionary in state.trade_routes:
		var fc: Dictionary = state.cities.get(str(r.get("from_city_id", "")), {}) as Dictionary
		var tc: Dictionary = state.cities.get(str(r.get("to_city_id", "")), {}) as Dictionary
		if str(r.get("owner_nation_id", "")) == nation_id or str(fc.get("nation_id", "")) == nation_id or str(tc.get("nation_id", "")) == nation_id:
			events.append({"type": "trade_route_cancelled", "route_id": str(r.get("id", "")), "reason": "eliminated"})
		else:
			kept_routes.append(r)
	state.trade_routes = kept_routes
	var kept_deals: Array[Dictionary] = []
	for d: Dictionary in state.resource_deals:
		if str(d.get("from_nation_id", "")) == nation_id or str(d.get("to_nation_id", "")) == nation_id:
			events.append({"type": "resource_deal_ended", "resource_id": str(d.get("resource_id", "")), "reason": "eliminated"})
		else:
			kept_deals.append(d)
	state.resource_deals = kept_deals
	events.append({"type": "nation_eliminated", "nation_id": nation_id})
	for rec_nid: String in state.nation_order:
		if state.is_raider_nation(rec_nid):
			continue
		var elim_lbl: String = str(n.get("name", nation_id)) if state.has_met(rec_nid, nation_id) else "An Unmet Civilization"
		state.record_turn_event(rec_nid, "elimination", "%s has been eliminated!" % elim_lbl)


static func _check_victory(state: GameState, ruleset: Ruleset, events: Array[Dictionary]) -> void:
	if not state.winner_nation_id.is_empty():
		return

	var alive: Array[String] = []
	var sovereign: Array[String] = []
	var defeated_human_nid: String = ""
	for nid: String in state.nation_order:
		var n: Dictionary = state.nations[nid] as Dictionary
		if not bool(n.get("eliminated", false)):
			if state.get_nation_cities(nid).is_empty() and not nation_has_city_founder(state, ruleset, nid):
				_eliminate_nation(state, nid, events)
		if bool(n.get("eliminated", false)):
			if not bool(n.get("is_ai", false)) and defeated_human_nid.is_empty():
				defeated_human_nid = nid
		else:
			alive.append(nid)
			if str(n.get("vassal_of", "")).is_empty():
				sovereign.append(nid)

	# Immediate Defeat when the human player has lost all cities and has no settlers left on the map!
	if not defeated_human_nid.is_empty():
		var victor_nid: String = "__defeat__"
		if sovereign.size() == 1:
			victor_nid = sovereign[0]
		elif not alive.is_empty():
			victor_nid = alive[0]
			var best_rival_sc: int = -1
			for nid: String in alive:
				var rsc: int = compute_nation_score(state, nid)
				if rsc > best_rival_sc:
					best_rival_sc = rsc
					victor_nid = nid
		_award_victory(state, victor_nid, "Defeat — Lost All Cities & Settlers", events)
		return

	# Player-configured Turn Limit Score Victory
	if state.turn_limit > 0 and state.turn >= state.turn_limit and not alive.is_empty():
		var best_nid: String = alive[0]
		var best_sc: int = -1
		for nid: String in alive:
			var sc: int = compute_nation_score(state, nid)
			if sc > best_sc:
				best_sc = sc
				best_nid = nid
		_award_victory(state, best_nid, "Score Victory (Turn %d Limit)" % state.turn_limit, events)
		return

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
		var vid: String = str(v.get("id", str(v.get("type", ""))))
		if state.disabled_victory_ids.has(vid):
			continue
		var vtype: String = str(v.get("type", ""))
		var vname: String = str(v.get("name", "Victory"))

		match vtype:
			"domination":
				if sovereign.size() == 1 and state.nation_order.size() > 1:
					_award_victory(state, sovereign[0], vname, events)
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
				var threshold: int = get_scaled_cost(state, int(v.get("threshold", 1000)))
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
						var sc: int = compute_nation_score(state, nid)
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


static func _add_yields(target: Dictionary, delta: Variant, yids: Array[String]) -> void:
	if not (delta is Dictionary):
		return
	var d: Dictionary = delta as Dictionary
	for k: String in yids:
		if d.has(k):
			target[k] = int(target.get(k, 0)) + int(d[k])


# --- W4.6 Eureka Tech Boosts & W4.2 Narrative Era Dilemmas ---

static func is_tech_boosted(state: GameState, ruleset: Ruleset, nation_id: String, tech_id: String) -> bool:
	if state == null or ruleset == null or tech_id.is_empty():
		return false
	if not state.is_mechanic_enabled("eureka_boosts", ruleset, true):
		return false
	var nation: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	return (nation.get("boosted_techs", []) as Array).has(tech_id)


static func get_tech_research_cost(state: GameState, ruleset: Ruleset, nation_id: String, tech_id: String) -> int:
	var tdef: Dictionary = ruleset.get_tech(tech_id)
	var raw_cost: int = maxi(1, get_scaled_cost(state, int(tdef.get("cost", 30))))
	if is_tech_boosted(state, ruleset, nation_id, tech_id):
		var disc_pct: float = clampf(float(ruleset.config.get("eureka_discount_pct", 30)), 0.0, 80.0) / 100.0
		return maxi(1, int(roundf(float(raw_cost) * (1.0 - disc_pct))))
	return raw_cost


static func trigger_eureka_check(
	state: GameState,
	ruleset: Ruleset,
	nation_id: String,
	trigger_type: String,
	target: String,
	events: Array[Dictionary]
) -> void:
	if state == null or ruleset == null or nation_id.is_empty() or state.is_raider_nation(nation_id):
		return
	if not state.is_mechanic_enabled("eureka_boosts", ruleset, true):
		return
	if not state.nations.has(nation_id):
		return
	var nation: Dictionary = state.nations[nation_id] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var boosted: Array = nation.get("boosted_techs", []) as Array
	var disc_pct: int = int(ruleset.config.get("eureka_discount_pct", 30))

	var tids: Array[String] = []
	for k: Variant in ruleset.technologies.keys():
		tids.append(str(k))
	tids.sort()
	for tid: String in tids:
		if unlocked.has(tid) or boosted.has(tid):
			continue
		var tdef: Dictionary = ruleset.get_tech(tid)
		var bt_v: Variant = tdef.get("boost_trigger", null)
		if not (bt_v is Dictionary):
			continue
		var bt: Dictionary = bt_v as Dictionary
		if str(bt.get("type", "")) != trigger_type:
			continue
		var bt_tgt: String = str(bt.get("target", ""))
		var matched: bool = false
		if bt_tgt.is_empty():
			matched = true
		elif trigger_type == "pop_reached" or trigger_type == "city_count":
			matched = int(target) >= int(bt_tgt)
		else:
			matched = (target == bt_tgt)
		if not matched:
			continue
		boosted.append(tid)
		nation["boosted_techs"] = boosted
		var tname: String = str(tdef.get("name", tid.capitalize()))
		events.append({
			"type": "eureka_triggered",
			"nation_id": nation_id,
			"tech_id": tid,
			"tech_name": tname,
			"discount_pct": disc_pct,
		})
		state.record_turn_event(nation_id, "tech", "⚡ Eureka! %s boosted (-%d%% Science)" % [tname, disc_pct])


static func get_pending_dilemma(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	if state == null or ruleset == null or nation_id.is_empty():
		return {}
	if not state.is_mechanic_enabled("dilemmas", ruleset, true):
		return {}
	if ruleset.dilemmas.is_empty() and ruleset.world_events.is_empty() and ruleset.heroes.is_empty():
		return {}
	var drec: Dictionary = state.dilemma_state.get(nation_id, {}) as Dictionary
	var pid: String = str(drec.get("pending", ""))
	if pid.is_empty():
		return {}
	var ev: Dictionary = ruleset.get_cinematic_event(pid)
	if ev.is_empty():
		return {}
	if bool(ev.get("is_hero_arrival", false)):
		var out: Dictionary = ev.duplicate(true)
		var ctx: Dictionary = state.hero_state.get("pending_arrival_" + nation_id, {}) as Dictionary
		var hid: String = str(ctx.get("hero_id", out.get("hero_id", "")))
		var cap_name: String = str(ctx.get("capital_name", "your capital"))
		var chance_pct: float = float(ctx.get("chance_pct", 3.5))
		var one_in_n: int = int(ctx.get("one_in_n", 28))
		var reason: String = str(ctx.get("reason", WorldSystems.build_hero_arrival_reason(state, ruleset, nation_id, hid, cap_name)))
		var tmpl: String = str(out.get("flavor_template", out.get("flavor", "")))
		out["flavor"] = tmpl.replace("{capital}", cap_name).replace("{reason}", reason).replace("{chance_pct}", "%.1f" % chance_pct).replace("{one_in_n}", str(one_in_n))
		out["arrival_chance_pct"] = chance_pct
		out["arrival_one_in_n"] = one_in_n
		out["rarity_badge_text"] = "★ MYTHIC HERO ARRIVAL  •  %.1f%% RARE CHANCE (1-IN-%d TURNS)" % [chance_pct, one_in_n]
		return out
	return ev


static func format_dilemma_effects_preview(ruleset: Ruleset, nation_id: String, eff: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var sp_hero: String = str(eff.get("spawn_specific_hero", ""))
	if not sp_hero.is_empty() and ruleset != null:
		var hdef_p: Dictionary = ruleset.get_hero(sp_hero)
		var hname_p: String = str(hdef_p.get("name", sp_hero))
		var hmode: String = str(eff.get("hero_bonus_mode", "standard"))
		var has_ch: bool = int(hdef_p.get("power_charges", -1)) > 0
		if hmode == "empowered":
			parts.append("★ Recruit %s (%s)" % [hname_p, "+1 Charge & +20 HP" if has_ch else "+3 STR & +20 HP"])
		elif hmode == "iron":
			parts.append("★ Recruit %s (%s)" % [hname_p, "+1 Charge" if has_ch else "+4 STR"])
		else:
			parts.append("★ Recruit %s" % hname_p)
	var g: int = int(eff.get("gold", 0))
	if g != 0:
		parts.append("%s%d 🪙" % ["+" if g > 0 else "", g])
	var sci: int = int(eff.get("science_progress", 0))
	if sci != 0:
		parts.append("%s%d 🔬" % ["+" if sci > 0 else "", sci])
	var pol: int = int(eff.get("policy_points", 0))
	if pol != 0:
		parts.append("%s%d 🎭" % ["+" if pol > 0 else "", pol])
	var prod_b: int = int(eff.get("production_boost_capital", 0))
	if prod_b > 0:
		parts.append("+%d ⚒ Capital Prod" % prod_b)
	var pop: int = int(eff.get("free_pop_capital", 0))
	if pop > 0:
		parts.append("+%d Capital Pop" % pop)
	var fu: String = str(eff.get("free_unit", ""))
	if not fu.is_empty() and ruleset != null:
		var res_u: String = ruleset.resolve_unit_for_nation(fu, nation_id)
		var uname: String = str(ruleset.get_unit(res_u).get("name", res_u.capitalize()))
		parts.append("Free %s" % uname)
	var heal: int = int(eff.get("heal_all_units", 0))
	if heal > 0:
		parts.append("+%d HP all units" % heal)
	var stab_d: int = int(eff.get("stability_delta", 0))
	var stab_t: int = maxi(1, int(eff.get("stability_turns", 6)))
	if stab_d != 0:
		parts.append("%s%d Stability (%dT)" % ["+" if stab_d > 0 else "", stab_d, stab_t])
	var ga: int = int(eff.get("golden_age_turns", 0))
	if ga > 0:
		parts.append("+%dT 🌟 Golden Age" % ga)
	var op: int = int(eff.get("opinion_all", 0))
	if op != 0:
		parts.append("%s%d Opinion (met civs)" % ["+" if op > 0 else "", op])
	var cs_inf: int = int(eff.get("city_state_inf_all", 0))
	if cs_inf != 0:
		parts.append("%s%d 🏰 City-State Inf" % ["+" if cs_inf > 0 else "", cs_inf])
	if bool(eff.get("free_eureka", false)):
		parts.append("⚡ Free Tech Eureka")
	var h_ch: int = int(eff.get("spawn_hero_chance", 0))
	if h_ch > 0:
		parts.append("★ Summons Great Hero Event" if h_ch >= 100 else "★ %d%% Hero Arrival Omen" % h_ch)
	var sr: int = int(eff.get("spawn_raiders", 0))
	if sr > 0:
		parts.append("⚠ %d Frontier Raider%s" % [sr, "s" if sr > 1 else ""])
	return "  •  ".join(parts) if not parts.is_empty() else "No immediate effect"


static func _dilemma_trigger_met(state: GameState, nation_id: String, trig: Dictionary) -> bool:
	var ttype: String = str(trig.get("type", ""))
	var ttgt: String = str(trig.get("target", ""))
	var nation: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	var cities: Array[Dictionary] = state.get_nation_cities(nation_id)
	match ttype:
		"era_entered":
			return str(nation.get("era_id", "ancient")) == ttgt
		"tech_unlocked":
			return (nation.get("unlocked_techs", []) as Array).has(ttgt)
		"city_count":
			return cities.size() >= int(ttgt)
		"pop_reached":
			var req_pop: int = int(ttgt)
			for c: Dictionary in cities:
				if int(c.get("population", 1)) >= req_pop:
					return true
			return false
		"first_war":
			for other: String in state.nation_order:
				if other != nation_id and not state.is_raider_nation(other) and state.are_at_war(nation_id, other):
					return true
			return false
		"wonder_built":
			for w_v: Variant in state.completed_wonders.values():
				if w_v is Dictionary and str((w_v as Dictionary).get("nation_id", "")) == nation_id:
					return true
			return false
		"golden_age":
			return int(nation.get("golden_age_turns", 0)) > 0
		_:
			return false


static func _evaluate_nation_dilemmas(state: GameState, ruleset: Ruleset, nation_id: String, events: Array[Dictionary]) -> void:
	if state == null or ruleset == null or nation_id.is_empty() or state.is_raider_nation(nation_id):
		return
	if not state.is_mechanic_enabled("dilemmas", ruleset, true) or ruleset.dilemmas.is_empty():
		return
	if state.get_nation_cities(nation_id).is_empty():
		return
	var drec: Dictionary = state.dilemma_state.get(nation_id, {"last_turn": -999, "seen": [], "pending": ""}) as Dictionary
	if not str(drec.get("pending", "")).is_empty():
		return
	var cooldown: int = maxi(1, int(ruleset.config.get("dilemma_cooldown_turns", 12)))
	var last_t: int = int(drec.get("last_turn", -999))
	if last_t >= 0 and (state.turn - last_t) < cooldown:
		return
	var seen: Array = drec.get("seen", []) as Array

	var dids: Array[String] = []
	for k: Variant in ruleset.dilemmas.keys():
		dids.append(str(k))
	dids.sort()
	for did: String in dids:
		if seen.has(did):
			continue
		var d: Dictionary = ruleset.get_dilemma(did)
		var trig: Dictionary = d.get("trigger", {}) as Dictionary
		if _dilemma_trigger_met(state, nation_id, trig):
			drec["pending"] = did
			state.dilemma_state[nation_id] = drec
			events.append({
				"type": "dilemma_triggered",
				"nation_id": nation_id,
				"dilemma_id": did,
				"title": str(d.get("title", did)),
				"rarity": str(d.get("rarity", "common")),
				"is_world_event": false,
			})
			state.record_turn_event(nation_id, "diplomacy", "⚖ Era Dilemma: %s" % str(d.get("title", did)))
			return


static func _cmd_choose_dilemma(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var d: Dictionary = get_pending_dilemma(state, ruleset, active_nid)
	if d.is_empty():
		return _fail("No pending dilemma to resolve.")
	var choices: Array = d.get("choices", []) as Array
	var idx: int = int(cmd.get("choice_index", -1))
	if idx < 0 or idx >= choices.size():
		return _fail("Invalid dilemma choice index.")

	var ch: Dictionary = choices[idx] as Dictionary
	var raw_eff: Dictionary = ch.get("effects", {}) as Dictionary
	var is_world_ev: bool = ruleset.world_events.has(str(d.get("id", "")))
	var is_hero_arr: bool = bool(d.get("is_hero_arrival", false))
	var eff: Dictionary = WorldSystems.compute_adaptive_event_effects(state, active_nid, raw_eff) if (is_world_ev or is_hero_arr) else raw_eff
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	var g_delta: int = int(eff.get("gold", 0))
	if g_delta < 0 and int(nation.get("treasury", 0)) < -g_delta:
		if is_world_ev or is_hero_arr:
			g_delta = -int(nation.get("treasury", 0))
		else:
			return _fail("Insufficient treasury (%d needed)." % (-g_delta))

	var events: Array[Dictionary] = []
	if g_delta != 0:
		nation["treasury"] = maxi(0, int(nation.get("treasury", 0)) + g_delta)
		var sp_g: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
		sp_g[curr_yid] = int(nation["treasury"])
		nation["yield_stockpiles"] = sp_g

	var sci_d: int = int(eff.get("science_progress", 0))
	if sci_d > 0:
		nation["science_progress"] = int(nation.get("science_progress", 0)) + sci_d
		var sci_yid: String = ruleset.get_yield_id_for_role("research", "science")
		var sp_s: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
		sp_s[sci_yid] = int(sp_s.get(sci_yid, 0)) + sci_d
		nation["yield_stockpiles"] = sp_s

	var pol_d: int = int(eff.get("policy_points", 0))
	if pol_d != 0:
		nation["policy_points"] = maxi(0, int(nation.get("policy_points", 0)) + pol_d)
		if pol_d > 0:
			var exp_yid: String = ruleset.get_yield_id_for_role("expansion", "culture")
			var sp_c: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
			sp_c[exp_yid] = int(sp_c.get(exp_yid, 0)) + pol_d
			nation["yield_stockpiles"] = sp_c

	# Capital city lookup for population / unit / production boosts
	var cap_city: Dictionary = {}
	var my_cities: Array[Dictionary] = state.get_nation_cities(active_nid)
	for c: Dictionary in my_cities:
		if bool(c.get("is_capital", false)):
			cap_city = c
			break
	if cap_city.is_empty() and not my_cities.is_empty():
		cap_city = my_cities[0]

	var prod_b: int = int(eff.get("production_boost_capital", 0))
	if prod_b > 0 and not cap_city.is_empty():
		cap_city["production_stored"] = int(cap_city.get("production_stored", 0)) + prod_b

	var pop_d: int = int(eff.get("free_pop_capital", 0))
	if pop_d > 0 and not cap_city.is_empty():
		cap_city["population"] = int(cap_city.get("population", 1)) + pop_d
		compute_city_yields(state, ruleset, cap_city)
		trigger_eureka_check(state, ruleset, active_nid, "pop_reached", str(int(cap_city["population"])), events)

	var fu: String = str(eff.get("free_unit", ""))
	if not fu.is_empty() and not cap_city.is_empty() and ruleset.units.has(fu):
		var resolved_u: String = ruleset.resolve_unit_for_nation(fu, active_nid)
		var spawned: Dictionary = _spawn_trained_unit(state, ruleset, cap_city, resolved_u)
		recompute_visibility(state, ruleset, active_nid)
		events.append({"type": "unit_trained", "city_id": str(cap_city["id"]), "unit_id": str(spawned["id"]), "type_id": resolved_u, "from_dilemma": true})

	var sp_hero: String = str(eff.get("spawn_specific_hero", ""))
	if not sp_hero.is_empty():
		var hmode: String = str(eff.get("hero_bonus_mode", "standard"))
		WorldSystems.complete_hero_arrival_spawn(state, ruleset, active_nid, sp_hero, hmode, events)

	var heal_amt: int = int(eff.get("heal_all_units", 0))
	if heal_amt > 0:
		for u: Dictionary in state.get_nation_units(active_nid):
			u["hp"] = mini(int(u.get("max_hp", 100)), int(u.get("hp", 100)) + heal_amt)

	var stab_d: int = int(eff.get("stability_delta", 0))
	var stab_t: int = maxi(1, int(eff.get("stability_turns", 6)))
	if stab_d != 0:
		nation["dilemma_stability_delta"] = stab_d
		nation["dilemma_stability_until"] = state.turn + stab_t - 1
		for c2: Dictionary in my_cities:
			compute_city_stability(state, ruleset, c2)

	var ga_d: int = int(eff.get("golden_age_turns", 0))
	if ga_d > 0:
		nation["golden_age_turns"] = int(nation.get("golden_age_turns", 0)) + ga_d

	var op_d: int = int(eff.get("opinion_all", 0))
	if op_d != 0:
		for other: String in state.nation_order:
			if other != active_nid and not state.is_raider_nation(other) and state.has_met(active_nid, other):
				state.add_diplomacy_modifier(active_nid, other, "dilemma_edict", "Imperial Edict", op_d, state.turn + 20)

	var cs_inf_d: int = int(eff.get("city_state_inf_all", 0))
	if cs_inf_d != 0:
		for cs_v: Variant in state.city_states.values():
			var cs: Dictionary = cs_v as Dictionary
			if bool(cs.get("annexed", false)) or not (cs.get("met_by", []) as Array).has(active_nid):
				continue
			var inf_m: Dictionary = cs.get("influence", {}) as Dictionary
			inf_m[active_nid] = maxi(0, int(inf_m.get(active_nid, 0)) + cs_inf_d)
			cs["influence"] = inf_m
			_recompute_city_state_suzerain(state, ruleset, cs, events)

	if bool(eff.get("free_eureka", false)):
		var unl_e: Array = nation.get("unlocked_techs", []) as Array
		var bst_e: Array = nation.get("boosted_techs", []) as Array
		for tid_v: Variant in ruleset.technologies.keys():
			var tid_s: String = str(tid_v)
			if not unl_e.has(tid_s) and not bst_e.has(tid_s):
				bst_e.append(tid_s)
				nation["boosted_techs"] = bst_e
				break

	var sr_cnt: int = int(eff.get("spawn_raiders", 0))
	if sr_cnt > 0 and not cap_city.is_empty() and state.nations.has("__raiders__"):
		var cpos_r: Vector2i = Vector2i(int(cap_city["x"]), int(cap_city["y"]))
		var r_type: String = "warrior"
		if str(nation.get("era_id", "ancient")) == "medieval" and ruleset.units.has("horseman"):
			r_type = "horseman"
		elif str(nation.get("era_id", "ancient")) == "renaissance" and ruleset.units.has("swordsman"):
			r_type = "swordsman"
		if not ruleset.units.has(r_type) and not ruleset.units.is_empty():
			r_type = str(ruleset.units.keys()[0])
		var spawned_r: int = 0
		for ring_cell: Vector2i in HexMath.get_spiral(cpos_r, 4, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
			if spawned_r >= sr_cnt:
				break
			if HexMath.hex_distance_map(cpos_r, ring_cell, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < 3:
				continue
			var rt: Dictionary = state.get_tile(ring_cell)
			var rtd: Dictionary = ruleset.get_terrain(str(rt.get("terrain", "")))
			if bool(rtd.get("passable", true)) and str(rtd.get("domain", "land")) == "land" and state.get_units_at(ring_cell).is_empty() and str(rt.get("city_id", "")).is_empty():
				spawn_unit_instance(state, ruleset, "__raiders__", r_type, ring_cell, 0)
				spawned_r += 1

	var did: String = str(d.get("id", ""))
	var drec: Dictionary = state.dilemma_state.get(active_nid, {"last_turn": state.turn, "seen": [], "pending": ""}) as Dictionary
	var seen: Array = drec.get("seen", []) as Array
	if not seen.has(did):
		seen.append(did)
	drec["seen"] = seen
	if not is_world_ev and not is_hero_arr:
		drec["last_turn"] = state.turn
	drec["pending"] = ""
	state.dilemma_state[active_nid] = drec

	# Trigger any World Event Hero summon AFTER clearing pending so its Hero Arrival Event queues cleanly!
	var hero_ch: int = int(eff.get("spawn_hero_chance", 0))
	if hero_ch > 0:
		var hrng: RandomNumberGenerator = RandomNumberGenerator.new()
		hrng.seed = int(hash("%d|%s|%d|ev_hero" % [state.rng_seed, active_nid, state.turn]))
		if hero_ch >= 100 or hrng.randi_range(1, 100) <= hero_ch:
			WorldSystems.try_spawn_random_hero(state, ruleset, active_nid, events, true)
		else:
			WorldSystems.grant_hero_momentum(state, active_nid, 22)

	var summary_eff: String = format_dilemma_effects_preview(ruleset, active_nid, eff)
	events.append({
		"type": "dilemma_resolved",
		"nation_id": active_nid,
		"dilemma_id": did,
		"title": str(d.get("title", did)),
		"mysterious_title": str(d.get("mysterious_title", d.get("title", did))),
		"rarity": str(d.get("rarity", "common")),
		"is_world_event": is_world_ev,
		"is_hero_arrival": is_hero_arr,
		"hero_id": str(d.get("hero_id", "")),
		"scene_bg": str(d.get("scene_bg", "")),
		"flavor": str(d.get("flavor", "")),
		"rarity_badge_text": str(d.get("rarity_badge_text", "")),
		"arrival_chance_pct": float(d.get("arrival_chance_pct", 0.0)),
		"choice_index": idx,
		"choice_label": str(ch.get("label", "")),
		"choice_tone": str(ch.get("tone", "")),
		"moral_mark": str(ch.get("moral_mark", "")),
		"chronicle_verb": str(ch.get("chronicle_verb", "")),
		"summary": summary_eff,
	})
	state.record_turn_event(active_nid, "diplomacy", "⚖ %s → %s (%s)" % [str(d.get("title", did)), str(ch.get("label", "")), summary_eff])
	_check_victory(state, ruleset, events)
	return _ok(events)


# ==============================================================================
# W4.3 INDEPENDENT CITY-STATES & W4.5 ANTI-RUNAWAY COALITION DETECTION
# ==============================================================================

static func get_city_state_quest_label(quest_type: String) -> String:
	match quest_type:
		"clear_camp":
			return "Clear a Raider Camp (+35 Inf)"
		"establish_trade_route":
			return "Establish a Trade Route (+35 Inf)"
		"build_wonder":
			return "Complete a World Wonder (+35 Inf)"
		"train_units":
			return "Train a Military Unit (+35 Inf)"
		_:
			return "Aid the City-State (+35 Inf)"


static func get_nation_suzerain_bonuses(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	var out: Dictionary = {
		"gold_per_turn": 0,
		"science_per_turn": 0,
		"trade_route_cap": 0,
		"unit_xp_pct": 0,
		"unit_cost_mod_pct": 0,
		"capital_food": 0,
		"other_city_food": 0,
		"count": 0,
	}
	if state == null or ruleset == null or nation_id.is_empty():
		return out
	if not state.is_mechanic_enabled("city_states", ruleset, true):
		return out
	for cs_v: Variant in state.city_states.values():
		var cs: Dictionary = cs_v as Dictionary
		if bool(cs.get("annexed", false)):
			continue
		if str(cs.get("suzerain_id", "")) != nation_id:
			continue
		var cs_def: Dictionary = ruleset.get_city_state(str(cs.get("def_id", "")))
		var sb: Dictionary = cs_def.get("suzerain_bonus", {}) as Dictionary
		out["gold_per_turn"] = int(out["gold_per_turn"]) + int(sb.get("gold_per_turn", 0))
		out["science_per_turn"] = int(out["science_per_turn"]) + int(sb.get("science_per_turn", 0))
		out["trade_route_cap"] = int(out["trade_route_cap"]) + int(sb.get("trade_route_cap", 0))
		out["unit_xp_pct"] = int(out["unit_xp_pct"]) + int(sb.get("unit_xp_pct", 0))
		out["unit_cost_mod_pct"] = maxi(-30, int(out["unit_cost_mod_pct"]) + int(sb.get("unit_cost_mod_pct", 0)))
		out["capital_food"] = int(out["capital_food"]) + int(sb.get("capital_food", 0))
		out["other_city_food"] = int(out["other_city_food"]) + int(sb.get("other_city_food", 0))
		out["count"] = int(out["count"]) + 1
	return out


static func get_nation_suzerain_yields(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	var out: Dictionary = ruleset.make_zero_yields() if ruleset != null else {}
	if state == null or ruleset == null or nation_id.is_empty():
		return out
	var bon: Dictionary = get_nation_suzerain_bonuses(state, ruleset, nation_id)
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	var sci_yid: String = ruleset.get_yield_id_for_role("research", "science")
	if int(bon.get("gold_per_turn", 0)) != 0:
		out[curr_yid] = int(out.get(curr_yid, 0)) + int(bon["gold_per_turn"])
	if int(bon.get("science_per_turn", 0)) != 0:
		out[sci_yid] = int(out.get(sci_yid, 0)) + int(bon["science_per_turn"])
	return out


static func get_city_state_gift_terms(ruleset: Ruleset, cs: Dictionary) -> Dictionary:
	var base_cost: int = int(ruleset.config.get("city_state_gift_cost", 50)) if ruleset != null else 50
	var base_inf: int = int(ruleset.config.get("city_state_gift_influence", 25)) if ruleset != null else 25
	var cs_def: Dictionary = ruleset.get_city_state(str(cs.get("def_id", ""))) if ruleset != null else {}
	var pmods: Dictionary = cs_def.get("personality_mods", {}) as Dictionary if cs_def.get("personality_mods", null) is Dictionary else {}
	var cost: int = maxi(10, base_cost + int(pmods.get("gift_cost_delta", 0)))
	var inf_gain: int = maxi(5, base_inf + int(pmods.get("gift_inf_bonus", 0)))
	return {"cost": cost, "influence": inf_gain}


static func get_city_state_suzerain_threshold(ruleset: Ruleset, cs: Dictionary) -> int:
	var base_req: int = int(ruleset.config.get("city_state_suzerain_threshold", 60)) if ruleset != null else 60
	var cs_def: Dictionary = ruleset.get_city_state(str(cs.get("def_id", ""))) if ruleset != null else {}
	var pmods: Dictionary = cs_def.get("personality_mods", {}) as Dictionary if cs_def.get("personality_mods", null) is Dictionary else {}
	return maxi(20, base_req + int(pmods.get("suzerain_threshold_delta", 0)))


static func nation_has_city_state_building_access(state: GameState, nation_id: String, cs_def_id: String) -> bool:
	## Returns true if nation_id is currently the Suzerain of cs_def_id OR peacefully annexed it.
	if state == null or nation_id.is_empty() or cs_def_id.is_empty():
		return false
	for cs_v: Variant in state.city_states.values():
		var cs: Dictionary = cs_v as Dictionary
		if str(cs.get("def_id", "")) == cs_def_id and str(cs.get("suzerain_id", "")) == nation_id:
			return true
	return false


static func _apply_city_state_passive_influence(
	state: GameState,
	ruleset: Ruleset,
	nation_id: String,
	mod_key: String,
	reason_label: String,
	events: Array[Dictionary]
) -> void:
	if state == null or ruleset == null or nation_id.is_empty() or state.is_raider_nation(nation_id):
		return
	if not state.is_mechanic_enabled("city_states", ruleset, true):
		return
	for cs_v: Variant in state.city_states.values():
		var cs: Dictionary = cs_v as Dictionary
		if bool(cs.get("annexed", false)):
			continue
		if not (cs.get("met_by", []) as Array).has(nation_id):
			continue
		var cs_def: Dictionary = ruleset.get_city_state(str(cs.get("def_id", "")))
		var pmods: Dictionary = cs_def.get("personality_mods", {}) as Dictionary if cs_def.get("personality_mods", null) is Dictionary else {}
		var bonus_inf: int = int(pmods.get(mod_key, 0))
		if bonus_inf <= 0:
			continue
		var inf_map: Dictionary = cs.get("influence", {}) as Dictionary
		var new_inf: int = int(inf_map.get(nation_id, 0)) + bonus_inf
		inf_map[nation_id] = new_inf
		cs["influence"] = inf_map
		var cs_name: String = str(cs.get("name", cs.get("id", "")))
		var ptitle: String = str(cs_def.get("personality_title", "Personality"))
		var cs_cell: Vector2i = Vector2i(int(cs.get("x", 0)), int(cs.get("y", 0)))
		events.append({
			"type": "city_state_personality_influence",
			"city_state_id": str(cs.get("id", "")),
			"nation_id": nation_id,
			"mod_key": mod_key,
			"influence_gained": bonus_inf,
			"influence": new_inf,
		})
		state.record_turn_event(nation_id, "diplomacy", "🎭 %s (%s) admired that you %s! +%d Inf (%d)" % [cs_name, ptitle, reason_label, bonus_inf, new_inf], cs_cell)
		_recompute_city_state_suzerain(state, ruleset, cs, events)


static func _recompute_city_state_suzerain(state: GameState, ruleset: Ruleset, cs: Dictionary, events: Array[Dictionary]) -> void:
	if bool(cs.get("annexed", false)):
		return
	var threshold: int = get_city_state_suzerain_threshold(ruleset, cs)
	var inf_map: Dictionary = cs.get("influence", {}) as Dictionary
	var prev_suz: String = str(cs.get("suzerain_id", ""))
	var best_nid: String = ""
	var best_val: int = threshold - 1
	var tied_prev: bool = false
	for nid_v: Variant in inf_map.keys():
		var nid: String = str(nid_v)
		if not state.nations.has(nid) or bool((state.nations[nid] as Dictionary).get("eliminated", false)) or state.is_raider_nation(nid):
			continue
		var val: int = int(inf_map[nid_v])
		if val > best_val:
			best_val = val
			best_nid = nid
			tied_prev = (nid == prev_suz)
		elif val == best_val and val >= threshold and nid == prev_suz:
			best_nid = prev_suz
			tied_prev = true
	if best_val < threshold:
		best_nid = ""
	if best_nid != prev_suz:
		cs["suzerain_id"] = best_nid
		var cs_cell: Vector2i = Vector2i(int(cs.get("x", 0)), int(cs.get("y", 0)))
		var cs_name: String = str(cs.get("name", cs.get("id", "")))
		events.append({
			"type": "city_state_suzerain_changed",
			"city_state_id": str(cs.get("id", "")),
			"suzerain_id": best_nid,
			"previous_suzerain_id": prev_suz,
		})
		if not best_nid.is_empty():
			var cs_def: Dictionary = ruleset.get_city_state(str(cs.get("def_id", "")))
			var bsum: String = str(cs_def.get("bonus_summary", "Suzerain Bonus"))
			var ub_id: String = str(cs_def.get("unique_building_id", ""))
			var ub_suf: String = ""
			if not ub_id.is_empty() and ruleset.buildings.has(ub_id):
				ub_suf = " + Unlocked %s" % str(ruleset.get_building(ub_id).get("name", ub_id))
			state.record_turn_event(best_nid, "diplomacy", "👑 Became Suzerain of %s (%s%s)!" % [cs_name, bsum, ub_suf], cs_cell)
		if not prev_suz.is_empty() and prev_suz != best_nid:
			var who_s: String = state.get_display_nation_name(prev_suz, best_nid) if not best_nid.is_empty() else "no one"
			state.record_turn_event(prev_suz, "diplomacy", "⚠ Lost Suzerain status over %s to %s!" % [cs_name, who_s], cs_cell)
	var _unused_tie: bool = tied_prev


static func _check_city_state_quests(state: GameState, ruleset: Ruleset, nation_id: String, quest_type: String, events: Array[Dictionary]) -> void:
	if state == null or ruleset == null or nation_id.is_empty() or state.is_raider_nation(nation_id):
		return
	if not state.is_mechanic_enabled("city_states", ruleset, true):
		return
	var base_q_inf: int = int(ruleset.config.get("city_state_quest_influence", 35))
	for cs_v: Variant in state.city_states.values():
		var cs: Dictionary = cs_v as Dictionary
		if bool(cs.get("annexed", false)):
			continue
		if not (cs.get("met_by", []) as Array).has(nation_id):
			continue
		var aq: Dictionary = cs.get("active_quest", {}) as Dictionary
		if str(aq.get("type", "")) != quest_type:
			continue
		var cs_def: Dictionary = ruleset.get_city_state(str(cs.get("def_id", "")))
		var pmods: Dictionary = cs_def.get("personality_mods", {}) as Dictionary if cs_def.get("personality_mods", null) is Dictionary else {}
		var q_inf: int = base_q_inf
		if str(pmods.get("quest_bonus_type", "")) == quest_type:
			q_inf += int(pmods.get("quest_bonus_inf", 0))
		var inf_map: Dictionary = cs.get("influence", {}) as Dictionary
		var new_inf: int = int(inf_map.get(nation_id, 0)) + q_inf
		inf_map[nation_id] = new_inf
		cs["influence"] = inf_map
		# Rotate quest deterministically from quest_pool
		var qpool: Array = cs_def.get("quest_pool", ["clear_camp", "establish_trade_route", "build_wonder", "train_units"]) as Array
		var next_q: String = quest_type
		if qpool.size() > 1:
			var cur_idx: int = qpool.find(quest_type)
			next_q = str(qpool[(cur_idx + 1) % qpool.size()])
		cs["active_quest"] = {"type": next_q, "label": get_city_state_quest_label(next_q)}
		var cs_cell: Vector2i = Vector2i(int(cs.get("x", 0)), int(cs.get("y", 0)))
		var cs_name: String = str(cs.get("name", cs.get("id", "")))
		events.append({
			"type": "city_state_quest_completed",
			"city_state_id": str(cs.get("id", "")),
			"nation_id": nation_id,
			"quest_type": quest_type,
			"influence_gained": q_inf,
			"influence": new_inf,
		})
		state.record_turn_event(nation_id, "diplomacy", "🏰 %s Quest Complete! +%d Influence (%d total)" % [cs_name, q_inf, new_inf], cs_cell)
		_boost_city_state_growth(cs, 5)
		_recompute_city_state_suzerain(state, ruleset, cs, events)


static func _boost_city_state_growth(cs: Dictionary, amount: int) -> void:
	if cs.is_empty() or bool(cs.get("annexed", false)):
		return
	var pop: int = maxi(1, int(cs.get("population", 1)))
	if pop >= 8:
		cs["population"] = pop
		return
	var prog: int = int(cs.get("growth_progress", 0)) + maxi(0, amount)
	while prog >= 12 and pop < 8:
		prog -= 12
		pop += 1
	cs["population"] = pop
	cs["growth_progress"] = prog
	cs["defense"] = maxi(12, 11 + pop)


static func _tick_city_state_population_growth(state: GameState, ruleset: Ruleset) -> void:
	if state == null or ruleset == null or state.city_states.is_empty():
		return
	if not state.is_mechanic_enabled("city_states", ruleset, true):
		return
	for cs_v: Variant in state.city_states.values():
		var cs: Dictionary = cs_v as Dictionary
		if bool(cs.get("annexed", false)):
			continue
		var step_g: int = 2 if not str(cs.get("suzerain_id", "")).is_empty() else 1
		_boost_city_state_growth(cs, step_g)


static func _cmd_city_state_gift(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var cs_id: String = str(cmd.get("city_state_id", ""))
	if not state.is_mechanic_enabled("city_states", ruleset, true):
		return _fail("City-States are disabled in this match.")
	if not state.city_states.has(cs_id):
		return _fail("City-State not found.")
	var cs: Dictionary = state.city_states[cs_id] as Dictionary
	if bool(cs.get("annexed", false)):
		return _fail("This City-State has already been annexed.")
	if not (cs.get("met_by", []) as Array).has(active_nid):
		return _fail("You have not yet discovered this City-State.")

	var terms: Dictionary = get_city_state_gift_terms(ruleset, cs)
	var cost: int = int(terms["cost"])
	var inf_gain: int = int(terms["influence"])
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	if int(nation.get("treasury", 0)) < cost:
		return _fail("Need %d %s to send a City-State gift." % [cost, ruleset.get_yield_short(curr_yid)])

	nation["treasury"] = int(nation["treasury"]) - cost
	var sp: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
	sp[curr_yid] = int(nation["treasury"])
	nation["yield_stockpiles"] = sp

	var inf_map: Dictionary = cs.get("influence", {}) as Dictionary
	var new_inf: int = int(inf_map.get(active_nid, 0)) + inf_gain
	inf_map[active_nid] = new_inf
	cs["influence"] = inf_map
	_boost_city_state_growth(cs, 5)

	var events: Array[Dictionary] = [{
		"type": "city_state_gifted",
		"city_state_id": cs_id,
		"nation_id": active_nid,
		"cost": cost,
		"influence_gained": inf_gain,
		"influence": new_inf,
		"population": int(cs.get("population", 1)),
	}]
	var cs_cell: Vector2i = Vector2i(int(cs.get("x", 0)), int(cs.get("y", 0)))
	state.record_turn_event(active_nid, "diplomacy", "🎁 Gifted %d %s to %s (+%d Influence → %d)" % [cost, ruleset.get_yield_short(curr_yid), str(cs.get("name", cs_id)), inf_gain, new_inf], cs_cell)
	_recompute_city_state_suzerain(state, ruleset, cs, events)
	return _ok(events)


static func _cmd_city_state_annex(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var cs_id: String = str(cmd.get("city_state_id", ""))
	if not state.is_mechanic_enabled("city_states", ruleset, true):
		return _fail("City-States are disabled in this match.")
	if not state.city_states.has(cs_id):
		return _fail("City-State not found.")
	var cs: Dictionary = state.city_states[cs_id] as Dictionary
	if bool(cs.get("annexed", false)):
		return _fail("This City-State has already been annexed.")
	if not (cs.get("met_by", []) as Array).has(active_nid):
		return _fail("You have not yet discovered this City-State.")

	var annex_req: int = int(ruleset.config.get("city_state_annex_threshold", 100))
	var my_inf: int = int((cs.get("influence", {}) as Dictionary).get(active_nid, 0))
	if str(cs.get("suzerain_id", "")) != active_nid:
		return _fail("You must be the Suzerain of %s to peacefully annex it." % str(cs.get("name", cs_id)))
	if my_inf < annex_req:
		return _fail("Need %d Influence to peacefully annex %s (have %d)." % [annex_req, str(cs.get("name", cs_id)), my_inf])

	var pos: Vector2i = Vector2i(int(cs.get("x", 0)), int(cs.get("y", 0)))
	var tile: Dictionary = state.get_tile(pos)
	cs["annexed"] = true
	cs["suzerain_id"] = active_nid
	tile["city_state_id"] = ""

	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var sp_def: Dictionary = ruleset.get_species(str(nation.get("species_id", "")))
	var city_type_id: String = ruleset.get_default_city_type_id(sp_def)
	var ct: Dictionary = ruleset.get_city_type(city_type_id)
	var sp_city: Dictionary = sp_def.get("city_stat_mods", {}) as Dictionary
	var border_radius: int = maxi(1, int(ct.get("border_radius", ruleset.config.get("initial_border_radius", 1))) + int(sp_city.get("border_radius_add", 0)))
	var cid: String = state.allocate_city_id()
	var is_capital: bool = state.get_nation_cities(active_nid).is_empty()
	var initial_buildings: Array[String] = []
	var cap_bldg: String = str(ruleset.config.get("capital_building_id", "palace"))
	if is_capital and not cap_bldg.is_empty() and ruleset.buildings.has(cap_bldg):
		initial_buildings.append(cap_bldg)
	var cs_def_id: String = str(cs.get("def_id", ""))
	var cs_def_a: Dictionary = ruleset.get_city_state(cs_def_id)
	var unique_bid: String = str(cs_def_a.get("unique_building_id", ""))
	if not unique_bid.is_empty() and ruleset.buildings.has(unique_bid) and not initial_buildings.has(unique_bid):
		initial_buildings.append(unique_bid)

	var cs_name: String = str(cs.get("name", cs_id))
	var annexed_pop: int = maxi(2, int(cs.get("population", 2)))
	var city: Dictionary = {
		"id": cid,
		"name": cs_name,
		"nation_id": active_nid,
		"city_type_id": city_type_id,
		"origin_city_state_id": cs_def_id,
		"x": pos.x,
		"y": pos.y,
		"is_capital": is_capital,
		"is_puppet": false,
		"unrest_turns": 0,
		"focus": "balanced",
		"population": annexed_pop,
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
	var cstats: Dictionary = get_city_combat_stats(state, ruleset, city)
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
	recompute_visibility(state, ruleset, active_nid)
	var events: Array[Dictionary] = [{
		"type": "city_state_annexed",
		"city_state_id": cs_id,
		"city_id": cid,
		"city_name": cs_name,
		"nation_id": active_nid,
		"unique_building_id": unique_bid,
		"origin_city_state_id": cs_def_id,
		"population": annexed_pop,
		"pos": [pos.x, pos.y],
	}]
	var ub_log_suf: String = ""
	if not unique_bid.is_empty() and ruleset.buildings.has(unique_bid):
		ub_log_suf = " + %s pre-built" % str(ruleset.get_building(unique_bid).get("name", unique_bid))
	state.record_turn_event(active_nid, "diplomacy", "🏛 Peacefully Annexed %s into your empire (Pop %d, zero unrest%s)!" % [cs_name, annexed_pop, ub_log_suf], pos)
	for other_nid: String in state.nation_order:
		if other_nid != active_nid and not state.is_raider_nation(other_nid) and (cs.get("met_by", []) as Array).has(other_nid):
			state.record_turn_event(other_nid, "diplomacy", "🏛 %s peacefully annexed City-State %s!" % [state.get_display_nation_name(other_nid, active_nid), cs_name], pos)
	_check_victory(state, ruleset, events)
	return _ok(events)


static func detect_runaway_leader(state: GameState, ruleset: Ruleset) -> String:
	## Returns nation_id if any living sovereign civilization has reached >=70% progress
	## toward an enabled victory condition (Science, Culture/Yield, or Domination).
	if state == null or ruleset == null:
		return ""
	var alive: Array[String] = []
	for nid: String in state.nation_order:
		if state.is_raider_nation(nid):
			continue
		var n: Dictionary = state.nations.get(nid, {}) as Dictionary
		if not bool(n.get("eliminated", false)) and str(n.get("vassal_of", "")).is_empty():
			alive.append(nid)
	if alive.size() < 2:
		return ""

	var victory_list: Array = ruleset.victories.values()
	var total_cities: int = maxi(1, state.cities.size())
	var total_techs: int = maxi(1, ruleset.technologies.size())
	var progress_by_nation: Dictionary = {}
	for nid: String in alive:
		progress_by_nation[nid] = 0.0

	for v_var: Variant in victory_list:
		var v: Dictionary = v_var as Dictionary
		if not bool(v.get("enabled", true)):
			continue
		var vid: String = str(v.get("id", str(v.get("type", ""))))
		if state.disabled_victory_ids.has(vid):
			continue
		var vtype: String = str(v.get("type", ""))
		match vtype:
			"domination":
				if alive.size() >= 3:
					for nid: String in alive:
						var c_cnt: int = state.get_nation_cities(nid).size()
						if c_cnt >= 4:
							var ratio: float = float(c_cnt) / float(total_cities)
							if ratio >= 0.60:
								progress_by_nation[nid] = maxf(float(progress_by_nation[nid]), minf(0.99, ratio * 1.18))
			"yield_threshold":
				var req_yid: String = str(v.get("yield_id", ""))
				var threshold: float = maxf(1.0, float(get_scaled_cost(state, int(v.get("threshold", 1000)))))
				for nid: String in alive:
					var sp: Dictionary = (state.nations[nid] as Dictionary).get("yield_stockpiles", {}) as Dictionary
					var ratio: float = float(sp.get(req_yid, 0)) / threshold
					progress_by_nation[nid] = maxf(float(progress_by_nation[nid]), ratio)
			"tech_era":
				var target_era: String = str(v.get("era_id", ""))
				var era_techs: Array[String] = []
				for tid_var: Variant in ruleset.technologies.keys():
					if str(ruleset.get_tech(str(tid_var)).get("era", "")) == target_era:
						era_techs.append(str(tid_var))
				for nid: String in alive:
					var unlocked: Array = (state.nations[nid] as Dictionary).get("unlocked_techs", []) as Array
					var overall_ratio: float = float(unlocked.size()) / float(total_techs)
					var era_done: int = 0
					for et: String in era_techs:
						if unlocked.has(et):
							era_done += 1
					var era_boost: float = 0.72 + 0.25 * (float(era_done) / float(maxi(1, era_techs.size()))) if era_done > 0 else overall_ratio
					progress_by_nation[nid] = maxf(float(progress_by_nation[nid]), maxf(overall_ratio, era_boost))
			"tech_id":
				for nid: String in alive:
					var unlocked: Array = (state.nations[nid] as Dictionary).get("unlocked_techs", []) as Array
					var ratio: float = float(unlocked.size()) / float(total_techs)
					progress_by_nation[nid] = maxf(float(progress_by_nation[nid]), ratio)

	var best_nid: String = ""
	var best_prog: float = 0.0
	var second_prog: float = 0.0
	for nid: String in alive:
		var p: float = float(progress_by_nation.get(nid, 0.0))
		if p > best_prog:
			second_prog = best_prog
			best_prog = p
			best_nid = nid
		elif p > second_prog:
			second_prog = p
	if best_prog >= 0.70 and (best_prog - second_prog >= 0.06 or best_prog >= 0.80):
		return best_nid
	return ""


static func _ok(events: Array[Dictionary]) -> Dictionary:
	return {"ok": true, "error": "", "events": events}


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "error": message, "events": [] as Array[Dictionary]}
