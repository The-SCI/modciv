extends Node2D
## Active match controller wiring HexMapView, TouchCamera2D, GameHUD, and SimulationEngine
## including City Assault, City Bombardment, Diplomacy, Policies, Promotions, and Theme colors.

@onready var map_view: HexMapView = %HexMapView
@onready var camera: TouchCamera2D = %TouchCamera2D
@onready var hud: GameHUD = %GameHUD

var _human_nid: String = ""
var _selected_cell: Vector2i = Vector2i(-1, -1)
var _selected_unit_id: String = ""
var _bombard_city_id: String = ""
var _reachable: Dictionary = {}
var _attackable: Array[Vector2i] = []
var _sfx: SfxSynth


func _ready() -> void:
	_sfx = SfxSynth.new()
	add_child(_sfx)

	if AppState.engine == null or AppState.engine.state == null:
		var first_nid: String = str(AppState.ruleset.nations.keys()[0]) if not AppState.ruleset.nations.is_empty() else "aurelia"
		AppState.start_new_game(first_nid)

	RenderingServer.set_default_clear_color(AppState.ruleset.get_theme_color("background", Color(0.06, 0.09, 0.14)))

	_human_nid = _find_human_nation_id()
	map_view.initialize_ruleset(AppState.ruleset)
	map_view.sync_state(AppState.engine.state, _human_nid)
	camera.set_map_bounds(map_view.get_map_world_rect())

	hud.bind_engine(AppState.engine, _human_nid)
	camera.world_tapped.connect(_on_world_tapped)
	hud.primary_fab_pressed.connect(_on_primary_fab_pressed)
	hud.tech_selected.connect(_on_tech_selected)
	hud.policy_selected.connect(_on_policy_selected)
	hud.promotion_selected.connect(_on_promotion_selected)
	hud.diplomacy_changed.connect(_on_diplomacy_changed)
	hud.city_production_selected.connect(_on_city_production_selected)
	hud.city_bombard_mode_requested.connect(_on_city_bombard_mode_requested)
	hud.found_city_requested.connect(_on_found_city_requested)
	hud.build_improvement_requested.connect(_on_build_improvement_requested)
	hud.fortify_requested.connect(_on_fortify_requested)
	hud.trade_goods_requested.connect(_on_trade_goods_requested)
	hud.save_requested.connect(_on_save_requested)
	hud.menu_requested.connect(_on_menu_requested)

	var first_unit: Dictionary = AppState.engine.get_next_actionable_unit(_human_nid)
	if not first_unit.is_empty():
		var pos: Vector2i = Vector2i(int(first_unit["x"]), int(first_unit["y"]))
		_select_cell_and_unit(pos, str(first_unit["id"]))
		camera.focus_on(map_view.cell_to_world(pos), true)


func _find_human_nation_id() -> String:
	for nid: String in AppState.engine.state.nation_order:
		var n: Dictionary = AppState.engine.state.nations[nid] as Dictionary
		if not bool(n.get("is_ai", false)):
			return nid
	return AppState.engine.state.get_active_nation_id()


