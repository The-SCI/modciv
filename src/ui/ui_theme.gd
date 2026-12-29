class_name UITheme
extends RefCounted
## Builds a textured Sample 4 (Royal Bookcloth Leather & Patinated Verdigris Bronze)
## touch-friendly Godot 4 Theme with live customizable Primary HUD Color.
##
## Architecture:
## - Mod-overridable 9-patch textures under assets/ui/ (panel_cloth/trim, topbar_cloth/trim,
##   btn_cloth/trim, btn_gold, slot_frame).
## - Live Primary Color tinting recolors ONLY the woven bookcloth leather layer while
##   keeping the hand-painted Patinated Verdigris Bronze borders, corner brackets & rivets
##   100% authentic and untouched!
## - Gracefully falls back to color-tinted StyleBoxFlat for sprite-less Total Conversions.

const HUD_COLOR_PRESETS: Array = [
	{"id": "walnut", "name": "Dark Walnut", "hex": "#382315"},
	{"id": "lapis", "name": "Royal Lapis", "hex": "#1d3f73"},
	{"id": "crimson", "name": "Imperial Crimson", "hex": "#6a1f2e"},
	{"id": "emerald", "name": "Forest Emerald", "hex": "#184f3c"},
	{"id": "amethyst", "name": "Royal Amethyst", "hex": "#452666"},
	{"id": "teal", "name": "Nautical Teal", "hex": "#144d5d"},
	{"id": "obsidian", "name": "Midnight Obsidian", "hex": "#242c3b"},
	{"id": "umber", "name": "Warm Umber", "hex": "#56371e"},
	{"id": "civ", "name": "Match Civ", "hex": ""},
]

static var _composite_cache: Dictionary = {} # key -> Texture2D
static var _raw_img_cache: Dictionary = {}   # path -> Image
static var _font_cache: Dictionary = {}      # key -> Font
static var _tree_card_sb_cache: Dictionary = {} # key -> Array[StyleBox]
static var _emoji_fallback: Font = null
static var _active_ruleset: Ruleset = null
static var _active_primary_color: Color = Color(0.220, 0.137, 0.082)


static func clear_caches() -> void:
	_composite_cache.clear()
	_raw_img_cache.clear()
	_font_cache.clear()
	_tree_card_sb_cache.clear()


static func _get_emoji_fallback() -> Font:
	if _emoji_fallback == null:
		var sf: SystemFont = SystemFont.new()
		sf.font_names = PackedStringArray([
			"Noto Color Emoji",
			"Apple Color Emoji",
			"Segoe UI Emoji",
			"DejaVu Sans",
			"sans-serif",
		])
		_emoji_fallback = sf
	return _emoji_fallback


static func _load_custom_font(ruleset: Ruleset, rel_path: String, fallback_res: String) -> Font:
	var r: Ruleset = ruleset if ruleset != null else _active_ruleset
	var resolved: String = r.resolve_asset(rel_path) if r != null else ""
	if resolved.is_empty() and ResourceLoader.exists(fallback_res):
		resolved = fallback_res
	if resolved.is_empty():
		return ThemeDB.fallback_font
	if _font_cache.has(resolved):
		return _font_cache[resolved] as Font

	var base_ff: FontFile = null
	if resolved.begins_with("res://"):
		var loaded: Resource = ResourceLoader.load(resolved)
		if loaded is FontFile:
			base_ff = loaded as FontFile
	elif FileAccess.file_exists(resolved):
		var ff: FontFile = FontFile.new()
		if ff.load_dynamic_font(resolved) == OK:
			base_ff = ff
	if base_ff == null:
		return ThemeDB.fallback_font

	var fv: FontVariation = FontVariation.new()
	fv.base_font = base_ff
	fv.opentype_features = {"lnum": 1, "tnum": 1}
	fv.fallbacks = [_get_emoji_fallback(), ThemeDB.fallback_font]
	_font_cache[resolved] = fv
	return fv


static func get_body_font(ruleset: Ruleset = null) -> Font:
	return _load_custom_font(ruleset, "fonts/ui_body.ttf", "res://mods/base_empire/assets/fonts/ui_body.ttf")


static func get_semibold_font(ruleset: Ruleset = null) -> Font:
	return _load_custom_font(ruleset, "fonts/ui_semibold.ttf", "res://mods/base_empire/assets/fonts/ui_semibold.ttf")


static func get_display_font(ruleset: Ruleset = null) -> Font:
	return _load_custom_font(ruleset, "fonts/ui_display.ttf", "res://mods/base_empire/assets/fonts/ui_display.ttf")


static func apply_display_font(ctrl: Control, ruleset: Ruleset = null) -> void:
	if ctrl == null:
		return
	var df: Font = get_display_font(ruleset)
	if df != null:
		ctrl.add_theme_font_override("font", df)


static func get_preset_by_id(preset_id: String) -> Dictionary:
	for p_v: Variant in HUD_COLOR_PRESETS:
		var p: Dictionary = p_v as Dictionary
		if str(p.get("id", "")) == preset_id:
			return p
	return HUD_COLOR_PRESETS[0] as Dictionary


static func resolve_hud_primary_color(
	preset_id: String = "walnut",
	custom_hex: String = "#382315",
	civ_color: Color = Color(0.220, 0.137, 0.082)
) -> Color:
	var pid: String = preset_id.strip_edges().to_lower()
	if pid == "civ":
		# Preserve active civ hue while locking luminance into deep readable leather-ink range
		var h: float = civ_color.h
		var s: float = clampf(civ_color.s, 0.22, 0.72)
		var v: float = clampf(civ_color.v * 0.52, 0.20, 0.44)
		return Color.from_hsv(h, s, v, 1.0)
	if pid == "custom":
		var cc: Color = Color.from_string(custom_hex, Color(0.220, 0.137, 0.082))
		var ch: float = cc.h
		var cs: float = clampf(cc.s, 0.08, 0.82)
		var cv: float = clampf(cc.v, 0.16, 0.52)
		return Color.from_hsv(ch, cs, cv, 1.0)
	var p: Dictionary = get_preset_by_id(pid)
	var hx: String = str(p.get("hex", "#382315"))
	return Color.from_string(hx, Color(0.220, 0.137, 0.082))


static func get_active_primary_color() -> Color:
	return _active_primary_color


static func dp_to_px(dp: float, viewport_h: float = 720.0) -> float:
	## Converts Android density-independent pixels (dp) into virtual canvas pixels using
	## live DisplayServer DPI & screen height, with safe headless/desktop fallback & clamp.
	var dpi: int = DisplayServer.screen_get_dpi()
	var scr_sz: Vector2i = DisplayServer.screen_get_size()
	if dpi > 60 and scr_sz.y > 200 and viewport_h > 100.0:
		var raw_px: float = dp * (float(dpi) / 160.0) * (viewport_h / float(scr_sz.y))
		return clampf(raw_px, dp * 1.05, dp * 2.10)
	return dp * 1.25


