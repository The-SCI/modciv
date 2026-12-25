class_name PolicyTreeCanvas
extends Control
## Sample A Organic Horizontal Branching Policy Tree renderer for Modciv.
## Uses TreeGraphLayout (depth-derived tier columns), organic cubic-Bezier branch limbs,
## toggleable dashed cross-links, crisp crimson doctrinal-fork ✕ ties (plus 3-way ideology hub),
## live ancestor/descendant lineage highlighting, zoomable 3-tier LOD, and rich color-coded bonus pills.

const BASE_CARD_W: float = 304.0
const BASE_CARD_H: float = 122.0
const BASE_COL_GAP: float = 92.0
const BASE_ROW_STEP: float = 138.0
const BASE_TRUNK_GAP: float = 94.0
const BASE_HEADER_H: float = 44.0
const BASE_PAD_X: float = 22.0
const BASE_PAD_Y: float = 14.0

var _engine: SimulationEngine
var _human_nid: String = ""
var _ui_scale: float = 1.0
var _zoom_scale: float = 1.0
var _branch_filter: String = "all"
var _show_cross_links: bool = true
var _on_node_tapped: Callable
var _selected_policy_id: String = ""
var _icons: IconLibrary = null
var _tap_guard_cb: Callable = Callable()

var _layout_cache: Dictionary = {}
var _unscaled_size: Vector2 = Vector2(320.0, 200.0)
var _node_rects: Dictionary = {} # policy_id -> Rect2
var _node_states: Dictionary = {} # policy_id -> "adopted" | "affordable" | "available" | "exclusive_locked" | "locked"
var _node_branch_colors: Dictionary = {} # policy_id -> Color
var _edges: Array[Dictionary] = []
var _primary_edges: Array[Dictionary] = []
var _secondary_edges: Array[Dictionary] = []
var _excl_edges: Array[Dictionary] = [] # {"a": String, "b": String}
var _excl_groups: Array[Array] = [] # connected components of mutually exclusive policies
var _col_headers: Array[Dictionary] = []
var _node_buttons: Dictionary = {}
var _prereqs_map: Dictionary = {}
var _children_map: Dictionary = {}
var _lineage_related: Dictionary = {}


func setup(
	engine: SimulationEngine,
	human_nid: String,
	ui_scale: float,
	on_node_tapped: Callable,
	branch_filter: String = "all",
	selected_policy_id: String = "",
	icons: IconLibrary = null
) -> void:
	_engine = engine
	_human_nid = human_nid
	_ui_scale = clampf(ui_scale, 0.80, 1.50)
	_branch_filter = branch_filter
	_on_node_tapped = on_node_tapped
	_selected_policy_id = selected_policy_id
	_icons = icons
	rebuild()


func set_tap_guard(guard_cb: Callable) -> void:
	_tap_guard_cb = guard_cb


func set_zoom_scale(z: float) -> void:
	var clamped: float = clampf(z, 0.55, 1.45)
	if absf(clamped - _zoom_scale) < 0.001 and not _node_buttons.is_empty():
		return
	_zoom_scale = clamped
	rebuild()


func get_zoom_scale() -> float:
	return _zoom_scale


func get_lod_mode() -> String:
	if _zoom_scale < 0.75:
		return "compact"
	if _zoom_scale >= 1.20:
		return "detailed"
	return "standard"


func set_show_cross_links(show_links: bool) -> void:
	_show_cross_links = show_links
	queue_redraw()


func get_show_cross_links() -> bool:
	return _show_cross_links


func get_unscaled_size() -> Vector2:
	return _unscaled_size


func get_tier_jump_targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ch: Dictionary in _col_headers:
		out.append({
			"id": "tier_%d" % int(ch.get("col", 0)),
			"label": str(ch.get("short_label", "T1")),
			"unscaled_x": float(ch.get("unscaled_x", 0.0)),
			"color": ch.get("color", Color(0.76, 0.44, 0.96)),
		})
	return out


func set_selected_policy(pid: String) -> void:
	var prev_id: String = _selected_policy_id
	_selected_policy_id = pid
	if not prev_id.is_empty() and _node_buttons.has(prev_id):
		_style_node_button(
			_node_buttons[prev_id] as Button,
			str(_node_states.get(prev_id, "locked")),
			_node_branch_colors.get(prev_id, Color(0.32, 0.74, 0.96)) as Color,
			false
		)
	if not pid.is_empty() and _node_buttons.has(pid):
		_style_node_button(
			_node_buttons[pid] as Button,
			str(_node_states.get(pid, "locked")),
			_node_branch_colors.get(pid, Color(0.32, 0.74, 0.96)) as Color,
			true
		)
	_update_lineage_highlight()
	queue_redraw()


