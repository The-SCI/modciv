class_name Ruleset
extends RefCounted
## Compiled, 100% data-driven ruleset assembled by layering active mods.
## Supports complete Total Conversions and granular arithmetic/array patching
## across yields, species, terrains, features, resources, goods, improvements,
## units, buildings, city types, promotions, policies, technologies, eras,
## nations, victories, map generation, and UI themes.

const CONTENT_COLLECTIONS: Array[String] = [
	"yields",
	"eras",
	"terrains",
	"features",
	"resources",
	"goods",
	"improvements",
	"units",
	"buildings",
	"city_types",
	"promotions",
	"policies",
	"technologies",
	"species",
	"nations",
	"victories",
	"dilemmas",
	"city_states",
]

var loaded_mods: Array[Dictionary] = []
var config: Dictionary = {}
var map_gen: Dictionary = {}
var theme: Dictionary = {}

var yields: Dictionary = {}
var eras: Dictionary = {}
var terrains: Dictionary = {}
var features: Dictionary = {}
var resources: Dictionary = {}
var goods: Dictionary = {}
var improvements: Dictionary = {}
var units: Dictionary = {}
var buildings: Dictionary = {}
var city_types: Dictionary = {}
var promotions: Dictionary = {}
var policies: Dictionary = {}
var technologies: Dictionary = {}
var species: Dictionary = {}
var nations: Dictionary = {}
var victories: Dictionary = {}
var dilemmas: Dictionary = {}
var city_states: Dictionary = {}

var strings: Dictionary = {}
var asset_overrides: Dictionary = {}


func get_collection(collection_name: String) -> Dictionary:
	match collection_name:
		"yields": return yields
		"eras": return eras
		"terrains": return terrains
		"features": return features
		"resources": return resources
		"goods": return goods
		"improvements": return improvements
		"units": return units
		"buildings": return buildings
		"city_types": return city_types
		"promotions": return promotions
		"policies": return policies
		"technologies": return technologies
		"species": return species
		"nations": return nations
		"victories": return victories
		"dilemmas": return dilemmas
		"city_states": return city_states
		_: return {}


func clear_all() -> void:
	loaded_mods.clear()
	config.clear()
	map_gen.clear()
	theme.clear()
	yields.clear()
	eras.clear()
	terrains.clear()
	features.clear()
	resources.clear()
	goods.clear()
	improvements.clear()
	units.clear()
	buildings.clear()
	city_types.clear()
	promotions.clear()
	policies.clear()
	technologies.clear()
	species.clear()
	nations.clear()
	victories.clear()
	dilemmas.clear()
	city_states.clear()
	strings.clear()
	asset_overrides.clear()


func merge_collection(collection_name: String, payload: Variant) -> void:
	var target: Dictionary = get_collection(collection_name)
	var items: Array = []
	var removals: Array = []
	var clear_first: bool = false

	if payload is Array:
		items = payload as Array
	elif payload is Dictionary:
		var dict_payload: Dictionary = payload as Dictionary
		clear_first = bool(dict_payload.get("replace_all", false))
		if dict_payload.has("items") and dict_payload["items"] is Array:
			items = dict_payload["items"] as Array
		if dict_payload.has("remove") and dict_payload["remove"] is Array:
			removals = dict_payload["remove"] as Array

	if clear_first:
		target.clear()

	for rem_id: Variant in removals:
		target.erase(str(rem_id))

	for entry_var: Variant in items:
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = (entry_var as Dictionary).duplicate(true)
		var id: String = str(entry.get("id", "")).strip_edges()
		if id.is_empty():
			continue
		var replace_wholly: bool = bool(entry.get("_replace", false))
		entry.erase("_replace")
		if target.has(id) and not replace_wholly:
			target[id] = deep_merge(target[id] as Dictionary, entry)
		else:
			# Strip patch operator wrappers when creating fresh items
			target[id] = deep_merge({}, entry)


func merge_config(patch: Dictionary) -> void:
	config = deep_merge(config, patch)


func merge_map_gen(patch: Dictionary) -> void:
	if bool(patch.get("_replace", false)):
		var clean: Dictionary = patch.duplicate(true)
		clean.erase("_replace")
		map_gen = clean
	else:
		map_gen = deep_merge(map_gen, patch)


func merge_theme(patch: Dictionary) -> void:
	if bool(patch.get("_replace", false)):
		var clean: Dictionary = patch.duplicate(true)
		clean.erase("_replace")
		theme = clean
	else:
		theme = deep_merge(theme, patch)


func merge_strings(patch: Dictionary) -> void:
	for k: Variant in patch.keys():
		strings[str(k)] = str(patch[k])


