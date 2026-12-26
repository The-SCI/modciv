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

const BIOME_PRECEDENCE: Dictionary = {
	"ocean": 0,
	"coast": 1,
	"desert": 2,
	"plains": 3,
	"grassland": 4,
	"tundra": 5,
	"hills": 6,
	"mountain": 7,
}

var terrain_layer: TileMapLayer
var transition_node: Node2D
var feature_layer: TileMapLayer
var fog_layer: TileMapLayer
var overlay_node: Node2D
var lens_overlay_node: Node2D
var city_sprites_layer: Node2D
var city_banners_node: Node2D
var unit_sprites_layer: Node2D
var unit_vfx_node: Node2D
var selection_node: Node2D
var floating_node: Node2D

var active_lens: String = "normal" # "normal" | "resources" | "threat" | "trade" | "stability"
var lens_redraw_requests: int = 0
var _lens_dirty: bool = false

var _ruleset: Ruleset
var _state: GameState
var _viewer_nation_id: String = ""
var _unit_sprites: UnitSpriteLibrary = UnitSpriteLibrary.new()
var _structure_sprites: StructureSpriteLibrary = StructureSpriteLibrary.new()
var _icons: IconLibrary = IconLibrary.new()

var _terrain_coords: Dictionary = {}
var _feature_coords: Dictionary = {}
var _fog_unexplored: Vector2i = Vector2i(0, 0)
var _fog_explored: Vector2i = Vector2i(1, 0)
var _terrain_hd_active: bool = false
var _river_channel_tex: Texture2D = null
var _river_bank_tex: Texture2D = null
var _road_segment_tex: Texture2D = null
var _road_hub_tex: Texture2D = null
var _road_bridge_tex: Texture2D = null
var _edge_skirt_tex: Dictionary = {} # key ("edge_grassland", "edge_shore_foam", "edge_shelf", ...) -> Texture2D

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
var map_grid_mode: String = "subtle" # "off" | "subtle" | "crisp"
var reduce_motion: bool = false
var overlay_redraw_requests: int = 0
var transition_redraw_requests: int = 0
var last_transition_edge_count: int = 0
var last_transition_rebuild_usec: int = 0
var _cached_transition_edges: Array[Dictionary] = []
var _cached_river_banks: Array[Dictionary] = []

var _floating_texts: Array[Dictionary] = []
var _font: Font

# Pooled hand-inked city sprites (6 population/capital tiers with team-color banners!)
var _city_sprite_pool: Array[Sprite2D] = []
var _city_wrap_clone_pool: Array[Sprite2D] = []
var _active_city_visuals: Array[Dictionary] = []

# Pooled hand-inked unit sprites & live animation state (East/West Idle & Fighting!)
var _sprite_pool: Array[Sprite2D] = []
var _unit_wrap_clone_pool: Array[Sprite2D] = []
var _active_unit_visuals: Array[Dictionary] = [] # [{unit_id, type_id, nation_id, base_pos, base_scale, phase, is_naval, sprite, ...}]
var _unit_facings: Dictionary = {} # unit_id -> bool (true = facing West, false = facing East)
var _unit_attack_anims: Dictionary = {} # unit_id -> anim dict
var _unit_move_anims: Dictionary = {} # unit_id -> anim dict
var _projectiles: Array[Dictionary] = []
var _impact_bursts: Array[Dictionary] = []
var _celebration_bursts: Array[Dictionary] = []
var _hero_vfx_bursts: Array[Dictionary] = []
var _anim_clock: float = 0.0
var _ambient_vfx_accum: float = 0.0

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
var _wrap_origin: Vector2 = Vector2.ZERO
var _wrap_period: Vector2 = Vector2.ZERO
var _wrap_offsets: Array[Vector2] = [Vector2.ZERO]
var _wrap_tile_shifts: Array[Vector2i] = [Vector2i.ZERO]
var _cached_centers: PackedVector2Array = PackedVector2Array()
var _cached_nation_colors: Dictionary = {}
var _cached_nation_accents: Dictionary = {}
var _cached_nation_emblems: Dictionary = {}
var _cached_tile_yields: Dictionary = {} # Vector2i -> String
var _cached_cities: Dictionary = {} # city_id -> Dictionary
var _cached_water_cells: Array[Dictionary] = [] # [{pos: Vector2, phase: float, is_coast: bool}]
var _cached_raider_cells: Array[Vector2] = []
var _cached_trade_segments: Array[Dictionary] = [] # [{a: Vector2, b: Vector2, is_intl: bool, phase: float}]


func _ready() -> void:
	_ensure_layers()


func set_reduce_motion(enabled: bool) -> void:
	reduce_motion = enabled
	_request_unit_vfx_redraw()


func spawn_celebration_burst(cell: Vector2i, color: Color = Color(1.0, 0.86, 0.28), big: bool = false) -> void:
	if _state == null or not _state.is_valid_cell(cell):
		return
	var pos: Vector2 = _cell_center(cell) + Vector2(0.0, -10.0)
	_celebration_bursts.append({
		"pos": pos,
		"color": color,
		"age": 0.0,
		"dur": 1.15 if big else 0.78,
		"big": big,
	})
	_request_unit_vfx_redraw()


func spawn_hero_vfx(cell: Vector2i, vfx_kind: String, label: String = "") -> void:
	## Spawns bespoke special-effect map bursts exclusively for Great Hero active powers!
	if _state == null or not _state.is_valid_cell(cell):
		return
	var pos: Vector2 = _cell_center(cell) + Vector2(0.0, -8.0)
	var col: Color = Color(1.0, 0.84, 0.22)
	match vfx_kind:
		"ember_blast":
			col = Color(1.0, 0.42, 0.14)
		"gold_pillar":
			col = Color(1.0, 0.88, 0.34)
		"coin_burst":
			col = Color(0.98, 0.80, 0.18)
		"arcane_starlight":
			col = Color(0.68, 0.56, 1.0)
		"tidal_ring":
			col = Color(0.24, 0.84, 1.0)
		_:
			col = Color(1.0, 0.82, 0.20)
	_hero_vfx_bursts.append({
		"pos": pos,
		"kind": vfx_kind,
		"color": col,
		"age": 0.0,
		"dur": 1.45,
	})
	if not label.is_empty():
		spawn_floating_text(cell, "★ " + label, col.lightened(0.18))
	_request_unit_vfx_redraw()


func spawn_support_volley(from_cell: Vector2i, to_cell: Vector2i, unit_type_id: String, nation_id: String = "") -> void:
	## Fires an extra supporting ranged/siege projectile during a Combined Arms army assault!
	if _state == null or not _state.is_valid_cell(from_cell) or not _state.is_valid_cell(to_cell):
		return
	var from_p: Vector2 = _cell_center(from_cell) + Vector2(0.0, -24.0)
	var to_p: Vector2 = _shortest_wrapped_pos(_cell_center(from_cell), _cell_center(to_cell)) + Vector2(0.0, -18.0)
	var tid: String = unit_type_id.to_lower()
	var style: String = "arrow"
	var pcol: Color = Color(1.0, 0.90, 0.56)
	if tid.find("cannon") >= 0 or tid.find("mortar") >= 0:
		style = "cannonball"
		pcol = Color(0.95, 0.70, 0.30)
	elif tid.find("catapult") >= 0 or tid.find("trebuchet") >= 0:
		style = "boulder"
		pcol = Color(0.76, 0.72, 0.64)
	elif tid.find("dromon") >= 0:
		style = "greek_fire"
		pcol = Color(1.0, 0.45, 0.12)
	elif tid.find("rail") >= 0 or tid.find("dreadnought") >= 0:
		style = "railgun"
		pcol = Color(0.35, 0.92, 1.0)
	elif tid.find("crossbow") >= 0:
		style = "bolt"
		pcol = Color(0.96, 0.94, 0.84)
	var ncol: Color = _cached_nation_colors.get(nation_id, pcol) as Color
	_projectiles.append({
		"from": from_p,
		"to": to_p,
		"age": 0.0,
		"dur": 0.36,
		"style": style,
		"color": pcol if style != "railgun" else ncol,
	})
	_impact_bursts.append({
		"pos": to_p,
		"age": -0.30,
		"dur": 0.28,
		"color": pcol,
	})
	_request_unit_vfx_redraw()


func _process(delta: float) -> void:
	_anim_clock += delta
	if not _floating_texts.is_empty():
		var keep: Array[Dictionary] = []
		for item: Dictionary in _floating_texts:
			item["age"] = float(item["age"]) + delta
			if float(item["age"]) < float(item["life"]):
				keep.append(item)
		_floating_texts = keep
		if floating_node != null:
			floating_node.queue_redraw()
	if not _celebration_bursts.is_empty():
		var ckeep: Array[Dictionary] = []
		for cb: Dictionary in _celebration_bursts:
			cb["age"] = float(cb["age"]) + delta
			if float(cb["age"]) < float(cb["dur"]):
				ckeep.append(cb)
		_celebration_bursts = ckeep
		_request_unit_vfx_redraw()
	if not _hero_vfx_bursts.is_empty():
		var hkeep: Array[Dictionary] = []
		for hb: Dictionary in _hero_vfx_bursts:
			hb["age"] = float(hb["age"]) + delta
			if float(hb["age"]) < float(hb["dur"]):
				hkeep.append(hb)
		_hero_vfx_bursts = hkeep
		_request_unit_vfx_redraw()
	_step_unit_animations(delta)
	if not reduce_motion and _state != null and DisplayServer.get_name() != "headless":
		var has_hero_vis: bool = false
		for vis_chk: Dictionary in _active_unit_visuals:
			if bool(vis_chk.get("is_hero", false)):
				has_hero_vis = true
				break
		var has_living: bool = has_hero_vis or (not _state.natural_wonders.is_empty()) or (not _cached_trade_segments.is_empty()) or (not _cached_raider_cells.is_empty()) or (semantic_tier != "atlas" and not _cached_water_cells.is_empty())
		if has_living:
			_ambient_vfx_accum += delta
			if _ambient_vfx_accum >= 0.05: # ~20fps calm ambient shimmer & caravan glide, 0 world redraws!
				_ambient_vfx_accum = 0.0
				_request_unit_vfx_redraw()


func _request_overlay_redraw() -> void:
	overlay_redraw_requests += 1
	if overlay_node != null:
		overlay_node.queue_redraw()
	if active_lens != "normal":
		mark_lens_dirty()


func set_map_lens(lens_id: String) -> void:
	var norm: String = lens_id if (lens_id in ["normal", "resources", "threat", "trade", "stability"]) else "normal"
	if norm == active_lens and not _lens_dirty:
		return
	active_lens = norm
	mark_lens_dirty()


func get_map_lens() -> String:
	return active_lens


func mark_lens_dirty() -> void:
	_lens_dirty = true
	lens_redraw_requests += 1
	if lens_overlay_node != null:
		lens_overlay_node.visible = (active_lens != "normal")
		lens_overlay_node.queue_redraw()


func _request_selection_redraw() -> void:
	if selection_node != null:
		selection_node.queue_redraw()


func _request_unit_vfx_redraw() -> void:
	if city_banners_node != null:
		city_banners_node.queue_redraw()
	if unit_vfx_node != null:
		unit_vfx_node.queue_redraw()


func set_semantic_zoom(zoom_val: float, tier: String) -> void:
	current_zoom = zoom_val
	if tier == semantic_tier:
		return
	semantic_tier = tier
	_rebuild_city_visuals()
	_rebuild_unit_visuals()
	_request_transition_redraw()
	_request_overlay_redraw()
	_request_selection_redraw()


func set_yield_overlay(enabled: bool) -> void:
	if show_yield_overlay == enabled:
		return
	show_yield_overlay = enabled
	_request_overlay_redraw()


func get_unit_sprite_library() -> UnitSpriteLibrary:
	return _unit_sprites


func get_structure_sprite_library() -> StructureSpriteLibrary:
	return _structure_sprites


func get_active_city_visuals() -> Array[Dictionary]:
	return _active_city_visuals


func get_unit_facing_west(unit_id: String) -> bool:
	return bool(_unit_facings.get(unit_id, false))


func set_unit_facing_west(unit_id: String, facing_west: bool) -> void:
	_unit_facings[unit_id] = facing_west


func play_unit_move_animation(unit_id: String, from_cell: Vector2i, to_cell: Vector2i) -> void:
	if terrain_layer == null or terrain_layer.tile_set == null:
		return
	var to_p: Vector2 = _cell_center(to_cell)
	var from_p: Vector2 = _shortest_wrapped_pos(to_p, _cell_center(from_cell))
	var dx: float = to_p.x - from_p.x
	if dx < -1.0:
		_unit_facings[unit_id] = true
	elif dx > 1.0:
		_unit_facings[unit_id] = false
	_unit_move_anims[unit_id] = {
		"age": 0.0,
		"dur": 0.24,
		"from_pos": from_p,
		"to_pos": to_p,
	}
	_request_unit_vfx_redraw()


func play_unit_attack_animation(
	attacker_id: String,
	from_cell: Vector2i,
	target_cell: Vector2i,
	defender_id: String = "",
	is_ranged: bool = false,
	attacker_type: String = "",
	attacker_nid: String = "",
	counter_attacked: bool = false
) -> void:
	if terrain_layer == null or terrain_layer.tile_set == null:
		return
	var from_p: Vector2 = _cell_center(from_cell)
	var adj_target: Vector2 = _shortest_wrapped_pos(from_p, _cell_center(target_cell))
	var dx: float = adj_target.x - from_p.x
	var atk_west: bool = dx < -0.5 if absf(dx) > 0.5 else get_unit_facing_west(attacker_id)
	_unit_facings[attacker_id] = atk_west
	if not defender_id.is_empty():
		_unit_facings[defender_id] = not atk_west

	var resolved_type: String = attacker_type
	var resolved_nid: String = attacker_nid
	if _state != null and _state.units.has(attacker_id):
		var au: Dictionary = _state.units[attacker_id] as Dictionary
		if resolved_type.is_empty():
			resolved_type = str(au["type_id"])
		if resolved_nid.is_empty():
			resolved_nid = str(au["nation_id"])

	_unit_attack_anims[attacker_id] = {
		"age": 0.0,
		"delay": 0.0,
		"dur": 1.05,
		"from_pos": from_p,
		"target_pos": adj_target,
		"is_ranged": is_ranged,
		"facing_west": atk_west,
		"type_id": resolved_type,
		"nation_id": resolved_nid,
	}

	if counter_attacked and not defender_id.is_empty():
		var def_type: String = ""
		var def_nid: String = ""
		if _state != null and _state.units.has(defender_id):
			var du: Dictionary = _state.units[defender_id] as Dictionary
			def_type = str(du["type_id"])
			def_nid = str(du["nation_id"])
		_unit_attack_anims[defender_id] = {
			"age": 0.0,
			"delay": 0.36,
			"dur": 0.90,
			"from_pos": adj_target,
			"target_pos": from_p,
			"is_ranged": false,
			"facing_west": not atk_west,
			"type_id": def_type,
			"nation_id": def_nid,
		}

	var pstyle: String = _infer_projectile_style(resolved_type, is_ranged)
	if is_ranged or pstyle == "greek_fire" or pstyle == "railgun" or pstyle == "plasma" or pstyle == "laser":
		var pcol: Color = _projectile_color(pstyle)
		_projectiles.append({
			"from": from_p + Vector2(0, -20),
			"to": adj_target + Vector2(0, -14),
			"age": 0.0,
			"dur": 0.68,
			"style": pstyle,
			"color": pcol,
		})
		_impact_bursts.append({
			"pos": adj_target + Vector2(0, -14),
			"age": -0.62,
			"dur": 0.48,
			"color": pcol,
			"style": pstyle,
		})
	else:
		_impact_bursts.append({
			"pos": from_p.lerp(adj_target, 0.72) + Vector2(0, -14),
			"age": -0.34,
			"dur": 0.48,
			"color": Color(1.0, 0.92, 0.60),
			"style": "clash",
		})
	_request_unit_vfx_redraw()


func play_unit_action_animation(unit_id: String, cell: Vector2i, unit_type: String = "", nation_id: String = "") -> void:
	## Plays Builder pickaxe / Settler banner action pose cleanly at cell.
	if terrain_layer == null or terrain_layer.tile_set == null:
		return
	var p: Vector2 = _cell_center(cell)
	_unit_attack_anims[unit_id] = {
		"age": 0.0,
		"delay": 0.0,
		"dur": 0.85,
		"from_pos": p,
		"target_pos": p + Vector2(-16.0 if get_unit_facing_west(unit_id) else 16.0, 0.0),
		"is_ranged": true,
		"facing_west": get_unit_facing_west(unit_id),
		"type_id": unit_type,
		"nation_id": nation_id,
	}
	_impact_bursts.append({
		"pos": p + Vector2(0, -12),
		"age": -0.16,
		"dur": 0.44,
		"color": Color(1.0, 0.88, 0.34),
		"style": "spark",
	})
	_request_unit_vfx_redraw()


func spawn_floating_text(
	cell: Vector2i,
	text: String,
	color: Color = Color(1.0, 0.92, 0.4),
	delay: float = 0.0,
	y_offset: float = 0.0
) -> void:
	if terrain_layer == null or terrain_layer.tile_set == null:
		return
	var base_center: Vector2 = _cell_center(cell)
	var same_cell_count: int = 0
	for ft: Dictionary in _floating_texts:
		if ft.get("cell", Vector2i(-99, -99)) == cell and float(ft.get("age", 1.0)) < 0.35:
			same_cell_count += 1
	var eff_delay: float = delay if delay > 0.0 else float(same_cell_count) * 0.22
	var eff_y_off: float = y_offset if absf(y_offset) > 0.01 else -float(same_cell_count) * 16.0
	_floating_texts.append({
		"cell": cell,
		"pos": base_center + Vector2(0.0, -24.0 + eff_y_off),
		"text": text,
		"color": color,
		"age": -eff_delay,
		"life": 1.45,
	})
	if floating_node != null:
		floating_node.queue_redraw()


func set_map_grid_mode(mode: String) -> void:
	var norm: String = mode.strip_edges().to_lower()
	if norm != "off" and norm != "subtle" and norm != "crisp":
		norm = "subtle"
	if norm == map_grid_mode:
		return
	map_grid_mode = norm
	_request_transition_redraw()


func _request_transition_redraw() -> void:
	transition_redraw_requests += 1
	if transition_node != null:
		transition_node.queue_redraw()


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
		terrain_layer.z_index = 0
		add_child(terrain_layer)
	if transition_node == null:
		transition_node = _TransitionDrawer.new(self)
		transition_node.name = "TransitionLayer"
		transition_node.z_index = 1
		add_child(transition_node)
	if feature_layer == null:
		feature_layer = TileMapLayer.new()
		feature_layer.name = "FeatureLayer"
		feature_layer.z_index = 2
		add_child(feature_layer)
	if fog_layer == null:
		fog_layer = TileMapLayer.new()
		fog_layer.name = "FogLayer"
		fog_layer.z_index = 3
		add_child(fog_layer)
	if overlay_node == null:
		overlay_node = _MapOverlayDrawer.new(self)
		overlay_node.name = "OverlayLayer"
		overlay_node.z_index = 4
		overlay_node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(overlay_node)
	if lens_overlay_node == null:
		lens_overlay_node = _LensOverlayDrawer.new(self)
		lens_overlay_node.name = "LensOverlay"
		lens_overlay_node.z_index = 5
		lens_overlay_node.visible = (active_lens != "normal")
		add_child(lens_overlay_node)
	if city_sprites_layer == null:
		city_sprites_layer = Node2D.new()
		city_sprites_layer.name = "CitySpritesLayer"
		city_sprites_layer.z_index = 6
		city_sprites_layer.y_sort_enabled = true
		city_sprites_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(city_sprites_layer)
	if city_banners_node == null:
		city_banners_node = _CityBannersDrawer.new(self)
		city_banners_node.name = "CityBannersLayer"
		city_banners_node.z_index = 7
		add_child(city_banners_node)
	if selection_node == null:
		selection_node = _SelectionOverlayDrawer.new(self)
		selection_node.name = "SelectionLayer"
		selection_node.z_index = 8
		add_child(selection_node)
	if unit_sprites_layer == null:
		unit_sprites_layer = Node2D.new()
		unit_sprites_layer.name = "UnitSpritesLayer"
		unit_sprites_layer.z_index = 20
		unit_sprites_layer.y_sort_enabled = true
		add_child(unit_sprites_layer)
	if unit_vfx_node == null:
		unit_vfx_node = _UnitVfxDrawer.new(self)
		unit_vfx_node.name = "UnitVfxLayer"
		unit_vfx_node.z_index = 26
		add_child(unit_vfx_node)
	if floating_node == null:
		floating_node = _FloatingTextDrawer.new(self)
		floating_node.name = "FloatingTextLayer"
		floating_node.z_index = 30
		add_child(floating_node)


