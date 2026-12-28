class_name HudDrawer
extends RefCounted
## Context drawer tile/unit/city presentation, Combat Versus card, and Yield popovers.

var hud


func _init(p_hud) -> void:
	hud = p_hud


func open_yield_popover(yield_id: String, anchor_ctrl: Control = null) -> void:
	## Phase 2.4: Tappable Top-Bar Yield Breakdown Popover showing per-city & empire sources!
	if hud._engine == null or hud._engine.state == null or hud._yield_popover == null or hud._yield_popover_vbox == null:
		return
	if hud._yield_popover.visible and hud._yield_popover_id == yield_id:
		hud.close_yield_popover()
		return
	hud.close_combat_versus()
	hud._yield_popover_id = yield_id
	hud._yield_popover_anchor = anchor_ctrl
	for ch: Node in hud._yield_popover_vbox.get_children():
		hud._yield_popover_vbox.remove_child(ch)
		ch.queue_free()

	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var ydef: Dictionary = r.get_yield(yield_id)
	var yname: String = str(ydef.get("name", yield_id.capitalize()))
	var yic: String = hud._yield_icon(r, yield_id)
	var income: Dictionary = hud._engine.get_nation_income(hud._human_nid)
	var net_val: int = int(income.get(yield_id, 0))
	var nation: Dictionary = st.nations.get(hud._human_nid, {}) as Dictionary
	var curr_yid: String = r.get_yield_id_for_role("currency", "gold")
	var exp_yid: String = r.get_yield_id_for_role("expansion", "culture")

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 8)
	var y_tex_pop: Texture2D = hud._icons.get_icon(hud._yield_minimalist_icon_id(r, yield_id))
	if y_tex_pop != null:
		hdr_row.add_child(IconLibrary.make_icon_rect(y_tex_pop, clampi(int(roundf(22.0 * hud._ui_scale)), 18, 30)))
	var h_lbl: Label = Label.new()
	h_lbl.text = ("%s Breakdown" % yname) if y_tex_pop != null else ("%s %s Breakdown" % [yic, yname])
	h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(18.0 * hud._ui_scale)), 15, 26))
	h_lbl.add_theme_color_override("font_color", Color(0.99, 0.90, 0.45))
	UITheme.apply_display_font(h_lbl, r)
	hdr_row.add_child(h_lbl)
	var close_p: Button = Button.new()
	close_p.text = "✕"
	close_p.custom_minimum_size = Vector2(roundf(34.0 * hud._ui_scale), roundf(34.0 * hud._ui_scale))
	close_p.pressed.connect(hud.close_yield_popover)
	hdr_row.add_child(close_p)
	hud._yield_popover_vbox.add_child(hdr_row)

	var body_fs: int = clampi(int(roundf(15.0 * hud._ui_scale)), 13, 22)
	var city_total: int = 0
	var cities_list: Array[Dictionary] = st.get_nation_cities(hud._human_nid)
	var shown_cities: int = 0
	for c: Dictionary in cities_list:
		var cy: Dictionary = CommandProcessor.compute_city_yields(st, r, c)
		var cv: int = int(cy.get(yield_id, 0))
		city_total += cv
		if shown_cities < 4:
			var cl: Label = Label.new()
			cl.text = "  • %s: %s%d" % [str(c["name"]), "+" if cv >= 0 else "", cv]
			cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cl.add_theme_font_size_override("font_size", body_fs)
			cl.add_theme_color_override("font_color", Color(0.88, 0.93, 0.98))
			hud._yield_popover_vbox.add_child(cl)
			shown_cities += 1
	if cities_list.size() > 4:
		var more_l: Label = Label.new()
		more_l.text = "  • (+%d more cities)" % (cities_list.size() - 4)
		more_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		more_l.add_theme_font_size_override("font_size", clampi(body_fs - 1, 12, 20))
		more_l.add_theme_color_override("font_color", Color(0.72, 0.80, 0.90))
		hud._yield_popover_vbox.add_child(more_l)

	var other_delta: int = net_val - city_total
	if other_delta != 0 or cities_list.is_empty():
		var ol: Label = Label.new()
		var other_lbl: String = "Upkeep / Policies / Trade" if other_delta < 0 else "Policies / Trade / Palace"
		ol.text = "  • %s: %s%d" % [other_lbl, "+" if other_delta >= 0 else "", other_delta]
		ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ol.add_theme_font_size_override("font_size", body_fs)
		ol.add_theme_color_override("font_color", Color(1.0, 0.54, 0.48) if other_delta < 0 else Color(0.58, 0.94, 0.72))
		hud._yield_popover_vbox.add_child(ol)

	var net_l: Label = Label.new()
	var bank_txt: String = ""
	if yield_id == curr_yid:
		bank_txt = "  (Treasury: %d)" % int(nation.get("treasury", 0))
	elif yield_id == exp_yid:
		bank_txt = "  (Bank: %d)" % int(nation.get("policy_points", 0))
	net_l.text = "Net %s: %s%d / turn%s" % [yname, "+" if net_val >= 0 else "", net_val, bank_txt]
	net_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	net_l.add_theme_font_size_override("font_size", clampi(int(roundf(16.0 * hud._ui_scale)), 14, 24))
	net_l.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82))
	hud._yield_popover_vbox.add_child(net_l)

	var det_btn: Button = Button.new()
	det_btn.name = "YieldDetailsButton"
	det_btn.text = "Empire Details →"
	det_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	det_btn.custom_minimum_size = Vector2(0, roundf(42.0 * hud._ui_scale))
	det_btn.pressed.connect(func() -> void:
		hud.close_yield_popover()
		hud.open_empire_hub_modal("cities")
	)
	hud._yield_popover_vbox.add_child(det_btn)

	hud._yield_popover.visible = true
	hud._layout_drawer_extras()



func show_buy_tile_context(city_id: String, cost_map: Dictionary) -> void:
	hud._clear_drawer_containers()
	if hud._engine == null or hud._engine.state == null or not hud._engine.state.cities.has(city_id):
		return
	if hud._drawer_collapsed:
		hud._set_drawer_collapsed(false)
	hud._drawer_has_selection = true
	hud._drawer_preview_active = false
	hud._refresh_drawer_utility_buttons()
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var city: Dictionary = st.cities[city_id] as Dictionary
	var nation: Dictionary = st.nations.get(hud._human_nid, {}) as Dictionary
	var curr_yid: String = r.get_yield_id_for_role("currency", "gold")
	var curr_short: String = r.get_yield_short(curr_yid)
	var treasury: int = int(nation.get("treasury", 0))
	var min_cost: int = 999999
	var max_cost: int = 0
	var affordable_n: int = 0
	for v: Variant in cost_map.values():
		var cv: int = int(v)
		min_cost = mini(min_cost, cv)
		max_cost = maxi(max_cost, cv)
		if treasury >= cv:
			affordable_n += 1
	var range_txt: String = ("%d" % min_cost) if min_cost == max_cost else ("%d–%d" % [min_cost, max_cost])
	hud._set_selection_badge("BUY TILE", Color(0.58, 0.36, 0.06, 0.96), Color(0.99, 0.84, 0.32, 0.98))
	hud.drawer_title.text = "%s • Buy Border Tile" % str(city["name"])
	var buy_chips: Array[Dictionary] = [
		{"icon": hud._yield_minimalist_icon_id(r, curr_yid), "text": "%d %s" % [treasury, curr_short], "color": Color(0.99, 0.88, 0.44)},
		{"icon": "btn_buy_tile", "text": "%d/%d (%s)" % [affordable_n, cost_map.size(), range_txt], "color": Color(0.86, 0.94, 1.0)},
	]
	hud._set_drawer_stat_chips(buy_chips)
	hud.drawer_details.text = "%d tiles (%d affordable) • Gold = Buy, Red = Need %s" % [
		cost_map.size(), affordable_n, curr_short,
	]
	var buy_acts: Array[Dictionary] = [
		hud._make_action_spec("Done", func() -> void: hud.deselect_requested.emit(), true, "btn_confirm", "Done", "Exit Buy Tile Mode"),
	]
	hud._populate_drawer_actions(buy_acts)



func show_rally_point_context(city_id: String) -> void:
	hud._clear_drawer_containers()
	if hud._engine == null or hud._engine.state == null or not hud._engine.state.cities.has(city_id):
		return
	if hud._drawer_collapsed:
		hud._set_drawer_collapsed(false)
	hud._drawer_has_selection = true
	hud._drawer_preview_active = false
	hud._refresh_drawer_utility_buttons()
	var city: Dictionary = hud._engine.state.cities[city_id] as Dictionary
	hud._set_selection_badge("RALLY", Color(0.58, 0.36, 0.06, 0.96), Color(0.99, 0.84, 0.32, 0.98))
	hud.drawer_title.text = "%s • Set Rally Point" % str(city["name"])
	hud._set_drawer_stat_chips([])
	hud.drawer_details.text = "Tap any passable tile on the map — newly trained combat units from %s will auto-march there!" % str(city["name"])
	var acts: Array[Dictionary] = [
		hud._make_action_spec("Cancel", func() -> void: hud.deselect_requested.emit(), false, "btn_confirm", "Cancel", "Exit Rally Point Mode"),
	]
	hud._populate_drawer_actions(acts)


