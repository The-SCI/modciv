class_name TechTreeCanvas
extends Control
## Sample P4 Fire-Aged Imperial Folio & Cream Vellum Technology Tree renderer for Modciv.
## Uses TreeGraphLayout for mod-agnostic spanning-tree DFS layout with trunk separation,
## renders seamless smoked-sepia folio paper with compass-rose cartography, hammered-brass
## era plaques, cream-vellum 9-patch scroll cards with zero-overflow pill budgeting,
## glowing gold-leaf cubic-Bezier branch limbs, and 3-tier zoom LOD (0.55x–1.45x).

const BASE_CARD_W: float = 326.0
const BASE_CARD_H: float = 122.0
const BASE_COL_GAP: float = 96.0
const BASE_ROW_STEP: float = 138.0
const BASE_TRUNK_GAP: float = 94.0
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
var _unit_sprites: UnitSpriteLibrary = null
var _structure_sprites: StructureSpriteLibrary = null
var _icons: IconLibrary = null
var _selected_tech_id: String = ""
var _tap_guard_cb: Callable = Callable()

var _layout_cache: Dictionary = {}
var _unscaled_size: Vector2 = Vector2(320.0, 200.0)
var _node_rects: Dictionary = {} # tech_id -> Rect2 (scaled)
var _node_states: Dictionary = {} # tech_id -> "completed" | "researching" | "queued" | "available" | "locked"
var _node_branch_colors: Dictionary = {} # tech_id -> Color
var _node_era_colors: Dictionary = {} # tech_id -> Color
var _node_columns: Dictionary = {} # tech_id -> int
var _edges: Array[Dictionary] = [] # all edges {"from": String, "to": String}
var _primary_edges: Array[Dictionary] = []
var _secondary_edges: Array[Dictionary] = []
var _col_headers: Array[Dictionary] = [] # {"x": float, "w": float, "unscaled_x": float, "era_id": String, "label": String, "color": Color}
var _node_buttons: Dictionary = {} # tech_id -> Button
var _prereqs_map: Dictionary = {} # tid -> Array[String]
var _children_map: Dictionary = {} # tid -> Array[String]
var _lineage_related: Dictionary = {} # tid -> true

static var _unlocks_cache: Dictionary = {} # cache_key -> Array[Dictionary]
static var _pill_sb_cache: Dictionary = {} # color_sig -> StyleBoxFlat


