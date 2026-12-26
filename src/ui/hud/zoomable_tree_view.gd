class_name ZoomableTreeView
extends Control
## Zoomable & pannable viewport wrapper for Sample A Tech & Policy trees.
## Implements:
## - Explicit gesture state machine (IDLE -> PRESS -> PAN | PINCH -> SETTLE -> IDLE)
##   so two-finger pinch-zoom never fires accidental node taps or post-pinch jumps.
## - Two-stage rendering: fast transform preview during active pinch, crisp canvas re-layout
##   on release or button step with anchor-point preservation.
## - Floating bottom-right Zoom Pill (− | 100% | + | Fit) + mouse wheel / trackpad magnify support.

signal zoom_changed(new_zoom: float)
signal background_tapped

enum GestureState { IDLE, PRESS, PAN, PINCH, SETTLE }

const MIN_ZOOM: float = 0.55
const MAX_ZOOM: float = 1.45
const ZOOM_STEPS: Array[float] = [0.55, 0.70, 0.85, 1.00, 1.20, 1.45]
const PAN_THRESHOLD_PX: float = 20.0
const TAP_MAX_MS: int = 550

var _scroll: TouchScrollContainer
var _canvas: Control = null
var _pill_panel: PanelContainer
var _zoom_pct_btn: Button
var _ui_scale: float = 1.0
var _zoom: float = 1.0
var _preview_zoom: float = 1.0

var _gesture_state: int = GestureState.IDLE
var _touches: Dictionary = {} # touch_index: int -> Vector2
var _last_touch_ms: int = 0
var _press_start_pos: Vector2 = Vector2.ZERO
var _press_start_ms: int = 0
var _pinch_start_dist: float = 1.0
var _pinch_start_zoom: float = 1.0
var _pinch_anchor_local: Vector2 = Vector2.ZERO
var _suppress_card_taps: bool = false


func _init() -> void:
	clip_contents = true


func setup(tree_canvas: Control, ui_scale: float = 1.0, initial_zoom: float = 1.0, scroll_name: String = "TreeScroll") -> void:
	_ui_scale = clampf(ui_scale, 0.80, 1.50)
	_zoom = clampf(initial_zoom, MIN_ZOOM, MAX_ZOOM)
	_preview_zoom = _zoom
	_canvas = tree_canvas

	for c: Node in get_children():
		remove_child(c)
		c.queue_free()

	# Sample P4 seamless Fire-Aged Imperial Folio backdrop behind the scroll viewport
	# so zoomed-out or single-branch trees always rest on continuous aged map paper!
	var folio_tex: Texture2D = UITheme.get_tree_folio_texture()
	if folio_tex != null:
		var bg_rect: TextureRect = TextureRect.new()
		bg_rect.name = "FolioPaperBackdrop"
		bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg_rect.texture = folio_tex
		bg_rect.stretch_mode = TextureRect.STRETCH_TILE
		bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(bg_rect)
	else:
		var bg_col: ColorRect = ColorRect.new()
		bg_col.name = "FolioPaperBackdrop"
		bg_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg_col.color = Color(0.28, 0.21, 0.14, 1.0)
		bg_col.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(bg_col)

	_scroll = TouchScrollContainer.new()
	_scroll.name = scroll_name
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_scroll)

	if _canvas != null:
		if _canvas.has_method("set_zoom_scale"):
			_canvas.call("set_zoom_scale", _zoom)
		_canvas.size = _canvas.custom_minimum_size
		_scroll.add_child(_canvas)

	# Delicate antique brass inset border around the Imperial Folio map frame
	var frame_panel: Panel = Panel.new()
	frame_panel.name = "FolioFrameOverlay"
	frame_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var fsb: StyleBoxFlat = StyleBoxFlat.new()
	fsb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	fsb.border_color = Color(0.72, 0.56, 0.30, 0.72)
	fsb.set_border_width_all(2)
	fsb.set_corner_radius_all(4)
	frame_panel.add_theme_stylebox_override("panel", fsb)
	add_child(frame_panel)

	_build_floating_zoom_pill()
	_refresh_zoom_label()


func get_scroll_container() -> TouchScrollContainer:
	return _scroll


func get_tree_canvas() -> Control:
	return _canvas


func get_zoom() -> float:
	return _zoom


func get_gesture_state() -> int:
	return _gesture_state


func should_suppress_card_tap() -> bool:
	return _suppress_card_tap_guard()


func _suppress_card_tap_guard() -> bool:
	return _suppress_card_taps or _gesture_state == GestureState.PAN or _gesture_state == GestureState.PINCH or _gesture_state == GestureState.SETTLE


