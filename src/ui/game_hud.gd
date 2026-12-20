class_name GameHUD
extends CanvasLayer
## Android-first touch HUD dynamically styled by Ruleset theme & yields:
## - Dynamic top bar displaying active mod yields (e.g. Gold/Sci/Cult or CR/Res/Inf/Eng)
## - Modals for Tech, Policies, Diplomacy, Promotions, City Production, Home Market, and Victory
## - Context drawer supporting City Bombard, Unit Promotions, Founding, Improvements, and Fortify.

signal primary_fab_pressed
signal tech_selected(tech_id: String)
signal policy_selected(policy_id: String)
signal promotion_selected(unit_id: String, promotion_id: String)
signal diplomacy_changed(target_nation_id: String, status: String)
signal city_production_selected(city_id: String, item_type: String, item_id: String)
signal city_bombard_mode_requested(city_id: String)
signal found_city_requested(unit_id: String)
signal build_improvement_requested(unit_id: String, improvement_id: String)
signal fortify_requested(unit_id: String)
signal trade_goods_requested(city_id: String, good_id: String, action: String, amount: int)
signal save_requested
signal menu_requested

@onready var nation_label: Label = %NationLabel
@onready var turn_label: Label = %TurnLabel
@onready var gold_label: Label = %GoldLabel
@onready var science_label: Label = %ScienceLabel
@onready var tech_button: Button = %TechButton
@onready var policies_button: Button = %PoliciesButton
@onready var diplomacy_button: Button = %DiplomacyButton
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
	policies_button.pressed.connect(open_policies_modal)
	diplomacy_button.pressed.connect(open_diplomacy_modal)
	save_button.pressed.connect(func() -> void: save_requested.emit())
	menu_button.pressed.connect(func() -> void: menu_requested.emit())
	primary_fab.pressed.connect(func() -> void: primary_fab_pressed.emit())
	modal_close.pressed.connect(close_modal)
	modal_backdrop.visible = false
	toast_label.visible = false


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_label.visible = false


func bind_engine(engine: SimulationEngine, human_nation_id: String) -> void:
	_engine = engine
	_human_nid = human_nation_id
	nation_label.add_theme_color_override("font_color", _engine.ruleset.get_theme_color("accent", Color(0.98, 0.80, 0.08)))
	refresh_top_bar()


func show_toast(message: String, duration: float = 3.2) -> void:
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
	var era_name: String = str(r.get_era(str(nation.get("era_id", ""))).get("name", ""))
	var turn_term: String = r.get_term("turn", "Turn")

	nation_label.text = str(nation.get("name", _human_nid))
	turn_label.text = "%s %d%s" % [turn_term, st.turn, ("  •  " + era_name) if not era_name.is_empty() else ""]

	var curr_yid: String = r.get_yield_id_for_role("currency", "gold")
	var sci_yid: String = r.get_yield_id_for_role("research", "science")
	var curr_delta: int = int(income.get(curr_yid, 0))
	gold_label.text = "%s: %d (%s%d)" % [r.get_yield_short(curr_yid), int(nation.get("treasury", 0)), "+" if curr_delta >= 0 else "", curr_delta]

	# Show research + any extra custom top-bar yields (e.g. Energy / Mana)
	var extra_parts: PackedStringArray = PackedStringArray(["%s: +%d" % [r.get_yield_short(sci_yid), int(income.get(sci_yid, 0))]])
	var stockpiles: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
	for yid: String in r.get_yield_ids():
		if yid == curr_yid or yid == sci_yid:
			continue
		var ydef: Dictionary = r.get_yield(yid)
		if bool(ydef.get("show_in_top_bar", false)):
			var d: int = int(income.get(yid, 0))
			extra_parts.append("%s: %d(%s%d)" % [r.get_yield_short(yid), int(stockpiles.get(yid, 0)), "+" if d >= 0 else "", d])
	science_label.text = "  ".join(extra_parts)

	var tech_term: String = r.get_term("tech", "Tech")
	var curr_tech_id: String = str(nation.get("current_tech_id", ""))
	if curr_tech_id.is_empty():
		tech_button.text = "Choose %s!" % tech_term
	else:
		var tdef: Dictionary = r.get_tech(curr_tech_id)
		tech_button.text = "%s: %s (%d/%d)" % [
			tech_term,
			str(tdef.get("name", curr_tech_id)),
			int(nation.get("science_progress", 0)),
			int(tdef.get("cost", 20)),
		]

	policies_button.text = "%s (%d)" % [r.get_term("policies", "Policies"), int(nation.get("policy_points", 0))]

	if not st.winner_nation_id.is_empty():
		primary_fab.text = "Victory!"
		open_victory_modal()
	elif not _engine.get_next_actionable_unit(_human_nid).is_empty():
		primary_fab.text = "Next Unit ▶"
	elif curr_tech_id.is_empty() and not _engine.get_available_techs(_human_nid).is_empty():
		primary_fab.text = "Choose %s" % tech_term
	else:
		primary_fab.text = "End %s ✓" % turn_term


