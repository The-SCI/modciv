class_name TechTreeCanvas
extends Control
## Interactive visual Technology Tree graph renderer for Modciv.
## Dynamically lays out ANY mod's technologies into topological DAG columns with
## barycenter row ordering, draws color-coded directional prerequisite connectors,
## renders crisp sprite thumbnails & color-coded category pills for every Unit,
## Building, World Wonder, Improvement, Victory & Empire Bonus unlocked by each tech,
## and highlights the currently inspected node for the inline Tech Tree inspector.

var _engine: SimulationEngine
var _human_nid: String = ""
var _ui_scale: float = 1.0
var _branch_filter: String = "all"
var _on_node_tapped: Callable
var _unit_sprites: UnitSpriteLibrary = null
var _structure_sprites: StructureSpriteLibrary = null
var _selected_tech_id: String = ""

var _node_rects: Dictionary = {} # tech_id -> Rect2
var _node_states: Dictionary = {} # tech_id -> "completed" | "researching" | "queued" | "available" | "locked"
var _node_era_colors: Dictionary = {} # tech_id -> Color
var _edges: Array[Dictionary] = [] # {"from": String, "to": String}
var _col_headers: Array[Dictionary] = [] # {"x": float, "w": float, "label": String, "color": Color}
var _node_buttons: Dictionary = {} # tech_id -> Button


func setup(
	engine: SimulationEngine,
	human_nid: String,
	ui_scale: float,
	on_node_tapped: Callable,
	branch_filter: String = "all",
	unit_sprites: UnitSpriteLibrary = null,
	structure_sprites: StructureSpriteLibrary = null,
	selected_tech_id: String = ""
) -> void:
	_engine = engine
	_human_nid = human_nid
	_ui_scale = clampf(ui_scale, 0.80, 1.50)
	_branch_filter = branch_filter
	_on_node_tapped = on_node_tapped
	_unit_sprites = unit_sprites
	_structure_sprites = structure_sprites
	_selected_tech_id = selected_tech_id
	rebuild()


func set_selected_tech(tid: String) -> void:
	var prev_id: String = _selected_tech_id
	_selected_tech_id = tid
	if not prev_id.is_empty() and _node_buttons.has(prev_id):
		_style_node_button(
			_node_buttons[prev_id] as Button,
			str(_node_states.get(prev_id, "locked")),
			_node_era_colors.get(prev_id, Color(0.22, 0.74, 0.96)) as Color,
			false
		)
	if not tid.is_empty() and _node_buttons.has(tid):
		_style_node_button(
			_node_buttons[tid] as Button,
			str(_node_states.get(tid, "locked")),
			_node_era_colors.get(tid, Color(0.22, 0.74, 0.96)) as Color,
			true
		)
	queue_redraw()


func get_selected_tech_id() -> String:
	return _selected_tech_id


