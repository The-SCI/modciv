extends Node2D
## Active match controller wiring HexMapView, TouchCamera2D (4-Tier Semantic Zoom),
## GameHUD, SfxSynth, CombatResolver (2-Tap Confirm + Combat Preview), and SimulationEngine.

@onready var map_view: HexMapView = %HexMapView
@onready var camera: TouchCamera2D = %TouchCamera2D
@onready var hud: GameHUD = %GameHUD

var _human_nid: String = ""
var _selected_cell: Vector2i = Vector2i(-1, -1)
var _selected_unit_id: String = ""
var _bombard_city_id: String = ""
var _buy_tile_city_id: String = ""
var _rally_city_id: String = ""
var _split_single_unit: bool = false

var _reachable: Dictionary = {}
var _attackable: Array[Vector2i] = []
var _buyable: Array[Vector2i] = []
var _buyable_costs: Dictionary = {}
var _preview_move_cell: Vector2i = Vector2i(-1, -1)
var _preview_path: Array[Vector2i] = []
var _preview_waypoint_cell: Vector2i = Vector2i(-1, -1)
var _preview_waypoint_path: Array[Vector2i] = []
var _notified_threat_tiers: Dictionary = {}
var _sfx: SfxSynth
var _ai_turn_in_progress: bool = false
var _ai_step_timer: float = 0.0
var _ai_turn_prev_turn: int = 1
var _ai_turn_prev_ev_count: int = 0
var _ai_step_safety: int = 0
var _city_sheet_cam_active: bool = false
var _city_sheet_saved_cam_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	if get_tree() != null:
		get_tree().set_quit_on_go_back(false)
	_sfx = SfxSynth.new()
	_sfx.muted = not bool(AppState.get_setting("sfx_enabled", true))
	add_child(_sfx)

	if AppState.engine == null or AppState.engine.state == null:
		var first_nid: String = str(AppState.ruleset.nations.keys()[0]) if not AppState.ruleset.nations.is_empty() else "aurelia"
		AppState.start_new_game(first_nid, 18, 12, 0, 2)
	AppState.engine.strict_undo = bool(AppState.get_setting("strict_undo", false))

	RenderingServer.set_default_clear_color(AppState.ruleset.get_theme_color("background", Color(0.06, 0.09, 0.14)))

	_human_nid = _find_human_nation_id()
	map_view.initialize_ruleset(AppState.ruleset)
	map_view.set_map_grid_mode(str(AppState.get_setting("map_grid_mode", "subtle")))
	map_view.set_reduce_motion(bool(AppState.get_setting("reduce_motion", false)))
	map_view.sync_state(AppState.engine.state, _human_nid)
	camera.set_map_bounds(map_view.get_map_world_rect())
	camera.set_wrap_config(
		AppState.engine.state.wrap_x,
		map_view.is_wrap_y_active(),
		map_view.get_wrap_origin(),
		map_view.get_wrap_period()
	)
	camera.ui_block_check = hud.blocks_screen_point
	camera.zoom_changed.connect(_on_zoom_changed)

	hud.bind_engine(AppState.engine, _human_nid)
	hud.update_zoom_tier(camera.get_semantic_tier())
	map_view.set_semantic_zoom(camera.zoom.x, camera.get_semantic_tier())
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null:
		var h_era: String = str((AppState.engine.state.nations.get(_human_nid, {}) as Dictionary).get("era_id", "ancient"))
		ad.call("set_era", h_era)
	camera.camera_moved.connect(hud.update_minimap_camera)
	camera.camera_moved.connect(map_view.set_visible_world_rect)
	hud.minimap_jump_requested.connect(func(wp: Vector2) -> void: camera.focus_on(wp, true))
	hud.sync_minimap(AppState.engine.state, AppState.ruleset, _human_nid, map_view.get_map_world_rect())
	var init_vis_rect: Rect2 = camera.get_visible_world_rect()
	hud.update_minimap_camera(init_vis_rect)
	map_view.set_visible_world_rect(init_vis_rect)

	camera.world_tapped.connect(_on_world_tapped)
	camera.world_double_tapped.connect(_on_world_double_tapped)
	hud.primary_fab_pressed.connect(_on_primary_fab_pressed)
	hud.undo_requested.connect(_on_undo_requested)
	hud.tech_selected.connect(_on_tech_selected)
	hud.tech_path_selected.connect(_on_tech_path_selected)
	hud.policy_selected.connect(_on_policy_selected)
	hud.promotion_selected.connect(_on_promotion_selected)
	hud.city_production_selected.connect(_on_city_production_selected)
	hud.city_queue_added.connect(_on_city_queue_added)
	hud.city_queue_removed.connect(_on_city_queue_removed)
	hud.city_rush_buy_requested.connect(_on_city_rush_buy_requested)
	hud.city_focus_selected.connect(_on_city_focus_selected)
	hud.city_buy_tile_mode_requested.connect(_on_city_buy_tile_mode_requested)
	hud.city_capture_decision_selected.connect(_on_city_capture_decision_selected)
	hud.city_bombard_mode_requested.connect(_on_city_bombard_mode_requested)
	hud.city_direct_improve_requested.connect(_on_city_direct_improve_requested)
	hud.inspect_city_requested.connect(_on_inspect_city_requested)
	hud.select_city_on_cell_requested.connect(_on_select_city_on_cell_requested)
	hud.focus_city_grandeur_requested.connect(_on_focus_city_grandeur_requested)
	hud.found_city_requested.connect(_on_found_city_requested)
	hud.build_improvement_requested.connect(_on_build_improvement_requested)
	hud.build_road_requested.connect(_on_build_road_requested)
	hud.unit_stance_requested.connect(_on_unit_stance_requested)
	hud.unit_sleep_requested.connect(_on_unit_sleep_requested)
	hud.unit_skip_requested.connect(_on_unit_skip_requested)
	hud.unit_auto_explore_requested.connect(_on_unit_auto_explore_requested)
	hud.unit_cancel_waypoint_requested.connect(_on_unit_cancel_waypoint_requested)
	hud.unit_upgrade_requested.connect(_on_unit_upgrade_requested)
	hud.army_split_mode_toggled.connect(_on_army_split_mode_toggled)
	hud.confirm_move_requested.connect(_execute_pending_move)
	hud.confirm_waypoint_requested.connect(_execute_pending_waypoint)
	hud.cancel_preview_requested.connect(_clear_move_preview)
	hud.inspect_preview_tile_requested.connect(_on_inspect_preview_tile_requested)
	hud.deselect_requested.connect(_deselect_all)
	hud.diplomacy_action_requested.connect(_on_diplomacy_action_requested)
	hud.diplomacy_trade_requested.connect(_on_diplomacy_trade_requested)
	hud.establish_trade_route_requested.connect(_on_establish_trade_route_requested)
	hud.cancel_trade_route_requested.connect(_on_cancel_trade_route_requested)
	hud.trade_goods_requested.connect(_on_trade_goods_requested)
	hud.jump_to_cell_requested.connect(_on_jump_to_cell_requested)
	hud.jump_to_unit_requested.connect(_on_jump_to_unit_requested)
	hud.setting_changed.connect(_on_setting_changed)
	hud.zoom_in_requested.connect(func() -> void:
		AppState.trigger_haptic(8, 0.25)
		camera.zoom_by(1.22, true)
	)
	hud.zoom_out_requested.connect(func() -> void:
		AppState.trigger_haptic(8, 0.25)
		camera.zoom_by(1.0 / 1.22, true)
	)
	hud.zoom_tier_cycle_requested.connect(_on_zoom_tier_cycle)
	hud.save_requested.connect(_on_save_requested)
	hud.save_slot_requested.connect(_on_save_slot_requested)
	hud.load_save_requested.connect(_on_load_save_requested)
	hud.delete_save_requested.connect(_on_delete_save_requested)
	hud.menu_requested.connect(_on_menu_requested)
	hud.guided_tutorial_requested.connect(_on_guided_tutorial_requested)
	hud.diplomacy_treaty_requested.connect(_on_diplomacy_treaty_requested)
	hud.city_governor_toggled.connect(_on_city_governor_toggled)
	hud.city_rally_mode_requested.connect(_on_city_rally_mode_requested)
	hud.city_rally_cleared.connect(_on_city_rally_cleared)
	hud.unit_auto_improve_requested.connect(_on_unit_auto_improve_requested)
	hud.hero_power_requested.connect(_on_hero_power_requested)
	hud.surrender_offer_answered.connect(_on_surrender_offer_answered)
	hud.city_template_applied.connect(_on_city_template_applied)
	hud.city_sheet_camera_focus_requested.connect(_on_city_sheet_camera_focus_requested)
	hud.map_lens_changed.connect(_on_map_lens_changed)
	hud.dilemma_choice_selected.connect(_on_dilemma_choice_selected)
	hud.city_state_gift_requested.connect(_on_city_state_gift_requested)
	hud.city_state_annex_requested.connect(_on_city_state_annex_requested)
	hud.plunder_trade_route_requested.connect(_on_plunder_trade_route_requested)
	hud.deploy_spy_mission_requested.connect(_on_deploy_spy_mission_requested)
	hud.cast_council_vote_requested.connect(_on_cast_council_vote_requested)
	var gt_ov: GuidedTutorial = hud.get_guided_tutorial()
	if gt_ov != null:
		gt_ov.step_changed.connect(_on_guided_tutorial_step_changed)
		gt_ov.tutorial_finished.connect(_on_guided_tutorial_finished)

	var first_unit: Dictionary = AppState.engine.get_next_actionable_unit(_human_nid)
	if not first_unit.is_empty():
		var pos: Vector2i = Vector2i(int(first_unit["x"]), int(first_unit["y"]))
		_select_cell_and_unit(pos, str(first_unit["id"]))
		camera.focus_on(map_view.cell_to_world(pos), true)

	if AppState.start_guided_tutorial_on_enter:
		AppState.start_guided_tutorial_on_enter = false
		AppState.show_resume_recap_on_enter = false
		_on_guided_tutorial_requested()
	elif AppState.show_resume_recap_on_enter:
		AppState.show_resume_recap_on_enter = false
		hud.open_resume_recap_modal()


func _process(delta: float) -> void:
	# Desktop smooth WASD / Arrow camera pan (respecting open modals & text input focus)
	if camera != null and not _is_text_input_focused() and (hud == null or not hud.modal_backdrop.visible):
		var pan_dir: Vector2 = Vector2.ZERO
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			pan_dir.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			pan_dir.y += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			pan_dir.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			pan_dir.x += 1.0
		if pan_dir != Vector2.ZERO:
			var speed_mult: float = 1.55 if Input.is_key_pressed(KEY_SHIFT) else 1.0
			var pan_spd: float = (780.0 / maxf(0.35, camera.zoom.x)) * speed_mult
			camera.pan_world(pan_dir.normalized() * pan_spd * delta)

	if not _ai_turn_in_progress:
		return
	_ai_step_timer -= delta
	if _ai_step_timer > 0.0:
		return
	_step_ai_turn_sequence()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_or_deselect()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save_background_autosave()


func save_background_autosave(path: String = AppState.AUTOSAVE_PATH) -> bool:
	## Lifecycle-safe background autosave (Android app switch / focus out) without clobbering rolling turn history.
	if AppState.engine == null or AppState.engine.state == null:
		return false
	if not AppState.engine.state.winner_nation_id.is_empty():
		return false
	return AppState.save_current_game(path, false, "Background Autosave")


func _is_text_input_focused() -> bool:
	if not is_inside_tree() or get_viewport() == null:
		return false
	var f: Control = get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit or f is CodeEdit


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_handle_back_or_deselect()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo and not k.ctrl_pressed and not k.alt_pressed and not k.meta_pressed:
			if not _is_text_input_focused() and handle_desktop_hotkey(k.keycode, k.shift_pressed):
				get_viewport().set_input_as_handled()


func handle_desktop_hotkey(keycode: Key, _shift_pressed: bool = false) -> bool:
	## Handles desktop/laptop strategy hotkeys cleanly when no modal dialog is capturing focus.
	if AppState.engine == null or AppState.engine.state == null or hud == null:
		return false
	if hud.modal_backdrop.visible:
		if keycode == KEY_T and hud.modal_title.text.to_lower().find("tech") >= 0:
			hud.close_modal()
			return true
		if keycode == KEY_P and hud.modal_title.text.to_lower().find("polic") >= 0:
			hud.close_modal()
			return true
		return false
	match keycode:
		KEY_EQUAL, KEY_KP_ADD, KEY_PLUS:
			if camera != null:
				camera.zoom_by(1.22, true)
			return true
		KEY_MINUS, KEY_KP_SUBTRACT:
			if camera != null:
				camera.zoom_by(1.0 / 1.22, true)
			return true
		KEY_M:
			hud.set_minimap_collapsed(not hud._minimap_collapsed)
			return true
		KEY_T:
			if not _ai_turn_in_progress:
				hud.open_tech_modal()
			return true
		KEY_P:
			if not _ai_turn_in_progress:
				hud.open_policies_modal()
			return true
		KEY_C:
			_center_camera_on_selection_or_capital()
			return true
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			if not _ai_turn_in_progress and not hud.is_combat_versus_open():
				_on_primary_fab_pressed()
				return true
			return false
		KEY_TAB:
			if not _ai_turn_in_progress:
				return _cycle_next_ready_unit_hotkey()
			return false
		KEY_F:
			if not _ai_turn_in_progress and _is_own_selected_unit():
				var su_f: Dictionary = AppState.engine.state.units[_selected_unit_id] as Dictionary
				var next_st: String = "balanced" if str(su_f.get("stance", "balanced")) == "fortify" else "fortify"
				_on_unit_stance_requested(_selected_unit_id, next_st, not _split_single_unit)
				return true
			return false
		KEY_E:
			if not _ai_turn_in_progress and _is_own_selected_unit():
				var su_e: Dictionary = AppState.engine.state.units[_selected_unit_id] as Dictionary
				_on_unit_auto_explore_requested(_selected_unit_id, not bool(su_e.get("auto_explore", false)))
				return true
			return false
		KEY_Z:
			if not _ai_turn_in_progress and _is_own_selected_unit():
				var su_z: Dictionary = AppState.engine.state.units[_selected_unit_id] as Dictionary
				_on_unit_sleep_requested(_selected_unit_id, not bool(su_z.get("sleeping", false)))
				return true
			return false
		KEY_K, KEY_PERIOD:
			if not _ai_turn_in_progress and _is_own_selected_unit():
				_on_unit_skip_requested(_selected_unit_id)
				return true
			return false
	return false


