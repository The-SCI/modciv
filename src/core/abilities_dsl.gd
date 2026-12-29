class_name AbilitiesDSL
extends RefCounted
## Safe, 100% declarative Trigger / Condition / Effect ("Uniques") DSL parser & evaluator.
## Supports ANY mod-defined yield, stat, terrain, feature, tag, or mechanic with zero arbitrary code execution.

const KNOWN_FLAGS: Array[String] = [
	"can_found_city",
	"can_build_improvements",
	"can_build_road",
	"ignore_terrain_cost",
	"ignore_zoc",
	"hit_and_run",
	"bridge_rivers",
	"can_embark",
	"hidden_nationality",
	"ocean_capable",
	"coastal_only",
	"deep_water",
	"coastal_water",
	"rough_terrain",
	"impassable",
	"road_speed",
	"heals_every_turn",
	"no_city_penalty",
	"siege_expert",
	"frontline_screen",
	"anti_cavalry",
	"move_after_attack",
	"unlock_auto_workers",
	"unlock_governors",
	"player_only",
	"infinite_charges",
]

const VALID_UNIT_STATS: Array[String] = [
	"strength",
	"ranged_strength",
	"moves",
	"max_hp",
	"sight",
	"range",
	"cargo_capacity",
	"cost",
]

const DEFAULT_FALLBACK_YIELDS: Array[String] = ["food", "production", "gold", "science", "culture"]


static var _shorthand_cache: Dictionary = {}


static func parse_ability(raw: Variant) -> Dictionary:
	if raw is String:
		var s: String = raw as String
		if _shorthand_cache.has(s):
			return _shorthand_cache[s] as Dictionary
		var parsed: Dictionary = _parse_shorthand(s.strip_edges())
		if _shorthand_cache.size() < 2048:
			_shorthand_cache[s] = parsed
		return parsed
	if raw is Dictionary:
		return _parse_structured(raw as Dictionary)
	return {
		"ok": false,
		"error": "Ability must be a String or Dictionary.",
	}


static func validate_ability(raw: Variant) -> Dictionary:
	var parsed: Dictionary = parse_ability(raw)
	if not parsed.get("ok", false):
		return {"ok": false, "error": str(parsed.get("error", "Invalid ability"))}
	return {"ok": true, "error": ""}


