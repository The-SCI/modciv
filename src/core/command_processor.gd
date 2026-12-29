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
		"plunder_trade_route":
			return EspionageCouncilProcessor.cmd_plunder_trade_route(state, ruleset, cmd)
		"deploy_spy_mission":
			return EspionageCouncilProcessor.cmd_deploy_spy_mission(state, ruleset, cmd)
		"cast_council_vote":
			return EspionageCouncilProcessor.cmd_cast_council_vote(state, ruleset, cmd)
		"end_turn":
			return _cmd_end_turn(state, ruleset, cmd)
		_:
			return _fail("Unknown command type '%s'." % cmd_type)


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
	return CombatProcessor.get_city_combat_stats(state, ruleset, city)

static func is_city_besieged(state: GameState, ruleset: Ruleset, city: Dictionary) -> bool:
	return CombatProcessor.is_city_besieged(state, ruleset, city)

static func get_unit_upgrade_info(state: GameState, ruleset: Ruleset, unit: Dictionary) -> Dictionary:
	return CombatProcessor.get_unit_upgrade_info(state, ruleset, unit)

static func get_rush_buy_cost(state: GameState, ruleset: Ruleset, city: Dictionary, item_type: String, item_id: String) -> int:
	return CityProcessor.get_rush_buy_cost(state, ruleset, city, item_type, item_id)

static func get_item_production_cost(state: GameState, ruleset: Ruleset, nation_id: String, item_type: String, item_id: String) -> int:
	return CityProcessor.get_item_production_cost(state, ruleset, nation_id, item_type, item_id)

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
		var trid: String = str(t.get("resource", ""))
		if trid.is_empty():
			continue
		if str(t.get("owner_nation_id", "")) == nation_id:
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
	return DiplomacyProcessor.get_nation_trade_route_cap(state, ruleset, nation_id)

static func compute_trade_route_yields(state: GameState, ruleset: Ruleset, from_city: Dictionary, to_city: Dictionary) -> Dictionary:
	return DiplomacyProcessor.compute_trade_route_yields(state, ruleset, from_city, to_city)