func show_tile_context(cell: Vector2i, selected_unit: Dictionary, selected_city: Dictionary) -> void:
	for c: Node in drawer_actions.get_children():
		c.queue_free()

	if _engine == null or _engine.state == null or cell.x < 0:
		drawer_title.text = "Tap any hex to inspect or command"
		drawer_details.text = "Pinch to zoom • Drag to pan • Tap unit to move/attack or settlement to manage."
		return

	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var tile: Dictionary = st.get_tile(cell)
	var city_term: String = r.get_term("city", "City")

	if not selected_unit.is_empty() and str(selected_unit["nation_id"]) == _human_nid:
		var udef: Dictionary = r.get_unit(str(selected_unit["type_id"]))
		var abilities: Array = CommandProcessor.collect_unit_abilities(st, r, selected_unit)
		var eff_str: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, selected_unit, "strength")))
		var eff_rng: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, selected_unit, "ranged_strength")))
		drawer_title.text = "%s (Lv%d)  •  HP %d/%d  •  Moves %.1f/%.1f" % [
			str(udef.get("name", selected_unit["type_id"])),
			int(selected_unit.get("level", 1)),
			int(selected_unit["hp"]),
			int(selected_unit["max_hp"]),
			float(selected_unit["moves_left"]),
			float(selected_unit["max_moves"]),
		]
		var str_txt: String = "STR %d" % eff_str
		if eff_rng > 0:
			str_txt += " / RNG %d (R%d)" % [eff_rng, int(round(CommandProcessor.get_effective_unit_stat(st, r, selected_unit, "range")))]
		var promos: Array = selected_unit.get("promotions", []) as Array
		var xp_need: int = CommandProcessor.get_xp_for_next_level(r, int(selected_unit.get("level", 1)))
		drawer_details.text = "%s  •  XP %d/%d%s" % [
			str_txt,
			int(selected_unit.get("xp", 0)),
			xp_need,
			("  •  Promotions: " + ", ".join(PackedStringArray(promos))) if not promos.is_empty() else "",
		]

		var uid: String = str(selected_unit["id"])
		if not _engine.get_available_promotions(selected_unit).is_empty():
			_add_action_btn("★ Promote!", func() -> void: open_promotion_modal(uid))

		if AbilitiesDSL.has_flag(abilities, "can_found_city"):
			_add_action_btn(r.get_term("found_city", "Found " + city_term), func() -> void: found_city_requested.emit(uid))

		if AbilitiesDSL.has_flag(abilities, "can_build_improvements") and float(selected_unit["moves_left"]) > 0.001:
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

		if float(selected_unit["moves_left"]) > 0.001:
			_add_action_btn("Fortify / Wait", func() -> void: fortify_requested.emit(uid))

		if not selected_city.is_empty() and str(selected_city["nation_id"]) == _human_nid:
			var cid: String = str(selected_city["id"])
			_add_action_btn("%s: %s" % [city_term, str(selected_city["name"])], func() -> void: open_city_production_modal(cid))
		return

	if not selected_city.is_empty() and str(selected_city["nation_id"]) == _human_nid:
		var cid: String = str(selected_city["id"])
		var cy: Dictionary = CommandProcessor.compute_city_yields(st, r, selected_city)
		var cstats: Dictionary = CommandProcessor.get_city_combat_stats(st, r, selected_city)
		var prod: Dictionary = selected_city.get("current_production", {}) as Dictionary
		var prod_txt: String = "Idle" if prod.is_empty() else "%s (%d)" % [str(prod["item_id"]).capitalize(), int(selected_city["production_stored"])]
		drawer_title.text = "%s (Pop %d  •  HP %d/%d  •  DEF %d)  •  %s" % [
			str(selected_city["name"]),
			int(selected_city["population"]),
			int(selected_city["hp"]),
			int(selected_city["max_hp"]),
			int(cstats["defense"]),
			prod_txt,
		]
		drawer_details.text = _format_yield_line(r, cy) + "   •   Buildings: %d" % (selected_city.get("buildings", []) as Array).size()
		_add_action_btn("Choose Production", func() -> void: open_city_production_modal(cid))
		if int(cstats["ranged_strength"]) > 0 and not bool(selected_city.get("attacked_this_turn", false)):
			_add_action_btn("Bombard Enemy", func() -> void: city_bombard_mode_requested.emit(cid))
		if r.is_mechanic_enabled("home_market", CommandProcessor.collect_nation_abilities(st, r, _human_nid)):
			_add_action_btn("Market / Goods", func() -> void: open_market_modal(cid))
		return

	var tdef: Dictionary = r.get_terrain(str(tile["terrain"]))
	var parts: PackedStringArray = PackedStringArray([str(tdef.get("name", tile["terrain"]))])
	if not str(tile["feature"]).is_empty():
		parts.append(str(r.get_feature(str(tile["feature"])).get("name", tile["feature"])))
	if not str(tile["resource"]).is_empty():
		parts.append("Res: " + str(r.get_resource(str(tile["resource"])).get("name", tile["resource"])))
	if not str(tile["improvement"]).is_empty():
		parts.append("Imp: " + str(r.get_improvement(str(tile["improvement"])).get("name", tile["improvement"])))
	var ty: Dictionary = CommandProcessor.compute_tile_yields(r, tile)
	drawer_title.text = "Hex (%d, %d)  —  %s" % [cell.x, cell.y, " • ".join(parts)]
	drawer_details.text = _format_yield_line(r, ty) + "   •   Move Cost: %d" % int(tdef.get("move_cost", 1))