func setup(
	engine: SimulationEngine,
	human_nid: String,
	ui_scale: float,
	on_node_tapped: Callable,
	branch_filter: String = "all",
	unit_sprites: UnitSpriteLibrary = null,
	structure_sprites: StructureSpriteLibrary = null,
	selected_tech_id: String = "",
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
	_unit_sprites = unit_sprites
	_structure_sprites = structure_sprites
	_selected_tech_id = selected_tech_id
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


func get_era_jump_targets() -> Array[Dictionary]:
	## Returns one jump chip entry per unique era present in the current layout (mod-dynamic).
	var out: Array[Dictionary] = []
	var seen: Dictionary = {}
	for ch: Dictionary in _col_headers:
		var eid: String = str(ch.get("era_id", ""))
		if eid.is_empty() or seen.has(eid):
			continue
		seen[eid] = true
		out.append({
			"id": eid,
			"label": str(ch.get("era_short", eid.capitalize())),
			"unscaled_x": float(ch.get("unscaled_x", 0.0)),
			"color": ch.get("color", Color(0.32, 0.74, 0.96)),
		})
	return out


func get_lineage_set() -> Dictionary:
	return _lineage_related.duplicate()


func set_selected_tech(tid: String) -> void:
	var prev_id: String = _selected_tech_id
	_selected_tech_id = tid
	if not prev_id.is_empty() and _node_buttons.has(prev_id):
		_style_node_button(
			_node_buttons[prev_id] as Button,
			str(_node_states.get(prev_id, "locked")),
			_node_branch_colors.get(prev_id, Color(0.22, 0.74, 0.96)) as Color,
			false
		)
	if not tid.is_empty() and _node_buttons.has(tid):
		_style_node_button(
			_node_buttons[tid] as Button,
			str(_node_states.get(tid, "locked")),
			_node_branch_colors.get(tid, Color(0.22, 0.74, 0.96)) as Color,
			true
		)
	_update_lineage_highlight()
	queue_redraw()


func get_selected_tech_id() -> String:
	return _selected_tech_id


func _update_lineage_highlight() -> void:
	if _selected_tech_id.is_empty() or not _node_buttons.has(_selected_tech_id):
		_lineage_related.clear()
	else:
		var lin: Dictionary = TreeGraphLayout.compute_lineage(_selected_tech_id, _prereqs_map, _children_map)
		_lineage_related = lin["related"] as Dictionary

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
	for tid_v: Variant in _node_buttons.keys():
		var tid: String = str(tid_v)
		var btn: Button = _node_buttons[tid] as Button
		if btn == null:
			continue
		var focused: bool = (not has_focus or _lineage_related.has(tid))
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
	_node_era_colors.clear()
	_node_columns.clear()
	_edges.clear()
	_primary_edges.clear()
	_secondary_edges.clear()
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
		_unscaled_size = Vector2(320.0, 180.0)
		custom_minimum_size = _unscaled_size
		queue_redraw()
		return

	var visible_set: Dictionary = {}
	for tid_v: String in all_tids:
		visible_set[tid_v] = true
		_prereqs_map[tid_v] = [] as Array[String]
		_children_map[tid_v] = [] as Array[String]

	var layout_nodes: Array[Dictionary] = []
	for tid: String in all_tids:
		var tdef: Dictionary = r.get_tech(tid)
		var prereqs: Array[String] = []
		for pv: Variant in tdef.get("prerequisites", []):
			var pid: String = str(pv)
			if visible_set.has(pid):
				prereqs.append(pid)
				(_prereqs_map[tid] as Array[String]).append(pid)
				(_children_map[pid] as Array[String]).append(tid)
		layout_nodes.append({
			"id": tid,
			"prereqs": prereqs,
			"branch": str(tdef.get("branch", "")),
			"column_hint": maxi(0, r.get_era_order(str(tdef.get("era", "")))),
			"sort_key": int(tdef.get("cost", 20)),
		})

	var branch_rank: Dictionary = {
		"Civic": 0,
		"Maritime": 1,
		"Scholarship": 2,
		"Military": 3,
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
		"min_v_gap": 14.0,
		"branch_rank": branch_rank,
	})

	_unscaled_size = _layout_cache["size"] as Vector2
	_primary_edges = _layout_cache["primary_edges"] as Array[Dictionary]
	_secondary_edges = _layout_cache["secondary_edges"] as Array[Dictionary]
	for pe: Dictionary in _primary_edges:
		_edges.append(pe)
	for se: Dictionary in _secondary_edges:
		_edges.append(se)

	var eff: float = _ui_scale * _zoom_scale
	var lod: String = get_lod_mode()
	var rects_u: Dictionary = _layout_cache["rects"] as Dictionary
	var cols_map: Dictionary = _layout_cache["columns"] as Dictionary
	var col_x_u: Dictionary = _layout_cache["col_x"] as Dictionary
	var max_col: int = int(_layout_cache["max_col"])
	_node_columns = cols_map.duplicate()

	# Build per-column era headers (clean regal titles for hammered brass plaques)
	var seen_era_counts: Dictionary = {}
	for ci: int in range(max_col + 1):
		var best_era_ord: int = -1
		var era_id: String = ""
		for tid: String in all_tids:
			if int(cols_map.get(tid, -1)) != ci:
				continue
			var eid: String = str(r.get_tech(tid).get("era", ""))
			var eord: int = r.get_era_order(eid)
			if eord > best_era_ord:
				best_era_ord = eord
				era_id = eid
		var era_def: Dictionary = r.eras.get(era_id, {}) as Dictionary
		var era_name: String = str(era_def.get("name", era_id.capitalize())).replace(" Era", "")
		if era_name.is_empty():
			era_name = "Tier %d" % (ci + 1)
		var era_occ: int = int(seen_era_counts.get(era_name, 0)) + 1
		seen_era_counts[era_name] = era_occ
		var plaque_lbl: String = ("%s Era" % era_name) if era_occ == 1 else ("%s II" % era_name if era_occ == 2 else "T%d • %s" % [ci + 1, era_name])
		var era_col: Color = Color.from_string(str(era_def.get("color", "#38bdf8")), Color(0.22, 0.74, 0.96))
		var ux: float = float(col_x_u.get(ci, BASE_PAD_X))
		_col_headers.append({
			"col": ci,
			"unscaled_x": ux,
			"x": roundf(ux * eff),
			"w": roundf(BASE_CARD_W * eff),
			"era_id": era_id if not era_id.is_empty() else ("t%d" % (ci + 1)),
			"era_short": era_name,
			"label": plaque_lbl,
			"color": era_col,
		})

	var title_fs: int = clampi(int(roundf((17.0 if lod == "compact" else 17.5) * eff)), 12, 26)
	var meta_fs: int = clampi(int(roundf(13.0 * eff)), 10, 19)
	var pill_fs: int = clampi(int(roundf((13.5 if lod == "detailed" else 12.5) * eff)), 10, 19)
	var sprite_px: float = maxf(15.0, roundf((23.0 if lod == "detailed" else 20.0) * eff))
	var semibold_f: Font = UITheme.get_semibold_font(r)
	var body_f: Font = UITheme.get_body_font(r)
	if body_f == null:
		body_f = ThemeDB.fallback_font

	for tid: String in all_tids:
		var tdef: Dictionary = r.get_tech(tid)
		var ru: Rect2 = rects_u[tid] as Rect2
		var card_h_px: float = maxf(76.0, roundf(ru.size.y * eff)) if lod == "compact" else roundf(ru.size.y * eff)
		var rect: Rect2 = Rect2(roundf(ru.position.x * eff), roundf(ru.position.y * eff), roundf(ru.size.x * eff), card_h_px)
		_node_rects[tid] = rect

		var state_str: String = _classify_tech_state(tid, tdef, unlocked, cur_tid, rqueue)
		_node_states[tid] = state_str
		var branch_name: String = str(tdef.get("branch", ""))
		var branch_col: Color = _tech_branch_color(branch_name)
		var era_def2: Dictionary = r.eras.get(str(tdef.get("era", "")), {}) as Dictionary
		var era_col2: Color = Color.from_string(str(era_def2.get("color", "#38bdf8")), branch_col)
		_node_branch_colors[tid] = branch_col
		_node_era_colors[tid] = era_col2

		var is_boosted: bool = CommandProcessor.is_tech_boosted(st, r, _human_nid, tid)
		var boost_pct: float = float(r.config.get("eureka_discount_pct", 30)) / 100.0
		var tcost: int = CommandProcessor.get_tech_research_cost(st, r, _human_nid, tid)
		var q_pos: int = rqueue.find(tid)
		var status_short: String = ""
		var badge_ic: String = "🔒"
		var badge_icon_id: String = "ic_lock"
		var show_sci_ic: bool = false
		var status_col: Color = Color(0.92, 0.86, 0.74)
		var status_bg: Color = Color(0.18, 0.12, 0.07, 0.94)
		var status_bdr: Color = Color(0.68, 0.52, 0.28, 0.85)
		var res_pct_f: float = 0.0
		var use_art_icons: bool = _icons != null and _icons.get_loaded_icon_count() > 0
		if state_str == "completed":
			badge_ic = "✅"
			badge_icon_id = "ic_check"
			status_short = "Done"
			status_col = Color(0.74, 0.98, 0.80)
			status_bg = Color(0.10, 0.24, 0.14, 0.95)
			status_bdr = Color(0.42, 0.76, 0.46, 0.90)
		elif state_str == "researching":
			badge_ic = "🔬"
			badge_icon_id = "science"
			res_pct_f = clampf(float(sci_prog) / float(maxi(1, tcost)), 0.0, 1.0)
			var pct: int = clampi(int(round(res_pct_f * 100.0)), 0, 100)
			var rem_t: int = maxi(1, int(ceil(float(maxi(1, tcost - sci_prog)) / float(sci_inc))))
			status_short = "%d%% • %dT" % [pct, rem_t]
			status_col = Color(1.0, 0.92, 0.52)
			status_bg = Color(0.24, 0.16, 0.05, 0.96)
			status_bdr = Color(0.94, 0.76, 0.26, 0.96)
		elif state_str == "queued":
			badge_ic = "🎯"
			badge_icon_id = "ic_target"
			var est_t: int = maxi(1, int(ceil(float(tcost) / float(sci_inc))))
			status_short = "#%d • %dT" % [q_pos + 1, est_t]
			status_col = Color(0.68, 0.96, 1.0)
			status_bg = Color(0.08, 0.22, 0.25, 0.95)
			status_bdr = Color(0.32, 0.78, 0.86, 0.92)
		elif state_str == "available":
			badge_ic = "🔓"
			badge_icon_id = "ic_tech"
			show_sci_ic = true
			var est_a: int = maxi(1, int(ceil(float(tcost) / float(sci_inc))))
			status_short = ("%d • %dT" % [tcost, est_a]) if use_art_icons else ("%d🔬 %dT" % [tcost, est_a])
			status_col = Color(0.98, 0.94, 0.82)
			status_bg = Color(0.18, 0.12, 0.07, 0.95)
			status_bdr = Color(0.76, 0.60, 0.32, 0.88)
		else:
			badge_ic = "🔒"
			badge_icon_id = "ic_lock"
			show_sci_ic = true
			var est_l: int = maxi(1, int(ceil(float(tcost) / float(sci_inc))))
			status_short = ("%d • %dT" % [tcost, est_l]) if use_art_icons else ("%d🔬 %dT" % [tcost, est_l])
			status_col = Color(0.86, 0.80, 0.68)
			status_bg = Color(0.19, 0.14, 0.09, 0.92)
			status_bdr = Color(0.56, 0.44, 0.27, 0.78)
		if is_boosted and state_str != "completed":
			status_short = ("-%d%% " % int(roundf(boost_pct * 100.0))) + status_short if use_art_icons else ("⚡-" + str(int(roundf(boost_pct * 100.0))) + "% " + status_short)
			status_col = Color(0.56, 0.96, 1.0)

		var unlocks: Array[Dictionary] = collect_tech_unlocks(r, tid, _human_nid)
		var sum_parts: PackedStringArray = PackedStringArray()
		for u_s: Dictionary in unlocks:
			sum_parts.append(str(u_s.get("fallback_icon", "")) + str(u_s.get("short_label", u_s.get("name", ""))))
		var summary_txt: String = " • ".join(sum_parts)
		var btn: Button = Button.new()
		btn.name = "TechNode_" + tid
		btn.position = rect.position
		btn.size = rect.size
		btn.custom_minimum_size = rect.size
		btn.clip_contents = true
		btn.text = ""
		btn.tooltip_text = "%s (%s)\n%s" % [str(tdef.get("name", tid.capitalize())), status_short, summary_txt]
		_style_node_button(btn, state_str, branch_col, tid == _selected_tech_id)

		# Inset branch ink ribbon tucked cleanly inside the vellum scroll frame (clearing gold corner flourishes!)
		var is_gold_card: bool = (tid == _selected_tech_id) or (state_str in ["researching", "completed"])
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

		# Row 1: Badge + Espresso-Ink Tech Name | Dark-Walnut Status/Cost Tag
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
		nm_lbl.text = str(tdef.get("name", tid.capitalize())) if badge_tex != null else ("%s %s" % [badge_ic, str(tdef.get("name", tid.capitalize()))])
		if semibold_f != null:
			nm_lbl.add_theme_font_override("font", semibold_f)
		nm_lbl.add_theme_font_size_override("font_size", title_fs)
		nm_lbl.add_theme_color_override("font_color", _title_color_for_state(state_str))
		hdr.add_child(nm_lbl)

		# Crisp Dark Walnut & Brass Status/Cost Tag (high contrast against light cream vellum!)
		var st_pill: PanelContainer = PanelContainer.new()
		st_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var st_sb: StyleBoxFlat = _get_cached_pill_sb(status_bg, status_bdr, 5, 5, 1, 1)
		st_pill.add_theme_stylebox_override("panel", st_sb)

		var st_hb: HBoxContainer = HBoxContainer.new()
		st_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st_hb.add_theme_constant_override("separation", 3)
		if use_art_icons and is_boosted and state_str != "completed":
			var eur_tex: Texture2D = _icons.get_icon("ic_quick_play")
			if eur_tex != null:
				st_hb.add_child(IconLibrary.make_icon_rect(eur_tex, clampi(int(roundf(12.0 * eff)), 10, 17)))
		elif use_art_icons and show_sci_ic:
			var sci_tex: Texture2D = _icons.get_icon("science")
			if sci_tex != null:
				st_hb.add_child(IconLibrary.make_icon_rect(sci_tex, clampi(int(roundf(12.0 * eff)), 10, 17)))
		var st_lbl: Label = Label.new()
		st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st_lbl.text = status_short
		st_lbl.add_theme_font_size_override("font_size", meta_fs)
		st_lbl.add_theme_color_override("font_color", status_col)
		st_hb.add_child(st_lbl)
		st_pill.add_child(st_hb)
		hdr.add_child(st_pill)
		vb.add_child(hdr)

		# Sleek antique gold research progress bar (active tech) or delicate sepia hairline rule
		if state_str == "researching" and lod != "compact":
			var prog_bar: ProgressBar = ProgressBar.new()
			prog_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			prog_bar.show_percentage = false
			prog_bar.min_value = 0.0
			prog_bar.max_value = 100.0
			prog_bar.value = res_pct_f * 100.0
			prog_bar.custom_minimum_size = Vector2(0.0, maxf(5.0, roundf(6.0 * eff)))
			var pb_bg: StyleBoxFlat = StyleBoxFlat.new()
			pb_bg.bg_color = Color(0.24, 0.17, 0.10, 0.90)
			pb_bg.border_color = Color(0.54, 0.40, 0.20, 0.85)
			pb_bg.set_border_width_all(1)
			pb_bg.set_corner_radius_all(3)
			var pb_fill: StyleBoxFlat = StyleBoxFlat.new()
			pb_fill.bg_color = Color(0.86, 0.66, 0.22, 1.0)
			pb_fill.set_corner_radius_all(2)
			prog_bar.add_theme_stylebox_override("background", pb_bg)
			prog_bar.add_theme_stylebox_override("fill", pb_fill)
			vb.add_child(prog_bar)
		else:
			var sep_line: ColorRect = ColorRect.new()
			sep_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sep_line.color = Color(0.36, 0.25, 0.14, 0.34)
			sep_line.custom_minimum_size = Vector2(0.0, 1.0)
			vb.add_child(sep_line)

		var inner_w: float = maxf(64.0, rect.size.x - float(ml + mr) - 2.0)
		var hdr_h_est: float = maxf(float(title_fs) + 8.0, 20.0 * eff) + (10.0 * eff if state_str == "researching" else 5.0 * eff)
		var inner_h: float = maxf(20.0, rect.size.y - float(mt + mb) - hdr_h_est)

		if lod == "compact":
			# Compact bird's-eye mode (<0.62x): crisp dark-sepia branch + unlock summary
			var sub_lbl: Label = Label.new()
			sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sub_lbl.clip_text = true
			sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			var br_tag: String = _tech_branch_icon(branch_name)
			if use_art_icons:
				br_tag = _icons.strip_emojis(br_tag)
			sub_lbl.text = "%s • %d unlock%s" % [br_tag if not br_tag.is_empty() else "Tech", unlocks.size(), "" if unlocks.size() == 1 else "s"]
			sub_lbl.add_theme_font_size_override("font_size", maxi(10, meta_fs))
			sub_lbl.add_theme_color_override("font_color", Color(0.26, 0.17, 0.09))
			vb.add_child(sub_lbl)
		else:
			# Standard (0.62–1.19x) & Detailed (>=1.20x): strict zero-overflow budgeted unlock pills!
			var h_sep: int = clampi(int(roundf(4.0 * eff)), 3, 6)
			var v_sep: int = clampi(int(roundf(4.0 * eff)), 2, 6)
			var flow: HFlowContainer = HFlowContainer.new()
			flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			flow.size_flags_vertical = Control.SIZE_EXPAND_FILL
			flow.clip_contents = true
			flow.add_theme_constant_override("h_separation", h_sep)
			flow.add_theme_constant_override("v_separation", v_sep)

			var pill_h_est: float = maxf(sprite_px + 5.0, float(pill_fs) + 10.0)
			var max_rows: int = 2 if inner_h >= (pill_h_est * 2.0 + float(v_sep) - 2.0) else 1
			var cur_row: int = 0
			var cur_x: float = 0.0
			var overflow_cnt: int = 0
			var more_reserve: float = ceilf(body_f.get_string_size("+3", HORIZONTAL_ALIGNMENT_LEFT, -1, pill_fs).x) + 18.0

			for idx_u: int in range(unlocks.size()):
				var item: Dictionary = unlocks[idx_u]
				var pw: float = _estimate_unlock_pill_width(item, sprite_px, pill_fs, lod == "detailed", body_f, inner_w)
				var next_x: float = (pw if cur_x <= 0.1 else cur_x + float(h_sep) + pw)
				if next_x > inner_w and cur_x > 0.1:
					cur_row += 1
					cur_x = 0.0
					next_x = pw
				if cur_row >= max_rows:
					overflow_cnt = unlocks.size() - idx_u
					break
				# If on the last visible row and more items remain, reserve room for "+N" badge!
				var remaining_after: int = unlocks.size() - 1 - idx_u
				if cur_row == max_rows - 1 and remaining_after > 0 and next_x + float(h_sep) + more_reserve > inner_w:
					overflow_cnt = unlocks.size() - idx_u
					break
				flow.add_child(_build_unlock_pill(item, sprite_px, pill_fs, lod == "detailed", inner_w, body_f))
				cur_x = next_x

			if overflow_cnt > 0:
				flow.add_child(_build_overflow_count_pill(overflow_cnt, pill_fs))
			vb.add_child(flow)

		mc.add_child(vb)
		btn.add_child(mc)

		var tap_tid: String = tid
		var tap_state: String = state_str
		btn.pressed.connect(func() -> void:
			if _tap_guard_cb.is_valid() and bool(_tap_guard_cb.call()):
				return
			if _on_node_tapped.is_valid():
				_on_node_tapped.call(tap_tid, tap_state)
		)
		add_child(btn)
		_node_buttons[tid] = btn

	custom_minimum_size = Vector2(roundf(_unscaled_size.x * eff), roundf(_unscaled_size.y * eff))
	size = custom_minimum_size
	_update_lineage_highlight()
	queue_redraw()


