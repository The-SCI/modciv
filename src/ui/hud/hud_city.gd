class_name HudCity
extends RefCounted
## Manage City half-sheet, production grid, item detail, capture decision, and market modals.

var hud
var _controls_drawer_expanded: bool = false


func _init(p_hud) -> void:
	hud = p_hud


func open_capture_decision_modal(city_id: String) -> void:
	if hud._engine == null or not hud._engine.state.cities.has(city_id):
		return
	var city: Dictionary = hud._engine.state.cities[city_id] as Dictionary
	hud._clear_modal("Captured %s — Choose Fate" % str(city["name"]))
	hud._add_modal_info("Choose how to govern this conquered settlement:")
	hud._add_modal_button("Annex — Full direct control of production & tiles", func() -> void:
		hud.city_capture_decision_selected.emit(city_id, "annex")
		hud.close_modal()
	)
	hud._add_modal_button("Puppet — Zero micro! Auto-governed tributary (75% Gold/Science)", func() -> void:
		hud.city_capture_decision_selected.emit(city_id, "puppet")
		hud.close_modal()
	)
	if not bool(city.get("is_capital", false)):
		hud._add_modal_button("Raze — Burn settlement to the ground", func() -> void:
			hud.city_capture_decision_selected.emit(city_id, "raze")
			hud.close_modal()
		)
	hud._configure_modal_layout(true, 640.0)
	hud.modal_backdrop.visible = true