func _is_own_selected_unit() -> bool:
	if _selected_unit_id.is_empty() or AppState.engine == null or AppState.engine.state == null:
		return false
	if not AppState.engine.state.units.has(_selected_unit_id):
		return false
	return str((AppState.engine.state.units[_selected_unit_id] as Dictionary).get("nation_id", "")) == _human_nid


func _cycle_next_ready_unit_hotkey() -> bool:
	if AppState.engine == null or AppState.engine.state == null:
		return false
	var st: GameState = AppState.engine.state
	var ready_ids: Array[String] = []
	for u: Dictionary in st.get_nation_units(_human_nid):
		if int(u.get("moves_left", 0)) > 0 and not bool(u.get("sleeping", false)) and not bool(u.get("skipped", false)) and not bool(u.get("auto_explore", false)) and not bool(u.get("auto_improve", false)):
			ready_ids.append(str(u["id"]))
	if ready_ids.is_empty():
		hud.show_toast("No ready units remaining this turn.")
		return true
	ready_ids.sort()
	var idx: int = ready_ids.find(_selected_unit_id)
	var next_id: String = ready_ids[(idx + 1) % ready_ids.size()]
	var nu: Dictionary = st.units[next_id] as Dictionary
	var ncell: Vector2i = Vector2i(int(nu["x"]), int(nu["y"]))
	_select_cell_and_unit(ncell, next_id)
	if camera != null and map_view != null:
		camera.focus_on(map_view.cell_to_world(ncell))
	return true


func _center_camera_on_selection_or_capital() -> void:
	if camera == null or map_view == null or AppState.engine == null or AppState.engine.state == null:
		return
	if _selected_cell.x >= 0 and AppState.engine.state.is_valid_cell(_selected_cell):
		camera.focus_on(map_view.cell_to_world(_selected_cell))
		return
	var cities: Array[Dictionary] = AppState.engine.state.get_nation_cities(_human_nid)
	for c: Dictionary in cities:
		if bool(c.get("is_capital", false)):
			camera.focus_on(map_view.cell_to_world(Vector2i(int(c["x"]), int(c["y"]))))
			return
	if not cities.is_empty():
		camera.focus_on(map_view.cell_to_world(Vector2i(int(cities[0]["x"]), int(cities[0]["y"]))))


func _handle_back_or_deselect() -> void:
	if hud != null and hud.modal_backdrop.visible:
		hud.close_or_step_back_modal()
		return
	if hud != null and hud.is_combat_versus_open():
		hud.close_combat_versus()
		return
	if hud != null and hud.is_yield_popover_open():
		hud.close_yield_popover()
		return
	if hud != null and hud.is_lens_popover_open():
		hud.close_lens_popover()
		return
	if hud != null and hud.is_guided_tutorial_active():
		var gt: GuidedTutorial = hud.get_guided_tutorial()
		if gt != null:
			if gt.get_current_step_index() > 0:
				gt.prev_step()
			else:
				gt.stop(false)
		return
	if _ai_turn_in_progress:
		return
	if not _buy_tile_city_id.is_empty() or not _bombard_city_id.is_empty() or not _rally_city_id.is_empty():
		_buy_tile_city_id = ""
		_bombard_city_id = ""
		_rally_city_id = ""
		_buyable.clear()
		_buyable_costs.clear()
		_select_cell_and_unit(_selected_cell, _selected_unit_id)
		return
	if _preview_move_cell.x >= 0 or _preview_waypoint_cell.x >= 0:
		_clear_move_preview()
		return
	if _selected_cell.x >= 0 or not _selected_unit_id.is_empty():
		_deselect_all()
		return
	if hud != null:
		hud.open_system_menu_modal()


func _on_guided_tutorial_requested() -> void:
	_focus_tutorial_unit(true)
	if hud != null:
		hud.start_guided_tutorial(0)


func _on_guided_tutorial_step_changed(step_id: String, _idx: int) -> void:
	if step_id == "found_and_cities":
		_focus_tutorial_unit(true)
	elif step_id == "drawer_basics" or step_id == "movement_and_explore":
		_focus_tutorial_unit(false)
	if hud != null and hud.get_guided_tutorial() != null:
		hud.get_guided_tutorial().refresh_spotlight()


func _on_guided_tutorial_finished() -> void:
	AppState.set_setting("guided_tutorial_completed", true)
	if hud != null:
		hud.show_toast("🎓 Guided Tutorial complete — enjoy your match!", 3.5)


func _focus_tutorial_unit(prefer_settler: bool) -> void:
	if AppState.engine == null or AppState.engine.state == null:
		return
	var st: GameState = AppState.engine.state
	var r: Ruleset = AppState.ruleset
	var chosen: Dictionary = {}
	for u_v: Variant in st.units.values():
		var u: Dictionary = u_v as Dictionary
		if str(u.get("nation_id", "")) != _human_nid:
			continue
		var can_found: bool = AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(st, r, u), "can_found_city")
		if prefer_settler and can_found:
			chosen = u
			break
		if chosen.is_empty():
			chosen = u
		elif not prefer_settler and not can_found and AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(st, r, chosen), "can_found_city"):
			chosen = u
	if not chosen.is_empty():
		var upos: Vector2i = Vector2i(int(chosen["x"]), int(chosen["y"]))
		_select_cell_and_unit(upos, str(chosen["id"]))
		camera.focus_on(map_view.cell_to_world(upos), true)


func _deselect_all() -> void:
	_selected_cell = Vector2i(-1, -1)
	_selected_unit_id = ""
	_bombard_city_id = ""
	_buy_tile_city_id = ""
	_rally_city_id = ""
	_reachable.clear()
	_attackable.clear()
	_buyable.clear()
	_buyable_costs.clear()
	_preview_move_cell = Vector2i(-1, -1)
	_preview_path.clear()
	_preview_waypoint_cell = Vector2i(-1, -1)
	_preview_waypoint_path.clear()
	if map_view != null:
		map_view.set_selection(Vector2i(-1, -1), "", {}, [], Vector2i(-1, -1), [], [], {}, [])
	if hud != null:
		hud.show_tile_context(Vector2i(-1, -1), {}, {})


func _find_human_nation_id() -> String:
	for nid: String in AppState.engine.state.nation_order:
		var n: Dictionary = AppState.engine.state.nations[nid] as Dictionary
		if not bool(n.get("is_ai", false)):
			return nid
	return AppState.engine.state.get_active_nation_id()


func _play_combat_sfx_for_event(ev: Dictionary) -> void:
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null and not _sfx.muted:
		ad.call("play_combat_sfx", str(ev.get("attacker_type", "")), bool(ev.get("is_ranged", false)), AppState.ruleset)
	else:
		_sfx.play("combat")


func _on_zoom_changed(new_zoom: float, tier: String) -> void:
	map_view.set_semantic_zoom(new_zoom, tier)
	hud.update_zoom_tier(tier)
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null:
		ad.call("set_zoom_tier", tier)


func _on_zoom_tier_cycle() -> void:
	var curr: String = camera.get_semantic_tier()
	var nxt: String = "tactical"
	if curr == "operational":
		nxt = "tactical"
	elif curr == "tactical":
		nxt = "city"
	elif curr == "city":
		nxt = "atlas"
	else:
		nxt = "operational"
	camera.set_semantic_tier(nxt, true)
	_sfx.play("tap")
	AppState.trigger_haptic(10, 0.35)
	match nxt:
		"city":
			hud.show_toast("🏙 City Grandeur — Tap building hexes to inspect", 2.6)
		"tactical":
			hud.show_toast("🔍 Tactical Zoom", 1.8)
		"atlas":
			hud.show_toast("🌍 Strategic Atlas — Tap rival borders for Diplomacy", 2.2)
		_:
			hud.show_toast("🗺 Regional Zoom", 1.6)
	if hud != null and hud.is_guided_tutorial_active():
		hud.get_guided_tutorial().mark_step_interactive_done("zoom_and_yields", "Zoom tier switched! Tap Next ▶ to continue.")


func _on_select_city_on_cell_requested(cell: Vector2i) -> void:
	if _ai_turn_in_progress or cell.x < 0:
		return
	_sfx.play("tap")
	AppState.trigger_haptic(10, 0.35)
	_select_cell_and_unit(cell, "")


func _on_world_double_tapped(world_pos: Vector2) -> void:
	## Smooth zoom-in when double-tapping an empty explored hex with no active unit/city/mode conflict.
	if _ai_turn_in_progress:
		return
	if hud != null and (hud.modal_backdrop.visible or hud.is_combat_versus_open() or hud.is_yield_popover_open()):
		return
	if not _buy_tile_city_id.is_empty() or not _bombard_city_id.is_empty() or not _rally_city_id.is_empty():
		return
	var cell: Vector2i = map_view.world_to_cell(world_pos)
	if cell.x < 0:
		return
	var st: GameState = AppState.engine.state
	var tile: Dictionary = st.get_tile(cell)
	if not (tile.get("explored_by", []) as Array).has(_human_nid):
		return
	if not st.get_city_at(cell).is_empty() or not st.get_units_at(cell).is_empty():
		return
	if not _selected_unit_id.is_empty():
		return
	camera.focus_on(world_pos, false)
	camera.zoom_by(1.38, true)
	AppState.trigger_haptic(10, 0.30)


