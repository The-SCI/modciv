class_name TechTreeCanvas
extends Control
## Sample A Organic Horizontal Branching Technology Tree renderer for Modciv.
## Uses TreeGraphLayout for mod-agnostic spanning-tree DFS layout with trunk separation,
## draws smooth cubic Bezier branch limbs with glowing entry buds and toggleable dashed cross-links,
## highlights full ancestor + descendant lineages on selection, renders hand-inked sprite unlock pills
## with 3-tier zoom LOD (0.55x–1.45x), and preserves all existing test/HUD APIs.

const BASE_CARD_W: float = 316.0
const BASE_CARD_H: float = 126.0
const BASE_COL_GAP: float = 94.0
const BASE_ROW_STEP: float = 142.0
const BASE_TRUNK_GAP: float = 96.0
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


func setup(
	engine: SimulationEngine,
	human_nid: String,
	ui_scale: float,
	on_node_tapped: Callable,
	branch_filter: String = "all",
	unit_sprites: UnitSpriteLibrary = null,
	structure_sprites: StructureSpriteLibrary = null,
	selected_tech_id: String = "",
	icons: IconLibrary = null
) -> void:
	_engine = engine
	_human_nid = human_nid
	_ui_scale = clampf(ui_scale, 0.80, 1.50)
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
		var target_a: float = 1.0 if (not has_focus or _lineage_related.has(tid)) else 0.25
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

	# Build per-column era headers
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
		var era_col: Color = Color.from_string(str(era_def.get("color", "#38bdf8")), Color(0.22, 0.74, 0.96))
		var ux: float = float(col_x_u.get(ci, BASE_PAD_X))
		_col_headers.append({
			"col": ci,
			"unscaled_x": ux,
			"x": roundf(ux * eff),
			"w": roundf(BASE_CARD_W * eff),
			"era_id": era_id if not era_id.is_empty() else ("t%d" % (ci + 1)),
			"era_short": era_name,
			"label": "T%d • %s" % [ci + 1, era_name],
			"color": era_col,
		})

	var title_fs: int = clampi(int(roundf((18.5 if lod == "compact" else 18.0) * eff)), 13, 28)
	var meta_fs: int = clampi(int(roundf(14.5 * eff)), 11, 22)
	var pill_fs: int = clampi(int(roundf((14.5 if lod == "detailed" else 13.5) * eff)), 11, 21)
	var sprite_px: float = maxf(16.0, roundf((25.0 if lod == "detailed" else 22.0) * eff))

	for tid: String in all_tids:
		var tdef: Dictionary = r.get_tech(tid)
		var ru: Rect2 = rects_u[tid] as Rect2
		var card_h_px: float = maxf(68.0, roundf(ru.size.y * eff)) if lod == "compact" else roundf(ru.size.y * eff)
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
		var status_col: Color = Color(0.70, 0.78, 0.88)
		var use_art_icons: bool = _icons != null and _icons.get_loaded_icon_count() > 0
		if state_str == "completed":
			badge_ic = "✅"
			badge_icon_id = "ic_check"
			status_short = "Done"
			status_col = Color(0.55, 0.96, 0.68)
		elif state_str == "researching":
			badge_ic = "🔬"
			badge_icon_id = "science"
			var pct: int = clampi(int(round(float(sci_prog) * 100.0 / float(maxi(1, tcost)))), 0, 100)
			var rem_t: int = maxi(1, int(ceil(float(maxi(1, tcost - sci_prog)) / float(sci_inc))))
			status_short = "%d%% • %dT" % [pct, rem_t]
			status_col = Color(1.0, 0.88, 0.36)
		elif state_str == "queued":
			badge_ic = "🎯"
			badge_icon_id = "ic_target"
			var est_t: int = maxi(1, int(ceil(float(tcost) / float(sci_inc))))
			status_short = "#%d • %dT" % [q_pos + 1, est_t]
			status_col = Color(0.45, 0.92, 1.0)
		elif state_str == "available":
			badge_ic = "🔓"
			badge_icon_id = "ic_tech"
			show_sci_ic = true
			var est_a: int = maxi(1, int(ceil(float(tcost) / float(sci_inc))))
			status_short = ("%d • ~%dT" % [tcost, est_a]) if use_art_icons else ("%d🔬 ~%dT" % [tcost, est_a])
			status_col = Color(0.84, 0.92, 1.0)
		else:
			badge_ic = "🔒"
			badge_icon_id = "ic_lock"
			show_sci_ic = true
			var est_l: int = maxi(1, int(ceil(float(tcost) / float(sci_inc))))
			status_short = ("%d • ~%dT" % [tcost, est_l]) if use_art_icons else ("%d🔬 ~%dT" % [tcost, est_l])
			status_col = Color(0.60, 0.68, 0.80)
		if is_boosted and state_str != "completed":
			status_short = ("-%d%% " % int(roundf(boost_pct * 100.0))) + status_short if use_art_icons else ("⚡-" + str(int(roundf(boost_pct * 100.0))) + "% " + status_short)

		var unlocks: Array[Dictionary] = collect_tech_unlocks(r, tid, _human_nid)
		var summary_txt: String = _summarize_tech_unlocks(r, tid, tdef, _human_nid)
		var btn: Button = Button.new()
		btn.name = "TechNode_" + tid
		btn.position = rect.position
		btn.size = rect.size
		btn.custom_minimum_size = rect.size
		btn.clip_contents = true
		btn.text = ""
		btn.tooltip_text = "%s (%s)\n%s" % [str(tdef.get("name", tid.capitalize())), status_short, summary_txt]
		_style_node_button(btn, state_str, branch_col, tid == _selected_tech_id)

		# Left branch color bar inside card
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

		# Row 1: Badge + Tech Name | Status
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
		nm_lbl.text = str(tdef.get("name", tid.capitalize())) if badge_tex != null else ("%s %s" % [badge_ic, str(tdef.get("name", tid.capitalize()))])
		nm_lbl.add_theme_font_size_override("font_size", title_fs)
		nm_lbl.add_theme_color_override("font_color", _title_color_for_state(state_str))
		hdr.add_child(nm_lbl)

		if use_art_icons and is_boosted and state_str != "completed":
			var eur_tex: Texture2D = _icons.get_icon("ic_quick_play")
			if eur_tex != null:
				hdr.add_child(IconLibrary.make_icon_rect(eur_tex, clampi(int(roundf(13.0 * eff)), 11, 20)))
		elif use_art_icons and show_sci_ic:
			var sci_tex: Texture2D = _icons.get_icon("science")
			if sci_tex != null:
				hdr.add_child(IconLibrary.make_icon_rect(sci_tex, clampi(int(roundf(13.0 * eff)), 11, 20)))

		var st_lbl: Label = Label.new()
		st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st_lbl.text = status_short
		st_lbl.add_theme_font_size_override("font_size", meta_fs)
		st_lbl.add_theme_color_override("font_color", Color(0.32, 0.96, 1.0) if (is_boosted and state_str != "completed") else status_col)
		hdr.add_child(st_lbl)
		vb.add_child(hdr)

		if lod == "compact":
			# Compact bird's-eye mode (<0.75x): show concise branch + unlock count so cards stay clean & >=56px tall
			var sub_lbl: Label = Label.new()
			sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sub_lbl.clip_text = true
			sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			var br_tag: String = _tech_branch_icon(branch_name)
			if use_art_icons:
				br_tag = _icons.strip_emojis(br_tag)
			sub_lbl.text = "%s • %d unlock%s" % [br_tag if not br_tag.is_empty() else "Tech", unlocks.size(), "" if unlocks.size() == 1 else "s"]
			sub_lbl.add_theme_font_size_override("font_size", maxf(9, meta_fs))
			sub_lbl.add_theme_color_override("font_color", branch_col.lightened(0.28))
			vb.add_child(sub_lbl)
		else:
			# Standard (0.75–1.19x) & Detailed (>=1.20x): crisp visual sprite unlock pills
			var flow: HFlowContainer = HFlowContainer.new()
			flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			flow.size_flags_vertical = Control.SIZE_EXPAND_FILL
			flow.add_theme_constant_override("h_separation", int(roundf(4.0 * eff)))
			flow.add_theme_constant_override("v_separation", int(roundf(3.0 * eff)))
			for item: Dictionary in unlocks:
				flow.add_child(_build_unlock_pill(item, sprite_px, pill_fs, lod == "detailed"))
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