func open_city_production_modal(city_id: String, filter_tab: String = "all", restore_scroll_y: int = -1) -> void:
	## Streamlined Manage City half-sheet:
	## - Top Row 1: Single-line Quick Actions (View, +Tile, Rally, Fire, Mkt) + collapsible Focus & Plans toggle
	## - Collapsible Drawer: Citizen Focus strip + Governor + Build Templates (zero clutter by default)
	## - Compact Status Deck: Active Production + Queue | Growth, Borders, Yields & Stability
	## - Filter Tabs + Build-first Multi-Column Grids (Buildings & Units immediately visible)
	if hud._engine == null or hud._engine.state == null or not hud._engine.state.cities.has(city_id):
		return
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var city: Dictionary = st.cities[city_id] as Dictionary
	var nation: Dictionary = st.nations[hud._human_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var built: Array = city.get("buildings", []) as Array
	var prod_yid: String = r.get_yield_id_for_role("production", "production")
	var prod_icon: String = hud._yield_icon(r, prod_yid)
	var cy: Dictionary = CommandProcessor.compute_city_yields(st, r, city)
	var cstats: Dictionary = CommandProcessor.get_city_combat_stats(st, r, city)
	var prod_per_turn: int = maxi(1, int(cy.get(prod_yid, 1)))
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))

	var city_atk_s: String = ("  •  ATK %d (R%d%s)" % [
		int(cstats["ranged_strength"]),
		int(cstats["attack_range"]),
		", 2x" if int(cstats.get("attacks_per_turn", 1)) >= 2 else "",
	]) if int(cstats["ranged_strength"]) > 0 else ""
	hud._clear_modal("🏛 %s  •  Pop %d  •  DEF %d%s" % [str(city["name"]), int(city["population"]), int(cstats["defense"]), city_atk_s])

	var btn_ic_px: int = clampi(int(roundf(18.0 * hud._ui_scale)), 15, 24)

	# === TOP ROW 1: Single-Line Quick City Actions + Collapsible Focus/Governor/Plans Toggle ===
	var row1: HFlowContainer = HFlowContainer.new()
	row1.add_theme_constant_override("h_separation", 6)
	row1.add_theme_constant_override("v_separation", 4)

	var my_cities: Array[Dictionary] = st.get_nation_cities(hud._human_nid)
	if my_cities.size() > 1:
		var idx: int = 0
		for i: int in range(my_cities.size()):
			if str(my_cities[i]["id"]) == city_id:
				idx = i
				break
		var prev_cid: String = str(my_cities[(idx - 1 + my_cities.size()) % my_cities.size()]["id"])
		var next_cid: String = str(my_cities[(idx + 1) % my_cities.size()]["id"])
		var pb: Button = Button.new()
		pb.text = "<"
		pb.custom_minimum_size = Vector2(36, 36)
		pb.pressed.connect(func() -> void: open_city_production_modal(prev_cid, filter_tab))
		var nb: Button = Button.new()
		nb.text = ">"
		nb.custom_minimum_size = Vector2(36, 36)
		nb.pressed.connect(func() -> void: open_city_production_modal(next_cid, filter_tab))
		row1.add_child(pb)
		row1.add_child(nb)

	var grandeur_b: Button = Button.new()
	IconLibrary.apply_button_icon(grandeur_b, hud._icons.get_icon("btn_zoom_city"), btn_ic_px, "View", "View", "City Grandeur View")
	grandeur_b.custom_minimum_size = Vector2(82, 36)
	grandeur_b.pressed.connect(func() -> void:
		hud.close_modal()
		hud.focus_city_grandeur_requested.emit(city_id)
	)
	row1.add_child(grandeur_b)

	var buy_tile_b: Button = Button.new()
	IconLibrary.apply_button_icon(buy_tile_b, hud._icons.get_icon("btn_buy_tile"), btn_ic_px, "+Tile", "+Tile", "Buy Adjacent Border Tile")
	buy_tile_b.custom_minimum_size = Vector2(82, 36)
	buy_tile_b.pressed.connect(func() -> void:
		hud.close_modal()
		hud.city_buy_tile_mode_requested.emit(city_id)
	)
	row1.add_child(buy_tile_b)

	var rp_arr: Array = city.get("rally_point", []) as Array
	var has_rally: bool = rp_arr.size() >= 2
	var rally_b: Button = Button.new()
	rally_b.name = "CityRallyPointBtn"
	IconLibrary.apply_button_icon(
		rally_b, hud._icons.get_icon("ic_rally"), btn_ic_px,
		"Rally (On)" if has_rally else "Rally",
		"Rally (On)" if has_rally else "Rally",
		("Rally Point set to (%d,%d) — tap to relocate newly trained units" % [int(rp_arr[0]), int(rp_arr[1])]) if has_rally else "Set City Rally Point: newly trained combat units march automatically to the front"
	)
	rally_b.custom_minimum_size = Vector2(86, 36)
	if has_rally:
		UITheme.style_primary_button(rally_b, Color(0.95, 0.72, 0.16))
	rally_b.pressed.connect(func() -> void:
		hud.close_modal()
		hud.city_rally_mode_requested.emit(city_id)
	)
	row1.add_child(rally_b)
	if has_rally:
		var clr_rp: Button = Button.new()
		clr_rp.name = "CityRallyClearBtn"
		clr_rp.text = "X"
		clr_rp.tooltip_text = "Clear City Rally Point"
		clr_rp.custom_minimum_size = Vector2(34, 36)
		clr_rp.pressed.connect(func() -> void:
			var sy: int = hud.get_modal_scroll_y()
			hud.city_rally_cleared.emit(city_id)
			open_city_production_modal(city_id, filter_tab, sy)
		)
		row1.add_child(clr_rp)

	var rem_volleys: int = int(cstats.get("attacks_remaining", 0))
	if int(cstats["ranged_strength"]) > 0 and rem_volleys > 0:
		var bomb_b: Button = Button.new()
		var fire_lbl: String = ("Fire (%d)" % rem_volleys) if rem_volleys >= 2 else "Fire"
		IconLibrary.apply_button_icon(bomb_b, hud._icons.get_icon("btn_bombard"), btn_ic_px, fire_lbl, fire_lbl, "Bombard enemies within %d hexes (ATK %d)" % [int(cstats["attack_range"]), int(cstats["ranged_strength"])])
		bomb_b.custom_minimum_size = Vector2(80, 36)
		bomb_b.pressed.connect(func() -> void:
			hud.close_modal()
			hud.city_bombard_mode_requested.emit(city_id)
		)
		row1.add_child(bomb_b)

	if r.is_mechanic_enabled("home_market", CommandProcessor.collect_nation_abilities(st, r, hud._human_nid)):
		var mkt_b: Button = Button.new()
		IconLibrary.apply_button_icon(mkt_b, hud._icons.get_icon("btn_market"), btn_ic_px, "Mkt", "Mkt", "Open Home Market")
		mkt_b.custom_minimum_size = Vector2(74, 36)
		mkt_b.pressed.connect(func() -> void: open_market_modal(city_id))
		row1.add_child(mkt_b)

	# City Status & Puppet/Annex Toggle
	if bool(city.get("is_puppet", false)):
		hud.modal_list.add_child(row1)
		hud._add_modal_info("Autonomous PUPPET (zero micro, contributes 75% Gold/Sci).")
		hud._add_modal_button("Annex Settlement (Direct Control)", func() -> void:
			hud.city_capture_decision_selected.emit(city_id, "annex")
			open_city_production_modal(city_id, filter_tab)
		)
		hud.modal_backdrop.visible = true
		return

	var curr_focus: String = str(city.get("focus", "balanced"))
	var gov_gate: Dictionary = WorldSystems.is_governors_unlocked(st, r, hud._human_nid)
	var gov_unlocked: bool = bool(gov_gate.get("unlocked", true))
	var is_gov: bool = bool(city.get("governor", false))
	var gov_pid: String = str(city.get("governor_personality", ""))
	var gov_def: Dictionary = r.get_governor(gov_pid) if not gov_pid.is_empty() else {}
	var focus_icon_map: Dictionary = {
		"balanced": "ic_dilemma",
		"food": "food",
		"production": "production",
		"gold": "gold",
		"science": "science",
		"culture": "culture",
	}

	# Compact Drawer Toggle right on Row 1 (declutters Focus + Governor + Build Plans into 1 sleek toggle!)
	var ctrl_toggle_btn: Button = Button.new()
	ctrl_toggle_btn.name = "CityControlsToggle"
	var toggle_base_lbl: String = ("Gov: %s" % str(gov_def.get("name", "Gov")).split(" ")[-1]) if (gov_unlocked and is_gov) else ("Focus: %s" % curr_focus.capitalize() if curr_focus != "balanced" else "Focus & Plans")
	var toggle_arrow: String = " ▲" if _controls_drawer_expanded else " ▼"
	IconLibrary.apply_button_icon(ctrl_toggle_btn, hud._icons.get_icon("ic_governor" if (gov_unlocked and is_gov) else str(focus_icon_map.get(curr_focus, "ic_settings"))), btn_ic_px, toggle_base_lbl + toggle_arrow, toggle_base_lbl + toggle_arrow, "Expand or collapse Citizen Focus, City Governor, and Build Plans")
	ctrl_toggle_btn.custom_minimum_size = Vector2(132, 36)
	if _controls_drawer_expanded:
		UITheme.style_primary_button(ctrl_toggle_btn, Color(0.84, 0.64, 0.24))
	elif gov_unlocked and is_gov:
		UITheme.style_primary_button(ctrl_toggle_btn, Color(0.24, 0.78, 0.56))
	row1.add_child(ctrl_toggle_btn)
	hud.modal_list.add_child(row1)

	# === COLLAPSIBLE CONTROLS DRAWER: Citizen Focus + Governor + Build Plans ===
	var controls_drawer: PanelContainer = PanelContainer.new()
	controls_drawer.name = "CityControlsDrawer"
	controls_drawer.visible = _controls_drawer_expanded
	var cd_sb: StyleBoxFlat = StyleBoxFlat.new()
	cd_sb.bg_color = Color(0.11, 0.075, 0.048, 0.94)
	cd_sb.border_color = Color(0.76, 0.60, 0.30, 0.65)
	cd_sb.set_border_width_all(0)
	cd_sb.border_width_left = 3
	cd_sb.border_width_bottom = 1
	cd_sb.set_corner_radius_all(6)
	cd_sb.set_content_margin_all(6)
	controls_drawer.add_theme_stylebox_override("panel", cd_sb)

	var cd_vb: VBoxContainer = VBoxContainer.new()
	cd_vb.add_theme_constant_override("separation", 5)

	var focus_gov_row: HFlowContainer = HFlowContainer.new()
	focus_gov_row.add_theme_constant_override("h_separation", 6)
	focus_gov_row.add_theme_constant_override("v_separation", 4)
	var flbl: Label = Label.new()
	flbl.text = "Focus:"
	flbl.add_theme_font_size_override("font_size", 13)
	flbl.add_theme_color_override("font_color", Color(0.86, 0.80, 0.68))
	focus_gov_row.add_child(flbl)

	for f: String in ["balanced", "food", "production", "gold", "science", "culture"]:
		var fb: Button = Button.new()
		var ftex: Texture2D = hud._icons.get_icon(str(focus_icon_map.get(f, "ic_dilemma")))
		IconLibrary.apply_button_icon(fb, ftex, btn_ic_px, "", hud._focus_icon(f), "City Focus: %s" % f.capitalize())
		fb.custom_minimum_size = Vector2(38, 34)
		if curr_focus == f:
			UITheme.style_primary_button(fb, accent)
		fb.pressed.connect(func() -> void:
			var sy: int = hud.get_modal_scroll_y()
			hud.city_focus_selected.emit(city_id, f)
			open_city_production_modal(city_id, filter_tab, sy)
		)
		focus_gov_row.add_child(fb)

	var gov_btn: Button = Button.new()
	gov_btn.name = "CityGovernorToggle"
	if not gov_unlocked:
		var req_tn: String = str(gov_gate.get("required_tech_name", "Writing"))
		IconLibrary.apply_button_icon(gov_btn, hud._icons.get_icon("ic_lock"), btn_ic_px, "Gov (%s)" % req_tn, "Gov (%s)" % req_tn, "Research %s to unlock City Governors (6 unique personalities focusing on commerce, farms, industry, research, arts, or defense)" % req_tn)
		gov_btn.disabled = true
		gov_btn.custom_minimum_size = Vector2(120, 34)
	else:
		if is_gov:
			var g_nm: String = str(gov_def.get("name", "Governor")).split(" ")[-1]
			IconLibrary.apply_button_icon(gov_btn, hud._icons.get_icon("ic_governor"), btn_ic_px, g_nm, g_nm, "Active Governor: %s — %s (tap to switch personality or turn off)" % [str(gov_def.get("name", "Governor")), str(gov_def.get("subtitle", ""))])
			UITheme.style_primary_button(gov_btn, Color(0.24, 0.78, 0.56))
		else:
			IconLibrary.apply_button_icon(gov_btn, hud._icons.get_icon("ic_governor"), btn_ic_px, "Gov", "Gov", "Appoint a City Governor (6 distinct personalities — auto-queues buildings & projects matching their focus)")
		gov_btn.custom_minimum_size = Vector2(102, 34)
		gov_btn.pressed.connect(func() -> void:
			var sy: int = hud.get_modal_scroll_y()
			open_governor_picker_modal(city_id, filter_tab, sy)
		)
	focus_gov_row.add_child(gov_btn)
	cd_vb.add_child(focus_gov_row)

	# Build Templates Strip inside collapsible drawer (3 Built-in + up to 5 Custom Saved Queues)
	var tpl_row: HFlowContainer = HFlowContainer.new()
	tpl_row.name = "CityTemplatesRow"
	tpl_row.add_theme_constant_override("h_separation", 6)
	tpl_row.add_theme_constant_override("v_separation", 4)
	var tpl_lbl: Control = hud._icons.make_rich_label("📋 Plans:", 13, Color(0.86, 0.80, 0.68), 16, false)
	tpl_row.add_child(tpl_lbl)

	var builtin_templates: Array[Dictionary] = [
		{"id": "growth", "icon": "ic_growth", "label": "Growth", "steps": [{"item_type": "building", "item_id": "granary"}, {"item_type": "building", "item_id": "monument"}, {"item_type": "unit", "item_id": "worker"}]},
		{"id": "fortress", "icon": "ic_fortress", "label": "Fortress", "steps": [{"item_type": "building", "item_id": "walls"}, {"item_type": "building", "item_id": "watchtower"}, {"item_type": "building", "item_id": "barracks"}, {"item_type": "unit", "item_id": "archer"}]},
		{"id": "scholar", "icon": "ic_scholar", "label": "Scholar", "steps": [{"item_type": "building", "item_id": "library"}, {"item_type": "building", "item_id": "amphitheater"}, {"item_type": "building", "item_id": "university"}]},
	]
	var saved_raw: Variant = hud._get_user_setting("city_build_templates", [])
	var all_templates: Array[Dictionary] = builtin_templates.duplicate()
	if saved_raw is Array:
		for sv_t: Variant in (saved_raw as Array):
			if sv_t is Dictionary:
				all_templates.append(sv_t as Dictionary)

	for tpl: Dictionary in all_templates:
		var t_steps: Array = tpl.get("steps", []) as Array
		var tb: Button = Button.new()
		tb.name = "CityTemplateBtn_" + str(tpl.get("id", "custom"))
		var tic: String = str(tpl.get("icon", "ic_list"))
		var tlbl: String = str(tpl.get("label", "Plan")).replace("🌱 ", "").replace("🏰 ", "").replace("📚 ", "").replace("★ ", "")
		IconLibrary.apply_button_icon(tb, hud._icons.get_icon(tic), 16, tlbl, tlbl, "Apply build plan: %s" % tlbl)
		tb.custom_minimum_size = Vector2(88, 30)
		tb.add_theme_font_size_override("font_size", 12)
		tb.pressed.connect(func() -> void:
			var sy: int = hud.get_modal_scroll_y()
			hud.city_template_applied.emit(city_id, t_steps)
			open_city_production_modal(city_id, filter_tab, sy)
		)
		tpl_row.add_child(tb)

	var cur_p_chk: Dictionary = city.get("current_production", {}) as Dictionary
	var q_chk: Array = city.get("production_queue", []) as Array
	if not cur_p_chk.is_empty() or not q_chk.is_empty():
		var save_tpl_b: Button = Button.new()
		save_tpl_b.name = "SaveBuildTemplateBtn"
		IconLibrary.apply_button_icon(save_tpl_b, hud._icons.get_icon("btn_save"), 16, "Save", "Save", "Save current city queue as a reusable Build Template (max 5 custom)")
		save_tpl_b.custom_minimum_size = Vector2(74, 30)
		save_tpl_b.add_theme_font_size_override("font_size", 12)
		save_tpl_b.pressed.connect(func() -> void:
			var sy: int = hud.get_modal_scroll_y()
			var steps_out: Array = []
			if not cur_p_chk.is_empty():
				steps_out.append({"item_type": str(cur_p_chk.get("item_type", "")), "item_id": str(cur_p_chk.get("item_id", ""))})
			for qv_s: Variant in q_chk:
				var qd_s: Dictionary = qv_s as Dictionary
				steps_out.append({"item_type": str(qd_s.get("item_type", "")), "item_id": str(qd_s.get("item_id", ""))})
			var existing: Array = (hud._get_user_setting("city_build_templates", []) as Array).duplicate(true)
			while existing.size() >= 5:
				existing.pop_front()
			var idx_n: int = existing.size() + 1
			existing.append({"id": "custom_%d" % idx_n, "icon": "ic_queue", "label": "Plan %d" % idx_n, "steps": steps_out})
			hud._set_user_setting("city_build_templates", existing)
			hud.show_toast("Saved custom Build Plan (%d items)!" % steps_out.size())
			open_city_production_modal(city_id, filter_tab, sy)
		)
		tpl_row.add_child(save_tpl_b)
	cd_vb.add_child(tpl_row)
	controls_drawer.add_child(cd_vb)
	hud.modal_list.add_child(controls_drawer)

	ctrl_toggle_btn.pressed.connect(func() -> void:
		_controls_drawer_expanded = not _controls_drawer_expanded
		controls_drawer.visible = _controls_drawer_expanded
		var next_arrow: String = " ▲" if _controls_drawer_expanded else " ▼"
		ctrl_toggle_btn.text = toggle_base_lbl + next_arrow
		if _controls_drawer_expanded:
			UITheme.style_primary_button(ctrl_toggle_btn, Color(0.84, 0.64, 0.24))
		elif gov_unlocked and is_gov:
			UITheme.style_primary_button(ctrl_toggle_btn, Color(0.24, 0.78, 0.56))
		else:
			ctrl_toggle_btn.remove_theme_stylebox_override("normal")
	)

	# === TOP ROW 2: Compact 2-Column Side-by-Side Status Deck ===
	var cur_p: Dictionary = city.get("current_production", {}) as Dictionary
	var q: Array = city.get("production_queue", []) as Array
	var cur_type: String = str(cur_p.get("item_type", ""))
	var cur_id: String = str(cur_p.get("item_id", ""))
	# Precompute queued counts & first 1-based queue slot per item so cards show Teal queue color & x1/x2/x3 badges!
	var q_counts: Dictionary = {}
	var q_first_slot: Dictionary = {}
	for qi_c: int in range(q.size()):
		var qd_c: Dictionary = q[qi_c] as Dictionary
		var qkey: String = "%s:%s" % [str(qd_c.get("item_type", "")), str(qd_c.get("item_id", ""))]
		q_counts[qkey] = int(q_counts.get(qkey, 0)) + 1
		if not q_first_slot.has(qkey):
			q_first_slot[qkey] = qi_c + 1
	var pinfo: Dictionary = hud._get_production_progress_info(st, r, city, cy)

	var row2: HBoxContainer = HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)

	# Left Column: Active Production + Inline Queue Chips
	var prod_card: PanelContainer = PanelContainer.new()
	prod_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var prod_sb: StyleBoxFlat = StyleBoxFlat.new()
	prod_sb.bg_color = Color(0.16, 0.11, 0.07, 0.94) if not cur_p.is_empty() else Color(0.18, 0.11, 0.06, 0.94)
	prod_sb.border_color = accent if not cur_p.is_empty() else Color(0.88, 0.56, 0.24, 0.90)
	prod_sb.set_border_width_all(0)
	prod_sb.border_width_left = 3
	prod_sb.border_width_bottom = 1
	prod_sb.set_corner_radius_all(6)
	prod_sb.set_content_margin_all(8)
	prod_card.add_theme_stylebox_override("panel", prod_sb)

	var pc_vbox: VBoxContainer = VBoxContainer.new()
	pc_vbox.add_theme_constant_override("separation", 5)

	var pc_head: HBoxContainer = HBoxContainer.new()
	pc_head.add_theme_constant_override("separation", 6)
	var pc_title: Control
	if cur_p.is_empty():
		pc_title = hud._icons.make_rich_label("⚠ Idle — Pick Build Below", 14, Color(1.0, 0.94, 0.78), 16, true)
	elif bool(pinfo["is_project"]):
		pc_title = hud._icons.make_rich_label("⚙ %s" % str(pinfo["name"]), 14, Color(1.0, 0.96, 0.82), 16, true)
	else:
		pc_title = hud._icons.make_rich_label("🔨 %s (%d%%)" % [str(pinfo["name"]), int(pinfo["pct"])], 14, Color(1.0, 0.96, 0.82), 16, true)
	pc_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc_head.add_child(pc_title)

	if not cur_p.is_empty():
		var insp_cur: Button = Button.new()
		IconLibrary.apply_button_icon(insp_cur, hud._icons.get_icon("btn_inspect"), 18, "", "Info", "Inspect active production")
		insp_cur.custom_minimum_size = Vector2(40, 32)
		insp_cur.pressed.connect(func() -> void: open_city_item_detail_modal(city_id, cur_type, cur_id, filter_tab, false))
		pc_head.add_child(insp_cur)
	pc_vbox.add_child(pc_head)

	if not cur_p.is_empty() and not bool(pinfo["is_project"]):
		pc_vbox.add_child(hud._make_labeled_progress_bar(
			int(pinfo["stored"]),
			int(pinfo["cost"]),
			"%d/%d %s (%d%%) • ~%dT" % [int(pinfo["stored"]), int(pinfo["cost"]), r.get_yield_short(prod_yid), int(pinfo["pct"]), int(pinfo["turns_left"])],
			accent.darkened(0.12)
		))
	elif not cur_p.is_empty() and bool(pinfo["is_project"]):
		var proj_lbl: Label = Label.new()
		proj_lbl.add_theme_font_size_override("font_size", 12)
		proj_lbl.add_theme_color_override("font_color", Color(0.90, 0.86, 0.74))
		proj_lbl.text = "Converting 60%% %s (+%d/t)" % [r.get_yield_short(prod_yid), maxi(1, int(round(float(prod_per_turn) * 0.6)))]
		pc_vbox.add_child(proj_lbl)

	if not q.is_empty():
		var qflow: HFlowContainer = HFlowContainer.new()
		qflow.add_theme_constant_override("h_separation", 4)
		qflow.add_theme_constant_override("v_separation", 4)
		for qi: int in range(q.size()):
			var qitem: Dictionary = q[qi] as Dictionary
			var qchip: Button = Button.new()
			qchip.text = "#%d %s x" % [qi + 1, hud._format_prod_item_name(r, qitem).substr(0, 12)]
			qchip.tooltip_text = "Tap to remove #%d (%s) from queue" % [qi + 1, hud._format_prod_item_name(r, qitem)]
			qchip.custom_minimum_size = Vector2(0, 28)
			qchip.add_theme_font_size_override("font_size", 12)
			UITheme.style_primary_button(qchip, Color(0.20, 0.68, 0.62))
			var idx_cap: int = qi
			qchip.pressed.connect(func() -> void:
				var sy: int = hud.get_modal_scroll_y()
				hud.city_queue_removed.emit(city_id, idx_cap)
				open_city_production_modal(city_id, filter_tab, sy)
			)
			qflow.add_child(qchip)
		pc_vbox.add_child(qflow)

	prod_card.add_child(pc_vbox)
	row2.add_child(prod_card)

	# Right Column: Population Growth + Culture Borders + Hand-Drawn Icon Yields
	var growth_yid: String = r.get_yield_id_for_role("growth", "food")
	var growth_short: String = r.get_yield_short(growth_yid)
	var exp_yid: String = r.get_yield_id_for_role("expansion", "culture")
	var exp_short: String = r.get_yield_short(exp_yid)
	var pop: int = int(city["population"])
	var sp_id: String = str(nation.get("species_id", ""))
	var sp_def: Dictionary = r.get_species(sp_id) if not sp_id.is_empty() else {}
	var upkeep_per_pop: int = 1
	var sp_upkeep: Dictionary = sp_def.get("pop_upkeep", {}) as Dictionary
	if sp_upkeep.has(growth_yid):
		upkeep_per_pop = int(sp_upkeep[growth_yid])
	elif not r.get_yield(growth_yid).is_empty():
		upkeep_per_pop = int(r.get_yield(growth_yid).get("upkeep_per_pop", 1))
	var net_food: int = int(cy.get(growth_yid, 0)) - pop * upkeep_per_pop
	var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	var has_fw: bool = st.tile_has_fresh_water(cpos, r)
	if net_food > 0 and has_fw:
		net_food = maxi(net_food + 1, int(round(float(net_food) * 1.15)))
	var food_stored: int = maxi(0, int(city.get("food_stored", 0)))
	var food_need: int = maxi(1, CommandProcessor.food_needed_for_growth(r, pop, st.speed_multiplier))
	var food_pct: int = clampi(int(round(float(food_stored) * 100.0 / float(food_need))), 0, 99 if food_stored < food_need else 100)
	var growth_txt: String
	if net_food > 0:
		var g_turns: int = maxi(1, int(ceil(float(maxi(1, food_need - food_stored)) / float(net_food))))
		growth_txt = "Pop %d->%d (%d%%) +%d/t ~%dT%s" % [pop, pop + 1, food_pct, net_food, g_turns, " (Fresh Water)" if has_fw else ""]
	elif net_food == 0:
		growth_txt = "Pop %d Stagnant (%d%%)" % [pop, food_pct]
	else:
		growth_txt = "Starving %s %d/t" % [growth_short, net_food]

	var cul_per_turn: int = maxi(0, int(cy.get(exp_yid, 0)))
	var cul_stored: int = maxi(0, int(city.get("culture_stored", 0)))
	var border_need: int = maxi(1, CommandProcessor.get_scaled_cost(st, 18 + int(city.get("border_radius", 1)) * 10))
	var ct_def: Dictionary = r.get_city_type(str(city.get("city_type_id", "")))
	var max_rad: int = maxi(2, int(ct_def.get("max_work_radius", r.config.get("max_city_work_radius", 2))))
	var has_unclaimed: bool = false
	for bc: Vector2i in HexMath.get_spiral(cpos, max_rad, st.map_width, st.map_height, st.wrap_x):
		if str(st.get_tile(bc).get("owner_nation_id", "")).is_empty():
			has_unclaimed = true
			break
	var border_pct: int = 100 if not has_unclaimed else clampi(int(round(float(cul_stored) * 100.0 / float(border_need))), 0, 99 if cul_stored < border_need else 100)
	var border_txt: String
	if not has_unclaimed:
		border_txt = "%s Max Borders" % exp_short
	elif cul_per_turn > 0:
		var b_turns: int = maxi(1, int(ceil(float(maxi(1, border_need - cul_stored)) / float(cul_per_turn))))
		border_txt = "Border (%d%%) +%d/t ~%dT" % [border_pct, cul_per_turn, b_turns]
	else:
		border_txt = "Border (%d%%)" % border_pct

	var gt_card: PanelContainer = PanelContainer.new()
	gt_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gt_sb: StyleBoxFlat = StyleBoxFlat.new()
	gt_sb.bg_color = Color(0.14, 0.095, 0.06, 0.94)
	gt_sb.border_color = Color(0.76, 0.60, 0.30, 0.78)
	gt_sb.set_border_width_all(0)
	gt_sb.border_width_left = 3
	gt_sb.border_width_bottom = 1
	gt_sb.set_corner_radius_all(6)
	gt_sb.set_content_margin_all(6)
	gt_card.add_theme_stylebox_override("panel", gt_sb)
	var gt_vbox: VBoxContainer = VBoxContainer.new()
	gt_vbox.add_theme_constant_override("separation", 3)
	gt_vbox.add_child(hud._make_labeled_progress_bar(
		food_stored,
		food_need,
		growth_txt,
		Color(0.20, 0.66, 0.36) if net_food >= 0 else Color(0.82, 0.26, 0.22)
	))
	gt_vbox.add_child(hud._make_labeled_progress_bar(
		border_need if not has_unclaimed else cul_stored,
		border_need,
		border_txt,
		Color(0.54, 0.34, 0.80)
	))
	var aw_cnt: int = int(city.get("auto_worked_count", 0))
	var scale_pct_v: int = int(r.config.get("improvement_pop_scale_pct", 25))
	var pop_bonus_pct: int = maxi(0, (pop - 1) * scale_pct_v)
	var inf_r: int = CommandProcessor.get_city_influence_radius(r, city)
	var min_to_pop: int = int(r.config.get("takeover_min_pop", 5))
	var takeover_tag: String = " • 👑 Takeover Active" if (bool(r.config.get("enable_improvement_takeover", true)) and pop >= min_to_pop and not bool(city.get("is_puppet", false))) else (" • Takeover @Pop %d" % min_to_pop if bool(r.config.get("enable_improvement_takeover", true)) else "")
	var imp_lbl: Control = hud._icons.make_rich_label("⚙ %d Auto-Worked Imp (+%d%% Pop) • Reach R%d%s" % [aw_cnt, pop_bonus_pct, inf_r, takeover_tag], 12, Color(0.98, 0.88, 0.45) if pop >= min_to_pop else Color(0.76, 0.88, 0.76), 15, true)
	cd_vb.add_child(imp_lbl)
	var y_lbl: RichTextLabel = hud._icons.make_rich_label(hud._format_yield_icons(r, cy), 13, Color(0.92, 0.88, 0.78), 16, true)
	y_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	y_lbl.tooltip_text = "%d Auto-Worked Improvements (+%d%% Pop scale) • Reach R%d%s" % [aw_cnt, pop_bonus_pct, inf_r, takeover_tag]
	gt_vbox.add_child(y_lbl)
	if st.is_mechanic_enabled("stability", r, true):
		var stab_info: Dictionary = CommandProcessor.compute_city_stability(st, r, city, net_food)
		var stab_score: int = int(stab_info.get("score", 0))
		var stab_band: String = str(stab_info.get("band", "stable"))
		var stab_sign: String = "+" if stab_score >= 0 else ""
		var ga_turns: int = int(nation.get("golden_age_turns", 0))
		var ga_tag: String = (" • 🌟 GA %dT" % ga_turns) if ga_turns > 0 else ""
		var stab_raw: String = ""
		var stab_col: Color = Color(0.56, 0.90, 0.72)
		if stab_band == "golden":
			stab_raw = "🌿 Golden %s%d (+15%%)%s" % [stab_sign, stab_score, ga_tag]
			stab_col = Color(0.98, 0.86, 0.34)
		elif stab_band == "unrest":
			stab_raw = "⚠ Unrest %s%d (-20%%)%s" % [stab_sign, stab_score, ga_tag]
			stab_col = Color(1.0, 0.44, 0.38)
		else:
			stab_raw = "⚖ Stable %s%d • %d Imp (R%d)%s" % [stab_sign, stab_score, aw_cnt, inf_r, ga_tag]
		var stab_lbl: RichTextLabel = hud._icons.make_rich_label(stab_raw, 12, stab_col, 15, true)
		stab_lbl.name = "CityStabilityLabel"
		stab_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
		var tip_lines: PackedStringArray = PackedStringArray([
			"City Stability: %s%d (%s)" % [stab_sign, stab_score, stab_band.capitalize()],
			"Auto-Worked Improvements: %d (+%d%% Pop scale) • Reach R%d%s" % [aw_cnt, pop_bonus_pct, inf_r, takeover_tag],
		])
		for rv: Variant in (stab_info.get("reasons", []) as Array):
			var rd: Dictionary = rv as Dictionary
			var d_i: int = int(rd.get("delta", 0))
			tip_lines.append(" • %s: %s%d" % [str(rd.get("label", "")), "+" if d_i >= 0 else "", d_i])
		if stab_band == "unrest":
			tip_lines.append("Tip: Station a garrison (+2), build Monument/Amphitheater/Grand Forum, or improve Luxuries.")
		elif ga_turns > 0:
			tip_lines.append("Golden Age Active (%dT left): +1 Culture/city & +10%% Gold empire-wide!" % ga_turns)
		else:
			var streak: int = int(nation.get("stability_streak", 0))
			tip_lines.append("Empire Golden Age: keep avg Stability >= +5 for 3 turns (%d/3)." % streak)
		stab_lbl.tooltip_text = "\n".join(tip_lines)
		gt_vbox.add_child(stab_lbl)
	gt_card.add_child(gt_vbox)
	row2.add_child(gt_card)

	hud.modal_list.add_child(row2)

	# === FILTER TABS (Hand-Drawn Icons) ===
	var has_any_wonders: bool = false
	for bid_chk: Variant in r.buildings.keys():
		if bool(r.get_building(str(bid_chk)).get("is_wonder", false)):
			has_any_wonders = true
			break
	var tab_row: HFlowContainer = HFlowContainer.new()
	tab_row.add_theme_constant_override("h_separation", 6)
	tab_row.add_theme_constant_override("v_separation", 4)
	var tab_defs: Array = [
		["all", "All", "ic_list"],
		["buildings", "Build", "ic_building"],
		["units", "Units", "attack"],
	]
	if has_any_wonders:
		tab_defs.append(["wonders", "Wonders", "ic_wonder"])
	tab_defs.append(["projects", "Proj", "ic_settings"])
	tab_defs.append(["built", "Built (%d)" % built.size(), "ic_city"])
	for tab_def: Array in tab_defs:
		var tid_tab: String = str(tab_def[0])
		var tb: Button = Button.new()
		var t_lbl: String = str(tab_def[1])
		IconLibrary.apply_button_icon(tb, hud._icons.get_icon(str(tab_def[2])), 17, t_lbl, t_lbl, "Filter: %s" % t_lbl)
		tb.custom_minimum_size = Vector2(88, 34)
		if filter_tab == tid_tab:
			UITheme.style_primary_button(tb, accent)
		tb.pressed.connect(func() -> void: open_city_production_modal(city_id, tid_tab))
		tab_row.add_child(tb)
	hud.modal_list.add_child(tab_row)

	# When user explicitly opens the Built tab, show Built Structures immediately at the top
	if filter_tab == "built":
		_append_built_structures_grid(city_id, r, built, filter_tab)

	# === 2-COLUMN GRID: AVAILABLE BUILDINGS ===
	var prod_short_lbl: String = r.get_yield_short(prod_yid)
	if filter_tab == "all" or filter_tab == "buildings":
		hud._add_modal_info("🏗 BUILDINGS — Tap card to inspect & build (Gold = Active • Teal = Queued)")
		var abgrid: GridContainer = GridContainer.new()
		abgrid.columns = 2
		abgrid.add_theme_constant_override("h_separation", 8)
		abgrid.add_theme_constant_override("v_separation", 8)
		var avail_b: int = 0
		for bid_var: Variant in r.buildings.keys():
			var bid: String = str(bid_var)
			if not r.is_building_available_to_nation(bid, hud._human_nid):
				continue
			var bdef: Dictionary = r.get_building(bid)
			if not bool(bdef.get("buildable", true)) or built.has(bid) or bool(bdef.get("is_wonder", false)):
				continue
			var req: String = str(bdef.get("required_tech", ""))
			if not req.is_empty() and not unlocked.has(req):
				continue
			var req_cs: String = str(bdef.get("requires_city_state", ""))
			if not req_cs.is_empty() and not CommandProcessor.nation_has_city_state_building_access(st, hud._human_nid, req_cs):
				continue
			if bool(bdef.get("requires_coastal", false)) and not CommandProcessor._is_city_coastal(st, r, city):
				continue
			var pcost: int = CommandProcessor.get_item_production_cost(st, r, hud._human_nid, "building", bid)
			var is_cur_item: bool = (cur_type == "building" and cur_id == bid)
			var qk_b: String = "building:" + bid
			var q_cnt_b: int = int(q_counts.get(qk_b, 0))
			var q_slot_b: int = int(q_first_slot.get(qk_b, 0))
			var rem_cost: int = maxi(1, pcost - int(city.get("production_stored", 0))) if is_cur_item else pcost
			var turns: int = maxi(1, int(ceil(float(rem_cost) / float(prod_per_turn))))
			var rcost: int = CommandProcessor.get_rush_buy_cost(st, r, city, "building", bid)
			var state_tag: String = " [%d%%]" % int(pinfo["pct"]) if is_cur_item else (" [Q#%d]" % q_slot_b if q_cnt_b > 0 else "")
			var cs_badge_s: String = "[CS] " if not req_cs.is_empty() else ""
			var head_s: String = "%s%s • ~%dT%s" % [cs_badge_s, str(bdef.get("name", bid)), turns, state_tag]
			var sub_s: String = "%s • %d %s • -%dG" % [hud._describe_building_effects_short(r, bdef), pcost, prod_short_lbl, int(bdef.get("maintenance", 0))]
			abgrid.add_child(_make_production_grid_card(city_id, "building", bid, head_s, sub_s, rcost, int(nation["treasury"]) >= rcost, filter_tab, is_cur_item, false, q_cnt_b, q_slot_b))
			avail_b += 1
		if avail_b > 0:
			hud.modal_list.add_child(abgrid)
		else:
			abgrid.free()
			hud._add_modal_info(" • All unlocked buildings are built!")

	# === 2-COLUMN GRID: WORLD WONDERS (1-Per-World Landmarks) ===
	if has_any_wonders and (filter_tab == "all" or filter_tab == "wonders"):
		hud._add_modal_info("🌟 WORLD WONDERS (Unique 1-Per-World • 50% Gold Refund If Beaten)")
		var wgrid: GridContainer = GridContainer.new()
		wgrid.columns = 2
		wgrid.add_theme_constant_override("h_separation", 8)
		wgrid.add_theme_constant_override("v_separation", 8)
		var avail_w: int = 0
		var built_world_lines: PackedStringArray = PackedStringArray()
		for bid_var: Variant in r.buildings.keys():
			var bid: String = str(bid_var)
			var bdef: Dictionary = r.get_building(bid)
			if not bool(bdef.get("is_wonder", false)) or not bool(bdef.get("buildable", true)):
				continue
			if st.completed_wonders.has(bid):
				var winfo: Dictionary = st.completed_wonders[bid] as Dictionary
				var w_nid: String = str(winfo.get("nation_id", ""))
				var w_met: bool = st.has_met(hud._human_nid, w_nid)
				var w_nname: String = st.get_display_nation_name(hud._human_nid, w_nid)
				var w_cname: String = str(winfo.get("city_name", "")) if w_met else "Faraway Land"
				built_world_lines.append("🏆 %s — %s (%s, T%d)" % [
					str(bdef.get("name", bid)), w_nname, w_cname, int(winfo.get("turn", 1)),
				])
				continue
			var req: String = str(bdef.get("required_tech", ""))
			if not req.is_empty() and not unlocked.has(req):
				continue
			var pcost: int = CommandProcessor.get_item_production_cost(st, r, hud._human_nid, "building", bid)
			var is_cur_item: bool = (cur_type == "building" and cur_id == bid)
			var qk_w: String = "building:" + bid
			var q_cnt_w: int = int(q_counts.get(qk_w, 0))
			var q_slot_w: int = int(q_first_slot.get(qk_w, 0))
			var rem_cost: int = maxi(1, pcost - int(city.get("production_stored", 0))) if is_cur_item else pcost
			var turns: int = maxi(1, int(ceil(float(rem_cost) / float(prod_per_turn))))
			var builders: Array[Dictionary] = CommandProcessor.get_wonder_builders(st, bid)
			var rival_racing: bool = false
			var own_other_city: String = ""
			for bc: Dictionary in builders:
				if str(bc["id"]) == city_id:
					continue
				if str(bc["nation_id"]) == hud._human_nid:
					own_other_city = str(bc["name"])
				else:
					rival_racing = true
			var race_tag: String = " [RIVAL!]" if rival_racing else (" [%s]" % own_other_city if not own_other_city.is_empty() else "")
			var state_tag: String = " [%d%%]" % int(pinfo["pct"]) if is_cur_item else (" [Q#%d]" % q_slot_w if q_cnt_w > 0 else "")
			var head_s: String = "%s • ~%dT%s%s" % [str(bdef.get("name", bid)), turns, state_tag, race_tag]
			var sub_s: String = "%s • %d %s" % [hud._describe_building_effects_short(r, bdef), pcost, prod_short_lbl]
			wgrid.add_child(_make_production_grid_card(city_id, "building", bid, head_s, sub_s, 0, false, filter_tab, is_cur_item, true, q_cnt_w, q_slot_w))
			avail_w += 1
		if avail_w > 0:
			hud.modal_list.add_child(wgrid)
		else:
			wgrid.free()
			if built_world_lines.is_empty():
				hud._add_modal_info(" • Unlock Writing, Masonry, Bronze Working, Engineering, or Astronomy to race for World Wonders.")
		if not built_world_lines.is_empty():
			hud._add_modal_info("   " + "  •  ".join(built_world_lines))

	# === 2-COLUMN GRID: UNITS ===
	if filter_tab == "all" or filter_tab == "units":
		hud._add_modal_info("⚔ UNITS — Gold = Active • Teal = Queued (x1/x2/x3 count)")
		var ugrid: GridContainer = GridContainer.new()
		ugrid.columns = 2
		ugrid.add_theme_constant_override("h_separation", 8)
		ugrid.add_theme_constant_override("v_separation", 8)
		for uid_var: Variant in r.units.keys():
			var uid: String = str(uid_var)
			if not r.is_unit_available_to_nation(uid, hud._human_nid):
				continue
			var udef: Dictionary = r.get_unit(uid)
			var req: String = str(udef.get("required_tech", ""))
			if not req.is_empty() and not unlocked.has(req):
				continue
			if str(udef.get("domain", "land")) == "naval" and not CommandProcessor._is_city_coastal(st, r, city):
				continue
			var pcost: int = CommandProcessor.get_item_production_cost(st, r, hud._human_nid, "unit", uid)
			var is_cur_item: bool = (cur_type == "unit" and cur_id == uid)
			var qk_u: String = "unit:" + uid
			var q_cnt_u: int = int(q_counts.get(qk_u, 0))
			var q_slot_u: int = int(q_first_slot.get(qk_u, 0))
			var is_u_unique: bool = r.is_unit_unique(uid)
			var rem_cost: int = maxi(1, pcost - int(city.get("production_stored", 0))) if is_cur_item else pcost
			var turns: int = maxi(1, int(ceil(float(rem_cost) / float(prod_per_turn))))
			var rcost: int = CommandProcessor.get_rush_buy_cost(st, r, city, "unit", uid)
			var state_tag: String = ""
			if is_cur_item and q_cnt_u > 0:
				state_tag = " [%d%%] +x%d Q" % [int(pinfo["pct"]), q_cnt_u]
			elif is_cur_item:
				state_tag = " [%d%%]" % int(pinfo["pct"])
			elif q_cnt_u > 0:
				state_tag = " [Queued x%d]" % q_cnt_u
			var head_s: String = "%s%s • ~%dT%s" % ["[Unique] " if is_u_unique else "", str(udef.get("name", uid)), turns, state_tag]
			var inf_tag: String = " • ∞ Chg" if r.is_unit_infinite_charges(uid) else ""
			var po_tag: String = " • Player Only" if r.is_unit_player_only(uid) else ""
			var sub_s: String = "STR %d • %d MP • %d %s%s%s%s" % [
				maxi(int(udef.get("strength", 0)), int(udef.get("ranged_strength", 0))),
				int(udef.get("moves", 2)), pcost, prod_short_lbl,
				" • UNIQUE" if is_u_unique else "",
				inf_tag,
				po_tag,
			]
			ugrid.add_child(_make_production_grid_card(city_id, "unit", uid, head_s, sub_s, rcost, int(nation["treasury"]) >= rcost, filter_tab, is_cur_item, is_u_unique, q_cnt_u, q_slot_u))
		hud.modal_list.add_child(ugrid)

	# === 3-COLUMN GRID: REPEATABLE PROJECTS ===
	if filter_tab == "all" or filter_tab == "projects":
		hud._add_modal_info("⚙ REPEATABLE PROJECTS (60% Prod Conversion)")
		var pgrid: GridContainer = GridContainer.new()
		pgrid.columns = 3
		pgrid.add_theme_constant_override("h_separation", 8)
		pgrid.add_theme_constant_override("v_separation", 6)
		for proj: Array in [
			["project_gold", "Gold Grant", "gold"],
			["project_science", "Research Grant", "science"],
			["project_culture", "Cultural Fest", "culture"],
		]:
			var pid: String = str(proj[0])
			var is_cur_proj: bool = (cur_type == "project" and cur_id == pid)
			var q_cnt_p: int = int(q_counts.get("project:" + pid, 0))
			var pbtn: Button = Button.new()
			pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pbtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			pbtn.custom_minimum_size = Vector2(0, 48)
			var plbl: String = str(proj[1]) + (" [ON]" if is_cur_proj else (" [Q#%d]" % int(q_first_slot.get("project:" + pid, 1)) if q_cnt_p > 0 else ""))
			IconLibrary.apply_button_icon(pbtn, hud._icons.get_icon(str(proj[2])), 20, plbl, plbl, "Continuous conversion project: %s" % str(proj[1]))
			if is_cur_proj:
				UITheme.style_primary_button(pbtn, accent)
			elif q_cnt_p > 0:
				UITheme.style_primary_button(pbtn, Color(0.20, 0.72, 0.66))
			pbtn.pressed.connect(func() -> void:
				open_city_item_detail_modal(city_id, "project", pid, filter_tab, false)
			)
			pgrid.add_child(pbtn)
		hud.modal_list.add_child(pgrid)

	# On "all" tab, render Built Structures below Build/Units/Wonders/Projects so actionable build cards appear first!
	if filter_tab == "all":
		_append_built_structures_grid(city_id, r, built, filter_tab)

	hud._configure_half_sheet_layout(true)
	hud.city_sheet_camera_focus_requested.emit(city_id, true)
	hud.schedule_modal_scroll_restore(restore_scroll_y)
	hud.modal_backdrop.visible = true
	hud._enforce_modal_viewport_bounds()
	hud._position_toast_label()