func open_auto_improve_modal(unit_id: String, draft_priorities: Array = []) -> void:
	## Zero-scrollbar Dynamic Auto-Improve Worker Priority Picker (Priority 1, 2, 3 — strictly inside borders!).
	if hud._engine == null or hud._engine.state == null or not hud._engine.state.units.has(unit_id):
		return
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var unit: Dictionary = st.units[unit_id] as Dictionary
	var sc: float = hud._ui_scale
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))

	var all_imps: Array[String] = WorldSystems.get_available_improvement_priority_ids(r)
	if all_imps.is_empty():
		return

	var prios: Array[String] = []
	var src_p: Array = draft_priorities
	if src_p.is_empty():
		src_p = unit.get("auto_improve_priorities", []) as Array
	if src_p.is_empty():
		src_p = (st.nations.get(hud._human_nid, {}) as Dictionary).get("worker_auto_priorities", []) as Array
	for pv: Variant in src_p:
		var ps: String = str(pv)
		if all_imps.has(ps) and not prios.has(ps):
			prios.append(ps)
	for iid: String in all_imps:
		if prios.size() >= 3:
			break
		if not prios.has(iid):
			prios.append(iid)
	while prios.size() < mini(3, all_imps.size()):
		prios.append(all_imps[0])

	hud._clear_modal("⚙ Auto-Improve Priorities (Inside Borders)")

	var intro: Label = Label.new()
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 11, 19))
	intro.add_theme_color_override("font_color", Color(0.84, 0.90, 0.98))
	intro.text = "Set your Builder's improvement priority order (1st → 2nd → 3rd). Workers operate strictly inside your empire borders and pause automatically if an enemy approaches."
	hud.modal_list.add_child(intro)

	var slot_labels: Array[String] = ["Priority 1 (Highest)", "Priority 2 (Second)", "Priority 3 (Third)"]
	var slot_cols: Array[Color] = [Color(0.98, 0.80, 0.22), Color(0.32, 0.80, 0.96), Color(0.46, 0.88, 0.56)]
	var ai_ic_px: int = clampi(int(roundf(18.0 * sc)), 14, 24)
	for slot_idx: int in range(mini(3, prios.size())):
		var cur_imp: String = prios[slot_idx]
		var card_p: PanelContainer = PanelContainer.new()
		var csb: StyleBoxFlat = StyleBoxFlat.new()
		csb.bg_color = Color(0.15, 0.10, 0.065, 0.94)
		csb.border_color = slot_cols[slot_idx]
		csb.set_border_width_all(0)
		csb.border_width_left = 4
		csb.border_width_bottom = 1
		csb.set_corner_radius_all(6)
		csb.set_content_margin_all(8)
		card_p.add_theme_stylebox_override("panel", csb)

		var cvb: VBoxContainer = VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 5)
		var slbl_row: HBoxContainer = HBoxContainer.new()
		slbl_row.add_theme_constant_override("separation", 6)
		var med_tex: Texture2D = hud._icons.get_icon("star")
		if med_tex != null:
			slbl_row.add_child(IconLibrary.make_icon_rect(med_tex, ai_ic_px))
		var slbl: Label = Label.new()
		slbl.text = slot_labels[slot_idx]
		slbl.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 11, 19))
		slbl.add_theme_color_override("font_color", slot_cols[slot_idx])
		slbl_row.add_child(slbl)
		cvb.add_child(slbl_row)

		var opts_row: HFlowContainer = HFlowContainer.new()
		opts_row.add_theme_constant_override("h_separation", 6)
		opts_row.add_theme_constant_override("v_separation", 5)
		for iid: String in all_imps:
			var idef: Dictionary = r.get_improvement(iid)
			var iname: String = str(idef.get("name", iid.capitalize()))
			var iicon: String = hud._improvement_icon(iid, idef)
			var is_sel: bool = (iid == cur_imp)
			var ib: Button = Button.new()
			ib.name = "AutoPrio_%d_%s" % [slot_idx + 1, iid]
			var imp_ic_id: String = "ic_hammer"
			match iid:
				"farm":
					imp_ic_id = "food"
				"mine":
					imp_ic_id = "production"
				"lumber_mill":
					imp_ic_id = "ic_growth"
				"trading_post":
					imp_ic_id = "gold"
				"road":
					imp_ic_id = "btn_road"
			IconLibrary.apply_button_icon(ib, hud._icons.get_icon(imp_ic_id), ai_ic_px, ("● " if is_sel else "") + iname, ("● " if is_sel else "") + "%s %s" % [iicon, iname])
			ib.custom_minimum_size = Vector2(roundf(122.0 * sc), roundf(34.0 * sc))
			ib.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * sc)), 10, 18))
			if is_sel:
				UITheme.style_primary_button(ib, slot_cols[slot_idx])
			var s_i: int = slot_idx
			var pick_id: String = iid
			ib.pressed.connect(func() -> void:
				var nxt: Array = prios.duplicate()
				var old_idx: int = nxt.find(pick_id)
				if old_idx >= 0 and old_idx != s_i:
					var tmp_s: String = str(nxt[s_i])
					nxt[s_i] = pick_id
					nxt[old_idx] = tmp_s
				else:
					nxt[s_i] = pick_id
				open_auto_improve_modal(unit_id, nxt)
			)
			opts_row.add_child(ib)
		cvb.add_child(opts_row)
		card_p.add_child(cvb)
		hud.modal_list.add_child(card_p)

	var foot: HBoxContainer = HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	var go_btn: Button = Button.new()
	go_btn.name = "AutoImproveConfirmBtn"
	IconLibrary.apply_button_icon(go_btn, hud._icons.get_icon("ic_check"), clampi(int(roundf(20.0 * sc)), 16, 26), "Start Auto-Improve", "Start Auto-Improve")
	go_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go_btn.custom_minimum_size = Vector2(0, roundf(44.0 * sc))
	UITheme.style_primary_button(go_btn, accent)
	var final_prios: Array = prios.duplicate()
	go_btn.pressed.connect(func() -> void:
		hud.close_modal()
		hud.unit_auto_improve_requested.emit(unit_id, true, final_prios)
	)
	foot.add_child(go_btn)

	if bool(unit.get("auto_improve", false)):
		var stop_btn: Button = Button.new()
		stop_btn.name = "AutoImproveModalStopBtn"
		hud._icons.apply_auto_button_icon(stop_btn, "⏹ Stop", clampi(int(roundf(20.0 * sc)), 16, 26))
		stop_btn.custom_minimum_size = Vector2(roundf(110.0 * sc), roundf(44.0 * sc))
		UITheme.style_primary_button(stop_btn, Color(0.84, 0.30, 0.24))
		stop_btn.pressed.connect(func() -> void:
			hud.close_modal()
			hud.unit_auto_improve_requested.emit(unit_id, false, [])
		)
		foot.add_child(stop_btn)

	var cancel_btn: Button = Button.new()
	hud._icons.apply_auto_button_icon(cancel_btn, "✕ Cancel", clampi(int(roundf(18.0 * sc)), 14, 24))
	cancel_btn.custom_minimum_size = Vector2(roundf(110.0 * sc), roundf(44.0 * sc))
	cancel_btn.pressed.connect(hud.close_modal)
	foot.add_child(cancel_btn)
	hud.modal_list.add_child(foot)

	hud._configure_modal_layout(true, 700.0)
	hud.modal_backdrop.visible = true


