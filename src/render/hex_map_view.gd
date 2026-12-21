class_name HexMapView
extends Node2D
## Renders the hex world using Godot 4 TileMapLayer nodes (Terrain, Feature, Fog)
## plus a 4-Tier Semantic Zoom overlay:
## - "city": City Grandeur Sub-Hex Precinct View (19 micro-hexes inside each city hex showing Palace, all built Buildings, construction scaffolding, urban housing & walls)
## - "tactical": Rivers, Roads, Tile Yields, Worked Citizen Rings, Ruins, Individual Army Unit Chips
## - "operational": Clean Regional Army Banners (STR + stack pips + stance), City Progress/Siege, Rivers, Borders
## - "atlas": Bold Shaded Political Territories, Diplomatic Border Coding (War/Ally/Vassal), Capital Stars

const SUB_HEX_RADIUS: float = 10.4
const SUB_HEX_PITCH: float = 18.8
const EDGE_PAIRS: Array[Vector2i] = [
	Vector2i(1, 2), # East (0)
	Vector2i(0, 1), # North-East (1)
	Vector2i(5, 0), # North-West (2)
	Vector2i(4, 5), # West (3)
	Vector2i(3, 4), # South-West (4)
	Vector2i(2, 3), # South-East (5)
]

var terrain_layer: TileMapLayer
var feature_layer: TileMapLayer
var fog_layer: TileMapLayer
var overlay_node: Node2D
var selection_node: Node2D
var floating_node: Node2D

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
var buyable_cells: Array[Vector2i] = []
var buyable_costs: Dictionary = {}
var preview_target_cell: Vector2i = Vector2i(-1, -1)
var preview_path: Array[Vector2i] = []
var active_waypoint_path: Array[Vector2i] = []

var semantic_tier: String = "operational" # "city" | "tactical" | "operational" | "atlas"
var current_zoom: float = 0.92
var show_yield_overlay: bool = false
var overlay_redraw_requests: int = 0

var _floating_texts: Array[Dictionary] = []
var _font: Font

# Pre-cached static geometry (computed once in _ensure_layers)
var _hex_verts: PackedVector2Array = PackedVector2Array()
var _plaza_verts: PackedVector2Array = PackedVector2Array()
var _wall_verts: PackedVector2Array = PackedVector2Array()
var _inner_wall_verts: PackedVector2Array = PackedVector2Array()
var _subhex_verts: PackedVector2Array = PackedVector2Array()
var _wonder_halo_verts: PackedVector2Array = PackedVector2Array()
var _subhex_offsets: PackedVector2Array = PackedVector2Array()

# Pre-cached per-state data (rebuilt once in sync_state)
var _cached_width: int = 0
var _cached_height: int = 0
var _cached_centers: PackedVector2Array = PackedVector2Array()
var _cached_nation_colors: Dictionary = {}
var _cached_nation_accents: Dictionary = {}
var _cached_tile_yields: Dictionary = {} # Vector2i -> String
var _cached_cities: Dictionary = {} # city_id -> Dictionary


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
	if floating_node != null:
		floating_node.queue_redraw()


func _request_overlay_redraw() -> void:
	overlay_redraw_requests += 1
	if overlay_node != null:
		overlay_node.queue_redraw()


func _request_selection_redraw() -> void:
	if selection_node != null:
		selection_node.queue_redraw()


func set_semantic_zoom(zoom_val: float, tier: String) -> void:
	current_zoom = zoom_val
	if tier == semantic_tier:
		return
	semantic_tier = tier
	_request_overlay_redraw()
	_request_selection_redraw()


func set_yield_overlay(enabled: bool) -> void:
	if show_yield_overlay == enabled:
		return
	show_yield_overlay = enabled
	_request_overlay_redraw()


func spawn_floating_text(cell: Vector2i, text: String, color: Color = Color(1.0, 0.92, 0.4)) -> void:
	if terrain_layer == null or terrain_layer.tile_set == null:
		return
	_floating_texts.append({
		"pos": _cell_center(cell) + Vector2(0, -24),
		"text": text,
		"color": color,
		"age": 0.0,
		"life": 1.35,
	})
	if floating_node != null:
		floating_node.queue_redraw()


func _ensure_layers() -> void:
	if _font == null:
		_font = ThemeDB.fallback_font
	if _hex_verts.is_empty():
		_hex_verts = _local_hex_vertices()
		_plaza_verts = _scale_verts(_hex_verts, 0.92)
		_wall_verts = _scale_verts(_hex_verts, 0.90)
		_inner_wall_verts = _scale_verts(_hex_verts, 0.85)
		_subhex_verts = _local_subhex_vertices(SUB_HEX_RADIUS)
		_wonder_halo_verts = _local_subhex_vertices(SUB_HEX_RADIUS * 1.12)
		_subhex_offsets = _get_city_subhex_offsets()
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
	if selection_node == null:
		selection_node = _SelectionOverlayDrawer.new(self)
		selection_node.name = "SelectionLayer"
		add_child(selection_node)
	if floating_node == null:
		floating_node = _FloatingTextDrawer.new(self)
		floating_node.name = "FloatingTextLayer"
		add_child(floating_node)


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

	# Pre-cache nation colors
	_cached_nation_colors.clear()
	_cached_nation_accents.clear()
	for nid_v: Variant in _state.nations.keys():
		var nid: String = str(nid_v)
		var nd: Dictionary = _state.nations[nid] as Dictionary
		_cached_nation_colors[nid] = Color.from_string(str(nd.get("color", "#eab308")), Color.YELLOW)
		_cached_nation_accents[nid] = Color.from_string(str(nd.get("accent_color", "#1e293b")), Color(0.1, 0.14, 0.2))

	# Pre-cache cell centers and explored tile yields once per state sync
	_cached_width = _state.map_width
	_cached_height = _state.map_height
	_cached_centers.resize(_cached_width * _cached_height)
	_cached_tile_yields.clear()
	var y_food: String = _ruleset.get_yield_id_for_role("growth", "food")
	var y_prod: String = _ruleset.get_yield_id_for_role("production", "production")
	var y_gold: String = _ruleset.get_yield_id_for_role("currency", "gold")

	for y: int in range(_cached_height):
		var row_off: int = y * _cached_width
		for x: int in range(_cached_width):
			var cell: Vector2i = Vector2i(x, y)
			_cached_centers[row_off + x] = terrain_layer.map_to_local(cell)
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
			else:
				if not is_visible:
					fog_layer.set_cell(cell, 0, _fog_explored)
				var ty: Dictionary = CommandProcessor.compute_tile_yields(_ruleset, tile)
				_cached_tile_yields[cell] = "%dF %dP %dG" % [
					int(ty.get(y_food, 0)),
					int(ty.get(y_prod, 0)),
					int(ty.get(y_gold, 0)),
				]

	# Pre-cache city combat stats, siege flags, walls, production progress, and sub-hex slots
	_cached_cities.clear()
	for city_var: Variant in _state.cities.values():
		var city: Dictionary = city_var as Dictionary
		var cid: String = str(city["id"])
		var cstats: Dictionary = CommandProcessor.get_city_combat_stats(_state, _ruleset, city)
		var besieged: bool = CommandProcessor.is_city_besieged(_state, _ruleset, city)
		var built_ids: Array = city.get("buildings", []) as Array
		var has_walls: bool = false
		for bid_v: Variant in built_ids:
			var bid: String = str(bid_v)
			if bid == "walls":
				has_walls = true
				break
			var bdef: Dictionary = _ruleset.get_building(bid)
			for ab_v: Variant in bdef.get("abilities", []):
				if str(ab_v).begins_with("city_defense"):
					has_walls = true
					break
			if has_walls:
				break
		var prod: Dictionary = city.get("current_production", {}) as Dictionary
		var prod_ratio: float = -1.0
		if str(city["nation_id"]) == _viewer_nation_id and not prod.is_empty() and str(prod.get("item_type", "")) != "project":
			var pcost: int = CommandProcessor.get_item_production_cost(_state, _ruleset, _viewer_nation_id, str(prod["item_type"]), str(prod["item_id"]))
			prod_ratio = clampf(float(city.get("production_stored", 0)) / float(maxi(1, pcost)), 0.0, 1.0)
		_cached_cities[cid] = {
			"defense": int(cstats["defense"]),
			"besieged": besieged,
			"has_walls": has_walls,
			"prod_ratio": prod_ratio,
			"slots": _build_city_subhex_slots(city),
		}

	_request_overlay_redraw()
	_request_selection_redraw()


