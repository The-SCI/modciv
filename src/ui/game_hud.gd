class_name GameHUD
extends CanvasLayer
## Clean, touch-first Basic HUD for Modciv Pre-Alpha:
## - Uncluttered top bar (Nation, Turn, Gold, Science, Tech, Save, Menu)
## - Right-side +/- Zoom controls
## - Bottom context drawer for Units, Cities, and Tiles with big touch actions
## - Bottom-right Smart Primary FAB (Next Unit -> End Turn)
## - blocks_screen_point() so UI taps never bleed through to the hex map underneath.

signal primary_fab_pressed
signal tech_selected(tech_id: String)
signal promotion_selected(unit_id: String, promotion_id: String)
signal city_production_selected(city_id: String, item_type: String, item_id: String)
signal city_bombard_mode_requested(city_id: String)
signal found_city_requested(unit_id: String)
signal build_improvement_requested(unit_id: String, improvement_id: String)
signal fortify_requested(unit_id: String)
signal trade_goods_requested(city_id: String, good_id: String, action: String, amount: int)
signal zoom_in_requested
signal zoom_out_requested
signal save_requested
signal menu_requested

@onready var hud_root: Control = %HUDRoot
@onready var top_bar: PanelContainer = %TopBar
@onready var context_drawer: PanelContainer = %ContextDrawer
@onready var zoom_controls: VBoxContainer = %ZoomControls
@onready var zoom_in_button: Button = %ZoomInButton
@onready var zoom_out_button: Button = %ZoomOutButton

@onready var nation_label: Label = %NationLabel
@onready var turn_label: Label = %TurnLabel
@onready var gold_label: Label = %GoldLabel
@onready var science_label: Label = %ScienceLabel
@onready var tech_button: Button = %TechButton
@onready var save_button: Button = %SaveButton
@onready var menu_button: Button = %MenuButton
@onready var toast_label: Label = %ToastLabel

@onready var drawer_title: Label = %DrawerTitle
@onready var drawer_details: Label = %DrawerDetails
@onready var drawer_actions: HFlowContainer = %DrawerActions
@onready var primary_fab: Button = %PrimaryFAB

@onready var modal_backdrop: ColorRect = %ModalBackdrop
@onready var modal_title: Label = %ModalTitle
@onready var modal_list: VBoxContainer = %ModalList
@onready var modal_close: Button = %ModalClose

var _engine: SimulationEngine
var _human_nid: String = ""
var _toast_timer: float = 0.0


func _ready() -> void:
	tech_button.pressed.connect(open_tech_modal)
	save_button.pressed.connect(func() -> void: save_requested.emit())
	menu_button.pressed.connect(func() -> void: menu_requested.emit())
	zoom_in_button.pressed.connect(func() -> void: zoom_in_requested.emit())
	zoom_out_button.pressed.connect(func() -> void: zoom_out_requested.emit())
	primary_fab.pressed.connect(func() -> void: primary_fab_pressed.emit())
	modal_close.pressed.connect(close_modal)
	modal_backdrop.visible = false
	toast_label.visible = false


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_label.visible = false


func blocks_screen_point(screen_pos: Vector2) -> bool:
	## Prevents raw Android InputEventScreenTouch from passing through HUD panels/buttons/modals to the hex map.
	if modal_backdrop != null and modal_backdrop.visible:
		return true
	for ctrl: Control in [top_bar, context_drawer, primary_fab, zoom_controls]:
		if ctrl != null and ctrl.visible and ctrl.get_global_rect().has_point(screen_pos):
			return true
	return false


func bind_engine(engine: SimulationEngine, human_nation_id: String) -> void:
	_engine = engine
	_human_nid = human_nation_id
	var accent: Color = _engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	hud_root.theme = UITheme.create_theme(accent)
	UITheme.style_primary_button(primary_fab, accent)
	nation_label.add_theme_color_override("font_color", accent)
	refresh_top_bar()


func show_toast(message: String, duration: float = 3.0) -> void:
	toast_label.text = message
	toast_label.visible = true
	_toast_timer = duration


