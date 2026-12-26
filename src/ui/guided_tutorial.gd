class_name GuidedTutorial
extends Control
## Interactive Live-Game Guided Tutorial Overlay for Modciv.
## Runs directly on top of a live playable match with a 4-rect spotlight cutout,
## pulsing golden highlight ring, and auto-docked Coach Card explaining every HUD icon,
## text readout, zoom tier, setting, and core 4X mechanism one by one.
##
## RULE (AGENTS.md Rule #1): Update BOTH src/ui/tutorial_codex.gd AND src/ui/guided_tutorial.gd
## (plus BOTH automated Sync Guards in tests/run_tests.gd) whenever ANY UI icon, text,
## stat, setting, zoom tier, or gameplay mechanic changes!

signal step_changed(step_id: String, step_index: int)
signal step_action_requested(action_kind: String)
signal tutorial_finished
signal tutorial_exited

const SCRIM_COLOR: Color = Color(0.02, 0.04, 0.08, 0.62)
const RING_COLOR: Color = Color(0.98, 0.80, 0.14, 0.98)
const RING_GLOW_COLOR: Color = Color(0.98, 0.80, 0.14, 0.30)

var _target_rect_resolver: Callable = Callable()
var _steps: Array[Dictionary] = []
var _step_index: int = -1
var _active: bool = false
var _ui_scale: float = 1.0
var _safe_insets: Dictionary = {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
var _spotlight_rect: Rect2 = Rect2()
var _spotlight_is_map: bool = true
var _pulse_time: float = 0.0
var _completed_steps: Dictionary = {} # step_id -> completion message

var _card: Panel
var _card_margin: MarginContainer
var _category_badge: Label
var _progress_label: Label
var _exit_btn: Button
var _title_label: Label
var _body_label: RichTextLabel
var _status_label: RichTextLabel
var _back_btn: Button
var _action_btn: Button
var _next_btn: Button
var _icons: IconLibrary = IconLibrary.new()


func _ready() -> void:
	name = "GuidedTutorialOverlay"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)
	_build_coach_card()


func setup(target_rect_resolver: Callable, ui_scale: float = 1.0) -> void:
	_target_rect_resolver = target_rect_resolver
	_ui_scale = clampf(ui_scale, 0.85, 1.40)
	_apply_card_scale()


func set_ui_scale(scale: float) -> void:
	_ui_scale = clampf(scale, 0.85, 1.40)
	_apply_card_scale()
	if _active:
		_refresh_layout()


func apply_theme_style(ruleset: Ruleset, hud_primary_color: Color) -> void:
	if _card == null:
		return
	var sb: StyleBox = UITheme.make_panel_stylebox(ruleset, hud_primary_color, _ui_scale, 12)
	_card.add_theme_stylebox_override("panel", sb)
	if _title_label != null:
		UITheme.apply_display_font(_title_label, ruleset)


func set_safe_insets(left: float, top: float, right: float, bottom: float) -> void:
	_safe_insets = {
		"left": maxf(0.0, left),
		"top": maxf(0.0, top),
		"right": maxf(0.0, right),
		"bottom": maxf(0.0, bottom),
	}
	if _active:
		_refresh_layout()


func start(ruleset: Ruleset, start_index: int = 0) -> void:
	if ruleset != null:
		_icons.initialize(ruleset)
	_steps = build_steps(ruleset)
	if _steps.is_empty():
		return
	_completed_steps.clear()
	_active = true
	visible = true
	set_process(true)
	go_to_step(clampi(start_index, 0, _steps.size() - 1))


func stop(completed: bool = false) -> void:
	if not _active:
		return
	_active = false
	visible = false
	set_process(false)
	_spotlight_rect = Rect2()
	queue_redraw()
	if completed:
		tutorial_finished.emit()
	else:
		tutorial_exited.emit()


func is_active() -> bool:
	return _active


func get_step_count() -> int:
	return _steps.size()


func get_current_step_index() -> int:
	return _step_index


func get_current_step() -> Dictionary:
	if _step_index >= 0 and _step_index < _steps.size():
		return _steps[_step_index]
	return {}


func get_coach_card_rect() -> Rect2:
	if not _active or _card == null or not _card.visible:
		return Rect2()
	return _card.get_global_rect()


func get_spotlight_rect() -> Rect2:
	return _spotlight_rect


func next_step() -> void:
	if not _active:
		return
	if _step_index + 1 >= _steps.size():
		stop(true)
		return
	go_to_step(_step_index + 1)


func prev_step() -> void:
	if not _active or _step_index <= 0:
		return
	go_to_step(_step_index - 1)


func go_to_step(idx: int) -> void:
	if _steps.is_empty():
		return
	_step_index = clampi(idx, 0, _steps.size() - 1)
	var step: Dictionary = _steps[_step_index]
	_render_step(step)
	_refresh_layout()
	step_changed.emit(str(step.get("id", "")), _step_index)


func mark_step_interactive_done(step_id: String, done_text: String = "") -> void:
	if not _active:
		return
	var cur: Dictionary = get_current_step()
	if str(cur.get("id", "")) != step_id:
		return
	var msg: String = done_text if not done_text.is_empty() else "Nice! Tap Next ▶ to continue."
	_completed_steps[step_id] = msg
	_update_status_badge(cur)
	_refresh_layout()


func refresh_spotlight() -> void:
	if _active:
		_refresh_layout()


func _process(delta: float) -> void:
	if not _active:
		return
	_pulse_time += delta
	_update_spotlight_rect()
	queue_redraw()


