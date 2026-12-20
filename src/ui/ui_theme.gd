class_name UITheme
extends RefCounted
## Builds a crisp, high-contrast touch-friendly Godot 4 Theme for Android & Desktop
## with clear button pressed states and comfortably sized dropdown items.


static func create_theme(accent_color: Color = Color(0.95, 0.76, 0.12)) -> Theme:
	var t: Theme = Theme.new()
	t.default_font_size = 16

	# PanelContainer style
	var panel_sb: StyleBoxFlat = StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.09, 0.13, 0.20, 0.96)
	panel_sb.border_color = Color(0.24, 0.33, 0.46, 0.95)
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(12)
	panel_sb.set_content_margin_all(10)
	t.set_stylebox("panel", "PanelContainer", panel_sb)

	# Standard Button states
	var btn_normal: StyleBoxFlat = _make_btn_box(Color(0.15, 0.22, 0.33), Color(0.32, 0.44, 0.60), 2)
	var btn_hover: StyleBoxFlat = _make_btn_box(Color(0.20, 0.29, 0.43), accent_color, 2)
	var btn_pressed: StyleBoxFlat = _make_btn_box(accent_color.darkened(0.25), accent_color, 3)
	var btn_disabled: StyleBoxFlat = _make_btn_box(Color(0.10, 0.13, 0.18), Color(0.20, 0.24, 0.30), 1)

	for cls: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", cls, btn_normal)
		t.set_stylebox("hover", cls, btn_hover)
		t.set_stylebox("pressed", cls, btn_pressed)
		t.set_stylebox("focus", cls, btn_hover)
		t.set_stylebox("disabled", cls, btn_disabled)
		t.set_color("font_color", cls, Color(0.96, 0.97, 0.99))
		t.set_color("font_hover_color", cls, Color(1.0, 1.0, 1.0))
		t.set_color("font_pressed_color", cls, Color(1.0, 0.98, 0.88))
		t.set_color("font_disabled_color", cls, Color(0.50, 0.56, 0.65))

	# PopupMenu (used by OptionButton dropdowns on Android)
	var popup_bg: StyleBoxFlat = StyleBoxFlat.new()
	popup_bg.bg_color = Color(0.08, 0.12, 0.19, 0.99)
	popup_bg.border_color = accent_color
	popup_bg.set_border_width_all(2)
	popup_bg.set_corner_radius_all(10)
	popup_bg.set_content_margin_all(8)
	t.set_stylebox("panel", "PopupMenu", popup_bg)
	t.set_stylebox("hover", "PopupMenu", _make_btn_box(Color(0.22, 0.32, 0.48), accent_color, 1))
	t.set_constant("v_separation", "PopupMenu", 14)
	t.set_font_size("font_size", "PopupMenu", 18)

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


static func _make_btn_box(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb
