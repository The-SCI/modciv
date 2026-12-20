class_name GameHUD
extends CanvasLayer
## Touch-first HUD for Modciv Alpha v0.2:
## - Top Bar: Nation, Turn, Net Gold, Science, Tech, Policies, Diplomacy, Goals, Turn Log, 1-Tap Undo, Save, Menu
## - Right Zoom Controls: +, Semantic Zoom Tier Pill (Tactical / Regional / Atlas), -, Tile Yield Toggle
## - Bottom Context Drawer: Small Army controls (Move Full/Split, Stance, Upgrade, Builder charges/Road), City controls, 2-Tap Move Confirm
## - Smart Primary FAB: Promotions -> Units -> Idle Cities -> Tech -> Policy -> End Turn
## - Rich Modals: Combat Preview, City Management (< Prev/Next >, Queue, Focus, Rush-Buy, Tile Buy), Tech Unlocks, Policies Impact, Diplomacy Ledger/Vassals, Victory Progress, Turn Log, Resume Recap.

signal primary_fab_pressed
signal undo_requested
signal tech_selected(tech_id: String)
signal policy_selected(policy_id: String)
signal promotion_selected(unit_id: String, promotion_id: String)
signal city_production_selected(city_id: String, item_type: String, item_id: String)
signal city_queue_added(city_id: String, item_type: String, item_id: String)
signal city_queue_removed(city_id: String, idx: int)
signal city_rush_buy_requested(city_id: String, item_type: String, item_id: String)
signal city_focus_selected(city_id: String, focus: String)
signal city_buy_tile_mode_requested(city_id: String)
signal city_capture_decision_selected(city_id: String, mode: String)
signal city_bombard_mode_requested(city_id: String)
signal city_direct_improve_requested(cell: Vector2i, improvement_id: String)
signal found_city_requested(unit_id: String)
signal build_improvement_requested(unit_id: String, improvement_id: String)
signal build_road_requested(unit_id: String)
signal unit_stance_requested(unit_id: String, stance: String, apply_to_army: bool)
signal unit_upgrade_requested(unit_id: String)
signal army_split_mode_toggled
signal confirm_move_requested
signal cancel_preview_requested
signal diplomacy_action_requested(action: String, target_nation_id: String)
signal trade_goods_requested(city_id: String, good_id: String, action: String, amount: int)
signal jump_to_cell_requested(cell: Vector2i)
signal zoom_in_requested
signal zoom_out_requested
signal zoom_tier_cycle_requested
signal yield_overlay_toggled
signal save_requested
signal menu_requested

@onready var hud_root: Control = %HUDRoot
@onready var top_bar: PanelContainer = %TopBar
@onready var context_drawer: PanelContainer = %ContextDrawer
@onready var zoom_controls: VBoxContainer = %ZoomControls
@onready var zoom_in_button: Button = %ZoomInButton
@onready var zoom_tier_button: Button = %ZoomTierButton
@onready var zoom_out_button: Button = %ZoomOutButton
@onready var yield_toggle_button: Button = %YieldToggleButton

@onready var nation_label: Label = %NationLabel
@onready var turn_label: Label = %TurnLabel
@onready var gold_label: Label = %GoldLabel
@onready var science_label: Label = %ScienceLabel
@onready var tech_button: Button = %TechButton
@onready var policies_button: Button = %PoliciesButton
@onready var diplomacy_button: Button = %DiplomacyButton
@onready var victory_button: Button = %VictoryButton
@onready var log_button: Button = %LogButton
@onready var undo_button: Button = %UndoButton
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
var _split_single_unit: bool = false


func _ready() -> void:
	tech_button.pressed.connect(open_tech_modal)
	policies_button.pressed.connect(open_policies_modal)
	diplomacy_button.pressed.connect(open_diplomacy_modal)
	victory_button.pressed.connect(open_victory_progress_modal)
	log_button.pressed.connect(open_turn_log_modal)
	undo_button.pressed.connect(func() -> void: undo_requested.emit())
	save_button.pressed.connect(func() -> void: save_requested.emit())
	menu_button.pressed.connect(func() -> void: menu_requested.emit())
	zoom_in_button.pressed.connect(func() -> void: zoom_in_requested.emit())
	zoom_tier_button.pressed.connect(func() -> void: zoom_tier_cycle_requested.emit())
	zoom_out_button.pressed.connect(func() -> void: zoom_out_requested.emit())
	yield_toggle_button.pressed.connect(func() -> void: yield_overlay_toggled.emit())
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


func set_split_mode(is_split: bool) -> void:
	_split_single_unit = is_split


func update_zoom_tier(tier: String) -> void:
	match tier:
		"tactical":
			zoom_tier_button.text = "Tactical"
		"atlas":
			zoom_tier_button.text = "Atlas"
		_:
			zoom_tier_button.text = "Regional"


