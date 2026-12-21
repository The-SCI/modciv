class_name MinimapPanel
extends Control
## Lightweight collapsible tactical minimap rendered from a single ImageTexture
## (rebuilt only on sync_state) plus live capital/city/raider dots and camera viewport frame.
## Supports tap and drag to jump the camera instantly across the world.

signal jump_to_world_requested(world_pos: Vector2)

var _state: GameState
var _ruleset: Ruleset
var _viewer_nid: String = ""
var _map_world_rect: Rect2 = Rect2(0, 0, 1280, 720)
var _camera_world_rect: Rect2 = Rect2()

var _tex: ImageTexture
var _cities_cache: Array[Dictionary] = []
var _raiders_cache: Array[Vector2] = []
var _units_cache: Array[Dictionary] = []
var _dragging: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func sync_state(state: GameState, ruleset: Ruleset, viewer_nation_id: String, map_world_rect: Rect2) -> void:
	_state = state
	_ruleset = ruleset
	_viewer_nid = viewer_nation_id
	_map_world_rect = map_world_rect
	if _state == null or _ruleset == null or _state.map_width <= 0 or _state.map_height <= 0:
		return

	var w: int = _state.map_width
	var h: int = _state.map_height
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)

	var nation_cols: Dictionary = {}
	for nid_v: Variant in _state.nations.keys():
		var nid: String = str(nid_v)
		nation_cols[nid] = Color.from_string(str((_state.nations[nid] as Dictionary).get("color", "#eab308")), Color.YELLOW)

	var terrain_cols: Dictionary = {}
	for tid_v: Variant in _ruleset.terrains.keys():
		var tid: String = str(tid_v)
		terrain_cols[tid] = Color.from_string(str(_ruleset.get_terrain(tid).get("color", "#2d6a4f")), Color(0.2, 0.4, 0.3))

	var fog_col: Color = Color(0.05, 0.08, 0.13, 1.0)
	_raiders_cache.clear()
	for y: int in range(h):
		for x: int in range(w):
			var tile: Dictionary = _state.get_tile(Vector2i(x, y))
			var explored: bool = _viewer_nid.is_empty() or (tile["explored_by"] as Array).has(_viewer_nid)
			if not explored:
				img.set_pixel(x, y, fog_col)
				continue
			var vis: bool = _viewer_nid.is_empty() or (tile["visible_by"] as Array).has(_viewer_nid)
			var base_c: Color = terrain_cols.get(str(tile.get("terrain", "")), Color(0.25, 0.42, 0.30)) as Color
			var owner_id: String = str(tile.get("owner_nation_id", ""))
			if not owner_id.is_empty() and nation_cols.has(owner_id):
				var nc: Color = nation_cols[owner_id] as Color
				base_c = base_c.lerp(nc, 0.52)
			if not vis:
				base_c = base_c.darkened(0.38)
			img.set_pixel(x, y, Color(base_c.r, base_c.g, base_c.b, 1.0))
			if bool(tile.get("raider_camp", false)):
				_raiders_cache.append(Vector2((float(x) + 0.5) / float(w), (float(y) + 0.5) / float(h)))

	if _tex == null or _tex.get_width() != w or _tex.get_height() != h:
		_tex = ImageTexture.create_from_image(img)
	else:
		_tex.update(img)

	_cities_cache.clear()
	for c_v: Variant in _state.cities.values():
		var c: Dictionary = c_v as Dictionary
		var cell: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
		if not _viewer_nid.is_empty() and not (_state.get_tile(cell)["explored_by"] as Array).has(_viewer_nid):
			continue
		var cnid: String = str(c["nation_id"])
		_cities_cache.append({
			"uv": Vector2((float(cell.x) + 0.5) / float(w), (float(cell.y) + 0.5) / float(h)),
			"color": nation_cols.get(cnid, Color.YELLOW),
			"is_capital": bool(c.get("is_capital", false)),
		})

	_units_cache.clear()
	for u_v: Variant in _state.units.values():
		var u: Dictionary = u_v as Dictionary
		var ucell: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
		var unid: String = str(u["nation_id"])
		var vis_u: bool = _viewer_nid.is_empty() or unid == _viewer_nid or (_state.get_tile(ucell)["visible_by"] as Array).has(_viewer_nid)
		if not vis_u:
			continue
		_units_cache.append({
			"uv": Vector2((float(ucell.x) + 0.5) / float(w), (float(ucell.y) + 0.5) / float(h)),
			"color": Color(0.95, 0.25, 0.25) if _state.is_raider_nation(unid) else nation_cols.get(unid, Color.WHITE),
			"is_mine": unid == _viewer_nid,
		})

	if is_visible_in_tree():
		queue_redraw()