func _on_world_tapped(world_pos: Vector2) -> void:
	if _ai_turn_in_progress:
		return
	if hud != null:
		if hud.is_yield_popover_open():
			hud.close_yield_popover()
		if hud.is_lens_popover_open():
			hud.close_lens_popover()
		if hud.is_combat_versus_open():
			hud.close_combat_versus()
	var cell: Vector2i = map_view.world_to_cell(world_pos)
	if cell.x < 0:
		_deselect_all()
		return

	var st: GameState = AppState.engine.state
	var r: Ruleset = AppState.ruleset

	# Strategic Atlas Zoom quick interaction: tapping a rival nation's territory opens Diplomacy!
	if camera.get_semantic_tier() == "atlas" and _buy_tile_city_id.is_empty() and _bombard_city_id.is_empty() and _rally_city_id.is_empty():
		var tile_owner: String = str(st.get_tile(cell).get("owner_nation_id", ""))
		if not tile_owner.is_empty() and tile_owner != _human_nid and st.has_met(_human_nid, tile_owner) and (st.get_tile(cell)["explored_by"] as Array).has(_human_nid):
			_sfx.play("tap")
			hud.open_diplomacy_modal()
			return

	# 00. City Rally Point Mode
	if not _rally_city_id.is_empty():
		var r_cid: String = _rally_city_id
		var rres: Dictionary = AppState.engine.dispatch({
			"type": "city_set_rally_point",
			"city_id": r_cid,
			"x": cell.x,
			"y": cell.y,
		})
		if bool(rres.get("ok", false)):
			_rally_city_id = ""
			if st.cities.has(r_cid):
				var rc: Dictionary = st.cities[r_cid] as Dictionary
				_selected_cell = Vector2i(int(rc["x"]), int(rc["y"]))
				_selected_unit_id = ""
			map_view.spawn_floating_text(cell, "🚩 RALLY!", Color(1.0, 0.88, 0.28))
			_handle_command_result(rres, "🚩 Rally Point set → (%d,%d)" % [cell.x, cell.y])
		else:
			_sfx.play("error")
			hud.show_toast(str(rres.get("error", "Cannot place Rally Point there.")))
		return

	# 0a. Gold Tile Purchase Mode
	if not _buy_tile_city_id.is_empty():
		if _buyable.has(cell):
			var bres: Dictionary = AppState.engine.dispatch({
				"type": "buy_tile",
				"city_id": _buy_tile_city_id,
				"x": cell.x,
				"y": cell.y,
			})
			if bool(bres.get("ok", false)):
				var spent: int = 0
				for ev: Dictionary in bres.get("events", []):
					if str(ev.get("type", "")) == "tile_purchased":
						spent = int(ev.get("gold_spent", 0))
				if spent > 0:
					map_view.spawn_floating_text(cell, "-%d🪙" % spent, Color(1.0, 0.86, 0.24))
				var buy_cid: String = _buy_tile_city_id
				_buy_tile_city_id = ""
				_buyable.clear()
				_buyable_costs.clear()
				_handle_command_result(bres, "Purchased border tile (-%d🪙)!" % spent)
				if st.winner_nation_id.is_empty() and st.cities.has(buy_cid):
					var remaining_costs: Dictionary = CommandProcessor.get_buyable_tiles_with_costs(st, r, buy_cid)
					if not remaining_costs.is_empty():
						_enter_buy_tile_mode(buy_cid, false)
			else:
				hud.show_toast(str(bres.get("error", "Cannot buy tile.")))
			return
		_buy_tile_city_id = ""
		_buyable.clear()
		_buyable_costs.clear()

	# 0b. City Bombardment Mode
	if not _bombard_city_id.is_empty() and _attackable.has(cell):
		var enemies: Array[Dictionary] = st.get_enemy_units_at(cell, _human_nid)
		if not enemies.is_empty():
			var bres: Dictionary = AppState.engine.dispatch({
				"type": "city_bombard",
				"city_id": _bombard_city_id,
				"defender_id": str(enemies[0]["id"]),
			})
			_bombard_city_id = ""
			_handle_command_result(bres, "City bombarded enemy!")
			return
	_bombard_city_id = ""

	# 1. Tactical Attack (Opens Transparent Pre-Combat Preview Modal first!)
	if not _selected_unit_id.is_empty() and st.units.has(_selected_unit_id):
		if _attackable.has(cell):
			var atk_ids: Array[String] = _get_active_attacker_ids()
			var enemies: Array[Dictionary] = st.get_enemy_units_at(cell, _human_nid)
			if not enemies.is_empty():
				var def_id: String = str(enemies[0]["id"])
				var prev: Dictionary = CombatResolver.preview_unit_combat(st, r, atk_ids, def_id)
				if bool(prev.get("ok", false)):
					var def_name: String = str(r.get_unit(str(enemies[0]["type_id"])).get("name", "Enemy"))
					if enemies.size() > 1:
						def_name += " Army (x%d)" % enemies.size()
					_sfx.play("tap")
					hud.open_combat_preview_modal(prev, def_name, func() -> void:
						var ares: Dictionary = AppState.engine.dispatch({
							"type": "attack_unit",
							"attacker_id": _selected_unit_id,
							"attacker_unit_ids": atk_ids,
							"defender_id": def_id,
						})
						_handle_command_result(ares, "Attack")
					)
				return
			var enemy_city: Dictionary = st.get_city_at(cell)
			if not enemy_city.is_empty() and str(enemy_city["nation_id"]) != _human_nid and not st.are_allied(_human_nid, str(enemy_city["nation_id"])):
				var ecid: String = str(enemy_city["id"])
				var cprev: Dictionary = CombatResolver.preview_city_combat(st, r, atk_ids, ecid)
				if bool(cprev.get("ok", false)):
					_sfx.play("tap")
					hud.open_combat_preview_modal(cprev, str(enemy_city["name"]), func() -> void:
						var cres: Dictionary = AppState.engine.dispatch({
							"type": "attack_city",
							"attacker_id": _selected_unit_id,
							"attacker_unit_ids": atk_ids,
							"city_id": ecid,
						})
						_handle_command_result(cres, "Assaulted settlement!")
					)
				return

		# 2. Move Preview -> Confirm (or 1-Tap Instant Move when 2-Tap Confirm is OFF)
		if _reachable.has(cell):
			_preview_waypoint_cell = Vector2i(-1, -1)
			_preview_waypoint_path.clear()
			if _preview_move_cell == cell or not bool(AppState.get_setting("two_tap_move", true)):
				_preview_move_cell = cell
				_execute_pending_move()
				return
			_preview_move_cell = cell
			var rinfo: Dictionary = _reachable[cell] as Dictionary
			_preview_path = rinfo.get("path", []) as Array[Vector2i]
			_sfx.play("tap")
			map_view.set_selection(_selected_cell, _selected_unit_id, _reachable, _attackable, _preview_move_cell, _preview_path, _buyable, _buyable_costs)
			hud.show_tile_context(_selected_cell, st.units[_selected_unit_id] as Dictionary, st.get_city_at(_selected_cell), _preview_move_cell, float(rinfo.get("cost", 1.0)), 1)
			return

		# 2a. Multi-Turn Waypoint Pathing when tapping a distant explored empty hex while a friendly unit is selected!
		var sel_u: Dictionary = st.units[_selected_unit_id] as Dictionary
		if str(sel_u["nation_id"]) == _human_nid and st.get_active_nation_id() == _human_nid and cell != _selected_cell:
			var tap_tile: Dictionary = st.get_tile(cell)
			var tap_explored: bool = (tap_tile.get("explored_by", []) as Array).has(_human_nid)
			var tap_visible: bool = (tap_tile.get("visible_by", []) as Array).has(_human_nid)
			var tap_has_city: bool = not st.get_city_at(cell).is_empty()
			var tap_has_friendly: bool = false
			var tap_has_vis_enemy: bool = false
			for tu: Dictionary in st.get_units_at(cell):
				if str(tu["nation_id"]) == _human_nid:
					tap_has_friendly = true
				elif tap_visible:
					tap_has_vis_enemy = true
			if tap_explored and not tap_has_city and not tap_has_friendly and not tap_has_vis_enemy:
				if _preview_waypoint_cell == cell and not _preview_waypoint_path.is_empty():
					_execute_pending_waypoint()
					return
				var mt_path: Array[Vector2i] = HexPathfinder.find_multi_turn_path(st, r, sel_u, cell, true, 36)
				if not mt_path.is_empty():
					var est_turns: int = maxi(2, HexPathfinder.estimate_path_turns(st, r, sel_u, mt_path))
					_preview_move_cell = Vector2i(-1, -1)
					_preview_path.clear()
					_preview_waypoint_cell = cell
					_preview_waypoint_path = mt_path
					_sfx.play("tap")
					map_view.set_selection(_selected_cell, _selected_unit_id, _reachable, _attackable, Vector2i(-1, -1), [], _buyable, _buyable_costs, _preview_waypoint_path)
					hud.show_tile_context(_selected_cell, sel_u, st.get_city_at(_selected_cell), cell, 0.0, est_turns)
					return

	# 2b. City Grandeur Zoom: tap any built or under-construction building sub-hex to inspect it!
	if camera.get_semantic_tier() == "city":
		var sub_hit: Dictionary = map_view.get_city_subhex_building_at(world_pos)
		if not sub_hit.is_empty():
			var hit_cid: String = str(sub_hit["city_id"])
			var hit_bid: String = str(sub_hit["building_id"])
			var hit_built: bool = bool(sub_hit["is_built"])
			_sfx.play("tap")
			_select_cell_and_unit(cell, "")
			hud.open_city_item_detail_modal(hit_cid, "building", hit_bid, "built" if hit_built else "buildings", hit_built)
			return

	# 3. Select friendly unit / city / tile — continuous tapping on a stack/city cycles cleanly through every unit and the city!
	_clear_move_preview(false)
	_sfx.play("tap")
	AppState.trigger_haptic(10, 0.35)
	var friendly: Array[Dictionary] = []
	for u: Dictionary in st.get_units_at(cell):
		if str(u["nation_id"]) == _human_nid:
			friendly.append(u)
	var own_city: Dictionary = st.get_city_at(cell)
	var has_own_city: bool = (not own_city.is_empty()) and str(own_city["nation_id"]) == _human_nid

	# Ordered entity cycle on this tile: all friendly units in stack, followed by own city (represented by "")
	var cycle_ids: Array[String] = []
	for fu: Dictionary in friendly:
		cycle_ids.append(str(fu["id"]))
	if has_own_city:
		cycle_ids.append("")

	if cell == _selected_cell:
		if cycle_ids.size() >= 2:
			var curr_pos: int = cycle_ids.find(_selected_unit_id)
			var next_pos: int = (curr_pos + 1) % cycle_ids.size() if curr_pos >= 0 else 0
			_select_cell_and_unit(cell, cycle_ids[next_pos])
			return
		_deselect_all() # Re-tapping a single entity (solo unit, solo city, or empty hex) deselects it!
		return

	var next_uid: String = cycle_ids[0] if not cycle_ids.is_empty() else ""
	_select_cell_and_unit(cell, next_uid)


func _get_active_attacker_ids() -> Array[String]:
	var st: GameState = AppState.engine.state
	var r: Ruleset = AppState.ruleset
	if _selected_unit_id.is_empty() or not st.units.has(_selected_unit_id):
		return []
	var u: Dictionary = st.units[_selected_unit_id] as Dictionary
	var udef: Dictionary = r.get_unit(str(u["type_id"]))
	if _split_single_unit or str(udef.get("role", "combat")) == "civilian":
		return [_selected_unit_id]
	var ids: Array[String] = [_selected_unit_id]
	var pos: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
	for co: Dictionary in st.get_combat_units_at(pos, r, _human_nid):
		var cid: String = str(co["id"])
		if cid != _selected_unit_id and float(co.get("moves_left", 0.0)) > 0.001 and not bool(co.get("acted_this_turn", false)):
			ids.append(cid)
	return ids


func _execute_pending_move() -> void:
	if _preview_move_cell.x < 0 or _selected_unit_id.is_empty():
		return
	var st: GameState = AppState.engine.state
	var r: Ruleset = AppState.ruleset
	if not st.units.has(_selected_unit_id):
		_clear_move_preview()
		return
	var target: Vector2i = _preview_move_cell
	var u: Dictionary = st.units[_selected_unit_id] as Dictionary
	var is_civ: bool = str(r.get_unit(str(u["type_id"])).get("role", "combat")) == "civilian"
	var mres: Dictionary
	if not is_civ and not _split_single_unit:
		var army_ids: Array[String] = _get_active_attacker_ids()
		if army_ids.size() > 1:
			mres = AppState.engine.dispatch({"type": "move_army", "unit_ids": army_ids, "x": target.x, "y": target.y})
		else:
			mres = AppState.engine.dispatch({"type": "move_unit", "unit_id": _selected_unit_id, "x": target.x, "y": target.y})
	else:
		mres = AppState.engine.dispatch({"type": "move_unit", "unit_id": _selected_unit_id, "x": target.x, "y": target.y})

	_preview_move_cell = Vector2i(-1, -1)
	_preview_path.clear()
	if bool(mres["ok"]):
		_sfx.play("move")
		AppState.trigger_haptic(12, 0.42)
		_selected_cell = target
		_handle_command_result(mres, "Moved")
	else:
		hud.show_toast(str(mres["error"]))
		_sync_all()


func _execute_pending_waypoint() -> void:
	if _preview_waypoint_cell.x < 0 or _selected_unit_id.is_empty():
		return
	var st: GameState = AppState.engine.state
	var r: Ruleset = AppState.ruleset
	if not st.units.has(_selected_unit_id):
		_clear_move_preview()
		return
	var target: Vector2i = _preview_waypoint_cell
	_preview_waypoint_cell = Vector2i(-1, -1)
	_preview_waypoint_path.clear()

	var sel_u: Dictionary = st.units[_selected_unit_id] as Dictionary
	var is_civ: bool = str(r.get_unit(str(sel_u["type_id"])).get("role", "combat")) == "civilian"
	var res: Dictionary
	var army_cnt: int = 1
	if not is_civ and not _split_single_unit:
		var pos: Vector2i = Vector2i(int(sel_u["x"]), int(sel_u["y"]))
		var stack_ids: Array[String] = []
		for co: Dictionary in st.get_combat_units_at(pos, r, _human_nid):
			stack_ids.append(str(co["id"]))
		if stack_ids.size() > 1:
			army_cnt = stack_ids.size()
			res = AppState.engine.dispatch({
				"type": "set_army_move_target",
				"unit_ids": stack_ids,
				"x": target.x,
				"y": target.y,
			})
		else:
			res = AppState.engine.dispatch({
				"type": "set_unit_move_target",
				"unit_id": _selected_unit_id,
				"x": target.x,
				"y": target.y,
			})
	else:
		res = AppState.engine.dispatch({
			"type": "set_unit_move_target",
			"unit_id": _selected_unit_id,
			"x": target.x,
			"y": target.y,
		})

	if bool(res["ok"]):
		_sfx.play("move")
		AppState.trigger_haptic(12, 0.42)
		if AppState.engine.state.units.has(_selected_unit_id):
			var u_now: Dictionary = AppState.engine.state.units[_selected_unit_id] as Dictionary
			_selected_cell = Vector2i(int(u_now["x"]), int(u_now["y"]))
		var wp_msg: String = "🚩 Army (%d units) marching → (%d,%d)" % [army_cnt, target.x, target.y] if army_cnt > 1 else "🚩 Waypoint set → (%d,%d)" % [target.x, target.y]
		_handle_command_result(res, wp_msg)
	else:
		hud.show_toast(str(res["error"]))
		_sync_all()


func _on_inspect_preview_tile_requested(cell: Vector2i) -> void:
	_clear_move_preview(false)
	_select_cell_and_unit(cell, "")


func _clear_move_preview(refresh_view: bool = true) -> void:
	_preview_move_cell = Vector2i(-1, -1)
	_preview_path.clear()
	_preview_waypoint_cell = Vector2i(-1, -1)
	_preview_waypoint_path.clear()
	if refresh_view:
		_select_cell_and_unit(_selected_cell, _selected_unit_id)


func _select_cell_and_unit(cell: Vector2i, unit_id: String) -> void:
	_selected_cell = cell
	_selected_unit_id = unit_id
	_reachable.clear()
	_attackable.clear()
	_preview_move_cell = Vector2i(-1, -1)
	_preview_path.clear()
	_preview_waypoint_cell = Vector2i(-1, -1)
	_preview_waypoint_path.clear()

	var st: GameState = AppState.engine.state
	var r: Ruleset = AppState.ruleset
	var unit: Dictionary = {}
	var active_wp_path: Array[Vector2i] = []
	if not unit_id.is_empty() and st.units.has(unit_id):
		unit = st.units[unit_id] as Dictionary
		if str(unit["nation_id"]) == _human_nid and st.get_active_nation_id() == _human_nid:
			var is_civ: bool = str(r.get_unit(str(unit["type_id"])).get("role", "combat")) == "civilian"
			if not is_civ and not _split_single_unit:
				var army_ids: Array[String] = _get_active_attacker_ids()
				_reachable = HexPathfinder.get_army_reachable_tiles(st, r, army_ids) if army_ids.size() > 1 else HexPathfinder.get_reachable_tiles(st, r, unit)
			else:
				_reachable = HexPathfinder.get_reachable_tiles(st, r, unit)
			_attackable = _compute_attackable_cells(unit)
			var mt: Array = unit.get("move_target", []) as Array
			if mt.size() == 2:
				active_wp_path = HexPathfinder.find_multi_turn_path(st, r, unit, Vector2i(int(mt[0]), int(mt[1])), true, 36)

	map_view.set_selection(_selected_cell, _selected_unit_id, _reachable, _attackable, _preview_move_cell, _preview_path, _buyable, _buyable_costs, active_wp_path)
	var city: Dictionary = st.get_city_at(cell) if cell.x >= 0 else {}
	hud.show_tile_context(cell, unit, city)


func _compute_attackable_cells(unit: Dictionary) -> Array[Vector2i]:
	var targets: Array[Vector2i] = []
	if float(unit["moves_left"]) <= 0.001 or bool(unit.get("acted_this_turn", false)):
		return targets
	var st: GameState = AppState.engine.state
	var r: Ruleset = AppState.ruleset
	var eff_str: float = CommandProcessor.get_effective_unit_stat(st, r, unit, "strength")
	var eff_rng: float = CommandProcessor.get_effective_unit_stat(st, r, unit, "ranged_strength")
	if eff_str <= 0.0 and eff_rng <= 0.0:
		return targets
	var rng: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(st, r, unit, "range"))))
	if not _split_single_unit:
		for co: Dictionary in st.get_combat_units_at(Vector2i(int(unit["x"]), int(unit["y"])), r, _human_nid):
			if float(co.get("moves_left", 0.0)) > 0.001 and not bool(co.get("acted_this_turn", false)):
				rng = maxi(rng, int(round(CommandProcessor.get_effective_unit_stat(st, r, co, "range"))))
	var pos: Vector2i = Vector2i(int(unit["x"]), int(unit["y"]))
	for c: Vector2i in HexMath.get_spiral(pos, rng, st.map_width, st.map_height, st.wrap_x, st.wrap_y):
		if c == pos:
			continue
		if not st.get_enemy_units_at(c, _human_nid).is_empty():
			targets.append(c)
			continue
		var city: Dictionary = st.get_city_at(c)
		if not city.is_empty() and str(city["nation_id"]) != _human_nid and not st.are_allied(_human_nid, str(city["nation_id"])):
			targets.append(c)
	return targets


func _on_city_buy_tile_mode_requested(city_id: String) -> void:
	_enter_buy_tile_mode(city_id, true)


