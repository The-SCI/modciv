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

const ANDROID_MOD_FILTERS: PackedStringArray = [
	"*.zip,*.modciv;Modciv Mod Archives;application/zip,application/x-zip-compressed,application/x-zip,application/octet-stream",
]

var _file_dialog: FileDialog
var _create_civ_button: Button
var _civ_color_id: String = "royal_gold"
var _civ_personality_id: String = "statesman"
var _civ_trait_id: String = "maritime_guilds"
var _civ_name_val: String = "Solaris Dominion"
var _civ_leader_val: String = "Archon Aurelius"
var _civ_title_val: String = "Keeper of the Dawn"
var _civ_capital_val: String = "Solis Prime"

var _loading_backdrop: ColorRect
var _loading_title: Label
var _loading_step: Label
var _loading_bar: ProgressBar
var _loading_spinner: Control
var _loading_spin_angle: float = 0.0
var _loading_dot_timer: float = 0.0
var _loading_base_step: String = ""
var _import_busy: bool = false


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
		title_n.text = "MODS & CIV STUDIO"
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
		_create_civ_button.custom_minimum_size = Vector2(roundf(126.0 * sc), roundf(46.0 * sc))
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
	_file_dialog.filters = ANDROID_MOD_FILTERS
	_file_dialog.file_selected.connect(_on_zip_selected)
	_file_dialog.canceled.connect(func() -> void:
		status_label.text = "Mod import cancelled — no archive selected."
	)
	add_child(_file_dialog)

	_build_loading_overlay(hud_col, accent, sc)
	_rebuild_mod_list()


func _process(delta: float) -> void:
	if _loading_backdrop != null and _loading_backdrop.visible:
		_loading_spin_angle = fmod(_loading_spin_angle + delta * 3.6, TAU)
		if _loading_spinner != null:
			_loading_spinner.rotation = _loading_spin_angle
		_loading_dot_timer += delta
		if _loading_step != null and not _loading_base_step.is_empty():
			var dots_n: int = int(floorf(_loading_dot_timer * 2.5)) % 4
			_loading_step.text = _loading_base_step + ".".repeat(dots_n)


func is_loading_overlay_visible() -> bool:
	return _loading_backdrop != null and _loading_backdrop.visible


func _build_loading_overlay(hud_col: Color, accent: Color, sc: float) -> void:
	_loading_backdrop = ColorRect.new()
	_loading_backdrop.name = "ModLoadingOverlay"
	_loading_backdrop.visible = false
	_loading_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading_backdrop.color = Color(0.03, 0.02, 0.01, 0.86)
	add_child(_loading_backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_backdrop.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.name = "ModLoadingPanel"
	panel.custom_minimum_size = Vector2(clampf(roundf(480.0 * sc), 320.0, 580.0), 0.0)
	panel.add_theme_stylebox_override("panel", UITheme.make_panel_stylebox(AppState.ruleset, hud_col, sc, int(roundf(20.0 * sc))))
	center.add_child(panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vb)

	var spin_wrap: CenterContainer = CenterContainer.new()
	spin_wrap.custom_minimum_size = Vector2(0.0, roundf(58.0 * sc))
	vb.add_child(spin_wrap)

	var spin_holder: Control = Control.new()
	var s_px: float = roundf(50.0 * sc)
	spin_holder.custom_minimum_size = Vector2(s_px, s_px)
	spin_wrap.add_child(spin_holder)

	_loading_spinner = Label.new()
	_loading_spinner.name = "ModLoadingSpinner"
	(_loading_spinner as Label).text = "✦"
	(_loading_spinner as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	(_loading_spinner as Label).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	(_loading_spinner as Label).add_theme_font_size_override("font_size", clampi(int(roundf(36.0 * sc)), 26, 48))
	(_loading_spinner as Label).add_theme_color_override("font_color", accent)
	_loading_spinner.size = Vector2(s_px, s_px)
	_loading_spinner.pivot_offset = Vector2(s_px * 0.5, s_px * 0.5)
	spin_holder.add_child(_loading_spinner)

	_loading_title = Label.new()
	_loading_title.name = "ModLoadingTitle"
	_loading_title.text = "LOADING MOD"
	_loading_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UITheme.apply_display_font(_loading_title, AppState.ruleset)
	_loading_title.add_theme_font_size_override("font_size", clampi(int(roundf(22.0 * sc)), 18, 30))
	_loading_title.add_theme_color_override("font_color", Color(0.99, 0.92, 0.72))
	vb.add_child(_loading_title)

	_loading_step = Label.new()
	_loading_step.name = "ModLoadingStep"
	_loading_step.text = "Preparing archive..."
	_loading_step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_loading_step.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * sc)), 13, 20))
	_loading_step.add_theme_color_override("font_color", Color(0.92, 0.87, 0.76))
	vb.add_child(_loading_step)

	_loading_bar = ProgressBar.new()
	_loading_bar.name = "ModLoadingProgressBar"
	_loading_bar.min_value = 0.0
	_loading_bar.max_value = 100.0
	_loading_bar.value = 10.0
	_loading_bar.show_percentage = true
	_loading_bar.custom_minimum_size = Vector2(0.0, roundf(24.0 * sc))
	vb.add_child(_loading_bar)

	var hint_lbl: Label = Label.new()
	hint_lbl.text = "Validating JSON rules, custom sprites & Play-Store safety allowlist"
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * sc)), 11, 16))
	hint_lbl.add_theme_color_override("font_color", Color(0.76, 0.72, 0.62))
	vb.add_child(hint_lbl)