static func _get_cached_pill_sb(bg: Color, border: Color, ml: int, mr: int, mt: int, mb: int) -> StyleBoxFlat:
	var key: String = "%s|%s|%d|%d|%d|%d" % [bg.to_html(true), border.to_html(true), ml, mr, mt, mb]
	if _pill_sb_cache.has(key):
		return _pill_sb_cache[key] as StyleBoxFlat
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = ml
	sb.content_margin_right = mr
	sb.content_margin_top = mt
	sb.content_margin_bottom = mb
	if _pill_sb_cache.size() < 256:
		_pill_sb_cache[key] = sb
	return sb


func _estimate_unlock_pill_width(item: Dictionary, sprite_px: float, pill_fs: int, detailed: bool, fnt: Font, max_w: float) -> float:
	var kind: String = str(item.get("kind", "ability"))
	var use_art_icons: bool = _icons != null and _icons.get_loaded_icon_count() > 0
	var base_txt: String = str(item.get("short_label", item.get("name", "")))
	if detailed and kind == "unit":
		var st_hint: String = str(item.get("stats", "")).split(" ")[0]
		if use_art_icons:
			st_hint = _icons.strip_emojis(st_hint)
		if not st_hint.is_empty() and st_hint.length() <= 10:
			base_txt += " " + st_hint
	var tw: float = ceilf(fnt.get_string_size(base_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, pill_fs).x)
	var extra_star: float = (sprite_px * 0.65 + 4.0) if (bool(item.get("unique", false)) or bool(item.get("wonder", false))) else 0.0
	return minf(max_w, sprite_px + extra_star + tw + 20.0)