func update_yield_toggle(enabled: bool) -> void:
	yield_toggle_button.text = "Yields: ON" if enabled else "Yields: Off"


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
	var turn_term: String = r.get_term("turn", "T")

	nation_label.text = str(nation.get("name", _human_nid))
	turn_label.text = "%s%d%s" % [turn_term.substr(0, 1), st.turn, "/%d" % st.turn_limit if st.turn_limit > 0 else ""]

	var curr_yid: String = r.get_yield_id_for_role("currency", "gold")
	var sci_yid: String = r.get_yield_id_for_role("research", "science")
	var curr_delta: int = int(income.get(curr_yid, 0))
	gold_label.text = "%s:%d(%s%d)" % [r.get_yield_short(curr_yid).substr(0, 1), int(nation.get("treasury", 0)), "+" if curr_delta >= 0 else "", curr_delta]
	science_label.text = "%s:+%d" % [r.get_yield_short(sci_yid).substr(0, 1), int(income.get(sci_yid, 0))]

	var tech_term: String = r.get_term("tech", "Tech")
	var curr_tech_id: String = str(nation.get("current_tech_id", ""))
	if curr_tech_id.is_empty():
		tech_button.text = "Pick %s" % tech_term
	else:
		var tdef: Dictionary = r.get_tech(curr_tech_id)
		var tcost: int = CommandProcessor.get_scaled_cost(st, int(tdef.get("cost", 20)))
		tech_button.text = "%s %d/%d" % [
			str(tdef.get("name", curr_tech_id)).substr(0, 10),
			int(nation.get("science_progress", 0)),
			tcost,
		]

	policies_button.text = "Pol (%d)" % int(nation.get("policy_points", 0))
	undo_button.disabled = not _engine.can_undo()

	var next_act: Dictionary = _engine.get_next_pending_action(_human_nid)
	primary_fab.text = str(next_act.get("label", "End Turn ✓"))
	if str(next_act.get("kind", "")) == "victory":
		open_victory_modal()