func _show_loading(title_txt: String, step_txt: String, pct: float) -> void:
	if _loading_backdrop == null:
		return
	_loading_title.text = title_txt
	_loading_base_step = step_txt.trim_suffix("...")
	_loading_step.text = step_txt
	_loading_bar.value = clampf(pct, 0.0, 100.0)
	_loading_dot_timer = 0.0
	_loading_backdrop.visible = true
	_loading_backdrop.move_to_front()


func _update_loading(step_txt: String, pct: float) -> void:
	if _loading_backdrop == null:
		return
	_loading_base_step = step_txt.trim_suffix("...")
	_loading_step.text = step_txt
	_loading_bar.value = clampf(pct, 0.0, 100.0)


func _hide_loading() -> void:
	if _loading_backdrop != null:
		_loading_backdrop.visible = false
	_loading_base_step = ""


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
	var dp_civ: Control = get_node_or_null("%DiagPanel") as Control
	var vp_w_civ: float = get_viewport().get_visible_rect().size.x if (is_inside_tree() and get_viewport() != null and get_viewport().get_visible_rect().size.x > 100.0) else 1280.0
	if dp_civ != null:
		UITheme.enforce_tree_text_wrapping(dp_civ, maxf(260.0, vp_w_civ - 104.0))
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
	var dp_val: Control = get_node_or_null("%DiagPanel") as Control
	var vp_w_val: float = get_viewport().get_visible_rect().size.x if (is_inside_tree() and get_viewport() != null and get_viewport().get_visible_rect().size.x > 100.0) else 1280.0
	if dp_val != null:
		UITheme.enforce_tree_text_wrapping(dp_val, maxf(260.0, vp_w_val - 104.0))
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
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UITheme.make_cartographer_card_stylebox(bg, border, 12, 10))

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 5)
	var tl: Label = Label.new()
	tl.text = title_txt
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.apply_display_font(tl, AppState.ruleset)
	tl.add_theme_font_size_override("font_size", 17)
	tl.add_theme_color_override("font_color", Color(0.99, 0.96, 0.86))
	vb.add_child(tl)

	var bl: Label = Label.new()
	bl.text = body_txt
	bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.add_theme_color_override("font_color", Color(0.98, 0.95, 0.84))
	info.add_child(title_lbl)

	var desc_lbl: Label = Label.new()
	desc_lbl.text = "%s  —  by %s (id: %s)" % [m.description, m.author, m.id]
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	if _import_busy:
		return
	_commit_and_refresh_async(msg)