func _build_overflow_count_pill(count: int, pill_fs: int) -> PanelContainer:
	var pill: PanelContainer = PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", _get_cached_pill_sb(Color(0.22, 0.15, 0.09, 0.95), Color(0.76, 0.60, 0.32, 0.90), 6, 6, 2, 2))
	var lbl: Label = Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = "+%d" % count
	lbl.add_theme_font_size_override("font_size", pill_fs)
	lbl.add_theme_color_override("font_color", Color(0.98, 0.90, 0.68))
	pill.add_child(lbl)
	return pill


func _build_unlock_pill(item: Dictionary, sprite_px: float, pill_fs: int, detailed: bool = false, max_w: float = 280.0, fnt_override: Font = null) -> PanelContainer:
	var kind: String = str(item.get("kind", "ability"))
	var is_unique: bool = bool(item.get("unique", false))
	var is_wonder: bool = bool(item.get("wonder", false))
	var colors: Dictionary = get_unlock_pill_colors(kind, is_unique, is_wonder)

	var pill: PanelContainer = PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", _get_cached_pill_sb(colors["bg"] as Color, colors["border"] as Color, 5, 6, 2, 2))

	var hb: HBoxContainer = HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 4)

	var use_art_icons: bool = _icons != null and _icons.get_loaded_icon_count() > 0
	var tex: Texture2D = _resolve_unlock_texture(kind, str(item.get("id", "")))
	if tex == null and use_art_icons:
		var fb_parsed: Dictionary = _icons.extract_leading_icon(str(item.get("fallback_icon", "")))
		tex = fb_parsed.get("tex", null) as Texture2D
		if tex == null:
			tex = _icons.get_icon("ic_tech")
	var icon_used_w: float = 0.0
	if tex != null:
		var tr: TextureRect = TextureRect.new()
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(sprite_px, sprite_px)
		tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(tr)
		icon_used_w += sprite_px + 4.0

	if use_art_icons and (is_unique or is_wonder):
		var star_tex: Texture2D = _icons.get_icon("star" if is_unique else "ic_wonder")
		if star_tex != null:
			var star_sz: int = clampi(int(roundf(sprite_px * 0.65)), 11, 17)
			hb.add_child(IconLibrary.make_icon_rect(star_tex, star_sz))
			icon_used_w += float(star_sz) + 4.0

	var lbl: Label = Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var prefix_ic: String = ""
	if not use_art_icons:
		if tex == null:
			prefix_ic = str(item.get("fallback_icon", ""))
		elif is_unique:
			prefix_ic = "⭐"
		elif is_wonder:
			prefix_ic = "🌟"
	var base_txt: String = prefix_ic + str(item.get("short_label", item.get("name", "")))
	if detailed and kind == "unit":
		var st_hint: String = str(item.get("stats", "")).split(" ")[0]
		if use_art_icons:
			st_hint = _icons.strip_emojis(st_hint)
		if not st_hint.is_empty() and st_hint.length() <= 10:
			base_txt += " " + st_hint
	var max_lbl_w: float = maxf(48.0, max_w - icon_used_w - 16.0)
	var fnt_m: Font = fnt_override if fnt_override != null else UITheme.get_body_font(_engine.ruleset if _engine != null else null)
	if fnt_m != null and fnt_m.get_string_size(base_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, pill_fs).x > max_lbl_w:
		lbl.custom_minimum_size = Vector2(max_lbl_w, 0.0)
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.text = base_txt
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
	# Sample P4 rich roasted-walnut & jewel-tinted ink tokens that pop cleanly off cream vellum!
	if kind == "unit":
		if is_unique:
			return {"bg": Color(0.28, 0.19, 0.06, 0.96), "border": Color(0.88, 0.68, 0.22, 0.96), "text": Color(1.0, 0.95, 0.78)}
		return {"bg": Color(0.30, 0.12, 0.10, 0.95), "border": Color(0.76, 0.36, 0.28, 0.92), "text": Color(0.99, 0.91, 0.86)}
	if kind == "building":
		if is_wonder:
			return {"bg": Color(0.29, 0.19, 0.06, 0.96), "border": Color(0.90, 0.70, 0.24, 0.96), "text": Color(1.0, 0.95, 0.78)}
		return {"bg": Color(0.14, 0.20, 0.28, 0.95), "border": Color(0.42, 0.60, 0.78, 0.92), "text": Color(0.92, 0.96, 1.0)}
	if kind == "improvement":
		return {"bg": Color(0.12, 0.24, 0.15, 0.95), "border": Color(0.38, 0.68, 0.42, 0.92), "text": Color(0.90, 0.98, 0.91)}
	if kind == "victory":
		return {"bg": Color(0.30, 0.19, 0.05, 0.98), "border": Color(0.94, 0.74, 0.20, 1.0), "text": Color(1.0, 0.96, 0.78)}
	if kind == "leads_to":
		return {"bg": Color(0.22, 0.16, 0.11, 0.94), "border": Color(0.58, 0.45, 0.28, 0.86), "text": Color(0.95, 0.90, 0.80)}
	return {"bg": Color(0.14, 0.22, 0.24, 0.95), "border": Color(0.42, 0.66, 0.70, 0.90), "text": Color(0.91, 0.97, 0.98)}