func initialize_ruleset(ruleset: Ruleset) -> void:
	_ensure_layers()
	_ruleset = ruleset
	_font = UITheme.get_semibold_font(ruleset)
	if _font == null:
		_font = ThemeDB.fallback_font
	_unit_sprites.initialize(ruleset)
	_structure_sprites.initialize(ruleset)
	_icons.initialize(ruleset)
	var t_data: Dictionary = HexTilesetBuilder.build_terrain_tileset(ruleset)
	terrain_layer.tile_set = t_data["tileset"] as TileSet
	terrain_layer.scale = t_data.get("tile_scale", Vector2.ONE) as Vector2
	terrain_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_terrain_coords = t_data["atlas_coords"] as Dictionary
	_terrain_hd_active = bool(t_data.get("hd", false))

	var f_data: Dictionary = HexTilesetBuilder.build_feature_tileset(ruleset)
	feature_layer.tile_set = f_data["tileset"] as TileSet
	feature_layer.scale = f_data.get("tile_scale", Vector2.ONE) as Vector2
	feature_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_feature_coords = f_data["atlas_coords"] as Dictionary

	var ov_tex: Dictionary = HexTilesetBuilder.load_map_overlay_textures(ruleset)
	_river_channel_tex = ov_tex.get("river_channel", null) as Texture2D
	_river_bank_tex = ov_tex.get("river_bank", null) as Texture2D
	_road_segment_tex = ov_tex.get("road_segment", null) as Texture2D
	_road_hub_tex = ov_tex.get("road_hub", null) as Texture2D
	_road_bridge_tex = ov_tex.get("road_bridge", null) as Texture2D
	_edge_skirt_tex.clear()
	for k_v: Variant in ov_tex.keys():
		var k: String = str(k_v)
		if k.begins_with("edge_"):
			_edge_skirt_tex[k] = ov_tex[k]

	var fog_data: Dictionary = HexTilesetBuilder.build_fog_tileset(ruleset)
	fog_layer.tile_set = fog_data["tileset"] as TileSet
	_fog_unexplored = fog_data["unexplored"] as Vector2i
	_fog_explored = fog_data["explored"] as Vector2i