static func deep_merge(base: Dictionary, patch: Dictionary) -> Dictionary:
	## Deep-merges Dictionaries with support for overhaul patch operators:
	## - Numeric ops: {"_add": 5}, {"_mul": 1.5}, {"_min": 1}, {"_max": 100}
	## - Array ops: {"_append": [...]}, {"_remove_items": [...]}
	var out: Dictionary = base.duplicate(true)
	for key: Variant in patch.keys():
		var val: Variant = patch[key]
		if val is Dictionary:
			var vdict: Dictionary = val as Dictionary
			if _is_patch_operator(vdict):
				out[key] = _apply_patch_operator(out.get(key, null), vdict)
			elif out.has(key) and out[key] is Dictionary:
				out[key] = deep_merge(out[key] as Dictionary, vdict)
			else:
				out[key] = vdict.duplicate(true)
		else:
			out[key] = val.duplicate(true) if val is Array else val
	return out


static func _is_patch_operator(d: Dictionary) -> bool:
	return d.has("_add") or d.has("_mul") or d.has("_append") or d.has("_remove_items") or d.has("_set")


static func _apply_patch_operator(existing: Variant, op: Dictionary) -> Variant:
	if op.has("_set"):
		return op["_set"]
	if op.has("_append") or op.has("_remove_items"):
		var arr: Array = (existing as Array).duplicate(true) if existing is Array else []
		if op.has("_remove_items") and op["_remove_items"] is Array:
			for rem: Variant in op["_remove_items"]:
				arr.erase(rem)
		if op.has("_append") and op["_append"] is Array:
			for add_item: Variant in op["_append"]:
				if not arr.has(add_item):
					arr.append(add_item)
		return arr

	var num: float = float(existing) if (existing is int or existing is float) else 0.0
	var was_int: bool = existing is int
	if op.has("_mul"):
		num *= float(op["_mul"])
	if op.has("_add"):
		num += float(op["_add"])
	if op.has("_min"):
		num = maxf(num, float(op["_min"]))
	if op.has("_max"):
		num = minf(num, float(op["_max"]))
	if was_int:
		return int(round(num))
	return num


# --- Dynamic Yield & Terminology Accessors ---

func get_yield_ids() -> Array[String]:
	if yields.is_empty():
		return AbilitiesDSL.DEFAULT_FALLBACK_YIELDS.duplicate()
	var arr: Array[Dictionary] = []
	for y_var: Variant in yields.values():
		arr.append(y_var as Dictionary)
	arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("order", 99)) < int(b.get("order", 99))
	)
	var out: Array[String] = []
	for y: Dictionary in arr:
		out.append(str(y["id"]))
	return out


func make_zero_yields() -> Dictionary:
	var out: Dictionary = {}
	for yid: String in get_yield_ids():
		out[yid] = 0
	return out


func get_yield(id: String) -> Dictionary:
	return yields.get(id, {}) as Dictionary


func get_yield_id_for_role(role: String, fallback: String) -> String:
	for yid_var: Variant in yields.keys():
		var yid: String = str(yid_var)
		if str((yields[yid] as Dictionary).get("role", "")) == role:
			return yid
	return fallback


func get_yield_short(yield_id: String) -> String:
	var y: Dictionary = get_yield(yield_id)
	return str(y.get("short_name", yield_id.substr(0, 3).capitalize()))


func get_yield_name(yield_id: String) -> String:
	var y: Dictionary = get_yield(yield_id)
	return str(y.get("name", yield_id.capitalize()))


func get_term(key: String, fallback: String) -> String:
	var terms: Dictionary = theme.get("terms", {}) as Dictionary
	if terms.has(key):
		return str(terms[key])
	return fallback


func get_theme_color(key: String, fallback: Color) -> Color:
	var colors: Dictionary = theme.get("colors", {}) as Dictionary
	if colors.has(key):
		return Color.from_string(str(colors[key]), fallback)
	return fallback


# --- Collection Accessors ---

func get_terrain(id: String) -> Dictionary:
	return terrains.get(id, {}) as Dictionary


func get_feature(id: String) -> Dictionary:
	return features.get(id, {}) as Dictionary


func get_resource(id: String) -> Dictionary:
	return resources.get(id, {}) as Dictionary


func get_good(id: String) -> Dictionary:
	return goods.get(id, {}) as Dictionary


func get_improvement(id: String) -> Dictionary:
	return improvements.get(id, {}) as Dictionary


func get_unit(id: String) -> Dictionary:
	return units.get(id, {}) as Dictionary


func is_unit_unique(unit_id: String) -> bool:
	var udef: Dictionary = get_unit(unit_id)
	var nids: Array = udef.get("nation_ids", []) as Array
	return not nids.is_empty()


func resolve_unit_for_nation(base_unit_id: String, nation_id: String) -> String:
	## If nation_id has a unique unit that replaces base_unit_id, return its ID; otherwise return base_unit_id.
	if base_unit_id.is_empty() or nation_id.is_empty():
		return base_unit_id
	for uid_v: Variant in units.keys():
		var uid: String = str(uid_v)
		var udef: Dictionary = units[uid] as Dictionary
		if str(udef.get("replaces_unit", "")) == base_unit_id:
			var nids: Array = udef.get("nation_ids", []) as Array
			if nids.has(nation_id):
				return uid
	return base_unit_id


