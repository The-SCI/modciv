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
	## Full-page, zero-scrollbar Cinematic Royal Council Dilemma screen featuring your civilization's
	## unique Ruler portrait & personality facing the petitioner/advisor involved in the event.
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

	var nation: Dictionary = st.nations.get(hud._human_nid, {}) as Dictionary
	var ndef: Dictionary = r.get_nation(hud._human_nid)
	var leader_name: String = str(ndef.get("leader", nation.get("leader", "Sovereign")))
	var leader_title: String = str(ndef.get("leader_title", str(ndef.get("name", "Empire"))))
	var pers_title: String = str(ndef.get("personality_title", ""))
	var pers_quote: String = str(ndef.get("personality_quote", ""))
	var pers_prefers: Array = ndef.get("personality_prefers", []) as Array
	var civ_col: Color = Color.from_string(str(ndef.get("color", nation.get("color", "#facc15"))), accent)
	var civ_acc: Color = Color.from_string(str(ndef.get("accent_color", nation.get("accent_color", "#1e3a8a"))), Color(0.12, 0.18, 0.30))
	var civ_emb: String = str(ndef.get("emblem", nation.get("emblem", "EM")))

	var actor_id: String = str(d.get("actor_id", ""))
	var actor_name: String = str(d.get("actor_name", "Royal Envoy"))
	var actor_role: String = str(d.get("actor_role", cat + " Petitioner"))
	var actor_quote: String = str(d.get("actor_quote", ""))
	var portraits: PortraitLibrary = hud.get_portrait_library()
	var leader_tex: Texture2D = portraits.get_leader_portrait(hud._human_nid) if portraits != null else null
	var actor_tex: Texture2D = portraits.get_portrait(actor_id) if (portraits != null and not actor_id.is_empty()) else null

	hud._clear_modal("👑 Royal Council — %s" % title)
	if hud.modal_scroll != null:
		hud.modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	var vp_sz: Vector2 = hud.get_viewport().get_visible_rect().size if hud.get_viewport() != null else Vector2(1280.0, 720.0)
	var compact_h: bool = vp_sz.y < 660.0
	var port_px: float = roundf((126.0 if compact_h else 156.0) * sc)
	var side_w: float = roundf((248.0 if compact_h else 274.0) * sc)

	# Root full-page cinematic container
	var stage_vb: VBoxContainer = VBoxContainer.new()
	stage_vb.name = "DilemmaCinematicStage"
	stage_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_vb.add_theme_constant_override("separation", int(roundf(12.0 * sc)))

	# 1. Top Three-Column Royal Audience Stage: [Ruler Portrait] | [Event Chronicle & Petition] | [Petitioner Portrait]
	var audience_row: HBoxContainer = HBoxContainer.new()
	audience_row.name = "DilemmaAudienceRow"
	audience_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	audience_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	audience_row.add_theme_constant_override("separation", int(roundf(12.0 * sc)))

	# Left Column: Your King / Legend Portrait & Personality
	var leader_panel: PanelContainer = _build_dilemma_character_panel(
		"DilemmaLeaderPanel",
		leader_tex,
		leader_name,
		leader_title,
		("★ " + pers_title) if not pers_title.is_empty() else str(ndef.get("name", "Your Empire")),
		("“%s”" % pers_quote) if not pers_quote.is_empty() else str(ndef.get("tagline", "")),
		civ_col,
		civ_acc,
		civ_emb,
		hud._human_nid,
		true,
		port_px,
		side_w,
		sc,
		r
	)
	audience_row.add_child(leader_panel)

	# Center Column: Heraldic Event Chronicle & Spoken Petition Box
	var center_card: PanelContainer = PanelContainer.new()
	center_card.name = "DilemmaFlavorCard"
	center_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var csb: StyleBoxFlat = StyleBoxFlat.new()
	csb.bg_color = Color(0.08, 0.11, 0.18, 0.97)
	csb.border_color = accent.darkened(0.08)
	csb.set_border_width_all(2)
	csb.set_corner_radius_all(12)
	csb.content_margin_left = int(roundf(16.0 * sc))
	csb.content_margin_right = int(roundf(16.0 * sc))
	csb.content_margin_top = int(roundf(12.0 * sc))
	csb.content_margin_bottom = int(roundf(12.0 * sc))
	center_card.add_theme_stylebox_override("panel", csb)

	var center_vb: VBoxContainer = VBoxContainer.new()
	center_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_vb.add_theme_constant_override("separation", int(roundf(8.0 * sc)))

	var cat_pill: PanelContainer = PanelContainer.new()
	cat_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var rar_str: String = str(d.get("rarity", "common"))
	var rar_col: Color = accent
	var rar_tag: String = ""
	match rar_str:
		"mythic":
			rar_col = Color(1.0, 0.78, 0.18)
			rar_tag = "✦ MYTHIC  •  "
		"rare":
			rar_col = Color(0.76, 0.48, 1.0)
			rar_tag = "◆ RARE  •  "
		"uncommon":
			rar_col = Color(0.28, 0.76, 0.96)
			rar_tag = "◇ UNCOMMON  •  "
		_:
			rar_col = accent
			rar_tag = ""
	if rar_str == "mythic" or rar_str == "rare":
		csb.border_color = rar_col
	var cat_sb: StyleBoxFlat = StyleBoxFlat.new()
	cat_sb.bg_color = Color(rar_col.r * 0.24, rar_col.g * 0.24, rar_col.b * 0.24, 0.95)
	cat_sb.border_color = rar_col
	cat_sb.set_border_width_all(1)
	cat_sb.set_corner_radius_all(8)
	cat_sb.content_margin_left = 12
	cat_sb.content_margin_right = 12
	cat_sb.content_margin_top = 3
	cat_sb.content_margin_bottom = 3
	cat_pill.add_theme_stylebox_override("panel", cat_sb)
	var cat_lbl: Label = Label.new()
	cat_lbl.text = "%s⚖ %s COUNCIL  •  TURN %d" % [rar_tag, cat.to_upper(), st.turn]
	cat_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * sc)), 11, 19))
	cat_lbl.add_theme_color_override("font_color", rar_col.lightened(0.18))
	cat_pill.add_child(cat_lbl)
	center_vb.add_child(cat_pill)

	var ev_title: Label = Label.new()
	ev_title.name = "DilemmaTitleLabel"
	ev_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UITheme.apply_display_font(ev_title, r)
	ev_title.add_theme_font_size_override("font_size", clampi(int(roundf(23.0 * sc)), 18, 32))
	ev_title.add_theme_color_override("font_color", Color(0.99, 0.95, 0.82))
	ev_title.text = title
	center_vb.add_child(ev_title)

	var flbl: Label = Label.new()
	flbl.name = "DilemmaFlavorLabel"
	flbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flbl.add_theme_font_size_override("font_size", clampi(int(roundf(16.5 * sc)), 14, 24))
	flbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	flbl.text = flavor
	center_vb.add_child(flbl)

	# Framed Spoken Petition Box from the involved character
	if not actor_quote.is_empty():
		var qpanel: PanelContainer = PanelContainer.new()
		qpanel.name = "DilemmaPetitionQuote"
		qpanel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var qsb: StyleBoxFlat = StyleBoxFlat.new()
		qsb.bg_color = Color(0.13, 0.16, 0.25, 0.95)
		qsb.border_color = Color(0.86, 0.66, 0.28, 0.92)
		qsb.border_width_right = 4
		qsb.border_width_left = 1
		qsb.border_width_top = 1
		qsb.border_width_bottom = 1
		qsb.set_corner_radius_all(8)
		qsb.content_margin_left = int(roundf(12.0 * sc))
		qsb.content_margin_right = int(roundf(12.0 * sc))
		qsb.content_margin_top = int(roundf(8.0 * sc))
		qsb.content_margin_bottom = int(roundf(8.0 * sc))
		qpanel.add_theme_stylebox_override("panel", qsb)

		var qvb: VBoxContainer = VBoxContainer.new()
		qvb.add_theme_constant_override("separation", 3)
		var qlbl: Label = Label.new()
		qlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		qlbl.add_theme_font_size_override("font_size", clampi(int(roundf(15.5 * sc)), 13, 22))
		qlbl.add_theme_color_override("font_color", Color(0.98, 0.92, 0.76))
		qlbl.text = "“%s”" % actor_quote
		qvb.add_child(qlbl)

		var qsig: Label = Label.new()
		qsig.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		qsig.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * sc)), 11, 18))
		qsig.add_theme_color_override("font_color", Color(0.76, 0.84, 0.94))
		qsig.text = "— %s, %s" % [actor_name, actor_role]
		qvb.add_child(qsig)
		qpanel.add_child(qvb)
		center_vb.add_child(qpanel)

	var decree_prompt: Label = Label.new()
	decree_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	decree_prompt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	decree_prompt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	decree_prompt.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 11, 19))
	decree_prompt.add_theme_color_override("font_color", Color(0.72, 0.82, 0.94))
	decree_prompt.text = "Issue Your Royal Decree Below"
	center_vb.add_child(decree_prompt)

	center_card.add_child(center_vb)
	audience_row.add_child(center_card)

	# Right Column: Involved Petitioner / Advisor Portrait
	var actor_col: Color = rar_col if (rar_str == "mythic" or rar_str == "rare") else Color(0.84, 0.62, 0.26)
	var actor_acc: Color = Color(0.18, 0.14, 0.10)
	var actor_emb: String = actor_name.substr(0, 2).to_upper()
	var actor_panel: PanelContainer = _build_dilemma_character_panel(
		"DilemmaActorPanel",
		actor_tex,
		actor_name,
		actor_role,
		"📜 Event Petitioner",
		"Seeking your decree before the Royal Council.",
		actor_col,
		actor_acc,
		actor_emb,
		"",
		false,
		port_px,
		side_w,
		sc,
		r
	)
	audience_row.add_child(actor_panel)
	stage_vb.add_child(audience_row)

	# 2. Bottom Horizontal Royal Decree Decision Deck (3 equal-width tactile decree cards)
	var treasury: int = int(nation.get("treasury", 0))
	var choices: Array = d.get("choices", []) as Array
	var is_world_ev: bool = r.world_events.has(str(d.get("id", "")))
	var deck_row: HBoxContainer = HBoxContainer.new()
	deck_row.name = "DilemmaChoicesDeck"
	deck_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deck_row.add_theme_constant_override("separation", int(roundf(10.0 * sc)))

	var any_fits_ruler: bool = false
	for ch_chk_v: Variant in choices:
		var ch_chk: Dictionary = ch_chk_v as Dictionary
		var t_chk: String = str(ch_chk.get("tone", ""))
		if not t_chk.is_empty() and pers_prefers.has(t_chk):
			any_fits_ruler = true
			break

	for i: int in range(choices.size()):
		var ch: Dictionary = choices[i] as Dictionary
		var clbl: String = str(ch.get("label", "Option %d" % (i + 1)))
		var tone: String = str(ch.get("tone", ""))
		var raw_eff: Dictionary = ch.get("effects", {}) as Dictionary
		var eff: Dictionary = WorldSystems.compute_adaptive_event_effects(st, hud._human_nid, raw_eff) if is_world_ev else raw_eff
		var preview: String = CommandProcessor.format_dilemma_effects_preview(r, hud._human_nid, eff)
		var g_delta: int = int(eff.get("gold", 0))
		var cant_afford: bool = (not is_world_ev) and (g_delta < 0 and treasury < -g_delta)
		var fits_ruler: bool = (not tone.is_empty() and pers_prefers.has(tone))

		var btn: Button = Button.new()
		btn.name = "DilemmaChoiceBtn_%d" % i
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, roundf((116.0 if compact_h else 132.0) * sc))
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_size_override("font_size", clampi(int(roundf(15.5 * sc)), 13, 22))
		var afford_suf: String = "  [Need %d🪙]" % (-g_delta) if cant_afford else ""
		var trait_line: String = ("\n★ Fits %s" % pers_title) if (fits_ruler and not pers_title.is_empty() and not cant_afford) else ""
		btn.text = "%d. %s%s%s\n%s" % [i + 1, clbl, afford_suf, trait_line, preview]
		btn.disabled = cant_afford
		if not cant_afford and (fits_ruler or (not any_fits_ruler and i == 0)):
			UITheme.style_primary_button(btn, rar_col if rar_str == "mythic" else accent)
		var choice_idx: int = i
		btn.pressed.connect(func() -> void:
			hud.close_modal()
			hud.dilemma_choice_selected.emit(choice_idx)
		)
		deck_row.add_child(btn)

	stage_vb.add_child(deck_row)
	hud.modal_list.add_child(stage_vb)

	hud._configure_modal_layout(false, 1240.0)
	if hud.modal_scroll != null:
		hud.modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hud.modal_backdrop.visible = true