func show_tile_context(
	cell: Vector2i,
	selected_unit: Dictionary,
	selected_city: Dictionary,
	preview_move_cell: Vector2i = Vector2i(-1, -1),
	preview_move_cost: float = 0.0
) -> void:
	for c: Node in drawer_actions.get_children():
		c.queue_free()

	if _engine == null or _engine.state == null or cell.x < 0:
		drawer_title.text = "Tap any hex to inspect or command"
		drawer_details.text = "Drag to pan • Pinch to flow between Tactical / Regional / Atlas • 2-Tap hex to confirm moves."
		return

	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var tile: Dictionary = st.get_tile(cell)
	var city_term: String = r.get_term("city", "City")

	# 2-Tap Move Confirmation Banner inside Context Drawer
	if preview_move_cell.x >= 0 and not selected_unit.is_empty():
		var udef_p: Dictionary = r.get_unit(str(selected_unit["type_id"]))
		drawer_title.text = "Confirm Move -> (%d, %d)  •  Cost %.1f Moves" % [preview_move_cell.x, preview_move_cell.y, preview_move_cost]
		drawer_details.text = "Tap highlighted hex again or press Confirm to move %s." % str(udef_p.get("name", selected_unit["type_id"]))
		_add_action_btn("✓ Confirm Move", func() -> void: confirm_move_requested.emit(), true)
		_add_action_btn("Cancel", func() -> void: cancel_preview_requested.emit())
		return

	if not selected_unit.is_empty() and str(selected_unit["nation_id"]) == _human_nid:
		var udef: Dictionary = r.get_unit(str(selected_unit["type_id"]))
		var abilities: Array = CommandProcessor.collect_unit_abilities(st, r, selected_unit)
		var eff_str: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, selected_unit, "strength")))
		var is_civ: bool = str(udef.get("role", "combat")) == "civilian"
		var army_here: Array[Dictionary] = st.get_combat_units_at(cell, r, _human_nid)
		var cap: int = CommandProcessor.get_nation_army_capacity(st, r, _human_nid)
		var ch: int = int(selected_unit.get("charges", -1))
		var ch_txt: String = "  •  Charges %d" % ch if ch > 0 else ""

		if not is_civ and army_here.size() > 1:
			var names: PackedStringArray = PackedStringArray()
			for au: Dictionary in army_here:
				names.append(str(r.get_unit(str(au["type_id"])).get("name", au["type_id"])))
			drawer_title.text = "Army [%d/%d Cap]: %s" % [army_here.size(), cap, ", ".join(names)]
			drawer_details.text = "Lead: %s (HP %d/%d, STR %d, Stance: %s)  •  Tap hex to preview move/attack." % [
				str(udef.get("name", selected_unit["type_id"])),
				int(selected_unit["hp"]), int(selected_unit["max_hp"]), eff_str,
				str(selected_unit.get("stance", "balanced")).capitalize(),
			]
		else:
			drawer_title.text = "%s  •  HP %d/%d  •  Moves %.1f/%.1f%s" % [
				str(udef.get("name", selected_unit["type_id"])),
				int(selected_unit["hp"]), int(selected_unit["max_hp"]),
				float(selected_unit["moves_left"]), float(selected_unit["max_moves"]),
				ch_txt,
			]
			var cls_name: String = CombatResolver.get_unit_combat_class(r, selected_unit).replace("_", " ").capitalize()
			drawer_details.text = "%s • STR %d • Stance: %s • Army Cap %d" % [
				cls_name, eff_str, str(selected_unit.get("stance", "balanced")).capitalize(), cap,
			]

		var uid: String = str(selected_unit["id"])
		if not is_civ and army_here.size() > 1:
			_add_action_btn("Mode: Split 1" if _split_single_unit else "Mode: Full Army", func() -> void: army_split_mode_toggled.emit())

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
			if not bool(tile.get("has_road", false)) and str(r.get_terrain(str(tile["terrain"])).get("domain", "land")) == "land":
				_add_action_btn("Build Road", func() -> void: build_road_requested.emit(uid))

		if not _engine.get_available_promotions(selected_unit).is_empty():
			_add_action_btn("★ Promote", func() -> void: open_promotion_modal(uid), true)

		var up_info: Dictionary = CommandProcessor.get_unit_upgrade_info(st, r, selected_unit)
		if bool(up_info.get("ok", false)) and float(selected_unit["moves_left"]) > 0.001:
			_add_action_btn("⬆ %s (%dG)" % [str(up_info["next_name"]), int(up_info["gold_cost"])], func() -> void:
				unit_upgrade_requested.emit(uid)
			)

		if not is_civ:
			var curr_st: String = str(selected_unit.get("stance", "balanced"))
			var next_st: String = "assault" if curr_st == "balanced" else ("skirmish" if curr_st == "assault" else "balanced")
			_add_action_btn("Stance: %s" % next_st.capitalize(), func() -> void:
				unit_stance_requested.emit(uid, next_st, not _split_single_unit)
			)

		if float(selected_unit["moves_left"]) > 0.001:
			_add_action_btn("🛡 Fortify", func() -> void: unit_stance_requested.emit(uid, "fortify", not _split_single_unit))

		if not selected_city.is_empty() and str(selected_city["nation_id"]) == _human_nid:
			var cid: String = str(selected_city["id"])
			_add_action_btn("Open %s" % str(selected_city["name"]), func() -> void: open_city_production_modal(cid))
		return

	if not selected_city.is_empty() and str(selected_city["nation_id"]) == _human_nid:
		var cid: String = str(selected_city["id"])
		var cy: Dictionary = CommandProcessor.compute_city_yields(st, r, selected_city)
		var cstats: Dictionary = CommandProcessor.get_city_combat_stats(st, r, selected_city)
		var prod: Dictionary = selected_city.get("current_production", {}) as Dictionary
		var prod_txt: String = "Idle" if prod.is_empty() else _format_prod_item_name(r, prod)
		var besieged: bool = CommandProcessor.is_city_besieged(st, r, selected_city)
		var status_str: String = " [PUPPET]" if bool(selected_city.get("is_puppet", false)) else (" [BESIEGED]" if besieged else "")
		drawer_title.text = "%s%s (Pop %d • DEF %d • Focus: %s) • %s" % [
			str(selected_city["name"]), status_str,
			int(selected_city["population"]), int(cstats["defense"]),
			str(selected_city.get("focus", "balanced")).capitalize(), prod_txt,
		]
		var q_sz: int = (selected_city.get("production_queue", []) as Array).size()
		drawer_details.text = _format_yield_line(r, cy) + "  •  Queue: %d  •  Bldgs: %d" % [q_sz, (selected_city.get("buildings", []) as Array).size()]
		_add_action_btn("Manage %s" % city_term, func() -> void: open_city_production_modal(cid), true)
		_add_action_btn("Buy Tile", func() -> void: city_buy_tile_mode_requested.emit(cid))
		if int(cstats["ranged_strength"]) > 0 and not bool(selected_city.get("attacked_this_turn", false)):
			_add_action_btn("Bombard", func() -> void: city_bombard_mode_requested.emit(cid))
		if r.is_mechanic_enabled("home_market", CommandProcessor.collect_nation_abilities(st, r, _human_nid)):
			_add_action_btn("Market", func() -> void: open_market_modal(cid))
		return

	# Empty or Rival Tile Inspection
	var tdef: Dictionary = r.get_terrain(str(tile["terrain"]))
	var parts: PackedStringArray = PackedStringArray([str(tdef.get("name", tile["terrain"]))])
	if not str(tile["feature"]).is_empty():
		parts.append(str(r.get_feature(str(tile["feature"])).get("name", tile["feature"])))
	if not str(tile["resource"]).is_empty():
		parts.append(str(r.get_resource(str(tile["resource"])).get("name", tile["resource"])))
	if not str(tile["improvement"]).is_empty():
		parts.append(str(r.get_improvement(str(tile["improvement"])).get("name", tile["improvement"])))
	if int(tile.get("river_edges", 0)) != 0:
		parts.append("River")
	if bool(tile.get("has_road", false)):
		parts.append("Road")
	if not str(tile.get("ruin", "")).is_empty():
		parts.append("Ancient Ruin")
	var ty: Dictionary = CommandProcessor.compute_tile_yields(r, tile)
	drawer_title.text = "Hex (%d, %d) — %s" % [cell.x, cell.y, " • ".join(parts)]
	drawer_details.text = _format_yield_line(r, ty) + "  •  Move: %d  •  Def: +%d%%" % [int(tdef.get("move_cost", 1)), int(tdef.get("defense_bonus", 0))]

	# Direct city tile building when improvement_mode == "city_direct" (e.g., Star Frontiers TC!)
	if CommandProcessor.get_improvement_mode(r) == "city_direct" and str(tile.get("owner_nation_id", "")) == _human_nid and str(tile.get("city_id", "")).is_empty():
		var nation: Dictionary = st.nations[_human_nid] as Dictionary
		var unlocked: Array = nation.get("unlocked_techs", []) as Array
		for iid_var: Variant in r.improvements.keys():
			var iid: String = str(iid_var)
			var idef: Dictionary = r.get_improvement(iid)
			var req: String = str(idef.get("required_tech", ""))
			if not req.is_empty() and not unlocked.has(req):
				continue
			var vt: Array = idef.get("valid_terrains", []) as Array
			if vt.is_empty() or vt.has(str(tile["terrain"])):
				var gcost: int = int(idef.get("direct_cost", r.config.get("city_direct_improvement_cost", 25)))
				_add_action_btn("Build %s (%d)" % [str(idef.get("name", iid)), gcost], func() -> void:
					city_direct_improve_requested.emit(cell, iid)
				)


