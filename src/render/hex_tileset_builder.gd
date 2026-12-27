class_name HexTilesetBuilder
extends RefCounted
## Programmatically constructs crisp pointy-top hexagon TileSets from the compiled Ruleset,
## driven by terrain render_style & theme colors, with automatic mod PNG/WebP tile overrides.

const TILE_SIZE: Vector2i = Vector2i(96, 112)
const HD_TILE_SIZE: Vector2i = Vector2i(192, 224)
const BIOME_VARIANT_SUFFIXES: Array[String] = ["_v1", "_v2"]
const TERRAIN_VARIANT_SUFFIXES: Array[String] = ["_river", "_road", "_river_road"]


static func build_terrain_tileset(ruleset: Ruleset) -> Dictionary:
	var terrain_ids: Array[String] = []
	for k: Variant in ruleset.terrains.keys():
		terrain_ids.append(str(k))
	terrain_ids.sort()

	# Upgrade to crisp 2x HD (192x224) mipmapped atlas whenever the active ruleset provides terrain PNG art!
	var use_hd: bool = false
	for tid: String in terrain_ids:
		if not ruleset.resolve_asset("tiles/terrain_%s.png" % tid).is_empty():
			use_hd = true
			break
	var cell_sz: Vector2i = HD_TILE_SIZE if use_hd else TILE_SIZE

	# Collect all base terrains (v0) + seamless biome variants (_v1, _v2) + optional mod _river/_road overrides
	var entries: Array[Dictionary] = []
	var biome_variant_count: int = 0
	var combo_variant_count: int = 0
	for tid: String in terrain_ids:
		var tdef: Dictionary = ruleset.get_terrain(tid)
		var base_color: Color = Color.from_string(str(tdef.get("color", "#4b8b3b")), Color(0.3, 0.55, 0.25))
		var render_style: String = str(tdef.get("render_style", "flat"))
		var base_img: Image = _load_mod_tile_override(ruleset, "tiles/terrain_%s.png" % tid, cell_sz)
		if base_img == null:
			base_img = _render_hex_tile(base_color, render_style)
			if cell_sz != TILE_SIZE:
				base_img.resize(cell_sz.x, cell_sz.y, Image.INTERPOLATE_LANCZOS)
		entries.append({"key": tid, "img": base_img})

		for bsuf: String in BIOME_VARIANT_SUFFIXES:
			var b_img: Image = _load_mod_tile_override(ruleset, "tiles/terrain_%s%s.png" % [tid, bsuf], cell_sz)
			if b_img != null:
				entries.append({"key": "%s%s" % [tid, bsuf], "img": b_img})
				biome_variant_count += 1

		for suffix: String in TERRAIN_VARIANT_SUFFIXES:
			var var_img: Image = _load_mod_tile_override(ruleset, "tiles/terrain_%s%s.png" % [tid, suffix], cell_sz)
			if var_img != null:
				entries.append({"key": "%s%s" % [tid, suffix], "img": var_img})
				combo_variant_count += 1

	var count: int = maxi(1, entries.size())
	var cols: int = mini(count, 8)
	var rows: int = maxi(1, int(ceili(float(count) / float(cols))))
	var atlas_w: int = _next_pow2(cell_sz.x * cols)
	var atlas_h: int = _next_pow2(cell_sz.y * rows)
	var atlas_img: Image = Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)
	atlas_img.fill(Color(0, 0, 0, 0))

	var coords: Dictionary = {}
	var tile_coord_list: Array[Vector2i] = []
	for i: int in range(entries.size()):
		var entry: Dictionary = entries[i]
		var tile_img: Image = entry["img"] as Image
		var col: int = i % cols
		var row: int = i / cols
		var tc: Vector2i = Vector2i(col, row)
		atlas_img.blit_rect(tile_img, Rect2i(Vector2i.ZERO, cell_sz), Vector2i(col * cell_sz.x, row * cell_sz.y))
		coords[str(entry["key"])] = tc
		tile_coord_list.append(tc)
	if tile_coord_list.is_empty():
		tile_coord_list.append(Vector2i.ZERO)

	if use_hd:
		atlas_img.generate_mipmaps()

	return {
		"tileset": _create_hex_tileset_from_atlas(atlas_img, tile_coord_list, cell_sz),
		"atlas_coords": coords,
		"atlas_size": Vector2i(atlas_w, atlas_h),
		"tile_scale": Vector2(0.5, 0.5) if use_hd else Vector2.ONE,
		"hd": use_hd,
		"variant_count": biome_variant_count + combo_variant_count,
		"biome_variant_count": biome_variant_count,
		"combo_variant_count": combo_variant_count,
	}