func _build_coach_card() -> void:
	_card = Panel.new()
	_card.name = "GuidedCoachCard"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.clip_contents = true
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.082, 0.05, 0.96)
	sb.border_color = Color(0.92, 0.76, 0.34, 0.94)
	sb.set_border_width_all(0)
	sb.border_width_left = 4
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(8)
	sb.shadow_size = 12
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.68)
	_card.add_theme_stylebox_override("panel", sb)

	_card_margin = MarginContainer.new()
	_card_margin.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_card_margin.add_theme_constant_override("margin_left", 12)
	_card_margin.add_theme_constant_override("margin_top", 10)
	_card_margin.add_theme_constant_override("margin_right", 12)
	_card_margin.add_theme_constant_override("margin_bottom", 10)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)

	# Row 1: Category badge + Step Counter + Exit button
	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)

	_category_badge = Label.new()
	_category_badge.name = "CategoryBadge"
	_category_badge.add_theme_color_override("font_color", Color(0.98, 0.84, 0.28))
	_category_badge.add_theme_font_size_override("font_size", 14)
	top_row.add_child(_category_badge)

	_progress_label = Label.new()
	_progress_label.name = "ProgressLabel"
	_progress_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_progress_label.add_theme_color_override("font_color", Color(0.68, 0.80, 0.94))
	_progress_label.add_theme_font_size_override("font_size", 15)
	top_row.add_child(_progress_label)

	_exit_btn = Button.new()
	_exit_btn.name = "ExitTutorialButton"
	_exit_btn.text = "✕"
	_exit_btn.tooltip_text = "Exit Guided Tutorial (replay anytime in ☰ Menu)"
	_exit_btn.custom_minimum_size = Vector2(38, 34)
	_exit_btn.pressed.connect(func() -> void: stop(false))
	top_row.add_child(_exit_btn)
	vbox.add_child(top_row)

	# Row 2: Title (+15% enlarged for crisp mobile readability)
	_title_label = Label.new()
	_title_label.name = "StepTitle"
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.add_theme_color_override("font_color", Color(0.99, 0.97, 0.90))
	_title_label.add_theme_font_size_override("font_size", 21)
	vbox.add_child(_title_label)

	# Row 3: Dynamic concise body (+15% enlarged, zero ScrollContainer — renders hand-drawn icons inline!)
	_body_label = RichTextLabel.new()
	_body_label.name = "StepBody"
	_body_label.bbcode_enabled = true
	_body_label.fit_content = true
	_body_label.scroll_active = false
	_body_label.selection_enabled = false
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.add_theme_color_override("default_color", Color(0.93, 0.90, 0.82))
	_body_label.add_theme_font_size_override("normal_font_size", 16)
	vbox.add_child(_body_label)

	# Row 4: Live interactive prompt / completion badge (+15% enlarged)
	_status_label = RichTextLabel.new()
	_status_label.name = "StepStatus"
	_status_label.bbcode_enabled = true
	_status_label.fit_content = true
	_status_label.scroll_active = false
	_status_label.selection_enabled = false
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("normal_font_size", 15)
	_status_label.visible = false
	vbox.add_child(_status_label)

	# Row 5: Footer buttons (Back | Optional Action | Next/Finish)
	var foot: HBoxContainer = HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)

	_back_btn = Button.new()
	_back_btn.name = "TutorialBackButton"
	_back_btn.text = "◀ Back"
	_back_btn.tooltip_text = "Previous tutorial step"
	_back_btn.custom_minimum_size = Vector2(96, 46)
	_back_btn.pressed.connect(prev_step)
	foot.add_child(_back_btn)

	_action_btn = Button.new()
	_action_btn.name = "TutorialActionButton"
	_action_btn.text = "Try"
	_action_btn.tooltip_text = "Open or try this feature live"
	_action_btn.custom_minimum_size = Vector2(126, 46)
	_action_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action_btn.visible = false
	_action_btn.pressed.connect(_on_action_btn_pressed)
	foot.add_child(_action_btn)

	_next_btn = Button.new()
	_next_btn.name = "TutorialNextButton"
	_next_btn.text = "Next ▶"
	_next_btn.tooltip_text = "Next tutorial step"
	_next_btn.custom_minimum_size = Vector2(122, 46)
	_next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next_btn.pressed.connect(next_step)
	foot.add_child(_next_btn)

	vbox.add_child(foot)
	_card_margin.add_child(vbox)
	_card.add_child(_card_margin)
	add_child(_card)
	_apply_card_scale()


func _apply_card_scale() -> void:
	if _card == null:
		return
	var sc: float = _ui_scale
	# v0.2.15: +15% larger typography across every Guided Tutorial text element
	_category_badge.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * sc)), 12, 22))
	_progress_label.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * sc)), 13, 24))
	_title_label.add_theme_font_size_override("font_size", clampi(int(roundf(20.5 * sc)), 17, 30))
	var bfs: int = clampi(int(roundf(16.0 * sc)), 14, 25)
	_body_label.add_theme_font_size_override("normal_font_size", bfs)
	_body_label.add_theme_font_size_override("bold_font_size", bfs)
	var sfs: int = clampi(int(roundf(15.0 * sc)), 13, 24)
	_status_label.add_theme_font_size_override("normal_font_size", sfs)
	_status_label.add_theme_font_size_override("bold_font_size", sfs)
	var btn_fs: int = clampi(int(roundf(16.0 * sc)), 14, 24)
	_exit_btn.add_theme_font_size_override("font_size", btn_fs)
	_back_btn.add_theme_font_size_override("font_size", btn_fs)
	_action_btn.add_theme_font_size_override("font_size", btn_fs)
	_next_btn.add_theme_font_size_override("font_size", btn_fs)
	_exit_btn.custom_minimum_size = Vector2(roundf(38.0 * sc), roundf(34.0 * sc))
	var bh: float = roundf(46.0 * sc)
	_back_btn.custom_minimum_size = Vector2(roundf(96.0 * sc), bh)
	_action_btn.custom_minimum_size = Vector2(roundf(128.0 * sc), bh)
	_next_btn.custom_minimum_size = Vector2(roundf(120.0 * sc), bh)
	UITheme.style_primary_button(_next_btn, RING_COLOR)
	UITheme.style_primary_button(_action_btn, Color(0.22, 0.72, 0.94))


func _render_step(step: Dictionary) -> void:
	if _card == null:
		return
	var sc: float = _ui_scale
	_category_badge.text = str(step.get("category", "GUIDE")).to_upper()
	_progress_label.text = "Step %d / %d" % [_step_index + 1, _steps.size()]
	_title_label.text = _icons.strip_emojis(str(step.get("title", "Guided Tutorial")))
	var body_ipx: int = clampi(int(roundf(18.0 * sc)), 15, 26)
	_body_label.text = _icons.format_rich_text(str(step.get("body", "")), body_ipx)

	_update_status_badge(step)

	_back_btn.disabled = (_step_index <= 0)
	var is_last: bool = (_step_index + 1 >= _steps.size())
	_next_btn.text = "✓ Finish" if is_last else "Next ▶"
	_next_btn.tooltip_text = "Finish tutorial and keep playing this match" if is_last else "Continue to next step"

	var act_label: String = str(step.get("action_label", ""))
	var act_kind: String = str(step.get("action_kind", ""))
	if not act_label.is_empty() and not act_kind.is_empty():
		_icons.apply_auto_button_icon(_action_btn, act_label, clampi(int(roundf(18.0 * sc)), 14, 24))
		_action_btn.visible = true
	else:
		_action_btn.visible = false


