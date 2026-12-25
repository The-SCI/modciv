class_name HudTechPolicy
extends RefCounted
## Tech & Policy tree modals, inline inspector strips, and detail screens.

var hud


func _init(p_hud) -> void:
	hud = p_hud


func open_tech_modal(filter_tab: String = "tree", branch_filter: String = "all", restore_scroll: Vector2i = Vector2i(-1, -1)) -> void:
	if hud._engine == null or hud._engine.state == null:
		return
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var nation: Dictionary = st.nations[hud._human_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var rqueue: Array = nation.get("research_queue", []) as Array
	var available: Array[Dictionary] = hud._engine.get_available_techs(hud._human_nid)
	var avail_ids: Dictionary = {}
	for at: Dictionary in available:
		avail_ids[str(at["id"])] = true
	var locked_list: Array[Dictionary] = []
	for tid_var: Variant in r.technologies.keys():
		var tid: String = str(tid_var)
		if not unlocked.has(tid) and not avail_ids.has(tid):
			locked_list.append(r.get_tech(tid))
	locked_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ea: int = r.get_era_order(str(a.get("era", "")))
		var eb: int = r.get_era_order(str(b.get("era", "")))
		if ea != eb:
			return ea < eb
		return int(a.get("cost", 0)) < int(b.get("cost", 0))
	)

	var tech_term: String = r.get_term("tech", "Technology")
	var sci_yid: String = r.get_yield_id_for_role("research", "science")
	var sci_short: String = r.get_yield_short(sci_yid)
	var sci_inc: int = maxi(1, int(hud._engine.get_nation_income(hud._human_nid).get(sci_yid, 1)))
	var curr_tid: String = str(nation.get("current_tech_id", ""))
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var sc: float = hud._ui_scale

	hud._clear_modal("🌳 %s Tree — +%d %s/t • %d/%d" % [tech_term, sci_inc, sci_short, unlocked.size(), r.technologies.size()])
	var t_ic_px: int = clampi(int(roundf(18.0 * sc)), 14, 26)

	# 0. Interactive Full-Viewport Visual Technology Tree Graph (default view — fills screen immediately!)
	if filter_tab == "tree":
		if hud.modal_scroll != null:
			hud.modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

		# Slim Row 1: Compact Active Research Status + Tree/List Switcher
		var top_bar_tree: HBoxContainer = HBoxContainer.new()
		top_bar_tree.add_theme_constant_override("separation", 8)
		var st_raw: String = ""
		var st_col: Color = Color(1.0, 0.86, 0.34)
		if curr_tid.is_empty():
			st_raw = "✅ All Researched!" if available.is_empty() else "⚠ Idle (+%d 🔬/t) — Tap any available card below to start!" % sci_inc
		else:
			var cdef0: Dictionary = r.get_tech(curr_tid)
			var ccost0: int = CommandProcessor.get_tech_research_cost(st, r, hud._human_nid, curr_tid)
			var cstored0: int = maxi(0, int(nation.get("science_progress", 0)))
			var cpct0: int = clampi(int(round(float(cstored0) * 100.0 / float(ccost0))), 0, 99 if cstored0 < ccost0 else 100)
			var cturns0: int = maxi(1, int(ceil(float(maxi(1, ccost0 - cstored0)) / float(sci_inc))))
			var q_suf: String = (" • 🎯+%d queued" % rqueue.size()) if not rqueue.is_empty() else ""
			st_raw = "🔬 %s: %d%% (~%dT)%s" % [str(cdef0.get("name", curr_tid)), cpct0, cturns0, q_suf]
			st_col = Color(0.56, 0.92, 1.0)
		var status_lbl: Control = hud._icons.make_rich_label(st_raw, clampi(int(roundf(17.0 * sc)), 13, 25), st_col, t_ic_px, false)
		status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		status_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_bar_tree.add_child(status_lbl)

		if not curr_tid.is_empty():
			var insp0: Button = Button.new()
			IconLibrary.apply_button_icon(insp0, hud._icons.get_icon("btn_inspect"), t_ic_px, "", "Info", "Inspect active technology")
			insp0.custom_minimum_size = Vector2(roundf(46.0 * sc), roundf(42.0 * sc))
			insp0.pressed.connect(func() -> void: open_tech_detail_modal(curr_tid, "tree"))
			top_bar_tree.add_child(insp0)

		var tech_state: Dictionary = hud._tree_view_state.get("tech", {"zoom": 1.0, "links": true, "selected": ""}) as Dictionary
		var saved_zoom: float = clampf(float(tech_state.get("zoom", 1.0)), ZoomableTreeView.MIN_ZOOM, ZoomableTreeView.MAX_ZOOM)
		var saved_links: bool = bool(tech_state.get("links", true))

		var links_btn: Button = Button.new()
		links_btn.name = "TechCrossLinksToggle"
		IconLibrary.apply_button_icon(links_btn, hud._icons.get_icon("ic_link"), t_ic_px, "Links", "Links", "Show / Hide Secondary Prerequisite Cross-Links")
		links_btn.custom_minimum_size = Vector2(roundf(104.0 * sc), roundf(42.0 * sc))
		links_btn.add_theme_font_size_override("font_size", clampi(int(roundf(15.5 * sc)), 12, 22))
		if saved_links:
			UITheme.style_primary_button(links_btn, Color(0.24, 0.62, 0.86))
		top_bar_tree.add_child(links_btn)

		var btn_tree_tab: Button = Button.new()
		IconLibrary.apply_button_icon(btn_tree_tab, hud._icons.get_icon("ic_tech"), t_ic_px, "Tree", "Tree", "Branching Tech Tree View")
		btn_tree_tab.custom_minimum_size = Vector2(roundf(104.0 * sc), roundf(42.0 * sc))
		btn_tree_tab.add_theme_font_size_override("font_size", clampi(int(roundf(15.5 * sc)), 12, 22))
		UITheme.style_primary_button(btn_tree_tab, accent)
		top_bar_tree.add_child(btn_tree_tab)

		var btn_list_tab: Button = Button.new()
		IconLibrary.apply_button_icon(btn_list_tab, hud._icons.get_icon("ic_list"), t_ic_px, "List", "List", "List View")
		btn_list_tab.custom_minimum_size = Vector2(roundf(94.0 * sc), roundf(42.0 * sc))
		btn_list_tab.add_theme_font_size_override("font_size", clampi(int(roundf(15.5 * sc)), 12, 22))
		btn_list_tab.pressed.connect(func() -> void: open_tech_modal("all", branch_filter))
		top_bar_tree.add_child(btn_list_tab)
		hud.modal_list.add_child(top_bar_tree)

		# Slim Row 2: Branch Track Filters + Era Quick-Jump Chips (combined single compact strip)
		var br_row: HFlowContainer = HFlowContainer.new()
		br_row.name = "TechFilterAndJumpBar"
		br_row.add_theme_constant_override("h_separation", 6)
		br_row.add_theme_constant_override("v_separation", 5)
		var tech_branches: Array[String] = []
		for tv_b: Variant in r.technologies.values():
			var br_s: String = str((tv_b as Dictionary).get("branch", ""))
			if not br_s.is_empty() and not tech_branches.has(br_s):
				tech_branches.append(br_s)
		if tech_branches.size() > 1:
			var br_defs: Array = [["all", "All", "ic_world"]]
			for bname: String in ["Civic", "Maritime", "Scholarship", "Military"]:
				if tech_branches.has(bname):
					var bic_id: String = "food" if bname == "Civic" else ("ic_ship" if bname == "Maritime" else ("ic_scholar" if bname == "Scholarship" else "attack"))
					br_defs.append([bname, bname, bic_id])
			for b_other: String in tech_branches:
				if not (b_other in ["Civic", "Maritime", "Scholarship", "Military"]):
					br_defs.append([b_other, b_other, "science"])
			for bd: Array in br_defs:
				var bid_f: String = str(bd[0])
				var bbtn: Button = Button.new()
				IconLibrary.apply_button_icon(bbtn, hud._icons.get_icon(str(bd[2])), t_ic_px - 2, str(bd[1]), str(bd[1]), "Filter branch: %s" % str(bd[1]))
				bbtn.custom_minimum_size = Vector2(roundf(88.0 * sc), roundf(36.0 * sc))
				bbtn.add_theme_font_size_override("font_size", clampi(int(roundf(14.5 * sc)), 12, 21))
				if branch_filter == bid_f:
					UITheme.style_primary_button(bbtn, Color(0.24, 0.72, 0.94))
				bbtn.pressed.connect(func() -> void: open_tech_modal("tree", bid_f))
				br_row.add_child(bbtn)
		hud.modal_list.add_child(br_row)

		var vp_sz: Vector2 = hud.get_viewport().get_visible_rect().size if hud.get_viewport() != null else Vector2(1280.0, 720.0)
		var chrome_h: float = roundf(374.0 * sc)
		var tree_h: float = maxf(210.0, vp_sz.y - chrome_h)

		var initial_sel: String = str(tech_state.get("selected", ""))
		if not initial_sel.is_empty() and (not r.technologies.has(initial_sel) or (branch_filter != "all" and str(r.get_tech(initial_sel).get("branch", "")) != branch_filter)):
			initial_sel = ""
		if initial_sel.is_empty() and not curr_tid.is_empty() and (branch_filter == "all" or str(r.get_tech(curr_tid).get("branch", "")) == branch_filter):
			initial_sel = curr_tid
		if initial_sel.is_empty():
			for av_t: Dictionary in available:
				var av_tid: String = str(av_t.get("id", ""))
				if not av_tid.is_empty() and (branch_filter == "all" or str(av_t.get("branch", "")) == branch_filter):
					initial_sel = av_tid
					break
		if initial_sel.is_empty():
			for k_tid: Variant in r.technologies.keys():
				var ks: String = str(k_tid)
				if branch_filter == "all" or str(r.get_tech(ks).get("branch", "")) == branch_filter:
					initial_sel = ks
					break

		var tree_frame: PanelContainer = PanelContainer.new()
		var tf_sb: StyleBoxFlat = StyleBoxFlat.new()
		tf_sb.bg_color = Color(0.065, 0.046, 0.032, 0.96)
		tf_sb.border_color = Color(0.62, 0.48, 0.26, 0.48)
		tf_sb.set_border_width_all(1)
		tf_sb.set_corner_radius_all(8)
		tf_sb.set_content_margin_all(4)
		tree_frame.add_theme_stylebox_override("panel", tf_sb)
		tree_frame.custom_minimum_size = Vector2(0.0, tree_h)
		tree_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tree_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL

		# Docked Inline Unlock Preview Inspector Strip (zero-scrollbar)
		var insp_panel: PanelContainer = PanelContainer.new()
		insp_panel.name = "TechInlineInspector"
		insp_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var isb: StyleBoxFlat = StyleBoxFlat.new()
		isb.bg_color = Color(0.085, 0.058, 0.038, 0.96)
		isb.border_color = Color(0.86, 0.68, 0.30, 0.72)
		isb.set_border_width_all(0)
		isb.border_width_top = 2
		isb.border_width_left = 3
		isb.set_corner_radius_all(6)
		isb.content_margin_left = int(roundf(10.0 * sc))
		isb.content_margin_right = int(roundf(10.0 * sc))
		isb.content_margin_top = int(roundf(7.0 * sc))
		isb.content_margin_bottom = int(roundf(7.0 * sc))
		insp_panel.add_theme_stylebox_override("panel", isb)

		var tree_canvas: TechTreeCanvas = TechTreeCanvas.new()
		tree_canvas.set_show_cross_links(saved_links)
		var on_tech_tap: Callable = func(tapped_tid: String, _st_str: String) -> void:
			if tapped_tid == tree_canvas.get_selected_tech_id():
				open_tech_detail_modal(tapped_tid, "tree", branch_filter)
				return
			tech_state["selected"] = tapped_tid
			hud._tree_view_state["tech"] = tech_state
			tree_canvas.set_selected_tech(tapped_tid)
			_populate_tech_inline_inspector(insp_panel, tapped_tid, branch_filter)
		tree_canvas.setup(hud._engine, hud._human_nid, sc, on_tech_tap, branch_filter, hud._unit_sprites, hud._structure_sprites, initial_sel, hud._icons)

		var zoom_view: ZoomableTreeView = ZoomableTreeView.new()
		zoom_view.name = "TechZoomableTreeView"
		zoom_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		zoom_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		zoom_view.custom_minimum_size = Vector2(0.0, maxf(196.0, tree_h - 10.0))
		zoom_view.size = Vector2(maxf(420.0, vp_sz.x - 110.0), maxf(196.0, tree_h - 10.0))
		zoom_view.setup(tree_canvas, sc, saved_zoom, "TechTreeScroll")
		tree_canvas.set_tap_guard(Callable(zoom_view, "should_suppress_card_tap"))
		zoom_view.zoom_changed.connect(func(nz: float) -> void:
			tech_state["zoom"] = nz
			hud._tree_view_state["tech"] = tech_state
		)
		zoom_view.background_tapped.connect(func() -> void:
			tech_state["selected"] = ""
			hud._tree_view_state["tech"] = tech_state
			tree_canvas.set_selected_tech("")
		)

		links_btn.pressed.connect(func() -> void:
			var next_show: bool = not tree_canvas.get_show_cross_links()
			tree_canvas.set_show_cross_links(next_show)
			tech_state["links"] = next_show
			hud._tree_view_state["tech"] = tech_state
			IconLibrary.apply_button_icon(links_btn, hud._icons.get_icon("ic_link"), clampi(int(roundf(18.0 * sc)), 14, 24), "● Links" if next_show else "Links", "● 🔗 Links" if next_show else "🔗 Links", "Show / Hide Secondary Cross-Links")
			if next_show:
				UITheme.style_primary_button(links_btn, Color(0.24, 0.62, 0.86))
			else:
				links_btn.remove_theme_stylebox_override("normal")
		)

		# Append dynamic Era Quick-Jump chips onto the compact filter bar
		var era_jumps: Array[Dictionary] = tree_canvas.get_era_jump_targets()
		if era_jumps.size() > 1:
			var sep_lbl: Label = Label.new()
			sep_lbl.text = "│"
			sep_lbl.add_theme_color_override("font_color", Color(0.42, 0.52, 0.68))
			br_row.add_child(sep_lbl)
			for ej: Dictionary in era_jumps:
				var jx: float = float(ej["unscaled_x"])
				var jbtn: Button = Button.new()
				jbtn.name = "EraJump_" + str(ej["id"])
				jbtn.text = str(ej["label"])
				jbtn.tooltip_text = "Jump to %s Era" % str(ej["label"])
				jbtn.custom_minimum_size = Vector2(roundf(74.0 * sc), roundf(36.0 * sc))
				jbtn.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * sc)), 12, 20))
				jbtn.pressed.connect(func() -> void: zoom_view.pan_to_x(jx))
				br_row.add_child(jbtn)

		var tree_scroll: TouchScrollContainer = zoom_view.get_scroll_container()
		hud._active_tree_scroll = tree_scroll
		tree_frame.add_child(zoom_view)
		hud.modal_list.add_child(tree_frame)

		if not initial_sel.is_empty():
			_populate_tech_inline_inspector(insp_panel, initial_sel, branch_filter)
		hud.modal_list.add_child(insp_panel)

		if restore_scroll.x >= 0 or restore_scroll.y >= 0:
			var rx: int = maxi(0, restore_scroll.x)
			var ry: int = maxi(0, restore_scroll.y)
			tree_scroll.scroll_horizontal = rx
			tree_scroll.scroll_vertical = ry
			tree_scroll.set_deferred("scroll_horizontal", rx)
			tree_scroll.set_deferred("scroll_vertical", ry)
		else:
			var focus_off: Vector2 = tree_canvas.get_focus_scroll_pos(Vector2(maxf(420.0, vp_sz.x - 110.0), tree_h))
			tree_scroll.set_deferred("scroll_horizontal", int(focus_off.x))
			tree_scroll.set_deferred("scroll_vertical", int(focus_off.y))
		hud.modal_backdrop.visible = true
		return

	# Active Research Progress Card (List views)
	var rcard: PanelContainer = PanelContainer.new()
	var rsb: StyleBoxFlat = StyleBoxFlat.new()
	rsb.bg_color = Color(0.11, 0.08, 0.055, 0.98) if not curr_tid.is_empty() else Color(0.16, 0.11, 0.08, 0.96)
	rsb.border_color = Color(0.76, 0.62, 0.30, 0.95) if not curr_tid.is_empty() else Color(0.85, 0.55, 0.22, 0.92)
	rsb.set_border_width_all(2)
	rsb.set_corner_radius_all(10)
	rsb.set_content_margin_all(int(roundf(10.0 * sc)))
	rcard.add_theme_stylebox_override("panel", rsb)

	var rvbox: VBoxContainer = VBoxContainer.new()
	rvbox.add_theme_constant_override("separation", 6)

	var rhead: HBoxContainer = HBoxContainer.new()
	rhead.add_theme_constant_override("separation", 8)
	var rtitle: Label = Label.new()
	rtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rtitle.add_theme_font_size_override("font_size", clampi(int(roundf(18.0 * sc)), 14, 28))
	rtitle.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84))

	if curr_tid.is_empty():
		var idle_ic: Texture2D = hud._icons.get_icon("ic_check" if available.is_empty() else "ic_warning")
		if idle_ic != null:
			rhead.add_child(IconLibrary.make_icon_rect(idle_ic, clampi(int(roundf(20.0 * sc)), 16, 26)))
		rtitle.text = "All %s Researched!" % tech_term if available.is_empty() else "Idle — Pick a technology below"
		rhead.add_child(rtitle)
		rvbox.add_child(rhead)
	else:
		var cdef: Dictionary = r.get_tech(curr_tid)
		var ccost: int = CommandProcessor.get_tech_research_cost(st, r, hud._human_nid, curr_tid)
		var cstored: int = maxi(0, int(nation.get("science_progress", 0)))
		var cpct: int = clampi(int(round(float(cstored) * 100.0 / float(ccost))), 0, 99 if cstored < ccost else 100)
		var crem: int = maxi(1, ccost - cstored)
		var cturns: int = maxi(1, int(ceil(float(crem) / float(sci_inc))))
		var sci_ic_t: Texture2D = hud._icons.get_icon("science")
		if sci_ic_t != null:
			rhead.add_child(IconLibrary.make_icon_rect(sci_ic_t, clampi(int(roundf(20.0 * sc)), 16, 26)))
		rtitle.text = "%s (%s) — %d%%" % [
			str(cdef.get("name", curr_tid)), str(cdef.get("era", "ancient")).capitalize(), cpct,
		]
		rhead.add_child(rtitle)
		var insp_btn: Button = Button.new()
		IconLibrary.apply_button_icon(insp_btn, hud._icons.get_icon("btn_inspect"), clampi(int(roundf(18.0 * sc)), 14, 24), "Inspect", "🔍 Inspect", "Inspect current research")
		insp_btn.custom_minimum_size = Vector2(roundf(108.0 * sc), roundf(40.0 * sc))
		insp_btn.pressed.connect(func() -> void: open_tech_detail_modal(curr_tid, filter_tab))
		rhead.add_child(insp_btn)
		rvbox.add_child(rhead)

		var tbar: ProgressBar = hud._make_labeled_progress_bar(
			cstored,
			ccost,
			"%d / %d %s (%d%%)  •  ~%d %s Left (+%d/t)" % [
				cstored, ccost, sci_short, cpct, cturns, "Turn" if cturns == 1 else "Turns", sci_inc,
			],
			Color(0.20, 0.58, 0.86)
		)
		rvbox.add_child(tbar)

		if not rqueue.is_empty():
			var q_names: PackedStringArray = PackedStringArray()
			for qv: Variant in rqueue:
				var qid: String = str(qv)
				q_names.append(str(r.get_tech(qid).get("name", qid.capitalize())))
			var qrow: HBoxContainer = HBoxContainer.new()
			qrow.add_theme_constant_override("separation", 6)
			var qt_ic: Texture2D = hud._icons.get_icon("ic_target")
			if qt_ic != null:
				qrow.add_child(IconLibrary.make_icon_rect(qt_ic, clampi(int(roundf(16.0 * sc)), 14, 22)))
			var qlbl: Label = Label.new()
			qlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			qlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			qlbl.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * sc)), 12, 23))
			qlbl.add_theme_color_override("font_color", Color(0.42, 0.90, 0.98))
			qlbl.text = "Queued Path: %s" % " → ".join(q_names)
			qrow.add_child(qlbl)
			rvbox.add_child(qrow)

	rcard.add_child(rvbox)
	hud.modal_list.add_child(rcard)

	# View & Filter Tabs: Visual Tree | All | Avail | Locked | Done
	var tab_row: HFlowContainer = HFlowContainer.new()
	tab_row.add_theme_constant_override("h_separation", 8)
	tab_row.add_theme_constant_override("v_separation", 6)
	for tab_def: Array in [
		["tree", "Visual Tree", "ic_tech"],
		["all", "All", "ic_list"],
		["available", "Avail (%d)" % available.size(), "science"],
		["locked", "Locked (%d)" % locked_list.size(), "ic_lock"],
		["completed", "Done (%d)" % unlocked.size(), "ic_check"],
	]:
		var tid_tab: String = str(tab_def[0])
		var tb: Button = Button.new()
		var lbl_t: String = ("● " if filter_tab == tid_tab else "") + str(tab_def[1])
		IconLibrary.apply_button_icon(tb, hud._icons.get_icon(str(tab_def[2])), clampi(int(roundf(18.0 * sc)), 14, 24), lbl_t, lbl_t)
		tb.custom_minimum_size = Vector2(roundf(126.0 * sc), roundf(44.0 * sc))
		if filter_tab == tid_tab:
			UITheme.style_primary_button(tb, accent)
		tb.pressed.connect(func() -> void: open_tech_modal(tid_tab, branch_filter))
		tab_row.add_child(tb)
	hud.modal_list.add_child(tab_row)

	# 1. Available Technologies (List View)
	if filter_tab == "all" or filter_tab == "available":
		hud._add_modal_info("🔓 AVAILABLE %s (%d) — Tap any item to inspect & research" % [tech_term.to_upper(), available.size()])
		if available.is_empty():
			hud._add_modal_info(" • All technologies have been researched!")
		else:
			for tdef: Dictionary in available:
				var tid: String = str(tdef["id"])
				var is_curr: bool = curr_tid == tid
				var tcost: int = CommandProcessor.get_tech_research_cost(st, r, hud._human_nid, tid)
				var stored: int = int(nation.get("science_progress", 0)) if is_curr else 0
				var pct: int = clampi(int(round(float(stored) * 100.0 / float(tcost))), 0, 99 if stored < tcost else 100)
				var rem: int = maxi(1, tcost - stored)
				var turns: int = maxi(1, int(ceil(float(rem) / float(sci_inc))))
				var unlocks: String = hud._describe_tech_unlocks(r, tid)
				var status_tag: String = "  [RESEARCHING %d%%]" % pct if is_curr else ""
				var eur_s: String = " ⚡" if CommandProcessor.is_tech_boosted(st, r, hud._human_nid, tid) else ""
				var btn: Button = hud._add_modal_button("%s%s (%s) — %d %s (~%dT)%s\n   Unlocks: %s  ▶" % [
					str(tdef.get("name", tid)), eur_s,
					str(tdef.get("era", "ancient")).capitalize(),
					tcost, sci_short, turns, status_tag, unlocks,
				], func() -> void:
					open_tech_detail_modal(tid, filter_tab)
				)
				if is_curr:
					UITheme.style_primary_button(btn, accent)

	# 2. Locked Future Technologies (List View — tappable to queue full path!)
	if (filter_tab == "all" or filter_tab == "locked") and not locked_list.is_empty():
		hud._add_modal_info("🔒 LOCKED %s (%d) — Tap to inspect or queue full research path" % [tech_term.to_upper(), locked_list.size()])
		for tdef: Dictionary in locked_list:
			var tid: String = str(tdef["id"])
			var tcost: int = CommandProcessor.get_tech_research_cost(st, r, hud._human_nid, tid)
			var pre_names: PackedStringArray = PackedStringArray()
			for pre_v: Variant in tdef.get("prerequisites", []):
				var pre_id: String = str(pre_v)
				pre_names.append(str(r.get_tech(pre_id).get("name", pre_id.capitalize())))
			var unlocks: String = hud._describe_tech_unlocks(r, tid)
			var q_idx: int = rqueue.find(tid)
			var q_tag: String = " [QUEUED #%d]" % (q_idx + 1) if q_idx >= 0 else ""
			var eur_l: String = " ⚡" if CommandProcessor.is_tech_boosted(st, r, hud._human_nid, tid) else ""
			var lbtn: Button = hud._add_modal_button("%s %s%s (%s)%s — %d %s (Req: %s)\n   Unlocks: %s  ▶" % [
				"🎯" if q_idx >= 0 else "🔒",
				str(tdef.get("name", tid)), eur_l,
				str(tdef.get("era", "ancient")).capitalize(),
				q_tag, tcost, sci_short, ", ".join(pre_names), unlocks,
			], func() -> void:
				open_tech_detail_modal(tid, filter_tab)
			)
			if q_idx >= 0:
				UITheme.style_primary_button(lbtn, Color(0.20, 0.68, 0.84))

	# 3. Completed Technologies (List View)
	if filter_tab == "all" or filter_tab == "completed":
		hud._add_modal_info("✅ COMPLETED %s (%d) — Tap any item for details" % [tech_term.to_upper(), unlocked.size()])
		if unlocked.is_empty():
			hud._add_modal_info(" • No technologies completed yet.")
		else:
			for tid_var: Variant in unlocked:
				var tid: String = str(tid_var)
				var tdef: Dictionary = r.get_tech(tid)
				var unlocks: String = hud._describe_tech_unlocks(r, tid)
				var btn: Button = hud._add_modal_button("✅ %s (%s)  [COMPLETED]\n   Unlocks: %s  ▶" % [
					str(tdef.get("name", tid.capitalize())),
					str(tdef.get("era", "ancient")).capitalize(),
					unlocks,
				], func() -> void:
					open_tech_detail_modal(tid, filter_tab)
				)
				UITheme.style_primary_button(btn, Color(0.24, 0.72, 0.44))

	hud.modal_backdrop.visible = true