func get_node_count() -> int:
	return _node_buttons.size()


func get_edge_count() -> int:
	return _edges.size()


func get_focus_scroll_pos(viewport_size: Vector2) -> Vector2:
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
	var sx: float = maxf(0.0, r.position.x - viewport_size.x * 0.22)
	var sy: float = 0.0 if r.end.y <= viewport_size.y * 1.05 else maxf(0.0, r.position.y - viewport_size.y * 0.35)
	return Vector2(sx, sy)


func _draw() -> void:
	if _col_headers.is_empty():
		return

	var eff: float = _ui_scale * _zoom_scale
	var r: Ruleset = _engine.ruleset if _engine != null else null
	var header_h: float = roundf(BASE_HEADER_H * eff)
	var col_gap: float = roundf(BASE_COL_GAP * eff)
	var hdr_font_sz: int = clampi(int(roundf(16.0 * eff)), 11, 23)

	# 1. Sample P4 Fire-Aged Imperial Folio paper, meridian lines & engraved compass roses
	UITheme.draw_tree_folio_backdrop(self, Rect2(Vector2.ZERO, size), _col_headers, col_gap, eff, r)

	# 2. Hammered Antique Brass Cartouche Era Plaques
	for i: int in range(_col_headers.size()):
		var ch: Dictionary = _col_headers[i]
		var cx: float = float(ch["x"])
		var cw: float = float(ch["w"])
		var plaque_h: float = maxf(24.0, header_h - 8.0 * eff)
		var plaque_rect: Rect2 = Rect2(cx - 6.0 * eff, 4.0 * eff, cw + 12.0 * eff, plaque_h)
		UITheme.draw_tree_era_plaque(self, plaque_rect, str(ch["label"]), eff, hdr_font_sz, r)

	var has_focus: bool = not _lineage_related.is_empty()

	# 3. Secondary dashed sepia-bronze cross-links (drawn behind primary gold limbs)
	if _show_cross_links:
		for se: Dictionary in _secondary_edges:
			_draw_bezier_edge(se, false, has_focus, eff)

	# 4. Primary glowing antique gold-leaf cubic-Bezier branch limbs + brass arrowheads
	for pe: Dictionary in _primary_edges:
		_draw_bezier_edge(pe, true, has_focus, eff)