func get_selected_policy_id() -> String:
	return _selected_policy_id


func _update_lineage_highlight() -> void:
	if _selected_policy_id.is_empty() or not _node_buttons.has(_selected_policy_id):
		_lineage_related.clear()
	else:
		var lin: Dictionary = TreeGraphLayout.compute_lineage(_selected_policy_id, _prereqs_map, _children_map)
		_lineage_related = lin["related"] as Dictionary
		# Also keep mutually exclusive rivals visible so fork trade-offs stay crystal clear!
		for ex: Dictionary in _excl_edges:
			var a: String = str(ex["a"])
			var b: String = str(ex["b"])
			if a == _selected_policy_id:
				_lineage_related[b] = true
			elif b == _selected_policy_id:
				_lineage_related[a] = true

	var has_focus: bool = not _lineage_related.is_empty()
	var use_tween: bool = false
	if is_inside_tree() and get_tree() != null:
		var app_st: Node = get_tree().root.get_node_or_null("AppState")
		var red_mot: bool = false
		if app_st != null:
			var us: Variant = app_st.get("user_settings")
			if us is Dictionary:
				red_mot = bool((us as Dictionary).get("reduce_motion", false))
		use_tween = not red_mot and not DisplayServer.get_name().to_lower().begins_with("headless")
	for pid_v: Variant in _node_buttons.keys():
		var pid: String = str(pid_v)
		var btn: Button = _node_buttons[pid] as Button
		if btn == null:
			continue
		var target_a: float = 1.0 if (not has_focus or _lineage_related.has(pid)) else 0.25
		if use_tween and absf(btn.modulate.a - target_a) > 0.02:
			var tw: Tween = create_tween()
			tw.tween_property(btn, "modulate:a", target_a, 0.12)
		else:
			btn.modulate.a = target_a


