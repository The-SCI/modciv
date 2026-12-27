class_name TouchCamera2D
extends Camera2D
## Android-first touch + desktop strategy map camera with 4-Tier Semantic Zoom:
## - Tier 0: "city" (zoom >= 2.25) — City Grandeur Sub-Hex Precinct View (individual buildings, scaffolding, housing & walls inside each city hex)
## - Tier 1: "tactical" (1.35 <= zoom < 2.25) — Tile yields, rivers, roads, worked citizens, individual army slots
## - Tier 2: "operational" (0.68 <= zoom < 1.35) — Army banners, city build progress, borders, resources
## - Tier 3: "atlas" (zoom < 0.68) — Political territories, war/ally/vassal borders, theater overview
## - Ignores emulated mouse events (DEVICE_ID_EMULATION) and respects ui_block_check on Android.

signal world_tapped(world_pos: Vector2)
signal world_double_tapped(world_pos: Vector2)
signal zoom_changed(new_zoom: float, semantic_tier: String)
signal camera_moved(visible_rect: Rect2)

const ZOOM_CITY_MIN: float = 2.25
const ZOOM_TACTICAL_MIN: float = 1.35
const ZOOM_ATLAS_MAX: float = 0.68

@export var min_zoom: float = 0.36
@export var max_zoom: float = 4.20
@export var tap_drag_threshold_px: float = 24.0
@export var focus_lerp_speed: float = 10.0
@export var inertia_friction: float = 7.2
@export var max_inertia_speed: float = 2400.0
@export var double_tap_max_sec: float = 0.28
@export var double_tap_max_px: float = 42.0

var map_bounds: Rect2 = Rect2(-420, -320, 3800, 2800)
var wrap_x: bool = false
var wrap_y: bool = false
var wrap_origin: Vector2 = Vector2.ZERO
var wrap_period: Vector2 = Vector2.ZERO
## Optional Callable(screen_pos: Vector2) -> bool returning true if UI covers the point.
var ui_block_check: Callable = Callable()

var _touches: Dictionary = {} # touch_index (int) -> Vector2 screen pos
var _touch_start_pos: Vector2 = Vector2.ZERO
var _touch_dragged: bool = false
var _last_pinch_dist: float = 0.0
var _last_pinch_midpoint: Vector2 = Vector2.ZERO
var _last_touch_event_usec: int = 0

var _mouse_dragging: bool = false
var _mouse_down_pos: Vector2 = Vector2.ZERO
var _mouse_moved_far: bool = false

var _focus_active: bool = false
var _focus_target: Vector2 = Vector2.ZERO
var _pan_velocity: Vector2 = Vector2.ZERO
var _last_drag_usec: int = 0
var _zoom_target: float = -1.0
var _last_tap_usec: int = 0
var _last_tap_screen: Vector2 = Vector2(-9999.0, -9999.0)
var _shake_trauma: float = 0.0
var _shake_phase: float = 0.0
var _last_emitted_tier: String = ""


func _ready() -> void:
	zoom = Vector2(0.92, 0.92)
	_emit_zoom_state()
	_emit_camera_moved()


func _process(delta: float) -> void:
	var moved: bool = false
	if _focus_active:
		position = position.lerp(_focus_target, clampf(focus_lerp_speed * delta, 0.0, 1.0))
		if position.distance_to(_focus_target) < 2.0:
			position = _focus_target
			_focus_active = false
		moved = true
	elif _touches.is_empty() and not _mouse_dragging and _pan_velocity.length_squared() > 144.0:
		position += _pan_velocity * delta
		_pan_velocity *= exp(-inertia_friction * delta)
		if _pan_velocity.length() < 12.0:
			_pan_velocity = Vector2.ZERO
		moved = true
	elif _pan_velocity != Vector2.ZERO and _touches.is_empty() and not _mouse_dragging:
		_pan_velocity = Vector2.ZERO

	if _zoom_target > 0.0:
		var next_z: float = lerpf(zoom.x, _zoom_target, clampf(14.0 * delta, 0.0, 1.0))
		if absf(next_z - _zoom_target) < 0.008:
			next_z = _zoom_target
			_zoom_target = -1.0
		zoom = Vector2(next_z, next_z)
		_emit_zoom_state(false)
		moved = true

	if _shake_trauma > 0.0:
		_shake_trauma = maxf(0.0, _shake_trauma - delta * 4.5)
		_shake_phase += delta * 58.0
		var mag: float = _shake_trauma * _shake_trauma * 4.2 / maxf(0.45, zoom.x)
		offset = Vector2(sin(_shake_phase) * mag, cos(_shake_phase * 1.37) * mag)
		if _shake_trauma <= 0.001:
			_shake_trauma = 0.0
			offset = Vector2.ZERO

	if moved:
		_clamp_position()
		_emit_camera_moved()