func _draw_bezier_edge(e: Dictionary, is_primary: bool, has_focus: bool, eff: float) -> void:
	var from_id: String = str(e["from"])
	var to_id: String = str(e["to"])
	if not _node_rects.has(from_id) or not _node_rects.has(to_id):
		return
	var r_from: Rect2 = _node_rects[from_id] as Rect2
	var r_to: Rect2 = _node_rects[to_id] as Rect2
	# Tuck edge endpoints cleanly inside the 6px drop-shadow margin of the vellum scrolls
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
	elif st_from == "completed" and st_to == "completed":
		line_col = Color(0.92, 0.80, 0.44, 0.96 if is_primary else 0.54)
		glow_col = Color(0.54, 0.86, 0.52, 0.18) if is_primary else Color(0, 0, 0, 0)
	elif st_to == "researching" or st_to == "queued":
		line_col = Color(1.0, 0.88, 0.44, 0.98) if st_to == "researching" else Color(0.46, 0.88, 0.92, 0.95)
		glow_col = Color(1.0, 0.82, 0.28, 0.28) if st_to == "researching" else Color(0.30, 0.82, 0.90, 0.20)
		if is_primary:
			line_w = 4.0 * eff
	elif st_from == "completed" and st_to == "available":
		line_col = Color(0.95, 0.82, 0.46, 0.96 if is_primary else 0.50)
		glow_col = Color(0.96, 0.78, 0.30, 0.20) if is_primary else Color(0, 0, 0, 0)
	else:
		line_col = Color(0.66, 0.54, 0.34, 0.78 if is_primary else 0.40)

	var pts: PackedVector2Array = TreeGraphLayout.sample_bezier_limb(p0, p3, 18)
	if is_primary:
		# Subtle golden bloom on active/focused branches + dark espresso ink shadow casing
		if glow_col.a > 0.01:
			draw_polyline(pts, glow_col, line_w + 5.0 * eff, true)
		var shadow_a: float = 0.68 if (not has_focus or in_lineage) else 0.16
		draw_polyline(pts, Color(0.06, 0.035, 0.015, shadow_a), line_w + 2.2 * eff, true)
		draw_polyline(pts, line_col, line_w, true)
		# Crisp antique brass entry arrowhead pointing into destination scroll (like Sample P4!)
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
		# Crisp dashed Bezier cross-link
		for si: int in range(0, pts.size() - 1, 2):
			draw_line(pts[si], pts[si + 1], line_col, line_w, true)
		if in_lineage:
			draw_circle(p3, maxf(2.2, 3.2 * eff), line_col)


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
			return branch