static func _is_valid_id(token: String) -> bool:
	if token.is_empty():
		return false
	for i: int in range(token.length()):
		var ch: String = token.substr(i, 1)
		var ok: bool = (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-"
		if not ok:
			return false
	return true


static func _parse_structured(obj: Dictionary) -> Dictionary:
	var kind: String = str(obj.get("kind", "")).strip_edges()
	if kind.is_empty():
		return {"ok": false, "error": "Structured ability missing 'kind'."}
	var trigger: String = str(obj.get("trigger", "passive")).strip_edges()
	var conditions: Array = []
	if obj.has("conditions") and obj["conditions"] is Array:
		conditions = (obj["conditions"] as Array).duplicate(true)
	var params: Dictionary = {}
	if obj.has("params") and obj["params"] is Dictionary:
		params = (obj["params"] as Dictionary).duplicate(true)
	return {
		"ok": true,
		"kind": kind,
		"trigger": trigger,
		"conditions": conditions,
		"params": params,
		"raw": obj,
	}


static func _parse_shorthand(text: String) -> Dictionary:
	if text.is_empty():
		return {"ok": false, "error": "Empty ability string."}

	if not text.contains(":"):
		if KNOWN_FLAGS.has(text):
			return {
				"ok": true,
				"kind": "flag",
				"trigger": "passive",
				"conditions": [],
				"params": {"flag": text},
				"raw": text,
			}
		return {"ok": false, "error": "Unknown flag ability '%s'." % text}

	var parts: PackedStringArray = text.split(":")
	var head: String = parts[0]

	match head:
		"combat_bonus":
			if parts.size() != 3:
				return {"ok": false, "error": "combat_bonus requires 3 colon parts: '%s'" % text}
			var pct_val: Variant = _parse_percent(parts[2])
			if pct_val == null:
				return {"ok": false, "error": "Invalid percent in combat_bonus: '%s'" % text}
			var cond: Dictionary = _parse_condition_token(parts[1])
			if not cond.get("ok", false):
				return {"ok": false, "error": "Invalid condition in combat_bonus: '%s'" % text}
			return {
				"ok": true,
				"kind": "combat_bonus",
				"trigger": "on_combat",
				"conditions": [cond["condition"]],
				"params": {"percent": int(pct_val)},
				"raw": text,
			}

		"yield_bonus":
			if parts.size() != 3:
				return {"ok": false, "error": "yield_bonus requires 3 colon parts: '%s'" % text}
			var cond: Dictionary = _parse_condition_token(parts[1])
			if not cond.get("ok", false):
				return {"ok": false, "error": "Invalid condition in yield_bonus: '%s'" % text}
			var yield_delta: Dictionary = _parse_yield_delta(parts[2])
			if not yield_delta.get("ok", false):
				return {"ok": false, "error": "Invalid yield delta in yield_bonus: '%s'" % text}
			return {
				"ok": true,
				"kind": "yield_bonus",
				"trigger": "tile_yield",
				"conditions": [cond["condition"]],
				"params": {
					"yield": yield_delta["yield"],
					"amount": yield_delta["amount"],
				},
				"raw": text,
			}

		"city_yield_modifier":
			if parts.size() != 3:
				return {"ok": false, "error": "city_yield_modifier requires 3 parts: '%s'" % text}
			var yield_name: String = parts[1]
			if not _is_valid_id(yield_name):
				return {"ok": false, "error": "Invalid yield id '%s' in '%s'" % [yield_name, text]}
			var pct: Variant = _parse_percent(parts[2])
			if pct == null:
				return {"ok": false, "error": "Invalid percent in city_yield_modifier: '%s'" % text}
			return {
				"ok": true,
				"kind": "city_yield_modifier",
				"trigger": "city_yield",
				"conditions": [],
				"params": {"yield": yield_name, "percent": int(pct)},
				"raw": text,
			}

		"yield_per_pop":
			# yield_per_pop:<yield>:+<N>
			if parts.size() != 3 or not _is_valid_id(parts[1]) or not parts[2].is_valid_int():
				return {"ok": false, "error": "yield_per_pop format is yield_per_pop:<yield>:+<N>: '%s'" % text}
			return {
				"ok": true,
				"kind": "yield_per_pop",
				"trigger": "city_yield",
				"conditions": [],
				"params": {"yield": parts[1], "amount": int(parts[2])},
				"raw": text,
			}

		"unit_stat_mod":
			# unit_stat_mod:<stat>:+<N> OR unit_stat_mod:<stat>:+<N>% OR unit_stat_mod:tag=<tag>:<stat>:+<N>%
			if parts.size() == 3:
				return _parse_unit_stat_mod("", parts[1], parts[2], text)
			if parts.size() == 4 and parts[1].begins_with("tag="):
				return _parse_unit_stat_mod(parts[1].substr(4), parts[2], parts[3], text)
			return {"ok": false, "error": "Invalid unit_stat_mod format: '%s'" % text}

		"city_defense":
			if parts.size() != 2 or not parts[1].is_valid_int():
				return {"ok": false, "error": "Invalid city_defense syntax: '%s'" % text}
			return {
				"ok": true,
				"kind": "city_defense",
				"trigger": "city_combat",
				"conditions": [],
				"params": {"amount": int(parts[1])},
				"raw": text,
			}

		"city_hp":
			if parts.size() != 2 or not parts[1].is_valid_int():
				return {"ok": false, "error": "Invalid city_hp syntax: '%s'" % text}
			return {
				"ok": true,
				"kind": "city_hp",
				"trigger": "city_combat",
				"conditions": [],
				"params": {"amount": int(parts[1])},
				"raw": text,
			}

		"city_ranged":
			if parts.size() != 2 or not parts[1].is_valid_int():
				return {"ok": false, "error": "Invalid city_ranged syntax: '%s'" % text}
			return {
				"ok": true,
				"kind": "city_ranged",
				"trigger": "city_combat",
				"conditions": [],
				"params": {"amount": int(parts[1])},
				"raw": text,
			}

		"city_attack_range":
			if parts.size() != 2 or not parts[1].is_valid_int():
				return {"ok": false, "error": "Invalid city_attack_range syntax: '%s'" % text}
			return {
				"ok": true,
				"kind": "city_attack_range",
				"trigger": "city_combat",
				"conditions": [],
				"params": {"amount": int(parts[1])},
				"raw": text,
			}

		"city_attacks_per_turn":
			if parts.size() != 2 or not parts[1].is_valid_int():
				return {"ok": false, "error": "Invalid city_attacks_per_turn syntax: '%s'" % text}
			return {
				"ok": true,
				"kind": "city_attacks_per_turn",
				"trigger": "city_combat",
				"conditions": [],
				"params": {"amount": int(parts[1])},
				"raw": text,
			}

		"city_bombard_splash":
			if parts.size() != 2:
				return {"ok": false, "error": "Invalid city_bombard_splash syntax: '%s'" % text}
			var sp_pct: Variant = _parse_percent(parts[1])
			if sp_pct == null:
				return {"ok": false, "error": "Invalid percent in city_bombard_splash: '%s'" % text}
			return {
				"ok": true,
				"kind": "city_bombard_splash",
				"trigger": "city_combat",
				"conditions": [],
				"params": {"percent": int(sp_pct)},
				"raw": text,
			}

		"build_cost_mod":
			# build_cost_mod:<unit|building|all>:-<N>%
			if parts.size() != 3 or not (parts[1] in ["unit", "building", "all"]):
				return {"ok": false, "error": "build_cost_mod format is build_cost_mod:<unit|building|all>:-N%%: '%s'" % text}
			var pct: Variant = _parse_percent(parts[2])
			if pct == null:
				return {"ok": false, "error": "Invalid percent in build_cost_mod: '%s'" % text}
			return {
				"ok": true,
				"kind": "build_cost_mod",
				"trigger": "city_production",
				"conditions": [],
				"params": {"category": parts[1], "percent": int(pct)},
				"raw": text,
			}

		"allow_settle_terrain":
			if parts.size() != 2 or not _is_valid_id(parts[1]):
				return {"ok": false, "error": "Invalid allow_settle_terrain: '%s'" % text}
			return {
				"ok": true,
				"kind": "allow_settle_terrain",
				"trigger": "found_city",
				"conditions": [],
				"params": {"terrain": parts[1]},
				"raw": text,
			}

		"terrain_passable":
			if parts.size() != 2 or not _is_valid_id(parts[1]):
				return {"ok": false, "error": "Invalid terrain_passable: '%s'" % text}
			return {
				"ok": true,
				"kind": "terrain_passable",
				"trigger": "movement",
				"conditions": [],
				"params": {"terrain": parts[1]},
				"raw": text,
			}

		"good_conversion":
			if parts.size() != 4 or not parts[1].contains("->"):
				return {"ok": false, "error": "good_conversion format is good_conversion:in->out:in_qty:out_qty: '%s'" % text}
			var pair: PackedStringArray = parts[1].split("->")
			if pair.size() != 2 or not _is_valid_id(pair[0]) or not _is_valid_id(pair[1]):
				return {"ok": false, "error": "Invalid goods pair in '%s'" % text}
			if not parts[2].is_valid_int() or not parts[3].is_valid_int():
				return {"ok": false, "error": "Invalid quantities in '%s'" % text}
			return {
				"ok": true,
				"kind": "good_conversion",
				"trigger": "on_city_turn",
				"conditions": [],
				"params": {
					"input_good": pair[0],
					"output_good": pair[1],
					"input_amount": maxi(1, int(parts[2])),
					"output_amount": maxi(1, int(parts[3])),
				},
				"raw": text,
			}

		"on_win":
			if parts.size() == 2 and parts[1] == "steal_cargo":
				return {
					"ok": true,
					"kind": "on_win",
					"trigger": "on_combat_win",
					"conditions": [],
					"params": {"effect": "steal_cargo"},
					"raw": text,
				}
			if parts.size() == 3 and _is_valid_id(parts[1]) and parts[2].is_valid_int():
				# Supports on_win:gold:+15 OR any custom yield like on_win:credits:+20 or on_win:mana:+10
				return {
					"ok": true,
					"kind": "on_win",
					"trigger": "on_combat_win",
					"conditions": [],
					"params": {"effect": "yield", "yield": parts[1], "amount": int(parts[2])},
					"raw": text,
				}
			return {"ok": false, "error": "Unknown on_win effect: '%s'" % text}

		"on_turn_start":
			if parts.size() == 3 and parts[1] == "heal" and parts[2].is_valid_int():
				return {
					"ok": true,
					"kind": "on_turn_start",
					"trigger": "on_turn_start",
					"conditions": [],
					"params": {"effect": "heal", "amount": int(parts[2])},
					"raw": text,
				}
			return {"ok": false, "error": "Unknown on_turn_start effect: '%s'" % text}

		"new_unit_xp":
			if parts.size() == 2 and parts[1].is_valid_int():
				return {
					"ok": true,
					"kind": "new_unit_xp",
					"trigger": "on_unit_trained",
					"conditions": [],
					"params": {"amount": int(parts[1])},
					"raw": text,
				}
			return {"ok": false, "error": "Invalid new_unit_xp value: '%s'" % text}

		"unlock_mechanic":
			if parts.size() == 2 and _is_valid_id(parts[1]):
				return {
					"ok": true,
					"kind": "unlock_mechanic",
					"trigger": "passive",
					"conditions": [],
					"params": {"mechanic": parts[1]},
					"raw": text,
				}
			return {"ok": false, "error": "Invalid unlock_mechanic syntax: '%s'" % text}

		"army_capacity":
			if parts.size() == 2 and parts[1].is_valid_int():
				return {
					"ok": true,
					"kind": "army_capacity",
					"trigger": "passive",
					"conditions": [],
					"params": {"amount": int(parts[1])},
					"raw": text,
				}
			return {"ok": false, "error": "Invalid army_capacity value: '%s'" % text}

		"builder_charges":
			if parts.size() == 2 and parts[1].is_valid_int():
				return {
					"ok": true,
					"kind": "builder_charges",
					"trigger": "on_unit_trained",
					"conditions": [],
					"params": {"amount": int(parts[1])},
					"raw": text,
				}
			return {"ok": false, "error": "Invalid builder_charges value: '%s'" % text}

		"trade_route_cap":
			if parts.size() == 2 and parts[1].is_valid_int():
				return {
					"ok": true,
					"kind": "trade_route_cap",
					"trigger": "passive",
					"conditions": [],
					"params": {"amount": int(parts[1])},
					"raw": text,
				}
			return {"ok": false, "error": "Invalid trade_route_cap value: '%s'" % text}

		"attacks_per_turn":
			if parts.size() == 2 and parts[1].is_valid_int():
				return {
					"ok": true,
					"kind": "attacks_per_turn",
					"trigger": "on_combat",
					"conditions": [],
					"params": {"amount": int(parts[1])},
					"raw": text,
				}
			return {"ok": false, "error": "Invalid attacks_per_turn value: '%s'" % text}

		"adjacent_heal":
			if parts.size() == 2 and parts[1].is_valid_int():
				return {
					"ok": true,
					"kind": "adjacent_heal",
					"trigger": "on_turn_start",
					"conditions": [],
					"params": {"amount": int(parts[1])},
					"raw": text,
				}
			return {"ok": false, "error": "Invalid adjacent_heal value: '%s'" % text}

		"flanking_bonus":
			if parts.size() == 2:
				var fpct: Variant = _parse_percent(parts[1])
				if fpct != null:
					return {
						"ok": true,
						"kind": "flanking_bonus",
						"trigger": "on_combat",
						"conditions": [],
						"params": {"percent": int(fpct)},
						"raw": text,
					}
			return {"ok": false, "error": "Invalid flanking_bonus percent: '%s'" % text}

		"city_stability":
			if parts.size() == 2 and parts[1].is_valid_int():
				return {
					"ok": true,
					"kind": "city_stability",
					"trigger": "city_yield",
					"conditions": [],
					"params": {"amount": int(parts[1])},
					"raw": text,
				}
			return {"ok": false, "error": "Invalid city_stability value: '%s'" % text}

		_:
			return {"ok": false, "error": "Unknown ability prefix '%s' in '%s'" % [head, text]}


static func _parse_unit_stat_mod(tag_filter: String, stat_name: String, value_token: String, raw_text: String) -> Dictionary:
	if not VALID_UNIT_STATS.has(stat_name):
		return {"ok": false, "error": "Unknown unit stat '%s' in '%s'" % [stat_name, raw_text]}
	var pct: Variant = _parse_percent(value_token)
	var is_pct: bool = pct != null
	var amt: int = 0
	if is_pct:
		amt = int(pct)
	elif value_token.is_valid_int():
		amt = int(value_token)
	else:
		return {"ok": false, "error": "Invalid numeric modifier '%s' in '%s'" % [value_token, raw_text]}
	var conds: Array = []
	if not tag_filter.is_empty():
		conds.append({"type": "unit_tag", "value": tag_filter})
	return {
		"ok": true,
		"kind": "unit_stat_mod",
		"trigger": "unit_stats",
		"conditions": conds,
		"params": {"stat": stat_name, "amount": amt, "is_percent": is_pct},
		"raw": raw_text,
	}


static func _parse_percent(token: String) -> Variant:
	var cleaned: String = token.strip_edges()
	if not cleaned.ends_with("%"):
		return null
	var num_str: String = cleaned.substr(0, cleaned.length() - 1)
	if not num_str.is_valid_int():
		return null
	return int(num_str)


static func _parse_condition_token(token: String) -> Dictionary:
	if token == "attacking":
		return {"ok": true, "condition": {"type": "is_attacking", "value": true}}
	if token == "defending":
		return {"ok": true, "condition": {"type": "is_defending", "value": true}}
	if token == "vs_city":
		return {"ok": true, "condition": {"type": "vs_city", "value": true}}
	if token == "always":
		return {"ok": true, "condition": {"type": "always", "value": true}}
	if token.contains("="):
		var kv: PackedStringArray = token.split("=", true, 1)
		var cond_type: String = kv[0]
		var cond_val: String = kv[1]
		if cond_type in ["vs_tag", "vs_domain", "on_terrain", "on_feature", "on_resource", "unit_tag", "species"] and not cond_val.is_empty():
			return {"ok": true, "condition": {"type": cond_type, "value": cond_val}}
	return {"ok": false}


static func _parse_yield_delta(token: String) -> Dictionary:
	var idx: int = token.find("_")
	if idx <= 0:
		return {"ok": false}
	var amt_str: String = token.substr(0, idx)
	var yield_name: String = token.substr(idx + 1)
	if not amt_str.is_valid_int() or not _is_valid_id(yield_name):
		return {"ok": false}
	return {"ok": true, "amount": int(amt_str), "yield": yield_name}


static func _conditions_match(conditions: Array, context: Dictionary) -> bool:
	for cond_var: Variant in conditions:
		if not (cond_var is Dictionary):
			continue
		var cond: Dictionary = cond_var as Dictionary
		var ctype: String = str(cond.get("type", ""))
		var expected: Variant = cond.get("value")
		match ctype:
			"always":
				continue
			"is_attacking":
				if bool(context.get("is_attacking", false)) != bool(expected):
					return false
			"is_defending":
				if bool(context.get("is_defending", false)) != bool(expected):
					return false
			"vs_city":
				if bool(context.get("vs_city", false)) != bool(expected):
					return false
			"vs_tag":
				var target_tags: Array = context.get("target_tags", [])
				if not target_tags.has(str(expected)):
					return false
			"unit_tag":
				var self_tags: Array = context.get("unit_tags", [])
				if not self_tags.has(str(expected)):
					return false
			"vs_domain":
				if str(context.get("target_domain", "")) != str(expected):
					return false
			"on_terrain":
				if str(context.get("terrain", "")) != str(expected):
					return false
			"on_feature":
				if str(context.get("feature", "")) != str(expected):
					return false
			"on_resource":
				if str(context.get("resource", "")) != str(expected):
					return false
			"species":
				if str(context.get("species", "")) != str(expected):
					return false
			_:
				return false
	return true


static func has_flag(abilities: Array, flag_name: String) -> bool:
	for raw: Variant in abilities:
		if raw is String:
			if (raw as String) == flag_name:
				return true
			if not (raw as String).contains(":") and (raw as String).strip_edges() == flag_name:
				return true
			continue
		var spec: Dictionary = parse_ability(raw)
		if spec.get("ok", false) and spec.get("kind") == "flag":
			if str(spec.get("params", {}).get("flag", "")) == flag_name:
				return true
	return false


static func evaluate_combat_bonus_pct(abilities: Array, context: Dictionary) -> int:
	var total_pct: int = 0
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if not spec.get("ok", false) or spec.get("kind") != "combat_bonus":
			continue
		if _conditions_match(spec.get("conditions", []), context):
			total_pct += int(spec.get("params", {}).get("percent", 0))
	return total_pct


static func evaluate_tile_yield_bonus(abilities: Array, terrain_id: String, feature_id: String, resource_id: String = "", yield_ids: Array[String] = []) -> Dictionary:
	var bonus: Dictionary = _zero_yields(yield_ids)
	var ctx: Dictionary = {"terrain": terrain_id, "feature": feature_id, "resource": resource_id}
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if not spec.get("ok", false) or spec.get("kind") != "yield_bonus":
			continue
		if _conditions_match(spec.get("conditions", []), ctx):
			var params: Dictionary = spec.get("params", {})
			var yname: String = str(params.get("yield", ""))
			if not yname.is_empty():
				bonus[yname] = int(bonus.get(yname, 0)) + int(params.get("amount", 0))
	return bonus


static func filter_parsed_by_kind(abilities: Array, target_kind: String) -> Array[Dictionary]:
	## Pre-parses and filters an ability list once before tight per-tile or per-unit loops.
	var out: Array[Dictionary] = []
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if bool(spec.get("ok", false)) and str(spec.get("kind", "")) == target_kind:
			out.append(spec)
	return out


static func add_tile_yield_bonus_from_specs(
	out: Dictionary,
	yield_specs: Array[Dictionary],
	terrain_id: String,
	feature_id: String,
	resource_id: String
) -> void:
	## Zero-allocation fast path adding pre-filtered yield_bonus specs directly into out.
	if yield_specs.is_empty():
		return
	var ctx: Dictionary = {"terrain": terrain_id, "feature": feature_id, "resource": resource_id}
	for spec: Dictionary in yield_specs:
		if _conditions_match(spec.get("conditions", []), ctx):
			var params: Dictionary = spec.get("params", {}) as Dictionary
			var yname: String = str(params.get("yield", ""))
			if not yname.is_empty():
				out[yname] = int(out.get(yname, 0)) + int(params.get("amount", 0))


static func evaluate_city_yield_modifiers(abilities: Array, yield_ids: Array[String] = []) -> Dictionary:
	var mods: Dictionary = _zero_yields(yield_ids)
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if not spec.get("ok", false) or spec.get("kind") != "city_yield_modifier":
			continue
		var params: Dictionary = spec.get("params", {})
		var yname: String = str(params.get("yield", ""))
		if not yname.is_empty():
			mods[yname] = int(mods.get(yname, 0)) + int(params.get("percent", 0))
	return mods


static func evaluate_yield_per_pop(abilities: Array, population: int, yield_ids: Array[String] = []) -> Dictionary:
	var out: Dictionary = _zero_yields(yield_ids)
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if not spec.get("ok", false) or spec.get("kind") != "yield_per_pop":
			continue
		var params: Dictionary = spec.get("params", {})
		var yname: String = str(params.get("yield", ""))
		if not yname.is_empty():
			out[yname] = int(out.get(yname, 0)) + int(params.get("amount", 0)) * population
	return out


static func evaluate_unit_stat(abilities: Array, stat_name: String, base_value: float, unit_tags: Array = []) -> float:
	var flat_add: float = 0.0
	var pct_add: float = 0.0
	var ctx: Dictionary = {"unit_tags": unit_tags}
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if not spec.get("ok", false) or spec.get("kind") != "unit_stat_mod":
			continue
		var params: Dictionary = spec.get("params", {})
		if str(params.get("stat", "")) != stat_name:
			continue
		if not _conditions_match(spec.get("conditions", []), ctx):
			continue
		if bool(params.get("is_percent", false)):
			pct_add += float(params.get("amount", 0))
		else:
			flat_add += float(params.get("amount", 0))
	return (base_value + flat_add) * maxf(0.1, 1.0 + pct_add / 100.0)


static func evaluate_city_combat_bonuses(abilities: Array) -> Dictionary:
	var out: Dictionary = {"defense": 0, "hp": 0, "ranged": 0, "attack_range": 0, "attacks_per_turn": 0, "splash_pct": 0}
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if not spec.get("ok", false):
			continue
		var kind: String = str(spec.get("kind", ""))
		var params: Dictionary = spec.get("params", {}) as Dictionary
		var amt: int = int(params.get("amount", 0))
		if kind == "city_defense":
			out["defense"] = int(out["defense"]) + amt
		elif kind == "city_hp":
			out["hp"] = int(out["hp"]) + amt
		elif kind == "city_ranged":
			out["ranged"] = int(out["ranged"]) + amt
		elif kind == "city_attack_range":
			out["attack_range"] = int(out["attack_range"]) + amt
		elif kind == "city_attacks_per_turn":
			out["attacks_per_turn"] = int(out["attacks_per_turn"]) + amt
		elif kind == "city_bombard_splash":
			out["splash_pct"] = maxi(int(out["splash_pct"]), int(params.get("percent", 0)))
	return out


static func evaluate_build_cost_pct(abilities: Array, category: String) -> int:
	var total_pct: int = 0
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if not spec.get("ok", false) or spec.get("kind") != "build_cost_mod":
			continue
		var params: Dictionary = spec.get("params", {})
		var cat: String = str(params.get("category", "all"))
		if cat == "all" or cat == category:
			total_pct += int(params.get("percent", 0))
	return total_pct


static func get_allowed_settle_terrains(abilities: Array) -> Array[String]:
	var out: Array[String] = []
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if spec.get("ok", false) and spec.get("kind") == "allow_settle_terrain":
			var t: String = str(spec.get("params", {}).get("terrain", ""))
			if not t.is_empty() and not out.has(t):
				out.append(t)
	return out


static func get_passable_terrain_overrides(abilities: Array) -> Array[String]:
	var out: Array[String] = []
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if spec.get("ok", false) and spec.get("kind") == "terrain_passable":
			var t: String = str(spec.get("params", {}).get("terrain", ""))
			if not t.is_empty() and not out.has(t):
				out.append(t)
	return out


static func get_good_conversions(abilities: Array) -> Array[Dictionary]:
	var conversions: Array[Dictionary] = []
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if spec.get("ok", false) and spec.get("kind") == "good_conversion":
			conversions.append((spec.get("params", {}) as Dictionary).duplicate(true))
	return conversions


static func evaluate_on_win_effects(abilities: Array) -> Dictionary:
	var effects: Dictionary = {"steal_cargo": false, "yields": {}, "gold": 0}
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if not spec.get("ok", false) or spec.get("kind") != "on_win":
			continue
		var params: Dictionary = spec.get("params", {})
		var eff: String = str(params.get("effect", ""))
		if eff == "steal_cargo":
			effects["steal_cargo"] = true
		elif eff == "yield":
			var y: String = str(params.get("yield", "gold"))
			var amt: int = int(params.get("amount", 0))
			var ydict: Dictionary = effects["yields"] as Dictionary
			ydict[y] = int(ydict.get(y, 0)) + amt
			if y == "gold":
				effects["gold"] = int(effects["gold"]) + amt
	return effects


static func get_turn_start_heal_bonus(abilities: Array) -> int:
	var heal: int = 0
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if not spec.get("ok", false) or spec.get("kind") != "on_turn_start":
			continue
		var params: Dictionary = spec.get("params", {})
		if str(params.get("effect", "")) == "heal":
			heal += int(params.get("amount", 0))
	return heal


static func get_new_unit_xp_bonus(abilities: Array) -> int:
	var xp: int = 0
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if spec.get("ok", false) and spec.get("kind") == "new_unit_xp":
			xp += int(spec.get("params", {}).get("amount", 0))
	return xp


static func get_unlocked_mechanics(abilities: Array) -> Array[String]:
	var out: Array[String] = []
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if spec.get("ok", false) and spec.get("kind") == "unlock_mechanic":
			var mech: String = str(spec.get("params", {}).get("mechanic", ""))
			if not mech.is_empty() and not out.has(mech):
				out.append(mech)
	return out


static func get_army_capacity_bonus(abilities: Array) -> int:
	var bonus: int = 0
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if spec.get("ok", false) and spec.get("kind") == "army_capacity":
			bonus += int(spec.get("params", {}).get("amount", 0))
	return bonus


static func get_builder_charges_bonus(abilities: Array) -> int:
	var bonus: int = 0
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if spec.get("ok", false) and spec.get("kind") == "builder_charges":
			bonus += int(spec.get("params", {}).get("amount", 0))
	return bonus


static func get_trade_route_cap_bonus(abilities: Array) -> int:
	var bonus: int = 0
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if spec.get("ok", false) and spec.get("kind") == "trade_route_cap":
			bonus += int(spec.get("params", {}).get("amount", 0))
	return bonus


static func get_attacks_per_turn_bonus(abilities: Array) -> int:
	var bonus: int = 0
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if spec.get("ok", false) and spec.get("kind") == "attacks_per_turn":
			bonus += int(spec.get("params", {}).get("amount", 0))
	return bonus


static func get_adjacent_heal_bonus(abilities: Array) -> int:
	var bonus: int = 0
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if spec.get("ok", false) and spec.get("kind") == "adjacent_heal":
			bonus += int(spec.get("params", {}).get("amount", 0))
	return bonus


static func get_flanking_bonus_mod(abilities: Array) -> int:
	var pct: int = 0
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if spec.get("ok", false) and spec.get("kind") == "flanking_bonus":
			pct += int(spec.get("params", {}).get("percent", 0))
	return pct


static func get_city_stability_bonus(abilities: Array) -> int:
	var bonus: int = 0
	for raw: Variant in abilities:
		var spec: Dictionary = parse_ability(raw)
		if spec.get("ok", false) and spec.get("kind") == "city_stability":
			bonus += int(spec.get("params", {}).get("amount", 0))
	return bonus


static func _zero_yields(yield_ids: Array[String]) -> Dictionary:
	var out: Dictionary = {}
	var ids: Array[String] = yield_ids if not yield_ids.is_empty() else DEFAULT_FALLBACK_YIELDS
	for y: String in ids:
		out[y] = 0
	return out