func open_combat_preview_modal(preview: Dictionary, target_label: String, on_confirm: Callable) -> void:
	var is_ranged: bool = bool(preview.get("is_ranged", false))
	_clear_modal("%s Preview — %s" % ["Ranged Volley" if is_ranged else "Battle", target_label])

	if bool(preview.get("breaks_truce", false)):
		_add_modal_info("⚠ WARNING: Attacking breaks an active TRUCE (-25 Global Trust & Treachery penalty)!")
	elif bool(preview.get("will_declare_war", false)):
		_add_modal_info("⚠ This attack will DECLARE WAR!")

	var def_lethal: String = "  ☠ LETHAL / CAPTURE" if bool(preview.get("defender_lethal", false)) else ""
	var atk_lethal: String = "  ☠ DANGER: UNIT MAY DIE" if bool(preview.get("attacker_lethal", false)) else ""
	_add_modal_info("YOUR FORCES (Power %.1f):  HP %d -> %d (-%d)%s" % [
		float(preview["attacker_power"]),
		int(preview["attacker_hp_before"]),
		int(preview["attacker_hp_after"]),
		int(preview["dmg_to_attacker"]),
		atk_lethal,
	])
	for m: Variant in preview.get("attacker_modifiers", []):
		_add_modal_info("   • %s" % str(m))

	_add_modal_info("TARGET (Power %.1f):  HP %d -> %d (-%d)%s" % [
		float(preview["defender_power"]),
		int(preview["defender_hp_before"]),
		int(preview["defender_hp_after"]),
		int(preview["dmg_to_defender"]),
		def_lethal,
	])
	for m: Variant in preview.get("defender_modifiers", []):
		_add_modal_info("   • %s" % str(m))

	var confirm_btn: Button = _add_modal_button("⚔ Confirm Attack", func() -> void:
		close_modal()
		on_confirm.call()
	)
	UITheme.style_primary_button(confirm_btn, Color(0.92, 0.28, 0.22))
	_add_modal_button("Cancel", func() -> void: close_modal())
	modal_backdrop.visible = true


func open_capture_decision_modal(city_id: String) -> void:
	if _engine == null or not _engine.state.cities.has(city_id):
		return
	var city: Dictionary = _engine.state.cities[city_id] as Dictionary
	_clear_modal("Captured %s — Choose Fate" % str(city["name"]))
	_add_modal_info("Choose how to govern this conquered settlement:")
	_add_modal_button("Annex — Full direct control of production & tiles", func() -> void:
		city_capture_decision_selected.emit(city_id, "annex")
		close_modal()
	)
	_add_modal_button("Puppet — Zero micro! Auto-governed tributary (75% Gold/Science)", func() -> void:
		city_capture_decision_selected.emit(city_id, "puppet")
		close_modal()
	)
	if not bool(city.get("is_capital", false)):
		_add_modal_button("Raze — Burn settlement to the ground", func() -> void:
			city_capture_decision_selected.emit(city_id, "raze")
			close_modal()
		)
	modal_backdrop.visible = true