static func select_biome_variant_index(cell: Vector2i, map_seed: int) -> int:
	## Render-only deterministic spatial hash (never touches simulation RNG!):
	## weighted 50% v0, 25% v1, 25% v2 so open landscapes stay serene while landmarks scatter organically.
	var h: int = int(((cell.x * 73856093) ^ (cell.y * 19349663) ^ (map_seed * 83492791)) & 0x7FFFFFFF)
	h = int(((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF)
	h = int((h ^ (h >> 16)) & 0x7FFFFFFF)
	var bucket: int = h % 100
	if bucket < 50:
		return 0
	if bucket < 75:
		return 1
	return 2


func _resolve_terrain_variant_key(
	tid: String,
	has_river: bool,
	has_road: bool,
	cell: Vector2i = Vector2i(-1, -1),
	map_seed: int = 0
) -> String:
	# Honor optional mod-supplied _river / _road combo overrides first for 100% backward compatibility
	if has_river and has_road:
		var rr: String = tid + "_river_road"
		if _terrain_coords.has(rr):
			return rr
	if has_road:
		var rd: String = tid + "_road"
		if _terrain_coords.has(rd):
			return rd
	if has_river:
		var rv: String = tid + "_river"
		if _terrain_coords.has(rv):
			return rv
	# Seamless 3-variant biome resolution (v0 = tid, v1 = tid_v1, v2 = tid_v2)
	if cell.x >= 0:
		var vi: int = select_biome_variant_index(cell, map_seed)
		if vi == 1:
			var k1: String = tid + "_v1"
			if _terrain_coords.has(k1):
				return k1
		elif vi == 2:
			var k2: String = tid + "_v2"
			if _terrain_coords.has(k2):
				return k2
	return tid


func get_active_terrain_variant_key(cell: Vector2i) -> String:
	if _state == null or not _state.is_valid_cell(cell):
		return ""
	var tile: Dictionary = _state.get_tile(cell)
	return _resolve_terrain_variant_key(
		str(tile.get("terrain", "")),
		int(tile.get("river_edges", 0)) != 0,
		bool(tile.get("has_road", false)),
		cell,
		int(_state.rng_seed)
	)


func _rebuild_transition_cache() -> void:
	## Pre-computes all fog-safe cross-biome precedence skirts & directional river banks once per state sync.
	var t0_us: int = Time.get_ticks_usec()
	_cached_transition_edges.clear()
	_cached_river_banks.clear()
	if _state == null or _ruleset == null or (not _terrain_hd_active and _edge_skirt_tex.is_empty() and _river_bank_tex == null):
		last_transition_edge_count = 0
		last_transition_rebuild_usec = Time.get_ticks_usec() - t0_us
		return

	var has_skirts: bool = not _edge_skirt_tex.is_empty()
	var has_rbank: bool = _river_bank_tex != null
	for y: int in range(_cached_height):
		var offsets: Array[Vector2i] = HexMath.ODD_ROW_NEIGHBORS if (y & 1) == 1 else HexMath.EVEN_ROW_NEIGHBORS
		for x: int in range(_cached_width):
			var cell: Vector2i = Vector2i(x, y)
			var tile: Dictionary = _state.get_tile(cell)
			var explored: bool = _viewer_nation_id.is_empty() or (tile["explored_by"] as Array).has(_viewer_nation_id)
			if not explored:
				continue
			var tid: String = str(tile["terrain"])
			var center: Vector2 = _cell_center(cell)
			var prec_a: int = int(BIOME_PRECEDENCE.get(tid, 3))
			var is_water_a: bool = (tid == "ocean" or tid == "coast")

			# Directional River-Bank Floodplains (hugs ONLY edges with a river bit set on land hexes!)
			if has_rbank and not is_water_a:
				var rmask: int = int(tile.get("river_edges", 0))
				if rmask != 0:
					for dir_i: int in range(6):
						if (rmask & (1 << dir_i)) == 0:
							continue
						var ep_r: Vector2i = EDGE_PAIRS[dir_i]
						var p0_r: Vector2 = center + _hex_verts[ep_r.x]
						var p1_r: Vector2 = center + _hex_verts[ep_r.y]
						_cached_river_banks.append({
							"p0": p0_r,
							"p1": p1_r,
							"center": center,
							"terrain": tid,
						})

			# Cross-Biome Precedence Skirts (strictly fog-safe: BOTH tiles must be explored!)
			if has_skirts:
				for dir_i: int in range(6):
					var ncell: Vector2i = HexMath.wrap_cell(cell + offsets[dir_i], _state.map_width, _state.map_height, _state.wrap_x, _state.wrap_y)
					if ncell.x < 0:
						continue
					var ntile: Dictionary = _state.get_tile(ncell)
					var nb_exp: bool = _viewer_nation_id.is_empty() or (ntile["explored_by"] as Array).has(_viewer_nation_id)
					if not nb_exp:
						continue
					var ntid: String = str(ntile["terrain"])
					if ntid == tid:
						continue
					var prec_b: int = int(BIOME_PRECEDENCE.get(ntid, 3))
					if prec_a <= prec_b:
						continue
					var sk_tex: Texture2D = null
					var is_water_b: bool = (ntid == "ocean" or ntid == "coast")
					if not is_water_a and is_water_b:
						sk_tex = _edge_skirt_tex.get("edge_shore_foam", null) as Texture2D
					elif tid == "coast" and ntid == "ocean":
						sk_tex = _edge_skirt_tex.get("edge_shelf", null) as Texture2D
					else:
						sk_tex = _edge_skirt_tex.get("edge_" + tid, null) as Texture2D
					if sk_tex == null:
						continue
					var ep: Vector2i = EDGE_PAIRS[dir_i]
					_cached_transition_edges.append({
						"p0": center + _hex_verts[ep.x],
						"p1": center + _hex_verts[ep.y],
						"center": center,
						"tex": sk_tex,
					})

	last_transition_edge_count = _cached_transition_edges.size()
	last_transition_rebuild_usec = Time.get_ticks_usec() - t0_us


func _draw_transitions(canvas: Node2D) -> void:
	if _state == null or _ruleset == null or terrain_layer == null or terrain_layer.tile_set == null:
		return
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var is_atlas: bool = (semantic_tier == "atlas")

	# 1. Cross-Biome Precedence Transition Skirts (outward from higher biome into lower neighbor!)
	for edge: Dictionary in _cached_transition_edges:
		var tex: Texture2D = edge["tex"] as Texture2D
		_draw_oriented_edge_skirt(
			canvas, tex,
			edge["p0"] as Vector2,
			edge["p1"] as Vector2,
			edge["center"] as Vector2,
			true,
			24.0
		)

	# 2. Directional River-Bank Floodplains (inward from river edge into land hex, hidden at Atlas zoom)
	if not is_atlas and _river_bank_tex != null:
		for rb: Dictionary in _cached_river_banks:
			var is_des: bool = str(rb.get("terrain", "")) == "desert"
			_draw_oriented_edge_skirt(
				canvas, _river_bank_tex,
				rb["p0"] as Vector2,
				rb["p1"] as Vector2,
				rb["center"] as Vector2,
				false,
				22.0 if is_des else 17.0,
				Color(1.0, 1.0, 1.0, 0.96 if is_des else 0.72)
			)

	# 3. Optional Subtle/Crisp Map Hex Grid Overlay (Settings: Off / Subtle / Crisp)
	if map_grid_mode != "off" and not is_atlas:
		var g_col: Color = Color(0.14, 0.11, 0.08, 0.09) if map_grid_mode == "subtle" else Color(0.12, 0.10, 0.08, 0.30)
		var g_w: float = 1.0 if map_grid_mode == "subtle" else 1.5
		for y: int in range(_cached_height):
			for x: int in range(_cached_width):
				var cell: Vector2i = Vector2i(x, y)
				var tile: Dictionary = _state.get_tile(cell)
				var explored: bool = _viewer_nation_id.is_empty() or (tile["explored_by"] as Array).has(_viewer_nation_id)
				if not explored:
					continue
				_draw_hex_outline(canvas, _cell_center(cell), _hex_verts, g_col, g_w, false)


func is_wrap_y_active() -> bool:
	return _state != null and _state.wrap_y and _cached_height >= 2 and (_cached_height & 1) == 0


func get_wrap_period() -> Vector2:
	return _wrap_period


func get_wrap_origin() -> Vector2:
	return _wrap_origin


func get_wrap_draw_offsets() -> Array[Vector2]:
	return _wrap_offsets


func _rebuild_wrap_metrics() -> void:
	_wrap_offsets = [Vector2.ZERO]
	_wrap_tile_shifts = [Vector2i.ZERO]
	if _state == null or terrain_layer == null or _cached_width <= 0 or _cached_height <= 0:
		_wrap_origin = Vector2.ZERO
		_wrap_period = Vector2.ZERO
		return
	var ts: Vector2 = terrain_layer.scale
	var p0: Vector2 = terrain_layer.map_to_local(Vector2i(0, 0)) * ts
	var px: float = (terrain_layer.map_to_local(Vector2i(_cached_width, 0)) * ts - p0).x
	var py: float = (terrain_layer.map_to_local(Vector2i(0, _cached_height)) * ts - p0).y
	_wrap_origin = p0 - Vector2(HexTilesetBuilder.TILE_SIZE) * 0.5
	_wrap_period = Vector2(maxf(1.0, px), maxf(1.0, py))
	var wx: bool = _state.wrap_x
	var wy: bool = is_wrap_y_active()
	if not wx and not wy:
		return
	var dx_lo: int = -1 if wx else 0
	var dx_hi: int = 2 if wx else 1
	var dy_lo: int = -1 if wy else 0
	var dy_hi: int = 2 if wy else 1
	_wrap_offsets.clear()
	_wrap_tile_shifts.clear()
	_wrap_offsets.append(Vector2.ZERO)
	_wrap_tile_shifts.append(Vector2i.ZERO)
	for dy: int in range(dy_lo, dy_hi):
		for dx: int in range(dx_lo, dx_hi):
			if dx == 0 and dy == 0:
				continue
			_wrap_offsets.append(Vector2(float(dx) * _wrap_period.x, float(dy) * _wrap_period.y))
			_wrap_tile_shifts.append(Vector2i(dx * _cached_width, dy * _cached_height))


func _shortest_wrapped_pos(from_p: Vector2, to_p: Vector2) -> Vector2:
	var d: Vector2 = to_p - from_p
	if _state != null and _state.wrap_x and _wrap_period.x > 1.0:
		if d.x > _wrap_period.x * 0.5:
			d.x -= _wrap_period.x
		elif d.x < -_wrap_period.x * 0.5:
			d.x += _wrap_period.x
	if is_wrap_y_active() and _wrap_period.y > 1.0:
		if d.y > _wrap_period.y * 0.5:
			d.y -= _wrap_period.y
		elif d.y < -_wrap_period.y * 0.5:
			d.y += _wrap_period.y
	return from_p + d


func sync_state(state: GameState, viewer_nation_id: String) -> void:
	_ensure_layers()
	_state = state
	_viewer_nation_id = viewer_nation_id
	if _state == null or _ruleset == null:
		return

	terrain_layer.clear()
	feature_layer.clear()
	fog_layer.clear()

	# Pre-cache nation colors, accents & short heraldry emblems
	_cached_nation_colors.clear()
	_cached_nation_accents.clear()
	_cached_nation_emblems.clear()
	for nid_v: Variant in _state.nations.keys():
		var nid: String = str(nid_v)
		var nd: Dictionary = _state.nations[nid] as Dictionary
		_cached_nation_colors[nid] = Color.from_string(str(nd.get("color", "#eab308")), Color.YELLOW)
		_cached_nation_accents[nid] = Color.from_string(str(nd.get("accent_color", "#1e293b")), Color(0.1, 0.14, 0.2))
		var emb: String = str(nd.get("emblem", "")).strip_edges()
		if emb.is_empty():
			emb = "☠" if bool(nd.get("is_raider", false)) else str(nd.get("name", nid)).substr(0, 2).to_upper()
		_cached_nation_emblems[nid] = emb

	# Pre-cache cell centers and explored tile yields once per state sync
	_cached_width = _state.map_width
	_cached_height = _state.map_height
	_rebuild_wrap_metrics()
	_cached_centers.resize(_cached_width * _cached_height)
	_cached_tile_yields.clear()
	_cached_water_cells.clear()
	_cached_raider_cells.clear()
	_cached_trade_segments.clear()
	var y_food: String = _ruleset.get_yield_id_for_role("growth", "food")
	var y_prod: String = _ruleset.get_yield_id_for_role("production", "production")
	var y_gold: String = _ruleset.get_yield_id_for_role("currency", "gold")

	var t_scale: Vector2 = terrain_layer.scale
	var m_seed: int = int(_state.rng_seed)
	for y: int in range(_cached_height):
		var row_off: int = y * _cached_width
		for x: int in range(_cached_width):
			var cell: Vector2i = Vector2i(x, y)
			var cpos_local: Vector2 = terrain_layer.map_to_local(cell) * t_scale
			_cached_centers[row_off + x] = cpos_local
			var tile: Dictionary = _state.get_tile(cell)
			var tid: String = str(tile["terrain"])
			var tkey: String = _resolve_terrain_variant_key(
				tid,
				int(tile.get("river_edges", 0)) != 0,
				bool(tile.get("has_road", false)),
				cell,
				m_seed
			)
			var has_tcoord: bool = _terrain_coords.has(tkey)
			var tcoord: Vector2i = (_terrain_coords[tkey] as Vector2i) if has_tcoord else Vector2i.ZERO
			var fid: String = str(tile.get("feature", ""))
			var has_fcoord: bool = (not fid.is_empty() and _feature_coords.has(fid))
			var fcoord: Vector2i = (_feature_coords[fid] as Vector2i) if has_fcoord else Vector2i.ZERO
			var is_visible: bool = _viewer_nation_id.is_empty() or (tile["visible_by"] as Array).has(_viewer_nation_id)
			var is_explored: bool = _viewer_nation_id.is_empty() or (tile["explored_by"] as Array).has(_viewer_nation_id)
			var has_fog: bool = (not is_explored) or (not is_visible)
			var fog_coord: Vector2i = _fog_unexplored if not is_explored else _fog_explored

			for shift: Vector2i in _wrap_tile_shifts:
				var wcell: Vector2i = cell + shift
				if has_tcoord:
					terrain_layer.set_cell(wcell, 0, tcoord)
				if has_fcoord:
					feature_layer.set_cell(wcell, 0, fcoord)
				if has_fog:
					fog_layer.set_cell(wcell, 0, fog_coord)

			if is_explored:
				if tid == "coast" or tid == "ocean":
					_cached_water_cells.append({
						"pos": cpos_local,
						"phase": float((x * 13 + y * 29) % 100) * 0.0628,
						"is_coast": tid == "coast",
					})
				if bool(tile.get("raider_camp", false)) and is_visible:
					_cached_raider_cells.append(cpos_local)
				var ty: Dictionary = CommandProcessor.compute_effective_tile_yields(_state, _ruleset, cell)
				_cached_tile_yields[cell] = "%dF %dP %dG" % [
					int(ty.get(y_food, 0)),
					int(ty.get(y_prod, 0)),
					int(ty.get(y_gold, 0)),
				]

	var route_idx: int = 0
	for route: Dictionary in _state.trade_routes:
		if not _viewer_nation_id.is_empty() and str(route.get("owner_nation_id", "")) != _viewer_nation_id:
			continue
		var fc: Dictionary = _state.cities.get(str(route.get("from_city_id", "")), {}) as Dictionary
		var tc: Dictionary = _state.cities.get(str(route.get("to_city_id", "")), {}) as Dictionary
		if fc.is_empty() or tc.is_empty():
			continue
		var pa_tr: Vector2 = _cell_center(Vector2i(int(fc["x"]), int(fc["y"])))
		var pb_tr: Vector2 = _shortest_wrapped_pos(pa_tr, _cell_center(Vector2i(int(tc["x"]), int(tc["y"]))))
		_cached_trade_segments.append({
			"a": pa_tr,
			"b": pb_tr,
			"is_intl": str(route.get("kind", "domestic")) == "international",
			"phase": float(route_idx) * 0.37,
		})
		route_idx += 1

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
		var stab_band: String = "stable"
		var stab_score: int = 0
		if _state.is_mechanic_enabled("stability", _ruleset, true):
			var s_info: Dictionary = CommandProcessor.compute_city_stability(_state, _ruleset, city)
			stab_band = str(s_info.get("band", "stable"))
			stab_score = int(s_info.get("score", 0))
		_cached_cities[cid] = {
			"defense": int(cstats["defense"]),
			"besieged": besieged,
			"has_walls": has_walls,
			"prod_ratio": prod_ratio,
			"stability_band": stab_band,
			"stability_score": stab_score,
			"slots": _build_city_subhex_slots(city),
		}

	_rebuild_transition_cache()
	_rebuild_city_visuals()
	_rebuild_unit_visuals()
	_request_transition_redraw()
	_request_overlay_redraw()
	_request_selection_redraw()


func _cell_center(cell: Vector2i) -> Vector2:
	if cell.x >= 0 and cell.y >= 0 and cell.x < _cached_width and cell.y < _cached_height:
		var idx: int = cell.y * _cached_width + cell.x
		if idx < _cached_centers.size():
			return _cached_centers[idx]
	return terrain_layer.map_to_local(cell) * terrain_layer.scale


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
	var prev_uid: String = selected_unit_id
	selected_cell = cell
	selected_unit_id = unit_id
	reachable_cells = reachable
	attackable_cells = attackable
	preview_target_cell = p_preview_cell
	preview_path = p_preview_path
	buyable_cells = p_buyable
	buyable_costs = p_buyable_costs
	active_waypoint_path = p_waypoint_path
	if prev_uid != selected_unit_id:
		_rebuild_unit_visuals()
	_request_selection_redraw()


func world_to_cell(world_pos: Vector2) -> Vector2i:
	var local: Vector2 = terrain_layer.to_local(world_pos)
	var cell: Vector2i = terrain_layer.local_to_map(local)
	if _state != null:
		var wrapped: Vector2i = HexMath.wrap_cell(cell, _state.map_width, _state.map_height, _state.wrap_x, _state.wrap_y)
		if wrapped.x >= 0 and _state.is_valid_cell(wrapped):
			return wrapped
	return Vector2i(-1, -1)


func cell_to_world(cell: Vector2i) -> Vector2:
	return to_global(_cell_center(cell))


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
	var local_tap: Vector2 = to_local(world_pos)
	var center: Vector2 = _cell_center(cell)
	var rel: Vector2 = _shortest_wrapped_pos(center, local_tap) - center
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
	if _wrap_period.x > 1.0 and _wrap_period.y > 1.0:
		return Rect2(_wrap_origin, _wrap_period)
	var ts: Vector2 = terrain_layer.scale
	var tl: Vector2 = terrain_layer.map_to_local(Vector2i(0, 0)) * ts - Vector2(HexTilesetBuilder.TILE_SIZE) * 0.5
	var br: Vector2 = terrain_layer.map_to_local(Vector2i(_state.map_width - 1, _state.map_height - 1)) * ts + Vector2(HexTilesetBuilder.TILE_SIZE) * 0.75
	return Rect2(tl, br - tl)


func _draw_overlay(canvas: Node2D) -> void:
	if _state == null or _ruleset == null or terrain_layer == null or terrain_layer.tile_set == null:
		return

	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var is_atlas: bool = (semantic_tier == "atlas")
	var is_city_zoom: bool = (semantic_tier == "city")
	var is_tactical: bool = (semantic_tier == "tactical")
	var draw_yields: bool = (is_tactical or show_yield_overlay) and not is_atlas
	var road_cells: Array[Dictionary] = []
	var border_edges: Array[Dictionary] = []

	# 1. Borders (collected for crisp 2-pass dark casing + ribbon), Political Shading, Rivers, Ruins, Resources, Improvements, Tile Yields
	for y: int in range(_state.map_height):
		var offsets: Array[Vector2i] = HexMath.ODD_ROW_NEIGHBORS if (y & 1) == 1 else HexMath.EVEN_ROW_NEIGHBORS
		for x: int in range(_state.map_width):
			var cell: Vector2i = Vector2i(x, y)
			var tile: Dictionary = _state.get_tile(cell)
			var explored: bool = _viewer_nation_id.is_empty() or (tile["explored_by"] as Array).has(_viewer_nation_id)
			if not explored:
				continue
			var center: Vector2 = _cell_center(cell)

			# Political Territory Shading & Distinct Dark-Cased Diplomatic Borders
			var owner_id: String = str(tile.get("owner_nation_id", ""))
			if not owner_id.is_empty() and _state.nations.has(owner_id):
				var ncolor: Color = _cached_nation_colors.get(owner_id, Color.YELLOW) as Color
				var fill_alpha: float = 0.36 if is_atlas else (0.10 if (is_tactical or is_city_zoom) else 0.16)
				_draw_hex_fill(canvas, center, _hex_verts, Color(ncolor.r, ncolor.g, ncolor.b, fill_alpha))

				var border_col: Color = _get_nation_border_color(owner_id, is_atlas)
				# Deepen very bright yellow/lime borders subtly so they read rich & distinct inside their dark ink casing!
				if border_col.get_luminance() > 0.62:
					border_col = border_col.darkened(0.14)
				var border_w: float = 7.4 if is_atlas else 5.0

				for dir_i: int in range(6):
					var ncell: Vector2i = HexMath.wrap_cell(cell + offsets[dir_i], _state.map_width, _state.map_height, _state.wrap_x, _state.wrap_y)
					var nb_explored: bool = ncell.x >= 0 and (_viewer_nation_id.is_empty() or (_state.get_tile(ncell)["explored_by"] as Array).has(_viewer_nation_id))
					var other_owner: String = str(_state.get_tile(ncell).get("owner_nation_id", "")) if nb_explored else ""
					if other_owner == owner_id:
						continue
					var ep: Vector2i = EDGE_PAIRS[dir_i]
					var p0: Vector2 = center + _hex_verts[ep.x]
					var p1: Vector2 = center + _hex_verts[ep.y]
					if not other_owner.is_empty() and _state.nations.has(other_owner):
						if dir_i < 3:
							var col_a: Color = border_col
							var col_b: Color = _get_nation_border_color(other_owner, is_atlas)
							if col_b.get_luminance() > 0.62:
								col_b = col_b.darkened(0.14)
							if col_a.is_equal_approx(col_b):
								col_a = (_cached_nation_colors.get(owner_id, Color.YELLOW) as Color).darkened(0.12)
								col_b = (_cached_nation_colors.get(other_owner, Color.CYAN) as Color).darkened(0.12)
							var first_c: Color = col_a if owner_id < other_owner else col_b
							var second_c: Color = col_b if owner_id < other_owner else col_a
							border_edges.append({
								"p0": p0, "p1": p1, "center": center, "w": border_w,
								"shared": true, "c1": first_c, "c2": second_c,
							})
					else:
						border_edges.append({
							"p0": p0, "p1": p1, "center": center, "w": border_w,
							"shared": false, "c1": border_col,
						})

			# Rivers (Tactical + Operational + City — Hand-Inked Textured Channel or Vector Fallback)
			var rev_mask: int = int(tile.get("river_edges", 0))
			if rev_mask != 0 and not is_atlas:
				if _river_channel_tex != null:
					var rw_tex: float = 13.5 if (is_tactical or is_city_zoom) else 10.5
					for dir_i: int in range(6):
						if (rev_mask & (1 << dir_i)) == 0:
							continue
						# Deduplicate shared river edges between adjacent explored hexes
						if dir_i >= 3:
							var rnb: Vector2i = HexMath.wrap_cell(cell + offsets[dir_i], _state.map_width, _state.map_height, _state.wrap_x, _state.wrap_y)
							if rnb.x >= 0:
								var rnb_tile: Dictionary = _state.get_tile(rnb)
								var rnb_exp: bool = _viewer_nation_id.is_empty() or (rnb_tile["explored_by"] as Array).has(_viewer_nation_id)
								if rnb_exp and (int(rnb_tile.get("river_edges", 0)) & (1 << ((dir_i + 3) % 6))) != 0:
									continue
						var ep: Vector2i = EDGE_PAIRS[dir_i]
						_draw_textured_strip(canvas, _river_channel_tex, center + _hex_verts[ep.x], center + _hex_verts[ep.y], rw_tex, 6.5)
				else:
					var rw: float = 5.0 if (is_tactical or is_city_zoom) else 3.5
					for dir_i: int in range(6):
						if (rev_mask & (1 << dir_i)) != 0:
							var ep: Vector2i = EDGE_PAIRS[dir_i]
							canvas.draw_line(center + _hex_verts[ep.x], center + _hex_verts[ep.y], Color(0.18, 0.65, 0.98, 0.92), rw, false)

			# Defer Roads & Bridges to pass 1a so bridges always render cleanly ABOVE rivers
			if bool(tile.get("has_road", false)) and not is_atlas:
				road_cells.append({"cell": cell, "center": center, "rev_mask": rev_mask})

			# Ruins / Anomalies (Hand-Inked Ancient Ruins Sprite or Procedural Fallback)
			if not str(tile.get("ruin", "")).is_empty() and not is_atlas:
				var ruin_tex: Texture2D = _structure_sprites.get_landmark_texture("ancient_ruins")
				if ruin_tex != null:
					var rsz: float = 70.0 if (is_tactical or is_city_zoom) else 60.0
					var r_vis: bool = _viewer_nation_id.is_empty() or (tile["visible_by"] as Array).has(_viewer_nation_id)
					var r_mod: Color = Color.WHITE if r_vis else Color(0.70, 0.72, 0.78, 1.0)
					canvas.draw_texture_rect(ruin_tex, Rect2(center + Vector2(-rsz * 0.5, -rsz * 0.5 + 3.0), Vector2(rsz, rsz)), false, r_mod)
				else:
					var rpos: Vector2 = center + Vector2(0, 6)
					canvas.draw_circle(rpos, 11.0, Color(0.12, 0.08, 0.02, 0.9))
					canvas.draw_circle(rpos, 8.5, Color(0.98, 0.78, 0.18, 0.95))
					canvas.draw_string(_font, rpos + Vector2(-5, 4), "✦", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.10, 0.06, 0.02))

			# Neutral Raider Camps (Hand-Inked Palisade Sprite in non-Atlas, Bold Crimson Skull Marker in Atlas / Fallback)
			if bool(tile.get("raider_camp", false)):
				var camp_tex: Texture2D = null if is_atlas else _structure_sprites.get_landmark_texture("raider_camp")
				if camp_tex != null:
					var csz: float = 74.0 if (is_tactical or is_city_zoom) else 64.0
					var c_vis: bool = _viewer_nation_id.is_empty() or (tile["visible_by"] as Array).has(_viewer_nation_id)
					var c_mod: Color = Color.WHITE if c_vis else Color(0.70, 0.72, 0.78, 1.0)
					canvas.draw_texture_rect(camp_tex, Rect2(center + Vector2(-csz * 0.5, -csz * 0.5 + 2.0), Vector2(csz, csz)), false, c_mod)
				else:
					var cpos_r: Vector2 = center + Vector2(0, -4)
					var rad_r: float = 16.0 if is_atlas else 13.0
					canvas.draw_circle(cpos_r, rad_r + 2.5, Color(0.12, 0.03, 0.03, 0.94))
					canvas.draw_circle(cpos_r, rad_r, Color(0.76, 0.13, 0.15, 0.96))
					_draw_map_icon(canvas, "ic_skull", cpos_r, 18.0 if is_atlas else 15.0, "☠", Color(0.99, 0.95, 0.90))

			# Improvements (Hand-Inked Organic Footprint Sprite, or Vector Badge Fallback for Sprite-less Mods)
			var imp_id: String = str(tile.get("improvement", ""))
			if not imp_id.is_empty() and not is_atlas:
				var imp_tex: Texture2D = _structure_sprites.get_improvement_texture(imp_id)
				if imp_tex != null:
					if _state.get_city_at(cell).is_empty():
						var imp_sz: float = 80.0 if (is_tactical or is_city_zoom) else 72.0
						var imp_vis: bool = _viewer_nation_id.is_empty() or (tile["visible_by"] as Array).has(_viewer_nation_id)
						var imp_mod: Color = Color.WHITE if imp_vis else Color(0.70, 0.72, 0.78, 1.0)
						canvas.draw_texture_rect(
							imp_tex,
							Rect2(center + Vector2(-imp_sz * 0.5, -imp_sz * 0.5 + 3.0), Vector2(imp_sz, imp_sz)),
							false,
							imp_mod
						)
				else:
					var idef: Dictionary = _ruleset.get_improvement(imp_id)
					var icol: Color = Color.from_string(str(idef.get("color", "#a3e635")), Color.LIGHT_GREEN)
					var ipos: Vector2 = center + Vector2(22, -20)
					canvas.draw_rect(Rect2(ipos - Vector2(9, 9), Vector2(18, 18)), Color(0.08, 0.10, 0.14, 0.9))
					canvas.draw_rect(Rect2(ipos - Vector2(7, 7), Vector2(14, 14)), icol)
					var sym: String = str(idef.get("symbol", imp_id.substr(0, 2).to_upper()))
					canvas.draw_string(_font, ipos + Vector2(-7, 4), sym, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.06, 0.08, 0.10))

			# Resources (Hand-Inked Brass Medallion Sprite cleanly above tile art, or Colored Circle Fallback)
			var res_id: String = str(tile.get("resource", ""))
			if not res_id.is_empty() and not is_atlas:
				var res_tex: Texture2D = _structure_sprites.get_resource_texture(res_id)
				var badge_pos: Vector2 = center + Vector2(-21, -20)
				if res_tex != null:
					var msz: float = 28.0 if (is_tactical or is_city_zoom) else 25.0
					var res_vis: bool = _viewer_nation_id.is_empty() or (tile["visible_by"] as Array).has(_viewer_nation_id)
					var res_mod: Color = Color.WHITE if res_vis else Color(0.74, 0.76, 0.82, 0.95)
					canvas.draw_circle(badge_pos + Vector2(0.0, 1.2), msz * 0.48, Color(0.04, 0.05, 0.08, 0.65))
					canvas.draw_texture_rect(res_tex, Rect2(badge_pos - Vector2(msz * 0.5, msz * 0.5), Vector2(msz, msz)), false, res_mod)
				else:
					var rdef: Dictionary = _ruleset.get_resource(res_id)
					var rcol: Color = Color.from_string(str(rdef.get("color", "#facc15")), Color.GOLD)
					canvas.draw_circle(badge_pos, 10.0, Color(0.08, 0.10, 0.14, 0.88))
					canvas.draw_circle(badge_pos, 8.0, rcol)
					var rtag: String = str(rdef.get("name", res_id)).substr(0, 2).to_upper()
					canvas.draw_string(_font, badge_pos + Vector2(-7, 4), rtag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.06, 0.08, 0.10))

			# Natural Wonders (Bespoke Hand-Inked Terrain Landmarks with Golden Halo & Name Tag)
			var nw_id: String = str(tile.get("natural_wonder", ""))
			if not nw_id.is_empty():
				var nw_def: Dictionary = _ruleset.get_natural_wonder(nw_id)
				var nw_vis: bool = _viewer_nation_id.is_empty() or (tile["visible_by"] as Array).has(_viewer_nation_id)
				var nw_mod: Color = Color.WHITE if nw_vis else Color(0.76, 0.78, 0.84, 0.96)
				if is_atlas:
					canvas.draw_circle(center, 15.0, Color(0.08, 0.07, 0.04, 0.92))
					canvas.draw_circle(center, 12.0, Color(0.98, 0.80, 0.24, 0.96))
					_draw_map_icon(canvas, "ic_wonder", center, 16.0, "✨", Color(0.08, 0.06, 0.04))
				else:
					var nw_tex: Texture2D = _structure_sprites.get_natural_wonder_texture(nw_id)
					var w_sz: float = 82.0 if is_tactical else (74.0 if not is_city_zoom else 62.0)
					canvas.draw_arc(center + Vector2(0.0, 4.0), w_sz * 0.42, 0.0, TAU, 28, Color(1.0, 0.84, 0.26, 0.48), 2.6, true)
					if nw_tex != null:
						canvas.draw_texture_rect(nw_tex, Rect2(center - Vector2(w_sz * 0.5, w_sz * 0.56), Vector2(w_sz, w_sz)), false, nw_mod)
					else:
						canvas.draw_circle(center, 18.0, Color(0.98, 0.82, 0.24, 0.92))
						_draw_map_icon(canvas, "ic_wonder", center, 18.0, str(nw_def.get("emblem", "✨")), Color(0.08, 0.06, 0.04))
					var nw_name_s: String = str(nw_def.get("name", nw_id))
					var nw_has_ic: bool = _icons.has_icon("ic_wonder")
					var nw_tw: float = _font.get_string_size(nw_name_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
					var nw_bw: float = maxf(96.0, ceilf(nw_tw) + (28.0 if nw_has_ic else 14.0))
					var nw_br: Rect2 = Rect2(center + Vector2(-nw_bw * 0.5, 28.0), Vector2(nw_bw, 17.0))
					canvas.draw_rect(nw_br, Color(0.11, 0.08, 0.05, 0.90))
					canvas.draw_rect(nw_br, Color(0.84, 0.68, 0.34, 0.92), false, 1.3)
					if nw_has_ic:
						_draw_map_icon(canvas, "ic_wonder", nw_br.position + Vector2(10.0, 8.5), 13.0, "✨", Color(0.98, 0.86, 0.40))
						canvas.draw_string(_font, nw_br.position + Vector2(19.0, 12.5), nw_name_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.98, 0.94, 0.80))
					else:
						canvas.draw_string(_font, nw_br.position + Vector2(6.0, 12.5), nw_name_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.98, 0.94, 0.80))

			# Tile Yield Pips (Tactical Zoom or explicit Yield toggle — omitted by default in City Grandeur for smooth FPS!)
			if draw_yields:
				var ytxt: String = str(_cached_tile_yields.get(cell, ""))
				if not ytxt.is_empty():
					var yw_px: float = maxf(56.0, ceilf(_font.get_string_size(ytxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x) + 8.0)
					var ybg: Rect2 = Rect2(center + Vector2(-yw_px * 0.5, 16), Vector2(yw_px, 13))
					canvas.draw_rect(ybg, Color(0.05, 0.07, 0.11, 0.78))
					canvas.draw_string(_font, ybg.position + Vector2(4, 10), ytxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.88, 0.94, 0.85))

	# 1a. Cobblestone Roads, Crossroads Hubs & Arched Stone River Bridges (drawn cleanly above rivers!)
	if not road_cells.is_empty():
		var bridge_crossings: Array[Dictionary] = []
		var road_w: float = 10.5 if (is_tactical or is_city_zoom) else 8.5
		for rc: Dictionary in road_cells:
			var rcell: Vector2i = rc["cell"] as Vector2i
			var rcenter: Vector2 = rc["center"] as Vector2
			var rrev: int = int(rc["rev_mask"])
			for dir_i: int in range(3):
				var nb: Vector2i = HexMath.get_neighbor_in_dir(rcell, dir_i, _state.map_width, _state.map_height, _state.wrap_x, _state.wrap_y)
				if nb.x >= 0 and bool(_state.get_tile(nb).get("has_road", false)):
					var nb_c: Vector2 = _shortest_wrapped_pos(rcenter, _cell_center(nb))
					if _road_segment_tex != null:
						_draw_textured_strip(canvas, _road_segment_tex, rcenter, nb_c, road_w, 2.0)
					else:
						canvas.draw_line(rcenter, nb_c, Color(0.76, 0.60, 0.36, 0.85), 4.0, false)
					if (rrev & (1 << dir_i)) != 0 and _road_bridge_tex != null:
						bridge_crossings.append({"from": rcenter, "to": nb_c})
		for rc: Dictionary in road_cells:
			var rcenter: Vector2 = rc["center"] as Vector2
			if _road_hub_tex != null:
				var hs: float = 17.0 if (is_tactical or is_city_zoom) else 14.0
				canvas.draw_texture_rect(_road_hub_tex, Rect2(rcenter - Vector2(hs * 0.5, hs * 0.5), Vector2(hs, hs)), false)
			else:
				canvas.draw_circle(rcenter, 4.0, Color(0.76, 0.60, 0.36, 0.9))
		for bc: Dictionary in bridge_crossings:
			var p_a: Vector2 = bc["from"] as Vector2
			var p_b: Vector2 = bc["to"] as Vector2
			var mid_b: Vector2 = (p_a + p_b) * 0.5
			var dv: Vector2 = (p_b - p_a).normalized()
			var blen: float = 28.0 if (is_tactical or is_city_zoom) else 23.0
			var bwid: float = 17.0 if (is_tactical or is_city_zoom) else 14.0
			_draw_textured_strip(canvas, _road_bridge_tex, mid_b - dv * (blen * 0.5), mid_b + dv * (blen * 0.5), bwid, 0.0)

	# 1a-ii. Distinct Dark-Cased Civilization Territory Borders (2-pass: dark obsidian casing + vivid civ ribbon)
	if not border_edges.is_empty():
		var casing_col: Color = Color(0.04, 0.05, 0.08, 0.96)
		var inner_shadow_col: Color = Color(0.03, 0.04, 0.06, 0.34)
		# Pass 1: Bold dark ink outer casing, vertex miter caps & subtle inward contour drop-shadow
		for be: Dictionary in border_edges:
			var p0: Vector2 = be["p0"] as Vector2
			var p1: Vector2 = be["p1"] as Vector2
			var w: float = float(be["w"])
			var cw: float = w + 5.2
			var cr: float = cw * 0.5
			if not bool(be["shared"]):
				var bcenter: Vector2 = be["center"] as Vector2
				var mid_e: Vector2 = (p0 + p1) * 0.5
				var inward: Vector2 = (bcenter - mid_e).normalized() * 4.2
				canvas.draw_line(p0 + inward, p1 + inward, inner_shadow_col, w + 1.5, false)
			canvas.draw_line(p0, p1, casing_col, cw, false)
			canvas.draw_circle(p0, cr, casing_col)
			canvas.draw_circle(p1, cr, casing_col)
		# Pass 2: Crisp vivid civilization color inner ribbon + vertex caps
		for be: Dictionary in border_edges:
			var p0: Vector2 = be["p0"] as Vector2
			var p1: Vector2 = be["p1"] as Vector2
			var w: float = float(be["w"])
			var vr: float = w * 0.5
			if bool(be["shared"]):
				var c1: Color = be["c1"] as Color
				var c2: Color = be["c2"] as Color
				var segs: Array[Dictionary] = build_shared_border_segments(p0, p1, c1, c2, 4)
				for seg: Dictionary in segs:
					canvas.draw_line(seg["from"] as Vector2, seg["to"] as Vector2, seg["color"] as Color, w, false)
				canvas.draw_circle(p0, vr, c1)
				canvas.draw_circle(p1, vr, c2)
			else:
				var c1: Color = be["c1"] as Color
				canvas.draw_line(p0, p1, c1, w, false)
				canvas.draw_circle(p0, vr, c1)
				canvas.draw_circle(p1, vr, c1)

	# 1b. Active Trade Routes (dashed caravan paths connecting partner cities)
	for route: Dictionary in _state.trade_routes:
		if not _viewer_nation_id.is_empty() and str(route.get("owner_nation_id", "")) != _viewer_nation_id:
			continue
		var fc: Dictionary = _state.cities.get(str(route.get("from_city_id", "")), {}) as Dictionary
		var tc: Dictionary = _state.cities.get(str(route.get("to_city_id", "")), {}) as Dictionary
		if fc.is_empty() or tc.is_empty():
			continue
		var p_a: Vector2 = _cell_center(Vector2i(int(fc["x"]), int(fc["y"])))
		var p_b: Vector2 = _shortest_wrapped_pos(p_a, _cell_center(Vector2i(int(tc["x"]), int(tc["y"]))))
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

	# 2. Cities / Starbases (Adaptive by Semantic Zoom Tier; hand-inked cities live in CitySpritesLayer above roads, banners in UnitVfxLayer!)
	var has_city_sprites: bool = _structure_sprites.has_any_city_sprites()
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

		if is_atlas:
			var r_dot: float = 20.0 if is_cap else 14.0
			canvas.draw_circle(center, r_dot + 3.0, Color(0.05, 0.07, 0.11, 0.95))
			canvas.draw_circle(center, r_dot, ncol)
			var tag: String = ("★ " if is_cap else "") + str(city["name"])
			canvas.draw_string(_font, center + Vector2(-float(tag.length()) * 5.0, -25.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.98, 0.98, 0.94))
			continue

		if is_city_zoom:
			_draw_city_subhex_precinct(canvas, center, ccache, ncol, accent)
		elif not has_city_sprites:
			canvas.draw_rect(Rect2(center - Vector2(18, 12), Vector2(36, 24)), accent)
			canvas.draw_rect(Rect2(center - Vector2(18, 12), Vector2(36, 24)), ncol, false, 3.0)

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
			if is_mine and not CommandProcessor.get_available_promotions_for_unit(_ruleset, u).is_empty():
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

		# Units with hand-inked sprites (including Great Heroes!) are rendered cleanly on UnitSpritesLayer + UnitVfxLayer!
		var all_have_sprites: bool = true
		for u_chk_v: Variant in group:
			var u_chk: Dictionary = u_chk_v as Dictionary
			var has_sp: bool = _unit_sprites.has_unit_sprite(str(u_chk["type_id"]))
			if not has_sp and bool(u_chk.get("is_hero", false)):
				has_sp = _structure_sprites.has_hero_sprite(str(u_chk.get("hero_id", u_chk["type_id"])))
			if not has_sp:
				all_have_sprites = false
				break
		if all_have_sprites:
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

	# Draw Civilians (fallback vector badges only for mods without unit sprites; hidden at Atlas zoom)
	if not is_atlas:
		for unit: Dictionary in civilians:
			var has_csp: bool = _unit_sprites.has_unit_sprite(str(unit["type_id"])) or (bool(unit.get("is_hero", false)) and _structure_sprites.has_hero_sprite(str(unit.get("hero_id", unit["type_id"]))))
			if has_csp:
				continue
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
			var next_p: Vector2 = _shortest_wrapped_pos(prev_p, _cell_center(wcell))
			canvas.draw_line(prev_p, next_p, Color(0.28, 0.90, 1.0, 0.88), 4.0, false)
			canvas.draw_circle(next_p, 4.5, Color(0.28, 0.90, 1.0, 0.92))
			prev_p = next_p
		var end_p: Vector2 = prev_p
		canvas.draw_circle(end_p, 13.0, Color(0.05, 0.10, 0.16, 0.92))
		canvas.draw_circle(end_p, 10.5, Color(0.24, 0.84, 0.96, 0.96))
		_draw_map_icon(canvas, "ic_rally", end_p, 15.0, "W", Color(0.05, 0.08, 0.12))

	# 2-Tap Preview Path & Target Confirmation Ring
	if not preview_path.is_empty() and selected_cell.x >= 0:
		var prev_pp: Vector2 = _cell_center(selected_cell)
		var pts: PackedVector2Array = PackedVector2Array([prev_pp])
		for pcell: Vector2i in preview_path:
			var next_pp: Vector2 = _shortest_wrapped_pos(prev_pp, _cell_center(pcell))
			pts.append(next_pp)
			prev_pp = next_pp
		canvas.draw_polyline(pts, Color(1.0, 0.92, 0.28, 0.95), 5.0, false)
	if preview_target_cell.x >= 0 and _state.is_valid_cell(preview_target_cell):
		var pcenter: Vector2 = _cell_center(preview_target_cell)
		_draw_hex_outline(canvas, pcenter, _hex_verts, Color(1.0, 0.95, 0.35, 1.0), 6.0, false)

	# Selected hex outline (distinct dark-cased selection framing: City = Gold+Cyan double ring, Unit/Tile = Bold dark-cased Gold)
	var sel_city_here: Dictionary = {}
	if selected_cell.x >= 0 and _state.is_valid_cell(selected_cell):
		var scenter_hex: Vector2 = _cell_center(selected_cell)
		sel_city_here = _state.get_city_at(selected_cell)
		var is_city_selected: bool = selected_unit_id.is_empty() and not sel_city_here.is_empty()
		if is_city_selected:
			_draw_hex_outline(canvas, scenter_hex, _hex_verts, Color(0.04, 0.05, 0.08, 0.96), 10.0, false)
			_draw_hex_outline(canvas, scenter_hex, _hex_verts, Color(1.0, 0.88, 0.24, 1.0), 5.4, false)
			_draw_hex_outline(canvas, scenter_hex, _plaza_verts, Color(0.28, 0.92, 1.0, 0.96), 2.8, false)
			# Draw City Rally Point golden dashed trail & flag when set on own city!
			var rp_arr: Array = sel_city_here.get("rally_point", []) as Array
			if rp_arr.size() >= 2 and str(sel_city_here.get("nation_id", "")) == _viewer_nation_id:
				var rp_cell: Vector2i = Vector2i(int(rp_arr[0]), int(rp_arr[1]))
				if _state.is_valid_cell(rp_cell):
					var rp_pos: Vector2 = _shortest_wrapped_pos(scenter_hex, _cell_center(rp_cell))
					canvas.draw_dashed_line(scenter_hex, rp_pos, Color(1.0, 0.84, 0.24, 0.92), 3.6, 10.0)
					_draw_hex_outline(canvas, rp_pos, _hex_verts, Color(1.0, 0.84, 0.24, 0.96), 3.6, false)
					canvas.draw_circle(rp_pos, 14.0, Color(0.08, 0.06, 0.02, 0.94))
					canvas.draw_circle(rp_pos, 11.5, Color(1.0, 0.82, 0.20, 0.98))
					_draw_map_icon(canvas, "ic_rally", rp_pos, 16.0, "R", Color(0.06, 0.05, 0.02))
			if not is_atlas:
				var ccache_sel: Dictionary = _cached_cities.get(str(sel_city_here["id"]), {}) as Dictionary
				var is_cap_s: bool = bool(sel_city_here.get("is_capital", false))
				var besieged_s: bool = bool(ccache_sel.get("besieged", false))
				var cdef_s: int = int(ccache_sel.get("defense", 10))
				var lbl_s: String = "%s%s%s [%d] %d%s" % [
					"*" if is_cap_s else "",
					str(sel_city_here["name"]),
					" (P)" if bool(sel_city_here.get("is_puppet", false)) else "",
					int(sel_city_here["population"]),
					cdef_s,
					" !" if besieged_s else "",
				]
				var bw_s: float = maxf(124.0, ceilf(_font.get_string_size(lbl_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x) + 56.0)
				var by_s: float = -80.0 if is_city_zoom else -68.0
				var brect_s: Rect2 = Rect2(scenter_hex + Vector2(-bw_s * 0.5, by_s), Vector2(bw_s, 23.0))
				canvas.draw_rect(brect_s.grow(3.5), Color(0.04, 0.05, 0.08, 0.94), false, 3.0)
				canvas.draw_rect(brect_s.grow(1.5), Color(1.0, 0.90, 0.26, 1.0), false, 2.8)
				var pill_w_s: float = maxf(120.0, ceilf(_font.get_string_size("CITY SELECTED", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x) + 32.0)
				var pill_r_s: Rect2 = Rect2(scenter_hex + Vector2(-pill_w_s * 0.5, by_s - 20.0), Vector2(pill_w_s, 17.0))
				canvas.draw_rect(pill_r_s, Color(0.16, 0.12, 0.03, 0.96))
				canvas.draw_rect(pill_r_s, Color(1.0, 0.88, 0.28, 1.0), false, 1.8)
				_draw_map_icon(canvas, "star", pill_r_s.position + Vector2(11.0, 8.5), 11.0, "*", Color(1.0, 0.90, 0.38))
				canvas.draw_string(_font, pill_r_s.position + Vector2(21.0, 12.5), "CITY SELECTED", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.96, 0.72))
		else:
			_draw_hex_outline(canvas, scenter_hex, _hex_verts, Color(0.04, 0.05, 0.08, 0.95), 9.0, false)
			_draw_hex_outline(canvas, scenter_hex, _hex_verts, col_sel, 5.0, false)

	# Selected unit marker (overhead golden chevron + active unit name pill cleanly clear of city banners!)
	if not is_atlas and not selected_unit_id.is_empty() and _state.units.has(selected_unit_id):
		var su: Dictionary = _state.units[selected_unit_id] as Dictionary
		var su_cell: Vector2i = Vector2i(int(su["x"]), int(su["y"]))
		var su_type: String = str(su["type_id"])
		var su_def: Dictionary = _ruleset.get_unit(su_type)
		var stack_cnt_here: int = 0
		for u_st: Dictionary in _state.get_units_at(su_cell):
			if str(u_st["nation_id"]) == str(su["nation_id"]):
				stack_cnt_here += 1
		var has_city_same_tile: bool = not _state.get_city_at(su_cell).is_empty()
		if _unit_sprites.has_unit_sprite(su_type):
			var cell_ctr: Vector2 = _cell_center(su_cell)
			var anchor: Vector2 = _find_visual_pos_for_unit(selected_unit_id, cell_ctr)
			var tip: Vector2 = anchor + Vector2(0.0, -58.0)
			if has_city_same_tile:
				# Lift chevron & unit pill cleanly ABOVE the elevated city banner so neither overlaps the hex border!
				var city_top_y: float = cell_ctr.y + (-82.0 if is_city_zoom else -70.0)
				tip = Vector2(anchor.x, minf(tip.y, city_top_y - 14.0))
			var chev_bg: PackedVector2Array = PackedVector2Array([
				tip + Vector2(0.0, 10.0),
				tip + Vector2(-10.0, -4.0),
				tip + Vector2(10.0, -4.0),
			])
			var chev_fg: PackedVector2Array = PackedVector2Array([
				tip + Vector2(0.0, 7.2),
				tip + Vector2(-7.2, -2.2),
				tip + Vector2(7.2, -2.2),
			])
			canvas.draw_colored_polygon(chev_bg, Color(0.04, 0.06, 0.10, 0.96))
			canvas.draw_colored_polygon(chev_fg, col_sel)
			if stack_cnt_here > 1 or has_city_same_tile:
				var sel_tag: String = "▶ %s" % str(su_def.get("name", su_type))
				var tag_tw: float = _font.get_string_size(sel_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
				var tag_w: float = maxf(76.0, ceilf(tag_tw) + 18.0)
				var tag_rect: Rect2 = Rect2(tip + Vector2(-tag_w * 0.5, -26.0), Vector2(tag_w, 20.0))
				canvas.draw_rect(tag_rect, Color(0.05, 0.08, 0.13, 0.96))
				canvas.draw_rect(tag_rect, col_sel, false, 2.0)
				canvas.draw_string(_font, tag_rect.position + Vector2(8.0, 14.5), sel_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.97, 0.76))
		else:
			var scenter: Vector2 = _cell_center(su_cell)
			if str(su_def.get("role", "combat")) == "civilian":
				scenter += Vector2(15, 14)
				canvas.draw_arc(scenter, 18.0, 0.0, TAU, 24, col_sel, 3.4, false)
			else:
				if is_city_zoom and has_city_same_tile:
					scenter += Vector2(36.0, 34.0)
				canvas.draw_arc(scenter, 22.0, 0.0, TAU, 28, col_sel, 3.6, false)

	# Dynamic Tile Purchase Cost Pills
	if not buyable_cells.is_empty():
		var curr_yid: String = _ruleset.get_yield_id_for_role("currency", "gold")
		var curr_short: String = _ruleset.get_yield_short(curr_yid)
		for cell: Vector2i in buyable_cells:
			var tcost: int = int(buyable_costs.get(cell, 0))
			if tcost <= 0:
				continue
			var center: Vector2 = _cell_center(cell)
			var can_buy: bool = _viewer_nation_id.is_empty() or viewer_treasury >= tcost
			var cost_txt: String = "%d %s" % [tcost, curr_short]
			var fs: int = 15 if is_atlas else 12
			var pill_h: float = 26.0 if is_atlas else 22.0
			var pill_tw: float = _font.get_string_size(cost_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var pill_w: float = maxf(54.0 if is_atlas else 48.0, ceilf(pill_tw) + 14.0)
			var pill_rect: Rect2 = Rect2(center + Vector2(-pill_w * 0.5, -pill_h * 0.5), Vector2(pill_w, pill_h))
			canvas.draw_rect(pill_rect, Color(0.05, 0.08, 0.13, 0.94))
			canvas.draw_rect(pill_rect, Color(1.0, 0.86, 0.24, 0.98) if can_buy else Color(0.95, 0.36, 0.30, 0.96), false, 2.2)
			canvas.draw_string(_font, pill_rect.position + Vector2(7.0, pill_h - 6.0), cost_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.94, 0.42) if can_buy else Color(1.0, 0.54, 0.48))


func _draw_floating_texts(canvas: Node2D) -> void:
	for ft: Dictionary in _floating_texts:
		var age: float = float(ft["age"])
		if age < 0.0:
			continue
		var prog: float = clampf(age / maxf(0.01, float(ft["life"])), 0.0, 1.0)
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
			var bid_slot: String = str(slot.get("building_id", ""))
			var btex: Texture2D = _structure_sprites.get_building_texture(bid_slot)
			if is_wonder:
				_draw_hex_fill(canvas, sc, _wonder_halo_verts, Color(1.0, 0.84, 0.20, 0.34))
				_draw_hex_fill(canvas, sc, _subhex_verts, Color(0.32, 0.23, 0.06, 0.96))
				_draw_hex_outline(canvas, sc, _subhex_verts, Color(1.0, 0.90, 0.26, 1.0), 2.0, false)
			else:
				_draw_hex_fill(canvas, sc, _subhex_verts, bcol.darkened(0.55) if btex != null else bcol.darkened(0.45))
				_draw_hex_outline(canvas, sc, _subhex_verts, Color(1.0, 0.88, 0.28, 0.98) if is_center else bcol.lightened(0.25), 1.6 if is_center else 1.1, false)
			var code_s: String = str(slot.get("code", "BLD"))
			if btex != null:
				var bsz: float = 19.0 if (is_wonder or is_center) else 17.4
				canvas.draw_texture_rect(btex, Rect2(sc + Vector2(-bsz * 0.5, -bsz * 0.5 - 1.6), Vector2(bsz, bsz)), false)
				canvas.draw_string(_font, sc + Vector2(-6.6, 8.2), code_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 5, Color(0.03, 0.04, 0.06, 0.92))
				canvas.draw_string(_font, sc + Vector2(-7.0, 7.8), code_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 5, Color(1.0, 0.95, 0.68) if is_wonder else Color(0.96, 0.98, 1.0))
			else:
				var icon_s: String = str(slot.get("icon", "🌟" if is_wonder else "🏛"))
				canvas.draw_string(_font, sc + Vector2(-5.2, 0.2), icon_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1.0, 0.99, 0.94))
				canvas.draw_string(_font, sc + Vector2(-7.0, 6.8), code_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(1.0, 0.95, 0.65) if is_wonder else Color(0.94, 0.97, 1.0))

		elif kind == "core":
			_draw_hex_fill(canvas, sc, _subhex_verts, accent.lightened(0.08))
			_draw_hex_outline(canvas, sc, _subhex_verts, ncol, 1.5, false)
			canvas.draw_string(_font, sc + Vector2(-5.2, 2.0), "🏛", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.98, 0.96, 0.88))

		elif kind == "constructing":
			var pct: int = int(slot.get("pct", 0))
			var is_w_build: bool = bool(slot.get("is_wonder", false))
			var cbid_slot: String = str(slot.get("building_id", ""))
			var ctex: Texture2D = _structure_sprites.get_building_texture(cbid_slot)
			_draw_hex_fill(canvas, sc, _subhex_verts, Color(0.30, 0.21, 0.05, 0.96) if is_w_build else Color(0.24, 0.17, 0.06, 0.94))
			_draw_hex_outline(canvas, sc, _subhex_verts, Color(1.0, 0.86, 0.20, 1.0) if is_w_build else Color(0.98, 0.76, 0.18, 0.98), 1.8 if is_w_build else 1.4, false)
			if ctex != null:
				var csz: float = 17.6 if is_w_build else 16.4
				canvas.draw_texture_rect(ctex, Rect2(sc + Vector2(-csz * 0.5, -csz * 0.5 - 1.6), Vector2(csz, csz)), false, Color(1.0, 0.94, 0.72, 0.58))
				canvas.draw_string(_font, sc + Vector2(-6.6, 8.2), "%d%%" % pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 5, Color(0.03, 0.04, 0.06, 0.95))
				canvas.draw_string(_font, sc + Vector2(-7.0, 7.8), "%d%%" % pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 5, Color(1.0, 0.95, 0.74))
			else:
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


