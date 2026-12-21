extends Control
## Android-first Mods Manager screen with zero-permission SAF FileDialog ZIP import
## and 1-tap Total Conversion switching.

@onready var mod_list_box: VBoxContainer = %ModListBox
@onready var status_label: Label = %StatusLabel
@onready var summary_label: Label = %SummaryLabel
@onready var import_button: Button = %ImportButton
@onready var export_sample_button: Button = %ExportSampleButton
@onready var back_button: Button = %BackButton

var _file_dialog: FileDialog


func _ready() -> void:
	theme = UITheme.create_theme(AppState.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)), AppState.get_ui_scale())
	import_button.pressed.connect(_on_import_pressed)
	export_sample_button.pressed.connect(_on_export_sample_pressed)
	back_button.pressed.connect(_on_back_pressed)

	_file_dialog = FileDialog.new()
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.use_native_dialog = true
	_file_dialog.title = "Import Modciv Mod (.zip / .modciv)"
	_file_dialog.filters = PackedStringArray(["*.zip, *.modciv ; Modciv Mod Archives"])
	_file_dialog.file_selected.connect(_on_zip_selected)
	add_child(_file_dialog)

	_rebuild_mod_list()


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
