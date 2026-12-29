class_name WorldSystems
extends RefCounted
## Modular v0.3.5 core gameplay systems:
## - Tech-gated City Governors with distinct personalities
## - Tech-gated Dynamic Auto-Improve Workers (P1/P2/P3 strictly inside borders)
## - City Encirclement Siege & Active AI Surrender / Vassalage Offers
## - Adaptive Difficulty & Living Leader Agendas
## - Terrain-Aware Natural Wonders (scaled by map size, AI count, difficulty & RNG)
## - Randomly-Spawned Great Heroes with Auras, Unique Actions & Special VFX
## - Post-Turn-20 Random Adaptive World Events (Common / Uncommon / Rare / Mythic)


# ==============================================================================
# 1. TECH GATES (Mod-Agnostic: only gates if active ruleset defines the ability)
# ==============================================================================

static func _check_tech_ability_gate(state: GameState, ruleset: Ruleset, nation_id: String, ability_tag: String) -> Dictionary:
	var req_tid: String = ""
	var req_tname: String = ""
	if ruleset != null:
		for tid_v: Variant in ruleset.technologies.keys():
			var tid: String = str(tid_v)
			var tdef: Dictionary = ruleset.get_tech(tid)
			if (tdef.get("abilities", []) as Array).has(ability_tag):
				req_tid = tid
				req_tname = str(tdef.get("name", tid.capitalize()))
				break
	if req_tid.is_empty():
		return {"unlocked": true, "required_tech_id": "", "required_tech_name": ""}
	var nation: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	var unlocked_arr: Array = nation.get("unlocked_techs", []) as Array
	return {
		"unlocked": unlocked_arr.has(req_tid),
		"required_tech_id": req_tid,
		"required_tech_name": req_tname,
	}