func add_combat_shake(trauma: float = 0.75) -> void:
	_shake_trauma = clampf(_shake_trauma + trauma, 0.0, 1.0)


func get_pan_velocity() -> Vector2:
	return _pan_velocity


func get_semantic_tier() -> String:
	return compute_tier_for_zoom(zoom.x)


static func compute_tier_for_zoom(z: float) -> String:
	if z >= ZOOM_CITY_MIN:
		return "city"
	if z >= ZOOM_TACTICAL_MIN:
		return "tactical"
	if z < ZOOM_ATLAS_MAX:
		return "atlas"
	return "operational"


func get_visible_world_rect() -> Rect2:
	var vp_size: Vector2 = Vector2(1280.0, 720.0)
	if is_inside_tree() and get_viewport() != null:
		vp_size = get_viewport().get_visible_rect().size
	var zx: float = maxf(0.05, zoom.x)
	var zy: float = maxf(0.05, zoom.y)
	var world_size: Vector2 = Vector2(vp_size.x / zx, vp_size.y / zy)
	return Rect2(position - world_size * 0.5, world_size)


func _get_effective_min_zoom() -> float:
	var eff_min: float = min_zoom
	var vp_size: Vector2 = Vector2(1280.0, 720.0)
	if is_inside_tree() and get_viewport() != null:
		vp_size = get_viewport().get_visible_rect().size
	if wrap_x and wrap_period.x > 1.0:
		eff_min = maxf(eff_min, vp_size.x / (1.92 * wrap_period.x))
	if wrap_y and wrap_period.y > 1.0:
		eff_min = maxf(eff_min, vp_size.y / (1.92 * wrap_period.y))
	return minf(eff_min, max_zoom)


func set_semantic_tier(tier: String, smooth: bool = false) -> void:
	var target_z: float = 0.92
	if tier == "city":
		target_z = 3.20
	elif tier == "tactical":
		target_z = 1.60
	elif tier == "atlas":
		target_z = 0.52
	target_z = clampf(target_z, _get_effective_min_zoom(), max_zoom)
	if smooth and is_inside_tree():
		_zoom_target = target_z
	else:
		_zoom_target = -1.0
		zoom = Vector2(target_z, target_z)
		_clamp_position()
		_emit_zoom_state(true)
		_emit_camera_moved()


func focus_on(world_pos: Vector2, instant: bool = false) -> void:
	_pan_velocity = Vector2.ZERO
	if instant:
		position = world_pos
		_focus_target = world_pos
		_focus_active = false
		_clamp_position()
		_emit_camera_moved()
	else:
		var target: Vector2 = world_pos
		if wrap_x and wrap_period.x > 1.0:
			var dx: float = fposmod(world_pos.x - position.x + wrap_period.x * 0.5, wrap_period.x) - wrap_period.x * 0.5
			target.x = position.x + dx
		if wrap_y and wrap_period.y > 1.0:
			var dy: float = fposmod(world_pos.y - position.y + wrap_period.y * 0.5, wrap_period.y) - wrap_period.y * 0.5
			target.y = position.y + dy
		_focus_target = target
		_focus_active = true


func pan_world(world_delta: Vector2) -> void:
	if world_delta == Vector2.ZERO:
		return
	_focus_active = false
	_pan_velocity = Vector2.ZERO
	position += world_delta
	_clamp_position()
	_emit_camera_moved()


func zoom_by(factor: float, smooth: bool = false) -> void:
	var base_z: float = _zoom_target if (_zoom_target > 0.0 and smooth) else zoom.x
	var next_z: float = clampf(base_z * factor, _get_effective_min_zoom(), max_zoom)
	if smooth and is_inside_tree():
		_zoom_target = next_z
	else:
		_zoom_target = -1.0
		zoom = Vector2(next_z, next_z)
		_clamp_position()
		_emit_zoom_state(false)
		_emit_camera_moved()


func set_map_bounds(bounds: Rect2) -> void:
	# Generous directional padding lets edge/corner cities scroll cleanly above BottomDock
	# and clear of right-edge ZoomControls even when deeply zoomed in at Tactical zoom!
	map_bounds = bounds.grow_individual(420.0, 320.0, 480.0, 500.0)
	_clamp_position()
	_emit_camera_moved()


