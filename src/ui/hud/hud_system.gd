class_name HudSystem
extends RefCounted
## System menu, Save/Load, Mod Mismatch recovery, Settings mixer, and Resume Recap modals.

var hud


func _init(p_hud) -> void:
	hud = p_hud


func open_system_menu_modal() -> void:
	## Clean System & Campaign Sub-Menu behind ☰ (Tech/Policy Trees, Save/Load, Tutorial, Settings, Recap, Main Menu).
	hud._clear_modal("☰ Menu")
	var accent: Color = hud._engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)) if hud._engine != null else Color(0.95, 0.76, 0.12)
	var m_px: int = clampi(int(roundf(28.0 * hud._ui_scale)), 22, 42)
	var btn_h: float = roundf(54.0 * hud._ui_scale)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)

	var b_tt: Button = Button.new()
	IconLibrary.apply_button_icon(b_tt, hud._icons.get_icon("ic_tech"), m_px, "Tech Tree", "Tech Tree", "Open full-screen Visual Technology Tree")
	b_tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_tt.custom_minimum_size = Vector2(0, btn_h)
	b_tt.pressed.connect(func() -> void: hud.open_tech_modal("tree"))
	grid.add_child(b_tt)

	var b_pt: Button = Button.new()
	IconLibrary.apply_button_icon(b_pt, hud._icons.get_icon("ic_policies"), m_px, "Policy Tree", "Policy Tree", "Open full-screen Visual Policy Tree")
	b_pt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_pt.custom_minimum_size = Vector2(0, btn_h)
	b_pt.pressed.connect(func() -> void: hud.open_policies_modal("tree"))
	grid.add_child(b_pt)

	var save_b: Button = Button.new()
	IconLibrary.apply_button_icon(save_b, hud._icons.get_icon("btn_save"), m_px, "Save / Load", "Save / Load", "4 Manual Save Slots & 3-Turn Rolling Autosaves")
	save_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_b.custom_minimum_size = Vector2(0, btn_h)
	UITheme.style_primary_button(save_b, accent)
	save_b.pressed.connect(func() -> void: open_save_load_modal())
	grid.add_child(save_b)

	var tut_b: Button = Button.new()
	IconLibrary.apply_button_icon(tut_b, hud._icons.get_icon("btn_tutorial"), m_px, "Tutorial", "Tutorial", "Icons, stats, zoom tiers, trees, trade & victory rules")
	tut_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tut_b.custom_minimum_size = Vector2(0, btn_h)
	tut_b.pressed.connect(func() -> void: hud.open_tutorial_modal("basics", true))
	grid.add_child(tut_b)

	var set_b: Button = Button.new()
	IconLibrary.apply_button_icon(set_b, hud._icons.get_icon("ic_settings"), m_px, "Settings", "Settings", "UI Scale, Sound, 2-Tap Move, Undo & AI Turn Speed")
	set_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_b.custom_minimum_size = Vector2(0, btn_h)
	set_b.pressed.connect(func() -> void: open_settings_modal())
	grid.add_child(set_b)

	var recap_b: Button = Button.new()
	IconLibrary.apply_button_icon(recap_b, hud._icons.get_icon("ic_chronicle"), m_px, "Recap", "Recap", "Review active wars, allies, research & recent events")
	recap_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recap_b.custom_minimum_size = Vector2(0, btn_h)
	recap_b.pressed.connect(func() -> void: open_resume_recap_modal(true))
	grid.add_child(recap_b)

	var guide_b: Button = Button.new()
	IconLibrary.apply_button_icon(guide_b, hud._icons.get_icon("ic_graduate"), m_px, "Live Guide", "Live Guide", "Step-by-step interactive spotlight walkthrough on this live match")
	guide_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guide_b.custom_minimum_size = Vector2(0, btn_h)
	UITheme.style_primary_button(guide_b, Color(0.20, 0.68, 0.88))
	guide_b.pressed.connect(func() -> void:
		hud.close_modal()
		hud.guided_tutorial_requested.emit()
	)
	grid.add_child(guide_b)

	var main_b: Button = Button.new()
	IconLibrary.apply_button_icon(main_b, hud._icons.get_icon("ic_quit"), m_px, "Main Menu", "Main Menu", "Auto-save match and return to title screen")
	main_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_b.custom_minimum_size = Vector2(0, btn_h)
	main_b.pressed.connect(func() -> void:
		hud.close_modal()
		hud.menu_requested.emit()
	)
	grid.add_child(main_b)

	hud.modal_list.add_child(grid)
	hud._configure_modal_layout(true, 620.0)
	hud.modal_backdrop.visible = true



func open_save_load_modal() -> void:
	## In-match Save & Load Manager supporting 4 Manual Save Slots + 3-Turn Rolling Autosaves.
	hud._clear_modal("💾 Save / Load", func() -> void: open_system_menu_modal())
	var accent: Color = hud._engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)) if hud._engine != null else Color(0.95, 0.76, 0.12)
	var q_btn: Button = hud._add_modal_button("⚡ Quick Autosave", func() -> void:
		hud.save_requested.emit()
		open_save_load_modal()
	)
	q_btn.tooltip_text = "Save current turn immediately to latest rolling autosave"
	UITheme.style_primary_button(q_btn, accent)

	var app_state: Node = hud.get_node_or_null("/root/AppState")
	var entries: Array = app_state.call("list_save_entries") if app_state != null else []

	hud._add_modal_info("📁 MANUAL SAVE SLOTS (1–4)")
	for ev: Variant in entries:
		var e: Dictionary = ev as Dictionary
		if str(e.get("kind", "")) != "manual":
			continue
		var sid: String = str(e["id"])
		var spath: String = str(e["path"])
		var exists: bool = bool(e.get("exists", false))
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)

		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if exists:
			var mod_match: bool = bool(e.get("mod_match", true))
			var missing_m: Array = e.get("missing_mods", []) as Array
			var mods_txt: String = str(e.get("mods", ""))
			var m_suffix: String = ""
			if not missing_m.is_empty():
				m_suffix = " [⚠ Missing: %s]" % ", ".join(missing_m)
			elif not mod_match:
				m_suffix = " [⚠ Mods: %s]" % mods_txt
			elif not mods_txt.is_empty():
				m_suffix = " [%s]" % mods_txt
			lbl.text = "%s — %s • Turn %d • %d Cities%s (%s)" % [
				str(e["title"]), str(e.get("nation_name", "Empire")), int(e.get("turn", 1)),
				int(e.get("city_count", 0)), m_suffix, str(e.get("saved_at", "")),
			]
		else:
			lbl.text = "%s — Empty Slot" % str(e["title"])
		row.add_child(lbl)

		var sl_ic_px: int = clampi(int(roundf(20.0 * hud._ui_scale)), 16, 28)
		var save_s: Button = Button.new()
		hud._icons.apply_auto_button_icon(save_s, "💾 Save", sl_ic_px)
		save_s.custom_minimum_size = Vector2(96, 44)
		UITheme.style_primary_button(save_s, accent)
		var slot_title: String = str(e["title"])
		save_s.pressed.connect(func() -> void:
			hud.save_slot_requested.emit(sid, slot_title)
			open_save_load_modal()
		)
		row.add_child(save_s)

		if exists:
			var load_s: Button = Button.new()
			hud._icons.apply_auto_button_icon(load_s, "📂 Load", sl_ic_px)
			load_s.custom_minimum_size = Vector2(96, 44)
			load_s.pressed.connect(func() -> void:
				_request_load_with_mod_check(spath)
			)
			row.add_child(load_s)

			var del_s: Button = Button.new()
			IconLibrary.apply_button_icon(del_s, hud._icons.get_icon("btn_close"), sl_ic_px, "", "Del", "Delete Save")
			del_s.custom_minimum_size = Vector2(46, 44)
			del_s.pressed.connect(func() -> void:
				hud.delete_save_requested.emit(spath)
				open_save_load_modal()
			)
			row.add_child(del_s)
		hud.modal_list.add_child(row)

	hud._add_modal_info("🕒 3-TURN ROLLING AUTOSAVE HISTORY")
	var auto_found: int = 0
	for ev: Variant in entries:
		var e: Dictionary = ev as Dictionary
		if str(e.get("kind", "")) != "autosave" or not bool(e.get("exists", false)):
			continue
		auto_found += 1
		var spath: String = str(e["path"])
		var amatch: bool = bool(e.get("mod_match", true))
		var amods: String = str(e.get("mods", ""))
		var a_tag: String = (" [⚠ %s]" % amods) if (not amatch and not amods.is_empty()) else ((" [%s]" % amods) if not amods.is_empty() else "")
		var ab: Button = hud._add_modal_button("🕒 %s • %s (T%d, %d Cities)%s" % [
			str(e["title"]), str(e.get("nation_name", "Empire")), int(e.get("turn", 1)),
			int(e.get("city_count", 0)), a_tag,
		], func() -> void:
			_request_load_with_mod_check(spath)
		)
		ab.tooltip_text = "Saved %s — Tap to restore" % str(e.get("saved_at", ""))
	if auto_found == 0:
		hud._add_modal_info(" • Rolling autosaves are recorded automatically at the end of each turn.")

	hud._add_modal_button("← Back", func() -> void: open_system_menu_modal())
	hud._configure_modal_layout(true, 700.0)
	hud.modal_backdrop.visible = true



