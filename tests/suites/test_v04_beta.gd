class_name TestSuiteV04Beta
extends TestSuiteBase
## Modular Modciv test suite: v0.4.0-beta polish, UX declutter, desktop ergonomics, AI tactics, balance & modularization.


func run_all() -> void:
	_test_v040_z_order_manage_city_and_main_menu()
	_test_v040_desktop_hotkeys_and_hover_tooltips()
	_test_v040_ai_tactics_balance_and_modular_processors()


func _test_v040_z_order_manage_city_and_main_menu() -> void:
	var rs: Ruleset = _make_base_ruleset("v040_ui")
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(16, 12, 4001, "aurelia", 2, true)
	var st: GameState = eng.state
	var hid: String = st.nation_order[0]
	for u: Dictionary in st.get_nation_units(hid):
		if str(u.get("type_id", "")) == "settler":
			CommandProcessor.execute(st, rs, {"type": "found_city", "unit_id": str(u["id"])})
			break
	var city: Dictionary = st.get_nation_cities(hid)[0]
	var ccell: Vector2i = Vector2i(int(city["x"]), int(city["y"]))

	# 1. Strict Map Layer Z-Order + North-Hex Unit Awareness (including Y-wrap!)
	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	mv.sync_state(st, hid)
	var z_ok: bool = (
		mv.city_sprites_layer.z_index == 6
		and mv.selection_node.z_index == 7
		and mv.city_banners_node.z_index == 12
		and mv.unit_sprites_layer.z_index == 20
		and mv.unit_vfx_node.z_index == 26
		and mv.floating_node.z_index == 30
	)
	_assert(z_ok, "v0.4.0 Strict map Z-order: Cities(6) < Selection(7) < Banners(12) < Units(20) < UnitVFX(26) < Float(30)")

	# Place a unit directly north of the city and verify _has_visible_unit_north_of flips from false -> true
	st.units.clear()
	var no_north: bool = not mv._has_visible_unit_north_of(ccell)
	var north_y: int = wrapi(ccell.y - 1, 0, st.map_height)
	var north_cell: Vector2i = Vector2i(ccell.x, north_y)
	CommandProcessor.spawn_unit_instance(st, rs, hid, "warrior", north_cell)
	CommandProcessor.recompute_visibility(st, rs, hid)
	var has_north: bool = mv._has_visible_unit_north_of(ccell)
	_assert(no_north and has_north, "v0.4.0 North-unit pill docking accurately detects visible unit directly north of city")
	root.remove_child(mv)
	mv.free()

	# 2. Decluttered Manage City (collapsible CityControlsDrawer + Build-First ordering + Left-Map Toast Docking)
	var hud_sc: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud: GameHUD = hud_sc.instantiate() as GameHUD
	root.add_child(hud)
	hud.bind_engine(eng, hid)
	hud.refresh_top_bar()
	hud.open_city_production_modal(str(city["id"]))

	var toggle_btn: Button = hud.find_child("CityControlsToggle", true, false) as Button
	var drawer_box: Control = hud.find_child("CityControlsDrawer", true, false) as Control
	var collapsed_default: bool = (toggle_btn != null and drawer_box != null and not drawer_box.visible)
	if toggle_btn != null:
		toggle_btn.emit_signal("pressed")
	var drawer_after: Control = hud.find_child("CityControlsDrawer", true, false) as Control
	var expands_cleanly: bool = (drawer_after != null and drawer_after.visible)
	_assert(
		collapsed_default and expands_cleanly,
		"v0.4.0 Manage City tucks Focus/Governor/Templates into collapsible CityControlsDrawer (collapsed by default, toggles open)"
	)

	# Verify non-blocking queue toast docks in open left half of viewport clear of right-side Manage City half-sheet
	hud.show_toast("Queued: Warrior (x2 in queue)")
	var toast_clear_left: bool = (
		hud.toast_label.visible
		and hud.toast_label.z_index >= 120
		and is_equal_approx(hud.toast_label.anchor_left, 0.0)
		and hud.toast_label.offset_right <= 580.0
	)
	hud.close_modal()
	var toast_recentered: bool = is_equal_approx(hud.toast_label.anchor_left, 0.5)
	_assert(
		toast_clear_left and toast_recentered,
		"v0.4.0 Manage City half-sheet docks queue toasts in open left map half (toast_r=%.0f <= 580) and re-centers on close" % [
			hud.toast_label.offset_right
		]
	)
	root.remove_child(hud)
	hud.free()

	# 3. Main Menu Balanced Quit Button (outside 2-col HomeGrid, full-width inside HomeView)
	var menu_packed: PackedScene = load("res://src/ui/main_menu.tscn") as PackedScene
	var menu_inst: Control = menu_packed.instantiate() as Control
	root.add_child(menu_inst)
	var home_grid: Node = menu_inst.find_child("HomeGrid", true, false)
	var quit_btn: Button = menu_inst.find_child("QuitButton", true, false) as Button
	_assert(
		home_grid != null and quit_btn != null and quit_btn.get_parent() != home_grid and quit_btn.get_parent().name == "HomeView",
		"v0.4.0 Main Menu Quit button sits full-width below HomeGrid (no orphan grid gap)"
	)
	root.remove_child(menu_inst)
	menu_inst.free()

	# 4. Translucent E4 Event Scrim & Deckled Paper Parchment Option Cards (zero code-generated flat boxes)
	var p_tex: Texture2D = UITheme.get_e4_parchment_option_texture(false, rs)
	var p_gold_tex: Texture2D = UITheme.get_e4_parchment_option_texture(true, rs)
	var scrim_air_ok: bool = E4DilemmaStage.FOOTER_TEXT_MAX_ALPHA <= 0.60 and E4DilemmaStage.FOOTER_DECK_ALPHA <= 0.40
	var hud_ev: GameHUD = hud_sc.instantiate() as GameHUD
	root.add_child(hud_ev)
	hud_ev.bind_engine(eng, hid)
	st.dilemma_state[hid] = {"last_turn": -999, "seen": [], "pending": "classical_dawn"}
	hud_ev.open_dilemma_modal()
	var ev_parch_ok: bool = true
	var ev_count: int = 0
	for ci: int in range(3):
		var cb: Button = hud_ev.modal_list.find_child("DilemmaChoiceBtn_%d" % ci, true, false) as Button
		if cb != null:
			ev_count += 1
			var nsb: StyleBox = cb.get_theme_stylebox("normal")
			if not (nsb is StyleBoxTexture) or (nsb as StyleBoxTexture).texture == null or cb.find_child("ParchmentChoiceBody", false, false) == null:
				ev_parch_ok = false
	var q_pan: PanelContainer = hud_ev.modal_list.find_child("DilemmaPetitionQuote", true, false) as PanelContainer
	var quote_boxless: bool = q_pan != null and (q_pan.get_theme_stylebox("panel") is StyleBoxEmpty)
	var rival_id: String = st.nation_order[1]
	st.pending_surrender_offer = {
		"from_nation_id": rival_id,
		"to_nation_id": hid,
		"turn": st.turn,
		"gold_tribute": 75,
		"cede_city_id": "",
		"cede_city_name": "",
		"offer_vassal": true,
	}
	hud_ev.open_surrender_offer_modal()
	var surr_v_btn: Button = hud_ev.modal_list.find_child("SurrenderChoiceBtn_vassal", true, false) as Button
	var surr_r_btn: Button = hud_ev.modal_list.find_child("SurrenderChoiceBtn_reject", true, false) as Button
	var surr_parch_ok: bool = (
		surr_v_btn != null and surr_r_btn != null
		and (surr_v_btn.get_theme_stylebox("normal") is StyleBoxTexture)
		and (surr_r_btn.get_theme_stylebox("normal") is StyleBoxTexture)
	)
	_assert(
		p_tex != null and p_gold_tex != null and scrim_air_ok and ev_count == 3 and ev_parch_ok and quote_boxless and surr_parch_ok,
		"v0.4.0 Translucent E4 event scrim (%.2f/%.2f) & textured paper parchment option cards verified across Dilemma & Surrender screens" % [
			E4DilemmaStage.FOOTER_TEXT_MAX_ALPHA, E4DilemmaStage.FOOTER_DECK_ALPHA
		]
	)
	root.remove_child(hud_ev)
	hud_ev.free()


