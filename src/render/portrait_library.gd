class_name PortraitLibrary
extends RefCounted
## Mod-overridable hand-inked Portrait Library for Civilization Rulers (Kings/Legends)
## and Narrative Dilemma Petitioners / Council Advisors.
## Resolves assets through Ruleset.resolve_asset():
##   portraits/<id>.png (or .webp)
## Gracefully returns null for total conversions without portrait art so UI renders
## dignified heraldic crest / role-icon fallbacks cleanly with zero warnings.

const EVENT_BACKDROP_IDS: Array[String] = [
	"bg_throne_warroom",
	"bg_siege_archive",
	"bg_flooded_mine",
	"bg_winter_famine",
	"bg_fever_harbor",
	"bg_celestial_ruins",
	"bg_guild_bazaar",
	"bg_battlefield_dawn",
]

var _ruleset: Ruleset
var _tex_cache: Dictionary = {} # resolved_path -> Texture2D (or null)
var _portraits: Dictionary = {} # portrait_id -> Texture2D
var _leader_portraits: Dictionary = {} # nation_id -> Texture2D
var _actor_portraits: Dictionary = {} # actor_id -> Texture2D
var _hero_portraits: Dictionary = {} # hero_id -> Texture2D
var _event_backdrops: Dictionary = {} # bg_id -> Texture2D


func initialize(ruleset: Ruleset) -> void:
	clear_caches()
	_ruleset = ruleset
	if _ruleset == null:
		return

	# 1. Preload all Civilization Ruler portraits
	for nid_var: Variant in _ruleset.nations.keys():
		var nid: String = str(nid_var)
		var ndef: Dictionary = _ruleset.get_nation(nid)
		var pkey: String = str(ndef.get("portrait", "leader_" + nid)).strip_edges()
		if pkey.is_empty():
			pkey = "leader_" + nid
		var tex: Texture2D = _load_portrait_key(pkey)
		if tex != null:
			_leader_portraits[nid] = tex
			_portraits[pkey] = tex

	# 2. Preload all Narrative Dilemma & World Event Petitioner / Actor portraits
	for ev_src: Array in [_ruleset.dilemmas.values(), _ruleset.world_events.values()]:
		for d_var: Variant in ev_src:
			if not (d_var is Dictionary):
				continue
			var d: Dictionary = d_var as Dictionary
			var aid: String = str(d.get("actor_id", "")).strip_edges()
			if aid.is_empty() or _actor_portraits.has(aid):
				continue
			var atex: Texture2D = _load_portrait_key(aid)
			if atex != null:
				_actor_portraits[aid] = atex
				_portraits[aid] = atex

	# 3. Preload Great Hero portraits (used in Mythic Hero Arrival Events & Chronicle!)
	for hid_var: Variant in _ruleset.heroes.keys():
		var hid: String = str(hid_var)
		var hdef: Dictionary = _ruleset.get_hero(hid)
		var hkey: String = str(hdef.get("sprite_id", hid)).strip_edges()
		if hkey.is_empty():
			hkey = hid
		var htex: Texture2D = _load_rel_asset("heroes/" + hkey)
		if htex != null:
			_hero_portraits[hid] = htex
			_portraits[hid] = htex
			_portraits[hkey] = htex

	# 4. Preload E4 hand-inked woodcut Event Scene Backdrops (events/bg_*.webp)
	for bg_id: String in EVENT_BACKDROP_IDS:
		var bg_tex: Texture2D = _load_rel_asset("events/" + bg_id)
		if bg_tex != null:
			_event_backdrops[bg_id] = bg_tex


func clear_caches() -> void:
	_tex_cache.clear()
	_portraits.clear()
	_leader_portraits.clear()
	_actor_portraits.clear()
	_hero_portraits.clear()
	_event_backdrops.clear()


func has_leader_portrait(nation_id: String) -> bool:
	return _leader_portraits.has(nation_id)


func get_leader_portrait(nation_id: String) -> Texture2D:
	if _leader_portraits.has(nation_id):
		return _leader_portraits[nation_id] as Texture2D
	if _ruleset != null and _ruleset.nations.has(nation_id):
		var ndef: Dictionary = _ruleset.get_nation(nation_id)
		var pkey: String = str(ndef.get("portrait", "leader_" + nation_id)).strip_edges()
		if not pkey.is_empty():
			return get_portrait(pkey)
	return null


func get_hero_portrait(hero_id: String) -> Texture2D:
	var key: String = hero_id.strip_edges()
	if key.is_empty():
		return null
	if _hero_portraits.has(key):
		return _hero_portraits[key] as Texture2D
	var hkey: String = key
	if _ruleset != null and _ruleset.heroes.has(key):
		var sp_id: String = str(_ruleset.get_hero(key).get("sprite_id", key)).strip_edges()
		if not sp_id.is_empty():
			hkey = sp_id
	var tex: Texture2D = _load_rel_asset("heroes/" + hkey)
	if tex != null:
		_hero_portraits[key] = tex
		_portraits[key] = tex
	return tex


func get_portrait(portrait_id: String) -> Texture2D:
	var key: String = portrait_id.strip_edges()
	if key.is_empty():
		return null
	if _portraits.has(key):
		return _portraits[key] as Texture2D
	var tex: Texture2D = _load_portrait_key(key)
	if tex == null:
		tex = _load_rel_asset("heroes/" + key)
	if tex != null:
		_portraits[key] = tex
	return tex


func get_event_backdrop(bg_id: String) -> Texture2D:
	var key: String = bg_id.strip_edges()
	if key.is_empty():
		key = "bg_siege_archive"
	if _event_backdrops.has(key):
		return _event_backdrops[key] as Texture2D
	var tex: Texture2D = _load_rel_asset("events/" + key)
	if tex != null:
		_event_backdrops[key] = tex
		return tex
	if _event_backdrops.has("bg_siege_archive"):
		return _event_backdrops["bg_siege_archive"] as Texture2D
	if not _event_backdrops.is_empty():
		return _event_backdrops.values()[0] as Texture2D
	return null


func get_loaded_leader_count() -> int:
	return _leader_portraits.size()


func get_loaded_actor_count() -> int:
	return _actor_portraits.size()


func get_loaded_hero_portrait_count() -> int:
	return _hero_portraits.size()


func get_loaded_backdrop_count() -> int:
	return _event_backdrops.size()


func _load_portrait_key(key: String) -> Texture2D:
	return _load_rel_asset("portraits/" + key)


func _load_rel_asset(rel_no_ext: String) -> Texture2D:
	if _ruleset == null or rel_no_ext.is_empty():
		return null
	for ext: String in [".webp", ".png"]:
		var rel: String = "%s%s" % [rel_no_ext, ext]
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