func _request_load_with_mod_check(spath: String) -> void:
	var app_state: Node = hud.get_node_or_null("/root/AppState")
	if app_state == null:
		hud.close_modal()
		hud.load_save_requested.emit(spath)
		return
	var compat: Dictionary = app_state.call("check_save_mod_compatibility", spath) as Dictionary
	var missing: Array = compat.get("missing_mods", []) as Array
	if bool(compat.get("matches", true)) and missing.is_empty():
		hud.close_modal()
		hud.load_save_requested.emit(spath)
		return
	open_save_mod_mismatch_modal(spath, compat)



func open_save_mod_mismatch_modal(spath: String, compat: Dictionary) -> void:
	hud._clear_modal("⚠ Mod Profile Mismatch", func() -> void: open_save_load_modal())
	var accent: Color = hud._engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)) if hud._engine != null else Color(0.95, 0.76, 0.12)
	var saved_ids: Array = compat.get("saved_mod_ids", []) as Array
	var cur_ids: Array = compat.get("current_mod_ids", []) as Array
	var missing: Array = compat.get("missing_mods", []) as Array
	if not missing.is_empty():
		hud._add_modal_card(
			"Missing Mod(s)",
			"Required: %s\nSaved Profile: %s\nActive Profile: %s" % [", ".join(missing), ", ".join(saved_ids), ", ".join(cur_ids)],
			Color(0.24, 0.08, 0.08, 0.96),
			Color(0.92, 0.34, 0.28, 0.96)
		)
	else:
		hud._add_modal_card(
			"Different Mod Profile",
			"Saved Profile: %s\nActive Profile: %s\nSwitch mods automatically in 1 tap so all sprites, techs, and rules match?" % [", ".join(saved_ids), ", ".join(cur_ids)],
			Color(0.22, 0.16, 0.06, 0.96),
			Color(0.96, 0.74, 0.22, 0.96)
		)
		var sw_b: Button = hud._add_modal_button("✓ Switch Mods & Load", func() -> void:
			var app_state: Node = hud.get_node_or_null("/root/AppState")
			if app_state != null:
				var sw_ids: Array[String] = []
				for mv: Variant in saved_ids:
					sw_ids.append(str(mv))
				app_state.call("apply_saved_mod_profile", sw_ids)
			hud.close_modal()
			hud.load_save_requested.emit(spath)
		)
		sw_b.name = "HudSwitchModsAndLoadBtn"
		UITheme.style_primary_button(sw_b, accent)
	hud._add_modal_button("Load With Current Mods Anyway", func() -> void:
		hud.close_modal()
		hud.load_save_requested.emit(spath)
	)
	hud._add_modal_button("← Back", func() -> void: open_save_load_modal())
	hud._configure_modal_layout(true, 620.0)
	hud.modal_backdrop.visible = true