func show_tile_context(
	cell: Vector2i,
	selected_unit: Dictionary,
	selected_city: Dictionary,
	preview_move_cell: Vector2i = Vector2i(-1, -1),
	preview_move_cost: float = 0.0,
	preview_turns: int = 0
) -> void:
	hud._clear_drawer_containers()

	if hud._engine == null or hud._engine.state == null or cell.x < 0:
		hud._drawer_has_selection = false
		hud._drawer_preview_active = false
		hud._set_selection_badge("", Color.TRANSPARENT, Color.TRANSPARENT)
		hud._refresh_drawer_utility_buttons()
		hud.drawer_title.text = "Tap any hex"
		hud.drawer_details.text = "Drag to pan • Pinch: City / Tactical / Regional / Atlas"
		return

	hud._drawer_has_selection = true
	hud._drawer_preview_active = (preview_move_cell.x >= 0 and not selected_unit.is_empty())
	hud._refresh_drawer_utility_buttons()

	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var tile: Dictionary = st.get_tile(cell)
	var city_term: String = r.get_term("city", "City")

	# Multi-Turn Waypoint Confirmation Banner
	if preview_move_cell.x >= 0 and preview_turns > 1 and not selected_unit.is_empty():
		if hud._drawer_collapsed:
			hud._set_drawer_collapsed(false)
		var udef_w: Dictionary = r.get_unit(str(selected_unit["type_id"]))
		var army_w: Array[Dictionary] = st.get_combat_units_at(cell, r, hud._human_nid)
		var march_as_army: bool = (army_w.size() > 1 and not hud._split_single_unit and str(udef_w.get("role", "combat")) != "civilian")
		hud._set_selection_badge("ARMY MARCH" if march_as_army else "MARCH", Color(0.10, 0.42, 0.56, 0.96), Color(0.45, 0.92, 1.0, 0.98))
		hud.drawer_title.text = "Waypoint (%d,%d)" % [preview_move_cell.x, preview_move_cell.y]
		var wp_chips: Array[Dictionary] = [
			{"icon": "moves", "text": "~%dT" % preview_turns, "color": Color(0.62, 0.94, 1.0)},
		]
		hud._set_drawer_stat_chips(wp_chips)
		hud.drawer_details.text = "Tap hex again or March to auto-move %s across %d turns" % [
			("entire Army (x%d)" % army_w.size()) if march_as_army else str(udef_w.get("name", selected_unit["type_id"])), preview_turns,
		]
		var target_c: Vector2i = preview_move_cell
		var wp_acts: Array[Dictionary] = [
			hud._make_action_spec("March", func() -> void: hud.confirm_waypoint_requested.emit(), true, "btn_confirm", "March", "Confirm Multi-Turn March (~%dT)" % preview_turns),
			hud._make_action_spec("Tile", func() -> void: hud.inspect_preview_tile_requested.emit(target_c), false, "btn_inspect", "Tile", "Inspect Target Tile"),
		]
		hud._populate_drawer_actions(wp_acts)
		return

	# 2-Tap Move Confirmation Banner
	if preview_move_cell.x >= 0 and not selected_unit.is_empty():
		if hud._drawer_collapsed:
			hud._set_drawer_collapsed(false)
		var udef_p: Dictionary = r.get_unit(str(selected_unit["type_id"]))
		hud._set_selection_badge("MOVE", Color(0.58, 0.36, 0.06, 0.96), Color(0.99, 0.84, 0.32, 0.98))
		hud.drawer_title.text = "Move → (%d,%d)" % [preview_move_cell.x, preview_move_cell.y]
		var mv_chips: Array[Dictionary] = [
			{"icon": "moves", "text": "%.1f MP" % preview_move_cost, "color": Color(0.99, 0.88, 0.44)},
		]
		hud._set_drawer_stat_chips(mv_chips)
		hud.drawer_details.text = "Tap hex again or Move to send %s" % str(udef_p.get("name", selected_unit["type_id"]))
		var mv_acts: Array[Dictionary] = [
			hud._make_action_spec("Move", func() -> void: hud.confirm_move_requested.emit(), true, "btn_confirm", "Move", "Confirm Unit Move"),
		]
		hud._populate_drawer_actions(mv_acts)
		return

	# =========================================================================
	# FRIENDLY UNIT / GREAT HERO SELECTED — Dedicated Separate Unit Grid!
	# =========================================================================
	if not selected_unit.is_empty() and str(selected_unit["nation_id"]) == hud._human_nid:
		var udef: Dictionary = r.get_unit(str(selected_unit["type_id"]))
		var is_hero_u: bool = bool(selected_unit.get("is_hero", false))
		var hdef_u: Dictionary = r.get_hero(str(selected_unit.get("hero_id", selected_unit["type_id"]))) if is_hero_u else {}
		var abilities: Array = CommandProcessor.collect_unit_abilities(st, r, selected_unit)
		var eff_str: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, selected_unit, "strength")))
		var eff_rng: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, selected_unit, "ranged_strength")))
		var eff_range: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(st, r, selected_unit, "range"))))
		var eff_sight: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, selected_unit, "sight")))
		var is_civ: bool = (str(udef.get("role", "combat")) == "civilian") and not is_hero_u
		var army_here: Array[Dictionary] = st.get_combat_units_at(cell, r, hud._human_nid)
		var cap: int = CommandProcessor.get_nation_army_capacity(st, r, hud._human_nid)
		var ch: int = int(selected_unit.get("charges", -1))
		var lvl: int = int(selected_unit.get("level", 1))
		var promo_compact: String = hud._format_unit_promotions_compact(r, selected_unit)
		var lvl_tag: String = " L%d" % lvl if (lvl > 1 or not promo_compact.is_empty()) else ""
		var promo_suffix: String = (" • " + promo_compact) if not promo_compact.is_empty() else ""

		var is_sleeping: bool = bool(selected_unit.get("sleeping", false))
		var is_skipped: bool = bool(selected_unit.get("skipped_turn", false))
		var is_auto_exp: bool = bool(selected_unit.get("auto_explore", false))
		var is_auto_imp: bool = bool(selected_unit.get("auto_improve", false))
		var mt_arr: Array = selected_unit.get("move_target", []) as Array
		var has_waypoint: bool = mt_arr.size() == 2
		var order_tag: String = ""
		if has_waypoint:
			order_tag = " • March→(%d,%d)" % [int(mt_arr[0]), int(mt_arr[1])]
		elif is_auto_imp:
			var p_names: PackedStringArray = PackedStringArray()
			for pv_o: Variant in (selected_unit.get("auto_improve_priorities", []) as Array):
				p_names.append(str(r.get_improvement(str(pv_o)).get("name", str(pv_o))))
			order_tag = " • Auto: " + " > ".join(p_names) if not p_names.is_empty() else " • Auto-Improving"
		elif is_auto_exp:
			order_tag = " • Exploring"
		elif is_sleeping:
			order_tag = " • Sleeping"
		elif is_skipped:
			order_tag = " • Skipped"

		var friendly_here: Array[Dictionary] = []
		for u_fh: Dictionary in st.get_units_at(cell):
			if str(u_fh["nation_id"]) == hud._human_nid:
				friendly_here.append(u_fh)
		var sel_stack_idx: int = 0
		for fi_idx: int in range(friendly_here.size()):
			if str(friendly_here[fi_idx]["id"]) == str(selected_unit["id"]):
				sel_stack_idx = fi_idx + 1
				break

		if is_hero_u:
			var h_badge: String = "★ HERO %d/%d" % [sel_stack_idx, friendly_here.size()] if friendly_here.size() > 1 else "★ HERO"
			hud._set_selection_badge(h_badge, Color(0.56, 0.36, 0.05, 0.96), Color(1.0, 0.86, 0.28, 0.98))
		else:
			var badge_tag: String = "UNIT %d/%d" % [sel_stack_idx, friendly_here.size()] if friendly_here.size() > 1 else "UNIT"
			hud._set_selection_badge(badge_tag, Color(0.11, 0.45, 0.27, 0.96), Color(0.52, 0.95, 0.68, 0.98))

		# Minimalist icon stat chips matching Top Bar & Drawer action icon aesthetic
		var u_chips: Array[Dictionary] = [
			{"icon": "hp", "text": "%d/%d" % [int(selected_unit["hp"]), int(selected_unit["max_hp"])], "color": Color(0.56, 0.95, 0.68)},
			{"icon": "moves", "text": "%.1f/%.1f" % [float(selected_unit["moves_left"]), float(selected_unit["max_moves"])], "color": Color(0.68, 0.90, 1.0)},
		]
		if eff_str > 0:
			u_chips.append({"icon": "attack", "text": "%d" % eff_str, "color": Color(0.99, 0.84, 0.56)})
		if eff_rng > 0:
			u_chips.append({"icon": "ranged", "text": "%d(R%d)" % [eff_rng, eff_range], "color": Color(0.98, 0.78, 0.46)})
		u_chips.append({"icon": "sight", "text": "%d" % eff_sight, "color": Color(0.82, 0.88, 0.98)})
		if is_hero_u and int(selected_unit.get("hero_power_charges", -1)) > 0:
			u_chips.append({"icon": "star", "text": "%d Chg" % int(selected_unit["hero_power_charges"]), "color": Color(1.0, 0.86, 0.26)})
		elif r.is_unit_infinite_charges(str(selected_unit.get("type_id", ""))):
			u_chips.append({"icon": "production", "text": "∞ Chg", "color": Color(0.54, 0.96, 0.72)})
		elif ch > 0:
			u_chips.append({"icon": "production", "text": "%d Chg" % ch, "color": Color(0.98, 0.84, 0.48)})
		if lvl > 1 or not promo_compact.is_empty():
			u_chips.append({"icon": "star", "text": "L%d" % lvl, "color": Color(1.0, 0.90, 0.40)})
		hud._set_drawer_stat_chips(u_chips)

		if is_hero_u:
			hud.drawer_title.text = "%s %s — %s" % [
				str(hdef_u.get("emblem", "★")),
				str(hdef_u.get("name", selected_unit["type_id"])),
				str(hdef_u.get("title", "Great Hero")),
			]
			var aura_txt: String = str(hdef_u.get("aura_desc", ""))
			hud.drawer_details.text = "Aura: %s  •  Power: %s%s" % [
				aura_txt if not aura_txt.is_empty() else "Inspires nearby empire",
				str(hdef_u.get("power_name", "Heroic Action")),
				order_tag,
			]
		elif friendly_here.size() > 1:
			hud.drawer_title.text = "▶ %s%s" % [
				str(udef.get("name", selected_unit["type_id"])), lvl_tag,
			]
			var stack_names: PackedStringArray = PackedStringArray()
			for fu: Dictionary in friendly_here:
				var f_name: String = str(r.get_unit(str(fu["type_id"])).get("name", fu["type_id"]))
				if str(fu["id"]) == str(selected_unit["id"]):
					stack_names.append("[▶ %s]" % f_name)
				else:
					stack_names.append(f_name)
			hud.drawer_details.text = "%s%s%s  |  %s" % [
				str(selected_unit.get("stance", "balanced")).capitalize(), promo_suffix, order_tag,
				" • ".join(stack_names),
			]
		else:
			hud.drawer_title.text = "%s%s" % [
				str(udef.get("name", selected_unit["type_id"])), lvl_tag,
			]
			var cls_name: String = CombatResolver.get_unit_combat_class(r, selected_unit).replace("_", " ").capitalize()
			hud.drawer_details.text = "%s • %s • Army Cap %d%s%s" % [
				cls_name, str(selected_unit.get("stance", "balanced")).capitalize(), cap, promo_suffix, order_tag,
			]

		var uid: String = str(selected_unit["id"])
		# Stacked Unit Selector Strip — highlights active unit in stack
		if friendly_here.size() > 1 and hud._stack_strip != null:
			for fu: Dictionary in friendly_here:
				var fu_id: String = str(fu["id"])
				var fu_def: Dictionary = r.get_unit(str(fu["type_id"]))
				var is_sel_u: bool = (fu_id == uid)
				var fu_lbl: String = "%s%s" % [
					"▶ " if is_sel_u else "",
					str(fu_def.get("name", fu["type_id"])),
				]
				var sbtn: Button = hud._create_action_btn_node(
					fu_lbl,
					func() -> void: hud.jump_to_unit_requested.emit(fu_id),
					is_sel_u, "", "__KEEP__",
					"Select %s (HP %d/%d)" % [str(fu_def.get("name", fu["type_id"])), int(fu["hp"]), int(fu["max_hp"])]
				)
				sbtn.custom_minimum_size = Vector2(roundf(68.0 * hud._ui_scale), roundf(32.0 * hud._ui_scale))
				sbtn.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * hud._ui_scale)), 12, 21))
				hud._stack_strip.add_child(sbtn)
			hud._stack_strip.visible = not hud._drawer_collapsed

		# If standing inside a friendly city, show clear clickable hint (2nd tap on hex or tap chip -> City grid!)
		var has_friendly_city: bool = (not selected_city.is_empty() and str(selected_city["nation_id"]) == hud._human_nid)
		if has_friendly_city:
			var c_cell: Vector2i = cell
			hud._set_co_entity_chip(
				"Also here: %s (tap hex again for %s)" % [str(selected_city["name"]), city_term],
				func() -> void: hud.select_city_on_cell_requested.emit(c_cell),
				"Switch selection to %s" % str(selected_city["name"]),
				"btn_manage"
			)

		# Dedicated Builder Build Ribbon (floats cleanly above the drawer with minimalist icons)
		var builder_acts: Array[Dictionary] = []
		if AbilitiesDSL.has_flag(abilities, "can_build_improvements") and float(selected_unit["moves_left"]) > 0.001 and str(tile.get("city_id", "")).is_empty():
			var nation: Dictionary = st.nations[hud._human_nid] as Dictionary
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
					var y_delta: String = hud._describe_yield_deltas_compact(r, idef.get("yields", {}) as Dictionary)
					var imp_name: String = str(idef.get("name", iid))
					var imp_ic_id: String = hud._improvement_minimalist_icon_id(iid)
					var imp_tip: String = "%s (%s)" % [imp_name, y_delta] if not y_delta.is_empty() else imp_name
					builder_acts.append(hud._make_action_spec(imp_name, func() -> void:
						hud.build_improvement_requested.emit(uid, iid)
					, false, imp_ic_id, imp_name, imp_tip))
			if AbilitiesDSL.has_flag(abilities, "can_build_road") and not bool(tile.get("has_road", false)) and str(r.get_terrain(str(tile["terrain"])).get("domain", "land")) == "land":
				builder_acts.append(hud._make_action_spec("Road", func() -> void: hud.build_road_requested.emit(uid), false, "btn_road", "Road", "Build Road (0.5x movement cost)"))

		# Fixed-Order Zero-Overflow Unit Action Grid (Unit actions ONLY — max 10, Icon + 1-Word Caption!)
		var unit_acts: Array[Dictionary] = []
		var has_moves: bool = float(selected_unit["moves_left"]) > 0.001

		# Great Hero Exclusive Active Power Button!
		if is_hero_u and not hdef_u.is_empty():
			var p_cd: int = int(selected_unit.get("hero_power_cd", 0))
			var p_chg: int = int(selected_unit.get("hero_power_charges", -1))
			var p_ready: bool = (p_cd <= 0) and (p_chg != 0) and not bool(selected_unit.get("acted_this_turn", false))
			var p_raw: String = str(hdef_u.get("power_name", "Power"))
			var p_words: PackedStringArray = p_raw.split(" ", false)
			var p_short: String = p_words[p_words.size() - 1] if p_words.size() >= 2 and p_words[0] in ["War", "Royal", "Tempest"] else (p_words[0] if not p_words.is_empty() else "Power")
			if p_short.length() > 7:
				p_short = p_short.substr(0, 6)
			var p_lbl: String = p_short if p_cd <= 0 else ("%dT" % p_cd)
			var p_tip: String = "%s: %s%s" % [
				str(hdef_u.get("power_name", "Hero Power")),
				str(hdef_u.get("power_desc", "")),
				(" (Recharging: %dT)" % p_cd) if p_cd > 0 else ((" (%d charges)" % p_chg) if p_chg > 0 else ""),
			]
			unit_acts.append(hud._make_action_spec(p_lbl, func() -> void:
				hud.hero_power_requested.emit(uid)
			, p_ready, "star", p_lbl, p_tip, not p_ready))

		if AbilitiesDSL.has_flag(abilities, "can_found_city"):
			var f_lbl: String = r.get_term("found_city", "Found")
			unit_acts.append(hud._make_action_spec(f_lbl, func() -> void: hud.found_city_requested.emit(uid), true, "btn_found", f_lbl, "Found new settlement"))

		# Tech-Gated Dynamic Auto-Improve Worker Button (P1 / P2 / P3 strictly inside borders!)
		if AbilitiesDSL.has_flag(abilities, "can_build_improvements"):
			var aw_gate: Dictionary = WorldSystems.is_auto_workers_unlocked(st, r, hud._human_nid)
			if not bool(aw_gate.get("unlocked", true)):
				var req_aw: String = str(aw_gate.get("required_tech_name", "Masonry"))
				unit_acts.append(hud._make_action_spec(
					"Auto",
					func() -> void: hud.show_toast("Research %s to unlock Auto-Improve Workers!" % req_aw),
					false, "ic_lock", "Auto",
					"Locked: Research %s to unlock Dynamic Auto-Improve Workers (P1/P2/P3 strictly inside borders)" % req_aw,
					true
				))
			elif is_auto_imp:
				unit_acts.append(hud._make_action_spec("Stop", func() -> void: hud.unit_auto_improve_requested.emit(uid, false, []), true, "btn_explore", "Stop", "Stop Auto-Improve"))
				unit_acts.append(hud._make_action_spec("Prios", func() -> void: open_auto_improve_modal(uid), false, "ic_settings", "Prios", "Edit Auto-Improve Priority 1/2/3 Order"))
			else:
				unit_acts.append(hud._make_action_spec("Auto", func() -> void: open_auto_improve_modal(uid), true, "ic_auto_work", "Auto", "Dynamic Auto-Improve (choose Priority 1/2/3 — strictly inside borders)"))

		if not hud._engine.get_available_promotions(selected_unit).is_empty():
			unit_acts.append(hud._make_action_spec("Promo", func() -> void: hud.open_promotion_modal(uid), true, "star", "Promo", "Choose Veteran Promotion"))

		# Plunder Hostile Trade Caravan Plaque (v0.4.1)
		var raidable_tr: Array[Dictionary] = EspionageCouncilProcessor.get_plunderable_routes_for_unit(st, r, selected_unit)
		if not raidable_tr.is_empty():
			var raid_rid: String = str((raidable_tr[0] as Dictionary).get("id", ""))
			unit_acts.append(hud._make_action_spec(
				"Raid",
				func() -> void: hud.plunder_trade_route_requested.emit(uid, raid_rid),
				true, "ic_caravan", "Raid",
				"Plunder adjacent enemy Trade Caravan for Gold bounty & +10 HP!"
			))

		if not is_civ:
			var curr_st: String = str(selected_unit.get("stance", "balanced"))
			var next_st: String = "assault" if curr_st == "balanced" else ("skirmish" if curr_st == "assault" else "balanced")
			var st_ic_id: String = "btn_stance_assault" if next_st == "assault" else ("btn_stance_skirmish" if next_st == "skirmish" else "btn_stance_balanced")
			var st_cap: String = "Assault" if next_st == "assault" else ("Skirmish" if next_st == "skirmish" else "Balanced")
			unit_acts.append(hud._make_action_spec(st_cap, func() -> void:
				hud.unit_stance_requested.emit(uid, next_st, not hud._split_single_unit)
			, false, st_ic_id, st_cap, "Switch stance to %s" % next_st.capitalize()))

			unit_acts.append(hud._make_action_spec(
				"Fortify",
				func() -> void: hud.unit_stance_requested.emit(uid, "fortify", not hud._split_single_unit),
				false, "btn_fortify", "Fortify",
				"Fortify (+15% to +25% Defense)" if has_moves else "Fortify (No moves left)",
				not has_moves
			))

			if is_auto_exp:
				unit_acts.append(hud._make_action_spec("Stop", func() -> void: hud.unit_auto_explore_requested.emit(uid, false), true, "btn_explore", "Stop", "Stop Auto-Explore"))
			else:
				unit_acts.append(hud._make_action_spec("Explore", func() -> void: hud.unit_auto_explore_requested.emit(uid, true), false, "btn_explore", "Explore", "Auto-Explore Fog"))

		var can_skip: bool = has_moves and not is_skipped and not is_sleeping
		unit_acts.append(hud._make_action_spec(
			"Skip",
			func() -> void: hud.unit_skip_requested.emit(uid),
			false, "btn_skip", "Skip",
			"Skip Turn" if can_skip else "Skip (Already resting or out of moves)",
			not can_skip
		))

		if is_sleeping:
			unit_acts.append(hud._make_action_spec("Wake", func() -> void: hud.unit_sleep_requested.emit(uid, false), true, "btn_wake", "Wake", "Wake Unit"))
		else:
			unit_acts.append(hud._make_action_spec("Sleep", func() -> void: hud.unit_sleep_requested.emit(uid, true), false, "btn_sleep", "Sleep", "Sleep Until Enemy Near"))

		var up_info: Dictionary = CommandProcessor.get_unit_upgrade_info(st, r, selected_unit)
		if bool(up_info.get("ok", false)) and has_moves:
			unit_acts.append(hud._make_action_spec(
				"Upgrade",
				func() -> void: hud.unit_upgrade_requested.emit(uid),
				false, "btn_upgrade", "Upgrade",
				"Upgrade to %s (%d Gold)" % [str(up_info["next_name"]), int(up_info["gold_cost"])]
			))

		if not is_civ and army_here.size() > 1:
			unit_acts.append(hud._make_action_spec(
				"Solo" if hud._split_single_unit else "Army",
				func() -> void: hud.army_split_mode_toggled.emit(),
				false,
				"btn_split" if hud._split_single_unit else "btn_army",
				"Solo" if hud._split_single_unit else "Army",
				"Order Mode: %s — tap to toggle moving whole Army together vs single unit" % ("Single Unit" if hud._split_single_unit else "Whole Army (x%d)" % army_here.size())
			))

		if has_waypoint:
			unit_acts.append(hud._make_action_spec("Unmark", func() -> void: hud.unit_cancel_waypoint_requested.emit(uid), false, "btn_cancel_wp", "Unmark", "Cancel Waypoint Path"))

		# Inspect is ALWAYS last for rock-solid muscle memory!
		unit_acts.append(hud._make_action_spec("Inspect", func() -> void: hud.open_unit_inspect_modal(cell, uid), false, "btn_inspect", "Inspect", "Inspect Unit Details"))

		hud._populate_drawer_actions(unit_acts, builder_acts)
		return

	# =========================================================================
	# FRIENDLY CITY SELECTED — Dedicated Separate City Grid!
	# =========================================================================
	if not selected_city.is_empty() and str(selected_city["nation_id"]) == hud._human_nid:
		var cid: String = str(selected_city["id"])
		var cy: Dictionary = CommandProcessor.compute_city_yields(st, r, selected_city)
		var cstats: Dictionary = CommandProcessor.get_city_combat_stats(st, r, selected_city)
		var prod: Dictionary = selected_city.get("current_production", {}) as Dictionary
		var prod_txt: String = "Idle"
		if not prod.is_empty():
			var pinfo: Dictionary = hud._get_production_progress_info(st, r, selected_city, cy)
			if bool(pinfo["is_project"]):
				prod_txt = str(pinfo["name"])
			else:
				prod_txt = "%s %d%% (~%dT)" % [str(pinfo["name"]), int(pinfo["pct"]), int(pinfo["turns_left"])]
		var enc_c: Dictionary = WorldSystems.get_city_encirclement_info(st, r, selected_city)
		var besieged: bool = CommandProcessor.is_city_besieged(st, r, selected_city) or bool(enc_c.get("besieged", false))
		var status_str: String = " [P]" if bool(selected_city.get("is_puppet", false)) else (" [🔥ENCIRCLED]" if bool(enc_c.get("besieged", false)) else (" [BESIEGED]" if besieged else ""))
		hud._set_selection_badge(city_term.to_upper(), Color(0.58, 0.38, 0.05, 0.96), Color(1.0, 0.88, 0.32, 0.98))
		hud.drawer_title.text = "%s%s • Pop %d • %s" % [
			str(selected_city["name"]), status_str,
			int(selected_city["population"]), prod_txt,
		]
		var c_chips: Array[Dictionary] = [
			{"icon": "defense", "text": "%d" % int(cstats["defense"]), "color": Color(0.84, 0.92, 1.0)},
		]
		for yid: String in r.get_yield_ids():
			var ydef_c: Dictionary = r.get_yield(yid)
			var ycol_c: Color = Color.from_string(str(ydef_c.get("color", "#e2e8f0")), Color(0.92, 0.95, 0.98))
			c_chips.append({"icon": hud._yield_minimalist_icon_id(r, yid), "text": "+%d" % int(cy.get(yid, 0)), "color": ycol_c})
		hud._set_drawer_stat_chips(c_chips)
		var q_sz: int = (selected_city.get("production_queue", []) as Array).size()
		var gov_s: String = ""
		if bool(selected_city.get("governor", false)):
			var gdef_c: Dictionary = r.get_governor(str(selected_city.get("governor_personality", "")))
			gov_s = "  •  %s %s" % [str(gdef_c.get("icon", "🤖")), str(gdef_c.get("name", "Governor"))]
		var rp_s: String = ""
		var rp_c: Array = selected_city.get("rally_point", []) as Array
		if rp_c.size() >= 2:
			rp_s = "  •  Rally (%d,%d)" % [int(rp_c[0]), int(rp_c[1])]
		var atk_rng_s: String = "  •  ATK %d(R%d%s)" % [
			int(cstats["ranged_strength"]),
			int(cstats["attack_range"]),
			", 2x" if int(cstats.get("attacks_per_turn", 1)) >= 2 else "",
		] if int(cstats["ranged_strength"]) > 0 else ""
		hud.drawer_details.text = "HP %d/%d%s  •  Queue %d  •  Bldgs %d%s%s" % [
			int(selected_city["hp"]), int(selected_city["max_hp"]), atk_rng_s, q_sz, (selected_city.get("buildings", []) as Array).size(), gov_s, rp_s,
		]

		# If friendly unit(s) are garrisoned here, show clear clickable switch-back hint!
		var garrison_here: Array[Dictionary] = []
		for u_gh: Dictionary in st.get_units_at(cell):
			if str(u_gh["nation_id"]) == hud._human_nid:
				garrison_here.append(u_gh)
		if not garrison_here.is_empty():
			var first_u: Dictionary = garrison_here[0]
			var first_uid: String = str(first_u["id"])
			var first_uname: String = str(r.get_unit(str(first_u["type_id"])).get("name", first_u["type_id"]))
			var g_lbl: String = "Garrison: %s (x%d) — tap to select Unit" % [first_uname, garrison_here.size()] if garrison_here.size() > 1 else "Garrison: %s — tap to select Unit" % first_uname
			hud._set_co_entity_chip(g_lbl, func() -> void: hud.jump_to_unit_requested.emit(first_uid), "Select garrisoned unit", "btn_army")

		var city_acts: Array[Dictionary] = [
			hud._make_action_spec("City", func() -> void: hud.open_city_production_modal(cid), true, "btn_manage", "City", "Manage %s Production & Info" % city_term),
			hud._make_action_spec("View", func() -> void: hud.focus_city_grandeur_requested.emit(cid), false, "btn_zoom_city", "View", "City Grandeur View"),
			hud._make_action_spec("+Tile", func() -> void: hud.city_buy_tile_mode_requested.emit(cid), false, "btn_buy_tile", "+Tile", "Buy Adjacent Border Tile"),
			hud._make_action_spec("Rally", func() -> void: hud.city_rally_mode_requested.emit(cid), false, "ic_rally", "Rally", "Set Rally Point for newly trained combat units"),
		]
		if int(cstats["ranged_strength"]) > 0:
			var rem_shots: int = int(cstats.get("attacks_remaining", 0))
			var fired_already: bool = (rem_shots <= 0)
			var fire_cap: String = ("Fire(%d)" % rem_shots) if (rem_shots >= 2) else "Fire"
			var fire_tip: String = (
				"City Bombardment: ATK %d, Range %d%s (%d volleys left)" % [
					int(cstats["ranged_strength"]),
					int(cstats["attack_range"]),
					(", %d%% Splash" % int(cstats.get("splash_pct", 0))) if int(cstats.get("splash_pct", 0)) > 0 else "",
					rem_shots,
				]
			) if not fired_already else "Fire (All bombardment volleys used this turn)"
			city_acts.append(hud._make_action_spec(
				fire_cap,
				func() -> void: hud.city_bombard_mode_requested.emit(cid),
				false, "btn_bombard", fire_cap,
				fire_tip,
				fired_already
			))
		if r.is_mechanic_enabled("home_market", CommandProcessor.collect_nation_abilities(st, r, hud._human_nid)):
			city_acts.append(hud._make_action_spec("Market", func() -> void: hud.open_market_modal(cid), false, "btn_market", "Market", "Home Market"))
		hud._populate_drawer_actions(city_acts)
		return

	# Fog-Honest Visible Enemy / Neutral / Raider Unit Inspection!
	var is_explored: bool = hud._human_nid.is_empty() or (tile.get("explored_by", []) as Array).has(hud._human_nid)
	var is_visible: bool = hud._human_nid.is_empty() or (tile.get("visible_by", []) as Array).has(hud._human_nid)
	var foreign_units: Array[Dictionary] = []
	if is_visible:
		for u: Dictionary in st.get_units_at(cell):
			if str(u["nation_id"]) != hud._human_nid:
				foreign_units.append(u)
		foreign_units.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var fa: int = 1 if CombatResolver.is_frontline_class(CombatResolver.get_unit_combat_class(r, a)) else 0
			var fb: int = 1 if CombatResolver.is_frontline_class(CombatResolver.get_unit_combat_class(r, b)) else 0
			if fa != fb:
				return fa > fb
			return int(a.get("hp", 0)) > int(b.get("hp", 0))
		)

	var tdef: Dictionary = r.get_terrain(str(tile["terrain"]))
	var total_def_bonus: int = int(tdef.get("defense_bonus", 0))
	var feat_id: String = str(tile.get("feature", ""))
	if not feat_id.is_empty():
		total_def_bonus += int(r.get_feature(feat_id).get("defense_bonus", 0))

	if not foreign_units.is_empty():
		var lead: Dictionary = foreign_units[0]
		var ludef: Dictionary = r.get_unit(str(lead["type_id"]))
		var enid: String = str(lead["nation_id"])
		var ename: String = st.get_display_nation_name(hud._human_nid, enid)
		var rel_tag: String = "RAIDER" if st.is_raider_nation(enid) else ("WAR" if st.are_at_war(hud._human_nid, enid) else ("VASSAL" if st.is_vassal_of(enid, hud._human_nid) else ("ALLY" if st.are_allied(hud._human_nid, enid) else "PEACE")))
		var e_str: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, lead, "strength")))
		var e_rng: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, lead, "ranged_strength")))
		var e_range: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(st, r, lead, "range"))))
		var e_moves: float = CommandProcessor.get_effective_unit_stat(st, r, lead, "moves")
		var e_sight: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, lead, "sight")))
		var e_cls: String = CombatResolver.get_unit_combat_class(r, lead).replace("_", " ").capitalize()
		var e_lvl: int = int(lead.get("level", 1))
		var e_promos: String = hud._format_unit_promotions_compact(r, lead)
		var e_lvl_s: String = " L%d" % e_lvl if (e_lvl > 1 or not e_promos.is_empty()) else ""
		var e_rng_s: String = " • RNG %d(R%d)" % [e_rng, e_range] if e_rng > 0 else ""

		hud._set_selection_badge(rel_tag, Color(0.56, 0.12, 0.14, 0.96), Color(0.98, 0.56, 0.52, 0.98))
		if foreign_units.size() > 1:
			hud.drawer_title.text = "%s x%d • %s%s • HP %d/%d" % [
				ename, foreign_units.size(),
				str(ludef.get("name", lead["type_id"])), e_lvl_s,
				int(lead["hp"]), int(lead["max_hp"]),
			]
		else:
			hud.drawer_title.text = "%s%s (%s) • HP %d/%d" % [
				str(ludef.get("name", lead["type_id"])), e_lvl_s,
				ename, int(lead["hp"]), int(lead["max_hp"]),
			]

		var e_chips: Array[Dictionary] = [
			{"icon": "hp", "text": "%d/%d" % [int(lead["hp"]), int(lead["max_hp"])], "color": Color(0.99, 0.62, 0.58)},
			{"icon": "attack", "text": "%d" % e_str, "color": Color(0.99, 0.84, 0.56)},
		]
		if e_rng > 0:
			e_chips.append({"icon": "ranged", "text": "%d(R%d)" % [e_rng, e_range], "color": Color(0.98, 0.78, 0.46)})
		e_chips.append({"icon": "moves", "text": "%.1f" % e_moves, "color": Color(0.68, 0.90, 1.0)})
		e_chips.append({"icon": "sight", "text": "%d" % e_sight, "color": Color(0.82, 0.88, 0.98)})
		hud._set_drawer_stat_chips(e_chips)

		var det_parts: PackedStringArray = PackedStringArray([
			"%s • STR %d%s • %s" % [
				e_cls, e_str, e_rng_s, str(lead.get("stance", "balanced")).capitalize(),
			],
		])
		if not e_promos.is_empty():
			det_parts.append(e_promos)
		if not selected_city.is_empty() and str(selected_city["nation_id"]) != hud._human_nid:
			var ecstats: Dictionary = CommandProcessor.get_city_combat_stats(st, r, selected_city)
			var ec_lbl: String = str(selected_city["name"]) if st.has_met(hud._human_nid, str(selected_city["nation_id"])) else "Unknown City"
			det_parts.append("%s DEF %d HP %d/%d" % [ec_lbl, int(ecstats["defense"]), int(selected_city["hp"]), int(selected_city["max_hp"])])
		if bool(tile.get("raider_camp", false)):
			det_parts.append("Raider Camp")
		det_parts.append("%s +%d%% DEF" % [str(tdef.get("name", tile["terrain"])), total_def_bonus])
		hud.drawer_details.text = " • ".join(det_parts)

		var insp_ic_lbl: String = "Inspect"
		var lead_id: String = str(lead["id"])
		var foreign_acts: Array[Dictionary] = [
			hud._make_action_spec("Inspect", func() -> void: hud.open_unit_inspect_modal(cell, lead_id), true, "btn_inspect", insp_ic_lbl, "Inspect Enemy Unit / Army (x%d)" % foreign_units.size()),
		]
		if not st.is_raider_nation(enid) and st.has_met(hud._human_nid, enid):
			foreign_acts.append(hud._make_action_spec("Diplo", func() -> void: hud.open_world_hub_modal("diplomacy"), false, "ic_diplomacy", "Diplo", "Open Diplomacy"))
		hud._populate_drawer_actions(foreign_acts)
		return

	# Explored Rival / Enemy City Inspection (when no visible unit is garrisoned on top)
	if is_explored and not selected_city.is_empty() and str(selected_city["nation_id"]) != hud._human_nid:
		var ec_nid: String = str(selected_city["nation_id"])
		var ec_met: bool = st.has_met(hud._human_nid, ec_nid)
		var ec_name: String = st.get_display_nation_name(hud._human_nid, ec_nid)
		var ec_city_name: String = str(selected_city["name"]) if ec_met else "Unmet Settlement"
		var ec_rel: String = "WAR" if st.are_at_war(hud._human_nid, ec_nid) else ("VASSAL" if st.is_vassal_of(ec_nid, hud._human_nid) else ("ALLY" if st.are_allied(hud._human_nid, ec_nid) else "PEACE"))
		var ecstats2: Dictionary = CommandProcessor.get_city_combat_stats(st, r, selected_city)
		var ec_enc: Dictionary = WorldSystems.get_city_encirclement_info(st, r, selected_city)
		var ec_besieged: bool = CommandProcessor.is_city_besieged(st, r, selected_city) or bool(ec_enc.get("besieged", false))
		var siege_s: String = " [ENCIRCLED -%d%% DEF]" % int(ec_enc.get("defense_penalty_pct", 20)) if bool(ec_enc.get("besieged", false)) else (" [BESIEGED]" if ec_besieged else "")
		hud._set_selection_badge("RIVAL " + ec_rel, Color(0.54, 0.14, 0.16, 0.96), Color(0.98, 0.62, 0.54, 0.98))
		hud.drawer_title.text = "%s (%s) • Pop %d%s" % [
			ec_city_name, ec_name, int(selected_city["population"]), siege_s,
		]
		var rc_chips: Array[Dictionary] = [
			{"icon": "hp", "text": "%d/%d" % [int(selected_city["hp"]), int(selected_city["max_hp"])], "color": Color(0.99, 0.62, 0.58)},
			{"icon": "defense", "text": "%d" % int(ecstats2["defense"]), "color": Color(0.84, 0.92, 1.0)},
			{"icon": "ranged", "text": "%d(R%d)" % [int(ecstats2["ranged_strength"]), int(ecstats2["attack_range"])], "color": Color(0.98, 0.78, 0.46)},
		]
		var cty: Dictionary = CommandProcessor.compute_tile_yields(r, tile)
		for yid: String in r.get_yield_ids():
			var yv: int = int(cty.get(yid, 0))
			if yv != 0:
				var ycol_rc: Color = Color.from_string(str(r.get_yield(yid).get("color", "#e2e8f0")), Color(0.92, 0.95, 0.98))
				rc_chips.append({"icon": hud._yield_minimalist_icon_id(r, yid), "text": "+%d" % yv, "color": ycol_rc})
		hud._set_drawer_stat_chips(rc_chips)
		hud.drawer_details.text = "%s • %d Bldgs" % [
			str(tdef.get("name", tile["terrain"])),
			(selected_city.get("buildings", []) as Array).size(),
		]
		var rival_city_acts: Array[Dictionary] = []
		if ec_met:
			rival_city_acts.append(hud._make_action_spec("Diplo", func() -> void: hud.open_world_hub_modal("diplomacy"), false, "ic_diplomacy", "Diplo", "Open Diplomacy"))
		hud._populate_drawer_actions(rival_city_acts)
		return

	# Empty or Neutral/Unexplored Tile Inspection
	if not is_explored:
		hud._set_selection_badge("FOG", Color(0.16, 0.20, 0.28, 0.96), Color(0.56, 0.64, 0.76, 0.92))
		hud.drawer_title.text = "(%d,%d) Unexplored Fog" % [cell.x, cell.y]
		hud.drawer_details.text = "Move a Scout or combat unit nearby to uncover this territory."
		var empty_acts: Array[Dictionary] = []
		hud._populate_drawer_actions(empty_acts)
		return

	var cs_id_tile: String = str(tile.get("city_state_id", ""))
	var cs_tile_dict: Dictionary = {}
	if not cs_id_tile.is_empty() and st.city_states.has(cs_id_tile):
		var csd_t: Dictionary = st.city_states[cs_id_tile] as Dictionary
		if not bool(csd_t.get("annexed", false)) and (csd_t.get("met_by", []) as Array).has(hud._human_nid):
			cs_tile_dict = csd_t

	if not cs_tile_dict.is_empty():
		var cs_col_t: Color = Color.from_string(str(cs_tile_dict.get("color", "#eab308")), Color(0.92, 0.70, 0.03))
		hud._set_selection_badge("CITY-STATE", cs_col_t.darkened(0.45), cs_col_t.lightened(0.25))
		var cs_name_t: String = str(cs_tile_dict.get("name", cs_id_tile))
		var cs_type_t: String = str(cs_tile_dict.get("cs_type", "mercantile")).capitalize()
		var my_inf_t: int = int((cs_tile_dict.get("influence", {}) as Dictionary).get(hud._human_nid, 0))
		var suz_id_t: String = str(cs_tile_dict.get("suzerain_id", ""))
		var suz_lbl_t: String = "YOU" if suz_id_t == hud._human_nid else (st.get_display_nation_name(hud._human_nid, suz_id_t) if not suz_id_t.is_empty() else "None")
		hud.drawer_title.text = "%s (%s City-State)" % [cs_name_t, cs_type_t]
		var cs_def_t: Dictionary = r.get_city_state(str(cs_tile_dict.get("def_id", "")))
		var aq_t: Dictionary = cs_tile_dict.get("active_quest", {}) as Dictionary
		var empty_chips_cs: Array[Dictionary] = []
		hud._set_drawer_stat_chips(empty_chips_cs)
		var cs_pers_t: String = str(cs_def_t.get("personality_title", ""))
		var ub_id_t: String = str(cs_def_t.get("unique_building_id", ""))
		var ub_nm_t: String = str(r.get_building(ub_id_t).get("name", "")) if (not ub_id_t.is_empty() and r.buildings.has(ub_id_t)) else ""
		var extra_cs_t: String = ""
		if not cs_pers_t.is_empty():
			extra_cs_t += "  •  " + cs_pers_t
		if not ub_nm_t.is_empty():
			extra_cs_t += "  •  " + ub_nm_t
		hud.drawer_details.text = "Influence: %d/100  •  Suzerain: %s  •  %s%s  •  Quest: %s" % [
			my_inf_t, suz_lbl_t, str(cs_def_t.get("bonus_summary", "")), extra_cs_t, str(aq_t.get("label", "")),
		]
		var open_cs_cb: Callable = func() -> void:
			hud.open_world_hub_modal("city_states")
		var cs_acts: Array[Dictionary] = [
			hud._make_action_spec("Open", open_cs_cb, false, "ic_diplomacy", "Open", "Open City-States Diplomacy to send Gifts or peacefully Annex"),
		]
		hud._populate_drawer_actions(cs_acts)
		return

	# Natural Wonder Tile Showcase!
	var nw_id_t: String = str(tile.get("natural_wonder", ""))
	if not nw_id_t.is_empty():
		var nw_def_t: Dictionary = r.get_natural_wonder(nw_id_t)
		var nw_nm: String = str(nw_def_t.get("name", nw_id_t))
		hud._set_selection_badge("WONDER", Color(0.54, 0.36, 0.04, 0.96), Color(1.0, 0.86, 0.28, 0.98))
		hud.drawer_title.text = "%s (Natural Wonder)" % nw_nm
		var ty_nw: Dictionary = CommandProcessor.compute_effective_tile_yields(st, r, cell)
		var nw_chips: Array[Dictionary] = []
		for yid: String in r.get_yield_ids():
			var tv_nw: int = int(ty_nw.get(yid, 0))
			if tv_nw != 0:
				var ycol_nw: Color = Color.from_string(str(r.get_yield(yid).get("color", "#e2e8f0")), Color(0.92, 0.95, 0.98))
				nw_chips.append({"icon": hud._yield_minimalist_icon_id(r, yid), "text": "+%d" % tv_nw, "color": ycol_nw})
		hud._set_drawer_stat_chips(nw_chips)
		var nw_ab_s: String = str(nw_def_t.get("bonus_summary", nw_def_t.get("description", "")))
		var nw_own: String = str(tile.get("owner_nation_id", ""))
		var own_tag_nw: String = "Owned by YOU" if nw_own == hud._human_nid else ("Unclaimed — Settle nearby!" if nw_own.is_empty() else "Owned by %s" % st.get_display_nation_name(hud._human_nid, nw_own))
		hud.drawer_details.text = "%s  •  %s  •  %s" % [str(nw_def_t.get("description", "")), nw_ab_s, own_tag_nw]
		var nw_empty_acts: Array[Dictionary] = []
		hud._populate_drawer_actions(nw_empty_acts)
		return

	hud._set_selection_badge("TILE", Color(0.16, 0.26, 0.40, 0.96), Color(0.76, 0.64, 0.36, 0.95))
	var parts: PackedStringArray = PackedStringArray([str(tdef.get("name", tile["terrain"]))])
	if not feat_id.is_empty():
		parts.append(str(r.get_feature(feat_id).get("name", feat_id)))
	if not str(tile["resource"]).is_empty():
		parts.append(str(r.get_resource(str(tile["resource"])).get("name", tile["resource"])))
	if not str(tile["improvement"]).is_empty():
		parts.append(str(r.get_improvement(str(tile["improvement"])).get("name", tile["improvement"])))
	if int(tile.get("river_edges", 0)) != 0:
		parts.append("River")
	if bool(tile.get("has_road", false)):
		parts.append("Road")
	if not str(tile.get("ruin", "")).is_empty():
		parts.append("Ruin")
	if bool(tile.get("raider_camp", false)):
		parts.append("Raider Camp")
	var ty: Dictionary = CommandProcessor.compute_effective_tile_yields(st, r, cell)
	hud.drawer_title.text = "(%d,%d) %s" % [cell.x, cell.y, " • ".join(parts)]

	# Minimalist yield & terrain stat chips for the tile
	var t_chips: Array[Dictionary] = []
	for yid: String in r.get_yield_ids():
		var tv: int = int(ty.get(yid, 0))
		if tv != 0:
			var ycol_t: Color = Color.from_string(str(r.get_yield(yid).get("color", "#e2e8f0")), Color(0.92, 0.95, 0.98))
			t_chips.append({"icon": hud._yield_minimalist_icon_id(r, yid), "text": "+%d" % tv, "color": ycol_t})
	t_chips.append({"icon": "moves", "text": "%d" % int(tdef.get("move_cost", 1)), "color": Color(0.68, 0.90, 1.0)})
	t_chips.append({"icon": "defense", "text": "+%d%%" % total_def_bonus, "color": Color(0.84, 0.92, 1.0)})
	hud._set_drawer_stat_chips(t_chips)

	var tile_notes: PackedStringArray = PackedStringArray()
	if not str(tile.get("improvement", "")).is_empty() and not str(tile.get("owner_nation_id", "")).is_empty():
		var ctrl_cid: String = CommandProcessor.get_controlling_city_id(st, cell)
		if not ctrl_cid.is_empty() and st.cities.has(ctrl_cid):
			var cc: Dictionary = st.cities[ctrl_cid] as Dictionary
			var cpop: int = int(cc.get("population", 1))
			var pop_b: Dictionary = CommandProcessor.compute_improvement_pop_bonus(r, tile, cpop)
			var pop_b_txt: String = hud._describe_yield_deltas_compact(r, pop_b)
			var auto_tag: String = " • Auto-Worked ✓" if bool(r.config.get("auto_work_improvements", true)) else ""
			var bonus_tag: String = (" (%s Pop)" % pop_b_txt) if not pop_b_txt.is_empty() else ""
			var cc_owner: String = str(cc.get("nation_id", ""))
			var cc_label: String = str(cc["name"]) if (hud._human_nid.is_empty() or st.has_met(hud._human_nid, cc_owner)) else "Unmet City"
			tile_notes.append("%s (Pop %d)%s%s" % [cc_label, cpop, auto_tag, bonus_tag])
	if bool(tile.get("raider_camp", false)):
		var rcfg: Dictionary = r.config.get("raiders", {}) as Dictionary
		tile_notes.append("Bounty: +%d Gold +%d XP" % [int(rcfg.get("clear_bounty_gold", 35)), int(rcfg.get("clear_bounty_xp", 15))])
	if tile_notes.is_empty():
		var owner_id: String = str(tile.get("owner_nation_id", ""))
		if owner_id.is_empty():
			tile_notes.append("Unclaimed Territory")
		elif owner_id == hud._human_nid:
			tile_notes.append("Your Territory")
		else:
			tile_notes.append("%s Territory" % st.get_display_nation_name(hud._human_nid, owner_id))
	hud.drawer_details.text = "  •  ".join(tile_notes)

	# Direct city tile building when improvement_mode == "city_direct" (e.g., Star Frontiers TC!)
	var direct_acts: Array[Dictionary] = []
	if CommandProcessor.get_improvement_mode(r) == "city_direct" and str(tile.get("owner_nation_id", "")) == hud._human_nid and str(tile.get("city_id", "")).is_empty():
		var nation: Dictionary = st.nations[hud._human_nid] as Dictionary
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
				var y_delta: String = hud._describe_yield_deltas_compact(r, idef.get("yields", {}) as Dictionary)
				var imp_name2: String = str(idef.get("name", iid))
				var dir_lbl: String = "%s (%d)" % [imp_name2, gcost]
				direct_acts.append(hud._make_action_spec(dir_lbl, func() -> void:
					hud.city_direct_improve_requested.emit(cell, iid)
				, false, hud._improvement_minimalist_icon_id(iid), dir_lbl, "Build %s (%s • %d)" % [imp_name2, y_delta, gcost]))
	hud._populate_drawer_actions(direct_acts)



