extends Control
## Android-first Mods Manager screen with zero-permission SAF FileDialog ZIP import
## and 1-tap Total Conversion switching.

@onready var mod_list_box: VBoxContainer = %ModListBox
@onready var status_label: Label = %StatusLabel
@onready var summary_label: Label = %SummaryLabel
@onready var validate_button: Button = %ValidateButton
@onready var import_button: Button = %ImportButton
@onready var export_sample_button: Button = %ExportSampleButton
@onready var back_button: Button = %BackButton
@onready var diag_backdrop: ColorRect = %DiagBackdrop
@onready var diag_title: Label = %DiagTitle
@onready var diag_close: Button = %DiagClose
@onready var diag_list: VBoxContainer = %DiagList

var _file_dialog: FileDialog
var _create_civ_button: Button
var _civ_color_id: String = "royal_gold"
var _civ_personality_id: String = "statesman"
var _civ_trait_id: String = "maritime_guilds"
var _civ_name_val: String = "Solaris Dominion"
var _civ_leader_val: String = "Archon Aurelius"
var _civ_title_val: String = "Keeper of the Dawn"
var _civ_capital_val: String = "Solis Prime"


func _ready() -> void:
	var accent: Color = AppState.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var hud_col: Color = UITheme.resolve_hud_primary_color(
		str(AppState.get_setting("hud_color_preset", "walnut")),
		str(AppState.get_setting("hud_custom_color", "#382315")),
		Color(0.22, 0.137, 0.082)
	)
	var sc: float = AppState.get_ui_scale()
	theme = UITheme.create_theme(accent, sc, hud_col, AppState.ruleset)

	# Unify ModsScreen to warm smoked-walnut Cartographer palette
	var bg_rect: ColorRect = get_node_or_null("Background") as ColorRect
	if bg_rect != null:
		bg_rect.color = Color(0.11, 0.072, 0.042, 1.0)
	var title_n: Label = get_node_or_null("Margin/RootVBox/HeaderBar/TitleLabel") as Label
	if title_n != null:
		UITheme.apply_display_font(title_n, AppState.ruleset)
		title_n.text = "MODCIV — MODS & CIV STUDIO"
	var diag_panel: PanelContainer = get_node_or_null("%DiagPanel") as PanelContainer
	if diag_panel != null:
		diag_panel.add_theme_stylebox_override("panel", UITheme.make_panel_stylebox(AppState.ruleset, hud_col, sc, int(roundf(14.0 * sc))))
	UITheme.apply_display_font(diag_title, AppState.ruleset)

	# Insert "Create Custom Civ" button in HeaderBar
	var hdr_bar: HBoxContainer = get_node_or_null("Margin/RootVBox/HeaderBar") as HBoxContainer
	if hdr_bar != null:
		_create_civ_button = Button.new()
		_create_civ_button.name = "CreateCivButton"
		_create_civ_button.text = "⚒ Create Civ"
		_create_civ_button.custom_minimum_size = Vector2(roundf(144.0 * sc), roundf(48.0 * sc))
		UITheme.style_primary_button(_create_civ_button, accent)
		_create_civ_button.pressed.connect(open_custom_civ_studio_modal)
		hdr_bar.add_child(_create_civ_button)
		hdr_bar.move_child(_create_civ_button, 1)

	UITheme.style_primary_button(validate_button, Color(0.20, 0.72, 0.52))
	validate_button.pressed.connect(open_validation_report_modal)
	import_button.pressed.connect(_on_import_pressed)
	export_sample_button.pressed.connect(_on_export_sample_pressed)
	back_button.pressed.connect(_on_back_pressed)
	diag_close.pressed.connect(func() -> void: diag_backdrop.visible = false)

	_file_dialog = FileDialog.new()
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.use_native_dialog = true
	_file_dialog.title = "Import Modciv Mod (.zip / .modciv)"
	_file_dialog.filters = PackedStringArray(["*.zip, *.modciv ; Modciv Mod Archives"])
	_file_dialog.file_selected.connect(_on_zip_selected)
	add_child(_file_dialog)

	_rebuild_mod_list()


