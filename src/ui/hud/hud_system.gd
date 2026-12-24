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
	IconLibrary.apply_button_icon(b_tt, hud._icons.get_icon("btn_tech"), m_px, "Tech Tree", "🌳 Tech Tree", "Open full-screen Visual Technology Tree")
	b_tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_tt.custom_minimum_size = Vector2(0, btn_h)
	b_tt.pressed.connect(func() -> void: hud.open_tech_modal("tree"))
	grid.add_child(b_tt)

	var b_pt: Button = Button.new()
	IconLibrary.apply_button_icon(b_pt, hud._icons.get_icon("btn_policies"), m_px, "Policy Tree", "📜 Policy Tree", "Open full-screen Visual Policy Tree")
	b_pt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_pt.custom_minimum_size = Vector2(0, btn_h)
	b_pt.pressed.connect(func() -> void: hud.open_policies_modal("tree"))
	grid.add_child(b_pt)

	var save_b: Button = Button.new()
	IconLibrary.apply_button_icon(save_b, hud._icons.get_icon("btn_save"), m_px, "Save / Load", "💾 Save / Load", "4 Manual Save Slots & 3-Turn Rolling Autosaves")
	save_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_b.custom_minimum_size = Vector2(0, btn_h)
	UITheme.style_primary_button(save_b, accent)
	save_b.pressed.connect(func() -> void: open_save_load_modal())
	grid.add_child(save_b)

	var tut_b: Button = Button.new()
	IconLibrary.apply_button_icon(tut_b, hud._icons.get_icon("btn_tutorial"), m_px, "Tutorial", "📖 Tutorial", "Icons, stats, zoom tiers, trees, trade & victory rules")
	tut_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tut_b.custom_minimum_size = Vector2(0, btn_h)
	tut_b.pressed.connect(func() -> void: hud.open_tutorial_modal("basics", true))
	grid.add_child(tut_b)

	var set_b: Button = Button.new()
	IconLibrary.apply_button_icon(set_b, hud._icons.get_icon("btn_menu"), m_px, "Settings", "⚙ Settings", "UI Scale, Sound, 2-Tap Move, Undo & AI Turn Speed")
	set_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_b.custom_minimum_size = Vector2(0, btn_h)
	set_b.pressed.connect(func() -> void: open_settings_modal())
	grid.add_child(set_b)

	var recap_b: Button = Button.new()
	recap_b.text = "📜 Recap"
	recap_b.tooltip_text = "Review active wars, allies, research & recent events"
	recap_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recap_b.custom_minimum_size = Vector2(0, btn_h)
	recap_b.pressed.connect(func() -> void: open_resume_recap_modal(true))
	grid.add_child(recap_b)

	var guide_b: Button = Button.new()
	guide_b.text = "🎓 Live Guide"
	guide_b.tooltip_text = "Step-by-step interactive spotlight walkthrough on this live match"
	guide_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guide_b.custom_minimum_size = Vector2(0, btn_h)
	UITheme.style_primary_button(guide_b, Color(0.20, 0.68, 0.88))
	guide_b.pressed.connect(func() -> void:
		hud.close_modal()
		hud.guided_tutorial_requested.emit()
	)
	grid.add_child(guide_b)

	var main_b: Button = Button.new()
	main_b.text = "🏠 Main Menu"
	main_b.tooltip_text = "Auto-save match and return to title screen"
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

		var save_s: Button = Button.new()
		save_s.text = "💾 Save"
		save_s.custom_minimum_size = Vector2(88, 44)
		UITheme.style_primary_button(save_s, accent)
		var slot_title: String = str(e["title"])
		save_s.pressed.connect(func() -> void:
			hud.save_slot_requested.emit(sid, slot_title)
			open_save_load_modal()
		)
		row.add_child(save_s)

		if exists:
			var load_s: Button = Button.new()
			load_s.text = "📂 Load"
			load_s.custom_minimum_size = Vector2(88, 44)
			load_s.pressed.connect(func() -> void:
				_request_load_with_mod_check(spath)
			)
			row.add_child(load_s)

			var del_s: Button = Button.new()
			del_s.text = "🗑"
			del_s.tooltip_text = "Delete Save"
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

	# HUD & Menu Primary Color customizer (recolors woven bookcloth while keeping Patinated Verdigris Bronze trim!)
	var cur_col_preset: String = str(hud._get_user_setting("hud_color_preset", "lapis"))
	var cur_custom_hex: String = str(hud._get_user_setting("hud_custom_color", "#1d3f73"))
	var r_ref: Ruleset = hud._engine.ruleset if hud._engine != null else null
	hud._add_modal_info("🎨 HUD Primary Color (Bookcloth & Verdigris Bronze)")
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
		cb.tooltip_text = "Set HUD & Menu primary color to %s" % pname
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
	hex_edit.placeholder_text = "Custom Hex (e.g. #2a4b6c)"
	hex_edit.text = cur_custom_hex
	hex_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hex_edit.custom_minimum_size = Vector2(roundf(160.0 * hud._ui_scale), roundf(42.0 * hud._ui_scale))
	hex_row.add_child(hex_edit)
	var hex_apply: Button = Button.new()
	hex_apply.name = "ApplyCustomHudColorButton"
	hex_apply.text = "✓ Apply Hex"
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
			hud.show_toast("Enter a valid hex color like #1d3f73")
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
		spb.text = ("● " if cur_ai_spd == sid else "") + str(sp_item[1])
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
		["master_volume", "🔊 Master", 0.85, "Overall audio loudness"],
		["music_volume", "🎵 Music", 0.65, "Grand Imperial Orchestra music (Main Menu & Eras)"],
		["sfx_volume", "🏰 City Bell", 0.85, "Bronze settlement bell & war drum when founding a city"],
	]:
		var akey: String = str(a_row_def[0])
		var albl_txt: String = str(a_row_def[1])
		var adef: float = float(a_row_def[2])
		var atip: String = str(a_row_def[3])
		var cur_v: float = clampf(float(hud._get_user_setting(akey, adef)), 0.0, 1.0)
		if akey == "sfx_volume" and not bool(hud._get_user_setting("sfx_enabled", true)):
			cur_v = 0.0
		var arow: HBoxContainer = HBoxContainer.new()
		arow.add_theme_constant_override("separation", 8)
		var albl: Label = Label.new()
		albl.text = albl_txt
		albl.custom_minimum_size = Vector2(roundf(128.0 * hud._ui_scale), 0)
		albl.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
		arow.add_child(albl)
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
	## Compact, zero-scrollbar Narrative Era Dilemma dialog showing flavor + exact mechanical outcome previews.
	if hud._engine == null or hud._engine.state == null:
		return
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var d: Dictionary = hud._engine.get_pending_dilemma(hud._human_nid)
	if d.is_empty():
		return
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var sc: float = hud._ui_scale
	var cat: String = str(d.get("category", "Era Event"))
	var title: String = str(d.get("title", "Royal Council"))
	var flavor: String = str(d.get("flavor", ""))

	hud._clear_modal("⚖ %s — %s" % [cat, title])

	# Concise parchment flavor card (2-3 lines max so modal stays scrollbar-free even on 1280x580!)
	var fcard: PanelContainer = PanelContainer.new()
	fcard.name = "DilemmaFlavorCard"
	var fsb: StyleBoxFlat = StyleBoxFlat.new()
	fsb.bg_color = Color(0.11, 0.14, 0.21, 0.96)
	fsb.border_color = accent.darkened(0.10)
	fsb.border_width_left = 4
	fsb.border_width_top = 1
	fsb.border_width_right = 1
	fsb.border_width_bottom = 1
	fsb.set_corner_radius_all(9)
	fsb.set_content_margin_all(int(roundf(10.0 * sc)))
	fcard.add_theme_stylebox_override("panel", fsb)

	var flbl: Label = Label.new()
	flbl.name = "DilemmaFlavorLabel"
	flbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flbl.custom_minimum_size = Vector2(roundf(580.0 * sc), 0.0)
	flbl.add_theme_font_size_override("font_size", clampi(int(roundf(16.0 * sc)), 13, 24))
	flbl.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
	flbl.text = flavor
	fcard.add_child(flbl)
	hud.modal_list.add_child(fcard)

	var nation: Dictionary = st.nations.get(hud._human_nid, {}) as Dictionary
	var treasury: int = int(nation.get("treasury", 0))
	var choices: Array = d.get("choices", []) as Array
	for i: int in range(choices.size()):
		var ch: Dictionary = choices[i] as Dictionary
		var clbl: String = str(ch.get("label", "Option %d" % (i + 1)))
		var eff: Dictionary = ch.get("effects", {}) as Dictionary
		var preview: String = CommandProcessor.format_dilemma_effects_preview(r, hud._human_nid, eff)
		var g_delta: int = int(eff.get("gold", 0))
		var cant_afford: bool = (g_delta < 0 and treasury < -g_delta)

		var btn: Button = Button.new()
		btn.name = "DilemmaChoiceBtn_%d" % i
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, roundf(58.0 * sc))
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * sc)), 12, 22))
		var afford_suf: String = "  [Need %d🪙]" % (-g_delta) if cant_afford else ""
		btn.text = "%d. %s%s\n    %s" % [i + 1, clbl, afford_suf, preview]
		btn.disabled = cant_afford
		if not cant_afford and i == 0:
			UITheme.style_primary_button(btn, accent)
		var choice_idx: int = i
		btn.pressed.connect(func() -> void:
			hud.close_modal()
			hud.dilemma_choice_selected.emit(choice_idx)
		)
		hud.modal_list.add_child(btn)

	hud._configure_modal_layout(true, 660.0)
	hud.modal_backdrop.visible = true