func _format_yield_line(r: Ruleset, ydict: Dictionary) -> String:
	var segs: PackedStringArray = PackedStringArray()
	for yid: String in r.get_yield_ids():
		segs.append("%s %d" % [r.get_yield_short(yid), int(ydict.get(yid, 0))])
	return "Yields:  " + "  |  ".join(segs)


func open_tech_modal() -> void:
	if _engine == null or _engine.state == null:
		return
	var r: Ruleset = _engine.ruleset
	_clear_modal("Select %s" % r.get_term("tech", "Technology"))
	var nation: Dictionary = _engine.state.nations[_human_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var available: Array[Dictionary] = _engine.get_available_techs(_human_nid)
	var sci_short: String = r.get_yield_short(r.get_yield_id_for_role("research", "science"))

	if available.is_empty():
		_add_modal_info("All technologies researched!")
	else:
		for tdef: Dictionary in available:
			var tid: String = str(tdef["id"])
			var era: String = str(r.get_era(str(tdef.get("era", ""))).get("name", ""))
			var is_curr: bool = str(nation.get("current_tech_id", "")) == tid
			var label: String = "%s [%s] — Cost %d %s%s" % [
				str(tdef.get("name", tid)), era, int(tdef.get("cost", 20)), sci_short,
				"  (Active)" if is_curr else "",
			]
			_add_modal_button(label, func() -> void:
				tech_selected.emit(tid)
				close_modal()
			)
	_add_modal_info("Completed (%d): %s" % [unlocked.size(), ", ".join(PackedStringArray(unlocked))])
	modal_backdrop.visible = true


func open_policies_modal() -> void:
	if _engine == null or _engine.state == null:
		return
	var r: Ruleset = _engine.ruleset
	var nation: Dictionary = _engine.state.nations[_human_nid] as Dictionary
	var pts: int = int(nation.get("policy_points", 0))
	_clear_modal("%s  (Available Points: %d)" % [r.get_term("policies", "Policies"), pts])

	var avail: Array[Dictionary] = _engine.get_available_policies(_human_nid)
	if avail.is_empty():
		_add_modal_info("No further policies available.")
	else:
		for pdef: Dictionary in avail:
			var pid: String = str(pdef["id"])
			var cost: int = int(pdef.get("cost", 20))
			var btn: Button = _add_modal_button("%s (Cost %d) — %s" % [str(pdef.get("name", pid)), cost, str(pdef.get("description", ""))], func() -> void:
				policy_selected.emit(pid)
				close_modal()
			)
			btn.disabled = pts < cost

	var active: Array = nation.get("active_policies", []) as Array
	_add_modal_info("Adopted (%d): %s" % [active.size(), ", ".join(PackedStringArray(active))])
	modal_backdrop.visible = true


func open_diplomacy_modal() -> void:
	if _engine == null or _engine.state == null:
		return
	var st: GameState = _engine.state
	_clear_modal("Diplomacy")
	for nid: String in st.nation_order:
		if nid == _human_nid:
			continue
		var other: Dictionary = st.nations[nid] as Dictionary
		var rel: String = st.get_relation(_human_nid, nid)
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var elim: String = " [ELIMINATED]" if bool(other.get("eliminated", false)) else ""
		lbl.text = "%s (%s)  —  Status: %s%s" % [str(other["name"]), str(other["leader"]), rel.to_upper(), elim]
		row.add_child(lbl)

		if not bool(other.get("eliminated", false)):
			for target_status: String in ["war", "peace", "alliance"]:
				if rel == target_status:
					continue
				var b: Button = Button.new()
				b.text = target_status.capitalize()
				b.custom_minimum_size = Vector2(88, 42)
				b.pressed.connect(func() -> void:
					diplomacy_changed.emit(nid, target_status)
					open_diplomacy_modal()
				)
				row.add_child(b)
		modal_list.add_child(row)
	modal_backdrop.visible = true


func open_promotion_modal(unit_id: String) -> void:
	if _engine == null or _engine.state == null or not _engine.state.units.has(unit_id):
		return
	var unit: Dictionary = _engine.state.units[unit_id] as Dictionary
	_clear_modal("Choose Promotion (+25 HP)")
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

	_clear_modal("Production — %s" % str(city["name"]))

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
	_clear_modal("Market & Goods — %s" % str(city["name"]))

	for gid_var: Variant in _engine.ruleset.goods.keys():
		var gid: String = str(gid_var)
		var gdef: Dictionary = _engine.ruleset.get_good(gid)
		var qty: int = int(stock.get(gid, 0))
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s (%s)  •  Stock: %d  •  Buy %d / Sell %d" % [
			str(gdef.get("name", gid)), str(gdef.get("category", "raw")), qty,
			int(gdef.get("base_buy_price", 5)), int(gdef.get("base_sell_price", 3)),
		]
		row.add_child(lbl)

		var buy_btn: Button = Button.new()
		buy_btn.text = "Buy 1"
		buy_btn.custom_minimum_size = Vector2(88, 44)
		buy_btn.pressed.connect(func() -> void:
			trade_goods_requested.emit(city_id, gid, "buy", 1)
			open_market_modal(city_id)
		)
		row.add_child(buy_btn)

		var sell_btn: Button = Button.new()
		sell_btn.text = "Sell 1"
		sell_btn.custom_minimum_size = Vector2(88, 44)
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
	btn.custom_minimum_size = Vector2(0, 48)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.pressed.connect(cb)
	modal_list.add_child(btn)
	return btn


func _add_action_btn(text: String, cb: Callable) -> void:
	var btn: Button = Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(130, 46)
	btn.pressed.connect(cb)
	drawer_actions.add_child(btn)