func _append_built_structures_grid(city_id: String, r: Ruleset, built: Array, filter_tab: String) -> void:
	hud._add_modal_info("🏛 BUILT (%d) — Tap to inspect" % built.size())
	if built.is_empty():
		hud._add_modal_info(" • None built yet.")
		return
	var bgrid: GridContainer = GridContainer.new()
	bgrid.columns = 3
	bgrid.add_theme_constant_override("h_separation", 6)
	bgrid.add_theme_constant_override("v_separation", 6)
	for bid_var: Variant in built:
		var bid: String = str(bid_var)
		var bdef: Dictionary = r.get_building(bid)
		var bbtn: Button = Button.new()
		bbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bbtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bbtn.custom_minimum_size = Vector2(0, 52)
		bbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var btex: Texture2D = hud._structure_sprites.get_building_texture(bid)
		var w_pre: String = "[Wonder] " if bool(bdef.get("is_wonder", false)) else ""
		if btex != null:
			bbtn.icon = btex
			bbtn.expand_icon = true
			bbtn.add_theme_constant_override("icon_max_width", int(roundf(34.0 * hud._ui_scale)))
		bbtn.text = "%s%s\n%s" % [
			w_pre,
			str(bdef.get("name", bid)),
			hud._describe_building_effects_short(r, bdef),
		]
		if bool(bdef.get("is_wonder", false)):
			UITheme.style_primary_button(bbtn, Color(0.85, 0.64, 0.14))
		bbtn.pressed.connect(func() -> void:
			open_city_item_detail_modal(city_id, "building", bid, filter_tab, true)
		)
		bgrid.add_child(bbtn)
	hud.modal_list.add_child(bgrid)