static func _draw_textured_strip(
	canvas: Node2D,
	tex: Texture2D,
	p0: Vector2,
	p1: Vector2,
	width: float,
	length_pad: float = 0.0
) -> void:
	var delta: Vector2 = p1 - p0
	var dist: float = delta.length()
	if dist < 1.0 or tex == null:
		return
	var mid: Vector2 = (p0 + p1) * 0.5
	var ang: float = delta.angle()
	var total_len: float = dist + length_pad
	canvas.draw_set_transform(mid, ang, Vector2.ONE)
	canvas.draw_texture_rect(tex, Rect2(-total_len * 0.5, -width * 0.5, total_len, width), false)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _draw_oriented_edge_skirt(
	canvas: Node2D,
	tex: Texture2D,
	p0: Vector2,
	p1: Vector2,
	cell_center: Vector2,
	outward: bool,
	skirt_h: float,
	modulate: Color = Color.WHITE
) -> void:
	## Draws a feathered edge skirt (128×44, edge baseline at y≈0.30*h) along hex edge p0->p1
	## with local +Y oriented strictly outward from or inward toward cell_center on all 6 hex edges.
	if tex == null:
		return
	var edge_len: float = p0.distance_to(p1)
	if edge_len < 1.0:
		return
	var mid: Vector2 = (p0 + p1) * 0.5
	var dir_n: Vector2 = (mid - cell_center).normalized() if outward else (cell_center - mid).normalized()
	if dir_n.length_squared() < 0.0001:
		return
	var tangent: Vector2 = Vector2(dir_n.y, -dir_n.x)
	var ang: float = tangent.angle()
	var total_len: float = edge_len + 6.0
	var skirt_back: float = skirt_h * 0.30
	canvas.draw_set_transform(mid, ang, Vector2.ONE)
	canvas.draw_texture_rect(tex, Rect2(-total_len * 0.5, -skirt_back, total_len, skirt_h), false, modulate)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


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