func _enter_buy_tile_mode(city_id: String, announce: bool = true) -> void:
	var st: GameState = AppState.engine.state
	if not st.cities.has(city_id):
		return
	var city: Dictionary = st.cities[city_id] as Dictionary
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var cost_map: Dictionary = CommandProcessor.get_buyable_tiles_with_costs(st, AppState.ruleset, city_id)
	if cost_map.is_empty():
		if announce:
			hud.show_toast("No adjacent tiles available to buy.")
		return
	var candidates: Array[Vector2i] = []
	for cell_v: Variant in cost_map.keys():
		candidates.append(cell_v as Vector2i)
	_buy_tile_city_id = city_id
	_rally_city_id = ""
	_buyable = candidates
	_buyable_costs = cost_map
	_selected_cell = cpos
	_selected_unit_id = ""
	_reachable.clear()
	_attackable.clear()
	map_view.set_selection(cpos, "", {}, [], Vector2i(-1, -1), [], _buyable, _buyable_costs)
	hud.show_buy_tile_context(city_id, _buyable_costs)
	if announce:
		hud.show_toast("Tap a highlighted border hex to buy it (Gold = affordable, Red = need more 🪙).")


func _on_city_bombard_mode_requested(city_id: String) -> void:
	var st: GameState = AppState.engine.state
	if not st.cities.has(city_id):
		return
	var city: Dictionary = st.cities[city_id] as Dictionary
	var cstats: Dictionary = CommandProcessor.get_city_combat_stats(st, AppState.ruleset, city)
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var targets: Array[Vector2i] = []
	for c: Vector2i in HexMath.get_spiral(cpos, int(cstats["attack_range"]), st.map_width, st.map_height, st.wrap_x, st.wrap_y):
		if not st.get_enemy_units_at(c, _human_nid).is_empty():
			targets.append(c)
	if targets.is_empty():
		hud.show_toast("No enemies within bombardment range.")
		return
	_bombard_city_id = city_id
	_rally_city_id = ""
	_selected_unit_id = ""
	_reachable.clear()
	_attackable = targets
	map_view.set_selection(cpos, "", {}, targets)
	hud.show_toast("Tap a highlighted red hex to bombard.")


func _on_primary_fab_pressed() -> void:
	if _ai_turn_in_progress:
		return
	var st: GameState = AppState.engine.state
	var act: Dictionary = AppState.engine.get_next_pending_action(_human_nid)
	var kind: String = str(act.get("kind", "end_turn"))
	match kind:
		"victory":
			hud.open_victory_modal()
		"surrender_offer":
			_sfx.play("tap")
			hud.open_surrender_offer_modal()
		"dilemma":
			_sfx.play("tap")
			hud.open_dilemma_modal()
		"promote":
			_sfx.play("tap")
			var pos: Vector2i = act["cell"] as Vector2i
			_select_cell_and_unit(pos, str(act["unit_id"]))
			camera.focus_on(map_view.cell_to_world(pos))
			hud.open_promotion_modal(str(act["unit_id"]))
		"unit":
			_sfx.play("tap")
			var pos: Vector2i = act["cell"] as Vector2i
			_select_cell_and_unit(pos, str(act["unit_id"]))
			camera.focus_on(map_view.cell_to_world(pos))
		"city":
			_sfx.play("tap")
			var pos: Vector2i = act["cell"] as Vector2i
			_select_cell_and_unit(pos, "")
			camera.focus_on(map_view.cell_to_world(pos))
			hud.open_city_production_modal(str(act["city_id"]))
		"tech":
			_sfx.play("tap")
			hud.open_tech_modal()
		"policy":
			_sfx.play("tap")
			hud.open_policies_modal()
		_:
			_ai_turn_prev_turn = st.turn
			_ai_turn_prev_ev_count = st.turn_events.size()
			hud.clear_turn_alerts()
			var res: Dictionary = AppState.engine.dispatch({"type": "end_turn"})
			if not bool(res["ok"]):
				hud.show_toast(str(res["error"]))
				return
			_selected_unit_id = ""
			_bombard_city_id = ""
			_buy_tile_city_id = ""
			_rally_city_id = ""
			_buyable.clear()
			_buyable_costs.clear()
			_reachable.clear()
			_attackable.clear()
			_preview_move_cell = Vector2i(-1, -1)
			_preview_path.clear()
			_preview_waypoint_cell = Vector2i(-1, -1)
			_preview_waypoint_path.clear()
			map_view.set_selection(Vector2i(-1, -1), "", {}, [], Vector2i(-1, -1), [], [], {}, [])
			if AppState.engine.has_pending_ai_turn():
				_ai_turn_in_progress = true
				_ai_step_safety = st.nation_order.size() + 4
				var ai_spd: String = _get_ai_turn_speed()
				hud.show_ai_turn_banner(AppState.engine.get_pending_ai_turn_info(_human_nid))
				if ai_spd == "instant":
					_ai_step_timer = 0.0
					_step_ai_turn_sequence()
				elif ai_spd == "fast":
					_ai_step_timer = 0.10
				else:
					_ai_step_timer = 0.22
			else:
				_finish_ai_turn_sequence()


func _get_ai_turn_speed() -> String:
	var spd: String = str(AppState.get_setting("ai_turn_speed", "normal"))
	if spd != "normal" and spd != "fast" and spd != "instant":
		return "normal"
	return spd


func _step_ai_turn_sequence() -> void:
	if _ai_step_safety <= 0 or not AppState.engine.has_pending_ai_turn():
		_finish_ai_turn_sequence()
		return
	var ai_spd: String = _get_ai_turn_speed()
	var st: GameState = AppState.engine.state

	# Instant mode: blitz through all non-player AI turns in one pass (0 delay, no non-human anims),
	# pausing briefly only when combat directly involves the human player's own units or cities!
	if ai_spd == "instant":
		while _ai_step_safety > 0 and AppState.engine.has_pending_ai_turn():
			_ai_step_safety -= 1
			var info_i: Dictionary = AppState.engine.get_pending_ai_turn_info(_human_nid)
			var evs_i: Array[Dictionary] = AppState.engine.step_single_ai_turn()
			var res_i: Dictionary = _play_visible_ai_events(evs_i, true)
			if bool(res_i.get("saw_human_combat", false)):
				map_view.sync_state(st, _human_nid)
				hud.sync_minimap(st, AppState.ruleset, _human_nid, map_view.get_map_world_rect())
				hud.show_ai_turn_banner(info_i, str(res_i.get("ticker", "")))
				_ai_step_timer = 0.62
				return
		_finish_ai_turn_sequence()
		return

	_ai_step_safety -= 1
	var info: Dictionary = AppState.engine.get_pending_ai_turn_info(_human_nid)
	hud.show_ai_turn_banner(info)
	var ai_events: Array[Dictionary] = AppState.engine.step_single_ai_turn()
	var play_res: Dictionary = _play_visible_ai_events(ai_events, false)
	var had_visible_combat: bool = bool(play_res.get("saw_combat", false))
	var ticker_s: String = str(play_res.get("ticker", ""))
	map_view.sync_state(st, _human_nid)
	hud.sync_minimap(st, AppState.ruleset, _human_nid, map_view.get_map_world_rect())
	var speed_mult: float = 0.48 if ai_spd == "fast" else 1.0
	if not AppState.engine.has_pending_ai_turn():
		if not ticker_s.is_empty():
			hud.set_ai_turn_ticker(ticker_s)
		_ai_step_timer = (0.72 if had_visible_combat else 0.18) * speed_mult
	else:
		# Update banner to the upcoming AI player after a brief beat so every player's turn is visually distinct!
		hud.show_ai_turn_banner(AppState.engine.get_pending_ai_turn_info(_human_nid), ticker_s)
		_ai_step_timer = (0.85 if had_visible_combat else 0.34) * speed_mult


func _play_visible_ai_events(events: Array[Dictionary], skip_non_human_anims: bool = false) -> Dictionary:
	var st: GameState = AppState.engine.state
	var saw_combat: bool = false
	var saw_human_combat: bool = false
	var ticker: String = ""
	for ev: Dictionary in events:
		var et: String = str(ev.get("type", ""))
		if et == "unit_moved":
			if skip_non_human_anims:
				continue
			var f_arr: Array = ev.get("from", []) as Array
			var t_arr: Array = ev.get("to", []) as Array
			if f_arr.size() == 2 and t_arr.size() == 2:
				var fc: Vector2i = Vector2i(int(f_arr[0]), int(f_arr[1]))
				var tc: Vector2i = Vector2i(int(t_arr[0]), int(t_arr[1]))
				if _is_cell_visible_to_human(st, fc) or _is_cell_visible_to_human(st, tc):
					map_view.play_unit_move_animation(str(ev.get("unit_id", "")), fc, tc)
		elif et == "combat_resolved":
			var tp: Array = ev.get("target_pos", []) as Array
			var ap: Array = ev.get("attacker_pos", tp) as Array
			if tp.size() == 2 and ap.size() == 2:
				var tc: Vector2i = Vector2i(int(tp[0]), int(tp[1]))
				var ac: Vector2i = Vector2i(int(ap[0]), int(ap[1]))
				var involves_human: bool = (
					str(ev.get("defender_nation_id", "")) == _human_nid
					or str(ev.get("attacker_nation_id", "")) == _human_nid
				)
				if involves_human:
					saw_human_combat = true
				var visible_hit: bool = involves_human or _is_cell_visible_to_human(st, tc) or _is_cell_visible_to_human(st, ac)
				if visible_hit and (involves_human or not skip_non_human_anims):
					saw_combat = true
					_play_combat_sfx_for_event(ev)
					var atk_cnt: int = int(ev.get("attacker_count", 1))
					if involves_human:
						camera.add_combat_shake(minf(1.0, 0.55 + 0.12 * float(maxi(0, atk_cnt - 1))))
						AppState.trigger_haptic(24, 0.78)
					map_view.play_unit_attack_animation(
						str(ev.get("attacker_id", "")),
						ac, tc,
						str(ev.get("defender_id", "")),
						bool(ev.get("is_ranged", false)),
						str(ev.get("attacker_type", "")),
						str(ev.get("attacker_nation_id", "")),
						(not bool(ev.get("is_ranged", false))) and int(ev.get("dmg_to_attacker", 0)) > 0
					)
					for sr_type: Variant in ev.get("support_ranged_types", []):
						map_view.spawn_support_volley(ac, tc, str(sr_type), str(ev.get("attacker_nation_id", "")))
					_spawn_combat_floating_feedback(ev, ac, tc)
					if ticker.is_empty():
						var dname: String = str(AppState.ruleset.get_unit(str(ev.get("defender_type", ""))).get("name", "Unit"))
						ticker = "⚔ Attacked %s (-%d HP)" % [dname, int(ev.get("dmg_to_defender", 0))]
		elif et == "city_combat_resolved":
			var tp2: Array = ev.get("target_pos", []) as Array
			var ap2: Array = ev.get("attacker_pos", tp2) as Array
			if tp2.size() == 2 and ap2.size() == 2:
				var tc2: Vector2i = Vector2i(int(tp2[0]), int(tp2[1]))
				var ac2: Vector2i = Vector2i(int(ap2[0]), int(ap2[1]))
				var cid2: String = str(ev.get("city_id", ""))
				var city_nid2: String = str(ev.get("city_nation_id", ev.get("defender_nation_id", "")))
				if city_nid2.is_empty() and st.cities.has(cid2):
					city_nid2 = str((st.cities[cid2] as Dictionary).get("nation_id", ""))
				var involves_human2: bool = (city_nid2 == _human_nid or str(ev.get("attacker_nation_id", "")) == _human_nid)
				if involves_human2:
					saw_human_combat = true
				var visible_hit2: bool = involves_human2 or _is_cell_visible_to_human(st, tc2) or _is_cell_visible_to_human(st, ac2)
				if visible_hit2 and (involves_human2 or not skip_non_human_anims):
					saw_combat = true
					_play_combat_sfx_for_event(ev)
					var atk_cnt2: int = int(ev.get("attacker_count", 1))
					if involves_human2:
						camera.add_combat_shake(minf(1.05, 0.65 + 0.12 * float(maxi(0, atk_cnt2 - 1))))
						AppState.trigger_haptic(26, 0.85)
					map_view.play_unit_attack_animation(
						str(ev.get("attacker_id", "")),
						ac2, tc2, "",
						bool(ev.get("is_ranged", false)),
						str(ev.get("attacker_type", "")),
						str(ev.get("attacker_nation_id", "")),
						false
					)
					for sr_type2: Variant in ev.get("support_ranged_types", []):
						map_view.spawn_support_volley(ac2, tc2, str(sr_type2), str(ev.get("attacker_nation_id", "")))
					_spawn_city_combat_floating_feedback(ev, ac2, tc2)
					if ticker.is_empty():
						var cname2: String = str(ev.get("city_name", "City")) if (_human_nid.is_empty() or st.has_met(_human_nid, city_nid2)) else "distant settlement"
						ticker = "⚔ Besieged %s (-%d HP)" % [cname2, int(ev.get("dmg_to_city", 0))]
		elif et == "war_declared":
			if str(ev.get("attacker_nation_id", "")) == _human_nid or str(ev.get("defender_nation_id", "")) == _human_nid:
				_sfx.play("war_horn")
		elif et == "first_contact":
			if str(ev.get("nation_a", "")) == _human_nid or str(ev.get("nation_b", "")) == _human_nid:
				_sfx.play("first_contact")
		elif et == "tech_completed":
			if str(ev.get("nation_id", "")) == _human_nid:
				_sfx.play("tech")
				var ad_t: Node = get_node_or_null("/root/AudioDirector")
				if ad_t != null:
					ad_t.call("set_era", str(ev.get("era_id", "ancient")))
		elif et == "city_grew":
			var cid_g: String = str(ev.get("city_id", ""))
			if st.cities.has(cid_g) and str((st.cities[cid_g] as Dictionary).get("nation_id", "")) == _human_nid:
				var cg: Dictionary = st.cities[cid_g] as Dictionary
				_sfx.play("grow")
				map_view.spawn_celebration_burst(Vector2i(int(cg["x"]), int(cg["y"])), Color(0.45, 0.96, 0.56), false)
		elif et == "building_completed":
			var cid_b: String = str(ev.get("city_id", ""))
			if st.cities.has(cid_b) and str((st.cities[cid_b] as Dictionary).get("nation_id", "")) == _human_nid:
				var cb: Dictionary = st.cities[cid_b] as Dictionary
				map_view.spawn_celebration_burst(Vector2i(int(cb["x"]), int(cb["y"])), Color(1.0, 0.86, 0.30), false)
		elif et == "wonder_completed":
			var w_nid: String = str(ev.get("nation_id", ""))
			if w_nid == _human_nid:
				_sfx.play("wonder")
				var wp_a: Array = ev.get("pos", []) as Array
				if wp_a.size() == 2:
					map_view.spawn_celebration_burst(Vector2i(int(wp_a[0]), int(wp_a[1])), Color(1.0, 0.88, 0.24), true)
			if ticker.is_empty():
				if _human_nid.is_empty() or st.has_met(_human_nid, w_nid):
					ticker = "🌟 Built %s" % str(ev.get("wonder_name", "World Wonder"))
				else:
					ticker = "🌟 %s built in a faraway land" % str(ev.get("wonder_name", "World Wonder"))
		elif et == "city_captured":
			var cp_arr: Array = ev.get("pos", []) as Array
			if cp_arr.size() == 2:
				var cpc: Vector2i = Vector2i(int(cp_arr[0]), int(cp_arr[1]))
				if _is_cell_visible_to_human(st, cpc) or str(ev.get("old_nation_id", "")) == _human_nid:
					map_view.spawn_floating_text(cpc, "🏛 CAPTURED!", Color(1.0, 0.72, 0.24))
					if ticker.is_empty():
						ticker = "🏛 Settlement captured!"
		elif et == "hero_spawned":
			if str(ev.get("nation_id", "")) == _human_nid:
				var hc: Vector2i = Vector2i(int(ev.get("x", 0)), int(ev.get("y", 0)))
				map_view.spawn_celebration_burst(hc, Color(1.0, 0.86, 0.24), true)
				map_view.spawn_floating_text(hc, "★ %s!" % str(ev.get("name", "Great Hero")), Color(1.0, 0.90, 0.28))
				if ticker.is_empty():
					ticker = "★ Great Hero %s arrived!" % str(ev.get("name", "Hero"))
		elif et == "natural_wonder_discovered":
			if str(ev.get("nation_id", "")) == _human_nid:
				var nwc: Vector2i = Vector2i(int(ev.get("x", 0)), int(ev.get("y", 0)))
				map_view.spawn_celebration_burst(nwc, Color(1.0, 0.88, 0.30), true)
				map_view.spawn_floating_text(nwc, "✨ %s!" % str(ev.get("name", "Wonder")), Color(1.0, 0.90, 0.34))
	return {"saw_combat": saw_combat, "saw_human_combat": saw_human_combat, "ticker": ticker}


