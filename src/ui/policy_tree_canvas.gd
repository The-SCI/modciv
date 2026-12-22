class_name PolicyTreeCanvas
extends Control
## Interactive visual Policy Tree graph renderer for Modciv.
## Dynamically lays out ANY mod's policies across topological tier columns and branch lanes,
## draws directional prerequisite connectors plus dashed red mutual-exclusion lines between
## rival capstones/ideologies, and opens detailed policy inspection on tap.

var _engine: SimulationEngine
var _human_nid: String = ""
var _ui_scale: float = 1.0
var _branch_filter: String = "all"
var _on_node_tapped: Callable

var _node_rects: Dictionary = {} # policy_id -> Rect2
var _node_states: Dictionary = {} # policy_id -> "adopted" | "affordable" | "available" | "exclusive_locked" | "locked"
var _edges: Array[Dictionary] = [] # {"from": String, "to": String}
var _excl_edges: Array[Dictionary] = [] # {"a": String, "b": String}
var _col_headers: Array[Dictionary] = [] # {"x": float, "w": float, "label": String, "color": Color}
var _node_buttons: Dictionary = {} # policy_id -> Button


func setup(
	engine: SimulationEngine,
	human_nid: String,
	ui_scale: float,
	on_node_tapped: Callable,
	branch_filter: String = "all"
) -> void:
	_engine = engine
	_human_nid = human_nid
	_ui_scale = clampf(ui_scale, 0.80, 1.50)
	_branch_filter = branch_filter
	_on_node_tapped = on_node_tapped
	rebuild()