class _TransitionDrawer extends Node2D:
	var _owner_view: HexMapView

	func _init(owner_view: HexMapView) -> void:
		_owner_view = owner_view

	func _draw() -> void:
		if _owner_view == null:
			return
		for off: Vector2 in _owner_view.get_wrap_draw_offsets():
			draw_set_transform(off)
			_owner_view._draw_transitions(self)
		draw_set_transform(Vector2.ZERO)


class _MapOverlayDrawer extends Node2D:
	var _owner_view: HexMapView

	func _init(owner_view: HexMapView) -> void:
		_owner_view = owner_view

	func _draw() -> void:
		if _owner_view == null:
			return
		for off: Vector2 in _owner_view.get_wrap_draw_offsets():
			draw_set_transform(off)
			_owner_view._draw_overlay(self)
		draw_set_transform(Vector2.ZERO)


class _SelectionOverlayDrawer extends Node2D:
	var _owner_view: HexMapView

	func _init(owner_view: HexMapView) -> void:
		_owner_view = owner_view

	func _draw() -> void:
		if _owner_view == null:
			return
		for off: Vector2 in _owner_view.get_wrap_draw_offsets():
			draw_set_transform(off)
			_owner_view._draw_selection_overlay(self)
		draw_set_transform(Vector2.ZERO)


class _FloatingTextDrawer extends Node2D:
	var _owner_view: HexMapView

	func _init(owner_view: HexMapView) -> void:
		_owner_view = owner_view

	func _draw() -> void:
		if _owner_view == null:
			return
		for off: Vector2 in _owner_view.get_wrap_draw_offsets():
			draw_set_transform(off)
			_owner_view._draw_floating_texts(self)
		draw_set_transform(Vector2.ZERO)


class _UnitVfxDrawer extends Node2D:
	var _owner_view: HexMapView

	func _init(owner_view: HexMapView) -> void:
		_owner_view = owner_view

	func _draw() -> void:
		if _owner_view == null:
			return
		for off: Vector2 in _owner_view.get_wrap_draw_offsets():
			draw_set_transform(off)
			_owner_view._draw_unit_vfx(self)
		draw_set_transform(Vector2.ZERO)


func _wrapped_world_dx(from_x: float, to_x: float) -> float:
	var dx: float = to_x - from_x
	if _state != null and _state.wrap_x and _cached_width > 0:
		var world_w: float = float(_cached_width) * float(HexTilesetBuilder.TILE_SIZE.x)
		if dx > world_w * 0.5:
			dx -= world_w
		elif dx < -world_w * 0.5:
			dx += world_w
	return dx


static func _infer_projectile_style(type_id: String, is_ranged: bool) -> String:
	match type_id:
		"dromon":
			return "greek_fire"
		"hellfire_mortar":
			return "fireball"
		"cannon", "caravel", "privateer", "merchantman":
			return "cannonball"
		"catapult", "trebuchet":
			return "boulder"
		"musketeer":
			return "musket"
		"crossbowman":
			return "bolt"
		"archer", "thorn_ranger", "keshik", "galley":
			return "arrow"
		"rail_frigate":
			return "railgun"
		"dreadnought":
			return "plasma"
		"corvette", "scout_probe":
			return "laser"
		_:
			return "arrow" if is_ranged else "clash"


static func _projectile_color(style: String) -> Color:
	match style:
		"greek_fire", "fireball":
			return Color(1.0, 0.56, 0.14)
		"cannonball":
			return Color(0.98, 0.72, 0.24)
		"boulder":
			return Color(0.84, 0.78, 0.68)
		"musket":
			return Color(1.0, 0.86, 0.42)
		"railgun":
			return Color(0.24, 0.90, 1.0)
		"plasma":
			return Color(1.0, 0.68, 0.18)
		"laser":
			return Color(1.0, 0.34, 0.26)
		_:
			return Color(0.98, 0.94, 0.76)


func _acquire_pooled_city_sprite(idx: int) -> Sprite2D:
	while _city_sprite_pool.size() <= idx:
		var sp: Sprite2D = Sprite2D.new()
		sp.centered = true
		sp.visible = false
		city_sprites_layer.add_child(sp)
		_city_sprite_pool.append(sp)
	return _city_sprite_pool[idx]


static func _city_tier_scale(tier_id: String) -> float:
	if tier_id.ends_with("_pop1"):
		return 0.39
	if tier_id.ends_with("_pop4"):
		return 0.43
	if tier_id.ends_with("_pop7"):
		return 0.47
	match tier_id:
		"city_pop1":
			return 0.36
		"city_pop3":
			return 0.39
		"city_pop5":
			return 0.42
		"city_pop8":
			return 0.44
		"city_capital":
			return 0.45
		"city_pop12":
			return 0.46
		_:
			return 0.40


func _acquire_pooled_city_wrap_clone(idx: int) -> Sprite2D:
	while _city_wrap_clone_pool.size() <= idx:
		var sp: Sprite2D = Sprite2D.new()
		sp.centered = true
		sp.visible = false
		city_sprites_layer.add_child(sp)
		_city_wrap_clone_pool.append(sp)
	return _city_wrap_clone_pool[idx]


func _sync_city_wrap_clones() -> void:
	for sp_c: Sprite2D in _city_wrap_clone_pool:
		sp_c.visible = false
	if _wrap_offsets.size() <= 1:
		return
	var c_idx: int = 0
	for vis: Dictionary in _active_city_visuals:
		var src: Sprite2D = vis.get("sprite", null) as Sprite2D
		if src == null or not src.visible:
			continue
		for oi: int in range(1, _wrap_offsets.size()):
			var off: Vector2 = _wrap_offsets[oi]
			var cl: Sprite2D = _acquire_pooled_city_wrap_clone(c_idx)
			cl.texture = src.texture
			cl.material = src.material
			cl.scale = src.scale
			cl.offset = src.offset
			cl.position = src.position + off
			cl.modulate = src.modulate
			cl.visible = true
			c_idx += 1


func _rebuild_city_visuals() -> void:
	_active_city_visuals.clear()
	if city_sprites_layer == null:
		return
	for sp: Sprite2D in _city_sprite_pool:
		sp.visible = false
	for sp_c: Sprite2D in _city_wrap_clone_pool:
		sp_c.visible = false
	if _state == null or _ruleset == null or terrain_layer == null or terrain_layer.tile_set == null:
		return
	if semantic_tier == "atlas" or semantic_tier == "city" or not _structure_sprites.has_any_city_sprites():
		return

	var pool_idx: int = 0
	for city_var: Variant in _state.cities.values():
		var city: Dictionary = city_var as Dictionary
		var ccell: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
		var ctile: Dictionary = _state.get_tile(ccell)
		if not _viewer_nation_id.is_empty() and not (ctile["explored_by"] as Array).has(_viewer_nation_id):
			continue
		var pop: int = int(city.get("population", 1))
		var is_cap: bool = bool(city.get("is_capital", false))
		var origin_cs: String = str(city.get("origin_city_state_id", ""))
		var cdata: Dictionary = {}
		if not origin_cs.is_empty() and _structure_sprites.has_city_state_sprites(origin_cs):
			cdata = _structure_sprites.get_city_state_sprite_data(origin_cs, pop)
		else:
			cdata = _structure_sprites.get_city_sprite_data(pop, is_cap)
		if cdata.is_empty():
			continue
		var tex: Texture2D = cdata.get("texture", null) as Texture2D
		if tex == null:
			continue
		var tier_id: String = str(cdata.get("tier_id", "city_pop1"))
		var mask_tex: Texture2D = cdata.get("mask", null) as Texture2D
		var cnid: String = str(city["nation_id"])
		var ncol: Color = _cached_nation_colors.get(cnid, Color(0.18, 0.46, 0.92)) as Color
		var nacc: Color = _cached_nation_accents.get(cnid, Color(0.12, 0.16, 0.25)) as Color
		var is_vis: bool = _viewer_nation_id.is_empty() or cnid == _viewer_nation_id or (ctile["visible_by"] as Array).has(_viewer_nation_id)

		var sp: Sprite2D = _acquire_pooled_city_sprite(pool_idx)
		sp.texture = tex
		sp.material = _structure_sprites.get_city_material(ncol, mask_tex, nacc) if mask_tex != null else null
		var sc: float = _city_tier_scale(tier_id)
		sp.scale = Vector2(sc, sc)
		sp.position = _cell_center(ccell) + Vector2(0.0, 2.0)
		sp.modulate = Color.WHITE if is_vis else Color(0.68, 0.70, 0.76, 1.0)
		sp.visible = true

		_active_city_visuals.append({
			"city_id": str(city["id"]),
			"tier_id": tier_id,
			"population": pop,
			"is_capital": is_cap,
			"is_city_state": not origin_cs.is_empty(),
			"sprite": sp,
		})
		pool_idx += 1

	# Dedicated pop-wise hand-inked sprites for all explored Independent City-States!
	if _state.is_mechanic_enabled("city_states", _ruleset, true) and not _state.city_states.is_empty():
		for cs_v: Variant in _state.city_states.values():
			var cs: Dictionary = cs_v as Dictionary
			if bool(cs.get("annexed", false)):
				continue
			var cs_cell: Vector2i = Vector2i(int(cs.get("x", 0)), int(cs.get("y", 0)))
			var cs_tile: Dictionary = _state.get_tile(cs_cell)
			if not _viewer_nation_id.is_empty() and not (cs_tile.get("explored_by", []) as Array).has(_viewer_nation_id):
				continue
			var def_id: String = str(cs.get("def_id", ""))
			var cs_pop: int = maxi(1, int(cs.get("population", 1)))
			var cs_data: Dictionary = _structure_sprites.get_city_state_sprite_data(def_id, cs_pop)
			if cs_data.is_empty():
				continue
			var cs_tex: Texture2D = cs_data.get("texture", null) as Texture2D
			if cs_tex == null:
				continue
			var cs_tier: String = str(cs_data.get("tier_id", "cs_%s_pop1" % def_id))
			var cs_vis: bool = _viewer_nation_id.is_empty() or (cs_tile.get("visible_by", []) as Array).has(_viewer_nation_id)
			var sp_cs: Sprite2D = _acquire_pooled_city_sprite(pool_idx)
			sp_cs.texture = cs_tex
			sp_cs.material = null
			var cs_sc: float = _city_tier_scale(cs_tier)
			sp_cs.scale = Vector2(cs_sc, cs_sc)
			sp_cs.position = _cell_center(cs_cell) + Vector2(0.0, 2.0)
			sp_cs.modulate = Color.WHITE if cs_vis else Color(0.70, 0.72, 0.78, 1.0)
			sp_cs.visible = true

			_active_city_visuals.append({
				"city_id": str(cs.get("id", "")),
				"def_id": def_id,
				"tier_id": cs_tier,
				"population": cs_pop,
				"is_capital": false,
				"is_city_state": true,
				"sprite": sp_cs,
			})
			pool_idx += 1

	_sync_city_wrap_clones()


func _acquire_pooled_sprite(idx: int) -> Sprite2D:
	while _sprite_pool.size() <= idx:
		var sp: Sprite2D = Sprite2D.new()
		sp.centered = true
		sp.offset = Vector2(0.0, -78.0) # Anchors grounded boot/hoof/wheel baseline (y=174 in 192x192) onto position!
		sp.visible = false
		unit_sprites_layer.add_child(sp)
		_sprite_pool.append(sp)
	return _sprite_pool[idx]


func _find_visual_pos_for_unit(unit_id: String, fallback: Vector2) -> Vector2:
	for vis: Dictionary in _active_unit_visuals:
		var uid: String = str(vis.get("unit_id", ""))
		if uid == unit_id:
			var sp: Sprite2D = vis.get("sprite", null) as Sprite2D
			if sp != null:
				return sp.position
			return vis["base_pos"] as Vector2
		var grp_ids: Array = vis.get("group_ids", []) as Array
		if grp_ids.has(unit_id):
			var sp2: Sprite2D = vis.get("sprite", null) as Sprite2D
			if sp2 != null:
				return sp2.position
			return vis["base_pos"] as Vector2
	return fallback + Vector2(0.0, 20.0)


func _rebuild_unit_visuals() -> void:
	_active_unit_visuals.clear()
	if unit_sprites_layer == null:
		return
	for sp: Sprite2D in _sprite_pool:
		sp.visible = false
	for sp_uc: Sprite2D in _unit_wrap_clone_pool:
		sp_uc.visible = false
	if _state == null or _ruleset == null or terrain_layer == null or terrain_layer.tile_set == null:
		_request_unit_vfx_redraw()
		return

	var is_atlas: bool = (semantic_tier == "atlas")
	var is_city_zoom: bool = (semantic_tier == "city")
	var is_tactical: bool = (semantic_tier == "tactical")
	if is_atlas:
		_request_unit_vfx_redraw()
		return

	var hex_combat_groups: Dictionary = {}
	var hex_civilians: Dictionary = {}
	for unit_var: Variant in _state.units.values():
		var unit: Dictionary = unit_var as Dictionary
		var type_id: String = str(unit["type_id"])
		var is_hero_u: bool = bool(unit.get("is_hero", false))
		var hero_id_u: String = str(unit.get("hero_id", type_id))
		var has_sp_u: bool = _unit_sprites.has_unit_sprite(type_id) or (is_hero_u and _structure_sprites.has_hero_sprite(hero_id_u))
		if not has_sp_u:
			continue
		var ucell: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
		var utile: Dictionary = _state.get_tile(ucell)
		var is_mine: bool = str(unit["nation_id"]) == _viewer_nation_id
		var visible: bool = _viewer_nation_id.is_empty() or is_mine or (utile["visible_by"] as Array).has(_viewer_nation_id)
		if not visible:
			continue
		var udef: Dictionary = _ruleset.get_unit(type_id)
		if str(udef.get("role", "combat")) == "civilian" and not is_hero_u:
			if not hex_civilians.has(ucell):
				hex_civilians[ucell] = []
			(hex_civilians[ucell] as Array).append(unit)
		else:
			if not hex_combat_groups.has(ucell):
				hex_combat_groups[ucell] = []
			(hex_combat_groups[ucell] as Array).append(unit)

	var pool_idx: int = 0
	var live_uids_drawn: Dictionary = {}

	# 1. Combat Armies & Great Heroes (Single bold hero in Operational, fanned combined-arms heroes in Tactical!)
	for ucell_var: Variant in hex_combat_groups.keys():
		var ucell: Vector2i = ucell_var as Vector2i
		var group: Array = hex_combat_groups[ucell] as Array
		if group.is_empty():
			continue
		var has_city: bool = not _state.get_city_at(ucell).is_empty()
		var has_civ: bool = hex_civilians.has(ucell)
		var center: Vector2 = _cell_center(ucell)
		var anchor: Vector2 = center + Vector2(28.0, 34.0) if (is_city_zoom and has_city) else (center + Vector2(-5.0, 14.0) if has_civ else center + Vector2(0.0, 16.0))

		if is_tactical and group.size() > 1:
			var spacing: float = 19.0 if group.size() <= 3 else 15.0
			var start_x: float = anchor.x - (float(group.size() - 1) * spacing) * 0.5
			for i: int in range(group.size()):
				var u: Dictionary = group[i] as Dictionary
				var upos: Vector2 = Vector2(start_x + float(i) * spacing, anchor.y + (-3.0 if (i % 2) == 0 else 3.0))
				var sc: float = 0.22 if is_city_zoom else (0.24 if group.size() <= 2 else 0.21)
				_register_unit_visual(pool_idx, u, [u], upos, sc, false)
				live_uids_drawn[str(u["id"])] = true
				pool_idx += 1
		else:
			var lead: Dictionary = group[0] as Dictionary
			for gv_h: Variant in group:
				var gh: Dictionary = gv_h as Dictionary
				if bool(gh.get("is_hero", false)):
					lead = gh
					break
			if not selected_unit_id.is_empty():
				for gv_sel: Variant in group:
					var gu: Dictionary = gv_sel as Dictionary
					if str(gu["id"]) == selected_unit_id:
						lead = gu
						break
			var sc: float = 0.21 if (is_city_zoom and has_city) else 0.30
			_register_unit_visual(pool_idx, lead, group, anchor, sc, false)
			for gv: Variant in group:
				live_uids_drawn[str((gv as Dictionary)["id"])] = true
			pool_idx += 1

	# 2. Civilians (Settlers & Builders — crisp centered figure when alone, neatly offset when escorted!)
	for ucell_var: Variant in hex_civilians.keys():
		var ucell: Vector2i = ucell_var as Vector2i
		var civs: Array = hex_civilians[ucell] as Array
		var has_city: bool = not _state.get_city_at(ucell).is_empty()
		var has_combat: bool = hex_combat_groups.has(ucell)
		var center: Vector2 = _cell_center(ucell)
		for i: int in range(civs.size()):
			var u: Dictionary = civs[i] as Dictionary
			var pos: Vector2
			var sc: float
			if is_city_zoom and has_city:
				pos = center + Vector2(-24.0 + float(i) * 12.0, 34.0)
				sc = 0.20
			elif has_combat:
				pos = center + Vector2(15.0 + float(i) * 9.0, 19.0)
				sc = 0.22
			else:
				pos = center + Vector2(float(i) * 12.0, 16.0)
				sc = 0.28
			_register_unit_visual(pool_idx, u, [u], pos, sc, true)
			live_uids_drawn[str(u["id"])] = true
			pool_idx += 1

	# 3. Ephemeral attack/action ghosts (e.g., unit destroyed in clash or Builder's final charge!)
	for aid_v: Variant in _unit_attack_anims.keys():
		var aid: String = str(aid_v)
		if live_uids_drawn.has(aid):
			continue
		var anim: Dictionary = _unit_attack_anims[aid] as Dictionary
		var atype: String = str(anim.get("type_id", ""))
		if atype.is_empty() or not _unit_sprites.has_unit_sprite(atype):
			continue
		var sp: Sprite2D = _acquire_pooled_sprite(pool_idx)
		sp.visible = true
		sp.z_index = 0
		var nid: String = str(anim.get("nation_id", ""))
		var udef: Dictionary = _ruleset.get_unit(atype)
		_active_unit_visuals.append({
			"unit_id": aid,
			"group_ids": [aid],
			"type_id": atype,
			"nation_id": nid,
			"base_pos": (anim["from_pos"] as Vector2) + Vector2(0.0, 16.0),
			"base_scale": 0.30,
			"phase": float(aid.hash() % 628) * 0.01,
			"is_naval": str(udef.get("domain", "land")) == "naval",
			"is_space": str(udef.get("domain", "land")) == "space",
			"is_civilian": str(udef.get("role", "combat")) == "civilian",
			"is_hero": false,
			"hero_id": "",
			"auto_improve": false,
			"is_ephemeral": true,
			"sprite": sp,
			"stack_size": 1,
			"hp_ratio": 0.0,
			"max_promos": 0,
			"stance": "balanced",
			"any_ready": false,
			"any_promo": false,
			"any_auto": false,
			"any_sleeping": false,
			"charges": -1,
		})
		pool_idx += 1

	_apply_unit_sprite_transforms()
	_request_unit_vfx_redraw()


