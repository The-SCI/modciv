class_name HexMapView
extends Node2D
## Renders the hex world using Godot 4 TileMapLayer nodes (Terrain, Feature, Fog)
## plus a vector overlay respecting ruleset.theme colors, city defense/HP, and unit promotion badges.

var terrain_layer: TileMapLayer
var feature_layer: TileMapLayer
var fog_layer: TileMapLayer
var overlay_node: Node2D

var _ruleset: Ruleset
var _state: GameState
var _viewer_nation_id: String = ""

var _terrain_coords: Dictionary = {}
var _feature_coords: Dictionary = {}
var _fog_unexplored: Vector2i = Vector2i(0, 0)
var _fog_explored: Vector2i = Vector2i(1, 0)

var selected_cell: Vector2i = Vector2i(-1, -1)
var selected_unit_id: String = ""
var reachable_cells: Dictionary = {}
var attackable_cells: Array[Vector2i] = []

var _floating_texts: Array[Dictionary] = []
var _font: Font


func _ready() -> void:
	_ensure_layers()


func _process(delta: float) -> void:
	if _floating_texts.is_empty():
		return
	var keep: Array[Dictionary] = []
	for item: Dictionary in _floating_texts:
		item["age"] = float(item["age"]) + delta
		if float(item["age"]) < float(item["life"]):
			keep.append(item)
	_floating_texts = keep
	if overlay_node != null:
		overlay_node.queue_redraw()


func spawn_floating_text(cell: Vector2i, text: String, color: Color = Color(1.0, 0.92, 0.4)) -> void:
	if terrain_layer == null or terrain_layer.tile_set == null:
		return
	_floating_texts.append({
		"pos": terrain_layer.map_to_local(cell) + Vector2(0, -24),
		"text": text,
		"color": color,
		"age": 0.0,
		"life": 1.25,
	})
	if overlay_node != null:
		overlay_node.queue_redraw()


func _ensure_layers() -> void:
	if _font == null:
		_font = ThemeDB.fallback_font
	if terrain_layer == null:
		terrain_layer = TileMapLayer.new()
		terrain_layer.name = "TerrainLayer"
		add_child(terrain_layer)
	if feature_layer == null:
		feature_layer = TileMapLayer.new()
		feature_layer.name = "FeatureLayer"
		add_child(feature_layer)
	if fog_layer == null:
		fog_layer = TileMapLayer.new()
		fog_layer.name = "FogLayer"
		add_child(fog_layer)
	if overlay_node == null:
		overlay_node = _MapOverlayDrawer.new(self)
		overlay_node.name = "OverlayLayer"
		add_child(overlay_node)


func initialize_ruleset(ruleset: Ruleset) -> void:
	_ensure_layers()
	_ruleset = ruleset
	var t_data: Dictionary = HexTilesetBuilder.build_terrain_tileset(ruleset)
	terrain_layer.tile_set = t_data["tileset"] as TileSet
	_terrain_coords = t_data["atlas_coords"] as Dictionary

	var f_data: Dictionary = HexTilesetBuilder.build_feature_tileset(ruleset)
	feature_layer.tile_set = f_data["tileset"] as TileSet
	_feature_coords = f_data["atlas_coords"] as Dictionary

	var fog_data: Dictionary = HexTilesetBuilder.build_fog_tileset(ruleset)
	fog_layer.tile_set = fog_data["tileset"] as TileSet
	_fog_unexplored = fog_data["unexplored"] as Vector2i
	_fog_explored = fog_data["explored"] as Vector2i


func sync_state(state: GameState, viewer_nation_id: String) -> void:
	_ensure_layers()
	_state = state
	_viewer_nation_id = viewer_nation_id
	if _state == null or _ruleset == null:
		return

	terrain_layer.clear()
	feature_layer.clear()
	fog_layer.clear()

	for y: int in range(_state.map_height):
		for x: int in range(_state.map_width):
			var cell: Vector2i = Vector2i(x, y)
			var tile: Dictionary = _state.get_tile(cell)
			var tid: String = str(tile["terrain"])
			if _terrain_coords.has(tid):
				terrain_layer.set_cell(cell, 0, _terrain_coords[tid] as Vector2i)

			var fid: String = str(tile.get("feature", ""))
			if not fid.is_empty() and _feature_coords.has(fid):
				feature_layer.set_cell(cell, 0, _feature_coords[fid] as Vector2i)

			var is_visible: bool = _viewer_nation_id.is_empty() or (tile["visible_by"] as Array).has(_viewer_nation_id)
			var is_explored: bool = _viewer_nation_id.is_empty() or (tile["explored_by"] as Array).has(_viewer_nation_id)
			if not is_explored:
				fog_layer.set_cell(cell, 0, _fog_unexplored)
			elif not is_visible:
				fog_layer.set_cell(cell, 0, _fog_explored)

	overlay_node.queue_redraw()


