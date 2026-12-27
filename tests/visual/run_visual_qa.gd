extends SceneTree
## Q3 Automated Visual Regression QA Runner (xvfb-run / GPU).
## Renders every critical Modciv screen at the active window resolution (1280x580, 1280x720),
## saves PNG snapshots, and programmatically asserts:
##  - 0 off-screen modals or floating cards
##  - 0 clipped Guided Tutorial coach cards & 0 spotlight/card overlaps
##  - 0 visible scrollbars inside compact panels (TopBar, ContextDrawer, Inline Inspectors,
##    PromotionDialog, CombatVersusCard, GuidedCoachCard)

var _out_dir: String = ""
var _tag: String = ""
var _failures: Array[String] = []
var _checks: int = 0


func _init() -> void:
	call_deferred("_run")


func _wait_frames(n: int = 4) -> void:
	for _i: int in range(n):
		await process_frame


func _assert_true(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		print("  [VISUAL FAIL] ", msg)
	else:
		print("  [VISUAL PASS] ", msg)


func _viewport_rect() -> Rect2:
	var vr: Rect2 = root.get_visible_rect()
	if vr.size.x < 100.0 or vr.size.y < 100.0:
		vr = Rect2(Vector2.ZERO, Vector2(1280.0, 720.0))
	return vr


func _check_within_viewport(ctrl: Control, label: String, tol: float = 3.0) -> void:
	if ctrl == null or not ctrl.is_visible_in_tree():
		_assert_true(false, "%s: control null or not visible" % label)
		return
	var vp: Rect2 = _viewport_rect()
	var gr: Rect2 = ctrl.get_global_rect()
	var ok: bool = (
		gr.size.x >= 40.0
		and gr.size.y >= 24.0
		and gr.position.x >= -tol
		and gr.position.y >= -tol
		and gr.end.x <= vp.end.x + tol
		and gr.end.y <= vp.end.y + tol
	)
	_assert_true(ok, "%s inside viewport %s (rect=%s)" % [label, str(vp.size), str(gr)])


func _check_no_visible_scrollbars(node: Node, label: String) -> void:
	if node == null:
		return
	var visible_bars: Array[String] = []
	for sc_n: Node in node.find_children("*", "ScrollContainer", true, false):
		var sc: ScrollContainer = sc_n as ScrollContainer
		if sc == null or not sc.is_visible_in_tree():
			continue
		var vb: VScrollBar = sc.get_v_scroll_bar()
		var hb: HScrollBar = sc.get_h_scroll_bar()
		if vb != null and vb.visible and vb.size.x > 1.0 and vb.max_value > vb.page + 2.0:
			visible_bars.append("%s.vbar(max=%.0f>page=%.0f)" % [sc.name, vb.max_value, vb.page])
		if hb != null and hb.visible and hb.size.y > 1.0 and hb.max_value > hb.page + 2.0:
			visible_bars.append("%s.hbar(max=%.0f>page=%.0f)" % [sc.name, hb.max_value, hb.page])
	_assert_true(visible_bars.is_empty(), "%s has 0 visible scrollbars (found=%s)" % [label, str(visible_bars)])


func _check_tree_cards_zero_overflow(node_buttons: Dictionary, label: String) -> void:
	var overflows: Array[String] = []
	for key_v: Variant in node_buttons.keys():
		var kid: String = str(key_v)
		var btn: Button = node_buttons[key_v] as Button
		if btn == null or not btn.visible:
			continue
		var br: Rect2 = btn.get_global_rect()
		# Keep a 6px visual guard inside the outer drop shadow of the 9-patch vellum card
		var safe_r: Rect2 = br.grow(-4.0)
		for child_n: Node in btn.find_children("*", "PanelContainer", true, false):
			var pc: PanelContainer = child_n as PanelContainer
			if pc == null or not pc.visible:
				continue
			var pr: Rect2 = pc.get_global_rect()
			if pr.position.x < safe_r.position.x - 1.5 or pr.end.x > safe_r.end.x + 1.5 or pr.position.y < safe_r.position.y - 1.5 or pr.end.y > safe_r.end.y + 1.5:
				overflows.append("%s:pill(end=%.0f,%.0f>safe=%.0f,%.0f)" % [kid, pr.end.x, pr.end.y, safe_r.end.x, safe_r.end.y])
				break
		for lbl_n: Node in btn.find_children("*", "Label", true, false):
			var lb: Label = lbl_n as Label
			if lb == null or not lb.visible:
				continue
			var lr: Rect2 = lb.get_global_rect()
			if lr.end.x > safe_r.end.x + 1.5 or lr.end.y > safe_r.end.y + 1.5:
				overflows.append("%s:lbl(%s end=%.0f,%.0f>safe=%.0f,%.0f)" % [kid, lb.text.substr(0, 12), lr.end.x, lr.end.y, safe_r.end.x, safe_r.end.y])
				break
	_assert_true(overflows.is_empty(), "%s all %d vellum cards zero-overflow (overflows=%s)" % [label, node_buttons.size(), str(overflows)])


func _check_square_plaque_buttons(buttons: Array[Button], label: String) -> void:
	var issues: Array[String] = []
	var checked: int = 0
	for btn: Button in buttons:
		if btn == null or not btn.is_visible_in_tree():
			continue
		checked += 1
		var br: Rect2 = btn.get_global_rect()
		if absf(br.size.x - br.size.y) > 4.0:
			issues.append("%s:non_sq(%.0fx%.0f)" % [btn.text, br.size.x, br.size.y])
		var face: Control = btn.get_node_or_null("PlaqueFace") as Control
		if face == null:
			issues.append("%s:missing_PlaqueFace" % btn.text)
			continue
		if btn.get_theme_color("font_color").a > 0.01:
			issues.append("%s:native_font_not_hidden" % btn.text)
		var picon: TextureRect = face.get_node_or_null("IconBay/PlaqueIcon") as TextureRect
		var plbl: Label = face.get_node_or_null("PlaqueLabel") as Label
		var bar_y: float = br.position.y + br.size.y * 0.725
		if picon != null and picon.visible and picon.texture != null:
			var ir: Rect2 = picon.get_global_rect()
			if ir.position.x < br.position.x + 2.0 or ir.end.x > br.end.x - 2.0 or ir.position.y < br.position.y + 2.0 or ir.end.y > bar_y + 2.0:
				issues.append("%s:icon_out_of_bay(%.0f..%.0f vs bar=%.0f)" % [btn.text, ir.position.y, ir.end.y, bar_y])
		if plbl != null and plbl.visible and not plbl.text.is_empty():
			var lr: Rect2 = plbl.get_global_rect()
			if lr.position.x < br.position.x + 1.0 or lr.end.x > br.end.x - 1.0 or lr.position.y < bar_y - 2.0 or lr.end.y > br.end.y + 1.0:
				issues.append("%s:lbl_out_of_bay(%.0f..%.0f vs %.0f..%.0f)" % [plbl.text, lr.position.y, lr.end.y, bar_y, br.end.y])
			var fnt: Font = plbl.get_theme_font("font")
			if fnt == null:
				fnt = ThemeDB.fallback_font
			var fs: int = plbl.get_theme_font_size("font_size")
			var tw: float = fnt.get_string_size(plbl.text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
			if tw > lr.size.x + 2.0:
				issues.append("%s:text_overflow(tw=%.1f>lw=%.1f@%dpx)" % [plbl.text, tw, lr.size.x, fs])
	_assert_true(checked > 0 and issues.is_empty(), "%s all %d square plaques crisp & zero-overflow (issues=%s)" % [label, checked, str(issues)])


func _capture(name_slug: String) -> void:
	await _wait_frames(5)
	var tex: Texture2D = root.get_texture()
	if tex == null:
		return
	var img: Image = tex.get_image()
	if img == null:
		return
	var path: String = _out_dir.path_join("%s_%s.png" % [_tag, name_slug])
	img.save_png(path)


func _run() -> void:
	await _wait_frames(3)
	var env_dir: String = OS.get_environment("MODCIV_VISUAL_QA_DIR")
	_out_dir = env_dir if not env_dir.is_empty() else ProjectSettings.globalize_path("user://visual_qa")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var vp: Rect2 = _viewport_rect()
	_tag = "%dx%d" % [int(root.size.x), int(root.size.y)]
	print("=== Modciv Visual QA (win=%s logical=%s) -> %s ===" % [_tag, str(vp.size), _out_dir])

	# Optional negative self-test verifying that an off-screen panel triggers a failure
	if OS.get_environment("MODCIV_VISUAL_QA_SELF_TEST") == "1":
		var broken: PanelContainer = PanelContainer.new()
		broken.position = Vector2(vp.size.x + 200.0, 20.0)
		broken.size = Vector2(300.0, 120.0)
		root.add_child(broken)
		await _wait_frames(2)
		_check_within_viewport(broken, "self_test_offscreen_panel")
		broken.queue_free()
		quit(1 if not _failures.is_empty() else 0)
		return

	# 1. Main Menu + Event Chronicle Gallery + Match Setup
	var app_st_mm: Node = root.get_node("AppState")
	var prev_chron_qa: Dictionary = (app_st_mm.call("get_event_chronicle") as Dictionary).duplicate(true)
	var qa_chron_path: String = "user://visual_qa_chronicle_tmp.json"
	app_st_mm.set("event_chronicle", {})
	app_st_mm.call("record_event_chronicle_entry", {
		"event_id": "we_mythic_seventh_bell",
		"title": "The Seventh Bell",
		"mysterious_title": "A Tolling From Beneath the Waves",
		"rarity": "mythic",
		"actor_id": "actor_oracle",
		"actor_name": "Sibyl Kassandra",
		"actor_role": "Star-Reader",
		"nation_id": "aurelia",
		"nation_name": "Aurelian Republic",
		"nation_color": "#facc15",
		"leader_name": "Consul Valen",
		"leader_title": "First Consul of the Senate",
		"capital_name": "Aurelia",
		"turn": 34,
		"era_name": "Medieval Era",
		"map_type": "continents",
		"difficulty_preset": "adaptive",
		"ai_count": 3,
		"choice_label": "Sound the Harbor Beacons",
		"choice_tone": "mystic",
		"chronicle_verb": "answered the deep sea toll with steadfast courage",
		"effect_summary": "+40 Culture, +6T Golden Age",
	}, qa_chron_path)

	var mm_scene: PackedScene = load("res://src/ui/main_menu.tscn") as PackedScene
	var mm: Control = mm_scene.instantiate() as Control
	root.add_child(mm)
	await _wait_frames(5)
	var mm_card: Control = mm.get_node_or_null("%Card") as Control
	if mm_card != null:
		_check_within_viewport(mm_card, "main_menu_card")
	await _capture("01_main_menu")

	# 1b. Event Chronicle Gallery (Locked mysterious names + Unlocked card) & Full-Screen Cinematic Chronicle
	if mm.has_method("open_event_gallery_modal"):
		mm.call("open_event_gallery_modal", "all")
		await _wait_frames(5)
		var mm_modal: Control = mm.get_node_or_null("%MenuModalPanel") as Control
		if mm_modal != null:
			_check_within_viewport(mm_modal, "main_menu_event_gallery")
		await _capture("01b_event_gallery")
		mm.call("open_chronicle_cinematic_modal", "we_mythic_seventh_bell")
		await _wait_frames(5)
		if mm_modal != null:
			_check_within_viewport(mm_modal, "main_menu_chronicle_cinematic")
		await _capture("01c_chronicle_cinematic")
		if mm.has_method("open_hall_of_fame_modal"):
			mm.call("open_hall_of_fame_modal")
			await _wait_frames(5)
			if mm_modal != null:
				_check_within_viewport(mm_modal, "main_menu_hall_of_fame")
			await _capture("01d_hall_of_fame")
		mm.call("close_modal")
		await _wait_frames(3)

	app_st_mm.set("event_chronicle", prev_chron_qa)
	if FileAccess.file_exists(qa_chron_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(qa_chron_path))

	if mm.has_method("_show_setup_view"):
		mm.call("_show_setup_view")
		await _wait_frames(5)
		for stab: String in ["empire", "world", "rules", "scenarios"]:
			mm.call("select_setup_tab", stab)
			await _wait_frames(4)
			var play_b: Control = mm.get_node_or_null("%PlayButton") as Control
			if mm_card != null:
				_check_within_viewport(mm_card, "match_setup_%s_card" % stab)
			if play_b != null:
				_check_within_viewport(play_b, "match_setup_%s_start_btn" % stab)
			_check_no_visible_scrollbars(mm, "match_setup_%s_no_scroll" % stab)
			await _capture("02_match_setup_" + stab)
	root.remove_child(mm)
	mm.queue_free()
	await _wait_frames(2)

	# 1c. Mods Manager & Custom Civ Studio (Cartographer palette + modal fit check)
	var mods_scene: PackedScene = load("res://src/ui/mods_screen.tscn") as PackedScene
	var ms: Control = mods_scene.instantiate() as Control
	root.add_child(ms)
	await _wait_frames(4)
	if ms.has_method("open_custom_civ_studio_modal"):
		ms.call("open_custom_civ_studio_modal")
		await _wait_frames(5)
		var diag_p: Control = ms.get_node_or_null("%DiagPanel") as Control
		if diag_p != null:
			_check_within_viewport(diag_p, "mods_custom_civ_studio")
			_check_no_visible_scrollbars(diag_p, "mods_custom_civ_studio")
		await _capture("02b_custom_civ_studio")
		var db: Control = ms.get_node_or_null("%DiagBackdrop") as Control
		if db != null:
			db.visible = false
	if ms.has_method("_show_loading"):
		ms.call("_show_loading", "IMPORTING MOD", "Step 2/4 — Extracting & validating mod archive", 45.0)
		await _wait_frames(4)
		var lp: Control = ms.find_child("ModLoadingPanel", true, false) as Control
		if lp != null:
			_check_within_viewport(lp, "mods_loading_overlay")
			_check_no_visible_scrollbars(lp, "mods_loading_overlay")
		await _capture("02c_mods_loading_overlay")
		ms.call("_hide_loading")
	root.remove_child(ms)
	ms.queue_free()
	await _wait_frames(2)

	# 2. Live Match + HUD + All Modals + Guided Tutorial
	var app_st: Node = root.get_node("AppState")
	app_st.call("start_guided_tutorial_game")
	var gs_scene: PackedScene = load("res://src/ui/game_scene.tscn") as PackedScene
	var gs: Node2D = gs_scene.instantiate() as Node2D
	root.add_child(gs)
	await _wait_frames(6)

	var hud: GameHUD = gs.get_node("%GameHUD") as GameHUD
	var gt: GuidedTutorial = hud.get_guided_tutorial()

	# 2a. Verify ALL Guided Tutorial Coach Cards (0 clipped, 0 off-screen, 0 spotlight overlap)
	var clipped: Array[String] = []
	var overlapped: Array[String] = []
	var offscreen: Array[String] = []
	var step_idx_map: Dictionary = {}
	for i: int in range(gt.get_step_count()):
		gt.go_to_step(i)
		await _wait_frames(2)
		var sid: String = str(gt.get_current_step().get("id", ""))
		step_idx_map[sid] = i
		var sr: Rect2 = gt.get_spotlight_rect()
		var cr: Rect2 = gt.get_coach_card_rect()
		var margin_node: Control = gt.get("_card_margin") as Control
		var need_h: float = margin_node.get_combined_minimum_size().y if margin_node != null else 0.0
		if need_h > cr.size.y + 1.5:
			clipped.append("%d:%s(need=%.0f>card=%.0f)" % [i, sid, need_h, cr.size.y])
		if cr.intersects(sr.grow(-2.0)):
			overlapped.append("%d:%s" % [i, sid])
		if cr.position.x < -2.0 or cr.position.y < -2.0 or cr.end.x > vp.end.x + 2.0 or cr.end.y > vp.end.y + 2.0:
			offscreen.append("%d:%s(%s)" % [i, sid, str(cr)])
	_assert_true(clipped.is_empty(), "guided_tutorial_%d_steps_unclipped (clipped=%s)" % [gt.get_step_count(), str(clipped)])
	_assert_true(overlapped.is_empty(), "guided_tutorial_no_spotlight_overlap (overlapped=%s)" % str(overlapped))
	_assert_true(offscreen.is_empty(), "guided_tutorial_on_screen (offscreen=%s)" % str(offscreen))
	gt.go_to_step(int(step_idx_map.get("welcome", 0)))
	await _capture("03_guided_welcome")
	gt.stop(false)
	await _wait_frames(3)

	# 2b. Gameplay HUD (Top Bar + Unit Context Drawer + City Context Drawer)
	_check_within_viewport(hud.top_left_panel, "hud_top_left_panel")
	_check_within_viewport(hud.top_right_panel, "hud_top_right_panel")
	_check_no_visible_scrollbars(hud.top_bar, "hud_top_bar")
	var st: GameState = hud._engine.state
	var hid: String = hud._human_nid
	var my_units: Array[Dictionary] = st.get_nation_units(hid)
	var my_cities: Array[Dictionary] = st.get_nation_cities(hid)
	if my_cities.is_empty():
		for u_s: Dictionary in my_units:
			if AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(st, hud._engine.ruleset, u_s), "can_found_city"):
				hud._engine.dispatch({"type": "found_city", "unit_id": str(u_s["id"])})
				break
		my_units = st.get_nation_units(hid)
		my_cities = st.get_nation_cities(hid)
		var mv_qa: HexMapView = gs.get_node("%HexMapView") as HexMapView
		if mv_qa != null:
			mv_qa.sync_state(st, hid)
		hud.refresh_top_bar()
	if not my_units.is_empty():
		var u0: Dictionary = my_units[0]
		var u0_cell: Vector2i = Vector2i(int(u0["x"]), int(u0["y"]))
		gs.call("_select_cell_and_unit", u0_cell, str(u0["id"]))
		hud.show_tile_context(u0_cell, u0, {})
		await _wait_frames(4)
		_check_within_viewport(hud.context_drawer, "hud_unit_context_drawer")
		_check_no_visible_scrollbars(hud.context_drawer, "hud_unit_context_drawer")
		var u_plaques: Array[Button] = [hud.primary_fab, hud._lens_button]
		for u_ch: Node in hud.drawer_actions.get_children():
			if u_ch is Button:
				u_plaques.append(u_ch as Button)
		_check_square_plaque_buttons(u_plaques, "hud_unit_square_plaques")
		await _capture("04_hud_unit_drawer")
	if not my_cities.is_empty():
		var c0: Dictionary = my_cities[0]
		var c0_cell: Vector2i = Vector2i(int(c0["x"]), int(c0["y"]))
		gs.call("_select_cell_and_unit", c0_cell, "")
		hud.show_tile_context(c0_cell, {}, c0)
		await _wait_frames(4)
		_check_within_viewport(hud.context_drawer, "hud_city_context_drawer")
		_check_no_visible_scrollbars(hud.context_drawer, "hud_city_context_drawer")
		var c_plaques: Array[Button] = []
		for c_ch: Node in hud.drawer_actions.get_children():
			if c_ch is Button:
				c_plaques.append(c_ch as Button)
		_check_square_plaque_buttons(c_plaques, "hud_city_square_plaques")
		await _capture("05_hud_city_drawer")

	# 2c. Tech Tree (Sample P4 Imperial Folio: 1.0x, 0.55x Fit/Compact, 1.45x Detailed) + Inline Inspector + Eureka Boost + Tech Detail
	var h_nat_qa: Dictionary = st.nations[hid] as Dictionary
	h_nat_qa["boosted_techs"] = ["bronze_working"]
	h_nat_qa["current_tech_id"] = "pottery"
	h_nat_qa["science_progress"] = 14
	hud.open_tech_modal("tree")
	await _wait_frames(5)
	_check_within_viewport(hud.modal_panel, "tech_tree_modal")
	var ttc: TechTreeCanvas = null
	var tzv: ZoomableTreeView = hud.modal_list.find_child("TechZoomableTreeView", true, false) as ZoomableTreeView
	for n: Node in hud.modal_list.find_children("*", "TechTreeCanvas", true, false):
		ttc = n as TechTreeCanvas
		break
	if ttc != null and ttc._node_buttons.has("bronze_working"):
		(ttc._node_buttons["bronze_working"] as Button).pressed.emit()
		await _wait_frames(4)
	var tech_insp: Control = hud.modal_list.find_child("TechInlineInspector", true, false) as Control
	if tech_insp != null:
		_check_within_viewport(tech_insp, "tech_inline_inspector")
		_check_no_visible_scrollbars(tech_insp, "tech_inline_inspector")
	if ttc != null:
		_check_tree_cards_zero_overflow(ttc._node_buttons, "tech_tree_100")
	await _capture("06_tech_tree_100")
	if tzv != null:
		tzv.set_zoom(0.55)
		await _wait_frames(4)
		_check_within_viewport(hud.modal_panel, "tech_tree_zoom_55")
		if ttc != null:
			_check_tree_cards_zero_overflow(ttc._node_buttons, "tech_tree_055")
		await _capture("06b_tech_tree_055")
		tzv.set_zoom(1.45)
		await _wait_frames(4)
		_check_within_viewport(hud.modal_panel, "tech_tree_zoom_145")
		if ttc != null:
			_check_tree_cards_zero_overflow(ttc._node_buttons, "tech_tree_145")
		await _capture("06c_tech_tree_145")
		tzv.reset_zoom_100()
		await _wait_frames(3)

	hud.open_tech_detail_modal("bronze_working", "tree")
	await _wait_frames(5)
	_check_within_viewport(hud.modal_panel, "tech_detail_modal")
	await _capture("07_tech_detail")

	# 2d. Policy Tree (Sample P4 Imperial Folio + Crimson Wax Seals + PolicyInlineInspector)
	h_nat_qa["policy_points"] = 40
	hud.open_policies_modal("tree")
	await _wait_frames(5)
	_check_within_viewport(hud.modal_panel, "policy_tree_modal")
	var ptc_qa: PolicyTreeCanvas = null
	for n_p: Node in hud.modal_list.find_children("*", "PolicyTreeCanvas", true, false):
		ptc_qa = n_p as PolicyTreeCanvas
		break
	if ptc_qa != null:
		_check_tree_cards_zero_overflow(ptc_qa._node_buttons, "policy_tree_fit")
	var pol_insp: Control = hud.modal_list.find_child("PolicyInlineInspector", true, false) as Control
	if pol_insp != null:
		_check_within_viewport(pol_insp, "policy_inline_inspector")
		_check_no_visible_scrollbars(pol_insp, "policy_inline_inspector")
	await _capture("08_policy_tree")

	# 2e. Manage City Half-Sheet (with Gold Active, Verdigris-Teal Queued x2 unit & Building, and Live Queue Toast ABOVE Manage City!)
	if not my_cities.is_empty():
		var mc_id: String = str(my_cities[0]["id"])
		var h_techs_mc: Array = (st.nations[hid] as Dictionary).get("unlocked_techs", []) as Array
		if not h_techs_mc.has("pottery"):
			h_techs_mc.append("pottery")
		hud._engine.dispatch({"type": "set_city_production", "city_id": mc_id, "item_type": "building", "item_id": "monument"})
		hud._engine.dispatch({"type": "queue_city_production", "city_id": mc_id, "item_type": "building", "item_id": "granary"})
		hud._engine.dispatch({"type": "queue_city_production", "city_id": mc_id, "item_type": "unit", "item_id": "warrior"})
		hud._engine.dispatch({"type": "queue_city_production", "city_id": mc_id, "item_type": "unit", "item_id": "warrior"})
		hud.open_city_production_modal(mc_id, "all")
		hud.show_toast("Queued: Warrior (x2 in queue)", 5.0)
		await _wait_frames(5)
		_check_within_viewport(hud.modal_panel, "manage_city_half_sheet")
		_assert_true(hud.toast_label.visible and hud.toast_label.z_index >= 100 and hud.toast_label.get_index() > hud.modal_backdrop.get_index(), "manage_city_queue_toast_above_modal")
		await _capture("09_manage_city_half_sheet")
		hud.toast_label.visible = false
		hud.close_modal()
		await _wait_frames(3)

	# 2e2. Map Lenses Popover (0 scrollbars) + Resources Lens live map view
	hud.toggle_lens_popover()
	await _wait_frames(4)
	if hud._lens_popover != null:
		_check_within_viewport(hud._lens_popover, "map_lens_popover")
		_check_no_visible_scrollbars(hud._lens_popover, "map_lens_popover")
	await _capture("09b_map_lens_popover")
	hud.set_active_lens("resources")
	await _wait_frames(4)
	await _capture("09c_map_lens_resources")
	hud.set_active_lens("stability")
	await _wait_frames(4)
	await _capture("09d_map_lens_stability")
	hud.set_active_lens("normal")
	hud.toast_label.visible = false
	await _wait_frames(2)

	# 2f. World Hub / Diplomacy (mark first rival met so Relation Meter & Treaties render)
	for rnid_v: String in st.nation_order:
		if rnid_v != hid:
			st.mark_met(hid, rnid_v)
			break
	hud.open_world_hub_modal("diplomacy")
	await _wait_frames(5)
	_check_within_viewport(hud.modal_panel, "diplomacy_modal")
	await _capture("10_diplomacy")

	# 2f2. World Hub / City-States (mark up to 2 City-States met, first as Suzerain, keep rest hidden)
	var cs_marked: int = 0
	for cs_v: Variant in st.city_states.values():
		var cs_d: Dictionary = cs_v as Dictionary
		if bool(cs_d.get("annexed", false)):
			continue
		var mb: Array = cs_d.get("met_by", []) as Array
		if not mb.has(hid):
			mb.append(hid)
		cs_d["met_by"] = mb
		if cs_marked == 0:
			(cs_d["influence"] as Dictionary)[hid] = 75
			cs_d["suzerain_id"] = hid
		else:
			(cs_d["influence"] as Dictionary)[hid] = 35
		cs_marked += 1
		if cs_marked >= 2:
			break
	hud.open_world_hub_modal("city_states")
	await _wait_frames(5)
	_check_within_viewport(hud.modal_panel, "city_states_modal")
	await _capture("10b_city_states")

	# 2g. Promotion Dialog (compact, 0 scrollbars, showing Tier I / II / III capstone badges)
	var promo_unit_id: String = ""
	for u: Dictionary in my_units:
		var udef: Dictionary = hud._engine.ruleset.get_unit(str(u["type_id"]))
		if int(udef.get("strength", 0)) > 0 or int(udef.get("combat_strength", 0)) > 0 or int(udef.get("attack", 0)) > 0:
			u["xp"] = 120
			u["level"] = 3
			u["promotions"] = ["shock", "shock_2", "drill"]
			promo_unit_id = str(u["id"])
			break
	if not promo_unit_id.is_empty():
		hud.open_promotion_modal(promo_unit_id)
		await _wait_frames(6)
		_check_within_viewport(hud.modal_panel, "promotion_modal")
		_check_no_visible_scrollbars(hud.modal_panel, "promotion_modal")
		await _capture("11_promotion")

	# 2g2. Narrative Era Dilemma Modal (compact, 0 scrollbars, exact mechanical outcome previews)
	st.dilemma_state[hid] = {"last_turn": -999, "seen": [], "pending": "classical_dawn"}
	hud.open_dilemma_modal()
	await _wait_frames(6)
	_check_within_viewport(hud.modal_panel, "dilemma_modal")
	_check_no_visible_scrollbars(hud.modal_panel, "dilemma_modal")
	await _capture("11b_dilemma")

	# 2g3. v0.3.5 Royal Council AI Surrender Offer Modal (compact, 0 scrollbars)
	var surr_from: String = ""
	for rn_s: String in st.nation_order:
		if rn_s != hid and not st.is_raider_nation(rn_s):
			surr_from = rn_s
			break
	if not surr_from.is_empty():
		st.pending_surrender_offer = {
			"from_nation_id": surr_from,
			"to_nation_id": hid,
			"turn": st.turn,
			"gold_tribute": 95,
			"cede_city_id": "",
			"cede_city_name": "",
			"offer_vassal": true,
		}
		hud.open_surrender_offer_modal()
		await _wait_frames(6)
		_check_within_viewport(hud.modal_panel, "surrender_offer_modal")
		_check_no_visible_scrollbars(hud.modal_panel, "surrender_offer_modal")
		await _capture("11c_surrender_offer")
		st.pending_surrender_offer = {}

	# 2g4. v0.3.5 Tech-Gated Governor Personality Picker (6 Personalities) & Auto-Improve Worker P1/P2/P3 Modal (both 0 scrollbars!)
	if not my_cities.is_empty():
		var c0_v35: Dictionary = my_cities[0]
		var c0_cid: String = str(c0_v35["id"])
		var c0_pos: Vector2i = Vector2i(int(c0_v35["x"]), int(c0_v35["y"]))
		(st.nations[hid] as Dictionary)["unlocked_techs"] = ["agriculture", "pottery", "writing", "mining", "masonry"]
		hud.open_governor_picker_modal(c0_cid)
		await _wait_frames(6)
		_check_within_viewport(hud.modal_panel, "governor_picker_modal")
		_check_no_visible_scrollbars(hud.modal_panel, "governor_picker_modal")
		await _capture("11d_governor_picker")

		var qa_wrk: Dictionary = CommandProcessor.spawn_unit_instance(st, hud._engine.ruleset, hid, "worker", c0_pos)
		hud.open_auto_improve_modal(str(qa_wrk["id"]))
		await _wait_frames(6)
		_check_within_viewport(hud.modal_panel, "auto_improve_modal")
		_check_no_visible_scrollbars(hud.modal_panel, "auto_improve_modal")
		await _capture("11e_auto_improve")

		# 2g5. v0.3.6 Mythic Hero Arrival Event (E4 Full-Screen BEFORE Hero Spawns!) + Hero Over City Z-Index + Pop-4 City-State Dedicated Sprite!
		hud.close_modal()
		await _wait_frames(2)
		st.dilemma_state[hid] = {"last_turn": -99, "seen": [], "pending": ""}
		st.turn = 22
		(st.nations[hid] as Dictionary)["hero_momentum"] = 35
		var qa_h_evs: Array[Dictionary] = []
		WorldSystems.try_spawn_random_hero(st, hud._engine.ruleset, hid, qa_h_evs, true, false)
		hud.open_dilemma_modal()
		await _wait_frames(6)
		_check_within_viewport(hud.modal_panel, "hero_arrival_e4_modal")
		_check_no_visible_scrollbars(hud.modal_panel, "hero_arrival_e4_modal")
		await _capture("11f_hero_arrival_event")
		hud.close_modal()
		await _wait_frames(2)

		var qa_nbs: Array[Vector2i] = HexMath.get_neighbors(c0_pos, st.map_width, st.map_height, st.wrap_x)
		if qa_nbs.size() >= 3:
			var nw_cell: Vector2i = qa_nbs[0]
			var cs_cell_qa: Vector2i = qa_nbs[2]
			st.get_tile(nw_cell)["terrain"] = "hills"
			st.get_tile(nw_cell)["natural_wonder"] = "nw_mount_solis"
			st.natural_wonders["nw_mount_solis"] = {"def_id": "nw_mount_solis", "x": nw_cell.x, "y": nw_cell.y, "discovered_by": [hid]}
			# Place an explored Pop-4 Carthago City-State right next to capital so dedicated pop-wise CS sprite is captured!
			st.get_tile(cs_cell_qa)["terrain"] = "grassland"
			st.get_tile(cs_cell_qa)["feature"] = ""
			st.get_tile(cs_cell_qa)["owner_nation_id"] = ""
			st.city_states["cs_carthago"] = {
				"id": "cs_carthago",
				"def_id": "carthago",
				"name": "Carthago",
				"cs_type": "mercantile",
				"emblem": "⚓",
				"color": "#eab308",
				"x": cs_cell_qa.x,
				"y": cs_cell_qa.y,
				"population": 4,
				"growth_progress": 0,
				"met_by": [hid],
				"influence": {hid: 45},
				"suzerain_id": "",
				"annexed": false,
			}
			# Spawn Great Hero DIRECTLY on capital hex to verify Hero renders strictly ABOVE city & city banner!
			var qa_hero: Dictionary = WorldSystems.spawn_hero_unit(st, hud._engine.ruleset, hid, "hero_warlord", c0_pos)
			var mv_qa: HexMapView = gs.get_node("%HexMapView") as HexMapView
			var cam_qa: TouchCamera2D = gs.get_node("%TouchCamera2D") as TouchCamera2D
			CommandProcessor.recompute_visibility(st, hud._engine.ruleset, hid)
			mv_qa.sync_state(st, hid)
			cam_qa.zoom_by(1.45 / maxf(0.1, cam_qa.zoom.x), false)
			cam_qa.focus_on(mv_qa.cell_to_world(c0_pos), true)
			hud.show_tile_context(c0_pos, qa_hero, {})
			await _wait_frames(5)
			_check_within_viewport(hud.context_drawer, "hero_context_drawer")
			_check_no_visible_scrollbars(hud.context_drawer, "hero_context_drawer")
			await _capture("11g_hero_and_cs_city_zindex")

	# 2h. Combat Versus Card (REAL CombatResolver preview — zero stale mocks, assert live PWR & damage!)
	hud.close_modal()
	await _wait_frames(2)
	var live_preview: Dictionary = {}
	var rival_nid: String = ""
	for nk_v: Variant in st.nations.keys():
		var nk_s: String = str(nk_v)
		if nk_s != hid and not st.is_raider_nation(nk_s):
			rival_nid = nk_s
			break
	if not rival_nid.is_empty():
		var atk_u: Dictionary = {}
		for mu: Dictionary in st.get_nation_units(hid):
			var mudef: Dictionary = hud._engine.ruleset.get_unit(str(mu.get("type_id", "")))
			if int(mudef.get("strength", 0)) > 0:
				atk_u = mu
				break
		if atk_u.is_empty() and not my_cities.is_empty():
			var c_fb: Dictionary = my_cities[0]
			atk_u = CommandProcessor.spawn_unit_instance(st, hud._engine.ruleset, hid, "warrior", Vector2i(int(c_fb["x"]), int(c_fb["y"])))
		if not atk_u.is_empty():
			var atk_pos: Vector2i = Vector2i(int(atk_u["x"]), int(atk_u["y"]))
			var adj_nbs: Array[Vector2i] = HexMath.get_neighbors(atk_pos, st.map_width, st.map_height, st.wrap_x, st.wrap_y)
			var def_pos: Vector2i = atk_pos
			for nb_c: Vector2i in adj_nbs:
				var t_nb: Dictionary = st.get_tile(nb_c)
				if str(hud._engine.ruleset.get_terrain(str(t_nb.get("terrain", "grassland"))).get("domain", "land")) == "land":
					def_pos = nb_c
					break
			if def_pos != atk_pos:
				var def_u: Dictionary = CommandProcessor.spawn_unit_instance(st, hud._engine.ruleset, rival_nid, "spearman", def_pos)
				live_preview = CombatResolver.preview_unit_combat(st, hud._engine.ruleset, [str(atk_u["id"])], str(def_u["id"]))
				st.units.erase(str(def_u["id"]))
	_assert_true(
		float(live_preview.get("attacker_power", 0.0)) > 0.0 and float(live_preview.get("defender_power", 0.0)) > 0.0 and int(live_preview.get("dmg_to_defender", 0)) > 0,
		"combat_versus_real_preview_nonzero (atk_pwr=%.1f, def_pwr=%.1f, dmg=%d)" % [float(live_preview.get("attacker_power", 0.0)), float(live_preview.get("defender_power", 0.0)), int(live_preview.get("dmg_to_defender", 0))]
	)
	hud.open_combat_preview_modal(live_preview, "Spearman", func() -> void: pass)
	await _wait_frames(5)
	_check_within_viewport(hud._combat_versus_card, "combat_versus_card")
	_check_no_visible_scrollbars(hud._combat_versus_card, "combat_versus_card")
	await _capture("12_combat_versus")
	hud.close_combat_versus()

	# 2i. Settings Mixer & Tutorial Codex
	hud.open_settings_modal()
	await _wait_frames(5)
	_check_within_viewport(hud.modal_panel, "settings_modal")
	await _capture("13_settings")

	hud.open_tutorial_modal("basics")
	await _wait_frames(5)
	_check_within_viewport(hud.modal_panel, "tutorial_codex_modal")
	await _capture("14_codex")

	# 2j. v0.4.1 Covert Ops, Council of Sovereigns + Global Crisis & Post-Match Chronicle (Graphs + Timelapse)
	if not rival_nid.is_empty():
		st.mark_met(hid, rival_nid)
		(st.nations[hid] as Dictionary)["treasury"] = 240
		if st.get_nation_cities(rival_nid).is_empty():
			var prev_aidx: int = st.active_nation_index
			var r_idx: int = st.nation_order.find(rival_nid)
			if r_idx >= 0:
				st.active_nation_index = r_idx
				for ru: Dictionary in st.get_nation_units(rival_nid):
					if str(ru.get("type_id", "")) == "settler":
						CommandProcessor.execute(st, hud._engine.ruleset, {"type": "found_city", "unit_id": str(ru["id"])})
						break
				st.active_nation_index = prev_aidx
	hud.open_world_hub_modal("espionage")
	await _wait_frames(5)
	_check_within_viewport(hud.modal_panel, "world_hub_covert_ops_modal")
	await _capture("15a_covert_ops")

	var qa_c_evs: Array[Dictionary] = []
	EspionageCouncilProcessor.open_council_session(st, qa_c_evs)
	EspionageCouncilProcessor.trigger_global_crisis(st, hud._engine.ruleset, qa_c_evs, "great_plague")
	hud.open_world_hub_modal("council")
	await _wait_frames(5)
	_check_within_viewport(hud.modal_panel, "world_hub_council_crisis_modal")
	await _capture("15b_world_council")

	# Populate 4 turn history snapshots + trigger victory modal (preserving user Hall of Fame cleanly!)
	var prev_hof_qa: Array = (app_st.get("hall_of_fame") as Array).duplicate(true)
	var prev_hof_loaded: bool = bool(app_st.get("_hall_of_fame_loaded"))
	for dt: int in [2, 6, 12, 20]:
		st.turn = dt
		EspionageCouncilProcessor.record_turn_history_snapshot(st, hud._engine.ruleset, true)
	st.winner_nation_id = hid
	st.victory_reason = "Domination Victory"
	hud.open_victory_modal("graphs", "s")
	await _wait_frames(5)
	_check_within_viewport(hud.modal_panel, "victory_chronicle_graphs_modal")
	await _capture("15c_victory_graphs")

	hud.open_victory_modal("timelapse", "s")
	await _wait_frames(5)
	_check_within_viewport(hud.modal_panel, "victory_chronicle_timelapse_modal")
	await _capture("15d_victory_timelapse")

	# Restore Hall of Fame so Visual QA leaves zero synthetic entries on disk
	var restored_hof: Array[Dictionary] = []
	for hi: Variant in prev_hof_qa:
		if hi is Dictionary:
			restored_hof.append((hi as Dictionary).duplicate(true))
	app_st.set("hall_of_fame", restored_hof)
	app_st.set("_hall_of_fame_loaded", prev_hof_loaded)
	app_st.call("save_hall_of_fame")

	print("--------------------------------------------")
	print("VISUAL QA (%s): %d checks, %d failed" % [_tag, _checks, _failures.size()])
	quit(0 if _failures.is_empty() else 1)