func _build_tech_unlock_card(item: Dictionary, compact: bool, sc: float) -> PanelContainer:
	var kind: String = str(item.get("kind", "ability"))
	var item_id: String = str(item.get("id", ""))
	var is_unique: bool = bool(item.get("unique", false))
	var is_wonder: bool = bool(item.get("wonder", false))
	var colors: Dictionary = TechTreeCanvas.get_unlock_pill_colors(kind, is_unique, is_wonder)

	var card: PanelContainer = PanelContainer.new()
	card.name = "TechUnlockCard_%s_%s" % [kind, item_id]
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = colors["bg"] as Color
	sb.border_color = colors["border"] as Color
	sb.set_border_width_all(1 if compact else 2)
	sb.set_corner_radius_all(7 if compact else 9)
	sb.content_margin_left = int(roundf((7.0 if compact else 10.0) * sc))
	sb.content_margin_right = int(roundf((8.0 if compact else 10.0) * sc))
	sb.content_margin_top = int(roundf((4.0 if compact else 7.0) * sc))
	sb.content_margin_bottom = int(roundf((4.0 if compact else 7.0) * sc))
	card.add_theme_stylebox_override("panel", sb)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", int(roundf((6.0 if compact else 10.0) * sc)))

	var thumb_px: float = (36.0 if compact else 50.0) * sc
	var thumb: TextureRect = null
	if kind == "unit":
		thumb = hud._make_unit_thumb_rect(item_id, thumb_px)
	elif kind == "building":
		thumb = hud._make_building_thumb_rect(item_id, thumb_px)
	elif kind == "improvement":
		thumb = hud._make_improvement_thumb_rect(item_id, thumb_px)
	if thumb != null:
		hb.add_child(thumb)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2 if compact else 3)

	var top_line: HBoxContainer = HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 6)

	var tag_lbl: Label = Label.new()
	tag_lbl.text = "[%s]" % hud._icons.strip_emojis(str(item.get("tag", kind.to_upper())))
	tag_lbl.add_theme_font_size_override("font_size", clampi(int(roundf((12.5 if compact else 14.5) * sc)), 10, 21))
	tag_lbl.add_theme_color_override("font_color", (colors["border"] as Color).lightened(0.20))
	top_line.add_child(tag_lbl)

	if thumb == null:
		var fb_ic: Dictionary = hud._icons.extract_leading_icon(str(item.get("fallback_icon", "")))
		var fb_tex: Texture2D = fb_ic.get("tex", null) as Texture2D
		if fb_tex != null:
			top_line.add_child(IconLibrary.make_icon_rect(fb_tex, clampi(int(roundf((16.0 if compact else 20.0) * sc)), 13, 24)))
	var nm_lbl: Label = Label.new()
	nm_lbl.text = str(item.get("name", item_id.capitalize()))
	nm_lbl.add_theme_font_size_override("font_size", clampi(int(roundf((15.5 if compact else 18.0) * sc)), 13, 26))
	nm_lbl.add_theme_color_override("font_color", colors["text"] as Color)
	top_line.add_child(nm_lbl)
	vb.add_child(top_line)

	var sub_parts: PackedStringArray = PackedStringArray()
	var stats_s: String = str(item.get("stats", ""))
	if not stats_s.is_empty():
		if stats_s == str(item.get("name", "")):
			sub_parts.append("Empire-wide passive")
		else:
			sub_parts.append(stats_s)
	var up_from: String = str(item.get("upgrades_from", ""))
	if not up_from.is_empty():
		sub_parts.append("Upgrades from " + up_from)
	var note_s: String = str(item.get("note", ""))
	if not compact and not note_s.is_empty():
		sub_parts.append(note_s)
	if not sub_parts.is_empty():
		var sub_joined: String = " · ".join(sub_parts)
		var sub_fs: int = clampi(int(roundf((13.5 if compact else 15.5) * sc)), 11, 23)
		if hud._icons.has_mapped_emoji(sub_joined):
			var sub_rtl: RichTextLabel = hud._icons.make_rich_label(sub_joined, sub_fs, Color(0.90, 0.86, 0.78), clampi(int(roundf(float(sub_fs) * 1.1)), 13, 22), not compact)
			sub_rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			vb.add_child(sub_rtl)
		else:
			var sub_lbl: Label = Label.new()
			sub_lbl.text = sub_joined
			sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if not compact else TextServer.AUTOWRAP_OFF
			sub_lbl.add_theme_font_size_override("font_size", sub_fs)
			sub_lbl.add_theme_color_override("font_color", Color(0.90, 0.86, 0.78))
			vb.add_child(sub_lbl)

	hb.add_child(vb)
	card.add_child(hb)
	return card