static func build_feature_tileset(ruleset: Ruleset) -> Dictionary:
	var feature_ids: Array[String] = []
	for k: Variant in ruleset.features.keys():
		feature_ids.append(str(k))
	feature_ids.sort()

	var use_hd: bool = false
	for fid: String in feature_ids:
		if not ruleset.resolve_asset("tiles/feature_%s.png" % fid).is_empty():
			use_hd = true
			break
	var cell_sz: Vector2i = HD_TILE_SIZE if use_hd else TILE_SIZE

	var count: int = maxi(1, feature_ids.size())
	var cols: int = mini(count, 8)
	var rows: int = maxi(1, int(ceili(float(count) / float(cols))))
	var atlas_w: int = _next_pow2(cell_sz.x * cols)
	var atlas_h: int = _next_pow2(cell_sz.y * rows)
	var atlas_img: Image = Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)
	atlas_img.fill(Color(0, 0, 0, 0))

	var coords: Dictionary = {}
	var tile_coord_list: Array[Vector2i] = []
	for i: int in range(feature_ids.size()):
		var fid: String = feature_ids[i]
		var fdef: Dictionary = ruleset.get_feature(fid)
		var base_color: Color = Color.from_string(str(fdef.get("color", "#245428")), Color(0.15, 0.35, 0.16))
		var tile_img: Image = _load_mod_tile_override(ruleset, "tiles/feature_%s.png" % fid, cell_sz)
		if tile_img == null:
			tile_img = _render_feature_tile(base_color, fid)
			if cell_sz != TILE_SIZE:
				tile_img.resize(cell_sz.x, cell_sz.y, Image.INTERPOLATE_LANCZOS)
		var col: int = i % cols
		var row: int = i / cols
		var tc: Vector2i = Vector2i(col, row)
		atlas_img.blit_rect(tile_img, Rect2i(Vector2i.ZERO, cell_sz), Vector2i(col * cell_sz.x, row * cell_sz.y))
		coords[fid] = tc
		tile_coord_list.append(tc)
	if tile_coord_list.is_empty():
		tile_coord_list.append(Vector2i.ZERO)

	if use_hd:
		atlas_img.generate_mipmaps()

	return {
		"tileset": _create_hex_tileset_from_atlas(atlas_img, tile_coord_list, cell_sz),
		"atlas_coords": coords,
		"atlas_size": Vector2i(atlas_w, atlas_h),
		"tile_scale": Vector2(0.5, 0.5) if use_hd else Vector2.ONE,
		"hd": use_hd,
	}


static func load_map_overlay_textures(ruleset: Ruleset) -> Dictionary:
	## Loads optional hand-inked directional river, river-bank floodplain, cobblestone road,
	## crossroads hub, arched stone river-bridge, and cross-biome transition skirt textures.
	## Returns empty dictionary on sprite-less mods (Star Frontiers).
	var out: Dictionary = {}
	if ruleset == null:
		return out
	var keys: Array[String] = [
		"river_channel", "river_bank", "road_segment", "road_hub", "road_bridge",
		"edge_shore_foam", "edge_shelf",
	]
	for tid_v: Variant in ruleset.terrains.keys():
		keys.append("edge_" + str(tid_v))
	for key: String in keys:
		var resolved: String = ruleset.resolve_asset("tiles/%s.png" % key)
		if resolved.is_empty():
			continue
		var tex: Texture2D = UnitSpriteLibrary._load_texture_from_path(resolved)
		if tex != null:
			out[key] = tex
	return out