func _register_unit_visual(
	pool_idx: int,
	lead: Dictionary,
	group: Array,
	base_pos: Vector2,
	base_scale: float,
	is_civilian: bool
) -> void:
	var uid: String = str(lead["id"])
	var type_id: String = str(lead["type_id"])
	var nid: String = str(lead["nation_id"])
	var is_mine: bool = (nid == _viewer_nation_id)
	var udef: Dictionary = _ruleset.get_unit(type_id)

	var any_ready: bool = false
	var any_promo: bool = false
	var any_sleeping: bool = false
	var any_auto: bool = false
	var max_promos: int = 0
	var total_hp: int = 0
	var total_max_hp: int = 0
	var group_ids: Array[String] = []
	for gv: Variant in group:
		var u: Dictionary = gv as Dictionary
		group_ids.append(str(u["id"]))
		var is_sleep: bool = bool(u.get("sleeping", false))
		var is_skip: bool = bool(u.get("skipped_turn", false))
		var is_auto_exp: bool = bool(u.get("auto_explore", false)) or bool(u.get("auto_improve", false))
		var has_target: bool = not (u.get("move_target", []) as Array).is_empty()
		if is_sleep:
			any_sleeping = true
		if is_auto_exp or has_target:
			any_auto = true
		if is_mine and float(u["moves_left"]) > 0.001 and not bool(u.get("fortified", false)) and not bool(u.get("acted_this_turn", false)) and not is_sleep and not is_skip and not is_auto_exp and not has_target:
			any_ready = true
		if not is_civilian and is_mine and not CommandProcessor.get_available_promotions_for_unit(_ruleset, u).is_empty():
			any_promo = true
		max_promos = maxi(max_promos, (u.get("promotions", []) as Array).size())
		total_hp += int(u["hp"])
		total_max_hp += maxi(1, int(u["max_hp"]))

	var sp: Sprite2D = _acquire_pooled_sprite(pool_idx)
	sp.visible = true
	var is_hero_v: bool = bool(lead.get("is_hero", false))
	sp.z_index = 5 if is_hero_v else 0
	_active_unit_visuals.append({
		"unit_id": uid,
		"group_ids": group_ids,
		"type_id": type_id,
		"nation_id": nid,
		"base_pos": base_pos,
		"base_scale": base_scale,
		"phase": float(absi(uid.hash()) % 628) * 0.01,
		"is_naval": str(udef.get("domain", "land")) == "naval",
		"is_space": str(udef.get("domain", "land")) == "space",
		"is_civilian": is_civilian,
		"is_hero": is_hero_v,
		"hero_id": str(lead.get("hero_id", type_id)) if is_hero_v else "",
		"auto_improve": is_mine and bool(lead.get("auto_improve", false)),
		"is_ephemeral": false,
		"sprite": sp,
		"stack_size": group.size(),
		"hp_ratio": clampf(float(total_hp) / float(maxi(1, total_max_hp)), 0.0, 1.0),
		"max_promos": max_promos,
		"stance": str(lead.get("stance", "balanced")),
		"any_ready": any_ready,
		"any_promo": any_promo,
		"any_auto": is_mine and any_auto,
		"any_sleeping": is_mine and any_sleeping,
		"charges": int(lead.get("charges", -1)),
		"has_move_target": is_mine and not (lead.get("move_target", []) as Array).is_empty(),
	})


func _step_unit_animations(delta: float) -> void:
	var need_vfx_redraw: bool = false
	var need_rebuild: bool = false

	# Advance Fighting/Attack animations
	if not _unit_attack_anims.is_empty():
		need_vfx_redraw = true
		var done_atk: Array[String] = []
		for uid_v: Variant in _unit_attack_anims.keys():
			var uid: String = str(uid_v)
			var anim: Dictionary = _unit_attack_anims[uid] as Dictionary
			anim["age"] = float(anim["age"]) + delta
			if float(anim["age"]) >= float(anim["delay"]) + float(anim["dur"]):
				done_atk.append(uid)
		for uid: String in done_atk:
			_unit_attack_anims.erase(uid)
			if _state == null or not _state.units.has(uid):
				need_rebuild = true

	# Advance Move hop animations
	if not _unit_move_anims.is_empty():
		need_vfx_redraw = true
		var done_mv: Array[String] = []
		for uid_v: Variant in _unit_move_anims.keys():
			var uid: String = str(uid_v)
			var anim: Dictionary = _unit_move_anims[uid] as Dictionary
			anim["age"] = float(anim["age"]) + delta
			if float(anim["age"]) >= float(anim["dur"]):
				done_mv.append(uid)
		for uid: String in done_mv:
			_unit_move_anims.erase(uid)

	# Advance Projectiles
	if not _projectiles.is_empty():
		need_vfx_redraw = true
		var keep_p: Array[Dictionary] = []
		for p: Dictionary in _projectiles:
			p["age"] = float(p["age"]) + delta
			if float(p["age"]) < float(p["dur"]):
				keep_p.append(p)
		_projectiles = keep_p

	# Advance Impact Bursts
	if not _impact_bursts.is_empty():
		need_vfx_redraw = true
		var keep_b: Array[Dictionary] = []
		for b: Dictionary in _impact_bursts:
			b["age"] = float(b["age"]) + delta
			if float(b["age"]) < float(b["dur"]):
				keep_b.append(b)
		_impact_bursts = keep_b

	if need_rebuild:
		_rebuild_unit_visuals()
	elif not _active_unit_visuals.is_empty():
		_apply_unit_sprite_transforms()

	if need_vfx_redraw:
		_request_unit_vfx_redraw()


func _apply_unit_sprite_transforms() -> void:
	for vis: Dictionary in _active_unit_visuals:
		var sp: Sprite2D = vis["sprite"] as Sprite2D
		if sp == null:
			continue
		var uid: String = str(vis["unit_id"])
		var type_id: String = str(vis["type_id"])
		var nid: String = str(vis["nation_id"])
		var base_pos: Vector2 = vis["base_pos"] as Vector2
		var base_sc: float = float(vis["base_scale"])
		var phase: float = float(vis["phase"])
		var is_naval: bool = bool(vis["is_naval"])
		var is_space: bool = bool(vis.get("is_space", false))

		# Check if this unit (or any unit in its stacked group) has an active attack animation
		var active_atk: Dictionary = {}
		if _unit_attack_anims.has(uid):
			active_atk = _unit_attack_anims[uid] as Dictionary
		else:
			for gid_v: Variant in vis.get("group_ids", []):
				var gid: String = str(gid_v)
				if _unit_attack_anims.has(gid):
					active_atk = _unit_attack_anims[gid] as Dictionary
					break

		var pose: String = "idle"
		var facing_west: bool = get_unit_facing_west(uid)
		var pos: Vector2 = base_pos
		var sx: float = base_sc
		var sy: float = base_sc
		var rot: float = 0.0
		var alpha: float = 1.0

		if not active_atk.is_empty():
			var local_t: float = float(active_atk["age"]) - float(active_atk["delay"])
			var dur: float = maxf(0.05, float(active_atk["dur"]))
			facing_west = bool(active_atk["facing_west"])
			if local_t >= 0.0:
				var u_prog: float = clampf(local_t / dur, 0.0, 1.0)
				pose = "attack"
				var from_p: Vector2 = active_atk["from_pos"] as Vector2
				var tgt_p: Vector2 = active_atk["target_pos"] as Vector2
				var delta_v: Vector2 = tgt_p - from_p
				if bool(active_atk["is_ranged"]) or is_space:
					# Deliberate draw & firing recoil hold
					var kick: float = sin(u_prog * PI)
					var kick_dir: float = 1.0 if facing_west else -1.0
					pos = base_pos + Vector2(kick_dir * 4.5 * kick, -2.0 * kick)
					sx = base_sc * (1.0 + 0.06 * kick)
					sy = base_sc * (1.0 - 0.03 * kick)
				else:
					# Weighty melee lunge: strike forward (0..0.38), crisp clash hold (0.38..0.54), smooth return (0.54..1.0)
					var lunge: float = 1.0
					if u_prog < 0.38:
						lunge = sin(clampf(u_prog / 0.38, 0.0, 1.0) * PI * 0.5)
					elif u_prog > 0.54:
						lunge = cos(clampf((u_prog - 0.54) / 0.46, 0.0, 1.0) * PI * 0.5)
					pos = base_pos + delta_v * (0.42 * lunge) + Vector2(0.0, -6.5 * lunge)
					sx = base_sc * (1.0 + 0.08 * lunge)
					sy = base_sc * (1.0 + 0.04 * lunge)
				if bool(vis.get("is_ephemeral", false)):
					alpha = clampf(1.0 - maxf(0.0, (u_prog - 0.58) / 0.42), 0.0, 1.0)
		elif _unit_move_anims.has(uid):
			var mv: Dictionary = _unit_move_anims[uid] as Dictionary
			var mp: float = clampf(float(mv["age"]) / maxf(0.04, float(mv["dur"])), 0.0, 1.0)
			var smooth: float = mp * mp * (3.0 - 2.0 * mp)
			var delta_to_from: Vector2 = (mv["from_pos"] as Vector2) - (mv["to_pos"] as Vector2)
			var hop: float = 0.0 if is_space else sin(mp * PI) * (3.5 if is_naval else 9.0)
			pos = base_pos + delta_to_from * (1.0 - smooth) + Vector2(0.0, -hop)
			if not is_space:
				sx = base_sc * (1.0 + 0.04 * sin(mp * PI))
				sy = base_sc * (1.0 - 0.03 * sin(mp * PI))
		else:
			# Alive subtle Idle breathing / nautical bobbing / zero-G orbital hover (East or West!)
			var breath: float = sin(_anim_clock * (1.8 if is_space else (2.2 if is_naval else 2.7)) + phase)
			if is_space:
				pos = base_pos + Vector2(0.0, breath * 2.0 - 1.5)
				rot = breath * 0.016
			elif is_naval:
				pos = base_pos + Vector2(0.0, breath * 1.4)
				rot = breath * 0.024
			else:
				sx = base_sc * (1.0 - 0.014 * breath)
				sy = base_sc * (1.0 + 0.026 * breath)

		var is_hero_vis: bool = bool(vis.get("is_hero", false))
		var hero_id_vis: String = str(vis.get("hero_id", ""))
		if is_hero_vis and _structure_sprites.has_hero_sprite(hero_id_vis):
			var htex: Texture2D = _structure_sprites.get_hero_texture(hero_id_vis)
			if sp.texture != htex:
				sp.texture = htex
			sp.flip_h = facing_west
			if sp.material != null:
				sp.material = null
			sx *= 1.48
			sy *= 1.48
		else:
			var pdata: Dictionary = _unit_sprites.get_pose_data(type_id, pose, facing_west)
			if not pdata.is_empty():
				var tex: Texture2D = pdata["texture"] as Texture2D
				var mask_tex: Texture2D = pdata.get("mask", null) as Texture2D
				if sp.texture != tex:
					sp.texture = tex
				sp.flip_h = bool(pdata["flip_h"])
				var ncol: Color = _cached_nation_colors.get(nid, Color(0.18, 0.46, 0.92)) as Color
				var nacc: Color = _cached_nation_accents.get(nid, Color(0.12, 0.16, 0.25)) as Color
				var mat: ShaderMaterial = _unit_sprites.get_nation_material(ncol, mask_tex, nacc)
				if sp.material != mat:
					sp.material = mat
		sp.z_index = 5 if is_hero_vis else 0
		sp.position = pos
		sp.scale = Vector2(sx, sy)
		sp.rotation = rot
		sp.modulate = Color(1.0, 1.0, 1.0, alpha)

	for sp_u0: Sprite2D in _unit_wrap_clone_pool:
		sp_u0.visible = false
	if _wrap_offsets.size() > 1 and unit_sprites_layer != null:
		var u_cidx: int = 0
		for vis_u: Dictionary in _active_unit_visuals:
			var src_u: Sprite2D = vis_u.get("sprite", null) as Sprite2D
			if src_u == null or not src_u.visible:
				continue
			for oi: int in range(1, _wrap_offsets.size()):
				var off_u: Vector2 = _wrap_offsets[oi]
				while _unit_wrap_clone_pool.size() <= u_cidx:
					var usp: Sprite2D = Sprite2D.new()
					usp.centered = true
					usp.offset = Vector2(0.0, -78.0)
					usp.visible = false
					unit_sprites_layer.add_child(usp)
					_unit_wrap_clone_pool.append(usp)
				var ucl: Sprite2D = _unit_wrap_clone_pool[u_cidx]
				ucl.texture = src_u.texture
				ucl.flip_h = src_u.flip_h
				ucl.material = src_u.material
				ucl.z_index = src_u.z_index
				ucl.position = src_u.position + off_u
				ucl.scale = src_u.scale
				ucl.rotation = src_u.rotation
				ucl.modulate = src_u.modulate
				ucl.visible = true
				u_cidx += 1


static func _crest_text_color(bg: Color) -> Color:
	var lum: float = bg.r * 0.299 + bg.g * 0.587 + bg.b * 0.114
	return Color(0.06, 0.07, 0.10, 0.98) if lum > 0.56 else Color(0.98, 0.97, 0.94, 0.98)


static func _shield_poly(c: Vector2, r: float) -> PackedVector2Array:
	var rx: float = r * 0.92
	return PackedVector2Array([
		c + Vector2(-rx, -r * 0.80),
		c + Vector2(rx, -r * 0.80),
		c + Vector2(rx, r * 0.16),
		c + Vector2(0.0, r * 1.06),
		c + Vector2(-rx, r * 0.16),
	])


func _is_nation_masked_from_viewer(nid: String) -> bool:
	if _state == null or _viewer_nation_id.is_empty() or nid.is_empty() or nid == _viewer_nation_id:
		return false
	var nd: Dictionary = _state.nations.get(nid, {}) as Dictionary
	if bool(nd.get("is_raider", false)):
		return false
	return not _state.has_met(_viewer_nation_id, nid)


func _draw_faction_crest(canvas: Node2D, center: Vector2, radius: float, primary: Color, accent: Color, emblem: String, nation_id: String = "", masked_unknown: bool = false) -> void:
	## Draws a crisp Hand-Inked Heraldic Faction Shield Crest (or neutral '?' crest for unmet civs),
	## falling back cleanly to a Two-Tone Vector Shield Crest for sprite-less total conversions!
	var crest_tex: Texture2D = null
	if _structure_sprites != null:
		if masked_unknown:
			crest_tex = _structure_sprites.get_unknown_crest_texture()
		elif not nation_id.is_empty():
			crest_tex = _structure_sprites.get_crest_texture(nation_id)
	if crest_tex != null:
		var sz: float = maxf(16.0, radius * 2.55)
		canvas.draw_circle(center + Vector2(0.0, 0.8), sz * 0.44, Color(0.03, 0.04, 0.07, 0.72))
		canvas.draw_texture_rect(crest_tex, Rect2(center - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz)), false)
		return
	var use_p: Color = Color(0.36, 0.42, 0.50) if masked_unknown else primary
	var use_a: Color = Color(0.14, 0.18, 0.24) if masked_unknown else accent
	var use_e: String = "?" if masked_unknown else emblem
	canvas.draw_colored_polygon(_shield_poly(center, radius + 1.6), Color(0.04, 0.05, 0.08, 0.96))
	canvas.draw_colored_polygon(_shield_poly(center, radius + 0.3), use_a)
	canvas.draw_colored_polygon(_shield_poly(center, maxf(2.0, radius - 1.5)), use_p)
	if not use_e.is_empty():
		var tcol: Color = _crest_text_color(use_p)
		var is_single: bool = use_e.length() <= 1
		var fs: int = (10 if radius >= 7.0 else 8) if is_single else (8 if radius >= 7.0 else 7)
		var off: Vector2 = Vector2(-4.2, 3.4) if is_single else (Vector2(-5.6, 2.9) if radius >= 7.0 else Vector2(-4.9, 2.7))
		canvas.draw_string(_font, center + off, use_e, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tcol)