func is_unit_available_to_nation(unit_id: String, nation_id: String) -> bool:
	var udef: Dictionary = get_unit(unit_id)
	if udef.is_empty():
		return false
	var nids: Array = udef.get("nation_ids", []) as Array
	if not nids.is_empty():
		return not nation_id.is_empty() and nids.has(nation_id)
	# Generic unit: hidden if this nation has a unique unit replacing it!
	if not nation_id.is_empty():
		var resolved: String = resolve_unit_for_nation(unit_id, nation_id)
		if resolved != unit_id:
			return false
	return true


func get_nation_unique_units(nation_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if nation_id.is_empty():
		return out
	for uid_v: Variant in units.keys():
		var udef: Dictionary = units[str(uid_v)] as Dictionary
		var nids: Array = udef.get("nation_ids", []) as Array
		if nids.has(nation_id):
			out.append(udef)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("cost", 0)) < int(b.get("cost", 0))
	)
	return out


func get_building(id: String) -> Dictionary:
	return buildings.get(id, {}) as Dictionary


func is_building_available_to_nation(building_id: String, nation_id: String) -> bool:
	var bdef: Dictionary = get_building(building_id)
	if bdef.is_empty():
		return false
	var nids: Array = bdef.get("nation_ids", []) as Array
	if not nids.is_empty():
		return not nation_id.is_empty() and nids.has(nation_id)
	if not nation_id.is_empty():
		for bid_v: Variant in buildings.keys():
			var ob: Dictionary = buildings[str(bid_v)] as Dictionary
			if str(ob.get("replaces_building", "")) == building_id and (ob.get("nation_ids", []) as Array).has(nation_id):
				return false
	return true


func get_city_type(id: String) -> Dictionary:
	if city_types.has(id):
		return city_types[id] as Dictionary
	if not city_types.is_empty():
		return city_types.values()[0] as Dictionary
	return {
		"id": "default_city",
		"name": "City",
		"max_hp": 150,
		"base_defense": 10,
		"defense_per_pop": 1,
		"ranged_strength": 10,
		"attack_range": 2,
		"border_radius": 1,
		"max_work_radius": 2,
		"min_distance": 3,
		"base_yields": {},
		"abilities": [],
	}


func get_default_city_type_id(species_def: Dictionary = {}) -> String:
	var sp_ct: String = str(species_def.get("default_city_type_id", ""))
	if not sp_ct.is_empty() and city_types.has(sp_ct):
		return sp_ct
	var cfg_ct: String = str(config.get("default_city_type_id", ""))
	if not cfg_ct.is_empty() and city_types.has(cfg_ct):
		return cfg_ct
	if not city_types.is_empty():
		return str(city_types.keys()[0])
	return "default_city"


func get_promotion(id: String) -> Dictionary:
	return promotions.get(id, {}) as Dictionary


func get_policy(id: String) -> Dictionary:
	return policies.get(id, {}) as Dictionary


func get_tech(id: String) -> Dictionary:
	return technologies.get(id, {}) as Dictionary


func get_species(id: String) -> Dictionary:
	return species.get(id, {}) as Dictionary


func get_nation(id: String) -> Dictionary:
	return nations.get(id, {}) as Dictionary


func get_nation_species(nation_id: String) -> Dictionary:
	var ndef: Dictionary = get_nation(nation_id)
	var sp_id: String = str(ndef.get("species_id", ""))
	return get_species(sp_id)


func get_era(id: String) -> Dictionary:
	return eras.get(id, {}) as Dictionary


func get_victory(id: String) -> Dictionary:
	return victories.get(id, {}) as Dictionary


func get_dilemma(id: String) -> Dictionary:
	return dilemmas.get(id, {}) as Dictionary


func get_city_state(id: String) -> Dictionary:
	return city_states.get(id, {}) as Dictionary


func get_era_order(era_id: String) -> int:
	return int(get_era(era_id).get("order", 0))


func is_mechanic_enabled(mechanic_name: String, extra_abilities: Array = []) -> bool:
	var enabled_map: Dictionary = config.get("enabled_mechanics", {}) as Dictionary
	if bool(enabled_map.get(mechanic_name, false)):
		return true
	return AbilitiesDSL.get_unlocked_mechanics(extra_abilities).has(mechanic_name)


func translate(key: String, fallback: String = "") -> String:
	if strings.has(key):
		return str(strings[key])
	return fallback if not fallback.is_empty() else key


func resolve_asset(relative_path: String) -> String:
	return str(asset_overrides.get(relative_path, ""))


func get_sorted_eras() -> Array[Dictionary]:
	var arr: Array[Dictionary] = []
	for e: Variant in eras.values():
		arr.append(e as Dictionary)
	arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("order", 0)) < int(b.get("order", 0))
	)
	return arr
