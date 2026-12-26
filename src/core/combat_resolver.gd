class_name CombatResolver
extends RefCounted
## Deterministic combined-arms combat preview & calculation engine for Modciv.
## Shared by BOTH the Pre-Combat Preview UI and actual CommandProcessor combat execution
## so previewed damage and modifier breakdowns match execution 100%.


static func get_unit_combat_class(ruleset: Ruleset, unit: Dictionary) -> String:
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	if str(udef.get("role", "combat")) == "civilian":
		return "civilian"
	var explicit: String = str(udef.get("combat_class", ""))
	if not explicit.is_empty():
		return explicit
	var tags: Array = udef.get("tags", []) as Array
	if str(udef.get("domain", "land")) == "naval":
		return "naval"
	if tags.has("siege") or AbilitiesDSL.has_flag(udef.get("abilities", []), "siege_expert"):
		return "siege"
	if tags.has("anti_cavalry") or AbilitiesDSL.has_flag(udef.get("abilities", []), "anti_cavalry"):
		return "anti_cavalry"
	if tags.has("cavalry") or tags.has("mounted"):
		return "cavalry"
	if int(udef.get("ranged_strength", 0)) > 0 and int(udef.get("range", 1)) > 1:
		return "ranged"
	return "melee"


static func is_frontline_class(combat_class: String) -> bool:
	return combat_class in ["melee", "anti_cavalry", "cavalry", "naval"]


static func get_flanking_bonus_pct(
	state: GameState,
	ruleset: Ruleset,
	attacker_nid: String,
	defender_pos: Vector2i,
	attacker_pos: Vector2i,
	has_cavalry: bool
) -> int:
	var adjacent_allies: int = 0
	for n: Vector2i in HexMath.get_neighbors(defender_pos, state.map_width, state.map_height, state.wrap_x, state.wrap_y):
		if n == attacker_pos:
			continue
		var friendly_combat: Array[Dictionary] = state.get_combat_units_at(n, ruleset, attacker_nid)
		if not friendly_combat.is_empty():
			adjacent_allies += 1
	if adjacent_allies <= 0:
		return 0
	var base: int = mini(40, adjacent_allies * 10)
	if has_cavalry:
		base += 20
	return base