func _update_status_badge(step: Dictionary) -> void:
	var sid: String = str(step.get("id", ""))
	var ipx: int = clampi(int(roundf(17.0 * _ui_scale)), 14, 24)
	if _completed_steps.has(sid):
		_status_label.text = _icons.format_rich_text("✅ " + str(_completed_steps[sid]), ipx)
		_status_label.add_theme_color_override("default_color", Color(0.45, 0.96, 0.62))
		_status_label.visible = true
		return
	var hint: String = str(step.get("try_hint", ""))
	if not hint.is_empty():
		_status_label.text = _icons.format_rich_text("💡 Live Try: " + hint, ipx)
		_status_label.add_theme_color_override("default_color", Color(0.56, 0.88, 1.0))
		_status_label.visible = true
	else:
		_status_label.visible = false


func _on_action_btn_pressed() -> void:
	var cur: Dictionary = get_current_step()
	var kind: String = str(cur.get("action_kind", ""))
	if not kind.is_empty():
		step_action_requested.emit(kind)


func _get_viewport_size_safe() -> Vector2:
	if is_inside_tree() and get_viewport() != null:
		var r: Vector2 = get_viewport().get_visible_rect().size
		if r.x > 100.0 and r.y > 100.0:
			return r
	return Vector2(1280.0, 720.0)


func _update_spotlight_rect() -> void:
	var cur: Dictionary = get_current_step()
	var tkey: String = str(cur.get("target_key", "map_center"))
	_spotlight_is_map = (tkey == "map_center")
	var vp: Vector2 = _get_viewport_size_safe()
	var resolved: Rect2 = Rect2()
	if _target_rect_resolver.is_valid():
		var v: Variant = _target_rect_resolver.call(tkey)
		if v is Rect2:
			resolved = v as Rect2
	if resolved.size.x < 8.0 or resolved.size.y < 8.0:
		# Graceful fallback cutout over upper-center map (leaving generous room below for larger Coach Card)
		var fw: float = minf(vp.x * 0.42, 460.0)
		var fh: float = minf(vp.y * 0.28, 190.0)
		resolved = Rect2((vp.x - fw) * 0.5, maxf(72.0, vp.y * 0.14), fw, fh)
		_spotlight_is_map = true
	else:
		var pad: float = 0.0 if _spotlight_is_map else 6.0
		resolved = resolved.grow(pad)
		resolved.position.x = clampf(resolved.position.x, 2.0, maxf(2.0, vp.x - 16.0))
		resolved.position.y = clampf(resolved.position.y, 2.0, maxf(2.0, vp.y - 16.0))
		resolved.size.x = minf(resolved.size.x, vp.x - resolved.position.x - 2.0)
		resolved.size.y = minf(resolved.size.y, vp.y - resolved.position.y - 2.0)
	_spotlight_rect = resolved