func _populate_tech_inline_inspector(panel: PanelContainer, tech_id: String, branch_filter: String) -> void:
	## Refreshes the docked inline Tech Tree preview bar with visual Unit/Building/Wonder sprites & 1-tap Research.
	for ch: Node in panel.get_children():
		panel.remove_child(ch)
		ch.queue_free()
	if hud._engine == null or hud._engine.state == null or not hud._engine.ruleset.technologies.has(tech_id):
		return

	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var nation: Dictionary = st.nations[hud._human_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var rqueue: Array = nation.get("research_queue", []) as Array
	var tdef: Dictionary = r.get_tech(tech_id)
	var tname: String = str(tdef.get("name", tech_id.capitalize()))
	var era_str: String = str(tdef.get("era", "ancient")).capitalize()
	var is_completed: bool = unlocked.has(tech_id)
	var is_active: bool = str(nation.get("current_tech_id", "")) == tech_id
	var sci_yid: String = r.get_yield_id_for_role("research", "science")
	var sci_inc: int = maxi(1, int(hud._engine.get_nation_income(hud._human_nid).get(sci_yid, 1)))
	var tcost: int = CommandProcessor.get_tech_research_cost(st, r, hud._human_nid, tech_id)
	var is_boosted: bool = CommandProcessor.is_tech_boosted(st, r, hud._human_nid, tech_id)
	var boost_trig: Dictionary = tdef.get("boost_trigger", {}) as Dictionary if tdef.get("boost_trigger", null) is Dictionary else {}
	var boost_hint_lbl: String = str(boost_trig.get("label", ""))
	var boost_pct_i: int = int(r.config.get("eureka_discount_pct", 30))
	var eureka_on: bool = st.is_mechanic_enabled("eureka_boosts", r, true)
	var stored: int = maxi(0, int(nation.get("science_progress", 0))) if is_active else 0
	var pct: int = clampi(int(round(float(stored) * 100.0 / float(tcost))), 0, 99 if stored < tcost else 100)
	var turns: int = maxi(1, int(ceil(float(maxi(1, tcost - stored)) / float(sci_inc))))
	var missing_prereqs: PackedStringArray = PackedStringArray()
	for pre_v: Variant in tdef.get("prerequisites", []):
		var pre_id: String = str(pre_v)
		if not unlocked.has(pre_id):
			missing_prereqs.append(str(r.get_tech(pre_id).get("name", pre_id.capitalize())))
	var is_locked: bool = (not is_completed) and (not missing_prereqs.is_empty())
	var sc: float = hud._ui_scale
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))

	var root_hb: HBoxContainer = HBoxContainer.new()
	root_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_hb.add_theme_constant_override("separation", int(roundf(10.0 * sc)))

	# Left/Center: Tech Title + Prereq/Eureka status + Visual Unlock Cards Row
	var left_vb: VBoxContainer = VBoxContainer.new()
	left_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vb.add_theme_constant_override("separation", int(roundf(5.0 * sc)))

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_theme_constant_override("separation", 6)
	var hdr_ic_id: String = "ic_check" if is_completed else ("science" if is_active else ("ic_lock" if is_locked else "ic_tech"))
	var hdr_ic_tex: Texture2D = hud._icons.get_icon(hdr_ic_id)
	if hdr_ic_tex != null:
		hdr_row.add_child(IconLibrary.make_icon_rect(hdr_ic_tex, clampi(int(roundf(19.0 * sc)), 15, 25)))
	var hdr_lbl: Label = Label.new()
	hdr_lbl.name = "TechInlineHeader"
	hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st_tag: String = "Completed" if is_completed else ("Active %d%% (~%dT)" % [pct, turns] if is_active else ("Needs: %s" % ", ".join(missing_prereqs) if is_locked else "%d Sci (~%dT)" % [tcost, turns]))
	var eur_tag: String = ""
	if eureka_on and not is_completed:
		if is_boosted:
			eur_tag = "  •  Boosted (-%d%%)" % boost_pct_i
		elif not boost_hint_lbl.is_empty():
			eur_tag = "  •  Eureka: %s" % boost_hint_lbl
	hdr_lbl.text = "%s (%s) — %s%s" % [tname, era_str, st_tag, eur_tag]
	hdr_lbl.clip_text = true
	hdr_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hdr_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(17.5 * sc)), 14, 26))
	hdr_lbl.add_theme_color_override("font_color", Color(0.45, 0.96, 1.0) if (is_boosted and not is_completed) else Color(0.99, 0.96, 0.86))
	hdr_row.add_child(hdr_lbl)
	left_vb.add_child(hdr_row)

	var unlocks_flow: HFlowContainer = HFlowContainer.new()
	unlocks_flow.name = "TechInlineUnlocks"
	unlocks_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unlocks_flow.add_theme_constant_override("h_separation", int(roundf(6.0 * sc)))
	unlocks_flow.add_theme_constant_override("v_separation", int(roundf(4.0 * sc)))
	for u_item: Dictionary in TechTreeCanvas.collect_tech_unlocks(r, tech_id, hud._human_nid):
		unlocks_flow.add_child(_build_tech_unlock_card(u_item, true, sc))
	left_vb.add_child(unlocks_flow)
	root_hb.add_child(left_vb)

	# Right: Action buttons (1-tap Research / Research Path + Full Details)
	var act_vb: VBoxContainer = VBoxContainer.new()
	act_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	act_vb.add_theme_constant_override("separation", int(roundf(6.0 * sc)))

	var btn_fs: int = clampi(int(roundf(15.5 * sc)), 13, 23)
	var act_w: float = roundf(172.0 * sc)
	var act_h: float = roundf(42.0 * sc)
	var btn_ic_px: int = clampi(int(roundf(18.0 * sc)), 14, 24)

	if not is_completed:
		var cta: Button = Button.new()
		cta.name = "TechInlineResearchBtn"
		cta.custom_minimum_size = Vector2(act_w, act_h)
		cta.add_theme_font_size_override("font_size", btn_fs)
		if is_active:
			IconLibrary.apply_button_icon(cta, hud._icons.get_icon("ic_check"), btn_ic_px, "Researching", "✓ Researching")
			cta.disabled = true
		elif is_locked:
			var fpath: Array[String] = hud._engine.get_ordered_tech_path(hud._human_nid, tech_id)
			var pcost: int = 0
			for ptid: String in fpath:
				pcost += CommandProcessor.get_tech_research_cost(st, r, hud._human_nid, ptid)
			var pturns: int = maxi(1, int(ceil(float(maxi(1, pcost)) / float(sci_inc))))
			IconLibrary.apply_button_icon(cta, hud._icons.get_icon("ic_target"), btn_ic_px, "Path (~%dT)" % pturns, "🎯 Path (~%dT)" % pturns)
			UITheme.style_primary_button(cta, Color(0.18, 0.72, 0.92))
			cta.pressed.connect(func() -> void:
				hud.tech_path_selected.emit(tech_id)
				hud.close_modal()
			)
		else:
			IconLibrary.apply_button_icon(cta, hud._icons.get_icon("science"), btn_ic_px, "Research", "🔬 Research")
			UITheme.style_primary_button(cta, accent)
			cta.pressed.connect(func() -> void:
				hud.tech_selected.emit(tech_id)
				hud.close_modal()
			)
		act_vb.add_child(cta)

	var det_btn: Button = Button.new()
	det_btn.name = "TechInlineDetailsBtn"
	IconLibrary.apply_button_icon(det_btn, hud._icons.get_icon("btn_inspect"), btn_ic_px, "Full Details", "ℹ Full Details")
	det_btn.custom_minimum_size = Vector2(act_w, act_h)
	det_btn.add_theme_font_size_override("font_size", btn_fs)
	det_btn.pressed.connect(func() -> void:
		open_tech_detail_modal(tech_id, "tree", branch_filter)
	)
	act_vb.add_child(det_btn)
	root_hb.add_child(act_vb)

	panel.add_child(root_hb)