func _commit_and_refresh_async(msg: String) -> void:
	_import_busy = true
	_show_loading("COMPILING MODS", "Rebuilding active ruleset", 35.0)
	if is_inside_tree():
		await get_tree().process_frame
		await get_tree().process_frame
	AppState.mod_manager.save_config()
	_update_loading("Applying mod overrides & validating", 75.0)
	if is_inside_tree():
		await get_tree().process_frame
	AppState.ruleset = AppState.mod_manager.compile_active_ruleset()
	_rebuild_mod_list()
	_hide_loading()
	_import_busy = false
	if not AppState.mod_manager.last_errors.is_empty():
		status_label.add_theme_color_override("font_color", Color(0.98, 0.48, 0.42))
		status_label.text = "Ruleset error: " + "; ".join(PackedStringArray(AppState.mod_manager.last_errors))
	elif not AppState.mod_manager.last_warnings.is_empty():
		status_label.add_theme_color_override("font_color", Color(0.98, 0.84, 0.42))
		status_label.text = msg + " Warning: " + "; ".join(PackedStringArray(AppState.mod_manager.last_warnings))
	else:
		status_label.add_theme_color_override("font_color", Color(0.52, 0.90, 0.64))
		status_label.text = msg


func _on_import_pressed() -> void:
	if _import_busy:
		return
	status_label.add_theme_color_override("font_color", Color(0.94, 0.86, 0.62))
	status_label.text = "Opening system file picker — choose a .zip or .modciv archive..."

	# On Android (Godot 4.6+ Storage Access Framework), invoke DisplayServer.file_dialog_show directly
	# with explicit ZIP MIME types so Android returns a readable content:// URI with zero storage permissions.
	if OS.get_name() == "Android" and DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var err: Error = DisplayServer.file_dialog_show(
			"Import Modciv Mod (.zip / .modciv)",
			"",
			"",
			false,
			DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
			ANDROID_MOD_FILTERS,
			_on_native_file_dialog_closed
		)
		if err == OK:
			return
		# Fallback: unfiltered SAF picker if an OEM picker rejects MIME filter combinations
		var err2: Error = DisplayServer.file_dialog_show(
			"Import Modciv Mod (.zip / .modciv)",
			"",
			"",
			false,
			DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
			PackedStringArray(),
			_on_native_file_dialog_closed
		)
		if err2 == OK:
			return

	_file_dialog.popup_centered_ratio(0.75)


func _on_native_file_dialog_closed(status: bool, selected_paths: PackedStringArray, _filter_idx: int) -> void:
	# Defer onto the next main-loop frame so Android's EGL surface & SceneTree are fully resumed after SAF returns.
	call_deferred("_handle_native_dialog_result", status, selected_paths)


func _handle_native_dialog_result(status: bool, selected_paths: PackedStringArray) -> void:
	if not status or selected_paths.is_empty():
		status_label.add_theme_color_override("font_color", Color(0.94, 0.82, 0.56))
		status_label.text = "Mod import cancelled — no archive selected."
		return
	var chosen: String = str(selected_paths[0]).strip_edges()
	if chosen.is_empty():
		status_label.add_theme_color_override("font_color", Color(0.98, 0.48, 0.42))
		status_label.text = "Import failed: empty file path returned by system picker."
		return
	import_mod_zip_async(chosen)


func _on_zip_selected(path: String) -> void:
	import_mod_zip_async(path)