func open_settings_modal() -> void:
	## Persisted touch, UI Scale, AI Turn Speed & gameplay quick settings accessible inside ☰ Game Menu.
	hud._clear_modal("⚙ Settings", func() -> void: open_system_menu_modal())
	var accent: Color = hud._engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)) if hud._engine != null else Color(0.95, 0.76, 0.12)

	# Global UI Scale selector (85% | 100% | 115% | 130%)
	var cur_scale: float = clampf(float(hud._get_user_setting("ui_scale", 1.0)), 0.85, 1.40)
	hud._add_modal_info("🔎 UI Scale: %d%%" % int(roundf(cur_scale * 100.0)))
	var scale_row: HFlowContainer = HFlowContainer.new()
	scale_row.add_theme_constant_override("h_separation", 8)
	scale_row.add_theme_constant_override("v_separation", 6)
	for preset: Array in [
		[0.85, "85%"],
		[1.00, "100%"],
		[1.15, "115%"],
		[1.30, "130%"],
	]:
		var sval: float = float(preset[0])
		var slbl: String = str(preset[1])
		var sb: Button = Button.new()
		sb.text = ("● " if absf(cur_scale - sval) < 0.04 else "") + slbl
		sb.custom_minimum_size = Vector2(roundf(98.0 * hud._ui_scale), roundf(44.0 * hud._ui_scale))
		if absf(cur_scale - sval) < 0.04:
			UITheme.style_primary_button(sb, accent)
		sb.pressed.connect(func() -> void:
			hud._set_user_setting("ui_scale", sval)
			hud.apply_ui_scale(sval)
			hud.setting_changed.emit("ui_scale", sval)
			open_settings_modal()
		)
		scale_row.add_child(sb)
	hud.modal_list.add_child(scale_row)

	# HUD & Menu Primary Palette customizer (recolors walnut leather washes while preserving antique gold-leaf accents!)
	var cur_col_preset: String = str(hud._get_user_setting("hud_color_preset", "walnut"))
	var cur_custom_hex: String = str(hud._get_user_setting("hud_custom_color", "#382315"))
	var r_ref: Ruleset = hud._engine.ruleset if hud._engine != null else null
	hud._add_modal_info("🎨 HUD Palette (Dark Walnut Leather & Gold-Leaf Cartouche)")
	var col_row: HFlowContainer = HFlowContainer.new()
	col_row.add_theme_constant_override("h_separation", 7)
	col_row.add_theme_constant_override("v_separation", 6)
	for p_v: Variant in UITheme.HUD_COLOR_PRESETS:
		var p: Dictionary = p_v as Dictionary
		var pid: String = str(p["id"])
		var pname: String = str(p["name"])
		var phex: String = str(p["hex"])
		var is_sel_c: bool = (cur_col_preset == pid)
		var cb: Button = Button.new()
		cb.text = ("● " if is_sel_c else "") + pname
		cb.tooltip_text = "Set HUD & Menu primary palette to %s" % pname
		cb.custom_minimum_size = Vector2(roundf(132.0 * hud._ui_scale), roundf(42.0 * hud._ui_scale))
		cb.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * hud._ui_scale)), 12, 22))
		var preview_col: Color = Color.from_string(phex, hud.get_hud_primary_color()) if not phex.is_empty() else hud.get_hud_primary_color()
		if is_sel_c:
			UITheme.style_primary_button(cb, accent)
		else:
			cb.add_theme_stylebox_override("normal", UITheme.make_button_stylebox(r_ref, preview_col, "normal", accent, hud._ui_scale))
		cb.pressed.connect(func() -> void:
			hud._set_user_setting("hud_color_preset", pid)
			hud.apply_hud_theme()
			hud.setting_changed.emit("hud_color_preset", pid)
			open_settings_modal()
		)
		col_row.add_child(cb)
	hud.modal_list.add_child(col_row)

	var hex_row: HBoxContainer = HBoxContainer.new()
	hex_row.add_theme_constant_override("separation", 8)
	var hex_edit: LineEdit = LineEdit.new()
	hex_edit.name = "CustomHudColorInput"
	hex_edit.placeholder_text = "Custom Hex (e.g. #382315)"
	hex_edit.text = cur_custom_hex
	hex_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hex_edit.custom_minimum_size = Vector2(roundf(160.0 * hud._ui_scale), roundf(42.0 * hud._ui_scale))
	hex_row.add_child(hex_edit)
	var set_ic_px: int = clampi(int(roundf(18.0 * hud._ui_scale)), 14, 24)
	var hex_apply: Button = Button.new()
	hex_apply.name = "ApplyCustomHudColorButton"
	hud._icons.apply_auto_button_icon(hex_apply, "✓ Apply Hex", set_ic_px)
	hex_apply.tooltip_text = "Apply custom #RRGGBB primary color to HUD & Menus"
	hex_apply.custom_minimum_size = Vector2(roundf(124.0 * hud._ui_scale), roundf(42.0 * hud._ui_scale))
	if cur_col_preset == "custom":
		UITheme.style_primary_button(hex_apply, accent)
	hex_apply.pressed.connect(func() -> void:
		var raw_hx: String = hex_edit.text.strip_edges()
		if not raw_hx.begins_with("#"):
			raw_hx = "#" + raw_hx
		if Color.html_is_valid(raw_hx):
			hud._set_user_setting("hud_custom_color", raw_hx)
			hud._set_user_setting("hud_color_preset", "custom")
			hud.apply_hud_theme()
			hud.setting_changed.emit("hud_custom_color", raw_hx)
			open_settings_modal()
		else:
			hud.show_toast("Enter a valid hex color like #382315")
	)
	hex_row.add_child(hex_apply)
	hud.modal_list.add_child(hex_row)

	# AI Turn Speed selector (1x Normal | 2x Fast | Instant)
	var cur_ai_spd: String = hud._get_ai_turn_speed()
	hud._add_modal_info("⏩ AI Turn Speed")
	var spd_row: HFlowContainer = HFlowContainer.new()
	spd_row.add_theme_constant_override("h_separation", 8)
	spd_row.add_theme_constant_override("v_separation", 6)
	for sp_item: Array in [
		["normal", "1× Normal", "Standard AI turn pacing with visible rival moves and combat"],
		["fast", "⚡ 2× Fast", "Double-speed AI rival turn playback"],
		["instant", "⏩ Instant", "Skip non-player AI turn delays; combat involving you always animates"],
	]:
		var sid: String = str(sp_item[0])
		var spb: Button = Button.new()
		var sp_prefix: String = "● " if cur_ai_spd == sid else ""
		var sp_raw: String = str(sp_item[1])
		var sp_ext: Dictionary = hud._icons.extract_leading_icon(sp_raw)
		var sp_ic_id: String = str(sp_ext.get("icon_id", ""))
		var sp_clean: String = str(sp_ext.get("text", sp_raw))
		if not sp_ic_id.is_empty():
			IconLibrary.apply_button_icon(spb, hud._icons.get_icon(sp_ic_id), set_ic_px, sp_prefix + sp_clean, sp_prefix + sp_raw, str(sp_item[2]))
		else:
			spb.text = sp_prefix + sp_raw
			spb.tooltip_text = str(sp_item[2])
		spb.custom_minimum_size = Vector2(roundf(126.0 * hud._ui_scale), roundf(44.0 * hud._ui_scale))
		if cur_ai_spd == sid:
			UITheme.style_primary_button(spb, accent)
		spb.pressed.connect(func() -> void:
			hud._set_user_setting("ai_turn_speed", sid)
			hud._refresh_ai_speed_pill()
			hud.setting_changed.emit("ai_turn_speed", sid)
			open_settings_modal()
		)
		spd_row.add_child(spb)
	hud.modal_list.add_child(spd_row)

	var cur_grid: String = str(hud._get_user_setting("map_grid_mode", "subtle"))
	hud._add_modal_info("🗺 Map Hex Grid")
	var grid_row: HFlowContainer = HFlowContainer.new()
	grid_row.add_theme_constant_override("h_separation", 8)
	grid_row.add_theme_constant_override("v_separation", 6)
	for g_item: Array in [
		["off", "Off", "Pure borderless painted terrain (movement outlines still appear when a unit is selected)"],
		["subtle", "Subtle", "Delicate 8% parchment cartographic hex lines"],
		["crisp", "Crisp", "Clear tactical hex outlines across all explored terrain"],
	]:
		var gid: String = str(g_item[0])
		var gb: Button = Button.new()
		gb.name = "MapGridBtn_" + gid
		gb.text = ("● " if cur_grid == gid else "") + str(g_item[1])
		gb.tooltip_text = str(g_item[2])
		gb.custom_minimum_size = Vector2(roundf(114.0 * hud._ui_scale), roundf(44.0 * hud._ui_scale))
		if cur_grid == gid:
			UITheme.style_primary_button(gb, accent)
		gb.pressed.connect(func() -> void:
			hud._set_user_setting("map_grid_mode", gid)
			hud.setting_changed.emit("map_grid_mode", gid)
			open_settings_modal()
		)
		grid_row.add_child(gb)
	hud.modal_list.add_child(grid_row)

	hud._add_modal_info("🔊 Audio Mixer (Master • Orchestral Music • City Founded Bell)")
	for a_row_def: Array in [
		["master_volume", "ic_settings", "Master", 0.85, "Overall audio loudness"],
		["music_volume", "culture", "Music", 0.65, "Grand Imperial Orchestra music (Main Menu & Eras)"],
		["sfx_volume", "ic_city", "City Bell", 0.85, "Bronze settlement bell & war drum when founding a city"],
	]:
		var akey: String = str(a_row_def[0])
		var aic_id: String = str(a_row_def[1])
		var albl_txt: String = str(a_row_def[2])
		var adef: float = float(a_row_def[3])
		var atip: String = str(a_row_def[4])
		var cur_v: float = clampf(float(hud._get_user_setting(akey, adef)), 0.0, 1.0)
		if akey == "sfx_volume" and not bool(hud._get_user_setting("sfx_enabled", true)):
			cur_v = 0.0
		var arow: HBoxContainer = HBoxContainer.new()
		arow.add_theme_constant_override("separation", 8)
		var albl_box: HBoxContainer = HBoxContainer.new()
		albl_box.add_theme_constant_override("separation", 6)
		albl_box.custom_minimum_size = Vector2(roundf(132.0 * hud._ui_scale), 0)
		var atex: Texture2D = hud._icons.get_icon(aic_id)
		if atex != null:
			albl_box.add_child(IconLibrary.make_icon_rect(atex, set_ic_px))
		var albl: Label = Label.new()
		albl.text = albl_txt
		albl.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
		albl_box.add_child(albl)
		arow.add_child(albl_box)
		var slider: HSlider = HSlider.new()
		slider.name = "AudioSlider_" + akey
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = 5.0
		slider.value = roundf(cur_v * 100.0)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size = Vector2(roundf(180.0 * hud._ui_scale), roundf(34.0 * hud._ui_scale))
		slider.tooltip_text = atip
		arow.add_child(slider)
		var pct_lbl: Label = Label.new()
		pct_lbl.text = "%d%%" % int(roundf(cur_v * 100.0))
		pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pct_lbl.custom_minimum_size = Vector2(roundf(54.0 * hud._ui_scale), 0)
		pct_lbl.add_theme_color_override("font_color", accent if cur_v > 0.001 else Color(0.58, 0.64, 0.74))
		arow.add_child(pct_lbl)
		slider.value_changed.connect(func(v: float) -> void:
			var nv: float = clampf(v / 100.0, 0.0, 1.0)
			pct_lbl.text = "%d%%" % int(roundf(v))
			pct_lbl.add_theme_color_override("font_color", accent if nv > 0.001 else Color(0.58, 0.64, 0.74))
			hud._set_user_setting(akey, nv)
			hud.setting_changed.emit(akey, nv)
		)
		slider.drag_ended.connect(func(val_changed: bool) -> void:
			if val_changed and akey == "sfx_volume":
				var ad_p: Node = hud.get_node_or_null("/root/AudioDirector")
				if ad_p != null:
					ad_p.call("play_sfx", "found")
		)
		hud.modal_list.add_child(arow)

	var haptics_on: bool = bool(hud._get_user_setting("haptics_enabled", true))
	var hap_btn: Button = hud._add_modal_button(
		"📳 Haptics: %s" % ("ON" if haptics_on else "OFF"),
		func() -> void:
			var nxt: bool = not bool(hud._get_user_setting("haptics_enabled", true))
			hud._set_user_setting("haptics_enabled", nxt)
			hud.setting_changed.emit("haptics_enabled", nxt)
			open_settings_modal()
	)
	hap_btn.name = "HapticsToggleBtn"
	hap_btn.tooltip_text = "Tactile vibration feedback for taps, moves, combat impacts & empire milestones"
	if haptics_on:
		UITheme.style_primary_button(hap_btn, accent)

	var red_mot: bool = bool(hud._get_user_setting("reduce_motion", false))
	var mot_btn: Button = hud._add_modal_button(
		"✨ Reduce Motion: %s" % ("ON" if red_mot else "OFF"),
		func() -> void:
			var nxt: bool = not bool(hud._get_user_setting("reduce_motion", false))
			hud._set_user_setting("reduce_motion", nxt)
			hud.setting_changed.emit("reduce_motion", nxt)
			open_settings_modal()
	)
	mot_btn.name = "ReduceMotionToggleBtn"
	mot_btn.tooltip_text = "Freeze ocean shimmer, campfire sparks & trade caravan animations for battery saving or motion comfort"
	if red_mot:
		UITheme.style_primary_button(mot_btn, accent)

	var two_tap: bool = bool(hud._get_user_setting("two_tap_move", true))
	var tap_btn: Button = hud._add_modal_button(
		"👆 2-Tap Move: %s" % ("ON" if two_tap else "OFF"),
		func() -> void:
			var nxt: bool = not bool(hud._get_user_setting("two_tap_move", true))
			hud._set_user_setting("two_tap_move", nxt)
			hud.setting_changed.emit("two_tap_move", nxt)
			open_settings_modal()
	)
	tap_btn.tooltip_text = "Tap once to preview path, tap again to move" if two_tap else "Units move immediately on first tap"
	if two_tap:
		UITheme.style_primary_button(tap_btn, accent)

	var strict_u: bool = bool(hud._get_user_setting("strict_undo", false))
	var undo_btn: Button = hud._add_modal_button(
		"↶ Strict Undo: %s" % ("ON" if strict_u else "OFF"),
		func() -> void:
			var nxt: bool = not bool(hud._get_user_setting("strict_undo", false))
			hud._set_user_setting("strict_undo", nxt)
			hud.setting_changed.emit("strict_undo", nxt)
			open_settings_modal()
	)
	undo_btn.tooltip_text = "Lock undo after combat or fog reveal" if strict_u else "Allow undo freely within current turn"
	if strict_u:
		UITheme.style_primary_button(undo_btn, Color(0.88, 0.36, 0.24))

	hud._add_modal_button("← Back", func() -> void: open_system_menu_modal())
	hud._configure_modal_layout(false, 760.0)
	hud.modal_backdrop.visible = true