func _refresh_layout() -> void:
	_update_spotlight_rect()
	if _card == null:
		return
	var vp: Vector2 = _get_viewport_size_safe()
	var sl: float = float(_safe_insets.get("left", 0.0))
	var st_p: float = float(_safe_insets.get("top", 0.0))
	var sr: float = float(_safe_insets.get("right", 0.0))
	var sb_p: float = float(_safe_insets.get("bottom", 0.0))
	var safe_w: float = maxf(300.0, vp.x - sl - sr)
	var safe_h: float = maxf(240.0, vp.y - st_p - sb_p)
	var sc: float = _ui_scale

	var cur: Dictionary = get_current_step()
	var tkey: String = str(cur.get("target_key", "map_center"))
	var spot: Rect2 = _spotlight_rect

	# Dynamically widen the card on landscape screens so every +15% enlarged step fits with ZERO clipping or scrollbars!
	var pref_w: float = roundf(650.0 * sc)
	if tkey == "zoom_controls":
		pref_w = minf(pref_w, maxf(340.0, spot.position.x - sl - 34.0))
	var card_w: float = clampf(pref_w, 300.0, maxf(300.0, safe_w - 28.0))
	var inner_w: float = maxf(240.0, card_w - 28.0)
	_title_label.custom_minimum_size = Vector2(inner_w, 0.0)
	_title_label.size = Vector2(inner_w, 0.0)
	_body_label.custom_minimum_size = Vector2(inner_w, 0.0)
	_body_label.size = Vector2(inner_w, 0.0)
	_status_label.custom_minimum_size = Vector2(inner_w, 0.0)
	_status_label.size = Vector2(inner_w, 0.0)

	_card.custom_minimum_size = Vector2(card_w, 0.0)
	_card.size = Vector2(card_w, 0.0)
	_card_margin.custom_minimum_size = Vector2(card_w, 0.0)
	_card_margin.size = Vector2(card_w, 0.0)
	var min_h: float = _card_margin.get_combined_minimum_size().y + 14.0
	var max_h: float = maxf(180.0, safe_h - 92.0)
	if tkey == "zoom_controls":
		# Side-docked to the left of the right-edge zoom rail → full vertical budget!
		max_h = maxf(220.0, safe_h - 92.0)
	elif tkey == "minimap_dock" and vp.x - sr - (spot.end.x + 18.0) >= card_w:
		# Side-docked to the right of the minimap → full vertical budget!
		max_h = maxf(220.0, safe_h - 92.0)
	elif tkey == "context_drawer" or tkey == "primary_fab":
		max_h = maxf(170.0, spot.position.y - st_p - 82.0)
	elif tkey == "map_center":
		max_h = maxf(170.0, vp.y - sb_p - spot.end.y - 20.0)
	else:
		max_h = maxf(180.0, vp.y - sb_p - spot.end.y - 20.0)
	var card_h: float = clampf(min_h, 156.0, max_h)
	_card.custom_minimum_size = Vector2(card_w, card_h)
	_card.size = Vector2(card_w, card_h)
	_card_margin.custom_minimum_size = Vector2(card_w, card_h)
	_card_margin.size = Vector2(card_w, card_h)
	var cx: float = sl + (safe_w - card_w) * 0.5
	var cy: float = st_p + (safe_h - card_h) * 0.5

	if tkey == "zoom_controls":
		# Spotlight on right edge → dock cleanly to its left, vertically centered
		cx = clampf(spot.position.x - card_w - 18.0, sl + 12.0, maxf(sl + 12.0, vp.x - sr - card_w - 12.0))
		cy = clampf(spot.get_center().y - card_h * 0.5, st_p + 76.0, maxf(st_p + 76.0, vp.y - sb_p - card_h - 14.0))
	elif tkey == "minimap_dock":
		# Spotlight on top-left → dock to the right of minimap if room, else below
		if vp.x - sr - (spot.end.x + 18.0) >= card_w:
			cx = spot.end.x + 18.0
			cy = clampf(spot.position.y + 4.0, st_p + 76.0, maxf(st_p + 76.0, vp.y - sb_p - card_h - 14.0))
		else:
			cx = sl + (safe_w - card_w) * 0.5
			cy = clampf(spot.end.y + 14.0, st_p + 76.0, maxf(st_p + 76.0, vp.y - sb_p - card_h - 14.0))
	elif tkey == "context_drawer" or tkey == "primary_fab":
		# Spotlight along bottom edge → dock in upper-middle strictly above spotlight
		cx = sl + (safe_w - card_w) * 0.5
		if tkey == "primary_fab":
			cx = clampf(spot.position.x - card_w * 0.85, sl + 14.0, maxf(sl + 14.0, vp.x - sr - card_w - 14.0))
		cy = clampf(spot.position.y - card_h - 16.0, st_p + 74.0, maxf(st_p + 74.0, vp.y - sb_p - card_h - 14.0))
	elif tkey == "map_center":
		# Map-center walkthrough → dock cleanly below the center spotlight frame
		cx = sl + (safe_w - card_w) * 0.5
		cy = clampf(spot.end.y + 16.0, st_p + 76.0, maxf(st_p + 76.0, vp.y - sb_p - card_h - 14.0))
	else:
		# Top-bar targets → dock cleanly below the spotlighted top-bar button
		cx = clampf(spot.get_center().x - card_w * 0.5, sl + 12.0, maxf(sl + 12.0, vp.x - sr - card_w - 12.0))
		cy = clampf(spot.end.y + 18.0, st_p + 76.0, maxf(st_p + 76.0, vp.y - sb_p - card_h - 14.0))

	_card.position = Vector2(roundf(cx), roundf(cy))
	queue_redraw()


func _draw() -> void:
	if not _active:
		return
	var vp: Vector2 = _get_viewport_size_safe()
	var r: Rect2 = _spotlight_rect
	if r.size.x <= 2.0 or r.size.y <= 2.0:
		draw_rect(Rect2(Vector2.ZERO, vp), SCRIM_COLOR, true)
		return

	# 4-rect dimmed scrim leaving the spotlighted HUD/map area completely open & clickable
	var top_h: float = maxf(0.0, r.position.y)
	var bot_y: float = clampf(r.end.y, 0.0, vp.y)
	var bot_h: float = maxf(0.0, vp.y - bot_y)
	var mid_h: float = maxf(0.0, bot_y - top_h)
	var left_w: float = maxf(0.0, r.position.x)
	var right_x: float = clampf(r.end.x, 0.0, vp.x)
	var right_w: float = maxf(0.0, vp.x - right_x)

	if top_h > 0.0:
		draw_rect(Rect2(0.0, 0.0, vp.x, top_h), SCRIM_COLOR, true)
	if bot_h > 0.0:
		draw_rect(Rect2(0.0, bot_y, vp.x, bot_h), SCRIM_COLOR, true)
	if left_w > 0.0 and mid_h > 0.0:
		draw_rect(Rect2(0.0, top_h, left_w, mid_h), SCRIM_COLOR, true)
	if right_w > 0.0 and mid_h > 0.0:
		draw_rect(Rect2(right_x, top_h, right_w, mid_h), SCRIM_COLOR, true)

	# Pulsing golden spotlight frame
	var pulse: float = 0.5 + 0.5 * sin(_pulse_time * 4.5)
	var glow_rect: Rect2 = r.grow(3.0 + pulse * 3.0)
	var glow_col: Color = Color(RING_GLOW_COLOR.r, RING_GLOW_COLOR.g, RING_GLOW_COLOR.b, 0.22 + pulse * 0.24)
	draw_rect(glow_rect, glow_col, false, 4.0)
	draw_rect(r, RING_COLOR, false, 2.5)

	# Subtle pointer line connecting Coach Card to non-map spotlight
	if not _spotlight_is_map and _card != null and _card.visible:
		var cr: Rect2 = Rect2(_card.position, _card.size)
		var from_pt: Vector2 = cr.get_center()
		var to_pt: Vector2 = r.get_center()
		if cr.position.y >= r.end.y:
			from_pt = Vector2(clampf(to_pt.x, cr.position.x + 24.0, cr.end.x - 24.0), cr.position.y)
			to_pt = Vector2(clampf(from_pt.x, r.position.x + 8.0, r.end.x - 8.0), r.end.y)
		elif cr.end.y <= r.position.y:
			from_pt = Vector2(clampf(to_pt.x, cr.position.x + 24.0, cr.end.x - 24.0), cr.end.y)
			to_pt = Vector2(clampf(from_pt.x, r.position.x + 8.0, r.end.x - 8.0), r.position.y)
		elif cr.end.x <= r.position.x:
			from_pt = Vector2(cr.end.x, clampf(to_pt.y, cr.position.y + 24.0, cr.end.y - 24.0))
			to_pt = Vector2(r.position.x, clampf(from_pt.y, r.position.y + 8.0, r.end.y - 8.0))
		elif cr.position.x >= r.end.x:
			from_pt = Vector2(cr.position.x, clampf(to_pt.y, cr.position.y + 24.0, cr.end.y - 24.0))
			to_pt = Vector2(r.end.x, clampf(from_pt.y, r.position.y + 8.0, r.end.y - 8.0))
		draw_line(from_pt, to_pt, RING_COLOR, 2.5, true)
		draw_circle(to_pt, 4.5, RING_COLOR)