func open_city_item_detail_modal(
	city_id: String,
	item_type: String,
	item_id: String,
	return_tab: String = "all",
	is_already_built: bool = false
) -> void:
	## Dedicated inspection dialog for Buildings, World Wonders, Units, and Projects before committing to build or closing.
	if hud._engine == null or hud._engine.state == null or not hud._engine.state.cities.has(city_id):
		return
	var saved_sy: int = hud.get_modal_scroll_y()
	var return_city_cb: Callable = func() -> void: open_city_production_modal(city_id, return_tab, saved_sy)
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var city: Dictionary = st.cities[city_id] as Dictionary
	var nation: Dictionary = st.nations[hud._human_nid] as Dictionary
	var cy: Dictionary = CommandProcessor.compute_city_yields(st, r, city)
	var prod_yid: String = r.get_yield_id_for_role("production", "production")
	var prod_short: String = r.get_yield_short(prod_yid)
	var curr_yid: String = r.get_yield_id_for_role("currency", "gold")
	var curr_short: String = r.get_yield_short(curr_yid)
	var prod_per_turn: int = maxi(1, int(cy.get(prod_yid, 1)))
	var cur_p: Dictionary = city.get("current_production", {}) as Dictionary
	var is_currently_building: bool = (str(cur_p.get("item_type", "")) == item_type and str(cur_p.get("item_id", "")) == item_id)
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))

	if item_type == "building":
		var bdef: Dictionary = r.get_building(item_id)
		var bname: String = str(bdef.get("name", item_id.capitalize()))
		var is_wonder: bool = bool(bdef.get("is_wonder", false))
		var status_tag: String = " [BUILT]" if is_already_built else (" [IN PRODUCTION]" if is_currently_building else "")
		var kind_lbl: String = "World Wonder" if is_wonder else "Building"
		hud._clear_modal("%s %s — %s%s" % ["🌟" if is_wonder else hud._building_icon(r, item_id, bdef), bname, kind_lbl, status_tag], return_city_cb)

		var desc_txt: String = str(bdef.get("description", ""))
		if desc_txt.is_empty():
			desc_txt = "City structure providing permanent local bonuses while maintained in %s." % str(city["name"])
		var b_detail_thumb: TextureRect = hud._make_building_thumb_rect(item_id, 72.0 * hud._ui_scale)
		hud._add_modal_card("What It Is", desc_txt, Color(0.16, 0.13, 0.06, 0.96) if is_wonder else Color(0.10, 0.15, 0.24, 0.96), Color(0.95, 0.78, 0.22, 0.95) if is_wonder else Color(0.32, 0.48, 0.70, 0.90), b_detail_thumb)

		var wonder_blocked: bool = false
		if is_wonder:
			var w_lines: PackedStringArray = PackedStringArray(["• Unique 1-Per-World Landmark — only one empire can finish it."])
			if st.completed_wonders.has(item_id):
				var wi: Dictionary = st.completed_wonders[item_id] as Dictionary
				var wi_nid: String = str(wi.get("nation_id", ""))
				var wi_met: bool = st.has_met(hud._human_nid, wi_nid)
				var wn: String = st.get_display_nation_name(hud._human_nid, wi_nid)
				var wc: String = str(wi.get("city_name", "")) if wi_met else "a faraway land"
				w_lines.append("• 🏆 Completed by %s in %s (Turn %d)" % [wn, wc, int(wi.get("turn", 1))])
				wonder_blocked = true
			else:
				var builders: Array[Dictionary] = CommandProcessor.get_wonder_builders(st, item_id)
				var rivals: PackedStringArray = PackedStringArray()
				for bc: Dictionary in builders:
					if str(bc["id"]) == city_id:
						continue
					if str(bc["nation_id"]) == hud._human_nid:
						w_lines.append("• Already under construction in your city %s" % str(bc["name"]))
						wonder_blocked = true
					else:
						var rn: String = st.get_display_nation_name(hud._human_nid, str(bc["nation_id"]))
						rivals.append(rn)
				if not rivals.is_empty():
					w_lines.append("• ⚠ WONDER RACE ALERT: %s is currently building this Wonder!" % ", ".join(rivals))
				else:
					w_lines.append("• Status: Available to build — if beaten, 50%% of stored Production is refunded as %s." % curr_short)
			hud._add_modal_card("🌟 World Wonder Race Status", "\n".join(w_lines), Color(0.20, 0.14, 0.05, 0.96), Color(0.98, 0.82, 0.24, 0.96))

		# Yields & Abilities
		var eff_lines: PackedStringArray = PackedStringArray()
		var ydict: Dictionary = bdef.get("yields", {}) as Dictionary
		for yid: String in r.get_yield_ids():
			var amt: int = int(ydict.get(yid, 0))
			if amt != 0:
				var yname: String = str(r.get_yield(yid).get("name", yid.capitalize()))
				eff_lines.append("• %s %s%d %s per turn" % [hud._yield_icon(r, yid), "+" if amt > 0 else "", amt, yname])
		for ab_v: Variant in bdef.get("abilities", []):
			eff_lines.append("• %s" % hud._format_ability_readable(r, str(ab_v)))
		if eff_lines.is_empty():
			eff_lines.append("• Core civic infrastructure")
		hud._add_modal_card("Yields & Special Effects", "\n".join(eff_lines), Color(0.09, 0.18, 0.16, 0.96), Color(0.28, 0.72, 0.56, 0.90))

		# Cost & Maintenance
		var pcost: int = CommandProcessor.get_item_production_cost(st, r, hud._human_nid, "building", item_id)
		var rcost: int = 0 if is_wonder else CommandProcessor.get_rush_buy_cost(st, r, city, "building", item_id)
		var maint: int = int(bdef.get("maintenance", 0))
		var req_t: String = str(bdef.get("required_tech", ""))
		var req_lbl: String = "None (Available from start)" if req_t.is_empty() else str(r.get_tech(req_t).get("name", req_t.capitalize()))
		var econ_lines: PackedStringArray = PackedStringArray()
		if is_already_built:
			econ_lines.append("• Status: Already constructed in %s ✓" % str(city["name"]))
		else:
			var rem_c: int = maxi(1, pcost - int(city.get("production_stored", 0))) if is_currently_building else pcost
			var turns: int = maxi(1, int(ceil(float(rem_c) / float(prod_per_turn))))
			econ_lines.append("• Production Cost: %d %s (~%d %s in %s)" % [pcost, prod_short, turns, "Turn" if turns == 1 else "Turns", str(city["name"])])
			if is_currently_building:
				var pinfo: Dictionary = hud._get_production_progress_info(st, r, city, cy)
				econ_lines.append("• Current Progress: %d / %d %s (%d%% Complete)" % [int(pinfo["stored"]), int(pinfo["cost"]), prod_short, int(pinfo["pct"])])
			if is_wonder:
				econ_lines.append("• Rush-Buy: Disabled for World Wonders (must be built with Production)")
			else:
				econ_lines.append("• Instant Rush-Buy: %d %s (Treasury: %d)" % [rcost, curr_short, int(nation["treasury"])])
		econ_lines.append("• Maintenance: %s" % ("Free (0 %s/turn)" % curr_short if maint <= 0 else "-%d %s/turn" % [maint, curr_short]))
		econ_lines.append("• Unlocked By: %s" % req_lbl)
		hud._add_modal_card("Cost & Requirements", "\n".join(econ_lines), Color(0.11, 0.14, 0.21, 0.96), Color(0.38, 0.48, 0.64, 0.90))

		_add_item_detail_actions(city_id, "building", item_id, return_tab, is_already_built or wonder_blocked, is_currently_building, rcost, (not is_wonder) and int(nation["treasury"]) >= rcost, curr_short, accent, saved_sy)

	elif item_type == "unit":
		var udef: Dictionary = r.get_unit(item_id)
		var uname: String = str(udef.get("name", item_id.capitalize()))
		var is_u_unique: bool = r.is_unit_unique(item_id)
		var cls_str: String = str(udef.get("combat_class", udef.get("role", "combat"))).replace("_", " ").capitalize()
		var status_tag: String = " [TRAINING]" if is_currently_building else ""
		var u_detail_thumb: TextureRect = hud._make_unit_thumb_rect(item_id, 64.0 * hud._ui_scale)
		var u_head_ic: String = "" if u_detail_thumb != null else (hud._unit_icon(udef) + " ")
		hud._clear_modal("%s%s%s — %s%s" % ["⭐ " if is_u_unique else "", u_head_ic, uname, ("Unique %s Unit" % cls_str) if is_u_unique else ("%s Unit" % cls_str), status_tag], return_city_cb)

		var desc_txt: String = str(udef.get("description", ""))
		if desc_txt.is_empty():
			desc_txt = hud._auto_unit_description(udef, cls_str)
		hud._add_modal_card("Role & Overview", desc_txt, Color(0.10, 0.15, 0.24, 0.96), Color(0.32, 0.48, 0.70, 0.90), u_detail_thumb)

		if is_u_unique:
			var rep_id: String = str(udef.get("replaces_unit", ""))
			var rep_name: String = str(r.get_unit(rep_id).get("name", rep_id)) if not rep_id.is_empty() else "Standard Class"
			var unote: String = str(udef.get("unique_note", "Exclusive elite unit of your civilization."))
			hud._add_modal_card(
				"⭐ Civilization Unique Unit",
				"• Replaces: %s\n• Signature Advantage: %s" % [rep_name, unote],
				Color(0.20, 0.15, 0.05, 0.96),
				Color(0.98, 0.80, 0.20, 0.96)
			)

		var stat_lines: PackedStringArray = PackedStringArray([
			"• Domain: %s  |  Class: %s" % [str(udef.get("domain", "land")).capitalize(), cls_str],
			"• Combat Strength: %d  |  Ranged: %d (Range %d)" % [int(udef.get("strength", 0)), int(udef.get("ranged_strength", 0)), int(udef.get("range", 1))],
			"• Movement: %d  |  Sight: %d  |  Upkeep: %d %s/turn" % [int(udef.get("moves", 2)), int(udef.get("sight", 2)), int(udef.get("upkeep", 0)), curr_short],
		])
		var ch: int = int(udef.get("charges", 0))
		if r.is_unit_infinite_charges(item_id):
			stat_lines.append("• Builder Charges: ∞ (Infinite — never consumed)")
		elif ch > 0:
			stat_lines.append("• Builder Charges: %d" % ch)
		if r.is_unit_player_only(item_id):
			stat_lines.append("• Availability: Player Exclusive (AI cannot build)")
		var upg: String = str(udef.get("upgrades_to", ""))
		if not upg.is_empty():
			stat_lines.append("• Upgrades To: %s" % str(r.get_unit(upg).get("name", upg.capitalize())))
		for ab_v: Variant in udef.get("abilities", []):
			stat_lines.append("• Trait: %s" % hud._format_ability_readable(r, str(ab_v)))
		hud._add_modal_card("Combat Stats & Traits", "\n".join(stat_lines), Color(0.09, 0.18, 0.16, 0.96), Color(0.28, 0.72, 0.56, 0.90))

		var pcost: int = CommandProcessor.get_item_production_cost(st, r, hud._human_nid, "unit", item_id)
		var rcost: int = CommandProcessor.get_rush_buy_cost(st, r, city, "unit", item_id)
		var rem_c: int = maxi(1, pcost - int(city.get("production_stored", 0))) if is_currently_building else pcost
		var turns: int = maxi(1, int(ceil(float(rem_c) / float(prod_per_turn))))
		var cost_lines: PackedStringArray = PackedStringArray([
			"• Training Cost: %d %s (~%d %s in %s)" % [pcost, prod_short, turns, "Turn" if turns == 1 else "Turns", str(city["name"])],
			"• Instant Rush-Buy: %d %s (Treasury: %d)" % [rcost, curr_short, int(nation["treasury"])],
		])
		if is_currently_building:
			var pinfo: Dictionary = hud._get_production_progress_info(st, r, city, cy)
			cost_lines.append("• Current Progress: %d / %d %s (%d%% Complete)" % [int(pinfo["stored"]), int(pinfo["cost"]), prod_short, int(pinfo["pct"])])
		hud._add_modal_card("Cost & Training", "\n".join(cost_lines), Color(0.11, 0.14, 0.21, 0.96), Color(0.38, 0.48, 0.64, 0.90))

		_add_item_detail_actions(city_id, "unit", item_id, return_tab, false, is_currently_building, rcost, int(nation["treasury"]) >= rcost, curr_short, accent, saved_sy)

	else:
		var pname: String = hud._format_prod_item_name(r, {"item_type": "project", "item_id": item_id})
		hud._clear_modal("⚙ %s — Repeatable Project" % pname, return_city_cb)
		var yield_gain: int = maxi(1, int(round(float(prod_per_turn) * 0.6)))
		var target_y: String = curr_short if item_id == "project_gold" else (r.get_yield_short(r.get_yield_id_for_role("research", "science")) if item_id == "project_science" else r.get_yield_short(r.get_yield_id_for_role("expansion", "culture")))
		hud._add_modal_card(
			"Continuous Production Conversion",
			"Converts 60%% of %s's Production directly into +%d %s every turn.\nStays active until you switch to another build." % [str(city["name"]), yield_gain, target_y],
			Color(0.10, 0.15, 0.24, 0.96), Color(0.32, 0.48, 0.70, 0.90)
		)
		_add_item_detail_actions(city_id, "project", item_id, return_tab, false, is_currently_building, 0, false, curr_short, accent, saved_sy)

	hud._configure_modal_layout(true, 740.0)
	hud.modal_backdrop.visible = true