func _spawn_combat_floating_feedback(ev: Dictionary, atk_cell: Vector2i, tgt_cell: Vector2i) -> void:
	var dmg_def: int = int(ev.get("dmg_to_defender", 0))
	var dmg_atk: int = int(ev.get("dmg_to_attacker", 0))
	var atk_cnt: int = int(ev.get("attacker_count", 1))
	if atk_cnt > 1:
		var army_tag: String = "⚔ COMBINED ARMS x%d!" % atk_cnt if bool(ev.get("has_combined_arms", false)) else "⚔ ARMY x%d!" % atk_cnt
		map_view.spawn_floating_text(atk_cell, army_tag, Color(1.0, 0.88, 0.34))
	if dmg_def > 0:
		map_view.spawn_floating_text(tgt_cell, "-%d" % dmg_def, Color(1.0, 0.34, 0.32))
	if bool(ev.get("defender_destroyed", false)):
		map_view.spawn_floating_text(tgt_cell, "☠ SLAIN!", Color(1.0, 0.80, 0.26))
	if dmg_atk > 0:
		map_view.spawn_floating_text(atk_cell, "-%d" % dmg_atk, Color(1.0, 0.56, 0.30))
	if bool(ev.get("attacker_destroyed", false)):
		map_view.spawn_floating_text(atk_cell, "☠ SLAIN!", Color(1.0, 0.42, 0.32))
	var atk_nid: String = str(ev.get("attacker_nation_id", ""))
	var def_nid: String = str(ev.get("defender_nation_id", ""))
	if atk_nid == _human_nid and not bool(ev.get("attacker_destroyed", false)):
		var axp: int = int(ev.get("attacker_xp_gain", 0))
		if axp > 0:
			map_view.spawn_floating_text(atk_cell, "+%d XP" % axp, Color(0.56, 0.88, 1.0))
		if bool(ev.get("attacker_leveled_up", false)):
			map_view.spawn_floating_text(atk_cell, "★ LEVEL UP!", Color(1.0, 0.90, 0.24))
	if def_nid == _human_nid and not bool(ev.get("defender_destroyed", false)):
		var dxp: int = int(ev.get("defender_xp_gain", 0))
		if dxp > 0:
			map_view.spawn_floating_text(tgt_cell, "+%d XP" % dxp, Color(0.56, 0.88, 1.0))
		if bool(ev.get("defender_leveled_up", false)):
			map_view.spawn_floating_text(tgt_cell, "★ LEVEL UP!", Color(1.0, 0.90, 0.24))


func _spawn_city_combat_floating_feedback(ev: Dictionary, atk_cell: Vector2i, tgt_cell: Vector2i) -> void:
	var dmg_c: int = int(ev.get("dmg_to_city", 0))
	var dmg_a: int = int(ev.get("dmg_to_attacker", 0))
	var atk_cnt: int = int(ev.get("attacker_count", 1))
	if atk_cnt > 1:
		var army_tag: String = "⚔ COMBINED SIEGE x%d!" % atk_cnt if bool(ev.get("has_combined_arms", false)) else "⚔ ARMY ASSAULT x%d!" % atk_cnt
		map_view.spawn_floating_text(atk_cell, army_tag, Color(1.0, 0.88, 0.34))
	if dmg_c > 0:
		map_view.spawn_floating_text(tgt_cell, "-%d" % dmg_c, Color(1.0, 0.44, 0.24))
	if dmg_a > 0:
		map_view.spawn_floating_text(atk_cell, "-%d" % dmg_a, Color(1.0, 0.56, 0.30))
	if bool(ev.get("attacker_destroyed", false)):
		map_view.spawn_floating_text(atk_cell, "☠ SLAIN!", Color(1.0, 0.42, 0.32))
	if str(ev.get("attacker_nation_id", "")) == _human_nid and not bool(ev.get("attacker_destroyed", false)):
		var axp: int = int(ev.get("attacker_xp_gain", 0))
		if axp > 0:
			map_view.spawn_floating_text(atk_cell, "+%d XP" % axp, Color(0.56, 0.88, 1.0))
		if bool(ev.get("attacker_leveled_up", false)):
			map_view.spawn_floating_text(atk_cell, "★ LEVEL UP!", Color(1.0, 0.90, 0.24))


func _is_cell_visible_to_human(st: GameState, cell: Vector2i) -> bool:
	if st == null or not st.is_valid_cell(cell):
		return false
	if _human_nid.is_empty():
		return true
	return (st.get_tile(cell).get("visible_by", []) as Array).has(_human_nid)


func _finish_ai_turn_sequence() -> void:
	_ai_turn_in_progress = false
	_ai_step_timer = 0.0
	hud.hide_ai_turn_banner()
	var st: GameState = AppState.engine.state
	AppState.save_current_game()
	_sfx.play("turn")
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null:
		ad.call("set_era", str((st.nations.get(_human_nid, {}) as Dictionary).get("era_id", "ancient")))
	_sync_all()
	if not st.winner_nation_id.is_empty():
		_sfx.play("victory" if st.winner_nation_id == _human_nid else "defeat")
		hud.open_victory_modal()
	else:
		var threatened: bool = _check_and_announce_rival_threats()
		var new_alerts: Array[Dictionary] = _collect_turn_start_alerts(_ai_turn_prev_turn, _ai_turn_prev_ev_count)
		hud.populate_turn_alerts(new_alerts)
		if not st.pending_surrender_offer.is_empty() and str(st.pending_surrender_offer.get("to_nation_id", "")) == _human_nid:
			hud.open_surrender_offer_modal()
		elif not AppState.engine.get_pending_dilemma(_human_nid).is_empty():
			hud.open_dilemma_modal()
		elif not threatened:
			hud.show_toast("%s %d started." % [AppState.ruleset.get_term("turn", "Turn"), st.turn])


func _collect_turn_start_alerts(prev_turn: int, prev_ev_count: int) -> Array[Dictionary]:
	var st: GameState = AppState.engine.state
	var start_i: int = prev_ev_count if prev_ev_count <= st.turn_events.size() else 0
	var out: Array[Dictionary] = []
	for i: int in range(start_i, st.turn_events.size()):
		var ev: Dictionary = st.turn_events[i]
		if prev_ev_count > st.turn_events.size() and int(ev.get("turn", 0)) < prev_turn:
			continue
		var enid: String = str(ev.get("nation_id", ""))
		if enid != _human_nid and enid != "global":
			continue
		out.append(ev)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _alert_priority(str(a.get("category", ""))) > _alert_priority(str(b.get("category", "")))
	)
	return out


static func _alert_priority(cat: String) -> int:
	match cat:
		"combat", "capture", "elimination":
			return 100
		"threat":
			return 95
		"hero":
			return 92
		"wonder":
			return 90
		"discovery":
			return 88
		"diplomacy":
			return 80
		"unit":
			return 75
		"tech":
			return 65
		"build":
			return 55
		"city":
			return 45
		_:
			return 20


func _check_and_announce_rival_threats() -> bool:
	var st: GameState = AppState.engine.state
	var threats: Array[Dictionary] = AppState.engine.get_rival_victory_threats(_human_nid)
	var urgent_msg: String = ""
	for t: Dictionary in threats:
		var lvl: String = str(t.get("alert_level", "none"))
		var pct: int = int(t.get("pct", 0))
		var tier_rank: int = 3 if lvl == "critical" else (2 if pct >= 70 else 1)
		var key: String = "%s|%s" % [str(t["nation_id"]), str(t["victory_id"])]
		if tier_rank > int(_notified_threat_tiers.get(key, 0)):
			_notified_threat_tiers[key] = tier_rank
			var ev_txt: String = "⚠ RIVAL THREAT: %s is %d%% toward %s (%s)!" % [
				str(t["nation_name"]), pct, str(t["victory_name"]), str(t["detail"]),
			]
			st.record_turn_event("global", "threat", ev_txt)
			if urgent_msg.is_empty():
				urgent_msg = "⚠ THREAT: %s is %d%% to %s! Tap 🌐 to track." % [
					str(t["nation_name"]), pct, str(t["victory_name"]),
				]
	if not urgent_msg.is_empty():
		hud.show_toast(urgent_msg, 5.5)
		return true
	return false


func _on_undo_requested() -> void:
	var res: Dictionary = AppState.engine.undo_last_action()
	if bool(res["ok"]):
		_sfx.play("tap")
		_selected_unit_id = ""
		_preview_move_cell = Vector2i(-1, -1)
		_preview_path.clear()
		_sync_all()
		hud.show_toast("Undid last action.")
	else:
		hud.show_toast(str(res["error"]))


func _on_army_split_mode_toggled() -> void:
	_split_single_unit = not _split_single_unit
	hud.set_split_mode(_split_single_unit)
	_select_cell_and_unit(_selected_cell, _selected_unit_id)


func _on_tech_selected(tech_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "set_research", "tech_id": tech_id})
	_handle_command_result(res, "Researching " + str(AppState.ruleset.get_tech(tech_id).get("name", tech_id)))


func _on_tech_path_selected(tech_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "set_research_path", "tech_id": tech_id})
	var tname: String = str(AppState.ruleset.get_tech(tech_id).get("name", tech_id))
	var steps: int = 1
	for ev: Dictionary in res.get("events", []):
		if str(ev.get("type", "")) == "research_path_set":
			steps = (ev.get("path", []) as Array).size()
	_handle_command_result(res, "🎯 Research Path set to %s (%d %s)" % [tname, steps, "tech" if steps == 1 else "techs"])


func _on_policy_selected(policy_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "adopt_policy", "policy_id": policy_id})
	_handle_command_result(res, "Adopted " + str(AppState.ruleset.get_policy(policy_id).get("name", policy_id)))


func _on_promotion_selected(unit_id: String, promotion_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "choose_promotion", "unit_id": unit_id, "promotion_id": promotion_id})
	_handle_command_result(res, "Promoted with " + str(AppState.ruleset.get_promotion(promotion_id).get("name", promotion_id)))


func _on_city_production_selected(city_id: String, item_type: String, item_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "set_city_production", "city_id": city_id, "item_type": item_type, "item_id": item_id})
	var iname: String = hud._format_prod_item_name(AppState.ruleset, {"item_type": item_type, "item_id": item_id})
	var verb: String = "Training" if item_type == "unit" else ("Building" if item_type == "building" else "Starting")
	_handle_command_result(res, "Now %s: %s" % [verb, iname])


func _on_city_queue_added(city_id: String, item_type: String, item_id: String) -> void:
	var st: GameState = AppState.engine.state
	var was_idle: bool = st.cities.has(city_id) and (st.cities[city_id] as Dictionary).get("current_production", {}).is_empty()
	var res: Dictionary = AppState.engine.dispatch({"type": "queue_city_production", "city_id": city_id, "item_type": item_type, "item_id": item_id})
	var iname: String = hud._format_prod_item_name(AppState.ruleset, {"item_type": item_type, "item_id": item_id})
	var toast_msg: String = "Added to queue: %s" % iname
	if bool(res.get("ok", false)) and st.cities.has(city_id):
		if was_idle:
			var verb: String = "Training" if item_type == "unit" else ("Building" if item_type == "building" else "Starting")
			toast_msg = "Now %s: %s" % [verb, iname]
		else:
			var q_arr: Array = (st.cities[city_id] as Dictionary).get("production_queue", []) as Array
			if item_type == "unit":
				var q_cnt: int = 0
				for qv: Variant in q_arr:
					var qd: Dictionary = qv as Dictionary
					if str(qd.get("item_type", "")) == "unit" and str(qd.get("item_id", "")) == item_id:
						q_cnt += 1
				toast_msg = "Queued: %s (x%d in queue)" % [iname, maxi(1, q_cnt)]
			else:
				toast_msg = "Queued: %s (#%d)" % [iname, maxi(1, q_arr.size())]
	_handle_command_result(res, toast_msg)


func _on_city_queue_removed(city_id: String, idx: int) -> void:
	var st: GameState = AppState.engine.state
	var rem_name: String = "item"
	if st.cities.has(city_id):
		var q_arr: Array = (st.cities[city_id] as Dictionary).get("production_queue", []) as Array
		if idx >= 0 and idx < q_arr.size():
			rem_name = hud._format_prod_item_name(AppState.ruleset, q_arr[idx] as Dictionary)
	var res: Dictionary = AppState.engine.dispatch({"type": "remove_queued_production", "city_id": city_id, "index": idx})
	_handle_command_result(res, "Removed from queue: %s" % rem_name)