func open_custom_civ_studio_modal() -> void:
	## In-game Play-Store-safe Custom Civilization Studio — compiles a valid Extension mod into user://mods/.
	for child: Node in diag_list.get_children():
		diag_list.remove_child(child)
		child.queue_free()

	var r: Ruleset = AppState.ruleset
	var sc: float = AppState.get_ui_scale()
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	diag_list.add_theme_constant_override("separation", 6)

	var intro: Label = Label.new()
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * sc)), 11, 17))
	intro.add_theme_color_override("font_color", Color(0.92, 0.87, 0.76))
	intro.text = "Design your own playable Civilization as a ModValidator-verified data-only Extension mod inside user://mods/."
	diag_list.add_child(intro)

	# 1. Identity fields (2x2 compact grid)
	var id_card: PanelContainer = PanelContainer.new()
	id_card.add_theme_stylebox_override("panel", UITheme.make_cartographer_card_stylebox(Color(0.20, 0.135, 0.08, 0.94), Color(0.78, 0.62, 0.30, 0.80), 10, 7))
	var id_grid: GridContainer = GridContainer.new()
	id_grid.columns = 4
	id_grid.add_theme_constant_override("h_separation", 8)
	id_grid.add_theme_constant_override("v_separation", 6)

	var name_ed: LineEdit = LineEdit.new()
	name_ed.name = "CustomCivNameEdit"
	name_ed.text = _civ_name_val
	name_ed.placeholder_text = "e.g. Solaris Dominion"
	name_ed.custom_minimum_size = Vector2(0.0, roundf(30.0 * sc))
	name_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_ed.text_changed.connect(func(t: String) -> void: _civ_name_val = t)

	var leader_ed: LineEdit = LineEdit.new()
	leader_ed.name = "CustomCivLeaderEdit"
	leader_ed.text = _civ_leader_val
	leader_ed.placeholder_text = "e.g. Archon Aurelius"
	leader_ed.custom_minimum_size = Vector2(0.0, roundf(30.0 * sc))
	leader_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leader_ed.text_changed.connect(func(t: String) -> void: _civ_leader_val = t)

	var title_ed: LineEdit = LineEdit.new()
	title_ed.name = "CustomCivTitleEdit"
	title_ed.text = _civ_title_val
	title_ed.placeholder_text = "e.g. Keeper of the Dawn"
	title_ed.custom_minimum_size = Vector2(0.0, roundf(30.0 * sc))
	title_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_ed.text_changed.connect(func(t: String) -> void: _civ_title_val = t)

	var cap_ed: LineEdit = LineEdit.new()
	cap_ed.name = "CustomCivCapitalEdit"
	cap_ed.text = _civ_capital_val
	cap_ed.placeholder_text = "e.g. Solis Prime"
	cap_ed.custom_minimum_size = Vector2(0.0, roundf(30.0 * sc))
	cap_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cap_ed.text_changed.connect(func(t: String) -> void: _civ_capital_val = t)

	for pair: Array in [
		["Civilization:", name_ed],
		["Leader:", leader_ed],
		["Royal Title:", title_ed],
		["Capital:", cap_ed],
	]:
		var lbl: Label = Label.new()
		lbl.text = str(pair[0])
		lbl.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * sc)), 11, 18))
		lbl.add_theme_color_override("font_color", Color(0.95, 0.85, 0.56))
		id_grid.add_child(lbl)
		id_grid.add_child(pair[1] as Control)
	id_card.add_child(id_grid)
	diag_list.add_child(id_card)

	var chip_fs: int = clampi(int(roundf(12.5 * sc)), 11, 17)
	# 2. Banner Color Swatches (single crisp row)
	var col_hdr: Label = Label.new()
	col_hdr.text = "Heraldic Banner Color:"
	col_hdr.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * sc)), 11, 18))
	col_hdr.add_theme_color_override("font_color", Color(0.96, 0.85, 0.50))
	diag_list.add_child(col_hdr)
	var col_flow: HFlowContainer = HFlowContainer.new()
	col_flow.add_theme_constant_override("h_separation", 5)
	col_flow.add_theme_constant_override("v_separation", 4)
	for cp: Dictionary in CustomCivBuilder.COLOR_PRESETS:
		var cid: String = str(cp["id"])
		var cbtn: Button = Button.new()
		cbtn.name = "CustomCivColor_" + cid
		cbtn.text = ("● " if _civ_color_id == cid else "") + str(cp["name"])
		cbtn.add_theme_font_size_override("font_size", chip_fs)
		cbtn.custom_minimum_size = Vector2(roundf(108.0 * sc), roundf(29.0 * sc))
		var swatch_col: Color = Color.from_string(str(cp["color"]), accent)
		if _civ_color_id == cid:
			UITheme.style_primary_button(cbtn, swatch_col)
		else:
			cbtn.add_theme_color_override("font_color", swatch_col.lightened(0.24))
		var cap_cid: String = cid
		cbtn.pressed.connect(func() -> void:
			_civ_color_id = cap_cid
			open_custom_civ_studio_modal()
		)
		col_flow.add_child(cbtn)
	diag_list.add_child(col_flow)

	# 3. Sovereign Personality (single crisp row)
	var pers_hdr: Label = Label.new()
	pers_hdr.text = "Sovereign Personality & Portrait Archetype:"
	pers_hdr.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * sc)), 11, 18))
	pers_hdr.add_theme_color_override("font_color", Color(0.96, 0.85, 0.50))
	diag_list.add_child(pers_hdr)
	var pers_flow: HFlowContainer = HFlowContainer.new()
	pers_flow.add_theme_constant_override("h_separation", 5)
	pers_flow.add_theme_constant_override("v_separation", 4)
	for pp: Dictionary in CustomCivBuilder.PERSONALITY_PRESETS:
		var pid: String = str(pp["id"])
		var pbtn: Button = Button.new()
		pbtn.name = "CustomCivPers_" + pid
		pbtn.text = ("● " if _civ_personality_id == pid else "") + str(pp["title"])
		pbtn.tooltip_text = str(pp["desc"])
		pbtn.add_theme_font_size_override("font_size", chip_fs)
		pbtn.custom_minimum_size = Vector2(roundf(142.0 * sc), roundf(29.0 * sc))
		if _civ_personality_id == pid:
			UITheme.style_primary_button(pbtn, accent)
		var cap_pid: String = pid
		pbtn.pressed.connect(func() -> void:
			_civ_personality_id = cap_pid
			open_custom_civ_studio_modal()
		)
		pers_flow.add_child(pbtn)
	diag_list.add_child(pers_flow)

	# 4. Trait Bundle + Live Preview
	var tr_hdr: Label = Label.new()
	tr_hdr.text = "Empire Doctrine (Pros, Cons & Abilities DSL):"
	tr_hdr.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * sc)), 11, 18))
	tr_hdr.add_theme_color_override("font_color", Color(0.96, 0.85, 0.50))
	diag_list.add_child(tr_hdr)
	var tr_flow: HFlowContainer = HFlowContainer.new()
	tr_flow.add_theme_constant_override("h_separation", 5)
	tr_flow.add_theme_constant_override("v_separation", 4)
	var sel_trait: Dictionary = CustomCivBuilder.TRAIT_PRESETS[0]
	for tp: Dictionary in CustomCivBuilder.TRAIT_PRESETS:
		var tid: String = str(tp["id"])
		if tid == _civ_trait_id:
			sel_trait = tp
		var tbtn: Button = Button.new()
		tbtn.name = "CustomCivTrait_" + tid
		tbtn.text = ("● " if _civ_trait_id == tid else "") + str(tp["name"])
		tbtn.add_theme_font_size_override("font_size", chip_fs)
		tbtn.custom_minimum_size = Vector2(roundf(126.0 * sc), roundf(29.0 * sc))
		if _civ_trait_id == tid:
			UITheme.style_primary_button(tbtn, accent)
		var cap_tid: String = tid
		tbtn.pressed.connect(func() -> void:
			_civ_trait_id = cap_tid
			open_custom_civ_studio_modal()
		)
		tr_flow.add_child(tbtn)
	diag_list.add_child(tr_flow)

	var prev_card: PanelContainer = PanelContainer.new()
	prev_card.name = "CustomCivTraitPreview"
	prev_card.add_theme_stylebox_override("panel", UITheme.make_e4_parchment_stylebox(false, Color(0.99, 0.97, 0.93, 0.99), roundf(18.0 * sc), roundf(10.0 * sc), r))
	var prev_lbl: Label = Label.new()
	prev_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prev_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * sc)), 11, 17))
	prev_lbl.add_theme_color_override("font_color", Color(0.16, 0.10, 0.05))
	var pros_s: String = "  •  ".join(PackedStringArray(sel_trait.get("pros", [])))
	var cons_s: String = "  •  ".join(PackedStringArray(sel_trait.get("cons", [])))
	prev_lbl.text = "%s — %s  |  Pros: %s  |  Cons: %s" % [str(sel_trait["name"]), str(sel_trait["tagline"]), pros_s, cons_s]
	prev_card.add_child(prev_lbl)
	diag_list.add_child(prev_card)

	var err_lbl: Label = Label.new()
	err_lbl.name = "CustomCivStudioFeedback"
	err_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	err_lbl.add_theme_color_override("font_color", Color(0.98, 0.56, 0.44))
	err_lbl.visible = false
	diag_list.add_child(err_lbl)

	var build_btn: Button = Button.new()
	build_btn.name = "BuildCustomCivBtn"
	build_btn.text = "⚒ Build & Enable Civilization"
	build_btn.custom_minimum_size = Vector2(0.0, roundf(38.0 * sc))
	UITheme.style_primary_button(build_btn, accent)
	build_btn.pressed.connect(func() -> void:
		var res: Dictionary = CustomCivBuilder.build_custom_civ_mod({
			"name": _civ_name_val,
			"leader": _civ_leader_val,
			"leader_title": _civ_title_val,
			"capital_name": _civ_capital_val,
			"color_id": _civ_color_id,
			"personality_id": _civ_personality_id,
			"trait_id": _civ_trait_id,
		}, AppState.ruleset)
		if bool(res.get("ok", false)):
			var new_mid: String = str(res["mod_id"])
			AppState.mod_manager.refresh_mods()
			AppState.mod_manager.set_mod_enabled(new_mid, true)
			AppState.mod_manager.save_config()
			AppState.reload_mods()
			diag_backdrop.visible = false
			_rebuild_mod_list()
			status_label.text = "Created & enabled custom civilization '%s' (mod '%s') — ready to play in New Game!" % [_civ_name_val, new_mid]
		else:
			err_lbl.text = str(res.get("error", "Could not build custom civilization."))
			err_lbl.visible = true
	)
	diag_list.add_child(build_btn)

	diag_title.text = "⚒ Custom Civilization Studio"
	diag_backdrop.visible = true


