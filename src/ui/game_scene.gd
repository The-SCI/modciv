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


func _ready() -> void:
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
	map_view.sync_state(AppState.engine.state, _human_nid)
	camera.set_map_bounds(map_view.get_map_world_rect())
	camera.ui_block_check = hud.blocks_screen_point
	camera.zoom_changed.connect(_on_zoom_changed)

	hud.bind_engine(AppState.engine, _human_nid)
	hud.update_zoom_tier(camera.get_semantic_tier())
	map_view.set_semantic_zoom(camera.zoom.x, camera.get_semantic_tier())
	camera.camera_moved.connect(hud.update_minimap_camera)
	hud.minimap_jump_requested.connect(func(wp: Vector2) -> void: camera.focus_on(wp, true))
	hud.sync_minimap(AppState.engine.state, AppState.ruleset, _human_nid, map_view.get_map_world_rect())
	hud.update_minimap_camera(camera.get_visible_world_rect())

	camera.world_tapped.connect(_on_world_tapped)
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
	hud.zoom_in_requested.connect(func() -> void: camera.zoom_by(1.22))
	hud.zoom_out_requested.connect(func() -> void: camera.zoom_by(1.0 / 1.22))
	hud.zoom_tier_cycle_requested.connect(_on_zoom_tier_cycle)
	hud.yield_overlay_toggled.connect(_on_yield_overlay_toggled)
	hud.save_requested.connect(_on_save_requested)
	hud.save_slot_requested.connect(_on_save_slot_requested)
	hud.load_save_requested.connect(_on_load_save_requested)
	hud.delete_save_requested.connect(_on_delete_save_requested)
	hud.menu_requested.connect(_on_menu_requested)

	var first_unit: Dictionary = AppState.engine.get_next_actionable_unit(_human_nid)
	if not first_unit.is_empty():
		var pos: Vector2i = Vector2i(int(first_unit["x"]), int(first_unit["y"]))
		_select_cell_and_unit(pos, str(first_unit["id"]))
		camera.focus_on(map_view.cell_to_world(pos), true)

	if AppState.show_resume_recap_on_enter:
		AppState.show_resume_recap_on_enter = false
		hud.open_resume_recap_modal()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_or_deselect()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_handle_back_or_deselect()


func _handle_back_or_deselect() -> void:
	if hud != null and hud.modal_backdrop.visible:
		hud.close_modal()
		return
	if not _buy_tile_city_id.is_empty() or not _bombard_city_id.is_empty():
		_buy_tile_city_id = ""
		_bombard_city_id = ""
		_buyable.clear()
		_buyable_costs.clear()
		_select_cell_and_unit(_selected_cell, _selected_unit_id)
		return
	if _preview_move_cell.x >= 0 or _preview_waypoint_cell.x >= 0:
		_clear_move_preview()
		return
	if _selected_cell.x >= 0 or not _selected_unit_id.is_empty():
		_deselect_all()


func _deselect_all() -> void:
	_selected_cell = Vector2i(-1, -1)
	_selected_unit_id = ""
	_bombard_city_id = ""
	_buy_tile_city_id = ""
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


func _on_zoom_changed(new_zoom: float, tier: String) -> void:
	map_view.set_semantic_zoom(new_zoom, tier)
	hud.update_zoom_tier(tier)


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
	camera.set_semantic_tier(nxt)
	_sfx.play("tap")
	match nxt:
		"city":
			hud.show_toast("🏙 City Grandeur — Tap building hexes to inspect", 2.6)
		"tactical":
			hud.show_toast("🔍 Tactical Zoom — Tap owned tiles to lock citizens", 2.2)
		"atlas":
			hud.show_toast("🌍 Strategic Atlas — Tap rival borders for Diplomacy", 2.2)
		_:
			hud.show_toast("🗺 Regional Zoom", 1.6)


func _on_yield_overlay_toggled() -> void:
	map_view.set_yield_overlay(not map_view.show_yield_overlay)
	hud.update_yield_toggle(map_view.show_yield_overlay)


