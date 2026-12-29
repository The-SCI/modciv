class_name TurnProcessor
extends RefCounted
## Turn pipeline, nation turn-start processing, Raider AI rounds, visibility, first contact, elimination & victory evaluation.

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
					var su: Dictionary = CommandProcessor.spawn_unit_instance(state, ruleset, raider_id, utype, spawn_cell, 0)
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
		var eff_m: float = maxf(1.0, CommandProcessor.get_effective_unit_stat(state, ruleset, ru, "moves"))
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
				var def_xp_need_r: int = CommandProcessor.get_xp_for_next_level(ruleset, int(pdef.get("level", 1)))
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
		if ruleset.units.has(eid) and not ruleset.is_unit_player_only(eid):
			return eid
	var candidates: Array[Dictionary] = []
	for uid_v: Variant in ruleset.units.keys():
		var uid: String = str(uid_v)
		if ruleset.is_unit_player_only(uid):
			continue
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
		return CommandProcessor._fail("No nations in game.")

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
		CommandProcessor._tick_city_state_population_growth(state, ruleset)
		EspionageCouncilProcessor.advance_trade_caravans(state)
		EspionageCouncilProcessor.process_world_council_and_crisis(state, ruleset, events)
		EspionageCouncilProcessor.record_turn_history_snapshot(state, ruleset)
		_check_victory(state, ruleset, events)
		if not state.winner_nation_id.is_empty():
			EspionageCouncilProcessor.record_turn_history_snapshot(state, ruleset, true)
			return CommandProcessor._ok(events)

	var curr_nid: String = state.get_active_nation_id()
	if not bool((state.nations.get(curr_nid, {}) as Dictionary).get("eliminated", false)):
		_process_nation_turn_start(state, ruleset, curr_nid, events)
		recompute_visibility(state, ruleset, curr_nid)
	_check_victory(state, ruleset, events)
	if not state.winner_nation_id.is_empty():
		EspionageCouncilProcessor.record_turn_history_snapshot(state, ruleset, true)
	return CommandProcessor._ok(events)