func rebuild() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	_node_rects.clear()
	_node_states.clear()
	_node_branch_colors.clear()
	_edges.clear()
	_primary_edges.clear()
	_secondary_edges.clear()
	_excl_edges.clear()
	_excl_groups.clear()
	_col_headers.clear()
	_node_buttons.clear()
	_prereqs_map.clear()
	_children_map.clear()

	if _engine == null or _engine.state == null or _engine.ruleset == null:
		_unscaled_size = Vector2(320.0, 200.0)
		custom_minimum_size = _unscaled_size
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
		_unscaled_size = Vector2(320.0, 180.0)
		custom_minimum_size = _unscaled_size
		queue_redraw()
		return

	var visible_set: Dictionary = {}
	for pid_v: String in all_pids:
		visible_set[pid_v] = true
		_prereqs_map[pid_v] = [] as Array[String]
		_children_map[pid_v] = [] as Array[String]

	var layout_nodes: Array[Dictionary] = []
	var seen_excl_pairs: Dictionary = {}
	var excl_adj: Dictionary = {}
	for pid: String in all_pids:
		var pdef: Dictionary = r.get_policy(pid)
		var prereqs: Array[String] = []
		for pv: Variant in pdef.get("prerequisites", []):
			var pre_id: String = str(pv)
			if visible_set.has(pre_id):
				prereqs.append(pre_id)
				(_prereqs_map[pid] as Array[String]).append(pre_id)
				(_children_map[pre_id] as Array[String]).append(pid)
		for ev: Variant in pdef.get("mutually_exclusive", []):
			var ex_id: String = str(ev)
			if visible_set.has(ex_id):
				var pk: String = ("%s|%s" % [pid, ex_id]) if pid < ex_id else ("%s|%s" % [ex_id, pid])
				if not seen_excl_pairs.has(pk):
					seen_excl_pairs[pk] = true
					_excl_edges.append({"a": pid, "b": ex_id})
				if not excl_adj.has(pid):
					excl_adj[pid] = [] as Array[String]
				if not excl_adj.has(ex_id):
					excl_adj[ex_id] = [] as Array[String]
				if not (excl_adj[pid] as Array[String]).has(ex_id):
					(excl_adj[pid] as Array[String]).append(ex_id)
				if not (excl_adj[ex_id] as Array[String]).has(pid):
					(excl_adj[ex_id] as Array[String]).append(pid)
		layout_nodes.append({
			"id": pid,
			"prereqs": prereqs,
			"branch": str(pdef.get("branch", "Civic")),
			"column_hint": 0, # Derived purely from topological depth (JSON tier fields are uniform)
			"sort_key": int(pdef.get("cost", 20)),
		})

	# Find connected mutually-exclusive components (2-way sibling forks vs 3-way ideology hub)
	var visited_ex: Dictionary = {}
	for start_k: Variant in excl_adj.keys():
		var sk: String = str(start_k)
		if visited_ex.has(sk):
			continue
		var comp: Array[String] = []
		var q: Array[String] = [sk]
		visited_ex[sk] = true
		while not q.is_empty():
			var cur: String = q.pop_front()
			comp.append(cur)
			for nb: String in (excl_adj.get(cur, []) as Array[String]):
				if not visited_ex.has(nb):
					visited_ex[nb] = true
					q.append(nb)
		comp.sort()
		_excl_groups.append(comp)

	var branch_rank: Dictionary = {
		"Civic": 0,
		"Commerce": 1,
		"Military": 2,
		"Ideology": 3,
	}
	_layout_cache = TreeGraphLayout.compute(layout_nodes, {
		"card_w": BASE_CARD_W,
		"card_h": BASE_CARD_H,
		"col_gap": BASE_COL_GAP,
		"row_step": BASE_ROW_STEP,
		"trunk_gap": BASE_TRUNK_GAP,
		"header_h": BASE_HEADER_H,
		"pad_x": BASE_PAD_X,
		"pad_y": BASE_PAD_Y,
		"min_v_gap": 18.0,
		"branch_rank": branch_rank,
	})

	_unscaled_size = _layout_cache["size"] as Vector2
	_unscaled_size.x += 26.0 # Extra right margin for 3-way ideology ✕ hub bracket
	_primary_edges = _layout_cache["primary_edges"] as Array[Dictionary]
	_secondary_edges = _layout_cache["secondary_edges"] as Array[Dictionary]
	for pe: Dictionary in _primary_edges:
		_edges.append(pe)
	for se: Dictionary in _secondary_edges:
		_edges.append(se)

	var eff: float = _ui_scale * _zoom_scale
	var lod: String = get_lod_mode()
	var rects_u: Dictionary = _layout_cache["rects"] as Dictionary
	var col_x_u: Dictionary = _layout_cache["col_x"] as Dictionary
	var max_col: int = int(_layout_cache["max_col"])

	var tier_names: Array[String] = ["Roots", "Forks", "Specializations", "Ideologies"]
	var tier_cols: Array[Color] = [
		Color(0.28, 0.76, 0.96),
		Color(0.92, 0.72, 0.24),
		Color(0.76, 0.44, 0.96),
		Color(0.95, 0.38, 0.48),
	]
	for ci: int in range(max_col + 1):
		var tname: String = tier_names[mini(ci, tier_names.size() - 1)]
		var tcol: Color = tier_cols[mini(ci, tier_cols.size() - 1)]
		var ux: float = float(col_x_u.get(ci, BASE_PAD_X))
		_col_headers.append({
			"col": ci,
			"unscaled_x": ux,
			"x": roundf(ux * eff),
			"w": roundf(BASE_CARD_W * eff),
			"short_label": "T%d %s" % [ci + 1, tname],
			"label": "Tier %d • %s" % [ci + 1, tname],
			"color": tcol,
		})

	var title_fs: int = clampi(int(roundf((18.5 if lod == "compact" else 18.0) * eff)), 13, 28)
	var meta_fs: int = clampi(int(roundf(14.5 * eff)), 11, 22)
	var pill_fs: int = clampi(int(roundf((14.2 if lod == "detailed" else 13.2) * eff)), 11, 20)

	for pid: String in all_pids:
		var pdef: Dictionary = r.get_policy(pid)
		var ru: Rect2 = rects_u[pid] as Rect2
		var card_h_px: float = maxf(68.0, roundf(ru.size.y * eff)) if lod == "compact" else roundf(ru.size.y * eff)
		var rect: Rect2 = Rect2(roundf(ru.position.x * eff), roundf(ru.position.y * eff), roundf(ru.size.x * eff), card_h_px)
		_node_rects[pid] = rect

		var cost: int = CommandProcessor.get_scaled_cost(st, int(pdef.get("cost", 20)))
		var state_info: Dictionary = _classify_policy_state(r, pid, pdef, adopted, pts, cost)
		var state_str: String = str(state_info["state"])
		_node_states[pid] = state_str
		var branch_name: String = str(pdef.get("branch", "Civic"))
		var branch_col: Color = _branch_color(branch_name)
		_node_branch_colors[pid] = branch_col

		var use_art_icons: bool = _icons != null and _icons.get_loaded_icon_count() > 0
		var badge_ic: String = "🔒"
		var badge_icon_id: String = "ic_lock"
		var show_cul_ic: bool = true
		var status_short: String = ("%d" % cost) if use_art_icons else ("%d🎭" % cost)
		var status_col: Color = Color(0.68, 0.76, 0.88)
		if state_str == "adopted":
			badge_ic = "✅"
			badge_icon_id = "ic_check"
			show_cul_ic = false
			status_short = "Adopted"
			status_col = Color(0.54, 0.96, 0.68)
		elif state_str == "affordable":
			badge_ic = "🔓"
			badge_icon_id = "ic_policies"
			status_short = ("Ready %d" % cost) if use_art_icons else ("Ready %d🎭" % cost)
			status_col = Color(1.0, 0.88, 0.34)
		elif state_str == "available":
			badge_ic = "⏳"
			badge_icon_id = "ic_hourglass"
			status_short = ("%d/%d" % [pts, cost]) if use_art_icons else ("%d/%d🎭" % [pts, cost])
			status_col = Color(0.74, 0.88, 1.0)
		elif state_str == "exclusive_locked":
			badge_ic = "✕"
			badge_icon_id = "btn_close"
			show_cul_ic = false
			status_short = "Locked Out"
			status_col = Color(0.98, 0.46, 0.48)

		var bonuses: Array[Dictionary] = collect_policy_bonuses(r, pid)
		var btn: Button = Button.new()
		btn.name = "PolicyNode_" + pid
		btn.position = rect.position
		btn.size = rect.size
		btn.custom_minimum_size = rect.size
		btn.clip_contents = true
		btn.text = ""
		btn.tooltip_text = "%s (%s)\n%s" % [
			str(pdef.get("name", pid.capitalize())),
			status_short,
			str(pdef.get("description", "")),
		]
		_style_node_button(btn, state_str, branch_col, pid == _selected_policy_id)

		var stripe: ColorRect = ColorRect.new()
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stripe.color = branch_col
		stripe.position = Vector2(2.0, 4.0)
		stripe.size = Vector2(maxf(3.0, roundf(4.5 * eff)), maxf(16.0, rect.size.y - 8.0))
		btn.add_child(stripe)

		var mc: MarginContainer = MarginContainer.new()
		mc.set_anchors_preset(Control.PRESET_FULL_RECT)
		mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mc.add_theme_constant_override("margin_left", int(roundf(11.0 * eff)))
		mc.add_theme_constant_override("margin_right", int(roundf(7.0 * eff)))
		mc.add_theme_constant_override("margin_top", int(roundf(5.0 * eff)))
		mc.add_theme_constant_override("margin_bottom", int(roundf(4.0 * eff)))

		var vb: VBoxContainer = VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", int(roundf(3.0 * eff)))

		var hdr: HBoxContainer = HBoxContainer.new()
		hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_theme_constant_override("separation", 4)

		var badge_tex: Texture2D = _icons.get_icon(badge_icon_id) if use_art_icons else null
		if badge_tex != null:
			hdr.add_child(IconLibrary.make_icon_rect(badge_tex, clampi(int(roundf(16.0 * eff)), 12, 24)))

		var nm_lbl: Label = Label.new()
		nm_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm_lbl.clip_text = true
		nm_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm_lbl.text = str(pdef.get("name", pid.capitalize())) if badge_tex != null else ("%s %s" % [badge_ic, str(pdef.get("name", pid.capitalize()))])
		nm_lbl.add_theme_font_size_override("font_size", title_fs)
		nm_lbl.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0) if state_str != "exclusive_locked" else Color(0.86, 0.62, 0.65))
		hdr.add_child(nm_lbl)

		if use_art_icons and show_cul_ic:
			var cul_tex: Texture2D = _icons.get_icon("culture")
			if cul_tex != null:
				hdr.add_child(IconLibrary.make_icon_rect(cul_tex, clampi(int(roundf(13.0 * eff)), 11, 20)))

		var st_lbl: Label = Label.new()
		st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st_lbl.text = status_short
		st_lbl.add_theme_font_size_override("font_size", meta_fs)
		st_lbl.add_theme_color_override("font_color", status_col)
		hdr.add_child(st_lbl)
		vb.add_child(hdr)

		if lod == "compact":
			var sub_lbl: Label = Label.new()
			sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sub_lbl.clip_text = true
			sub_lbl.text = branch_name if use_art_icons else ("%s %s" % [_branch_icon(branch_name), branch_name])
			sub_lbl.add_theme_font_size_override("font_size", maxf(9, meta_fs))
			sub_lbl.add_theme_color_override("font_color", branch_col.lightened(0.28))
			vb.add_child(sub_lbl)
		else:
			var flow: HFlowContainer = HFlowContainer.new()
			flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			flow.size_flags_vertical = Control.SIZE_EXPAND_FILL
			flow.add_theme_constant_override("h_separation", int(roundf(4.0 * eff)))
			flow.add_theme_constant_override("v_separation", int(roundf(3.0 * eff)))
			for b_item: Dictionary in bonuses:
				flow.add_child(_build_bonus_pill(b_item, pill_fs))
			vb.add_child(flow)

		mc.add_child(vb)
		btn.add_child(mc)

		var tap_pid: String = pid
		var tap_st: String = state_str
		btn.pressed.connect(func() -> void:
			if _tap_guard_cb.is_valid() and bool(_tap_guard_cb.call()):
				return
			if _on_node_tapped.is_valid():
				_on_node_tapped.call(tap_pid, tap_st)
		)
		add_child(btn)
		_node_buttons[pid] = btn

	custom_minimum_size = Vector2(roundf(_unscaled_size.x * eff), roundf(_unscaled_size.y * eff))
	size = custom_minimum_size
	_update_lineage_highlight()
	queue_redraw()