static func create_theme(
	accent_color: Color = Color(0.88, 0.72, 0.32),
	ui_scale: float = 1.0,
	hud_primary_color: Color = Color(0.220, 0.137, 0.082),
	ruleset: Ruleset = null
) -> Theme:
	var sc: float = clampf(ui_scale, 0.85, 1.40)
	_active_primary_color = hud_primary_color
	if ruleset != null:
		_active_ruleset = ruleset

	var t: Theme = Theme.new()
	var body_font: Font = get_body_font(ruleset)
	var semibold_font: Font = get_semibold_font(ruleset)
	if body_font != null:
		t.default_font = body_font
	t.default_font_size = clampi(int(roundf(20.0 * sc)), 16, 30)

	# PanelContainer (9-patch Sample 4 Bookcloth + Patinated Verdigris Bronze, or tinted flat fallback)
	var panel_sb: StyleBox = make_panel_stylebox(ruleset, hud_primary_color, sc, int(roundf(12.0 * sc)))
	t.set_stylebox("panel", "PanelContainer", panel_sb)

	# Standard Buttons (ultra-thin 2px bronze hairline + tinted bookcloth states)
	var btn_normal: StyleBox = make_button_stylebox(ruleset, hud_primary_color, "normal", accent_color, sc)
	var btn_hover: StyleBox = make_button_stylebox(ruleset, hud_primary_color, "hover", accent_color, sc)
	var btn_pressed: StyleBox = make_button_stylebox(ruleset, hud_primary_color, "pressed", accent_color, sc)
	var btn_disabled: StyleBox = make_button_stylebox(ruleset, hud_primary_color, "disabled", accent_color, sc)

	for cls: String in ["Button", "OptionButton", "CheckButton", "CheckBox"]:
		if semibold_font != null:
			t.set_font("font", cls, semibold_font)
		t.set_stylebox("normal", cls, btn_normal)
		t.set_stylebox("hover", cls, btn_hover)
		t.set_stylebox("pressed", cls, btn_pressed)
		t.set_stylebox("focus", cls, btn_hover)
		t.set_stylebox("disabled", cls, btn_disabled)
		t.set_color("font_color", cls, Color(0.98, 0.96, 0.91))
		t.set_color("font_hover_color", cls, Color(1.0, 0.99, 0.94))
		t.set_color("font_pressed_color", cls, Color(1.0, 0.96, 0.82))
		t.set_color("font_disabled_color", cls, Color(0.58, 0.62, 0.68))
		t.set_color("font_outline_color", cls, Color(0.03, 0.05, 0.09, 0.72))
		t.set_constant("outline_size", cls, 1)
		t.set_constant("h_separation", cls, clampi(int(roundf(6.0 * sc)), 4, 10))
		t.set_constant("icon_max_width", cls, clampi(int(roundf(28.0 * sc)), 20, 42))

	# LineEdit styling (sunken dark primary cloth + thin bronze rim)
	var le_norm: StyleBoxFlat = _make_btn_box(hud_primary_color.darkened(0.45), Color(0.54, 0.45, 0.28), 1, sc)
	var le_foc: StyleBoxFlat = _make_btn_box(hud_primary_color.darkened(0.32), accent_color, 2, sc)
	t.set_stylebox("normal", "LineEdit", le_norm)
	t.set_stylebox("focus", "LineEdit", le_foc)
	t.set_color("font_color", "LineEdit", Color(0.98, 0.98, 1.0))
	t.set_color("font_placeholder_color", "LineEdit", Color(0.60, 0.68, 0.78))

	# PopupMenu (OptionButton dropdowns on Android)
	var popup_bg: StyleBox = make_panel_stylebox(ruleset, hud_primary_color.darkened(0.15), sc, int(roundf(10.0 * sc)))
	t.set_stylebox("panel", "PopupMenu", popup_bg)
	t.set_stylebox("hover", "PopupMenu", _make_btn_box(hud_primary_color.lightened(0.16), accent_color, 1, sc))
	t.set_constant("v_separation", "PopupMenu", int(roundf(16.0 * sc)))
	t.set_font_size("font_size", "PopupMenu", clampi(int(roundf(21.0 * sc)), 16, 30))

	# Wide, easy-to-hold touch ScrollBars harmonized with HUD primary + bronze
	var v_track: StyleBoxFlat = StyleBoxFlat.new()
	v_track.bg_color = hud_primary_color.darkened(0.58)
	v_track.bg_color.a = 0.92
	v_track.border_color = Color(0.48, 0.42, 0.30, 0.85)
	v_track.set_border_width_all(1)
	v_track.set_corner_radius_all(12)
	v_track.content_margin_left = 14
	v_track.content_margin_right = 14
	v_track.content_margin_top = 4
	v_track.content_margin_bottom = 4

	var h_track: StyleBoxFlat = StyleBoxFlat.new()
	h_track.bg_color = v_track.bg_color
	h_track.border_color = v_track.border_color
	h_track.set_border_width_all(1)
	h_track.set_corner_radius_all(10)
	h_track.content_margin_left = 4
	h_track.content_margin_right = 4
	h_track.content_margin_top = 11
	h_track.content_margin_bottom = 11

	var grab_norm: StyleBoxFlat = StyleBoxFlat.new()
	grab_norm.bg_color = Color(0.46, 0.42, 0.30, 0.94)
	grab_norm.border_color = Color(0.76, 0.66, 0.44, 0.92)
	grab_norm.set_border_width_all(2)
	grab_norm.set_corner_radius_all(11)

	var grab_hi: StyleBoxFlat = StyleBoxFlat.new()
	grab_hi.bg_color = accent_color.lerp(Color(0.56, 0.50, 0.36), 0.35)
	grab_hi.border_color = accent_color
	grab_hi.set_border_width_all(2)
	grab_hi.set_corner_radius_all(11)

	var grab_press: StyleBoxFlat = StyleBoxFlat.new()
	grab_press.bg_color = accent_color
	grab_press.border_color = Color(1.0, 0.98, 0.88)
	grab_press.set_border_width_all(2)
	grab_press.set_corner_radius_all(11)

	t.set_stylebox("scroll", "VScrollBar", v_track)
	t.set_stylebox("scroll_focus", "VScrollBar", v_track)
	t.set_stylebox("grabber", "VScrollBar", grab_norm)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab_hi)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab_press)

	t.set_stylebox("scroll", "HScrollBar", h_track)
	t.set_stylebox("scroll_focus", "HScrollBar", h_track)
	t.set_stylebox("grabber", "HScrollBar", grab_norm)
	t.set_stylebox("grabber_highlight", "HScrollBar", grab_hi)
	t.set_stylebox("grabber_pressed", "HScrollBar", grab_press)

	# ProgressBar
	var pb_bg: StyleBoxFlat = StyleBoxFlat.new()
	pb_bg.bg_color = hud_primary_color.darkened(0.62)
	pb_bg.bg_color.a = 0.96
	pb_bg.border_color = Color(0.56, 0.48, 0.32, 0.92)
	pb_bg.set_border_width_all(1)
	pb_bg.set_corner_radius_all(8)
	var pb_fill: StyleBoxFlat = StyleBoxFlat.new()
	pb_fill.bg_color = accent_color.darkened(0.12)
	pb_fill.border_color = accent_color.lightened(0.18)
	pb_fill.set_border_width_all(1)
	pb_fill.set_corner_radius_all(7)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)
	t.set_color("font_color", "ProgressBar", Color(1.0, 0.99, 0.92))
	t.set_font_size("font_size", "ProgressBar", clampi(int(roundf(15.0 * sc)), 12, 23))

	return t


static func has_textured_ui(ruleset: Ruleset = null) -> bool:
	var r: Ruleset = ruleset if ruleset != null else _active_ruleset
	if r == null:
		return false
	return not r.resolve_asset("ui/panel_cloth.png").is_empty() and not r.resolve_asset("ui/panel_trim.png").is_empty()


static func make_panel_stylebox(
	ruleset: Ruleset = null,
	primary_color: Color = Color(-1, -1, -1),
	ui_scale: float = 1.0,
	content_pad: int = 12
) -> StyleBox:
	var r: Ruleset = ruleset if ruleset != null else _active_ruleset
	var col: Color = primary_color if primary_color.r >= 0.0 else _active_primary_color
	var tex: Texture2D = get_layered_ui_texture(r, "ui/panel_cloth.png", "ui/panel_trim.png", col)
	if tex != null:
		var sb: StyleBoxTexture = StyleBoxTexture.new()
		sb.texture = tex
		sb.texture_margin_left = 16.0
		sb.texture_margin_top = 16.0
		sb.texture_margin_right = 16.0
		sb.texture_margin_bottom = 16.0
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.content_margin_left = float(maxi(10, content_pad))
		sb.content_margin_right = float(maxi(10, content_pad))
		sb.content_margin_top = float(maxi(8, content_pad - 2))
		sb.content_margin_bottom = float(maxi(8, content_pad - 2))
		return sb
	var flat: StyleBoxFlat = StyleBoxFlat.new()
	flat.bg_color = col.darkened(0.32)
	flat.bg_color.a = 0.96
	flat.border_color = Color(0.58, 0.49, 0.30, 0.95)
	flat.set_border_width_all(1)
	flat.set_corner_radius_all(8)
	flat.set_content_margin_all(int(roundf(float(content_pad) * clampf(ui_scale, 0.85, 1.4))))
	return flat


static func make_topbar_stylebox(
	ruleset: Ruleset = null,
	primary_color: Color = Color(-1, -1, -1),
	ui_scale: float = 1.0
) -> StyleBox:
	var r: Ruleset = ruleset if ruleset != null else _active_ruleset
	var col: Color = primary_color if primary_color.r >= 0.0 else _active_primary_color
	var tex: Texture2D = get_layered_ui_texture(r, "ui/topbar_cloth.png", "ui/topbar_trim.png", col)
	if tex != null:
		var sb: StyleBoxTexture = StyleBoxTexture.new()
		sb.texture = tex
		sb.texture_margin_left = 14.0
		sb.texture_margin_right = 14.0
		sb.texture_margin_top = 6.0
		sb.texture_margin_bottom = 6.0
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		return sb
	return make_panel_stylebox(r, col, ui_scale, 6)


static func make_button_stylebox(
	ruleset: Ruleset,
	primary_color: Color,
	state: String,
	accent_color: Color,
	ui_scale: float = 1.0
) -> StyleBox:
	var r: Ruleset = ruleset if ruleset != null else _active_ruleset
	var tint: Color = primary_color
	var mod_col: Color = Color(1.0, 1.0, 1.0, 1.0)
	match state:
		"hover":
			tint = primary_color.lightened(0.16)
			mod_col = Color(1.08, 1.06, 1.02, 1.0)
		"pressed":
			tint = primary_color.darkened(0.22)
			mod_col = Color(0.92, 0.88, 0.80, 1.0)
		"disabled":
			tint = primary_color.darkened(0.52)
			tint.s *= 0.45
			mod_col = Color(0.68, 0.70, 0.74, 0.86)
		_:
			tint = primary_color.lightened(0.05)

	var tex: Texture2D = get_layered_ui_texture(r, "ui/btn_cloth.png", "ui/btn_trim.png", tint)
	if tex != null:
		var sb: StyleBoxTexture = StyleBoxTexture.new()
		sb.texture = tex
		# Ultra-thin 2px bronze hairline border + 6px micro corner -> zero text overlap!
		sb.texture_margin_left = 8.0
		sb.texture_margin_right = 8.0
		sb.texture_margin_top = 6.0
		sb.texture_margin_bottom = 6.0
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.modulate_color = mod_col
		sb.content_margin_left = roundf(12.0 * ui_scale)
		sb.content_margin_right = roundf(12.0 * ui_scale)
		sb.content_margin_top = roundf(6.0 * ui_scale)
		sb.content_margin_bottom = roundf(6.0 * ui_scale)
		return sb

	match state:
		"hover":
			return _make_btn_box(primary_color.lightened(0.18), accent_color, 1, ui_scale)
		"pressed":
			return _make_btn_box(accent_color.darkened(0.25), accent_color, 2, ui_scale)
		"disabled":
			return _make_btn_box(Color(0.10, 0.13, 0.18), Color(0.20, 0.24, 0.30), 1, ui_scale)
		_:
			return _make_btn_box(primary_color.lightened(0.05), Color(0.54, 0.47, 0.30), 1, ui_scale)


