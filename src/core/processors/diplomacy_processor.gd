class_name DiplomacyProcessor
extends RefCounted
## Diplomacy declarations, truces, treaties, vassalage, trade routes, resource trading, City-States & runaway leader detection.

static func get_nation_trade_route_cap(state: GameState, ruleset: Ruleset, nation_id: String) -> int:
	var base_cap: int = maxi(1, int(ruleset.config.get("base_trade_route_capacity", 1)))
	var all_ab: Array = CommandProcessor.collect_nation_abilities(state, ruleset, nation_id)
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
			CommandProcessor._add_yields(totals, calc["sender_yields"], yids)
		elif tnid == nation_id and str(calc["kind"]) == "international":
			CommandProcessor._add_yields(totals, calc["receiver_yields"], yids)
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
			CommandProcessor._add_yields(totals, calc["sender_yields"], yids)
		elif tnid == nation_id:
			CommandProcessor._add_yields(totals, calc["receiver_yields"], yids)
	return totals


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
		return CommandProcessor._fail("Invalid diplomacy target.")
	if not (status in ["peace", "war", "alliance"]):
		return CommandProcessor._fail("Diplomacy status must be peace, war, or alliance.")
	state.mark_met(active_nid, target_nid)
	var events: Array[Dictionary] = []
	if status == "war":
		if state.are_at_war(active_nid, target_nid):
			return CommandProcessor._fail("Already at war.")
		_apply_war_declaration(state, active_nid, target_nid, events)
		return CommandProcessor._ok(events)
	elif status == "alliance":
		var op: Dictionary = state.get_diplomacy_opinion(active_nid, target_nid)
		if bool((state.nations[target_nid] as Dictionary).get("is_ai", false)) and int(op["score"]) < -15:
			return CommandProcessor._fail("Rival refuses alliance (Opinion %d too low)." % int(op["score"]))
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
	return CommandProcessor._ok(events)