static func get_all_steps_plain_text(ruleset: Ruleset) -> String:
	## Concatenates every guided tutorial step for the automated Sync Guard (AGENTS.md Rule #1).
	var parts: PackedStringArray = PackedStringArray()
	for s: Dictionary in build_steps(ruleset):
		parts.append(str(s.get("category", "")))
		parts.append(str(s.get("title", "")))
		parts.append(str(s.get("body", "")))
		parts.append(str(s.get("try_hint", "")))
		parts.append(str(s.get("action_label", "")))
	return "\n".join(parts)


static func _yield_icon_for(r: Ruleset, yid: String) -> String:
	var ydef: Dictionary = r.get_yield(yid) if r != null else {}
	var custom: String = str(ydef.get("icon", ""))
	if not custom.is_empty():
		return custom
	var role: String = str(ydef.get("role", ""))
	if role == "growth" or yid == "food":
		return "🌾"
	if role == "production" or yid == "production":
		return "⚒"
	if role == "currency" or yid == "gold":
		return "🪙"
	if role == "research" or yid == "science":
		return "🔬"
	if role == "expansion" or yid == "culture":
		return "🎭"
	return "✦"


static func _yield_role_blurb(role: String) -> String:
	match role:
		"growth":
			return "grows City Population (👥)"
		"production":
			return "builds Units, Buildings & 🌟 World Wonders"
		"currency":
			return "Treasury & (+N) net upkeep, Rush-Buy, 🗺 +Tile & Upgrades"
		"research":
			return "powers Tech Tree (+1 base per Pop)"
		"expansion":
			return "Policy Points bank & border expansion"
		_:
			return "custom empire resource yield"


