class_name StructureSpriteLibrary
extends RefCounted
## Mod-overridable hand-inked sprite library for Multi-Pop Cities, Tile Improvements,
## and Buildings / World Wonders.
## Resolves assets through Ruleset.resolve_asset():
##   cities/city_pop1.png, city_pop3.png, city_pop5.png, city_pop8.png, city_pop12.png, city_capital.png
##   cities/<tier>_mask.png (optional smooth royal-blue banner team-color mask)
##   improvements/<id>.png
##   buildings/<id>.png
## Gracefully returns empty/null for total conversions without PNG sprites so procedural visuals stay intact.

const CITY_TIER_IDS: Array[String] = [
	"city_pop1",
	"city_pop3",
	"city_pop5",
	"city_pop8",
	"city_pop12",
	"city_capital",
]

const CITY_STATE_TIER_SUFFIXES: Array[String] = [
	"pop1",
	"pop4",
	"pop7",
]

const LANDMARK_IDS: Array[String] = [
	"ancient_ruins",
	"raider_camp",
]

var _ruleset: Ruleset
var _tex_cache: Dictionary = {} # resolved_path -> Texture2D (or null)
var _city_tiers: Dictionary = {} # tier_id -> {"texture": Texture2D, "mask": Texture2D}
var _city_state_sprites: Dictionary = {} # cs_def_id -> {"pop1": Texture2D, "pop4": Texture2D, "pop7": Texture2D}
var _improvement_textures: Dictionary = {} # imp_id -> Texture2D
var _building_textures: Dictionary = {} # building_id -> Texture2D
var _resource_textures: Dictionary = {} # resource_id -> Texture2D
var _landmark_textures: Dictionary = {} # landmark_id -> Texture2D
var _natural_wonder_textures: Dictionary = {} # nw_id -> Texture2D
var _hero_textures: Dictionary = {} # hero_id -> Texture2D
var _crest_textures: Dictionary = {} # nation_id -> Texture2D
var _unknown_crest_tex: Texture2D
var _menu_backdrop_tex: Texture2D
var _shader: Shader
var _material_cache: Dictionary = {} # key -> ShaderMaterial


func initialize(ruleset: Ruleset) -> void:
	clear_caches()
	_ruleset = ruleset
	if _ruleset == null:
		return
	if _shader == null:
		_shader = Shader.new()
		_shader.code = UnitSpriteLibrary.TEAM_COLOR_SHADER_CODE

	for tier_id: String in CITY_TIER_IDS:
		var ctex: Texture2D = _load_rel_tex("cities/%s" % tier_id)
		if ctex != null:
			var cmask: Texture2D = _load_rel_tex("cities/%s_mask" % tier_id)
			_city_tiers[tier_id] = {
				"tier_id": tier_id,
				"texture": ctex,
				"mask": cmask,
			}

	for cs_key_var: Variant in _ruleset.city_states.keys():
		var cs_key: String = str(cs_key_var)
		var tiers: Dictionary = {}
		for suf: String in CITY_STATE_TIER_SUFFIXES:
			var cstex: Texture2D = _load_rel_tex("cities/cs_%s_%s" % [cs_key, suf])
			if cstex != null:
				tiers[suf] = cstex
		if not tiers.is_empty():
			_city_state_sprites[cs_key] = tiers

	for iid_var: Variant in _ruleset.improvements.keys():
		var iid: String = str(iid_var)
		var idef: Dictionary = _ruleset.get_improvement(iid)
		var key: String = str(idef.get("sprite_id", iid)).strip_edges()
		if key.is_empty():
			key = iid
		var itex: Texture2D = _load_rel_tex("improvements/%s" % key)
		if itex != null:
			_improvement_textures[iid] = itex

	for bid_var: Variant in _ruleset.buildings.keys():
		var bid: String = str(bid_var)
		var bdef: Dictionary = _ruleset.get_building(bid)
		var key: String = str(bdef.get("sprite_id", bid)).strip_edges()
		if key.is_empty():
			key = bid
		var btex: Texture2D = _load_rel_tex("buildings/%s" % key)
		if btex != null:
			_building_textures[bid] = btex

	for rid_var: Variant in _ruleset.resources.keys():
		var rid: String = str(rid_var)
		var rdef: Dictionary = _ruleset.get_resource(rid)
		var rkey: String = str(rdef.get("sprite_id", rdef.get("sprite", rid))).strip_edges()
		if rkey.is_empty():
			rkey = rid
		var rtex: Texture2D = _load_rel_tex("resources/%s" % rkey)
		if rtex != null:
			_resource_textures[rid] = rtex

	for lid: String in LANDMARK_IDS:
		var ltex: Texture2D = _load_rel_tex("landmarks/%s" % lid)
		if ltex != null:
			_landmark_textures[lid] = ltex

	for nwid_var: Variant in _ruleset.natural_wonders.keys():
		var nwid: String = str(nwid_var)
		var nwdef: Dictionary = _ruleset.get_natural_wonder(nwid)
		var nwkey: String = str(nwdef.get("sprite_id", nwid)).strip_edges()
		if nwkey.is_empty():
			nwkey = nwid
		var nwtex: Texture2D = _load_rel_tex("wonders/%s" % nwkey)
		if nwtex != null:
			_natural_wonder_textures[nwid] = nwtex

	for hid_var: Variant in _ruleset.heroes.keys():
		var hid: String = str(hid_var)
		var hdef: Dictionary = _ruleset.get_hero(hid)
		var hkey: String = str(hdef.get("sprite_id", hid)).strip_edges()
		if hkey.is_empty():
			hkey = hid
		var htex: Texture2D = _load_rel_tex("heroes/%s" % hkey)
		if htex != null:
			_hero_textures[hid] = htex

	for nid_var: Variant in _ruleset.nations.keys():
		var nid: String = str(nid_var)
		var ndef: Dictionary = _ruleset.get_nation(nid)
		var ckey: String = str(ndef.get("crest", nid)).strip_edges()
		if ckey.is_empty():
			ckey = nid
		var crtex: Texture2D = _load_rel_tex("crests/%s" % ckey)
		if crtex != null:
			_crest_textures[nid] = crtex
	_unknown_crest_tex = _load_rel_tex("crests/unknown")
	_menu_backdrop_tex = _load_rel_tex("ui/menu_backdrop")