static func make_slot_button_stylebox(
	ruleset: Ruleset = null,
	state: String = "normal",
	accent_color: Color = Color(0.95, 0.76, 0.12),
	primary_color: Color = Color(-1, -1, -1)
) -> StyleBox:
	## Sleek thin-rimmed patinated-bronze slot tile for the Context Drawer right-side Large Icon Grid!
	var r: Ruleset = ruleset if ruleset != null else _active_ruleset
	var col: Color = primary_color if primary_color.r >= 0.0 else _active_primary_color
	var slot_tex: Texture2D = _load_ui_single_texture(r, "ui/slot_frame.png")
	if slot_tex != null:
		var sb: StyleBoxTexture = StyleBoxTexture.new()
		sb.texture = slot_tex
		sb.texture_margin_left = 9.0
		sb.texture_margin_right = 9.0
		sb.texture_margin_top = 9.0
		sb.texture_margin_bottom = 9.0
		sb.content_margin_left = 4.0
		sb.content_margin_right = 4.0
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		match state:
			"hover":
				sb.modulate_color = Color(1.22, 1.18, 1.06, 1.0)
			"pressed":
				sb.modulate_color = Color(1.32, 1.20, 0.88, 1.0)
			"active":
				sb.modulate_color = Color(1.28, 1.18, 0.86, 1.0)
			"disabled":
				sb.modulate_color = Color(0.55, 0.58, 0.62, 0.78)
			_:
				sb.modulate_color = Color(1.04, 1.03, 1.0, 0.98)
		return sb

	var fb: StyleBoxFlat = StyleBoxFlat.new()
	fb.bg_color = col.darkened(0.38) if state == "normal" else (accent_color.darkened(0.35) if state == "active" else col.lightened(0.14))
	fb.border_color = accent_color if (state == "hover" or state == "pressed" or state == "active") else Color(0.54, 0.47, 0.30)
	fb.set_border_width_all(1)
	fb.set_corner_radius_all(6)
	fb.set_content_margin_all(4)
	return fb


static func style_slot_icon_button(btn: Button, active_accent: Color = Color(0, 0, 0, 0), ruleset: Ruleset = null) -> void:
	if btn == null:
		return
	var is_active: bool = active_accent.a > 0.05
	var acc: Color = active_accent if is_active else Color(0.95, 0.76, 0.12)
	btn.add_theme_stylebox_override("normal", make_slot_button_stylebox(ruleset, "active" if is_active else "normal", acc))
	btn.add_theme_stylebox_override("hover", make_slot_button_stylebox(ruleset, "hover", acc))
	btn.add_theme_stylebox_override("pressed", make_slot_button_stylebox(ruleset, "pressed", acc))
	btn.add_theme_stylebox_override("focus", make_slot_button_stylebox(ruleset, "hover", acc))
	btn.add_theme_stylebox_override("disabled", make_slot_button_stylebox(ruleset, "disabled", acc))
	btn.add_theme_color_override("font_color", Color(1.0, 0.97, 0.86))


static func style_frameless_plaque_button(btn: Button, highlight_color: Color = Color(0.0, 0.0, 0.0, 0.0)) -> void:
	## Zero-padding frameless button style where the broad sculpted plaque icon IS the button!
	if btn == null:
		return
	var has_hi: bool = highlight_color.a > 0.05

	var norm: StyleBoxFlat = StyleBoxFlat.new()
	norm.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	norm.set_content_margin_all(0)
	if has_hi:
		norm.border_color = highlight_color
		norm.set_border_width_all(2)
		norm.set_corner_radius_all(6)
		norm.shadow_color = Color(highlight_color.r, highlight_color.g, highlight_color.b, 0.45)
		norm.shadow_size = 4
	else:
		norm.set_border_width_all(0)

	var hov: StyleBoxFlat = StyleBoxFlat.new()
	hov.bg_color = Color(1.0, 0.95, 0.72, 0.12)
	hov.border_color = highlight_color.lightened(0.2) if has_hi else Color(0.96, 0.82, 0.34, 0.92)
	hov.set_border_width_all(2)
	hov.set_corner_radius_all(6)
	hov.set_content_margin_all(0)

	var prs: StyleBoxFlat = StyleBoxFlat.new()
	prs.bg_color = Color(1.0, 0.86, 0.35, 0.24)
	prs.border_color = Color(1.0, 0.95, 0.74, 1.0)
	prs.set_border_width_all(2)
	prs.set_corner_radius_all(6)
	prs.set_content_margin_all(0)

	var dis: StyleBoxFlat = StyleBoxFlat.new()
	dis.bg_color = Color(0.02, 0.04, 0.08, 0.42)
	dis.set_border_width_all(0)
	dis.set_corner_radius_all(6)
	dis.set_content_margin_all(0)

	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", prs)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_stylebox_override("disabled", dis)
	btn.add_theme_color_override("icon_normal_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.add_theme_color_override("icon_hover_color", Color(1.12, 1.10, 1.04, 1.0))
	btn.add_theme_color_override("icon_pressed_color", Color(0.88, 0.84, 0.76, 1.0))
	btn.add_theme_color_override("icon_disabled_color", Color(0.50, 0.54, 0.60, 0.62))


static func style_primary_button(btn: Button, accent_color: Color = Color(0.95, 0.76, 0.12)) -> void:
	if btn == null:
		return
	var gold_tex: Texture2D = _load_ui_single_texture(_active_ruleset, "ui/btn_gold.png")
	# Use burnished hammered gold texture for warm gold/amber accents, or richly tinted layered cloth+bronze for teal/green/red accents!
	var is_warm_gold: bool = (accent_color.r > 0.72 and accent_color.g > 0.52 and accent_color.b < 0.42)
	if gold_tex != null and is_warm_gold:
		var n_sb: StyleBoxTexture = _make_tex_btn_box(gold_tex, Color(1.0, 1.0, 1.0, 1.0))
		var h_sb: StyleBoxTexture = _make_tex_btn_box(gold_tex, Color(1.10, 1.08, 1.02, 1.0))
		var p_sb: StyleBoxTexture = _make_tex_btn_box(gold_tex, Color(0.88, 0.82, 0.72, 1.0))
		btn.add_theme_stylebox_override("normal", n_sb)
		btn.add_theme_stylebox_override("hover", h_sb)
		btn.add_theme_stylebox_override("pressed", p_sb)
		btn.add_theme_stylebox_override("focus", h_sb)
		btn.add_theme_color_override("font_color", Color(0.11, 0.06, 0.02))
		btn.add_theme_color_override("font_hover_color", Color(0.06, 0.03, 0.01))
		btn.add_theme_color_override("font_pressed_color", Color(0.14, 0.08, 0.02))
		btn.add_theme_color_override("icon_normal_color", Color(1.0, 1.0, 1.0, 1.0))
		btn.add_theme_color_override("icon_hover_color", Color(1.08, 1.06, 1.02, 1.0))
		btn.add_theme_color_override("icon_pressed_color", Color(0.90, 0.86, 0.78, 1.0))
		btn.add_theme_constant_override("outline_size", 0)
		return

	var cloth_tex: Texture2D = get_layered_ui_texture(_active_ruleset, "ui/btn_cloth.png", "ui/btn_trim.png", accent_color.darkened(0.36))
	if cloth_tex != null:
		var n_c: StyleBoxTexture = _make_tex_btn_box(cloth_tex, Color(1.04, 1.04, 1.04, 1.0))
		var h_c: StyleBoxTexture = _make_tex_btn_box(cloth_tex, Color(1.14, 1.13, 1.10, 1.0))
		var p_c: StyleBoxTexture = _make_tex_btn_box(cloth_tex, Color(0.88, 0.86, 0.84, 1.0))
		btn.add_theme_stylebox_override("normal", n_c)
		btn.add_theme_stylebox_override("hover", h_c)
		btn.add_theme_stylebox_override("pressed", p_c)
		btn.add_theme_stylebox_override("focus", h_c)
		btn.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 0.96))
		btn.add_theme_constant_override("outline_size", 1)
		return

	var normal: StyleBoxFlat = _make_btn_box(accent_color.darkened(0.52), accent_color, 1)
	var hover: StyleBoxFlat = _make_btn_box(accent_color.darkened(0.38), accent_color.lightened(0.15), 2)
	var pressed: StyleBoxFlat = _make_btn_box(accent_color.darkened(0.22), Color(1, 1, 1), 2)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", Color(1.0, 0.98, 0.90))


static func clear_primary_button_style(btn: Button) -> void:
	if btn == null:
		return
	for k: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		btn.remove_theme_stylebox_override(k)
	for ck: String in ["font_color", "font_hover_color", "font_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_disabled_color"]:
		btn.remove_theme_color_override(ck)
	btn.remove_theme_constant_override("outline_size")


static func get_layered_ui_texture(
	ruleset: Ruleset,
	cloth_rel: String,
	trim_rel: String,
	tint_color: Color
) -> Texture2D:
	## Composites the grayscale woven bookcloth layer tinted by tint_color underneath
	## the untouched Patinated Verdigris Bronze trim layer, cached by (paths + hex color).
	if ruleset == null:
		return null
	var cloth_path: String = ruleset.resolve_asset(cloth_rel)
	var trim_path: String = ruleset.resolve_asset(trim_rel)
	if cloth_path.is_empty() or trim_path.is_empty():
		return null
	var tint_hex: String = tint_color.to_html(false)
	var cache_key: String = "%s|%s|%s" % [cloth_path, trim_path, tint_hex]
	if _composite_cache.has(cache_key):
		return _composite_cache[cache_key] as Texture2D

	var cloth_src: Image = _load_rgba8_image(cloth_path)
	var trim_src: Image = _load_rgba8_image(trim_path)
	if cloth_src == null or trim_src == null:
		return null

	var w: int = cloth_src.get_width()
	var h: int = cloth_src.get_height()
	if trim_src.get_width() != w or trim_src.get_height() != h:
		trim_src.resize(w, h, Image.INTERPOLATE_LANCZOS)
	var bytes: PackedByteArray = cloth_src.get_data()
	var cr: float = tint_color.r
	var cg: float = tint_color.g
	var cb: float = tint_color.b
	var n_bytes: int = bytes.size()
	var i: int = 0
	while i + 3 < n_bytes:
		var a_b: int = bytes[i + 3]
		if a_b > 0:
			var lum: float = float(bytes[i])
			bytes[i] = mini(255, int(lum * cr))
			bytes[i + 1] = mini(255, int(lum * cg))
			bytes[i + 2] = mini(255, int(lum * cb))
		i += 4

	var comp_img: Image = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes)
	comp_img.blend_rect(trim_src, Rect2i(0, 0, trim_src.get_width(), trim_src.get_height()), Vector2i.ZERO)
	var out_tex: ImageTexture = ImageTexture.create_from_image(comp_img)
	_composite_cache[cache_key] = out_tex
	return out_tex