func _cell_center(cell: Vector2i) -> Vector2:
	if cell.x >= 0 and cell.y >= 0 and cell.x < _cached_width and cell.y < _cached_height:
		var idx: int = cell.y * _cached_width + cell.x
		if idx < _cached_centers.size():
			return _cached_centers[idx]
	return terrain_layer.map_to_local(cell)


func set_selection(
	cell: Vector2i,
	unit_id: String,
	reachable: Dictionary,
	attackable: Array[Vector2i],
	p_preview_cell: Vector2i = Vector2i(-1, -1),
	p_preview_path: Array[Vector2i] = [],
	p_buyable: Array[Vector2i] = [],
	p_buyable_costs: Dictionary = {},
	p_waypoint_path: Array[Vector2i] = []
) -> void:
	selected_cell = cell
	selected_unit_id = unit_id
	reachable_cells = reachable
	attackable_cells = attackable
	preview_target_cell = p_preview_cell
	preview_path = p_preview_path
	buyable_cells = p_buyable
	buyable_costs = p_buyable_costs
	active_waypoint_path = p_waypoint_path
	_request_selection_redraw()


func world_to_cell(world_pos: Vector2) -> Vector2i:
	var local: Vector2 = terrain_layer.to_local(world_pos)
	var cell: Vector2i = terrain_layer.local_to_map(local)
	if _state != null and _state.is_valid_cell(cell):
		return cell
	return Vector2i(-1, -1)


func cell_to_world(cell: Vector2i) -> Vector2:
	return terrain_layer.to_global(_cell_center(cell))


func get_city_subhex_building_at(world_pos: Vector2) -> Dictionary:
	## In 'city' Grandeur Zoom, detects if a tap landed directly on a built or under-construction building sub-hex inside a friendly city!
	if _state == null or _ruleset == null or terrain_layer == null or semantic_tier != "city":
		return {}
	var cell: Vector2i = world_to_cell(world_pos)
	if cell.x < 0:
		return {}
	var city: Dictionary = _state.get_city_at(cell)
	if city.is_empty() or str(city["nation_id"]) != _viewer_nation_id:
		return {}
	var local_tap: Vector2 = terrain_layer.to_local(world_pos)
	var center: Vector2 = _cell_center(cell)
	var rel: Vector2 = local_tap - center
	var cid: String = str(city["id"])
	var slots: Array[Dictionary] = []
	if _cached_cities.has(cid):
		slots = (_cached_cities[cid] as Dictionary).get("slots", []) as Array[Dictionary]
	else:
		slots = _build_city_subhex_slots(city)
	var best_idx: int = -1
	var best_dist: float = SUB_HEX_RADIUS * 0.96
	for i: int in range(mini(slots.size(), _subhex_offsets.size())):
		var d: float = rel.distance_to(_subhex_offsets[i])
		if d <= best_dist:
			best_dist = d
			best_idx = i
	if best_idx < 0:
		return {}
	var slot: Dictionary = slots[best_idx]
	var kind: String = str(slot.get("kind", ""))
	if kind == "building" or kind == "constructing":
		return {
			"city_id": cid,
			"building_id": str(slot.get("building_id", "")),
			"is_built": kind == "building",
		}
	return {}


func get_map_world_rect() -> Rect2:
	if _state == null:
		return Rect2(0, 0, 1280, 720)
	var tl: Vector2 = terrain_layer.map_to_local(Vector2i(0, 0)) - Vector2(HexTilesetBuilder.TILE_SIZE) * 0.5
	var br: Vector2 = terrain_layer.map_to_local(Vector2i(_state.map_width - 1, _state.map_height - 1)) + Vector2(HexTilesetBuilder.TILE_SIZE) * 0.75
	return Rect2(tl, br - tl)