func open_validation_report_modal() -> Dictionary:
	## Runs live ModValidator checks on EVERY discovered mod directory + compiled active ruleset
	## and displays a detailed diagnostic card report in-game.
	for child: Node in diag_list.get_children():
		diag_list.remove_child(child)
		child.queue_free()

	var manifests: Array[ModManifest] = AppState.mod_manager.get_ordered_manifests()
	var total_errors: int = 0
	var total_warnings: int = 0
	var mod_results: Array[Dictionary] = []

	# 1. Compiled Active Ruleset Cross-Reference Check
	var compiled_res: Dictionary = ModValidator.validate_compiled_ruleset(AppState.ruleset)
	var c_errs: Array = compiled_res.get("errors", []) as Array
	var c_warns: Array = compiled_res.get("warnings", []) as Array
	total_errors += c_errs.size()
	total_warnings += c_warns.size()
	var r: Ruleset = AppState.ruleset
	var inv_lines: PackedStringArray = PackedStringArray([
		"Status: %s" % ("✅ PASS — Compiled cleanly with 0 errors" if c_errs.is_empty() else "❌ %d ERROR(S)" % c_errs.size()),
		"Inventory: %d Yields • %d Species • %d Nations • %d Terrains • %d Units • %d Buildings • %d Techs • %d Policies • %d Resources • %d Victories" % [
			r.yields.size(), r.species.size(), r.nations.size(), r.terrains.size(),
			r.units.size(), r.buildings.size(), r.technologies.size(), r.policies.size(),
			r.resources.size(), r.victories.size(),
		],
	])
	for e_v: Variant in c_errs:
		inv_lines.append(" ❌ " + str(e_v))
	for w_v: Variant in c_warns:
		inv_lines.append(" ⚠ " + str(w_v))
	_add_diag_card(
		"Active Compiled Ruleset",
		"\n".join(inv_lines),
		Color(0.08, 0.22, 0.16, 0.96) if c_errs.is_empty() else Color(0.26, 0.09, 0.10, 0.96),
		Color(0.28, 0.84, 0.50, 0.94) if c_errs.is_empty() else Color(0.95, 0.30, 0.30, 0.95)
	)

	# 2. Per-Mod Directory Schema, Security & Abilities DSL Validation
	for m: ModManifest in manifests:
		var vres: Dictionary = ModValidator.validate_mod_directory(m.source_dir)
		var errs: Array = vres.get("errors", []) as Array
		var warns: Array = vres.get("warnings", []) as Array
		total_errors += errs.size()
		total_warnings += warns.size()
		var ok: bool = bool(vres.get("ok", false))
		mod_results.append({
			"id": m.id,
			"name": m.name,
			"ok": ok,
			"errors": errs.size(),
			"warnings": warns.size(),
		})
		var lines: PackedStringArray = PackedStringArray([
			"ID: %s  |  Version: %s  |  Type: %s  |  %s" % [m.id, m.version, m.type, "ENABLED" if m.enabled else "Disabled"],
			"Path: %s" % m.source_dir,
		])
		if ok and warns.is_empty():
			lines.append("✅ JSON syntax, Abilities DSL & file-safety allowlist passed with 0 issues.")
		else:
			for ev: Variant in errs:
				lines.append(" ❌ ERROR: " + str(ev))
			for wv: Variant in warns:
				lines.append(" ⚠ WARN: " + str(wv))
		var badge_s: String = "✅ PASS" if ok and warns.is_empty() else ("⚠ WARN (%d)" % warns.size() if ok else "❌ FAIL (%d)" % errs.size())
		_add_diag_card(
			"%s — %s" % [m.name, badge_s],
			"\n".join(lines),
			Color(0.09, 0.16, 0.22, 0.96) if ok else Color(0.26, 0.08, 0.09, 0.96),
			Color(0.32, 0.78, 0.54, 0.92) if ok else Color(0.95, 0.30, 0.30, 0.95)
		)

	diag_title.text = "🩺 Live Mod Validator — %d Mods • %d Errors • %d Warnings" % [manifests.size(), total_errors, total_warnings]
	diag_backdrop.visible = true
	status_label.text = "Validation complete: %d mod(s) scanned — %d errors, %d warnings." % [manifests.size(), total_errors, total_warnings]
	return {
		"mods_checked": manifests.size(),
		"total_errors": total_errors,
		"total_warnings": total_warnings,
		"results": mod_results,
	}


