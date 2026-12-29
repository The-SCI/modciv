class_name MinimapPanel
extends Control
## Lightweight collapsible rectangular tactical minimap rendered from a single ImageTexture
## (rebuilt only on sync_state) inside a walnut-and-antique-brass cartographic frame,
## with live capital/city/raider markers and wrapped spherical camera viewport box(es).
## Supports tap and drag to jump the camera instantly across the world.

signal jump_to_world_requested(world_pos: Vector2)

var _state: GameState
var _ruleset: Ruleset
var _viewer_nid: String = ""
var _map_world_rect: Rect2 = Rect2(0, 0, 1280, 720)
var _camera_world_rect: Rect2 = Rect2()

var _tex: ImageTexture
var _raw_img: Image
var _raw_w: int = 0
var _raw_h: int = 0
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
	var nation_cols: Dictionary = {}
	for nid_v: Variant in _state.nations.keys():
		var nid: String = str(nid_v)
		nation_cols[nid] = Color.from_string(str((_state.nations[nid] as Dictionary).get("color", "#eab308")), Color.YELLOW)

	var terrain_cols: Dictionary = {}
	for tid_v: Variant in _ruleset.terrains.keys():
		var tid: String = str(tid_v)
		terrain_cols[tid] = Color.from_string(str(_ruleset.get_terrain(tid).get("color", "#2d6a4f")), Color(0.2, 0.4, 0.3))

	# Warm antique cartographer's atlas colors (native w x h pixels rendered crisp via GPU nearest filter!)
	var fog_col: Color = Color(0.13, 0.10, 0.07, 1.0)
	var parchment_tint: Color = Color(0.68, 0.56, 0.38, 1.0)
	var default_terr_col: Color = Color(0.25, 0.42, 0.30, 1.0)
	if _raw_img == null or _raw_w != w or _raw_h != h:
		_raw_img = Image.create(w, h, false, Image.FORMAT_RGBA8)
		_raw_w = w
		_raw_h = h
	_raiders_cache.clear()
	var tiles_arr: Array[Dictionary] = _state.tiles
	var no_viewer: bool = _viewer_nid.is_empty()
	var inv_w: float = 1.0 / float(w)
	var inv_h: float = 1.0 / float(h)
	for y: int in range(h):
		var row_off: int = y * w
		for x: int in range(w):
			var tile: Dictionary = tiles_arr[row_off + x]
			var explored: bool = no_viewer or (tile["explored_by"] as Array).has(_viewer_nid)
			if not explored:
				_raw_img.set_pixel(x, y, fog_col)
				continue
			var vis: bool = no_viewer or (tile["visible_by"] as Array).has(_viewer_nid)
			var base_c: Color = (terrain_cols.get(str(tile.get("terrain", "")), default_terr_col) as Color).lerp(parchment_tint, 0.16)
			var owner_id: String = str(tile.get("owner_nation_id", ""))
			if not owner_id.is_empty() and nation_cols.has(owner_id):
				base_c = base_c.lerp(nation_cols[owner_id] as Color, 0.54)
			if not vis:
				base_c = base_c.darkened(0.36)
			base_c.a = 1.0
			_raw_img.set_pixel(x, y, base_c)
			if bool(tile.get("raider_camp", false)):
				_raiders_cache.append(Vector2((float(x) + 0.5) * inv_w, (float(y) + 0.5) * inv_h))

	if _tex == null or _tex.get_width() != w or _tex.get_height() != h:
		_tex = ImageTexture.create_from_image(_raw_img)
	else:
		_tex.update(_raw_img)

	_cities_cache.clear()
	for c_v: Variant in _state.cities.values():
		var c: Dictionary = c_v as Dictionary
		var cell: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
		if not no_viewer and not (_state.get_tile(cell)["explored_by"] as Array).has(_viewer_nid):
			continue
		var cnid: String = str(c["nation_id"])
		_cities_cache.append({
			"uv": Vector2((float(cell.x) + 0.5) * inv_w, (float(cell.y) + 0.5) * inv_h),
			"color": nation_cols.get(cnid, Color.YELLOW),
			"is_capital": bool(c.get("is_capital", false)),
		})

	_units_cache.clear()
	for u_v: Variant in _state.units.values():
		var u: Dictionary = u_v as Dictionary
		var ucell: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
		var unid: String = str(u["nation_id"])
		var vis_u: bool = no_viewer or unid == _viewer_nid or (_state.get_tile(ucell)["visible_by"] as Array).has(_viewer_nid)
		if not vis_u:
			continue
		_units_cache.append({
			"uv": Vector2((float(ucell.x) + 0.5) * inv_w, (float(ucell.y) + 0.5) * inv_h),
			"color": Color(0.95, 0.25, 0.25) if _state.is_raider_nation(unid) else nation_cols.get(unid, Color.WHITE),
			"is_mine": unid == _viewer_nid,
		})

	if is_visible_in_tree():
		queue_redraw()