func _draw_overlay(canvas: Node2D) -> void:
	if _state == null or _ruleset == null or terrain_layer == null or terrain_layer.tile_set == null:
		return

	var is_atlas: bool = (semantic_tier == "atlas")
	var is_city_zoom: bool = (semantic_tier == "city")
	var is_tactical: bool = (semantic_tier == "tactical")
	var draw_yields: bool = (is_tactical or show_yield_overlay) and not is_atlas

	# 1. Borders, Political Shading, Rivers, Roads, Ruins, Resources, Improvements, Tile Yields
	for y: int in range(_state.map_height):
		var offsets: Array[Vector2i] = HexMath.ODD_ROW_NEIGHBORS if (y & 1) == 1 else HexMath.EVEN_ROW_NEIGHBORS
		for x: int in range(_state.map_width):
			var cell: Vector2i = Vector2i(x, y)
			var tile: Dictionary = _state.get_tile(cell)
			var explored: bool = _viewer_nation_id.is_empty() or (tile["explored_by"] as Array).has(_viewer_nation_id)
			if not explored:
				continue
			var center: Vector2 = _cell_center(cell)

			# Political Territory Shading & Diplomatic Borders (Semantic Zoom Adaptive)
			var owner_id: String = str(tile.get("owner_nation_id", ""))
			if not owner_id.is_empty() and _state.nations.has(owner_id):
				var ncolor: Color = _cached_nation_colors.get(owner_id, Color.YELLOW) as Color
				var fill_alpha: float = 0.36 if is_atlas else (0.09 if (is_tactical or is_city_zoom) else 0.16)
				_draw_hex_fill(canvas, center, _hex_verts, Color(ncolor.r, ncolor.g, ncolor.b, fill_alpha))

				var border_col: Color = _get_nation_border_color(owner_id, is_atlas)
				var border_w: float = 6.0 if is_atlas else 3.8

				for dir_i: int in range(6):
					var ncell: Vector2i = HexMath.wrap_cell(cell + offsets[dir_i], _state.map_width, _state.map_height, _state.wrap_x)
					var nb_explored: bool = ncell.x >= 0 and (_viewer_nation_id.is_empty() or (_state.get_tile(ncell)["explored_by"] as Array).has(_viewer_nation_id))
					var other_owner: String = str(_state.get_tile(ncell).get("owner_nation_id", "")) if nb_explored else ""
					if other_owner == owner_id:
						continue
					var ep: Vector2i = EDGE_PAIRS[dir_i]
					var p0: Vector2 = center + _hex_verts[ep.x]
					var p1: Vector2 = center + _hex_verts[ep.y]
					if not other_owner.is_empty() and _state.nations.has(other_owner):
						var is_wrapped_seam: bool = absi(ncell.x - cell.x) > 1
						if dir_i < 3 or is_wrapped_seam:
							var col_a: Color = border_col
							var col_b: Color = _get_nation_border_color(other_owner, is_atlas)
							if col_a.is_equal_approx(col_b):
								col_a = _cached_nation_colors.get(owner_id, Color.YELLOW) as Color
								col_b = _cached_nation_colors.get(other_owner, Color.CYAN) as Color
							var first_c: Color = col_a if owner_id < other_owner else col_b
							var second_c: Color = col_b if owner_id < other_owner else col_a
							canvas.draw_line(p0, p1, Color(0.05, 0.07, 0.11, 0.84), border_w + 1.8, false)
							for seg: Dictionary in build_shared_border_segments(p0, p1, first_c, second_c, 4):
								canvas.draw_line(seg["from"] as Vector2, seg["to"] as Vector2, seg["color"] as Color, border_w, false)
					else:
						canvas.draw_line(p0, p1, border_col, border_w, false)

			# Rivers (Tactical + Operational + City)
			var rev_mask: int = int(tile.get("river_edges", 0))
			if rev_mask != 0 and not is_atlas:
				var rw: float = 5.0 if (is_tactical or is_city_zoom) else 3.5
				for dir_i: int in range(6):
					if (rev_mask & (1 << dir_i)) != 0:
						var ep: Vector2i = EDGE_PAIRS[dir_i]
						canvas.draw_line(center + _hex_verts[ep.x], center + _hex_verts[ep.y], Color(0.18, 0.65, 0.98, 0.92), rw, false)

			# Roads (Tactical + Operational + City)
			if bool(tile.get("has_road", false)) and not is_atlas:
				for dir_i: int in range(3):
					var nb: Vector2i = HexMath.get_neighbor_in_dir(cell, dir_i, _state.map_width, _state.map_height, _state.wrap_x)
					if nb.x >= 0 and bool(_state.get_tile(nb).get("has_road", false)) and abs(nb.x - cell.x) <= 1:
						canvas.draw_line(center, _cell_center(nb), Color(0.76, 0.60, 0.36, 0.85), 4.0, false)
				canvas.draw_circle(center, 4.0, Color(0.76, 0.60, 0.36, 0.9))

			# Ruins / Anomalies
			if not str(tile.get("ruin", "")).is_empty() and not is_atlas:
				var rpos: Vector2 = center + Vector2(0, 6)
				canvas.draw_circle(rpos, 11.0, Color(0.12, 0.08, 0.02, 0.9))
				canvas.draw_circle(rpos, 8.5, Color(0.98, 0.78, 0.18, 0.95))
				canvas.draw_string(_font, rpos + Vector2(-5, 4), "✦", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.10, 0.06, 0.02))

			# Neutral Raider Camps (All Zoom Tiers)
			if bool(tile.get("raider_camp", false)):
				var cpos_r: Vector2 = center + Vector2(0, -4)
				var rad_r: float = 16.0 if is_atlas else 13.0
				canvas.draw_circle(cpos_r, rad_r + 2.5, Color(0.12, 0.03, 0.03, 0.94))
				canvas.draw_circle(cpos_r, rad_r, Color(0.76, 0.13, 0.15, 0.96))
				canvas.draw_string(_font, cpos_r + Vector2(-7, 5), "☠", HORIZONTAL_ALIGNMENT_LEFT, -1, 14 if not is_atlas else 16, Color(0.99, 0.95, 0.90))

			# Resources
			var res_id: String = str(tile.get("resource", ""))
			if not res_id.is_empty() and not is_atlas:
				var rdef: Dictionary = _ruleset.get_resource(res_id)
				var rcol: Color = Color.from_string(str(rdef.get("color", "#facc15")), Color.GOLD)
				var badge_pos: Vector2 = center + Vector2(-22, -20)
				canvas.draw_circle(badge_pos, 10.0, Color(0.08, 0.10, 0.14, 0.88))
				canvas.draw_circle(badge_pos, 8.0, rcol)
				var rtag: String = str(rdef.get("name", res_id)).substr(0, 2).to_upper()
				canvas.draw_string(_font, badge_pos + Vector2(-7, 4), rtag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.06, 0.08, 0.10))

			# Improvements
			var imp_id: String = str(tile.get("improvement", ""))
			if not imp_id.is_empty() and not is_atlas:
				var idef: Dictionary = _ruleset.get_improvement(imp_id)
				var icol: Color = Color.from_string(str(idef.get("color", "#a3e635")), Color.LIGHT_GREEN)
				var ipos: Vector2 = center + Vector2(22, -20)
				canvas.draw_rect(Rect2(ipos - Vector2(9, 9), Vector2(18, 18)), Color(0.08, 0.10, 0.14, 0.9))
				canvas.draw_rect(Rect2(ipos - Vector2(7, 7), Vector2(14, 14)), icol)
				var sym: String = str(idef.get("symbol", imp_id.substr(0, 2).to_upper()))
				canvas.draw_string(_font, ipos + Vector2(-7, 4), sym, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.06, 0.08, 0.10))

			# Tile Yield Pips (Tactical Zoom or explicit Yield toggle — omitted by default in City Grandeur for smooth FPS!)
			if draw_yields:
				var ytxt: String = str(_cached_tile_yields.get(cell, ""))
				if not ytxt.is_empty():
					var ybg: Rect2 = Rect2(center + Vector2(-28, 16), Vector2(56, 13))
					canvas.draw_rect(ybg, Color(0.05, 0.07, 0.11, 0.78))
					canvas.draw_string(_font, ybg.position + Vector2(4, 10), ytxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.88, 0.94, 0.85))

	# 1b. Active Trade Routes (dashed caravan paths connecting partner cities)
	for route: Dictionary in _state.trade_routes:
		if not _viewer_nation_id.is_empty() and str(route.get("owner_nation_id", "")) != _viewer_nation_id:
			continue
		var fc: Dictionary = _state.cities.get(str(route.get("from_city_id", "")), {}) as Dictionary
		var tc: Dictionary = _state.cities.get(str(route.get("to_city_id", "")), {}) as Dictionary
		if fc.is_empty() or tc.is_empty():
			continue
		var p_a: Vector2 = _cell_center(Vector2i(int(fc["x"]), int(fc["y"])))
		var p_b: Vector2 = _cell_center(Vector2i(int(tc["x"]), int(tc["y"])))
		var is_intl: bool = str(route.get("kind", "domestic")) == "international"
		var rcol: Color = Color(0.98, 0.80, 0.24, 0.86) if is_intl else Color(0.38, 0.88, 0.62, 0.82)
		var seg_vec: Vector2 = p_b - p_a
		var seg_len: float = seg_vec.length()
		if seg_len > 8.0:
			var dir_v: Vector2 = seg_vec / seg_len
			var step_px: float = 18.0
			var dash_px: float = 10.0
			var cursor: float = 0.0
			while cursor < seg_len:
				var end_d: float = minf(seg_len, cursor + dash_px)
				canvas.draw_line(p_a + dir_v * cursor, p_a + dir_v * end_d, rcol, 4.0 if is_atlas else 3.0, false)
				cursor += step_px
			var mid: Vector2 = (p_a + p_b) * 0.5
			canvas.draw_circle(mid, 10.0, Color(0.07, 0.10, 0.14, 0.90))
			canvas.draw_circle(mid, 8.0, rcol)
			canvas.draw_string(_font, mid + Vector2(-6, 4), "⇄", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.06, 0.08, 0.10))

	# 2. Cities / Starbases (Adaptive by Semantic Zoom Tier)
	for city_var: Variant in _state.cities.values():
		var city: Dictionary = city_var as Dictionary
		var ccell: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
		var ctile: Dictionary = _state.get_tile(ccell)
		if not _viewer_nation_id.is_empty() and not (ctile["explored_by"] as Array).has(_viewer_nation_id):
			continue
		var center: Vector2 = _cell_center(ccell)
		var cnid: String = str(city["nation_id"])
		var ncol: Color = _cached_nation_colors.get(cnid, Color.YELLOW) as Color
		var accent: Color = _cached_nation_accents.get(cnid, Color(0.1, 0.14, 0.2)) as Color
		var ccache: Dictionary = _cached_cities.get(str(city["id"]), {}) as Dictionary
		var is_cap: bool = bool(city.get("is_capital", false))
		var besieged: bool = bool(ccache.get("besieged", false))
		var cdef_val: int = int(ccache.get("defense", 10))

		if is_atlas:
			var r_dot: float = 20.0 if is_cap else 14.0
			canvas.draw_circle(center, r_dot + 3.0, Color(0.05, 0.07, 0.11, 0.95))
			canvas.draw_circle(center, r_dot, ncol)
			var tag: String = ("★ " if is_cap else "") + str(city["name"])
			canvas.draw_string(_font, center + Vector2(-float(tag.length()) * 5.0, -25.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.98, 0.98, 0.94))
			continue

		if is_city_zoom:
			_draw_city_subhex_precinct(canvas, center, ccache, ncol, accent)
		else:
			canvas.draw_rect(Rect2(center - Vector2(18, 12), Vector2(36, 24)), accent)
			canvas.draw_rect(Rect2(center - Vector2(18, 12), Vector2(36, 24)), ncol, false, 3.0)

		var prefix: String = "★" if is_cap else ""
		var puppet_tag: String = " (P)" if bool(city.get("is_puppet", false)) else ""
		var siege_tag: String = " ⚔" if besieged else ""
		var label_text: String = "%s%s%s [%d] 🛡%d%s" % [prefix, str(city["name"]), puppet_tag, int(city["population"]), cdef_val, siege_tag]
		var banner_w: float = maxf(110.0, float(label_text.length()) * 7.8 + 16.0)
		var banner_y_off: float = -74.0 if is_city_zoom else -55.0
		var banner_rect: Rect2 = Rect2(center + Vector2(-banner_w * 0.5, banner_y_off), Vector2(banner_w, 23.0))
		canvas.draw_rect(banner_rect, Color(0.28, 0.06, 0.06, 0.94) if besieged else Color(0.06, 0.09, 0.14, 0.92))
		canvas.draw_rect(banner_rect, ncol, false, 2.0)
		canvas.draw_string(_font, banner_rect.position + Vector2(8, 16.5), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.98, 0.97, 0.92))

		var prat: float = float(ccache.get("prod_ratio", -1.0))
		if prat >= 0.0:
			canvas.draw_rect(Rect2(banner_rect.position + Vector2(0, 23), Vector2(banner_w, 3)), Color(0.12, 0.14, 0.18, 0.9))
			canvas.draw_rect(Rect2(banner_rect.position + Vector2(0, 23), Vector2(banner_w * prat, 3)), Color(0.95, 0.65, 0.18, 0.95))

		var chp_ratio: float = clampf(float(city["hp"]) / float(maxi(1, int(city["max_hp"]))), 0.0, 1.0)
		if chp_ratio < 0.999:
			var hp_rect: Rect2 = Rect2(banner_rect.position + Vector2(0, 24), Vector2(banner_w, 4))
			canvas.draw_rect(hp_rect, Color(0.08, 0.08, 0.10, 0.95))
			canvas.draw_rect(Rect2(hp_rect.position, Vector2(banner_w * chp_ratio, 4)), Color(0.25, 0.9, 0.45) if chp_ratio > 0.5 else Color(0.95, 0.3, 0.25))

	# 3. Small Tactical Armies & Civilian Units
	var hex_combat_groups: Dictionary = {}
	var civilians: Array[Dictionary] = []
	for unit_var: Variant in _state.units.values():
		var unit: Dictionary = unit_var as Dictionary
		var ucell: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
		var utile: Dictionary = _state.get_tile(ucell)
		var is_mine: bool = str(unit["nation_id"]) == _viewer_nation_id
		var visible: bool = _viewer_nation_id.is_empty() or is_mine or (utile["visible_by"] as Array).has(_viewer_nation_id)
		if not visible:
			continue
		var udef: Dictionary = _ruleset.get_unit(str(unit["type_id"]))
		if str(udef.get("role", "combat")) == "civilian":
			civilians.append(unit)
		else:
			if not hex_combat_groups.has(ucell):
				hex_combat_groups[ucell] = []
			(hex_combat_groups[ucell] as Array).append(unit)

	# Draw Combat Armies
	for ucell_var: Variant in hex_combat_groups.keys():
		var ucell: Vector2i = ucell_var as Vector2i
		var group: Array = hex_combat_groups[ucell] as Array
		if group.is_empty():
			continue
		var lead: Dictionary = group[0] as Dictionary
		var nid: String = str(lead["nation_id"])
		var is_mine: bool = (nid == _viewer_nation_id)
		var ncol: Color = _cached_nation_colors.get(nid, Color.YELLOW) as Color
		var center: Vector2 = _cell_center(ucell)
		if is_city_zoom and not _state.get_city_at(ucell).is_empty():
			center += Vector2(36.0, 34.0)

		var any_ready: bool = false
		var any_promo: bool = false
		var any_sleeping: bool = false
		var any_auto: bool = false
		var max_promos: int = 0
		var total_hp: int = 0
		var total_max_hp: int = 0
		for u_v: Variant in group:
			var u: Dictionary = u_v as Dictionary
			var is_sleep: bool = bool(u.get("sleeping", false))
			var is_skip: bool = bool(u.get("skipped_turn", false))
			var is_auto_exp: bool = bool(u.get("auto_explore", false))
			var has_target: bool = not (u.get("move_target", []) as Array).is_empty()
			if is_sleep:
				any_sleeping = true
			if is_auto_exp or has_target:
				any_auto = true
			if is_mine and float(u["moves_left"]) > 0.001 and not bool(u.get("fortified", false)) and not bool(u.get("acted_this_turn", false)) and not is_sleep and not is_skip and not is_auto_exp and not has_target:
				any_ready = true
			var xp_need: int = CommandProcessor.get_xp_for_next_level(_ruleset, int(u.get("level", 1)))
			if is_mine and int(u.get("xp", 0)) >= xp_need:
				any_promo = true
			max_promos = maxi(max_promos, (u.get("promotions", []) as Array).size())
			total_hp += int(u["hp"])
			total_max_hp += maxi(1, int(u["max_hp"]))

		if is_atlas:
			canvas.draw_circle(center, 11.0, Color(0.05, 0.07, 0.11, 0.92))
			canvas.draw_circle(center, 8.5, ncol)
			if group.size() > 1:
				canvas.draw_string(_font, center + Vector2(-4, 4), str(group.size()), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.05, 0.06, 0.08))
			continue

		if (is_tactical or is_city_zoom) and group.size() > 1:
			var chip_w: float = 24.0
			var start_x: float = center.x - (float(group.size()) * chip_w) * 0.5
			for i: int in range(group.size()):
				var u: Dictionary = group[i] as Dictionary
				var udef: Dictionary = _ruleset.get_unit(str(u["type_id"]))
				var sym: String = str(udef.get("symbol", str(u["type_id"]).substr(0, 2).to_upper()))
				var rect: Rect2 = Rect2(Vector2(start_x + float(i) * chip_w, center.y - 12.0), Vector2(chip_w - 2.0, 22.0))
				canvas.draw_rect(rect, Color(0.06, 0.08, 0.12, 0.95))
				canvas.draw_rect(rect.grow(-1.5), ncol)
				canvas.draw_string(_font, rect.position + Vector2(3, 15), sym, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.05, 0.06, 0.09))
				var r_hp: float = clampf(float(u["hp"]) / float(maxi(1, int(u["max_hp"]))), 0.0, 1.0)
				canvas.draw_rect(Rect2(rect.position + Vector2(0, 22), Vector2(chip_w - 2.0, 3)), Color(0.1, 0.1, 0.12))
				canvas.draw_rect(Rect2(rect.position + Vector2(0, 22), Vector2((chip_w - 2.0) * r_hp, 3)), Color(0.22, 0.9, 0.4) if r_hp > 0.5 else Color(0.95, 0.3, 0.25))
		else:
			var udef: Dictionary = _ruleset.get_unit(str(lead["type_id"]))
			canvas.draw_circle(center, 18.0, Color(0.06, 0.08, 0.12, 0.95))
			canvas.draw_circle(center, 15.0, ncol)
			var sym: String = str(udef.get("symbol", str(lead["type_id"]).substr(0, 2).to_upper()))
			canvas.draw_string(_font, center + Vector2(-9, 5), sym, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.05, 0.06, 0.09))

			if group.size() > 1:
				var sb: Vector2 = center + Vector2(15, 11)
				canvas.draw_circle(sb, 8.5, Color(0.07, 0.10, 0.16, 0.96))
				canvas.draw_circle(sb, 7.0, Color(0.98, 0.82, 0.22))
				canvas.draw_string(_font, sb + Vector2(-5, 4), "x%d" % group.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.05, 0.06, 0.09))

			var hp_ratio: float = clampf(float(total_hp) / float(maxi(1, total_max_hp)), 0.0, 1.0)
			var bar_pos: Vector2 = center + Vector2(-16, 19)
			canvas.draw_rect(Rect2(bar_pos, Vector2(32, 5)), Color(0.08, 0.08, 0.10, 0.95))
			var hp_col: Color = Color(0.22, 0.88, 0.40) if hp_ratio > 0.6 else (Color(0.95, 0.72, 0.15) if hp_ratio > 0.3 else Color(0.95, 0.25, 0.25))
			canvas.draw_rect(Rect2(bar_pos, Vector2(32.0 * hp_ratio, 5)), hp_col)

		if max_promos > 0:
			var vb_pos: Vector2 = center + Vector2(-16, 11)
			canvas.draw_circle(vb_pos, 8.5, Color(0.06, 0.08, 0.13, 0.96))
			canvas.draw_circle(vb_pos, 7.2, Color(0.98, 0.80, 0.18, 0.98))
			canvas.draw_string(_font, vb_pos + Vector2(-5.5, 3.5), "★%d" % max_promos, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.06, 0.07, 0.10))

		var stance: String = str(lead.get("stance", "balanced"))
		if stance == "fortify":
			canvas.draw_string(_font, center + Vector2(-21, 5), "🛡", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.65, 0.88, 1.0))
		elif stance == "assault":
			canvas.draw_string(_font, center + Vector2(-21, 5), "⚔", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.48, 0.35))

		if any_ready:
			canvas.draw_circle(center + Vector2(15, -15), 5.0, Color(0.25, 1.0, 0.55))
		elif is_mine and any_auto:
			canvas.draw_string(_font, center + Vector2(10, -10), "🧭", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.32, 0.92, 1.0))
		elif is_mine and any_sleeping:
			canvas.draw_string(_font, center + Vector2(10, -10), "💤", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.74, 0.84, 1.0))
		if any_promo:
			canvas.draw_circle(center + Vector2(-15, -15), 5.5, Color(1.0, 0.85, 0.15))

	# Draw Civilians (hidden at Atlas zoom to prevent clutter)
	if not is_atlas:
		for unit: Dictionary in civilians:
			var ucell: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
			var nid: String = str(unit["nation_id"])
			var is_mine: bool = (nid == _viewer_nation_id)
			var udef: Dictionary = _ruleset.get_unit(str(unit["type_id"]))
			var center: Vector2 = _cell_center(ucell) + Vector2(15, 14)
			var ncol: Color = _cached_nation_colors.get(nid, Color.YELLOW) as Color
			canvas.draw_rect(Rect2(center - Vector2(13, 11), Vector2(26, 22)), Color(0.06, 0.08, 0.12, 0.95))
			canvas.draw_rect(Rect2(center - Vector2(11, 9), Vector2(22, 18)), ncol)
			var sym: String = str(udef.get("symbol", "CV"))
			canvas.draw_string(_font, center + Vector2(-8, 4), sym, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.05, 0.06, 0.09))
			var ch: int = int(unit.get("charges", -1))
			if ch > 0:
				canvas.draw_circle(center + Vector2(11, 9), 6.5, Color(0.08, 0.10, 0.14, 0.95))
				canvas.draw_string(_font, center + Vector2(8, 13), str(ch), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.98, 0.92, 0.45))
			var is_sleep: bool = bool(unit.get("sleeping", false))
			var is_skip: bool = bool(unit.get("skipped_turn", false))
			var has_target: bool = not (unit.get("move_target", []) as Array).is_empty()
			if is_mine and float(unit["moves_left"]) > 0.001 and not bool(unit.get("acted_this_turn", false)) and not is_sleep and not is_skip and not has_target:
				canvas.draw_circle(center + Vector2(11, -10), 4.5, Color(0.25, 1.0, 0.55))
			elif is_mine and has_target:
				canvas.draw_string(_font, center + Vector2(7, -8), "🚩", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.32, 0.92, 1.0))
			elif is_mine and is_sleep:
				canvas.draw_string(_font, center + Vector2(7, -8), "💤", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.74, 0.84, 1.0))