func rebuild() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	_node_rects.clear()
	_node_states.clear()
	_node_era_colors.clear()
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

	# 3. Compact scannable node cards with sprite unlock pills (3+ full rows visible above inline inspector!)
	var card_w: float = roundf(268.0 * _ui_scale)
	var card_h: float = roundf(102.0 * _ui_scale)
	var col_gap: float = roundf(50.0 * _ui_scale)
	var row_gap: float = roundf(12.0 * _ui_scale)
	var pad_x: float = roundf(14.0 * _ui_scale)
	var header_h: float = roundf(34.0 * _ui_scale)
	var pad_y: float = roundf(8.0 * _ui_scale)

	var max_rows: int = 1
	for col_list: Array in columns:
		max_rows = maxi(max_rows, col_list.size())
	var content_h: float = float(max_rows) * card_h + float(maxi(0, max_rows - 1)) * row_gap

	# 4. Classify every node and build visual interactive Tech Cards (TOP-ALIGNED)
	var title_fs: int = clampi(int(roundf(14.0 * _ui_scale)), 12, 22)
	var meta_fs: int = clampi(int(roundf(11.5 * _ui_scale)), 10, 18)
	var pill_fs: int = clampi(int(roundf(11.5 * _ui_scale)), 10, 17)
	var sprite_px: float = roundf(19.0 * _ui_scale)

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
			_node_era_colors[tid] = era_col

			for pv: Variant in tdef.get("prerequisites", []):
				var pid: String = str(pv)
				if visible_set.has(pid):
					_edges.append({"from": pid, "to": tid})

			var tcost: int = CommandProcessor.get_scaled_cost(st, int(tdef.get("cost", 30)))
			var q_pos: int = rqueue.find(tid)
			var status_short: String = ""
			var badge_ic: String = "🔒"
			var status_col: Color = Color(0.70, 0.78, 0.88)
			if state_str == "completed":
				badge_ic = "✅"
				status_short = "Done ✓"
				status_col = Color(0.55, 0.96, 0.68)
			elif state_str == "researching":
				badge_ic = "🔬"
				var pct: int = clampi(int(round(float(sci_prog) * 100.0 / float(maxi(1, tcost)))), 0, 100)
				var rem_t: int = maxi(1, int(ceil(float(maxi(1, tcost - sci_prog)) / float(sci_inc))))
				status_short = "%d%% • %dT" % [pct, rem_t]
				status_col = Color(1.0, 0.88, 0.36)
			elif state_str == "queued":
				badge_ic = "🎯"
				var est_t: int = maxi(1, int(ceil(float(tcost) / float(sci_inc))))
				status_short = "#%d • %dT" % [q_pos + 1, est_t]
				status_col = Color(0.45, 0.92, 1.0)
			elif state_str == "available":
				badge_ic = "🔓"
				var est_a: int = maxi(1, int(ceil(float(tcost) / float(sci_inc))))
				status_short = "%d🔬 ~%dT" % [tcost, est_a]
				status_col = Color(0.84, 0.92, 1.0)
			else:
				badge_ic = "🔒"
				var est_l: int = maxi(1, int(ceil(float(tcost) / float(sci_inc))))
				status_short = "%d🔬 ~%dT" % [tcost, est_l]
				status_col = Color(0.60, 0.68, 0.80)

			var unlocks: Array[Dictionary] = collect_tech_unlocks(r, tid, _human_nid)
			var summary_txt: String = _summarize_tech_unlocks(r, tid, tdef, _human_nid)
			var btn: Button = Button.new()
			btn.name = "TechNode_" + tid
			btn.position = rect.position
			btn.size = rect.size
			btn.custom_minimum_size = rect.size
			btn.clip_contents = true
			btn.text = ""
			btn.tooltip_text = "%s %s (%s)\n%s" % [badge_ic, str(tdef.get("name", tid.capitalize())), status_short, summary_txt]
			_style_node_button(btn, state_str, era_col, tid == _selected_tech_id)

			# Rich visual interior (mouse_filter = IGNORE so the whole Button receives taps cleanly)
			var mc: MarginContainer = MarginContainer.new()
			mc.set_anchors_preset(Control.PRESET_FULL_RECT)
			mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mc.add_theme_constant_override("margin_left", int(roundf(9.0 * _ui_scale)))
			mc.add_theme_constant_override("margin_right", int(roundf(8.0 * _ui_scale)))
			mc.add_theme_constant_override("margin_top", int(roundf(6.0 * _ui_scale)))
			mc.add_theme_constant_override("margin_bottom", int(roundf(5.0 * _ui_scale)))

			var vb: VBoxContainer = VBoxContainer.new()
			vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_theme_constant_override("separation", int(roundf(4.0 * _ui_scale)))

			# Row 1: Badge + Tech Name | Cost/Turns
			var hdr: HBoxContainer = HBoxContainer.new()
			hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hdr.add_theme_constant_override("separation", 4)

			var nm_lbl: Label = Label.new()
			nm_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			nm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm_lbl.clip_text = true
			nm_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			nm_lbl.text = "%s %s" % [badge_ic, str(tdef.get("name", tid.capitalize()))]
			nm_lbl.add_theme_font_size_override("font_size", title_fs)
			nm_lbl.add_theme_color_override("font_color", _title_color_for_state(state_str))
			hdr.add_child(nm_lbl)

			var st_lbl: Label = Label.new()
			st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			st_lbl.text = status_short
			st_lbl.add_theme_font_size_override("font_size", meta_fs)
			st_lbl.add_theme_color_override("font_color", status_col)
			hdr.add_child(st_lbl)
			vb.add_child(hdr)

			# Row 2: Visual Unlock Pills (Sprite Thumbnail + Color-Coded Category Badge)
			var flow: HFlowContainer = HFlowContainer.new()
			flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			flow.size_flags_vertical = Control.SIZE_EXPAND_FILL
			flow.add_theme_constant_override("h_separation", int(roundf(4.0 * _ui_scale)))
			flow.add_theme_constant_override("v_separation", int(roundf(4.0 * _ui_scale)))

			for item: Dictionary in unlocks:
				flow.add_child(_build_unlock_pill(item, sprite_px, pill_fs))
			vb.add_child(flow)

			mc.add_child(vb)
			btn.add_child(mc)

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