func _build_floating_zoom_pill() -> void:
	var sc: float = _ui_scale
	_pill_panel = PanelContainer.new()
	_pill_panel.name = "TreeZoomPill"
	_pill_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.115, 0.076, 0.044, 0.96)
	sb.border_color = Color(0.78, 0.61, 0.31, 0.88)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	sb.shadow_color = Color(0.02, 0.01, 0.005, 0.55)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 2)
	_pill_panel.add_theme_stylebox_override("panel", sb)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var btn_h: float = roundf(40.0 * sc)
	var fs: int = clampi(int(roundf(16.0 * sc)), 13, 23)

	var btn_out: Button = Button.new()
	btn_out.name = "ZoomOutBtn"
	btn_out.text = "−"
	btn_out.tooltip_text = "Zoom Out"
	btn_out.custom_minimum_size = Vector2(roundf(44.0 * sc), btn_h)
	btn_out.add_theme_font_size_override("font_size", fs + 3)
	btn_out.pressed.connect(func() -> void: step_zoom(-1))
	hb.add_child(btn_out)

	_zoom_pct_btn = Button.new()
	_zoom_pct_btn.name = "ZoomPctBtn"
	_zoom_pct_btn.text = "100%"
	_zoom_pct_btn.tooltip_text = "Reset Zoom to 100% & Center"
	_zoom_pct_btn.custom_minimum_size = Vector2(roundf(72.0 * sc), btn_h)
	_zoom_pct_btn.add_theme_font_size_override("font_size", fs)
	_zoom_pct_btn.pressed.connect(reset_zoom_100)
	hb.add_child(_zoom_pct_btn)

	var btn_in: Button = Button.new()
	btn_in.name = "ZoomInBtn"
	btn_in.text = "+"
	btn_in.tooltip_text = "Zoom In"
	btn_in.custom_minimum_size = Vector2(roundf(44.0 * sc), btn_h)
	btn_in.add_theme_font_size_override("font_size", fs + 3)
	btn_in.pressed.connect(func() -> void: step_zoom(1))
	hb.add_child(btn_in)

	var btn_fit: Button = Button.new()
	btn_fit.name = "ZoomFitBtn"
	btn_fit.text = "Fit"
	btn_fit.tooltip_text = "Fit Entire Tree"
	btn_fit.custom_minimum_size = Vector2(roundf(58.0 * sc), btn_h)
	btn_fit.add_theme_font_size_override("font_size", fs)
	btn_fit.pressed.connect(zoom_to_fit)
	hb.add_child(btn_fit)

	_pill_panel.add_child(hb)
	_pill_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pill_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_pill_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_pill_panel.offset_right = -roundf(28.0 * sc)
	_pill_panel.offset_bottom = -roundf(26.0 * sc)
	add_child(_pill_panel)


func _refresh_zoom_label() -> void:
	if _zoom_pct_btn != null:
		_zoom_pct_btn.text = "%d%%" % int(round(_preview_zoom * 100.0))


func compute_fit_zoom() -> float:
	if _canvas == null or not _canvas.has_method("get_unscaled_size"):
		return MIN_ZOOM
	var unscaled: Vector2 = _canvas.call("get_unscaled_size") as Vector2
	var eff_base: Vector2 = unscaled * _ui_scale
	if eff_base.x <= 1.0 or eff_base.y <= 1.0:
		return 1.0
	var view_sz: Vector2 = size if (size.x > 60.0 and size.y > 60.0) else custom_minimum_size
	if view_sz.x <= 60.0:
		view_sz = Vector2(1140.0, 360.0)
	var pad_w: float = maxf(100.0, view_sz.x - 32.0)
	var pad_h: float = maxf(100.0, view_sz.y - 28.0)
	return clampf(minf(pad_w / eff_base.x, pad_h / eff_base.y), MIN_ZOOM, 1.0)


func step_zoom(dir: int) -> void:
	var best_idx: int = 0
	var best_d: float = 999.0
	for i: int in range(ZOOM_STEPS.size()):
		var d: float = absf(ZOOM_STEPS[i] - _zoom)
		if d < best_d:
			best_d = d
			best_idx = i
	var next_idx: int = clampi(best_idx + dir, 0, ZOOM_STEPS.size() - 1)
	set_zoom(ZOOM_STEPS[next_idx])


func zoom_to_fit() -> void:
	var fz: float = compute_fit_zoom()
	set_zoom(fz, Vector2.ZERO)
	if _scroll != null:
		_scroll.scroll_horizontal = 0
		_scroll.scroll_vertical = 0