func open_tech_detail_modal(tech_id: String, return_tab: String = "tree", return_branch: String = "all") -> void:
	## Dedicated inspection dialog for Available, Active, Queued, Locked, and Completed technologies.
	if hud._engine == null or hud._engine.state == null or not hud._engine.ruleset.technologies.has(tech_id):
		return
	var saved_scroll: Vector2i = Vector2i(hud._active_tree_scroll.scroll_horizontal, hud._active_tree_scroll.scroll_vertical) if hud._active_tree_scroll != null else Vector2i(-1, hud.modal_scroll.scroll_vertical if hud.modal_scroll != null else -1)
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var nation: Dictionary = st.nations[hud._human_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var rqueue: Array = nation.get("research_queue", []) as Array
	var tdef: Dictionary = r.get_tech(tech_id)
	var tech_term: String = r.get_term("tech", "Technology")
	var tname: String = str(tdef.get("name", tech_id.capitalize()))
	var era_str: String = str(tdef.get("era", "ancient")).capitalize()
	var is_completed: bool = unlocked.has(tech_id)
	var is_active: bool = str(nation.get("current_tech_id", "")) == tech_id
	var q_pos: int = rqueue.find(tech_id)
	var sci_yid: String = r.get_yield_id_for_role("research", "science")
	var sci_short: String = r.get_yield_short(sci_yid)
	var sci_inc: int = maxi(1, int(hud._engine.get_nation_income(hud._human_nid).get(sci_yid, 1)))
	var tcost: int = CommandProcessor.get_tech_research_cost(st, r, hud._human_nid, tech_id)
	var is_boosted_d: bool = CommandProcessor.is_tech_boosted(st, r, hud._human_nid, tech_id)
	var boost_trig_d: Dictionary = tdef.get("boost_trigger", {}) as Dictionary if tdef.get("boost_trigger", null) is Dictionary else {}
	var boost_lbl_d: String = str(boost_trig_d.get("label", ""))
	var boost_pct_d: int = int(r.config.get("eureka_discount_pct", 30))
	var eureka_on_d: bool = st.is_mechanic_enabled("eureka_boosts", r, true)
	var stored: int = maxi(0, int(nation.get("science_progress", 0))) if is_active else 0
	var pct: int = clampi(int(round(float(stored) * 100.0 / float(tcost))), 0, 99 if stored < tcost else 100)
	var rem: int = maxi(1, tcost - stored)
	var turns: int = maxi(1, int(ceil(float(rem) / float(sci_inc))))
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var sc: float = hud._ui_scale

	var missing_prereqs: PackedStringArray = PackedStringArray()
	var prereq_lines: PackedStringArray = PackedStringArray()
	for pre_v: Variant in tdef.get("prerequisites", []):
		var pre_id: String = str(pre_v)
		var pre_name: String = str(r.get_tech(pre_id).get("name", pre_id.capitalize()))
		if unlocked.has(pre_id):
			prereq_lines.append("• ✅ %s (Completed)" % pre_name)
		else:
			missing_prereqs.append(pre_name)
			prereq_lines.append("• 🔒 %s (Required first)" % pre_name)
	var is_locked: bool = (not is_completed) and (not missing_prereqs.is_empty())

	var badge: String = " [COMPLETED ✓]" if is_completed else (" [RESEARCHING %d%%]" % pct if is_active else (" [LOCKED]" if is_locked else ""))
	if q_pos >= 0 and not is_active and not is_completed:
		badge += " [QUEUED #%d]" % (q_pos + 1)
	if is_boosted_d and not is_completed:
		badge += " [⚡-%d%%]" % boost_pct_d
	var return_cb: Callable = func() -> void: open_tech_modal(return_tab, return_branch, saved_scroll)
	hud._clear_modal("%s — %s%s" % [tname, tech_term, badge], return_cb)

	# Card 1: Overview
	var desc_txt: String = str(tdef.get("description", ""))
	if desc_txt.is_empty():
		desc_txt = "%s-era %s advancing your empire's capabilities and unlocking downstream discoveries." % [era_str, tech_term]
	hud._add_modal_card("Overview (%s Era)" % era_str, desc_txt, Color(0.10, 0.15, 0.24, 0.96), Color(0.32, 0.48, 0.70, 0.90))

	# Card 2: Visual Structured Unlocks (Hand-Inked Sprites + Color-Coded Category Badges + Stats/Yields)
	var unlock_box_card: PanelContainer = PanelContainer.new()
	var usb: StyleBoxFlat = StyleBoxFlat.new()
	usb.bg_color = Color(0.08, 0.15, 0.13, 0.96)
	usb.border_color = Color(0.30, 0.76, 0.52, 0.94)
	usb.set_border_width_all(2)
	usb.set_corner_radius_all(10)
	usb.set_content_margin_all(int(roundf(10.0 * sc)))
	unlock_box_card.add_theme_stylebox_override("panel", usb)

	var u_vb: VBoxContainer = VBoxContainer.new()
	u_vb.add_theme_constant_override("separation", int(roundf(7.0 * sc)))
	var u_hdr: Label = Label.new()
	u_hdr.text = "What It Unlocks"
	UITheme.apply_display_font(u_hdr, r)
	u_hdr.add_theme_font_size_override("font_size", clampi(int(roundf(18.0 * sc)), 14, 28))
	u_hdr.add_theme_color_override("font_color", Color(0.84, 1.0, 0.90))
	u_vb.add_child(u_hdr)

	for u_item: Dictionary in TechTreeCanvas.collect_tech_unlocks(r, tech_id, hud._human_nid):
		u_vb.add_child(_build_tech_unlock_card(u_item, false, sc))
	unlock_box_card.add_child(u_vb)
	hud.modal_list.add_child(unlock_box_card)

	# Card 3: Cost, Eureka Boost, Prerequisites, Full Auto-Path & Downstream Techs
	var tree_lines: PackedStringArray = PackedStringArray()
	var full_path: Array[String] = []
	if not is_completed:
		full_path = hud._engine.get_ordered_tech_path(hud._human_nid, tech_id)
	var path_total_cost: int = 0
	for ptid: String in full_path:
		path_total_cost += CommandProcessor.get_tech_research_cost(st, r, hud._human_nid, ptid)
	var path_turns: int = maxi(1, int(ceil(float(maxi(1, path_total_cost - (stored if is_active else 0))) / float(sci_inc))))

	if is_completed:
		tree_lines.append("• Status: Researched & Permanently Active ✓")
	else:
		var cost_suf: String = (" (⚡ Eureka -%d%% Applied!)" % boost_pct_d) if is_boosted_d else ""
		tree_lines.append("• Research Cost: %d %s (~%d %s at +%d/t)%s" % [tcost, sci_short, turns, "Turn" if turns == 1 else "Turns", sci_inc, cost_suf])
		if eureka_on_d and not is_boosted_d and not boost_lbl_d.is_empty():
			tree_lines.append("• 💡 Eureka Boost (-%d%%): %s" % [boost_pct_d, boost_lbl_d])
		if is_active:
			tree_lines.append("• Current Progress: %d / %d %s (%d%% Complete)" % [stored, tcost, sci_short, pct])
		if is_locked and full_path.size() > 1:
			var pnames: PackedStringArray = PackedStringArray()
			for ptid: String in full_path:
				pnames.append(str(r.get_tech(ptid).get("name", ptid.capitalize())))
			tree_lines.append("• 🎯 Auto-Research Path (%d techs, %d %s, ~%dT):\n   %s" % [
				full_path.size(), path_total_cost, sci_short, path_turns, " → ".join(pnames),
			])
	if prereq_lines.is_empty():
		tree_lines.append("• Prerequisites: None")
	else:
		tree_lines.append("• Direct Prerequisites:")
		for pl: String in prereq_lines:
			tree_lines.append("   " + pl)

	var leads_to: PackedStringArray = PackedStringArray()
	for other_var: Variant in r.technologies.keys():
		var other_id: String = str(other_var)
		var odef: Dictionary = r.get_tech(other_id)
		if (odef.get("prerequisites", []) as Array).has(tech_id):
			leads_to.append(str(odef.get("name", other_id.capitalize())))
	if not leads_to.is_empty():
		tree_lines.append("• Leads To: %s" % ", ".join(leads_to))
	hud._add_modal_card("Cost & Tech Tree", "\n".join(tree_lines), Color(0.11, 0.14, 0.21, 0.96), Color(0.38, 0.48, 0.64, 0.90))

	# Action Row: Research / Research Path / Back / Close
	var btn_row: HFlowContainer = HFlowContainer.new()
	btn_row.add_theme_constant_override("h_separation", 8)
	btn_row.add_theme_constant_override("v_separation", 8)

	if not is_completed:
		var res_btn: Button = Button.new()
		var d_ic_px: int = clampi(int(roundf(20.0 * sc)), 16, 26)
		res_btn.custom_minimum_size = Vector2(roundf(220.0 * sc), roundf(54.0 * sc))
		if is_active:
			IconLibrary.apply_button_icon(res_btn, hud._icons.get_icon("ic_check"), d_ic_px, "Researching (%d%%)" % pct, "✓ Researching (%d%%)" % pct)
			res_btn.disabled = true
		elif is_locked and not full_path.is_empty():
			IconLibrary.apply_button_icon(res_btn, hud._icons.get_icon("ic_target"), d_ic_px, "Research Path (%d Techs, ~%dT)" % [full_path.size(), path_turns], "🎯 Research Path (%d Techs, ~%dT)" % [full_path.size(), path_turns])
			UITheme.style_primary_button(res_btn, Color(0.18, 0.72, 0.92))
			res_btn.pressed.connect(func() -> void:
				hud.tech_path_selected.emit(tech_id)
				hud.close_modal()
			)
		elif is_locked:
			IconLibrary.apply_button_icon(res_btn, hud._icons.get_icon("ic_lock"), d_ic_px, "Requires %s" % missing_prereqs[0], "🔒 Requires %s" % missing_prereqs[0])
			res_btn.disabled = true
		else:
			IconLibrary.apply_button_icon(res_btn, hud._icons.get_icon("science"), d_ic_px, "Research Now (~%dT)" % turns, "🔬 Research Now (~%dT)" % turns)
			UITheme.style_primary_button(res_btn, accent)
			res_btn.pressed.connect(func() -> void:
				hud.tech_selected.emit(tech_id)
				hud.close_modal()
			)
		btn_row.add_child(res_btn)

	var back_btn: Button = Button.new()
	back_btn.text = "← Tech Tree"
	back_btn.custom_minimum_size = Vector2(roundf(148.0 * sc), roundf(54.0 * sc))
	back_btn.pressed.connect(return_cb)
	btn_row.add_child(back_btn)

	var close_btn: Button = Button.new()
	close_btn.text = "✕ Close"
	close_btn.custom_minimum_size = Vector2(roundf(112.0 * sc), roundf(54.0 * sc))
	close_btn.pressed.connect(hud.close_modal)
	btn_row.add_child(close_btn)

	hud.modal_list.add_child(btn_row)
	hud._configure_modal_layout(true, 740.0)
	hud.modal_backdrop.visible = true



func open_policies_modal(filter_tab: String = "tree", branch_filter: String = "all", restore_scroll: Vector2i = Vector2i(-1, -1)) -> void:
	if hud._engine == null or hud._engine.state == null:
		return
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var nation: Dictionary = st.nations[hud._human_nid] as Dictionary
	var pts: int = int(nation.get("policy_points", 0))
	var active: Array = nation.get("active_policies", []) as Array
	var available: Array[Dictionary] = hud._engine.get_available_policies(hud._human_nid)
	var avail_ids: Dictionary = {}
	for ap: Dictionary in available:
		avail_ids[str(ap["id"])] = true
	var locked_list: Array[Dictionary] = []
	for pid_var: Variant in r.policies.keys():
		var pid: String = str(pid_var)
		if not active.has(pid) and not avail_ids.has(pid):
			locked_list.append(r.get_policy(pid))
	locked_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("cost", 0)) < int(b.get("cost", 0))
	)

	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var cul_yid: String = r.get_yield_id_for_role("expansion", "culture")
	var cul_inc: int = int(hud._engine.get_nation_income(hud._human_nid).get(cul_yid, 0))
	var sc: float = hud._ui_scale
	var pic_px: int = clampi(int(roundf(18.0 * sc)), 14, 24)

	hud._clear_modal("📜 Policy Tree — %d Cul (+%d/t) • %d Adopted" % [pts, maxi(0, cul_inc), active.size()])

	# 0. Interactive Full-Viewport Visual Policy Tree Graph (default view — fills screen immediately!)
	if filter_tab == "tree":
		if hud.modal_scroll != null:
			hud.modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

		var pol_state: Dictionary = hud._tree_view_state.get("policy", {"zoom": 1.0, "links": true, "selected": ""}) as Dictionary
		var saved_pzoom: float = clampf(float(pol_state.get("zoom", 1.0)), ZoomableTreeView.MIN_ZOOM, ZoomableTreeView.MAX_ZOOM)
		var saved_plinks: bool = bool(pol_state.get("links", true))

		# Slim Row 1: Compact Status + Links Toggle + Tree/List Switcher
		var top_bar_pol: HBoxContainer = HBoxContainer.new()
		top_bar_pol.add_theme_constant_override("separation", 8)
		var p_status: Label = Label.new()
		p_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p_status.clip_text = true
		p_status.add_theme_font_size_override("font_size", clampi(int(roundf(17.5 * sc)), 14, 25))
		p_status.add_theme_color_override("font_color", Color(0.86, 0.80, 1.0))
		p_status.text = "Pinch/Zoom • Tap to inspect lineage • ✕ = Fork"
		top_bar_pol.add_child(p_status)

		var plinks_btn: Button = Button.new()
		plinks_btn.name = "PolicyCrossLinksToggle"
		IconLibrary.apply_button_icon(plinks_btn, hud._icons.get_icon("ic_link"), pic_px, "● Links" if saved_plinks else "Links", "● 🔗 Links" if saved_plinks else "🔗 Links", "Show / Hide Secondary Cross-Links")
		plinks_btn.custom_minimum_size = Vector2(roundf(104.0 * sc), roundf(42.0 * sc))
		plinks_btn.add_theme_font_size_override("font_size", clampi(int(roundf(15.5 * sc)), 12, 22))
		if saved_plinks:
			UITheme.style_primary_button(plinks_btn, Color(0.56, 0.44, 0.90))
		top_bar_pol.add_child(plinks_btn)

		var btn_ptree: Button = Button.new()
		IconLibrary.apply_button_icon(btn_ptree, hud._icons.get_icon("ic_policies"), pic_px, "● Tree", "● 🌳 Tree")
		btn_ptree.custom_minimum_size = Vector2(roundf(108.0 * sc), roundf(42.0 * sc))
		btn_ptree.add_theme_font_size_override("font_size", clampi(int(roundf(15.5 * sc)), 12, 22))
		UITheme.style_primary_button(btn_ptree, accent)
		top_bar_pol.add_child(btn_ptree)

		var btn_plist: Button = Button.new()
		IconLibrary.apply_button_icon(btn_plist, hud._icons.get_icon("ic_list"), pic_px, "List", "📋 List")
		btn_plist.custom_minimum_size = Vector2(roundf(94.0 * sc), roundf(42.0 * sc))
		btn_plist.add_theme_font_size_override("font_size", clampi(int(roundf(15.5 * sc)), 12, 22))
		btn_plist.pressed.connect(func() -> void: open_policies_modal("all", branch_filter))
		top_bar_pol.add_child(btn_plist)
		hud.modal_list.add_child(top_bar_pol)

		# Slim Row 2: Branch Filter Strip + Tier Quick-Jump Chips
		var pbr_row: HFlowContainer = HFlowContainer.new()
		pbr_row.name = "PolicyFilterAndJumpBar"
		pbr_row.add_theme_constant_override("h_separation", 6)
		pbr_row.add_theme_constant_override("v_separation", 5)
		var pol_branches: Array[String] = []
		for pv_b: Variant in r.policies.values():
			var pbr: String = str((pv_b as Dictionary).get("branch", "Civic"))
			if not pbr.is_empty() and not pol_branches.has(pbr):
				pol_branches.append(pbr)
		if pol_branches.size() > 1:
			var pbr_defs: Array = [["all", "All", "ic_world"]]
			var pbr_ic_map: Dictionary = {"Civic": "ic_city", "Commerce": "gold", "Military": "attack", "Ideology": "ic_dilemma"}
			for bname: String in ["Civic", "Commerce", "Military", "Ideology"]:
				if pol_branches.has(bname):
					pbr_defs.append([bname, bname, str(pbr_ic_map.get(bname, "ic_policies"))])
			for b_other: String in pol_branches:
				if not (b_other in ["Civic", "Commerce", "Military", "Ideology"]):
					pbr_defs.append([b_other, b_other, "ic_policies"])
			for bd: Array in pbr_defs:
				var bid_f: String = str(bd[0])
				var bbtn: Button = Button.new()
				var blbl_p: String = ("● " if branch_filter == bid_f else "") + str(bd[1])
				IconLibrary.apply_button_icon(bbtn, hud._icons.get_icon(str(bd[2])), clampi(int(roundf(16.0 * sc)), 13, 22), blbl_p, blbl_p)
				bbtn.custom_minimum_size = Vector2(roundf(88.0 * sc), roundf(36.0 * sc))
				bbtn.add_theme_font_size_override("font_size", clampi(int(roundf(14.5 * sc)), 12, 21))
				if branch_filter == bid_f:
					UITheme.style_primary_button(bbtn, Color(0.72, 0.48, 0.94))
				bbtn.pressed.connect(func() -> void: open_policies_modal("tree", bid_f))
				pbr_row.add_child(bbtn)
		hud.modal_list.add_child(pbr_row)

		var vp_sz: Vector2 = hud.get_viewport().get_visible_rect().size if hud.get_viewport() != null else Vector2(1280.0, 720.0)
		var chrome_h: float = roundf(332.0 * sc)
		var tree_h: float = maxf(220.0, vp_sz.y - chrome_h)

		var initial_psel: String = str(pol_state.get("selected", ""))
		if not initial_psel.is_empty() and (not r.policies.has(initial_psel) or (branch_filter != "all" and str(r.get_policy(initial_psel).get("branch", "Civic")) != branch_filter)):
			initial_psel = ""
		if initial_psel.is_empty():
			for ap_d: Dictionary in available:
				var ap_id: String = str(ap_d.get("id", ""))
				if not ap_id.is_empty() and (branch_filter == "all" or str(ap_d.get("branch", "Civic")) == branch_filter):
					initial_psel = ap_id
					break
		if initial_psel.is_empty():
			for kp_v: Variant in r.policies.keys():
				var kp: String = str(kp_v)
				if branch_filter == "all" or str(r.get_policy(kp).get("branch", "Civic")) == branch_filter:
					initial_psel = kp
					break

		var tree_frame: PanelContainer = PanelContainer.new()
		var tf_sb: StyleBoxFlat = StyleBoxFlat.new()
		tf_sb.bg_color = Color(0.065, 0.046, 0.032, 0.96)
		tf_sb.border_color = Color(0.62, 0.48, 0.26, 0.48)
		tf_sb.set_border_width_all(1)
		tf_sb.set_corner_radius_all(8)
		tf_sb.set_content_margin_all(4)
		tree_frame.add_theme_stylebox_override("panel", tf_sb)
		tree_frame.custom_minimum_size = Vector2(0.0, tree_h)
		tree_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tree_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL

		# Docked Policy Inline Inspector Strip (zero-scrollbar — shows full bonuses, fork lockouts & 1-tap Adopt!)
		var pinsp_panel: PanelContainer = PanelContainer.new()
		pinsp_panel.name = "PolicyInlineInspector"
		pinsp_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pisb: StyleBoxFlat = StyleBoxFlat.new()
		pisb.bg_color = Color(0.088, 0.056, 0.042, 0.96)
		pisb.border_color = Color(0.78, 0.56, 0.88, 0.72)
		pisb.set_border_width_all(0)
		pisb.border_width_top = 2
		pisb.border_width_left = 3
		pisb.set_corner_radius_all(6)
		pisb.content_margin_left = int(roundf(10.0 * sc))
		pisb.content_margin_right = int(roundf(10.0 * sc))
		pisb.content_margin_top = int(roundf(7.0 * sc))
		pisb.content_margin_bottom = int(roundf(7.0 * sc))
		pinsp_panel.add_theme_stylebox_override("panel", pisb)

		var tree_canvas: PolicyTreeCanvas = PolicyTreeCanvas.new()
		tree_canvas.set_show_cross_links(saved_plinks)
		var on_policy_tap: Callable = func(tapped_pid: String, _st_str: String) -> void:
			if tapped_pid == tree_canvas.get_selected_policy_id():
				open_policy_detail_modal(tapped_pid, "tree", branch_filter)
				return
			pol_state["selected"] = tapped_pid
			hud._tree_view_state["policy"] = pol_state
			tree_canvas.set_selected_policy(tapped_pid)
			_populate_policy_inline_inspector(pinsp_panel, tapped_pid, branch_filter)
		tree_canvas.setup(hud._engine, hud._human_nid, sc, on_policy_tap, branch_filter, initial_psel, hud._icons)

		var pzoom_view: ZoomableTreeView = ZoomableTreeView.new()
		pzoom_view.name = "PolicyZoomableTreeView"
		pzoom_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pzoom_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pzoom_view.custom_minimum_size = Vector2(0.0, maxf(224.0, tree_h - 10.0))
		pzoom_view.size = Vector2(maxf(420.0, vp_sz.x - 110.0), maxf(224.0, tree_h - 10.0))
		pzoom_view.setup(tree_canvas, sc, saved_pzoom, "PolicyTreeScroll")
		tree_canvas.set_tap_guard(Callable(pzoom_view, "should_suppress_card_tap"))
		pzoom_view.zoom_changed.connect(func(nz: float) -> void:
			pol_state["zoom"] = nz
			hud._tree_view_state["policy"] = pol_state
		)
		pzoom_view.background_tapped.connect(func() -> void:
			pol_state["selected"] = ""
			hud._tree_view_state["policy"] = pol_state
			tree_canvas.set_selected_policy("")
		)

		plinks_btn.pressed.connect(func() -> void:
			var next_show: bool = not tree_canvas.get_show_cross_links()
			tree_canvas.set_show_cross_links(next_show)
			pol_state["links"] = next_show
			hud._tree_view_state["policy"] = pol_state
			IconLibrary.apply_button_icon(plinks_btn, hud._icons.get_icon("ic_link"), pic_px, "● Links" if next_show else "Links", "● 🔗 Links" if next_show else "🔗 Links", "Show / Hide Secondary Cross-Links")
			if next_show:
				UITheme.style_primary_button(plinks_btn, Color(0.56, 0.44, 0.90))
			else:
				plinks_btn.remove_theme_stylebox_override("normal")
		)

		# Append dynamic Tier Quick-Jump chips onto the compact filter bar
		var tier_jumps: Array[Dictionary] = tree_canvas.get_tier_jump_targets()
		if tier_jumps.size() > 1:
			var psep_lbl: Label = Label.new()
			psep_lbl.text = "│"
			psep_lbl.add_theme_color_override("font_color", Color(0.42, 0.52, 0.68))
			pbr_row.add_child(psep_lbl)
			for tj: Dictionary in tier_jumps:
				var tjx: float = float(tj["unscaled_x"])
				var tbtn: Button = Button.new()
				tbtn.name = "TierJump_" + str(tj["id"])
				tbtn.text = str(tj["label"])
				tbtn.tooltip_text = "Jump to %s" % str(tj["label"])
				tbtn.custom_minimum_size = Vector2(roundf(76.0 * sc), roundf(36.0 * sc))
				tbtn.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * sc)), 12, 20))
				tbtn.pressed.connect(func() -> void: pzoom_view.pan_to_x(tjx))
				pbr_row.add_child(tbtn)

		var tree_scroll: TouchScrollContainer = pzoom_view.get_scroll_container()
		hud._active_tree_scroll = tree_scroll
		tree_frame.add_child(pzoom_view)
		hud.modal_list.add_child(tree_frame)

		if not initial_psel.is_empty():
			_populate_policy_inline_inspector(pinsp_panel, initial_psel, branch_filter)
		hud.modal_list.add_child(pinsp_panel)

		if restore_scroll.x >= 0 or restore_scroll.y >= 0:
			var rx: int = maxi(0, restore_scroll.x)
			var ry: int = maxi(0, restore_scroll.y)
			tree_scroll.scroll_horizontal = rx
			tree_scroll.scroll_vertical = ry
			tree_scroll.set_deferred("scroll_horizontal", rx)
			tree_scroll.set_deferred("scroll_vertical", ry)
		else:
			var focus_off: Vector2 = tree_canvas.get_focus_scroll_pos(Vector2(maxf(420.0, vp_sz.x - 110.0), tree_h))
			tree_scroll.set_deferred("scroll_horizontal", int(focus_off.x))
			tree_scroll.set_deferred("scroll_vertical", int(focus_off.y))
		hud.modal_backdrop.visible = true
		return

	# Filter Tabs (List Views): Visual Tree | All | Adopted | Available | Locked
	var tab_row: HFlowContainer = HFlowContainer.new()
	tab_row.add_theme_constant_override("h_separation", 8)
	tab_row.add_theme_constant_override("v_separation", 6)
	for tab_def: Array in [
		["tree", "Visual Tree", "ic_policies"],
		["all", "All", "ic_list"],
		["adopted", "Adopted (%d)" % active.size(), "ic_check"],
		["available", "Avail (%d)" % available.size(), "culture"],
		["locked", "Locked (%d)" % locked_list.size(), "ic_lock"],
	]:
		var tid_tab: String = str(tab_def[0])
		var tb: Button = Button.new()
		var lbl_p: String = ("● " if filter_tab == tid_tab else "") + str(tab_def[1])
		IconLibrary.apply_button_icon(tb, hud._icons.get_icon(str(tab_def[2])), pic_px, lbl_p, lbl_p)
		tb.custom_minimum_size = Vector2(roundf(124.0 * sc), roundf(44.0 * sc))
		if filter_tab == tid_tab:
			UITheme.style_primary_button(tb, accent)
		tb.pressed.connect(func() -> void: open_policies_modal(tid_tab, branch_filter))
		tab_row.add_child(tb)
	hud.modal_list.add_child(tab_row)

	# 1. Adopted Policies
	if filter_tab == "all" or filter_tab == "adopted":
		hud._add_modal_info("✅ ADOPTED POLICIES (%d) — Tap any policy for details" % active.size())
		if active.is_empty():
			hud._add_modal_info(" • No policies adopted yet. Earn Culture to unlock Empire Policies below!")
		else:
			for pid_var: Variant in active:
				var pid: String = str(pid_var)
				var pdef: Dictionary = r.get_policy(pid)
				var pname: String = str(pdef.get("name", pid.capitalize()))
				var pdesc: String = str(pdef.get("description", ""))
				var btn: Button = hud._add_modal_button("✅ %s  [ADOPTED] • %s\n   %s  ▶" % [pname, str(pdef.get("branch", "Civic")), pdesc], func() -> void:
					open_policy_detail_modal(pid, filter_tab)
				)
				UITheme.style_primary_button(btn, Color(0.24, 0.72, 0.44))

	# 2. Available Policies
	if filter_tab == "all" or filter_tab == "available":
		hud._add_modal_info("📜 AVAILABLE POLICIES (%d) — Tap any policy to inspect & adopt" % available.size())
		if available.is_empty():
			hud._add_modal_info(" • No additional policies currently available.")
		else:
			for pdef: Dictionary in available:
				var pid: String = str(pdef["id"])
				var cost: int = CommandProcessor.get_scaled_cost(st, int(pdef.get("cost", 20)))
				var impact: String = hud._engine.preview_policy_impact(hud._human_nid, pid)
				var imp_str: String = ("  | Impact: " + impact) if not impact.is_empty() else ""
				var can_buy: bool = pts >= cost
				var status_s: String = "READY" if can_buy else "Need %d more pts" % (cost - pts)
				var excl_tag: String = " [Excl]" if not (pdef.get("mutually_exclusive", []) as Array).is_empty() else ""
				var btn: Button = hud._add_modal_button("📜 %s [%s%s] — %d Cul (%s)%s\n   %s  ▶" % [
					str(pdef.get("name", pid)), str(pdef.get("branch", "Civic")), excl_tag, cost, status_s, imp_str, str(pdef.get("description", "")),
				], func() -> void:
					open_policy_detail_modal(pid, filter_tab)
				)
				if can_buy:
					UITheme.style_primary_button(btn, accent)

	# 3. Future / Locked / Mutually Exclusive Policies
	if (filter_tab == "all" or filter_tab == "locked") and not locked_list.is_empty():
		hud._add_modal_info("🔒 LOCKED / EXCLUSIVE POLICIES (%d) — Tap to inspect" % locked_list.size())
		for pdef: Dictionary in locked_list:
			var pid: String = str(pdef["id"])
			var cost: int = CommandProcessor.get_scaled_cost(st, int(pdef.get("cost", 20)))
			var blocked_excl: String = ""
			for ev: Variant in pdef.get("mutually_exclusive", []):
				if active.has(str(ev)):
					blocked_excl = str(r.get_policy(str(ev)).get("name", str(ev)))
					break
			if not blocked_excl.is_empty():
				hud._add_modal_button("❌ %s — Locked (Mutually Exclusive with %s)\n   %s  ▶" % [
					str(pdef.get("name", pid)), blocked_excl, str(pdef.get("description", "")),
				], func() -> void:
					open_policy_detail_modal(pid, filter_tab)
				)
			else:
				var pre_names: PackedStringArray = PackedStringArray()
				for pre_v: Variant in pdef.get("prerequisites", []):
					var pre_id: String = str(pre_v)
					pre_names.append(str(r.get_policy(pre_id).get("name", pre_id.capitalize())))
				hud._add_modal_button("🔒 %s — %d Cul (Requires: %s)\n   %s  ▶" % [
					str(pdef.get("name", pid)), cost, ", ".join(pre_names), str(pdef.get("description", "")),
				], func() -> void:
					open_policy_detail_modal(pid, filter_tab)
				)

	hud.modal_backdrop.visible = true



