class_name TechTreeCanvas
extends Control
## Interactive visual Technology Tree graph renderer for Modciv.
## Dynamically lays out ANY mod's technologies into topological DAG columns with
## barycenter row ordering, draws color-coded directional prerequisite connectors,
## highlights active/queued research paths, and opens detailed tech inspection on tap.

var _engine: SimulationEngine
var _human_nid: String = ""
var _ui_scale: float = 1.0
var _branch_filter: String = "all"
var _on_node_tapped: Callable

var _node_rects: Dictionary = {} # tech_id -> Rect2
var _node_states: Dictionary = {} # tech_id -> "completed" | "researching" | "queued" | "available" | "locked"
var _edges: Array[Dictionary] = [] # {"from": String, "to": String}
var _col_headers: Array[Dictionary] = [] # {"x": float, "w": float, "label": String, "color": Color}
var _node_buttons: Dictionary = {} # tech_id -> Button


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
	_col_headers.clear()
	_node_buttons.clear()

	if _engine == null or _engine.state == null or _engine.ruleset == null:
		custom_minimum_size = Vector2(320, 200)
		queue_redraw()
		return

	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var nation: Dictionary = st.nations.get(_human_nid, {}) as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var cur_tid: String = str(nation.get("current_tech_id", ""))
	var rqueue: Array = nation.get("research_queue", []) as Array
	var sci_yid: String = r.get_yield_id_for_role("research", "science")
	var sci_inc: int = maxi(1, int(_engine.get_nation_income(_human_nid).get(sci_yid, 1)))
	var sci_prog: int = int(nation.get("science_progress", 0))

	var all_tids: Array[String] = []
	for k: Variant in r.technologies.keys():
		var tid_k: String = str(k)
		if _branch_filter != "all":
			var br: String = str(r.get_tech(tid_k).get("branch", ""))
			if br != _branch_filter:
				continue
		all_tids.append(tid_k)
	if all_tids.is_empty():
		custom_minimum_size = Vector2(320, 180)
		queue_redraw()
		return

	var visible_set: Dictionary = {}
	for tid_v: String in all_tids:
		visible_set[tid_v] = true

	# 1. Compute topological DAG column depths (memoized with cycle protection)
	var depths: Dictionary = {}
	var max_col: int = 0
	var min_col: int = 999
	for tid: String in all_tids:
		var d: int = _compute_depth(r, tid, depths, {})
		max_col = maxi(max_col, d)
		min_col = mini(min_col, d)
	if min_col > max_col:
		min_col = 0

	var columns: Array[Array] = []
	for _c: int in range(maxi(1, max_col - min_col + 1)):
		columns.append([])
	for tid: String in all_tids:
		columns[int(depths[tid]) - min_col].append(tid)

	# 2. Sort columns preserving 4 strategic branch lanes (Civic, Maritime, Scholarship, Military) + prerequisite barycenter
	var branch_rank: Dictionary = {
		"Civic": 0,
		"Maritime": 1,
		"Scholarship": 2,
		"Military": 3,
	}
	var row_index: Dictionary = {}
	for col_idx: int in range(columns.size()):
		var col_list: Array = columns[col_idx]
		col_list.sort_custom(func(a: Variant, b: Variant) -> bool:
			var ta: Dictionary = r.get_tech(str(a))
			var tb: Dictionary = r.get_tech(str(b))
			var ra: int = int(branch_rank.get(str(ta.get("branch", "")), 5))
			var rb: int = int(branch_rank.get(str(tb.get("branch", "")), 5))
			if ra != rb:
				return ra < rb
			if col_idx > 0:
				var ba: float = _barycenter_row(r, str(a), row_index)
				var bb: float = _barycenter_row(r, str(b), row_index)
				if absf(ba - bb) > 0.01:
					return ba < bb
			var ea: int = r.get_era_order(str(ta.get("era", "")))
			var eb: int = r.get_era_order(str(tb.get("era", "")))
			if ea != eb:
				return ea < eb
			return int(ta.get("cost", 20)) < int(tb.get("cost", 20))
		)
		for ri: int in range(col_list.size()):
			row_index[str(col_list[ri])] = float(ri)

	# 3. Compact high-readability geometry so 4+ rows & 4+ columns fill mobile screens immediately
	var card_w: float = roundf(228.0 * _ui_scale)
	var card_h: float = roundf(94.0 * _ui_scale)
	var col_gap: float = roundf(56.0 * _ui_scale)
	var row_gap: float = roundf(14.0 * _ui_scale)
	var pad_x: float = roundf(16.0 * _ui_scale)
	var header_h: float = roundf(36.0 * _ui_scale)
	var pad_y: float = roundf(10.0 * _ui_scale)

	var max_rows: int = 1
	for col_list: Array in columns:
		max_rows = maxi(max_rows, col_list.size())
	var content_h: float = float(max_rows) * card_h + float(maxi(0, max_rows - 1)) * row_gap

	# 4. Classify every node and build interactive Tech Cards (TOP-ALIGNED — zero empty void at scroll 0,0!)
	var font_sz: int = clampi(int(roundf(13.5 * _ui_scale)), 11, 22)
	for col_idx: int in range(columns.size()):
		var col_list: Array = columns[col_idx]
		var cx: float = pad_x + float(col_idx) * (card_w + col_gap)

		# Dominant era label for column header
		var era_id: String = ""
		var best_era_ord: int = -1
		for tv: Variant in col_list:
			var eid: String = str(r.get_tech(str(tv)).get("era", ""))
			var eord: int = r.get_era_order(eid)
			if eord > best_era_ord:
				best_era_ord = eord
				era_id = eid
		var era_def: Dictionary = r.eras.get(era_id, {}) as Dictionary
		var era_name: String = str(era_def.get("name", era_id.capitalize())).replace(" Era", "")
		var era_col: Color = Color.from_string(str(era_def.get("color", "#38bdf8")), Color(0.22, 0.74, 0.96))
		_col_headers.append({
			"x": cx,
			"w": card_w,
			"label": "T%d • %s" % [min_col + col_idx + 1, era_name],
			"color": era_col,
		})

		var y_offset: float = header_h + pad_y

		for ri: int in range(col_list.size()):
			var tid: String = str(col_list[ri])
			var tdef: Dictionary = r.get_tech(tid)
			var cy: float = y_offset + float(ri) * (card_h + row_gap)
			var rect: Rect2 = Rect2(cx, cy, card_w, card_h)
			_node_rects[tid] = rect

			var state_str: String = _classify_tech_state(tid, tdef, unlocked, cur_tid, rqueue)
			_node_states[tid] = state_str

			for pv: Variant in tdef.get("prerequisites", []):
				var pid: String = str(pv)
				if visible_set.has(pid):
					_edges.append({"from": pid, "to": tid})

			var tcost: int = CommandProcessor.get_scaled_cost(st, int(tdef.get("cost", 30)))
			var q_pos: int = rqueue.find(tid)
			var branch_s: String = str(tdef.get("branch", ""))
			var b_ic: String = _tech_branch_icon(branch_s)
			var br_tag: String = (" • %s" % b_ic) if not b_ic.is_empty() else ""
			var status_line: String = ""
			var badge_ic: String = "🔒"
			if state_str == "completed":
				badge_ic = "✅"
				status_line = "Researched ✓" + br_tag
			elif state_str == "researching":
				badge_ic = "🔬"
				var pct: int = clampi(int(round(float(sci_prog) * 100.0 / float(maxi(1, tcost)))), 0, 100)
				var rem_t: int = maxi(1, int(ceil(float(maxi(1, tcost - sci_prog)) / float(sci_inc))))
				status_line = "Active %d%% (~%dT)%s" % [pct, rem_t, br_tag]
			elif state_str == "queued":
				badge_ic = "🎯"
				var est_t: int = maxi(1, int(ceil(float(tcost) / float(sci_inc))))
				status_line = "Queued #%d • %d🔬 (~%dT)" % [q_pos + 1, tcost, est_t]
			elif state_str == "available":
				badge_ic = "🔓"
				var est_a: int = maxi(1, int(ceil(float(tcost) / float(sci_inc))))
				status_line = "%d🔬 (~%dT)%s" % [tcost, est_a, br_tag]
			else:
				badge_ic = "🔒"
				var est_l: int = maxi(1, int(ceil(float(tcost) / float(sci_inc))))
				status_line = "%d🔬 (~%dT)%s" % [tcost, est_l, br_tag]

			var unlock_txt: String = _summarize_tech_unlocks(r, tid, tdef, _human_nid)
			var btn: Button = Button.new()
			btn.position = rect.position
			btn.size = rect.size
			btn.custom_minimum_size = rect.size
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.clip_text = true
			btn.add_theme_font_size_override("font_size", font_sz)
			btn.text = "%s %s\n%s\n%s" % [
				badge_ic,
				str(tdef.get("name", tid.capitalize())),
				status_line,
				unlock_txt,
			]
			_style_node_button(btn, state_str, era_col)
			var tap_tid: String = tid
			var tap_state: String = state_str
			btn.pressed.connect(func() -> void:
				if _on_node_tapped.is_valid():
					_on_node_tapped.call(tap_tid, tap_state)
			)
			add_child(btn)
			_node_buttons[tid] = btn

	var total_w: float = pad_x * 2.0 + float(columns.size()) * card_w + float(maxi(0, columns.size() - 1)) * col_gap
	var total_h: float = header_h + pad_y * 2.0 + content_h + roundf(12.0 * _ui_scale)
	custom_minimum_size = Vector2(total_w, total_h)
	size = custom_minimum_size
	queue_redraw()