static func collect_policy_bonuses(r: Ruleset, pid: String) -> Array[Dictionary]:
	## Generates crisp, zero-truncation color-coded bonus pills directly from policy data.
	var out: Array[Dictionary] = []
	if r == null or not r.policies.has(pid):
		return out
	var pdef: Dictionary = r.get_policy(pid)
	for ab_v: Variant in pdef.get("abilities", []):
		var ab: String = str(ab_v)
		var lbl: String = TechTreeCanvas._short_ability_label(ab)
		if lbl.is_empty():
			lbl = ab.replace(":", " ").capitalize()
		var tone: String = "civic"
		if lbl.find("-") >= 0 and not ab.begins_with("build_cost_mod"):
			tone = "penalty"
		elif ab.find("gold") >= 0 or ab.find("trade") >= 0:
			tone = "commerce"
		elif ab.find("unit") >= 0 or ab.find("combat") >= 0 or ab.find("army") >= 0 or ab.find("defense") >= 0 or ab.find("city_hp") >= 0:
			tone = "military"
		elif ab.find("science") >= 0 or ab.find("culture") >= 0:
			tone = "scholar"
		out.append({"label": lbl, "tone": tone})
	var excl: Array = pdef.get("mutually_exclusive", []) as Array
	if not excl.is_empty():
		out.append({"label": "✕ Fork", "tone": "fork"})
	if out.is_empty():
		var desc: String = str(pdef.get("description", "Empire Doctrine"))
		out.append({"label": desc.substr(0, 28), "tone": "civic"})
	return out