static func _tech_branch_color(branch: String) -> Color:
	match branch:
		"Civic":
			return Color(0.20, 0.78, 0.46)
		"Maritime":
			return Color(0.22, 0.74, 0.96)
		"Scholarship":
			return Color(0.68, 0.44, 0.96)
		"Military":
			return Color(0.94, 0.34, 0.34)
		"":
			return Color(0.42, 0.72, 0.92)
		_:
			return TreeGraphLayout.hash_branch_color(branch)


static func collect_tech_unlocks(r: Ruleset, tid: String, nation_id: String = "") -> Array[Dictionary]:
	## Returns structured, nation-filtered unlock entries for Units, Buildings, World Wonders,
	## Tile Improvements, Victory Milestones, Empire Abilities, and downstream tech bridges.
	var out: Array[Dictionary] = []
	if r == null or not r.technologies.has(tid):
		return out
	var cache_key: String = "%d|%d|%d|%d|%d|%s|%s" % [
		r.get_instance_id(),
		r.technologies.size(),
		r.units.size(),
		r.buildings.size(),
		r.improvements.size(),
		tid,
		nation_id,
	]
	if _unlocks_cache.has(cache_key):
		return _unlocks_cache[cache_key] as Array[Dictionary]
	var tdef: Dictionary = r.get_tech(tid)

	var upgrades_from: Dictionary = {}
	for uv0: Variant in r.units.values():
		var u0: Dictionary = uv0 as Dictionary
		var uto: String = str(u0.get("upgrades_to", ""))
		if not uto.is_empty():
			upgrades_from[uto] = str(u0.get("name", str(u0.get("id", ""))))

	# 1. Units (nation-filtered)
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
			"stats": " ".join(stat_parts) + ((" • Upgr from %s" % up_from) if not up_from.is_empty() else "") + ((" • " + extra_note) if not extra_note.is_empty() else ""),
		})

	# 2. Buildings & World Wonders
	for b_var: Variant in r.buildings.values():
		var b: Dictionary = b_var as Dictionary
		var bid: String = str(b.get("id", ""))
		if not str(b.get("requires_city_state", "")).is_empty():
			continue
		if str(b.get("required_tech", "")) != tid:
			continue
		var is_w: bool = bool(b.get("is_world_wonder", false))
		var bparts: PackedStringArray = PackedStringArray()
		var by: Dictionary = b.get("yields", {}) as Dictionary
		for yk: Variant in by.keys():
			var yv: int = int(by[yk])
			if yv != 0:
				bparts.append("%+d %s" % [yv, r.get_yield_short(str(yk))])
		if int(b.get("defense_bonus", 0)) > 0:
			bparts.append("+%d🛡" % int(b["defense_bonus"]))
		if int(b.get("city_hp_bonus", 0)) > 0:
			bparts.append("+%d HP" % int(b["city_hp_bonus"]))
		for bab: Variant in b.get("abilities", []):
			var b_lbl: String = _short_ability_label(str(bab))
			if not b_lbl.is_empty():
				bparts.append(b_lbl)
		bparts.append("%d⚒" % int(b.get("cost", 40)))
		out.append({
			"kind": "building",
			"id": bid,
			"name": str(b.get("name", bid.capitalize())),
			"short_label": str(b.get("name", bid.capitalize())),
			"fallback_icon": "🌟" if is_w else "🏛",
			"tag": "🌟 WORLD WONDER" if is_w else "BUILDING",
			"unique": false,
			"wonder": is_w,
			"stats": " • ".join(bparts),
		})

	# 3. Tile Improvements
	for i_var: Variant in r.improvements.values():
		var imp: Dictionary = i_var as Dictionary
		var iid: String = str(imp.get("id", ""))
		if str(imp.get("required_tech", "")) != tid:
			continue
		var iparts: PackedStringArray = PackedStringArray()
		var iy: Dictionary = imp.get("yield_bonus", {}) as Dictionary
		for yk: Variant in iy.keys():
			var yv: int = int(iy[yk])
			if yv != 0:
				iparts.append("%+d %s" % [yv, r.get_yield_short(str(yk))])
		out.append({
			"kind": "improvement",
			"id": iid,
			"name": str(imp.get("name", iid.capitalize())),
			"short_label": str(imp.get("name", iid.capitalize())),
			"fallback_icon": "⚒",
			"tag": "IMPROVEMENT",
			"unique": false,
			"wonder": false,
			"stats": (" ".join(iparts) if not iparts.is_empty() else "Tile Improvement") + " (Builder)",
		})

	# 4. Victory Milestones (e.g. Science Victory via enlightenment era tech)
	var tech_era: String = str(tdef.get("era", ""))
	if not tech_era.is_empty():
		for v_var: Variant in r.victories.values():
			var vdef: Dictionary = v_var as Dictionary
			if str(vdef.get("type", "")) == "tech_era" and str(vdef.get("era_id", "")) == tech_era:
				var vname: String = str(vdef.get("name", "Science Victory"))
				out.append({
					"kind": "victory",
					"id": str(vdef.get("id", "science")),
					"name": vname,
					"short_label": vname,
					"fallback_icon": "🏆",
					"tag": "VICTORY",
					"unique": false,
					"wonder": true,
					"stats": "Completing all %s technologies wins %s!" % [tech_era.capitalize(), vname],
				})

	# 5. Empire-wide Abilities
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

	# 6. Bridge fallback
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

	if _unlocks_cache.size() >= 1024:
		_unlocks_cache.clear()
	_unlocks_cache[cache_key] = out
	return out


