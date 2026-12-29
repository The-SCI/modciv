class_name PolicyTreeCanvas
extends Control
## Sample P4 Fire-Aged Imperial Folio & Cream Vellum Policy Tree renderer for Modciv.
## Uses TreeGraphLayout (depth-derived tier columns), seamless smoked-sepia folio paper
## with compass-rose cartography, hammered-brass tier plaques, cream-vellum 9-patch cards
## with zero-overflow bonus pill budgeting, glowing gold-leaf Bezier limbs, and embossed
## crimson wax seals on mutually exclusive doctrinal forks & 3-way ideology hubs.

const BASE_CARD_W: float = 318.0
const BASE_CARD_H: float = 120.0
const BASE_COL_GAP: float = 96.0
const BASE_ROW_STEP: float = 142.0
const BASE_TRUNK_GAP: float = 98.0
const BASE_HEADER_H: float = 48.0
const BASE_PAD_X: float = 26.0
const BASE_PAD_Y: float = 12.0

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
	icons: IconLibrary = null,
	initial_zoom: float = 1.0
) -> void:
	set_meta("no_autowrap", true)
	_engine = engine
	_human_nid = human_nid
	_ui_scale = clampf(ui_scale, 0.80, 1.50)
	_zoom_scale = clampf(initial_zoom, 0.55, 1.45)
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
	if _zoom_scale < 0.62:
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
		var focused: bool = (not has_focus or _lineage_related.has(pid))
		var target_col: Color = Color(1.0, 1.0, 1.0, 1.0) if focused else Color(0.84, 0.80, 0.74, 0.78)
		if use_tween and absf(btn.modulate.a - target_col.a) > 0.02:
			var tw: Tween = create_tween()
			tw.tween_property(btn, "modulate", target_col, 0.12)
		else:
			btn.modulate = target_col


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
		"min_v_gap": 26.0,
		"branch_rank": branch_rank,
	})

	_unscaled_size = _layout_cache["size"] as Vector2
	_unscaled_size.x += 40.0 # Extra right margin for 3-way ideology wax-seal hub bracket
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

	var title_fs: int = clampi(int(roundf((17.0 if lod == "compact" else 17.5) * eff)), 12, 26)
	var meta_fs: int = clampi(int(roundf(13.0 * eff)), 10, 19)
	var pill_fs: int = clampi(int(roundf((13.5 if lod == "detailed" else 12.5) * eff)), 10, 19)
	var semibold_f: Font = UITheme.get_semibold_font(r)
	var body_f: Font = UITheme.get_body_font(r)
	if body_f == null:
		body_f = ThemeDB.fallback_font

	for pid: String in all_pids:
		var pdef: Dictionary = r.get_policy(pid)
		var ru: Rect2 = rects_u[pid] as Rect2
		var card_h_px: float = maxf(76.0, roundf(ru.size.y * eff)) if lod == "compact" else roundf(ru.size.y * eff)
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
		var status_col: Color = Color(0.88, 0.82, 0.70)
		var status_bg: Color = Color(0.19, 0.14, 0.09, 0.92)
		var status_bdr: Color = Color(0.56, 0.44, 0.27, 0.80)
		if state_str == "adopted":
			badge_ic = "✅"
			badge_icon_id = "ic_check"
			show_cul_ic = false
			status_short = "Adopted"
			status_col = Color(0.74, 0.98, 0.80)
			status_bg = Color(0.10, 0.24, 0.14, 0.95)
			status_bdr = Color(0.42, 0.76, 0.46, 0.90)
		elif state_str == "affordable":
			badge_ic = "🔓"
			badge_icon_id = "ic_policies"
			status_short = ("Ready %d" % cost) if use_art_icons else ("Ready %d🎭" % cost)
			status_col = Color(1.0, 0.92, 0.50)
			status_bg = Color(0.24, 0.16, 0.05, 0.96)
			status_bdr = Color(0.94, 0.76, 0.26, 0.96)
		elif state_str == "available":
			badge_ic = "⏳"
			badge_icon_id = "ic_hourglass"
			status_short = ("%d/%d" % [pts, cost]) if use_art_icons else ("%d/%d🎭" % [pts, cost])
			status_col = Color(0.96, 0.92, 0.82)
			status_bg = Color(0.18, 0.12, 0.07, 0.95)
			status_bdr = Color(0.76, 0.60, 0.32, 0.88)
		elif state_str == "exclusive_locked":
			badge_ic = "✕"
			badge_icon_id = "btn_close"
			show_cul_ic = false
			status_short = "Sealed"
			status_col = Color(1.0, 0.76, 0.76)
			status_bg = Color(0.32, 0.09, 0.10, 0.96)
			status_bdr = Color(0.84, 0.30, 0.30, 0.92)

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

		var is_gold_card: bool = (pid == _selected_policy_id) or (state_str in ["affordable", "adopted"])
		var stripe_x: float = clampf(roundf((12.0 if is_gold_card else 11.0) * eff), 9.0, 16.0)
		var stripe_y: float = clampf(roundf((22.0 if is_gold_card else 13.0) * eff), 11.0, 28.0)
		var stripe: ColorRect = ColorRect.new()
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stripe.color = branch_col.darkened(0.14)
		stripe.position = Vector2(stripe_x, stripe_y)
		stripe.size = Vector2(maxf(3.0, roundf(3.6 * eff)), maxf(14.0, rect.size.y - stripe_y * 2.0))
		btn.add_child(stripe)

		var ml: int = clampi(int(roundf((22.0 if is_gold_card else 19.0) * eff)), 15, 30)
		var mr: int = clampi(int(roundf((18.0 if is_gold_card else 15.0) * eff)), 12, 24)
		var mt: int = clampi(int(roundf((13.0 if is_gold_card else 11.0) * eff)), 9, 19)
		var mb: int = clampi(int(roundf((13.0 if is_gold_card else 11.0) * eff)), 9, 19)
		var mc: MarginContainer = MarginContainer.new()
		mc.set_anchors_preset(Control.PRESET_FULL_RECT)
		mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mc.add_theme_constant_override("margin_left", ml)
		mc.add_theme_constant_override("margin_right", mr)
		mc.add_theme_constant_override("margin_top", mt)
		mc.add_theme_constant_override("margin_bottom", mb)

		var vb: VBoxContainer = VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", clampi(int(roundf(4.0 * eff)), 2, 7))

		var hdr: HBoxContainer = HBoxContainer.new()
		hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_theme_constant_override("separation", clampi(int(roundf(5.0 * eff)), 3, 7))

		var badge_tex: Texture2D = _icons.get_icon(badge_icon_id) if use_art_icons else null
		if badge_tex != null:
			hdr.add_child(IconLibrary.make_icon_rect(badge_tex, clampi(int(roundf(16.0 * eff)), 12, 22)))

		var nm_lbl: Label = Label.new()
		nm_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm_lbl.custom_minimum_size = Vector2(0.0, 0.0)
		nm_lbl.clip_text = true
		nm_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm_lbl.text = str(pdef.get("name", pid.capitalize())) if badge_tex != null else ("%s %s" % [badge_ic, str(pdef.get("name", pid.capitalize()))])
		if semibold_f != null:
			nm_lbl.add_theme_font_override("font", semibold_f)
		nm_lbl.add_theme_font_size_override("font_size", title_fs)
		var title_ink: Color = Color(0.14, 0.085, 0.04)
		if state_str == "adopted":
			title_ink = Color(0.08, 0.28, 0.14)
		elif state_str == "exclusive_locked":
			title_ink = Color(0.46, 0.14, 0.14)
		elif state_str == "locked":
			title_ink = Color(0.24, 0.17, 0.11)
		nm_lbl.add_theme_color_override("font_color", title_ink)
		hdr.add_child(nm_lbl)

		# Dark roasted walnut & brass Culture status/cost tag
		var st_pill: PanelContainer = PanelContainer.new()
		st_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var st_sb: StyleBoxFlat = StyleBoxFlat.new()
		st_sb.bg_color = status_bg
		st_sb.border_color = status_bdr
		st_sb.set_border_width_all(1)
		st_sb.set_corner_radius_all(4)
		st_sb.content_margin_left = 5
		st_sb.content_margin_right = 5
		st_sb.content_margin_top = 1
		st_sb.content_margin_bottom = 1
		st_pill.add_theme_stylebox_override("panel", st_sb)

		var st_hb: HBoxContainer = HBoxContainer.new()
		st_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st_hb.add_theme_constant_override("separation", 3)
		if use_art_icons and show_cul_ic:
			var cul_tex: Texture2D = _icons.get_icon("culture")
			if cul_tex != null:
				st_hb.add_child(IconLibrary.make_icon_rect(cul_tex, clampi(int(roundf(12.0 * eff)), 10, 17)))
		var st_lbl: Label = Label.new()
		st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st_lbl.text = status_short
		st_lbl.add_theme_font_size_override("font_size", meta_fs)
		st_lbl.add_theme_color_override("font_color", status_col)
		st_hb.add_child(st_lbl)
		st_pill.add_child(st_hb)
		hdr.add_child(st_pill)
		vb.add_child(hdr)

		# Delicate sepia ink rule separating title from policy bonuses
		var sep_line: ColorRect = ColorRect.new()
		sep_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sep_line.color = Color(0.36, 0.25, 0.14, 0.34)
		sep_line.custom_minimum_size = Vector2(0.0, 1.0)
		vb.add_child(sep_line)

		var inner_w: float = maxf(64.0, rect.size.x - float(ml + mr) - 2.0)
		var hdr_h_est: float = maxf(float(title_fs) + 8.0, 20.0 * eff) + 5.0 * eff
		var inner_h: float = maxf(20.0, rect.size.y - float(mt + mb) - hdr_h_est)

		if lod == "compact":
			var sub_lbl: Label = Label.new()
			sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sub_lbl.clip_text = true
			sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			sub_lbl.text = branch_name if use_art_icons else ("%s %s" % [_branch_icon(branch_name), branch_name])
			sub_lbl.add_theme_font_size_override("font_size", maxi(10, meta_fs))
			sub_lbl.add_theme_color_override("font_color", Color(0.26, 0.17, 0.09))
			vb.add_child(sub_lbl)
		else:
			var h_sep: int = clampi(int(roundf(4.0 * eff)), 3, 6)
			var v_sep: int = clampi(int(roundf(4.0 * eff)), 2, 6)
			var flow: HFlowContainer = HFlowContainer.new()
			flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			flow.size_flags_vertical = Control.SIZE_EXPAND_FILL
			flow.clip_contents = true
			flow.add_theme_constant_override("h_separation", h_sep)
			flow.add_theme_constant_override("v_separation", v_sep)

			var pill_h_est: float = float(pill_fs) + 10.0
			var max_rows: int = 2 if inner_h >= (pill_h_est * 2.0 + float(v_sep) - 2.0) else 1
			var built_pills: Array[PanelContainer] = []
			var cur_row: int = 0
			var cur_x: float = 0.0
			var overflow_cnt: int = 0
			var more_reserve: float = ceilf(body_f.get_string_size("+3", HORIZONTAL_ALIGNMENT_LEFT, -1, pill_fs).x) + 18.0

			for idx_b: int in range(bonuses.size()):
				var b_item: Dictionary = bonuses[idx_b]
				var blbl: String = str(b_item.get("label", ""))
				var pw: float = minf(inner_w, ceilf(body_f.get_string_size(blbl, HORIZONTAL_ALIGNMENT_LEFT, -1, pill_fs).x) + 16.0)
				var next_x: float = (pw if cur_x <= 0.1 else cur_x + float(h_sep) + pw)
				if next_x > inner_w and cur_x > 0.1:
					cur_row += 1
					cur_x = 0.0
					next_x = pw
				if cur_row >= max_rows:
					overflow_cnt = bonuses.size() - idx_b
					break
				var remaining_after: int = bonuses.size() - 1 - idx_b
				if cur_row == max_rows - 1 and remaining_after > 0 and next_x + float(h_sep) + more_reserve > inner_w:
					overflow_cnt = bonuses.size() - idx_b
					break
				built_pills.append(_build_bonus_pill(b_item, pill_fs, inner_w))
				cur_x = next_x

			for bp: PanelContainer in built_pills:
				flow.add_child(bp)
			if overflow_cnt > 0:
				flow.add_child(_build_bonus_pill({"label": "+%d" % overflow_cnt, "tone": "commerce"}, pill_fs, inner_w))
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