func _on_world_tapped(world_pos: Vector2) -> void:
	var cell: Vector2i = map_view.world_to_cell(world_pos)
	if cell.x < 0:
		_deselect_all()
		return

	var st: GameState = AppState.engine.state
	var r: Ruleset = AppState.ruleset

	# Strategic Atlas Zoom quick interaction: tapping a rival nation's territory opens Diplomacy!
	if camera.get_semantic_tier() == "atlas" and _buy_tile_city_id.is_empty() and _bombard_city_id.is_empty():
		var tile_owner: String = str(st.get_tile(cell).get("owner_nation_id", ""))
		if not tile_owner.is_empty() and tile_owner != _human_nid and (st.get_tile(cell)["explored_by"] as Array).has(_human_nid):
			_sfx.play("tap")
			hud.open_diplomacy_modal()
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

	# 3. Tactical Zoom Citizen Tile Lock Toggle when own city is selected (unimproved controlled tiles only; improvements are auto-worked!)
	if camera.get_semantic_tier() == "tactical" and _selected_cell.x >= 0 and _selected_unit_id.is_empty():
		var prev_city: Dictionary = st.get_city_at(_selected_cell)
		if not prev_city.is_empty() and str(prev_city["nation_id"]) == _human_nid and cell != _selected_cell and str(st.get_tile(cell).get("owner_nation_id", "")) == _human_nid:
			var tap_t: Dictionary = st.get_tile(cell)
			var is_auto_imp: bool = bool(r.config.get("auto_work_improvements", true)) and not str(tap_t.get("improvement", "")).is_empty()
			var max_inf: int = CommandProcessor.get_city_influence_radius(r, prev_city)
			if not is_auto_imp and HexMath.hex_distance_map(_selected_cell, cell, st.map_width, st.wrap_x) <= max_inf:
				var lres: Dictionary = AppState.engine.dispatch({"type": "toggle_city_tile_lock", "city_id": str(prev_city["id"]), "x": cell.x, "y": cell.y})
				if bool(lres["ok"]):
					_handle_command_result(lres, "Toggled citizen tile lock.")
					return

	# 4. Select friendly unit / city / tile — re-tapping same hex cycles units -> city -> Deselect!
	_clear_move_preview(false)
	_sfx.play("tap")
	var friendly: Array[Dictionary] = []
	for u: Dictionary in st.get_units_at(cell):
		if str(u["nation_id"]) == _human_nid:
			friendly.append(u)
	var own_city: Dictionary = st.get_city_at(cell)
	var has_own_city: bool = (not own_city.is_empty()) and str(own_city["nation_id"]) == _human_nid

	if cell == _selected_cell:
		if not friendly.is_empty():
			if _selected_unit_id.is_empty():
				# Was inspecting city directly -> deselect cleanly!
				_deselect_all()
				return
			var curr_idx: int = -1
			for i: int in range(friendly.size()):
				if str(friendly[i]["id"]) == _selected_unit_id:
					curr_idx = i
					break
			if curr_idx >= 0 and curr_idx + 1 < friendly.size():
				_select_cell_and_unit(cell, str(friendly[curr_idx + 1]["id"]))
				return
			elif has_own_city:
				_select_cell_and_unit(cell, "") # Cycle cleanly to direct city inspection!
				return
			else:
				_deselect_all() # Re-tapping last/only unit deselects it!
				return
		else:
			_deselect_all() # Re-tapping selected city or empty hex deselects it!
			return

	var next_uid: String = str(friendly[0]["id"]) if not friendly.is_empty() else ""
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
		_selected_cell = target
		_handle_command_result(mres, "Moved")
	else:
		hud.show_toast(str(mres["error"]))
		_sync_all()


func _execute_pending_waypoint() -> void:
	if _preview_waypoint_cell.x < 0 or _selected_unit_id.is_empty():
		return
	var target: Vector2i = _preview_waypoint_cell
	_preview_waypoint_cell = Vector2i(-1, -1)
	_preview_waypoint_path.clear()
	var res: Dictionary = AppState.engine.dispatch({
		"type": "set_unit_move_target",
		"unit_id": _selected_unit_id,
		"x": target.x,
		"y": target.y,
	})
	if bool(res["ok"]):
		_sfx.play("move")
		if AppState.engine.state.units.has(_selected_unit_id):
			var u_now: Dictionary = AppState.engine.state.units[_selected_unit_id] as Dictionary
			_selected_cell = Vector2i(int(u_now["x"]), int(u_now["y"]))
		_handle_command_result(res, "🚩 Waypoint set → (%d,%d)" % [target.x, target.y])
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
	for c: Vector2i in HexMath.get_spiral(pos, rng, st.map_width, st.map_height, st.wrap_x):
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
	for c: Vector2i in HexMath.get_spiral(cpos, int(cstats["attack_range"]), st.map_width, st.map_height, st.wrap_x):
		if not st.get_enemy_units_at(c, _human_nid).is_empty():
			targets.append(c)
	if targets.is_empty():
		hud.show_toast("No enemies within bombardment range.")
		return
	_bombard_city_id = city_id
	_selected_unit_id = ""
	_reachable.clear()
	_attackable = targets
	map_view.set_selection(cpos, "", {}, targets)
	hud.show_toast("Tap a highlighted red hex to bombard.")


