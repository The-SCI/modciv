class_name TreeGraphLayout
extends RefCounted
## Pure, deterministic, mod-agnostic Sample A horizontal branching tree layout engine.
## Works on ANY mod's technology or policy DAG (multiple roots, cross-links, branch-less mods,
## or malformed/cyclic graphs) with zero Node dependencies so it is fast and headless-testable.


static func compute(nodes: Array[Dictionary], opts: Dictionary = {}) -> Dictionary:
	## Computes horizontal left->right organic spanning-tree positions in unscaled coordinates.
	## Each node dict expects:
	##   {"id": String, "prereqs": Array, "branch": String, "column_hint": int (optional), "sort_key": int (optional)}
	var card_w: float = float(opts.get("card_w", 252.0))
	var card_h: float = float(opts.get("card_h", 98.0))
	var col_gap: float = float(opts.get("col_gap", 78.0))
	var row_step: float = float(opts.get("row_step", 116.0))
	var trunk_gap: float = float(opts.get("trunk_gap", row_step * 0.75))
	var pad_x: float = float(opts.get("pad_x", 22.0))
	var pad_y: float = float(opts.get("pad_y", 16.0))
	var header_h: float = float(opts.get("header_h", 36.0))
	var min_v_gap: float = float(opts.get("min_v_gap", 14.0))
	var branch_rank: Dictionary = opts.get("branch_rank", {}) as Dictionary

	var result: Dictionary = {
		"positions": {},
		"rects": {},
		"columns": {},
		"col_x": {},
		"max_col": 0,
		"primary_edges": [] as Array[Dictionary],
		"secondary_edges": [] as Array[Dictionary],
		"roots": [] as Array[String],
		"size": Vector2(320.0, 200.0),
		"has_cycle": false,
		"warnings": [] as Array[String],
	}
	if nodes.is_empty():
		return result

	var node_map: Dictionary = {}
	var ordered_ids: Array[String] = []
	for nd: Dictionary in nodes:
		var nid: String = str(nd.get("id", ""))
		if nid.is_empty() or node_map.has(nid):
			continue
		node_map[nid] = nd
		ordered_ids.append(nid)
	ordered_ids.sort()

	# 1. Build clean in-set prerequisite graph & Kahn topological sort (cycle-safe)
	var valid_prereqs: Dictionary = {} # nid -> Array[String]
	var dependents: Dictionary = {} # nid -> Array[String]
	var in_deg: Dictionary = {}
	var warnings: Array[String] = []

	for nid: String in ordered_ids:
		valid_prereqs[nid] = [] as Array[String]
		dependents[nid] = [] as Array[String]
		in_deg[nid] = 0

	for nid: String in ordered_ids:
		var nd: Dictionary = node_map[nid] as Dictionary
		var seen_p: Dictionary = {}
		for pv: Variant in (nd.get("prereqs", []) as Array):
			var pid: String = str(pv)
			if pid == nid:
				warnings.append("Self-cycle ignored on '%s'" % nid)
				result["has_cycle"] = true
				continue
			if not node_map.has(pid):
				# Missing prereq (e.g. filtered out by branch filter or mod typo) — skip safely
				continue
			if seen_p.has(pid):
				continue
			seen_p[pid] = true
			(valid_prereqs[nid] as Array[String]).append(pid)
			(dependents[pid] as Array[String]).append(nid)
			in_deg[nid] = int(in_deg[nid]) + 1

	var queue: Array[String] = []
	for nid: String in ordered_ids:
		if int(in_deg[nid]) == 0:
			queue.append(nid)
	queue.sort()

	var topo: Array[String] = []
	var deg_work: Dictionary = in_deg.duplicate()
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		topo.append(cur)
		var deps: Array[String] = dependents[cur] as Array[String]
		deps.sort()
		for nxt: String in deps:
			deg_work[nxt] = int(deg_work[nxt]) - 1
			if int(deg_work[nxt]) == 0:
				queue.append(nxt)
		queue.sort()

	var cycle_nodes: Dictionary = {}
	if topo.size() < ordered_ids.size():
		result["has_cycle"] = true
		for nid: String in ordered_ids:
			if not topo.has(nid):
				cycle_nodes[nid] = true
				warnings.append("Cycle detected involving '%s'; moved to trailing column" % nid)

	# 2. Assign deterministic topological columns (strictly parent_col < child_col)
	var columns: Dictionary = {}
	var max_acyclic_col: int = 0
	for nid: String in topo:
		var nd: Dictionary = node_map[nid] as Dictionary
		var hint: int = maxi(0, int(nd.get("column_hint", 0)))
		var depth_col: int = 0
		for pid: String in (valid_prereqs[nid] as Array[String]):
			if columns.has(pid):
				depth_col = maxi(depth_col, int(columns[pid]) + 1)
		var col: int = maxi(hint, depth_col)
		columns[nid] = col
		max_acyclic_col = maxi(max_acyclic_col, col)

	if not cycle_nodes.is_empty():
		var trail_col: int = max_acyclic_col + 1
		var c_sorted: Array[String] = []
		for ck: Variant in cycle_nodes.keys():
			c_sorted.append(str(ck))
		c_sorted.sort()
		for nid: String in c_sorted:
			columns[nid] = trail_col
			topo.append(nid)
		max_acyclic_col = trail_col

	# Compact empty columns only when no column_hint requested? Keep monotonic columns compressed if sparse
	var used_cols: Array[int] = []
	var used_col_set: Dictionary = {}
	for nid: String in topo:
		var c: int = int(columns[nid])
		if not used_col_set.has(c):
			used_col_set[c] = true
			used_cols.append(c)
	used_cols.sort()
	var col_remap: Dictionary = {}
	for ci: int in range(used_cols.size()):
		col_remap[used_cols[ci]] = ci
	for nid: String in topo:
		columns[nid] = int(col_remap[int(columns[nid])])
	var max_col: int = maxi(0, used_cols.size() - 1)

	# 3. Spanning-tree primary parent assignment (same branch -> right-most col -> smallest id)
	var primary_parent: Dictionary = {} # nid -> String ("" if root)
	var tree_children: Dictionary = {} # nid -> Array[String]
	var primary_edges: Array[Dictionary] = []
	var secondary_edges: Array[Dictionary] = []
	for nid: String in topo:
		tree_children[nid] = [] as Array[String]

	for nid: String in topo:
		var nd: Dictionary = node_map[nid] as Dictionary
		var my_br: String = str(nd.get("branch", ""))
		var my_col: int = int(columns[nid])
		var best_p: String = ""
		var best_same_br: int = -1
		var best_pcol: int = -999
		var plist: Array[String] = valid_prereqs[nid] as Array[String]
		plist.sort()
		for pid: String in plist:
			if int(columns[pid]) >= my_col:
				continue # Ignore back-edge from broken cycle
			var pdef: Dictionary = node_map[pid] as Dictionary
			var same_br: int = 1 if (not my_br.is_empty() and str(pdef.get("branch", "")) == my_br) else 0
			var pcol: int = int(columns[pid])
			var better: bool = false
			if best_p.is_empty():
				better = true
			elif same_br != best_same_br:
				better = same_br > best_same_br
			elif pcol != best_pcol:
				better = pcol > best_pcol
			elif pid < best_p:
				better = true
			if better:
				best_p = pid
				best_same_br = same_br
				best_pcol = pcol

		primary_parent[nid] = best_p
		if not best_p.is_empty():
			(tree_children[best_p] as Array[String]).append(nid)
			primary_edges.append({"from": best_p, "to": nid})
		for pid: String in plist:
			if pid != best_p:
				secondary_edges.append({"from": pid, "to": nid})

	# Deterministic ordering of roots & children by branch rank, sort_key, then id
	var sort_nodes_fn: Callable = func(a: String, b: String) -> bool:
		var na: Dictionary = node_map[a] as Dictionary
		var nb: Dictionary = node_map[b] as Dictionary
		var ba: String = str(na.get("branch", ""))
		var bb: String = str(nb.get("branch", ""))
		var ra: int = int(branch_rank.get(ba, 50))
		var rb: int = int(branch_rank.get(bb, 50))
		if ra != rb:
			return ra < rb
		if ba != bb:
			return ba < bb
		var sa: int = int(na.get("sort_key", 0))
		var sb: int = int(nb.get("sort_key", 0))
		if sa != sb:
			return sa < sb
		return a < b

	var roots: Array[String] = []
	for nid: String in topo:
		if str(primary_parent.get(nid, "")).is_empty():
			roots.append(nid)
		(tree_children[nid] as Array[String]).sort_custom(sort_nodes_fn)
	roots.sort_custom(sort_nodes_fn)

	# 4. DFS leaf slotting with explicit +trunk_gap between distinct root trunks
	var y_pos: Dictionary = {}
	var cursor: Array[float] = [header_h + pad_y]
	var visited_dfs: Dictionary = {}

	for ri: int in range(roots.size()):
		if ri > 0:
			cursor[0] += trunk_gap
		_dfs_assign_y(roots[ri], tree_children, y_pos, cursor, row_step, visited_dfs)

	# Safety catch for any disconnected node missed by DFS
	for nid: String in topo:
		if not y_pos.has(nid):
			y_pos[nid] = cursor[0]
			cursor[0] += row_step

	# 5. Per-column collision guard (never allow two cards in same column to overlap)
	var col_buckets: Dictionary = {}
	for nid: String in topo:
		var c: int = int(columns[nid])
		if not col_buckets.has(c):
			col_buckets[c] = [] as Array[String]
		(col_buckets[c] as Array[String]).append(nid)

	var min_step: float = card_h + min_v_gap
	for c_var: Variant in col_buckets.keys():
		var bucket: Array[String] = col_buckets[c_var] as Array[String]
		bucket.sort_custom(func(a: String, b: String) -> bool:
			var ya: float = float(y_pos[a])
			var yb: float = float(y_pos[b])
			if absf(ya - yb) > 0.01:
				return ya < yb
			return a < b
		)
		for i: int in range(1, bucket.size()):
			var prev_y: float = float(y_pos[bucket[i - 1]])
			var cur_y: float = float(y_pos[bucket[i]])
			if cur_y < prev_y + min_step:
				y_pos[bucket[i]] = prev_y + min_step

	# Gentle one-pass parent re-center toward children midpoint (clamped inside column neighbors)
	for c_idx: int in range(max_col - 1, -1, -1):
		if not col_buckets.has(c_idx):
			continue
		var bucket: Array[String] = col_buckets[c_idx] as Array[String]
		for bi: int in range(bucket.size()):
			var nid: String = bucket[bi]
			var kids: Array[String] = tree_children[nid] as Array[String]
			if kids.is_empty():
				continue
			var first_y: float = float(y_pos[kids[0]])
			var last_y: float = float(y_pos[kids[kids.size() - 1]])
			var desired_y: float = (first_y + last_y) * 0.5
			var lo_y: float = (float(y_pos[bucket[bi - 1]]) + min_step) if bi > 0 else (header_h + pad_y)
			var hi_y: float = (float(y_pos[bucket[bi + 1]]) - min_step) if (bi + 1 < bucket.size()) else 1.0e9
			if lo_y <= hi_y:
				y_pos[nid] = clampf(desired_y, lo_y, hi_y)

	# 6. Assemble final rects & unscaled bounds
	var positions: Dictionary = {}
	var rects: Dictionary = {}
	var col_x: Dictionary = {}
	var max_x: float = 320.0
	var max_y: float = 200.0
	for c_i: int in range(max_col + 1):
		col_x[c_i] = pad_x + float(c_i) * (card_w + col_gap)

	for nid: String in topo:
		var c: int = int(columns[nid])
		var px: float = float(col_x[c])
		var py: float = roundf(float(y_pos[nid]))
		var pos: Vector2 = Vector2(px, py)
		positions[nid] = pos
		rects[nid] = Rect2(pos, Vector2(card_w, card_h))
		max_x = maxf(max_x, px + card_w)
		max_y = maxf(max_y, py + card_h)

	result["positions"] = positions
	result["rects"] = rects
	result["columns"] = columns
	result["col_x"] = col_x
	result["max_col"] = max_col
	result["primary_edges"] = primary_edges
	result["secondary_edges"] = secondary_edges
	result["roots"] = roots
	result["size"] = Vector2(max_x + pad_x + 28.0, max_y + pad_y + 18.0)
	result["warnings"] = warnings
	return result