func set_camera_rect(visible_world_rect: Rect2) -> void:
	if (
		absf(visible_world_rect.position.x - _camera_world_rect.position.x) < 2.0
		and absf(visible_world_rect.position.y - _camera_world_rect.position.y) < 2.0
		and absf(visible_world_rect.size.x - _camera_world_rect.size.x) < 2.0
		and absf(visible_world_rect.size.y - _camera_world_rect.size.y) < 2.0
	):
		return
	_camera_world_rect = visible_world_rect
	if is_visible_in_tree():
		queue_redraw()


func get_frame_rect() -> Rect2:
	return Rect2(Vector2(2.0, 2.0), Vector2(maxf(20.0, size.x - 4.0), maxf(16.0, size.y - 4.0)))


func get_map_rect() -> Rect2:
	var fr: Rect2 = get_frame_rect()
	var inset: float = minf(7.0, minf(fr.size.x, fr.size.y) * 0.14)
	return Rect2(fr.position + Vector2(inset, inset), Vector2(maxf(8.0, fr.size.x - inset * 2.0), maxf(8.0, fr.size.y - inset * 2.0)))


static func _split_wrapped_interval(a: float, b: float, wraps: bool) -> Array[Vector2]:
	var segs: Array[Vector2] = []
	if b <= a:
		return segs
	if not wraps:
		var ca: float = clampf(a, 0.0, 1.0)
		var cb: float = clampf(b, 0.0, 1.0)
		if cb > ca:
			segs.append(Vector2(ca, cb))
		return segs
	var span: float = b - a
	if span >= 0.998:
		segs.append(Vector2(0.0, 1.0))
		return segs
	var s: float = fposmod(a, 1.0)
	if s + span <= 1.0001:
		segs.append(Vector2(s, minf(1.0, s + span)))
	else:
		segs.append(Vector2(s, 1.0))
		var rem: float = clampf(s + span - 1.0, 0.0, 1.0)
		if rem > 0.002:
			segs.append(Vector2(0.0, rem))
	return segs