func _build_unlock_pill(item: Dictionary, sprite_px: float, pill_fs: int) -> PanelContainer:
	var kind: String = str(item.get("kind", "ability"))
	var is_unique: bool = bool(item.get("unique", false))
	var is_wonder: bool = bool(item.get("wonder", false))
	var colors: Dictionary = get_unlock_pill_colors(kind, is_unique, is_wonder)

	var pill: PanelContainer = PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb: StyleBoxFlat = StyleBoxFlat.new()
	psb.bg_color = colors["bg"] as Color
	psb.border_color = colors["border"] as Color
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(5)
	psb.content_margin_left = 4
	psb.content_margin_right = 5
	psb.content_margin_top = 1
	psb.content_margin_bottom = 1
	pill.add_theme_stylebox_override("panel", psb)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 3)

	var tex: Texture2D = _resolve_unlock_texture(kind, str(item.get("id", "")))
	if tex != null:
		var tr: TextureRect = TextureRect.new()
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(sprite_px, sprite_px)
		tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(tr)

	var lbl: Label = Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var prefix_ic: String = ""
	if tex == null:
		prefix_ic = str(item.get("fallback_icon", ""))
	elif is_unique:
		prefix_ic = "⭐"
	elif is_wonder:
		prefix_ic = "🌟"
	lbl.text = prefix_ic + str(item.get("short_label", item.get("name", "")))
	lbl.add_theme_font_size_override("font_size", pill_fs)
	lbl.add_theme_color_override("font_color", colors["text"] as Color)
	hb.add_child(lbl)

	pill.add_child(hb)
	return pill


func _resolve_unlock_texture(kind: String, item_id: String) -> Texture2D:
	if item_id.is_empty():
		return null
	if kind == "unit" and _unit_sprites != null and _unit_sprites.has_unit_sprite(item_id):
		var pdata: Dictionary = _unit_sprites.get_pose_data(item_id, "idle", false)
		return pdata.get("texture", null) as Texture2D
	if kind == "building" and _structure_sprites != null:
		return _structure_sprites.get_building_texture(item_id)
	if kind == "improvement" and _structure_sprites != null:
		return _structure_sprites.get_improvement_texture(item_id)
	return null