func _build_bonus_pill(item: Dictionary, pill_fs: int, max_w: float = 260.0) -> PanelContainer:
	# Sample P4 rich roasted-walnut & jewel-tinted ink pills for crisp legibility on cream vellum!
	var tone: String = str(item.get("tone", "civic"))
	var bg: Color = Color(0.12, 0.24, 0.16, 0.95)
	var border: Color = Color(0.38, 0.68, 0.44, 0.92)
	var txt_col: Color = Color(0.92, 0.98, 0.92)
	match tone:
		"commerce":
			bg = Color(0.27, 0.19, 0.06, 0.95)
			border = Color(0.86, 0.68, 0.24, 0.94)
			txt_col = Color(1.0, 0.95, 0.80)
		"military":
			bg = Color(0.30, 0.12, 0.10, 0.95)
			border = Color(0.78, 0.36, 0.30, 0.92)
			txt_col = Color(0.99, 0.90, 0.87)
		"scholar":
			bg = Color(0.20, 0.13, 0.30, 0.95)
			border = Color(0.64, 0.44, 0.86, 0.92)
			txt_col = Color(0.95, 0.90, 1.0)
		"penalty", "fork":
			bg = Color(0.34, 0.09, 0.10, 0.96)
			border = Color(0.86, 0.30, 0.30, 0.94)
			txt_col = Color(1.0, 0.84, 0.84)

	var pill: PanelContainer = PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb: StyleBoxFlat = StyleBoxFlat.new()
	psb.bg_color = bg
	psb.border_color = border
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(4)
	psb.content_margin_left = 6
	psb.content_margin_right = 6
	psb.content_margin_top = 2
	psb.content_margin_bottom = 2
	pill.add_theme_stylebox_override("panel", psb)

	var lbl: Label = Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var raw_lbl: String = str(item.get("label", ""))
	var max_lbl_w: float = maxf(44.0, max_w - 14.0)
	var fnt_m: Font = UITheme.get_body_font(_engine.ruleset if _engine != null else null)
	if fnt_m != null and fnt_m.get_string_size(raw_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, pill_fs).x > max_lbl_w:
		lbl.custom_minimum_size = Vector2(max_lbl_w, 0.0)
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.text = raw_lbl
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
	var sy: float = 0.0 if r.end.y <= viewport_size.y * 1.05 else maxf(0.0, r.position.y - viewport_size.y * 0.30)
	return Vector2(maxf(0.0, r.position.x - viewport_size.x * 0.20), sy)