func get_camera_viewport_rects() -> Array[Rect2]:
	## Returns one or more viewport indicator rectangles (split cleanly across spherical/cylindrical
	## world seams) strictly contained inside get_map_rect() with zero overflow.
	var rects: Array[Rect2] = []
	if _map_world_rect.size.x <= 1.0 or _map_world_rect.size.y <= 1.0 or _camera_world_rect.size.x <= 1.0 or _camera_world_rect.size.y <= 1.0:
		return rects
	var map_rect: Rect2 = get_map_rect()
	if map_rect.size.x <= 2.0 or map_rect.size.y <= 2.0:
		return rects
	var wraps_x: bool = (_state != null and _state.wrap_x)
	var wraps_y: bool = (_state != null and _state.wrap_y)
	var u0: float = (_camera_world_rect.position.x - _map_world_rect.position.x) / _map_world_rect.size.x
	var u1: float = (_camera_world_rect.end.x - _map_world_rect.position.x) / _map_world_rect.size.x
	var v0: float = (_camera_world_rect.position.y - _map_world_rect.position.y) / _map_world_rect.size.y
	var v1: float = (_camera_world_rect.end.y - _map_world_rect.position.y) / _map_world_rect.size.y
	var x_segs: Array[Vector2] = _split_wrapped_interval(u0, u1, wraps_x)
	var y_segs: Array[Vector2] = _split_wrapped_interval(v0, v1, wraps_y)
	var inner_pad: float = 1.0
	var bound_rect: Rect2 = Rect2(
		map_rect.position + Vector2(inner_pad, inner_pad),
		Vector2(maxf(2.0, map_rect.size.x - inner_pad * 2.0), maxf(2.0, map_rect.size.y - inner_pad * 2.0))
	)
	for xs: Vector2 in x_segs:
		for ys: Vector2 in y_segs:
			var rx: float = bound_rect.position.x + xs.x * bound_rect.size.x
			var ry: float = bound_rect.position.y + ys.x * bound_rect.size.y
			var rw: float = maxf(4.0, (xs.y - xs.x) * bound_rect.size.x)
			var rh: float = maxf(4.0, (ys.y - ys.x) * bound_rect.size.y)
			if rx + rw > bound_rect.end.x:
				rx = maxf(bound_rect.position.x, bound_rect.end.x - rw)
				rw = minf(rw, bound_rect.end.x - rx)
			if ry + rh > bound_rect.end.y:
				ry = maxf(bound_rect.position.y, bound_rect.end.y - rh)
				rh = minf(rh, bound_rect.end.y - ry)
			var seg_r: Rect2 = Rect2(Vector2(rx, ry), Vector2(rw, rh)).intersection(bound_rect)
			if seg_r.size.x >= 2.0 and seg_r.size.y >= 2.0:
				rects.append(seg_r)
	return rects