func open_resume_recap_modal(from_system_menu: bool = false) -> void:
	if hud._engine == null or hud._engine.state == null:
		return
	var recap: Dictionary = hud._engine.get_resume_recap(hud._human_nid)
	if recap.is_empty():
		return
	var back_cb: Callable = (func() -> void: open_system_menu_modal()) if from_system_menu else Callable()
	hud._clear_modal("📖 Previously On... Turn %d (%s)" % [int(recap["turn"]), str(recap["nation_name"])], back_cb)
	hud._add_modal_info("Empire: %d Cities • %d Units • Army Stack Cap: %d" % [
		int(recap["city_count"]), int(recap["unit_count"]), int(recap["army_cap"]),
	])
	hud._add_modal_info("Research: %s" % str(recap["research"]))
	var wars: Array = recap.get("wars", []) as Array
	var allies: Array = recap.get("allies", []) as Array
	var vassals: Array = recap.get("vassals", []) as Array
	hud._add_modal_info("Active Wars: %s" % (", ".join(PackedStringArray(wars)) if not wars.is_empty() else "At Peace"))
	if not allies.is_empty():
		hud._add_modal_info("Loyal Allies: %s" % ", ".join(PackedStringArray(allies)))
	if not vassals.is_empty():
		hud._add_modal_info("Tributary Vassals: %s" % ", ".join(PackedStringArray(vassals)))
	var rec: Array = recap.get("recent_events", []) as Array
	if not rec.is_empty():
		hud._add_modal_info("Recent Events:")
		for ev_v: Variant in rec:
			var ev: Dictionary = ev_v as Dictionary
			hud._add_modal_info(" • [T%d] %s" % [int(ev.get("turn", 1)), str(ev.get("summary", ""))])
	var go_btn: Button = hud._add_modal_button("▶ Resume Campaign", func() -> void: hud.close_modal())
	UITheme.style_primary_button(go_btn, hud._engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)))
	hud._configure_modal_layout(true, 680.0)
	hud.modal_backdrop.visible = true