func get_node_count() -> int:
	return _node_buttons.size()


func get_edge_count() -> int:
	return _edges.size()


func get_focus_scroll_pos(viewport_size: Vector2) -> Vector2:
	## Returns the ideal scroll offset to frame the active researching tech (or first available tech)
	## immediately inside the viewport on open.
	var focus_id: String = ""
	for tid_v: Variant in _node_states.keys():
		var tid: String = str(tid_v)
		if str(_node_states[tid]) == "researching":
			focus_id = tid
			break
	if focus_id.is_empty():
		var best_x: float = 1e9
		for tid_v: Variant in _node_states.keys():
			var tid: String = str(tid_v)
			if str(_node_states[tid]) == "available" and _node_rects.has(tid):
				var rx: float = (_node_rects[tid] as Rect2).position.x
				if rx < best_x:
					best_x = rx
					focus_id = tid
	if focus_id.is_empty() or not _node_rects.has(focus_id):
		return Vector2.ZERO
	var r: Rect2 = _node_rects[focus_id] as Rect2
	var sx: float = maxf(0.0, r.position.x - viewport_size.x * 0.25)
	var sy: float = maxf(0.0, r.position.y - viewport_size.y * 0.30)
	return Vector2(sx, sy)


func _draw() -> void:
	if _col_headers.is_empty():
		return

	var font: Font = ThemeDB.fallback_font
	var header_h: float = roundf(36.0 * _ui_scale)
	var col_gap: float = roundf(56.0 * _ui_scale)
	var hdr_font_sz: int = clampi(int(roundf(13.5 * _ui_scale)), 11, 21)

	# 1. Subtle alternating era column bands & header pills
	for i: int in range(_col_headers.size()):
		var ch: Dictionary = _col_headers[i]
		var cx: float = float(ch["x"])
		var cw: float = float(ch["w"])
		var ecol: Color = ch["color"] as Color
		var band_rect: Rect2 = Rect2(cx - col_gap * 0.35, 0.0, cw + col_gap * 0.70, size.y)
		var band_bg: Color = Color(0.07, 0.11, 0.17, 0.55) if (i % 2 == 0) else Color(0.10, 0.14, 0.22, 0.55)
		draw_rect(band_rect, band_bg, true)

		var pill: Rect2 = Rect2(cx, 4.0, cw, header_h - 8.0)
		draw_rect(pill, Color(ecol.r * 0.28, ecol.g * 0.28, ecol.b * 0.28, 0.94), true)
		draw_rect(pill, Color(ecol.r, ecol.g, ecol.b, 0.90), false, 1.8)
		var lbl: String = str(ch["label"])
		var ts: Vector2 = font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, hdr_font_sz)
		draw_string(font, Vector2(cx + (cw - ts.x) * 0.5, 4.0 + (header_h - 8.0 + ts.y * 0.55) * 0.5), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, hdr_font_sz, Color(0.96, 0.98, 1.0))

	# 2. Bold orthogonal prerequisite connector lines + arrowheads behind buttons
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
		var line_col: Color = Color(0.46, 0.58, 0.74, 0.84)
		var line_w: float = 2.6 * _ui_scale
		if st_from == "completed" and st_to == "completed":
			line_col = Color(0.28, 0.90, 0.50, 0.96)
			line_w = 3.5 * _ui_scale
		elif st_to == "researching" or st_to == "queued":
			line_col = Color(1.0, 0.82, 0.16, 1.0) if st_to == "researching" else Color(0.24, 0.88, 1.0, 0.98)
			line_w = 4.2 * _ui_scale
		elif st_from == "completed" and st_to == "available":
			line_col = Color(0.45, 0.80, 1.0, 0.96)
			line_w = 3.3 * _ui_scale

		draw_polyline(PackedVector2Array([p0, p1, p2, p3]), line_col, line_w, true)
		var ah: float = 6.5 * _ui_scale
		var tip: Vector2 = Vector2(r_to.position.x, p3.y)
		draw_colored_polygon(PackedVector2Array([
			tip,
			Vector2(tip.x - ah * 1.3, tip.y - ah * 0.75),
			Vector2(tip.x - ah * 1.3, tip.y + ah * 0.75),
		]), line_col)