func rebuild() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	_node_rects.clear()
	_node_states.clear()
	_edges.clear()
	_excl_edges.clear()
	_col_headers.clear()
	_node_buttons.clear()

	if _engine == null or _engine.state == null or _engine.ruleset == null:
		custom_minimum_size = Vector2(320, 200)
		queue_redraw()
		return

	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var nation: Dictionary = st.nations.get(_human_nid, {}) as Dictionary
	var adopted: Array = nation.get("active_policies", []) as Array
	var pts: int = int(nation.get("policy_points", 0))

	var all_pids: Array[String] = []
	for k: Variant in r.policies.keys():
		var pid_k: String = str(k)
		if _branch_filter != "all":
			var br: String = str(r.get_policy(pid_k).get("branch", "Civic"))
			if br != _branch_filter:
				continue
		all_pids.append(pid_k)
	if all_pids.is_empty():
		custom_minimum_size = Vector2(320, 180)
		queue_redraw()
		return

	var visible_set: Dictionary = {}
	for pid_v: String in all_pids:
		visible_set[pid_v] = true

	# 1. Compute topological depth columns
	var depths: Dictionary = {}
	var max_col: int = 0
	var min_col: int = 999
	for pid: String in all_pids:
		var d: int = _compute_depth(r, pid, depths, {})
		max_col = maxi(max_col, d)
		min_col = mini(min_col, d)
	if min_col > max_col:
		min_col = 0

	var col_count: int = maxi(1, max_col - min_col + 1)
	var columns: Array[Array] = []
	for _c: int in range(col_count):
		columns.append([])
	for pid: String in all_pids:
		columns[int(depths[pid]) - min_col].append(pid)

	# 2. Sort each column by Branch Lane order + prerequisite barycenter so child forks stay directly beside their parent!
	var branch_rank: Dictionary = {
		"Civic": 0,
		"Commerce": 1,
		"Military": 2,
		"Ideology": 3,
	}
	var row_index: Dictionary = {}
	for col_idx: int in range(columns.size()):
		var col_list: Array = columns[col_idx]
		col_list.sort_custom(func(a: Variant, b: Variant) -> bool:
			var pa: Dictionary = r.get_policy(str(a))
			var pb: Dictionary = r.get_policy(str(b))
			var ba_s: String = str(pa.get("branch", "Civic"))
			var bb_s: String = str(pb.get("branch", "Civic"))
			var ra: int = int(branch_rank.get(ba_s, 10))
			var rb: int = int(branch_rank.get(bb_s, 10))
			if ra != rb:
				return ra < rb
			if col_idx > 0:
				var bya: float = _barycenter_row(r, str(a), row_index)
				var byb: float = _barycenter_row(r, str(b), row_index)
				if absf(bya - byb) > 0.01:
					return bya < byb
			if ba_s != bb_s:
				return ba_s < bb_s
			var ca: int = int(pa.get("cost", 20))
			var cb: int = int(pb.get("cost", 20))
			if ca != cb:
				return ca < cb
			return str(a) < str(b)
		)
		for ri: int in range(col_list.size()):
			row_index[str(col_list[ri])] = float(ri)

	# 3. Compact high-readability branching tree spacing so cards fill mobile viewports immediately
	var card_w: float = roundf(234.0 * _ui_scale)
	var card_h: float = roundf(94.0 * _ui_scale)
	var col_gap: float = roundf(64.0 * _ui_scale)
	var row_gap: float = roundf(20.0 * _ui_scale)
	var pad_x: float = roundf(16.0 * _ui_scale)
	var header_h: float = roundf(36.0 * _ui_scale)
	var pad_y: float = roundf(10.0 * _ui_scale)

	var max_rows: int = 1
	for col_list: Array in columns:
		max_rows = maxi(max_rows, col_list.size())
	var content_h: float = float(max_rows) * card_h + float(maxi(0, max_rows - 1)) * row_gap

	var tier_names: Array[String] = ["Foundations", "Doctrinal Forks", "Specializations", "Ideologies"]
	var tier_cols: Array[Color] = [
		Color(0.32, 0.72, 0.96),
		Color(0.88, 0.68, 0.24),
		Color(0.76, 0.44, 0.96),
		Color(0.95, 0.42, 0.42),
	]

	var seen_excl_pairs: Dictionary = {}
	var font_sz: int = clampi(int(roundf(13.5 * _ui_scale)), 11, 22)

	for col_idx: int in range(columns.size()):
		var col_list: Array = columns[col_idx]
		var cx: float = pad_x + float(col_idx) * (card_w + col_gap)
		var abs_tier: int = min_col + col_idx
		var tname: String = tier_names[mini(abs_tier, tier_names.size() - 1)]
		var tcol: Color = tier_cols[mini(abs_tier, tier_cols.size() - 1)]
		_col_headers.append({
			"x": cx,
			"w": card_w,
			"label": "Tier %d • %s" % [abs_tier + 1, tname],
			"color": tcol,
		})

		# TOP-ALIGNED — zero empty dark void at scroll (0,0)!
		var y_offset: float = header_h + pad_y

		for ri: int in range(col_list.size()):
			var pid: String = str(col_list[ri])
			var pdef: Dictionary = r.get_policy(pid)
			var cy: float = y_offset + float(ri) * (card_h + row_gap)
			var rect: Rect2 = Rect2(cx, cy, card_w, card_h)
			_node_rects[pid] = rect

			var cost: int = CommandProcessor.get_scaled_cost(st, int(pdef.get("cost", 20)))
			var state_info: Dictionary = _classify_policy_state(r, pid, pdef, adopted, pts, cost)
			var state_str: String = str(state_info["state"])
			_node_states[pid] = state_str

			for pv: Variant in pdef.get("prerequisites", []):
				var pre_id: String = str(pv)
				if visible_set.has(pre_id):
					_edges.append({"from": pre_id, "to": pid})

			for ev: Variant in pdef.get("mutually_exclusive", []):
				var ex_id: String = str(ev)
				if visible_set.has(ex_id):
					var pair_key: String = ("%s|%s" % [pid, ex_id]) if pid < ex_id else ("%s|%s" % [ex_id, pid])
					if not seen_excl_pairs.has(pair_key):
						seen_excl_pairs[pair_key] = true
						_excl_edges.append({"a": pid, "b": ex_id})

			var branch_name: String = str(pdef.get("branch", "Civic"))
			var b_icon: String = _branch_icon(branch_name)
			var badge_ic: String = "🔒"
			var status_line: String = "%d🎭" % cost
			if state_str == "adopted":
				badge_ic = "✅"
				status_line = "Adopted ✓ • %s %s" % [b_icon, branch_name]
			elif state_str == "affordable":
				badge_ic = "🔓"
				status_line = "Ready! %d🎭 • %s %s" % [cost, b_icon, branch_name]
			elif state_str == "available":
				badge_ic = "⏳"
				status_line = "%d🎭 (Have %d) • %s %s" % [cost, pts, b_icon, branch_name]
			elif state_str == "exclusive_locked":
				badge_ic = "🚫"
				status_line = "Locked by %s" % str(state_info.get("blocked_by", "Rival"))
			else:
				badge_ic = "🔒"
				status_line = "%d🎭 • %s %s" % [cost, b_icon, branch_name]

			var has_excl: bool = not (pdef.get("mutually_exclusive", []) as Array).is_empty()
			var summary: String = str(pdef.get("description", ""))
			if has_excl and state_str != "exclusive_locked":
				summary = "✕Fork • " + summary
			if summary.length() > 36:
				summary = summary.substr(0, 33) + "..."

			var btn: Button = Button.new()
			btn.position = rect.position
			btn.size = rect.size
			btn.custom_minimum_size = rect.size
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.clip_text = true
			btn.add_theme_font_size_override("font_size", font_sz)
			btn.text = "%s %s\n%s\n%s" % [
				badge_ic,
				str(pdef.get("name", pid.capitalize())),
				status_line,
				summary,
			]
			_style_node_button(btn, state_str, _branch_color(branch_name))
			var tap_pid: String = pid
			var tap_st: String = state_str
			btn.pressed.connect(func() -> void:
				if _on_node_tapped.is_valid():
					_on_node_tapped.call(tap_pid, tap_st)
			)
			add_child(btn)
			_node_buttons[pid] = btn

	var extra_right_pad: float = roundf(34.0 * _ui_scale)
	var total_w: float = pad_x * 2.0 + float(columns.size()) * card_w + float(maxi(0, columns.size() - 1)) * col_gap + extra_right_pad
	var total_h: float = header_h + pad_y * 2.0 + content_h + roundf(12.0 * _ui_scale)
	custom_minimum_size = Vector2(total_w, total_h)
	size = custom_minimum_size
	queue_redraw()