func _on_city_rush_buy_requested(city_id: String, item_type: String, item_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "rush_buy", "city_id": city_id, "item_type": item_type, "item_id": item_id})
	var iname: String = hud._format_prod_item_name(AppState.ruleset, {"item_type": item_type, "item_id": item_id})
	_handle_command_result(res, "Rush-bought: %s!" % iname)


func _on_city_focus_selected(city_id: String, focus: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "set_city_focus", "city_id": city_id, "focus": focus})
	_handle_command_result(res, "City focus: " + focus.capitalize())


func _on_city_capture_decision_selected(city_id: String, mode: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "capture_city_decision", "city_id": city_id, "mode": mode})
	_handle_command_result(res, "Settlement set to " + mode.capitalize())


func _on_city_direct_improve_requested(cell: Vector2i, improvement_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "city_build_improvement", "x": cell.x, "y": cell.y, "improvement_id": improvement_id})
	_handle_command_result(res, "Built " + str(AppState.ruleset.get_improvement(improvement_id).get("name", improvement_id)))


func _on_inspect_city_requested(city_id: String) -> void:
	var st: GameState = AppState.engine.state
	if not st.cities.has(city_id):
		return
	var city: Dictionary = st.cities[city_id] as Dictionary
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	_sfx.play("tap")
	_select_cell_and_unit(cpos, "")


func _on_focus_city_grandeur_requested(city_id: String) -> void:
	var st: GameState = AppState.engine.state
	if not st.cities.has(city_id):
		return
	var city: Dictionary = st.cities[city_id] as Dictionary
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	_sfx.play("tap")
	camera.focus_on(map_view.cell_to_world(cpos))
	camera.set_semantic_tier("city")
	_select_cell_and_unit(cpos, "")
	hud.show_toast("🏙 %s — City Grandeur View (tap any building hex)" % str(city["name"]), 3.5)


func _on_found_city_requested(unit_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "found_city", "unit_id": unit_id})
	if bool(res["ok"]):
		_selected_unit_id = ""
	_handle_command_result(res, "Founded new %s!" % AppState.ruleset.get_term("city", "City"))


func _on_build_improvement_requested(unit_id: String, improvement_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "build_improvement", "unit_id": unit_id, "improvement_id": improvement_id})
	_handle_command_result(res, "Built " + str(AppState.ruleset.get_improvement(improvement_id).get("name", improvement_id)))


func _on_build_road_requested(unit_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "build_road", "unit_id": unit_id})
	_handle_command_result(res, "Road constructed.")


func _on_unit_stance_requested(unit_id: String, stance: String, apply_to_army: bool) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "set_unit_stance", "unit_id": unit_id, "stance": stance, "apply_to_army": apply_to_army})
	_handle_command_result(res, "Stance: " + stance.capitalize())


func _on_unit_sleep_requested(unit_id: String, sleeping: bool) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "set_unit_sleep", "unit_id": unit_id, "sleeping": sleeping})
	_handle_command_result(res, "💤 Unit sleeping (wakes if enemy nears)" if sleeping else "☀ Unit woken")
	if bool(res.get("ok", false)) and sleeping:
		_focus_next_ready_unit_if_any()


func _on_unit_skip_requested(unit_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "skip_unit_turn", "unit_id": unit_id})
	_handle_command_result(res, "⏭ Unit skipped for this turn")
	if bool(res.get("ok", false)):
		_focus_next_ready_unit_if_any()


func _on_unit_auto_explore_requested(unit_id: String, enabled: bool) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "set_unit_auto_explore", "unit_id": unit_id, "enabled": enabled})
	var msg: String = "🧭 Auto-Explore ON" if enabled else "⏹ Auto-Explore stopped"
	var still_exploring: bool = false
	if bool(res.get("ok", false)) and AppState.engine.state.units.has(unit_id):
		var u_now: Dictionary = AppState.engine.state.units[unit_id] as Dictionary
		_selected_cell = Vector2i(int(u_now["x"]), int(u_now["y"]))
		camera.focus_on(map_view.cell_to_world(_selected_cell))
		still_exploring = bool(u_now.get("auto_explore", false))
		if enabled and not still_exploring:
			msg = "✅ Reachable map already explored!"
			for ev: Dictionary in res.get("events", []):
				if str(ev.get("type", "")) == "unit_automation_paused":
					msg = "⚠ Auto-Explore paused — enemy right beside unit!"
					break
	_handle_command_result(res, msg)
	if enabled and still_exploring:
		_focus_next_ready_unit_if_any()


func _on_unit_cancel_waypoint_requested(unit_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "set_unit_move_target", "unit_id": unit_id, "x": -1, "y": -1})
	_handle_command_result(res, "🚩 Waypoint cancelled")


func _focus_next_ready_unit_if_any() -> void:
	var nxt: Dictionary = AppState.engine.get_next_actionable_unit(_human_nid)
	if not nxt.is_empty():
		var npos: Vector2i = Vector2i(int(nxt["x"]), int(nxt["y"]))
		camera.focus_on(map_view.cell_to_world(npos))
		_select_cell_and_unit(npos, str(nxt["id"]))


func _on_unit_upgrade_requested(unit_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "upgrade_unit", "unit_id": unit_id})
	_handle_command_result(res, "Unit upgraded!")


func _on_diplomacy_action_requested(action: String, target_nid: String) -> void:
	var res: Dictionary
	if action == "truce":
		res = AppState.engine.dispatch({"type": "propose_truce", "target_nation_id": target_nid, "turns": 10})
	elif action == "capitulate":
		res = AppState.engine.dispatch({"type": "demand_capitulation", "target_nation_id": target_nid})
	else:
		res = AppState.engine.dispatch({"type": "set_diplomacy", "target_nation_id": target_nid, "status": action})
	_handle_command_result(res, "Diplomacy updated.")


func _on_diplomacy_trade_requested(target_nid: String, deal_kind: String, resource_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({
		"type": "diplomacy_trade",
		"target_nation_id": target_nid,
		"deal_kind": deal_kind,
		"resource_id": resource_id,
	})
	var label_s: String = "Diplomatic trade completed!"
	if deal_kind == "gift_gold":
		label_s = "Sent 50🪙 diplomatic gift (+15 Opinion)!"
	elif deal_kind == "buy_resource":
		label_s = "Imported %s (10 Turns)!" % str(AppState.ruleset.get_resource(resource_id).get("name", resource_id))
	elif deal_kind == "sell_resource":
		label_s = "Exported %s (10 Turns)!" % str(AppState.ruleset.get_resource(resource_id).get("name", resource_id))
	_handle_command_result(res, label_s)


func _on_diplomacy_treaty_requested(treaty: String, target_nid: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({
		"type": "diplomacy_treaty",
		"target_nation_id": target_nid,
		"treaty": treaty,
	})
	var label_s: String = "Treaty signed!"
	if treaty == "open_borders":
		label_s = "🚪 Open Borders signed (20 Turns)!"
	elif treaty == "research_pact":
		label_s = "🔬 Research Pact signed (+15% Science, 25 Turns)!"
	elif treaty == "defensive_pact":
		label_s = "🛡 Defensive Pact signed (25 Turns)!"
	_handle_command_result(res, label_s)


func _on_city_governor_toggled(city_id: String, enabled: bool, personality_id: String = "") -> void:
	var res: Dictionary = AppState.engine.dispatch({
		"type": "city_set_governor",
		"city_id": city_id,
		"enabled": enabled,
		"personality_id": personality_id,
	})
	var gmsg: String = "🤖 City Governor OFF — manual control"
	if enabled:
		var pid: String = personality_id
		if pid.is_empty() and AppState.engine.state.cities.has(city_id):
			pid = str((AppState.engine.state.cities[city_id] as Dictionary).get("governor_personality", ""))
		var gdef: Dictionary = AppState.ruleset.get_governor(pid) if not pid.is_empty() else {}
		if not gdef.is_empty():
			gmsg = "%s %s appointed!" % [str(gdef.get("icon", "🏛")), str(gdef.get("name", pid.capitalize()))]
		else:
			gmsg = "🏛 City Governor ON — auto-manages idle queue"
	_handle_command_result(res, gmsg)


func _on_city_rally_mode_requested(city_id: String) -> void:
	var st: GameState = AppState.engine.state
	if not st.cities.has(city_id):
		return
	var city: Dictionary = st.cities[city_id] as Dictionary
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	_rally_city_id = city_id
	_buy_tile_city_id = ""
	_bombard_city_id = ""
	_buyable.clear()
	_buyable_costs.clear()
	_selected_cell = cpos
	_selected_unit_id = ""
	_reachable.clear()
	_attackable.clear()
	_preview_move_cell = Vector2i(-1, -1)
	_preview_path.clear()
	_preview_waypoint_cell = Vector2i(-1, -1)
	_preview_waypoint_path.clear()
	camera.focus_on(map_view.cell_to_world(cpos))
	map_view.set_selection(cpos, "", {}, [], Vector2i(-1, -1), [], [], {}, [])
	hud.show_rally_point_context(city_id)
	hud.show_toast("🚩 Tap any passable hex to set %s's Rally Point." % str(city["name"]), 3.5)


func _on_city_rally_cleared(city_id: String) -> void:
	_rally_city_id = ""
	var res: Dictionary = AppState.engine.dispatch({
		"type": "city_set_rally_point",
		"city_id": city_id,
		"clear": true,
	})
	_handle_command_result(res, "🚩 Rally Point cleared.")


func _on_unit_auto_improve_requested(unit_id: String, enabled: bool, priorities: Array) -> void:
	var res: Dictionary = AppState.engine.dispatch({
		"type": "set_unit_auto_improve",
		"unit_id": unit_id,
		"enabled": enabled,
		"priorities": priorities,
	})
	var msg: String = "⚙ Auto-Improve ON (inside borders)" if enabled else "⏹ Auto-Improve stopped"
	if bool(res.get("ok", false)) and AppState.engine.state.units.has(unit_id):
		var u_now: Dictionary = AppState.engine.state.units[unit_id] as Dictionary
		_selected_cell = Vector2i(int(u_now["x"]), int(u_now["y"]))
		camera.focus_on(map_view.cell_to_world(_selected_cell))
		for ev: Dictionary in res.get("events", []):
			var et: String = str(ev.get("type", ""))
			if et == "unit_auto_improve_finished":
				msg = "✅ All owned border tiles already improved!"
			elif et == "unit_auto_improve_paused":
				msg = "⚠ Auto-Improve paused — enemy right beside builder!"
	_handle_command_result(res, msg)
	if bool(res.get("ok", false)) and enabled and AppState.engine.state.units.has(unit_id):
		if bool((AppState.engine.state.units[unit_id] as Dictionary).get("auto_improve", false)):
			_focus_next_ready_unit_if_any()


func _on_hero_power_requested(unit_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({
		"type": "use_hero_power",
		"unit_id": unit_id,
	})
	_handle_command_result(res, "★ Hero Power unleashed!")


func _on_surrender_offer_answered(choice: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({
		"type": "resolve_surrender_offer",
		"choice": choice,
	})
	var smsg: String = "Surrender terms answered."
	match choice:
		"vassal":
			smsg = "👑 Rival bent the knee as your Vassal!"
		"city_peace":
			smsg = "🏛 City ceded & Peace Treaty signed!"
		"tribute_peace":
			smsg = "🪙 War Tribute paid & Peace Treaty signed!"
		"reject":
			smsg = "⚔ Rejected surrender — the campaign continues!"
	_handle_command_result(res, smsg)


func _on_city_template_applied(city_id: String, steps: Array) -> void:
	var res: Dictionary = AppState.engine.dispatch({
		"type": "city_apply_template",
		"city_id": city_id,
		"steps": steps,
	})
	var msg: String = "📋 Build Plan applied!"
	if bool(res.get("ok", false)):
		for ev: Dictionary in res.get("events", []):
			if str(ev.get("type", "")) == "template_applied":
				var added_n: int = (ev.get("added", []) as Array).size()
				var skipped_n: int = (ev.get("skipped", []) as Array).size()
				if added_n == 0 and skipped_n > 0:
					msg = "📋 No buildable items in Plan (%d skipped)" % skipped_n
				elif skipped_n > 0:
					msg = "📋 Queued %d items (%d skipped)" % [added_n, skipped_n]
				else:
					msg = "📋 Queued %d items from Build Plan!" % added_n
	_handle_command_result(res, msg)


func _on_city_sheet_camera_focus_requested(city_id: String, is_open: bool) -> void:
	if camera == null or map_view == null:
		return
	if is_open:
		var st: GameState = AppState.engine.state
		if st == null or not st.cities.has(city_id):
			return
		if not _city_sheet_cam_active:
			_city_sheet_saved_cam_pos = camera.position
			_city_sheet_cam_active = true
		var city: Dictionary = st.cities[city_id] as Dictionary
		var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
		var wpos: Vector2 = map_view.cell_to_world(cpos)
		var vp: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280.0, 720.0)
		if vp.x <= 100.0 or vp.y <= 100.0:
			vp = Vector2(1280.0, 720.0)
		var z: float = maxf(0.35, camera.zoom.x)
		var aspect: float = vp.x / maxf(1.0, vp.y)
		var cam_target: Vector2 = wpos + Vector2(vp.x * 0.25 / z, 0.0) if aspect >= 2.0 else wpos + Vector2(0.0, vp.y * 0.26 / z)
		camera.focus_on(cam_target, false)
	else:
		if _city_sheet_cam_active:
			_city_sheet_cam_active = false
			camera.focus_on(_city_sheet_saved_cam_pos, false)


func _on_map_lens_changed(lens_id: String) -> void:
	if map_view != null:
		map_view.set_map_lens(lens_id)
	_sfx.play("tap")
	AppState.trigger_haptic(8, 0.25)
	var labels: Dictionary = {
		"normal": "🗺 Map Lens: Normal",
		"resources": "💎 Resources Lens (Green = Improved, Gold = Unimproved)",
		"threat": "⚔ Threat Lens (Visible Enemy Attack Ranges)",
		"trade": "🐫 Trade Lens (Corridors & Met Trade Partners)",
		"stability": "⚖ Stability Lens (Golden / Stable / Unrest Cities)",
	}
	hud.show_toast(str(labels.get(lens_id, "👁 Map Lens: " + lens_id.capitalize())), 2.6)


func _on_establish_trade_route_requested(from_cid: String, to_cid: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({
		"type": "establish_trade_route",
		"from_city_id": from_cid,
		"to_city_id": to_cid,
	})
	_handle_command_result(res, "🐫 Trade route established!")


func _on_cancel_trade_route_requested(route_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({
		"type": "cancel_trade_route",
		"route_id": route_id,
	})
	_handle_command_result(res, "Trade route cancelled.")


func _on_trade_goods_requested(city_id: String, good_id: String, action: String, amount: int) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "trade_goods", "city_id": city_id, "good_id": good_id, "action": action, "amount": amount})
	_handle_command_result(res, "Trade completed.")


func _on_jump_to_cell_requested(cell: Vector2i) -> void:
	_sfx.play("tap")
	camera.focus_on(map_view.cell_to_world(cell))
	_select_cell_and_unit(cell, "")


func _on_jump_to_unit_requested(unit_id: String) -> void:
	var st: GameState = AppState.engine.state
	if not st.units.has(unit_id):
		return
	var u: Dictionary = st.units[unit_id] as Dictionary
	var pos: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
	_sfx.play("tap")
	camera.focus_on(map_view.cell_to_world(pos))
	_select_cell_and_unit(pos, unit_id)


func _on_setting_changed(key: String, value: Variant) -> void:
	if key == "sfx_enabled":
		_sfx.muted = not bool(value)
		if bool(value):
			_sfx.play("tap")
		hud.show_toast("Sound Effects: %s" % ("ON" if bool(value) else "OFF"))
	elif key in ["master_volume", "sfx_volume", "ambience_volume", "music_volume"]:
		_sfx.muted = not bool(AppState.get_setting("sfx_enabled", true))
		var ad: Node = get_node_or_null("/root/AudioDirector")
		if ad != null:
			ad.call("sync_from_settings")
	elif key == "reduce_motion":
		map_view.set_reduce_motion(bool(value))
		hud.show_toast("✨ Reduce Motion: %s" % ("ON" if bool(value) else "OFF"))
	elif key == "two_tap_move":
		if not bool(value) and _preview_move_cell.x >= 0:
			_clear_move_preview()
		hud.show_toast("2-Tap Move Confirm: %s" % ("ON" if bool(value) else "OFF (1-Tap Instant)"))
	elif key == "strict_undo":
		AppState.engine.strict_undo = bool(value)
		hud.refresh_top_bar()
		hud.show_toast("Strict Ironman Undo: %s" % ("ON" if bool(value) else "OFF"))
	elif key == "ui_scale":
		var sc: float = clampf(float(value), 0.85, 1.40)
		hud.apply_ui_scale(sc)
		hud.show_toast("UI Scale: %d%%" % int(roundf(sc * 100.0)))
	elif key == "hud_color_preset" or key == "hud_custom_color":
		hud.apply_hud_theme()
		var p_info: Dictionary = UITheme.get_preset_by_id(str(AppState.get_setting("hud_color_preset", "walnut")))
		var c_lbl: String = str(AppState.get_setting("hud_custom_color", "#382315")) if str(AppState.get_setting("hud_color_preset", "walnut")) == "custom" else str(p_info.get("name", "Dark Walnut"))
		hud.show_toast("🎨 HUD Palette: %s" % c_lbl)
	elif key == "ai_turn_speed":
		var sp_s: String = str(value)
		var lbl_s: String = "⏩ Instant" if sp_s == "instant" else ("⚡ 2× Fast" if sp_s == "fast" else "1× Normal")
		hud.show_toast("AI Turn Speed: %s" % lbl_s)
		if _ai_turn_in_progress and sp_s == "instant":
			_ai_step_timer = 0.0
			_step_ai_turn_sequence()
	elif key == "map_grid_mode":
		var g_s: String = str(value)
		map_view.set_map_grid_mode(g_s)
		hud.show_toast("🗺 Map Hex Grid: %s" % g_s.capitalize())
	elif key == "haptics_enabled":
		if bool(value):
			AppState.trigger_haptic(18, 0.6)
		hud.show_toast("📳 Haptics: %s" % ("ON" if bool(value) else "OFF"))


func _on_save_requested() -> void:
	if AppState.save_current_game():
		_sfx.play("tap")
		hud.show_toast("Quick autosave updated.")


func _on_save_slot_requested(slot_id: String, label: String) -> void:
	if AppState.save_to_slot(slot_id, label):
		hud.show_toast("Saved to %s!" % label)
	else:
		hud.show_toast("Could not save to %s." % label)


func _on_load_save_requested(path: String) -> void:
	if AppState.load_saved_game(path):
		AppState.show_resume_recap_on_enter = false
		get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")
	else:
		hud.show_toast("Failed to load save file.")


func _on_delete_save_requested(path: String) -> void:
	if AppState.delete_save(path):
		_sfx.play("tap")
		hud.show_toast("Save deleted.")


func _on_menu_requested() -> void:
	AppState.save_current_game()
	get_tree().change_scene_to_file("res://src/ui/main_menu.tscn")


func _on_dilemma_choice_selected(choice_index: int) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "choose_dilemma", "choice_index": choice_index})
	_handle_command_result(res, "Era Dilemma resolved.")


func _on_city_state_gift_requested(city_state_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "city_state_gift", "city_state_id": city_state_id})
	_handle_command_result(res, "Sent diplomatic gift to City-State (+25 Influence).")