func _build_versus_hp_bar(hp_before: int, hp_after: int, max_hp: int, is_attacker: bool, max_bar_w: float = 180.0) -> Control:
	var mhp: float = maxf(1.0, float(maxi(max_hp, hp_before)))
	var rem_ratio: float = clampf(float(maxi(0, hp_after)) / mhp, 0.0, 1.0)
	var dmg_ratio: float = clampf(float(maxi(0, hp_before - maxi(0, hp_after))) / mhp, 0.0, 1.0 - rem_ratio)
	var bar_h: float = roundf(14.0 * hud._ui_scale)
	var track: PanelContainer = PanelContainer.new()
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track.custom_minimum_size = Vector2(minf(roundf(180.0 * hud._ui_scale), maxf(96.0, max_bar_w)), bar_h)
	var tsb: StyleBoxFlat = StyleBoxFlat.new()
	tsb.bg_color = Color(0.06, 0.08, 0.12, 0.96)
	tsb.border_color = Color(0.42, 0.36, 0.24, 0.92)
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(4)
	track.add_theme_stylebox_override("panel", tsb)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 0)
	var rem_rect: ColorRect = ColorRect.new()
	rem_rect.color = Color(0.24, 0.84, 0.44, 0.98) if is_attacker else Color(0.32, 0.72, 0.96, 0.98)
	rem_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rem_rect.size_flags_stretch_ratio = maxf(0.001, rem_ratio)
	rem_rect.visible = rem_ratio > 0.001
	var dmg_rect: ColorRect = ColorRect.new()
	dmg_rect.color = Color(0.95, 0.24, 0.22, 0.98)
	dmg_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dmg_rect.size_flags_stretch_ratio = maxf(0.001, dmg_ratio)
	dmg_rect.visible = dmg_ratio > 0.001
	var lost_ratio: float = maxf(0.0, 1.0 - rem_ratio - dmg_ratio)
	var empty_rect: ColorRect = ColorRect.new()
	empty_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	empty_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	empty_rect.size_flags_stretch_ratio = maxf(0.001, lost_ratio)
	empty_rect.visible = lost_ratio > 0.001
	hbox.add_child(rem_rect)
	hbox.add_child(dmg_rect)
	hbox.add_child(empty_rect)
	track.add_child(hbox)
	return track



