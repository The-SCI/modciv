class_name TouchScrollContainer
extends ScrollContainer
## Android-first ScrollContainer supporting:
## - Smooth 1-finger swipe scrolling anywhere inside the list (even starting over Buttons/OptionButtons)
## - Automatic click suppression when the finger dragged beyond drag_threshold_px (zero accidental taps)
## - Gentle inertial glide on flick release
## - Wide, high-contrast thumb-friendly scrollbars (28px vertical / 24px horizontal) that can be directly held & dragged.

@export var drag_threshold_px: float = 22.0
@export var inertia_deceleration: float = 2200.0
@export var v_scrollbar_width: float = 28.0
@export var h_scrollbar_height: float = 22.0

var _touch_active: bool = false
var _touch_index: int = -1
var _touch_start_pos: Vector2 = Vector2.ZERO
var _last_touch_pos: Vector2 = Vector2.ZERO
var _did_drag: bool = false
var _suppress_emulated_release_until_ms: int = 0
var _scroll_accum: Vector2 = Vector2.ZERO
var _velocity: Vector2 = Vector2.ZERO
var _last_drag_time_ms: int = 0
var external_gesture_lock: bool = false


func _ready() -> void:
	scroll_deadzone = int(drag_threshold_px)
	follow_focus = false
	_apply_wide_scrollbars()


func _apply_wide_scrollbars() -> void:
	var vbar: VScrollBar = get_v_scroll_bar()
	if vbar != null:
		vbar.custom_minimum_size = Vector2(v_scrollbar_width, 0.0)
	var hbar: HScrollBar = get_h_scroll_bar()
	if hbar != null:
		hbar.custom_minimum_size = Vector2(0.0, h_scrollbar_height)


func _can_scroll_any() -> bool:
	var vbar: VScrollBar = get_v_scroll_bar()
	if vbar != null and vbar.visible and vbar.max_value > vbar.page + 1.0:
		return true
	var hbar: HScrollBar = get_h_scroll_bar()
	if hbar != null and hbar.visible and hbar.max_value > hbar.page + 1.0:
		return true
	return false


func _process(delta: float) -> void:
	if _touch_active or external_gesture_lock or _velocity.length_squared() < 16.0:
		return
	var step: Vector2 = _velocity * delta
	_apply_scroll_delta(step)
	var speed: float = _velocity.length()
	var next_speed: float = maxf(0.0, speed - inertia_deceleration * delta)
	_velocity = _velocity.normalized() * next_speed if next_speed > 1.0 else Vector2.ZERO


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or external_gesture_lock:
		_touch_active = false
		_did_drag = false
		_velocity = Vector2.ZERO
		_suppress_emulated_release_until_ms = 0
		return

	if event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			# Never let a previous scroll's release guard leak into a brand-new press!
			_suppress_emulated_release_until_ms = 0
		elif mb.device == InputEvent.DEVICE_ID_EMULATION and _suppress_emulated_release_until_ms > 0:
			var now_m: int = Time.get_ticks_msec()
			var should_eat: bool = now_m <= _suppress_emulated_release_until_ms
			_suppress_emulated_release_until_ms = 0
			if should_eat:
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION and _touch_active and _did_drag:
			get_viewport().set_input_as_handled()


func _is_point_on_scrollbar(global_pos: Vector2) -> bool:
	var vbar: VScrollBar = get_v_scroll_bar()
	if vbar != null and vbar.visible and vbar.get_global_rect().grow(6.0).has_point(global_pos):
		return true
	var hbar: HScrollBar = get_h_scroll_bar()
	if hbar != null and hbar.visible and hbar.get_global_rect().grow(6.0).has_point(global_pos):
		return true
	return false


func _has_nested_touch_scroll_at(node: Node, global_pos: Vector2) -> bool:
	for ch: Node in node.get_children():
		if ch is TouchScrollContainer:
			var tsc: TouchScrollContainer = ch as TouchScrollContainer
			if tsc.is_visible_in_tree() and tsc.get_global_rect().has_point(global_pos):
				return true
		if _has_nested_touch_scroll_at(ch, global_pos):
			return true
	return false


func _handle_screen_touch(ev: InputEventScreenTouch) -> void:
	if ev.pressed:
		_suppress_emulated_release_until_ms = 0
		var now_t: int = Time.get_ticks_msec()
		if _touch_active and (ev.index == 0 or (now_t - _last_drag_time_ms > 1800)):
			_touch_active = false
			_touch_index = -1
			_did_drag = false
		if _touch_active:
			return
		# Never intercept touch taps inside compact non-scrollable modals!
		if not _can_scroll_any():
			return
		var rect: Rect2 = get_global_rect()
		if not rect.has_point(ev.position):
			return
		# Let Godot's native wide VScrollBar/HScrollBar handle direct thumb holding & scrubbing!
		if _is_point_on_scrollbar(ev.position):
			return
		# Yield to any nested inner TouchScrollContainer (e.g., 2D Tech Tree viewport inside a modal)
		if _has_nested_touch_scroll_at(self, ev.position):
			return
		_touch_active = true
		_touch_index = ev.index
		_touch_start_pos = ev.position
		_last_touch_pos = ev.position
		_did_drag = false
		_scroll_accum = Vector2.ZERO
		_velocity = Vector2.ZERO
		_last_drag_time_ms = Time.get_ticks_msec()
	else:
		if not _touch_active or ev.index != _touch_index:
			return
		var was_drag: bool = _did_drag
		_touch_active = false
		_touch_index = -1
		_did_drag = false
		if Time.get_ticks_msec() - _last_drag_time_ms > 90:
			_velocity = Vector2.ZERO
		if was_drag:
			_suppress_emulated_release_until_ms = Time.get_ticks_msec() + 90
			var vp: Viewport = get_viewport()
			if vp != null:
				var fo: Control = vp.gui_get_focus_owner()
				if fo != null:
					fo.release_focus()
				vp.set_input_as_handled()


func _handle_screen_drag(ev: InputEventScreenDrag) -> void:
	if not _touch_active or ev.index != _touch_index:
		return
	var delta: Vector2 = ev.position - _last_touch_pos
	_last_touch_pos = ev.position

	if not _did_drag:
		if ev.position.distance_to(_touch_start_pos) < drag_threshold_px:
			return
		_did_drag = true
		var vp: Viewport = get_viewport()
		if vp != null:
			var fo: Control = vp.gui_get_focus_owner()
			if fo != null:
				fo.release_focus()

	var now_ms: int = Time.get_ticks_msec()
	var dt: float = maxf(0.008, float(now_ms - _last_drag_time_ms) / 1000.0)
	_last_drag_time_ms = now_ms

	_apply_scroll_delta(-delta)
	_velocity = (-delta / dt).limit_length(2400.0)
	var vp2: Viewport = get_viewport()
	if vp2 != null:
		vp2.set_input_as_handled()


func _apply_scroll_delta(delta: Vector2) -> void:
	_scroll_accum += delta
	var dx: int = int(_scroll_accum.x)
	var dy: int = int(_scroll_accum.y)
	if dx != 0:
		_scroll_accum.x -= float(dx)
		if horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			scroll_horizontal = maxi(0, scroll_horizontal + dx)
	if dy != 0:
		_scroll_accum.y -= float(dy)
		if vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			scroll_vertical = maxi(0, scroll_vertical + dy)