func set_selection(cell: Vector2i, unit_id: String, reachable: Dictionary, attackable: Array[Vector2i]) -> void:
	selected_cell = cell
	selected_unit_id = unit_id
	reachable_cells = reachable
	attackable_cells = attackable
	overlay_node.queue_redraw()


func world_to_cell(world_pos: Vector2) -> Vector2i:
	var local: Vector2 = terrain_layer.to_local(world_pos)
	var cell: Vector2i = terrain_layer.local_to_map(local)
	if _state != null and _state.is_valid_cell(cell):
		return cell
	return Vector2i(-1, -1)


func cell_to_world(cell: Vector2i) -> Vector2:
	return terrain_layer.to_global(terrain_layer.map_to_local(cell))


func get_map_world_rect() -> Rect2:
	if _state == null:
		return Rect2(0, 0, 1280, 720)
	var tl: Vector2 = terrain_layer.map_to_local(Vector2i(0, 0)) - Vector2(HexTilesetBuilder.TILE_SIZE) * 0.5
	var br: Vector2 = terrain_layer.map_to_local(Vector2i(_state.map_width - 1, _state.map_height - 1)) + Vector2(HexTilesetBuilder.TILE_SIZE) * 0.75
	return Rect2(tl, br - tl)


func _draw_overlay(canvas: Node2D) -> void:
	if _state == null or _ruleset == null or terrain_layer == null or terrain_layer.tile_set == null:
		return

	var hex_verts: PackedVector2Array = _local_hex_vertices()
	var col_sel: Color = _ruleset.get_theme_color("selection", Color(1.0, 0.88, 0.25))
	var col_reach: Color = _ruleset.get_theme_color("reachable", Color(0.20, 0.85, 0.92))
	var col_atk: Color = _ruleset.get_theme_color("attackable", Color(0.95, 0.18, 0.20))

	# 1. Outer-only empire borders, resources & improvements
	# Edge vertex pairs matching HexMath neighbor order [E, NE, NW, W, SW, SE]
	var edge_pairs: Array[Vector2i] = [
		Vector2i(1, 2), # East
		Vector2i(0, 1), # North-East
		Vector2i(5, 0), # North-West
		Vector2i(4, 5), # West
		Vector2i(3, 4), # South-West
		Vector2i(2, 3), # South-East
	]
	for y: int in range(_state.map_height):
		for x: int in range(_state.map_width):
			var cell: Vector2i = Vector2i(x, y)
			var tile: Dictionary = _state.get_tile(cell)
			var explored: bool = _viewer_nation_id.is_empty() or (tile["explored_by"] as Array).has(_viewer_nation_id)
			if not explored:
				continue
			var center: Vector2 = terrain_layer.map_to_local(cell)

			var owner_id: String = str(tile.get("owner_nation_id", ""))
			if not owner_id.is_empty() and _state.nations.has(owner_id):
				var ncolor: Color = Color.from_string(str((_state.nations[owner_id] as Dictionary).get("color", "#eab308")), Color.YELLOW)
				_draw_hex_fill(canvas, center, hex_verts, Color(ncolor.r, ncolor.g, ncolor.b, 0.13))
				var offsets: Array[Vector2i] = HexMath.ODD_ROW_NEIGHBORS if (y & 1) == 1 else HexMath.EVEN_ROW_NEIGHBORS
				for dir_i: int in range(6):
					var ncell: Vector2i = HexMath.wrap_cell(cell + offsets[dir_i], _state.map_width, _state.map_height, _state.wrap_x)
					var same_owner: bool = (ncell.x >= 0 and str(_state.get_tile(ncell).get("owner_nation_id", "")) == owner_id)
					if not same_owner:
						var ep: Vector2i = edge_pairs[dir_i]
						canvas.draw_line(center + hex_verts[ep.x], center + hex_verts[ep.y], Color(ncolor.r, ncolor.g, ncolor.b, 0.92), 4.0, true)

			var res_id: String = str(tile.get("resource", ""))
			if not res_id.is_empty():
				var rdef: Dictionary = _ruleset.get_resource(res_id)
				var rcol: Color = Color.from_string(str(rdef.get("color", "#facc15")), Color.GOLD)
				var badge_pos: Vector2 = center + Vector2(-22, -20)
				canvas.draw_circle(badge_pos, 10.0, Color(0.08, 0.10, 0.14, 0.88))
				canvas.draw_circle(badge_pos, 8.0, rcol)
				var rtag: String = str(rdef.get("name", res_id)).substr(0, 2).to_upper()
				canvas.draw_string(_font, badge_pos + Vector2(-7, 4), rtag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.06, 0.08, 0.10))

			var imp_id: String = str(tile.get("improvement", ""))
			if not imp_id.is_empty():
				var idef: Dictionary = _ruleset.get_improvement(imp_id)
				var icol: Color = Color.from_string(str(idef.get("color", "#a3e635")), Color.LIGHT_GREEN)
				var ipos: Vector2 = center + Vector2(22, -20)
				canvas.draw_rect(Rect2(ipos - Vector2(9, 9), Vector2(18, 18)), Color(0.08, 0.10, 0.14, 0.9))
				canvas.draw_rect(Rect2(ipos - Vector2(7, 7), Vector2(14, 14)), icol)
				var sym: String = str(idef.get("symbol", imp_id.substr(0, 2).to_upper()))
				canvas.draw_string(_font, ipos + Vector2(-7, 4), sym, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.06, 0.08, 0.10))

	# 2. Reachable & Attackable highlights
	for cell_var: Variant in reachable_cells.keys():
		var cell: Vector2i = cell_var as Vector2i
		var center: Vector2 = terrain_layer.map_to_local(cell)
		_draw_hex_fill(canvas, center, hex_verts, Color(col_reach.r, col_reach.g, col_reach.b, 0.25))
		_draw_hex_outline(canvas, center, hex_verts, Color(col_reach.r, col_reach.g, col_reach.b, 0.88), 2.5)

	for cell: Vector2i in attackable_cells:
		var center: Vector2 = terrain_layer.map_to_local(cell)
		_draw_hex_fill(canvas, center, hex_verts, Color(col_atk.r, col_atk.g, col_atk.b, 0.32))
		_draw_hex_outline(canvas, center, hex_verts, Color(col_atk.r, col_atk.g, col_atk.b, 0.95), 4.0)

	# 3. Selected hex outline
	if selected_cell.x >= 0 and _state.is_valid_cell(selected_cell):
		var scenter: Vector2 = terrain_layer.map_to_local(selected_cell)
		_draw_hex_outline(canvas, scenter, hex_verts, col_sel, 4.5)

	# 4. Cities / Starbases (with Defense & HP bar)
	for city_var: Variant in _state.cities.values():
		var city: Dictionary = city_var as Dictionary
		var ccell: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
		var ctile: Dictionary = _state.get_tile(ccell)
		if not _viewer_nation_id.is_empty() and not (ctile["explored_by"] as Array).has(_viewer_nation_id):
			continue
		var center: Vector2 = terrain_layer.map_to_local(ccell)
		var nation: Dictionary = _state.nations.get(str(city["nation_id"]), {}) as Dictionary
		var ncol: Color = Color.from_string(str(nation.get("color", "#eab308")), Color.YELLOW)
		var accent: Color = Color.from_string(str(nation.get("accent_color", "#1e293b")), Color(0.1, 0.14, 0.2))
		var cstats: Dictionary = CommandProcessor.get_city_combat_stats(_state, _ruleset, city)

		canvas.draw_rect(Rect2(center - Vector2(18, 12), Vector2(36, 24)), accent)
		canvas.draw_rect(Rect2(center - Vector2(18, 12), Vector2(36, 24)), ncol, false, 3.0)

		var label_text: String = "%s [%d] 🛡%d" % [str(city["name"]), int(city["population"]), int(cstats["defense"])]
		var banner_w: float = maxf(96.0, float(label_text.length()) * 7.4 + 18.0)
		var banner_rect: Rect2 = Rect2(center + Vector2(-banner_w * 0.5, -50.0), Vector2(banner_w, 22.0))
		canvas.draw_rect(banner_rect, Color(0.06, 0.09, 0.14, 0.92))
		canvas.draw_rect(banner_rect, ncol, false, 2.0)
		canvas.draw_string(_font, banner_rect.position + Vector2(8, 15), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.98, 0.97, 0.92))

		# City HP bar underneath banner
		var chp_ratio: float = clampf(float(city["hp"]) / float(maxi(1, int(city["max_hp"]))), 0.0, 1.0)
		if chp_ratio < 0.999:
			var hp_rect: Rect2 = Rect2(banner_rect.position + Vector2(0, 23), Vector2(banner_w, 4))
			canvas.draw_rect(hp_rect, Color(0.08, 0.08, 0.10, 0.95))
			canvas.draw_rect(Rect2(hp_rect.position, Vector2(banner_w * chp_ratio, 4)), Color(0.25, 0.9, 0.45) if chp_ratio > 0.5 else Color(0.95, 0.3, 0.25))

	# 5. Units
	for unit_var: Variant in _state.units.values():
		var unit: Dictionary = unit_var as Dictionary
		var ucell: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
		var utile: Dictionary = _state.get_tile(ucell)
		var is_mine: bool = str(unit["nation_id"]) == _viewer_nation_id
		var visible: bool = _viewer_nation_id.is_empty() or is_mine or (utile["visible_by"] as Array).has(_viewer_nation_id)
		if not visible:
			continue

		var udef: Dictionary = _ruleset.get_unit(str(unit["type_id"]))
		var center: Vector2 = terrain_layer.map_to_local(ucell)
		if str(udef.get("role", "combat")) == "civilian":
			center += Vector2(14, 14)

		var nation: Dictionary = _state.nations.get(str(unit["nation_id"]), {}) as Dictionary
		var ncol: Color = Color.from_string(str(nation.get("color", "#eab308")), Color.YELLOW)
		var is_selected: bool = str(unit["id"]) == selected_unit_id

		if is_selected:
			canvas.draw_circle(center, 22.0, Color(col_sel.r, col_sel.g, col_sel.b, 0.45))

		canvas.draw_circle(center, 17.0, Color(0.06, 0.08, 0.12, 0.95))
		canvas.draw_circle(center, 14.5, ncol)

		var sym: String = str(udef.get("symbol", str(unit["type_id"]).substr(0, 2).to_upper()))
		canvas.draw_string(_font, center + Vector2(-9, 5), sym, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.05, 0.06, 0.09))

		var hp_ratio: float = clampf(float(unit["hp"]) / float(maxi(1, int(unit["max_hp"]))), 0.0, 1.0)
		var bar_pos: Vector2 = center + Vector2(-16, 18)
		canvas.draw_rect(Rect2(bar_pos, Vector2(32, 5)), Color(0.08, 0.08, 0.10, 0.95))
		var hp_col: Color = Color(0.22, 0.88, 0.40) if hp_ratio > 0.6 else (Color(0.95, 0.72, 0.15) if hp_ratio > 0.3 else Color(0.95, 0.25, 0.25))
		canvas.draw_rect(Rect2(bar_pos, Vector2(32.0 * hp_ratio, 5)), hp_col)

		if is_mine and float(unit["moves_left"]) > 0.001 and not bool(unit.get("fortified", false)):
			canvas.draw_circle(center + Vector2(14, -14), 5.0, Color(0.25, 1.0, 0.55))

		# Level / promotion ready badge (top-left gold dot)
		var xp_need: int = CommandProcessor.get_xp_for_next_level(_ruleset, int(unit.get("level", 1)))
		if int(unit.get("xp", 0)) >= xp_need and is_mine:
			canvas.draw_circle(center + Vector2(-14, -14), 5.5, Color(1.0, 0.85, 0.15))

	# 6. Floating combat/event popups
	for ft: Dictionary in _floating_texts:
		var prog: float = clampf(float(ft["age"]) / maxf(0.01, float(ft["life"])), 0.0, 1.0)
		var pos: Vector2 = (ft["pos"] as Vector2) + Vector2(-28.0, -34.0 * prog)
		var col: Color = ft["color"] as Color
		col.a = 1.0 - prog
		canvas.draw_string(_font, pos + Vector2(1, 1), str(ft["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0, 0, 0, col.a))
		canvas.draw_string(_font, pos, str(ft["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)


static func _local_hex_vertices() -> PackedVector2Array:
	var hw: float = float(HexTilesetBuilder.TILE_SIZE.x) * 0.5
	var hh: float = float(HexTilesetBuilder.TILE_SIZE.y) * 0.5
	var qh: float = float(HexTilesetBuilder.TILE_SIZE.y) * 0.25
	return PackedVector2Array([
		Vector2(0.0, -hh),
		Vector2(hw, -qh),
		Vector2(hw, qh),
		Vector2(0.0, hh),
		Vector2(-hw, qh),
		Vector2(-hw, -qh),
	])


static func _draw_hex_fill(canvas: Node2D, center: Vector2, verts: PackedVector2Array, color: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(verts.size())
	for i: int in range(verts.size()):
		pts[i] = center + verts[i]
	canvas.draw_colored_polygon(pts, color)


static func _draw_hex_outline(canvas: Node2D, center: Vector2, verts: PackedVector2Array, color: Color, width: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(verts.size() + 1)
	for i: int in range(verts.size()):
		pts[i] = center + verts[i]
	pts[verts.size()] = center + verts[0]
	canvas.draw_polyline(pts, color, width, true)


class _MapOverlayDrawer extends Node2D:
	var _owner_view: HexMapView

	func _init(owner_view: HexMapView) -> void:
		_owner_view = owner_view

	func _draw() -> void:
		if _owner_view != null:
			_owner_view._draw_overlay(self)