func open_tech_modal() -> void:
	if _engine == null or _engine.state == null:
		return
	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	_clear_modal("Choose %s" % r.get_term("tech", "Technology"))
	var nation: Dictionary = st.nations[_human_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var available: Array[Dictionary] = _engine.get_available_techs(_human_nid)
	var sci_short: String = r.get_yield_short(r.get_yield_id_for_role("research", "science"))
	var sci_inc: int = maxi(1, int(_engine.get_nation_income(_human_nid).get(r.get_yield_id_for_role("research", "science"), 1)))

	if available.is_empty():
		_add_modal_info("All technologies researched!")
	else:
		for tdef: Dictionary in available:
			var tid: String = str(tdef["id"])
			var is_curr: bool = str(nation.get("current_tech_id", "")) == tid
			var tcost: int = CommandProcessor.get_scaled_cost(st, int(tdef.get("cost", 20)))
			var rem: int = maxi(1, tcost - (int(nation.get("science_progress", 0)) if is_curr else 0))
			var turns: int = int(ceil(float(rem) / float(sci_inc)))
			var unlocks: String = _describe_tech_unlocks(r, tid)
			var label: String = "%s (%s) — %d %s (~%dT)%s\n   Unlocks: %s" % [
				str(tdef.get("name", tid)),
				str(tdef.get("era", "ancient")).capitalize(),
				tcost, sci_short, turns,
				"  [ACTIVE]" if is_curr else "",
				unlocks,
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
	var st: GameState = _engine.state
	var nation: Dictionary = st.nations[_human_nid] as Dictionary
	var pts: int = int(nation.get("policy_points", 0))
	_clear_modal("Empire Policies — %d Policy Points" % pts)
	var available: Array[Dictionary] = _engine.get_available_policies(_human_nid)
	if available.is_empty():
		_add_modal_info("All policies adopted!")
	else:
		for pdef: Dictionary in available:
			var pid: String = str(pdef["id"])
			var cost: int = CommandProcessor.get_scaled_cost(st, int(pdef.get("cost", 20)))
			var impact: String = _engine.preview_policy_impact(_human_nid, pid)
			var imp_str: String = ("  | Live Impact: " + impact) if not impact.is_empty() else ""
			var btn: Button = _add_modal_button("%s — Cost %d pts%s\n   %s" % [
				str(pdef.get("name", pid)), cost, imp_str, str(pdef.get("description", "")),
			], func() -> void:
				policy_selected.emit(pid)
				open_policies_modal()
			)
			btn.disabled = pts < cost
	var active: Array = nation.get("active_policies", []) as Array
	_add_modal_info("Active Policies (%d): %s" % [active.size(), ", ".join(PackedStringArray(active))])
	modal_backdrop.visible = true


func open_diplomacy_modal() -> void:
	if _engine == null or _engine.state == null:
		return
	var st: GameState = _engine.state
	var my_n: Dictionary = st.nations[_human_nid] as Dictionary
	_clear_modal("Diplomacy — Global Trust: %d/100" % int(my_n.get("trust", 75)))
	for other: String in st.nation_order:
		if other == _human_nid:
			continue
		var on: Dictionary = st.nations[other] as Dictionary
		var status: String = st.get_relation(_human_nid, other).to_upper()
		if bool(on.get("eliminated", false)):
			status = "ELIMINATED"
		elif st.is_vassal_of(other, _human_nid):
			status = "YOUR VASSAL (25% Tribute)"
		var op: Dictionary = st.get_diplomacy_opinion(_human_nid, other)
		var score: int = int(op["score"])
		var reason_parts: PackedStringArray = PackedStringArray()
		for rr_v: Variant in op.get("reasons", []):
			var rr: Dictionary = rr_v as Dictionary
			var d: int = int(rr["delta"])
			reason_parts.append("%s (%s%d)" % [str(rr["label"]), "+" if d >= 0 else "", d])
		var reasons_txt: String = ", ".join(reason_parts) if not reason_parts.is_empty() else "Neutral history"
		_add_modal_info("%s (%s) — %s  |  Opinion: %s%d\n   %s" % [
			str(on.get("name", other)), str(on.get("leader", "")), status,
			"+" if score >= 0 else "", score, reasons_txt,
		])
		if bool(on.get("eliminated", false)) or st.is_vassal_of(other, _human_nid):
			continue

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		if st.are_at_war(_human_nid, other):
			var truce_b: Button = Button.new()
			truce_b.text = "10T Truce"
			truce_b.custom_minimum_size = Vector2(120, 46)
			truce_b.pressed.connect(func() -> void:
				diplomacy_action_requested.emit("truce", other)
				open_diplomacy_modal()
			)
			row.add_child(truce_b)

			var cap_check: Dictionary = CommandProcessor.can_demand_capitulation(st, _engine.ruleset, _human_nid, other)
			var cap_b: Button = Button.new()
			cap_b.text = "Demand Vassal"
			cap_b.custom_minimum_size = Vector2(150, 46)
			cap_b.disabled = not bool(cap_check.get("ok", false))
			cap_b.pressed.connect(func() -> void:
				diplomacy_action_requested.emit("capitulate", other)
				open_diplomacy_modal()
			)
			row.add_child(cap_b)
		else:
			var war_b: Button = Button.new()
			war_b.text = "Declare War"
			war_b.custom_minimum_size = Vector2(130, 46)
			war_b.pressed.connect(func() -> void:
				diplomacy_action_requested.emit("war", other)
				open_diplomacy_modal()
			)
			row.add_child(war_b)

			if not st.are_allied(_human_nid, other):
				var ally_b: Button = Button.new()
				ally_b.text = "Alliance"
				ally_b.custom_minimum_size = Vector2(115, 46)
				ally_b.pressed.connect(func() -> void:
					diplomacy_action_requested.emit("alliance", other)
					open_diplomacy_modal()
				)
				row.add_child(ally_b)
		modal_list.add_child(row)
	modal_backdrop.visible = true


func open_victory_progress_modal() -> void:
	if _engine == null or _engine.state == null:
		return
	_clear_modal("Victory Progress & Standings")
	for row: Dictionary in _engine.get_victory_progress():
		_add_modal_info("★ %s\n   %s" % [str(row["name"]), str(row["summary"])])
	_add_modal_info("--- EMPIRE SCORES ---")
	for nid: String in _engine.state.nation_order:
		var n: Dictionary = _engine.state.nations[nid] as Dictionary
		var sc: int = CommandProcessor.compute_nation_score(_engine.state, nid)
		var tag: String = " [VASSAL]" if not str(n.get("vassal_of", "")).is_empty() else (" [OUT]" if bool(n.get("eliminated", false)) else "")
		_add_modal_info("• %s%s — Score %d (%d cities, %d techs)" % [
			str(n.get("name", nid)), tag, sc,
			_engine.state.get_nation_cities(nid).size(),
			(n.get("unlocked_techs", []) as Array).size(),
		])
	modal_backdrop.visible = true


func open_turn_log_modal() -> void:
	if _engine == null or _engine.state == null:
		return
	_clear_modal("Turn Event Log (Tap to Jump)")
	var evs: Array[Dictionary] = _engine.state.turn_events
	var shown: int = 0
	for i: int in range(evs.size() - 1, -1, -1):
		var ev: Dictionary = evs[i]
		if str(ev.get("nation_id", "")) != _human_nid:
			continue
		var txt: String = "[T%d] %s" % [int(ev.get("turn", 1)), str(ev.get("summary", ""))]
		var ex: int = int(ev.get("x", -1))
		var ey: int = int(ev.get("y", -1))
		if ex >= 0 and ey >= 0:
			var target_c: Vector2i = Vector2i(ex, ey)
			_add_modal_button(txt + "  -> Jump", func() -> void:
				close_modal()
				jump_to_cell_requested.emit(target_c)
			)
		else:
			_add_modal_info(txt)
		shown += 1
		if shown >= 20:
			break
	if shown == 0:
		_add_modal_info("No major events logged yet.")
	modal_backdrop.visible = true


func open_resume_recap_modal() -> void:
	if _engine == null or _engine.state == null:
		return
	var recap: Dictionary = _engine.get_resume_recap(_human_nid)
	if recap.is_empty():
		return
	_clear_modal("Previously On... Turn %d (%s)" % [int(recap["turn"]), str(recap["nation_name"])])
	_add_modal_info("Empire: %d Cities • %d Units • Army Stack Cap: %d" % [
		int(recap["city_count"]), int(recap["unit_count"]), int(recap["army_cap"]),
	])
	_add_modal_info("Research: %s" % str(recap["research"]))
	var wars: Array = recap.get("wars", []) as Array
	var allies: Array = recap.get("allies", []) as Array
	var vassals: Array = recap.get("vassals", []) as Array
	_add_modal_info("Active Wars: %s" % (", ".join(PackedStringArray(wars)) if not wars.is_empty() else "At Peace"))
	if not allies.is_empty():
		_add_modal_info("Loyal Allies: %s" % ", ".join(PackedStringArray(allies)))
	if not vassals.is_empty():
		_add_modal_info("Tributary Vassals: %s" % ", ".join(PackedStringArray(vassals)))
	var rec: Array = recap.get("recent_events", []) as Array
	if not rec.is_empty():
		_add_modal_info("Recent Events:")
		for ev_v: Variant in rec:
			var ev: Dictionary = ev_v as Dictionary
			_add_modal_info(" • [T%d] %s" % [int(ev.get("turn", 1)), str(ev.get("summary", ""))])
	var go_btn: Button = _add_modal_button("Resume Campaign ▶", func() -> void: close_modal())
	UITheme.style_primary_button(go_btn, _engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)))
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
	var prod_yid: String = r.get_yield_id_for_role("production", "production")
	var prod_short: String = r.get_yield_short(prod_yid)
	var cy: Dictionary = CommandProcessor.compute_city_yields(st, r, city)
	var prod_per_turn: int = maxi(1, int(cy.get(prod_yid, 1)))

	_clear_modal("Manage %s (Pop %d)" % [str(city["name"]), int(city["population"])])

	# < Prev City | Next City > cycling without closing!
	var my_cities: Array[Dictionary] = st.get_nation_cities(_human_nid)
	if my_cities.size() > 1:
		var idx: int = 0
		for i: int in range(my_cities.size()):
			if str(my_cities[i]["id"]) == city_id:
				idx = i
				break
		var nav_row: HBoxContainer = HBoxContainer.new()
		nav_row.add_theme_constant_override("separation", 10)
		var prev_cid: String = str(my_cities[(idx - 1 + my_cities.size()) % my_cities.size()]["id"])
		var next_cid: String = str(my_cities[(idx + 1) % my_cities.size()]["id"])
		var pb: Button = Button.new()
		pb.text = "◀ Prev City"
		pb.custom_minimum_size = Vector2(150, 44)
		pb.pressed.connect(func() -> void: open_city_production_modal(prev_cid))
		var nb: Button = Button.new()
		nb.text = "Next City ▶"
		nb.custom_minimum_size = Vector2(150, 44)
		nb.pressed.connect(func() -> void: open_city_production_modal(next_cid))
		nav_row.add_child(pb)
		nav_row.add_child(nb)
		modal_list.add_child(nav_row)

	# City Status & Puppet/Annex Toggle
	if bool(city.get("is_puppet", false)):
		_add_modal_info("Status: Autonomous PUPPET (zero micro, contributes 75% Gold/Sci).")
		_add_modal_button("Annex Settlement (Take Direct Control)", func() -> void:
			city_capture_decision_selected.emit(city_id, "annex")
			open_city_production_modal(city_id)
		)
		modal_backdrop.visible = true
		return

	# Citizen Focus Presets
	var focus_row: HFlowContainer = HFlowContainer.new()
	focus_row.add_theme_constant_override("h_separation", 6)
	var curr_focus: String = str(city.get("focus", "balanced"))
	for f: String in ["balanced", "food", "production", "gold", "science", "culture"]:
		var fb: Button = Button.new()
		fb.text = ("✓ " if curr_focus == f else "") + f.capitalize()
		fb.custom_minimum_size = Vector2(96, 40)
		fb.pressed.connect(func() -> void:
			city_focus_selected.emit(city_id, f)
			open_city_production_modal(city_id)
		)
		focus_row.add_child(fb)
	modal_list.add_child(focus_row)

	# Active Production & Queue
	var cur_p: Dictionary = city.get("current_production", {}) as Dictionary
	var q: Array = city.get("production_queue", []) as Array
	_add_modal_info("Current: %s (%d stored)  |  Yields: %s" % [
		_format_prod_item_name(r, cur_p) if not cur_p.is_empty() else "Idle",
		int(city.get("production_stored", 0)),
		_format_yield_line(r, cy),
	])
	if not q.is_empty():
		_add_modal_info("PRODUCTION QUEUE (%d/5):" % q.size())
		for qi: int in range(q.size()):
			var qitem: Dictionary = q[qi] as Dictionary
			var qrow: HBoxContainer = HBoxContainer.new()
			var ql: Label = Label.new()
			ql.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ql.text = "  %d. %s" % [qi + 1, _format_prod_item_name(r, qitem)]
			var qrm: Button = Button.new()
			qrm.text = "Remove"
			qrm.custom_minimum_size = Vector2(92, 38)
			var idx_cap: int = qi
			qrm.pressed.connect(func() -> void:
				city_queue_removed.emit(city_id, idx_cap)
				open_city_production_modal(city_id)
			)
			qrow.add_child(ql)
			qrow.add_child(qrm)
			modal_list.add_child(qrow)

	# Units
	_add_modal_info("UNITS")
	for uid_var: Variant in r.units.keys():
		var uid: String = str(uid_var)
		var udef: Dictionary = r.get_unit(uid)
		var req: String = str(udef.get("required_tech", ""))
		if not req.is_empty() and not unlocked.has(req):
			continue
		if str(udef.get("domain", "land")) == "naval" and not CommandProcessor._is_city_coastal(st, r, city):
			continue
		var pcost: int = CommandProcessor.get_item_production_cost(st, r, _human_nid, "unit", uid)
		var turns: int = maxi(1, int(ceil(float(pcost) / float(prod_per_turn))))
		var rcost: int = CommandProcessor.get_rush_buy_cost(st, r, city, "unit", uid)
		var cls_str: String = str(udef.get("combat_class", udef.get("role", "combat"))).capitalize()
		var desc: String = "%s [%s] — %d %s (~%dT) • STR %d • Mv %d" % [
			str(udef.get("name", uid)), cls_str, pcost, prod_short, turns,
			maxi(int(udef.get("strength", 0)), int(udef.get("ranged_strength", 0))), int(udef.get("moves", 2)),
		]
		_add_production_row(city_id, "unit", uid, desc, rcost, int(nation["treasury"]) >= rcost)

	# Buildings (with full yield & ability summary!)
	_add_modal_info("BUILDINGS")
	for bid_var: Variant in r.buildings.keys():
		var bid: String = str(bid_var)
		var bdef: Dictionary = r.get_building(bid)
		if not bool(bdef.get("buildable", true)) or built.has(bid):
			continue
		var req: String = str(bdef.get("required_tech", ""))
		if not req.is_empty() and not unlocked.has(req):
			continue
		var pcost: int = CommandProcessor.get_item_production_cost(st, r, _human_nid, "building", bid)
		var turns: int = maxi(1, int(ceil(float(pcost) / float(prod_per_turn))))
		var rcost: int = CommandProcessor.get_rush_buy_cost(st, r, city, "building", bid)
		var effect_txt: String = _describe_building_effects(r, bdef)
		var desc: String = "%s — %d %s (~%dT, Maint %d)\n   %s" % [
			str(bdef.get("name", bid)), pcost, prod_short, turns, int(bdef.get("maintenance", 0)), effect_txt,
		]
		_add_production_row(city_id, "building", bid, desc, rcost, int(nation["treasury"]) >= rcost)

	# Repeatable City Projects
	_add_modal_info("REPEATABLE PROJECTS")
	for proj: Array in [["project_gold", "Commercial Investment (60% Prod -> Gold)"], ["project_science", "Research Grant (60% Prod -> Science)"], ["project_culture", "Cultural Festival (60% Prod -> Culture)"]]:
		var pid: String = str(proj[0])
		_add_modal_button(str(proj[1]), func() -> void:
			city_production_selected.emit(city_id, "project", pid)
			close_modal()
		)

	modal_backdrop.visible = true