func _build_bonus_pill(item: Dictionary, pill_fs: int) -> PanelContainer:
	var tone: String = str(item.get("tone", "civic"))
	var bg: Color = Color(0.08, 0.22, 0.16, 0.95)
	var border: Color = Color(0.28, 0.80, 0.54, 0.90)
	var txt_col: Color = Color(0.86, 0.98, 0.90)
	match tone:
		"commerce":
			bg = Color(0.24, 0.19, 0.06, 0.95)
			border = Color(0.95, 0.76, 0.22, 0.92)
			txt_col = Color(1.0, 0.95, 0.78)
		"military":
			bg = Color(0.24, 0.10, 0.11, 0.95)
			border = Color(0.92, 0.38, 0.36, 0.90)
			txt_col = Color(1.0, 0.88, 0.88)
		"scholar":
			bg = Color(0.16, 0.11, 0.28, 0.95)
			border = Color(0.72, 0.48, 0.96, 0.92)
			txt_col = Color(0.94, 0.88, 1.0)
		"penalty", "fork":
			bg = Color(0.28, 0.08, 0.11, 0.96)
			border = Color(0.96, 0.34, 0.38, 0.94)
			txt_col = Color(1.0, 0.80, 0.82)

	var pill: PanelContainer = PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb: StyleBoxFlat = StyleBoxFlat.new()
	psb.bg_color = bg
	psb.border_color = border
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(5)
	psb.content_margin_left = 5
	psb.content_margin_right = 5
	psb.content_margin_top = 1
	psb.content_margin_bottom = 1
	pill.add_theme_stylebox_override("panel", psb)

	var lbl: Label = Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = str(item.get("label", ""))
	lbl.add_theme_font_size_override("font_size", pill_fs)
	lbl.add_theme_color_override("font_color", txt_col)
	pill.add_child(lbl)
	return pill