func _add_item_detail_actions(
	city_id: String,
	item_type: String,
	item_id: String,
	return_tab: String,
	is_already_built: bool,
	is_currently_building: bool,
	rush_cost: int,
	can_rush: bool,
	curr_short: String,
	accent: Color,
	saved_scroll_y: int = -1
) -> void:
	var btn_row: HFlowContainer = HFlowContainer.new()
	btn_row.add_theme_constant_override("h_separation", 8)
	btn_row.add_theme_constant_override("v_separation", 8)

	if not is_already_built:
		var build_btn: Button = Button.new()
		build_btn.custom_minimum_size = Vector2(160, 48)
		if is_currently_building:
			IconLibrary.apply_button_icon(build_btn, hud._icons.get_icon("ic_check"), 18, "In Production", "In Production", "Currently being produced")
			build_btn.disabled = true
		else:
			var b_ic_id: String = "ic_hammer" if item_type == "building" else ("attack" if item_type == "unit" else "ic_settings")
			var b_txt: String = "Build Now" if item_type == "building" else ("Train Now" if item_type == "unit" else "Start Project")
			IconLibrary.apply_button_icon(build_btn, hud._icons.get_icon(b_ic_id), 18, b_txt, b_txt, b_txt)
			UITheme.style_primary_button(build_btn, accent)
			build_btn.pressed.connect(func() -> void:
				hud.city_production_selected.emit(city_id, item_type, item_id)
				open_city_production_modal(city_id, return_tab, saved_scroll_y)
			)
		btn_row.add_child(build_btn)

		var q_btn: Button = Button.new()
		IconLibrary.apply_button_icon(q_btn, hud._icons.get_icon("ic_queue"), 18, "+ Queue", "+ Queue", "Add to city production queue")
		q_btn.custom_minimum_size = Vector2(118, 48)
		q_btn.pressed.connect(func() -> void:
			hud.city_queue_added.emit(city_id, item_type, item_id)
			open_city_production_modal(city_id, return_tab, saved_scroll_y)
		)
		btn_row.add_child(q_btn)

		if item_type != "project" and rush_cost > 0:
			var rush_btn: Button = Button.new()
			IconLibrary.apply_button_icon(rush_btn, hud._icons.get_icon("ic_quick_play"), 18, "%d %s" % [rush_cost, curr_short], "%d %s" % [rush_cost, curr_short], "Instant rush-buy")
			rush_btn.custom_minimum_size = Vector2(124, 48)
			rush_btn.disabled = not can_rush
			rush_btn.pressed.connect(func() -> void:
				hud.city_rush_buy_requested.emit(city_id, item_type, item_id)
				open_city_production_modal(city_id, return_tab, saved_scroll_y)
			)
			btn_row.add_child(rush_btn)

	var back_btn: Button = Button.new()
	back_btn.text = "<- City"
	back_btn.custom_minimum_size = Vector2(104, 48)
	back_btn.pressed.connect(func() -> void: open_city_production_modal(city_id, return_tab, saved_scroll_y))
	btn_row.add_child(back_btn)

	var close_btn: Button = Button.new()
	close_btn.text = "X"
	close_btn.custom_minimum_size = Vector2(60, 48)
	close_btn.pressed.connect(hud.close_modal)
	btn_row.add_child(close_btn)

	hud.modal_list.add_child(btn_row)