static func get_unlock_pill_colors(kind: String, is_unique: bool = false, is_wonder: bool = false) -> Dictionary:
	if kind == "unit":
		if is_unique:
			return {"bg": Color(0.26, 0.20, 0.06, 0.96), "border": Color(0.98, 0.78, 0.16, 0.95), "text": Color(1.0, 0.95, 0.74)}
		return {"bg": Color(0.24, 0.11, 0.11, 0.95), "border": Color(0.92, 0.42, 0.36, 0.90), "text": Color(1.0, 0.88, 0.85)}
	if kind == "building":
		if is_wonder:
			return {"bg": Color(0.25, 0.18, 0.06, 0.96), "border": Color(0.96, 0.76, 0.22, 0.95), "text": Color(1.0, 0.95, 0.76)}
		return {"bg": Color(0.09, 0.18, 0.29, 0.95), "border": Color(0.36, 0.68, 0.96, 0.90), "text": Color(0.86, 0.94, 1.0)}
	if kind == "improvement":
		return {"bg": Color(0.08, 0.22, 0.14, 0.95), "border": Color(0.26, 0.82, 0.54, 0.90), "text": Color(0.84, 0.99, 0.90)}
	if kind == "victory":
		return {"bg": Color(0.28, 0.19, 0.05, 0.98), "border": Color(1.0, 0.82, 0.18, 1.0), "text": Color(1.0, 0.96, 0.76)}
	if kind == "leads_to":
		return {"bg": Color(0.12, 0.15, 0.22, 0.92), "border": Color(0.42, 0.52, 0.68, 0.78), "text": Color(0.80, 0.87, 0.96)}
	return {"bg": Color(0.08, 0.19, 0.24, 0.94), "border": Color(0.28, 0.74, 0.88, 0.88), "text": Color(0.84, 0.96, 1.0)}


func get_node_count() -> int:
	return _node_buttons.size()


func get_edge_count() -> int:
	return _edges.size()


func get_focus_scroll_pos(viewport_size: Vector2) -> Vector2:
	## Returns the ideal scroll offset to frame the active researching tech (or first available tech)
	## immediately inside the viewport on open.
	var focus_id: String = _selected_tech_id if not _selected_tech_id.is_empty() and _node_rects.has(_selected_tech_id) else ""
	if focus_id.is_empty():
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
	var sy: float = 0.0 if r.end.y <= viewport_size.y else maxf(0.0, r.position.y - viewport_size.y * 0.30)
	return Vector2(sx, sy)


func _draw() -> void:
	if _col_headers.is_empty():
		return

	var font: Font = ThemeDB.fallback_font
	var header_h: float = roundf(34.0 * _ui_scale)
	var col_gap: float = roundf(50.0 * _ui_scale)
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
		if to_id == _selected_tech_id or from_id == _selected_tech_id:
			line_col = Color(1.0, 0.86, 0.24, 1.0)
			line_w = 4.0 * _ui_scale
		elif st_from == "completed" and st_to == "completed":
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


