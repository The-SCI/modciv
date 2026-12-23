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
var _body_label: Label
var _status_label: Label
var _back_btn: Button
var _action_btn: Button
var _next_btn: Button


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
	sb.bg_color = Color(0.06, 0.10, 0.17, 0.97)
	sb.border_color = RING_COLOR
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.shadow_size = 10
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.62)
	_card.add_theme_stylebox_override("panel", sb)

	_card_margin = MarginContainer.new()
	_card_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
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
	_category_badge.add_theme_font_size_override("font_size", 12)
	top_row.add_child(_category_badge)

	_progress_label = Label.new()
	_progress_label.name = "ProgressLabel"
	_progress_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_progress_label.add_theme_color_override("font_color", Color(0.68, 0.80, 0.94))
	_progress_label.add_theme_font_size_override("font_size", 13)
	top_row.add_child(_progress_label)

	_exit_btn = Button.new()
	_exit_btn.name = "ExitTutorialButton"
	_exit_btn.text = "✕"
	_exit_btn.tooltip_text = "Exit Guided Tutorial (replay anytime in ☰ Menu)"
	_exit_btn.custom_minimum_size = Vector2(36, 30)
	_exit_btn.pressed.connect(func() -> void: stop(false))
	top_row.add_child(_exit_btn)
	vbox.add_child(top_row)

	# Row 2: Title
	_title_label = Label.new()
	_title_label.name = "StepTitle"
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.add_theme_color_override("font_color", Color(0.99, 0.97, 0.90))
	_title_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(_title_label)

	# Row 3: Dynamic concise body (zero ScrollContainer — Coach Card auto-sizes cleanly to fit!)
	_body_label = Label.new()
	_body_label.name = "StepBody"
	_body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.add_theme_color_override("font_color", Color(0.86, 0.92, 0.98))
	_body_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_body_label)

	# Row 4: Live interactive prompt / completion badge
	_status_label = Label.new()
	_status_label.name = "StepStatus"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.visible = false
	vbox.add_child(_status_label)

	# Row 5: Footer buttons (Back | Optional Action | Next/Finish)
	var foot: HBoxContainer = HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)

	_back_btn = Button.new()
	_back_btn.name = "TutorialBackButton"
	_back_btn.text = "◀ Back"
	_back_btn.tooltip_text = "Previous tutorial step"
	_back_btn.custom_minimum_size = Vector2(92, 42)
	_back_btn.pressed.connect(prev_step)
	foot.add_child(_back_btn)

	_action_btn = Button.new()
	_action_btn.name = "TutorialActionButton"
	_action_btn.text = "👁 Try"
	_action_btn.tooltip_text = "Open or try this feature live"
	_action_btn.custom_minimum_size = Vector2(118, 42)
	_action_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action_btn.visible = false
	_action_btn.pressed.connect(_on_action_btn_pressed)
	foot.add_child(_action_btn)

	_next_btn = Button.new()
	_next_btn.name = "TutorialNextButton"
	_next_btn.text = "Next ▶"
	_next_btn.tooltip_text = "Next tutorial step"
	_next_btn.custom_minimum_size = Vector2(116, 42)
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
	_category_badge.add_theme_font_size_override("font_size", clampi(int(roundf(12.0 * sc)), 10, 18))
	_progress_label.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * sc)), 11, 19))
	_title_label.add_theme_font_size_override("font_size", clampi(int(roundf(17.5 * sc)), 14, 25))
	_body_label.add_theme_font_size_override("font_size", clampi(int(roundf(13.8 * sc)), 11, 20))
	_status_label.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * sc)), 11, 19))
	_exit_btn.custom_minimum_size = Vector2(roundf(36.0 * sc), roundf(32.0 * sc))
	var bh: float = roundf(42.0 * sc)
	_back_btn.custom_minimum_size = Vector2(roundf(90.0 * sc), bh)
	_action_btn.custom_minimum_size = Vector2(roundf(122.0 * sc), bh)
	_next_btn.custom_minimum_size = Vector2(roundf(114.0 * sc), bh)
	UITheme.style_primary_button(_next_btn, RING_COLOR)
	UITheme.style_primary_button(_action_btn, Color(0.22, 0.72, 0.94))


