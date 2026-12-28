class_name TouchTooltip
extends PanelContainer
## Lightweight press-and-hold tooltip popover for Android touch and desktop.
## Reads each Control's existing `tooltip_text` after >= 350 ms hold, displays a compact pill
## above (or below near the top edge) the pressed control, and suppresses the button click on release.

const HOLD_DURATION: float = 0.55
const HOVER_DURATION: float = 0.25
const DRAG_CANCEL_PX: float = 22.0

var _scope_root: Control
var _label: Label
var _ui_scale: float = 1.0
var _holding: bool = false
var _hold_elapsed: float = 0.0
var _hold_target: Control = null
var _hold_start_pos: Vector2 = Vector2.ZERO
var _tooltip_shown: bool = false
var _hover_target: Control = null
var _hover_elapsed: float = 0.0
var _hover_shown: bool = false
var _active_touch_idx: int = -1
var _safe_left: float = 0.0
var _safe_top: float = 0.0
var _safe_right: float = 0.0
var _safe_bottom: float = 0.0


func _init() -> void:
	name = "TouchTooltip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	z_index = 200
	_label = Label.new()
	_label.name = "TouchTooltipLabel"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_label)
	_apply_style()


func setup(scope_root: Control, ui_scale: float = 1.0) -> void:
	_scope_root = scope_root
	set_ui_scale(ui_scale)


func set_ui_scale(ui_scale: float) -> void:
	_ui_scale = clampf(ui_scale, 0.85, 1.40)
	_apply_style()


func set_safe_insets(left: float, top: float, right: float, bottom: float) -> void:
	_safe_left = maxf(0.0, left)
	_safe_top = maxf(0.0, top)
	_safe_right = maxf(0.0, right)
	_safe_bottom = maxf(0.0, bottom)


func _apply_style() -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.075, 0.048, 0.97)
	sb.border_color = Color(0.88, 0.68, 0.26, 0.96)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = int(roundf(12.0 * _ui_scale))
	sb.content_margin_right = int(roundf(12.0 * _ui_scale))
	sb.content_margin_top = int(roundf(7.0 * _ui_scale))
	sb.content_margin_bottom = int(roundf(7.0 * _ui_scale))
	sb.shadow_size = 5
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	add_theme_stylebox_override("panel", sb)
	if _label != null:
		_label.add_theme_color_override("font_color", Color(0.99, 0.96, 0.88))
		_label.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * _ui_scale)), 13, 23))


func _process(delta: float) -> void:
	if _holding:
		advance_hold(delta)
	elif _hover_target != null:
		advance_hover(delta)


func _input(event: InputEvent) -> void:
	if _scope_root == null or not is_inside_tree():
		return

	if event is InputEventScreenTouch:
		_clear_hover()
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			if _active_touch_idx == -1:
				var hit: Control = _find_tooltip_target_at(st.position)
				if hit != null:
					_active_touch_idx = st.index
					begin_hold(hit, st.position)
		elif st.index == _active_touch_idx:
			_active_touch_idx = -1
			if end_hold():
				get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		if _holding and sd.index == _active_touch_idx:
			if not _tooltip_shown and sd.position.distance_to(_hold_start_pos) > DRAG_CANCEL_PX:
				cancel_hold()
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		# Never double-process Android touch-emulated mouse events!
		if mb.device == InputEvent.DEVICE_ID_EMULATION or _active_touch_idx != -1:
			return
		_clear_hover()
		if mb.pressed:
			var hit_m: Control = _find_tooltip_target_at(mb.position)
			if hit_m != null:
				begin_hold(hit_m, mb.position)
		else:
			if end_hold():
				get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _holding and _active_touch_idx == -1 and not _tooltip_shown:
			if mm.position.distance_to(_hold_start_pos) > DRAG_CANCEL_PX:
				cancel_hold()
			return
		if not _holding and _active_touch_idx == -1:
			var hit_h: Control = _find_tooltip_target_at(mm.position)
			if hit_h != _hover_target:
				begin_hover(hit_h)


func begin_hold(target: Control, screen_pos: Vector2) -> void:
	_clear_hover()
	if target == null or not is_instance_valid(target):
		cancel_hold()
		return
	var tip: String = target.tooltip_text.strip_edges()
	if tip.is_empty():
		cancel_hold()
		return
	_holding = true
	_hold_elapsed = 0.0
	_hold_target = target
	_hold_start_pos = screen_pos
	_tooltip_shown = false
	visible = false


func begin_hover(target: Control) -> void:
	if target == null or not is_instance_valid(target) or target.tooltip_text.strip_edges().is_empty():
		_clear_hover()
		return
	_hover_target = target
	_hover_elapsed = 0.0
	if _hover_shown:
		_hover_shown = false
		if not _tooltip_shown:
			visible = false


func advance_hover(delta: float) -> void:
	if _hover_target == null:
		return
	if not is_instance_valid(_hover_target) or not _hover_target.is_visible_in_tree():
		_clear_hover()
		return
	if _hover_shown:
		return
	_hover_elapsed += delta
	if _hover_elapsed >= HOVER_DURATION:
		_show_for_target(_hover_target, false)