static func collect_tech_unlocks(r: Ruleset, tid: String, nation_id: String = "") -> Array[Dictionary]:
	## Returns structured, nation-filtered unlock entries for Units, Buildings, World Wonders,
	## Tile Improvements, Victory Milestones, Empire Abilities, and downstream tech bridges.
	var out: Array[Dictionary] = []
	if r == null or not r.technologies.has(tid):
		return out
	var tdef: Dictionary = r.get_tech(tid)

	# Pre-compute upgrade lineage (target_unit_id -> source unit name)
	var upgrades_from: Dictionary = {}
	for uv0: Variant in r.units.values():
		var u0: Dictionary = uv0 as Dictionary
		var uto: String = str(u0.get("upgrades_to", ""))
		if not uto.is_empty():
			upgrades_from[uto] = str(u0.get("name", str(u0.get("id", ""))))

	# 1. Units (nation-filtered so other civilizations' Unique Units never clutter or mislead!)
	for u_var: Variant in r.units.values():
		var u: Dictionary = u_var as Dictionary
		var uid: String = str(u.get("id", ""))
		if str(u.get("required_tech", "")) != tid:
			continue
		if not nation_id.is_empty() and not r.is_unit_available_to_nation(uid, nation_id):
			continue
		var is_u: bool = r.is_unit_unique(uid)
		var atk: int = int(u.get("strength", 0))
		var rng: int = int(u.get("ranged_strength", 0))
		var mv: int = int(u.get("moves", 2))
		var cost: int = int(u.get("cost", 30))
		var stat_parts: PackedStringArray = PackedStringArray()
		if rng > 0:
			stat_parts.append("🏹%d(R%d)" % [rng, int(u.get("range", 2))])
		if atk > 0:
			stat_parts.append("⚔%d" % atk)
		elif rng <= 0:
			stat_parts.append("Civilian")
		stat_parts.append("🏃%d" % mv)
		stat_parts.append("%d⚒" % cost)
		var up_from: String = str(upgrades_from.get(uid, ""))
		var extra_note: String = str(u.get("unique_note", "")) if is_u else ""
		out.append({
			"kind": "unit",
			"id": uid,
			"name": str(u.get("name", uid.capitalize())),
			"short_label": str(u.get("name", uid.capitalize())),
			"fallback_icon": "⭐" if is_u else "⚔",
			"tag": "⭐ UNIQUE UNIT" if is_u else "UNIT",
			"unique": is_u,
			"wonder": false,
			"cost": cost,
			"stats": " · ".join(stat_parts),
			"upgrades_from": up_from,
			"note": extra_note,
		})

	# 2. Buildings & World Wonders (nation-filtered)
	for b_var: Variant in r.buildings.values():
		var b: Dictionary = b_var as Dictionary
		var bid: String = str(b.get("id", ""))
		if str(b.get("required_tech", "")) != tid:
			continue
		if not nation_id.is_empty() and not r.is_building_available_to_nation(bid, nation_id):
			continue
		var is_w: bool = bool(b.get("is_wonder", false))
		var bcost: int = int(b.get("cost", 40))
		var eff_parts: PackedStringArray = PackedStringArray()
		var by: Dictionary = b.get("yields", {}) as Dictionary
		for yid: String in r.get_yield_ids():
			var v: int = int(by.get(yid, 0))
			if v != 0:
				eff_parts.append("%+d %s" % [v, r.get_yield_short(yid)])
		for ab_v: Variant in b.get("abilities", []):
			var ab_s: String = _short_ability_label(str(ab_v))
			if not ab_s.is_empty():
				eff_parts.append(ab_s)
		if eff_parts.is_empty():
			eff_parts.append("City Structure")
		eff_parts.append("%d⚒" % bcost)
		out.append({
			"kind": "building",
			"id": bid,
			"name": str(b.get("name", bid.capitalize())),
			"short_label": str(b.get("name", bid.capitalize())),
			"fallback_icon": "🌟" if is_w else "🏛",
			"tag": "🌟 WORLD WONDER" if is_w else "BUILDING",
			"unique": false,
			"wonder": is_w,
			"cost": bcost,
			"stats": " · ".join(eff_parts),
		})

	# 3. Tile Improvements
	for i_var: Variant in r.improvements.values():
		var imp: Dictionary = i_var as Dictionary
		var iid: String = str(imp.get("id", ""))
		if str(imp.get("required_tech", "")) != tid:
			continue
		var iy_parts: PackedStringArray = PackedStringArray()
		var iy: Dictionary = imp.get("yields", {}) as Dictionary
		for yid: String in r.get_yield_ids():
			var v: int = int(iy.get(yid, 0))
			if v != 0:
				iy_parts.append("%+d %s" % [v, r.get_yield_short(yid)])
		out.append({
			"kind": "improvement",
			"id": iid,
			"name": str(imp.get("name", iid.capitalize())),
			"short_label": str(imp.get("name", iid.capitalize())),
			"fallback_icon": "⚒",
			"tag": "IMPROVEMENT",
			"unique": false,
			"wonder": false,
			"stats": " · ".join(iy_parts) if not iy_parts.is_empty() else "Tile Improvement",
		})

	# 4. Victory Milestones (e.g. Enlightenment Era techs securing Science Victory)
	var t_era: String = str(tdef.get("era", ""))
	if not t_era.is_empty():
		for vv: Variant in r.victories.values():
			var vd: Dictionary = vv as Dictionary
			if bool(vd.get("enabled", true)) and str(vd.get("type", "")) == "tech_era" and str(vd.get("era_id", "")) == t_era:
				var vname: String = str(vd.get("name", "Science Victory"))
				out.append({
					"kind": "victory",
					"id": str(vd.get("id", "science_victory")),
					"name": vname,
					"short_label": "🏆 " + vname,
					"fallback_icon": "",
					"tag": "🏆 VICTORY GOAL",
					"unique": false,
					"wonder": false,
					"stats": "Required for %s" % vname,
				})

	# 5. Empire Abilities
	for ab_v: Variant in tdef.get("abilities", []):
		var ab: String = str(ab_v)
		var lbl: String = _short_ability_label(ab)
		if not lbl.is_empty():
			out.append({
				"kind": "ability",
				"id": ab,
				"name": lbl,
				"short_label": lbl,
				"fallback_icon": "",
				"tag": "EMPIRE BONUS",
				"unique": false,
				"wonder": false,
				"stats": lbl,
			})

	# 6. Bridge fallback (e.g., Animal Husbandry -> clearly show which techs it opens!)
	if out.is_empty():
		var leads: PackedStringArray = PackedStringArray()
		for other_v: Variant in r.technologies.keys():
			var oid: String = str(other_v)
			var odef: Dictionary = r.get_tech(oid)
			if (odef.get("prerequisites", []) as Array).has(tid):
				leads.append(str(odef.get("name", oid.capitalize())))
		leads.sort()
		var leads_txt: String = ", ".join(leads) if not leads.is_empty() else "Era Advancement"
		out.append({
			"kind": "leads_to",
			"id": tid,
			"name": "Leads to: " + leads_txt,
			"short_label": "→ " + leads_txt,
			"fallback_icon": "",
			"tag": "TECH PATH",
			"unique": false,
			"wonder": false,
			"stats": "Unlocks research path to " + leads_txt,
		})

	return out