func get_node_count() -> int:
	return _node_buttons.size()


func get_edge_count() -> int:
	return _edges.size()


func get_exclusion_pair_count() -> int:
	return _excl_edges.size()


func get_focus_scroll_pos(viewport_size: Vector2) -> Vector2:
	var focus_id: String = _selected_policy_id if not _selected_policy_id.is_empty() and _node_rects.has(_selected_policy_id) else ""
	if focus_id.is_empty():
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
	var sy: float = 0.0 if r.end.y <= viewport_size.y else maxf(0.0, r.position.y - viewport_size.y * 0.30)
	return Vector2(maxf(0.0, r.position.x - viewport_size.x * 0.20), sy)


func _draw() -> void:
	if _col_headers.is_empty():
		return

	var eff: float = _ui_scale * _zoom_scale
	var font: Font = ThemeDB.fallback_font
	var header_h: float = roundf(BASE_HEADER_H * eff)
	var col_gap: float = roundf(BASE_COL_GAP * eff)
	var hdr_font_sz: int = clampi(int(roundf(17.5 * eff)), 12, 26)

	# 1. Alternating tier columns & header pills
	for i: int in range(_col_headers.size()):
		var ch: Dictionary = _col_headers[i]
		var cx: float = float(ch["x"])
		var cw: float = float(ch["w"])
		var tcol: Color = ch["color"] as Color
		var band_rect: Rect2 = Rect2(cx - col_gap * 0.42, 0.0, cw + col_gap * 0.84, size.y)
		var band_bg: Color = Color(0.11, 0.08, 0.05, 0.56) if (i % 2 == 0) else Color(0.15, 0.105, 0.065, 0.56)
		draw_rect(band_rect, band_bg, true)

		var pill: Rect2 = Rect2(cx, 4.0 * eff, cw, maxf(16.0, header_h - 8.0 * eff))
		draw_rect(pill, Color(tcol.r * 0.22 + 0.06, tcol.g * 0.18 + 0.04, tcol.b * 0.14 + 0.02, 0.92), true)
		draw_line(Vector2(pill.position.x, pill.end.y), Vector2(pill.end.x, pill.end.y), Color(tcol.r, tcol.g, tcol.b, 0.90), maxf(1.6, 2.2 * eff))
		var lbl: String = str(ch["label"])
		var ts: Vector2 = font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, hdr_font_sz)
		draw_string(font, Vector2(cx + (cw - ts.x) * 0.5, pill.position.y + (pill.size.y + ts.y * 0.55) * 0.5), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, hdr_font_sz, Color(0.99, 0.94, 0.82))

	var has_focus: bool = not _lineage_related.is_empty()

	# 2. Secondary dashed cross-links
	if _show_cross_links:
		for se: Dictionary in _secondary_edges:
			_draw_bezier_edge(se, false, has_focus, eff)

	# 3. Primary organic Bezier limbs
	for pe: Dictionary in _primary_edges:
		_draw_bezier_edge(pe, true, has_focus, eff)

	# 4. Crisp crimson doctrinal fork ✕ ties (sibling pairs & 3-way ideology hub)
	for grp_v: Variant in _excl_groups:
		var grp: Array = grp_v as Array
		if grp.size() == 2:
			_draw_excl_pair(str(grp[0]), str(grp[1]), has_focus, eff, font, hdr_font_sz)
		elif grp.size() >= 3:
			_draw_excl_hub(grp, has_focus, eff, font, hdr_font_sz)