func _draw() -> void:
	if _col_headers.is_empty():
		return

	var eff: float = _ui_scale * _zoom_scale
	var r: Ruleset = _engine.ruleset if _engine != null else null
	var font: Font = ThemeDB.fallback_font
	var header_h: float = roundf(BASE_HEADER_H * eff)
	var col_gap: float = roundf(BASE_COL_GAP * eff)
	var hdr_font_sz: int = clampi(int(roundf(16.0 * eff)), 11, 23)

	# 1. Sample P4 Fire-Aged Imperial Folio paper, meridian dividers & engraved compass roses
	UITheme.draw_tree_folio_backdrop(self, Rect2(Vector2.ZERO, size), _col_headers, col_gap, eff, r)

	# 2. Hammered Antique Brass Tier Plaques
	for i: int in range(_col_headers.size()):
		var ch: Dictionary = _col_headers[i]
		var cx: float = float(ch["x"])
		var cw: float = float(ch["w"])
		var plaque_h: float = maxf(24.0, header_h - 8.0 * eff)
		var plaque_rect: Rect2 = Rect2(cx - 6.0 * eff, 4.0 * eff, cw + 12.0 * eff, plaque_h)
		UITheme.draw_tree_era_plaque(self, plaque_rect, str(ch["label"]), eff, hdr_font_sz, r)

	var has_focus: bool = not _lineage_related.is_empty()

	# 3. Secondary dashed sepia-bronze cross-links
	if _show_cross_links:
		for se: Dictionary in _secondary_edges:
			_draw_bezier_edge(se, false, has_focus, eff)

	# 4. Primary glowing gold-leaf cubic-Bezier limbs + brass arrowheads
	for pe: Dictionary in _primary_edges:
		_draw_bezier_edge(pe, true, has_focus, eff)

	# 5. Embossed Crimson Wax Seal doctrinal fork ties (sibling pairs & 3-way ideology hub)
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
	var p0: Vector2 = Vector2(r_from.end.x - 5.0, r_from.position.y + r_from.size.y * 0.5)
	var p3: Vector2 = Vector2(r_to.position.x + 4.0, r_to.position.y + r_to.size.y * 0.5)

	var in_lineage: bool = has_focus and _lineage_related.has(from_id) and _lineage_related.has(to_id)
	var st_from: String = str(_node_states.get(from_id, "locked"))
	var st_to: String = str(_node_states.get(to_id, "locked"))

	var line_col: Color = Color(0.68, 0.55, 0.34, 0.84 if is_primary else 0.44)
	var glow_col: Color = Color(0.0, 0.0, 0.0, 0.0)
	var line_w: float = (3.2 if is_primary else 1.5) * eff
	if in_lineage:
		line_col = Color(1.0, 0.89, 0.48, 1.0)
		glow_col = Color(1.0, 0.82, 0.30, 0.30)
		line_w = (4.2 if is_primary else 2.4) * eff
	elif has_focus:
		line_col = Color(0.72, 0.59, 0.38, 0.46 if is_primary else 0.22)
	elif st_from == "adopted" and st_to == "adopted":
		line_col = Color(0.92, 0.80, 0.44, 0.96 if is_primary else 0.54)
		glow_col = Color(0.54, 0.86, 0.52, 0.18) if is_primary else Color(0, 0, 0, 0)
	elif st_to == "affordable":
		line_col = Color(1.0, 0.88, 0.44, 0.98)
		glow_col = Color(1.0, 0.82, 0.28, 0.28)
		if is_primary:
			line_w = 4.0 * eff
	elif st_to == "exclusive_locked":
		line_col = Color(0.68, 0.26, 0.24, 0.48)
	else:
		line_col = Color(0.66, 0.54, 0.34, 0.78 if is_primary else 0.40)

	var pts: PackedVector2Array = TreeGraphLayout.sample_bezier_limb(p0, p3, 18)
	if is_primary:
		if glow_col.a > 0.01:
			draw_polyline(pts, glow_col, line_w + 5.0 * eff, true)
		var shadow_a: float = 0.68 if (not has_focus or in_lineage) else 0.16
		draw_polyline(pts, Color(0.06, 0.035, 0.015, shadow_a), line_w + 2.2 * eff, true)
		draw_polyline(pts, line_col, line_w, true)
		var ah_len: float = maxf(6.0, 8.5 * eff)
		var ah_hw: float = maxf(3.6, 5.0 * eff)
		var tip: Vector2 = p3 + Vector2(1.0, 0.0)
		var arrow_pts: PackedVector2Array = PackedVector2Array([
			tip,
			tip + Vector2(-ah_len, -ah_hw),
			tip + Vector2(-ah_len * 0.72, 0.0),
			tip + Vector2(-ah_len, ah_hw),
		])
		draw_colored_polygon(arrow_pts, line_col)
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
	var alpha: float = 0.96 if (not has_focus or _lineage_related.has(aid) or _lineage_related.has(bid)) else 0.24
	var ex_col: Color = Color(0.84, 0.24, 0.22, alpha)
	var same_col: bool = absf(top_r.position.x - bot_r.position.x) < 10.0 * eff
	var v_gap: float = bot_r.position.y - top_r.end.y
	if same_col and v_gap < 74.0 * eff:
		var pa: Vector2 = Vector2(top_r.position.x + top_r.size.x * 0.5, top_r.end.y - 4.0)
		var pb: Vector2 = Vector2(bot_r.position.x + bot_r.size.x * 0.5, bot_r.position.y + 4.0)
		draw_dashed_line(pa, pb, ex_col, maxf(1.6, 2.2 * eff), maxf(3.0, 4.5 * eff))
		_draw_fork_badge((pa + pb) * 0.5, eff, font, fs, alpha)
	else:
		var bx: float = maxf(top_r.end.x, bot_r.end.x) + 20.0 * eff
		var pt: Vector2 = Vector2(top_r.end.x - 4.0, top_r.position.y + top_r.size.y * 0.5)
		var pb2: Vector2 = Vector2(bot_r.end.x - 4.0, bot_r.position.y + bot_r.size.y * 0.5)
		draw_dashed_line(pt, Vector2(bx, pt.y), ex_col, maxf(1.6, 2.0 * eff), maxf(3.0, 4.5 * eff))
		draw_dashed_line(Vector2(bx, pt.y), Vector2(bx, pb2.y), ex_col, maxf(1.6, 2.0 * eff), maxf(3.0, 4.5 * eff))
		draw_dashed_line(Vector2(bx, pb2.y), pb2, ex_col, maxf(1.6, 2.0 * eff), maxf(3.0, 4.5 * eff))
		_draw_fork_badge(Vector2(bx, (pt.y + pb2.y) * 0.5), eff, font, fs, alpha)