static func get_ui_texture(rel_path: String, ruleset: Ruleset = null) -> Texture2D:
	var r: Ruleset = ruleset if ruleset != null else _active_ruleset
	return _load_ui_single_texture(r, rel_path)


static func make_borderless_hud_wash_stylebox(
	ruleset: Ruleset = null,
	primary_color: Color = Color(-1, -1, -1),
	edge_mode: String = "top"
) -> StyleBox:
	## H4 Borderless Smoked Dark Walnut & Gold-Leaf Wash (ZERO full rectangular border!)
	var r: Ruleset = ruleset if ruleset != null else _active_ruleset
	var col: Color = primary_color if primary_color.r >= 0.0 else _active_primary_color
	var tex: Texture2D = get_layered_ui_texture(r, "ui/topbar_cloth.png", "ui/topbar_trim.png", col)
	if tex != null and (edge_mode == "top" or edge_mode == "bottom"):
		var sb: StyleBoxTexture = StyleBoxTexture.new()
		sb.texture = tex
		sb.texture_margin_left = 18.0
		sb.texture_margin_right = 18.0
		sb.texture_margin_top = 4.0
		sb.texture_margin_bottom = 4.0
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.content_margin_left = 12.0
		sb.content_margin_right = 12.0
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		return sb
	var flat: StyleBoxFlat = StyleBoxFlat.new()
	flat.bg_color = col.darkened(0.45)
	flat.bg_color.a = 0.84
	flat.border_color = Color(0.84, 0.68, 0.34, 0.48)
	flat.set_border_width_all(0)
	if edge_mode == "top":
		flat.border_width_bottom = 1
	elif edge_mode == "bottom":
		flat.border_width_top = 1
	flat.set_corner_radius_all(8)
	flat.content_margin_left = 12.0
	flat.content_margin_right = 12.0
	flat.content_margin_top = 6.0
	flat.content_margin_bottom = 6.0
	return flat


static func _sync_plaque_face_colors(btn: Button, label_color: Color) -> void:
	## Keeps Godot's native Button icon/text suppressed when PlaqueFace renders them cleanly inside square plaques.
	var clear_col: Color = Color(0.0, 0.0, 0.0, 0.0)
	for ck: String in [
		"font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color",
		"font_outline_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color",
		"icon_focus_color", "icon_disabled_color"
	]:
		btn.add_theme_color_override(ck, clear_col)
	btn.add_theme_constant_override("outline_size", 0)
	var plbl: Label = btn.get_node_or_null("PlaqueFace/PlaqueLabel") as Label
	if plbl != null:
		plbl.add_theme_color_override("font_color", label_color)


static func style_cartouche_coin_button(btn: Button, is_active: bool = false, ruleset: Ruleset = null) -> void:
	## H4 Sculpted Square Walnut & Hammered-Brass Riveted Action Plaque (matching Top Bar plaques!)
	if btn == null:
		return
	var r: Ruleset = ruleset if ruleset != null else _active_ruleset
	var plaque_norm: Texture2D = _load_ui_single_texture(r, "ui/cartouche_coin_active.png" if is_active else "ui/cartouche_coin.png")
	var plaque_hov: Texture2D = _load_ui_single_texture(r, "ui/cartouche_coin_active.png")
	if plaque_hov == null:
		plaque_hov = plaque_norm
	if plaque_norm != null:
		var mk := func(tex: Texture2D, mod_c: Color) -> StyleBoxTexture:
			var sb: StyleBoxTexture = StyleBoxTexture.new()
			sb.texture = tex
			sb.modulate_color = mod_c
			sb.content_margin_left = 4.0
			sb.content_margin_right = 4.0
			sb.content_margin_top = 4.0
			sb.content_margin_bottom = 4.0
			return sb
		btn.add_theme_stylebox_override("normal", mk.call(plaque_norm, Color(1.0, 1.0, 1.0, 1.0)))
		btn.add_theme_stylebox_override("hover", mk.call(plaque_hov, Color(1.10, 1.07, 1.0, 1.0)))
		btn.add_theme_stylebox_override("pressed", mk.call(plaque_hov, Color(0.90, 0.85, 0.76, 1.0)))
		btn.add_theme_stylebox_override("focus", mk.call(plaque_norm, Color(1.06, 1.04, 0.98, 1.0)))
		btn.add_theme_stylebox_override("disabled", mk.call(plaque_norm, Color(0.56, 0.54, 0.50, 0.72)))
		if btn.get_meta("has_plaque_face", false):
			_sync_plaque_face_colors(btn, Color(1.0, 0.96, 0.80) if is_active else Color(0.98, 0.94, 0.80))
		else:
			btn.add_theme_color_override("font_color", Color(1.0, 0.95, 0.78) if is_active else Color(0.98, 0.93, 0.79))
			btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.88))
			btn.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.01, 0.95))
			btn.add_theme_constant_override("outline_size", 2)
		return
	style_slot_icon_button(btn, Color(0.92, 0.74, 0.28) if is_active else Color(0, 0, 0, 0), r)


static func style_square_icon_plaque_button(btn: Button, is_active: bool = false, ruleset: Ruleset = null) -> void:
	## H4 Open-Interior Square Walnut & Brass Plaque (NO horizontal nameplate divider bar) for icon/symbol buttons (+, -, Zoom, Collapse, Close).
	if btn == null:
		return
	var r: Ruleset = ruleset if ruleset != null else _active_ruleset
	var tex: Texture2D = _load_ui_single_texture(r, "ui/slot_frame.png")
	if tex == null:
		style_cartouche_coin_button(btn, is_active, r)
		return
	var has_icon_only: bool = btn.icon != null and btn.text.is_empty()
	var pad: float = 9.0 if has_icon_only else 4.0
	var mk := func(mod_c: Color) -> StyleBoxTexture:
		var sb: StyleBoxTexture = StyleBoxTexture.new()
		sb.texture = tex
		sb.modulate_color = mod_c
		sb.content_margin_left = pad
		sb.content_margin_right = pad
		sb.content_margin_top = pad
		sb.content_margin_bottom = pad
		return sb
	var base_mod: Color = Color(1.14, 1.06, 0.88, 1.0) if is_active else Color(1.0, 1.0, 1.0, 1.0)
	btn.add_theme_stylebox_override("normal", mk.call(base_mod))
	btn.add_theme_stylebox_override("hover", mk.call(Color(1.16, 1.12, 1.02, 1.0)))
	btn.add_theme_stylebox_override("pressed", mk.call(Color(0.88, 0.84, 0.76, 1.0)))
	btn.add_theme_stylebox_override("focus", mk.call(Color(1.06, 1.04, 0.98, 1.0)))
	btn.add_theme_stylebox_override("disabled", mk.call(Color(0.54, 0.52, 0.48, 0.68)))
	btn.add_theme_color_override("font_color", Color(0.99, 0.94, 0.78))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.88))
	btn.add_theme_color_override("font_pressed_color", Color(0.98, 0.90, 0.70))
	btn.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.01, 0.95))
	btn.add_theme_constant_override("outline_size", 2)


static func style_sunburst_fab(btn: Button, tint_color: Color = Color(1.0, 1.0, 1.0), ruleset: Ruleset = null) -> void:
	## H4 Royal Gilded 24k Gold-Studded Square Cartouche Seal for END TURN / Priority Action FAB!
	if btn == null:
		return
	var r: Ruleset = ruleset if ruleset != null else _active_ruleset
	var tex: Texture2D = _load_ui_single_texture(r, "ui/sunburst_endturn.png")
	if tex != null:
		var mk := func(mod_c: Color) -> StyleBoxTexture:
			var sb: StyleBoxTexture = StyleBoxTexture.new()
			sb.texture = tex
			sb.modulate_color = mod_c
			sb.content_margin_left = 6.0
			sb.content_margin_right = 6.0
			sb.content_margin_top = 6.0
			sb.content_margin_bottom = 6.0
			return sb
		btn.add_theme_stylebox_override("normal", mk.call(tint_color))
		btn.add_theme_stylebox_override("hover", mk.call(tint_color * Color(1.10, 1.07, 1.02, 1.0)))
		btn.add_theme_stylebox_override("pressed", mk.call(tint_color * Color(0.88, 0.83, 0.74, 1.0)))
		btn.add_theme_stylebox_override("focus", mk.call(tint_color * Color(1.04, 1.02, 0.98, 1.0)))
		btn.add_theme_stylebox_override("disabled", mk.call(Color(0.56, 0.54, 0.50, 0.74)))
		if btn.get_meta("has_plaque_face", false):
			_sync_plaque_face_colors(btn, Color(1.0, 0.97, 0.84))
		else:
			btn.add_theme_color_override("font_color", Color(1.0, 0.98, 0.88))
			btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 0.96))
			btn.add_theme_color_override("font_pressed_color", Color(0.98, 0.90, 0.70))
			btn.add_theme_color_override("font_outline_color", Color(0.06, 0.03, 0.01, 0.98))
			btn.add_theme_constant_override("outline_size", 3)
		return
	style_primary_button(btn, Color(0.92, 0.74, 0.24))