func _draw_bezier_edge(e: Dictionary, is_primary: bool, has_focus: bool, eff: float) -> void:
	var from_id: String = str(e["from"])
	var to_id: String = str(e["to"])
	if not _node_rects.has(from_id) or not _node_rects.has(to_id):
		return
	var r_from: Rect2 = _node_rects[from_id] as Rect2
	var r_to: Rect2 = _node_rects[to_id] as Rect2
	var p0: Vector2 = Vector2(r_from.end.x, r_from.position.y + r_from.size.y * 0.5)
	var p3: Vector2 = Vector2(r_to.position.x, r_to.position.y + r_to.size.y * 0.5)

	var in_lineage: bool = has_focus and _lineage_related.has(from_id) and _lineage_related.has(to_id)
	var st_from: String = str(_node_states.get(from_id, "locked"))
	var st_to: String = str(_node_states.get(to_id, "locked"))
	var br_col: Color = _node_branch_colors.get(to_id, Color(0.55, 0.72, 0.96)) as Color

	var line_col: Color = br_col
	var line_w: float = (3.4 if is_primary else 1.6) * eff
	if in_lineage:
		line_col = Color(1.0, 0.86, 0.24, 1.0)
		line_w = (4.2 if is_primary else 2.5) * eff
	elif has_focus:
		line_col = Color(br_col.r, br_col.g, br_col.b, 0.18 if is_primary else 0.10)
	elif st_from == "adopted" and st_to == "adopted":
		line_col = Color(0.28, 0.90, 0.52, 0.96 if is_primary else 0.52)
	elif st_to == "affordable":
		line_col = Color(1.0, 0.84, 0.22, 0.98)
		if is_primary:
			line_w = 4.0 * eff
	elif st_to == "exclusive_locked":
		line_col = Color(0.68, 0.26, 0.30, 0.45)
	else:
		line_col = Color(br_col.r * 0.85, br_col.g * 0.85, br_col.b * 0.85, 0.74 if is_primary else 0.40)

	var pts: PackedVector2Array = TreeGraphLayout.sample_bezier_limb(p0, p3, 16)
	if is_primary:
		draw_polyline(pts, line_col, line_w, true)
		var bud_r: float = maxf(2.5, (4.4 if in_lineage else 3.8) * eff)
		draw_circle(p3, bud_r + 1.4 * eff, Color(line_col.r, line_col.g, line_col.b, line_col.a * 0.35))
		draw_circle(p3, bud_r, line_col)
	else:
		for si: int in range(0, pts.size() - 1, 2):
			draw_line(pts[si], pts[si + 1], line_col, line_w, true)


func _draw_excl_pair(aid: String, bid: String, has_focus: bool, eff: float, font: Font, fs: int) -> void:
	if not _node_rects.has(aid) or not _node_rects.has(bid):
		return
	var ra: Rect2 = _node_rects[aid] as Rect2
	var rb: Rect2 = _node_rects[bid] as Rect2
	var top_r: Rect2 = ra if ra.position.y <= rb.position.y else rb
	var bot_r: Rect2 = rb if ra.position.y <= rb.position.y else ra
	var alpha: float = 0.96 if (not has_focus or _lineage_related.has(aid) or _lineage_related.has(bid)) else 0.22
	var ex_col: Color = Color(0.96, 0.30, 0.36, alpha)
	var same_col: bool = absf(top_r.position.x - bot_r.position.x) < 10.0 * eff
	var v_gap: float = bot_r.position.y - top_r.end.y
	if same_col and v_gap < 64.0 * eff:
		var pa: Vector2 = Vector2(top_r.position.x + top_r.size.x * 0.5, top_r.end.y)
		var pb: Vector2 = Vector2(bot_r.position.x + bot_r.size.x * 0.5, bot_r.position.y)
		draw_dashed_line(pa, pb, ex_col, maxf(1.5, 2.2 * eff), maxf(3.0, 4.5 * eff))
		_draw_fork_badge((pa + pb) * 0.5, eff, font, fs, alpha)
	else:
		var bx: float = maxf(top_r.end.x, bot_r.end.x) + 18.0 * eff
		var pt: Vector2 = Vector2(top_r.end.x, top_r.position.y + top_r.size.y * 0.5)
		var pb2: Vector2 = Vector2(bot_r.end.x, bot_r.position.y + bot_r.size.y * 0.5)
		draw_dashed_line(pt, Vector2(bx, pt.y), ex_col, maxf(1.5, 2.0 * eff), maxf(3.0, 4.5 * eff))
		draw_dashed_line(Vector2(bx, pt.y), Vector2(bx, pb2.y), ex_col, maxf(1.5, 2.0 * eff), maxf(3.0, 4.5 * eff))
		draw_dashed_line(Vector2(bx, pb2.y), pb2, ex_col, maxf(1.5, 2.0 * eff), maxf(3.0, 4.5 * eff))
		_draw_fork_badge(Vector2(bx, (pt.y + pb2.y) * 0.5), eff, font, fs, alpha)