static func _compute_depth(r: Ruleset, tid: String, memo: Dictionary, visiting: Dictionary) -> int:
	if memo.has(tid):
		return int(memo[tid])
	if visiting.has(tid):
		return 0
	visiting[tid] = true
	var best: int = 0
	for pv: Variant in r.get_tech(tid).get("prerequisites", []):
		var pid: String = str(pv)
		if r.technologies.has(pid):
			best = maxi(best, _compute_depth(r, pid, memo, visiting) + 1)
	visiting.erase(tid)
	memo[tid] = best
	return best


static func _barycenter_row(r: Ruleset, tid: String, row_index: Dictionary) -> float:
	var sum_r: float = 0.0
	var cnt: int = 0
	for pv: Variant in r.get_tech(tid).get("prerequisites", []):
		var pid: String = str(pv)
		if row_index.has(pid):
			sum_r += float(row_index[pid])
			cnt += 1
	return sum_r / float(cnt) if cnt > 0 else 99.0


static func _classify_tech_state(tid: String, tdef: Dictionary, unlocked: Array, cur_tid: String, rqueue: Array) -> String:
	if unlocked.has(tid):
		return "completed"
	if tid == cur_tid:
		return "researching"
	if rqueue.has(tid):
		return "queued"
	for pv: Variant in tdef.get("prerequisites", []):
		if not unlocked.has(str(pv)):
			return "locked"
	return "available"