func set_camera_rect(visible_world_rect: Rect2) -> void:
	_camera_world_rect = visible_world_rect
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.04, 0.06, 0.10, 0.96))
	if _tex != null:
		draw_texture_rect(_tex, rect, false)

	# Raider camps
	for r_uv: Vector2 in _raiders_cache:
		var rp: Vector2 = Vector2(r_uv.x * size.x, r_uv.y * size.y)
		draw_circle(rp, 2.8, Color(0.92, 0.16, 0.16, 0.95))

	# Visible units (subtle 2px pips)
	for u_d: Dictionary in _units_cache:
		var uv: Vector2 = u_d["uv"] as Vector2
		var up: Vector2 = Vector2(uv.x * size.x, uv.y * size.y)
		var uc: Color = u_d["color"] as Color
		draw_rect(Rect2(up - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), uc)

	# Cities (distinct outlined squares / larger capitals)
	for c_d: Dictionary in _cities_cache:
		var uv: Vector2 = c_d["uv"] as Vector2
		var cp: Vector2 = Vector2(uv.x * size.x, uv.y * size.y)
		var cc: Color = c_d["color"] as Color
		var rad: float = 4.2 if bool(c_d["is_capital"]) else 3.0
		draw_circle(cp, rad + 1.2, Color(0.05, 0.06, 0.10, 0.95))
		draw_circle(cp, rad, cc)

	# Live camera viewport rectangle
	if _map_world_rect.size.x > 1.0 and _map_world_rect.size.y > 1.0 and _camera_world_rect.size.x > 1.0:
		var u0: float = clampf((_camera_world_rect.position.x - _map_world_rect.position.x) / _map_world_rect.size.x, 0.0, 1.0)
		var v0: float = clampf((_camera_world_rect.position.y - _map_world_rect.position.y) / _map_world_rect.size.y, 0.0, 1.0)
		var u1: float = clampf((_camera_world_rect.end.x - _map_world_rect.position.x) / _map_world_rect.size.x, 0.0, 1.0)
		var v1: float = clampf((_camera_world_rect.end.y - _map_world_rect.position.y) / _map_world_rect.size.y, 0.0, 1.0)
		var vp_r: Rect2 = Rect2(
			Vector2(u0 * size.x, v0 * size.y),
			Vector2(maxf(8.0, (u1 - u0) * size.x), maxf(6.0, (v1 - v0) * size.y))
		)
		draw_rect(vp_r, Color(1.0, 0.96, 0.78, 0.92), false, 1.8)

	# Border outline
	draw_rect(rect, Color(0.32, 0.44, 0.62, 0.90), false, 1.5)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st_ev: InputEventScreenTouch = event as InputEventScreenTouch
		_dragging = st_ev.pressed
		if st_ev.pressed:
			_emit_jump_for_local_pos(st_ev.position)
		accept_event()
	elif event is InputEventScreenDrag:
		var sd_ev: InputEventScreenDrag = event as InputEventScreenDrag
		if _dragging:
			_emit_jump_for_local_pos(sd_ev.position)
		accept_event()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				_emit_jump_for_local_pos(mb.position)
			accept_event()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _dragging:
			_emit_jump_for_local_pos(mm.position)
			accept_event()


func _emit_jump_for_local_pos(local_pos: Vector2) -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	var uv: Vector2 = Vector2(
		clampf(local_pos.x / size.x, 0.0, 1.0),
		clampf(local_pos.y / size.y, 0.0, 1.0)
	)
	var world_pos: Vector2 = _map_world_rect.position + Vector2(uv.x * _map_world_rect.size.x, uv.y * _map_world_rect.size.y)
	jump_to_world_requested.emit(world_pos)