static func _dfs_assign_y(
	nid: String,
	tree_children: Dictionary,
	y_pos: Dictionary,
	cursor: Array[float],
	row_step: float,
	visited: Dictionary
) -> float:
	if visited.has(nid):
		return float(y_pos.get(nid, cursor[0]))
	visited[nid] = true
	var kids: Array[String] = tree_children.get(nid, []) as Array[String]
	if kids.is_empty():
		var my_y: float = cursor[0]
		y_pos[nid] = my_y
		cursor[0] += row_step
		return my_y
	var first_y: float = 0.0
	var last_y: float = 0.0
	for i: int in range(kids.size()):
		var ky: float = _dfs_assign_y(kids[i], tree_children, y_pos, cursor, row_step, visited)
		if i == 0:
			first_y = ky
		last_y = ky
	var mid_y: float = (first_y + last_y) * 0.5
	y_pos[nid] = mid_y
	return mid_y


static func compute_lineage(node_id: String, prereqs_by_id: Dictionary, children_by_id: Dictionary) -> Dictionary:
	## Cycle-safe BFS returning all ancestor prerequisite IDs, downstream descendant IDs, and combined related set.
	var ancestors: Dictionary = {}
	var descendants: Dictionary = {}
	var related: Dictionary = {}
	if node_id.is_empty():
		return {"ancestors": ancestors, "descendants": descendants, "related": related}
	related[node_id] = true

	var q_up: Array[String] = [node_id]
	while not q_up.is_empty():
		var cur: String = q_up.pop_front()
		for pv: Variant in (prereqs_by_id.get(cur, []) as Array):
			var pid: String = str(pv)
			if not ancestors.has(pid) and pid != node_id:
				ancestors[pid] = true
				related[pid] = true
				q_up.append(pid)

	var q_dn: Array[String] = [node_id]
	while not q_dn.is_empty():
		var cur2: String = q_dn.pop_front()
		for cv: Variant in (children_by_id.get(cur2, []) as Array):
			var cid: String = str(cv)
			if not descendants.has(cid) and cid != node_id:
				descendants[cid] = true
				related[cid] = true
				q_dn.append(cid)

	return {"ancestors": ancestors, "descendants": descendants, "related": related}


static func sample_bezier_limb(p0: Vector2, p3: Vector2, steps: int = 16) -> PackedVector2Array:
	## Samples a smooth horizontal S-curve cubic Bezier limb from parent right port to child left port.
	var dx: float = maxf(42.0, absf(p3.x - p0.x) * 0.52)
	var p1: Vector2 = Vector2(p0.x + dx, p0.y)
	var p2: Vector2 = Vector2(p3.x - dx, p3.y)
	var pts: PackedVector2Array = PackedVector2Array()
	var n: int = maxi(4, steps)
	pts.resize(n + 1)
	for i: int in range(n + 1):
		var t: float = float(i) / float(n)
		var u: float = 1.0 - t
		var uu: float = u * u
		var tt: float = t * t
		pts[i] = (uu * u) * p0 + (3.0 * uu * t) * p1 + (3.0 * u * tt) * p2 + (tt * t) * p3
	return pts


static func hash_branch_color(branch_name: String) -> Color:
	## Deterministic fallback branch color for custom mod branches not in the standard palette.
	var h: int = abs(branch_name.hash())
	var hue: float = float(h % 360) / 360.0
	return Color.from_hsv(hue, 0.62, 0.90, 1.0)