static func _tech_branch_icon(branch: String) -> String:
	match branch:
		"Civic":
			return "🌾Civic"
		"Maritime":
			return "⛵Sea"
		"Scholarship":
			return "📜Sci"
		"Military":
			return "⚔War"
		_:
			return ""


static func _summarize_tech_unlocks(r: Ruleset, tid: String, tdef: Dictionary, nation_id: String = "") -> String:
	var items: PackedStringArray = PackedStringArray()
	for u_var: Variant in r.units.values():
		var u: Dictionary = u_var as Dictionary
		var uid: String = str(u.get("id", ""))
		if str(u.get("required_tech", "")) == tid:
			if not nation_id.is_empty() and not r.is_unit_available_to_nation(uid, nation_id):
				continue
			var prefix: String = "⭐" if r.is_unit_unique(uid) else "⚔"
			items.append(prefix + str(u.get("name", uid)))
	for b_var: Variant in r.buildings.values():
		var b: Dictionary = b_var as Dictionary
		var bid: String = str(b.get("id", ""))
		if str(b.get("required_tech", "")) == tid:
			if not nation_id.is_empty() and not r.is_building_available_to_nation(bid, nation_id):
				continue
			var bpref: String = "🌟" if bool(b.get("is_wonder", false)) else "🏛"
			items.append(bpref + str(b.get("name", bid)))
	for i_var: Variant in r.improvements.values():
		var imp: Dictionary = i_var as Dictionary
		if str(imp.get("required_tech", "")) == tid:
			items.append("⚒" + str(imp.get("name", imp.get("id", ""))))
	for ab_v: Variant in tdef.get("abilities", []):
		var ab: String = str(ab_v)
		if ab == "can_embark":
			items.append("⛵Embark")
		elif ab == "ocean_capable":
			items.append("🌊Ocean")
		elif ab == "bridge_rivers":
			items.append("🌉Bridges")
		elif ab.begins_with("army_capacity:"):
			items.append("👥+1 Army")
		elif ab.begins_with("trade_route_cap:"):
			items.append("🐫+1 Trade")
		elif ab.begins_with("builder_charges:"):
			items.append("⚒+1 Charge")
		elif ab.begins_with("city_hp:"):
			items.append("🛡City HP")
		elif ab.begins_with("city_yield_modifier:science"):
			items.append("🔬+Sci%")
		elif ab.begins_with("city_yield_modifier:food"):
			items.append("🌾+Food%")
		elif ab.begins_with("city_yield_modifier:culture"):
			items.append("🎭+Cult%")
		elif ab.begins_with("build_cost_mod:building"):
			items.append("🏛-Bldg%")
		elif ab.begins_with("unit_stat_mod:tag=naval:moves"):
			items.append("⛵+1 Move")
		elif ab.begins_with("unit_stat_mod:"):
			items.append("⚔Unit Boost")
	if items.is_empty():
		return "✦ Core Advancement"
	if items.size() > 2:
		return "%s • %s +%d" % [items[0], items[1], items.size() - 2]
	return " • ".join(items)


func _style_node_button(btn: Button, state_str: String, era_col: Color) -> void:
	var bg: Color = Color(0.10, 0.14, 0.21, 0.96)
	var border: Color = Color(0.28, 0.36, 0.48, 0.92)
	var font_col: Color = Color(0.76, 0.82, 0.90)
	var bw: int = 2
	match state_str:
		"completed":
			bg = Color(0.08, 0.24, 0.17, 0.97)
			border = Color(0.28, 0.86, 0.48, 0.96)
			font_col = Color(0.88, 1.0, 0.92)
		"researching":
			bg = Color(0.22, 0.18, 0.06, 0.98)
			border = Color(0.98, 0.82, 0.16, 1.0)
			font_col = Color(1.0, 0.98, 0.88)
			bw = 3
		"queued":
			bg = Color(0.08, 0.22, 0.28, 0.97)
			border = Color(0.22, 0.84, 0.96, 0.96)
			font_col = Color(0.90, 0.98, 1.0)
			bw = 3
		"available":
			bg = Color(0.13, 0.21, 0.34, 0.97)
			border = era_col.lightened(0.20)
			font_col = Color(0.97, 0.98, 1.0)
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