func _make_production_grid_card(
	city_id: String,
	item_type: String,
	item_id: String,
	head_text: String,
	sub_text: String,
	rush_cost: int,
	can_rush: bool,
	return_tab: String,
	is_active: bool,
	is_wonder_card: bool = false,
	queued_count: int = 0,
	queued_slot: int = 0
) -> PanelContainer:
	var is_queued: bool = (queued_count > 0)
	var queue_teal: Color = Color(0.24, 0.80, 0.72)
	var card: PanelContainer = PanelContainer.new()
	card.name = "ProdCard_" + item_type + "_" + item_id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	if is_active:
		# Active Production = Rich Burnished Antique Gold!
		sb.bg_color = Color(0.24, 0.17, 0.06, 0.97)
		sb.border_color = Color(1.0, 0.84, 0.24, 0.98)
		sb.set_border_width_all(0)
		sb.border_width_left = 4
		sb.border_width_bottom = 2
	elif is_queued:
		# Queued Item = Distinct Burnished Verdigris-Teal!
		sb.bg_color = Color(0.08, 0.19, 0.20, 0.96)
		sb.border_color = Color(0.32, 0.86, 0.76, 0.98)
		sb.set_border_width_all(0)
		sb.border_width_left = 4
		sb.border_width_bottom = 2
	elif is_wonder_card:
		sb.bg_color = Color(0.17, 0.12, 0.055, 0.94)
		sb.border_color = Color(0.86, 0.68, 0.22, 0.90)
		sb.set_border_width_all(0)
		sb.border_width_left = 3
		sb.border_width_bottom = 1
	else:
		sb.bg_color = Color(0.14, 0.095, 0.06, 0.92)
		sb.border_color = Color(0.64, 0.50, 0.28, 0.68)
		sb.set_border_width_all(0)
		sb.border_width_left = 2
		sb.border_width_bottom = 1
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(6)
	card.add_theme_stylebox_override("panel", sb)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	if item_type == "unit":
		var u_thumb: TextureRect = hud._make_unit_thumb_rect(item_id, 44.0 * hud._ui_scale)
		if u_thumb != null:
			top_row.add_child(u_thumb)
	elif item_type == "building":
		var b_thumb: TextureRect = hud._make_building_thumb_rect(item_id, 46.0 * hud._ui_scale)
		if b_thumb != null:
			top_row.add_child(b_thumb)

	var main_btn: Button = Button.new()
	main_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main_btn.custom_minimum_size = Vector2(0, 50)
	main_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	main_btn.text = "%s\n%s" % [head_text, sub_text]
	if is_active and hud._engine != null:
		UITheme.style_primary_button(main_btn, hud._engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)))
	elif is_queued:
		UITheme.style_primary_button(main_btn, queue_teal)
	main_btn.pressed.connect(func() -> void:
		open_city_item_detail_modal(city_id, item_type, item_id, return_tab, false)
	)
	top_row.add_child(main_btn)
	vb.add_child(top_row)

	var actions_r: HBoxContainer = HBoxContainer.new()
	actions_r.add_theme_constant_override("separation", 5)
	var act_ic_px: int = clampi(int(roundf(16.0 * hud._ui_scale)), 14, 22)

	var build_btn: Button = Button.new()
	build_btn.name = "QuickBuildBtn_" + item_id
	build_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_btn.custom_minimum_size = Vector2(0, 34)
	if is_active:
		IconLibrary.apply_button_icon(build_btn, hud._icons.get_icon("ic_check"), act_ic_px, "Active", "Active", "Currently producing")
		build_btn.disabled = true
	else:
		var qb_ic: String = "ic_hammer" if item_type == "building" else "attack"
		var qb_txt: String = "Build" if item_type == "building" else "Train"
		IconLibrary.apply_button_icon(build_btn, hud._icons.get_icon(qb_ic), act_ic_px, qb_txt, qb_txt, "Start producing immediately")
		if hud._engine != null:
			UITheme.style_primary_button(build_btn, hud._engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)))
		build_btn.pressed.connect(func() -> void:
			var sy: int = hud.get_modal_scroll_y()
			hud.city_production_selected.emit(city_id, item_type, item_id)
			open_city_production_modal(city_id, return_tab, sy)
		)
	actions_r.add_child(build_btn)

	var q_btn: Button = Button.new()
	q_btn.name = "QuickQueueBtn_" + item_id
	q_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_btn.custom_minimum_size = Vector2(0, 34)
	if item_type == "unit":
		var uq_lbl: String = ("+Q (x%d)" % queued_count) if queued_count > 0 else "+Q"
		IconLibrary.apply_button_icon(q_btn, hud._icons.get_icon("ic_queue"), act_ic_px, uq_lbl, uq_lbl, "Add unit to production queue (%d queued)" % queued_count)
		if queued_count > 0:
			UITheme.style_primary_button(q_btn, queue_teal)
		q_btn.pressed.connect(func() -> void:
			var sy: int = hud.get_modal_scroll_y()
			hud.city_queue_added.emit(city_id, item_type, item_id)
			open_city_production_modal(city_id, return_tab, sy)
		)
	else:
		if is_queued:
			var bq_lbl: String = "Q#%d" % maxi(1, queued_slot)
			IconLibrary.apply_button_icon(q_btn, hud._icons.get_icon("ic_queue"), act_ic_px, bq_lbl, bq_lbl, "Already queued at slot #%d" % maxi(1, queued_slot))
			UITheme.style_primary_button(q_btn, queue_teal)
			q_btn.disabled = true
		else:
			IconLibrary.apply_button_icon(q_btn, hud._icons.get_icon("ic_queue"), act_ic_px, "+Q", "+Q", "Add to production queue")
			q_btn.pressed.connect(func() -> void:
				var sy: int = hud.get_modal_scroll_y()
				hud.city_queue_added.emit(city_id, item_type, item_id)
				open_city_production_modal(city_id, return_tab, sy)
			)
	actions_r.add_child(q_btn)

	var buy_btn: Button = Button.new()
	buy_btn.name = "QuickBuyBtn_" + item_id
	buy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy_btn.custom_minimum_size = Vector2(0, 34)
	if rush_cost <= 0:
		IconLibrary.apply_button_icon(buy_btn, hud._icons.get_icon("ic_wonder"), act_ic_px, "1/World", "1/World", "World Wonders cannot be rush-bought")
		buy_btn.disabled = true
	else:
		var buy_txt: String = "%dG" % rush_cost
		IconLibrary.apply_button_icon(buy_btn, hud._icons.get_icon("gold"), act_ic_px, buy_txt, buy_txt, "Instant rush-buy for %d Gold" % rush_cost)
		buy_btn.disabled = not can_rush
		buy_btn.pressed.connect(func() -> void:
			var sy: int = hud.get_modal_scroll_y()
			hud.city_rush_buy_requested.emit(city_id, item_type, item_id)
			open_city_production_modal(city_id, return_tab, sy)
		)
	actions_r.add_child(buy_btn)

	vb.add_child(actions_r)
	card.add_child(vb)
	return card