func open_dilemma_modal() -> void:
	## Full-screen, zero-scrollbar E4 Woodcut Chronicle & Gold-Leaf Diagonal Split Moral Dilemma /
	## Post-Turn-20 World Event / Mythic Hero Arrival screen!
	if hud._engine == null or hud._engine.state == null:
		return
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var d: Dictionary = hud._engine.get_pending_dilemma(hud._human_nid)
	if d.is_empty():
		return

	var accent: Color = r.get_theme_color("accent", Color(0.88, 0.72, 0.32))
	var sc: float = hud._ui_scale
	var cat: String = str(d.get("category", "Era Event"))
	var title: String = str(d.get("title", "Royal Council"))
	var flavor: String = str(d.get("flavor", ""))
	var is_hero_arr: bool = bool(d.get("is_hero_arrival", false))
	var hero_id: String = str(d.get("hero_id", ""))
	var rar_str: String = str(d.get("rarity", "mythic" if is_hero_arr else "common"))
	var scene_bg_id: String = str(d.get("scene_bg", "bg_battlefield_dawn" if is_hero_arr else "bg_siege_archive"))

	var nation: Dictionary = st.nations.get(hud._human_nid, {}) as Dictionary
	var ndef: Dictionary = r.get_nation(hud._human_nid)
	var leader_name: String = str(ndef.get("leader", nation.get("leader", "Sovereign")))
	var leader_title: String = str(ndef.get("leader_title", str(ndef.get("name", "Empire"))))
	var pers_title: String = str(ndef.get("personality_title", ""))
	var pers_prefers: Array = ndef.get("personality_prefers", []) as Array
	var civ_col: Color = Color.from_string(str(ndef.get("color", nation.get("color", "#e0b34c"))), accent)

	var actor_id: String = str(d.get("actor_id", hero_id if is_hero_arr else ""))
	var actor_name: String = str(d.get("actor_name", "Royal Envoy"))
	var actor_role: String = str(d.get("actor_role", cat + " Petitioner"))
	var actor_quote: String = str(d.get("actor_quote", ""))

	var portraits: PortraitLibrary = hud.get_portrait_library()
	var left_bg: Texture2D = portraits.get_event_backdrop("bg_throne_warroom") if portraits != null else null
	var right_bg: Texture2D = portraits.get_event_backdrop(scene_bg_id) if portraits != null else null
	var leader_tex: Texture2D = portraits.get_leader_portrait(hud._human_nid) if portraits != null else null
	var actor_tex: Texture2D = portraits.get_portrait(actor_id) if (portraits != null and not actor_id.is_empty()) else null
	if actor_tex == null and is_hero_arr and hud._structure_sprites != null:
		actor_tex = hud._structure_sprites.get_hero_texture(hero_id)

	var rar_col: Color = accent
	var rar_banner: String = ""
	if is_hero_arr:
		rar_col = Color(1.0, 0.84, 0.28)
		rar_banner = hud._icons.strip_emojis(str(d.get("rarity_badge_text", "MYTHIC HERO ARRIVAL  •  TURN %d" % st.turn)))
	else:
		match rar_str:
			"mythic":
				rar_col = Color(1.0, 0.80, 0.22)
				rar_banner = "MYTHIC CHRONICLE  •  %s  •  TURN %d" % [cat.to_upper(), st.turn]
			"rare":
				rar_col = Color(0.84, 0.56, 1.0)
				rar_banner = "RARE DILEMMA  •  %s  •  TURN %d" % [cat.to_upper(), st.turn]
			"uncommon":
				rar_col = Color(0.42, 0.82, 0.96)
				rar_banner = "UNCOMMON DILEMMA  •  %s  •  TURN %d" % [cat.to_upper(), st.turn]
			_:
				rar_col = Color(0.90, 0.74, 0.38)
				rar_banner = "ROYAL COUNCIL  •  %s  •  TURN %d" % [cat.to_upper(), st.turn]

	hud._clear_modal("👑 Royal Council — %s" % title)
	hud._hud_modal_layout.configure_cinematic_fullscreen_layout(true)

	var vp_sz: Vector2 = hud.get_viewport().get_visible_rect().size if hud.get_viewport() != null else Vector2(1280.0, 720.0)
	if vp_sz.x <= 100.0 or vp_sz.y <= 100.0:
		vp_sz = Vector2(1280.0, 720.0)
	var compact_h: bool = vp_sz.y < 650.0
	var footer_ratio: float = 0.43 if compact_h else 0.48

	var stage: E4DilemmaStage = E4DilemmaStage.new()
	stage.name = "DilemmaCinematicStage"
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size = vp_sz
	stage.configure_stage(
		left_bg,
		right_bg,
		leader_tex,
		actor_tex,
		civ_col,
		rar_col,
		is_hero_arr,
		is_hero_arr or rar_str == "mythic",
		footer_ratio
	)

	var sl: float = float(hud._safe_insets.get("left", 0.0))
	var st_p: float = float(hud._safe_insets.get("top", 0.0))
	var sr: float = float(hud._safe_insets.get("right", 0.0))
	var sb_p: float = float(hud._safe_insets.get("bottom", 0.0))
	var inset_h: float = roundf(maxf(64.0, vp_sz.x * 0.068))
	var inset_t: float = roundf(maxf(20.0, vp_sz.y * 0.032))
	var inset_b: float = roundf(maxf(24.0, vp_sz.y * 0.040))

	var root_margin: MarginContainer = MarginContainer.new()
	root_margin.name = "DilemmaContentMargin"
	root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", int(roundf(inset_h + sl)))
	root_margin.add_theme_constant_override("margin_right", int(roundf(inset_h + sr)))
	root_margin.add_theme_constant_override("margin_top", int(roundf(inset_t + st_p)))
	root_margin.add_theme_constant_override("margin_bottom", int(roundf(inset_b + sb_p)))
	stage.add_child(root_margin)

	var full_vb: VBoxContainer = VBoxContainer.new()
	full_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	full_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	full_vb.add_theme_constant_override("separation", 0)
	root_margin.add_child(full_vb)

	# 1. Top Borderless Dual Identity Bar over the Diagonal Woodcut Portraits (ZERO card boxes!)
	var top_bar_row: HBoxContainer = HBoxContainer.new()
	top_bar_row.name = "DilemmaAudienceRow"
	top_bar_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar_row.add_theme_constant_override("separation", 12)

	var leader_panel: PanelContainer = _make_e4_nameplate(
		"DilemmaLeaderPanel",
		leader_name,
		("%s • %s" % [leader_title, pers_title]) if not pers_title.is_empty() else leader_title,
		civ_col.lightened(0.28),
		HORIZONTAL_ALIGNMENT_LEFT,
		sc, r, hud._icons.get_icon("ic_crown")
	)
	top_bar_row.add_child(leader_panel)

	var top_sp: Control = Control.new()
	top_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar_row.add_child(top_sp)

	var actor_panel: PanelContainer = _make_e4_nameplate(
		"DilemmaActorPanel",
		actor_name,
		actor_role,
		rar_col.lightened(0.18),
		HORIZONTAL_ALIGNMENT_RIGHT,
		sc, r, hud._icons.get_icon("star") if is_hero_arr else hud._icons.get_icon("ic_dilemma")
	)
	top_bar_row.add_child(actor_panel)

	var close_btn: Button = Button.new()
	close_btn.name = "DilemmaCloseBtn"
	close_btn.text = "✕"
	close_btn.tooltip_text = "Defer Council (Inspect Map)"
	close_btn.custom_minimum_size = Vector2(roundf(40.0 * sc), roundf(36.0 * sc))
	UITheme.style_borderless_menu_strip(close_btn, rar_col)
	close_btn.pressed.connect(func() -> void: hud.close_modal())
	top_bar_row.add_child(close_btn)
	full_vb.add_child(top_bar_row)

	# Open artistic breathing space showing the feathered portraits & diagonal gold-leaf sash
	var art_spacer: Control = Control.new()
	art_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full_vb.add_child(art_spacer)

	# 2. Lower Organic Espresso Ink-Splatter Narrative & Moral Choices Deck (ZERO rectangular box!)
	var flavor_card: PanelContainer = PanelContainer.new()
	flavor_card.name = "DilemmaFlavorCard"
	flavor_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flavor_card.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	var f_vb: VBoxContainer = VBoxContainer.new()
	f_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_vb.add_theme_constant_override("separation", int(roundf((5.0 if compact_h else 7.0) * sc)))
	flavor_card.add_child(f_vb)

	var omen_lbl: Label = Label.new()
	omen_lbl.name = "DilemmaRarityLabel"
	omen_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	omen_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * sc)), 11, 18))
	omen_lbl.add_theme_color_override("font_color", rar_col.lightened(0.20))
	omen_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.015, 0.008, 0.96))
	omen_lbl.add_theme_constant_override("outline_size", 3)
	omen_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.005, 0.90))
	omen_lbl.add_theme_constant_override("shadow_offset_y", 2)
	omen_lbl.text = rar_banner
	f_vb.add_child(omen_lbl)

	var ev_title: Label = Label.new()
	ev_title.name = "DilemmaTitleLabel"
	ev_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UITheme.apply_display_font(ev_title, r)
	ev_title.add_theme_font_size_override("font_size", clampi(int(roundf((24.0 if compact_h else 28.0) * sc)), 19, 36))
	ev_title.add_theme_color_override("font_color", Color(0.99, 0.89, 0.56) if not is_hero_arr else Color(1.0, 0.94, 0.62))
	ev_title.add_theme_color_override("font_outline_color", Color(0.03, 0.015, 0.008, 0.98))
	ev_title.add_theme_constant_override("outline_size", 4)
	ev_title.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.005, 0.92))
	ev_title.add_theme_constant_override("shadow_offset_y", 2)
	ev_title.text = title.to_upper()
	f_vb.add_child(ev_title)

	var flbl: Label = Label.new()
	flbl.name = "DilemmaFlavorLabel"
	flbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flbl.add_theme_font_size_override("font_size", clampi(int(roundf((14.5 if compact_h else 16.0) * sc)), 13, 22))
	flbl.add_theme_color_override("font_color", Color(0.98, 0.94, 0.85))
	flbl.add_theme_color_override("font_outline_color", Color(0.025, 0.015, 0.008, 0.95))
	flbl.add_theme_constant_override("outline_size", 2)
	flbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.005, 0.88))
	flbl.add_theme_constant_override("shadow_offset_y", 2)
	flbl.text = flavor
	f_vb.add_child(flbl)

	if not actor_quote.is_empty():
		var qpanel: PanelContainer = PanelContainer.new()
		qpanel.name = "DilemmaPetitionQuote"
		qpanel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		qpanel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		var qlbl: Label = Label.new()
		qlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		qlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		qlbl.custom_minimum_size = Vector2(minf(maxf(320.0, vp_sz.x - (inset_h * 2.0 + sl + sr + 32.0)), 880.0), 0.0)
		qlbl.add_theme_font_size_override("font_size", clampi(int(roundf((13.5 if compact_h else 14.5) * sc)), 12, 20))
		qlbl.add_theme_color_override("font_color", Color(1.0, 0.91, 0.68))
		qlbl.add_theme_color_override("font_outline_color", Color(0.025, 0.015, 0.008, 0.96))
		qlbl.add_theme_constant_override("outline_size", 2)
		qlbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.005, 0.90))
		qlbl.add_theme_constant_override("shadow_offset_y", 2)
		qlbl.text = "“%s”  — %s" % [actor_quote, actor_name]
		qpanel.add_child(qlbl)
		f_vb.add_child(qpanel)

	# 3. Hand-Aged Deckled Paper Parchment Moral Choices Deck (zero code-generated flat boxes!)
	var treasury: int = int(nation.get("treasury", 0))
	var choices: Array = d.get("choices", []) as Array
	var is_world_ev: bool = r.world_events.has(str(d.get("id", "")))
	var deck_row: HBoxContainer = HBoxContainer.new()
	deck_row.name = "DilemmaChoicesDeck"
	deck_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deck_row.add_theme_constant_override("separation", int(roundf(14.0 * sc)))
	var p_pad_lr: float = roundf((24.0 if compact_h else 26.0) * sc)
	var p_pad_tb: float = roundf((15.0 if compact_h else 18.0) * sc)

	for i: int in range(choices.size()):
		var ch: Dictionary = choices[i] as Dictionary
		var clbl: String = str(ch.get("label", "Option %d" % (i + 1)))
		var tone: String = str(ch.get("tone", ""))
		var moral_mark: String = str(ch.get("moral_mark", "")).strip_edges()
		var raw_eff: Dictionary = ch.get("effects", {}) as Dictionary
		var eff: Dictionary = WorldSystems.compute_adaptive_event_effects(st, hud._human_nid, raw_eff) if (is_world_ev or is_hero_arr) else raw_eff
		var raw_prev: String = CommandProcessor.format_dilemma_effects_preview(r, hud._human_nid, eff)
		raw_prev = raw_prev.replace("⚒ Capital Prod", " Capital Prod").replace("🪙", " Gold").replace("🎭", " Culture").replace("🔬", " Sci").replace("🌾", " Food").replace("⚒", " Prod")
		var preview: String = hud._icons.strip_emojis(raw_prev)
		var g_delta: int = int(eff.get("gold", 0))
		var cant_afford: bool = (not is_world_ev and not is_hero_arr) and (g_delta < 0 and treasury < -g_delta)
		var fits_ruler: bool = (not tone.is_empty() and pers_prefers.has(tone))
		var use_gold_parch: bool = (fits_ruler or is_hero_arr) and not cant_afford

		var btn: Button = Button.new()
		btn.name = "DilemmaChoiceBtn_%d" % i
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, roundf((108.0 if compact_h else 132.0) * sc))
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_size_override("font_size", clampi(int(roundf((13.5 if compact_h else 14.5) * sc)), 12, 20))
		var afford_suf: String = "  [Need %d Gold]" % (-g_delta) if cant_afford else ""
		var meta_line: String = ""
		if not moral_mark.is_empty():
			meta_line = moral_mark.to_upper()
		if fits_ruler and not pers_title.is_empty() and not cant_afford:
			meta_line += ("  •  Fits " + pers_title) if not meta_line.is_empty() else ("Fits " + pers_title)
		btn.text = "%d. %s%s\n%s%s" % [
			i + 1, clbl, afford_suf,
			(meta_line + "\n") if not meta_line.is_empty() else "",
			preview
		]
		btn.disabled = cant_afford
		UITheme.style_parchment_choice_button(btn, use_gold_parch, cant_afford, r, true, p_pad_lr, p_pad_tb)

		# Multi-ink calligraphy layout layered neatly inside the paper parchment sheet
		var mc: MarginContainer = MarginContainer.new()
		mc.name = "ParchmentChoiceBody"
		mc.set_anchors_preset(Control.PRESET_FULL_RECT)
		mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mc.add_theme_constant_override("margin_left", int(p_pad_lr))
		mc.add_theme_constant_override("margin_right", int(p_pad_lr))
		mc.add_theme_constant_override("margin_top", int(p_pad_tb))
		mc.add_theme_constant_override("margin_bottom", int(p_pad_tb))
		var cvb: VBoxContainer = VBoxContainer.new()
		cvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.alignment = BoxContainer.ALIGNMENT_CENTER
		cvb.add_theme_constant_override("separation", int(roundf(2.0 * sc)))
		mc.add_child(cvb)

		var t_lbl: Label = Label.new()
		t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UITheme.apply_display_font(t_lbl, r)
		t_lbl.add_theme_font_size_override("font_size", clampi(int(roundf((13.5 if compact_h else 14.5) * sc)), 12, 19))
		t_lbl.add_theme_color_override("font_color", Color(0.42, 0.34, 0.26) if cant_afford else Color(0.11, 0.065, 0.03))
		t_lbl.text = "%d. %s%s" % [i + 1, clbl, afford_suf]
		cvb.add_child(t_lbl)

		if not meta_line.is_empty():
			var m_lbl: Label = Label.new()
			m_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			m_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			m_lbl.add_theme_font_size_override("font_size", clampi(int(roundf((11.0 if compact_h else 11.5) * sc)), 10, 15))
			m_lbl.add_theme_color_override("font_color", Color(0.46, 0.38, 0.30) if cant_afford else _moral_mark_parchment_ink(moral_mark))
			m_lbl.text = meta_line
			cvb.add_child(m_lbl)

		if not preview.is_empty():
			var e_lbl: Label = Label.new()
			e_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			e_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			e_lbl.add_theme_font_size_override("font_size", clampi(int(roundf((12.0 if compact_h else 12.5) * sc)), 11, 17))
			e_lbl.add_theme_color_override("font_color", Color(0.46, 0.38, 0.30) if cant_afford else Color(0.26, 0.16, 0.085))
			e_lbl.text = preview
			cvb.add_child(e_lbl)

		btn.add_child(mc)
		var choice_idx: int = i
		btn.pressed.connect(func() -> void:
			hud.close_modal()
			hud.dilemma_choice_selected.emit(choice_idx)
		)
		deck_row.add_child(btn)

	f_vb.add_child(deck_row)
	full_vb.add_child(flavor_card)
	hud.modal_list.add_child(stage)
	hud.modal_backdrop.visible = true