func set_wrap_config(p_wrap_x: bool, p_wrap_y: bool, p_origin: Vector2, p_period: Vector2) -> void:
	wrap_x = p_wrap_x and p_period.x > 1.0
	wrap_y = p_wrap_y and p_period.y > 1.0
	wrap_origin = p_origin
	wrap_period = p_period
	var eff_min: float = _get_effective_min_zoom()
	if zoom.x < eff_min:
		zoom = Vector2(eff_min, eff_min)
	_clamp_position()
	_emit_camera_moved()


func _emit_zoom_state(force: bool = false) -> void:
	var tier: String = get_semantic_tier()
	if force or tier != _last_emitted_tier:
		_last_emitted_tier = tier
		zoom_changed.emit(zoom.x, tier)


func _emit_camera_moved() -> void:
	camera_moved.emit(get_visible_world_rect())


func _is_blocked_by_ui(screen_pos: Vector2) -> bool:
	if ui_block_check.is_valid():
		return bool(ui_block_check.call(screen_pos))
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)
	elif event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)


func _record_drag_velocity(world_delta: Vector2) -> void:
	var now_us: int = Time.get_ticks_usec()
	var dt: float = 0.016
	if _last_drag_usec > 0:
		dt = clampf(float(now_us - _last_drag_usec) / 1000000.0, 0.008, 0.08)
	_last_drag_usec = now_us
	var inst_v: Vector2 = world_delta / dt
	if inst_v.length() > max_inertia_speed:
		inst_v = inst_v.normalized() * max_inertia_speed
	_pan_velocity = _pan_velocity.lerp(inst_v, 0.55)


func _handle_tap_release(screen_pos: Vector2) -> void:
	var now_us: int = Time.get_ticks_usec()
	var dt_sec: float = float(now_us - _last_tap_usec) / 1000000.0
	var is_double: bool = (_last_tap_usec > 0 and dt_sec <= double_tap_max_sec and screen_pos.distance_to(_last_tap_screen) <= double_tap_max_px)
	var wp: Vector2 = _screen_to_world(screen_pos)
	if is_double:
		_last_tap_usec = 0
		world_double_tapped.emit(wp)
	else:
		_last_tap_usec = now_us
		_last_tap_screen = screen_pos
	world_tapped.emit(wp)


func _handle_screen_touch(ev: InputEventScreenTouch) -> void:
	var now_us: int = Time.get_ticks_usec()
	if ev.pressed:
		if _is_blocked_by_ui(ev.position):
			return
		# Prune stale touches if Android cancelled a prior gesture without emitting a release event.
		if (ev.index == 0 and not _touches.is_empty()) or (_last_touch_event_usec > 0 and now_us - _last_touch_event_usec > 1800000):
			_touches.clear()
			_last_pinch_dist = 0.0
			_touch_dragged = false
		_last_touch_event_usec = now_us
		_focus_active = false
		_pan_velocity = Vector2.ZERO
		_zoom_target = -1.0
		_last_drag_usec = 0
		_touches[ev.index] = ev.position
		if _touches.size() == 1:
			_touch_start_pos = ev.position
			_touch_dragged = false
		elif _touches.size() == 2:
			_touch_dragged = true
			var pts: Array = _touches.values()
			var p0: Vector2 = pts[0] as Vector2
			var p1: Vector2 = pts[1] as Vector2
			_last_pinch_dist = p0.distance_to(p1)
			_last_pinch_midpoint = (p0 + p1) * 0.5
	else:
		if not _touches.has(ev.index):
			return
		var was_single_tap: bool = (_touches.size() == 1 and not _touch_dragged)
		_touches.erase(ev.index)
		if _touches.size() < 2:
			_last_pinch_dist = 0.0
		if was_single_tap:
			_pan_velocity = Vector2.ZERO
			if not _is_blocked_by_ui(ev.position):
				_handle_tap_release(ev.position)
		elif _touches.is_empty():
			# Clear stale inertia if finger paused before lifting
			if _last_drag_usec > 0 and (Time.get_ticks_usec() - _last_drag_usec) > 90000:
				_pan_velocity = Vector2.ZERO