func _on_world_tapped(world_pos: Vector2) -> void:
	var cell: Vector2i = map_view.world_to_cell(world_pos)
	if cell.x < 0:
		return

	var st: GameState = AppState.engine.state

	# 0. City bombardment target selection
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

	# 1. Attack enemy unit or enemy city in range
	if not _selected_unit_id.is_empty() and st.units.has(_selected_unit_id):
		if _attackable.has(cell):
			var enemies: Array[Dictionary] = st.get_enemy_units_at(cell, _human_nid)
			if not enemies.is_empty():
				var ares: Dictionary = AppState.engine.dispatch({
					"type": "attack_unit",
					"attacker_id": _selected_unit_id,
					"defender_id": str(enemies[0]["id"]),
				})
				_handle_command_result(ares, "Attack")
				return
			var enemy_city: Dictionary = st.get_city_at(cell)
			if not enemy_city.is_empty() and str(enemy_city["nation_id"]) != _human_nid and not st.are_allied(_human_nid, str(enemy_city["nation_id"])):
				var cres: Dictionary = AppState.engine.dispatch({
					"type": "attack_city",
					"attacker_id": _selected_unit_id,
					"city_id": str(enemy_city["id"]),
				})
				_handle_command_result(cres, "Assaulted settlement!")
				return

		# 2. Move onto reachable hex
		if _reachable.has(cell):
			var mres: Dictionary = AppState.engine.dispatch({
				"type": "move_unit",
				"unit_id": _selected_unit_id,
				"x": cell.x,
				"y": cell.y,
			})
			if bool(mres["ok"]):
				_sfx.play("move")
				_select_cell_and_unit(cell, _selected_unit_id if st.units.has(_selected_unit_id) else "")
				_sync_all()
			else:
				hud.show_toast(str(mres["error"]))
			return

	# 3. Select friendly unit / city / tile
	var friendly: Array[Dictionary] = []
	for u: Dictionary in st.get_units_at(cell):
		if str(u["nation_id"]) == _human_nid:
			friendly.append(u)

	var next_uid: String = ""
	if not friendly.is_empty():
		if cell == _selected_cell and friendly.size() > 1:
			var curr_idx: int = -1
			for i: int in range(friendly.size()):
				if str(friendly[i]["id"]) == _selected_unit_id:
					curr_idx = i
					break
			next_uid = str(friendly[(curr_idx + 1) % friendly.size()]["id"])
		else:
			next_uid = str(friendly[0]["id"])

	_select_cell_and_unit(cell, next_uid)


func _select_cell_and_unit(cell: Vector2i, unit_id: String) -> void:
	_selected_cell = cell
	_selected_unit_id = unit_id
	_reachable.clear()
	_attackable.clear()

	var st: GameState = AppState.engine.state
	var unit: Dictionary = {}
	if not unit_id.is_empty() and st.units.has(unit_id):
		unit = st.units[unit_id] as Dictionary
		if str(unit["nation_id"]) == _human_nid and st.get_active_nation_id() == _human_nid:
			_reachable = HexPathfinder.get_reachable_tiles(st, AppState.ruleset, unit)
			_attackable = _compute_attackable_cells(unit)

	map_view.set_selection(_selected_cell, _selected_unit_id, _reachable, _attackable)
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
	if not st.winner_nation_id.is_empty():
		hud.open_victory_modal()
		return

	var next_unit: Dictionary = AppState.engine.get_next_actionable_unit(_human_nid)
	if not next_unit.is_empty():
		var pos: Vector2i = Vector2i(int(next_unit["x"]), int(next_unit["y"]))
		_select_cell_and_unit(pos, str(next_unit["id"]))
		camera.focus_on(map_view.cell_to_world(pos))
		return

	var nation: Dictionary = st.nations[_human_nid] as Dictionary
	if str(nation.get("current_tech_id", "")).is_empty() and not AppState.engine.get_available_techs(_human_nid).is_empty():
		hud.open_tech_modal()
		return

	var res: Dictionary = AppState.engine.dispatch({"type": "end_turn"})
	if not bool(res["ok"]):
		hud.show_toast(str(res["error"]))
		return
	AppState.engine.run_ai_turns_until_human()
	AppState.save_current_game()
	_sfx.play("turn")
	_selected_unit_id = ""
	_bombard_city_id = ""
	_reachable.clear()
	_attackable.clear()
	_sync_all()
	hud.show_toast("%s %d started." % [AppState.ruleset.get_term("turn", "Turn"), st.turn])


func _on_tech_selected(tech_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "set_research", "tech_id": tech_id})
	_handle_command_result(res, "Researching " + str(AppState.ruleset.get_tech(tech_id).get("name", tech_id)))


func _on_policy_selected(policy_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "adopt_policy", "policy_id": policy_id})
	_handle_command_result(res, "Adopted " + str(AppState.ruleset.get_policy(policy_id).get("name", policy_id)))