func _draw_excl_hub(grp: Array, has_focus: bool, eff: float, font: Font, fs: int) -> void:
	## Draws a clean single-hub crimson dashed tie for 3+ mutually exclusive ideologies.
	var valid_rects: Array[Rect2] = []
	var any_focused: bool = not has_focus
	for pv: Variant in grp:
		var pid: String = str(pv)
		if _node_rects.has(pid):
			valid_rects.append(_node_rects[pid] as Rect2)
			if _lineage_related.has(pid):
				any_focused = true
	if valid_rects.size() < 2:
		return
	var max_rx: float = 0.0
	var min_y: float = 1e9
	var max_y: float = -1e9
	for rr: Rect2 in valid_rects:
		max_rx = maxf(max_rx, rr.end.x)
		var cy: float = rr.position.y + rr.size.y * 0.5
		min_y = minf(min_y, cy)
		max_y = maxf(max_y, cy)
	var hub: Vector2 = Vector2(max_rx + 22.0 * eff, (min_y + max_y) * 0.5)
	var alpha: float = 0.96 if any_focused else 0.22
	var ex_col: Color = Color(0.96, 0.30, 0.36, alpha)
	for rr: Rect2 in valid_rects:
		var p_edge: Vector2 = Vector2(rr.end.x, rr.position.y + rr.size.y * 0.5)
		draw_dashed_line(p_edge, hub, ex_col, maxf(1.5, 2.1 * eff), maxf(3.0, 4.5 * eff))
	_draw_fork_badge(hub, eff, font, fs, alpha)


func _draw_fork_badge(center: Vector2, eff: float, font: Font, fs: int, alpha: float) -> void:
	var r_rad: float = maxf(8.5, 11.5 * eff)
	draw_circle(center, r_rad, Color(0.30, 0.06, 0.09, alpha))
	draw_arc(center, r_rad, 0.0, TAU, 16, Color(0.98, 0.36, 0.42, alpha), maxf(1.4, 1.8 * eff), true)
	var x_sz: Vector2 = font.get_string_size("✕", HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
	draw_string(font, center + Vector2(-x_sz.x * 0.5, x_sz.y * 0.32), "✕", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.52, 0.54, alpha))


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
			return Color(0.20, 0.78, 0.46)
		"Commerce":
			return Color(0.95, 0.76, 0.24)
		"Military":
			return Color(0.94, 0.36, 0.36)
		"Ideology":
			return Color(0.95, 0.36, 0.56)
		"":
			return Color(0.62, 0.72, 0.88)
		_:
			return TreeGraphLayout.hash_branch_color(branch)


func _style_node_button(btn: Button, state_str: String, branch_col: Color, is_selected: bool = false) -> void:
	var bg: Color = Color(0.10, 0.14, 0.21, 0.96)
	var border: Color = Color(0.56, 0.44, 0.26, 0.88)
	var bw: int = 2
	match state_str:
		"adopted":
			bg = Color(0.10, 0.22, 0.14, 0.97)
			border = Color(0.32, 0.86, 0.50, 0.96)
			bw = 3
		"affordable":
			bg = Color(0.26, 0.19, 0.06, 0.98)
			border = Color(0.98, 0.82, 0.20, 1.0)
			bw = 3
		"available":
			bg = Color(0.20, 0.14, 0.09, 0.97)
			border = branch_col.lightened(0.18)
		"exclusive_locked":
			bg = Color(0.20, 0.09, 0.08, 0.90)
			border = Color(0.70, 0.26, 0.26, 0.85)
		_:
			bg = Color(0.12, 0.085, 0.055, 0.92)
			border = Color(0.42, 0.33, 0.21, 0.78)

	if is_selected:
		border = Color(1.0, 0.90, 0.34, 1.0)
		bg = bg.lightened(0.10)
		bw = 3

	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(0)
	sb.border_width_left = maxi(3, bw + 1)
	sb.border_width_bottom = bw
	if is_selected or state_str == "affordable":
		sb.border_width_top = 1
		sb.border_width_right = 1
	sb.set_corner_radius_all(8)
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
	var clear_col: Color = Color(0.0, 0.0, 0.0, 0.0)
	btn.add_theme_color_override("font_color", clear_col)
	btn.add_theme_color_override("font_hover_color", clear_col)
	btn.add_theme_color_override("font_pressed_color", clear_col)
	btn.add_theme_color_override("font_focus_color", clear_col)