func get_node_count() -> int:
	return _node_buttons.size()


func get_edge_count() -> int:
	return _edges.size()


func get_exclusion_pair_count() -> int:
	return _excl_edges.size()


func get_focus_scroll_pos(viewport_size: Vector2) -> Vector2:
	## Frames the first affordable (or available) policy card cleanly inside the viewport on open.
	var focus_id: String = ""
	var best_x: float = 1e9
	for target_st: String in ["affordable", "available"]:
		for pid_v: Variant in _node_states.keys():
			var pid: String = str(pid_v)
			if str(_node_states[pid]) == target_st and _node_rects.has(pid):
				var rx: float = (_node_rects[pid] as Rect2).position.x
				if rx < best_x:
					best_x = rx
					focus_id = pid
		if not focus_id.is_empty():
			break
	if focus_id.is_empty() or not _node_rects.has(focus_id):
		return Vector2.ZERO
	var r: Rect2 = _node_rects[focus_id] as Rect2
	return Vector2(maxf(0.0, r.position.x - viewport_size.x * 0.20), maxf(0.0, r.position.y - viewport_size.y * 0.28))


func _draw() -> void:
	if _col_headers.is_empty():
		return

	var font: Font = ThemeDB.fallback_font
	var header_h: float = roundf(36.0 * _ui_scale)
	var col_gap: float = roundf(64.0 * _ui_scale)
	var hdr_font_sz: int = clampi(int(roundf(13.5 * _ui_scale)), 11, 21)

	# 1. Alternating tier columns & header pills
	for i: int in range(_col_headers.size()):
		var ch: Dictionary = _col_headers[i]
		var cx: float = float(ch["x"])
		var cw: float = float(ch["w"])
		var tcol: Color = ch["color"] as Color
		var band_rect: Rect2 = Rect2(cx - col_gap * 0.35, 0.0, cw + col_gap * 0.70, size.y)
		var band_bg: Color = Color(0.08, 0.10, 0.17, 0.55) if (i % 2 == 0) else Color(0.11, 0.13, 0.22, 0.55)
		draw_rect(band_rect, band_bg, true)

		var pill: Rect2 = Rect2(cx, 4.0, cw, header_h - 8.0)
		draw_rect(pill, Color(tcol.r * 0.28, tcol.g * 0.28, tcol.b * 0.28, 0.94), true)
		draw_rect(pill, Color(tcol.r, tcol.g, tcol.b, 0.90), false, 1.8)
		var lbl: String = str(ch["label"])
		var ts: Vector2 = font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, hdr_font_sz)
		draw_string(font, Vector2(cx + (cw - ts.x) * 0.5, 4.0 + (header_h - 8.0 + ts.y * 0.55) * 0.5), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, hdr_font_sz, Color(0.96, 0.98, 1.0))

	# 2. Bold orthogonal branching prerequisite connectors
	for e: Dictionary in _edges:
		var from_id: String = str(e["from"])
		var to_id: String = str(e["to"])
		if not _node_rects.has(from_id) or not _node_rects.has(to_id):
			continue
		var r_from: Rect2 = _node_rects[from_id] as Rect2
		var r_to: Rect2 = _node_rects[to_id] as Rect2
		var p0: Vector2 = Vector2(r_from.end.x, r_from.position.y + r_from.size.y * 0.5)
		var p3: Vector2 = Vector2(r_to.position.x - 4.0, r_to.position.y + r_to.size.y * 0.5)
		var mid_x: float = p0.x + minf((p3.x - p0.x) * 0.5, col_gap * 0.52)
		var p1: Vector2 = Vector2(mid_x, p0.y)
		var p2: Vector2 = Vector2(mid_x, p3.y)

		var st_from: String = str(_node_states.get(from_id, "locked"))
		var st_to: String = str(_node_states.get(to_id, "locked"))
		var line_col: Color = Color(0.48, 0.56, 0.72, 0.84)
		var line_w: float = 2.6 * _ui_scale
		if st_from == "adopted" and st_to == "adopted":
			line_col = Color(0.28, 0.90, 0.50, 0.96)
			line_w = 3.5 * _ui_scale
		elif st_to == "affordable":
			line_col = Color(1.0, 0.82, 0.20, 1.0)
			line_w = 4.0 * _ui_scale
		elif st_from == "adopted" and st_to == "available":
			line_col = Color(0.45, 0.80, 1.0, 0.96)
			line_w = 3.2 * _ui_scale
		elif st_to == "exclusive_locked":
			line_col = Color(0.66, 0.26, 0.28, 0.62)

		draw_polyline(PackedVector2Array([p0, p1, p2, p3]), line_col, line_w, true)
		var ah: float = 6.5 * _ui_scale
		var tip: Vector2 = Vector2(r_to.position.x, p3.y)
		draw_colored_polygon(PackedVector2Array([
			tip,
			Vector2(tip.x - ah * 1.3, tip.y - ah * 0.75),
			Vector2(tip.x - ah * 1.3, tip.y + ah * 0.75),
		]), line_col)

	# 3. Dashed red connectors between mutually exclusive doctrinal forks
	for ex: Dictionary in _excl_edges:
		var aid: String = str(ex["a"])
		var bid: String = str(ex["b"])
		if not _node_rects.has(aid) or not _node_rects.has(bid):
			continue
		var ra: Rect2 = _node_rects[aid] as Rect2
		var rb: Rect2 = _node_rects[bid] as Rect2
		var top_r: Rect2 = ra if ra.position.y <= rb.position.y else rb
		var bot_r: Rect2 = rb if ra.position.y <= rb.position.y else ra
		var same_col: bool = absf(top_r.position.x - bot_r.position.x) < 8.0
		var v_gap: float = bot_r.position.y - top_r.end.y
		var ex_col: Color = Color(0.95, 0.30, 0.34, 0.92)
		if same_col and v_gap < 48.0 * _ui_scale:
			# Directly adjacent sibling fork: crisp vertical bar + ✕ badge right in the gap
			var pa: Vector2 = Vector2(top_r.position.x + top_r.size.x * 0.5, top_r.end.y)
			var pb: Vector2 = Vector2(bot_r.position.x + bot_r.size.x * 0.5, bot_r.position.y)
			draw_dashed_line(pa, pb, ex_col, 2.5 * _ui_scale, 4.0 * _ui_scale)
			var mid: Vector2 = (pa + pb) * 0.5
			draw_circle(mid, 9.5 * _ui_scale, Color(0.28, 0.06, 0.08, 0.98))
			draw_string(font, mid + Vector2(-5.5 * _ui_scale, 4.0 * _ui_scale), "✕", HORIZONTAL_ALIGNMENT_LEFT, -1, hdr_font_sz, Color(1.0, 0.45, 0.45))
		else:
			# Non-adjacent exclusive pair (e.g. 3-way ideology): clean right-edge bracket so it never crosses middle cards!
			var bx: float = maxf(top_r.end.x, bot_r.end.x) + 18.0 * _ui_scale
			var p_top: Vector2 = Vector2(top_r.end.x, top_r.position.y + top_r.size.y * 0.5)
			var p_bot: Vector2 = Vector2(bot_r.end.x, bot_r.position.y + bot_r.size.y * 0.5)
			var c1: Vector2 = Vector2(bx, p_top.y)
			var c2: Vector2 = Vector2(bx, p_bot.y)
			draw_dashed_line(p_top, c1, ex_col, 2.2 * _ui_scale, 4.0 * _ui_scale)
			draw_dashed_line(c1, c2, ex_col, 2.2 * _ui_scale, 4.0 * _ui_scale)
			draw_dashed_line(c2, p_bot, ex_col, 2.2 * _ui_scale, 4.0 * _ui_scale)
			var mid2: Vector2 = Vector2(bx, (p_top.y + p_bot.y) * 0.5)
			draw_circle(mid2, 9.0 * _ui_scale, Color(0.28, 0.06, 0.08, 0.98))
			draw_string(font, mid2 + Vector2(-5.5 * _ui_scale, 4.0 * _ui_scale), "✕", HORIZONTAL_ALIGNMENT_LEFT, -1, hdr_font_sz, Color(1.0, 0.45, 0.45))