func clear_caches() -> void:
	_tex_cache.clear()
	_city_tiers.clear()
	_city_state_sprites.clear()
	_improvement_textures.clear()
	_building_textures.clear()
	_resource_textures.clear()
	_landmark_textures.clear()
	_natural_wonder_textures.clear()
	_hero_textures.clear()
	_crest_textures.clear()
	_unknown_crest_tex = null
	_menu_backdrop_tex = null
	_material_cache.clear()


func has_any_city_sprites() -> bool:
	return not _city_tiers.is_empty() or not _city_state_sprites.is_empty()


func has_city_state_sprites(cs_def_id: String = "") -> bool:
	if cs_def_id.is_empty():
		return not _city_state_sprites.is_empty()
	return _city_state_sprites.has(cs_def_id)


func get_loaded_city_count() -> int:
	return _city_tiers.size()


func get_loaded_city_state_sprite_count() -> int:
	var n: int = 0
	for tiers_v: Variant in _city_state_sprites.values():
		n += (tiers_v as Dictionary).size()
	return n


func get_loaded_city_mask_count() -> int:
	var n: int = 0
	for data_v: Variant in _city_tiers.values():
		var data: Dictionary = data_v as Dictionary
		if data.get("mask", null) != null:
			n += 1
	return n


func get_loaded_improvement_count() -> int:
	return _improvement_textures.size()


func get_loaded_building_count() -> int:
	return _building_textures.size()


func get_loaded_resource_count() -> int:
	return _resource_textures.size()


func get_loaded_landmark_count() -> int:
	return _landmark_textures.size()


func get_loaded_natural_wonder_count() -> int:
	return _natural_wonder_textures.size()


func get_loaded_hero_count() -> int:
	return _hero_textures.size()


func get_loaded_crest_count() -> int:
	return _crest_textures.size()


func has_natural_wonder_sprite(nw_id: String) -> bool:
	return _natural_wonder_textures.has(nw_id)


func get_natural_wonder_texture(nw_id: String) -> Texture2D:
	return _natural_wonder_textures.get(nw_id, null) as Texture2D


func has_hero_sprite(hero_id: String) -> bool:
	return _hero_textures.has(hero_id)


func get_hero_texture(hero_id: String) -> Texture2D:
	return _hero_textures.get(hero_id, null) as Texture2D


static func resolve_city_tier_id(population: int, is_capital: bool) -> String:
	## Maps city population & Capital status onto the 6 hand-inked architectural tiers:
	## - Regular cities: Pop 1-2 (Hamlet) -> Pop 3-4 (Town) -> Pop 5-7 (Walled City) -> Pop 8-11 (Metropolis) -> Pop 12+ (Megacity)
	## - Capitals: Pop 1-2 (Hamlet) -> Pop 3-4 (Town) -> Pop 5-11 (Regal Capital Citadel) -> Pop 12+ (Imperial Megacity)
	var pop: int = maxi(1, population)
	if pop >= 12:
		return "city_pop12"
	if is_capital and pop >= 5:
		return "city_capital"
	if pop >= 8:
		return "city_pop8"
	if pop >= 5:
		return "city_pop5"
	if pop >= 3:
		return "city_pop3"
	return "city_pop1"