func reset_zoom_100() -> void:
	set_zoom(1.0)
	if _canvas != null and _scroll != null and _canvas.has_method("get_focus_scroll_pos"):
		var view_sz: Vector2 = size if size.x > 60.0 else Vector2(1100.0, 340.0)
		var focus_off: Vector2 = _canvas.call("get_focus_scroll_pos", view_sz) as Vector2
		_scroll.scroll_horizontal = int(focus_off.x)
		_scroll.scroll_vertical = int(focus_off.y)


func pan_to_x(unscaled_x: float) -> void:
	if _scroll == null:
		return
	var target_px: int = maxi(0, int(roundf(unscaled_x * _ui_scale * _zoom - 24.0)))
	_scroll.scroll_horizontal = target_px


func set_zoom(new_zoom: float, anchor_local: Vector2 = Vector2(-1.0, -1.0)) -> void:
	var clamped: float = clampf(new_zoom, MIN_ZOOM, MAX_ZOOM)
	var old_zoom: float = _zoom
	if _canvas == null or _scroll == null:
		_zoom = clamped
		_preview_zoom = clamped
		_refresh_zoom_label()
		zoom_changed.emit(_zoom)
		return

	var view_sz: Vector2 = size if (size.x > 60.0 and size.y > 60.0) else Vector2(900.0, 320.0)
	var anchor: Vector2 = anchor_local if (anchor_local.x >= 0.0 and anchor_local.y >= 0.0) else (view_sz * 0.5)
	var old_scroll: Vector2 = Vector2(float(_scroll.scroll_horizontal), float(_scroll.scroll_vertical))
	var content_pt_norm: Vector2 = (old_scroll + anchor) / maxf(0.01, old_zoom)

	_zoom = clamped
	_preview_zoom = clamped
	_canvas.scale = Vector2.ONE
	if _canvas.has_method("set_zoom_scale"):
		_canvas.call("set_zoom_scale", _zoom)
	_canvas.size = _canvas.custom_minimum_size

	var new_scroll: Vector2 = content_pt_norm * _zoom - anchor
	var max_sx: float = maxf(0.0, _canvas.custom_minimum_size.x - view_sz.x)
	var max_sy: float = maxf(0.0, _canvas.custom_minimum_size.y - view_sz.y)
	_scroll.scroll_horizontal = clampi(int(roundf(new_scroll.x)), 0, int(ceilf(max_sx)))
	_scroll.scroll_vertical = clampi(int(roundf(new_scroll.y)), 0, int(ceilf(max_sy)))
	_refresh_zoom_label()
	zoom_changed.emit(_zoom)


func _apply_preview_scale(target_zoom: float) -> void:
	_preview_zoom = clampf(target_zoom, MIN_ZOOM, MAX_ZOOM)
	if _canvas != null and _zoom > 0.01:
		var ratio: float = _preview_zoom / _zoom
		_canvas.pivot_offset = Vector2(
			float(_scroll.scroll_horizontal) + _pinch_anchor_local.x,
			float(_scroll.scroll_vertical) + _pinch_anchor_local.y
		) if _scroll != null else Vector2.ZERO
		_canvas.scale = Vector2(ratio, ratio)
	_refresh_zoom_label()


func _commit_preview_zoom() -> void:
	if _canvas != null:
		_canvas.scale = Vector2.ONE
		_canvas.pivot_offset = Vector2.ZERO
	if absf(_preview_zoom - _zoom) > 0.005:
		set_zoom(_preview_zoom, _pinch_anchor_local)
	else:
		_refresh_zoom_label()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var res: Dictionary = handle_gesture_event(event, Time.get_ticks_msec())
	if bool(res.get("consume", false)) and get_viewport() != null:
		get_viewport().set_input_as_handled()