static func preview_unit_combat(
	state: GameState,
	ruleset: Ruleset,
	attacker_unit_ids: Array[String],
	defender_id: String
) -> Dictionary:
	if attacker_unit_ids.is_empty() or not state.units.has(defender_id):
		return {"ok": false, "error": "Invalid attacker or defender."}

	var primary_atk: Dictionary = state.units.get(attacker_unit_ids[0], {}) as Dictionary
	if primary_atk.is_empty():
		return {"ok": false, "error": "Primary attacker does not exist."}
	var primary_def: Dictionary = state.units[defender_id] as Dictionary
	var atk_nid: String = str(primary_atk["nation_id"])
	var def_nid: String = str(primary_def["nation_id"])
	if def_nid == atk_nid or state.are_allied(atk_nid, def_nid):
		return {"ok": false, "error": "Cannot attack friendly or allied unit."}

	var atk_pos: Vector2i = Vector2i(int(primary_atk["x"]), int(primary_atk["y"]))
	var def_pos: Vector2i = Vector2i(int(primary_def["x"]), int(primary_def["y"]))
	var dist: int = HexMath.hex_distance_map(atk_pos, def_pos, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
	if dist <= 0:
		return {"ok": false, "error": "Target is on the same tile."}

	# Collect active attacking units on atk_pos that can strike target
	var attackers: Array[Dictionary] = []
	var max_range: int = 1
	for uid: String in attacker_unit_ids:
		if not state.units.has(uid):
			continue
		var u: Dictionary = state.units[uid] as Dictionary
		if str(u["nation_id"]) != atk_nid:
			continue
		if Vector2i(int(u["x"]), int(u["y"])) != atk_pos:
			continue
		if float(u["moves_left"]) <= 0.001 or bool(u.get("acted_this_turn", false)):
			continue
		var r_val: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, u, "range"))))
		var m_str: float = CommandProcessor.get_effective_unit_stat(state, ruleset, u, "strength")
		var r_str: float = CommandProcessor.get_effective_unit_stat(state, ruleset, u, "ranged_strength")
		if m_str <= 0.0 and r_str <= 0.0:
			continue
		if dist <= r_val:
			attackers.append(u)
			max_range = maxi(max_range, r_val)

	if attackers.is_empty():
		return {"ok": false, "error": "No attacking units in range with actions remaining."}

	# Collect all enemy combat units defending on def_pos (fallback to primary_def if civilian)
	var defenders: Array[Dictionary] = state.get_combat_units_at(def_pos, ruleset, def_nid)
	if defenders.is_empty():
		defenders = [primary_def]
	else:
		# Frontline unit leads defense if present
		defenders.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var fa: int = 1 if is_frontline_class(get_unit_combat_class(ruleset, a)) else 0
			var fb: int = 1 if is_frontline_class(get_unit_combat_class(ruleset, b)) else 0
			if fa != fb:
				return fa > fb
			return int(a["hp"]) > int(b["hp"])
		)
		primary_def = defenders[0]

	# Choose lead attacker (frontline leads melee; ranged leads ranged)
	var all_ranged_only: bool = dist > 1
	var has_frontline_atk: bool = false
	var has_support_atk: bool = false
	var has_cavalry_atk: bool = false
	var has_anticav_atk: bool = false
	for u: Dictionary in attackers:
		var cls: String = get_unit_combat_class(ruleset, u)
		if is_frontline_class(cls):
			has_frontline_atk = true
		elif cls in ["ranged", "siege"]:
			has_support_atk = true
		if cls == "cavalry":
			has_cavalry_atk = true
		if cls == "anti_cavalry":
			has_anticav_atk = true

	var is_ranged: bool = all_ranged_only or (not has_frontline_atk and CommandProcessor.get_effective_unit_stat(state, ruleset, attackers[0], "ranged_strength") > 0.0)
	if not is_ranged:
		attackers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var fa: int = 1 if is_frontline_class(get_unit_combat_class(ruleset, a)) else 0
			var fb: int = 1 if is_frontline_class(get_unit_combat_class(ruleset, b)) else 0
			if fa != fb:
				return fa > fb
			return CommandProcessor.get_effective_unit_stat(state, ruleset, a, "strength") > CommandProcessor.get_effective_unit_stat(state, ruleset, b, "strength")
		)
	primary_atk = attackers[0]

	var def_has_cavalry: bool = false
	var def_has_anticav: bool = false
	var def_has_support: bool = false
	var def_has_frontline: bool = false
	for d: Dictionary in defenders:
		var dcls: String = get_unit_combat_class(ruleset, d)
		if dcls == "cavalry":
			def_has_cavalry = true
		if dcls == "anti_cavalry":
			def_has_anticav = true
		if dcls in ["ranged", "siege"]:
			def_has_support = true
		if is_frontline_class(dcls):
			def_has_frontline = true

	var atk_def_json: Dictionary = ruleset.get_unit(str(primary_atk["type_id"]))
	var def_def_json: Dictionary = ruleset.get_unit(str(primary_def["type_id"]))
	var atk_tile: Dictionary = state.get_tile(atk_pos)
	var def_tile: Dictionary = state.get_tile(def_pos)
	var atk_abilities: Array = CommandProcessor.collect_unit_abilities(state, ruleset, primary_atk)
	var def_abilities: Array = CommandProcessor.collect_unit_abilities(state, ruleset, primary_def)

	var atk_ctx: Dictionary = {
		"is_attacking": true,
		"is_defending": false,
		"vs_city": false,
		"target_tags": def_def_json.get("tags", []),
		"target_domain": str(def_def_json.get("domain", "land")),
		"terrain": str(atk_tile.get("terrain", "")),
		"feature": str(atk_tile.get("feature", "")),
		"species": str((state.nations[atk_nid] as Dictionary).get("species_id", "")),
	}
	var def_ctx: Dictionary = {
		"is_attacking": false,
		"is_defending": true,
		"vs_city": false,
		"target_tags": atk_def_json.get("tags", []),
		"target_domain": str(atk_def_json.get("domain", "land")),
		"terrain": str(def_tile.get("terrain", "")),
		"feature": str(def_tile.get("feature", "")),
		"species": str((state.nations[def_nid] as Dictionary).get("species_id", "")),
	}

	var atk_mods: Array[String] = []
	var def_mods: Array[String] = []

	# Base strength + HP-weighted Tactical Army scaling (each supporting unit scales by its own HP!)
	var atk_hp_ratio: float = float(primary_atk["hp"]) / float(maxi(1, int(primary_atk["max_hp"])))
	var def_hp_ratio: float = float(primary_def["hp"]) / float(maxi(1, int(primary_def["max_hp"])))
	var atk_hp_factor: float = 0.5 + 0.5 * atk_hp_ratio
	var def_hp_factor: float = 0.5 + 0.5 * def_hp_ratio

	var lead_atk_base: float = CommandProcessor.get_effective_unit_stat(state, ruleset, primary_atk, "ranged_strength") if is_ranged else CommandProcessor.get_effective_unit_stat(state, ruleset, primary_atk, "strength")
	var base_atk_weighted: float = lead_atk_base * atk_hp_factor
	var extra_support_pct: int = 0
	var support_ranged_types: Array[String] = []
	if attackers.size() > 1:
		for i: int in range(1, attackers.size()):
			var au: Dictionary = attackers[i]
			var acls: String = get_unit_combat_class(ruleset, au)
			var u_str: float = CommandProcessor.get_effective_unit_stat(state, ruleset, au, "ranged_strength" if (acls in ["ranged", "siege"]) else "strength")
			var u_hp_f: float = 0.5 + 0.5 * (float(au["hp"]) / float(maxi(1, int(au["max_hp"]))))
			if acls in ["ranged", "siege"] and has_frontline_atk:
				base_atk_weighted += u_str * 0.68 * u_hp_f
				extra_support_pct += 1
				support_ranged_types.append(str(au["type_id"]))
			else:
				base_atk_weighted += u_str * 0.58 * u_hp_f

	var def_melee_base: float = CommandProcessor.get_effective_unit_stat(state, ruleset, primary_def, "strength")
	var base_def_weighted: float = maxf(2.0, def_melee_base) * def_hp_factor
	if defenders.size() > 1 and def_melee_base > 0.0:
		for i: int in range(1, defenders.size()):
			var du: Dictionary = defenders[i]
			var dcls: String = get_unit_combat_class(ruleset, du)
			var d_str: float = CommandProcessor.get_effective_unit_stat(state, ruleset, du, "ranged_strength" if (dcls in ["ranged", "siege"]) else "strength")
			var d_hp_f: float = 0.5 + 0.5 * (float(du["hp"]) / float(maxi(1, int(du["max_hp"]))))
			base_def_weighted += d_str * (0.52 if (dcls in ["ranged", "siege"] and def_has_frontline) else 0.45) * d_hp_f

	# Modifiers (break down each earned Promotion by exact name & stat!)
	var atk_bonus_pct: int = _evaluate_named_combat_bonuses(state, ruleset, primary_atk, atk_ctx, atk_mods)
	var def_bonus_pct: int = _evaluate_named_combat_bonuses(state, ruleset, primary_def, def_ctx, def_mods)

	# Tactical Army Cohesion & Combined Arms Synergy bonuses
	var has_combined_arms: bool = attackers.size() > 1 and has_frontline_atk and has_support_atk
	if attackers.size() > 1:
		if has_combined_arms and has_cavalry_atk:
			atk_bonus_pct += 20
			atk_mods.append("+20%% Full Combined Arms: Ranged Support Volley + Cavalry (x%d)" % attackers.size())
		elif has_combined_arms:
			atk_bonus_pct += 15
			atk_mods.append("+15%% Combined Arms: Ranged Support Volley (x%d)" % maxi(1, extra_support_pct))
		else:
			var form_pct: int = mini(16, 8 * (attackers.size() - 1))
			atk_bonus_pct += form_pct
			atk_mods.append("+%d%% Army Formation (%d Units Fighting Together)" % [form_pct, attackers.size()])

	if defenders.size() > 1 and def_melee_base > 0.0:
		if def_has_frontline and def_has_support:
			def_bonus_pct += 10
			def_mods.append("+10%% Army Defense: %d Units (Screened Support)" % defenders.size())
		else:
			def_bonus_pct += 6
			def_mods.append("+6%% Army Defense: %d Units (Line)" % defenders.size())

	# Strategic Resource Supply Bonus (+15% when supplied with unit's strategic_resource)
	var atk_sres: String = str(atk_def_json.get("strategic_resource", ""))
	if not atk_sres.is_empty() and CommandProcessor.nation_has_resource_access(state, ruleset, atk_nid, atk_sres):
		var sr_name: String = str(ruleset.get_resource(atk_sres).get("name", atk_sres.capitalize()))
		atk_bonus_pct += 15
		atk_mods.append("+15%% Strategic Supply (%s)" % sr_name)
	var def_sres: String = str(def_def_json.get("strategic_resource", ""))
	if not def_sres.is_empty() and CommandProcessor.nation_has_resource_access(state, ruleset, def_nid, def_sres):
		var dsr_name: String = str(ruleset.get_resource(def_sres).get("name", def_sres.capitalize()))
		def_bonus_pct += 15
		def_mods.append("+15%% Strategic Supply (%s)" % dsr_name)

	# Counter-class matchups
	if has_anticav_atk and def_has_cavalry:
		atk_bonus_pct += 40
		atk_mods.append("+40% Anti-Cavalry Counter")
	if def_has_anticav and has_cavalry_atk and not is_ranged:
		def_bonus_pct += 40
		def_mods.append("+40% Anti-Cavalry Brace")

	# Flanking
	var flank_pct: int = get_flanking_bonus_pct(state, ruleset, atk_nid, def_pos, atk_pos, has_cavalry_atk)
	if flank_pct > 0:
		var flank_extra: int = AbilitiesDSL.get_flanking_bonus_mod(atk_abilities)
		flank_pct += flank_extra
		atk_bonus_pct += flank_pct
		atk_mods.append("+%d%% Flanking%s" % [flank_pct, " (Raider)" if flank_extra > 0 else (" (Cavalry)" if has_cavalry_atk else "")])

	# River crossing penalty for melee attacks across a hex-edge river
	if not is_ranged and dist == 1 and state.has_river_between(atk_pos, def_pos):
		var river_pen: int = int(ruleset.config.get("river_attack_penalty", 20))
		atk_bonus_pct -= river_pen
		atk_mods.append("-%d%% Attacking Across River" % river_pen)

	# Great Hero Aura bonus (v0.3.5)
	var atk_hero_pct: int = WorldSystems.get_hero_aura_combat_bonus(state, ruleset, primary_atk, false)
	if atk_hero_pct > 0:
		atk_bonus_pct += atk_hero_pct
		atk_mods.append("+%d%% ★ Great Hero Aura" % atk_hero_pct)
	var def_hero_pct: int = WorldSystems.get_hero_aura_combat_bonus(state, ruleset, primary_def, false)
	if def_hero_pct > 0:
		def_bonus_pct += def_hero_pct
		def_mods.append("+%d%% ★ Great Hero Aura" % def_hero_pct)

	# Army Stances
	var atk_stance: String = str(primary_atk.get("stance", "balanced"))
	if atk_stance == "assault":
		atk_bonus_pct += 15
		atk_mods.append("+15% Assault Stance")
	elif atk_stance == "skirmish" and not is_ranged:
		atk_bonus_pct -= 10
		atk_mods.append("-10% Skirmish Stance (Lower Counter-Risk)")

	var def_stance: String = str(primary_def.get("stance", "balanced"))
	if def_stance == "assault":
		def_bonus_pct -= 15
		def_mods.append("-15% Exposed (Assault Stance)")

	# Terrain & Feature & Fortify Ramp
	var terrain_def: int = int(ruleset.get_terrain(str(def_tile.get("terrain", ""))).get("defense_bonus", 0))
	if terrain_def != 0:
		def_bonus_pct += terrain_def
		def_mods.append("%s%d%% %s Terrain" % ["+" if terrain_def > 0 else "", terrain_def, str(ruleset.get_terrain(str(def_tile.get("terrain", ""))).get("name", "Terrain"))])
	var feat_id: String = str(def_tile.get("feature", ""))
	if not feat_id.is_empty():
		var feat_def: int = int(ruleset.get_feature(feat_id).get("defense_bonus", 0))
		if feat_def != 0:
			def_bonus_pct += feat_def
			def_mods.append("+%d%% %s Cover" % [feat_def, str(ruleset.get_feature(feat_id).get("name", feat_id))])
	if bool(primary_def.get("fortified", false)):
		var max_fort: int = int(ruleset.config.get("fortify_defense_bonus", 25))
		var ft: int = int(primary_def.get("fortify_turns", 1))
		var fort_bonus: int = max_fort if ft >= 2 else int(round(float(max_fort) * 0.6))
		def_bonus_pct += fort_bonus
		def_mods.append("+%d%% Fortified (T%d)" % [fort_bonus, maxi(1, ft)])

	# Unpaid deficit penalty
	if int((state.nations.get(atk_nid, {}) as Dictionary).get("deficit_turns", 0)) > 0:
		atk_bonus_pct -= 10
		atk_mods.append("-10% Treasury Deficit")
	if int((state.nations.get(def_nid, {}) as Dictionary).get("deficit_turns", 0)) > 0:
		def_bonus_pct -= 10
		def_mods.append("-10% Treasury Deficit")

	# Wounded indicator (lead unit)
	if atk_hp_ratio < 0.99:
		atk_mods.append("-%d%% Wounded" % int(round((1.0 - atk_hp_factor) * 100.0)))
	if def_hp_ratio < 0.99:
		def_mods.append("-%d%% Wounded" % int(round((1.0 - def_hp_factor) * 100.0)))

	var eff_atk: float = maxf(1.0, base_atk_weighted * maxf(0.2, 1.0 + float(atk_bonus_pct) / 100.0))
	var eff_def: float = maxf(1.0, base_def_weighted * maxf(0.2, 1.0 + float(def_bonus_pct) / 100.0))

	# Coordinated multi-unit army mass volley & counter-fire suppression
	var army_mass_mult: float = 1.0 + 0.15 * float(attackers.size() - 1)
	var army_suppr_mult: float = maxf(0.55, 1.0 - 0.15 * float(attackers.size() - 1))
	if attackers.size() > 1:
		atk_mods.append("+%d%% Coordinated Mass (-%d%% Counter-Fire)" % [
			int(round((army_mass_mult - 1.0) * 100.0)),
			int(round((1.0 - army_suppr_mult) * 100.0)),
		])

	var ratio: float = eff_atk / maxf(1.0, eff_def)
	var dmg_to_def: int = clampi(int(round(36.0 * pow(ratio, 0.95) * army_mass_mult)), 10, int(primary_def["max_hp"]))
	var dmg_to_atk: int = 0
	if not is_ranged and def_melee_base > 0.0:
		var counter_mult: float = army_suppr_mult
		if atk_stance == "assault":
			counter_mult *= 1.15
		elif atk_stance == "skirmish":
			counter_mult *= 0.55
		dmg_to_atk = clampi(int(round(28.0 * pow(1.0 / maxf(0.2, ratio), 0.85) * counter_mult)), 5, int(primary_atk["max_hp"]))

	if def_melee_base <= 0.0:
		dmg_to_def = int(primary_def["hp"])
		dmg_to_atk = 0

	var will_declare_war: bool = (not state.are_at_war(atk_nid, def_nid)) and (not AbilitiesDSL.has_flag(atk_abilities, "hidden_nationality"))
	var breaks_truce: bool = will_declare_war and state.is_truce_active(atk_nid, def_nid)

	var attacker_ids_used: Array[String] = []
	for au: Dictionary in attackers:
		attacker_ids_used.append(str(au["id"]))

	return {
		"ok": true,
		"target_type": "unit",
		"is_ranged": is_ranged,
		"attacker_power": snappedf(eff_atk, 0.1),
		"defender_power": snappedf(eff_def, 0.1),
		"atk_bonus_pct": atk_bonus_pct,
		"def_bonus_pct": def_bonus_pct,
		"attacker_modifiers": atk_mods,
		"defender_modifiers": def_mods,
		"dmg_to_defender": dmg_to_def,
		"dmg_to_attacker": dmg_to_atk,
		"defender_hp_before": int(primary_def["hp"]),
		"defender_hp_after": maxi(0, int(primary_def["hp"]) - dmg_to_def),
		"attacker_hp_before": int(primary_atk["hp"]),
		"attacker_hp_after": maxi(0, int(primary_atk["hp"]) - dmg_to_atk),
		"defender_lethal": int(primary_def["hp"]) - dmg_to_def <= 0,
		"attacker_lethal": int(primary_atk["hp"]) - dmg_to_atk <= 0,
		"primary_attacker_id": str(primary_atk["id"]),
		"primary_defender_id": str(primary_def["id"]),
		"attacker_unit_ids": attacker_ids_used,
		"attacker_count": attackers.size(),
		"defender_count": defenders.size(),
		"has_combined_arms": has_combined_arms,
		"support_ranged_types": support_ranged_types,
		"target_city_id": "",
		"will_declare_war": will_declare_war,
		"breaks_truce": breaks_truce,
	}