func import_mod_zip_async(
	path: String,
	user_mods_dir: String = ModManager.USER_MODS_DIR,
	config_path: String = ModManager.MOD_CONFIG_PATH,
	show_result_modal: bool = true
) -> Dictionary:
	if _import_busy:
		return {"ok": false, "error": "Another mod operation is already in progress.", "mod_id": ""}
	_import_busy = true
	var display_name: String = path.get_file()
	if display_name.is_empty():
		display_name = "mod archive"

	_show_loading("IMPORTING MOD", "Step 1/4 — Reading %s" % display_name, 15.0)
	if is_inside_tree():
		await get_tree().process_frame
		await get_tree().process_frame

	_update_loading("Step 2/4 — Extracting & validating mod archive", 45.0)
	if is_inside_tree():
		await get_tree().process_frame

	var res: Dictionary = AppState.mod_manager.import_mod_zip(path, user_mods_dir, config_path)

	if bool(res.get("ok", false)):
		var mod_id: String = str(res.get("mod_id", ""))
		_update_loading("Step 3/4 — Enabling '%s' & compiling active ruleset" % mod_id, 78.0)
		if is_inside_tree():
			await get_tree().process_frame
		if user_mods_dir == ModManager.USER_MODS_DIR and config_path == ModManager.MOD_CONFIG_PATH:
			AppState.reload_mods()
		else:
			AppState.ruleset = AppState.mod_manager.compile_active_ruleset()

		_update_loading("Step 4/4 — Updating Mods Manager", 96.0)
		if is_inside_tree():
			await get_tree().process_frame
		_rebuild_mod_list()
		_hide_loading()
		_import_busy = false

		var m: ModManifest = AppState.mod_manager.discovered_mods.get(mod_id, null) as ModManifest
		var m_name: String = m.name if m != null else mod_id
		var m_ver: String = m.version if m != null else "1.0.0"
		status_label.add_theme_color_override("font_color", Color(0.52, 0.90, 0.64))
		status_label.text = "Imported and enabled '%s' v%s (%s) safely into user://mods/." % [m_name, m_ver, mod_id]

		if show_result_modal:
			var r: Ruleset = AppState.ruleset
			var body_lines: PackedStringArray = PackedStringArray([
				"Mod: %s  (v%s)" % [m_name, m_ver],
				"ID: %s  •  Status: ENABLED" % mod_id,
				"Active Ruleset: %d Units • %d Buildings • %d Improvements • %d Nations" % [
					r.units.size(), r.buildings.size(), r.improvements.size(), r.nations.size()
				],
				"",
				"Tap 'Apply & Back' and start a New Game to play with this mod!",
			])
			_show_import_result_modal(true, "✅ Mod Imported & Enabled", "\n".join(body_lines))
	else:
		_hide_loading()
		_import_busy = false
		var err_msg: String = str(res.get("error", "Unknown import error."))
		status_label.add_theme_color_override("font_color", Color(0.98, 0.48, 0.42))
		status_label.text = "Import rejected: %s" % err_msg

		if show_result_modal:
			var err_lines: PackedStringArray = PackedStringArray([
				"Archive: %s" % display_name,
				"Reason: %s" % err_msg,
				"",
				"Tip: Ensure the file is a valid .zip / .modciv containing mod.json at its root (or inside one top folder), saved in your device's Downloads folder.",
			])
			_show_import_result_modal(false, "❌ Mod Import Failed", "\n".join(err_lines))

	return res


func _show_import_result_modal(ok: bool, title_txt: String, body_txt: String) -> void:
	for child: Node in diag_list.get_children():
		diag_list.remove_child(child)
		child.queue_free()
	diag_title.text = title_txt
	_add_diag_card(
		"Import Complete" if ok else "Import Error Details",
		body_txt,
		Color(0.08, 0.22, 0.16, 0.96) if ok else Color(0.28, 0.09, 0.09, 0.96),
		Color(0.32, 0.86, 0.54, 0.94) if ok else Color(0.96, 0.34, 0.32, 0.96)
	)
	var dp: Control = get_node_or_null("%DiagPanel") as Control
	var vp_w: float = get_viewport().get_visible_rect().size.x if (is_inside_tree() and get_viewport() != null and get_viewport().get_visible_rect().size.x > 100.0) else 1280.0
	if dp != null:
		UITheme.enforce_tree_text_wrapping(dp, maxf(260.0, vp_w - 104.0))
	diag_backdrop.visible = true


func _on_export_sample_pressed() -> void:
	var out_zip: String = "user://sample_star_frontiers.zip"
	var res: Dictionary = ModZipImporter.pack_directory_to_zip("res://mods/example_star_frontiers", out_zip, "example_star_frontiers")
	if bool(res["ok"]):
		status_label.add_theme_color_override("font_color", Color(0.52, 0.90, 0.64))
		status_label.text = "Exported Star Frontiers TC sample ZIP to %s." % ProjectSettings.globalize_path(out_zip)
	else:
		status_label.add_theme_color_override("font_color", Color(0.98, 0.48, 0.42))
		status_label.text = "Export failed: %s" % str(res["error"])


func _on_back_pressed() -> void:
	if _import_busy:
		return
	_apply_and_back_async()


func _apply_and_back_async() -> void:
	_import_busy = true
	_show_loading("APPLYING MODS", "Compiling active ruleset & returning to menu", 60.0)
	if is_inside_tree():
		await get_tree().process_frame
		await get_tree().process_frame
	AppState.mod_manager.save_config()
	AppState.reload_mods()
	_hide_loading()
	_import_busy = false
	get_tree().change_scene_to_file("res://src/ui/main_menu.tscn")