func _on_primary_fab_pressed() -> void:
	var st: GameState = AppState.engine.state
	var act: Dictionary = AppState.engine.get_next_pending_action(_human_nid)
	var kind: String = str(act.get("kind", "end_turn"))
	match kind:
		"victory":
			hud.open_victory_modal()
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
			var prev_turn: int = st.turn
			var prev_ev_count: int = st.turn_events.size()
			hud.clear_turn_alerts()
			var res: Dictionary = AppState.engine.dispatch({"type": "end_turn"})
			if not bool(res["ok"]):
				hud.show_toast(str(res["error"]))
				return
			AppState.engine.run_ai_turns_until_human()
			AppState.save_current_game()
			_sfx.play("turn")
			_selected_unit_id = ""
			_bombard_city_id = ""
			_buy_tile_city_id = ""
			_buyable.clear()
			_buyable_costs.clear()
			_reachable.clear()
			_attackable.clear()
			_preview_move_cell = Vector2i(-1, -1)
			_preview_path.clear()
			_preview_waypoint_cell = Vector2i(-1, -1)
			_preview_waypoint_path.clear()
			_sync_all()
			if not st.winner_nation_id.is_empty():
				_sfx.play("victory" if st.winner_nation_id == _human_nid else "combat")
				hud.open_victory_modal()
			else:
				var threatened: bool = _check_and_announce_rival_threats()
				var new_alerts: Array[Dictionary] = _collect_turn_start_alerts(prev_turn, prev_ev_count)
				hud.populate_turn_alerts(new_alerts)
				if not threatened:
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
		"wonder":
			return 90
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
	_handle_command_result(res, "Production updated.")


func _on_city_queue_added(city_id: String, item_type: String, item_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "queue_city_production", "city_id": city_id, "item_type": item_type, "item_id": item_id})
	_handle_command_result(res, "Added to queue.")


func _on_city_queue_removed(city_id: String, idx: int) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "remove_queued_production", "city_id": city_id, "index": idx})
	_handle_command_result(res, "Removed from queue.")


func _on_city_rush_buy_requested(city_id: String, item_type: String, item_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "rush_buy", "city_id": city_id, "item_type": item_type, "item_id": item_id})
	_handle_command_result(res, "Rush-bought!")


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


func _on_save_requested() -> void:
	if AppState.save_current_game():
		_sfx.play("tap")
		hud.show_toast("Quick autosave updated.")


func _on_save_slot_requested(slot_id: String, label: String) -> void:
	if AppState.save_to_slot(slot_id, label):
		_sfx.play("found")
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