static func _barycenter_row(r: Ruleset, pid: String, row_index: Dictionary) -> float:
	var sum_r: float = 0.0
	var cnt: int = 0
	for pv: Variant in r.get_policy(pid).get("prerequisites", []):
		var pre_id: String = str(pv)
		if row_index.has(pre_id):
			sum_r += float(row_index[pre_id])
			cnt += 1
	return sum_r / float(cnt) if cnt > 0 else 99.0


static func _compute_depth(r: Ruleset, pid: String, memo: Dictionary, visiting: Dictionary) -> int:
	if memo.has(pid):
		return int(memo[pid])
	if visiting.has(pid):
		return 0
	visiting[pid] = true
	var best: int = 0
	for pv: Variant in r.get_policy(pid).get("prerequisites", []):
		var pre_id: String = str(pv)
		if r.policies.has(pre_id):
			best = maxi(best, _compute_depth(r, pre_id, memo, visiting) + 1)
	visiting.erase(pid)
	memo[pid] = best
	return best


static func _classify_policy_state(r: Ruleset, pid: String, pdef: Dictionary, adopted: Array, pts: int, cost: int) -> Dictionary:
	if adopted.has(pid):
		return {"state": "adopted"}
	for ev: Variant in pdef.get("mutually_exclusive", []):
		var ex_id: String = str(ev)
		if adopted.has(ex_id):
			return {"state": "exclusive_locked", "blocked_by": str(r.get_policy(ex_id).get("name", ex_id))}
	for pv: Variant in pdef.get("prerequisites", []):
		if not adopted.has(str(pv)):
			return {"state": "locked"}
	if pts >= cost:
		return {"state": "affordable"}
	return {"state": "available"}