static func resolve_city_state_tier_id(population: int) -> String:
	## Maps City-State population onto 3 bespoke hand-inked architectural tiers:
	## Pop 1-2 (pop1 Outpost/Enclave) -> Pop 3-5 (pop4 Walled Polis) -> Pop 6+ (pop7 Grand City-State Metropolis)
	var pop: int = maxi(1, population)
	if pop >= 6:
		return "pop7"
	if pop >= 3:
		return "pop4"
	return "pop1"


func get_city_state_sprite_data(cs_def_id: String, population: int) -> Dictionary:
	## Returns {"tier_id": "cs_<id>_<pop>", "tier_suffix": "pop1"|"pop4"|"pop7", "texture": Texture2D, "mask": null}
	if cs_def_id.is_empty() or not _city_state_sprites.has(cs_def_id):
		return {}
	var tiers: Dictionary = _city_state_sprites[cs_def_id] as Dictionary
	var pref: String = resolve_city_state_tier_id(population)
	if tiers.has(pref):
		return {
			"tier_id": "cs_%s_%s" % [cs_def_id, pref],
			"tier_suffix": pref,
			"texture": tiers[pref] as Texture2D,
			"mask": null,
		}
	for fb: String in ["pop7", "pop4", "pop1"]:
		if tiers.has(fb):
			return {
				"tier_id": "cs_%s_%s" % [cs_def_id, fb],
				"tier_suffix": fb,
				"texture": tiers[fb] as Texture2D,
				"mask": null,
			}
	return {}


func get_city_sprite_data(population: int, is_capital: bool) -> Dictionary:
	## Returns {"tier_id": String, "texture": Texture2D, "mask": Texture2D} or {} if none loaded.
	if _city_tiers.is_empty():
		return {}
	var preferred: String = resolve_city_tier_id(population, is_capital)
	if _city_tiers.has(preferred):
		return _city_tiers[preferred] as Dictionary
	# Graceful fallback chain if a mod only overrides a subset of tiers
	var fallback_order: Array[String] = ["city_capital", "city_pop12", "city_pop8", "city_pop5", "city_pop3", "city_pop1"]
	for tid: String in fallback_order:
		if _city_tiers.has(tid):
			return _city_tiers[tid] as Dictionary
	return {}


func get_city_tier_data_by_id(tier_id: String) -> Dictionary:
	if _city_tiers.has(tier_id):
		return _city_tiers[tier_id] as Dictionary
	return {}


func has_improvement_sprite(imp_id: String) -> bool:
	return _improvement_textures.has(imp_id)


func get_improvement_texture(imp_id: String) -> Texture2D:
	return _improvement_textures.get(imp_id, null) as Texture2D


func has_building_sprite(bid: String) -> bool:
	return _building_textures.has(bid)


func get_building_texture(bid: String) -> Texture2D:
	return _building_textures.get(bid, null) as Texture2D


func has_resource_sprite(res_id: String) -> bool:
	return _resource_textures.has(res_id)


func get_resource_texture(res_id: String) -> Texture2D:
	return _resource_textures.get(res_id, null) as Texture2D


func has_landmark_sprite(landmark_id: String) -> bool:
	return _landmark_textures.has(landmark_id)


func get_landmark_texture(landmark_id: String) -> Texture2D:
	return _landmark_textures.get(landmark_id, null) as Texture2D


func has_crest_sprite(nation_id: String) -> bool:
	return _crest_textures.has(nation_id)


func get_crest_texture(nation_id: String) -> Texture2D:
	return _crest_textures.get(nation_id, null) as Texture2D


func get_unknown_crest_texture() -> Texture2D:
	return _unknown_crest_tex


func get_menu_backdrop_texture() -> Texture2D:
	return _menu_backdrop_tex


func get_city_material(nation_color: Color, mask_tex: Texture2D, accent_color: Color = Color(0.12, 0.16, 0.25)) -> ShaderMaterial:
	if _shader == null or mask_tex == null:
		return null
	var key: String = "%s|%s|%d" % [nation_color.to_html(false), accent_color.to_html(false), mask_tex.get_instance_id()]
	if _material_cache.has(key):
		return _material_cache[key] as ShaderMaterial
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("mask_tex", mask_tex)
	mat.set_shader_parameter("team_color", nation_color)
	mat.set_shader_parameter("accent_color", accent_color)
	mat.set_shader_parameter("has_mask", 1.0)
	mat.set_shader_parameter("flash_amount", 0.0)
	_material_cache[key] = mat
	return mat


func _load_rel_tex(base_rel_no_ext: String) -> Texture2D:
	for ext: String in [".png", ".webp"]:
		var rel: String = base_rel_no_ext + ext
		var resolved: String = _ruleset.resolve_asset(rel)
		if resolved.is_empty():
			continue
		if _tex_cache.has(resolved):
			return _tex_cache[resolved] as Texture2D
		var tex: Texture2D = UnitSpriteLibrary._load_texture_from_path(resolved)
		_tex_cache[resolved] = tex
		if tex != null:
			return tex
	return null