static func _short_ability_label(ab: String) -> String:
	if ab == "can_embark":
		return "⛵ Embark"
	if ab == "ocean_capable":
		return "🌊 Ocean Travel"
	if ab == "bridge_rivers":
		return "🌉 River Bridges"
	if ab.begins_with("army_capacity:"):
		var parts: PackedStringArray = ab.split(":")
		return "👥 %s Army Cap" % (parts[1] if parts.size() > 1 else "+1")
	if ab.begins_with("trade_route_cap:"):
		var parts: PackedStringArray = ab.split(":")
		return "🐫 %s Trade Route" % (parts[1] if parts.size() > 1 else "+1")
	if ab.begins_with("builder_charges:"):
		var parts: PackedStringArray = ab.split(":")
		return "⚒ %s Builder Charge" % (parts[1] if parts.size() > 1 else "+1")
	if ab.begins_with("city_hp:"):
		var parts: PackedStringArray = ab.split(":")
		return "🛡 %s City HP" % (parts[1] if parts.size() > 1 else "+15")
	if ab.begins_with("city_yield_modifier:"):
		var parts: PackedStringArray = ab.split(":")
		var yk: String = parts[1].capitalize() if parts.size() > 1 else "Yield"
		var amt: String = parts[2] if parts.size() > 2 else "+10%"
		return "✨ %s %s" % [amt, yk]
	if ab.begins_with("build_cost_mod:building:"):
		var parts: PackedStringArray = ab.split(":")
		return "🏛 %s Bldg Cost" % (parts[2] if parts.size() > 2 else "-10%")
	if ab.begins_with("unit_stat_mod:tag=naval:moves"):
		return "⛵ +1 Naval Move"
	if ab.begins_with("unit_stat_mod:tag=cavalry:strength"):
		var parts: PackedStringArray = ab.split(":")
		return "🐴 %s Cavalry" % (parts[3] if parts.size() > 3 else "+10%")
	if ab.begins_with("unit_stat_mod:strength:"):
		var parts: PackedStringArray = ab.split(":")
		return "⚔ %s Unit Str" % (parts[2] if parts.size() > 2 else "+15%")
	if ab.begins_with("unit_stat_mod:"):
		return "⚔ Unit Boost"
	if ab.begins_with("new_unit_xp:"):
		var parts: PackedStringArray = ab.split(":")
		return "★ %s Unit XP" % (parts[1] if parts.size() > 1 else "+15")
	if ab.begins_with("city_defense:"):
		var parts: PackedStringArray = ab.split(":")
		return "🛡 %s Defense" % (parts[1] if parts.size() > 1 else "+6")
	return ""