func _handle_screen_drag(ev: InputEventScreenDrag) -> void:
	if not _touches.has(ev.index):
		return
	_focus_active = false
	_zoom_target = -1.0
	_touches[ev.index] = ev.position

	if _touches.size() == 1:
		if ev.position.distance_to(_touch_start_pos) > tap_drag_threshold_px:
			_touch_dragged = true
		if _touch_dragged:
			var world_delta: Vector2 = -ev.relative / zoom
			position += world_delta
			_record_drag_velocity(world_delta)
			_clamp_position()
			_emit_camera_moved()
	elif _touches.size() == 2:
		_touch_dragged = true
		_pan_velocity = Vector2.ZERO
		var pts: Array = _touches.values()
		var p0: Vector2 = pts[0] as Vector2
		var p1: Vector2 = pts[1] as Vector2
		var dist: float = p0.distance_to(p1)
		var midpoint: Vector2 = (p0 + p1) * 0.5
		if _last_pinch_dist > 10.0 and dist > 10.0:
			# Midpoint-anchored pinch: translate with 2-finger midpoint AND scale around exact midpoint!
			var mid_delta: Vector2 = midpoint - _last_pinch_midpoint
			position -= mid_delta / zoom
			var factor: float = dist / _last_pinch_dist
			_zoom_at_screen_point(factor, midpoint)
		_last_pinch_dist = dist
		_last_pinch_midpoint = midpoint


func _handle_mouse_button(ev: InputEventMouseButton) -> void:
	if ev.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
		if not _is_blocked_by_ui(ev.position):
			_zoom_target = -1.0
			_zoom_at_screen_point(1.12, ev.position)
	elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
		if not _is_blocked_by_ui(ev.position):
			_zoom_target = -1.0
			_zoom_at_screen_point(1.0 / 1.12, ev.position)
	elif ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			if _is_blocked_by_ui(ev.position):
				return
			_focus_active = false
			_pan_velocity = Vector2.ZERO
			_zoom_target = -1.0
			_last_drag_usec = 0
			_mouse_dragging = true
			_mouse_down_pos = ev.position
			_mouse_moved_far = false
		else:
			if _mouse_dragging and not _mouse_moved_far:
				_pan_velocity = Vector2.ZERO
				if not _is_blocked_by_ui(ev.position):
					_handle_tap_release(ev.position)
			elif _mouse_dragging and _last_drag_usec > 0 and (Time.get_ticks_usec() - _last_drag_usec) > 90000:
				_pan_velocity = Vector2.ZERO
			_mouse_dragging = false


func _handle_mouse_motion(ev: InputEventMouseMotion) -> void:
	if ev.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if not _mouse_dragging:
		return
	if ev.position.distance_to(_mouse_down_pos) > tap_drag_threshold_px:
		_mouse_moved_far = true
	if _mouse_moved_far:
		var world_delta: Vector2 = -ev.relative / zoom
		position += world_delta
		_record_drag_velocity(world_delta)
		_clamp_position()
		_emit_camera_moved()


func _zoom_at_screen_point(scale_factor: float, screen_pos: Vector2) -> void:
	var before_world: Vector2 = _screen_to_world(screen_pos)
	var next_z: float = clampf(zoom.x * scale_factor, _get_effective_min_zoom(), max_zoom)
	zoom = Vector2(next_z, next_z)
	var after_world: Vector2 = _screen_to_world(screen_pos)
	position += before_world - after_world
	_clamp_position()
	_emit_zoom_state(false)
	_emit_camera_moved()


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	if not is_inside_tree():
		return screen_pos
	return get_canvas_transform().affine_inverse() * screen_pos


func _clamp_position() -> void:
	if wrap_x and wrap_period.x > 1.0:
		var prev_x: float = position.x
		var next_x: float = wrap_origin.x + fposmod(prev_x - wrap_origin.x, wrap_period.x)
		if absf(next_x - prev_x) > 0.01:
			var sx: float = next_x - prev_x
			position.x = next_x
			if _focus_active:
				_focus_target.x += sx
	else:
		position.x = clampf(position.x, map_bounds.position.x, map_bounds.end.x)

	if wrap_y and wrap_period.y > 1.0:
		var prev_y: float = position.y
		var next_y: float = wrap_origin.y + fposmod(prev_y - wrap_origin.y, wrap_period.y)
		if absf(next_y - prev_y) > 0.01:
			var sy: float = next_y - prev_y
			position.y = next_y
			if _focus_active:
				_focus_target.y += sy
	else:
		position.y = clampf(position.y, map_bounds.position.y, map_bounds.end.y)