static func build_steps(ruleset: Ruleset) -> Array[Dictionary]:
	## Builds the complete 22-step live guided walkthrough dynamically from the active Ruleset
	## with bite-sized cards sized cleanly for +15% enlarged mobile typography.
	var city_term: String = ruleset.get_term("city", "City") if ruleset != null else "City"
	var city_plural: String = (city_term.substr(0, city_term.length() - 1) + "ies") if city_term.ends_with("y") else (city_term + "s")
	var turn_term: String = ruleset.get_term("turn", "Turn") if ruleset != null else "Turn"
	var tech_term: String = ruleset.get_term("tech", "Technology") if ruleset != null else "Technology"
	var nation_term: String = ruleset.get_term("nation", "Civilization") if ruleset != null else "Civilization"
	var raider_name: String = "Wildland Raiders"
	if ruleset != null:
		raider_name = str((ruleset.config.get("raiders", {}) as Dictionary).get("name", "Wildland Raiders"))

	# Dynamic yield summary lines from the active Ruleset
	var yield_bullets: PackedStringArray = PackedStringArray()
	if ruleset != null and not ruleset.get_yield_ids().is_empty():
		for yid: String in ruleset.get_yield_ids():
			var ydef: Dictionary = ruleset.get_yield(yid)
			var yic: String = _yield_icon_for(ruleset, yid)
			var yname: String = str(ydef.get("name", yid.capitalize()))
			var yrole: String = str(ydef.get("role", "custom"))
			yield_bullets.append("• %s %s — %s" % [yic, yname, _yield_role_blurb(yrole)])
	else:
		yield_bullets.append("• 🌾 Food — grows City Population (👥)")
		yield_bullets.append("• ⚒ Production — builds Units, Buildings & 🌟 World Wonders")
		yield_bullets.append("• 🪙 Gold — Treasury & (+N) net income")
		yield_bullets.append("• 🔬 Science — powers Tech Tree")
		yield_bullets.append("• 🎭 Culture — Policy Points bank & borders")

	# Dynamic active victory list from Ruleset
	var vic_names: PackedStringArray = PackedStringArray()
	if ruleset != null:
		for vv: Variant in ruleset.victories.values():
			var vd: Dictionary = vv as Dictionary
			if bool(vd.get("enabled", true)):
				vic_names.append(str(vd.get("name", vd.get("id", "Victory"))))
	var vic_summary: String = ", ".join(vic_names) if not vic_names.is_empty() else "Domination Victory, Science Victory, Cultural Victory"

	var steps: Array[Dictionary] = [
		{
			"id": "welcome",
			"category": "Basics",
			"target_key": "map_center",
			"title": "🎓 Welcome to Modciv — Live 4X Walkthrough",
			"body": "• This tour runs on a LIVE playable match — every button and hex stays interactive!\n• 4X Loop: Explore Seamless 3-Variant Hand-Inked Terrain (with cross-biome transitions, river floodplains, Cobblestone Roads, stone bridges & Distinct Dark-Cased Territory Borders), Expand with %s, Exploit yields, and outpace rival %ss." % [city_plural, nation_term],
			"try_hint": "Drag the map to pan smoothly with Kinetic Pan Inertia.",
		},
		{
			"id": "touch_and_look",
			"category": "Controls & UI",
			"target_key": "map_center",
			"title": "👆 Touch & Laptop Controls, Tooltips & Illuminated HUD",
			"body": "• Kinetic Pan Inertia, Pinch-Zoom & Laptop Hotkeys: Drag/flick or pan with WASD/Arrows (+/− zoom, Space Smart Action, Tab Next Unit, F Fortify, E Explore, Z Sleep, K Skip, T Tech, P Policy, M Minimap, C Center, Esc Back).\n• Long-Press Touch Tooltips & Fast Hover Tooltips: Hold any HUD icon for 0.55s on touch (or hover for 0.25s with mouse on laptop) to preview labels without triggering buttons.\n• Split Corner Top Bar & Zero-Scrollbar Dynamic Panels: Royal Bookcloth & Patinated Verdigris Bronze UI + 94-Icon Hand-Drawn Cartographic 128×128 Mipmapped Bloom Icon Pack + Broad Zero-Padding Walnut Plaques (customize HUD Primary Color anytime in ⚙ Settings).",
			"try_hint": "Long-press or hover any top-bar plaque icon to test tooltips.",
		},
		{
			"id": "turn_counter",
			"category": "Top Bar",
			"target_key": "turn_label",
			"title": "⏱ Turn Counter (T#) & Split Corner Top Bar",
			"body": "• Two framed corner panels (Top-Left for Turn & Yields, Top-Right for 7 action plaques) leave the center sky open for map panning.\n• T# shows the current %s number (plus Turn Limit if set). Move units, manage %s, pick %s, then end your %s so AI Rivals and ☠ %s act." % [turn_term, city_plural, tech_term, turn_term, raider_name],
		},
		{
			"id": "top_yields",
			"category": "Top Bar",
			"target_key": "yields_strip",
			"title": "📊 Minimalist Core Yields & Breakdown Popovers",
			"body": "\n".join(yield_bullets) + "\n• Minimalist Resource & Stat Icons + Tappable Yield Breakdown Popovers: Tap ANY Core Yield to inspect per-city & empire totals!",
		},
		{
			"id": "resources_btn",
			"category": "Top Bar",
			"target_key": "resources_button",
			"title": "💎 Resources Ledger & Strategic Supply",
			"body": "• Minimalist diamond plaque counts controlled map resources (★ = unimproved, ready for a Builder).\n• Bonus Resources boost tile yields; Strategic Resources grant Strategic Supply (+15% Strength & -20% Cost); Luxury Resources add +2 Culture/t per unique type.",
			"action_label": "👁 Resources",
			"action_kind": "open_resources",
		},
		{
			"id": "tech_btn",
			"category": "Top Bar",
			"target_key": "tech_button",
			"title": "🌳 Visual %s Tree & City Offense Branch" % tech_term,
			"body": "• Pinch or tap −/+/Fit to zoom, toggle 🔗 Links, and tap any card to glow its lineage & preview sprite unlocks (%s Unique Unit, Buildings, 🌟 Wonders).\n• Explore Branching Tech Tracks (🌾 Civic, ⛵ Maritime, 📜 Scholarship, ⚔ Military incl. Siegecraft → Fortress Ballistics → Bastion Artillery for Range-3 & 2× Volley splash cities!) or press 🎯 Research Path on locked techs." % nation_term,
			"action_label": "👁 Tech Tree",
			"action_kind": "open_tech",
			"try_hint": "Open the Tech Tree and pick your first Technology (optional).",
		},
		{
			"id": "policies_btn",
			"category": "Top Bar",
			"target_key": "policies_button",
			"title": "📜 Visual Policy Tree, Forks & Ideologies",
			"body": "• Uses 🎭 Policy Points from Culture (★ when ready — Zero Forced Picks). Pinch/Fit to zoom & tap any card to inspect bonuses or press 📜 Adopt inline.\n• Features Mutually Exclusive Doctrinal Forks (✕ dashed red) and 3-Way National Ideology Capstones.",
			"action_label": "👁 Policy Tree",
			"action_kind": "open_policies",
		},
		{
			"id": "empire_btn",
			"category": "Top Bar",
			"target_key": "empire_button",
			"title": "🏛 Empire Hub & 🐫 Trade Routes",
			"body": "• 4-tab Command Center: Cities, Units, Resources, and 🐫 Trade Routes.\n• Trade Routes (⇄ lines): Domestic boosts Food & Production; International with peaceful neighbors boosts Gold & Science. Also shows your %s's Pros, Cons & ⭐ Unique Unit." % nation_term,
			"action_label": "👁 Empire Hub",
			"action_kind": "open_empire",
		},
		{
			"id": "world_btn",
			"category": "Top Bar",
			"target_key": "world_button",
			"title": "🌐 World Hub, First Contact & Diplomacy",
			"body": "• Tracks Victory Conditions (%s), Diplomacy, and Turn Log. Flashes ⚠/❗ for Overtaking-Only Warnings.\n• First Contact: Undiscovered civs stay hidden as Unmet Civilization (?) until spotted! Diplomacy shows Diplomacy Color Badges, a visual -100…+100 Relation Meter, collapsible ℹ Info traits, Peace/Truce/Alliance/War, Tributary Vassal, Diplomatic Gifts & Resource Trade Deals." % vic_summary,
			"action_label": "👁 World Hub",
			"action_kind": "open_world",
		},
		{
			"id": "diplomacy_treaties",
			"category": "Diplomacy & Setup",
			"target_key": "world_button",
			"title": "🚪 Closed Borders, 🔬 Research Pacts & Match Setup",
			"body": "• Closed Borders: Peaceful foreign borders block military units (Scouts & Civilians pass). Sign 🚪 Open Borders (20T, +10 Opinion) or 🤝 Alliance for access, or 🔬 Research Pacts (40🪙 each, +15% Science, 25T)!\n• Tabbed Match Setup (Main Menu → New Game): 3 clean tabs (Empire / World / Rules) with 5 Difficulty Presets (Explorer → Deity), Closed Borders & Stability toggles.",
		},
		{
			"id": "undo_and_menu",
			"category": "Top Bar",
			"target_key": "undo_menu_pair",
			"title": "↶ Safe Undo, ☰ Menu & Mod-Pinned Saves",
			"body": "• ↶ Safe Undo reverses your last action inside the current turn (lockable via Strict Ironman Undo).\n• ☰ System Menu opens a compact scrollbar-free 2×4 grid with Tech/Policy Trees, 💾 Save / Load (4 Manual Save Slots with Mod-Pinned profiles + 3-Turn Rolling Autosaves + automatic Background Autosave), 📖 Codex, 🎓 Live Guide, 📜 Recap & ⚙ Settings.",
		},
		{
			"id": "settings_overview",
			"category": "Top Bar",
			"target_key": "undo_menu_pair",
			"title": "⚙ Settings, Orchestral Music & Mod Validator",
			"body": "• Tune UI Scale (85%–130%), HUD Primary Color, AI Turn Speed (1× / ⚡2× / ⏩ Instant), and Map Hex Grid (Off / Subtle / Crisp).\n• Audio & Feel: Orchestral Main Menu & Era Music + City Founded Sound Effects (cleanly silenced elsewhere), ✨ Reduce Motion, Haptics, 2-Tap Move Confirm, and Strict Ironman Undo (plus Live Mod Validator under Main Menu → 🧩 Mods).",
		},
		{
			"id": "minimap_and_alerts",
			"category": "Map Chrome",
			"target_key": "minimap_dock",
			"title": "🗺 Tactical Minimap & Turn-Start Alert Chips",
			"body": "• Tap or drag the Tactical Minimap (top-left) to jump anywhere; tap its 🗺 plaque to collapse/expand. Displays terrain, fog, borders, %s, units & ☠ Raider Camps.\n• Swipeable Turn-Start Alert Chips stack top-right (⚔ Combat, 🌟 Wonder, ⚠ Threat, 🧭 Scout) — tap to jump or swipe right to dismiss." % city_plural,
		},
		{
			"id": "zoom_and_yields",
			"category": "Zoom & Map",
			"target_key": "zoom_controls",
			"title": "🔍 Semantic Zoom Rail: City Grandeur & Tactical",
			"body": "• Tap +, Tier, or − on the right rail to cycle 4 zoom tiers:\n• 🏙 City Grandeur — 19-slot precinct showing hand-inked Buildings, 🌟 Wonders & blueprints (tap any sub-hex to inspect!).\n• 🔍 Tactical — Resource Medallions, Ancient Ruins, Raider Camps, Tile Improvements & automatic Tile Yield tags (2F 1P 0G).",
			"action_label": "👁 Cycle Zoom",
			"action_kind": "cycle_zoom",
			"try_hint": "Tap 👁 Cycle Zoom or the Tier icon on the right edge.",
		},
		{
			"id": "zoom_atlas_tiers",
			"category": "Zoom & Map",
			"target_key": "zoom_controls",
			"title": "🗺 Regional Cities & 🌍 Strategic Atlas",
			"body": "• 🗺 Regional Zoom — watch Multi-Pop Hand-Inked Cities evolve (Hamlet → Town → Walled City → Metropolis → Capital Citadel → Imperial Megacity) with Heraldic Crests.\n• 🌍 Strategic Atlas — empire-wide map with Distinct Dark-Cased & Alternating Shared Borders (tap any discovered rival territory to open Diplomacy!).",
		},
		{
			"id": "map_lenses",
			"category": "Zoom & Map",
			"target_key": "zoom_controls",
			"title": "👁 Map Lenses: Resources, Threat, Trade & Stability",
			"body": "• Tap 👁 Lens at the top of the right rail to toggle fog-honest overlays without cluttering the map:\n• 💎 Resources, ⚔ Threat (visible enemy ranges), 🐫 Trade (corridors & met partners), and ⚖ Stability (Golden / Stable / Unrest).",
		},
		{
			"id": "drawer_basics",
			"category": "Unit Drawer",
			"target_key": "context_drawer",
			"title": "🧭 Minimalist Bottom Info Panel & Unit/City Switch",
			"body": "• Enlarged Info Column displays a color-coded badge (UNIT / CITY / RIVAL / TILE), minimalist custom-icon stat & yield chips, and Stacked Unit Selector Pills (▶ UnitName).\n• Separate Unit & City Grids: Keep tapping any stacked hex to cycle smoothly through every Unit and the City (tap ✕ bottom-right to deselect).",
		},
		{
			"id": "drawer_actions_and_builder",
			"category": "Unit Drawer",
			"target_key": "context_drawer",
			"title": "⚡ Action Grid, Utility Column & Builder Ribbon",
			"body": "• Right-Side Large Icon Grid (Zero-Overflow Action Grid): Every action renders on a sculpted square walnut-brass plaque with centered icon + auto-fitted engraved caption (🔍 Unit Inspector, 💤 Sleep, ⏭ Skip, 👤 Split / 👥 Army, ⬆ Upgrade — zero hidden menus or scrollbars).\n• Right-Side Utility Column docks ▾ Collapse top-right and ✕ Deselect bottom-right on matching square plaques. Builder Build Ribbon floats above the drawer for improvements & 🛤 Roads.",
		},
		{
			"id": "found_and_cities",
			"category": "Cities & Growth",
			"target_key": "context_drawer",
			"title": "🏛 Founding %s & Manage %s Half-Sheet" % [city_plural, city_term],
			"body": "• Select your Settler and tap 🏛 Found to establish your Capital (with the bronze settlement bell!) and watch it grow across 6 visual Population tiers.\n• Manage %s (🏛 City) opens as a build-first docked Half-Sheet with unit sprite thumbnails, Antique Gold active cards, Verdigris-Teal queued items (x1/x2/x3 counters & non-blocking left-map queue toasts!), collapsible Focus & Plans ▼ drawer, Rush-Buy, 🎯 Fire (upgradable via Watchtower → Ballista Bastion → Trebuchet Keep → Artillery Battery!) & 🗺 +Tile Dynamic Tile Costs." % city_term,
			"try_hint": "Tap 🏛 Found in the bottom drawer to found your capital live!",
		},
		{
			"id": "city_automation",
			"category": "Cities & Growth",
			"target_key": "context_drawer",
			"title": "🏛 Governor Personalities, 🚩 Rally & 1-Tap Build",
			"body": "• 🏛 City Governor (Unlocked at Writing): Pick from 6 Governor Personalities (Agrarian, Merchant, Forgemaster, Archivist, Patron, Castellan) to auto-manage idle queues! Manage %s preserves scroll position & adds 1-tap Build/Train.\n• 🚩 Rally Points & 📋 Build Templates: Tap 🚩 Rally to auto-march trained troops to any hex, or apply 1-tap Build Templates (🌱 Growth, 🏰 Fortress, 📚 Scholar)." % city_term,
		},
		{
			"id": "auto_workers_and_army_march",
			"category": "Automation",
			"target_key": "context_drawer",
			"title": "⚙ Dynamic Auto-Improve Workers & Army Choice",
			"body": "• ⚙ Auto-Improve Workers (Unlocked at Masonry): Set Priority 1 / 2 / 3 improvements on any Builder — it automatically improves tiles strictly inside your own borders and pauses near enemies!\n• 👥 Army vs 👤 Split Choice: Moving or setting Multi-Turn Waypoints as a full Army stays your choice (toggle 👤 Split anytime for solo moves).",
		},
		{
			"id": "city_stability_and_golden_ages",
			"category": "Cities & Growth",
			"target_key": "context_drawer",
			"title": "⚖ City Stability, Conquest Unrest & 🌟 Golden Ages",
			"body": "• City Stability (−10…+10): Luxuries, Garrisons, Fresh Water & Civic Buildings lift cities to 🌿 Golden (+15% yields); Overextension & Conquest Unrest cause ⚠ Unrest (−20% Prod/Gold).\n• Golden Ages: Keep avg Stability ≥ +5 for 3 turns to trigger a 10-turn Golden Age (🌟GA on the Top Bar: +1 Culture/city & +10% Gold)!",
		},
		{
			"id": "improvements_and_wonders",
			"category": "Cities & Growth",
			"target_key": "context_drawer",
			"title": "⚙ Auto-Worked Tiles, Harbors & 🌟 World Wonders",
			"body": "• Auto-Worked Improvements & Metropolis Takeover: Every Tile Improvement works automatically (scaling with Population), and Pop 5+/8+ Metropolises absorb neighboring improvements.\n• Coastal Buildings (Harbor) require a Coast hex; World Wonders are 1-per-world (50%% Production refund if beaten); captured %s offer Annex, Puppet, or Raze." % city_plural,
		},
		{
			"id": "wonders_and_heroes",
			"category": "Legends & World",
			"target_key": "map_center",
			"title": "✨ Natural Wonders & ★ Great Heroes",
			"body": "• ✨ Natural Wonders (8 Hand-Inked Landmarks): Randomized counts scale with map size, AI count, difficulty & terrain — discover them for Gold, Culture & empire bonuses!\n• ★ Great Heroes (6 Legends): Trigger a Mythic Arrival Event BEFORE spawning (explaining why & exact rarity!), then deploy above cities with bespoke sprites, auras & active Hero Powers!",
		},
		{
			"id": "movement_and_explore",
			"category": "Map Controls",
			"target_key": "map_center",
			"title": "🏃 2-Tap Move, 🚩 Waypoints, Ruins & 🧭 Auto-Explore",
			"body": "• 2-Tap Move Confirm previews path & cost on green hexes (optional 1-tap in Settings). Tap any distant explored hex for Multi-Turn Waypoints (🚩, auto-pauses near enemies).\n• Auto-Explore (🧭) hunts Ancient Ruins automatically; Builders lay Roads (🛤) that halve movement cost.",
			"try_hint": "Tap any green reachable hex twice to move a unit live.",
		},
		{
			"id": "combat_and_armies",
			"category": "Combat & Units",
			"target_key": "map_center",
			"title": "⚔ Versus Card, Hand-Inked Units & Tactical Armies",
			"body": "• Docked Combat Versus Card previews exact HP bars & modifiers without hiding the battlefield, paired with Haptics & Floating Combat Numbers (-N, ⚔ COMBINED ARMS!, ☠ SLAIN!, +XP).\n• Hand-Inked Units stack into decisive Tactical Armies (Cap 2→4) for strong HP-weighted support, Combined Arms Synergy (+15%/+20%), Coordinated Mass, Counter-Fire Suppression & live support volleys!",
		},
		{
			"id": "promotions_and_tactics",
			"category": "Combat & Units",
			"target_key": "map_center",
			"title": "★ Promotions, 🔥 Encirclement Siege & 🏳 Surrender",
			"body": "• Combat-Only Veteran Promotions (16 class-tagged Tier I–III choices in a 2-column viewport-safe dialog): unlock Blitz, March, Range +1, Logistics, Field Medic, Raider & Boarding Party — Upgrades Retain Promotions!\n• 🔥 Encirclement Siege (3+ hostile sides) cuts city healing & −20%/−30% Defense ([Besieged]); beaten AIs send Royal Council Surrender Offers (Tribute, City, or Vassal)! Also master Stances, Flanking, Rivers & ☠ Raider Camps.",
		},
		{
			"id": "dilemmas_and_eurekas",
			"category": "Empire Milestones",
			"target_key": "tech_button",
			"title": "👑 66-Event Chronicle Gallery & ⚡ Eurekas",
			"body": "• Full-Page Cinematic Dilemmas & Post-Turn-20 Adaptive World Events (⚖ Event): Diagonal woodcut moral dilemmas pit your Sovereign & Personality vs Petitioners across 66 events (incl. 6 Mythic Hero Arrivals), scaled to Difficulty, Map & AI Count!\n• 📜 Chronicle Gallery (Main Menu): Locked events show ONLY mysterious names; once encountered, relive their full portrait & YOUR unique sovereign chronicle! Also earn ⚡ Eureka Boosts (−30% Science).",
		},
		{
			"id": "city_states_and_coalitions",
			"category": "Diplomacy & AI",
			"target_key": "world_button",
			"title": "🏰 City-States, Leader Agendas & 🎭 Adaptive AI",
			"body": "• 🏰 City-States (🌐 World Hub → City-States): Dedicated pop-wise skylines (3 tiers each), Unique City-State Personalities & Unique Buildings (Suzerain or pre-built on peaceful Annexation at 100 Inf)! Living Leader Agendas also shape Opinion.\n• 🛡 Defensive Pacts, 🎭 Adaptive Difficulty & Campaign Twists: Try Adaptive AI (adjusts after Turn 18) & 4 Twists (Raider Surge, One-City Challenge, Wonder Mania, Blitz Warfare) alongside Amphibious & Anti-Runaway Coalitions!",
		},
		{
			"id": "smart_fab_and_ai_turn",
			"category": "Turn Flow",
			"target_key": "primary_fab",
			"title": "⚡ Smart Action Button, ⏳ AI Banner & Smart Back",
			"body": "• Smart Action Button guides every step: 🏳 Terms / ⚖ Event → ★ Promo → ▶ Unit → 🏛 %s → 🔬 Tech → ✓ Turn. Live AI Turn Banner (⏳) shows each rival (masked until First Contact) with a 1-tap AI Turn Speed toggle.\n• Smart Back Navigation steps smoothly out of modals & modes. Tap ✓ Finish to keep playing — replay anytime via ☰ → 🎓 Live Guide!" % city_term,
		},
	]
	return steps