func open_combat_preview_modal(preview: Dictionary, target_label: String, on_confirm: Callable) -> void:
	## Phase 2.3: Docked Bottom-Center Combat Versus Card — keeps the live map & battling units visible!
	hud.close_yield_popover()
	if hud._combat_versus_card == null or hud._combat_versus_vbox == null:
		return
	for ch: Node in hud._combat_versus_vbox.get_children():
		hud._combat_versus_vbox.remove_child(ch)
		ch.queue_free()

	var r: Ruleset = hud._engine.ruleset if hud._engine != null else null
	var is_ranged: bool = bool(preview.get("is_ranged", false))
	var vp_w_vs: float = hud.get_viewport().get_visible_rect().size.x if hud.is_inside_tree() and hud.get_viewport() != null and hud.get_viewport().get_visible_rect().size.x > 1.0 else 1280.0
	var card_w_est: float = minf(roundf(620.0 * hud._ui_scale), maxf(300.0, vp_w_vs - 28.0))
	var mod_min_w: float = maxf(110.0, (card_w_est - roundf(76.0 * hud._ui_scale)) * 0.45)

	# Compact Title Header
	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	var title_l: Label = Label.new()
	title_l.text = "%s vs %s" % ["Ranged Volley" if is_ranged else "Battle", target_label]
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_l.add_theme_font_size_override("font_size", clampi(int(roundf(19.0 * hud._ui_scale)), 15, 28))
	title_l.add_theme_color_override("font_color", Color(1.0, 0.92, 0.48))
	UITheme.apply_display_font(title_l, r)
	hdr.add_child(title_l)
	var x_btn: Button = Button.new()
	x_btn.name = "CombatVersusCloseBtn"
	x_btn.text = "✕"
	x_btn.custom_minimum_size = Vector2(roundf(38.0 * hud._ui_scale), roundf(36.0 * hud._ui_scale))
	x_btn.pressed.connect(hud.close_combat_versus)
	hdr.add_child(x_btn)
	hud._combat_versus_vbox.add_child(hdr)

	# Truce / War Warning Strip (only when applicable!)
	var vs_ic_px: int = clampi(int(roundf(16.0 * hud._ui_scale)), 13, 22)
	if bool(preview.get("breaks_truce", false)) or bool(preview.get("will_declare_war", false)):
		var warn_txt: String = "⚠ WARNING: Breaks active TRUCE (-25 Trust)!" if bool(preview.get("breaks_truce", false)) else "⚠ This attack will DECLARE WAR!"
		var warn_l: Control = hud._icons.make_rich_label(
			warn_txt,
			clampi(int(roundf(15.0 * hud._ui_scale)), 13, 22),
			Color(1.0, 0.44, 0.36),
			vs_ic_px,
			false
		)
		warn_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hud._combat_versus_vbox.add_child(warn_l)

	# Side-by-Side Attacker vs Defender Columns
	var vs_row: HBoxContainer = HBoxContainer.new()
	vs_row.add_theme_constant_override("separation", 12)

	var atk_col: VBoxContainer = VBoxContainer.new()
	atk_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	atk_col.add_theme_constant_override("separation", 4)
	var atk_lethal: String = "  ☠ RISK" if bool(preview.get("attacker_lethal", false)) else ""
	var atk_hdr: Control = hud._icons.make_rich_label(
		"YOUR FORCES • PWR %.1f%s" % [float(preview.get("attacker_power", 0.0)), atk_lethal],
		clampi(int(roundf(15.0 * hud._ui_scale)), 13, 22),
		Color(0.56, 0.96, 0.68),
		vs_ic_px,
		false
	)
	atk_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	atk_col.add_child(atk_hdr)
	var dmg_to_atk: int = int(preview.get("dmg_to_attacker", 0))
	var atk_hp_b: int = int(preview.get("attacker_hp_before", preview.get("attacker_hp", 100)))
	var atk_hp_a: int = int(preview.get("attacker_hp_after", maxi(0, atk_hp_b - dmg_to_atk)))
	atk_col.add_child(_build_versus_hp_bar(atk_hp_b, atk_hp_a, maxi(100, atk_hp_b), true, mod_min_w))
	var atk_hp_l: Label = Label.new()
	atk_hp_l.text = "HP %d → %d (-%d)" % [atk_hp_b, atk_hp_a, dmg_to_atk]
	atk_hp_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	atk_hp_l.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * hud._ui_scale)), 12, 20))
	atk_col.add_child(atk_hp_l)
	var atk_mods: Array = preview.get("attacker_modifiers", []) as Array
	if not atk_mods.is_empty():
		var am_parts: PackedStringArray = PackedStringArray()
		for m: Variant in atk_mods:
			am_parts.append(str(m))
		var am_l: Label = Label.new()
		am_l.text = " • ".join(am_parts)
		am_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		am_l.custom_minimum_size = Vector2(mod_min_w, 0.0)
		am_l.size = Vector2(mod_min_w, 0.0)
		am_l.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * hud._ui_scale)), 11, 19))
		am_l.add_theme_color_override("font_color", Color(0.76, 0.88, 0.96))
		atk_col.add_child(am_l)

	var vs_badge: Label = Label.new()
	vs_badge.text = "VS"
	vs_badge.set_meta("no_autowrap", true)
	vs_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vs_badge.add_theme_font_size_override("font_size", clampi(int(roundf(18.0 * hud._ui_scale)), 14, 26))
	vs_badge.add_theme_color_override("font_color", Color(0.96, 0.78, 0.24))
	UITheme.apply_display_font(vs_badge, r)

	var def_col: VBoxContainer = VBoxContainer.new()
	def_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	def_col.add_theme_constant_override("separation", 4)
	var def_lethal: String = "  ☠ LETHAL" if bool(preview.get("defender_lethal", false)) else ""
	var def_hdr: Control = hud._icons.make_rich_label(
		"%s • PWR %.1f%s" % [target_label, float(preview.get("defender_power", 0.0)), def_lethal],
		clampi(int(roundf(15.0 * hud._ui_scale)), 13, 22),
		Color(1.0, 0.56, 0.50),
		vs_ic_px,
		false
	)
	def_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	def_col.add_child(def_hdr)
	var dmg_to_def: int = int(preview.get("dmg_to_defender", 0))
	var def_hp_b: int = int(preview.get("defender_hp_before", preview.get("defender_hp", 100)))
	var def_hp_a: int = int(preview.get("defender_hp_after", maxi(0, def_hp_b - dmg_to_def)))
	def_col.add_child(_build_versus_hp_bar(def_hp_b, def_hp_a, maxi(100, def_hp_b), false, mod_min_w))
	var def_hp_l: Label = Label.new()
	def_hp_l.text = "HP %d → %d (-%d)" % [def_hp_b, def_hp_a, dmg_to_def]
	def_hp_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	def_hp_l.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * hud._ui_scale)), 12, 20))
	def_col.add_child(def_hp_l)
	var def_mods: Array = preview.get("defender_modifiers", []) as Array
	if not def_mods.is_empty():
		var dm_parts: PackedStringArray = PackedStringArray()
		for m: Variant in def_mods:
			dm_parts.append(str(m))
		var dm_l: Label = Label.new()
		dm_l.text = " • ".join(dm_parts)
		dm_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dm_l.custom_minimum_size = Vector2(mod_min_w, 0.0)
		dm_l.size = Vector2(mod_min_w, 0.0)
		dm_l.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * hud._ui_scale)), 11, 19))
		dm_l.add_theme_color_override("font_color", Color(0.86, 0.84, 0.92))
		def_col.add_child(dm_l)

	vs_row.add_child(atk_col)
	vs_row.add_child(vs_badge)
	vs_row.add_child(def_col)
	hud._combat_versus_vbox.add_child(vs_row)

	# 1-Tap Action Footer (Burnished Crimson-Brass Attack & Walnut-Brass Cancel)
	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	var confirm_btn: Button = Button.new()
	confirm_btn.name = "CombatVersusConfirmBtn"
	confirm_btn.text = "Attack"
	confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_btn.custom_minimum_size = Vector2(roundf(160.0 * hud._ui_scale), roundf(48.0 * hud._ui_scale))
	IconLibrary.apply_button_icon(confirm_btn, hud._icons.get_icon("btn_stance_assault"), clampi(int(roundf(24.0 * hud._ui_scale)), 18, 34), "Attack", "⚔ Confirm Attack", "Execute Attack")
	UITheme.style_quill_choice_button(confirm_btn, Color(0.92, 0.34, 0.24))
	confirm_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	confirm_btn.pressed.connect(func() -> void:
		hud.close_combat_versus()
		if on_confirm.is_valid():
			on_confirm.call()
	)
	var cancel_btn: Button = Button.new()
	cancel_btn.name = "CombatVersusCancelBtn"
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(roundf(116.0 * hud._ui_scale), roundf(48.0 * hud._ui_scale))
	UITheme.style_borderless_menu_strip(cancel_btn, Color(0.76, 0.62, 0.34))
	cancel_btn.pressed.connect(hud.close_combat_versus)
	btn_row.add_child(confirm_btn)
	btn_row.add_child(cancel_btn)
	hud._combat_versus_vbox.add_child(btn_row)

	hud._combat_versus_card.visible = true
	hud._layout_drawer_extras()
	hud.call_deferred("_layout_drawer_extras")