func open_market_modal(city_id: String) -> void:
	if hud._engine == null or hud._engine.state == null or not hud._engine.state.cities.has(city_id):
		return
	var city: Dictionary = hud._engine.state.cities[city_id] as Dictionary
	var stock: Dictionary = city.get("goods", {}) as Dictionary
	hud._clear_modal("⚖ Market — %s" % str(city["name"]))
	for gid_var: Variant in hud._engine.ruleset.goods.keys():
		var gid: String = str(gid_var)
		var gdef: Dictionary = hud._engine.ruleset.get_good(gid)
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
		buy_btn.custom_minimum_size = Vector2(90, 46)
		buy_btn.pressed.connect(func() -> void:
			hud.trade_goods_requested.emit(city_id, gid, "buy", 1)
			open_market_modal(city_id)
		)
		row.add_child(buy_btn)

		var sell_btn: Button = Button.new()
		sell_btn.text = "Sell 1"
		sell_btn.custom_minimum_size = Vector2(90, 46)
		sell_btn.disabled = qty <= 0
		sell_btn.pressed.connect(func() -> void:
			hud.trade_goods_requested.emit(city_id, gid, "sell", 1)
			open_market_modal(city_id)
		)
		row.add_child(sell_btn)
		hud.modal_list.add_child(row)
	hud._configure_modal_layout(true, 680.0)
	hud.modal_backdrop.visible = true