func _add_production_row(city_id: String, item_type: String, item_id: String, desc: String, rush_cost: int, can_rush: bool) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)

	var main_btn: Button = Button.new()
	main_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_btn.custom_minimum_size = Vector2(0, 52)
	main_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	main_btn.text = desc
	main_btn.pressed.connect(func() -> void:
		city_production_selected.emit(city_id, item_type, item_id)
		close_modal()
	)
	row.add_child(main_btn)

	var q_btn: Button = Button.new()
	q_btn.text = "+Q"
	q_btn.custom_minimum_size = Vector2(54, 52)
	q_btn.pressed.connect(func() -> void:
		city_queue_added.emit(city_id, item_type, item_id)
		open_city_production_modal(city_id)
	)
	row.add_child(q_btn)

	var buy_btn: Button = Button.new()
	buy_btn.text = "%dG" % rush_cost
	buy_btn.custom_minimum_size = Vector2(72, 52)
	buy_btn.disabled = not can_rush
	buy_btn.pressed.connect(func() -> void:
		city_rush_buy_requested.emit(city_id, item_type, item_id)
		open_city_production_modal(city_id)
	)
	row.add_child(buy_btn)
	modal_list.add_child(row)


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


func _format_yield_line(r: Ruleset, ydict: Dictionary) -> String:
	var segs: PackedStringArray = PackedStringArray()
	for yid: String in r.get_yield_ids():
		segs.append("%s %d" % [r.get_yield_short(yid), int(ydict.get(yid, 0))])
	return " | ".join(segs)