static func style_cta_banner_button(btn: Button, ruleset: Ruleset = null) -> void:
	## M2 Sculpted Hammered-Brass Cartouche Scroll Banner for Main Menu hero CTA!
	## Uses high-contrast luminous ivory ink with dark espresso outline over burnished bronze.
	if btn == null:
		return
	var r: Ruleset = ruleset if ruleset != null else _active_ruleset
	var tex: Texture2D = _load_ui_single_texture(r, "ui/menu_cta_banner.png")
	if tex != null:
		var mk := func(mod_c: Color) -> StyleBoxTexture:
			var sb: StyleBoxTexture = StyleBoxTexture.new()
			sb.texture = tex
			sb.modulate_color = mod_c
			sb.content_margin_left = 44.0
			sb.content_margin_right = 44.0
			sb.content_margin_top = 10.0
			sb.content_margin_bottom = 10.0
			return sb
		btn.add_theme_stylebox_override("normal", mk.call(Color(0.84, 0.77, 0.68, 1.0)))
		btn.add_theme_stylebox_override("hover", mk.call(Color(0.98, 0.92, 0.82, 1.0)))
		btn.add_theme_stylebox_override("pressed", mk.call(Color(0.74, 0.66, 0.56, 1.0)))
		btn.add_theme_stylebox_override("focus", mk.call(Color(0.95, 0.88, 0.78, 1.0)))
		btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.99, 0.92))
		btn.add_theme_color_override("font_pressed_color", Color(0.98, 0.88, 0.64))
		btn.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.01, 0.98))
		btn.add_theme_constant_override("outline_size", 3)
		apply_display_font(btn, r)
		return
	style_primary_button(btn, Color(0.92, 0.74, 0.24))


static func style_borderless_menu_strip(btn: Button, accent: Color = Color(0.86, 0.70, 0.36)) -> void:
	## M2 Borderless Smoked-Ink Menu Strip with delicate antique gold hairline underneath (ZERO box outline!)
	if btn == null:
		return
	var norm: StyleBoxFlat = StyleBoxFlat.new()
	norm.bg_color = Color(0.08, 0.05, 0.03, 0.56)
	norm.border_color = Color(accent.r, accent.g, accent.b, 0.42)
	norm.set_border_width_all(0)
	norm.border_width_bottom = 1
	norm.set_corner_radius_all(4)
	norm.content_margin_left = 18.0
	norm.content_margin_right = 18.0
	norm.content_margin_top = 8.0
	norm.content_margin_bottom = 8.0

	var hov: StyleBoxFlat = norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color(0.20, 0.13, 0.07, 0.78)
	hov.border_color = Color(accent.r, accent.g, accent.b, 0.92)
	hov.border_width_bottom = 2

	var prs: StyleBoxFlat = norm.duplicate() as StyleBoxFlat
	prs.bg_color = Color(0.28, 0.18, 0.09, 0.88)
	prs.border_color = Color(1.0, 0.92, 0.66, 1.0)
	prs.border_width_bottom = 2

	var dis: StyleBoxFlat = norm.duplicate() as StyleBoxFlat
	dis.bg_color = Color(0.06, 0.04, 0.03, 0.36)
	dis.border_color = Color(0.45, 0.38, 0.28, 0.25)

	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", prs)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_stylebox_override("disabled", dis)
	btn.add_theme_color_override("font_color", Color(0.97, 0.92, 0.80))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.97, 0.88))
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.90, 0.62))
	btn.add_theme_color_override("font_disabled_color", Color(0.56, 0.50, 0.42))
	btn.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.90))
	btn.add_theme_constant_override("outline_size", 2)


static func style_quill_choice_button(btn: Button, accent_col: Color = Color(0.86, 0.68, 0.32)) -> void:
	## E4 Sculpted Dark-Walnut & Antique-Brass Chronicle Choice Plaque with bold moral-mark spine!
	if btn == null:
		return
	var norm: StyleBoxFlat = StyleBoxFlat.new()
	norm.bg_color = Color(0.11, 0.075, 0.048, 0.84)
	norm.border_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.72)
	norm.border_width_left = 5
	norm.border_width_top = 1
	norm.border_width_right = 1
	norm.border_width_bottom = 2
	norm.set_corner_radius_all(6)
	norm.shadow_color = Color(0.02, 0.01, 0.005, 0.52)
	norm.shadow_size = 5
	norm.shadow_offset = Vector2(0, 2)
	norm.content_margin_left = 14.0
	norm.content_margin_right = 14.0
	norm.content_margin_top = 8.0
	norm.content_margin_bottom = 8.0

	var hov: StyleBoxFlat = norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color(0.20, 0.135, 0.078, 0.94)
	hov.border_color = Color(minf(1.0, accent_col.r + 0.12), minf(1.0, accent_col.g + 0.10), minf(1.0, accent_col.b + 0.08), 1.0)
	hov.border_width_left = 6
	hov.border_width_top = 2
	hov.border_width_bottom = 2

	var prs: StyleBoxFlat = norm.duplicate() as StyleBoxFlat
	prs.bg_color = Color(0.26, 0.17, 0.09, 0.98)
	prs.border_color = Color(1.0, 0.90, 0.60, 1.0)
	prs.border_width_left = 6
	prs.border_width_bottom = 2

	var dis: StyleBoxFlat = norm.duplicate() as StyleBoxFlat
	dis.bg_color = Color(0.07, 0.05, 0.04, 0.48)
	dis.border_color = Color(0.45, 0.36, 0.26, 0.28)
	dis.shadow_size = 0

	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", prs)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_stylebox_override("disabled", dis)
	btn.add_theme_color_override("font_color", Color(0.98, 0.94, 0.83))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.90))
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.90, 0.64))
	btn.add_theme_color_override("font_disabled_color", Color(0.54, 0.48, 0.42))
	btn.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.94))
	btn.add_theme_constant_override("outline_size", 2)


static func _load_ui_single_texture_with_fallback(ruleset: Ruleset, rel_path: String) -> Texture2D:
	var r: Ruleset = ruleset if ruleset != null else _active_ruleset
	var tex: Texture2D = _load_ui_single_texture(r, rel_path)
	if tex != null:
		return tex
	var fallback_res: String = "res://mods/base_empire/assets/" + rel_path
	if _composite_cache.has(fallback_res):
		return _composite_cache[fallback_res] as Texture2D
	var fb_tex: Texture2D = UnitSpriteLibrary._load_texture_from_path(fallback_res)
	if fb_tex != null:
		_composite_cache[fallback_res] = fb_tex
	return fb_tex


static func get_tree_folio_texture(ruleset: Ruleset = null) -> Texture2D:
	return _load_ui_single_texture_with_fallback(ruleset, "ui/tree_p4_folio_bg.png")


static func get_tree_vellum_card_texture(gold_filigree: bool = false, ruleset: Ruleset = null) -> Texture2D:
	var rel: String = "ui/tree_p4_vellum_card_gold.png" if gold_filigree else "ui/tree_p4_vellum_card.png"
	return _load_ui_single_texture_with_fallback(ruleset, rel)


static func get_tree_era_plaque_texture(ruleset: Ruleset = null) -> Texture2D:
	return _load_ui_single_texture_with_fallback(ruleset, "ui/tree_p4_era_plaque.png")


static func get_tree_wax_seal_texture(ruleset: Ruleset = null) -> Texture2D:
	return _load_ui_single_texture_with_fallback(ruleset, "ui/tree_p4_wax_seal.png")


static func get_e4_parchment_option_texture(gold_filigree: bool = false, ruleset: Ruleset = null) -> Texture2D:
	var rel: String = "ui/e4_parchment_option_gold.png" if gold_filigree else "ui/e4_parchment_option.png"
	var tex: Texture2D = _load_ui_single_texture_with_fallback(ruleset, rel)
	if tex != null:
		return tex
	return get_tree_vellum_card_texture(gold_filigree, ruleset)


static func make_e4_parchment_stylebox(
	gold_filigree: bool = false,
	modulate_col: Color = Color(1.0, 1.0, 1.0, 1.0),
	pad_lr: float = 22.0,
	pad_tb: float = 14.0,
	ruleset: Ruleset = null
) -> StyleBox:
	## Hand-aged deckled paper parchment 9-patch StyleBoxTexture for Event options & Chronicle cards.
	var tex: Texture2D = get_e4_parchment_option_texture(gold_filigree, ruleset)
	if tex != null:
		var sb: StyleBoxTexture = StyleBoxTexture.new()
		sb.texture = tex
		sb.texture_margin_left = 48.0 if gold_filigree else 34.0
		sb.texture_margin_right = 48.0 if gold_filigree else 34.0
		sb.texture_margin_top = 40.0 if gold_filigree else 26.0
		sb.texture_margin_bottom = 40.0 if gold_filigree else 26.0
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.modulate_color = modulate_col
		sb.content_margin_left = pad_lr
		sb.content_margin_right = pad_lr
		sb.content_margin_top = pad_tb
		sb.content_margin_bottom = pad_tb
		return sb
	var fb: StyleBoxFlat = StyleBoxFlat.new()
	fb.bg_color = Color(0.90 * modulate_col.r, 0.83 * modulate_col.g, 0.69 * modulate_col.b, 0.96 * modulate_col.a)
	fb.border_color = Color(0.64, 0.48, 0.22, 0.92) if gold_filigree else Color(0.42, 0.31, 0.19, 0.88)
	fb.set_border_width_all(2)
	fb.set_corner_radius_all(4)
	fb.content_margin_left = pad_lr
	fb.content_margin_right = pad_lr
	fb.content_margin_top = pad_tb
	fb.content_margin_bottom = pad_tb
	return fb


