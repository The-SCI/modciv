class_name HexMath
extends RefCounted
## Pure pointy-top odd-r hex grid utilities aligned with Godot 4 TileMapLayer
## (TILE_SHAPE_HEXAGON + TILE_LAYOUT_STACKED + TILE_OFFSET_AXIS_HORIZONTAL).

const EVEN_ROW_NEIGHBORS: Array[Vector2i] = [
	Vector2i(1, 0),   # East
	Vector2i(0, -1),  # North-East
	Vector2i(-1, -1), # North-West
	Vector2i(-1, 0),  # West
	Vector2i(-1, 1),  # South-West
	Vector2i(0, 1),   # South-East
]

const ODD_ROW_NEIGHBORS: Array[Vector2i] = [
	Vector2i(1, 0),   # East
	Vector2i(1, -1),  # North-East
	Vector2i(0, -1),  # North-West
	Vector2i(-1, 0),  # West
	Vector2i(0, 1),   # South-West
	Vector2i(1, 1),   # South-East
]


static func offset_to_axial(cell: Vector2i) -> Vector2i:
	var q: int = cell.x - ((cell.y - (cell.y & 1)) / 2)
	return Vector2i(q, cell.y)


static func axial_to_offset(axial: Vector2i) -> Vector2i:
	var x: int = axial.x + ((axial.y - (axial.y & 1)) / 2)
	return Vector2i(x, axial.y)


static func hex_distance(a: Vector2i, b: Vector2i) -> int:
	var aa: Vector2i = offset_to_axial(a)
	var ba: Vector2i = offset_to_axial(b)
	var dq: int = aa.x - ba.x
	var dr: int = aa.y - ba.y
	var ds: int = (-aa.x - aa.y) - (-ba.x - ba.y)
	return (absi(dq) + absi(dr) + absi(ds)) / 2


static func hex_distance_map(
	a: Vector2i,
	b: Vector2i,
	width: int,
	wrap_x: bool,
	height: int = 0,
	wrap_y: bool = false
) -> int:
	var best: int = hex_distance(a, b)
	var use_wx: bool = wrap_x and width > 0
	var use_wy: bool = wrap_y and height >= 2 and (height & 1) == 0
	if not use_wx and not use_wy:
		return best
	var dx_lo: int = -1 if use_wx else 0
	var dx_hi: int = 2 if use_wx else 1
	var dy_lo: int = -1 if use_wy else 0
	var dy_hi: int = 2 if use_wy else 1
	for dy: int in range(dy_lo, dy_hi):
		for dx: int in range(dx_lo, dx_hi):
			if dx == 0 and dy == 0:
				continue
			best = mini(best, hex_distance(a, Vector2i(b.x + dx * width, b.y + dy * height)))
	return best


static func wrap_cell(cell: Vector2i, width: int, height: int, wrap_x: bool, wrap_y: bool = false) -> Vector2i:
	var y: int = cell.y
	if wrap_y and height >= 2 and (height & 1) == 0:
		y = posmod(y, height)
	elif y < 0 or y >= height:
		return Vector2i(-1, -1)
	var x: int = cell.x
	if wrap_x and width > 0:
		x = posmod(x, width)
	elif x < 0 or x >= width:
		return Vector2i(-1, -1)
	return Vector2i(x, y)


static func opposite_dir(dir_idx: int) -> int:
	return (dir_idx + 3) % 6


static func get_neighbor_in_dir(
	cell: Vector2i,
	dir_idx: int,
	width: int,
	height: int,
	wrap_x: bool = false,
	wrap_y: bool = false
) -> Vector2i:
	if dir_idx < 0 or dir_idx >= 6:
		return Vector2i(-1, -1)
	var offsets: Array[Vector2i] = ODD_ROW_NEIGHBORS if (cell.y & 1) == 1 else EVEN_ROW_NEIGHBORS
	return wrap_cell(cell + offsets[dir_idx], width, height, wrap_x, wrap_y)


static func get_direction(
	from_cell: Vector2i,
	to_cell: Vector2i,
	width: int,
	height: int,
	wrap_x: bool = false,
	wrap_y: bool = false
) -> int:
	var offsets: Array[Vector2i] = ODD_ROW_NEIGHBORS if (from_cell.y & 1) == 1 else EVEN_ROW_NEIGHBORS
	for i: int in range(6):
		var cand: Vector2i = wrap_cell(from_cell + offsets[i], width, height, wrap_x, wrap_y)
		if cand == to_cell:
			return i
	return -1


static func get_neighbors(
	cell: Vector2i,
	width: int,
	height: int,
	wrap_x: bool = false,
	wrap_y: bool = false
) -> Array[Vector2i]:
	var offsets: Array[Vector2i] = ODD_ROW_NEIGHBORS if (cell.y & 1) == 1 else EVEN_ROW_NEIGHBORS
	var result: Array[Vector2i] = []
	for dir: Vector2i in offsets:
		var candidate: Vector2i = wrap_cell(cell + dir, width, height, wrap_x, wrap_y)
		if candidate.x >= 0:
			result.append(candidate)
	return result


static func get_spiral(
	center: Vector2i,
	radius: int,
	width: int,
	height: int,
	wrap_x: bool = false,
	wrap_y: bool = false
) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if radius < 0:
		return result
	var visited: Dictionary = {}
	var frontier: Array[Vector2i] = []
	var start: Vector2i = wrap_cell(center, width, height, wrap_x, wrap_y)
	if start.x < 0:
		return result
	visited[start] = true
	result.append(start)
	frontier.append(start)
	for _step: int in range(radius):
		var next_frontier: Array[Vector2i] = []
		for curr: Vector2i in frontier:
			for n: Vector2i in get_neighbors(curr, width, height, wrap_x, wrap_y):
				if not visited.has(n):
					visited[n] = true
					result.append(n)
					next_frontier.append(n)
		frontier = next_frontier
	return result


static func get_ring(
	center: Vector2i,
	radius: int,
	width: int,
	height: int,
	wrap_x: bool = false,
	wrap_y: bool = false
) -> Array[Vector2i]:
	if radius <= 0:
		var start: Vector2i = wrap_cell(center, width, height, wrap_x, wrap_y)
		return [start] if start.x >= 0 else ([] as Array[Vector2i])
	var all_tiles: Array[Vector2i] = get_spiral(center, radius, width, height, wrap_x, wrap_y)
	var result: Array[Vector2i] = []
	for cell: Vector2i in all_tiles:
		if hex_distance_map(center, cell, width, wrap_x, height, wrap_y) == radius:
			result.append(cell)
	return result