func _draw_excl_hub(grp: Array, has_focus: bool, eff: float, font: Font, fs: int) -> void:
	## Draws a clean single-hub crimson wax seal tie for 3+ mutually exclusive ideologies.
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
	var hub: Vector2 = Vector2(max_rx + 24.0 * eff, (min_y + max_y) * 0.5)
	var alpha: float = 0.96 if any_focused else 0.24
	var ex_col: Color = Color(0.84, 0.24, 0.22, alpha)
	for rr: Rect2 in valid_rects:
		var p_edge: Vector2 = Vector2(rr.end.x - 4.0, rr.position.y + rr.size.y * 0.5)
		draw_dashed_line(p_edge, hub, ex_col, maxf(1.6, 2.1 * eff), maxf(3.0, 4.5 * eff))
	_draw_fork_badge(hub, eff, font, fs, alpha)


func _draw_fork_badge(center: Vector2, eff: float, font: Font, fs: int, alpha: float) -> void:
	## Sample P4 Embossed Crimson Wax Seal medallion marking mutually exclusive doctrinal forks!
	var r: Ruleset = _engine.ruleset if _engine != null else null
	var seal_tex: Texture2D = UITheme.get_tree_wax_seal_texture(r)
	if seal_tex != null:
		var sz: float = clampf(roundf(30.0 * eff), 22.0, 44.0)
		var dst: Rect2 = Rect2(center - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz))
		draw_texture_rect(seal_tex, dst, false, Color(1.0, 1.0, 1.0, alpha))
		return
	var r_rad: float = maxf(9.0, 12.0 * eff)
	draw_circle(center, r_rad, Color(0.50, 0.10, 0.11, alpha))
	draw_arc(center, r_rad, 0.0, TAU, 18, Color(0.86, 0.30, 0.28, alpha), maxf(1.5, 2.0 * eff), true)
	var x_sz: Vector2 = font.get_string_size("✕", HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
	draw_string(font, center + Vector2(-x_sz.x * 0.5, x_sz.y * 0.32), "✕", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.98, 0.86, 0.80, alpha))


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
	var r: Ruleset = _engine.ruleset if _engine != null else null
	UITheme.style_tree_vellum_card(btn, state_str, branch_col, is_selected, r)