static func _summarize_tech_unlocks(r: Ruleset, tid: String, _tdef: Dictionary, nation_id: String = "") -> String:
	var items: PackedStringArray = PackedStringArray()
	for u: Dictionary in collect_tech_unlocks(r, tid, nation_id):
		var pref: String = str(u.get("fallback_icon", ""))
		items.append(pref + str(u.get("short_label", u.get("name", ""))))
	return " • ".join(items)


static func _title_color_for_state(state_str: String) -> Color:
	match state_str:
		"completed":
			return Color(0.88, 1.0, 0.92)
		"researching":
			return Color(1.0, 0.98, 0.86)
		"queued":
			return Color(0.90, 0.98, 1.0)
		"available":
			return Color(0.98, 0.99, 1.0)
		_:
			return Color(0.76, 0.82, 0.90)


func _style_node_button(btn: Button, state_str: String, era_col: Color, is_selected: bool = false) -> void:
	var bg: Color = Color(0.10, 0.14, 0.21, 0.96)
	var border: Color = Color(0.28, 0.36, 0.48, 0.92)
	var bw: int = 2
	match state_str:
		"completed":
			bg = Color(0.08, 0.24, 0.17, 0.97)
			border = Color(0.28, 0.86, 0.48, 0.96)
		"researching":
			bg = Color(0.22, 0.18, 0.06, 0.98)
			border = Color(0.98, 0.82, 0.16, 1.0)
			bw = 3
		"queued":
			bg = Color(0.08, 0.22, 0.28, 0.97)
			border = Color(0.22, 0.84, 0.96, 0.96)
			bw = 3
		"available":
			bg = Color(0.13, 0.21, 0.34, 0.97)
			border = era_col.lightened(0.20)
		_:
			bg = Color(0.08, 0.11, 0.16, 0.92)
			border = Color(0.24, 0.30, 0.40, 0.85)

	if is_selected:
		border = Color(1.0, 0.90, 0.32, 1.0)
		bg = bg.lightened(0.10)
		bw = 3

	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4

	var sb_hi: StyleBoxFlat = sb.duplicate() as StyleBoxFlat
	sb_hi.bg_color = bg.lightened(0.10)
	sb_hi.border_color = border.lightened(0.16)

	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb_hi)
	btn.add_theme_stylebox_override("focus", sb_hi)
	btn.add_theme_stylebox_override("pressed", sb_hi)
	# Button.text holds accessible summary for tests/tooltips while rich child controls render visually
	var clear_col: Color = Color(0.0, 0.0, 0.0, 0.0)
	btn.add_theme_color_override("font_color", clear_col)
	btn.add_theme_color_override("font_hover_color", clear_col)
	btn.add_theme_color_override("font_pressed_color", clear_col)
	btn.add_theme_color_override("font_focus_color", clear_col)
