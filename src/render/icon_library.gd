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
	# Pack 2: Minimalist Illuminated Emblem Top Bar & Minimap Broad Plaques (8x 216x136)
	"btn_tech", "btn_policies", "btn_resources", "btn_empire",
	"btn_world", "btn_undo", "btn_menu", "btn_minimap",
	# Pack 2: Minimalist 128x128 Drawer, Action, Stance & Utility Icons (30x 128x128)
	"btn_save", "btn_zoom_city", "btn_zoom_tactical", "btn_zoom_regional", "btn_zoom_atlas",
	"btn_explore", "btn_sleep", "btn_wake", "btn_skip", "btn_fortify",
	"btn_manage", "btn_buy_tile", "btn_bombard", "btn_inspect",
	"btn_upgrade", "btn_road", "btn_end_turn", "btn_tutorial",
	"btn_found", "btn_army", "btn_split", "btn_market", "btn_cancel_wp",
	"btn_close", "btn_collapse", "btn_expand", "btn_confirm",
	"btn_stance_assault", "btn_stance_skirmish", "btn_stance_balanced",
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
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		btn.text = text_when_icon
	else:
		btn.icon = null
		btn.expand_icon = false
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		btn.text = text_fallback


static func apply_grid_tile_button(
	btn: Button,
	tex: Texture2D,
	icon_px: int,
	caption: String,
	text_fallback: String,
	tooltip: String = ""
) -> void:
	## Minimalist Context Drawer grid tile: bold geometric icon stacked cleanly ABOVE a crisp 1-word caption.
	if btn == null:
		return
	if not tooltip.is_empty():
		btn.tooltip_text = tooltip
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	if tex != null:
		btn.icon = tex
		btn.expand_icon = true
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		btn.add_theme_constant_override("icon_max_width", icon_px)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP if not caption.is_empty() else VERTICAL_ALIGNMENT_CENTER
		btn.text = caption
	else:
		btn.icon = null
		btn.expand_icon = false
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		btn.text = caption if not caption.is_empty() else text_fallback


static func apply_plaque_button(
	btn: Button,
	tex: Texture2D,
	plaque_size: Vector2,
	text_fallback: String,
	tooltip: String = "",
	badge_text: String = "",
	highlight_color: Color = Color(0.0, 0.0, 0.0, 0.0),
	ui_scale: float = 1.0
) -> void:
	## Turns a broad landscape sculpted plaque icon into the button itself with ZERO outer button padding.
	## Optional compact corner badge (e.g. resource count, ★, 42%, ⚠, ▴/▾) overlays cleanly in the bottom-right corner.
	if btn == null:
		return
	if not tooltip.is_empty():
		btn.tooltip_text = tooltip
	btn.set_meta("plaque_highlighted", highlight_color.a > 0.05)
	var badge: PanelContainer = btn.get_node_or_null("PlaqueBadge") as PanelContainer
	if tex != null:
		btn.custom_minimum_size = plaque_size
		btn.icon = tex
		btn.expand_icon = true
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		btn.add_theme_constant_override("icon_max_width", int(roundf(plaque_size.x)))
		btn.add_theme_constant_override("h_separation", 0)
		btn.text = ""
		UITheme.style_frameless_plaque_button(btn, highlight_color)

		if not badge_text.is_empty():
			if badge == null:
				badge = PanelContainer.new()
				badge.name = "PlaqueBadge"
				badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
				badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
				badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
				badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
				var blbl: Label = Label.new()
				blbl.name = "BadgeLbl"
				blbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				blbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				badge.add_child(blbl)
				btn.add_child(badge)
			var bsb: StyleBoxFlat = StyleBoxFlat.new()
			var has_hi: bool = highlight_color.a > 0.05
			bsb.bg_color = highlight_color.darkened(0.45) if has_hi else Color(0.05, 0.09, 0.16, 0.92)
			bsb.bg_color.a = 0.94
			bsb.border_color = highlight_color.lightened(0.18) if has_hi else Color(0.84, 0.72, 0.38, 0.95)
			bsb.set_border_width_all(1)
			bsb.set_corner_radius_all(5)
			bsb.content_margin_left = 4
			bsb.content_margin_right = 4
			bsb.content_margin_top = 0
			bsb.content_margin_bottom = 1
			badge.add_theme_stylebox_override("panel", bsb)
			badge.offset_right = -2.0
			badge.offset_bottom = -1.0
			var bl: Label = badge.get_node_or_null("BadgeLbl") as Label
			if bl != null:
				bl.text = badge_text
				bl.add_theme_font_size_override("font_size", clampi(int(roundf(12.0 * ui_scale)), 10, 18))
				bl.add_theme_color_override("font_color", Color(1.0, 0.97, 0.84))
			badge.visible = true
		elif badge != null:
			badge.visible = false
	else:
		if badge != null:
			badge.visible = false
		btn.icon = null
		btn.expand_icon = false
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = text_fallback
		UITheme.clear_primary_button_style(btn)
		if highlight_color.a > 0.05:
			UITheme.style_primary_button(btn, highlight_color)


static func get_plaque_badge_text(btn: Button) -> String:
	if btn == null:
		return ""
	var badge: PanelContainer = btn.get_node_or_null("PlaqueBadge") as PanelContainer
	if badge != null and badge.visible:
		var bl: Label = badge.get_node_or_null("BadgeLbl") as Label
		if bl != null:
			return bl.text
	return btn.text


static func is_plaque_highlighted(btn: Button) -> bool:
	if btn == null:
		return false
	if btn.has_meta("plaque_highlighted"):
		return bool(btn.get_meta("plaque_highlighted"))
	return btn.has_theme_stylebox_override("normal")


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
