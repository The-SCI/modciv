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


func _ready() -> void:
	var accent: Color = AppState.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var hud_col: Color = UITheme.resolve_hud_primary_color(
		str(AppState.get_setting("hud_color_preset", "walnut")),
		str(AppState.get_setting("hud_custom_color", "#382315")),
		Color(0.22, 0.137, 0.082)
	)
	theme = UITheme.create_theme(accent, AppState.get_ui_scale(), hud_col, AppState.ruleset)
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
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(12)
	card.add_theme_stylebox_override("panel", sb)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	var tl: Label = Label.new()
	tl.text = title_txt
	tl.add_theme_font_size_override("font_size", 17)
	tl.add_theme_color_override("font_color", Color(0.99, 0.96, 0.86))
	vb.add_child(tl)

	var bl: Label = Label.new()
	bl.text = body_txt
	bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bl.add_theme_font_size_override("font_size", 14)
	bl.add_theme_color_override("font_color", Color(0.86, 0.92, 0.98))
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
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.16, 0.24, 0.96) if m.enabled else Color(0.08, 0.11, 0.17, 0.85)
	var border_active: Color = Color(0.13, 0.83, 0.93, 0.95) if m.type == "total_conversion" else Color(0.92, 0.70, 0.03, 0.9)
	style.border_color = border_active if m.enabled else Color(0.24, 0.30, 0.40, 0.8)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(14)
	card.add_theme_stylebox_override("panel", style)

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