func _on_city_state_annex_requested(city_state_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "city_state_annex", "city_state_id": city_state_id})
	_handle_command_result(res, "Peacefully annexed City-State into your empire!")


func _on_plunder_trade_route_requested(unit_id: String, route_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "plunder_trade_route", "unit_id": unit_id, "route_id": route_id})
	if bool(res.get("ok", false)):
		for ev: Dictionary in res.get("events", []):
			if str(ev.get("type", "")) == "trade_route_plundered":
				var pos_arr: Array = ev.get("pos", []) as Array
				if pos_arr.size() >= 2:
					map_view.spawn_floating_text(Vector2i(int(pos_arr[0]), int(pos_arr[1])), "+%dG RAIDED!" % int(ev.get("bounty", 40)), Color(1.0, 0.86, 0.25))
					map_view.spawn_celebration_burst(Vector2i(int(pos_arr[0]), int(pos_arr[1])), Color(1.0, 0.80, 0.22), false)
	_handle_command_result(res, "Plundered enemy trade caravan!")


func _on_deploy_spy_mission_requested(target_nation_id: String, target_city_id: String, mission_type: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({
		"type": "deploy_spy_mission",
		"target_nation_id": target_nation_id,
		"target_city_id": target_city_id,
		"mission_type": mission_type,
	})
	_handle_command_result(res, "Royal Agent dispatched on covert mission!")


func _on_cast_council_vote_requested(option_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "cast_council_vote", "option_id": option_id})
	_handle_command_result(res, "Council ballot cast!")