func _build_unlock_pill(item: Dictionary, sprite_px: float, pill_fs: int, detailed: bool = false) -> PanelContainer:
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

	var use_art_icons: bool = _icons != null and _icons.get_loaded_icon_count() > 0
	var tex: Texture2D = _resolve_unlock_texture(kind, str(item.get("id", "")))
	if tex == null and use_art_icons:
		var fb_parsed: Dictionary = _icons.extract_leading_icon(str(item.get("fallback_icon", "")))
		tex = fb_parsed.get("tex", null) as Texture2D
		if tex == null:
			tex = _icons.get_icon("ic_tech")
	if tex != null:
		var tr: TextureRect = TextureRect.new()
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(sprite_px, sprite_px)
		tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(tr)

	if use_art_icons and (is_unique or is_wonder):
		var star_tex: Texture2D = _icons.get_icon("star" if is_unique else "ic_wonder")
		if star_tex != null:
			hb.add_child(IconLibrary.make_icon_rect(star_tex, clampi(int(roundf(sprite_px * 0.65)), 11, 18)))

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
	var sy: float = maxf(0.0, r.position.y - viewport_size.y * 0.35)
	if r.end.y <= viewport_size.y:
		sy = 0.0
	return Vector2(sx, sy)


func _draw() -> void:
	if _col_headers.is_empty():
		return

	var eff: float = _ui_scale * _zoom_scale
	var font: Font = ThemeDB.fallback_font
	var header_h: float = roundf(BASE_HEADER_H * eff)
	var col_gap: float = roundf(BASE_COL_GAP * eff)
	var hdr_font_sz: int = clampi(int(roundf(17.5 * eff)), 12, 26)

	# 1. Subtle alternating era column bands & header pills
	for i: int in range(_col_headers.size()):
		var ch: Dictionary = _col_headers[i]
		var cx: float = float(ch["x"])
		var cw: float = float(ch["w"])
		var ecol: Color = ch["color"] as Color
		var band_rect: Rect2 = Rect2(cx - col_gap * 0.42, 0.0, cw + col_gap * 0.84, size.y)
		var band_bg: Color = Color(0.11, 0.08, 0.05, 0.56) if (i % 2 == 0) else Color(0.15, 0.105, 0.065, 0.56)
		draw_rect(band_rect, band_bg, true)

		var pill: Rect2 = Rect2(cx, 4.0 * eff, cw, maxf(16.0, header_h - 8.0 * eff))
		draw_rect(pill, Color(ecol.r * 0.22 + 0.06, ecol.g * 0.18 + 0.04, ecol.b * 0.14 + 0.02, 0.92), true)
		draw_line(Vector2(pill.position.x, pill.end.y), Vector2(pill.end.x, pill.end.y), Color(ecol.r, ecol.g, ecol.b, 0.90), maxf(1.6, 2.2 * eff))
		var lbl: String = str(ch["label"])
		var ts: Vector2 = font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, hdr_font_sz)
		draw_string(font, Vector2(cx + (cw - ts.x) * 0.5, pill.position.y + (pill.size.y + ts.y * 0.55) * 0.5), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, hdr_font_sz, Color(0.99, 0.94, 0.82))

	var has_focus: bool = not _lineage_related.is_empty()

	# 2. Secondary dashed cross-links (drawn behind primary limbs)
	if _show_cross_links:
		for se: Dictionary in _secondary_edges:
			_draw_bezier_edge(se, false, has_focus, eff)

	# 3. Primary organic Bezier branch limbs + glowing entry buds
	for pe: Dictionary in _primary_edges:
		_draw_bezier_edge(pe, true, has_focus, eff)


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
	var br_col: Color = _node_branch_colors.get(to_id, Color(0.45, 0.78, 0.96)) as Color

	var line_col: Color = br_col
	var line_w: float = (3.4 if is_primary else 1.6) * eff
	if in_lineage:
		line_col = Color(1.0, 0.86, 0.24, 1.0)
		line_w = (4.2 if is_primary else 2.5) * eff
	elif has_focus:
		line_col = Color(br_col.r, br_col.g, br_col.b, 0.18 if is_primary else 0.10)
	elif st_from == "completed" and st_to == "completed":
		line_col = Color(0.28, 0.90, 0.52, 0.96 if is_primary else 0.52)
	elif st_to == "researching" or st_to == "queued":
		line_col = Color(1.0, 0.84, 0.22, 0.98) if st_to == "researching" else Color(0.26, 0.88, 1.0, 0.95)
		if is_primary:
			line_w = 4.0 * eff
	elif st_from == "completed" and st_to == "available":
		line_col = br_col.lightened(0.22)
		line_col.a = 0.95 if is_primary else 0.46
	else:
		line_col = Color(br_col.r * 0.85, br_col.g * 0.85, br_col.b * 0.85, 0.72 if is_primary else 0.40)

	var pts: PackedVector2Array = TreeGraphLayout.sample_bezier_limb(p0, p3, 16)
	if is_primary:
		draw_polyline(pts, line_col, line_w, true)
		var bud_r: float = maxf(2.5, (4.4 if in_lineage else 3.8) * eff)
		draw_circle(p3, bud_r + 1.4 * eff, Color(line_col.r, line_col.g, line_col.b, line_col.a * 0.35))
		draw_circle(p3, bud_r, line_col)
	else:
		# Crisp dashed Bezier cross-link
		for si: int in range(0, pts.size() - 1, 2):
			draw_line(pts[si], pts[si + 1], line_col, line_w, true)
		if in_lineage:
			draw_circle(p3, maxf(2.0, 3.0 * eff), line_col)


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


func _style_node_button(btn: Button, state_str: String, branch_col: Color, is_selected: bool = false) -> void:
	var bg: Color = Color(0.15, 0.105, 0.068, 0.96)
	var border: Color = Color(0.56, 0.44, 0.26, 0.88)
	var bw: int = 2
	match state_str:
		"completed":
			bg = Color(0.10, 0.22, 0.14, 0.97)
			border = Color(0.32, 0.86, 0.50, 0.96)
		"researching":
			bg = Color(0.26, 0.19, 0.06, 0.98)
			border = Color(0.98, 0.82, 0.20, 1.0)
			bw = 3
		"queued":
			bg = Color(0.10, 0.21, 0.24, 0.97)
			border = Color(0.28, 0.84, 0.92, 0.96)
			bw = 3
		"available":
			bg = Color(0.20, 0.14, 0.09, 0.97)
			border = branch_col.lightened(0.20)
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
	if is_selected or state_str == "researching":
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