func _draw_selection_overlay(canvas: Node2D) -> void:
	if _state == null or _ruleset == null or terrain_layer == null or terrain_layer.tile_set == null:
		return

	var col_sel: Color = _ruleset.get_theme_color("selection", Color(1.0, 0.88, 0.25))
	var col_reach: Color = _ruleset.get_theme_color("reachable", Color(0.20, 0.85, 0.92))
	var col_atk: Color = _ruleset.get_theme_color("attackable", Color(0.95, 0.18, 0.20))
	var is_atlas: bool = (semantic_tier == "atlas")
	var is_city_zoom: bool = (semantic_tier == "city")
	var is_tactical: bool = (semantic_tier == "tactical" or is_city_zoom)

	# Worked citizen rings when a friendly city is selected in Tactical/City zoom
	if is_tactical and selected_cell.x >= 0:
		var sel_city: Dictionary = _state.get_city_at(selected_cell)
		if not sel_city.is_empty() and str(sel_city["nation_id"]) == _viewer_nation_id:
			for wc_var: Variant in sel_city.get("worked_tiles", []):
				var wc: Array = wc_var as Array
				var wcell: Vector2i = Vector2i(int(wc[0]), int(wc[1]))
				_draw_hex_outline(canvas, _cell_center(wcell), _hex_verts, Color(0.42, 0.95, 0.45, 0.92), 3.0, false)

	# Reachable, Attackable & Buyable Tile Highlights
	for cell_var: Variant in reachable_cells.keys():
		var cell: Vector2i = cell_var as Vector2i
		var center: Vector2 = _cell_center(cell)
		_draw_hex_fill(canvas, center, _hex_verts, Color(col_reach.r, col_reach.g, col_reach.b, 0.24))
		_draw_hex_outline(canvas, center, _hex_verts, Color(col_reach.r, col_reach.g, col_reach.b, 0.88), 2.5, false)

	for cell: Vector2i in attackable_cells:
		var center: Vector2 = _cell_center(cell)
		_draw_hex_fill(canvas, center, _hex_verts, Color(col_atk.r, col_atk.g, col_atk.b, 0.34))
		_draw_hex_outline(canvas, center, _hex_verts, Color(col_atk.r, col_atk.g, col_atk.b, 0.96), 4.0, false)

	var viewer_treasury: int = int((_state.nations.get(_viewer_nation_id, {}) as Dictionary).get("treasury", 0))
	for cell: Vector2i in buyable_cells:
		var center: Vector2 = _cell_center(cell)
		var tcost: int = int(buyable_costs.get(cell, 0))
		var can_buy: bool = _viewer_nation_id.is_empty() or tcost <= 0 or viewer_treasury >= tcost
		if can_buy:
			_draw_hex_fill(canvas, center, _hex_verts, Color(0.95, 0.78, 0.18, 0.28))
			_draw_hex_outline(canvas, center, _hex_verts, Color(1.0, 0.88, 0.28, 0.98), 3.8, false)
		else:
			_draw_hex_fill(canvas, center, _hex_verts, Color(0.82, 0.26, 0.22, 0.22))
			_draw_hex_outline(canvas, center, _hex_verts, Color(0.95, 0.38, 0.32, 0.92), 3.2, false)

	# Multi-turn active waypoint trail (cyan dashed path + target flag)
	if not active_waypoint_path.is_empty() and selected_cell.x >= 0:
		var prev_p: Vector2 = _cell_center(selected_cell)
		for wcell: Vector2i in active_waypoint_path:
			var next_p: Vector2 = _cell_center(wcell)
			canvas.draw_line(prev_p, next_p, Color(0.28, 0.90, 1.0, 0.88), 4.0, false)
			canvas.draw_circle(next_p, 4.5, Color(0.28, 0.90, 1.0, 0.92))
			prev_p = next_p
		var end_p: Vector2 = _cell_center(active_waypoint_path[active_waypoint_path.size() - 1])
		canvas.draw_circle(end_p, 13.0, Color(0.05, 0.10, 0.16, 0.92))
		canvas.draw_circle(end_p, 10.5, Color(0.24, 0.84, 0.96, 0.96))
		canvas.draw_string(_font, end_p + Vector2(-6, 4), "🚩", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.05, 0.08, 0.12))

	# 2-Tap Preview Path & Target Confirmation Ring
	if not preview_path.is_empty() and selected_cell.x >= 0:
		var pts: PackedVector2Array = PackedVector2Array([_cell_center(selected_cell)])
		for pcell: Vector2i in preview_path:
			pts.append(_cell_center(pcell))
		canvas.draw_polyline(pts, Color(1.0, 0.92, 0.28, 0.95), 5.0, false)
	if preview_target_cell.x >= 0 and _state.is_valid_cell(preview_target_cell):
		var pcenter: Vector2 = _cell_center(preview_target_cell)
		_draw_hex_outline(canvas, pcenter, _hex_verts, Color(1.0, 0.95, 0.35, 1.0), 6.0, false)

	# Selected hex outline
	if selected_cell.x >= 0 and _state.is_valid_cell(selected_cell):
		_draw_hex_outline(canvas, _cell_center(selected_cell), _hex_verts, col_sel, 4.5, false)

	# Selected unit golden halo (drawn on selection layer so tapping units never redraws the world!)
	if not is_atlas and not selected_unit_id.is_empty() and _state.units.has(selected_unit_id):
		var su: Dictionary = _state.units[selected_unit_id] as Dictionary
		var su_cell: Vector2i = Vector2i(int(su["x"]), int(su["y"]))
		var su_def: Dictionary = _ruleset.get_unit(str(su["type_id"]))
		var scenter: Vector2 = _cell_center(su_cell)
		if str(su_def.get("role", "combat")) == "civilian":
			scenter += Vector2(15, 14)
			canvas.draw_arc(scenter, 18.0, 0.0, TAU, 24, col_sel, 3.0, false)
		else:
			if is_city_zoom and not _state.get_city_at(su_cell).is_empty():
				scenter += Vector2(36.0, 34.0)
			canvas.draw_arc(scenter, 22.0, 0.0, TAU, 28, col_sel, 3.2, false)

	# Dynamic Tile Purchase Cost Pills
	if not buyable_cells.is_empty():
		var curr_yid: String = _ruleset.get_yield_id_for_role("currency", "gold")
		var curr_icon: String = str(_ruleset.get_yield(curr_yid).get("icon", "🪙"))
		if curr_icon.is_empty():
			curr_icon = "🪙"
		for cell: Vector2i in buyable_cells:
			var tcost: int = int(buyable_costs.get(cell, 0))
			if tcost <= 0:
				continue
			var center: Vector2 = _cell_center(cell)
			var can_buy: bool = _viewer_nation_id.is_empty() or viewer_treasury >= tcost
			var cost_txt: String = "%d%s" % [tcost, curr_icon]
			var fs: int = 16 if is_atlas else 13
			var pill_h: float = 26.0 if is_atlas else 22.0
			var pill_w: float = maxf(54.0 if is_atlas else 46.0, float(cost_txt.length()) * (10.0 if is_atlas else 8.4) + 12.0)
			var pill_rect: Rect2 = Rect2(center + Vector2(-pill_w * 0.5, -pill_h * 0.5), Vector2(pill_w, pill_h))
			canvas.draw_rect(pill_rect, Color(0.05, 0.08, 0.13, 0.94))
			canvas.draw_rect(pill_rect, Color(1.0, 0.86, 0.24, 0.98) if can_buy else Color(0.95, 0.36, 0.30, 0.96), false, 2.2)
			canvas.draw_string(_font, pill_rect.position + Vector2(6, pill_h - 6.0), cost_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.94, 0.42) if can_buy else Color(1.0, 0.54, 0.48))