static func _process_nation_turn_start(state: GameState, ruleset: Ruleset, nation_id: String, events: Array[Dictionary]) -> void:
	EspionageCouncilProcessor.process_spy_missions_for_nation(state, ruleset, nation_id, events)
	var nation: Dictionary = state.nations[nation_id] as Dictionary
	var sp_def: Dictionary = ruleset.get_species(str(nation.get("species_id", "")))
	var nation_ab: Array = CommandProcessor.collect_nation_abilities(state, ruleset, nation_id)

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
	var acc_res_turn: Dictionary = CommandProcessor.get_nation_accessible_resources(state, ruleset, nation_id) if stability_enabled else {}
	var stab_sum: int = 0
	var stab_city_cnt: int = 0
	for city: Dictionary in state.get_nation_cities(nation_id):
		var cpos_u: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
		if int(city.get("siege_breach_turns", 0)) > 0:
			city["siege_breach_turns"] = maxi(0, int(city["siege_breach_turns"]) - 1)
		if int(city.get("unrest_turns", 0)) > 0:
			var has_garr: bool = not state.get_combat_units_at(cpos_u, ruleset, nation_id).is_empty()
			city["unrest_turns"] = maxi(0, int(city["unrest_turns"]) - (2 if has_garr else 1))
		var cyields: Dictionary = CityProcessor.compute_city_yields(state, ruleset, city, nation_ab, acc_res_turn)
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
		var cstats: Dictionary = CommandProcessor.get_city_combat_stats(state, ruleset, city)
		city["max_hp"] = int(cstats["max_hp"])
		if not CommandProcessor.is_city_besieged(state, ruleset, city):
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
		var growth_need: int = CommandProcessor.food_needed_for_growth(ruleset, pop, state.speed_multiplier)
		if int(city["food_stored"]) >= growth_need:
			city["food_stored"] = int(city["food_stored"]) - growth_need
			city["population"] = pop + 1
			events.append({"type": "city_grew", "city_id": str(city["id"]), "population": int(city["population"])})
			state.record_turn_event(nation_id, "city", "%s grew to Pop %d" % [str(city["name"]), int(city["population"])], cpos)
			CommandProcessor.trigger_eureka_check(state, ruleset, nation_id, "pop_reached", str(int(city["population"])), events)

		# Organic single-tile Culture Border expansion (preferring resources & rivers)
		city["culture_stored"] = int(city.get("culture_stored", 0)) + maxi(0, int(cyields.get(exp_yid, 0)))
		var ct: Dictionary = ruleset.get_city_type(str(city.get("city_type_id", "")))
		var max_rad: int = maxi(2, int(ct.get("max_work_radius", ruleset.config.get("max_city_work_radius", 2))))
		if state.is_twist_enabled("one_city") and bool(city.get("is_capital", false)):
			max_rad += 1
		var border_need: int = CommandProcessor.get_scaled_cost(state, 18 + int(city.get("border_radius", 1)) * 10)
		if int(city["culture_stored"]) >= border_need:
			var claimed_cell: Vector2i = CommandProcessor._pick_best_border_expansion_tile(state, ruleset, city, max_rad)
			if claimed_cell.x >= 0:
				city["culture_stored"] = int(city["culture_stored"]) - border_need
				var claimed_tile: Dictionary = state.get_tile(claimed_cell)
				claimed_tile["owner_nation_id"] = nation_id
				claimed_tile["owner_city_id"] = str(city["id"])
				var d: int = HexMath.hex_distance_map(cpos, claimed_cell, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
				if d > int(city.get("border_radius", 1)):
					city["border_radius"] = d
				events.append({"type": "borders_expanded", "city_id": str(city["id"]), "pos": [claimed_cell.x, claimed_cell.y], "radius": int(city["border_radius"])})

		CommandProcessor._tick_city_goods(state, ruleset, city, events)

		# Puppet cities auto-pick cheap unbuilt economic buildings
		if is_puppet and (city.get("current_production", {}) as Dictionary).is_empty():
			var auto_b: String = CommandProcessor._pick_puppet_building(ruleset, nation, city)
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
				var final_cost: int = CommandProcessor.get_item_production_cost(state, ruleset, nation_id, item_type, item_id)
				if int(city["production_stored"]) >= final_cost:
					city["production_stored"] = int(city["production_stored"]) - final_cost
					city["current_production"] = {}
					if item_type == "building":
						var blist: Array = city.get("buildings", []) as Array
						if not blist.has(item_id):
							blist.append(item_id)
						city["buildings"] = blist
						var updated_stats: Dictionary = CommandProcessor.get_city_combat_stats(state, ruleset, city)
						city["max_hp"] = int(updated_stats["max_hp"])
						city["hp"] = mini(int(city["max_hp"]), int(city["hp"]) + 25)
						events.append({"type": "building_completed", "city_id": str(city["id"]), "building_id": item_id})
						CommandProcessor.trigger_eureka_check(state, ruleset, nation_id, "build_building", item_id, events)
						if CommandProcessor.is_building_wonder(ruleset, item_id):
							CommandProcessor._complete_wonder_if_applicable(state, ruleset, city, item_id, events)
							CommandProcessor.trigger_eureka_check(state, ruleset, nation_id, "build_wonder", item_id, events)
							CommandProcessor._check_city_state_quests(state, ruleset, nation_id, "build_wonder", events)
							WorldSystems.grant_hero_momentum(state, nation_id, 25)
						else:
							state.record_turn_event(nation_id, "build", "%s completed %s" % [str(city["name"]), str(ruleset.get_building(item_id).get("name", item_id))], cpos)
					elif item_type == "unit":
						var u_spawn: Dictionary = CommandProcessor._spawn_trained_unit(state, ruleset, city, item_id)
						events.append({"type": "unit_trained", "city_id": str(city["id"]), "unit_id": str(u_spawn["id"]), "type_id": item_id})
						state.record_turn_event(nation_id, "build", "%s trained %s" % [str(city["name"]), str(ruleset.get_unit(item_id).get("name", item_id))], cpos)
						CommandProcessor.trigger_eureka_check(state, ruleset, nation_id, "train_unit", item_id, events)
						if str(ruleset.get_unit(item_id).get("role", "combat")) != "civilian":
							CommandProcessor._check_city_state_quests(state, ruleset, nation_id, "train_units", events)
					# Pop next queued item automatically
					var q: Array = city.get("production_queue", []) as Array
					while not q.is_empty():
						var nxt: Dictionary = q.pop_front() as Dictionary
						var nxt_t: String = str(nxt.get("item_type", ""))
						var nxt_id: String = str(nxt.get("item_id", ""))
						if CommandProcessor._validate_production_item(state, ruleset, city, nxt_t, nxt_id).is_empty():
							city["current_production"] = nxt
							CommandProcessor._on_wonder_started_if_applicable(state, ruleset, city, nxt_t, nxt_id, events)
							break
					city["production_queue"] = q
					if (city.get("current_production", {}) as Dictionary).is_empty() and bool(city.get("governor", false)) and not bool(city.get("is_puppet", false)):
						var gov_pick: Dictionary = CommandProcessor.pick_governor_production(state, ruleset, city)
						if not gov_pick.is_empty():
							city["current_production"] = gov_pick
							events.append({"type": "governor_queued", "city_id": str(city["id"]), "item_type": str(gov_pick["item_type"]), "item_id": str(gov_pick["item_id"])})

	# 1a. Metropolis Improvement Takeover: large cities absorb improvements from smaller neighbors
	CommandProcessor._process_city_improvement_takeovers(state, ruleset, nation_id, events)

	# 1b. International Trade Route, Luxury Resource & City-State Suzerain Empire Bonuses
	CommandProcessor._add_yields(empire_totals, CommandProcessor.get_nation_international_trade_yields(state, ruleset, nation_id), yids)
	CommandProcessor._add_yields(empire_totals, CommandProcessor.get_nation_luxury_bonus_yields(state, ruleset, nation_id), yids)
	CommandProcessor._add_yields(empire_totals, CommandProcessor.get_nation_suzerain_yields(state, ruleset, nation_id), yids)

	# 1c. Active Research Pact (+15% Science while at peace)
	var rp_mult: float = CommandProcessor.get_research_pact_bonus_mult(state, nation_id)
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
		var tcost: int = CommandProcessor.get_tech_research_cost(state, ruleset, nation_id, curr_tech)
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
			CommandProcessor._apply_city_state_passive_influence(state, ruleset, nation_id, "passive_tech_inf", "researched a Tech", events)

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
	CommandProcessor._evaluate_nation_dilemmas(state, ruleset, nation_id, events)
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
		var mu_ab: Array = CommandProcessor.collect_unit_abilities(state, ruleset, mu)
		var adj_h: int = AbilitiesDSL.get_adjacent_heal_bonus(mu_ab)
		if adj_h > 0:
			var mpos: Vector2i = Vector2i(int(mu["x"]), int(mu["y"]))
			var mcells: Array[Vector2i] = [mpos]
			mcells.append_array(HexMath.get_neighbors(mpos, state.map_width, state.map_height, state.wrap_x, state.wrap_y))
			for mc: Vector2i in mcells:
				if adj_h > int(medic_aura_by_cell.get(mc, 0)):
					medic_aura_by_cell[mc] = adj_h
	for unit: Dictionary in nation_units:
		var eff_moves: float = maxf(1.0, CommandProcessor.get_effective_unit_stat(state, ruleset, unit, "moves"))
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
			var u_ab: Array = CommandProcessor.collect_unit_abilities(state, ruleset, unit)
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
	var explore_claimed_targets: Array[Vector2i] = []
	for unit: Dictionary in nation_units:
		var uid: String = str(unit["id"])
		if not state.units.has(uid):
			continue
		var upos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
		var uname: String = str(ruleset.get_unit(str(unit["type_id"])).get("name", unit["type_id"]))
		if bool(unit.get("sleeping", false)) and CommandProcessor._has_nearby_hostile(state, ruleset, unit, 2):
			unit["sleeping"] = false
			events.append({"type": "unit_woken", "unit_id": uid, "pos": [upos.x, upos.y]})
			state.record_turn_event(nation_id, "unit", "%s woke — enemy nearby!" % uname, upos)
		elif not is_ai_turn:
			if not (unit.get("move_target", []) as Array).is_empty():
				if CommandProcessor._has_nearby_hostile(state, ruleset, unit, 2):
					unit["move_target"] = []
					events.append({"type": "unit_automation_paused", "unit_id": uid, "reason": "hostile_spotted"})
					state.record_turn_event(nation_id, "unit", "%s halted — enemy nearby!" % uname, upos)
				else:
					CommandProcessor._execute_waypoint_turn(state, ruleset, unit, events)
			elif bool(unit.get("auto_improve", false)):
				WorldSystems.execute_auto_improve_turn(state, ruleset, unit, events)
			elif bool(unit.get("auto_explore", false)):
				if CommandProcessor._should_pause_auto_explore_for_danger(state, ruleset, unit):
					unit["auto_explore"] = false
					unit["auto_explore_goal"] = []
					events.append({"type": "unit_automation_paused", "unit_id": uid, "reason": "hostile_spotted"})
					state.record_turn_event(nation_id, "unit", "%s paused explore — hostile right beside unit!" % uname, upos)
				else:
					CommandProcessor._execute_auto_explore_turn(state, ruleset, unit, events, explore_claimed_targets)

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


static func recompute_visibility(state: GameState, ruleset: Ruleset, nation_id: String) -> void:
	for tile: Dictionary in state.tiles:
		var vis: Array = tile["visible_by"] as Array
		var v_idx: int = vis.find(nation_id)
		if v_idx >= 0:
			vis.remove_at(v_idx)

	var nation: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	var sp_mods: Dictionary = ruleset.get_species(str(nation.get("species_id", ""))).get("base_unit_stat_mods", {}) as Dictionary
	var sight_add: float = float(sp_mods.get("sight_add", 0.0))
	var sight_mul: float = maxf(0.1, 1.0 + float(sp_mods.get("sight_pct", 0.0)) / 100.0) if sp_mods.has("sight_pct") else 1.0
	var nat_ab: Array = CommandProcessor.collect_nation_abilities(state, ruleset, nation_id)
	var nat_sight_ab: Array = []
	for raw_ab: Variant in nat_ab:
		var sp_ab: Dictionary = AbilitiesDSL.parse_ability(raw_ab)
		if bool(sp_ab.get("ok", false)) and str(sp_ab.get("kind", "")) == "unit_stat_mod":
			if str((sp_ab.get("params", {}) as Dictionary).get("stat", "")) == "sight":
				nat_sight_ab.append(raw_ab)

	var reveal_sources: Array[Dictionary] = []
	for u: Dictionary in state.get_nation_units(nation_id):
		var udef: Dictionary = ruleset.get_unit(str(u.get("type_id", "")))
		var base_sight: float = (float(udef.get("sight", 2)) + sight_add) * sight_mul
		var u_ab_raw: Array = udef.get("abilities", []) as Array
		var u_promos: Array = u.get("promotions", []) as Array
		var sight: int
		if nat_sight_ab.is_empty() and u_ab_raw.is_empty() and u_promos.is_empty():
			sight = maxi(1, int(round(base_sight)))
		else:
			var u_ab: Array = []
			if not u_ab_raw.is_empty():
				u_ab.append_array(u_ab_raw)
			for pr_var: Variant in u_promos:
				u_ab.append_array(ruleset.get_promotion(str(pr_var)).get("abilities", []))
			if not nat_sight_ab.is_empty():
				u_ab.append_array(nat_sight_ab)
			sight = maxi(1, int(round(AbilitiesDSL.evaluate_unit_stat(u_ab, "sight", base_sight, udef.get("tags", [])))))
		var upos: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
		if str(state.get_tile(upos).get("terrain", "")) == "hills":
			sight += 1
		reveal_sources.append({"pos": upos, "sight": sight})
	for c: Dictionary in state.get_nation_cities(nation_id):
		reveal_sources.append({
			"pos": Vector2i(int(c["x"]), int(c["y"])),
			"sight": maxi(2, int(c.get("border_radius", 1)) + 1),
		})
	for spy_src: Dictionary in EspionageCouncilProcessor.get_intel_reveal_sources(state, nation_id):
		reveal_sources.append(spy_src)

	var seen_tile_owners: Dictionary = {} # foreign non-raider nid -> Vector2i
	var check_nw: bool = not state.natural_wonders.is_empty()
	var is_raider_self: bool = state.is_raider_nation(nation_id)
	for src: Dictionary in reveal_sources:
		for cell: Vector2i in HexMath.get_spiral(src["pos"] as Vector2i, int(src["sight"]), state.map_width, state.map_height, state.wrap_x, state.wrap_y):
			var t: Dictionary = state.get_tile(cell)
			var vis: Array = t["visible_by"] as Array
			if not vis.has(nation_id):
				vis.append(nation_id)
			var exp_arr: Array = t["explored_by"] as Array
			if not exp_arr.has(nation_id):
				exp_arr.append(nation_id)
			if not is_raider_self:
				var own_nid_t: String = str(t.get("owner_nation_id", ""))
				if not own_nid_t.is_empty() and own_nid_t != nation_id and not seen_tile_owners.has(own_nid_t) and not state.is_raider_nation(own_nid_t):
					seen_tile_owners[own_nid_t] = cell
			if check_nw and not str(t.get("natural_wonder", "")).is_empty():
				var nw_evs: Array[Dictionary] = []
				WorldSystems.check_natural_wonder_discovery(state, ruleset, nation_id, cell, nw_evs)

	discover_nations_in_visibility(state, nation_id, ruleset, seen_tile_owners, true)


static func discover_nations_in_visibility(state: GameState, nation_id: String, ruleset: Ruleset = null, precomputed_tile_owners: Dictionary = {}, use_precomputed_owners: bool = false) -> void:
	## Marks any foreign non-raider civilization or independent City-State met as soon as it
	## enters nation_id's live vision, logging First Contact (and granting City-State Gold).
	if state == null or nation_id.is_empty() or state.is_raider_nation(nation_id):
		return
	var my_n: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	var has_unmet_civ: bool = false
	for other_nid_chk: String in state.nation_order:
		if other_nid_chk != nation_id and not state.is_raider_nation(other_nid_chk) and not state.has_met(nation_id, other_nid_chk):
			has_unmet_civ = true
			break
	if has_unmet_civ:
		var newly_seen: Dictionary = {} # other_nid -> Vector2i
		if use_precomputed_owners or not precomputed_tile_owners.is_empty():
			for ok_v: Variant in precomputed_tile_owners.keys():
				newly_seen[ok_v] = precomputed_tile_owners[ok_v]
		else:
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
		if AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(state, ruleset, u), "can_found_city"):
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
				var threshold: int = CommandProcessor.get_scaled_cost(state, int(v.get("threshold", 1000)))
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