static func _branch_icon(branch: String) -> String:
	match branch:
		"Civic":
			return "🏛"
		"Commerce":
			return "🪙"
		"Military":
			return "⚔"
		"Ideology":
			return "⚖"
		_:
			return "📜"


static func _branch_color(branch: String) -> Color:
	match branch:
		"Civic":
			return Color(0.32, 0.74, 0.96)
		"Commerce":
			return Color(0.95, 0.76, 0.24)
		"Military":
			return Color(0.94, 0.36, 0.36)
		"Ideology":
			return Color(0.76, 0.44, 0.96)
		_:
			return Color(0.62, 0.72, 0.88)


func _style_node_button(btn: Button, state_str: String, branch_col: Color) -> void:
	var bg: Color = Color(0.10, 0.14, 0.21, 0.96)
	var border: Color = Color(0.28, 0.36, 0.48, 0.92)
	var font_col: Color = Color(0.76, 0.82, 0.90)
	var bw: int = 2
	match state_str:
		"adopted":
			bg = Color(0.08, 0.24, 0.17, 0.97)
			border = Color(0.28, 0.86, 0.48, 0.96)
			font_col = Color(0.88, 1.0, 0.92)
			bw = 3
		"affordable":
			bg = Color(0.22, 0.18, 0.06, 0.98)
			border = Color(0.98, 0.82, 0.18, 1.0)
			font_col = Color(1.0, 0.98, 0.88)
			bw = 3
		"available":
			bg = Color(0.13, 0.20, 0.34, 0.97)
			border = branch_col.lightened(0.18)
			font_col = Color(0.96, 0.98, 1.0)
			bw = 2
		"exclusive_locked":
			bg = Color(0.18, 0.08, 0.10, 0.90)
			border = Color(0.66, 0.24, 0.28, 0.85)
			font_col = Color(0.84, 0.62, 0.65)
			bw = 2
		_:
			bg = Color(0.08, 0.11, 0.16, 0.92)
			border = Color(0.24, 0.30, 0.40, 0.85)
			font_col = Color(0.64, 0.71, 0.82)

	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = int(roundf(10.0 * _ui_scale))
	sb.content_margin_right = int(roundf(8.0 * _ui_scale))
	sb.content_margin_top = int(roundf(6.0 * _ui_scale))
	sb.content_margin_bottom = int(roundf(6.0 * _ui_scale))

	var sb_hi: StyleBoxFlat = sb.duplicate() as StyleBoxFlat
	sb_hi.bg_color = bg.lightened(0.12)
	sb_hi.border_color = border.lightened(0.18)

	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb_hi)
	btn.add_theme_stylebox_override("focus", sb_hi)
	btn.add_theme_stylebox_override("pressed", sb_hi)
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.98, 0.88))