func _draw_floating_texts(canvas: Node2D) -> void:
	for ft: Dictionary in _floating_texts:
		var prog: float = clampf(float(ft["age"]) / maxf(0.01, float(ft["life"])), 0.0, 1.0)
		var pos: Vector2 = (ft["pos"] as Vector2) + Vector2(-28.0, -34.0 * prog)
		var col: Color = ft["color"] as Color
		col.a = 1.0 - prog
		canvas.draw_string(_font, pos + Vector2(1, 1), str(ft["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0, 0, 0, col.a))
		canvas.draw_string(_font, pos, str(ft["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)


func _get_nation_border_color(owner_id: String, is_atlas: bool) -> Color:
	var ncolor: Color = _cached_nation_colors.get(owner_id, Color.YELLOW) as Color
	var border_col: Color = Color(ncolor.r, ncolor.g, ncolor.b, 0.96)
	if is_atlas and not _viewer_nation_id.is_empty() and owner_id != _viewer_nation_id:
		if _state.are_at_war(_viewer_nation_id, owner_id):
			return Color(0.98, 0.22, 0.22, 1.0)
		elif _state.is_vassal_of(owner_id, _viewer_nation_id):
			return Color(0.98, 0.85, 0.25, 1.0)
		elif _state.are_allied(_viewer_nation_id, owner_id):
			return Color(0.28, 0.72, 1.0, 1.0)
	return border_col


static func build_shared_border_segments(p0: Vector2, p1: Vector2, col_a: Color, col_b: Color, segments: int = 4) -> Array[Dictionary]:
	## Splits a shared border hex edge into alternating col_a / col_b segments so both bordering empires remain visible.
	var count: int = maxi(2, segments)
	var out: Array[Dictionary] = []
	for i: int in range(count):
		var t0: float = float(i) / float(count)
		var t1: float = float(i + 1) / float(count)
		out.append({
			"from": p0.lerp(p1, t0),
			"to": p0.lerp(p1, t1),
			"color": col_a if (i % 2) == 0 else col_b,
		})
	return out


func _draw_city_subhex_precinct(
	canvas: Node2D,
	center: Vector2,
	ccache: Dictionary,
	ncol: Color,
	accent: Color
) -> void:
	## Draws a 19-slot City Precinct using pre-cached vertices & slots for locked 60 FPS mobile rendering.
	_draw_hex_fill(canvas, center, _plaza_verts, Color(0.11, 0.14, 0.20, 0.94))

	if bool(ccache.get("has_walls", false)):
		_draw_hex_outline(canvas, center, _wall_verts, Color(0.76, 0.78, 0.84, 0.96), 3.2, false)
		_draw_hex_outline(canvas, center, _inner_wall_verts, Color(ncol.r, ncol.g, ncol.b, 0.72), 1.2, false)
		for v: Vector2 in _wall_verts:
			canvas.draw_circle(center + v, 3.0, Color(0.84, 0.86, 0.90, 0.98))
			canvas.draw_circle(center + v, 1.8, ncol)
	else:
		_draw_hex_outline(canvas, center, _wall_verts, Color(ncol.r, ncol.g, ncol.b, 0.80), 1.8, false)

	var slots: Array[Dictionary] = ccache.get("slots", []) as Array[Dictionary]
	for i: int in range(mini(slots.size(), _subhex_offsets.size())):
		var sc: Vector2 = center + _subhex_offsets[i]
		var slot: Dictionary = slots[i]
		var kind: String = str(slot.get("kind", "empty"))

		if kind == "building":
			var bcol: Color = slot["color"] as Color
			var is_center: bool = (i == 0)
			var is_wonder: bool = bool(slot.get("is_wonder", false))
			if is_wonder:
				_draw_hex_fill(canvas, sc, _wonder_halo_verts, Color(1.0, 0.84, 0.20, 0.30))
				_draw_hex_fill(canvas, sc, _subhex_verts, Color(0.38, 0.27, 0.06, 0.98))
				_draw_hex_outline(canvas, sc, _subhex_verts, Color(1.0, 0.90, 0.26, 1.0), 2.0, false)
			else:
				_draw_hex_fill(canvas, sc, _subhex_verts, bcol.darkened(0.45))
				_draw_hex_outline(canvas, sc, _subhex_verts, Color(1.0, 0.88, 0.28, 0.98) if is_center else bcol.lightened(0.25), 1.6 if is_center else 1.1, false)
			var icon_s: String = str(slot.get("icon", "🌟" if is_wonder else "🏛"))
			var code_s: String = str(slot.get("code", "BLD"))
			canvas.draw_string(_font, sc + Vector2(-5.2, 0.2), icon_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1.0, 0.99, 0.94))
			canvas.draw_string(_font, sc + Vector2(-7.0, 6.8), code_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(1.0, 0.95, 0.65) if is_wonder else Color(0.94, 0.97, 1.0))

		elif kind == "core":
			_draw_hex_fill(canvas, sc, _subhex_verts, accent.lightened(0.08))
			_draw_hex_outline(canvas, sc, _subhex_verts, ncol, 1.5, false)
			canvas.draw_string(_font, sc + Vector2(-5.2, 2.0), "🏛", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.98, 0.96, 0.88))

		elif kind == "constructing":
			var pct: int = int(slot.get("pct", 0))
			var is_w_build: bool = bool(slot.get("is_wonder", false))
			_draw_hex_fill(canvas, sc, _subhex_verts, Color(0.30, 0.21, 0.05, 0.96) if is_w_build else Color(0.24, 0.17, 0.06, 0.94))
			_draw_hex_outline(canvas, sc, _subhex_verts, Color(1.0, 0.86, 0.20, 1.0) if is_w_build else Color(0.98, 0.76, 0.18, 0.98), 1.8 if is_w_build else 1.4, false)
			canvas.draw_string(_font, sc + Vector2(-4.8, 0.0), "🌟" if is_w_build else "🔨", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1.0, 0.92, 0.50))
			canvas.draw_string(_font, sc + Vector2(-7.0, 6.8), "%d%%" % pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(1.0, 0.94, 0.72))

		elif kind == "housing":
			_draw_hex_fill(canvas, sc, _subhex_verts, Color(0.20, 0.22, 0.27, 0.92))
			canvas.draw_rect(Rect2(sc + Vector2(-3.6, -2.6), Vector2(3.2, 3.0)), Color(0.68, 0.46, 0.34, 0.92))
			canvas.draw_rect(Rect2(sc + Vector2(0.8, -1.6), Vector2(3.0, 3.2)), Color(0.58, 0.40, 0.32, 0.92))
			canvas.draw_rect(Rect2(sc + Vector2(-1.8, 1.4), Vector2(3.4, 2.6)), Color(0.76, 0.58, 0.40, 0.90))

		else:
			_draw_hex_fill(canvas, sc, _subhex_verts, Color(0.14, 0.17, 0.23, 0.44))


func _build_city_subhex_slots(city: Dictionary) -> Array[Dictionary]:
	## Deterministically assigns the 19 precinct sub-hexes:
	## Slot 0 = Palace (if built) or Civic Core; Slots 1..N = World Wonders first then other built Buildings;
	## Next slot = Active Building/Wonder Construction Site; Remaining slots up to Pop = Housing Quarters.
	var slots: Array[Dictionary] = []
	slots.resize(19)
	for i: int in range(19):
		slots[i] = {"kind": "empty"}

	var built_ids: Array = city.get("buildings", []) as Array
	var wonder_buildings: Array[String] = []
	var other_buildings: Array[String] = []
	var has_palace: bool = false
	for bid_v: Variant in built_ids:
		var bid: String = str(bid_v)
		if bid == "palace" and not has_palace:
			has_palace = true
		elif bool(_ruleset.get_building(bid).get("is_wonder", false)):
			wonder_buildings.append(bid)
		else:
			other_buildings.append(bid)

	if has_palace:
		var pstyle: Dictionary = _building_visual_style("palace", _ruleset.get_building("palace"))
		slots[0] = {
			"kind": "building",
			"building_id": "palace",
			"icon": str(pstyle["icon"]),
			"code": str(pstyle["code"]),
			"color": pstyle["color"],
			"is_wonder": false,
		}
	else:
		slots[0] = {"kind": "core"}

	var cursor: int = 1
	for bid: String in wonder_buildings:
		if cursor >= 19:
			break
		var bdef: Dictionary = _ruleset.get_building(bid)
		var st_info: Dictionary = _building_visual_style(bid, bdef)
		slots[cursor] = {
			"kind": "building",
			"building_id": bid,
			"icon": str(st_info["icon"]),
			"code": str(st_info["code"]),
			"color": st_info["color"],
			"is_wonder": true,
		}
		cursor += 1

	for bid: String in other_buildings:
		if cursor >= 19:
			break
		var bdef: Dictionary = _ruleset.get_building(bid)
		var st_info: Dictionary = _building_visual_style(bid, bdef)
		slots[cursor] = {
			"kind": "building",
			"building_id": bid,
			"icon": str(st_info["icon"]),
			"code": str(st_info["code"]),
			"color": st_info["color"],
			"is_wonder": false,
		}
		cursor += 1

	var cur_p: Dictionary = city.get("current_production", {}) as Dictionary
	if cursor < 19 and str(cur_p.get("item_type", "")) == "building":
		var cbid: String = str(cur_p.get("item_id", ""))
		var bcost: int = maxi(1, CommandProcessor.get_item_production_cost(_state, _ruleset, str(city["nation_id"]), "building", cbid))
		var bpct: int = clampi(int(round(float(city.get("production_stored", 0)) * 100.0 / float(bcost))), 0, 99)
		var is_wb: bool = bool(_ruleset.get_building(cbid).get("is_wonder", false))
		slots[cursor] = {
			"kind": "constructing",
			"building_id": cbid,
			"pct": bpct,
			"is_wonder": is_wb,
		}
		cursor += 1

	var pop_quarters: int = mini(19 - cursor, maxi(1, int(city.get("population", 1))))
	for _q: int in range(pop_quarters):
		if cursor >= 19:
			break
		slots[cursor] = {"kind": "housing"}
		cursor += 1

	return slots


func _building_visual_style(bid: String, bdef: Dictionary) -> Dictionary:
	var icon_s: String = str(bdef.get("icon", ""))
	var bname: String = str(bdef.get("name", bid))
	var code_s: String = bname.replace(" ", "").substr(0, 3).to_upper()
	var col: Color = Color(0.45, 0.62, 0.82)

	if bool(bdef.get("is_wonder", false)):
		return {"icon": "🌟" if icon_s.is_empty() else icon_s, "code": code_s, "color": Color(0.98, 0.82, 0.22)}

	if bid == "palace":
		return {"icon": "👑" if icon_s.is_empty() else icon_s, "code": "PAL", "color": Color(0.96, 0.78, 0.20)}
	if bid == "granary":
		return {"icon": "🌾" if icon_s.is_empty() else icon_s, "code": "GRN", "color": Color(0.32, 0.80, 0.42)}
	if bid == "monument":
		return {"icon": "🗿" if icon_s.is_empty() else icon_s, "code": "MON", "color": Color(0.76, 0.48, 0.95)}
	if bid == "library":
		return {"icon": "📚" if icon_s.is_empty() else icon_s, "code": "LIB", "color": Color(0.28, 0.78, 0.96)}
	if bid == "university":
		return {"icon": "🎓" if icon_s.is_empty() else icon_s, "code": "UNI", "color": Color(0.22, 0.68, 0.98)}
	if bid == "barracks":
		return {"icon": "⚔" if icon_s.is_empty() else icon_s, "code": "BRK", "color": Color(0.90, 0.36, 0.32)}
	if bid == "walls":
		return {"icon": "🏰" if icon_s.is_empty() else icon_s, "code": "WLL", "color": Color(0.72, 0.76, 0.84)}
	if bid == "market":
		return {"icon": "🪙" if icon_s.is_empty() else icon_s, "code": "MKT", "color": Color(0.96, 0.80, 0.24)}
	if bid == "workshop":
		return {"icon": "⚒" if icon_s.is_empty() else icon_s, "code": "WRK", "color": Color(0.96, 0.58, 0.24)}
	if bid == "amphitheater":
		return {"icon": "🎭" if icon_s.is_empty() else icon_s, "code": "AMP", "color": Color(0.84, 0.50, 0.96)}
	if bid == "aqueduct":
		return {"icon": "💧" if icon_s.is_empty() else icon_s, "code": "AQU", "color": Color(0.24, 0.78, 0.74)}
	if bid == "harbor":
		return {"icon": "⚓" if icon_s.is_empty() else icon_s, "code": "HRB", "color": Color(0.26, 0.66, 0.92)}
	if bid == "bank":
		return {"icon": "🏦" if icon_s.is_empty() else icon_s, "code": "BNK", "color": Color(0.98, 0.82, 0.20)}
	if bid == "observatory":
		return {"icon": "🔭" if icon_s.is_empty() else icon_s, "code": "OBS", "color": Color(0.38, 0.72, 0.98)}
	if bid == "grand_academy":
		return {"icon": "🏛" if icon_s.is_empty() else icon_s, "code": "ACD", "color": Color(0.22, 0.88, 0.72)}

	# Generic mod-driven fallback based on primary yield or combat abilities!
	var y: Dictionary = bdef.get("yields", {}) as Dictionary
	var best_y: String = ""
	var best_v: int = 0
	for k: Variant in y.keys():
		if int(y[k]) > best_v:
			best_v = int(y[k])
			best_y = str(k)
	if not best_y.is_empty():
		var role: String = str(_ruleset.get_yield(best_y).get("role", ""))
		if role == "growth":
			col = Color(0.32, 0.80, 0.42)
			if icon_s.is_empty():
				icon_s = "🌾"
		elif role == "production":
			col = Color(0.96, 0.58, 0.24)
			if icon_s.is_empty():
				icon_s = "⚒"
		elif role == "currency":
			col = Color(0.96, 0.80, 0.24)
			if icon_s.is_empty():
				icon_s = "🪙"
		elif role == "research":
			col = Color(0.28, 0.78, 0.96)
			if icon_s.is_empty():
				icon_s = "🔬"
		elif role == "expansion":
			col = Color(0.78, 0.50, 0.96)
			if icon_s.is_empty():
				icon_s = "🎭"
	if icon_s.is_empty():
		icon_s = "🏛"
	return {"icon": icon_s, "code": code_s, "color": col}


static func _get_city_subhex_offsets() -> PackedVector2Array:
	## 19-hex concentric axial cluster (Ring 0 + Ring 1 + Ring 2) packed inside one world hex!
	var coords: Array[Vector2i] = [
		Vector2i(0, 0),
		Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1),
		Vector2i(2, 0), Vector2i(1, 1), Vector2i(0, 2), Vector2i(-1, 2), Vector2i(-2, 2), Vector2i(-2, 1),
		Vector2i(-2, 0), Vector2i(-1, -1), Vector2i(0, -2), Vector2i(1, -2), Vector2i(2, -2), Vector2i(2, -1),
	]
	var out: PackedVector2Array = PackedVector2Array()
	var row_h: float = SUB_HEX_PITCH * 0.8660254
	for qr: Vector2i in coords:
		var px: float = SUB_HEX_PITCH * (float(qr.x) + float(qr.y) * 0.5)
		var py: float = row_h * float(qr.y)
		out.append(Vector2(px, py))
	return out


static func _local_subhex_vertices(radius: float) -> PackedVector2Array:
	var hw: float = radius * 0.8660254
	var qh: float = radius * 0.5
	return PackedVector2Array([
		Vector2(0.0, -radius),
		Vector2(hw, -qh),
		Vector2(hw, qh),
		Vector2(0.0, radius),
		Vector2(-hw, qh),
		Vector2(-hw, -qh),
	])


static func _scale_verts(verts: PackedVector2Array, factor: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(verts.size())
	for i: int in range(verts.size()):
		out[i] = verts[i] * factor
	return out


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


static func _draw_hex_outline(canvas: Node2D, center: Vector2, verts: PackedVector2Array, color: Color, width: float, antialiased: bool = true) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(verts.size() + 1)
	for i: int in range(verts.size()):
		pts[i] = center + verts[i]
	pts[verts.size()] = center + verts[0]
	canvas.draw_polyline(pts, color, width, antialiased)


class _MapOverlayDrawer extends Node2D:
	var _owner_view: HexMapView

	func _init(owner_view: HexMapView) -> void:
		_owner_view = owner_view

	func _draw() -> void:
		if _owner_view != null:
			_owner_view._draw_overlay(self)


class _SelectionOverlayDrawer extends Node2D:
	var _owner_view: HexMapView

	func _init(owner_view: HexMapView) -> void:
		_owner_view = owner_view

	func _draw() -> void:
		if _owner_view != null:
			_owner_view._draw_selection_overlay(self)


class _FloatingTextDrawer extends Node2D:
	var _owner_view: HexMapView

	func _init(owner_view: HexMapView) -> void:
		_owner_view = owner_view

	func _draw() -> void:
		if _owner_view != null:
			_owner_view._draw_floating_texts(self)