func _add_diag_card(title_txt: String, body_txt: String, bg: Color, border: Color) -> void:
	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.make_cartographer_card_stylebox(bg, border, 12, 10))

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	var tl: Label = Label.new()
	tl.text = title_txt
	UITheme.apply_display_font(tl, AppState.ruleset)
	tl.add_theme_font_size_override("font_size", 17)
	tl.add_theme_color_override("font_color", Color(0.99, 0.96, 0.86))
	vb.add_child(tl)

	var bl: Label = Label.new()
	bl.text = body_txt
	bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bl.add_theme_font_size_override("font_size", 14)
	bl.add_theme_color_override("font_color", Color(0.92, 0.88, 0.80))
	vb.add_child(bl)

	card.add_child(vb)
	diag_list.add_child(card)


func _rebuild_mod_list() -> void:
	for child: Node in mod_list_box.get_children():
		child.queue_free()

	var manifests: Array[ModManifest] = AppState.mod_manager.get_ordered_manifests()
	var active_count: int = 0
	for m: ModManifest in manifests:
		if m.enabled:
			active_count += 1
		mod_list_box.add_child(_build_mod_card(m))

	var r: Ruleset = AppState.ruleset
	summary_label.text = "Active: %d/%d  |  Yields: %d  Species: %d  Nations: %d  Units: %d  Buildings: %d  Policies: %d  Victories: %d" % [
		active_count,
		manifests.size(),
		r.yields.size(),
		r.species.size(),
		r.nations.size(),
		r.units.size(),
		r.buildings.size(),
		r.policies.size(),
		r.victories.size(),
	]