static func is_auto_workers_unlocked(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	return _check_tech_ability_gate(state, ruleset, nation_id, "unlock_auto_workers")


static func is_governors_unlocked(state: GameState, ruleset: Ruleset, nation_id: String) -> Dictionary:
	return _check_tech_ability_gate(state, ruleset, nation_id, "unlock_governors")


# ==============================================================================
# 2. GOVERNOR PERSONALITIES
# ==============================================================================

static func default_governor_for_focus(focus: String) -> String:
	match focus:
		"food":
			return "agrarian"
		"gold":
			return "merchant"
		"production":
			return "industrial"
		"science":
			return "scholar"
		"culture":
			return "cultural"
		_:
			return "agrarian"


static func pick_governor_production_with_personality(state: GameState, ruleset: Ruleset, city: Dictionary) -> Dictionary:
	if state == null or ruleset == null or city.is_empty():
		return {}
	var nid: String = str(city.get("nation_id", ""))
	var gov_id: String = str(city.get("governor_personality", "")).strip_edges()
	if gov_id.is_empty():
		gov_id = default_governor_for_focus(str(city.get("focus", "balanced")))
	var gdef: Dictionary = ruleset.get_governor(gov_id)
	var y_weights: Dictionary = gdef.get("yield_weights", {}) as Dictionary
	var pref_bldgs: Array = gdef.get("preferred_buildings", []) as Array
	var def_w: float = float(gdef.get("defense_weight", 1.2))
	var stab_w: float = float(gdef.get("stability_weight", 1.2))
	var mil_bias: float = float(gdef.get("military_bias", 0.5))
	var wrk_bias: float = float(gdef.get("worker_bias", 0.6))
	var fallback_proj: String = str(gdef.get("fallback_project", "project_gold"))

	var best_item: Dictionary = {}
	var best_score: float = -1.0

	# 1. Score all valid non-wonder buildings by Governor Personality weights
	for b_var: Variant in ruleset.buildings.values():
		var b: Dictionary = b_var as Dictionary
		var bid: String = str(b.get("id", ""))
		if CommandProcessor.is_building_wonder(ruleset, bid):
			continue
		if not CommandProcessor._validate_production_item(state, ruleset, city, "building", bid).is_empty():
			continue
		var cost: float = maxf(10.0, float(CommandProcessor.get_scaled_cost(state, int(b.get("cost", 40)))))
		var by: Dictionary = b.get("yields", {}) as Dictionary
		var score: float = 10.0
		for yk: Variant in by.keys():
			var yv: float = float(by[yk])
			var w: float = float(y_weights.get(str(yk), 1.2))
			score += yv * (w * 3.2)
		if pref_bldgs.has(bid):
			score += 24.0
		if int(b.get("defense_bonus", 0)) > 0:
			score += float(b["defense_bonus"]) * (def_w * 2.4)
		for ab_v: Variant in b.get("abilities", []):
			var ab_s: String = str(ab_v)
			if ab_s.begins_with("city_stability:"):
				score += stab_w * 5.0
			elif ab_s.begins_with("trade_route_cap:") and gov_id == "merchant":
				score += 18.0
			elif ab_s.begins_with("unit_xp") and gov_id == "castellan":
				score += 14.0
			elif (ab_s.begins_with("city_ranged") or ab_s.begins_with("city_attack_range") or ab_s.begins_with("city_attacks_per_turn") or ab_s.begins_with("city_bombard_splash")) and gov_id == "castellan":
				score += 18.0
		score = score / pow(cost / 40.0, 0.52)
		if score > best_score:
			best_score = score
			best_item = {"item_type": "building", "item_id": bid}

	# 2. Consider training a Builder if Agrarian/Industrial and owned border has unimproved tiles
	var my_units: Array[Dictionary] = state.get_nation_units(nid)
	var worker_cnt: int = 0
	var combat_cnt: int = 0
	for u0: Dictionary in my_units:
		var ud0: Dictionary = ruleset.get_unit(str(u0.get("type_id", "")))
		if AbilitiesDSL.has_flag(ud0.get("abilities", []) as Array, "can_build_improvements"):
			worker_cnt += 1
		elif str(ud0.get("role", "combat")) != "civilian":
			combat_cnt += 1
	var my_cities_cnt: int = maxi(1, state.get_nation_cities(nid).size())

	if wrk_bias >= 1.2 and worker_cnt < my_cities_cnt and best_score < 22.0:
		for u_var: Variant in ruleset.units.values():
			var u: Dictionary = u_var as Dictionary
			var uid_t: String = str(u.get("id", ""))
			if not AbilitiesDSL.has_flag(u.get("abilities", []) as Array, "can_build_improvements"):
				continue
			if not CommandProcessor._validate_production_item(state, ruleset, city, "unit", uid_t).is_empty():
				continue
			var wscore: float = 16.0 * wrk_bias
			if best_item.is_empty() or wscore > best_score:
				best_score = wscore
				best_item = {"item_type": "unit", "item_id": uid_t}
			break

	# 3. Consider military units (Castellan strongly prioritizes garrison & defense; others fill when idle/short)
	var need_military: bool = combat_cnt < my_cities_cnt * (3 if mil_bias >= 2.0 else 2)
	if best_item.is_empty() or (need_military and (mil_bias >= 1.5 or best_score < 16.0)):
		for u_var: Variant in ruleset.units.values():
			var u: Dictionary = u_var as Dictionary
			var uid: String = str(u.get("id", ""))
			if str(u.get("role", "combat")) == "civilian":
				continue
			if not CommandProcessor._validate_production_item(state, ruleset, city, "unit", uid).is_empty():
				continue
			var ustr: float = float(maxi(int(u.get("strength", 0)), int(u.get("ranged_strength", 0))))
			if ustr <= 0.0:
				continue
			var ucost: float = maxf(10.0, float(CommandProcessor.get_scaled_cost(state, int(u.get("cost", 30)))))
			var uscore: float = (8.0 + (ustr * 1.4) / pow(ucost / 30.0, 0.5)) * maxf(0.65, mil_bias)
			if best_item.is_empty() or uscore > best_score:
				best_score = uscore
				best_item = {"item_type": "unit", "item_id": uid}

	# 4. Fallback to the Governor's signature repeatable project if nothing else available
	if best_item.is_empty() and not fallback_proj.is_empty():
		best_item = {"item_type": "project", "item_id": fallback_proj}
	return best_item


# ==============================================================================
# 3. DYNAMIC AUTO-IMPROVE WORKERS (Strictly Inside Own Borders, P1 > P2 > P3)
# ==============================================================================

static func get_available_improvement_priority_ids(ruleset: Ruleset) -> Array[String]:
	var out: Array[String] = []
	if ruleset == null:
		return out
	for iid_v: Variant in ruleset.improvements.keys():
		out.append(str(iid_v))
	return out


static func _pick_best_improvement_for_tile(
	state: GameState,
	ruleset: Ruleset,
	nation_id: String,
	tile: Dictionary,
	priorities: Array
) -> Dictionary:
	## Returns {"imp_id": String, "priority_score": float} or {} if no unlocked improvement fits this owned tile.
	if str(tile.get("owner_nation_id", "")) != nation_id:
		return {}
	if not str(tile.get("improvement", "")).is_empty() or not str(tile.get("city_id", "")).is_empty():
		return {}
	if not str(tile.get("natural_wonder", "")).is_empty():
		return {}
	var t_id: String = str(tile.get("terrain", ""))
	var f_id: String = str(tile.get("feature", ""))
	var r_id: String = str(tile.get("resource", ""))
	var tdef: Dictionary = ruleset.get_terrain(t_id)
	if not bool(tdef.get("passable", true)) or str(tdef.get("domain", "land")) != "land":
		return {}

	var nation: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array

	var best_imp: String = ""
	var best_p_score: float = -1.0

	# Check ordered P1, P2, P3 first, then any remaining unlocked improvement as lower-priority fallback
	var ordered: Array[String] = []
	for pv: Variant in priorities:
		var ps: String = str(pv).strip_edges()
		if not ps.is_empty() and ruleset.improvements.has(ps) and not ordered.has(ps):
			ordered.append(ps)
	for iid_v: Variant in ruleset.improvements.keys():
		var iid: String = str(iid_v)
		if not ordered.has(iid):
			ordered.append(iid)

	for idx: int in range(ordered.size()):
		var iid: String = ordered[idx]
		var idef: Dictionary = ruleset.get_improvement(iid)
		var req_t: String = str(idef.get("required_tech", ""))
		if not req_t.is_empty() and not unlocked.has(req_t):
			continue
		var vt: Array = idef.get("valid_terrains", []) as Array
		var vf: Array = idef.get("valid_features", []) as Array
		var terrain_ok: bool = vt.is_empty() or vt.has(t_id)
		var feature_ok: bool = vf.is_empty() or vf.has(f_id)
		if not (terrain_ok and feature_ok):
			continue
		var p_score: float = 0.0
		if idx == 0 and priorities.size() >= 1 and str(priorities[0]) == iid:
			p_score = 320.0
		elif idx == 1 and priorities.size() >= 2 and str(priorities[1]) == iid:
			p_score = 220.0
		elif idx == 2 and priorities.size() >= 3 and str(priorities[2]) == iid:
			p_score = 130.0
		else:
			p_score = 50.0
		if not r_id.is_empty():
			var rdef: Dictionary = ruleset.get_resource(r_id)
			var req_imp: String = str(rdef.get("required_improvement", ""))
			if req_imp.is_empty() or req_imp == iid:
				p_score += 95.0
		if p_score > best_p_score:
			best_p_score = p_score
			best_imp = iid

	if best_imp.is_empty():
		return {}
	return {"imp_id": best_imp, "priority_score": best_p_score}


static func execute_auto_improve_turn(state: GameState, ruleset: Ruleset, unit: Dictionary, events: Array[Dictionary]) -> void:
	## Runs dynamic Auto-Improve for a single Worker strictly inside its nation's own borders.
	if not bool(unit.get("auto_improve", false)):
		return
	var uid: String = str(unit["id"])
	var nid: String = str(unit["nation_id"])
	if not bool(is_auto_workers_unlocked(state, ruleset, nid).get("unlocked", false)):
		unit["auto_improve"] = false
		return

	var safety: int = 6
	while safety > 0 and state.units.has(uid) and bool(unit.get("auto_improve", false)) and float(unit.get("moves_left", 0.0)) > 0.001:
		safety -= 1
		if CommandProcessor._should_pause_auto_explore_for_danger(state, ruleset, unit):
			unit["auto_improve"] = false
			events.append({"type": "unit_auto_improve_paused", "unit_id": uid, "reason": "enemy_nearby"})
			return

		var prios: Array = unit.get("auto_improve_priorities", []) as Array
		if prios.is_empty():
			prios = (state.nations.get(nid, {}) as Dictionary).get("worker_auto_priorities", ["farm", "mine", "lumber_mill"]) as Array

		var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
		var cur_tile: Dictionary = state.get_tile(pos)

		# 1. If already standing on an owned unimproved valid tile, check if it matches top priority or highest local score
		var here_pick: Dictionary = _pick_best_improvement_for_tile(state, ruleset, nid, cur_tile, prios)

		# 2. Scan ALL owned border tiles strictly inside nation borders
		var best_cell: Vector2i = Vector2i(-1, -1)
		var best_imp_id: String = ""
		var best_total_score: float = -999999.0

		for tile: Dictionary in state.tiles:
			if str(tile.get("owner_nation_id", "")) != nid:
				continue
			var cell: Vector2i = Vector2i(int(tile["x"]), int(tile["y"]))
			if not state.get_enemy_units_at(cell, nid).is_empty():
				continue
			# Don't collide with another friendly worker already targeting/standing on a different tile
			var other_civ: bool = false
			for fu: Dictionary in state.get_units_at(cell):
				if str(fu["id"]) != uid and str(fu["nation_id"]) == nid and str(ruleset.get_unit(str(fu["type_id"])).get("role", "combat")) == "civilian":
					other_civ = true
					break
			if other_civ:
				continue
			var pick: Dictionary = _pick_best_improvement_for_tile(state, ruleset, nid, tile, prios)
			if pick.is_empty():
				continue
			var dist: int = HexMath.hex_distance_map(pos, cell, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
			var total_sc: float = float(pick["priority_score"]) - float(dist) * 20.0
			if total_sc > best_total_score:
				best_total_score = total_sc
				best_cell = cell
				best_imp_id = str(pick["imp_id"])

		if best_cell.x < 0:
			# No valid owned border tiles remain to improve
			unit["auto_improve"] = false
			events.append({"type": "unit_auto_improve_finished", "unit_id": uid})
			return

		if best_cell == pos and not here_pick.is_empty():
			var bres: Dictionary = CommandProcessor.execute(state, ruleset, {
				"type": "build_improvement",
				"unit_id": uid,
				"improvement_id": best_imp_id,
			})
			if bool(bres.get("ok", false)):
				events.append_array(bres.get("events", []))
			else:
				unit["auto_improve"] = false
			return

		# Step toward best_cell using pathfinder (_reconstruct_path excludes start cell, so adjacent target has size == 1)
		var path: Array[Vector2i] = HexPathfinder.find_path(state, ruleset, unit, best_cell)
		if path.is_empty():
			unit["auto_improve"] = false
			events.append({"type": "unit_auto_improve_finished", "unit_id": uid})
			return
		var reachable: Dictionary = HexPathfinder.get_reachable_tiles(state, ruleset, unit)
		var step_cell: Vector2i = Vector2i(-1, -1)
		for pi: int in range(path.size() - 1, -1, -1):
			if reachable.has(path[pi]):
				step_cell = path[pi]
				break
		if step_cell.x < 0:
			return
		var mres: Dictionary = CommandProcessor.execute(state, ruleset, {
			"type": "move_unit",
			"unit_id": uid,
			"x": step_cell.x,
			"y": step_cell.y,
			"_keep_auto_improve": true,
		})
		if bool(mres.get("ok", false)):
			events.append_array(mres.get("events", []))
			if not state.units.has(uid):
				return
			unit = state.units[uid] as Dictionary
			unit["auto_improve"] = true
		else:
			return


# ==============================================================================
# 4. ENCIRCLEMENT SIEGE & ACTIVE AI SURRENDER OFFERS
# ==============================================================================

static func get_city_encirclement_info(state: GameState, ruleset: Ruleset, city: Dictionary) -> Dictionary:
	## Checks whether an enemy city is surrounded (3+ hostile neighbors, or 2+ on a narrow coast).
	## Besieged cities cannot heal and suffer -20% to -30% defense, preventing tedious siege slog!
	var out: Dictionary = {"besieged": false, "hostile_sides": 0, "defense_penalty_pct": 0, "breached": false}
	if state == null or ruleset == null or city.is_empty():
		return out
	var breached: bool = int(city.get("siege_breach_turns", 0)) > 0
	out["breached"] = breached
	var owner_nid: String = str(city.get("nation_id", ""))
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var mw: int = state.map_width
	var mh: int = state.map_height
	var wx: bool = state.wrap_x
	var wy: bool = state.wrap_y

	# Single pass over units to find distinct adjacent tiles occupied by hostile combat units / heroes
	var hostile_adj: Dictionary = {}
	for u_v: Variant in state.units.values():
		var u: Dictionary = u_v as Dictionary
		var unid: String = str(u.get("nation_id", ""))
		if unid == owner_nid:
			continue
		var upos: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
		if hostile_adj.has(upos):
			continue
		if HexMath.hex_distance_map(cpos, upos, mw, wx, mh, wy) != 1:
			continue
		if not state.are_at_war(owner_nid, unid):
			continue
		var udef: Dictionary = ruleset.get_unit(str(u.get("type_id", "")))
		if str(udef.get("role", "combat")) != "civilian" or bool(u.get("is_hero", false)):
			hostile_adj[upos] = true

	var hostile_sides: int = hostile_adj.size()
	out["hostile_sides"] = hostile_sides
	if hostile_sides < 2:
		return out

	var passable_land_sides: int = 0
	for ncell: Vector2i in HexMath.get_neighbors(cpos, mw, mh, wx, wy):
		var nt: Dictionary = state.get_tile(ncell)
		var tdef: Dictionary = ruleset.get_terrain(str(nt.get("terrain", "")))
		if bool(tdef.get("passable", true)) and str(tdef.get("domain", "land")) == "land":
			passable_land_sides += 1
	var req_sides: int = 2 if passable_land_sides <= 3 else 3
	var besieged: bool = hostile_sides >= req_sides
	var pen_pct: int = 0
	if besieged:
		pen_pct = 30 if hostile_sides >= 4 else 20
	out["besieged"] = besieged
	out["defense_penalty_pct"] = pen_pct
	return out


static func check_ai_surrender_offer(state: GameState, ruleset: Ruleset, human_nid: String, events: Array[Dictionary]) -> void:
	## Broken AI empires at war with the human proactively send a Royal Council Surrender Offer
	## (Gold Tribute + Peace, City Cession + Peace, or Vassalage) so won wars never drag into mop-up slog!
	if state == null or ruleset == null or human_nid.is_empty():
		return
	if not state.pending_surrender_offer.is_empty():
		return
	var human_mil: float = maxf(1.0, CommandProcessor._compute_military_power(state, ruleset, human_nid))
	var human_cities: int = state.get_nation_cities(human_nid).size()
	if human_cities <= 0:
		return

	for other: String in state.nation_order:
		if other == human_nid or state.is_raider_nation(other):
			continue
		var on: Dictionary = state.nations.get(other, {}) as Dictionary
		if not bool(on.get("is_ai", false)) or bool(on.get("eliminated", false)) or not str(on.get("vassal_of", "")).is_empty():
			continue
		if not state.are_at_war(human_nid, other):
			continue
		var meta: Dictionary = state.get_diplomacy_meta(human_nid, other)
		var war_start: int = int(meta.get("war_start_turn", state.turn))
		var last_offer: int = int(meta.get("last_surrender_offer_turn", -99))
		if state.turn - war_start < 4 or state.turn - last_offer < 10:
			continue
		var ai_mil: float = CommandProcessor._compute_military_power(state, ruleset, other)
		var ai_cities: Array[Dictionary] = state.get_nation_cities(other)
		if ai_cities.is_empty():
			continue
		# Trigger when AI military is crushed (< 45% of player's) OR has a city below 55% HP while outnumbered
		var city_endangered: bool = false
		var offer_city_id: String = ""
		var offer_city_name: String = ""
		for ac: Dictionary in ai_cities:
			if float(ac.get("hp", 100)) < float(ac.get("max_hp", 100)) * 0.55:
				city_endangered = true
			if not bool(ac.get("is_capital", false)) and offer_city_id.is_empty():
				offer_city_id = str(ac["id"])
				offer_city_name = str(ac["name"])
		if ai_mil > human_mil * 0.45 and not (city_endangered and ai_mil <= human_mil * 0.65):
			continue

		meta["last_surrender_offer_turn"] = state.turn
		var gold_offer: int = clampi(maxi(40, int(on.get("treasury", 0)) / 2), 40, 200)
		var can_vassal: bool = ai_cities.size() <= maxi(2, human_cities)
		state.pending_surrender_offer = {
			"from_nation_id": other,
			"to_nation_id": human_nid,
			"turn": state.turn,
			"gold_tribute": gold_offer,
			"cede_city_id": offer_city_id,
			"cede_city_name": offer_city_name,
			"offer_vassal": can_vassal,
		}
		events.append({
			"type": "surrender_offer_received",
			"from_nation_id": other,
			"to_nation_id": human_nid,
		})
		state.record_turn_event(human_nid, "diplomacy", "🏳 %s begs for peace terms in the Royal Council!" % str(on.get("name", other)))
		return


static func resolve_surrender_offer(state: GameState, ruleset: Ruleset, choice: String, events: Array[Dictionary]) -> Dictionary:
	var offer: Dictionary = state.pending_surrender_offer
	if offer.is_empty():
		return {"ok": false, "error": "No pending surrender offer.", "events": []}
	var human_nid: String = str(offer.get("to_nation_id", ""))
	var ai_nid: String = str(offer.get("from_nation_id", ""))
	if state.get_active_nation_id() != human_nid:
		return {"ok": false, "error": "Not your turn to answer surrender terms.", "events": []}
	state.pending_surrender_offer = {}
	if not state.nations.has(ai_nid):
		return {"ok": true, "events": events}
	var ai_n: Dictionary = state.nations[ai_nid] as Dictionary
	var hu_n: Dictionary = state.nations[human_nid] as Dictionary
	var ai_name: String = str(ai_n.get("name", ai_nid))

	if choice == "reject":
		state.record_turn_event(human_nid, "diplomacy", "⚔ Rejected %s's surrender — the war continues!" % ai_name)
		events.append({"type": "surrender_offer_resolved", "choice": "reject", "from_nation_id": ai_nid})
		return {"ok": true, "events": events}

	# Any acceptance establishes 12-turn truce & peace
	state.set_relation(human_nid, ai_nid, "peace")
	var truce_meta: Dictionary = state.get_diplomacy_meta(human_nid, ai_nid)
	truce_meta["truce_until"] = state.turn + 12
	var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")

	if choice == "vassal" and bool(offer.get("offer_vassal", false)):
		ai_n["vassal_of"] = human_nid
		state.set_relation(human_nid, ai_nid, "alliance")
		state.record_turn_event(human_nid, "diplomacy", "👑 %s bent the knee as your Vassal!" % ai_name)
		events.append({"type": "surrender_offer_resolved", "choice": "vassal", "from_nation_id": ai_nid})
		CommandProcessor._check_victory(state, ruleset, events)
		return {"ok": true, "events": events}

	if choice == "city_peace":
		var cid: String = str(offer.get("cede_city_id", ""))
		if not cid.is_empty() and state.cities.has(cid):
			var city: Dictionary = state.cities[cid] as Dictionary
			if str(city.get("nation_id", "")) == ai_nid:
				city["nation_id"] = human_nid
				city["is_puppet"] = false
				city["unrest_turns"] = 2
				var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
				for t: Dictionary in state.tiles:
					if str(t.get("owner_city_id", "")) == cid:
						t["owner_nation_id"] = human_nid
				var ctile: Dictionary = state.get_tile(cpos)
				ctile["owner_nation_id"] = human_nid
				CommandProcessor.recompute_visibility(state, ruleset, human_nid)
				state.record_turn_event(human_nid, "diplomacy", "🏛 %s ceded %s in exchange for Peace (12T Truce)!" % [ai_name, str(city["name"])], cpos)
				events.append({"type": "surrender_offer_resolved", "choice": "city_peace", "from_nation_id": ai_nid, "city_id": cid})
				CommandProcessor._check_victory(state, ruleset, events)
				return {"ok": true, "events": events}

	# Default: tribute_peace
	var gold: int = int(offer.get("gold_tribute", 50))
	ai_n["treasury"] = maxi(0, int(ai_n.get("treasury", 0)) - gold)
	hu_n["treasury"] = int(hu_n.get("treasury", 0)) + gold
	var sp_h: Dictionary = hu_n.get("yield_stockpiles", {}) as Dictionary
	sp_h[curr_yid] = int(hu_n["treasury"])
	hu_n["yield_stockpiles"] = sp_h
	state.record_turn_event(human_nid, "diplomacy", "🕊 Accepted %s's peace tribute (+%d Gold, 12T Truce)!" % [ai_name, gold])
	events.append({"type": "surrender_offer_resolved", "choice": "tribute_peace", "from_nation_id": ai_nid, "gold": gold})
	return {"ok": true, "events": events}


# ==============================================================================
# 5. ADAPTIVE DIFFICULTY & LIVING LEADER AGENDAS
# ==============================================================================

static func update_adaptive_difficulty(state: GameState, ruleset: Ruleset) -> void:
	## Keeps Adaptive ("Dynamic") mode fun from Turn 1 to endgame:
	## - Turns 1..18: relaxed Explorer pacing (novice, 0% bonus)
	## - Turn 19+: smoothly compares human vs AI average score and adapts skill & small catch-up bonus (-5..+22%)
	if state == null or ruleset == null or not state.adaptive_difficulty:
		return
	var human_nid: String = ""
	var ai_scores: Array[int] = []
	for nid: String in state.nation_order:
		if state.is_raider_nation(nid):
			continue
		var n: Dictionary = state.nations.get(nid, {}) as Dictionary
		if bool(n.get("eliminated", false)):
			continue
		if not bool(n.get("is_ai", false)):
			human_nid = nid
		else:
			ai_scores.append(CommandProcessor.compute_nation_score(state, nid))
	if human_nid.is_empty() or ai_scores.is_empty():
		return

	if state.turn < 18:
		state.ai_skill = "novice"
		state.adaptive_ai_bonus_pct = 0
		return

	var h_score: float = maxf(1.0, float(CommandProcessor.compute_nation_score(state, human_nid)))
	var sum_ai: float = 0.0
	for sc: int in ai_scores:
		sum_ai += float(sc)
	var avg_ai: float = maxf(1.0, sum_ai / float(ai_scores.size()))
	var ratio: float = h_score / avg_ai

	if ratio >= 1.38:
		state.ai_skill = "tactical"
		state.adaptive_ai_bonus_pct = clampi(int(roundf((ratio - 1.15) * 45.0)), 8, 22)
	elif ratio >= 1.08:
		state.ai_skill = "standard"
		state.adaptive_ai_bonus_pct = clampi(int(roundf((ratio - 1.0) * 30.0)), 0, 12)
	elif ratio <= 0.80:
		state.ai_skill = "novice"
		state.adaptive_ai_bonus_pct = -5
	else:
		state.ai_skill = "standard"
		state.adaptive_ai_bonus_pct = 0


static func get_leader_agenda_opinion_modifier(state: GameState, ruleset: Ruleset, ai_nid: String, target_nid: String) -> Dictionary:
	## Computes a live diplomacy opinion modifier & readable reason from each Ruler's unique personality archetype!
	if state == null or ruleset == null or ai_nid.is_empty() or target_nid.is_empty() or ai_nid == target_nid:
		return {"delta": 0, "label": ""}
	var ndef: Dictionary = ruleset.get_nation(ai_nid)
	var arch: String = str(ndef.get("personality_archetype", "")).strip_edges()
	if arch.is_empty():
		return {"delta": 0, "label": ""}

	var ai_mil: float = maxf(1.0, CommandProcessor._compute_military_power(state, ruleset, ai_nid))
	var tg_mil: float = CommandProcessor._compute_military_power(state, ruleset, target_nid)
	var tg_n: Dictionary = state.nations.get(target_nid, {}) as Dictionary
	var ai_n: Dictionary = state.nations.get(ai_nid, {}) as Dictionary

	match arch:
		"conqueror":
			if tg_mil >= ai_mil:
				return {"delta": 10, "label": "Agenda (Respects Strong Military)"}
			elif tg_mil * 2 < ai_mil:
				return {"delta": -12, "label": "Agenda (Scorns Weak Borders)"}
		"trader":
			var has_trade: bool = false
			for tr: Dictionary in state.trade_routes:
				var o: String = str(tr.get("owner_nation_id", ""))
				var tc: Dictionary = state.cities.get(str(tr.get("to_city_id", "")), {}) as Dictionary
				var tnid: String = str(tc.get("nation_id", ""))
				if (o == ai_nid and tnid == target_nid) or (o == target_nid and tnid == ai_nid):
					has_trade = true
					break
			if has_trade:
				return {"delta": 14, "label": "Agenda (Cherishes Trade Partners)"}
		"wonder_builder":
			var tg_wonders: int = 0
			for wv: Variant in state.completed_wonders.values():
				if str((wv as Dictionary).get("nation_id", "")) == target_nid:
					tg_wonders += 1
			if tg_wonders >= 2:
				return {"delta": -12, "label": "Agenda (Envies Rival Wonder Builders)"}
			elif tg_wonders == 0:
				return {"delta": 6, "label": "Agenda (Uncontested Monumental Ambition)"}
		"defender":
			var tg_wars: int = 0
			for other: String in state.nation_order:
				if other != target_nid and not state.is_raider_nation(other) and state.are_at_war(target_nid, other):
					tg_wars += 1
			if tg_wars > 0:
				return {"delta": -14, "label": "Agenda (Condemns Warmongers)"}
			elif state.has_treaty("defensive_pact", ai_nid, target_nid):
				return {"delta": 12, "label": "Agenda (Honors Mutual Defense)"}
		"inventor":
			var tg_techs: int = (tg_n.get("unlocked_techs", []) as Array).size()
			var ai_techs: int = (ai_n.get("unlocked_techs", []) as Array).size()
			if tg_techs >= ai_techs + 2:
				return {"delta": 10, "label": "Agenda (Admires Scientific Progress)"}
		"mystic":
			if int(tg_n.get("golden_age_turns", 0)) > 0:
				return {"delta": 12, "label": "Agenda (Reveres Golden Harmony)"}
		"statesman":
			var suz_cnt: int = 0
			for cs_v: Variant in state.city_states.values():
				if str((cs_v as Dictionary).get("suzerain_id", "")) == target_nid:
					suz_cnt += 1
			if suz_cnt > 0 and not state.are_at_war(ai_nid, target_nid):
				return {"delta": 8, "label": "Agenda (Respects Diplomatic Patronage)"}
		"explorer":
			if state.has_treaty("open_borders", ai_nid, target_nid):
				return {"delta": 12, "label": "Agenda (Welcomes Open Voyages)"}
	return {"delta": 0, "label": ""}


# ==============================================================================
# 6. TERRAIN-AWARE NATURAL WONDERS (Map Size + AI Count + Difficulty + RNG)
# ==============================================================================

static func compute_natural_wonder_target_count(state: GameState, ruleset: Ruleset, ai_count: int, rng: RandomNumberGenerator) -> int:
	var pool_size: int = ruleset.natural_wonders.size()
	if pool_size <= 0:
		return 0
	var area: int = state.map_width * state.map_height
	var size_base: int = 1
	if area >= 640:
		size_base = 4
	elif area >= 480:
		size_base = 3
	elif area >= 320:
		size_base = 2
	var ai_bonus: int = 1 if ai_count >= 3 else 0
	if ai_count >= 5:
		ai_bonus = 2
	var diff_mod: int = 0
	if state.difficulty_preset == "explorer" or state.difficulty_preset == "adaptive":
		diff_mod = 1
	elif state.difficulty_preset == "deity":
		diff_mod = -1
	var twist_bonus: int = 2 if state.is_twist_enabled("wonder_mania") else 0
	var min_w: int = clampi(size_base + twist_bonus - 1, 1, pool_size)
	var max_w: int = clampi(size_base + ai_bonus + diff_mod + twist_bonus + 1, min_w, pool_size)
	if rng == null:
		return clampi(int(roundf(float(min_w + max_w) * 0.5)), 1, pool_size)
	return rng.randi_range(min_w, max_w)


static func spawn_natural_wonders(
	state: GameState,
	ruleset: Ruleset,
	chosen_starts: Array[Vector2i],
	ai_count: int,
	rng: RandomNumberGenerator
) -> void:
	if state == null or ruleset == null or ruleset.natural_wonders.is_empty():
		return
	if not state.is_mechanic_enabled("natural_wonders", ruleset, true):
		return
	var target_count: int = compute_natural_wonder_target_count(state, ruleset, ai_count, rng)
	if target_count <= 0:
		return

	var defs: Array[Dictionary] = []
	for nw_v: Variant in ruleset.natural_wonders.values():
		if nw_v is Dictionary:
			defs.append(nw_v as Dictionary)
	# Deterministic shuffle with map rng
	for i: int in range(defs.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Dictionary = defs[i]
		defs[i] = defs[j]
		defs[j] = tmp

	var placed_cells: Array[Vector2i] = []
	var cs_cells: Array[Vector2i] = []
	for cs_v: Variant in state.city_states.values():
		var cs: Dictionary = cs_v as Dictionary
		cs_cells.append(Vector2i(int(cs.get("x", 0)), int(cs.get("y", 0))))

	var placed_n: int = 0
	for nw_def: Dictionary in defs:
		if placed_n >= target_count:
			break
		var allowed_t: Array = nw_def.get("allowed_terrains", []) as Array
		var prefer_adj: Array = nw_def.get("prefer_adjacent_terrains", []) as Array
		var prefer_feat: String = str(nw_def.get("prefer_feature", ""))
		var req_coast: bool = bool(nw_def.get("requires_coastal", false))

		var best_candidates: Array[Dictionary] = []
		for tile: Dictionary in state.tiles:
			var cell: Vector2i = Vector2i(int(tile["x"]), int(tile["y"]))
			if cell.y <= 0 or cell.y >= state.map_height - 1:
				continue
			if not str(tile.get("city_id", "")).is_empty() or not str(tile.get("ruin", "")).is_empty() or bool(tile.get("raider_camp", false)) or not str(tile.get("natural_wonder", "")).is_empty():
				continue
			var tid: String = str(tile.get("terrain", ""))
			if not allowed_t.is_empty() and not allowed_t.has(tid):
				continue

			# Keep clear of capitals, City-States, and other Natural Wonders
			var too_close: bool = false
			for sc: Vector2i in chosen_starts:
				if HexMath.hex_distance_map(cell, sc, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < 3:
					too_close = true
					break
			if too_close:
				continue
			for csc: Vector2i in cs_cells:
				if HexMath.hex_distance_map(cell, csc, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < 3:
					too_close = true
					break
			if too_close:
				continue
			for pc: Vector2i in placed_cells:
				if HexMath.hex_distance_map(cell, pc, state.map_width, state.wrap_x, state.map_height, state.wrap_y) < 4:
					too_close = true
					break
			if too_close:
				continue

			var neighbors: Array[Vector2i] = HexMath.get_neighbors(cell, state.map_width, state.map_height, state.wrap_x, state.wrap_y)
			var adj_land: bool = false
			var adj_water: bool = false
			var adj_pref_hits: int = 0
			for nc: Vector2i in neighbors:
				var nt: Dictionary = state.get_tile(nc)
				var ntid: String = str(nt.get("terrain", ""))
				var ntdef: Dictionary = ruleset.get_terrain(ntid)
				if str(ntdef.get("domain", "land")) == "naval":
					adj_water = true
				elif bool(ntdef.get("passable", true)):
					adj_land = true
				if prefer_adj.has(ntid):
					adj_pref_hits += 1
			if req_coast and not (adj_land and (tid == "coast" or adj_water)):
				continue
			if not adj_land:
				continue

			var score: float = 10.0 + float(adj_pref_hits) * 4.0 + rng.randf_range(0.0, 4.5)
			if not prefer_feat.is_empty() and str(tile.get("feature", "")) == prefer_feat:
				score += 8.0
			best_candidates.append({"cell": cell, "score": score})

		if best_candidates.is_empty():
			continue
		best_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["score"]) > float(b["score"])
		)
		var pick_cell: Vector2i = best_candidates[0]["cell"] as Vector2i
		var pick_tile: Dictionary = state.get_tile(pick_cell)
		var nw_id: String = str(nw_def.get("id", ""))
		pick_tile["natural_wonder"] = nw_id
		pick_tile["resource"] = ""
		pick_tile["improvement"] = ""
		state.natural_wonders[nw_id] = {
			"id": nw_id,
			"def_id": nw_id,
			"name": str(nw_def.get("name", nw_id)),
			"emblem": str(nw_def.get("emblem", "✨")),
			"x": pick_cell.x,
			"y": pick_cell.y,
			"discovered_by": [],
		}
		placed_cells.append(pick_cell)
		placed_n += 1


static func check_natural_wonder_discovery(
	state: GameState,
	ruleset: Ruleset,
	nation_id: String,
	cell: Vector2i,
	events: Array[Dictionary]
) -> void:
	if state == null or ruleset == null or nation_id.is_empty() or state.is_raider_nation(nation_id):
		return
	var tile: Dictionary = state.get_tile(cell)
	var nw_id: String = str(tile.get("natural_wonder", ""))
	if nw_id.is_empty() or not state.natural_wonders.has(nw_id):
		return
	var nw: Dictionary = state.natural_wonders[nw_id] as Dictionary
	var disc: Array = nw.get("discovered_by", []) as Array
	if disc.has(nation_id):
		return
	var is_first_ever: bool = disc.is_empty()
	disc.append(nation_id)
	nw["discovered_by"] = disc
	state.natural_wonders[nw_id] = nw

	var nw_def: Dictionary = ruleset.get_natural_wonder(nw_id)
	var gold_b: int = int(nw_def.get("discovery_gold", 25)) if is_first_ever else int(nw_def.get("discovery_gold", 25)) / 2
	var cul_b: int = int(nw_def.get("discovery_culture", 15)) if is_first_ever else int(nw_def.get("discovery_culture", 15)) / 2
	var nation: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	if not nation.is_empty():
		nation["treasury"] = int(nation.get("treasury", 0)) + gold_b
		nation["policy_points"] = int(nation.get("policy_points", 0)) + cul_b
		var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
		var sp: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
		sp[curr_yid] = int(nation["treasury"])
		nation["yield_stockpiles"] = sp
		grant_hero_momentum(state, nation_id, 14 if is_first_ever else 6)
	var em: String = str(nw_def.get("emblem", "✨"))
	var nname: String = str(nw_def.get("name", nw_id))
	events.append({
		"type": "natural_wonder_discovered",
		"nation_id": nation_id,
		"wonder_id": nw_id,
		"name": nname,
		"first_ever": is_first_ever,
		"gold": gold_b,
		"culture": cul_b,
		"x": cell.x,
		"y": cell.y,
	})
	state.record_turn_event(nation_id, "discovery", "%s Discovered Natural Wonder %s! (+%d Gold, +%d Culture)" % [em, nname, gold_b, cul_b], cell)


static func collect_nation_natural_wonder_abilities(state: GameState, ruleset: Ruleset, nation_id: String) -> Array:
	var out: Array = []
	if state == null or ruleset == null or state.natural_wonders.is_empty():
		return out
	for nw_v: Variant in state.natural_wonders.values():
		var nw: Dictionary = nw_v as Dictionary
		var cell: Vector2i = Vector2i(int(nw.get("x", 0)), int(nw.get("y", 0)))
		var tile: Dictionary = state.get_tile(cell)
		if str(tile.get("owner_nation_id", "")) == nation_id:
			var nw_def: Dictionary = ruleset.get_natural_wonder(str(nw.get("def_id", "")))
			out.append_array(nw_def.get("abilities", []))
	return out


# ==============================================================================
# 7. RANDOMLY-SPAWNED GREAT HEROES (Custom Sprites, Auras, Unique Actions & VFX)
# ==============================================================================

static func grant_hero_momentum(state: GameState, nation_id: String, delta: int) -> void:
	if state == null or nation_id.is_empty() or not state.nations.has(nation_id):
		return
	var n: Dictionary = state.nations[nation_id] as Dictionary
	n["hero_momentum"] = clampi(int(n.get("hero_momentum", 0)) + delta, 0, 100)


static func spawn_hero_unit(state: GameState, ruleset: Ruleset, nation_id: String, hero_id: String, pos: Vector2i) -> Dictionary:
	var hdef: Dictionary = ruleset.get_hero(hero_id)
	if hdef.is_empty():
		return {}
	var uid: String = state.allocate_unit_id()
	var moves_v: float = float(hdef.get("moves", 3.0))
	if state.is_twist_enabled("blitz"):
		moves_v += 1.0
	var unit: Dictionary = {
		"id": uid,
		"type_id": hero_id,
		"nation_id": nation_id,
		"x": pos.x,
		"y": pos.y,
		"hp": 120,
		"max_hp": 120,
		"moves_left": moves_v,
		"max_moves": moves_v,
		"xp": 0,
		"level": 2,
		"promotions": [],
		"fortified": false,
		"fortify_turns": 0,
		"stance": "balanced",
		"charges": -1,
		"acted_this_turn": false,
		"sleeping": false,
		"skipped_turn": false,
		"auto_explore": false,
		"auto_explore_goal": [],
		"auto_improve": false,
		"auto_improve_priorities": [],
		"move_target": [],
		"cargo": {},
		"is_hero": true,
		"hero_id": hero_id,
		"hero_power_cd": 0,
		"hero_power_charges": int(hdef.get("power_charges", -1)),
	}
	state.units[uid] = unit
	var spawned_hist: Array = state.hero_state.get("spawned_history", []) as Array
	if not spawned_hist.has(hero_id):
		spawned_hist.append(hero_id)
	state.hero_state["spawned_history"] = spawned_hist
	return unit


static func compute_hero_spawn_chance(state: GameState, nation: Dictionary) -> float:
	var mom: int = int(nation.get("hero_momentum", 0))
	return clampf(0.025 + float(mom) * 0.0042 + float(maxi(0, state.turn - 12)) * 0.0015, 0.025, 0.28)


static func build_hero_arrival_reason(state: GameState, ruleset: Ruleset, nation_id: String, hero_id: String, cap_name: String) -> String:
	var nation: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	var era_name: String = str(ruleset.get_era(str(nation.get("era_id", "ancient"))).get("name", "Ancient Era"))
	var my_cities: int = state.get_nation_cities(nation_id).size()
	var at_war: bool = false
	for other: String in state.nation_order:
		if other != nation_id and not state.is_raider_nation(other) and state.are_at_war(nation_id, other):
			at_war = true
			break
	var owns_nw: String = ""
	for nw_v: Variant in state.natural_wonders.values():
		var nw: Dictionary = nw_v as Dictionary
		var t: Dictionary = state.get_tile(Vector2i(int(nw.get("x", 0)), int(nw.get("y", 0))))
		if str(t.get("owner_nation_id", "")) == nation_id:
			owns_nw = str(nw.get("name", ""))
			break
	var mom: int = int(nation.get("hero_momentum", 0))
	if at_war and (hero_id == "hero_warlord" or hero_id == "hero_siege_master" or hero_id == "hero_sea_sovereign"):
		return "Drawn by the smoke of your active wars and the defiant banner flying above %s (%d Heroic Momentum)." % [cap_name, mom]
	if not owns_nw.is_empty():
		return "Summoned by tales of %s within your borders and your rising renown in the %s (%d Heroic Momentum)." % [owns_nw, era_name, mom]
	if my_cities >= 3:
		return "Drawn across borders by the growing fame of your %d-city realm in the %s (%d Heroic Momentum)." % [my_cities, era_name, mom]
	return "Drawn by fierce whispers of your deeds in the %s and the bold promise of %s (%d Heroic Momentum)." % [era_name, cap_name, mom]


static func complete_hero_arrival_spawn(
	state: GameState,
	ruleset: Ruleset,
	nation_id: String,
	hero_id: String,
	bonus_mode: String,
	events: Array[Dictionary]
) -> Dictionary:
	## Spawns the Great Hero onto the map AFTER the player decrees their oath in the Hero Arrival Event!
	if state == null or ruleset == null or nation_id.is_empty() or hero_id.is_empty():
		return {}
	var my_cities: Array[Dictionary] = state.get_nation_cities(nation_id)
	if my_cities.is_empty():
		return {}
	var cap: Dictionary = my_cities[0]
	for c: Dictionary in my_cities:
		if bool(c.get("is_capital", false)):
			cap = c
			break
	var spawn_cell: Vector2i = Vector2i(int(cap["x"]), int(cap["y"]))
	var hero_u: Dictionary = spawn_hero_unit(state, ruleset, nation_id, hero_id, spawn_cell)
	if hero_u.is_empty():
		return {}

	var mode_l: String = bonus_mode.strip_edges().to_lower()
	if mode_l == "empowered":
		hero_u["max_hp"] = int(hero_u.get("max_hp", 120)) + 20
		hero_u["hp"] = int(hero_u["max_hp"])
		hero_u["level"] = 3
		if int(hero_u.get("hero_power_charges", -1)) > 0:
			hero_u["hero_power_charges"] = int(hero_u["hero_power_charges"]) + 1
		else:
			hero_u["hero_bonus_str"] = 3
	elif mode_l == "iron":
		hero_u["level"] = 3
		if int(hero_u.get("hero_power_charges", -1)) > 0:
			hero_u["hero_power_charges"] = int(hero_u["hero_power_charges"]) + 1
		else:
			hero_u["hero_bonus_str"] = 4

	var nation: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	if not nation.is_empty():
		nation["hero_momentum"] = 0
	var last_t_map: Dictionary = state.hero_state.get("last_turn", {}) as Dictionary
	last_t_map[nation_id] = state.turn
	state.hero_state["last_turn"] = last_t_map
	state.hero_state.erase("pending_arrival_" + nation_id)
	CommandProcessor.recompute_visibility(state, ruleset, nation_id)

	var hdef: Dictionary = ruleset.get_hero(hero_id)
	var hname: String = str(hdef.get("name", hero_id))
	var htitle: String = str(hdef.get("title", "Great Hero"))
	var hem: String = str(hdef.get("emblem", "★"))
	events.append({
		"type": "hero_spawned",
		"nation_id": nation_id,
		"unit_id": str(hero_u["id"]),
		"hero_id": hero_id,
		"name": hname,
		"title": htitle,
		"bonus_mode": mode_l,
		"x": spawn_cell.x,
		"y": spawn_cell.y,
	})
	state.record_turn_event(nation_id, "hero", "%s Great Hero %s (%s) took the field in %s!" % [hem, hname, htitle, str(cap["name"])], spawn_cell)
	return hero_u


static func try_spawn_random_hero(
	state: GameState,
	ruleset: Ruleset,
	nation_id: String,
	events: Array[Dictionary],
	force_spawn: bool = false,
	bypass_event: bool = false
) -> Dictionary:
	## Random chance each turn (Turn >= 12) scaled by heroic momentum to recruit a legendary Great Hero!
	## For human players (when dilemmas are enabled and bypass_event is false), queues a Mythic Hero Arrival Event
	## explaining how/why the hero appeared and exact live spawn rarity BEFORE placing the hero on the map!
	if state == null or ruleset == null or ruleset.heroes.is_empty():
		return {}
	if not state.is_mechanic_enabled("heroes", ruleset, true):
		return {}
	if nation_id.is_empty() or state.is_raider_nation(nation_id):
		return {}
	var nation: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	if bool(nation.get("eliminated", false)):
		return {}
	if not force_spawn and state.turn < 12:
		return {}

	var my_cities: Array[Dictionary] = state.get_nation_cities(nation_id)
	if my_cities.is_empty():
		return {}

	# Cap at 2 active heroes per nation
	var active_heroes: int = 0
	var active_hero_ids_global: Dictionary = {}
	for u_v: Variant in state.units.values():
		var u: Dictionary = u_v as Dictionary
		if bool(u.get("is_hero", false)):
			active_hero_ids_global[str(u.get("hero_id", ""))] = true
			if str(u.get("nation_id", "")) == nation_id:
				active_heroes += 1
	if active_heroes >= 2:
		return {}

	var pool: Array[String] = []
	for hid_v: Variant in ruleset.heroes.keys():
		var hid: String = str(hid_v)
		if not active_hero_ids_global.has(hid):
			pool.append(hid)
	if pool.is_empty():
		return {}

	# Cooldown between hero arrivals per nation
	var last_t_map: Dictionary = state.hero_state.get("last_turn", {}) as Dictionary
	var last_t: int = int(last_t_map.get(nation_id, -99))
	if not force_spawn and state.turn - last_t < 18:
		return {}

	var chance: float = compute_hero_spawn_chance(state, nation)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(hash("%d|%s|%d|hero" % [state.rng_seed, nation_id, state.turn]))
	if not force_spawn:
		if rng.randf() > chance:
			nation["hero_momentum"] = mini(100, int(nation.get("hero_momentum", 0)) + 2)
			return {}

	var chosen_hid: String = pool[rng.randi_range(0, pool.size() - 1)]
	var cap: Dictionary = my_cities[0]
	for c: Dictionary in my_cities:
		if bool(c.get("is_capital", false)):
			cap = c
			break
	var cap_name: String = str(cap.get("name", "Capital"))

	# For human players, trigger the Mythic Hero Arrival Event BEFORE the hero steps onto the map!
	var is_human_player: bool = not bool(nation.get("is_ai", false))
	if is_human_player and not bypass_event and state.is_mechanic_enabled("dilemmas", ruleset, true):
		var drec: Dictionary = state.dilemma_state.get(nation_id, {"last_turn": -99, "seen": [], "pending": ""}) as Dictionary
		if str(drec.get("pending", "")).is_empty():
			var hev: Dictionary = ruleset.get_hero_arrival_event(chosen_hid)
			if not hev.is_empty():
				var chance_pct_10: float = roundf(chance * 1000.0) * 0.1
				var one_in_n: int = maxi(2, int(roundf(1.0 / maxf(0.01, chance))))
				var reason: String = build_hero_arrival_reason(state, ruleset, nation_id, chosen_hid, cap_name)
				state.hero_state["pending_arrival_" + nation_id] = {
					"hero_id": chosen_hid,
					"chance_pct": chance_pct_10,
					"one_in_n": one_in_n,
					"reason": reason,
					"capital_name": cap_name,
					"turn": state.turn,
				}
				var ev_id: String = str(hev.get("id", "hero_arrival_" + chosen_hid))
				drec["pending"] = ev_id
				state.dilemma_state[nation_id] = drec
				var hdef_q: Dictionary = ruleset.get_hero(chosen_hid)
				events.append({
					"type": "dilemma_triggered",
					"nation_id": nation_id,
					"dilemma_id": ev_id,
					"title": str(hev.get("title", ev_id)),
					"rarity": "mythic",
					"is_world_event": false,
					"is_hero_arrival": true,
					"hero_id": chosen_hid,
					"chance_pct": chance_pct_10,
					"one_in_n": one_in_n,
				})
				state.record_turn_event(
					nation_id,
					"hero",
					"★ Mythic Omen (%.1f%% rare): %s arrives at %s — Council decree awaited!" % [chance_pct_10, str(hdef_q.get("name", chosen_hid)), cap_name],
					Vector2i(int(cap["x"]), int(cap["y"]))
				)
				return {"pending_arrival_event": ev_id, "hero_id": chosen_hid, "chance_pct": chance_pct_10, "one_in_n": one_in_n}

	return complete_hero_arrival_spawn(state, ruleset, nation_id, chosen_hid, "standard", events)


static func get_hero_aura_combat_bonus(state: GameState, ruleset: Ruleset, unit: Dictionary, against_city: bool = false) -> int:
	if state == null or ruleset == null or unit.is_empty():
		return 0
	var nid: String = str(unit.get("nation_id", ""))
	var pos: Vector2i = Vector2i(int(unit.get("x", 0)), int(unit.get("y", 0)))
	var best_pct: int = 0
	for u_v: Variant in state.units.values():
		var hu: Dictionary = u_v as Dictionary
		if not bool(hu.get("is_hero", false)) or str(hu.get("nation_id", "")) != nid:
			continue
		var hdef: Dictionary = ruleset.get_hero(str(hu.get("hero_id", "")))
		var rad: int = int(hdef.get("aura_radius", 2))
		var hpos: Vector2i = Vector2i(int(hu.get("x", 0)), int(hu.get("y", 0)))
		if HexMath.hex_distance_map(pos, hpos, state.map_width, state.wrap_x, state.map_height, state.wrap_y) <= rad:
			var pct: int = int(hdef.get("aura_combat_pct", 0))
			if against_city:
				pct += int(hdef.get("aura_siege_pct", 0))
			best_pct = maxi(best_pct, pct)
	return best_pct


static func execute_hero_power(state: GameState, ruleset: Ruleset, unit_id: String, events: Array[Dictionary]) -> Dictionary:
	if not state.units.has(unit_id):
		return {"ok": false, "error": "Hero not found.", "events": []}
	var unit: Dictionary = state.units[unit_id] as Dictionary
	var active_nid: String = state.get_active_nation_id()
	if str(unit.get("nation_id", "")) != active_nid:
		return {"ok": false, "error": "Hero belongs to another empire.", "events": []}
	if not bool(unit.get("is_hero", false)):
		return {"ok": false, "error": "Unit is not a Great Hero.", "events": []}
	if int(unit.get("hero_power_cd", 0)) > 0:
		return {"ok": false, "error": "Hero power recharging (%dT left)." % int(unit["hero_power_cd"]), "events": []}
	var charges: int = int(unit.get("hero_power_charges", -1))
	if charges == 0:
		return {"ok": false, "error": "No Hero power charges remaining.", "events": []}
	if bool(unit.get("acted_this_turn", false)):
		return {"ok": false, "error": "Hero already acted this turn.", "events": []}

	var hid: String = str(unit.get("hero_id", ""))
	var hdef: Dictionary = ruleset.get_hero(hid)
	var pid: String = str(hdef.get("power_id", ""))
	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	var nation: Dictionary = state.nations[active_nid] as Dictionary
	var vfx_kind: String = str(hdef.get("power_vfx", "gold_shockwave"))
	var result_summary: String = ""

	match pid:
		"war_rally":
			var healed_cnt: int = 0
			for u_v: Variant in state.units.values():
				var ally: Dictionary = u_v as Dictionary
				if str(ally.get("nation_id", "")) != active_nid:
					continue
				var apos: Vector2i = Vector2i(int(ally["x"]), int(ally["y"]))
				if HexMath.hex_distance_map(pos, apos, state.map_width, state.wrap_x, state.map_height, state.wrap_y) <= 2:
					ally["hp"] = mini(int(ally.get("max_hp", 100)), int(ally.get("hp", 100)) + 25)
					ally["moves_left"] = float(ally.get("moves_left", 0.0)) + 1.0
					healed_cnt += 1
			result_summary = "🎺 War Rally! %d allied units healed +25 HP & gained +1 Move!" % healed_cnt

		"breach_walls":
			var target_city: Dictionary = {}
			var best_d: int = 99
			for c_v: Variant in state.cities.values():
				var c: Dictionary = c_v as Dictionary
				var cnid: String = str(c.get("nation_id", ""))
				if cnid == active_nid or not state.are_at_war(active_nid, cnid):
					continue
				var cpos: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
				var d: int = HexMath.hex_distance_map(pos, cpos, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
				if d <= 2 and d < best_d:
					best_d = d
					target_city = c
			if target_city.is_empty():
				return {"ok": false, "error": "Move within 2 hexes of a hostile enemy city to Breach Walls!", "events": []}
			target_city["hp"] = maxi(1, int(target_city.get("hp", 100)) - 45)
			target_city["siege_breach_turns"] = 2
			result_summary = "🔥 Breached %s's walls! (-45 HP & -6 DEF for 2T)" % str(target_city["name"])

		"instant_masterwork":
			var target_fc: Dictionary = {}
			for c: Dictionary in state.get_nation_cities(active_nid):
				var cpos: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
				if HexMath.hex_distance_map(pos, cpos, state.map_width, state.wrap_x, state.map_height, state.wrap_y) <= 1:
					var cp: Dictionary = c.get("current_production", {}) as Dictionary
					if not cp.is_empty() and str(cp.get("item_type", "")) != "project":
						target_fc = c
						break
			if target_fc.is_empty():
				return {"ok": false, "error": "Stand in/beside a friendly city building a Structure, Wonder, or Unit!", "events": []}
			var cp2: Dictionary = target_fc.get("current_production", {}) as Dictionary
			var cost_i: int = CommandProcessor.get_item_production_cost(state, ruleset, active_nid, str(cp2.get("item_type", "")), str(cp2.get("item_id", "")))
			var boost_p: int = maxi(25, int(roundf(float(cost_i) * 0.55)))
			target_fc["production_stored"] = int(target_fc.get("production_stored", 0)) + boost_p
			result_summary = "✨ Masterwork in %s! (+%d instant Production)" % [str(target_fc["name"]), boost_p]

		"royal_charter":
			var curr_yid: String = ruleset.get_yield_id_for_role("currency", "gold")
			nation["treasury"] = int(nation.get("treasury", 0)) + 120
			var sp_r: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
			sp_r[curr_yid] = int(nation["treasury"])
			nation["yield_stockpiles"] = sp_r
			var boosted_cs: String = ""
			for cs_v: Variant in state.city_states.values():
				var cs: Dictionary = cs_v as Dictionary
				if bool(cs.get("annexed", false)):
					continue
				var cspos: Vector2i = Vector2i(int(cs.get("x", 0)), int(cs.get("y", 0)))
				if HexMath.hex_distance_map(pos, cspos, state.map_width, state.wrap_x, state.map_height, state.wrap_y) <= 2:
					var inf_m: Dictionary = cs.get("influence", {}) as Dictionary
					inf_m[active_nid] = int(inf_m.get(active_nid, 0)) + 40
					cs["influence"] = inf_m
					var met_a: Array = cs.get("met_by", []) as Array
					if not met_a.has(active_nid):
						met_a.append(active_nid)
						cs["met_by"] = met_a
					CommandProcessor._recompute_city_state_suzerain(state, ruleset, cs, events)
					boosted_cs = str(cs.get("name", ""))
					break
			if not boosted_cs.is_empty():
				result_summary = "💰 Royal Charter! +120 Gold & +40 Influence with %s!" % boosted_cs
			else:
				nation["stability_streak"] = int(nation.get("stability_streak", 0)) + 1
				result_summary = "💰 Royal Charter! +120 Gold & Golden Age progress boosted!"

		"grand_revelation":
			var cur_tid: String = str(nation.get("current_tech_id", ""))
			var sci_add: int = 55
			if not cur_tid.is_empty() and ruleset.technologies.has(cur_tid):
				var tcost: int = CommandProcessor.get_tech_research_cost(state, ruleset, active_nid, cur_tid)
				sci_add = maxi(35, int(roundf(float(tcost) * 0.55)))
			nation["science_progress"] = int(nation.get("science_progress", 0)) + sci_add
			# Grant free Eureka to an unboosted unresearched tech
			var unl: Array = nation.get("unlocked_techs", []) as Array
			var boosted_t: Array = nation.get("boosted_techs", []) as Array
			var eureka_name: String = ""
			for tid_v: Variant in ruleset.technologies.keys():
				var tid_s: String = str(tid_v)
				if not unl.has(tid_s) and not boosted_t.has(tid_s):
					boosted_t.append(tid_s)
					nation["boosted_techs"] = boosted_t
					eureka_name = str(ruleset.get_tech(tid_s).get("name", tid_s))
					break
			result_summary = "⚡ Grand Revelation! +%d Science%s" % [sci_add, (" & Eureka for %s!" % eureka_name) if not eureka_name.is_empty() else "!"]

		"tempest_surge":
			var hits: int = 0
			var to_erase: Array[String] = []
			for u_v: Variant in state.units.values():
				var tu: Dictionary = u_v as Dictionary
				var tnid: String = str(tu.get("nation_id", ""))
				var tpos: Vector2i = Vector2i(int(tu["x"]), int(tu["y"]))
				if HexMath.hex_distance_map(pos, tpos, state.map_width, state.wrap_x, state.map_height, state.wrap_y) > 2:
					continue
				if tnid == active_nid and str(tu["id"]) != unit_id:
					tu["moves_left"] = float(tu.get("moves_left", 0.0)) + 1.0
				elif tnid != active_nid and state.are_at_war(active_nid, tnid):
					tu["hp"] = int(tu.get("hp", 100)) - 25
					hits += 1
					if int(tu["hp"]) <= 0:
						to_erase.append(str(tu["id"]))
			for dead_id: String in to_erase:
				state.units.erase(dead_id)
			result_summary = "🌊 Tempest Surge! Struck %d enemies (-25 HP) & boosted nearby allies +1 Move!" % hits

		_:
			return {"ok": false, "error": "Unknown Hero power.", "events": []}

	unit["acted_this_turn"] = true
	unit["moves_left"] = 0.0
	unit["hero_power_cd"] = maxi(1, int(hdef.get("power_cooldown", 3)))
	if charges > 0:
		unit["hero_power_charges"] = charges - 1
		if int(unit["hero_power_charges"]) <= 0:
			# Charge-based non-military heroes retire gloriously after completing their life's masterwork!
			state.units.erase(unit_id)

	events.append({
		"type": "hero_power_used",
		"nation_id": active_nid,
		"unit_id": unit_id,
		"hero_id": hid,
		"power_id": pid,
		"vfx": vfx_kind,
		"x": pos.x,
		"y": pos.y,
		"radius": 2,
		"summary": result_summary,
	})
	state.record_turn_event(active_nid, "hero", result_summary, pos)
	return {"ok": true, "events": events}


# ==============================================================================
# 8. POST-TURN-20 RANDOM ADAPTIVE WORLD EVENTS (42+ Events, 4 Rarities)
# ==============================================================================

static func get_non_raider_ai_count(state: GameState) -> int:
	var c: int = 0
	for nid: String in state.nation_order:
		if state.is_raider_nation(nid):
			continue
		if bool((state.nations.get(nid, {}) as Dictionary).get("is_ai", false)):
			c += 1
	return c


static func try_roll_world_event(state: GameState, ruleset: Ruleset, nation_id: String, events: Array[Dictionary]) -> bool:
	## Randomly triggers rich context-aware World Events ONLY after Turn 20!
	## Filtered by map_type, ai_count, and difficulty_preset; weighted by rarity (Mythic is very rare!).
	if state == null or ruleset == null or ruleset.world_events.is_empty():
		return false
	if not state.is_mechanic_enabled("dilemmas", ruleset, true):
		return false
	if state.turn < 20 or nation_id.is_empty() or state.is_raider_nation(nation_id):
		return false
	var nation: Dictionary = state.nations.get(nation_id, {}) as Dictionary
	if bool(nation.get("eliminated", false)) or state.get_nation_cities(nation_id).is_empty():
		return false

	# Share pending slot with Era Dilemmas so only 1 Royal Council event opens at a time
	var drec: Dictionary = state.dilemma_state.get(nation_id, {"last_turn": -99, "seen": [], "pending": ""}) as Dictionary
	if not str(drec.get("pending", "")).is_empty():
		return false
	var last_world_t: int = int(state.world_event_state.get("last_turn_" + nation_id, -99))
	if state.turn - last_world_t < 7:
		return false

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(hash("%d|%s|%d|world_ev" % [state.rng_seed, nation_id, state.turn]))
	# Organic random chance (24% per eligible turn after 7-turn cooldown, rises smoothly if dry)
	var dry_turns: int = maxi(0, state.turn - maxi(19, last_world_t))
	var trigger_chance: float = clampf(0.22 + float(dry_turns) * 0.035, 0.22, 0.65)
	if rng.randf() > trigger_chance:
		return false

	var ai_cnt: int = get_non_raider_ai_count(state)
	var diff_p: String = state.difficulty_preset
	var mtype: String = state.map_type
	var seen: Array = drec.get("seen", []) as Array

	var rarity_weights: Dictionary = {
		"common": 46.0,
		"uncommon": 28.0,
		"rare": 11.0,
		"mythic": 3.0,
	}

	var candidates: Array[Dictionary] = []
	var total_w: float = 0.0
	for ev_v: Variant in ruleset.world_events.values():
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var eid: String = str(ev.get("id", ""))
		if eid.is_empty() or seen.has(eid):
			continue
		if state.turn < int(ev.get("min_turn", 20)):
			continue
		var min_ai: int = int(ev.get("min_ai", 0))
		if ai_cnt < min_ai:
			continue
		var mtypes: Array = ev.get("map_types", []) as Array
		if not mtypes.is_empty() and not mtypes.has(mtype):
			continue
		var diffs: Array = ev.get("difficulties", []) as Array
		if not diffs.is_empty() and not diffs.has(diff_p):
			continue

		var rar: String = str(ev.get("rarity", "common"))
		var w: float = float(rarity_weights.get(rar, 25.0))
		# Contextual weighting: map-matched & AI-matched events feel extra tailored; hard diffs get slightly more threat events
		if not mtypes.is_empty() and mtypes.has(mtype):
			w *= 1.45
		if bool(ev.get("adaptive_threat", false)):
			if diff_p == "explorer":
				w *= 0.65
			elif diff_p == "sovereign" or diff_p == "deity":
				w *= 1.35
		elif bool(ev.get("favor_player", false)):
			if diff_p == "explorer" or diff_p == "adaptive":
				w *= 1.25
		candidates.append({"id": eid, "ev": ev, "weight": w})
		total_w += w

	if candidates.is_empty() or total_w <= 0.0:
		return false

	var roll: float = rng.randf() * total_w
	var acc: float = 0.0
	var chosen: Dictionary = candidates[0]
	for cand: Dictionary in candidates:
		acc += float(cand["weight"])
		if roll <= acc:
			chosen = cand
			break

	var chosen_id: String = str(chosen["id"])
	var chosen_ev: Dictionary = chosen["ev"] as Dictionary
	drec["pending"] = chosen_id
	state.dilemma_state[nation_id] = drec
	state.world_event_state["last_turn_" + nation_id] = state.turn
	var rar_tag: String = str(chosen_ev.get("rarity", "common")).to_upper()
	events.append({
		"type": "dilemma_triggered",
		"nation_id": nation_id,
		"dilemma_id": chosen_id,
		"title": str(chosen_ev.get("title", chosen_id)),
		"rarity": str(chosen_ev.get("rarity", "common")),
		"is_world_event": true,
	})
	state.record_turn_event(nation_id, "diplomacy", "📜 [%s] %s" % [rar_tag, str(chosen_ev.get("title", chosen_id))])
	return true


static func compute_adaptive_event_effects(state: GameState, nation_id: String, raw_eff: Dictionary) -> Dictionary:
	## Ensures threat events pose a meaningful challenge without EVER annihilating the player!
	## Caps gold costs at <= 28% treasury and scales adaptive raider spawns to era & empire size.
	var eff: Dictionary = raw_eff.duplicate(true)
	if state == null or not state.nations.has(nation_id):
		return eff
	var nation: Dictionary = state.nations[nation_id] as Dictionary
	var treas: int = int(nation.get("treasury", 0))
	var g_delta: int = int(eff.get("gold", 0))
	if g_delta < 0 and bool(eff.get("adaptive_cap", true)):
		var max_loss: int = maxi(15, int(roundf(float(treas) * 0.28)))
		if -g_delta > max_loss:
			eff["gold"] = -mini(treas, max_loss)
	if int(eff.get("spawn_raiders", 0)) > 0:
		var my_cities: int = maxi(1, state.get_nation_cities(nation_id).size())
		var cap_raiders: int = 1 if (state.difficulty_preset == "explorer" or my_cities <= 1) else 2
		eff["spawn_raiders"] = mini(int(eff["spawn_raiders"]), cap_raiders)
	return eff
