class_name TouchCamera2D
extends Camera2D
## Android-first touch + desktop strategy map camera with 4-Tier Semantic Zoom:
## - Tier 0: "city" (zoom >= 2.25) — City Grandeur Sub-Hex Precinct View (individual buildings, scaffolding, housing & walls inside each city hex)
## - Tier 1: "tactical" (1.35 <= zoom < 2.25) — Tile yields, rivers, roads, worked citizens, individual army slots
## - Tier 2: "operational" (0.68 <= zoom < 1.35) — Army banners, city build progress, borders, resources
## - Tier 3: "atlas" (zoom < 0.68) — Political territories, war/ally/vassal borders, theater overview
## - Ignores emulated mouse events (DEVICE_ID_EMULATION) and respects ui_block_check on Android.

signal world_tapped(world_pos: Vector2)
signal zoom_changed(new_zoom: float, semantic_tier: String)
signal camera_moved(visible_rect: Rect2)

const ZOOM_CITY_MIN: float = 2.25
const ZOOM_TACTICAL_MIN: float = 1.35
const ZOOM_ATLAS_MAX: float = 0.68

@export var min_zoom: float = 0.36
@export var max_zoom: float = 4.20
@export var tap_drag_threshold_px: float = 16.0
@export var focus_lerp_speed: float = 10.0

var map_bounds: Rect2 = Rect2(-420, -320, 3800, 2800)
## Optional Callable(screen_pos: Vector2) -> bool returning true if UI covers the point.
var ui_block_check: Callable = Callable()

var _touches: Dictionary = {} # touch_index (int) -> Vector2 screen pos
var _touch_start_pos: Vector2 = Vector2.ZERO
var _touch_dragged: bool = false
var _last_pinch_dist: float = 0.0

var _mouse_dragging: bool = false
var _mouse_down_pos: Vector2 = Vector2.ZERO
var _mouse_moved_far: bool = false

var _focus_active: bool = false
var _focus_target: Vector2 = Vector2.ZERO
var _last_emitted_tier: String = ""


func _ready() -> void:
	zoom = Vector2(0.92, 0.92)
	_emit_zoom_state()
	_emit_camera_moved()


func _process(delta: float) -> void:
	if _focus_active:
		position = position.lerp(_focus_target, clampf(focus_lerp_speed * delta, 0.0, 1.0))
		if position.distance_to(_focus_target) < 2.0:
			position = _focus_target
			_focus_active = false
		_clamp_position()
		_emit_camera_moved()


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


func set_semantic_tier(tier: String) -> void:
	var target_z: float = 0.92
	if tier == "city":
		target_z = 3.20
	elif tier == "tactical":
		target_z = 1.60
	elif tier == "atlas":
		target_z = 0.52
	zoom = Vector2(target_z, target_z)
	_clamp_position()
	_emit_zoom_state(true)
	_emit_camera_moved()


func focus_on(world_pos: Vector2, instant: bool = false) -> void:
	_focus_target = world_pos
	if instant:
		position = world_pos
		_focus_active = false
		_clamp_position()
		_emit_camera_moved()
	else:
		_focus_active = true


func zoom_by(factor: float) -> void:
	var next_z: float = clampf(zoom.x * factor, min_zoom, max_zoom)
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


func _handle_screen_touch(ev: InputEventScreenTouch) -> void:
	if ev.pressed:
		if _is_blocked_by_ui(ev.position):
			return
		_focus_active = false
		_touches[ev.index] = ev.position
		if _touches.size() == 1:
			_touch_start_pos = ev.position
			_touch_dragged = false
		elif _touches.size() == 2:
			_touch_dragged = true
			var pts: Array = _touches.values()
			_last_pinch_dist = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
	else:
		if not _touches.has(ev.index):
			return
		var was_single_tap: bool = (_touches.size() == 1 and not _touch_dragged)
		_touches.erase(ev.index)
		if _touches.size() < 2:
			_last_pinch_dist = 0.0
		if was_single_tap and not _is_blocked_by_ui(ev.position):
			world_tapped.emit(_screen_to_world(ev.position))


func _handle_screen_drag(ev: InputEventScreenDrag) -> void:
	if not _touches.has(ev.index):
		return
	_focus_active = false
	_touches[ev.index] = ev.position

	if _touches.size() == 1:
		if ev.position.distance_to(_touch_start_pos) > tap_drag_threshold_px:
			_touch_dragged = true
		if _touch_dragged:
			position -= ev.relative / zoom
			_clamp_position()
			_emit_camera_moved()
	elif _touches.size() == 2:
		_touch_dragged = true
		var pts: Array = _touches.values()
		var p0: Vector2 = pts[0] as Vector2
		var p1: Vector2 = pts[1] as Vector2
		var dist: float = p0.distance_to(p1)
		if _last_pinch_dist > 10.0 and dist > 10.0:
			var factor: float = dist / _last_pinch_dist
			var midpoint: Vector2 = (p0 + p1) * 0.5
			_zoom_at_screen_point(factor, midpoint)
		_last_pinch_dist = dist


func _handle_mouse_button(ev: InputEventMouseButton) -> void:
	if ev.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
		if not _is_blocked_by_ui(ev.position):
			_zoom_at_screen_point(1.12, ev.position)
	elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
		if not _is_blocked_by_ui(ev.position):
			_zoom_at_screen_point(1.0 / 1.12, ev.position)
	elif ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			if _is_blocked_by_ui(ev.position):
				return
			_focus_active = false
			_mouse_dragging = true
			_mouse_down_pos = ev.position
			_mouse_moved_far = false
		else:
			if _mouse_dragging and not _mouse_moved_far and not _is_blocked_by_ui(ev.position):
				world_tapped.emit(_screen_to_world(ev.position))
			_mouse_dragging = false


func _handle_mouse_motion(ev: InputEventMouseMotion) -> void:
	if ev.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if not _mouse_dragging:
		return
	if ev.position.distance_to(_mouse_down_pos) > tap_drag_threshold_px:
		_mouse_moved_far = true
	if _mouse_moved_far:
		position -= ev.relative / zoom
		_clamp_position()
		_emit_camera_moved()


func _zoom_at_screen_point(scale_factor: float, screen_pos: Vector2) -> void:
	var before_world: Vector2 = _screen_to_world(screen_pos)
	var next_z: float = clampf(zoom.x * scale_factor, min_zoom, max_zoom)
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
	position.x = clampf(position.x, map_bounds.position.x, map_bounds.end.x)
	position.y = clampf(position.y, map_bounds.position.y, map_bounds.end.y)