static func style_parchment_choice_button(
	btn: Button,
	is_gilded: bool = false,
	is_disabled: bool = false,
	ruleset: Ruleset = null,
	hide_base_text: bool = false,
	pad_lr: float = 22.0,
	pad_tb: float = 13.0
) -> void:
	## Authentic aged deckled paper parchment choice card (zero code-generated flat boxes!).
	if btn == null:
		return
	var norm_mod: Color = Color(0.80, 0.75, 0.68, 0.86) if is_disabled else (Color(1.03, 1.00, 0.95, 1.0) if is_gilded else Color(0.99, 0.97, 0.93, 0.99))
	var hov_mod: Color = Color(1.07, 1.04, 0.97, 1.0)
	var prs_mod: Color = Color(0.93, 0.89, 0.82, 1.0)
	var dis_mod: Color = Color(0.76, 0.71, 0.64, 0.84)

	var norm: StyleBox = make_e4_parchment_stylebox(is_gilded, norm_mod, pad_lr, pad_tb, ruleset)
	var hov: StyleBox = make_e4_parchment_stylebox(true, hov_mod, pad_lr, pad_tb, ruleset)
	var prs: StyleBox = make_e4_parchment_stylebox(true, prs_mod, pad_lr, pad_tb, ruleset)
	var dis: StyleBox = make_e4_parchment_stylebox(false, dis_mod, pad_lr, pad_tb, ruleset)

	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", prs)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_stylebox_override("disabled", dis)

	if hide_base_text:
		var clear_c: Color = Color(0.0, 0.0, 0.0, 0.0)
		btn.add_theme_color_override("font_color", clear_c)
		btn.add_theme_color_override("font_hover_color", clear_c)
		btn.add_theme_color_override("font_pressed_color", clear_c)
		btn.add_theme_color_override("font_focus_color", clear_c)
		btn.add_theme_color_override("font_disabled_color", clear_c)
		btn.add_theme_constant_override("outline_size", 0)
	else:
		btn.add_theme_color_override("font_color", Color(0.14, 0.085, 0.045))
		btn.add_theme_color_override("font_hover_color", Color(0.09, 0.05, 0.02))
		btn.add_theme_color_override("font_pressed_color", Color(0.12, 0.06, 0.02))
		btn.add_theme_color_override("font_focus_color", Color(0.09, 0.05, 0.02))
		btn.add_theme_color_override("font_disabled_color", Color(0.42, 0.35, 0.28))
		btn.add_theme_constant_override("outline_size", 0)


static func make_cartographer_card_stylebox(
	accent_col: Color = Color(0.84, 0.68, 0.34),
	tint_col: Color = Color(0.145, 0.098, 0.060),
	pad_lr: float = 12.0,
	pad_tb: float = 9.0,
	left_stripe: int = 4
) -> StyleBoxFlat:
	## Unified H4/P4 Warm Roasted-Walnut & Antique-Brass modal card StyleBox (zero cold navy boxes!).
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	var warm_walnut: Color = Color(0.145, 0.098, 0.060, 0.95)
	var blended: Color = warm_walnut.lerp(Color(tint_col.r, tint_col.g, tint_col.b, 0.95), 0.34)
	# Clamp excessive cool-blue dominance so every card stays warm inside the cartographer atlas palette
	blended.b = minf(blended.b, blended.r * 0.88 + 0.03)
	blended.a = 0.95
	sb.bg_color = blended
	sb.border_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.88)
	sb.border_width_left = maxi(2, left_stripe)
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0.02, 0.012, 0.006, 0.42)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = pad_lr
	sb.content_margin_right = pad_lr
	sb.content_margin_top = pad_tb
	sb.content_margin_bottom = pad_tb
	return sb


static func draw_tree_folio_backdrop(
	canvas: Control,
	rect: Rect2,
	col_headers: Array[Dictionary],
	col_gap: float,
	eff: float,
	ruleset: Ruleset = null
) -> void:
	## Sample P4 Fire-Aged Imperial Folio backdrop: seamless smoked-sepia rag paper tile,
	## delicate meridian grid dividers, subtle alternating sepia column tone, and engraved
	## cartographic compass rose + astrolabe rhumb watermarks.
	var folio_tex: Texture2D = get_tree_folio_texture(ruleset)
	if folio_tex != null:
		var tw: float = maxf(256.0, float(folio_tex.get_width()))
		var th: float = maxf(256.0, float(folio_tex.get_height()))
		var y_cur: float = rect.position.y
		while y_cur < rect.end.y:
			var tile_h: float = minf(th, rect.end.y - y_cur)
			var x_cur: float = rect.position.x
			while x_cur < rect.end.x:
				var tile_w: float = minf(tw, rect.end.x - x_cur)
				var dst: Rect2 = Rect2(x_cur, y_cur, tile_w, tile_h)
				var src: Rect2 = Rect2(0.0, 0.0, tile_w, tile_h)
				canvas.draw_texture_rect_region(folio_tex, dst, src, Color(1.0, 1.0, 1.0, 1.0))
				x_cur += tw
			y_cur += th
	else:
		canvas.draw_rect(rect, Color(0.28, 0.21, 0.14, 1.0), true)

	# Subtle alternating column sepia glaze + engraved vertical meridian dividers
	for i: int in range(col_headers.size()):
		var ch: Dictionary = col_headers[i]
		var cx: float = float(ch["x"])
		var cw: float = float(ch["w"])
		var band_x: float = cx - col_gap * 0.48
		var band_w: float = cw + col_gap * 0.96
		if i % 2 == 1:
			canvas.draw_rect(Rect2(band_x, rect.position.y, band_w, rect.size.y), Color(0.07, 0.045, 0.022, 0.14), true)
		if i > 0:
			var div_x: float = band_x
			canvas.draw_line(Vector2(div_x, rect.position.y + 8.0 * eff), Vector2(div_x, rect.end.y - 8.0 * eff), Color(0.11, 0.07, 0.035, 0.36), maxf(1.0, 1.2 * eff))
			canvas.draw_line(Vector2(div_x + 1.5, rect.position.y + 8.0 * eff), Vector2(div_x + 1.5, rect.end.y - 8.0 * eff), Color(0.82, 0.68, 0.42, 0.10), 1.0)
			# Subtle engraved latitude ticks along column meridian
			var tick_step: float = maxf(54.0, 88.0 * eff)
			var ty: float = rect.position.y + 68.0 * eff
			while ty < rect.end.y - 24.0 * eff:
				canvas.draw_line(Vector2(div_x - 4.0 * eff, ty), Vector2(div_x + 4.0 * eff, ty), Color(0.14, 0.09, 0.04, 0.34), 1.0)
				ty += tick_step

	# Faint horizontal latitude cartographic guide lines across folio paper
	var lat_step: float = maxf(110.0, 168.0 * eff)
	var ly: float = rect.position.y + 86.0 * eff
	while ly < rect.end.y - 28.0 * eff:
		canvas.draw_line(Vector2(rect.position.x + 12.0, ly), Vector2(rect.end.x - 12.0, ly), Color(0.12, 0.08, 0.04, 0.16), 1.0)
		ly += lat_step

	# Engraved Cartographic Compass Rose watermarks (lower-left & upper-mid-right, like P4)
	var min_dim: float = minf(rect.size.x, rect.size.y)
	var r_big: float = clampf(min_dim * 0.24, 58.0 * eff, 138.0 * eff)
	_draw_engraved_compass_rose(
		canvas,
		Vector2(rect.position.x + maxf(r_big * 1.15, 110.0 * eff), rect.end.y - maxf(r_big * 0.92, 92.0 * eff)),
		r_big,
		eff
	)
	if rect.size.x > 640.0 * eff:
		var r_small: float = clampf(min_dim * 0.15, 42.0 * eff, 84.0 * eff)
		_draw_engraved_compass_rose(
			canvas,
			Vector2(rect.position.x + rect.size.x * 0.68, rect.position.y + maxf(r_small * 1.35, 118.0 * eff)),
			r_small,
			eff
		)

	# Delicate aged sepia edge-burn frame inside the folio border
	var burn: Color = Color(0.06, 0.035, 0.015, 0.36)
	canvas.draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 12.0), burn, true)
	canvas.draw_rect(Rect2(rect.position.x, rect.end.y - 12.0, rect.size.x, 12.0), burn, true)
	canvas.draw_rect(rect.grow(-3.0), Color(0.76, 0.60, 0.34, 0.24), false, 1.5)


static func _draw_engraved_compass_rose(canvas: Control, center: Vector2, radius: float, eff: float) -> void:
	var ink_col: Color = Color(0.11, 0.068, 0.032, 0.34)
	var gold_col: Color = Color(0.78, 0.63, 0.36, 0.16)
	var rhumb_col: Color = Color(0.12, 0.075, 0.035, 0.15)
	var sw: float = maxf(1.0, 1.3 * eff)

	# Radiating cartographic rhumb lines
	for k: int in range(16):
		var ang: float = float(k) * (TAU / 16.0)
		var outer_len: float = radius * (2.6 if (k % 2 == 0) else 1.7)
		canvas.draw_line(
			center + Vector2(cos(ang), sin(ang)) * (radius * 0.28),
			center + Vector2(cos(ang), sin(ang)) * outer_len,
			rhumb_col,
			1.0,
			true
		)

	# Double astrolabe outer rings & degree ticks
	canvas.draw_arc(center, radius, 0.0, TAU, 48, ink_col, sw * 1.35, true)
	canvas.draw_arc(center, radius * 0.88, 0.0, TAU, 48, ink_col, sw * 0.9, true)
	canvas.draw_arc(center, radius * 0.94, 0.0, TAU, 48, gold_col, sw * 0.8, true)
	canvas.draw_arc(center, radius * 0.42, 0.0, TAU, 32, ink_col, sw * 0.9, true)
	for t: int in range(32):
		var ta: float = float(t) * (TAU / 32.0)
		var r0: float = radius * (0.88 if (t % 2 == 0) else 0.91)
		canvas.draw_line(
			center + Vector2(cos(ta), sin(ta)) * r0,
			center + Vector2(cos(ta), sin(ta)) * radius,
			ink_col,
			1.0,
			true
		)

	# 8-point engraved compass star (4 major cardinal + 4 intercardinal needles)
	for p: int in range(8):
		var pa: float = float(p) * (TAU / 8.0) - PI * 0.5
		var is_major: bool = (p % 2 == 0)
		var tip_r: float = radius * (1.06 if is_major else 0.74)
		var shoulder_r: float = radius * (0.20 if is_major else 0.15)
		var dir: Vector2 = Vector2(cos(pa), sin(pa))
		var perp: Vector2 = Vector2(-dir.y, dir.x)
		var tip: Vector2 = center + dir * tip_r
		var left_pt: Vector2 = center + perp * shoulder_r
		var right_pt: Vector2 = center - perp * shoulder_r
		# Split-shaded heraldic needle (dark ink half + subtle antique brass half)
		canvas.draw_colored_polygon(PackedVector2Array([center, tip, left_pt]), Color(0.11, 0.068, 0.032, 0.30 if is_major else 0.22))
		canvas.draw_colored_polygon(PackedVector2Array([center, tip, right_pt]), Color(0.76, 0.62, 0.36, 0.14 if is_major else 0.10))
		canvas.draw_polyline(PackedVector2Array([left_pt, tip, right_pt]), ink_col, maxf(1.0, 1.1 * eff), true)

	canvas.draw_circle(center, radius * 0.08, Color(0.14, 0.09, 0.04, 0.42))
	canvas.draw_arc(center, radius * 0.08, 0.0, TAU, 16, gold_col, 1.0, true)