static func preview_city_combat(
	state: GameState,
	ruleset: Ruleset,
	attacker_unit_ids: Array[String],
	city_id: String
) -> Dictionary:
	if attacker_unit_ids.is_empty() or not state.cities.has(city_id):
		return {"ok": false, "error": "Invalid attacker or city."}
	var primary_atk: Dictionary = state.units.get(attacker_unit_ids[0], {}) as Dictionary
	if primary_atk.is_empty():
		return {"ok": false, "error": "Attacker does not exist."}
	var city: Dictionary = state.cities[city_id] as Dictionary
	var atk_nid: String = str(primary_atk["nation_id"])
	var city_nid: String = str(city["nation_id"])
	if city_nid == atk_nid or state.are_allied(atk_nid, city_nid):
		return {"ok": false, "error": "Cannot attack friendly or allied city."}

	var atk_pos: Vector2i = Vector2i(int(primary_atk["x"]), int(primary_atk["y"]))
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var dist: int = HexMath.hex_distance_map(atk_pos, cpos, state.map_width, state.wrap_x, state.map_height, state.wrap_y)
	if dist <= 0:
		return {"ok": false, "error": "Invalid city target distance."}

	var attackers: Array[Dictionary] = []
	var has_frontline: bool = false
	var has_siege: bool = false
	var has_ranged_supp: bool = false
	for uid: String in attacker_unit_ids:
		if not state.units.has(uid):
			continue
		var u: Dictionary = state.units[uid] as Dictionary
		if str(u["nation_id"]) != atk_nid or Vector2i(int(u["x"]), int(u["y"])) != atk_pos:
			continue
		if float(u["moves_left"]) <= 0.001 or bool(u.get("acted_this_turn", false)):
			continue
		var r_val: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(state, ruleset, u, "range"))))
		var m_str: float = CommandProcessor.get_effective_unit_stat(state, ruleset, u, "strength")
		var r_str: float = CommandProcessor.get_effective_unit_stat(state, ruleset, u, "ranged_strength")
		if (m_str > 0.0 or r_str > 0.0) and dist <= r_val:
			attackers.append(u)
			var cls: String = get_unit_combat_class(ruleset, u)
			if is_frontline_class(cls):
				has_frontline = true
			if cls == "siege":
				has_siege = true
			elif cls == "ranged":
				has_ranged_supp = true

	if attackers.is_empty():
		return {"ok": false, "error": "City is out of attack range."}

	var is_ranged: bool = dist > 1 or (not has_frontline and CommandProcessor.get_effective_unit_stat(state, ruleset, attackers[0], "ranged_strength") > 0.0)
	if not is_ranged:
		attackers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var fa: int = 1 if is_frontline_class(get_unit_combat_class(ruleset, a)) else 0
			var fb: int = 1 if is_frontline_class(get_unit_combat_class(ruleset, b)) else 0
			if fa != fb:
				return fa > fb
			return CommandProcessor.get_effective_unit_stat(state, ruleset, a, "strength") > CommandProcessor.get_effective_unit_stat(state, ruleset, b, "strength")
		)
	primary_atk = attackers[0]

	var atk_abilities: Array = CommandProcessor.collect_unit_abilities(state, ruleset, primary_atk)
	var atk_ctx: Dictionary = {
		"is_attacking": true,
		"is_defending": false,
		"vs_city": true,
		"terrain": str(state.get_tile(cpos).get("terrain", "")),
		"feature": str(state.get_tile(cpos).get("feature", "")),
	}

	var atk_mods: Array[String] = []
	var def_mods: Array[String] = []
	var atk_hp_factor: float = 0.5 + 0.5 * (float(primary_atk["hp"]) / float(maxi(1, int(primary_atk["max_hp"]))))
	var lead_base: float = CommandProcessor.get_effective_unit_stat(state, ruleset, primary_atk, "ranged_strength" if is_ranged else "strength")
	var base_atk_weighted: float = lead_base * atk_hp_factor
	var support_ranged_types: Array[String] = []
	if attackers.size() > 1:
		for i: int in range(1, attackers.size()):
			var au: Dictionary = attackers[i]
			var acls: String = get_unit_combat_class(ruleset, au)
			var u_str: float = CommandProcessor.get_effective_unit_stat(state, ruleset, au, "ranged_strength" if (acls in ["ranged", "siege"]) else "strength")
			var u_hp_f: float = 0.5 + 0.5 * (float(au["hp"]) / float(maxi(1, int(au["max_hp"]))))
			var w: float = 0.72 if acls == "siege" else (0.58 if acls == "ranged" else 0.55)
			base_atk_weighted += u_str * w * u_hp_f
			if acls in ["ranged", "siege"]:
				support_ranged_types.append(str(au["type_id"]))

	var atk_bonus_pct: int = _evaluate_named_combat_bonuses(state, ruleset, primary_atk, atk_ctx, atk_mods)
	var has_combined_arms: bool = attackers.size() > 1 and has_frontline and (has_siege or has_ranged_supp)
	if attackers.size() > 1:
		if has_combined_arms:
			atk_bonus_pct += 15
			atk_mods.append("+15%% Combined Arms City Assault (%d Units)" % attackers.size())
		else:
			var cform_pct: int = mini(16, 8 * (attackers.size() - 1))
			atk_bonus_pct += cform_pct
			atk_mods.append("+%d%% Army Assault (%d Units)" % [cform_pct, attackers.size()])
	var atk_city_sres: String = str(ruleset.get_unit(str(primary_atk["type_id"])).get("strategic_resource", ""))
	if not atk_city_sres.is_empty() and CommandProcessor.nation_has_resource_access(state, ruleset, atk_nid, atk_city_sres):
		var csr_name: String = str(ruleset.get_resource(atk_city_sres).get("name", atk_city_sres.capitalize()))
		atk_bonus_pct += 15
		atk_mods.append("+15%% Strategic Supply (%s)" % csr_name)
	if has_siege:
		atk_bonus_pct += 75
		atk_mods.append("+75% Siege vs Fortifications")
	if not is_ranged and dist == 1 and state.has_river_between(atk_pos, cpos):
		var river_pen: int = int(ruleset.config.get("river_attack_penalty", 20))
		atk_bonus_pct -= river_pen
		atk_mods.append("-%d%% Attacking Across River" % river_pen)
	if str(primary_atk.get("stance", "balanced")) == "assault":
		atk_bonus_pct += 15
		atk_mods.append("+15% Assault Stance")
	var atk_hero_city_pct: int = WorldSystems.get_hero_aura_combat_bonus(state, ruleset, primary_atk, true)
	if atk_hero_city_pct > 0:
		atk_bonus_pct += atk_hero_city_pct
		atk_mods.append("+%d%% ★ Great Hero Siege Aura" % atk_hero_city_pct)
	if state.is_twist_enabled("blitz"):
		atk_bonus_pct += 20
		atk_mods.append("+20% ⚡ Blitz Warfare")

	var cstats: Dictionary = CommandProcessor.get_city_combat_stats(state, ruleset, city)
	def_mods.append("City Defense %d (Pop %d)" % [int(cstats["defense"]), int(city["population"])])
	var enc_i: Dictionary = WorldSystems.get_city_encirclement_info(state, ruleset, city)
	if bool(enc_i.get("besieged", false)):
		def_mods.append("🔥 Encircled (-%d%% DEF, No Healing)" % int(enc_i.get("defense_penalty_pct", 20)))
	elif CommandProcessor.is_city_besieged(state, ruleset, city):
		def_mods.append("Besieged (No Healing)")
	if bool(enc_i.get("breached", false)):
		def_mods.append("💥 Walls Breached (-6 DEF)")

	var eff_atk: float = maxf(1.0, base_atk_weighted * maxf(0.2, 1.0 + float(atk_bonus_pct) / 100.0))
	var eff_def: float = maxf(4.0, float(cstats["defense"]))
	var ratio: float = eff_atk / eff_def

	var army_mass_mult: float = 1.0 + 0.12 * float(attackers.size() - 1)
	var army_suppr_mult: float = maxf(0.58, 1.0 - 0.14 * float(attackers.size() - 1))
	if attackers.size() > 1:
		atk_mods.append("+%d%% Coordinated Siege Mass (-%d%% Counter-Fire)" % [
			int(round((army_mass_mult - 1.0) * 100.0)),
			int(round((1.0 - army_suppr_mult) * 100.0)),
		])

	var dmg_to_city: int = clampi(int(round(38.0 * pow(ratio, 0.95) * army_mass_mult)), 8, int(cstats["max_hp"]))
	var dmg_to_atk: int = 0 if is_ranged else clampi(int(round(19.0 * pow(1.0 / maxf(0.25, ratio), 0.85) * army_suppr_mult)), 4, int(primary_atk["max_hp"]))
	var atk_stance: String = str(primary_atk.get("stance", "balanced"))
	var can_capture: bool = (not is_ranged) and (atk_stance != "skirmish") and (int(primary_atk["hp"]) - dmg_to_atk > 0)
	var hp_after: int = maxi(0, int(city["hp"]) - dmg_to_city)
	if (not can_capture) and hp_after <= 0:
		hp_after = 1

	var will_declare_war: bool = not state.are_at_war(atk_nid, city_nid)
	var breaks_truce: bool = will_declare_war and state.is_truce_active(atk_nid, city_nid)
	var attacker_ids_used: Array[String] = []
	for au: Dictionary in attackers:
		attacker_ids_used.append(str(au["id"]))

	return {
		"ok": true,
		"target_type": "city",
		"is_ranged": is_ranged,
		"attacker_power": snappedf(eff_atk, 0.1),
		"defender_power": snappedf(eff_def, 0.1),
		"atk_bonus_pct": atk_bonus_pct,
		"def_bonus_pct": 0,
		"attacker_modifiers": atk_mods,
		"defender_modifiers": def_mods,
		"dmg_to_defender": dmg_to_city,
		"dmg_to_attacker": dmg_to_atk,
		"defender_hp_before": int(city["hp"]),
		"defender_hp_after": hp_after,
		"attacker_hp_before": int(primary_atk["hp"]),
		"attacker_hp_after": maxi(0, int(primary_atk["hp"]) - dmg_to_atk),
		"defender_lethal": can_capture and (int(city["hp"]) - dmg_to_city <= 0),
		"attacker_lethal": int(primary_atk["hp"]) - dmg_to_atk <= 0,
		"primary_attacker_id": str(primary_atk["id"]),
		"primary_defender_id": "",
		"attacker_unit_ids": attacker_ids_used,
		"attacker_count": attackers.size(),
		"defender_count": 1,
		"has_combined_arms": has_combined_arms,
		"support_ranged_types": support_ranged_types,
		"target_city_id": city_id,
		"will_declare_war": will_declare_war,
		"breaks_truce": breaks_truce,
	}