func _format_prod_item_name(r: Ruleset, prod: Dictionary) -> String:
	var itype: String = str(prod.get("item_type", ""))
	var iid: String = str(prod.get("item_id", ""))
	if itype == "unit":
		return str(r.get_unit(iid).get("name", iid))
	if itype == "building":
		return str(r.get_building(iid).get("name", iid))
	return iid.replace("project_", "Project: ").capitalize()


func _describe_building_effects(r: Ruleset, bdef: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var y: Dictionary = bdef.get("yields", {}) as Dictionary
	for yid: String in r.get_yield_ids():
		var amt: int = int(y.get(yid, 0))
		if amt != 0:
			parts.append("%s%d %s" % ["+" if amt > 0 else "", amt, r.get_yield_short(yid)])
	for ab: Variant in bdef.get("abilities", []):
		parts.append(str(ab).replace("_", " "))
	return ", ".join(parts) if not parts.is_empty() else "Civic infrastructure"


func _describe_tech_unlocks(r: Ruleset, tech_id: String) -> String:
	var items: PackedStringArray = PackedStringArray()
	for u_v: Variant in r.units.values():
		var u: Dictionary = u_v as Dictionary
		if str(u.get("required_tech", "")) == tech_id:
			items.append(str(u.get("name", u["id"])) + " (Unit)")
	for b_v: Variant in r.buildings.values():
		var b: Dictionary = b_v as Dictionary
		if str(b.get("required_tech", "")) == tech_id:
			items.append(str(b.get("name", b["id"])) + " (Bldg)")
	for i_v: Variant in r.improvements.values():
		var imp: Dictionary = i_v as Dictionary
		if str(imp.get("required_tech", "")) == tech_id:
			items.append(str(imp.get("name", imp["id"])) + " (Imp)")
	for ab: Variant in r.get_tech(tech_id).get("abilities", []):
		items.append(str(ab).replace("_", " "))
	return ", ".join(items) if not items.is_empty() else "Era advancement"


func _clear_modal(title: String) -> void:
	modal_title.text = title
	for c: Node in modal_list.get_children():
		c.queue_free()


func _add_modal_info(text: String) -> void:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_color_override("font_color", Color(0.78, 0.86, 0.96))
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
	btn.custom_minimum_size = Vector2(126, 48)
	if is_primary and _engine != null:
		UITheme.style_primary_button(btn, _engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)))
	btn.pressed.connect(cb)
	drawer_actions.add_child(btn)
