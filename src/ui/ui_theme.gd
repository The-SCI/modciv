class_name UITheme
extends RefCounted
## Builds a crisp, high-contrast touch-friendly Godot 4 Theme for Android & Desktop
## with clear button pressed states and comfortably sized dropdown items.


static func create_theme(accent_color: Color = Color(0.95, 0.76, 0.12), ui_scale: float = 1.0) -> Theme:
	var sc: float = clampf(ui_scale, 0.85, 1.40)
	var t: Theme = Theme.new()
	# +15% larger baseline (16 -> 19) scaled smoothly by user UI Scale preference!
	t.default_font_size = clampi(int(roundf(19.0 * sc)), 14, 28)

	# PanelContainer style
	var panel_sb: StyleBoxFlat = StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.09, 0.13, 0.20, 0.96)
	panel_sb.border_color = Color(0.24, 0.33, 0.46, 0.95)
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(12)
	panel_sb.set_content_margin_all(int(roundf(10.0 * sc)))
	t.set_stylebox("panel", "PanelContainer", panel_sb)

	# Standard Button states
	var btn_normal: StyleBoxFlat = _make_btn_box(Color(0.15, 0.22, 0.33), Color(0.32, 0.44, 0.60), 2, sc)
	var btn_hover: StyleBoxFlat = _make_btn_box(Color(0.20, 0.29, 0.43), accent_color, 2, sc)
	var btn_pressed: StyleBoxFlat = _make_btn_box(accent_color.darkened(0.25), accent_color, 3, sc)
	var btn_disabled: StyleBoxFlat = _make_btn_box(Color(0.10, 0.13, 0.18), Color(0.20, 0.24, 0.30), 1, sc)

	for cls: String in ["Button", "OptionButton", "CheckButton", "CheckBox"]:
		t.set_stylebox("normal", cls, btn_normal)
		t.set_stylebox("hover", cls, btn_hover)
		t.set_stylebox("pressed", cls, btn_pressed)
		t.set_stylebox("focus", cls, btn_hover)
		t.set_stylebox("disabled", cls, btn_disabled)
		t.set_color("font_color", cls, Color(0.96, 0.97, 0.99))
		t.set_color("font_hover_color", cls, Color(1.0, 1.0, 1.0))
		t.set_color("font_pressed_color", cls, Color(1.0, 0.98, 0.88))
		t.set_color("font_disabled_color", cls, Color(0.50, 0.56, 0.65))
		t.set_constant("h_separation", cls, clampi(int(roundf(6.0 * sc)), 4, 10))
		t.set_constant("icon_max_width", cls, clampi(int(roundf(28.0 * sc)), 20, 42))

	# LineEdit styling (used for optional Map Seed input in New Game Setup)
	var le_norm: StyleBoxFlat = _make_btn_box(Color(0.08, 0.12, 0.19), Color(0.32, 0.44, 0.60), 2, sc)
	var le_foc: StyleBoxFlat = _make_btn_box(Color(0.10, 0.16, 0.25), accent_color, 2, sc)
	t.set_stylebox("normal", "LineEdit", le_norm)
	t.set_stylebox("focus", "LineEdit", le_foc)
	t.set_color("font_color", "LineEdit", Color(0.98, 0.98, 1.0))
	t.set_color("font_placeholder_color", "LineEdit", Color(0.56, 0.64, 0.74))

	# PopupMenu (used by OptionButton dropdowns on Android)
	var popup_bg: StyleBoxFlat = StyleBoxFlat.new()
	popup_bg.bg_color = Color(0.08, 0.12, 0.19, 0.99)
	popup_bg.border_color = accent_color
	popup_bg.set_border_width_all(2)
	popup_bg.set_corner_radius_all(10)
	popup_bg.set_content_margin_all(int(roundf(8.0 * sc)))
	t.set_stylebox("panel", "PopupMenu", popup_bg)
	t.set_stylebox("hover", "PopupMenu", _make_btn_box(Color(0.22, 0.32, 0.48), accent_color, 1, sc))
	t.set_constant("v_separation", "PopupMenu", int(roundf(16.0 * sc)))
	t.set_font_size("font_size", "PopupMenu", clampi(int(roundf(21.0 * sc)), 16, 30))

	# Wide, easy-to-hold touch ScrollBars (28px vertical / 22px horizontal)
	var v_track: StyleBoxFlat = StyleBoxFlat.new()
	v_track.bg_color = Color(0.06, 0.09, 0.14, 0.92)
	v_track.border_color = Color(0.20, 0.28, 0.40, 0.80)
	v_track.set_border_width_all(1)
	v_track.set_corner_radius_all(12)
	v_track.content_margin_left = 14
	v_track.content_margin_right = 14
	v_track.content_margin_top = 4
	v_track.content_margin_bottom = 4

	var h_track: StyleBoxFlat = StyleBoxFlat.new()
	h_track.bg_color = Color(0.06, 0.09, 0.14, 0.92)
	h_track.border_color = Color(0.20, 0.28, 0.40, 0.80)
	h_track.set_border_width_all(1)
	h_track.set_corner_radius_all(10)
	h_track.content_margin_left = 4
	h_track.content_margin_right = 4
	h_track.content_margin_top = 11
	h_track.content_margin_bottom = 11

	var grab_norm: StyleBoxFlat = StyleBoxFlat.new()
	grab_norm.bg_color = Color(0.36, 0.50, 0.68, 0.94)
	grab_norm.border_color = Color(0.55, 0.70, 0.88, 0.92)
	grab_norm.set_border_width_all(2)
	grab_norm.set_corner_radius_all(11)

	var grab_hi: StyleBoxFlat = StyleBoxFlat.new()
	grab_hi.bg_color = accent_color.lerp(Color(0.50, 0.65, 0.82), 0.35)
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

	# ProgressBar (used for City production/growth/border, Tech & Victory progress bars)
	var pb_bg: StyleBoxFlat = StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.06, 0.09, 0.14, 0.96)
	pb_bg.border_color = Color(0.28, 0.38, 0.52, 0.90)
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


static func style_primary_button(btn: Button, accent_color: Color = Color(0.95, 0.76, 0.12)) -> void:
	var normal: StyleBoxFlat = _make_btn_box(accent_color.darkened(0.52), accent_color, 2)
	var hover: StyleBoxFlat = _make_btn_box(accent_color.darkened(0.38), accent_color.lightened(0.15), 2)
	var pressed: StyleBoxFlat = _make_btn_box(accent_color.darkened(0.22), Color(1, 1, 1), 3)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", Color(1.0, 0.98, 0.90))


static func clear_primary_button_style(btn: Button) -> void:
	for k: String in ["normal", "hover", "pressed", "focus"]:
		btn.remove_theme_stylebox_override(k)
	btn.remove_theme_color_override("font_color")


static func _make_btn_box(bg: Color, border: Color, bw: int, ui_scale: float = 1.0) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = int(roundf(14.0 * ui_scale))
	sb.content_margin_right = int(roundf(14.0 * ui_scale))
	sb.content_margin_top = int(roundf(8.0 * ui_scale))
	sb.content_margin_bottom = int(roundf(8.0 * ui_scale))
	return sb