static func get_nation_trade_route_yields(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	return DiplomacyProcessor.get_nation_trade_route_yields(state, ruleset, nation_id)

static func get_nation_international_trade_yields(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	return DiplomacyProcessor.get_nation_international_trade_yields(state, ruleset, nation_id)

static func get_tile_purchase_cost(state: GameState, ruleset: Ruleset, city: Dictionary, cell: Vector2i) -> int:
	return CityProcessor.get_tile_purchase_cost(state, ruleset, city, cell)

static func get_buyable_tiles_with_costs(state: GameState, ruleset: Ruleset, city_id: String) -> Dictionary:
	return CityProcessor.get_buyable_tiles_with_costs(state, ruleset, city_id)

static func get_builder_initial_charges(state: GameState, ruleset: Ruleset, nation_id: String, type_id: String) -> int:
	return CombatProcessor.get_builder_initial_charges(state, ruleset, nation_id, type_id)

static func spawn_unit_instance(state: GameState, ruleset: Ruleset, nation_id: String, type_id: String, pos: Vector2i, bonus_xp: int = 0) -> Dictionary:
	return CombatProcessor.spawn_unit_instance(state, ruleset, nation_id, type_id, pos, bonus_xp)

static func _cmd_move_unit(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_move_unit(state, ruleset, cmd)

static func _cmd_move_army(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_move_army(state, ruleset, cmd)

static func _claim_ruin_if_present(state: GameState, ruleset: Ruleset, unit: Dictionary, cell: Vector2i, events: Array[Dictionary]) -> void:
	CombatProcessor._claim_ruin_if_present(state, ruleset, unit, cell, events)

static func _check_clear_raider_camp(state: GameState, ruleset: Ruleset, unit: Dictionary, cell: Vector2i, events: Array[Dictionary]) -> void:
	CombatProcessor._check_clear_raider_camp(state, ruleset, unit, cell, events)

static func _cmd_attack_unit(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_attack_unit(state, ruleset, cmd)

static func _cmd_attack_city(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_attack_city(state, ruleset, cmd)

static func _cmd_capture_city_decision(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_capture_city_decision(state, ruleset, cmd)

static func _raze_city(state: GameState, cid: String) -> void:
	CombatProcessor._raze_city(state, cid)

static func _cmd_city_bombard(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_city_bombard(state, ruleset, cmd)

static func _cmd_found_city(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CityProcessor._cmd_found_city(state, ruleset, cmd)

static func _cmd_build_improvement(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CityProcessor._cmd_build_improvement(state, ruleset, cmd)

static func _cmd_build_road(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CityProcessor._cmd_build_road(state, ruleset, cmd)

static func _consume_builder_charge(state: GameState, ruleset: Ruleset, unit: Dictionary, events: Array[Dictionary]) -> bool:
	return CityProcessor._consume_builder_charge(state, ruleset, unit, events)

static func _cmd_city_build_improvement(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CityProcessor._cmd_city_build_improvement(state, ruleset, cmd)

static func is_building_wonder(ruleset: Ruleset, building_id: String) -> bool:
	return CityProcessor.is_building_wonder(ruleset, building_id)

static func get_wonder_builders(state: GameState, building_id: String) -> Array[Dictionary]:
	return CityProcessor.get_wonder_builders(state, building_id)

static func _on_wonder_started_if_applicable(state: GameState, ruleset: Ruleset, city: Dictionary, item_type: String, item_id: String, events: Array[Dictionary]) -> void:
	CityProcessor._on_wonder_started_if_applicable(state, ruleset, city, item_type, item_id, events)

static func _complete_wonder_if_applicable(state: GameState, ruleset: Ruleset, city: Dictionary, building_id: String, events: Array[Dictionary]) -> void:
	CityProcessor._complete_wonder_if_applicable(state, ruleset, city, building_id, events)

static func _validate_production_item(state: GameState, ruleset: Ruleset, city: Dictionary, item_type: String, item_id: String) -> String:
	return CityProcessor._validate_production_item(state, ruleset, city, item_type, item_id)

static func _cmd_set_city_production(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CityProcessor._cmd_set_city_production(state, ruleset, cmd)

static func _cmd_queue_city_production(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CityProcessor._cmd_queue_city_production(state, ruleset, cmd)

static func _cmd_remove_queued_production(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CityProcessor._cmd_remove_queued_production(state, _ruleset, cmd)

static func _cmd_rush_buy(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CityProcessor._cmd_rush_buy(state, ruleset, cmd)

static func _cmd_set_city_focus(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CityProcessor._cmd_set_city_focus(state, ruleset, cmd)

static func _cmd_buy_tile(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CityProcessor._cmd_buy_tile(state, ruleset, cmd)

static func _cmd_set_research(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return EventProcessor._cmd_set_research(state, ruleset, cmd)

static func compute_ordered_tech_path(ruleset: Ruleset, unlocked: Array, target_tech_id: String) -> Array[String]:
	return EventProcessor.compute_ordered_tech_path(ruleset, unlocked, target_tech_id)

static func _dfs_tech_path(ruleset: Ruleset, unlocked: Array, tid: String, visiting: Dictionary, visited: Dictionary, order: Array[String]) -> void:
	EventProcessor._dfs_tech_path(ruleset, unlocked, tid, visiting, visited, order)

static func _cmd_set_research_path(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return EventProcessor._cmd_set_research_path(state, ruleset, cmd)

static func _cmd_fortify_unit(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_fortify_unit(state, ruleset, cmd)

static func _cmd_set_unit_stance(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_set_unit_stance(state, ruleset, cmd)

static func _cmd_set_unit_sleep(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_set_unit_sleep(state, _ruleset, cmd)

static func _cmd_skip_unit_turn(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_skip_unit_turn(state, _ruleset, cmd)

static func _cmd_set_unit_auto_explore(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_set_unit_auto_explore(state, ruleset, cmd)

static func _cmd_set_unit_move_target(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_set_unit_move_target(state, ruleset, cmd)

static func _has_nearby_hostile(state: GameState, ruleset: Ruleset, unit: Dictionary, radius: int = 2) -> bool:
	return CombatProcessor._has_nearby_hostile(state, ruleset, unit, radius)

static func _step_unit_automated(state: GameState, ruleset: Ruleset, unit: Dictionary, dest: Vector2i, move_cost: float, events: Array[Dictionary]) -> void:
	CombatProcessor._step_unit_automated(state, ruleset, unit, dest, move_cost, events)

static func _execute_waypoint_turn(state: GameState, ruleset: Ruleset, unit: Dictionary, events: Array[Dictionary]) -> void:
	CombatProcessor._execute_waypoint_turn(state, ruleset, unit, events)

static func _should_pause_auto_explore_for_danger(state: GameState, ruleset: Ruleset, unit: Dictionary) -> bool:
	return CombatProcessor._should_pause_auto_explore_for_danger(state, ruleset, unit)

static func _execute_auto_explore_turn(
	state: GameState,
	ruleset: Ruleset,
	unit: Dictionary,
	events: Array[Dictionary],
	claimed_targets: Array[Vector2i] = []
) -> void:
	CombatProcessor._execute_auto_explore_turn(state, ruleset, unit, events, claimed_targets)

static func _cmd_upgrade_unit(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_upgrade_unit(state, ruleset, cmd)

static func _cmd_choose_promotion(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_choose_promotion(state, ruleset, cmd)

static func _cmd_adopt_policy(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return EventProcessor._cmd_adopt_policy(state, ruleset, cmd)

static func _apply_war_declaration(state: GameState, attacker_nid: String, target_nid: String, events: Array[Dictionary], is_defensive_pact_trigger: bool = false) -> void:
	DiplomacyProcessor._apply_war_declaration(state, attacker_nid, target_nid, events, is_defensive_pact_trigger)

static func _cmd_set_diplomacy(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return DiplomacyProcessor._cmd_set_diplomacy(state, _ruleset, cmd)

static func _cmd_propose_truce(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return DiplomacyProcessor._cmd_propose_truce(state, _ruleset, cmd)

static func can_demand_capitulation(state: GameState, ruleset: Ruleset, overlord_nid: String, target_nid: String) -> Dictionary:
	return DiplomacyProcessor.can_demand_capitulation(state, ruleset, overlord_nid, target_nid)

static func _cmd_demand_capitulation(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return DiplomacyProcessor._cmd_demand_capitulation(state, ruleset, cmd)

static func _compute_military_power(state: GameState, ruleset: Ruleset, nation_id: String) -> float:
	return DiplomacyProcessor._compute_military_power(state, ruleset, nation_id)

static func _cmd_trade_goods(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return DiplomacyProcessor._cmd_trade_goods(state, ruleset, cmd)

static func _cmd_establish_trade_route(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return DiplomacyProcessor._cmd_establish_trade_route(state, ruleset, cmd)

static func _cmd_cancel_trade_route(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return DiplomacyProcessor._cmd_cancel_trade_route(state, _ruleset, cmd)

static func get_research_pact_bonus_mult(state: GameState, nation_id: String) -> float:
	return DiplomacyProcessor.get_research_pact_bonus_mult(state, nation_id)

static func _cmd_diplomacy_treaty(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return DiplomacyProcessor._cmd_diplomacy_treaty(state, ruleset, cmd)

static func pick_governor_production(state: GameState, ruleset: Ruleset, city: Dictionary) -> Dictionary:
	return CityProcessor.pick_governor_production(state, ruleset, city)

static func _cmd_city_set_governor(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CityProcessor._cmd_city_set_governor(state, ruleset, cmd)

static func _cmd_city_set_rally_point(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CityProcessor._cmd_city_set_rally_point(state, ruleset, cmd)

static func _cmd_set_unit_auto_improve(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CityProcessor._cmd_set_unit_auto_improve(state, ruleset, cmd)

static func _cmd_set_army_move_target(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CombatProcessor._cmd_set_army_move_target(state, ruleset, cmd)

static func _cmd_city_apply_template(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return CityProcessor._cmd_city_apply_template(state, ruleset, cmd)

static func _cmd_diplomacy_trade(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return DiplomacyProcessor._cmd_diplomacy_trade(state, ruleset, cmd)

static func process_raider_round(state: GameState, ruleset: Ruleset, events: Array[Dictionary]) -> void:
	TurnProcessor.process_raider_round(state, ruleset, events)

static func _pick_raider_unit_for_turn(state: GameState, ruleset: Ruleset, raider_cfg: Dictionary, tile_domain: String) -> String:
	return TurnProcessor._pick_raider_unit_for_turn(state, ruleset, raider_cfg, tile_domain)

static func _cmd_end_turn(state: GameState, ruleset: Ruleset, _cmd: Dictionary) -> Dictionary:
	return TurnProcessor._cmd_end_turn(state, ruleset, _cmd)

static func _process_nation_turn_start(state: GameState, ruleset: Ruleset, nation_id: String, events: Array[Dictionary]) -> void:
	TurnProcessor._process_nation_turn_start(state, ruleset, nation_id, events)

static func compute_nation_unit_upkeep(state: GameState, ruleset: Ruleset, nation_id: String) -> int:
	return TurnProcessor.compute_nation_unit_upkeep(state, ruleset, nation_id)

static func _pick_best_border_expansion_tile(state: GameState, ruleset: Ruleset, city: Dictionary, max_rad: int) -> Vector2i:
	return CityProcessor._pick_best_border_expansion_tile(state, ruleset, city, max_rad)

static func _pick_puppet_building(ruleset: Ruleset, nation: Dictionary, city: Dictionary) -> String:
	return CityProcessor._pick_puppet_building(ruleset, nation, city)

static func _tick_city_goods(state: GameState, ruleset: Ruleset, city: Dictionary, events: Array[Dictionary]) -> void:
	CityProcessor._tick_city_goods(state, ruleset, city, events)

static func get_city_influence_radius(ruleset: Ruleset, city: Dictionary) -> int:
	return CityProcessor.get_city_influence_radius(ruleset, city)

static func get_controlling_city_id(state: GameState, cell: Vector2i) -> String:
	return CityProcessor.get_controlling_city_id(state, cell)

static func compute_improvement_pop_bonus(ruleset: Ruleset, tile: Dictionary, city_pop: int) -> Dictionary:
	return CityProcessor.compute_improvement_pop_bonus(ruleset, tile, city_pop)

static func compute_tile_yields(ruleset: Ruleset, tile: Dictionary, owner_abilities: Array = []) -> Dictionary:
	return CityProcessor.compute_tile_yields(ruleset, tile, owner_abilities)

static func compute_tile_yields_with_city_pop(ruleset: Ruleset, tile: Dictionary, city_pop: int, owner_abilities: Array = []) -> Dictionary:
	return CityProcessor.compute_tile_yields_with_city_pop(ruleset, tile, city_pop, owner_abilities)

static func compute_effective_tile_yields(state: GameState, ruleset: Ruleset, cell: Vector2i, owner_abilities: Array = []) -> Dictionary:
	return CityProcessor.compute_effective_tile_yields(state, ruleset, cell, owner_abilities)

static func _process_city_improvement_takeovers(state: GameState, ruleset: Ruleset, nation_id: String, events: Array[Dictionary]) -> void:
	CityProcessor._process_city_improvement_takeovers(state, ruleset, nation_id, events)

static func compute_city_yields(state: GameState, ruleset: Ruleset, city: Dictionary) -> Dictionary:
	return CityProcessor.compute_city_yields(state, ruleset, city)

static func compute_city_stability(state: GameState, ruleset: Ruleset, city: Dictionary, net_food_opt: int = -9999) -> Dictionary:
	return CityProcessor.compute_city_stability(state, ruleset, city, net_food_opt)

static func _focus_to_yield_id(ruleset: Ruleset, focus: String) -> String:
	return CityProcessor._focus_to_yield_id(ruleset, focus)

static func food_needed_for_growth(ruleset: Ruleset, population: int, speed_mult: float = 1.0) -> int:
	return CityProcessor.food_needed_for_growth(ruleset, population, speed_mult)

static func get_xp_for_next_level(ruleset: Ruleset, current_level: int) -> int:
	return CombatProcessor.get_xp_for_next_level(ruleset, current_level)

static func _check_promotion_eligibility(ruleset: Ruleset, unit: Dictionary, pdef: Dictionary) -> String:
	return CombatProcessor._check_promotion_eligibility(ruleset, unit, pdef)

static func get_available_promotions_for_unit(ruleset: Ruleset, unit: Dictionary) -> Array[Dictionary]:
	return CombatProcessor.get_available_promotions_for_unit(ruleset, unit)

static func recompute_visibility(state: GameState, ruleset: Ruleset, nation_id: String) -> void:
	TurnProcessor.recompute_visibility(state, ruleset, nation_id)

static func discover_nations_in_visibility(state: GameState, nation_id: String, ruleset: Ruleset = null) -> void:
	TurnProcessor.discover_nations_in_visibility(state, nation_id, ruleset)

static func _spawn_trained_unit(state: GameState, ruleset: Ruleset, city: Dictionary, type_id: String) -> Dictionary:
	return CombatProcessor._spawn_trained_unit(state, ruleset, city, type_id)

static func _transfer_city_ownership(state: GameState, ruleset: Ruleset, city: Dictionary, new_nid: String) -> void:
	CombatProcessor._transfer_city_ownership(state, ruleset, city, new_nid)

static func _transfer_cargo(from_unit: Dictionary, to_unit: Dictionary, max_cap: int) -> Dictionary:
	return CombatProcessor._transfer_cargo(from_unit, to_unit, max_cap)

static func compute_nation_score(state: GameState, nation_id: String) -> int:
	return TurnProcessor.compute_nation_score(state, nation_id)

static func nation_has_city_founder(state: GameState, ruleset: Ruleset, nation_id: String) -> bool:
	return TurnProcessor.nation_has_city_founder(state, ruleset, nation_id)

static func _eliminate_nation(state: GameState, nation_id: String, events: Array[Dictionary]) -> void:
	TurnProcessor._eliminate_nation(state, nation_id, events)

static func _check_victory(state: GameState, ruleset: Ruleset, events: Array[Dictionary]) -> void:
	TurnProcessor._check_victory(state, ruleset, events)

static func _award_victory(state: GameState, nation_id: String, reason: String, events: Array[Dictionary]) -> void:
	TurnProcessor._award_victory(state, nation_id, reason, events)

static func _is_city_coastal(state: GameState, ruleset: Ruleset, city: Dictionary) -> bool:
	return CityProcessor._is_city_coastal(state, ruleset, city)

static func _next_city_name(ruleset: Ruleset, nation: Dictionary) -> String:
	return CityProcessor._next_city_name(ruleset, nation)

static func _add_yields(target: Dictionary, delta: Variant, yids: Array[String]) -> void:
	if not (delta is Dictionary):
		return
	var d: Dictionary = delta as Dictionary
	for k: String in yids:
		if d.has(k):
			target[k] = int(target.get(k, 0)) + int(d[k])


static func is_tech_boosted(state: GameState, ruleset: Ruleset, nation_id: String, tech_id: String) -> bool:
	return EventProcessor.is_tech_boosted(state, ruleset, nation_id, tech_id)

static func get_tech_research_cost(state: GameState, ruleset: Ruleset, nation_id: String, tech_id: String) -> int:
	return EventProcessor.get_tech_research_cost(state, ruleset, nation_id, tech_id)

static func trigger_eureka_check(state: GameState, ruleset: Ruleset, nation_id: String, trigger_type: String, target: String, events: Array[Dictionary]) -> void:
	EventProcessor.trigger_eureka_check(state, ruleset, nation_id, trigger_type, target, events)

static func get_pending_dilemma(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	return EventProcessor.get_pending_dilemma(state, ruleset, nation_id)

static func format_dilemma_effects_preview(ruleset: Ruleset, nation_id: String, eff: Dictionary) -> String:
	return EventProcessor.format_dilemma_effects_preview(ruleset, nation_id, eff)

static func _dilemma_trigger_met(state: GameState, nation_id: String, trig: Dictionary) -> bool:
	return EventProcessor._dilemma_trigger_met(state, nation_id, trig)

static func _evaluate_nation_dilemmas(state: GameState, ruleset: Ruleset, nation_id: String, events: Array[Dictionary]) -> void:
	EventProcessor._evaluate_nation_dilemmas(state, ruleset, nation_id, events)

static func _cmd_choose_dilemma(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return EventProcessor._cmd_choose_dilemma(state, ruleset, cmd)

static func get_city_state_quest_label(quest_type: String) -> String:
	return DiplomacyProcessor.get_city_state_quest_label(quest_type)

static func get_nation_suzerain_bonuses(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	return DiplomacyProcessor.get_nation_suzerain_bonuses(state, ruleset, nation_id)

static func get_nation_suzerain_yields(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	return DiplomacyProcessor.get_nation_suzerain_yields(state, ruleset, nation_id)

static func get_city_state_gift_terms(ruleset: Ruleset, cs: Dictionary) -> Dictionary:
	return DiplomacyProcessor.get_city_state_gift_terms(ruleset, cs)

static func get_city_state_suzerain_threshold(ruleset: Ruleset, cs: Dictionary) -> int:
	return DiplomacyProcessor.get_city_state_suzerain_threshold(ruleset, cs)

static func nation_has_city_state_building_access(state: GameState, nation_id: String, cs_def_id: String) -> bool:
	return DiplomacyProcessor.nation_has_city_state_building_access(state, nation_id, cs_def_id)

static func _apply_city_state_passive_influence(state: GameState, ruleset: Ruleset, nation_id: String, mod_key: String, reason_label: String, events: Array[Dictionary]) -> void:
	DiplomacyProcessor._apply_city_state_passive_influence(state, ruleset, nation_id, mod_key, reason_label, events)

static func _recompute_city_state_suzerain(state: GameState, ruleset: Ruleset, cs: Dictionary, events: Array[Dictionary]) -> void:
	DiplomacyProcessor._recompute_city_state_suzerain(state, ruleset, cs, events)

static func _check_city_state_quests(state: GameState, ruleset: Ruleset, nation_id: String, quest_type: String, events: Array[Dictionary]) -> void:
	DiplomacyProcessor._check_city_state_quests(state, ruleset, nation_id, quest_type, events)

static func _boost_city_state_growth(cs: Dictionary, amount: int) -> void:
	DiplomacyProcessor._boost_city_state_growth(cs, amount)

static func _tick_city_state_population_growth(state: GameState, ruleset: Ruleset) -> void:
	DiplomacyProcessor._tick_city_state_population_growth(state, ruleset)

static func _cmd_city_state_gift(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return DiplomacyProcessor._cmd_city_state_gift(state, ruleset, cmd)

static func _cmd_city_state_annex(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	return DiplomacyProcessor._cmd_city_state_annex(state, ruleset, cmd)

static func detect_runaway_leader(state: GameState, ruleset: Ruleset) -> String:
	return DiplomacyProcessor.detect_runaway_leader(state, ruleset)

static func _ok(events: Array[Dictionary]) -> Dictionary:
	return {"ok": true, "error": "", "events": events}


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "error": message, "events": [] as Array[Dictionary]}