func open_policy_detail_modal(policy_id: String, return_tab: String = "tree", return_branch: String = "all") -> void:
	## Dedicated inspection dialog for Adopted, Available, Locked, and Mutually Exclusive policies.
	if hud._engine == null or hud._engine.state == null or not hud._engine.ruleset.policies.has(policy_id):
		return
	var saved_scroll: Vector2i = Vector2i(hud._active_tree_scroll.scroll_horizontal, hud._active_tree_scroll.scroll_vertical) if hud._active_tree_scroll != null else Vector2i(-1, hud.modal_scroll.scroll_vertical if hud.modal_scroll != null else -1)
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var nation: Dictionary = st.nations[hud._human_nid] as Dictionary
	var pts: int = int(nation.get("policy_points", 0))
	var active: Array = nation.get("active_policies", []) as Array
	var pdef: Dictionary = r.get_policy(policy_id)
	var pname: String = str(pdef.get("name", policy_id.capitalize()))
	var branch_name: String = str(pdef.get("branch", "Civic"))
	var is_adopted: bool = active.has(policy_id)
	var cost: int = CommandProcessor.get_scaled_cost(st, int(pdef.get("cost", 20)))
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))

	var prereqs: Array = pdef.get("prerequisites", []) as Array
	var missing_prereqs: PackedStringArray = PackedStringArray()
	var prereq_lines: PackedStringArray = PackedStringArray()
	for pre_v: Variant in prereqs:
		var pre_id: String = str(pre_v)
		var pre_name: String = str(r.get_policy(pre_id).get("name", pre_id.capitalize()))
		if active.has(pre_id):
			prereq_lines.append("• ✅ %s (Adopted)" % pre_name)
		else:
			missing_prereqs.append(pre_name)
			prereq_lines.append("• 🔒 %s (Required first)" % pre_name)

	var excl_names: PackedStringArray = PackedStringArray()
	var blocked_by_excl: String = ""
	for ev: Variant in pdef.get("mutually_exclusive", []):
		var eid: String = str(ev)
		var ename: String = str(r.get_policy(eid).get("name", eid.capitalize()))
		excl_names.append(ename)
		if active.has(eid):
			blocked_by_excl = ename

	var is_excl_locked: bool = (not is_adopted) and (not blocked_by_excl.is_empty())
	var is_locked: bool = (not is_adopted) and (not missing_prereqs.is_empty())

	var status_badge: String = " [ADOPTED]" if is_adopted else (" [EXCLUSIVE LOCK]" if is_excl_locked else (" [LOCKED]" if is_locked else (" [READY]" if pts >= cost else "")))
	var return_cb: Callable = func() -> void: open_policies_modal(return_tab, return_branch, saved_scroll)
	hud._clear_modal("📜 %s (%s)%s" % [pname, branch_name, status_badge], return_cb)

	# Card 1: What It Is
	var desc_txt: String = str(pdef.get("description", ""))
	if desc_txt.is_empty():
		desc_txt = "Permanent empire-wide civic doctrine granting lasting strategic bonuses."
	if not excl_names.is_empty():
		desc_txt += "\n⚠ Mutually Exclusive Ideology: Choosing this permanently locks %s." % ", ".join(excl_names)
	hud._add_modal_card("Policy Overview • %s Branch" % branch_name, desc_txt, Color(0.10, 0.15, 0.24, 0.96), Color(0.32, 0.48, 0.70, 0.90))

	# Card 2: Effects & Live Empire Yield Impact
	var eff_lines: PackedStringArray = PackedStringArray()
	for ab_v: Variant in pdef.get("abilities", []):
		eff_lines.append("• %s" % hud._format_ability_readable(r, str(ab_v)))
	if not is_adopted and not is_excl_locked:
		var live_imp: String = hud._engine.preview_policy_impact(hud._human_nid, policy_id)
		if not live_imp.is_empty():
			eff_lines.append("• Immediate Live Empire Impact: %s" % live_imp)
	if eff_lines.is_empty():
		eff_lines.append("• Grants empire doctrine bonuses")
	hud._add_modal_card(
		"Active Bonuses" if is_adopted else "Effects & Live Empire Impact",
		"\n".join(eff_lines),
		Color(0.09, 0.20, 0.15, 0.96),
		Color(0.30, 0.76, 0.52, 0.94)
	)

	# Card 3: Cost, Prerequisites & Downstream Unlocks
	var cul_yid: String = r.get_yield_id_for_role("expansion", "culture")
	var cul_inc: int = int(hud._engine.get_nation_income(hud._human_nid).get(cul_yid, 0))
	var info_lines: PackedStringArray = PackedStringArray()
	if is_adopted:
		info_lines.append("• ✅ Status: Permanently active across your empire")
	elif is_excl_locked:
		info_lines.append("• ❌ Permanently locked because you adopted %s." % blocked_by_excl)
	else:
		var turns_txt: String = ""
		if pts < cost and cul_inc > 0:
			var t_need: int = int(ceil(float(cost - pts) / float(cul_inc)))
			turns_txt = " (~%d %s at +%d/t)" % [t_need, "Turn" if t_need == 1 else "Turns", cul_inc]
		info_lines.append("• Adoption Cost: %d 🎭 Policy Points (You have %d)%s" % [cost, pts, turns_txt])
	if prereq_lines.is_empty():
		info_lines.append("• Prerequisites: None")
	else:
		info_lines.append("• Prerequisites:")
		for pl: String in prereq_lines:
			info_lines.append("   " + pl)
	if not excl_names.is_empty():
		info_lines.append("• Mutually Exclusive With: %s" % ", ".join(excl_names))

	var unlocks_next: PackedStringArray = PackedStringArray()
	for other_var: Variant in r.policies.keys():
		var other_id: String = str(other_var)
		var odef: Dictionary = r.get_policy(other_id)
		if (odef.get("prerequisites", []) as Array).has(policy_id):
			unlocks_next.append(str(odef.get("name", other_id.capitalize())))
	if not unlocks_next.is_empty():
		info_lines.append("• Unlocks Next: %s" % ", ".join(unlocks_next))
	hud._add_modal_card("Cost & Policy Tree", "\n".join(info_lines), Color(0.11, 0.14, 0.21, 0.96), Color(0.38, 0.48, 0.64, 0.90))

	# Bottom Actions: Adopt / Back / Close
	var btn_row: HFlowContainer = HFlowContainer.new()
	btn_row.add_theme_constant_override("h_separation", 8)
	btn_row.add_theme_constant_override("v_separation", 8)
	var pd_ic_px: int = clampi(int(roundf(20.0 * hud._ui_scale)), 16, 26)

	if not is_adopted:
		var adopt_btn: Button = Button.new()
		adopt_btn.custom_minimum_size = Vector2(210, 50)
		if is_excl_locked:
			IconLibrary.apply_button_icon(adopt_btn, hud._icons.get_icon("btn_close"), pd_ic_px, "Locked by %s" % blocked_by_excl, "✕ Locked by %s" % blocked_by_excl)
			adopt_btn.disabled = true
		elif is_locked:
			IconLibrary.apply_button_icon(adopt_btn, hud._icons.get_icon("ic_lock"), pd_ic_px, "Requires %s" % missing_prereqs[0], "🔒 Requires %s" % missing_prereqs[0])
			adopt_btn.disabled = true
		elif pts < cost:
			IconLibrary.apply_button_icon(adopt_btn, hud._icons.get_icon("culture"), pd_ic_px, "Need %d More Cul" % (cost - pts), "Need %d More🎭" % (cost - pts))
			adopt_btn.disabled = true
		else:
			IconLibrary.apply_button_icon(adopt_btn, hud._icons.get_icon("ic_policies"), pd_ic_px, "Adopt Policy (%d Cul)" % cost, "★ Adopt Policy (%d🎭)" % cost)
			UITheme.style_primary_button(adopt_btn, accent)
			adopt_btn.pressed.connect(func() -> void:
				hud.policy_selected.emit(policy_id)
				open_policies_modal(return_tab)
			)
		btn_row.add_child(adopt_btn)

	var back_btn: Button = Button.new()
	back_btn.text = "← Policy Tree"
	back_btn.custom_minimum_size = Vector2(150, 50)
	back_btn.pressed.connect(return_cb)
	btn_row.add_child(back_btn)

	var close_btn: Button = Button.new()
	close_btn.text = "✕ Close"
	close_btn.custom_minimum_size = Vector2(104, 50)
	close_btn.pressed.connect(hud.close_modal)
	btn_row.add_child(close_btn)

	hud.modal_list.add_child(btn_row)
	hud._configure_modal_layout(true, 740.0)
	hud.modal_backdrop.visible = true