func _clear_hover() -> void:
	var was_hover: bool = _hover_shown
	_hover_target = null
	_hover_elapsed = 0.0
	_hover_shown = false
	if was_hover and not _tooltip_shown:
		visible = false


func advance_hold(delta: float) -> void:
	if not _holding:
		return
	if _hold_target == null or not is_instance_valid(_hold_target) or not _hold_target.is_visible_in_tree():
		cancel_hold()
		return
	if _tooltip_shown:
		return
	_hold_elapsed += delta
	if _hold_elapsed >= HOLD_DURATION:
		_show_for_target(_hold_target, true)


func end_hold() -> bool:
	var suppressed: bool = _tooltip_shown
	_holding = false
	_hold_elapsed = 0.0
	_hold_target = null
	_tooltip_shown = false
	if not _hover_shown:
		visible = false
	return suppressed


func cancel_hold() -> void:
	_holding = false
	_hold_elapsed = 0.0
	_hold_target = null
	_tooltip_shown = false
	_active_touch_idx = -1
	_clear_hover()
	visible = false


func is_tooltip_visible() -> bool:
	return visible and (_tooltip_shown or _hover_shown)


func get_active_tooltip_text() -> String:
	return _label.text if _label != null else ""


func _show_for_target(target: Control, from_hold: bool = true) -> void:
	var tip: String = target.tooltip_text.strip_edges()
	if tip.is_empty():
		if from_hold:
			cancel_hold()
		else:
			_clear_hover()
		return
	if from_hold:
		_tooltip_shown = true
		# Cancel the underlying BaseButton press attempt so releasing the finger never fires `pressed`.
		if target is BaseButton:
			var bb: BaseButton = target as BaseButton
			if not bb.disabled:
				bb.disabled = true
				bb.disabled = false
	else:
		_hover_shown = true

	var vp_sz: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() and get_viewport() != null else Vector2(1280.0, 720.0)
	if vp_sz.x <= 1.0 or vp_sz.y <= 1.0:
		vp_sz = Vector2(1280.0, 720.0)

	_label.text = tip
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var max_w: float = minf(roundf(320.0 * _ui_scale), maxf(160.0, vp_sz.x - _safe_left - _safe_right - 16.0))
	var est_w: float = clampf(float(tip.length()) * 9.0 * _ui_scale + 28.0 * _ui_scale, roundf(96.0 * _ui_scale), max_w)
	UITheme.reshape_autowrap_control(_label, maxf(96.0, est_w - roundf(24.0 * _ui_scale)))
	custom_minimum_size = Vector2(est_w, 0.0)
	reset_size()
	var pill_sz: Vector2 = get_combined_minimum_size()
	if pill_sz.x < 10.0:
		pill_sz = Vector2(est_w, roundf(36.0 * _ui_scale))
	pill_sz.x = minf(pill_sz.x, max_w)
	pill_sz.y = minf(pill_sz.y, maxf(64.0, vp_sz.y - _safe_top - _safe_bottom - 16.0))
	size = pill_sz

	var trect: Rect2 = target.get_global_rect()
	var anchor_cx: float = trect.position.x + trect.size.x * 0.5
	var px: float = clampf(anchor_cx - pill_sz.x * 0.5, _safe_left + 8.0, maxf(_safe_left + 8.0, vp_sz.x - _safe_right - pill_sz.x - 8.0))
	var gap: float = roundf(12.0 * _ui_scale)
	var py: float = trect.position.y - pill_sz.y - gap
	if py < _safe_top + 6.0:
		py = trect.end.y + gap
	py = clampf(py, _safe_top + 6.0, maxf(_safe_top + 6.0, vp_sz.y - _safe_bottom - pill_sz.y - 6.0))
	position = Vector2(px, py)
	visible = true
	if get_parent() != null:
		get_parent().move_child(self, get_parent().get_child_count() - 1)


func _find_tooltip_target_at(screen_pos: Vector2) -> Control:
	if _scope_root == null or not _scope_root.is_visible_in_tree():
		return null
	var res: Dictionary = _hit_test_control(_scope_root, screen_pos)
	return res.get("target", null) as Control


func _hit_test_control(ctrl: Control, screen_pos: Vector2) -> Dictionary:
	if ctrl == self or not ctrl.visible:
		return {"target": null, "blocked": false}

	var inside: bool = ctrl.get_global_rect().has_point(screen_pos)
	if ctrl.clip_contents and not inside:
		return {"target": null, "blocked": false}

	var child_count: int = ctrl.get_child_count()
	for i: int in range(child_count - 1, -1, -1):
		var ch: Node = ctrl.get_child(i)
		if ch is Control:
			var sub: Dictionary = _hit_test_control(ch as Control, screen_pos)
			if sub["target"] != null or bool(sub["blocked"]):
				return sub

	if inside:
		if not ctrl.tooltip_text.strip_edges().is_empty() and ctrl.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			return {"target": ctrl, "blocked": true}
		if ctrl.mouse_filter == Control.MOUSE_FILTER_STOP:
			return {"target": null, "blocked": true}

	return {"target": null, "blocked": false}