func handle_gesture_event(event: InputEvent, now_ms: int = -1) -> Dictionary:
	## Pure-friendly state-machine handler usable directly by headless gesture tests.
	## Returns {"state": int, "tap_allowed": bool, "background_tap": bool, "zoom": float, "consume": bool}.
	if now_ms < 0:
		now_ms = Time.get_ticks_msec()
	var rect: Rect2 = get_global_rect() if is_inside_tree() else Rect2(Vector2.ZERO, Vector2(1000.0, 500.0))
	var out: Dictionary = {
		"state": _gesture_state,
		"tap_allowed": false,
		"background_tap": false,
		"zoom": _zoom,
		"consume": false,
	}

	if event is InputEventMagnifyGesture:
		var mg: InputEventMagnifyGesture = event as InputEventMagnifyGesture
		if rect.has_point(mg.position):
			set_zoom(_zoom * mg.factor, mg.position - rect.position)
			out["zoom"] = _zoom
			out["consume"] = true
		return out

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and rect.has_point(mb.position):
			if _pill_panel != null and _pill_panel.is_visible_in_tree() and _pill_panel.get_global_rect().has_point(mb.position):
				return out
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				set_zoom(_zoom + 0.12, mb.position - rect.position)
				out["zoom"] = _zoom
				out["consume"] = true
				return out
			if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				set_zoom(_zoom - 0.12, mb.position - rect.position)
				out["zoom"] = _zoom
				out["consume"] = true
				return out
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.device != InputEvent.DEVICE_ID_EMULATION:
				if not _is_point_on_node_button(mb.position):
					background_tapped.emit()
					out["background_tap"] = true
		return out

	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			if not rect.has_point(st.position):
				return out
			if _pill_panel != null and _pill_panel.is_visible_in_tree() and _pill_panel.get_global_rect().has_point(st.position):
				return out
			# Prune stale touches if Android cancelled a prior gesture without a release event.
			if (st.index == 0 and not _touches.is_empty()) or (_last_touch_ms > 0 and now_ms - _last_touch_ms > 1800):
				_touches.clear()
				_gesture_state = GestureState.IDLE
				_suppress_card_taps = false
				if _scroll != null:
					_scroll.external_gesture_lock = false
			_last_touch_ms = now_ms
			_touches[st.index] = st.position
			if _touches.size() == 1 and _gesture_state == GestureState.IDLE:
				_gesture_state = GestureState.PRESS
				_press_start_pos = st.position
				_press_start_ms = now_ms
				_suppress_card_taps = false
			elif _touches.size() >= 2:
				_gesture_state = GestureState.PINCH
				_suppress_card_taps = true
				if _scroll != null:
					_scroll.external_gesture_lock = true
				var pts: Array = _touches.values()
				var p0: Vector2 = pts[0] as Vector2
				var p1: Vector2 = pts[1] as Vector2
				_pinch_start_dist = maxf(12.0, p0.distance_to(p1))
				_pinch_start_zoom = _zoom
				_pinch_anchor_local = ((p0 + p1) * 0.5) - rect.position
				out["consume"] = true
		else:
			if not _touches.has(st.index):
				return out
			_touches.erase(st.index)
			if _gesture_state == GestureState.PRESS:
				var dt: int = now_ms - _press_start_ms
				_gesture_state = GestureState.IDLE
				if dt <= TAP_MAX_MS and st.position.distance_to(_press_start_pos) <= PAN_THRESHOLD_PX:
					out["tap_allowed"] = true
					if not _is_point_on_node_button(st.position):
						background_tapped.emit()
						out["background_tap"] = true
				_suppress_card_taps = false
			elif _gesture_state == GestureState.PAN:
				if _touches.is_empty():
					_gesture_state = GestureState.IDLE
					_suppress_card_taps = false
			elif _gesture_state == GestureState.PINCH:
				_commit_preview_zoom()
				out["zoom"] = _zoom
				out["consume"] = true
				if _touches.is_empty():
					_gesture_state = GestureState.IDLE
					if _scroll != null:
						_scroll.external_gesture_lock = false
					_suppress_card_taps = false
				else:
					_gesture_state = GestureState.SETTLE
			elif _gesture_state == GestureState.SETTLE:
				out["consume"] = true
				if _touches.is_empty():
					_gesture_state = GestureState.IDLE
					if _scroll != null:
						_scroll.external_gesture_lock = false
					_suppress_card_taps = false
		out["state"] = _gesture_state
		return out

	if event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		if not _touches.has(sd.index):
			return out
		_touches[sd.index] = sd.position
		if _gesture_state == GestureState.PRESS:
			if sd.position.distance_to(_press_start_pos) > PAN_THRESHOLD_PX:
				_gesture_state = GestureState.PAN
				_suppress_card_taps = true
		elif _gesture_state == GestureState.PINCH and _touches.size() >= 2:
			var pts2: Array = _touches.values()
			var q0: Vector2 = pts2[0] as Vector2
			var q1: Vector2 = pts2[1] as Vector2
			var dist: float = maxf(12.0, q0.distance_to(q1))
			var factor: float = dist / maxf(12.0, _pinch_start_dist)
			_apply_preview_scale(_pinch_start_zoom * factor)
			out["zoom"] = _preview_zoom
			out["consume"] = true
		elif _gesture_state == GestureState.SETTLE:
			out["consume"] = true
		out["state"] = _gesture_state
		return out

	return out


func _is_point_on_node_button(global_pos: Vector2) -> bool:
	if _canvas == null or not is_inside_tree():
		return false
	var btns_v: Variant = _canvas.get("_node_buttons")
	if btns_v is Dictionary:
		for bv: Variant in (btns_v as Dictionary).values():
			var b: Control = bv as Control
			if b != null and b.is_visible_in_tree() and b.get_global_rect().has_point(global_pos):
				return true
	return false
