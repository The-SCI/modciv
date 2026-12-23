class_name IconLibrary
extends RefCounted
## Mod-overridable Hybrid Custom Icon Pack library for Modciv.
## Resolves hand-inked 64x64 transparent PNG/WebP UI icons from Ruleset.asset_overrides:
##   - Pack 1 (Frameless Gouache Yields & Combat Stats):
##       icons/food.png, icons/production.png, icons/gold.png, icons/science.png, icons/culture.png,
##       icons/hp.png, icons/moves.png, icons/sight.png, icons/attack.png, icons/defense.png,
##       icons/ranged.png, icons/star.png
##   - Pack 2 (Antique Brass & Cloisonné Enamel Circular HUD & Action Tokens):
##       icons/btn_tech.png, icons/btn_policies.png, icons/btn_resources.png, icons/btn_empire.png,
##       icons/btn_world.png, icons/btn_undo.png, icons/btn_menu.png, icons/btn_save.png,
##       icons/btn_zoom_city.png, icons/btn_zoom_tactical.png, icons/btn_zoom_regional.png,
##       icons/btn_zoom_atlas.png, icons/btn_explore.png, icons/btn_sleep.png, icons/btn_skip.png,
##       icons/btn_fortify.png, icons/btn_manage.png, icons/btn_buy_tile.png, icons/btn_bombard.png,
##       icons/btn_inspect.png, icons/btn_upgrade.png, icons/btn_road.png, icons/btn_end_turn.png,
##       icons/btn_tutorial.png
## Mods may override any icon (or add new icons/<yield_id>.png) via their assets/icons/ directory.
## Gracefully returns null for custom total conversions without icon PNGs so emoji fallbacks remain intact.

const STANDARD_ICON_IDS: Array[String] = [
	# Pack 1: Frameless Hand-Inked Gouache Yields & Stats (12)
	"food", "production", "gold", "science", "culture",
	"hp", "moves", "sight", "attack", "defense", "ranged", "star",
	# Pack 2: Antique Brass & Cloisonne Enamel Circular HUD Tokens (24)
	"btn_tech", "btn_policies", "btn_resources", "btn_empire",
	"btn_world", "btn_undo", "btn_menu", "btn_save",
	"btn_zoom_city", "btn_zoom_tactical", "btn_zoom_regional", "btn_zoom_atlas",
	"btn_explore", "btn_sleep", "btn_skip", "btn_fortify",
	"btn_manage", "btn_buy_tile", "btn_bombard", "btn_inspect",
	"btn_upgrade", "btn_road", "btn_end_turn", "btn_tutorial",
]

var _ruleset: Ruleset
var _icons: Dictionary = {} # icon_id -> Texture2D


func initialize(ruleset: Ruleset) -> void:
	clear_caches()
	_ruleset = ruleset
	if _ruleset == null:
		return

	# Auto-discover every icons/<id>.png or .webp registered in Ruleset.asset_overrides
	# so both base_empire and custom mods (including brand-new yield icons) load seamlessly!
	var discovered_ids: Dictionary = {}
	for rel_var: Variant in _ruleset.asset_overrides.keys():
		var rel: String = str(rel_var)
		if not rel.begins_with("icons/"):
			continue
		var fname: String = rel.substr(6)
		if fname.contains("/"):
			continue
		var lower: String = fname.to_lower()
		var id_stem: String = ""
		if lower.ends_with(".png"):
			id_stem = fname.substr(0, fname.length() - 4)
		elif lower.ends_with(".webp"):
			id_stem = fname.substr(0, fname.length() - 5)
		if not id_stem.is_empty():
			discovered_ids[id_stem] = true

	for icon_id_var: Variant in discovered_ids.keys():
		var icon_id: String = str(icon_id_var)
		var tex: Texture2D = _load_icon_tex(icon_id)
		if tex != null:
			_icons[icon_id] = tex


func clear_caches() -> void:
	_icons.clear()
	_ruleset = null


func has_icon(icon_id: String) -> bool:
	return _icons.has(icon_id)


func get_icon(icon_id: String) -> Texture2D:
	if icon_id.is_empty() or not _icons.has(icon_id):
		return null
	return _icons[icon_id] as Texture2D


func get_loaded_icon_count() -> int:
	return _icons.size()


func get_yield_icon_tex(ruleset: Ruleset, yield_id: String) -> Texture2D:
	if ruleset != null:
		var ydef: Dictionary = ruleset.get_yield(yield_id)
		var explicit_id: String = str(ydef.get("icon_id", "")).strip_edges()
		if not explicit_id.is_empty() and has_icon(explicit_id):
			return get_icon(explicit_id)
		if has_icon(yield_id):
			return get_icon(yield_id)
		var role: String = str(ydef.get("role", ""))
		match role:
			"growth":
				return get_icon("food")
			"production":
				return get_icon("production")
			"currency":
				return get_icon("gold")
			"research":
				return get_icon("science")
			"expansion":
				return get_icon("culture")
	if has_icon(yield_id):
		return get_icon(yield_id)
	return null


static func apply_button_icon(
	btn: Button,
	tex: Texture2D,
	max_px: int,
	text_when_icon: String,
	text_fallback: String,
	tooltip: String = ""
) -> void:
	if btn == null:
		return
	if not tooltip.is_empty():
		btn.tooltip_text = tooltip
	if tex != null:
		btn.icon = tex
		btn.expand_icon = true
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		btn.add_theme_constant_override("icon_max_width", max_px)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if text_when_icon.is_empty() else HORIZONTAL_ALIGNMENT_LEFT
		btn.text = text_when_icon
	else:
		btn.icon = null
		btn.expand_icon = false
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = text_fallback


func _load_icon_tex(icon_id: String) -> Texture2D:
	if _ruleset == null:
		return null
	for ext: String in [".png", ".webp"]:
		var rel: String = "icons/%s%s" % [icon_id, ext]
		var resolved: String = _ruleset.resolve_asset(rel)
		if resolved.is_empty():
			continue
		var tex: Texture2D = UnitSpriteLibrary._load_texture_from_path(resolved)
		if tex != null:
			return tex
	return null