func refresh_top_bar() -> void:
	if _engine == null or _engine.state == null:
		return
	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var nation: Dictionary = st.nations.get(_human_nid, {}) as Dictionary
	var income: Dictionary = _engine.get_nation_income(_human_nid)
	var turn_term: String = r.get_term("turn", "Turn")

	nation_label.text = str(nation.get("name", _human_nid))
	turn_label.text = "%s %d" % [turn_term, st.turn]

	var curr_yid: String = r.get_yield_id_for_role("currency", "gold")
	var sci_yid: String = r.get_yield_id_for_role("research", "science")
	var curr_delta: int = int(income.get(curr_yid, 0))
	gold_label.text = "%s: %d (%s%d)" % [r.get_yield_short(curr_yid), int(nation.get("treasury", 0)), "+" if curr_delta >= 0 else "", curr_delta]
	science_label.text = "%s: +%d" % [r.get_yield_short(sci_yid), int(income.get(sci_yid, 0))]

	var tech_term: String = r.get_term("tech", "Tech")
	var curr_tech_id: String = str(nation.get("current_tech_id", ""))
	if curr_tech_id.is_empty():
		tech_button.text = "Pick %s" % tech_term
	else:
		var tdef: Dictionary = r.get_tech(curr_tech_id)
		tech_button.text = "%s (%d/%d)" % [
			str(tdef.get("name", curr_tech_id)),
			int(nation.get("science_progress", 0)),
			int(tdef.get("cost", 20)),
		]

	if not st.winner_nation_id.is_empty():
		primary_fab.text = "Victory!"
		open_victory_modal()
	elif not _engine.get_next_actionable_unit(_human_nid).is_empty():
		primary_fab.text = "Next Unit ▶"
	else:
		primary_fab.text = "End %s ✓" % turn_term


func show_tile_context(cell: Vector2i, selected_unit: Dictionary, selected_city: Dictionary) -> void:
	for c: Node in drawer_actions.get_children():
		c.queue_free()

	if _engine == null or _engine.state == null or cell.x < 0:
		drawer_title.text = "Tap any hex to inspect or command"
		drawer_details.text = "Drag to pan • Pinch or +/- to zoom • Tap unit to select, cyan hex to move, red hex to attack."
		return

	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var tile: Dictionary = st.get_tile(cell)
	var city_term: String = r.get_term("city", "City")

	if not selected_unit.is_empty() and str(selected_unit["nation_id"]) == _human_nid:
		var udef: Dictionary = r.get_unit(str(selected_unit["type_id"]))
		var abilities: Array = CommandProcessor.collect_unit_abilities(st, r, selected_unit)
		var eff_str: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, selected_unit, "strength")))
		drawer_title.text = "%s  •  HP %d/%d  •  Moves %.1f/%.1f" % [
			str(udef.get("name", selected_unit["type_id"])),
			int(selected_unit["hp"]),
			int(selected_unit["max_hp"]),
			float(selected_unit["moves_left"]),
			float(selected_unit["max_moves"]),
		]
		drawer_details.text = "Strength %d  •  Tap a cyan hex to move or red hex to attack." % eff_str

		var uid: String = str(selected_unit["id"])
		if AbilitiesDSL.has_flag(abilities, "can_found_city"):
			_add_action_btn(r.get_term("found_city", "Found " + city_term), func() -> void: found_city_requested.emit(uid), true)

		if AbilitiesDSL.has_flag(abilities, "can_build_improvements") and float(selected_unit["moves_left"]) > 0.001 and str(tile.get("city_id", "")).is_empty():
			var nation: Dictionary = st.nations[_human_nid] as Dictionary
			var unlocked: Array = nation.get("unlocked_techs", []) as Array
			for iid_var: Variant in r.improvements.keys():
				var iid: String = str(iid_var)
				var idef: Dictionary = r.get_improvement(iid)
				var req: String = str(idef.get("required_tech", ""))
				if not req.is_empty() and not unlocked.has(req):
					continue
				var vt: Array = idef.get("valid_terrains", []) as Array
				var vf: Array = idef.get("valid_features", []) as Array
				if (vt.is_empty() or vt.has(str(tile["terrain"]))) and (vf.is_empty() or vf.has(str(tile["feature"]))):
					_add_action_btn("Build " + str(idef.get("name", iid)), func() -> void:
						build_improvement_requested.emit(uid, iid)
					)

		if not _engine.get_available_promotions(selected_unit).is_empty():
			_add_action_btn("★ Promote", func() -> void: open_promotion_modal(uid), true)

		if float(selected_unit["moves_left"]) > 0.001:
			_add_action_btn("Fortify / Wait", func() -> void: fortify_requested.emit(uid))

		if not selected_city.is_empty() and str(selected_city["nation_id"]) == _human_nid:
			var cid: String = str(selected_city["id"])
			_add_action_btn("Open %s" % str(selected_city["name"]), func() -> void: open_city_production_modal(cid))
		return

	if not selected_city.is_empty() and str(selected_city["nation_id"]) == _human_nid:
		var cid: String = str(selected_city["id"])
		var cy: Dictionary = CommandProcessor.compute_city_yields(st, r, selected_city)
		var cstats: Dictionary = CommandProcessor.get_city_combat_stats(st, r, selected_city)
		var prod: Dictionary = selected_city.get("current_production", {}) as Dictionary
		var prod_txt: String = "Idle" if prod.is_empty() else "%s (%d)" % [str(prod["item_id"]).capitalize(), int(selected_city["production_stored"])]
		drawer_title.text = "%s (Pop %d  •  DEF %d)  •  Building: %s" % [
			str(selected_city["name"]),
			int(selected_city["population"]),
			int(cstats["defense"]),
			prod_txt,
		]
		drawer_details.text = _format_yield_line(r, cy) + "  •  Buildings: %d" % (selected_city.get("buildings", []) as Array).size()
		_add_action_btn("Build / Train", func() -> void: open_city_production_modal(cid), true)
		if int(cstats["ranged_strength"]) > 0 and not bool(selected_city.get("attacked_this_turn", false)):
			_add_action_btn("Bombard", func() -> void: city_bombard_mode_requested.emit(cid))
		if r.is_mechanic_enabled("home_market", CommandProcessor.collect_nation_abilities(st, r, _human_nid)):
			_add_action_btn("Market", func() -> void: open_market_modal(cid))
		return

	var tdef: Dictionary = r.get_terrain(str(tile["terrain"]))
	var parts: PackedStringArray = PackedStringArray([str(tdef.get("name", tile["terrain"]))])
	if not str(tile["feature"]).is_empty():
		parts.append(str(r.get_feature(str(tile["feature"])).get("name", tile["feature"])))
	if not str(tile["resource"]).is_empty():
		parts.append(str(r.get_resource(str(tile["resource"])).get("name", tile["resource"])))
	if not str(tile["improvement"]).is_empty():
		parts.append(str(r.get_improvement(str(tile["improvement"])).get("name", tile["improvement"])))
	var ty: Dictionary = CommandProcessor.compute_tile_yields(r, tile)
	drawer_title.text = "Hex (%d, %d) — %s" % [cell.x, cell.y, " • ".join(parts)]
	drawer_details.text = _format_yield_line(r, ty) + "  •  Move Cost: %d" % int(tdef.get("move_cost", 1))