func _populate_policy_inline_inspector(panel: PanelContainer, policy_id: String, branch_filter: String) -> void:
	if panel == null or hud._engine == null or hud._engine.state == null:
		return
	for ch: Node in panel.get_children():
		panel.remove_child(ch)
		ch.queue_free()

	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	if not r.policies.has(policy_id):
		return
	var pdef: Dictionary = r.get_policy(policy_id)
	var nation: Dictionary = st.nations[hud._human_nid] as Dictionary
	var adopted: Array = nation.get("active_policies", []) as Array
	var pts: int = int(nation.get("policy_points", 0))
	var cost: int = CommandProcessor.get_scaled_cost(st, int(pdef.get("cost", 20)))
	var state_info: Dictionary = PolicyTreeCanvas._classify_policy_state(r, policy_id, pdef, adopted, pts, cost)
	var state_str: String = str(state_info["state"])
	var sc: float = hud._ui_scale
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var ic_px: int = clampi(int(roundf(18.0 * sc)), 14, 24)

	var root_hb: HBoxContainer = HBoxContainer.new()
	root_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_hb.add_theme_constant_override("separation", int(roundf(10.0 * sc)))

	var left_vb: VBoxContainer = VBoxContainer.new()
	left_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vb.add_theme_constant_override("separation", int(roundf(4.0 * sc)))

	var hdr_hb: HBoxContainer = HBoxContainer.new()
	hdr_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_hb.add_theme_constant_override("separation", 6)
	var branch_name: String = str(pdef.get("branch", "Civic"))
	var br_ic_map: Dictionary = {"Civic": "ic_city", "Commerce": "gold", "Military": "attack", "Ideology": "ic_dilemma"}
	var br_tex: Texture2D = hud._icons.get_icon(str(br_ic_map.get(branch_name, "ic_policies")))
	if br_tex != null:
		hdr_hb.add_child(IconLibrary.make_icon_rect(br_tex, ic_px))

	var hdr_lbl: Label = Label.new()
	hdr_lbl.name = "PolicyInlineHeader"
	hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_lbl.clip_text = true
	hdr_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var st_tag: String = "Adopted" if state_str == "adopted" else ("Ready! %d Cul" % cost if state_str == "affordable" else ("Locked by %s" % str(state_info.get("blocked_by", "Fork")) if state_str == "exclusive_locked" else "%d Cul (%d/%d)" % [cost, pts, cost]))
	hdr_lbl.text = "%s (%s) — %s" % [str(pdef.get("name", policy_id.capitalize())), branch_name, st_tag]
	hdr_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(17.5 * sc)), 14, 26))
	hdr_lbl.add_theme_color_override("font_color", Color(0.99, 0.96, 0.84))
	hdr_hb.add_child(hdr_lbl)
	left_vb.add_child(hdr_hb)

	var detail_parts: PackedStringArray = PackedStringArray()
	for b_item: Dictionary in PolicyTreeCanvas.collect_policy_bonuses(r, policy_id):
		detail_parts.append(str(b_item.get("label", "")))
	var excl_names: PackedStringArray = PackedStringArray()
	for ev: Variant in pdef.get("mutually_exclusive", []):
		var eid: String = str(ev)
		if r.policies.has(eid):
			excl_names.append(str(r.get_policy(eid).get("name", eid.capitalize())))
	if not excl_names.is_empty():
		detail_parts.append("Locks out: " + ", ".join(excl_names))
	var prereq_names: PackedStringArray = PackedStringArray()
	for pv: Variant in pdef.get("prerequisites", []):
		var prid: String = str(pv)
		if r.policies.has(prid) and not adopted.has(prid):
			prereq_names.append(str(r.get_policy(prid).get("name", prid.capitalize())))
	if not prereq_names.is_empty():
		detail_parts.append("Requires: " + ", ".join(prereq_names))

	var body_lbl: Label = Label.new()
	body_lbl.name = "PolicyInlineBonuses"
	body_lbl.clip_text = true
	body_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body_lbl.text = "  •  ".join(detail_parts)
	body_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * sc)), 12, 22))
	body_lbl.add_theme_color_override("font_color", Color(0.90, 0.88, 0.82) if excl_names.is_empty() else Color(1.0, 0.86, 0.84))
	left_vb.add_child(body_lbl)
	root_hb.add_child(left_vb)

	var act_hb: HBoxContainer = HBoxContainer.new()
	act_hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	act_hb.add_theme_constant_override("separation", int(roundf(8.0 * sc)))

	var adopt_btn: Button = Button.new()
	adopt_btn.name = "PolicyInlineAdoptBtn"
	adopt_btn.custom_minimum_size = Vector2(roundf(132.0 * sc), roundf(44.0 * sc))
	adopt_btn.add_theme_font_size_override("font_size", clampi(int(roundf(15.5 * sc)), 13, 23))
	if state_str == "adopted":
		IconLibrary.apply_button_icon(adopt_btn, hud._icons.get_icon("ic_check"), ic_px, "Adopted", "✅ Adopted")
		adopt_btn.disabled = true
	elif state_str == "exclusive_locked":
		IconLibrary.apply_button_icon(adopt_btn, hud._icons.get_icon("btn_close"), ic_px, "Locked", "✕ Locked")
		adopt_btn.disabled = true
	elif state_str == "affordable":
		IconLibrary.apply_button_icon(adopt_btn, hud._icons.get_icon("ic_policies"), ic_px, "Adopt", "📜 Adopt")
		UITheme.style_primary_button(adopt_btn, accent)
		var pid_act: String = policy_id
		adopt_btn.pressed.connect(func() -> void:
			hud.policy_selected.emit(pid_act)
			open_policies_modal("tree", branch_filter)
		)
	else:
		IconLibrary.apply_button_icon(adopt_btn, hud._icons.get_icon("ic_lock"), ic_px, "%d Cul" % cost, "🔒 %d🎭" % cost)
		adopt_btn.disabled = true
	act_hb.add_child(adopt_btn)

	var det_btn: Button = Button.new()
	det_btn.name = "PolicyInlineDetailsBtn"
	IconLibrary.apply_button_icon(det_btn, hud._icons.get_icon("btn_inspect"), ic_px, "Details", "ℹ Details")
	det_btn.custom_minimum_size = Vector2(roundf(110.0 * sc), roundf(44.0 * sc))
	det_btn.add_theme_font_size_override("font_size", clampi(int(roundf(15.5 * sc)), 13, 23))
	var pid_det: String = policy_id
	det_btn.pressed.connect(func() -> void: open_policy_detail_modal(pid_det, "tree", branch_filter))
	act_hb.add_child(det_btn)

	root_hb.add_child(act_hb)
	panel.add_child(root_hb)