func _handle_command_result(res: Dictionary, ok_msg: String) -> void:
	if not bool(res["ok"]):
		hud.show_toast(str(res["error"]))
		return
	var msg: String = ok_msg
	var captured_city_id: String = ""
	for ev: Dictionary in res.get("events", []):
		var et: String = str(ev.get("type", ""))
		if et == "unit_moved":
			var f_arr: Array = ev.get("from", []) as Array
			var t_arr: Array = ev.get("to", []) as Array
			if f_arr.size() == 2 and t_arr.size() == 2:
				map_view.play_unit_move_animation(
					str(ev.get("unit_id", "")),
					Vector2i(int(f_arr[0]), int(f_arr[1])),
					Vector2i(int(t_arr[0]), int(t_arr[1]))
				)
		elif et == "combat_resolved":
			msg = "Combat: dealt %d dmg, took %d dmg" % [int(ev["dmg_to_defender"]), int(ev["dmg_to_attacker"])]
			_sfx.play("combat")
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
			map_view.spawn_floating_text(tgt_cell, "-%d HP" % int(ev["dmg_to_defender"]), Color(1.0, 0.35, 0.35))
		elif et == "city_combat_resolved":
			msg = "Assault: dealt %d dmg (HP %d left)" % [int(ev["dmg_to_city"]), int(ev["city_hp_remaining"])]
			_sfx.play("combat")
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
			map_view.spawn_floating_text(tgt_cell, "-%d HP" % int(ev["dmg_to_city"]), Color(1.0, 0.45, 0.25))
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
			_sfx.play("found")
			var rp: Array = ev.get("pos", [_selected_cell.x, _selected_cell.y]) as Array
			map_view.spawn_floating_text(Vector2i(int(rp[0]), int(rp[1])), str(ev.get("reward", "Ruin!")), Color(1.0, 0.88, 0.25))
		elif et == "raider_camp_cleared":
			var gb: int = int(ev.get("gold_bounty", 35))
			var xb: int = int(ev.get("xp_bounty", 15))
			msg = "☠ Raider Camp Cleared! +%d🪙 & +%d XP" % [gb, xb]
			_sfx.play("found")
			var cp_arr: Array = ev.get("pos", [_selected_cell.x, _selected_cell.y]) as Array
			map_view.spawn_floating_text(Vector2i(int(cp_arr[0]), int(cp_arr[1])), "☠ +%d🪙 +%dXP" % [gb, xb], Color(1.0, 0.86, 0.22))
		elif et == "city_founded":
			_sfx.play("found")
			var p: Array = ev.get("pos", [0, 0]) as Array
			map_view.spawn_floating_text(Vector2i(int(p[0]), int(p[1])), str(ev.get("name", "Founded!")), Color(0.45, 0.95, 0.55))
		elif et == "city_captured":
			msg = "Captured settlement!"
			captured_city_id = str(ev.get("city_id", ""))
			_sfx.play("victory")
		elif et == "nation_capitulated":
			msg = "Rival capitulated as Tributary Vassal!"
			_sfx.play("victory")
		elif et == "unit_upgraded":
			_sfx.play("found")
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
			var ft_txt: String = "⬆ %s ★%d" % [to_nm, promos_arr.size()] if not promos_arr.is_empty() else "⬆ %s" % to_nm
			map_view.spawn_floating_text(Vector2i(int(up_arr[0]), int(up_arr[1])), ft_txt, Color(0.98, 0.86, 0.28))
		elif et == "unit_promoted":
			_sfx.play("found")
		elif et == "wonder_started":
			msg = "🌟 Began World Wonder: %s!" % str(ev.get("wonder_name", "Wonder"))
			_sfx.play("found")
		elif et == "wonder_completed":
			msg = "🏆 Completed World Wonder: %s!" % str(ev.get("wonder_name", "Wonder"))
			_sfx.play("victory")
			var wp_arr: Array = ev.get("pos", [_selected_cell.x, _selected_cell.y]) as Array
			map_view.spawn_floating_text(Vector2i(int(wp_arr[0]), int(wp_arr[1])), "🌟 %s!" % str(ev.get("wonder_name", "Wonder")), Color(1.0, 0.90, 0.24))
		elif et == "unit_automation_paused":
			msg = "⚠ Auto-order paused (%s)" % str(ev.get("reason", "interrupted")).replace("_", " ")
		elif et == "victory_achieved":
			_sfx.play("victory" if str(ev.get("nation_id", "")) == _human_nid else "combat")
	if msg == ok_msg:
		_sfx.play("tap")
	hud.show_toast(msg, 4.5 if msg.find("⬆ Upgraded") >= 0 else 3.2)
	_sync_all()
	if not AppState.engine.state.winner_nation_id.is_empty():
		hud.open_victory_modal()
	elif not captured_city_id.is_empty() and AppState.engine.state.cities.has(captured_city_id):
		hud.open_capture_decision_modal(captured_city_id)


func _sync_all() -> void:
	var st: GameState = AppState.engine.state
	map_view.sync_state(st, _human_nid)
	if not _selected_unit_id.is_empty() and not st.units.has(_selected_unit_id):
		_selected_unit_id = ""
	_select_cell_and_unit(_selected_cell, _selected_unit_id)
	hud.sync_minimap(st, AppState.ruleset, _human_nid, map_view.get_map_world_rect())
	hud.update_minimap_camera(camera.get_visible_world_rect())
	hud.refresh_top_bar()