func _build_mod_card(m: ModManifest) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	var border_active: Color = Color(0.32, 0.82, 0.90, 0.95) if m.type == "total_conversion" else Color(0.92, 0.72, 0.24, 0.92)
	card.add_theme_stylebox_override(
		"panel",
		UITheme.make_cartographer_card_stylebox(
			Color(0.22, 0.145, 0.085, 0.96) if m.enabled else Color(0.15, 0.10, 0.06, 0.86),
			border_active if m.enabled else Color(0.46, 0.36, 0.24, 0.72),
			14, 12
		)
	)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	card.add_child(hbox)

	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	hbox.add_child(info)

	var title_lbl: Label = Label.new()
	var type_tag: String = "TOTAL CONVERSION" if m.type == "total_conversion" else m.type.to_upper()
	var badge: String = "[%s]%s" % [type_tag, " (Built-in)" if m.is_builtin else " (User)"]
	title_lbl.text = "%s  v%s   %s" % [m.name, m.version, badge]
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.add_theme_color_override("font_color", Color(0.98, 0.95, 0.84))
	info.add_child(title_lbl)

	var desc_lbl: Label = Label.new()
	desc_lbl.text = "%s  —  by %s (id: %s)" % [m.description, m.author, m.id]
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 13)
	desc_lbl.add_theme_color_override("font_color", Color(0.74, 0.80, 0.88))
	info.add_child(desc_lbl)

	var controls: HBoxContainer = HBoxContainer.new()
	controls.add_theme_constant_override("separation", 8)
	controls.alignment = BoxContainer.ALIGNMENT_END
	hbox.add_child(controls)

	var up_btn: Button = Button.new()
	up_btn.text = "▲"
	up_btn.custom_minimum_size = Vector2(44, 44)
	up_btn.pressed.connect(func() -> void:
		AppState.mod_manager.move_mod_order(m.id, -1)
		_commit_and_refresh("Moved '%s' earlier in load order." % m.name)
	)
	controls.add_child(up_btn)

	var down_btn: Button = Button.new()
	down_btn.text = "▼"
	down_btn.custom_minimum_size = Vector2(44, 44)
	down_btn.pressed.connect(func() -> void:
		AppState.mod_manager.move_mod_order(m.id, 1)
		_commit_and_refresh("Moved '%s' later in load order." % m.name)
	)
	controls.add_child(down_btn)

	var toggle: CheckButton = CheckButton.new()
	toggle.button_pressed = m.enabled
	toggle.custom_minimum_size = Vector2(56, 44)
	toggle.toggled.connect(func(pressed: bool) -> void:
		AppState.mod_manager.set_mod_enabled(m.id, pressed)
		_commit_and_refresh("%s '%s'." % ["Enabled" if pressed else "Disabled", m.name])
	)
	controls.add_child(toggle)

	if not m.is_builtin:
		var del_btn: Button = Button.new()
		del_btn.text = "Delete"
		del_btn.custom_minimum_size = Vector2(76, 44)
		del_btn.pressed.connect(func() -> void:
			AppState.mod_manager.delete_user_mod(m.id)
			AppState.reload_mods()
			_rebuild_mod_list()
			status_label.text = "Removed user mod '%s'." % m.name
		)
		controls.add_child(del_btn)

	return card