static func _evaluate_named_combat_bonuses(
	state: GameState,
	ruleset: Ruleset,
	unit: Dictionary,
	ctx: Dictionary,
	mods_out: Array[String]
) -> int:
	## Breaks down combat bonuses by exact Promotion Name + stat, separate from unit/empire traits.
	var total_pct: int = 0
	for pr_v: Variant in unit.get("promotions", []):
		var pid: String = str(pr_v)
		var pdef: Dictionary = ruleset.get_promotion(pid)
		if pdef.is_empty():
			continue
		var pname: String = str(pdef.get("name", pid.capitalize()))
		var p_ab: Array = pdef.get("abilities", []) as Array
		var p_pct: int = AbilitiesDSL.evaluate_combat_bonus_pct(p_ab, ctx)
		if p_pct != 0:
			total_pct += p_pct
			mods_out.append("%s%d%% ★ %s" % ["+" if p_pct > 0 else "", p_pct, pname])
		else:
			for ab_v: Variant in p_ab:
				var ab_s: String = str(ab_v)
				if ab_s.begins_with("unit_stat_mod:strength:") or ab_s.begins_with("unit_stat_mod:ranged_strength:") or ab_s.begins_with("unit_stat_mod:max_hp:"):
					mods_out.append("★ %s (%s)" % [pname, str(pdef.get("description", ab_s))])
					break

	var non_promo_ab: Array = []
	var udef: Dictionary = ruleset.get_unit(str(unit.get("type_id", "")))
	non_promo_ab.append_array(udef.get("abilities", []))
	non_promo_ab.append_array(CommandProcessor.collect_nation_abilities(state, ruleset, str(unit.get("nation_id", ""))))
	var base_pct: int = AbilitiesDSL.evaluate_combat_bonus_pct(non_promo_ab, ctx)
	if base_pct != 0:
		total_pct += base_pct
		mods_out.append("%s%d%% Unit / Empire Traits" % ["+" if base_pct > 0 else "", base_pct])
	return total_pct