func _on_promotion_selected(unit_id: String, promotion_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "choose_promotion", "unit_id": unit_id, "promotion_id": promotion_id})
	_handle_command_result(res, "Promoted with " + str(AppState.ruleset.get_promotion(promotion_id).get("name", promotion_id)))


func _on_diplomacy_changed(target_nation_id: String, status: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "set_diplomacy", "target_nation_id": target_nation_id, "status": status})
	_handle_command_result(res, "Diplomacy updated: " + status.capitalize())


func _on_city_production_selected(city_id: String, item_type: String, item_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({
		"type": "set_city_production",
		"city_id": city_id,
		"item_type": item_type,
		"item_id": item_id,
	})
	_handle_command_result(res, "Production updated.")


func _on_found_city_requested(unit_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "found_city", "unit_id": unit_id})
	if bool(res["ok"]):
		_selected_unit_id = ""
	_handle_command_result(res, "Founded new %s!" % AppState.ruleset.get_term("city", "City"))


func _on_build_improvement_requested(unit_id: String, improvement_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({
		"type": "build_improvement",
		"unit_id": unit_id,
		"improvement_id": improvement_id,
	})
	_handle_command_result(res, "Built " + str(AppState.ruleset.get_improvement(improvement_id).get("name", improvement_id)))


func _on_fortify_requested(unit_id: String) -> void:
	var res: Dictionary = AppState.engine.dispatch({"type": "fortify_unit", "unit_id": unit_id})
	_handle_command_result(res, "Unit fortified.")


func _on_trade_goods_requested(city_id: String, good_id: String, action: String, amount: int) -> void:
	var res: Dictionary = AppState.engine.dispatch({
		"type": "trade_goods",
		"city_id": city_id,
		"good_id": good_id,
		"action": action,
		"amount": amount,
	})
	_handle_command_result(res, "Trade completed.")


func _on_save_requested() -> void:
	if AppState.save_current_game():
		hud.show_toast("Game saved locally.")


func _on_menu_requested() -> void:
	AppState.save_current_game()
	get_tree().change_scene_to_file("res://src/ui/main_menu.tscn")


func _handle_command_result(res: Dictionary, ok_msg: String) -> void:
	if not bool(res["ok"]):
		hud.show_toast(str(res["error"]))
		return
	var msg: String = ok_msg
	for ev: Dictionary in res.get("events", []):
		var et: String = str(ev.get("type", ""))
		if et == "combat_resolved":
			msg = "Combat: dealt %d dmg, took %d dmg" % [int(ev["dmg_to_defender"]), int(ev["dmg_to_attacker"])]
			_sfx.play("combat")
			if _selected_cell.x >= 0:
				map_view.spawn_floating_text(_selected_cell, "-%d HP" % int(ev["dmg_to_defender"]), Color(1.0, 0.35, 0.35))
		elif et == "city_combat_resolved":
			msg = "Assault: dealt %d dmg to settlement (HP %d left)" % [int(ev["dmg_to_city"]), int(ev["city_hp_remaining"])]
			_sfx.play("combat")
		elif et == "city_founded":
			_sfx.play("found")
			var p: Array = ev.get("pos", [0, 0]) as Array
			map_view.spawn_floating_text(Vector2i(int(p[0]), int(p[1])), str(ev.get("name", "Founded!")), Color(0.45, 0.95, 0.55))
		elif et == "city_captured":
			msg = "Captured settlement!"
			_sfx.play("victory")
		elif et == "unit_promoted":
			_sfx.play("found")
		elif et == "victory_achieved":
			_sfx.play("victory")
	if msg == ok_msg:
		_sfx.play("tap")
	hud.show_toast(msg)
	_sync_all()


func _sync_all() -> void:
	var st: GameState = AppState.engine.state
	map_view.sync_state(st, _human_nid)
	if not _selected_unit_id.is_empty() and not st.units.has(_selected_unit_id):
		_selected_unit_id = ""
	_select_cell_and_unit(_selected_cell, _selected_unit_id)
	hud.refresh_top_bar()