func open_governor_picker_modal(city_id: String, return_tab: String = "all", return_scroll_y: int = -1) -> void:
	## Zero-scrollbar City Governor Personality Picker (unlocked pre-mid-game via Writing).
	if hud._engine == null or hud._engine.state == null or not hud._engine.state.cities.has(city_id):
		return
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var city: Dictionary = st.cities[city_id] as Dictionary
	var sc: float = hud._ui_scale
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var is_gov: bool = bool(city.get("governor", false))
	var cur_pid: String = str(city.get("governor_personality", ""))

	var back_cb: Callable = func() -> void:
		open_city_production_modal(city_id, return_tab, return_scroll_y)
	hud._clear_modal("🤖 Appoint Governor — %s" % str(city["name"]), back_cb)

	var intro: Label = Label.new()
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 11, 19))
	intro.add_theme_color_override("font_color", Color(0.92, 0.87, 0.76))
	intro.text = "Choose a Governor Personality for %s. Governors automatically queue buildings & projects matching their specialty whenever the city finishes production (never blocks End Turn)." % str(city["name"])
	hud.modal_list.add_child(intro)

	var grid: GridContainer = GridContainer.new()
	grid.name = "GovernorPersonalityGrid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)

	for gdef: Dictionary in r.get_all_governors():
		var pid: String = str(gdef.get("id", ""))
		var g_ic: String = str(gdef.get("icon", "🤖"))
		var g_nm: String = str(gdef.get("name", pid.capitalize()))
		var g_sub: String = str(gdef.get("title", gdef.get("subtitle", "")))
		var g_desc: String = str(gdef.get("description", ""))
		var g_col: Color = Color.from_string(str(gdef.get("color", "#38bdf8")), accent)
		var is_cur: bool = is_gov and (cur_pid == pid)

		var gb: Button = Button.new()
		gb.name = "GovernorPickBtn_" + pid
		gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gb.custom_minimum_size = Vector2(roundf(300.0 * sc), roundf(88.0 * sc))
		gb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		gb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gb.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 11, 19))
		var cur_tag: String = "  [ACTIVE]" if is_cur else ""
		var gov_ic_px: int = clampi(int(roundf(28.0 * sc)), 22, 38)
		hud._icons.apply_auto_button_icon(gb, "%s %s%s\n%s — %s" % [g_ic, g_nm, cur_tag, g_sub, g_desc], gov_ic_px)
		if is_cur:
			UITheme.style_primary_button(gb, g_col)
		else:
			var gsb: StyleBoxFlat = StyleBoxFlat.new()
			gsb.bg_color = Color(0.15, 0.10, 0.065, 0.94)
			gsb.border_color = Color(g_col.r, g_col.g, g_col.b, 0.78)
			gsb.set_border_width_all(0)
			gsb.border_width_left = 4
			gsb.border_width_bottom = 1
			gsb.set_corner_radius_all(6)
			gsb.set_content_margin_all(8)
			var gsb_hi: StyleBoxFlat = gsb.duplicate() as StyleBoxFlat
			gsb_hi.bg_color = gsb.bg_color.lightened(0.09)
			gsb_hi.border_color = g_col
			gb.add_theme_stylebox_override("normal", gsb)
			gb.add_theme_stylebox_override("hover", gsb_hi)
			gb.add_theme_stylebox_override("pressed", gsb_hi)
			gb.add_theme_stylebox_override("focus", gsb_hi)
		gb.pressed.connect(func() -> void:
			hud.city_governor_toggled.emit(city_id, true, pid)
			open_city_production_modal(city_id, return_tab, return_scroll_y)
		)
		grid.add_child(gb)
	hud.modal_list.add_child(grid)

	var foot: HBoxContainer = HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	if is_gov:
		var off_btn: Button = Button.new()
		off_btn.name = "GovernorDisableBtn"
		off_btn.text = "⏹ Turn Off Governor (Manual Control)"
		off_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		off_btn.custom_minimum_size = Vector2(0, roundf(42.0 * sc))
		UITheme.style_primary_button(off_btn, Color(0.84, 0.32, 0.24))
		off_btn.pressed.connect(func() -> void:
			hud.city_governor_toggled.emit(city_id, false, "")
			open_city_production_modal(city_id, return_tab, return_scroll_y)
		)
		foot.add_child(off_btn)
	var ret_btn: Button = Button.new()
	ret_btn.text = "← Back to City"
	ret_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ret_btn.custom_minimum_size = Vector2(0, roundf(42.0 * sc))
	ret_btn.pressed.connect(back_cb)
	foot.add_child(ret_btn)
	hud.modal_list.add_child(foot)

	hud._configure_modal_layout(true, 760.0)
	hud.modal_backdrop.visible = true