func _commit_and_refresh(msg: String) -> void:
	AppState.mod_manager.save_config()
	AppState.ruleset = AppState.mod_manager.compile_active_ruleset()
	_rebuild_mod_list()
	if not AppState.mod_manager.last_errors.is_empty():
		status_label.text = "Ruleset error: " + "; ".join(PackedStringArray(AppState.mod_manager.last_errors))
	elif not AppState.mod_manager.last_warnings.is_empty():
		status_label.text = msg + " Warning: " + "; ".join(PackedStringArray(AppState.mod_manager.last_warnings))
	else:
		status_label.text = msg


func _on_import_pressed() -> void:
	_file_dialog.popup_centered_ratio(0.75)


func _on_zip_selected(path: String) -> void:
	var res: Dictionary = AppState.mod_manager.import_mod_zip(path)
	if bool(res["ok"]):
		AppState.reload_mods()
		_rebuild_mod_list()
		status_label.text = "Imported and enabled mod '%s' safely into user://mods/." % str(res["mod_id"])
	else:
		status_label.text = "Import rejected: %s" % str(res["error"])


func _on_export_sample_pressed() -> void:
	var out_zip: String = "user://sample_star_frontiers.zip"
	var res: Dictionary = ModZipImporter.pack_directory_to_zip("res://mods/example_star_frontiers", out_zip, "example_star_frontiers")
	if bool(res["ok"]):
		status_label.text = "Exported Star Frontiers TC sample ZIP to %s." % ProjectSettings.globalize_path(out_zip)
	else:
		status_label.text = "Export failed: %s" % str(res["error"])


func _on_back_pressed() -> void:
	AppState.mod_manager.save_config()
	AppState.reload_mods()
	get_tree().change_scene_to_file("res://src/ui/main_menu.tscn")