static func build_fog_tileset(ruleset: Ruleset = null) -> Dictionary:
	var atlas_w: int = _next_pow2(TILE_SIZE.x * 2)
	var atlas_h: int = _next_pow2(TILE_SIZE.y)
	var atlas_img: Image = Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)
	atlas_img.fill(Color(0, 0, 0, 0))

	var unexp_col: Color = ruleset.get_theme_color("fog_unexplored", Color(0.04, 0.06, 0.10)) if ruleset != null else Color(0.04, 0.06, 0.10)
	var exp_col: Color = ruleset.get_theme_color("fog_explored", Color(0.03, 0.05, 0.09)) if ruleset != null else Color(0.03, 0.05, 0.09)
	unexp_col.a = 0.96
	exp_col.a = 0.45

	var shroud: Image = _render_solid_hex(unexp_col, unexp_col.lightened(0.08))
	var explored_fog: Image = _render_solid_hex(exp_col, exp_col)

	atlas_img.blit_rect(shroud, Rect2i(Vector2i.ZERO, TILE_SIZE), Vector2i(0, 0))
	atlas_img.blit_rect(explored_fog, Rect2i(Vector2i.ZERO, TILE_SIZE), Vector2i(TILE_SIZE.x, 0))

	var fog_coords: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0)]
	return {
		"tileset": _create_hex_tileset_from_atlas(atlas_img, fog_coords, TILE_SIZE),
		"unexplored": Vector2i(0, 0),
		"explored": Vector2i(1, 0),
	}


static func _next_pow2(n: int) -> int:
	var p: int = 64
	while p < n:
		p *= 2
	return p


static func _create_hex_tileset_from_atlas(
	atlas_img: Image,
	tile_coords: Array[Vector2i],
	cell_sz: Vector2i = TILE_SIZE
) -> TileSet:
	var ts: TileSet = TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_HEXAGON
	ts.tile_layout = TileSet.TILE_LAYOUT_STACKED
	ts.tile_offset_axis = TileSet.TILE_OFFSET_AXIS_HORIZONTAL
	ts.tile_size = cell_sz

	var source: TileSetAtlasSource = TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(atlas_img)
	source.texture_region_size = cell_sz
	for tc: Vector2i in tile_coords:
		source.create_tile(tc)

	ts.add_source(source, 0)
	return ts


static func _load_mod_tile_override(ruleset: Ruleset, rel_path: String, target_sz: Vector2i = TILE_SIZE) -> Image:
	var resolved: String = ruleset.resolve_asset(rel_path)
	if resolved.is_empty():
		return null
	var tex: Texture2D = UnitSpriteLibrary._load_texture_from_path(resolved)
	if tex == null:
		return null
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return null
	if img.is_compressed():
		img.decompress()
	if img.has_mipmaps():
		img.clear_mipmaps()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	if img.get_size() != target_sz:
		img.resize(target_sz.x, target_sz.y, Image.INTERPOLATE_LANCZOS)
	return img


static func _point_in_hex(px: float, py: float, margin: float = 0.0) -> bool:
	var w: float = float(TILE_SIZE.x)
	var h: float = float(TILE_SIZE.y)
	var cx: float = w * 0.5
	var cy: float = h * 0.5
	var dx: float = absf(px - cx)
	var dy: float = absf(py - cy)
	var half_w: float = (w * 0.5) - margin
	var half_h: float = (h * 0.5) - margin
	if dx > half_w or dy > half_h:
		return false
	return dy <= half_h - (half_h * 0.5) * (dx / maxf(1.0, half_w))