static func _cmd_propose_truce(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var target_nid: String = str(cmd.get("target_nation_id", ""))
	var duration: int = clampi(int(cmd.get("turns", 10)), 5, 25)
	if not state.nations.has(target_nid) or target_nid == active_nid or state.is_raider_nation(target_nid):
		return CommandProcessor._fail("Invalid truce target.")
	state.set_relation(active_nid, target_nid, "peace")
	var meta: Dictionary = state.get_diplomacy_meta(active_nid, target_nid)
	meta["truce_until"] = state.turn + duration
	var active_n: Dictionary = state.nations[active_nid] as Dictionary
	active_n["trust"] = mini(100, int(active_n.get("trust", 75)) + 5)
	return CommandProcessor._ok([{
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
		return CommandProcessor._fail(str(check.get("reason", "Target refuses capitulation.")))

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
	CommandProcessor._check_victory(state, ruleset, events)
	return CommandProcessor._ok(events)


static func _compute_military_power(state: GameState, ruleset: Ruleset, nation_id: String) -> float:
	var power: float = 0.0
	var nation: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	var sp_mods: Dictionary = ruleset.get_species(str(nation.get("species_id", ""))).get("base_unit_stat_mods", {}) as Dictionary
	var nat_ab: Array = CommandProcessor.collect_nation_abilities(state, ruleset, nation_id)
	var str_add: float = float(sp_mods.get("strength_add", 0.0))
	var str_mul: float = maxf(0.1, 1.0 + float(sp_mods.get("strength_pct", 0.0)) / 100.0) if sp_mods.has("strength_pct") else 1.0
	var rng_add: float = float(sp_mods.get("ranged_strength_add", 0.0))
	var rng_mul: float = maxf(0.1, 1.0 + float(sp_mods.get("ranged_strength_pct", 0.0)) / 100.0) if sp_mods.has("ranged_strength_pct") else 1.0
	for u: Dictionary in state.get_nation_units(nation_id):
		var udef: Dictionary = ruleset.get_unit(str(u.get("type_id", "")))
		var b_str: float = float(udef.get("strength", 0))
		var b_rng: float = float(udef.get("ranged_strength", 0))
		if b_str <= 0.0 and b_rng <= 0.0:
			continue
		var h_bonus: float = float(u.get("hero_bonus_str", 0))
		var u_ab: Array = []
		u_ab.append_array(udef.get("abilities", []))
		for pr_var: Variant in u.get("promotions", []):
			u_ab.append_array(ruleset.get_promotion(str(pr_var)).get("abilities", []))
		u_ab.append_array(nat_ab)
		var utags: Array = udef.get("tags", []) as Array
		var eff_s: float = AbilitiesDSL.evaluate_unit_stat(u_ab, "strength", (b_str + h_bonus + str_add) * str_mul, utags) if b_str > 0.0 else 0.0
		var eff_r: float = AbilitiesDSL.evaluate_unit_stat(u_ab, "ranged_strength", (b_rng + h_bonus + rng_add) * rng_mul, utags) if b_rng > 0.0 else 0.0
		var s: float = maxf(eff_s, eff_r)
		var hp_r: float = float(u["hp"]) / float(maxi(1, int(u["max_hp"])))
		power += s * (0.4 + 0.6 * hp_r)
	return power


static func _cmd_trade_goods(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	if not ruleset.is_mechanic_enabled("home_market", CommandProcessor.collect_nation_abilities(state, ruleset, active_nid)):
		return CommandProcessor._fail("Home market trading is not enabled in the active ruleset.")

	var cid: String = str(cmd.get("city_id", ""))
	var good_id: String = str(cmd.get("good_id", ""))
	var amount: int = maxi(1, int(cmd.get("amount", 1)))
	var action: String = str(cmd.get("action", "sell"))

	if not state.cities.has(cid):
		return CommandProcessor._fail("City does not exist.")
	var city: Dictionary = state.cities[cid] as Dictionary
	if str(city["nation_id"]) != active_nid:
		return CommandProcessor._fail("City does not belong to active nation.")
	var gdef: Dictionary = ruleset.get_good(good_id)
	if gdef.is_empty():
		return CommandProcessor._fail("Unknown good '%s'." % good_id)

	var stock: Dictionary = city.get("goods", {}) as Dictionary
	var current_qty: int = int(stock.get(good_id, 0))
	var currency_id: String = ruleset.get_yield_id_for_role("currency", "gold")

	if action == "sell":
		if current_qty < amount:
			return CommandProcessor._fail("Insufficient '%s' in settlement stockpile." % good_id)
		var revenue: int = amount * int(gdef.get("base_sell_price", 2))
		stock[good_id] = current_qty - amount
		city["goods"] = stock
		nation["treasury"] = int(nation["treasury"]) + revenue
		var sp: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
		sp[currency_id] = int(nation["treasury"])
		nation["yield_stockpiles"] = sp
		return CommandProcessor._ok([{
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
			return CommandProcessor._fail("Insufficient treasury (need %d)." % cost)
		nation["treasury"] = int(nation["treasury"]) - cost
		var sp: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
		sp[currency_id] = int(nation["treasury"])
		nation["yield_stockpiles"] = sp
		stock[good_id] = current_qty + amount
		city["goods"] = stock
		return CommandProcessor._ok([{
			"type": "goods_traded",
			"nation_id": active_nid,
			"city_id": cid,
			"good_id": good_id,
			"action": "buy",
			"amount": amount,
			"gold_delta": -cost,
		}])
	return CommandProcessor._fail("Invalid trade action '%s'." % action)


static func _cmd_establish_trade_route(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var from_cid: String = str(cmd.get("from_city_id", ""))
	var to_cid: String = str(cmd.get("to_city_id", ""))
	if from_cid.is_empty() or to_cid.is_empty() or from_cid == to_cid:
		return CommandProcessor._fail("Select two distinct cities for a trade route.")
	if not state.cities.has(from_cid) or not state.cities.has(to_cid):
		return CommandProcessor._fail("Origin or destination city does not exist.")
	var from_c: Dictionary = state.cities[from_cid] as Dictionary
	var to_c: Dictionary = state.cities[to_cid] as Dictionary
	if str(from_c["nation_id"]) != active_nid:
		return CommandProcessor._fail("Origin city must belong to your empire.")
	var to_nid: String = str(to_c["nation_id"])
	if state.is_raider_nation(to_nid):
		return CommandProcessor._fail("Cannot trade with raiders.")
	if to_nid != active_nid and state.are_at_war(active_nid, to_nid):
		return CommandProcessor._fail("Cannot establish a trade route while at war.")

	var cap: int = get_nation_trade_route_cap(state, ruleset, active_nid)
	var owned_count: int = 0
	for r: Dictionary in state.trade_routes:
		if str(r.get("owner_nation_id", "")) == active_nid:
			owned_count += 1
			if str(r.get("from_city_id", "")) == from_cid and str(r.get("to_city_id", "")) == to_cid:
				return CommandProcessor._fail("This trade route is already active.")
	if owned_count >= cap:
		return CommandProcessor._fail("Trade route capacity reached (%d/%d). Unlock Currency, Compass, Banking, or Mercantile Charter." % [owned_count, cap])

	var calc: Dictionary = compute_trade_route_yields(state, ruleset, from_c, to_c)
	var rid: String = state.allocate_trade_route_id()
	var route: Dictionary = {
		"id": rid,
		"owner_nation_id": active_nid,
		"from_city_id": from_cid,
		"to_city_id": to_cid,
		"kind": str(calc["kind"]),
		"created_turn": state.turn,
		"caravan_progress": 0.35,
		"caravan_dir": 1,
	}
	EspionageCouncilProcessor.ensure_route_caravan_cell(state, route)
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
	CommandProcessor.trigger_eureka_check(state, ruleset, active_nid, "trade_route", "", tr_events)
	_check_city_state_quests(state, ruleset, active_nid, "establish_trade_route", tr_events)
	return CommandProcessor._ok(tr_events)


static func _cmd_cancel_trade_route(state: GameState, _ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var rid: String = str(cmd.get("route_id", ""))
	for i: int in range(state.trade_routes.size()):
		var r: Dictionary = state.trade_routes[i]
		if str(r.get("id", "")) == rid and str(r.get("owner_nation_id", "")) == active_nid:
			state.trade_routes.remove_at(i)
			return CommandProcessor._ok([{"type": "trade_route_cancelled", "route_id": rid, "reason": "cancelled"}])
	return CommandProcessor._fail("Trade route not found.")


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
		return CommandProcessor._fail("Invalid treaty partner.")
	if not state.has_met(active_nid, target_nid):
		return CommandProcessor._fail("You have not yet met this civilization.")
	if state.are_at_war(active_nid, target_nid):
		return CommandProcessor._fail("Cannot sign treaties while at war.")
	if not (t_type in ["open_borders", "research_pact", "defensive_pact"]):
		return CommandProcessor._fail("Unknown treaty type '%s'." % t_type)
	if state.has_treaty(t_type, active_nid, target_nid):
		return CommandProcessor._fail("This treaty is already active.")

	var active_n: Dictionary = state.nations[active_nid] as Dictionary
	var target_n: Dictionary = state.nations[target_nid] as Dictionary
	var target_is_ai: bool = bool(target_n.get("is_ai", false))
	var op_score: int = int(state.get_diplomacy_opinion(active_nid, target_nid).get("score", 0))
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")

	if t_type == "open_borders":
		if target_is_ai and op_score < -10:
			return CommandProcessor._fail("Partner refuses Open Borders (Opinion %d too low)." % op_score)
		var entry: Dictionary = state.add_treaty("open_borders", active_nid, target_nid, 20)
		state.record_turn_event(active_nid, "diplomacy", "Signed Open Borders with %s (20T)" % str(target_n.get("name", target_nid)))
		return CommandProcessor._ok([{"type": "treaty_signed", "treaty": "open_borders", "a": active_nid, "b": target_nid, "expires_turn": int(entry["expires_turn"])}])

	if t_type == "research_pact":
		var cost: int = 40
		if int(active_n.get("treasury", 0)) < cost:
			return CommandProcessor._fail("Need %d %s to fund a Research Pact." % [cost, ruleset.get_yield_short(curr_yid)])
		if int(target_n.get("treasury", 0)) < cost:
			return CommandProcessor._fail("Partner cannot afford the %d %s Research Pact fee." % [cost, ruleset.get_yield_short(curr_yid)])
		if target_is_ai:
			if op_score < 0:
				return CommandProcessor._fail("Partner refuses Research Pact (Opinion %d too low)." % op_score)
			var my_techs: int = (active_n.get("unlocked_techs", []) as Array).size()
			var their_techs: int = maxi(1, (target_n.get("unlocked_techs", []) as Array).size())
			if float(my_techs) > float(their_techs) * 1.25 + 2.0:
				return CommandProcessor._fail("Partner declines Research Pact (you lead significantly in technology).")
		active_n["treasury"] = int(active_n["treasury"]) - cost
		target_n["treasury"] = int(target_n["treasury"]) - cost
		var entry2: Dictionary = state.add_treaty("research_pact", active_nid, target_nid, 25)
		state.record_turn_event(active_nid, "diplomacy", "Signed Research Pact (+15%% Science, 25T) with %s" % str(target_n.get("name", target_nid)))
		return CommandProcessor._ok([{"type": "treaty_signed", "treaty": "research_pact", "a": active_nid, "b": target_nid, "cost": cost, "expires_turn": int(entry2["expires_turn"])}])

	# defensive_pact
	var runaway_nid: String = detect_runaway_leader(state, ruleset)
	var coalition_threat: bool = not runaway_nid.is_empty() and runaway_nid != active_nid and runaway_nid != target_nid
	var min_dp_op: int = -25 if coalition_threat else 0
	if target_is_ai and op_score < min_dp_op:
		return CommandProcessor._fail("Partner refuses Defensive Pact (Opinion %d too low; need ≥ %d)." % [op_score, min_dp_op])
	var entry3: Dictionary = state.add_treaty("defensive_pact", active_nid, target_nid, 25)
	state.record_turn_event(active_nid, "diplomacy", "🛡 Signed Defensive Pact (25T) with %s" % str(target_n.get("name", target_nid)))
	state.record_turn_event(target_nid, "diplomacy", "🛡 Signed Defensive Pact (25T) with %s" % str(active_n.get("name", active_nid)))
	return CommandProcessor._ok([{"type": "treaty_signed", "treaty": "defensive_pact", "a": active_nid, "b": target_nid, "expires_turn": int(entry3["expires_turn"])}])


static func _cmd_diplomacy_trade(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var target_nid: String = str(cmd.get("target_nation_id", ""))
	var deal_kind: String = str(cmd.get("deal_kind", ""))
	if not state.nations.has(target_nid) or target_nid == active_nid or state.is_raider_nation(target_nid):
		return CommandProcessor._fail("Invalid trade partner.")
	var target_n: Dictionary = state.nations[target_nid] as Dictionary
	if bool(target_n.get("eliminated", false)):
		return CommandProcessor._fail("Cannot trade with an eliminated empire.")
	if state.are_at_war(active_nid, target_nid):
		return CommandProcessor._fail("Cannot trade while at war.")

	var active_n: Dictionary = state.nations[active_nid] as Dictionary
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")

	if deal_kind == "gift_gold":
		var amount: int = clampi(int(cmd.get("amount", 50)), 25, 250)
		if int(active_n["treasury"]) < amount:
			return CommandProcessor._fail("Need %d %s to send a gift (have %d)." % [amount, ruleset.get_yield_short(curr_yid), int(active_n["treasury"])])
		active_n["treasury"] = int(active_n["treasury"]) - amount
		target_n["treasury"] = int(target_n["treasury"]) + amount
		(active_n["yield_stockpiles"] as Dictionary)[curr_yid] = int(active_n["treasury"])
		(target_n["yield_stockpiles"] as Dictionary)[curr_yid] = int(target_n["treasury"])
		state.add_diplomacy_modifier(active_nid, target_nid, "gold_gift", "Diplomatic Gift", 15, state.turn + 25)
		state.record_turn_event(active_nid, "diplomacy", "Gifted %d %s to %s (+15 Opinion)" % [amount, ruleset.get_yield_short(curr_yid), str(target_n.get("name", target_nid))])
		return CommandProcessor._ok([{"type": "diplomacy_trade_completed", "deal_kind": "gift_gold", "target_nation_id": target_nid, "amount": amount}])

	elif deal_kind == "buy_resource":
		var res_id: String = str(cmd.get("resource_id", ""))
		if not ruleset.resources.has(res_id):
			return CommandProcessor._fail("Unknown resource '%s'." % res_id)
		if not CommandProcessor.nation_owns_improved_resource(state, target_nid, res_id):
			return CommandProcessor._fail("%s does not have an improved %s deposit." % [str(target_n.get("name", target_nid)), str(ruleset.get_resource(res_id).get("name", res_id))])
		for d: Dictionary in state.resource_deals:
			if str(d.get("to_nation_id", "")) == active_nid and str(d.get("resource_id", "")) == res_id and int(d.get("turns_left", 0)) > 0:
				return CommandProcessor._fail("Already importing %s." % str(ruleset.get_resource(res_id).get("name", res_id)))
		var cost: int = clampi(int(cmd.get("gold_cost", 60)), 20, 200)
		var duration: int = clampi(int(cmd.get("duration", 10)), 5, 25)
		if int(active_n["treasury"]) < cost:
			return CommandProcessor._fail("Need %d %s to import %s (have %d)." % [cost, ruleset.get_yield_short(curr_yid), str(ruleset.get_resource(res_id).get("name", res_id)), int(active_n["treasury"])])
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
		return CommandProcessor._ok([{"type": "diplomacy_trade_completed", "deal_kind": "buy_resource", "target_nation_id": target_nid, "resource_id": res_id, "turns": duration, "gold_delta": -cost}])

	elif deal_kind == "sell_resource":
		var res_id: String = str(cmd.get("resource_id", ""))
		if not ruleset.resources.has(res_id):
			return CommandProcessor._fail("Unknown resource '%s'." % res_id)
		if not CommandProcessor.nation_owns_improved_resource(state, active_nid, res_id):
			return CommandProcessor._fail("You must control an improved %s deposit to export it." % str(ruleset.get_resource(res_id).get("name", res_id)))
		if CommandProcessor.nation_has_resource_access(state, ruleset, target_nid, res_id):
			return CommandProcessor._fail("%s already has access to %s." % [str(target_n.get("name", target_nid)), str(ruleset.get_resource(res_id).get("name", res_id))])
		var target_gold: int = int(target_n.get("treasury", 0))
		var price: int = mini(55, target_gold)
		if price < 20:
			return CommandProcessor._fail("%s cannot afford to import %s right now." % [str(target_n.get("name", target_nid)), str(ruleset.get_resource(res_id).get("name", res_id))])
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
		return CommandProcessor._ok([{"type": "diplomacy_trade_completed", "deal_kind": "sell_resource", "target_nation_id": target_nid, "resource_id": res_id, "turns": duration, "gold_delta": price}])

	return CommandProcessor._fail("Unknown diplomacy trade kind '%s'." % deal_kind)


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
		return CommandProcessor._fail("City-States are disabled in this match.")
	if not state.city_states.has(cs_id):
		return CommandProcessor._fail("City-State not found.")
	var cs: Dictionary = state.city_states[cs_id] as Dictionary
	if bool(cs.get("annexed", false)):
		return CommandProcessor._fail("This City-State has already been annexed.")
	if not (cs.get("met_by", []) as Array).has(active_nid):
		return CommandProcessor._fail("You have not yet discovered this City-State.")

	var terms: Dictionary = get_city_state_gift_terms(ruleset, cs)
	var cost: int = int(terms["cost"])
	var inf_gain: int = int(terms["influence"])
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
	if int(nation.get("treasury", 0)) < cost:
		return CommandProcessor._fail("Need %d %s to send a City-State gift." % [cost, ruleset.get_yield_short(curr_yid)])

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
	return CommandProcessor._ok(events)


static func _cmd_city_state_annex(state: GameState, ruleset: Ruleset, cmd: Dictionary) -> Dictionary:
	var active_nid: String = state.get_active_nation_id()
	var cs_id: String = str(cmd.get("city_state_id", ""))
	if not state.is_mechanic_enabled("city_states", ruleset, true):
		return CommandProcessor._fail("City-States are disabled in this match.")
	if not state.city_states.has(cs_id):
		return CommandProcessor._fail("City-State not found.")
	var cs: Dictionary = state.city_states[cs_id] as Dictionary
	if bool(cs.get("annexed", false)):
		return CommandProcessor._fail("This City-State has already been annexed.")
	if not (cs.get("met_by", []) as Array).has(active_nid):
		return CommandProcessor._fail("You have not yet discovered this City-State.")

	var annex_req: int = int(ruleset.config.get("city_state_annex_threshold", 100))
	var my_inf: int = int((cs.get("influence", {}) as Dictionary).get(active_nid, 0))
	if str(cs.get("suzerain_id", "")) != active_nid:
		return CommandProcessor._fail("You must be the Suzerain of %s to peacefully annex it." % str(cs.get("name", cs_id)))
	if my_inf < annex_req:
		return CommandProcessor._fail("Need %d Influence to peacefully annex %s (have %d)." % [annex_req, str(cs.get("name", cs_id)), my_inf])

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

	CommandProcessor.compute_city_yields(state, ruleset, city)
	CommandProcessor.recompute_visibility(state, ruleset, active_nid)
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
	CommandProcessor._check_victory(state, ruleset, events)
	return CommandProcessor._ok(events)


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
				var threshold: float = maxf(1.0, float(CommandProcessor.get_scaled_cost(state, int(v.get("threshold", 1000)))))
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