func _test_v040_desktop_hotkeys_and_hover_tooltips() -> void:
	# 1. Fast Desktop Hover Tooltips on real GameHUD TouchTooltip (0.25s hover shows WITHOUT suppressing clicks; 0.55s hold DOES suppress)
	var rs_tt: Ruleset = _make_base_ruleset("v040_tt")
	var eng_tt: SimulationEngine = SimulationEngine.new(rs_tt)
	eng_tt.new_game(12, 10, 4005, "aurelia", 1, true)
	var hud_sc: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud_tt: GameHUD = hud_sc.instantiate() as GameHUD
	root.add_child(hud_tt)
	hud_tt.bind_engine(eng_tt, "aurelia")
	hud_tt.refresh_top_bar()
	var tt: TouchTooltip = hud_tt.get_touch_tooltip()
	var tt_btn: Button = hud_tt.tech_button

	var shown_before_delay: bool = tt.is_tooltip_visible()
	tt.begin_hover(tt_btn)
	tt.advance_hover(0.10)
	var still_hidden_early: bool = not tt.is_tooltip_visible()
	tt.advance_hover(0.20)
	var shown_after_hover: bool = tt.is_tooltip_visible() and tt.get_active_tooltip_text() == tt_btn.tooltip_text
	var hover_no_click_suppress: bool = not tt.end_hold()
	tt.cancel_hold()
	_assert(
		(not shown_before_delay) and still_hidden_early and shown_after_hover and hover_no_click_suppress,
		"v0.4.0 Desktop mouse hover shows tooltip at ~0.25s without suppressing clicks"
	)

	# Verify touch long-press (0.55s) still suppresses click release cleanly
	tt.begin_hold(tt_btn, Vector2(200.0, 20.0))
	tt.advance_hold(0.60)
	var touch_shown: bool = tt.is_tooltip_visible()
	var touch_suppresses: bool = tt.end_hold()
	tt.cancel_hold()
	_assert(
		touch_shown and touch_suppresses,
		"v0.4.0 Touch long-press (0.55s) tooltip and release-click suppression remain 100% intact"
	)
	root.remove_child(hud_tt)
	hud_tt.free()

	# 2. TouchCamera2D.pan_world smooth keyboard panning with spherical wrap
	var cam: TouchCamera2D = TouchCamera2D.new()
	root.add_child(cam)
	cam.map_bounds = Rect2(0, 0, 1000, 800)
	cam.wrap_x = true
	cam.wrap_y = true
	cam.wrap_origin = Vector2.ZERO
	cam.wrap_period = Vector2(1000, 800)
	cam.position = Vector2(980, 780)
	cam.pan_world(Vector2(50, 40))
	var wrapped_ok: bool = cam.position.x < 100.0 and cam.position.y < 100.0
	_assert(wrapped_ok, "v0.4.0 TouchCamera2D.pan_world wraps cleanly across spherical X+Y bounds (pos=%s)" % str(cam.position))
	root.remove_child(cam)
	cam.free()

	# 3. Live GameScene Desktop Hotkeys (T, P, M, +/-, F, K, Z, Tab, C)
	var app_st: Node = root.get_node_or_null("AppState")
	if app_st != null:
		app_st.set("ruleset", rs_tt)
		app_st.set("engine", eng_tt)
		app_st.set("start_guided_tutorial_on_enter", false)
	var gs_packed: PackedScene = load("res://src/ui/game_scene.tscn") as PackedScene
	var gs: Node = gs_packed.instantiate()
	root.add_child(gs)
	var hud_gs: GameHUD = gs.get("hud") as GameHUD
	if hud_gs != null:
		hud_gs.close_modal()

	var t_handled: bool = bool(gs.call("handle_desktop_hotkey", KEY_T, false))
	var tech_open: bool = hud_gs != null and hud_gs.modal_backdrop.visible and hud_gs.modal_title.text.to_lower().find("tech") >= 0
	gs.call("handle_desktop_hotkey", KEY_T, false)
	var tech_closed: bool = hud_gs != null and not hud_gs.modal_backdrop.visible

	var p_handled: bool = bool(gs.call("handle_desktop_hotkey", KEY_P, false))
	var pol_open: bool = hud_gs != null and hud_gs.modal_backdrop.visible and hud_gs.modal_title.text.to_lower().find("polic") >= 0
	gs.call("handle_desktop_hotkey", KEY_P, false)
	var pol_closed: bool = hud_gs != null and not hud_gs.modal_backdrop.visible

	var mm_before: bool = hud_gs._minimap_collapsed if hud_gs != null else false
	var m_handled: bool = bool(gs.call("handle_desktop_hotkey", KEY_M, false))
	var mm_toggled: bool = hud_gs != null and hud_gs._minimap_collapsed != mm_before
	var cam_gs: TouchCamera2D = gs.get("camera") as TouchCamera2D
	var z_before: float = cam_gs.zoom.x if cam_gs != null else 1.0
	var z_in_ok: bool = bool(gs.call("handle_desktop_hotkey", KEY_EQUAL, false))
	var z_out_ok: bool = bool(gs.call("handle_desktop_hotkey", KEY_MINUS, false))

	var tab_ok: bool = bool(gs.call("handle_desktop_hotkey", KEY_TAB, false))
	var sel_u: String = str(gs.get("_selected_unit_id"))
	var c_ok: bool = bool(gs.call("handle_desktop_hotkey", KEY_C, false))
	var f_ok: bool = bool(gs.call("handle_desktop_hotkey", KEY_F, false))
	var k_ok: bool = bool(gs.call("handle_desktop_hotkey", KEY_K, false))
	var z_ok: bool = bool(gs.call("handle_desktop_hotkey", KEY_Z, false))
	_assert(
		t_handled and tech_open and tech_closed and p_handled and pol_open and pol_closed and m_handled and mm_toggled and z_in_ok and z_out_ok and z_before > 0.0 and tab_ok and not sel_u.is_empty() and c_ok and f_ok and k_ok and z_ok,
		"v0.4.0 Desktop hotkeys verified live (T=%s/%s/%s P=%s/%s/%s M=%s/%s Z=%s/%s Tab=%s/%s C=%s F=%s K=%s Slp=%s)" % [
			str(t_handled), str(tech_open), str(tech_closed), str(p_handled), str(pol_open), str(pol_closed),
			str(m_handled), str(mm_toggled), str(z_in_ok), str(z_out_ok), str(tab_ok), sel_u, str(c_ok), str(f_ok), str(k_ok), str(z_ok)
		]
	)
	root.remove_child(gs)
	gs.free()