func _draw() -> void:
	var frame_rect: Rect2 = get_frame_rect()
	var map_rect: Rect2 = get_map_rect()

	# Soft ambient drop shadow behind rectangular walnut cartographer's frame
	draw_rect(Rect2(frame_rect.position + Vector2(2.0, 3.0), frame_rect.size), Color(0.03, 0.02, 0.01, 0.58), true)

	# Dark walnut rectangular plaque backing
	draw_rect(frame_rect, Color(0.11, 0.075, 0.045, 0.96), true)
	draw_rect(map_rect, Color(0.13, 0.10, 0.07, 1.0), true)

	# Crisp rectangular terrain map + zero-CPU-cost GPU edge vignette shading
	if _tex != null:
		draw_texture_rect(_tex, map_rect, false)
		var v_col: Color = Color(0.04, 0.025, 0.012, 0.20)
		var vb: float = minf(7.0, minf(map_rect.size.x, map_rect.size.y) * 0.09)
		draw_rect(Rect2(map_rect.position, Vector2(map_rect.size.x, vb)), v_col, true)
		draw_rect(Rect2(Vector2(map_rect.position.x, map_rect.end.y - vb), Vector2(map_rect.size.x, vb)), v_col, true)
		draw_rect(Rect2(Vector2(map_rect.position.x, map_rect.position.y + vb), Vector2(vb, maxf(0.0, map_rect.size.y - vb * 2.0))), v_col, true)
		draw_rect(Rect2(Vector2(map_rect.end.x - vb, map_rect.position.y + vb), Vector2(vb, maxf(0.0, map_rect.size.y - vb * 2.0))), v_col, true)

	var pin_min: Vector2 = map_rect.position + Vector2(2.0, 2.0)
	var pin_max: Vector2 = map_rect.end - Vector2(2.0, 2.0)

	# Raider camps
	for r_uv: Vector2 in _raiders_cache:
		var rp: Vector2 = (map_rect.position + Vector2(r_uv.x * map_rect.size.x, r_uv.y * map_rect.size.y)).clamp(pin_min, pin_max)
		draw_circle(rp, 2.4, Color(0.92, 0.20, 0.16, 0.95))

	# Visible units
	for u_d: Dictionary in _units_cache:
		var uv: Vector2 = u_d["uv"] as Vector2
		var up: Vector2 = (map_rect.position + Vector2(uv.x * map_rect.size.x, uv.y * map_rect.size.y)).clamp(pin_min, pin_max)
		var uc: Color = u_d["color"] as Color
		draw_rect(Rect2(up - Vector2(1.4, 1.4), Vector2(2.8, 2.8)), uc)

	# Cities (distinct dark-rimmed faction dots)
	for c_d: Dictionary in _cities_cache:
		var uv: Vector2 = c_d["uv"] as Vector2
		var cp: Vector2 = (map_rect.position + Vector2(uv.x * map_rect.size.x, uv.y * map_rect.size.y)).clamp(pin_min, pin_max)
		var cc: Color = c_d["color"] as Color
		var rad: float = 3.6 if bool(c_d["is_capital"]) else 2.6
		draw_circle(cp, rad + 1.0, Color(0.06, 0.04, 0.02, 0.96))
		draw_circle(cp, rad, cc)

	# Live rectangular camera viewport box(es), split cleanly on spherical wrap seams & strictly inside map_rect!
	for vp_r: Rect2 in get_camera_viewport_rects():
		draw_rect(vp_r, Color(0.05, 0.03, 0.01, 0.88), false, 2.8)
		draw_rect(vp_r, Color(1.0, 0.90, 0.52, 0.96), false, 1.5)

	# Antique brass rectangular double bezel + corner rivets + subtle N/E/S/W midpoint ticks
	var brass_outer: Color = Color(0.78, 0.62, 0.30, 0.94)
	var brass_inner: Color = Color(0.54, 0.41, 0.20, 0.88)
	var brass_rivet: Color = Color(0.92, 0.78, 0.42, 0.95)
	draw_rect(frame_rect, brass_outer, false, 1.8)
	draw_rect(map_rect.grow(1.0), brass_inner, false, 1.1)

	var rivet_off: float = 3.5
	var corners: Array[Vector2] = [
		frame_rect.position + Vector2(rivet_off, rivet_off),
		Vector2(frame_rect.end.x - rivet_off, frame_rect.position.y + rivet_off),
		Vector2(frame_rect.position.x + rivet_off, frame_rect.end.y - rivet_off),
		frame_rect.end - Vector2(rivet_off, rivet_off),
	]
	for corner_p: Vector2 in corners:
		draw_circle(corner_p, 1.7, brass_rivet)

	var mid_x: float = frame_rect.position.x + frame_rect.size.x * 0.5
	var mid_y: float = frame_rect.position.y + frame_rect.size.y * 0.5
	draw_line(Vector2(mid_x, frame_rect.position.y + 1.0), Vector2(mid_x, map_rect.position.y - 1.0), brass_rivet, 1.5)
	draw_line(Vector2(mid_x, map_rect.end.y + 1.0), Vector2(mid_x, frame_rect.end.y - 1.0), brass_rivet, 1.5)
	draw_line(Vector2(frame_rect.position.x + 1.0, mid_y), Vector2(map_rect.position.x - 1.0, mid_y), brass_rivet, 1.5)
	draw_line(Vector2(map_rect.end.x + 1.0, mid_y), Vector2(frame_rect.end.x - 1.0, mid_y), brass_rivet, 1.5)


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
	var map_rect: Rect2 = get_map_rect()
	if map_rect.size.x <= 1.0 or map_rect.size.y <= 1.0:
		return
	var uv: Vector2 = Vector2(
		clampf((local_pos.x - map_rect.position.x) / map_rect.size.x, 0.0, 1.0),
		clampf((local_pos.y - map_rect.position.y) / map_rect.size.y, 0.0, 1.0)
	)
	var world_pos: Vector2 = _map_world_rect.position + Vector2(uv.x * _map_world_rect.size.x, uv.y * _map_world_rect.size.y)
	jump_to_world_requested.emit(world_pos)