func _render_step(step: Dictionary) -> void:
	if _card == null:
		return
	_category_badge.text = "🎓 " + str(step.get("category", "GUIDE")).to_upper()
	_progress_label.text = "Step %d / %d" % [_step_index + 1, _steps.size()]
	_title_label.text = str(step.get("title", "Guided Tutorial"))
	_body_label.text = str(step.get("body", ""))

	_update_status_badge(step)

	_back_btn.disabled = (_step_index <= 0)
	var is_last: bool = (_step_index + 1 >= _steps.size())
	_next_btn.text = "✓ Finish" if is_last else "Next ▶"
	_next_btn.tooltip_text = "Finish tutorial and keep playing this match" if is_last else "Continue to next step"

	var act_label: String = str(step.get("action_label", ""))
	var act_kind: String = str(step.get("action_kind", ""))
	if not act_label.is_empty() and not act_kind.is_empty():
		_action_btn.text = act_label
		_action_btn.visible = true
	else:
		_action_btn.visible = false


func _update_status_badge(step: Dictionary) -> void:
	var sid: String = str(step.get("id", ""))
	if _completed_steps.has(sid):
		_status_label.text = "✅ " + str(_completed_steps[sid])
		_status_label.add_theme_color_override("font_color", Color(0.45, 0.96, 0.62))
		_status_label.visible = true
		return
	var hint: String = str(step.get("try_hint", ""))
	if not hint.is_empty():
		_status_label.text = "💡 Live Try: " + hint
		_status_label.add_theme_color_override("font_color", Color(0.56, 0.88, 1.0))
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
		# Graceful fallback cutout over center map
		var fw: float = minf(vp.x * 0.44, 480.0)
		var fh: float = minf(vp.y * 0.34, 240.0)
		resolved = Rect2((vp.x - fw) * 0.5, (vp.y - fh) * 0.44, fw, fh)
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

	# Dynamically widen the card on landscape screens so every step fits cleanly with ZERO scrollbars!
	var pref_w: float = roundf(580.0 * sc)
	if tkey == "zoom_controls":
		pref_w = minf(pref_w, maxf(320.0, spot.position.x - sl - 34.0))
	var card_w: float = clampf(pref_w, 300.0, maxf(300.0, safe_w - 28.0))
	_card.custom_minimum_size = Vector2(card_w, 0.0)
	_card.size = Vector2(card_w, 0.0)
	var min_h: float = _card_margin.get_combined_minimum_size().y + 12.0
	var max_h: float = maxf(180.0, safe_h - 104.0)
	if tkey == "context_drawer" or tkey == "primary_fab":
		max_h = maxf(160.0, spot.position.y - st_p - 90.0)
	elif tkey == "map_center":
		max_h = maxf(160.0, vp.y - sb_p - spot.end.y - 24.0)
	else:
		max_h = maxf(180.0, vp.y - sb_p - spot.end.y - 26.0)
	var card_h: float = clampf(min_h, 152.0, max_h)
	_card.custom_minimum_size = Vector2(card_w, card_h)
	_card.size = Vector2(card_w, card_h)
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
	## Builds the complete 16-step live guided walkthrough dynamically from the active Ruleset
	## so both Base Empire 4X and Total Conversion mods stay 100% accurate.
	var city_term: String = ruleset.get_term("city", "City") if ruleset != null else "City"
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
			"body": "• This tour runs on a LIVE playable match — every button and hex stays interactive!\n• 4X Loop: Explore the Seamless 3-Variant Hand-Inked Terrain map (complete with cross-biome transitions, fertile directional river-bank floodplains, Cobblestone Roads, stone bridges & Distinct Dark-Cased Territory Borders), Expand with %ss, Exploit yields & resources, and Exterminate or outpace rival %ss.\n• Kinetic Pan Inertia & Midpoint Pinch-Zoom: Drag & flick to coast smoothly across the map, pinch with two fingers (or tap + / −), or double-tap empty explored hexes to zoom in.\n• Long-Press Touch Tooltips: Hold ANY HUD icon for 0.35s to preview its full label above your finger without triggering it.\n• Split Corner Top Bar & Zero-Scrollbar Dynamic Panels: Distinct Obsidian-Bronze Royal Bookcloth & Patinated Verdigris Bronze UI + Vollkorn Atlas Font + Crisp 50-Icon Minimalist 128×128 Mipmapped Bloom Icon Pack (including Minimalist Resource & Stat Icons + Broad Zero-Padding Plaque Buttons; customize HUD Primary Color anytime in ⚙ Settings; 100%% mod-overridable)." % [city_term, nation_term],
			"try_hint": "Drag the map or long-press any top-bar plaque icon to test tooltips.",
		},
		{
			"id": "turn_counter",
			"category": "Top Bar",
			"target_key": "turn_label",
			"title": "⏱ Turn Counter (T#) & Split Corner Top Bar",
			"body": "• Split Corner Top Bar: Two cleanly framed corner panels (Top-Left for Turn & Yields, Top-Right for 7 action plaques) leave the open center sky completely free for map visibility and panning.\n• T# shows the current %s number (plus Turn Limit if configured in Match Setup).\n• Turn Flow: First you move units, manage %ss, pick %s, and run Diplomacy; when you end your %s, AI Rivals and ☠ %s take their turns in order." % [turn_term, city_term, tech_term, turn_term, raider_name],
		},
		{
			"id": "top_yields",
			"category": "Top Bar",
			"target_key": "yields_strip",
			"title": "📊 Minimalist Core Yields & Breakdown Popovers",
			"body": "\n".join(yield_bullets) + "\n• Minimalist Resource & Stat Icons + Tappable Yield Breakdown Popovers: Tap ANY Core Yield in the Top-Left Panel to inspect per-city & empire totals with a 1-tap shortcut to Empire Details.\n• Stockpiled yields show Bank (+Net/t); per-turn yields show your empire's live output.",
		},
		{
			"id": "resources_btn",
			"category": "Top Bar",
			"target_key": "resources_button",
			"title": "💎 Resources Ledger & Strategic Supply",
			"body": "• Broad zero-padding minimalist diamond plaque shows how many map resources your borders control; ★ marks an unimproved resource waiting for a Builder.\n• Bonus Resources boost tile Food/Production/Gold.\n• Strategic Resources grant Strategic Supply (+15% Combat Strength & -20% Production Cost for matching units).\n• Luxury Resources add +2 Culture/t per unique type and can be traded in Diplomacy.",
			"action_label": "👁 Resources",
			"action_kind": "open_resources",
		},
		{
			"id": "tech_btn",
			"category": "Top Bar",
			"target_key": "tech_button",
			"title": "🌳 Visual %s Tree & Research Path" % tech_term,
			"body": "• Corner badge shows ★ when idle, #%% progress while researching, or ✓ when complete.\n• Opens the full-screen 2D Visual %s Tree organized by Branching Tech Tracks (🌾 Civic, ⛵ Maritime, 📜 Scholarship, ⚔ Military) plus 📋 List View.\n• Tap any future locked tech and press 🎯 Research Path to queue all prerequisites automatically.\n• ⭐ marks technologies that unlock your %s's Unique Unit!" % [tech_term, nation_term],
			"action_label": "👁 Tech Tree",
			"action_kind": "open_tech",
			"try_hint": "Open the Tech Tree and pick your first Technology (optional).",
		},
		{
			"id": "policies_btn",
			"category": "Top Bar",
			"target_key": "policies_button",
			"title": "📜 Visual Policy Tree, Forks & Ideologies",
			"body": "• Uses 🎭 Policy Points earned from Culture; ★ glows whenever a policy is affordable.\n• Zero Forced Picks: Unspent Policy Points NEVER block End Turn.\n• Opens the 4-Tier Visual Policy Tree with Mutually Exclusive Doctrinal Forks (✕ dashed red) and 3-Way National Ideology Capstones.",
			"action_label": "👁 Policy Tree",
			"action_kind": "open_policies",
		},
		{
			"id": "empire_btn",
			"category": "Top Bar",
			"target_key": "empire_button",
			"title": "🏛 Empire Hub & 🐫 Trade Routes",
			"body": "• 4-tab Empire Command Center: Cities, Units, Resources, and 🐫 Trade Routes.\n• Trade Routes (⇄ dashed map lines): Domestic routes boost Food & Production (green); International routes with peaceful neighbors boost Gold & Science (gold).\n• Also displays your %s's asymmetric Pros, Cons, and ⭐ Unique Unit." % nation_term,
			"action_label": "👁 Empire Hub",
			"action_kind": "open_empire",
		},
		{
			"id": "world_btn",
			"category": "Top Bar",
			"target_key": "world_button",
			"title": "🌐 World Hub, First Contact & Diplomacy",
			"body": "• Tracks all active Victory Conditions (%s), Diplomacy, and Turn Log inside a sleek auto-fit dialog.\n• First Contact & Hidden Identities: Undiscovered civilizations stay masked as Unmet Civilization (?) across Diplomacy, Victory Race, AI Turn Banner, Trade Routes, and Wonders until your scouts or borders spot them!\n• Overtaking-Only Warnings: This plaque flashes ⚠ / ❗ ONLY when a rival is actively overtaking you toward Victory.\n• Diplomacy features Diplomacy Color Badges, Peace / Truce / Alliance / War, Tributary Vassal capitulation, Diplomatic Gifts, and 10-turn Resource Trade Deals." % vic_summary,
			"action_label": "👁 World Hub",
			"action_kind": "open_world",
		},
		{
			"id": "undo_and_menu",
			"category": "Top Bar",
			"target_key": "undo_menu_pair",
			"title": "↶ Safe Undo, ☰ System Menu & Background Autosave",
			"body": "• ↶ Safe Undo reverses your last move/action inside the current turn (lockable via Strict Ironman Undo).\n• ☰ System Menu opens a compact scrollbar-free 2×4 grid holding Tech & Policy Tree shortcuts, 💾 Save / Load (4 Manual Save Slots with Mod-Pinned profiles + 3-Turn Rolling Autosaves + 1-tap Switch Mods & Load + automatic Background Autosave on app switch), 📖 Tutorial Codex, 🎓 Live Guide (replay anytime), 📜 Recap, Main Menu, and ⚙ Settings.\n• Settings include UI Scale (85%–130%), HUD Primary Color (8 presets including Match Civ + Custom Hex keeping Patinated Verdigris Bronze trim), AI Turn Speed (1× / ⚡2× / ⏩ Instant), Map Hex Grid (Off / Subtle / Crisp), 4-channel Audio Mixer (Master, 20 Tactile Sound Effects, Zoom Ambience & Optional Era Music), ✨ Reduce Motion, Haptics (ON/OFF), 2-Tap Move Confirm, and Strict Ironman Undo (plus Live Mod Validator in Main Menu → 🧩 Mods).",
		},
		{
			"id": "minimap_and_alerts",
			"category": "Map Chrome",
			"target_key": "minimap_dock",
			"title": "🗺 Tactical Minimap & Swipeable Turn-Start Alert Chips",
			"body": "• Collapsible Tactical Minimap (top-left): Tap or drag anywhere to jump the camera instantly; tap its broad zero-padding Map Scroll plaque (🗺) to collapse or expand.\n• Shows terrain, fog of war, dark-cased empire borders, %ss, units, ☠ Raider Camps, and your white camera box.\n• Swipeable Turn-Start Alert Chips stack compactly in the upper-right (⚔ Combat, 🌟 Wonder, ⚠ Threat, 🧭 Scout) — tap any pill to jump straight to the event or swipe right to dismiss." % city_term,
		},
		{
			"id": "zoom_and_yields",
			"category": "Zoom & Map",
			"target_key": "zoom_controls",
			"title": "🔍 4-Tier Semantic Zoom Rail (+ / Tier / −)",
			"body": "• Slim 3-button right rail (+, Zoom Tier, −) cycles 4 Semantic Zoom Tiers (and crossfades zoom-adaptive ambience from sea breeze → plains → city hearth!):\n   🏙 City Grandeur — 19-slot hex-inside-hex precinct showcasing hand-inked Building & 🌟 Wonder sprites plus translucent construction blueprints (tap any sub-hex to inspect!)\n   🔍 Tactical — crisp combat, hand-inked Resource Medallions, Ancient Ruins, Raider Camps & organic Tile Improvements with automatic Tile Yield tags (2F 1P 0G) & fanned stacks\n   🗺 Regional — evolving Multi-Pop Hand-Inked Cities (Hamlet → Town → Walled City → Metropolis → Capital Citadel → Imperial Megacity) with live faction banners & Heraldic Crests\n   🌍 Strategic Atlas — empire map with Distinct Dark-Cased & Alternating Shared Borders (tap discovered rival borders for Diplomacy!)",
			"action_label": "👁 Cycle Zoom",
			"action_kind": "cycle_zoom",
			"try_hint": "Tap 👁 Cycle Zoom or the Tier icon on the right edge.",
		},
		{
			"id": "drawer_basics",
			"category": "Unit Drawer",
			"target_key": "context_drawer",
			"title": "🧭 Minimalist Bottom Info Panel & Right-Side Controls",
			"body": "• Enlarged Info Column shows a color-coded Selection Badge (UNIT / CITY / RIVAL / TILE), a crisp minimalist custom-icon stat & yield chip row (matching the Top Bar icons for HP, Moves, Attack, Ranged, Sight, Defense & all 5 Core Yields), Stacked Unit Selector Pills (▶ UnitName), and a minimalist-icon clickable co-entity chip.\n• Separate Unit & City Grids: When a Unit and City share one hex, 1st tap selects the Unit and 2nd tap switches straight to the City (3rd tap deselects).\n• Right-Side Large Icon Grid (Zero-Overflow Action Grid, Zero Scrollbars): Every available action appears directly as a minimalist icon + one-word caption (including 🔍 Unit Inspector, 💤 Sleep, ⏭ Skip, 👤 Split / 👥 Army, ⬆ Upgrade — zero hidden ⋯ menus, dynamically sized so the drawer never scrolls!).\n• Right-Side Utility Column: ▾ Collapse sits top-right of the drawer with permanent ✕ Deselect ALWAYS directly below it on the bottom-right!\n• Builder Build Ribbon floats neatly above the drawer with minimalist icons whenever a Builder can build improvements or 🛤 Roads.",
		},
		{
			"id": "found_and_cities",
			"category": "Cities & Growth",
			"target_key": "context_drawer",
			"title": "🏛 Founding %ss, Evolving Cities, Harbors & Wonders" % city_term,
			"body": "• Select your Settler and tap 🏛 Found to establish your Capital! Watch your %s visually evolve across 6 Population tiers (Hamlet → Town → Walled City → Metropolis → Capital Citadel → Imperial Megacity) with live team-colored banners & Heraldic Crests. Manage %s (🏛 City) showcases hand-inked Building, 🌟 World Wonder & Unit thumbnails, Production Queue, Focus (⚖ 🌾 ⚒ 🪙 🔬 🎭), Rush-Buy, 🎯 Fire bombardment, 🗺 +Tile Dynamic Tile Costs (Gold = affordable, Red = need Gold), and 1-per-world Wonders (50%% Production refund if beaten).\n• ⚙ Auto-Worked Improvements & Metropolis Takeover: Every hand-inked Tile Improvement (Farm, Mine, Lumber Mill, Trading Post) works automatically (zero manual tile-locking!), scales yields with Population (👥), and growing Metropolises (Pop 5+/8+) absorb neighboring improvements.\n• ⚓ Coastal Buildings (Harbor) require a Coast-adjacent %s; captured %ss let you Annex, Puppet, or Raze." % [city_term, city_term, city_term, city_term],
			"try_hint": "Tap 🏛 Found in the bottom drawer to found your capital live!",
		},
		{
			"id": "movement_and_explore",
			"category": "Map Controls",
			"target_key": "map_center",
			"title": "🏃 2-Tap Move, 🚩 Waypoints, ✦ Ruins & 🧭 Auto-Explore",
			"body": "• 2-Tap Move Confirm: Tap any highlighted green hex to preview path & movement cost; tap again (or ✓) to confirm (or disable in Settings for 1-tap instant move).\n• Multi-Turn Waypoints (🚩): Tap any distant explored hex to plot a cyan ~NT route; your unit marches automatically each turn and pauses safely if enemies appear.\n• Auto-Explore (🧭): Continuously explores fog, prioritizes hand-inked Ancient Ruins for instant rewards, routes around mountains, and pauses if a hostile is right beside it.\n• Roads (🛤): Built by Builders to halve movement cost (0.5×).",
			"try_hint": "Tap any green reachable hex twice to move a unit live.",
		},
		{
			"id": "combat_and_armies",
			"category": "Combat & Units",
			"target_key": "map_center",
			"title": "⚔ Docked Combat Versus Card, Combined-Arms Armies & ☠ Raiders",
			"body": "• Docked Combat Versus Card: Tapping an enemy opens a bottom-center Versus Card (live HP bars with predicted damage, modifiers & Attack/Cancel) without blocking the battlefield!\n• Distinct Hand-Inked Units & Heraldic Crests: Every unit has a unique hand-inked silhouette with live Team-Color livery + Heraldic Shield Crests (unmet civs show '?'), categorized steel/bow/cavalry/siege audio, matching unit sprite thumbnails inside dialogs, plus tactile Haptics & combat micro-shake.\n• Decisive Tactical Armies (👥 vs 👤 Split): Stack combat units (Cap 2→4 via techs) for strong HP-weighted support (+58% melee, +68% ranged, +72% siege vs cities), Combined Arms Synergy (+15%/+20%), Coordinated Mass (+15% dmg/unit) & Counter-Fire Suppression (-15% counter-dmg/unit) with live supporting volleys! Toggle Split anytime for solo attacks.\n• Tactics: Stances (⚔ Assault, 🏹 Skirmish, 🛡 Fortify), Counter-Classes, Flanking (+10%/+20%), Rivers (-20%), [Besieged] cities (stops healing), and hand-inked Raider Camps with flickering embers (clear for Gold + XP bounty).\n• Combat-Only Veteran Promotions (★): Compact 2-column viewport-safe Promotion Dialog for military units only (never Builders/Settlers), itemized by Promotion Name in Combat Preview, and Upgrades Retain Promotions (⬆ Upgrade).\n• Floating Combat Numbers pop up staggered during ~1s clashes (-N, ⚔ COMBINED ARMS!, ☠ SLAIN!, +XP, ★ LEVEL UP!, +🪙).",
		},
		{
			"id": "smart_fab_and_ai_turn",
			"category": "Turn Flow",
			"target_key": "primary_fab",
			"title": "⚡ Smart Action Button, ⏳ AI Turn Banner & Smart Back",
			"body": "• Bottom-right Smart Action Button automatically guides your next step:\n   ★ Promo → ▶ Unit → 🏛 %s → 🔬 Tech → ✓ Turn.\n• Live AI Turn Banner (⏳): After tapping ✓ Turn, watch each rival's color-badged turn banner (undiscovered rivals display as Unmet Civilization until First Contact), 1-line event ticker, and 1-tap AI Turn Speed pill (1× / ⚡2× / ⏩ Instant — Instant always animates combat involving your own empire!).\n• Smart Back Navigation: Back / Escape or ← steps smoothly up modal screens, closes Combat Versus / Yield Popovers, clears modes/selection, or opens ☰ Menu on a clean map instead of quitting.\n• Tap ✓ Finish to keep playing — replay anytime via ☰ Menu → 🎓 Live Guide!" % city_term,
		},
	]
	return steps