static func _render_solid_hex(fill: Color, edge: Color) -> Image:
	var img: Image = Image.create(TILE_SIZE.x, TILE_SIZE.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y: int in range(TILE_SIZE.y):
		for x: int in range(TILE_SIZE.x):
			if _point_in_hex(float(x) + 0.5, float(y) + 0.5, 0.5):
				var is_edge: bool = not _point_in_hex(float(x) + 0.5, float(y) + 0.5, 2.5)
				img.set_pixel(x, y, edge if is_edge else fill)
	return img


static func _render_hex_tile(base_color: Color, render_style: String) -> Image:
	var img: Image = Image.create(TILE_SIZE.x, TILE_SIZE.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var edge_col: Color = base_color.lightened(0.14) if render_style == "space" else base_color.darkened(0.28)
	var hi_col: Color = base_color.lightened(0.14)
	var low_col: Color = base_color.darkened(0.12)

	for y: int in range(TILE_SIZE.y):
		var fy: float = float(y) / float(TILE_SIZE.y)
		for x: int in range(TILE_SIZE.x):
			if not _point_in_hex(float(x) + 0.5, float(y) + 0.5, 0.5):
				continue
			if not _point_in_hex(float(x) + 0.5, float(y) + 0.5, 2.2):
				img.set_pixel(x, y, edge_col)
				continue

			var col: Color = hi_col.lerp(low_col, fy)

			if render_style == "water":
				if ((x + y * 2) % 18 == 0) and (y % 12 < 2):
					col = col.lightened(0.18)
			elif render_style == "space":
				if ((x * 37 + y * 91) % 211) == 0:
					col = Color(0.85, 0.92, 1.0)
			elif render_style == "nebula":
				var d: float = Vector2(float(x) - 48.0, float(y) - 56.0).length()
				if d < 32.0:
					col = col.lightened(0.28 * (1.0 - d / 32.0))
			elif render_style == "hills":
				var d1: float = Vector2(float(x) - 36.0, float(y) - 62.0).length()
				var d2: float = Vector2(float(x) - 62.0, float(y) - 68.0).length()
				if (d1 < 18.0 and y < 65) or (d2 < 16.0 and y < 70):
					col = col.lightened(0.18) if float(x) < 50.0 else col.darkened(0.12)
			elif render_style == "mountain":
				var dx: float = absf(float(x) - 48.0)
				if float(y) > 26.0 and float(y) < 82.0 and dx < (float(y) - 26.0) * 0.65:
					if float(y) < 42.0:
						col = Color(0.92, 0.94, 0.98)
					else:
						col = Color(0.42, 0.44, 0.50) if float(x) < 48.0 else Color(0.30, 0.32, 0.38)
			img.set_pixel(x, y, col)

	return img


static func _render_feature_tile(base_color: Color, feature_id: String) -> Image:
	var img: Image = Image.create(TILE_SIZE.x, TILE_SIZE.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	if feature_id == "forest" or feature_id == "jungle":
		var canopies: Array[Vector2] = [
			Vector2(34, 46),
			Vector2(58, 42),
			Vector2(46, 62),
			Vector2(30, 68),
			Vector2(64, 66),
		]
		var r: float = 11.0 if feature_id == "forest" else 13.0
		for center: Vector2 in canopies:
			for dy: int in range(-int(r), int(r) + 1):
				for dx: int in range(-int(r), int(r) + 1):
					var px: int = int(center.x) + dx
					var py: int = int(center.y) + dy
					if px < 0 or px >= TILE_SIZE.x or py < 0 or py >= TILE_SIZE.y:
						continue
					if Vector2(float(dx), float(dy)).length() <= r:
						var shade: Color = base_color.lightened(0.15) if dy < 0 else base_color.darkened(0.18)
						img.set_pixel(px, py, shade)
	else:
		for y: int in range(30, 84):
			for x: int in range(20, 76):
				if ((x * 7 + y * 13) % 29) < 5 and _point_in_hex(float(x), float(y), 14.0):
					img.set_pixel(x, y, base_color)

	return img