func _handle_command_result(res: Dictionary, ok_msg: String) -> void:
	if not bool(res["ok"]):
		_sfx.play("error")
		hud.show_toast(str(res["error"]))
		return
	var msg: String = ok_msg
	var captured_city_id: String = ""
	var played_sfx: bool = false
	for ev: Dictionary in res.get("events", []):
		var et: String = str(ev.get("type", ""))
		if et == "unit_moved":
			var f_arr: Array = ev.get("from", []) as Array
			var t_arr: Array = ev.get("to", []) as Array
			if f_arr.size() == 2 and t_arr.size() == 2:
				var dst_c: Vector2i = Vector2i(int(t_arr[0]), int(t_arr[1]))
				map_view.play_unit_move_animation(
					str(ev.get("unit_id", "")),
					Vector2i(int(f_arr[0]), int(f_arr[1])),
					dst_c
				)
				if not played_sfx and AppState.engine.state.is_valid_cell(dst_c):
					var dst_t: String = str(AppState.engine.state.get_tile(dst_c).get("terrain", ""))
					_sfx.play("move_naval" if (dst_t == "coast" or dst_t == "ocean") else "move")
					played_sfx = true
		elif et == "combat_resolved":
			msg = "Combat: dealt %d dmg, took %d dmg" % [int(ev["dmg_to_defender"]), int(ev["dmg_to_attacker"])]
			_play_combat_sfx_for_event(ev)
			played_sfx = true
			var atk_cnt: int = int(ev.get("attacker_count", 1))
			AppState.trigger_haptic(mini(42, 24 + 5 * maxi(0, atk_cnt - 1)), 0.88)
			camera.add_combat_shake(minf(1.15, 0.75 + 0.12 * float(maxi(0, atk_cnt - 1))))
			var tp: Array = ev.get("target_pos", [_selected_cell.x, _selected_cell.y]) as Array
			var ap: Array = ev.get("attacker_pos", [_selected_cell.x, _selected_cell.y]) as Array
			var tgt_cell: Vector2i = Vector2i(int(tp[0]), int(tp[1]))
			var atk_cell: Vector2i = Vector2i(int(ap[0]), int(ap[1]))
			map_view.play_unit_attack_animation(
				str(ev.get("attacker_id", "")),
				atk_cell,
				tgt_cell,
				str(ev.get("defender_id", "")),
				bool(ev.get("is_ranged", false)),
				str(ev.get("attacker_type", "")),
				str(ev.get("attacker_nation_id", "")),
				(not bool(ev.get("is_ranged", false))) and int(ev.get("dmg_to_attacker", 0)) > 0
			)
			for sr_t: Variant in ev.get("support_ranged_types", []):
				map_view.spawn_support_volley(atk_cell, tgt_cell, str(sr_t), str(ev.get("attacker_nation_id", "")))
			_spawn_combat_floating_feedback(ev, atk_cell, tgt_cell)
		elif et == "city_combat_resolved":
			msg = "Assault: dealt %d dmg (HP %d left)" % [int(ev["dmg_to_city"]), int(ev["city_hp_remaining"])]
			_play_combat_sfx_for_event(ev)
			played_sfx = true
			var atk_cnt_c: int = int(ev.get("attacker_count", 1))
			AppState.trigger_haptic(mini(44, 26 + 5 * maxi(0, atk_cnt_c - 1)), 0.90)
			camera.add_combat_shake(minf(1.20, 0.80 + 0.12 * float(maxi(0, atk_cnt_c - 1))))
			var tp: Array = ev.get("target_pos", [_selected_cell.x, _selected_cell.y]) as Array
			var ap: Array = ev.get("attacker_pos", [_selected_cell.x, _selected_cell.y]) as Array
			var tgt_cell: Vector2i = Vector2i(int(tp[0]), int(tp[1]))
			var atk_cell: Vector2i = Vector2i(int(ap[0]), int(ap[1]))
			map_view.play_unit_attack_animation(
				str(ev.get("attacker_id", "")),
				atk_cell,
				tgt_cell,
				"",
				bool(ev.get("is_ranged", false)),
				str(ev.get("attacker_type", "")),
				str(ev.get("attacker_nation_id", "")),
				false
			)
			for sr_tc: Variant in ev.get("support_ranged_types", []):
				map_view.spawn_support_volley(atk_cell, tgt_cell, str(sr_tc), str(ev.get("attacker_nation_id", "")))
			_spawn_city_combat_floating_feedback(ev, atk_cell, tgt_cell)
		elif et == "city_bombarded":
			_sfx.play("ranged_attack")
			played_sfx = true
			AppState.trigger_haptic(26, 0.80)
			camera.add_combat_shake(0.55)
			var tp_b: Array = ev.get("target_pos", [_selected_cell.x, _selected_cell.y]) as Array
			var tgt_b: Vector2i = Vector2i(int(tp_b[0]), int(tp_b[1]))
			var dmg_b: int = int(ev.get("damage", 0))
			map_view.spawn_floating_text(tgt_b, "-%d" % dmg_b, Color(1.0, 0.56, 0.24))
			var sp_hits: Array = ev.get("splash_hits", []) as Array
			for sh_v: Variant in sp_hits:
				var sh: Dictionary = sh_v as Dictionary
				var sp_p: Array = sh.get("pos", []) as Array
				if sp_p.size() == 2:
					map_view.spawn_floating_text(Vector2i(int(sp_p[0]), int(sp_p[1])), "-%d Splash" % int(sh.get("damage", 0)), Color(1.0, 0.72, 0.30))
			var rem_v: int = int(ev.get("attacks_remaining", 0))
			if rem_v > 0:
				msg = "City bombarded for -%d HP%s (%d volley left!)" % [dmg_b, (" (+%d splash)" % sp_hits.size()) if not sp_hits.is_empty() else "", rem_v]
			else:
				msg = "City bombarded for -%d HP%s." % [dmg_b, (" (+%d splash)" % sp_hits.size()) if not sp_hits.is_empty() else ""]
		elif et == "war_declared":
			_sfx.play("war_horn")
			played_sfx = true
		elif et == "first_contact":
			_sfx.play("first_contact")
			played_sfx = true
		elif et == "policy_adopted":
			_sfx.play("policy")
			played_sfx = true
		elif et == "tech_completed":
			_sfx.play("tech")
			played_sfx = true
			var ad_t: Node = get_node_or_null("/root/AudioDirector")
			if ad_t != null:
				ad_t.call("set_era", str(ev.get("era_id", "ancient")))
		elif et == "eureka_triggered":
			if str(ev.get("nation_id", "")) == _human_nid:
				msg = "⚡ Eureka! %s (-%d%% Science)" % [str(ev.get("tech_name", "Tech")), int(ev.get("discount_pct", 30))]
		elif et == "dilemma_resolved":
			if str(ev.get("nation_id", "")) == _human_nid:
				msg = "⚖ %s: %s" % [str(ev.get("choice_label", "Decree")), str(ev.get("summary", ""))]
				var st_c: GameState = AppState.engine.state
				var r_c: Ruleset = AppState.ruleset
				var ev_id: String = str(ev.get("dilemma_id", ""))
				var ev_def: Dictionary = r_c.get_cinematic_event(ev_id)
				var h_nat: Dictionary = st_c.nations.get(_human_nid, {}) as Dictionary
				var ndef_c: Dictionary = r_c.get_nation(_human_nid)
				var cap_name: String = str(h_nat.get("name", "the Capital"))
				for c_c: Dictionary in st_c.get_nation_cities(_human_nid):
					if bool(c_c.get("is_capital", false)):
						cap_name = str(c_c.get("name", cap_name))
						break
				var era_id_c: String = str(h_nat.get("era_id", "ancient"))
				var era_name_c: String = str(r_c.get_era(era_id_c).get("name", era_id_c.capitalize() + " Era"))
				var resolved_flavor: String = str(ev.get("flavor", ""))
				if resolved_flavor.is_empty():
					resolved_flavor = str(ev_def.get("flavor", ""))
				AppState.record_event_chronicle_entry({
					"event_id": ev_id,
					"title": str(ev.get("title", ev_def.get("title", ev_id))),
					"mysterious_title": str(ev.get("mysterious_title", ev_def.get("mysterious_title", ev_def.get("title", ev_id)))),
					"rarity": str(ev.get("rarity", ev_def.get("rarity", "common"))),
					"rarity_badge_text": str(ev.get("rarity_badge_text", "")),
					"is_hero_arrival": bool(ev.get("is_hero_arrival", ev_def.get("is_hero_arrival", false))),
					"hero_id": str(ev.get("hero_id", ev_def.get("hero_id", ""))),
					"arrival_chance_pct": float(ev.get("arrival_chance_pct", 0.0)),
					"scene_bg": str(ev.get("scene_bg", ev_def.get("scene_bg", ""))),
					"actor_id": str(ev_def.get("actor_id", "")),
					"actor_name": str(ev_def.get("actor_name", "Envoy")),
					"actor_role": str(ev_def.get("actor_role", "Petitioner")),
					"actor_quote": str(ev_def.get("actor_quote", "")),
					"flavor": resolved_flavor,
					"nation_id": _human_nid,
					"nation_name": str(h_nat.get("name", ndef_c.get("name", _human_nid))),
					"nation_color": str(ndef_c.get("color", "#facc15")),
					"leader_name": str(ndef_c.get("leader", "Your Sovereign")),
					"leader_title": str(ndef_c.get("leader_title", "")),
					"leader_portrait": str(ndef_c.get("portrait", "")),
					"capital_name": cap_name,
					"turn": st_c.turn,
					"era_name": era_name_c,
					"map_type": st_c.map_type,
					"map_size": "%dx%d" % [st_c.map_width, st_c.map_height],
					"difficulty_preset": st_c.difficulty_preset,
					"ai_count": WorldSystems.get_non_raider_ai_count(st_c),
					"choice_label": str(ev.get("choice_label", "")),
					"choice_tone": str(ev.get("choice_tone", "balanced")),
					"moral_mark": str(ev.get("moral_mark", "")),
					"chronicle_verb": str(ev.get("chronicle_verb", "")),
					"effect_summary": str(ev.get("summary", "")),
				})
		elif et == "hero_power_used":
			var hp_cell: Vector2i = Vector2i(int(ev.get("x", _selected_cell.x)), int(ev.get("y", _selected_cell.y)))
			var hp_vfx: String = str(ev.get("vfx", "gold_shockwave"))
			var hp_lbl: String = str(ev.get("power_id", "Hero Power")).replace("_", " ").capitalize()
			map_view.spawn_hero_vfx(hp_cell, hp_vfx, hp_lbl)
			AppState.trigger_haptic(34, 0.90)
			if not str(ev.get("summary", "")).is_empty():
				msg = str(ev.get("summary", msg))
		elif et == "hero_spawned":
			if str(ev.get("nation_id", "")) == _human_nid:
				var hs_cell: Vector2i = Vector2i(int(ev.get("x", 0)), int(ev.get("y", 0)))
				var hs_name: String = str(ev.get("name", "Great Hero"))
				var hs_uid: String = str(ev.get("unit_id", ""))
				map_view.spawn_celebration_burst(hs_cell, Color(1.0, 0.84, 0.22), true)
				map_view.spawn_floating_text(hs_cell, "★ %s!" % hs_name, Color(1.0, 0.90, 0.28))
				AppState.trigger_haptic(38, 0.95)
				msg = "★ Great Hero %s joined your empire!" % hs_name
				if not hs_uid.is_empty():
					_selected_cell = hs_cell
					_selected_unit_id = hs_uid
				# Frame the newly spawned Hero unobstructed in the open viewport above the bottom drawer
				camera.focus_on(map_view.cell_to_world(hs_cell) + Vector2(0.0, 36.0))
		elif et == "natural_wonder_discovered":
			if str(ev.get("nation_id", "")) == _human_nid:
				var nw_cell: Vector2i = Vector2i(int(ev.get("x", 0)), int(ev.get("y", 0)))
				var nw_name: String = str(ev.get("name", "Natural Wonder"))
				map_view.spawn_celebration_burst(nw_cell, Color(1.0, 0.86, 0.26), true)
				map_view.spawn_floating_text(nw_cell, "✨ %s!" % nw_name, Color(1.0, 0.92, 0.34))
		elif et == "tile_bought" or et == "diplomacy_trade_completed" or et == "trade_route_established":
			_sfx.play("coin")
			played_sfx = true
		elif et == "building_completed":
			var bcid: String = str(ev.get("city_id", ""))
			if AppState.engine.state.cities.has(bcid):
				var bc: Dictionary = AppState.engine.state.cities[bcid] as Dictionary
				map_view.spawn_celebration_burst(Vector2i(int(bc["x"]), int(bc["y"])), Color(1.0, 0.86, 0.30), false)
		elif et == "yield_gained":
			var yg_amt: int = int(ev.get("amount", 0))
			if yg_amt > 0 and str(ev.get("nation_id", "")) == _human_nid:
				if not played_sfx:
					_sfx.play("coin")
					played_sfx = true
				var yp_arr: Array = ev.get("pos", [_selected_cell.x, _selected_cell.y]) as Array
				var yc: Vector2i = Vector2i(int(yp_arr[0]), int(yp_arr[1]))
				if yc.x >= 0:
					var yid_g: String = str(ev.get("yield", "gold"))
					var yic_g: String = "🪙" if (yid_g == "gold" or yid_g == AppState.ruleset.get_yield_id_for_role("currency", "gold")) else str(AppState.ruleset.get_yield(yid_g).get("icon", "✦"))
					map_view.spawn_floating_text(yc, "+%d %s" % [yg_amt, yic_g], Color(1.0, 0.88, 0.24))
		elif et == "improvement_built" or et == "road_built":
			var bp: Array = ev.get("pos", [_selected_cell.x, _selected_cell.y]) as Array
			if not str(ev.get("unit_id", "")).is_empty():
				map_view.play_unit_action_animation(
					str(ev.get("unit_id", "")),
					Vector2i(int(bp[0]), int(bp[1])),
					str(ev.get("unit_type", "")),
					str(ev.get("nation_id", ""))
				)
		elif et == "ruin_discovered":
			msg = "Ruin Discovered: %s!" % str(ev.get("reward", ""))
			_sfx.play("tech")
			played_sfx = true
			var rp: Array = ev.get("pos", [_selected_cell.x, _selected_cell.y]) as Array
			var rcell: Vector2i = Vector2i(int(rp[0]), int(rp[1]))
			map_view.spawn_floating_text(rcell, str(ev.get("reward", "Ruin!")), Color(1.0, 0.88, 0.25))
			map_view.spawn_celebration_burst(rcell, Color(1.0, 0.86, 0.28), false)
		elif et == "raider_camp_cleared":
			var gb: int = int(ev.get("gold_bounty", 35))
			var xb: int = int(ev.get("xp_bounty", 15))
			msg = "☠ Raider Camp Cleared! +%d🪙 & +%d XP" % [gb, xb]
			_sfx.play("coin")
			played_sfx = true
			AppState.trigger_haptic(38, 0.95)
			var cp_arr: Array = ev.get("pos", [_selected_cell.x, _selected_cell.y]) as Array
			var ccell: Vector2i = Vector2i(int(cp_arr[0]), int(cp_arr[1]))
			map_view.spawn_floating_text(ccell, "☠ +%d🪙 +%dXP" % [gb, xb], Color(1.0, 0.86, 0.22))
			map_view.spawn_celebration_burst(ccell, Color(1.0, 0.72, 0.22), false)
		elif et == "city_founded":
			_sfx.play("found")
			played_sfx = true
			AppState.trigger_haptic(38, 0.95)
			var p: Array = ev.get("pos", [0, 0]) as Array
			var fcell: Vector2i = Vector2i(int(p[0]), int(p[1]))
			map_view.spawn_floating_text(fcell, str(ev.get("name", "Founded!")), Color(0.45, 0.95, 0.55))
			map_view.spawn_celebration_burst(fcell, Color(0.45, 0.96, 0.58), false)
		elif et == "city_captured":
			msg = "Captured settlement!"
			captured_city_id = str(ev.get("city_id", ""))
			_sfx.play("victory")
			played_sfx = true
			AppState.trigger_haptic(38, 0.95)
			var cpos_arr: Array = ev.get("pos", [_selected_cell.x, _selected_cell.y]) as Array
			if cpos_arr.size() == 2 and int(cpos_arr[0]) >= 0:
				var cap_c: Vector2i = Vector2i(int(cpos_arr[0]), int(cpos_arr[1]))
				map_view.spawn_floating_text(cap_c, "🏛 CAPTURED!", Color(1.0, 0.88, 0.24))
				map_view.spawn_celebration_burst(cap_c, Color(1.0, 0.86, 0.26), true)
		elif et == "nation_capitulated":
			msg = "Rival capitulated as Tributary Vassal!"
			_sfx.play("victory")
			played_sfx = true
		elif et == "unit_upgraded":
			_sfx.play("promotion")
			played_sfx = true
			var to_nm: String = str(ev.get("to_name", ev.get("to_type", "Unit")))
			var u_str: int = int(ev.get("strength", 0))
			var u_rng: int = int(ev.get("ranged_strength", 0))
			var stat_s: String = "⚔%d" % u_str if u_rng <= 0 else "⚔%d/🏹%d" % [u_str, u_rng]
			var promos_arr: Array = ev.get("promotions", []) as Array
			var p_tags: PackedStringArray = PackedStringArray()
			for pv: Variant in promos_arr:
				var pd: Dictionary = pv as Dictionary
				var pdesc: String = str(pd.get("description", ""))
				p_tags.append("%s (%s)" % [str(pd.get("name", "")), pdesc] if not pdesc.is_empty() else str(pd.get("name", "")))
			msg = "⬆ Upgraded to %s (%s, 🏃%.0f)%s" % [
				to_nm, stat_s, float(ev.get("max_moves", 2.0)),
				(" • ★ %s" % ", ".join(p_tags)) if not p_tags.is_empty() else "",
			]
			var up_arr: Array = ev.get("pos", [_selected_cell.x, _selected_cell.y]) as Array
			var up_c: Vector2i = Vector2i(int(up_arr[0]), int(up_arr[1]))
			var ft_txt: String = "⬆ %s ★%d" % [to_nm, promos_arr.size()] if not promos_arr.is_empty() else "⬆ %s" % to_nm
			map_view.spawn_floating_text(up_c, ft_txt, Color(0.98, 0.86, 0.28))
			map_view.spawn_celebration_burst(up_c, Color(0.98, 0.86, 0.28), false)
		elif et == "unit_promoted":
			_sfx.play("promotion")
			played_sfx = true
			var pr_arr: Array = ev.get("pos", [_selected_cell.x, _selected_cell.y]) as Array
			var pr_cell: Vector2i = Vector2i(int(pr_arr[0]), int(pr_arr[1])) if pr_arr.size() == 2 else _selected_cell
			var pr_nm: String = str(ev.get("promotion_name", "Promoted"))
			if pr_cell.x >= 0:
				map_view.spawn_floating_text(pr_cell, "★ %s!" % pr_nm, Color(1.0, 0.90, 0.24))
				map_view.spawn_celebration_burst(pr_cell, Color(1.0, 0.90, 0.28), false)
		elif et == "wonder_started":
			msg = "🌟 Began World Wonder: %s!" % str(ev.get("wonder_name", "Wonder"))
		elif et == "wonder_completed":
			msg = "🏆 Completed World Wonder: %s!" % str(ev.get("wonder_name", "Wonder"))
			_sfx.play("wonder")
			played_sfx = true
			AppState.trigger_haptic(38, 0.95)
			var wp_arr: Array = ev.get("pos", [_selected_cell.x, _selected_cell.y]) as Array
			var wcell: Vector2i = Vector2i(int(wp_arr[0]), int(wp_arr[1]))
			map_view.spawn_floating_text(wcell, "🌟 %s!" % str(ev.get("wonder_name", "Wonder")), Color(1.0, 0.90, 0.24))
			map_view.spawn_celebration_burst(wcell, Color(1.0, 0.88, 0.22), true)
		elif et == "unit_automation_paused" or et == "unit_auto_improve_paused":
			msg = "⚠ Auto-order paused (%s)" % str(ev.get("reason", "interrupted")).replace("_", " ")
		elif et == "victory_achieved":
			_sfx.play("victory" if str(ev.get("nation_id", "")) == _human_nid else "defeat")
			played_sfx = true
	if msg == ok_msg and not played_sfx:
		_sfx.play("tap")
		AppState.trigger_haptic(10, 0.35)
	if hud != null and hud.is_guided_tutorial_active():
		var gt_ev: GuidedTutorial = hud.get_guided_tutorial()
		if gt_ev != null:
			for ev2: Dictionary in res.get("events", []):
				var et2: String = str(ev2.get("type", ""))
				if et2 == "city_founded":
					gt_ev.mark_step_interactive_done("found_and_cities", "%s founded! Tap Next ▶ to continue." % AppState.ruleset.get_term("city", "City"))
				elif et2 == "unit_moved":
					gt_ev.mark_step_interactive_done("movement_and_explore", "Unit moved! Tap Next ▶ to continue.")
				elif et2 == "research_changed" or et2 == "research_path_set":
					gt_ev.mark_step_interactive_done("tech_btn", "%s selected! Tap Next ▶ to continue." % AppState.ruleset.get_term("tech", "Technology"))
	hud.show_toast(msg, 4.5 if msg.find("⬆ Upgraded") >= 0 else 3.2)
	_sync_all()
	if not AppState.engine.state.winner_nation_id.is_empty():
		hud.open_victory_modal()
	elif not captured_city_id.is_empty() and AppState.engine.state.cities.has(captured_city_id):
		hud.open_capture_decision_modal(captured_city_id)
	else:
		# If resolving a World Event summoned a Great Hero, immediately present its Mythic Hero Arrival Event!
		var chained_ev: Dictionary = AppState.engine.get_pending_dilemma(_human_nid)
		if not chained_ev.is_empty() and bool(chained_ev.get("is_hero_arrival", false)):
			hud.call_deferred("open_dilemma_modal")


func _sync_all() -> void:
	var st: GameState = AppState.engine.state
	map_view.sync_state(st, _human_nid)
	if not _selected_unit_id.is_empty() and not st.units.has(_selected_unit_id):
		_selected_unit_id = ""
	_select_cell_and_unit(_selected_cell, _selected_unit_id)
	hud.sync_minimap(st, AppState.ruleset, _human_nid, map_view.get_map_world_rect())
	hud.update_minimap_camera(camera.get_visible_world_rect())
	hud.refresh_top_bar()