static func draw_tree_era_plaque(
	canvas: Control,
	rect: Rect2,
	label: String,
	eff: float,
	base_font_sz: int,
	ruleset: Ruleset = null
) -> void:
	## Sample P4 Hammered Antique Brass & Burnished Bronze Cartouche Era Plaque.
	## Uses crisp horizontal 3-slice drawing so filigree wings never stretch, and
	## auto-fits display typography strictly inside the brass center band (zero overflow!).
	var plaque_tex: Texture2D = get_tree_era_plaque_texture(ruleset)
	var wing_dst: float = clampf(rect.size.y * 0.62, 20.0, rect.size.x * 0.20)
	if plaque_tex != null:
		var tw: float = float(plaque_tex.get_width())
		var th: float = float(plaque_tex.get_height())
		var wing_src: float = roundf(tw * 0.145)
		var mid_src_w: float = maxf(4.0, tw - wing_src * 2.0)
		var mid_dst_w: float = maxf(4.0, rect.size.x - wing_dst * 2.0)
		# Left filigree end
		canvas.draw_texture_rect_region(
			plaque_tex,
			Rect2(rect.position.x, rect.position.y, wing_dst, rect.size.y),
			Rect2(0.0, 0.0, wing_src, th)
		)
		# Center hammered brass band
		canvas.draw_texture_rect_region(
			plaque_tex,
			Rect2(rect.position.x + wing_dst, rect.position.y, mid_dst_w, rect.size.y),
			Rect2(wing_src, 0.0, mid_src_w, th)
		)
		# Right filigree end
		canvas.draw_texture_rect_region(
			plaque_tex,
			Rect2(rect.end.x - wing_dst, rect.position.y, wing_dst, rect.size.y),
			Rect2(tw - wing_src, 0.0, wing_src, th)
		)
	else:
		canvas.draw_rect(rect, Color(0.55, 0.43, 0.25, 0.96), true)
		canvas.draw_rect(rect, Color(0.24, 0.16, 0.08, 0.96), false, 2.0)

	var disp_font: Font = get_display_font(ruleset)
	if disp_font == null:
		disp_font = ThemeDB.fallback_font
	var text_up: String = label.to_upper()
	var max_text_w: float = maxf(40.0, rect.size.x - wing_dst * 2.0 - 16.0 * eff)
	var fs: int = clampi(base_font_sz, 11, 24)
	var ts: Vector2 = disp_font.get_string_size(text_up, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
	while fs > 10 and ts.x > max_text_w:
		fs -= 1
		ts = disp_font.get_string_size(text_up, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
	var tx: float = rect.position.x + (rect.size.x - ts.x) * 0.5
	var ty: float = rect.position.y + (rect.size.y + disp_font.get_ascent(fs) * 0.72) * 0.5
	# Subtle engraved brass highlight underneath + bold roasted espresso ink lettering
	canvas.draw_string(disp_font, Vector2(tx, ty + 1.0), text_up, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.98, 0.88, 0.62, 0.48))
	canvas.draw_string(disp_font, Vector2(tx, ty), text_up, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.11, 0.065, 0.03, 0.98))


static func style_tree_vellum_card(
	btn: Button,
	state_str: String,
	branch_col: Color,
	is_selected: bool = false,
	ruleset: Ruleset = null
) -> void:
	## Sample P4 Cream Vellum Scroll & Gilded Gold-Leaf Filigree 9-patch node card styler.
	var use_gold: bool = is_selected or state_str in ["researching", "affordable", "completed", "adopted"]
	var tex: Texture2D = get_tree_vellum_card_texture(use_gold, ruleset)
	var mod_c: Color = Color(1.0, 0.99, 0.96, 1.0)
	match state_str:
		"completed", "adopted":
			mod_c = Color(0.95, 1.00, 0.92, 1.0)
		"researching", "affordable":
			mod_c = Color(1.06, 1.02, 0.92, 1.0)
		"queued":
			mod_c = Color(0.92, 0.99, 1.00, 1.0)
		"available":
			mod_c = Color(1.00, 0.98, 0.94, 1.0)
		"exclusive_locked":
			mod_c = Color(0.84, 0.72, 0.69, 0.96)
		_:
			mod_c = Color(0.80, 0.75, 0.67, 0.96)
	if is_selected:
		mod_c = Color(minf(1.14, mod_c.r * 1.07), minf(1.12, mod_c.g * 1.05), minf(1.04, mod_c.b * 1.00), 1.0)

	var sb_key: String = "%d|%s|%d|%s|%d" % [
		1 if use_gold else 0,
		state_str,
		1 if is_selected else 0,
		branch_col.to_html(false) if (tex == null and state_str == "available") else "",
		tex.get_instance_id() if tex != null else 0,
	]
	var sbs: Array = _tree_card_sb_cache.get(sb_key, []) as Array
	if sbs.size() == 3:
		btn.add_theme_stylebox_override("normal", sbs[0] as StyleBox)
		btn.add_theme_stylebox_override("hover", sbs[1] as StyleBox)
		btn.add_theme_stylebox_override("focus", sbs[1] as StyleBox)
		btn.add_theme_stylebox_override("pressed", sbs[2] as StyleBox)
	elif tex != null:
		var m_lr: float = 28.0 if use_gold else 20.0
		var m_tb: float = 22.0 if use_gold else 18.0
		var mk := func(mc: Color) -> StyleBoxTexture:
			var sb: StyleBoxTexture = StyleBoxTexture.new()
			sb.texture = tex
			sb.texture_margin_left = m_lr
			sb.texture_margin_right = m_lr
			sb.texture_margin_top = m_tb
			sb.texture_margin_bottom = m_tb
			sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
			sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
			sb.modulate_color = mc
			sb.content_margin_left = 0.0
			sb.content_margin_right = 0.0
			sb.content_margin_top = 0.0
			sb.content_margin_bottom = 0.0
			return sb
		var hi_c: Color = Color(minf(1.16, mod_c.r * 1.06), minf(1.14, mod_c.g * 1.05), minf(1.08, mod_c.b * 1.03), 1.0)
		var prs_c: Color = Color(mod_c.r * 0.94, mod_c.g * 0.92, mod_c.b * 0.88, 1.0)
		var sb_n: StyleBox = mk.call(mod_c)
		var sb_h: StyleBox = mk.call(hi_c)
		var sb_p: StyleBox = mk.call(prs_c)
		if _tree_card_sb_cache.size() < 256:
			_tree_card_sb_cache[sb_key] = [sb_n, sb_h, sb_p]
		btn.add_theme_stylebox_override("normal", sb_n)
		btn.add_theme_stylebox_override("hover", sb_h)
		btn.add_theme_stylebox_override("focus", sb_h)
		btn.add_theme_stylebox_override("pressed", sb_p)
	else:
		# Clean cream-vellum fallback for sprite-less Total Conversion mods
		var bg: Color = Color(0.90 * mod_c.r, 0.84 * mod_c.g, 0.72 * mod_c.b, 0.98)
		var border: Color = Color(0.76, 0.58, 0.24, 1.0) if use_gold else Color(0.42, 0.30, 0.17, 0.95)
		if state_str == "available":
			border = branch_col.darkened(0.20)
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(3 if use_gold else 2)
		sb.set_corner_radius_all(5)
		sb.shadow_color = Color(0.04, 0.02, 0.01, 0.45)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(1, 2)
		var sb_hi: StyleBoxFlat = sb.duplicate() as StyleBoxFlat
		sb_hi.bg_color = bg.lightened(0.06)
		if _tree_card_sb_cache.size() < 256:
			_tree_card_sb_cache[sb_key] = [sb, sb_hi, sb_hi]
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb_hi)
		btn.add_theme_stylebox_override("focus", sb_hi)
		btn.add_theme_stylebox_override("pressed", sb_hi)

	var clear_col: Color = Color(0.0, 0.0, 0.0, 0.0)
	btn.add_theme_color_override("font_color", clear_col)
	btn.add_theme_color_override("font_hover_color", clear_col)
	btn.add_theme_color_override("font_pressed_color", clear_col)
	btn.add_theme_color_override("font_focus_color", clear_col)


static func make_tree_inspector_stylebox() -> StyleBoxFlat:
	## Sample P4 Dark Roasted Walnut & Antique Burnished Brass Folio Inspector Plaque.
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.115, 0.078, 0.048, 0.97)
	sb.border_color = Color(0.76, 0.59, 0.30, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	sb.shadow_color = Color(0.03, 0.015, 0.005, 0.55)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 2)
	return sb


static func _load_ui_single_texture(ruleset: Ruleset, rel_path: String) -> Texture2D:
	if ruleset == null:
		return null
	var full_p: String = ruleset.resolve_asset(rel_path)
	if full_p.is_empty():
		return null
	if _composite_cache.has(full_p):
		return _composite_cache[full_p] as Texture2D
	var tex: Texture2D = UnitSpriteLibrary._load_texture_from_path(full_p)
	if tex != null:
		_composite_cache[full_p] = tex
	return tex


static func _load_rgba8_image(path: String) -> Image:
	if _raw_img_cache.has(path):
		return _raw_img_cache[path] as Image
	var tex: Texture2D = UnitSpriteLibrary._load_texture_from_path(path)
	if tex == null:
		return null
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return null
	if img.is_compressed():
		img.decompress()
	if img.has_mipmaps():
		img.clear_mipmaps()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	_raw_img_cache[path] = img
	return img