func open_surrender_offer_modal() -> void:
	## Full-screen, zero-scrollbar E4 Diagonal-Split Royal Surrender Envoy pitting
	## your Sovereign against a broken rival ruler pleading for peace terms!
	if hud._engine == null or hud._engine.state == null:
		return
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var offer: Dictionary = st.pending_surrender_offer
	if offer.is_empty() or str(offer.get("to_nation_id", "")) != hud._human_nid:
		return

	var ai_nid: String = str(offer.get("from_nation_id", ""))
	if not st.nations.has(ai_nid):
		return
	var accent: Color = r.get_theme_color("accent", Color(0.88, 0.72, 0.32))
	var sc: float = hud._ui_scale
	var portraits: PortraitLibrary = hud.get_portrait_library()

	var my_n: Dictionary = st.nations.get(hud._human_nid, {}) as Dictionary
	var my_def: Dictionary = r.get_nation(hud._human_nid)
	var ai_n: Dictionary = st.nations.get(ai_nid, {}) as Dictionary
	var ai_def: Dictionary = r.get_nation(ai_nid)
	var ai_name: String = str(ai_n.get("name", ai_nid))
	var ai_leader: String = str(ai_def.get("leader", ai_n.get("leader", "Rival Ruler")))
	var my_col: Color = Color.from_string(str(my_def.get("color", my_n.get("color", "#e0b34c"))), accent)
	var ai_col: Color = Color.from_string(str(ai_def.get("color", ai_n.get("color", "#c9463c"))), Color(0.84, 0.32, 0.26))

	hud._clear_modal("🏳 Royal Surrender Envoy — %s" % ai_name)
	hud._hud_modal_layout.configure_cinematic_fullscreen_layout(true)

	var vp_sz: Vector2 = hud.get_viewport().get_visible_rect().size if hud.get_viewport() != null else Vector2(1280.0, 720.0)
	if vp_sz.x <= 100.0 or vp_sz.y <= 100.0:
		vp_sz = Vector2(1280.0, 720.0)
	var compact_h: bool = vp_sz.y < 650.0
	var footer_ratio: float = 0.44 if compact_h else 0.49

	var stage: E4DilemmaStage = E4DilemmaStage.new()
	stage.name = "SurrenderCinematicStage"
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size = vp_sz
	stage.configure_stage(
		portraits.get_event_backdrop("bg_throne_warroom") if portraits != null else null,
		portraits.get_event_backdrop("bg_battlefield_dawn") if portraits != null else null,
		portraits.get_leader_portrait(hud._human_nid) if portraits != null else null,
		portraits.get_leader_portrait(ai_nid) if portraits != null else null,
		my_col, ai_col, false, false, footer_ratio
	)

	var sl: float = float(hud._safe_insets.get("left", 0.0))
	var st_p: float = float(hud._safe_insets.get("top", 0.0))
	var sr: float = float(hud._safe_insets.get("right", 0.0))
	var sb_p: float = float(hud._safe_insets.get("bottom", 0.0))
	var inset_h_s: float = roundf(maxf(64.0, vp_sz.x * 0.068))
	var inset_t_s: float = roundf(maxf(20.0, vp_sz.y * 0.032))
	var inset_b_s: float = roundf(maxf(24.0, vp_sz.y * 0.040))
	var root_margin: MarginContainer = MarginContainer.new()
	root_margin.name = "SurrenderContentMargin"
	root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", int(roundf(inset_h_s + sl)))
	root_margin.add_theme_constant_override("margin_right", int(roundf(inset_h_s + sr)))
	root_margin.add_theme_constant_override("margin_top", int(roundf(inset_t_s + st_p)))
	root_margin.add_theme_constant_override("margin_bottom", int(roundf(inset_b_s + sb_p)))
	stage.add_child(root_margin)

	var full_vb: VBoxContainer = VBoxContainer.new()
	full_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	full_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	full_vb.add_theme_constant_override("separation", 0)
	root_margin.add_child(full_vb)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_row.add_child(_make_e4_nameplate(
		"SurrenderPlayerPanel",
		str(my_def.get("leader", my_n.get("leader", "Sovereign"))),
		"Victorious Crown • " + str(my_def.get("name", "Your Empire")),
		my_col.lightened(0.28), HORIZONTAL_ALIGNMENT_LEFT, sc, r, hud._icons.get_icon("ic_crown")
	))
	var sp_mid: Control = Control.new()
	sp_mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(sp_mid)
	top_row.add_child(_make_e4_nameplate(
		"SurrenderRivalPanel",
		ai_leader,
		"Broken Rival • " + ai_name,
		ai_col.lightened(0.24), HORIZONTAL_ALIGNMENT_RIGHT, sc, r, hud._icons.get_icon("ic_surrender")
	))
	var close_s: Button = Button.new()
	close_s.text = "✕"
	close_s.custom_minimum_size = Vector2(roundf(40.0 * sc), roundf(36.0 * sc))
	UITheme.style_borderless_menu_strip(close_s, accent)
	close_s.pressed.connect(func() -> void: hud.close_modal())
	top_row.add_child(close_s)
	full_vb.add_child(top_row)

	var art_sp: Control = Control.new()
	art_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full_vb.add_child(art_sp)

	var foot_vb: VBoxContainer = VBoxContainer.new()
	foot_vb.add_theme_constant_override("separation", int(roundf(6.0 * sc)))
	var h_lbl: Label = Label.new()
	h_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UITheme.apply_display_font(h_lbl, r)
	h_lbl.add_theme_font_size_override("font_size", clampi(int(roundf((24.0 if compact_h else 28.0) * sc)), 19, 34))
	h_lbl.add_theme_color_override("font_color", Color(0.99, 0.89, 0.56))
	h_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.015, 0.008, 0.98))
	h_lbl.add_theme_constant_override("outline_size", 4)
	h_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.005, 0.92))
	h_lbl.add_theme_constant_override("shadow_offset_y", 2)
	h_lbl.text = "%s PLEADS FOR PEACE" % ai_name.to_upper()
	foot_vb.add_child(h_lbl)

	var plea: Label = Label.new()
	plea.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	plea.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plea.add_theme_font_size_override("font_size", clampi(int(roundf((14.5 if compact_h else 16.0) * sc)), 13, 22))
	plea.add_theme_color_override("font_color", Color(0.98, 0.93, 0.83))
	plea.add_theme_color_override("font_outline_color", Color(0.025, 0.015, 0.008, 0.95))
	plea.add_theme_constant_override("outline_size", 2)
	plea.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.005, 0.88))
	plea.add_theme_constant_override("shadow_offset_y", 2)
	plea.text = "“Our banners are broken and our garrisons falter. Name your terms, Sovereign — spare our people from further ruin!”  — %s of %s" % [ai_leader, ai_name]
	foot_vb.add_child(plea)

	var deck: HBoxContainer = HBoxContainer.new()
	deck.name = "SurrenderChoicesDeck"
	deck.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deck.add_theme_constant_override("separation", int(roundf(12.0 * sc)))

	var gold_t: int = int(offer.get("gold_tribute", 50))
	var cede_cid: String = str(offer.get("cede_city_id", ""))
	var cede_cname: String = str(offer.get("cede_city_name", ""))
	var can_vassal: bool = bool(offer.get("offer_vassal", false))

	var opts: Array[Dictionary] = []
	if can_vassal:
		opts.append({
			"id": "vassal",
			"icon_id": "ic_crown",
			"title": "Accept Vassalage",
			"mark": "DOMINION",
			"sub": "Tributary Ally (25% tribute, counts for Domination)",
			"gilded": true,
		})
	if not cede_cid.is_empty() and not cede_cname.is_empty():
		opts.append({
			"id": "city_peace",
			"icon_id": "ic_city",
			"title": "Take %s + Peace" % cede_cname,
			"mark": "CONQUEST",
			"sub": "%s transfers immediately + 12-Turn Truce" % cede_cname,
			"gilded": false,
		})
	opts.append({
		"id": "tribute_peace",
		"icon_id": "gold",
		"title": "+%d Gold Tribute" % gold_t,
		"mark": "MERCY",
		"sub": "War reparations (%d Gold) & 12-Turn Peace Truce" % gold_t,
		"gilded": false,
	})
	opts.append({
		"id": "reject",
		"icon_id": "attack",
		"title": "Reject Terms",
		"mark": "RUTHLESS",
		"sub": "Refuse mercy and press the war to total conquest",
		"gilded": false,
	})

	var s_ic_px: int = clampi(int(roundf(24.0 * sc)), 18, 30)
	var sp_pad_lr: float = roundf((24.0 if compact_h else 26.0) * sc)
	var sp_pad_tb: float = roundf((15.0 if compact_h else 18.0) * sc)
	for opt: Dictionary in opts:
		var cid_opt: String = str(opt["id"])
		var ob: Button = Button.new()
		ob.name = "SurrenderChoiceBtn_" + cid_opt
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ob.custom_minimum_size = Vector2(0.0, roundf((108.0 if compact_h else 128.0) * sc))
		ob.alignment = HORIZONTAL_ALIGNMENT_LEFT
		ob.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ob.add_theme_font_size_override("font_size", clampi(int(roundf((13.0 if compact_h else 14.0) * sc)), 12, 19))
		var mark_s: String = str(opt.get("mark", ""))
		var full_opt_txt: String = "%s\n%s • %s" % [str(opt["title"]), mark_s, str(opt["sub"])]
		ob.text = full_opt_txt
		UITheme.style_parchment_choice_button(ob, bool(opt.get("gilded", false)), false, r, true, sp_pad_lr, sp_pad_tb)

		var omc: MarginContainer = MarginContainer.new()
		omc.name = "ParchmentSurrenderBody"
		omc.set_anchors_preset(Control.PRESET_FULL_RECT)
		omc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		omc.add_theme_constant_override("margin_left", int(sp_pad_lr))
		omc.add_theme_constant_override("margin_right", int(sp_pad_lr))
		omc.add_theme_constant_override("margin_top", int(sp_pad_tb))
		omc.add_theme_constant_override("margin_bottom", int(sp_pad_tb))
		var ohb: HBoxContainer = HBoxContainer.new()
		ohb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ohb.add_theme_constant_override("separation", int(roundf(8.0 * sc)))
		omc.add_child(ohb)

		var ic_t: Texture2D = hud._icons.get_icon(str(opt["icon_id"]))
		if ic_t != null:
			var ic_r: TextureRect = IconLibrary.make_icon_rect(ic_t, s_ic_px)
			ic_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ic_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ohb.add_child(ic_r)

		var ovb: VBoxContainer = VBoxContainer.new()
		ovb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ovb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ovb.alignment = BoxContainer.ALIGNMENT_CENTER
		ovb.add_theme_constant_override("separation", int(roundf(2.0 * sc)))
		ohb.add_child(ovb)

		var ot_l: Label = Label.new()
		ot_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ot_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UITheme.apply_display_font(ot_l, r)
		ot_l.add_theme_font_size_override("font_size", clampi(int(roundf((13.5 if compact_h else 14.5) * sc)), 12, 19))
		ot_l.add_theme_color_override("font_color", Color(0.11, 0.065, 0.03))
		ot_l.text = str(opt["title"])
		ovb.add_child(ot_l)

		if not mark_s.is_empty():
			var om_l: Label = Label.new()
			om_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			om_l.add_theme_font_size_override("font_size", clampi(int(roundf((10.5 if compact_h else 11.0) * sc)), 10, 15))
			om_l.add_theme_color_override("font_color", _moral_mark_parchment_ink(mark_s))
			om_l.text = mark_s
			ovb.add_child(om_l)

		var os_l: Label = Label.new()
		os_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		os_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		os_l.add_theme_font_size_override("font_size", clampi(int(roundf((11.5 if compact_h else 12.0) * sc)), 10, 16))
		os_l.add_theme_color_override("font_color", Color(0.26, 0.16, 0.085))
		os_l.text = str(opt["sub"])
		ovb.add_child(os_l)

		ob.add_child(omc)
		ob.pressed.connect(func() -> void:
			hud.close_modal()
			hud.surrender_offer_answered.emit(cid_opt)
		)
		deck.add_child(ob)

	foot_vb.add_child(deck)
	full_vb.add_child(foot_vb)
	hud.modal_list.add_child(stage)
	hud.modal_backdrop.visible = true