func _draw_living_map_vfx(canvas: Node2D) -> void:
	## Lightweight Living Map Micro-VFX (zero terrain redraws; respects reduce_motion setting!):
	## 1. Gentle sunlit Coast/Ocean water shimmer wave glints
	## 2. Warm flickering Raider Camp campfire embers & drifting sparks
	## 3. Animated Trade Caravan tokens gliding along active Trade Routes
	var is_atlas: bool = (semantic_tier == "atlas")
	var t_clk: float = 0.0 if reduce_motion else _anim_clock

	# 1. Sunlit Water Shimmer (Coast & Ocean, skipped in Atlas & Reduce Motion)
	if not is_atlas and not reduce_motion and not _cached_water_cells.is_empty():
		for wc: Dictionary in _cached_water_cells:
			var wpos: Vector2 = wc["pos"] as Vector2
			var ph: float = float(wc["phase"])
			var wave: float = sin(t_clk * 1.85 + ph)
			if wave > 0.15:
				var alpha: float = (wave - 0.15) * (0.28 if bool(wc["is_coast"]) else 0.20)
				var sx: float = cos(t_clk * 0.9 + ph) * 6.0
				var gcol: Color = Color(0.84, 0.95, 1.0, alpha)
				canvas.draw_line(wpos + Vector2(-10.0 + sx, -6.0), wpos + Vector2(2.0 + sx, -6.0), gcol, 1.6, false)
				canvas.draw_line(wpos + Vector2(-3.0 - sx * 0.7, 9.0), wpos + Vector2(9.0 - sx * 0.7, 9.0), Color(0.84, 0.95, 1.0, alpha * 0.75), 1.3, false)

	# 2. Raider Camp Campfire Ember Glow & Rising Wisps
	if not is_atlas and not _cached_raider_cells.is_empty():
		for rc_pos: Vector2 in _cached_raider_cells:
			var fire_p: Vector2 = rc_pos + Vector2(0.0, 2.0)
			var flicker: float = 0.78 + 0.22 * sin(t_clk * 7.5 + rc_pos.x * 0.1)
			canvas.draw_circle(fire_p, 8.5 * flicker, Color(1.0, 0.46, 0.10, 0.22 * flicker))
			canvas.draw_circle(fire_p, 4.2 * flicker, Color(1.0, 0.78, 0.24, 0.48 * flicker))
			if not reduce_motion:
				for sp_i: int in range(2):
					var cycle: float = fmod(t_clk * 0.75 + float(sp_i) * 0.5 + rc_pos.y * 0.01, 1.0)
					var ex: float = sin(cycle * TAU + float(sp_i) * 2.1) * 4.5
					var ey: float = -4.0 - cycle * 22.0
					var ea: float = (1.0 - cycle) * 0.85
					canvas.draw_circle(fire_p + Vector2(ex, ey), 1.8 * (1.0 - cycle * 0.4), Color(1.0, 0.68, 0.22, ea))

	# 3. Animated Trade Caravan Medallions gliding along active Trade Routes
	if not _cached_trade_segments.is_empty():
		for seg: Dictionary in _cached_trade_segments:
			var pa: Vector2 = seg["a"] as Vector2
			var pb: Vector2 = seg["b"] as Vector2
			var is_intl: bool = bool(seg["is_intl"])
			var ph: float = float(seg["phase"])
			var ping: float = 0.5 if reduce_motion else (0.5 - 0.5 * cos((t_clk * 0.26 + ph) * TAU))
			var cpos: Vector2 = pa.lerp(pb, ping)
			var bob: float = 0.0 if reduce_motion else sin(t_clk * 5.2 + ph * 6.0) * 1.8
			cpos.y += bob
			var rcol: Color = Color(1.0, 0.84, 0.28, 0.98) if is_intl else Color(0.42, 0.94, 0.66, 0.98)
			var cr: float = 7.5 if is_atlas else 6.2
			canvas.draw_circle(cpos + Vector2(0.0, 1.0), cr + 1.8, Color(0.05, 0.07, 0.11, 0.88))
			canvas.draw_circle(cpos, cr, rcol)
			canvas.draw_circle(cpos + Vector2(-1.4, -1.4), cr * 0.34, Color(1.0, 0.98, 0.90, 0.85))


func _draw_city_banners(canvas: Node2D) -> void:
	var is_atlas: bool = (semantic_tier == "atlas")
	if is_atlas:
		return
	var is_city_zoom: bool = (semantic_tier == "city")
	for city_var: Variant in _state.cities.values():
		var city: Dictionary = city_var as Dictionary
		var ccell: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
		var ctile: Dictionary = _state.get_tile(ccell)
		if not _viewer_nation_id.is_empty() and not (ctile["explored_by"] as Array).has(_viewer_nation_id):
			continue
		var center: Vector2 = _cell_center(ccell)
		var cnid: String = str(city["nation_id"])
		var masked: bool = _is_nation_masked_from_viewer(cnid)
		var ncol: Color = Color(0.42, 0.48, 0.56) if masked else (_cached_nation_colors.get(cnid, Color.YELLOW) as Color)
		var nacc: Color = _cached_nation_accents.get(cnid, Color(0.12, 0.16, 0.25)) as Color
		var nemb: String = str(_cached_nation_emblems.get(cnid, cnid.substr(0, 2).to_upper()))
		var ccache: Dictionary = _cached_cities.get(str(city["id"]), {}) as Dictionary
		var is_cap: bool = bool(city.get("is_capital", false))
		var enc_info: Dictionary = WorldSystems.get_city_encirclement_info(_state, _ruleset, city)
		var encircled: bool = bool(enc_info.get("besieged", false)) or bool(enc_info.get("breached", false))
		var besieged: bool = bool(ccache.get("besieged", false)) or encircled
		var cdef_val: int = int(ccache.get("defense", 10))

		var prefix: String = ""
		var puppet_tag: String = " (P)" if bool(city.get("is_puppet", false)) else ""
		var status_icon_ids: Array[String] = []
		if encircled:
			status_icon_ids.append("ic_fire")
		elif besieged:
			status_icon_ids.append("attack")
		if not masked and _state.is_mechanic_enabled("stability", _ruleset, true):
			var sband: String = str(ccache.get("stability_band", "stable"))
			if sband == "golden":
				status_icon_ids.append("ic_growth")
			elif sband == "unrest":
				status_icon_ids.append("ic_warning")
		var cname_disp: String = "Unmet City" if masked else str(city["name"])
		var label_text: String = "%s%s [%d]" % [cname_disp, puppet_tag, int(city["population"])]
		var def_txt: String = str(cdef_val)
		var lbl_w: float = _font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var def_w: float = _font.get_string_size(def_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var crest_pad: float = 24.0
		var cap_pad: float = 14.0 if is_cap else 0.0
		var def_pad: float = def_w + 20.0
		var st_pad: float = float(status_icon_ids.size()) * 15.0
		var banner_w: float = maxf(128.0, lbl_w + crest_pad + cap_pad + def_pad + st_pad + 16.0)
		var banner_y_off: float = -80.0 if is_city_zoom else -68.0
		var banner_rect: Rect2 = Rect2(center + Vector2(-banner_w * 0.5, banner_y_off), Vector2(banner_w, 23.0))
		canvas.draw_rect(banner_rect, Color(0.28, 0.06, 0.06, 0.94) if besieged else Color(0.11, 0.08, 0.05, 0.90))
		canvas.draw_line(banner_rect.position + Vector2(0.0, banner_rect.size.y), banner_rect.position + Vector2(banner_w, banner_rect.size.y), ncol, 2.0, false)
		_draw_faction_crest(canvas, banner_rect.position + Vector2(12.0, 11.5), 7.6, ncol, nacc, nemb, cnid, masked)
		var cur_x: float = banner_rect.position.x + 24.0
		if is_cap:
			_draw_map_icon(canvas, "star", Vector2(cur_x + 5.5, banner_rect.position.y + 11.5), 12.0, "★", Color(1.0, 0.86, 0.30))
			cur_x += 14.0
		canvas.draw_string(_font, Vector2(cur_x, banner_rect.position.y + 16.5), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.98, 0.95, 0.86))
		var rx_end: float = banner_rect.position.x + banner_w - 6.0
		for si_i: int in range(status_icon_ids.size() - 1, -1, -1):
			rx_end -= 14.0
			_draw_map_icon(canvas, status_icon_ids[si_i], Vector2(rx_end + 6.0, banner_rect.position.y + 11.5), 13.0, "!", Color(1.0, 0.86, 0.36))
		rx_end -= def_w + 16.0
		_draw_map_icon(canvas, "defense", Vector2(rx_end + 6.0, banner_rect.position.y + 11.5), 13.0, "D", Color(0.78, 0.88, 0.96))
		canvas.draw_string(_font, Vector2(rx_end + 14.0, banner_rect.position.y + 16.0), def_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.92, 0.94, 0.96))

		var prat: float = float(ccache.get("prod_ratio", -1.0))
		if prat >= 0.0 and not masked:
			canvas.draw_rect(Rect2(banner_rect.position + Vector2(0, 23), Vector2(banner_w, 3)), Color(0.12, 0.10, 0.08, 0.9))
			canvas.draw_rect(Rect2(banner_rect.position + Vector2(0, 23), Vector2(banner_w * prat, 3)), Color(0.95, 0.72, 0.24, 0.95))

		var chp_ratio: float = clampf(float(city["hp"]) / float(maxi(1, int(city["max_hp"]))), 0.0, 1.0)
		if chp_ratio < 0.999:
			var hp_rect: Rect2 = Rect2(banner_rect.position + Vector2(0, 24), Vector2(banner_w, 4))
			canvas.draw_rect(hp_rect, Color(0.08, 0.08, 0.10, 0.95))
			canvas.draw_rect(Rect2(hp_rect.position, Vector2(banner_w * chp_ratio, 4)), Color(0.25, 0.9, 0.45) if chp_ratio > 0.5 else Color(0.95, 0.3, 0.25))

	# Independent City-States (strictly hidden under fog of war!)
	if _state.is_mechanic_enabled("city_states", _ruleset, true) and not _state.city_states.is_empty():
		var cs_type_icons: Dictionary = {"mercantile": "gold", "scientific": "science", "militaristic": "attack", "maritime": "ic_anchor"}
		for cs_v: Variant in _state.city_states.values():
			var cs: Dictionary = cs_v as Dictionary
			if bool(cs.get("annexed", false)):
				continue
			var cs_cell: Vector2i = Vector2i(int(cs.get("x", 0)), int(cs.get("y", 0)))
			var cs_tile: Dictionary = _state.get_tile(cs_cell)
			if not _viewer_nation_id.is_empty() and not (cs_tile.get("explored_by", []) as Array).has(_viewer_nation_id):
				continue
			var center_cs: Vector2 = _cell_center(cs_cell)
			var cs_col: Color = Color.from_string(str(cs.get("color", "#eab308")), Color(0.92, 0.74, 0.20))
			var cs_type_s: String = str(cs.get("cs_type", "mercantile"))
			var cs_ic_id: String = str(cs_type_icons.get(cs_type_s, "ic_fortress"))
			var suz_id: String = str(cs.get("suzerain_id", ""))
			var suz_emb: String = ""
			if not suz_id.is_empty():
				var suz_masked: bool = _is_nation_masked_from_viewer(suz_id)
				suz_emb = "?" if suz_masked else str((_state.nations.get(suz_id, {}) as Dictionary).get("emblem", "★"))
			var def_id: String = str(cs.get("def_id", ""))
			var cs_pop: int = maxi(1, int(cs.get("population", 1)))
			# Only draw fallback stone medallion if this mod does NOT supply dedicated City-State city sprites
			if not _structure_sprites.has_city_state_sprites(def_id):
				canvas.draw_circle(center_cs, 18.0, Color(0.11, 0.08, 0.05, 0.92))
				canvas.draw_arc(center_cs, 18.0, 0.0, TAU, 24, cs_col, 2.5, true)
				_draw_map_icon(canvas, cs_ic_id, center_cs, 20.0, str(cs.get("emblem", "CS")), Color(0.99, 0.97, 0.90))
			var cs_lbl: String = "%s [%d]" % [str(cs.get("name", "City-State")), cs_pop]
			var cs_lbl_w: float = _font.get_string_size(cs_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			var suz_w: float = _font.get_string_size(suz_emb, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x if not suz_id.is_empty() else 0.0
			var suz_extra: float = (20.0 + suz_w) if not suz_id.is_empty() else 0.0
			var bw: float = maxf(118.0, cs_lbl_w + 30.0 + suz_extra)
			var brect: Rect2 = Rect2(center_cs + Vector2(-bw * 0.5, -52.0), Vector2(bw, 21.0))
			canvas.draw_rect(brect, Color(0.12, 0.09, 0.06, 0.90))
			canvas.draw_line(brect.position + Vector2(0.0, brect.size.y), brect.position + Vector2(bw, brect.size.y), cs_col, 2.0, false)
			_draw_map_icon(canvas, cs_ic_id, brect.position + Vector2(11.0, 10.5), 14.0, "CS", cs_col)
			canvas.draw_string(_font, brect.position + Vector2(21.0, 15.0), cs_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.98, 0.94, 0.82))
			if not suz_id.is_empty():
				var sx_c: float = brect.position.x + bw - suz_extra
				_draw_map_icon(canvas, "ic_crown", Vector2(sx_c + 7.0, brect.position.y + 10.5), 13.0, "K", Color(1.0, 0.86, 0.30))
				canvas.draw_string(_font, Vector2(sx_c + 15.0, brect.position.y + 15.0), suz_emb, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.90, 0.44))


func _draw_map_icon(canvas: Node2D, icon_id: String, center_pos: Vector2, px: float, fallback_str: String, fallback_col: Color) -> void:
	var tex: Texture2D = _icons.get_icon(icon_id)
	if tex != null:
		canvas.draw_texture_rect(tex, Rect2(center_pos - Vector2(px * 0.5, px * 0.5), Vector2(px, px)), false, Color.WHITE)
	else:
		canvas.draw_string(_font, center_pos + Vector2(-px * 0.35, px * 0.32), fallback_str, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, int(roundf(px * 0.8))), fallback_col)


func _draw_city_banners_layer(canvas: Node2D) -> void:
	## Draws Living Map micro-VFX and City / City-State banners at z_index=7 — strictly BELOW units (z=20) & Great Heroes (z=25)!
	if _state == null or _ruleset == null or terrain_layer == null or terrain_layer.tile_set == null:
		return
	_draw_living_map_vfx(canvas)
	_draw_city_banners(canvas)