static func _make_tex_btn_box(tex: Texture2D, mod_col: Color) -> StyleBoxTexture:
	var sb: StyleBoxTexture = StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = 10.0
	sb.texture_margin_right = 10.0
	sb.texture_margin_top = 6.0
	sb.texture_margin_bottom = 6.0
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.modulate_color = mod_col
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	return sb


static func _make_btn_box(bg: Color, border: Color, bw: int, ui_scale: float = 1.0) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(0)
	sb.border_width_bottom = maxi(1, bw)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = int(roundf(12.0 * ui_scale))
	sb.content_margin_right = int(roundf(14.0 * ui_scale))
	sb.content_margin_top = int(roundf(8.0 * ui_scale))
	sb.content_margin_bottom = int(roundf(8.0 * ui_scale))
	return sb


static func reshape_autowrap_control(ctrl: Control, target_w: float) -> void:
	## Forces Godot 4.7 Label/Button autowrap minimum-size reshaping at target_w so wrapped
	## height is known immediately without 1-char-wide vertical blowup spikes.
	if ctrl == null:
		return
	var w: float = maxf(96.0, target_w)
	var prev_cw: float = ctrl.custom_minimum_size.x
	ctrl.size = Vector2(w, 0.0)
	if prev_cw < w:
		ctrl.custom_minimum_size.x = w
		var shaped: Vector2 = ctrl.get_combined_minimum_size()
		ctrl.custom_minimum_size.x = minf(prev_cw, w)
		ctrl.size = Vector2(w, shaped.y)
	elif prev_cw > w:
		ctrl.custom_minimum_size.x = w
		var shaped2: Vector2 = ctrl.get_combined_minimum_size()
		ctrl.size = Vector2(w, shaped2.y)


static func enforce_tree_text_wrapping(root_node: Node, avail_w: float, depth: int = 0) -> void:
	## Recursively guarantees that text inside dialogs, menus, popovers, and HUD panels wraps
	## onto the next line instead of pushing containers beyond the screen boundary.
	if root_node == null or avail_w <= 64.0 or depth > 14:
		return
	if root_node.has_meta("no_autowrap") and bool(root_node.get_meta("no_autowrap")):
		return
	var nname: String = str(root_node.name)
	if nname == "PlaqueFace" or nname.find("TreeCanvas") >= 0:
		return
	if root_node is ScrollContainer:
		if nname.find("Tree") >= 0 or root_node.find_child("TechTreeCanvas", true, false) != null or root_node.find_child("PolicyTreeCanvas", true, false) != null:
			return

	var next_w: float = avail_w
	if root_node is GridContainer:
		var gr: GridContainer = root_node as GridContainer
		var cols: int = maxi(1, gr.columns)
		var hsep: float = float(gr.get_theme_constant("h_separation"))
		if hsep <= 0.0:
			hsep = 8.0
		next_w = maxf(96.0, (avail_w - float(cols - 1) * hsep) / float(cols))
	elif root_node is PanelContainer:
		var pc: PanelContainer = root_node as PanelContainer
		if depth > 0 and pc.custom_minimum_size.x > avail_w:
			pc.custom_minimum_size.x = avail_w
		var sb: StyleBox = pc.get_theme_stylebox("panel")
		var pad_x: float = (sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)) if sb != null else 20.0
		next_w = maxf(96.0, avail_w - maxf(12.0, pad_x))
	elif root_node is MarginContainer:
		var mc: MarginContainer = root_node as MarginContainer
		var ml: float = float(mc.get_theme_constant("margin_left"))
		var mr: float = float(mc.get_theme_constant("margin_right"))
		next_w = maxf(96.0, avail_w - maxf(0.0, ml + mr))
	elif root_node is HBoxContainer:
		var hbc: HBoxContainer = root_node as HBoxContainer
		var sep_h: float = float(hbc.get_theme_constant("separation"))
		if sep_h <= 0.0:
			sep_h = 6.0
		var fixed_w: float = 0.0
		var flex_cnt: int = 0
		var vis_cnt: int = 0
		for hch: Node in hbc.get_children():
			var hc: Control = hch as Control
			if hc == null or not hc.visible:
				continue
			vis_cnt += 1
			var is_flex: bool = (hc.size_flags_horizontal & Control.SIZE_EXPAND) != 0
			if not is_flex and hc is Label:
				var hlb: Label = hc as Label
				if hlb.text.length() > 14 or hlb.get_combined_minimum_size().x > avail_w * 0.48:
					hlb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					is_flex = true
			if is_flex:
				flex_cnt += 1
			else:
				var cw: float = maxf(hc.custom_minimum_size.x, hc.get_combined_minimum_size().x)
				fixed_w += minf(cw, avail_w * 0.55)
		var sep_total: float = float(maxi(0, vis_cnt - 1)) * sep_h
		if flex_cnt > 0:
			next_w = maxf(96.0, (avail_w - fixed_w - sep_total) / float(flex_cnt))
		elif vis_cnt > 0:
			next_w = maxf(96.0, (avail_w - sep_total) / float(vis_cnt))

	for ch: Node in root_node.get_children():
		if ch.has_meta("no_autowrap") and bool(ch.get_meta("no_autowrap")):
			continue
		if ch is Label:
			var lb: Label = ch as Label
			if not lb.visible:
				continue
			var par_is_flow: bool = root_node is HFlowContainer
			var par_is_hbox: bool = root_node is HBoxContainer
			var par_is_grid: bool = root_node is GridContainer
			var has_expand: bool = (lb.size_flags_horizontal & Control.SIZE_EXPAND) != 0
			var lb_min_w: float = lb.get_combined_minimum_size().x
			var should_wrap: bool = true
			if par_is_flow and lb.text.length() <= 18 and lb_min_w <= next_w * 0.85:
				should_wrap = false
			elif (par_is_hbox or par_is_grid) and (not has_expand) and lb_min_w <= next_w * 0.85:
				should_wrap = false
			if should_wrap:
				if (par_is_hbox or par_is_grid) and (not has_expand):
					lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				if lb.autowrap_mode == TextServer.AUTOWRAP_OFF:
					lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				if lb.custom_minimum_size.x > next_w:
					lb.custom_minimum_size.x = next_w
				if lb.size.x < 64.0 or lb_min_w > next_w + 2.0:
					reshape_autowrap_control(lb, next_w)
		elif ch is RichTextLabel:
			var rtl: RichTextLabel = ch as RichTextLabel
			if not rtl.visible:
				continue
			rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rtl.fit_content = true
			rtl.scroll_active = false
			if rtl.custom_minimum_size.x > next_w:
				rtl.custom_minimum_size.x = next_w
		elif ch is OptionButton:
			var ob: OptionButton = ch as OptionButton
			ob.clip_text = true
			ob.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			if ob.custom_minimum_size.x > next_w:
				ob.custom_minimum_size.x = next_w
		elif ch is CheckButton or ch is CheckBox:
			var cb: BaseButton = ch as BaseButton
			if cb.custom_minimum_size.x > next_w:
				cb.custom_minimum_size.x = next_w
			if cb is Button:
				var cbt: Button = cb as Button
				if cbt.text.length() > 16 or cbt.get_combined_minimum_size().x > next_w:
					cbt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		elif ch is Button:
			var bt: Button = ch as Button
			if not bt.visible:
				continue
			if bt.find_child("PlaqueFace", false, false) != null:
				continue
			if bt.custom_minimum_size.x > next_w:
				bt.custom_minimum_size.x = next_w
			var bt_txt: String = bt.text.strip_edges()
			var bt_min_w: float = bt.get_combined_minimum_size().x
			var par_is_flow_b: bool = root_node is HFlowContainer
			var exceeds_w: bool = bt_min_w > next_w + 1.0
			var long_or_multi: bool = exceeds_w or ((not par_is_flow_b) and ((bt_txt.find("\n") >= 0) or (bt_txt.length() > 12)))
			if long_or_multi and bt_txt.length() > 3:
				if bt.autowrap_mode == TextServer.AUTOWRAP_OFF:
					bt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				if bt.size.x < 64.0 or exceeds_w:
					reshape_autowrap_control(bt, next_w)
		elif ch is LineEdit:
			var le: LineEdit = ch as LineEdit
			if le.custom_minimum_size.x > next_w:
				le.custom_minimum_size.x = next_w
		elif ch is Control:
			var cc: Control = ch as Control
			if cc.visible:
				if cc.custom_minimum_size.x > next_w:
					cc.custom_minimum_size.x = next_w
				enforce_tree_text_wrapping(cc, next_w, depth + 1)


static func clamp_control_to_viewport(ctrl: Control, vp_sz: Vector2, safe_insets: Dictionary = {}, pad: float = 8.0) -> void:
	## Hard boundary guarantee: ensures a floating popover, banner, or dialog panel never crosses
	## left/right/top/bottom screen bounds.
	if ctrl == null or vp_sz.x <= 100.0 or vp_sz.y <= 100.0:
		return
	var sl: float = float(safe_insets.get("left", 0.0)) + pad
	var st: float = float(safe_insets.get("top", 0.0)) + pad
	var sr: float = float(safe_insets.get("right", 0.0)) + pad
	var sb: float = float(safe_insets.get("bottom", 0.0)) + pad
	var max_w: float = maxf(160.0, vp_sz.x - sl - sr)
	var max_h: float = maxf(80.0, vp_sz.y - st - sb)
	if ctrl.custom_minimum_size.x > max_w:
		ctrl.custom_minimum_size.x = max_w
	if ctrl.size.x > max_w:
		ctrl.size.x = max_w
	if ctrl.size.y > max_h:
		ctrl.size.y = max_h
	var max_x: float = maxf(sl, vp_sz.x - sr - ctrl.size.x)
	var max_y: float = maxf(st, vp_sz.y - sb - ctrl.size.y)
	ctrl.position = Vector2(clampf(ctrl.position.x, sl, max_x), clampf(ctrl.position.y, st, max_y))