static func _moral_mark_color(mark: String, fallback: Color) -> Color:
	match mark.strip_edges().to_lower():
		"ruthless", "iron", "blood", "tyranny", "cruelty":
			return Color(0.88, 0.32, 0.26)
		"mercy", "compassion", "hope", "charity", "sanctuary":
			return Color(0.42, 0.84, 0.62)
		"sacrifice", "duty", "honor", "valor", "oath":
			return Color(0.96, 0.78, 0.30)
		"hubris", "forbidden", "ambition", "wonder", "omen":
			return Color(0.80, 0.56, 0.96)
		_:
			return fallback


static func _moral_mark_parchment_ink(mark: String) -> Color:
	## Deep antique calligraphy ink tones calibrated for crisp contrast on warm aged paper parchment.
	match mark.strip_edges().to_lower():
		"ruthless", "iron", "blood", "tyranny", "cruelty":
			return Color(0.56, 0.12, 0.09)
		"mercy", "compassion", "hope", "charity", "sanctuary":
			return Color(0.11, 0.37, 0.24)
		"sacrifice", "duty", "honor", "valor", "oath", "dominion":
			return Color(0.52, 0.31, 0.05)
		"conquest":
			return Color(0.15, 0.36, 0.28)
		"hubris", "forbidden", "ambition", "wonder", "omen":
			return Color(0.38, 0.15, 0.48)
		_:
			return Color(0.38, 0.25, 0.12)