func _test_v040_ai_tactics_balance_and_modular_processors() -> void:
	var rs: Ruleset = _make_base_ruleset("v040_ai")

	# 1. Balance audit values (Artillery cost/maint, Cultural Victory threshold)
	var treb: Dictionary = rs.get_building("trebuchet_keep")
	var artb: Dictionary = rs.get_building("artillery_battery")
	var cult_v: Dictionary = rs.victories.get("cultural_ascendancy", {}) as Dictionary
	_assert(
		int(treb.get("cost", 0)) == 125 and int(treb.get("maintenance", 0)) == 3
		and int(artb.get("cost", 0)) == 175 and int(artb.get("maintenance", 0)) == 4
		and int(cult_v.get("threshold", 0)) == 2650,
		"v0.4.0 Balance audit verified (Trebuchet 125/3, Artillery 175/4, Cultural Victory 2650)"
	)

	# 2. AI Strategic Victory Focus pivoting across Science / Culture / Domination & disabled victory respect
	var eng_vf: SimulationEngine = SimulationEngine.new(rs)
	eng_vf.new_game(16, 12, 4003, "aurelia", 2, true)
	var st_vf: GameState = eng_vf.state
	var n0: String = st_vf.nation_order[0]
	var n1: String = st_vf.nation_order[1]
	st_vf.turn = 50
	st_vf.mark_met(n0, n1)
	(st_vf.nations[n0] as Dictionary)["unlocked_techs"] = ["agriculture", "mining", "archery", "writing", "bronze_working", "masonry", "sailing", "iron_working", "mathematics", "construction", "philosophy", "engineering"]
	(st_vf.nations[n0] as Dictionary)["active_policies"] = []
	var vf_sci: String = AIController.choose_victory_focus(st_vf, rs, n0)
	st_vf.disabled_victory_ids = ["science_victory"]
	(st_vf.nations[n0] as Dictionary)["active_policies"] = ["tradition", "civic_craft", "urban_planning", "mercantile_charter", "scholarly_patronage", "monumental_guilds", "enlightenment", "republic"]
	var vf_cul: String = AIController.choose_victory_focus(st_vf, rs, n0)
	st_vf.disabled_victory_ids = ["science_victory", "cultural_ascendancy"]
	var vf_dom: String = AIController.choose_victory_focus(st_vf, rs, n0)
	_assert(
		vf_sci == "science" and vf_cul == "culture" and vf_dom == "domination",
		"v0.4.0 AI choose_victory_focus pivots cleanly across enabled paths (sci=%s cul=%s dom=%s)" % [vf_sci, vf_cul, vf_dom]
	)

	# 3. AI Ranged/Siege Standoff Kiting: exposed Archer adjacent to enemy Swordsman steps back to Range 2+!
	var eng_k: SimulationEngine = SimulationEngine.new(rs)
	eng_k.new_game(14, 12, 4004, "aurelia", 1, true, {"ai_skill": "tactician"})
	var st_k: GameState = eng_k.state
	_clear_area_to_grassland(st_k, Vector2i(6, 5), 4)
	st_k.units.clear()
	st_k.cities.clear()
	var k_ai: String = st_k.nation_order[0]
	var k_foe: String = st_k.nation_order[1]
	(st_k.nations[k_ai] as Dictionary)["is_human"] = false
	(st_k.nations[k_ai] as Dictionary)["is_ai"] = true
	st_k.set_relation(k_ai, k_foe, "war")
	st_k.mark_met(k_ai, k_foe)
	# Keep both nations alive (each holds a Settler far from the fog test cell)
	CommandProcessor.spawn_unit_instance(st_k, rs, k_ai, "settler", Vector2i(4, 5))
	CommandProcessor.spawn_unit_instance(st_k, rs, k_foe, "settler", Vector2i(12, 10))
	var arch_u: Dictionary = CommandProcessor.spawn_unit_instance(st_k, rs, k_ai, "archer", Vector2i(6, 5))
	var foe_u: Dictionary = CommandProcessor.spawn_unit_instance(st_k, rs, k_foe, "swordsman", Vector2i(7, 5))
	foe_u["hp"] = 100
	CommandProcessor.recompute_visibility(st_k, rs, k_ai)
	var vis_k: GameState = st_k.create_visible_snapshot_for_ai(k_ai)
	var kite_evs: Array[Dictionary] = []
	AIController._run_combat_ai(st_k, vis_k, rs, arch_u, "tactical", kite_evs)
	var new_arch_pos: Vector2i = Vector2i(int(arch_u["x"]), int(arch_u["y"]))
	var post_dist: int = HexMath.hex_distance_map(new_arch_pos, Vector2i(7, 5), st_k.map_width, st_k.wrap_x, st_k.map_height, st_k.wrap_y)
	_assert(
		post_dist >= 2,
		"v0.4.0 Tactical AI ranged standoff kiting pulls exposed Archer back from dist 1 to dist %d" % post_dist
	)

	# 4. In-place AI snapshot refresh fog-honesty parity & AbilitiesDSL shorthand cache parity
	var near_cell: Vector2i = HexMath.get_neighbors(new_arch_pos, st_k.map_width, st_k.map_height, st_k.wrap_x, st_k.wrap_y)[0]
	var near_foe: Dictionary = CommandProcessor.spawn_unit_instance(st_k, rs, k_foe, "warrior", near_cell)
	var far_foe: Dictionary = CommandProcessor.spawn_unit_instance(st_k, rs, k_foe, "warrior", Vector2i(12, 10))
	CommandProcessor.recompute_visibility(st_k, rs, k_ai)
	st_k.refresh_visible_snapshot_for_ai(vis_k, k_ai)
	var hidden_ok: bool = not vis_k.units.has(str(far_foe["id"]))
	var vis_foe_ok: bool = vis_k.units.has(str(near_foe["id"]))
	var p1: Dictionary = AbilitiesDSL.parse_ability("combat_bonus:defending:+20%")
	var p2: Dictionary = AbilitiesDSL.parse_ability("combat_bonus:defending:+20%")
	var flag_ok: bool = AbilitiesDSL.has_flag(["can_embark", "combat_bonus:attacking:+10%"], "can_embark") and not AbilitiesDSL.has_flag(["can_embark"], "ignore_zoc")
	_assert(
		hidden_ok and vis_foe_ok and bool(p1.get("ok", false)) and p1 == p2 and flag_ok,
		"v0.4.0 refresh_visible_snapshot_for_ai fog honesty & AbilitiesDSL shorthand cache parity verified (hid=%s vis=%s ok=%s eq=%s flg=%s)" % [
			str(hidden_ok), str(vis_foe_ok), str(p1.get("ok", false)), str(p1 == p2), str(flag_ok)
		]
	)

	# 5. Modular core processors & map renderers cleanly callable and consistent with facades
	var proc_ok: bool = (
		CombatProcessor.get_xp_for_next_level(rs, 1) == CommandProcessor.get_xp_for_next_level(rs, 1)
		and CityProcessor.food_needed_for_growth(rs, 2) == CommandProcessor.food_needed_for_growth(rs, 2)
		and DiplomacyProcessor.get_city_state_suzerain_threshold(rs, {}) == CommandProcessor.get_city_state_suzerain_threshold(rs, {})
		and EventProcessor.compute_ordered_tech_path(rs, [], "iron_working") == CommandProcessor.compute_ordered_tech_path(rs, [], "iron_working")
		and TurnProcessor.compute_nation_score(st_vf, n0) == CommandProcessor.compute_nation_score(st_vf, n0)
		and MapCityGrandeur.get_city_subhex_offsets().size() == 19
		and MapBannerRenderer.infer_projectile_style("trebuchet", true) == "boulder"
	)
	_assert(
		proc_ok,
		"v0.4.0 Modular processors (Combat/City/Diplomacy/Event/Turn) & renderers (MapCityGrandeur/MapBannerRenderer) verified"
	)