func _format_yield_line(r: Ruleset, ydict: Dictionary) -> String:
	var segs: PackedStringArray = PackedStringArray()
	for yid: String in r.get_yield_ids():
		segs.append("%s %d" % [r.get_yield_short(yid), int(ydict.get(yid, 0))])
	return "  |  ".join(segs)


func open_tech_modal() -> void:
	if _engine == null or _engine.state == null:
		return
	var r: Ruleset = _engine.ruleset
	_clear_modal("Choose %s" % r.get_term("tech", "Technology"))
	var nation: Dictionary = _engine.state.nations[_human_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var available: Array[Dictionary] = _engine.get_available_techs(_human_nid)
	var sci_short: String = r.get_yield_short(r.get_yield_id_for_role("research", "science"))

	if available.is_empty():
		_add_modal_info("All technologies researched!")
	else:
		for tdef: Dictionary in available:
			var tid: String = str(tdef["id"])
			var is_curr: bool = str(nation.get("current_tech_id", "")) == tid
			var label: String = "%s — Cost %d %s%s" % [
				str(tdef.get("name", tid)), int(tdef.get("cost", 20)), sci_short,
				"  (Active)" if is_curr else "",
			]
			_add_modal_button(label, func() -> void:
				tech_selected.emit(tid)
				close_modal()
			)
	_add_modal_info("Completed (%d): %s" % [unlocked.size(), ", ".join(PackedStringArray(unlocked))])
	modal_backdrop.visible = true


func open_promotion_modal(unit_id: String) -> void:
	if _engine == null or _engine.state == null or not _engine.state.units.has(unit_id):
		return
	var unit: Dictionary = _engine.state.units[unit_id] as Dictionary
	_clear_modal("Promote Unit (+25 HP)")
	for pdef: Dictionary in _engine.get_available_promotions(unit):
		var pid: String = str(pdef["id"])
		_add_modal_button("%s — %s" % [str(pdef.get("name", pid)), str(pdef.get("description", ""))], func() -> void:
			promotion_selected.emit(unit_id, pid)
			close_modal()
		)
	modal_backdrop.visible = true


func open_city_production_modal(city_id: String) -> void:
	if _engine == null or _engine.state == null or not _engine.state.cities.has(city_id):
		return
	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var city: Dictionary = st.cities[city_id] as Dictionary
	var nation: Dictionary = st.nations[_human_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var built: Array = city.get("buildings", []) as Array
	var prod_short: String = r.get_yield_short(r.get_yield_id_for_role("production", "production"))

	_clear_modal("Build / Train — %s" % str(city["name"]))

	_add_modal_info("UNITS")
	for uid_var: Variant in r.units.keys():
		var uid: String = str(uid_var)
		var udef: Dictionary = r.get_unit(uid)
		var req: String = str(udef.get("required_tech", ""))
		if not req.is_empty() and not unlocked.has(req):
			continue
		if str(udef.get("domain", "land")) == "naval" and not CommandProcessor._is_city_coastal(st, r, city):
			continue
		var lbl: String = "%s — %d %s  (STR %d, Moves %d)" % [
			str(udef.get("name", uid)), int(udef.get("cost", 40)), prod_short,
			int(udef.get("strength", 0)), int(udef.get("moves", 2)),
		]
		_add_modal_button(lbl, func() -> void:
			city_production_selected.emit(city_id, "unit", uid)
			close_modal()
		)

	_add_modal_info("BUILDINGS")
	for bid_var: Variant in r.buildings.keys():
		var bid: String = str(bid_var)
		var bdef: Dictionary = r.get_building(bid)
		if not bool(bdef.get("buildable", true)) or built.has(bid):
			continue
		var req: String = str(bdef.get("required_tech", ""))
		if not req.is_empty() and not unlocked.has(req):
			continue
		var lbl: String = "%s — %d %s  (Maint %d)" % [
			str(bdef.get("name", bid)), int(bdef.get("cost", 50)), prod_short, int(bdef.get("maintenance", 0)),
		]
		_add_modal_button(lbl, func() -> void:
			city_production_selected.emit(city_id, "building", bid)
			close_modal()
		)
	modal_backdrop.visible = true


func open_market_modal(city_id: String) -> void:
	if _engine == null or _engine.state == null or not _engine.state.cities.has(city_id):
		return
	var city: Dictionary = _engine.state.cities[city_id] as Dictionary
	var stock: Dictionary = city.get("goods", {}) as Dictionary
	_clear_modal("Market — %s" % str(city["name"]))
	for gid_var: Variant in _engine.ruleset.goods.keys():
		var gid: String = str(gid_var)
		var gdef: Dictionary = _engine.ruleset.get_good(gid)
		var qty: int = int(stock.get(gid, 0))
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s  •  Stock: %d  (Buy %d / Sell %d)" % [
			str(gdef.get("name", gid)), qty, int(gdef.get("base_buy_price", 5)), int(gdef.get("base_sell_price", 3)),
		]
		row.add_child(lbl)

		var buy_btn: Button = Button.new()
		buy_btn.text = "Buy 1"
		buy_btn.custom_minimum_size = Vector2(90, 48)
		buy_btn.pressed.connect(func() -> void:
			trade_goods_requested.emit(city_id, gid, "buy", 1)
			open_market_modal(city_id)
		)
		row.add_child(buy_btn)

		var sell_btn: Button = Button.new()
		sell_btn.text = "Sell 1"
		sell_btn.custom_minimum_size = Vector2(90, 48)
		sell_btn.disabled = qty <= 0
		sell_btn.pressed.connect(func() -> void:
			trade_goods_requested.emit(city_id, gid, "sell", 1)
			open_market_modal(city_id)
		)
		row.add_child(sell_btn)
		modal_list.add_child(row)
	modal_backdrop.visible = true


func open_victory_modal() -> void:
	if _engine == null or _engine.state == null:
		return
	var winner_id: String = _engine.state.winner_nation_id
	var winner_name: String = str((_engine.state.nations.get(winner_id, {}) as Dictionary).get("name", winner_id))
	_clear_modal(_engine.state.victory_reason)
	_add_modal_info("%s achieved %s on %s %d!" % [
		winner_name, _engine.state.victory_reason, _engine.ruleset.get_term("turn", "Turn"), _engine.state.turn,
	])
	_add_modal_button("Return to Main Menu", func() -> void: menu_requested.emit())
	modal_backdrop.visible = true


func close_modal() -> void:
	modal_backdrop.visible = false


func _clear_modal(title: String) -> void:
	modal_title.text = title
	for c: Node in modal_list.get_children():
		c.queue_free()


func _add_modal_info(text: String) -> void:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_color_override("font_color", Color(0.75, 0.84, 0.94))
	modal_list.add_child(lbl)


func _add_modal_button(text: String, cb: Callable) -> Button:
	var btn: Button = Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 52)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.pressed.connect(cb)
	modal_list.add_child(btn)
	return btn


func _add_action_btn(text: String, cb: Callable, is_primary: bool = false) -> void:
	var btn: Button = Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(138, 50)
	if is_primary and _engine != null:
		UITheme.style_primary_button(btn, _engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)))
	btn.pressed.connect(cb)
	drawer_actions.add_child(btn)