static func _make_e4_nameplate(
	panel_name: String,
	title_txt: String,
	sub_txt: String,
	accent_col: Color,
	align_h: HorizontalAlignment,
	sc: float,
	r: Ruleset,
	icon_tex: Texture2D = null
) -> PanelContainer:
	var pc: PanelContainer = PanelContainer.new()
	pc.name = panel_name
	pc.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	var t_l: Label = Label.new()
	t_l.text = title_txt
	t_l.horizontal_alignment = align_h
	UITheme.apply_display_font(t_l, r)
	t_l.add_theme_font_size_override("font_size", clampi(int(roundf(18.0 * sc)), 14, 24))
	t_l.add_theme_color_override("font_color", Color(0.99, 0.94, 0.82))
	t_l.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.96))
	t_l.add_theme_constant_override("outline_size", 3)
	if icon_tex != null:
		var thb: HBoxContainer = HBoxContainer.new()
		thb.add_theme_constant_override("separation", 6)
		thb.alignment = BoxContainer.ALIGNMENT_END if align_h == HORIZONTAL_ALIGNMENT_RIGHT else BoxContainer.ALIGNMENT_BEGIN
		var itr: TextureRect = IconLibrary.make_icon_rect(icon_tex, clampi(int(roundf(20.0 * sc)), 16, 26))
		if align_h == HORIZONTAL_ALIGNMENT_RIGHT:
			thb.add_child(t_l)
			thb.add_child(itr)
		else:
			thb.add_child(itr)
			thb.add_child(t_l)
		vb.add_child(thb)
	else:
		vb.add_child(t_l)
	var s_l: Label = Label.new()
	s_l.text = sub_txt
	s_l.horizontal_alignment = align_h
	s_l.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * sc)), 11, 17))
	s_l.add_theme_color_override("font_color", accent_col)
	s_l.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.94))
	s_l.add_theme_constant_override("outline_size", 2)
	vb.add_child(s_l)
	pc.add_child(vb)
	return pc


func _build_dilemma_character_panel(
	panel_name: String,
	portrait_tex: Texture2D,
	char_name: String,
	char_subtitle: String,
	badge_text: String,
	quote_text: String,
	border_col: Color,
	accent_col: Color,
	emblem_fallback: String,
	nation_id_for_crest: String,
	is_ruler: bool,
	port_px: float,
	panel_w: float,
	sc: float,
	r: Ruleset
) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = panel_name
	panel.custom_minimum_size = Vector2(panel_w, 0.0)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.10, 0.17, 0.97) if is_ruler else Color(0.11, 0.09, 0.14, 0.97)
	sb.border_color = border_col
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = int(roundf(10.0 * sc))
	sb.content_margin_right = int(roundf(10.0 * sc))
	sb.content_margin_top = int(roundf(10.0 * sc))
	sb.content_margin_bottom = int(roundf(10.0 * sc))
	panel.add_theme_stylebox_override("panel", sb)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", int(roundf(6.0 * sc)))

	# Portrait Frame (156x156 hand-inked portrait or crisp crest fallback for sprite-less mods)
	var pframe: PanelContainer = PanelContainer.new()
	pframe.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var pfsb: StyleBoxFlat = StyleBoxFlat.new()
	pfsb.bg_color = accent_col.darkened(0.45)
	pfsb.border_color = border_col.lightened(0.15)
	pfsb.set_border_width_all(3)
	pfsb.set_corner_radius_all(10)
	pfsb.set_content_margin_all(3)
	pframe.add_theme_stylebox_override("panel", pfsb)

	if portrait_tex != null:
		var tr: TextureRect = TextureRect.new()
		tr.name = panel_name + "Portrait"
		tr.texture = portrait_tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.custom_minimum_size = Vector2(port_px, port_px)
		pframe.add_child(tr)
	else:
		var fb_box: CenterContainer = CenterContainer.new()
		fb_box.custom_minimum_size = Vector2(port_px, port_px)
		if not nation_id_for_crest.is_empty():
			var crest_b: PanelContainer = hud._make_civ_color_badge(border_col.to_html(false), accent_col.to_html(false), emblem_fallback, roundf(port_px * 0.68), nation_id_for_crest, false)
			fb_box.add_child(crest_b)
		else:
			var fb_lbl: Label = Label.new()
			fb_lbl.text = "📜\n" + emblem_fallback
			fb_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			fb_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(28.0 * sc)), 20, 42))
			fb_lbl.add_theme_color_override("font_color", border_col.lightened(0.25))
			fb_box.add_child(fb_lbl)
		pframe.add_child(fb_box)
	vb.add_child(pframe)

	var nm: Label = Label.new()
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UITheme.apply_display_font(nm, r)
	nm.add_theme_font_size_override("font_size", clampi(int(roundf(18.0 * sc)), 14, 26))
	nm.add_theme_color_override("font_color", Color(0.99, 0.95, 0.80) if is_ruler else Color(0.96, 0.96, 1.0))
	nm.text = char_name
	vb.add_child(nm)

	var sub: Label = Label.new()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * sc)), 11, 19))
	sub.add_theme_color_override("font_color", Color(0.78, 0.86, 0.96))
	sub.text = char_subtitle
	vb.add_child(sub)

	if not badge_text.is_empty():
		var bpill: PanelContainer = PanelContainer.new()
		bpill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var bsb: StyleBoxFlat = StyleBoxFlat.new()
		bsb.bg_color = Color(border_col.r * 0.24, border_col.g * 0.24, border_col.b * 0.24, 0.95)
		bsb.border_color = border_col.lightened(0.10)
		bsb.set_border_width_all(1)
		bsb.set_corner_radius_all(6)
		bsb.content_margin_left = 8
		bsb.content_margin_right = 8
		bsb.content_margin_top = 2
		bsb.content_margin_bottom = 2
		bpill.add_theme_stylebox_override("panel", bsb)
		var blbl: Label = Label.new()
		blbl.text = badge_text
		blbl.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * sc)), 11, 18))
		blbl.add_theme_color_override("font_color", border_col.lightened(0.35))
		bpill.add_child(blbl)
		vb.add_child(bpill)

	if not quote_text.is_empty():
		var ql: Label = Label.new()
		ql.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ql.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ql.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * sc)), 10, 17))
		ql.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94, 0.90))
		ql.text = quote_text
		vb.add_child(ql)

	panel.add_child(vb)
	return panel