func _draw_unit_vfx(canvas: Node2D) -> void:
	if _state == null or _ruleset == null or terrain_layer == null or terrain_layer.tile_set == null:
		return

	# 1. Crisp compact badges (Hand-Inked Faction Shield Crest, HP bar, stack x#, ★ promos, Great Hero aura, stance, ready dot)
	for vis: Dictionary in _active_unit_visuals:
		if bool(vis.get("is_ephemeral", false)):
			continue
		var sp: Sprite2D = vis["sprite"] as Sprite2D
		if sp == null or not sp.visible:
			continue
		var anchor: Vector2 = sp.position
		var is_civ: bool = bool(vis["is_civilian"])
		var is_hero_v: bool = bool(vis.get("is_hero", false))
		var nid: String = str(vis["nation_id"])
		var masked_u: bool = _is_nation_masked_from_viewer(nid)
		var ncol: Color = _cached_nation_colors.get(nid, Color.YELLOW) as Color
		var nacc: Color = _cached_nation_accents.get(nid, Color(0.12, 0.16, 0.25)) as Color
		var nemb: String = str(_cached_nation_emblems.get(nid, nid.substr(0, 2).to_upper()))
		var sc: float = float(vis["base_scale"])
		var bar_w: float = 24.0 if sc < 0.26 else 29.0

		# Great Hero radiant golden aura ring, orbiting starlight & hand-drawn star crest!
		if is_hero_v:
			var pulse_h: float = 0.72 if reduce_motion else (0.65 + 0.35 * sin(_anim_clock * 3.0 + float(vis.get("phase", 0.0))))
			canvas.draw_arc(anchor + Vector2(0.0, -4.0), 25.0, 0.0, TAU, 28, Color(1.0, 0.84, 0.22, 0.55 * pulse_h), 2.8, true)
			canvas.draw_arc(anchor + Vector2(0.0, -4.0), 30.0, 0.0, TAU, 28, Color(1.0, 0.94, 0.55, 0.26 * pulse_h), 1.6, true)
			if not reduce_motion:
				for sk: int in range(3):
					var ang_s: float = _anim_clock * 1.9 + float(sk) * (TAU / 3.0)
					var orb_p: Vector2 = anchor + Vector2(cos(ang_s) * 24.0, -14.0 + sin(ang_s) * 10.0)
					canvas.draw_circle(orb_p, 2.4, Color(1.0, 0.95, 0.65, 0.90))
			var crown_p: Vector2 = anchor + Vector2(0.0, -44.0)
			canvas.draw_circle(crown_p, 9.5, Color(0.08, 0.06, 0.02, 0.94))
			canvas.draw_circle(crown_p, 7.6, Color(0.24, 0.16, 0.06, 0.96))
			_draw_map_icon(canvas, "star", crown_p, 13.0, "★", Color(1.0, 0.86, 0.24))

		if not is_civ:
			var hp_r: float = float(vis["hp_ratio"])
			var bar_p: Vector2 = anchor + Vector2(-bar_w * 0.5 + 3.5, 2.0)
			canvas.draw_rect(Rect2(bar_p - Vector2(1, 1), Vector2(bar_w + 2.0, 5.5)), Color(0.05, 0.07, 0.11, 0.94))
			var hp_c: Color = Color(0.24, 0.90, 0.42) if hp_r > 0.6 else (Color(0.96, 0.74, 0.16) if hp_r > 0.3 else Color(0.95, 0.26, 0.24))
			canvas.draw_rect(Rect2(bar_p, Vector2(bar_w * hp_r, 3.5)), hp_c)

			# Hand-Inked Heraldic Faction Shield Crest beside HP bar!
			var crest_r: float = 6.6 if sc < 0.26 else 7.6
			_draw_faction_crest(canvas, bar_p + Vector2(-crest_r - 1.4, 1.8), crest_r, ncol, nacc, nemb, nid, masked_u)

			var stack_sz: int = int(vis["stack_size"])
			if stack_sz > 1:
				var sb: Vector2 = anchor + Vector2(bar_w * 0.5 + 7.0, -4.0)
				canvas.draw_circle(sb, 8.0, Color(0.06, 0.09, 0.14, 0.96))
				canvas.draw_circle(sb, 6.5, Color(0.98, 0.82, 0.22))
				canvas.draw_string(_font, sb + Vector2(-5.0, 3.5), "x%d" % stack_sz, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.05, 0.06, 0.09))

			var max_p: int = int(vis["max_promos"])
			if max_p > 0:
				var vb: Vector2 = anchor + Vector2(-bar_w * 0.5 - 8.0, -14.0)
				canvas.draw_circle(vb, 7.5, Color(0.06, 0.08, 0.13, 0.96))
				canvas.draw_circle(vb, 6.2, Color(0.98, 0.80, 0.18, 0.98))
				canvas.draw_string(_font, vb + Vector2(-5.0, 3.0), "L%d" % (max_p + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.06, 0.07, 0.10))

			var stance: String = str(vis["stance"])
			if stance == "fortify":
				_draw_map_icon(canvas, "defense", anchor + Vector2(-bar_w * 0.5 - 6.0, -31.0), 14.0, "🛡", Color(0.68, 0.90, 1.0))
			elif stance == "assault":
				_draw_map_icon(canvas, "attack", anchor + Vector2(-bar_w * 0.5 - 6.0, -31.0), 14.0, "⚔", Color(1.0, 0.48, 0.35))

			if bool(vis["any_ready"]):
				canvas.draw_circle(anchor + Vector2(bar_w * 0.5 + 4.0, -34.0), 4.8, Color(0.06, 0.10, 0.08, 0.92))
				canvas.draw_circle(anchor + Vector2(bar_w * 0.5 + 4.0, -34.0), 3.6, Color(0.25, 1.0, 0.55))
			elif bool(vis["any_auto"]):
				_draw_map_icon(canvas, "btn_explore", anchor + Vector2(bar_w * 0.5 + 4.0, -33.0), 14.0, "🧭", Color(0.32, 0.92, 1.0))
			elif bool(vis["any_sleeping"]):
				_draw_map_icon(canvas, "btn_sleep", anchor + Vector2(bar_w * 0.5 + 4.0, -33.0), 14.0, "Z", Color(0.74, 0.84, 1.0))
			if bool(vis["any_promo"]):
				canvas.draw_circle(anchor + Vector2(-bar_w * 0.5 - 2.0, -34.0), 5.0, Color(1.0, 0.85, 0.15))
		else:
			# Compact Heraldic Faction Crest on civilians (Settlers, Builders, Colony Arks, Drones)
			_draw_faction_crest(canvas, anchor + Vector2(-13.0, 1.0), 7.2, ncol, nacc, nemb, nid, masked_u)
			var ch: int = int(vis["charges"])
			if ch > 0:
				var cb: Vector2 = anchor + Vector2(14.0, -2.0)
				canvas.draw_circle(cb, 7.0, Color(0.07, 0.10, 0.14, 0.95))
				canvas.draw_string(_font, cb + Vector2(-3.5, 3.5), str(ch), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.98, 0.92, 0.45))
			if bool(vis["any_ready"]):
				canvas.draw_circle(anchor + Vector2(14.0, -30.0), 4.5, Color(0.06, 0.10, 0.08, 0.92))
				canvas.draw_circle(anchor + Vector2(14.0, -30.0), 3.4, Color(0.25, 1.0, 0.55))
			elif bool(vis.get("auto_improve", false)):
				_draw_map_icon(canvas, "ic_auto_work", anchor + Vector2(14.0, -31.0), 15.0, "⚙", Color(0.35, 0.95, 0.80))
			elif bool(vis.get("has_move_target", false)):
				_draw_map_icon(canvas, "ic_rally", anchor + Vector2(14.0, -31.0), 14.0, "🚩", Color(0.32, 0.92, 1.0))
			elif bool(vis["any_sleeping"]):
				_draw_map_icon(canvas, "btn_sleep", anchor + Vector2(14.0, -31.0), 14.0, "Z", Color(0.74, 0.84, 1.0))

	# 2. Active Combat Projectiles (Arrows, Bolts, Boulders, Cannonballs, Fireballs, Greek Fire, Railguns, Plasma, Lasers!)
	for p: Dictionary in _projectiles:
		var t: float = clampf(float(p["age"]) / maxf(0.01, float(p["dur"])), 0.0, 1.0)
		var from_p: Vector2 = p["from"] as Vector2
		var to_p: Vector2 = p["to"] as Vector2
		var style: String = str(p["style"])
		var col: Color = p["color"] as Color
		var is_beam: bool = (style == "railgun" or style == "plasma" or style == "laser")
		var arc_h: float = 0.0 if is_beam else (34.0 if (style == "boulder" or style == "fireball") else (18.0 if (style == "arrow" or style == "bolt") else 6.0))
		var cur: Vector2 = from_p.lerp(to_p, t) + Vector2(0.0, -sin(t * PI) * arc_h)
		var prev_t: float = maxf(0.0, t - (0.28 if is_beam else 0.12))
		var prev: Vector2 = from_p.lerp(to_p, prev_t) + Vector2(0.0, -sin(prev_t * PI) * arc_h)

		if style == "railgun":
			canvas.draw_line(prev, cur, Color(col.r, col.g, col.b, 0.52), 7.5, false)
			canvas.draw_line(prev, cur, Color(0.88, 0.98, 1.0, 0.98), 2.8, false)
			canvas.draw_circle(cur, 4.8, col)
		elif style == "plasma":
			canvas.draw_line(prev, cur, Color(1.0, 0.45, 0.12, 0.65), 8.0, false)
			canvas.draw_circle(cur, 7.2, Color(1.0, 0.56, 0.14, 0.92))
			canvas.draw_circle(cur, 4.0, Color(1.0, 0.96, 0.72, 0.98))
		elif style == "laser":
			canvas.draw_line(prev, cur, Color(col.r, col.g, col.b, 0.65), 5.0, false)
			canvas.draw_line(prev, cur, Color(1.0, 0.92, 0.82, 0.98), 2.0, false)
			canvas.draw_circle(cur, 3.2, Color(1.0, 0.95, 0.85))
		elif style == "boulder":
			canvas.draw_line(prev, cur, Color(0.95, 0.90, 0.78, 0.45), 3.0, false)
			canvas.draw_circle(cur, 6.5, Color(0.18, 0.15, 0.12, 0.95))
			canvas.draw_circle(cur, 5.0, col)
		elif style == "fireball" or style == "greek_fire":
			canvas.draw_line(prev, cur, Color(1.0, 0.42, 0.10, 0.75), 6.0, false)
			canvas.draw_circle(cur, 7.5, Color(1.0, 0.38, 0.08, 0.90))
			canvas.draw_circle(cur, 4.2, Color(1.0, 0.92, 0.48, 0.98))
		elif style == "cannonball":
			canvas.draw_line(prev, cur, Color(0.95, 0.92, 0.85, 0.50), 4.0, false)
			canvas.draw_circle(cur, 5.5, Color(0.14, 0.15, 0.18, 0.98))
			canvas.draw_circle(cur + Vector2(-1.5, -1.5), 1.8, Color(0.75, 0.78, 0.84, 0.90))
		else:
			canvas.draw_line(prev, cur, Color(0.18, 0.12, 0.08, 0.90), 3.2, false)
			canvas.draw_line(prev, cur, col, 1.8, false)
			canvas.draw_circle(cur, 2.8, Color(1.0, 0.98, 0.88))

	# 3. Impact / Steel Clash / Spark Bursts
	for b: Dictionary in _impact_bursts:
		var age: float = float(b["age"])
		if age < 0.0:
			continue
		var t: float = clampf(age / maxf(0.01, float(b["dur"])), 0.0, 1.0)
		var pos: Vector2 = b["pos"] as Vector2
		var col: Color = b["color"] as Color
		col.a = 1.0 - t
		var r: float = 6.0 + 18.0 * t
		canvas.draw_arc(pos, r, 0.0, TAU, 16, col, 2.8 * (1.0 - t * 0.6), false)
		for k: int in range(6):
			var ang: float = float(k) * (TAU / 6.0) + 0.35
			var p0: Vector2 = pos + Vector2(cos(ang), sin(ang)) * (r * 0.45)
			var p1: Vector2 = pos + Vector2(cos(ang), sin(ang)) * (r * 1.15)
			canvas.draw_line(p0, p1, col, 2.2, false)

	# 4. Celebratory Golden Sparkle Bursts (Buildings, World Wonders, City Founding, Promotions)
	for cb: Dictionary in _celebration_bursts:
		var t: float = clampf(float(cb["age"]) / maxf(0.01, float(cb["dur"])), 0.0, 1.0)
		var pos: Vector2 = cb["pos"] as Vector2
		var col: Color = cb["color"] as Color
		var is_big: bool = bool(cb.get("big", false))
		var fade: float = 1.0 - t
		var ring_r: float = (12.0 if is_big else 8.0) + (44.0 if is_big else 26.0) * t
		canvas.draw_arc(pos, ring_r, 0.0, TAU, 24, Color(col.r, col.g, col.b, fade * 0.85), 3.0 if is_big else 2.2, false)
		var sparks: int = 12 if is_big else 8
		for k: int in range(sparks):
			var ang: float = float(k) * (TAU / float(sparks)) + t * 0.8
			var dist_s: float = ring_r * (0.75 + 0.25 * sin(float(k) * 1.7))
			var sp_p: Vector2 = pos + Vector2(cos(ang) * dist_s, sin(ang) * dist_s - t * 18.0)
			var s_rad: float = (3.4 if is_big else 2.4) * (1.0 - t * 0.5)
			canvas.draw_circle(sp_p, s_rad, Color(1.0, 0.96, 0.72, fade))
			canvas.draw_circle(sp_p, s_rad * 0.55, Color(col.r, col.g, col.b, fade))

	# 5. Bespoke Great Hero Special Power VFX (Distinct from ordinary units!)
	for hb: Dictionary in _hero_vfx_bursts:
		var t: float = clampf(float(hb["age"]) / maxf(0.01, float(hb["dur"])), 0.0, 1.0)
		var pos: Vector2 = hb["pos"] as Vector2
		var col: Color = hb["color"] as Color
		var kind: String = str(hb.get("kind", "gold_shockwave"))
		var fade: float = 1.0 - t
		var r_outer: float = 18.0 + 98.0 * t
		var r_inner: float = 10.0 + 62.0 * t
		canvas.draw_arc(pos, r_outer, 0.0, TAU, 36, Color(col.r, col.g, col.b, fade * 0.92), 4.2 * (1.0 - t * 0.45), true)
		canvas.draw_arc(pos, r_inner, 0.0, TAU, 32, Color(1.0, 0.97, 0.82, fade * 0.85), 2.4, true)
		if kind == "gold_pillar":
			var beam_w: float = 34.0 * (1.0 - t * 0.6)
			canvas.draw_rect(Rect2(pos + Vector2(-beam_w * 0.5, -135.0), Vector2(beam_w, 145.0)), Color(col.r, col.g, col.b, fade * 0.36))
			canvas.draw_rect(Rect2(pos + Vector2(-beam_w * 0.22, -135.0), Vector2(beam_w * 0.44, 145.0)), Color(1.0, 0.98, 0.84, fade * 0.65))
		elif kind == "arcane_starlight":
			for ray_i: int in range(8):
				var ang_r: float = float(ray_i) * (TAU / 8.0) + t * 1.4
				canvas.draw_line(pos, pos + Vector2(cos(ang_r), sin(ang_r)) * (r_outer * 0.92), Color(0.84, 0.76, 1.0, fade * 0.78), 2.4, true)
		elif kind == "ember_blast":
			for ek: int in range(14):
				var ang_e: float = float(ek) * (TAU / 14.0) + t * 0.6
				var ep: Vector2 = pos + Vector2(cos(ang_e) * r_outer * 0.78, sin(ang_e) * r_outer * 0.78 - t * 24.0)
				canvas.draw_circle(ep, 4.2 * fade, Color(1.0, 0.52, 0.14, fade))
				canvas.draw_circle(ep, 2.0 * fade, Color(1.0, 0.96, 0.62, fade))
		elif kind == "tidal_ring":
			canvas.draw_arc(pos, r_outer * 0.72, 0.0, TAU, 32, Color(0.55, 0.95, 1.0, fade * 0.75), 3.0, true)
			for wk: int in range(10):
				var ang_w: float = float(wk) * (TAU / 10.0) - t * 1.8
				var wp: Vector2 = pos + Vector2(cos(ang_w), sin(ang_w)) * r_inner
				canvas.draw_circle(wp, 3.6 * fade, Color(0.75, 0.98, 1.0, fade))
		else:
			# gold_shockwave & coin_burst
			for sk2: int in range(14):
				var ang_c: float = float(sk2) * (TAU / 14.0) + t * 1.1
				var cp: Vector2 = pos + Vector2(cos(ang_c) * r_inner, sin(ang_c) * r_inner - t * 26.0)
				canvas.draw_circle(cp, 3.6 * fade, Color(1.0, 0.92, 0.42, fade))


func compute_lens_data(lens_id: String = "") -> Dictionary:
	## Pure, fog-honest lens data generator (Resources, Threat Range, Trade Network, Stability).
	## Unmet civs and fog-hidden enemy units/cities are NEVER leaked!
	var mode: String = active_lens if lens_id.is_empty() else lens_id
	var out: Dictionary = {
		"mode": mode,
		"dim_cells": [] as Array[Vector2i],
		"gold_cells": [] as Array[Vector2i],
		"emerald_cells": [] as Array[Vector2i],
		"crimson_cells": [] as Array[Vector2i],
		"cyan_cells": [] as Array[Vector2i],
		"trade_lines": [] as Array[Dictionary],
	}
	if _state == null or _ruleset == null or mode == "normal":
		return out
	var vid: String = _viewer_nation_id

	if mode == "resources":
		for t: Dictionary in _state.tiles:
			var explored: bool = vid.is_empty() or (t.get("explored_by", []) as Array).has(vid)
			if not explored:
				continue
			var cell: Vector2i = Vector2i(int(t["x"]), int(t["y"]))
			var res_id: String = str(t.get("resource", ""))
			var nw_id_l: String = str(t.get("natural_wonder", ""))
			if not nw_id_l.is_empty():
				(out["gold_cells"] as Array[Vector2i]).append(cell)
			elif res_id.is_empty():
				(out["dim_cells"] as Array[Vector2i]).append(cell)
			elif not str(t.get("improvement", "")).is_empty():
				(out["emerald_cells"] as Array[Vector2i]).append(cell)
			else:
				(out["gold_cells"] as Array[Vector2i]).append(cell)
		return out

	if mode == "threat":
		var threat_set: Dictionary = {}
		# Visible hostile units only (strict fog honesty!)
		for u_var: Variant in _state.units.values():
			var u: Dictionary = u_var as Dictionary
			var unid: String = str(u.get("nation_id", ""))
			if unid == vid or (not vid.is_empty() and _state.are_allied(vid, unid)):
				continue
			var ucell: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
			var ut: Dictionary = _state.get_tile(ucell)
			if not vid.is_empty() and not (ut.get("visible_by", []) as Array).has(vid):
				continue
			var udef: Dictionary = _ruleset.get_unit(str(u.get("type_id", "")))
			var atk_r: int = maxi(1, int(udef.get("range", 1))) if int(udef.get("ranged_strength", 0)) > 0 else (1 if int(udef.get("strength", 0)) > 0 else 0)
			if atk_r <= 0:
				continue
			for tc: Vector2i in HexMath.get_spiral(ucell, atk_r, _state.map_width, _state.map_height, _state.wrap_x, _state.wrap_y):
				threat_set[tc] = true
		# Visible hostile cities only
		for c_var: Variant in _state.cities.values():
			var c: Dictionary = c_var as Dictionary
			var cnid: String = str(c.get("nation_id", ""))
			if cnid == vid or (not vid.is_empty() and not _state.are_at_war(vid, cnid)):
				continue
			var ccell: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
			var ct: Dictionary = _state.get_tile(ccell)
			if not vid.is_empty() and not (ct.get("visible_by", []) as Array).has(vid):
				continue
			var cstats: Dictionary = CommandProcessor.get_city_combat_stats(_state, _ruleset, c)
			var cr: int = int(cstats.get("attack_range", 2)) if int(cstats.get("ranged_strength", 0)) > 0 else 1
			for tc2: Vector2i in HexMath.get_spiral(ccell, cr, _state.map_width, _state.map_height, _state.wrap_x, _state.wrap_y):
				threat_set[tc2] = true
		for ck: Variant in threat_set.keys():
			(out["crimson_cells"] as Array[Vector2i]).append(ck as Vector2i)
		return out

	if mode == "trade":
		# Highlight own cities (gold) + met peaceful foreign cities (cyan) + active trade corridors
		for c_var: Variant in _state.cities.values():
			var c: Dictionary = c_var as Dictionary
			var cnid: String = str(c.get("nation_id", ""))
			var ccell: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
			if cnid == vid:
				(out["gold_cells"] as Array[Vector2i]).append(ccell)
			elif not vid.is_empty() and _state.has_met(vid, cnid) and not _state.are_at_war(vid, cnid):
				var ct: Dictionary = _state.get_tile(ccell)
				if (ct.get("explored_by", []) as Array).has(vid):
					(out["cyan_cells"] as Array[Vector2i]).append(ccell)
		for tr: Dictionary in _state.trade_routes:
			if not vid.is_empty() and str(tr.get("owner_nation_id", "")) != vid:
				continue
			var fc: Dictionary = _state.cities.get(str(tr.get("from_city_id", "")), {}) as Dictionary
			var tc: Dictionary = _state.cities.get(str(tr.get("to_city_id", "")), {}) as Dictionary
			if not fc.is_empty() and not tc.is_empty():
				(out["trade_lines"] as Array[Dictionary]).append({
					"from": Vector2i(int(fc["x"]), int(fc["y"])),
					"to": Vector2i(int(tc["x"]), int(tc["y"])),
					"intl": str(tc.get("nation_id", "")) != vid,
				})
		return out

	if mode == "stability":
		for c: Dictionary in _state.get_nation_cities(vid):
			var ccell: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
			var sinfo: Dictionary = CommandProcessor.compute_city_stability(_state, _ruleset, c)
			var sband: String = str(sinfo.get("band", "stable"))
			if sband == "golden":
				(out["gold_cells"] as Array[Vector2i]).append(ccell)
			elif sband == "unrest":
				(out["crimson_cells"] as Array[Vector2i]).append(ccell)
			else:
				(out["emerald_cells"] as Array[Vector2i]).append(ccell)
		return out

	return out


func _draw_lens_overlay(canvas: Node2D) -> void:
	_lens_dirty = false
	if active_lens == "normal" or _state == null or _ruleset == null or _hex_verts.is_empty():
		return
	var data: Dictionary = compute_lens_data(active_lens)
	var dim_col: Color = Color(0.02, 0.04, 0.09, 0.38)
	for cell: Vector2i in (data["dim_cells"] as Array[Vector2i]):
		canvas.draw_colored_polygon(_translated_hex(_cell_center(cell)), dim_col)
	for cell: Vector2i in (data["gold_cells"] as Array[Vector2i]):
		var ctr: Vector2 = _cell_center(cell)
		canvas.draw_colored_polygon(_translated_hex(ctr), Color(0.98, 0.78, 0.18, 0.28))
		canvas.draw_polyline(_closed_hex_ring(ctr), Color(1.0, 0.86, 0.26, 0.94), 3.0, true)
	for cell: Vector2i in (data["emerald_cells"] as Array[Vector2i]):
		var ctr2: Vector2 = _cell_center(cell)
		canvas.draw_colored_polygon(_translated_hex(ctr2), Color(0.20, 0.86, 0.50, 0.25))
		canvas.draw_polyline(_closed_hex_ring(ctr2), Color(0.32, 0.96, 0.58, 0.92), 2.8, true)
	for cell: Vector2i in (data["crimson_cells"] as Array[Vector2i]):
		var ctr3: Vector2 = _cell_center(cell)
		canvas.draw_colored_polygon(_translated_hex(ctr3), Color(0.94, 0.18, 0.24, 0.30))
		canvas.draw_polyline(_closed_hex_ring(ctr3), Color(1.0, 0.34, 0.38, 0.88), 2.4, true)
	for cell: Vector2i in (data["cyan_cells"] as Array[Vector2i]):
		var ctr4: Vector2 = _cell_center(cell)
		canvas.draw_colored_polygon(_translated_hex(ctr4), Color(0.22, 0.78, 0.96, 0.25))
		canvas.draw_polyline(_closed_hex_ring(ctr4), Color(0.42, 0.90, 1.0, 0.92), 2.8, true)
	for tl: Dictionary in (data["trade_lines"] as Array[Dictionary]):
		var p0: Vector2 = _cell_center(tl["from"] as Vector2i)
		var p1: Vector2 = _shortest_wrapped_pos(p0, _cell_center(tl["to"] as Vector2i))
		var lcol: Color = Color(1.0, 0.84, 0.26, 0.92) if bool(tl.get("intl", false)) else Color(0.42, 0.90, 1.0, 0.86)
		canvas.draw_dashed_line(p0, p1, lcol, 3.6, 8.0)


func _translated_hex(ctr: Vector2) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(_hex_verts.size())
	for i: int in range(_hex_verts.size()):
		pts[i] = _hex_verts[i] + ctr
	return pts


func _closed_hex_ring(ctr: Vector2) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(_hex_verts.size() + 1)
	for i: int in range(_hex_verts.size()):
		pts[i] = _hex_verts[i] * 0.94 + ctr
	pts[_hex_verts.size()] = _hex_verts[0] * 0.94 + ctr
	return pts


class _LensOverlayDrawer extends Node2D:
	var _owner_view: HexMapView
	func _init(owner_view: HexMapView) -> void:
		_owner_view = owner_view
	func _draw() -> void:
		if _owner_view == null:
			return
		for off: Vector2 in _owner_view.get_wrap_draw_offsets():
			draw_set_transform(off)
			_owner_view._draw_lens_overlay(self)
		draw_set_transform(Vector2.ZERO)


class _CityBannersDrawer extends Node2D:
	var _owner_view: HexMapView
	func _init(owner_view: HexMapView) -> void:
		_owner_view = owner_view
	func _draw() -> void:
		if _owner_view == null:
			return
		for off: Vector2 in _owner_view.get_wrap_draw_offsets():
			draw_set_transform(off)
			_owner_view._draw_city_banners_layer(self)
		draw_set_transform(Vector2.ZERO)