func open_surrender_offer_modal() -> void:
	## Full-page, zero-scrollbar Royal Council Surrender / Peace Terms screen pitting
	## your Sovereign against a defeated AI Ruler begging for terms!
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
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var sc: float = hud._ui_scale
	var portraits: PortraitLibrary = hud.get_portrait_library()

	var my_n: Dictionary = st.nations.get(hud._human_nid, {}) as Dictionary
	var my_def: Dictionary = r.get_nation(hud._human_nid)
	var ai_n: Dictionary = st.nations.get(ai_nid, {}) as Dictionary
	var ai_def: Dictionary = r.get_nation(ai_nid)
	var ai_name: String = str(ai_n.get("name", ai_nid))
	var ai_leader: String = str(ai_def.get("leader", ai_n.get("leader", "Rival Ruler")))
	var my_col: Color = Color.from_string(str(my_def.get("color", my_n.get("color", "#facc15"))), accent)
	var my_acc: Color = Color.from_string(str(my_def.get("accent_color", "#1e3a8a")), Color(0.12, 0.18, 0.30))
	var ai_col: Color = Color.from_string(str(ai_def.get("color", ai_n.get("color", "#ef4444"))), Color(0.86, 0.32, 0.28))
	var ai_acc: Color = Color.from_string(str(ai_def.get("accent_color", "#3b1111")), Color(0.24, 0.10, 0.10))

	hud._clear_modal("🏳 Royal Surrender Envoy — %s" % ai_name)
	if hud.modal_scroll != null:
		hud.modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	var vp_sz: Vector2 = hud.get_viewport().get_visible_rect().size if hud.get_viewport() != null else Vector2(1280.0, 720.0)
	var compact_h: bool = vp_sz.y < 660.0
	var port_px: float = roundf((124.0 if compact_h else 152.0) * sc)
	var side_w: float = roundf((246.0 if compact_h else 270.0) * sc)

	var stage_vb: VBoxContainer = VBoxContainer.new()
	stage_vb.name = "SurrenderCinematicStage"
	stage_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_vb.add_theme_constant_override("separation", int(roundf(12.0 * sc)))

	var row: HBoxContainer = HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", int(roundf(12.0 * sc)))

	var my_panel: PanelContainer = _build_dilemma_character_panel(
		"SurrenderPlayerPanel",
		portraits.get_leader_portrait(hud._human_nid) if portraits != null else null,
		str(my_def.get("leader", my_n.get("leader", "Sovereign"))),
		str(my_def.get("leader_title", str(my_def.get("name", "Empire")))),
		"👑 Victorious Crown",
		"Your armies stand at their gates.",
		my_col, my_acc, str(my_def.get("emblem", "EM")), hud._human_nid,
		true, port_px, side_w, sc, r
	)
	row.add_child(my_panel)

	var mid_card: PanelContainer = PanelContainer.new()
	mid_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var msb: StyleBoxFlat = StyleBoxFlat.new()
	msb.bg_color = Color(0.08, 0.11, 0.18, 0.97)
	msb.border_color = accent
	msb.set_border_width_all(2)
	msb.set_corner_radius_all(12)
	msb.set_content_margin_all(int(roundf(14.0 * sc)))
	mid_card.add_theme_stylebox_override("panel", msb)

	var mvb: VBoxContainer = VBoxContainer.new()
	mvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mvb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mvb.add_theme_constant_override("separation", int(roundf(10.0 * sc)))

	var h_lbl: Label = Label.new()
	h_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UITheme.apply_display_font(h_lbl, r)
	h_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(22.0 * sc)), 18, 30))
	h_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
	h_lbl.text = "%s Pleads for Peace!" % ai_name
	mvb.add_child(h_lbl)

	var plea: Label = Label.new()
	plea.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	plea.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plea.add_theme_font_size_override("font_size", clampi(int(roundf(16.0 * sc)), 13, 22))
	plea.add_theme_color_override("font_color", Color(0.92, 0.95, 0.99))
	plea.text = "“Our banners are broken and our garrisons falter. Name your terms, Sovereign — spare our people from further ruin!”\n\n— %s of %s" % [ai_leader, ai_name]
	mvb.add_child(plea)

	var prompt_s: Label = Label.new()
	prompt_s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	prompt_s.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	prompt_s.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 11, 18))
	prompt_s.add_theme_color_override("font_color", Color(0.76, 0.86, 0.96))
	prompt_s.text = "Choose how to end this war decisively (no tedious mop-up required):"
	mvb.add_child(prompt_s)
	mid_card.add_child(mvb)
	row.add_child(mid_card)

	var ai_panel: PanelContainer = _build_dilemma_character_panel(
		"SurrenderRivalPanel",
		portraits.get_leader_portrait(ai_nid) if portraits != null else null,
		ai_leader,
		str(ai_def.get("leader_title", ai_name)),
		"🏳 Broken Rival",
		"Offers terms before your throne.",
		ai_col, ai_acc, str(ai_def.get("emblem", "AI")), ai_nid,
		false, port_px, side_w, sc, r
	)
	row.add_child(ai_panel)
	stage_vb.add_child(row)

	var deck: HBoxContainer = HBoxContainer.new()
	deck.name = "SurrenderChoicesDeck"
	deck.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deck.add_theme_constant_override("separation", int(roundf(10.0 * sc)))

	var gold_t: int = int(offer.get("gold_tribute", 50))
	var cede_cid: String = str(offer.get("cede_city_id", ""))
	var cede_cname: String = str(offer.get("cede_city_name", ""))
	var can_vassal: bool = bool(offer.get("offer_vassal", false))

	var opts: Array[Dictionary] = []
	if can_vassal:
		opts.append({
			"id": "vassal",
			"title": "👑 Accept Vassalage",
			"sub": "%s bends the knee as your Tributary Ally (25%% tribute, counts for Domination)" % ai_name,
			"primary": true,
			"col": Color(0.95, 0.76, 0.14),
		})
	if not cede_cid.is_empty() and not cede_cname.is_empty():
		opts.append({
			"id": "city_peace",
			"title": "🏛 Take %s + Peace" % cede_cname,
			"sub": "%s transfers immediately to your empire + 12-Turn Truce" % cede_cname,
			"primary": not can_vassal,
			"col": Color(0.24, 0.78, 0.56),
		})
	opts.append({
		"id": "tribute_peace",
		"title": "🪙 +%d Gold Tribute" % gold_t,
		"sub": "Accept %d Gold war reparations & establish a 12-Turn Peace Truce" % gold_t,
		"primary": false,
		"col": Color(0.28, 0.66, 0.92),
	})
	opts.append({
		"id": "reject",
		"title": "⚔ Reject Terms",
		"sub": "Refuse mercy and press the war to total conquest",
		"primary": false,
		"col": Color(0.84, 0.28, 0.24),
	})

	for opt: Dictionary in opts:
		var cid_opt: String = str(opt["id"])
		var ob: Button = Button.new()
		ob.name = "SurrenderChoiceBtn_" + cid_opt
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ob.custom_minimum_size = Vector2(0.0, roundf((104.0 if compact_h else 120.0) * sc))
		ob.alignment = HORIZONTAL_ALIGNMENT_LEFT
		ob.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ob.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * sc)), 12, 21))
		ob.text = "%s\n%s" % [str(opt["title"]), str(opt["sub"])]
		if bool(opt.get("primary", false)):
			UITheme.style_primary_button(ob, opt["col"] as Color)
		ob.pressed.connect(func() -> void:
			hud.close_modal()
			hud.surrender_offer_answered.emit(cid_opt)
		)
		deck.add_child(ob)

	stage_vb.add_child(deck)
	hud.modal_list.add_child(stage_vb)
	hud._configure_modal_layout(false, 1240.0)
	if hud.modal_scroll != null:
		hud.modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hud.modal_backdrop.visible = true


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