static func _short_ability_label(ab: String) -> String:
	if ab == "can_embark":
		return "Embark"
	if ab == "ocean_capable":
		return "Ocean Travel"
	if ab == "bridge_rivers":
		return "River Bridges"
	if ab == "unlock_auto_workers":
		return "Auto-Workers"
	if ab == "unlock_governors":
		return "Governors"
	if ab.begins_with("army_capacity:"):
		var parts: PackedStringArray = ab.split(":")
		return "%s Army Cap" % (parts[1] if parts.size() > 1 else "+1")
	if ab.begins_with("trade_route_cap:"):
		var parts: PackedStringArray = ab.split(":")
		return "%s Trade Route" % (parts[1] if parts.size() > 1 else "+1")
	if ab.begins_with("builder_charges:"):
		var parts: PackedStringArray = ab.split(":")
		return "%s Builder Charge" % (parts[1] if parts.size() > 1 else "+1")
	if ab.begins_with("city_ranged:"):
		var parts: PackedStringArray = ab.split(":")
		return "%s City Bombard" % (parts[1] if parts.size() > 1 else "+3")
	if ab.begins_with("city_attack_range:"):
		var parts: PackedStringArray = ab.split(":")
		return "%s City Range" % (parts[1] if parts.size() > 1 else "+1")
	if ab.begins_with("city_attacks_per_turn:"):
		var parts: PackedStringArray = ab.split(":")
		return "%s City Volley" % (parts[1] if parts.size() > 1 else "+1")
	if ab.begins_with("city_bombard_splash:"):
		var parts: PackedStringArray = ab.split(":")
		return "%s City Splash" % (parts[1] if parts.size() > 1 else "+35%")
	if ab.begins_with("city_hp:"):
		var parts: PackedStringArray = ab.split(":")
		return "%s City HP" % (parts[1] if parts.size() > 1 else "+15")
	if ab.begins_with("city_yield_modifier:"):
		var parts: PackedStringArray = ab.split(":")
		var yk: String = parts[1].capitalize() if parts.size() > 1 else "Yield"
		var amt: String = parts[2] if parts.size() > 2 else "+10%"
		return "%s %s" % [amt, yk]
	if ab.begins_with("build_cost_mod:building:"):
		var parts: PackedStringArray = ab.split(":")
		return "%s Bldg Cost" % (parts[2] if parts.size() > 2 else "-10%")
	if ab.begins_with("build_cost_mod:unit:"):
		var parts: PackedStringArray = ab.split(":")
		return "%s Unit Cost" % (parts[2] if parts.size() > 2 else "-15%")
	if ab.begins_with("unit_stat_mod:tag=naval:moves"):
		return "+1 Naval Move"
	if ab.begins_with("unit_stat_mod:tag=cavalry:strength"):
		var parts: PackedStringArray = ab.split(":")
		return "%s Cavalry" % (parts[3] if parts.size() > 3 else "+10%")
	if ab.begins_with("unit_stat_mod:strength:"):
		var parts: PackedStringArray = ab.split(":")
		return "%s Unit Str" % (parts[2] if parts.size() > 2 else "+15%")
	if ab.begins_with("unit_stat_mod:"):
		return "Unit Boost"
	if ab.begins_with("new_unit_xp:"):
		var parts: PackedStringArray = ab.split(":")
		return "%s Unit XP" % (parts[1] if parts.size() > 1 else "+15")
	if ab.begins_with("city_defense:"):
		var parts: PackedStringArray = ab.split(":")
		return "%s Defense" % (parts[1] if parts.size() > 1 else "+6")
	if ab.begins_with("combat_bonus:"):
		var parts: PackedStringArray = ab.split(":")
		var ctx: String = parts[1].capitalize() if parts.size() > 1 else "Combat"
		var amt2: String = parts[2] if parts.size() > 2 else "+15%"
		return "%s %s" % [amt2, ctx]
	if ab.begins_with("yield_per_pop:"):
		var parts: PackedStringArray = ab.split(":")
		var yk2: String = parts[1].capitalize() if parts.size() > 1 else "Yield"
		var amt3: String = parts[2] if parts.size() > 2 else "+1"
		return "%s %s/Pop" % [amt3, yk2]
	return ""


static func _summarize_tech_unlocks(r: Ruleset, tid: String, _tdef: Dictionary, nation_id: String = "") -> String:
	var items: PackedStringArray = PackedStringArray()
	for u: Dictionary in collect_tech_unlocks(r, tid, nation_id):
		var pref: String = str(u.get("fallback_icon", ""))
		items.append(pref + str(u.get("short_label", u.get("name", ""))))
	return " • ".join(items)


static func _title_color_for_state(state_str: String) -> Color:
	# High-contrast dark roasted espresso-sepia inks designed specifically for P4 cream vellum!
	match state_str:
		"completed":
			return Color(0.08, 0.28, 0.14)
		"researching":
			return Color(0.16, 0.09, 0.02)
		"queued":
			return Color(0.07, 0.24, 0.30)
		"available":
			return Color(0.14, 0.085, 0.04)
		_:
			return Color(0.24, 0.17, 0.11)


func _style_node_button(btn: Button, state_str: String, branch_col: Color, is_selected: bool = false) -> void:
	var r: Ruleset = _engine.ruleset if _engine != null else null
	UITheme.style_tree_vellum_card(btn, state_str, branch_col, is_selected, r)
