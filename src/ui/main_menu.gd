extends Control
## Full-featured 4X Main Menu, Match Setup, Settings & UI Scale, and Interactive Tutorial Codex
## for Modciv Alpha v0.2.3.

@onready var background_rect: ColorRect = $Background
@onready var backdrop_tex_rect: TextureRect = %MenuBackdropTex
@onready var backdrop_vignette: ColorRect = %BackdropVignette
@onready var card: PanelContainer = %Card
@onready var title_label: Label = %Title
@onready var subtitle_label: Label = %Subtitle
@onready var active_mods_label: Label = %ActiveModsLabel

@onready var home_view: VBoxContainer = %HomeView
@onready var setup_view: VBoxContainer = %SetupView
@onready var new_game_button: Button = %NewGameButton
@onready var continue_button: Button = %ContinueButton
@onready var load_game_button: Button = %LoadGameButton
@onready var quick_play_button: Button = %QuickPlayButton
@onready var guided_tutorial_button: Button = %GuidedTutorialButton
@onready var tutorial_button: Button = %TutorialButton
@onready var event_gallery_button: Button = %EventGalleryButton
@onready var settings_button: Button = %SettingsButton
@onready var mods_button: Button = %ModsButton
@onready var quit_button: Button = %QuitButton
@onready var back_home_button: Button = %BackHomeButton
@onready var play_button: Button = %PlayButton

@onready var nation_lbl: Label = %NationLbl
@onready var nation_option: OptionButton = %NationOption
@onready var map_type_option: OptionButton = %MapTypeOption
@onready var size_option: OptionButton = %SizeOption
@onready var ai_option: OptionButton = %AIOption
@onready var skill_option: OptionButton = %SkillOption
@onready var handicap_option: OptionButton = %HandicapOption
@onready var speed_option: OptionButton = %SpeedOption
@onready var turn_limit_option: OptionButton = %TurnLimitOption
@onready var resources_option: OptionButton = %ResourcesOption
@onready var wrap_option: OptionButton = %WrapOption
@onready var ruins_option: OptionButton = %RuinsOption
@onready var raiders_option: OptionButton = %RaidersOption
@onready var seed_input: LineEdit = %SeedInput
@onready var nation_trait_label: Label = %NationTraitLabel
@onready var victory_flow: HFlowContainer = %VictoryFlow

@onready var modal_backdrop: ColorRect = %MenuModalBackdrop
@onready var modal_panel: PanelContainer = %MenuModalPanel
@onready var modal_title: Label = %MenuModalTitle
@onready var modal_close: Button = %MenuModalClose
@onready var modal_scroll: ScrollContainer = %MenuModalScroll
@onready var modal_list: VBoxContainer = %MenuModalList

var _nation_ids: Array[String] = []
var _disabled_victories: Dictionary = {} # victory_id -> true if disabled
var _enabled_mechanics: Dictionary = {
	"closed_borders": true,
	"stability": true,
	"dilemmas": true,
	"eureka_boosts": true,
	"city_states": true,
	"natural_wonders": true,
	"heroes": true,
}
var _campaign_twists: Dictionary = {
	"raider_surge": false,
	"one_city": false,
	"wonder_mania": false,
	"blitz": false,
}
var _active_setup_tab: String = "empire"
var _active_difficulty_preset: String = "strategist"
var _setup_tab_bar: HBoxContainer
var _setup_tab_buttons: Dictionary = {} # tab_id -> Button
var _diff_box: VBoxContainer
var _diff_btn_row: HBoxContainer
var _diff_buttons: Dictionary = {} # preset_id -> Button
var _diff_custom_badge: Label
var _diff_desc_label: Label
var _mechanics_lbl: Label
var _mechanics_flow: HFlowContainer
var _twists_lbl: Label
var _twists_flow: HFlowContainer
var _scenarios_box: VBoxContainer
var _icons: IconLibrary = IconLibrary.new()
var _structures: StructureSpriteLibrary = StructureSpriteLibrary.new()
var _portraits: PortraitLibrary = PortraitLibrary.new()
var _leader_preview_row: HBoxContainer
var _leader_portrait_frame: PanelContainer
var _leader_portrait_rect: TextureRect
var _touch_tooltip: TouchTooltip
var _modal_is_cinematic_fullscreen: bool = false

const DIFFICULTY_PRESETS: Array[Dictionary] = [
	{"id": "explorer", "label": "🧭 Explorer", "skill_idx": 0, "handicap_idx": 0, "adaptive": false, "desc": "Gentle AI • Upgrades Units & Light Diplomacy (0% Fair)"},
	{"id": "adaptive", "label": "🎭 Adaptive", "skill_idx": 0, "handicap_idx": 0, "adaptive": true, "desc": "Dynamic AI • Starts Relaxed, Scales After Turn 18"},
	{"id": "strategist", "label": "⚖ Strategist", "skill_idx": 1, "handicap_idx": 0, "adaptive": false, "desc": "Standard AI • 0% Handicap (Balanced Fair)"},
	{"id": "commander", "label": "⚔ Commander", "skill_idx": 2, "handicap_idx": 0, "adaptive": false, "desc": "Tactical AI • 0% Handicap (Smart, Fair)"},
	{"id": "sovereign", "label": "👑 Sovereign", "skill_idx": 2, "handicap_idx": 1, "adaptive": false, "desc": "Tactical AI • +20% Rival Yield Bonus"},
	{"id": "deity", "label": "🔥 Deity", "skill_idx": 2, "handicap_idx": 2, "adaptive": false, "desc": "Tactical AI • +40% Emperor Yield Bonus"},
]

const MAP_TYPES: Array[String] = ["continents", "pangaea", "archipelago", "highlands"]
const MAP_SIZES: Array[Vector2i] = [
	Vector2i(16, 12),
	Vector2i(22, 16),
	Vector2i(28, 20),
	Vector2i(34, 22),
]
const AI_SKILLS: Array[String] = ["novice", "standard", "tactical"]
const AI_HANDICAPS: Array[int] = [0, 20, 40]
const SPEED_MULTS: Array[float] = [0.6, 1.0, 1.6]
const TURN_LIMITS: Array[int] = [0, 50, 100, 150, 200]
const RESOURCE_DENSITIES: Array[String] = ["scarce", "standard", "abundant"]


func _ready() -> void:
	if get_tree() != null:
		get_tree().set_quit_on_go_back(false)
	new_game_button.pressed.connect(_show_setup_view)
	back_home_button.pressed.connect(_show_home_view)
	play_button.pressed.connect(_on_play_pressed)
	quick_play_button.pressed.connect(_on_quick_play_pressed)
	guided_tutorial_button.pressed.connect(_on_guided_tutorial_pressed)
	continue_button.pressed.connect(_on_continue_pressed)
	load_game_button.pressed.connect(open_load_game_modal)
	tutorial_button.pressed.connect(func() -> void: open_tutorial_modal("basics"))
	if event_gallery_button != null:
		event_gallery_button.pressed.connect(func() -> void: open_event_gallery_modal("all"))
	settings_button.pressed.connect(open_settings_modal)
	mods_button.pressed.connect(_on_mods_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	nation_option.item_selected.connect(func(_idx: int) -> void: _update_nation_trait_preview())
	skill_option.item_selected.connect(func(_idx: int) -> void: _sync_difficulty_preset_from_options())
	handicap_option.item_selected.connect(func(_idx: int) -> void: _sync_difficulty_preset_from_options())
	modal_close.pressed.connect(close_modal)
	modal_close.tooltip_text = "Close"
	modal_backdrop.gui_input.connect(_on_modal_backdrop_gui_input)

	if OS.has_feature("web") or OS.has_feature("android"):
		quit_button.visible = false

	_touch_tooltip = TouchTooltip.new()
	_touch_tooltip.setup(self, AppState.get_ui_scale())
	add_child(_touch_tooltip)

	_build_tabbed_setup_chrome()
	_apply_theme_and_options()
	_show_home_view()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_apply_safe_area_insets)
	_apply_safe_area_insets()
	var ad_menu: Node = get_node_or_null("/root/AudioDirector")
	if ad_menu != null:
		ad_menu.call("set_era", "menu")


func _apply_safe_area_insets() -> void:
	var safe_r: Rect2i = DisplayServer.get_display_safe_area()
	var win_sz: Vector2i = DisplayServer.window_get_size()
	var sl: float = 0.0
	var st_p: float = 0.0
	var sr: float = 0.0
	var sb_p: float = 0.0
	if safe_r.size.x > 0 and safe_r.size.y > 0 and win_sz.x > 0 and win_sz.y > 0:
		var vp_sz: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(win_sz)
		if vp_sz.x <= 1.0 or vp_sz.y <= 1.0:
			vp_sz = Vector2(win_sz)
		var sx: float = vp_sz.x / float(win_sz.x)
		var sy: float = vp_sz.y / float(win_sz.y)
		sl = clampf(float(safe_r.position.x) * sx, 0.0, vp_sz.x * 0.25)
		st_p = clampf(float(safe_r.position.y) * sy, 0.0, vp_sz.y * 0.25)
		sr = clampf(float(win_sz.x - safe_r.end.x) * sx, 0.0, vp_sz.x * 0.25)
		sb_p = clampf(float(win_sz.y - safe_r.end.y) * sy, 0.0, vp_sz.y * 0.25)
	var scroll_node: Control = get_node_or_null("Scroll") as Control
	if scroll_node != null:
		scroll_node.offset_left = sl
		scroll_node.offset_top = st_p
		scroll_node.offset_right = -sr
		scroll_node.offset_bottom = -sb_p
	if _touch_tooltip != null:
		_touch_tooltip.set_safe_insets(sl, st_p, sr, sb_p)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_handle_back()


func _handle_back() -> void:
	if modal_backdrop.visible:
		close_modal()
	elif setup_view.visible:
		_show_home_view()


func _on_modal_backdrop_gui_input(event: InputEvent) -> void:
	if not modal_backdrop.visible:
		return
	var tapped_pos: Vector2 = Vector2(-9999.0, -9999.0)
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.device != InputEvent.DEVICE_ID_EMULATION and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			tapped_pos = modal_backdrop.global_position + mb.position
	elif event is InputEventScreenTouch:
		var st_ev: InputEventScreenTouch = event as InputEventScreenTouch
		if st_ev.pressed:
			tapped_pos = modal_backdrop.global_position + st_ev.position
	if tapped_pos.x > -9000.0 and not modal_panel.get_global_rect().has_point(tapped_pos):
		close_modal()
		modal_backdrop.accept_event()


func _show_home_view() -> void:
	home_view.visible = true
	setup_view.visible = false
	if title_label != null:
		title_label.visible = true
	if subtitle_label != null:
		subtitle_label.visible = true
	if card != null:
		card.custom_minimum_size = Vector2(roundf(680.0 * AppState.get_ui_scale()), 0.0)
		var psb: StyleBox = card.get_theme_stylebox("panel")
		if psb is StyleBoxTexture:
			(psb as StyleBoxTexture).modulate_color = Color(1.0, 1.0, 1.0, 0.72)


func _show_setup_view() -> void:
	home_view.visible = false
	setup_view.visible = true
	if title_label != null:
		title_label.visible = false
	if subtitle_label != null:
		subtitle_label.visible = false
	if card != null:
		var vp_w: float = get_viewport().get_visible_rect().size.x if (is_inside_tree() and get_viewport() != null) else 1280.0
		card.custom_minimum_size = Vector2(minf(roundf(860.0 * AppState.get_ui_scale()), maxf(700.0, vp_w - 48.0)), 0.0)
		var psb: StyleBox = card.get_theme_stylebox("panel")
		if psb is StyleBoxTexture:
			(psb as StyleBoxTexture).modulate_color = Color(1.0, 1.0, 1.0, 0.96)
	var scroll_n: ScrollContainer = get_node_or_null("Scroll") as ScrollContainer
	if scroll_n != null:
		scroll_n.scroll_vertical = 0
	select_setup_tab(_active_setup_tab)
	_update_nation_trait_preview()


func _build_tabbed_setup_chrome() -> void:
	if setup_view == null or _setup_tab_bar != null:
		return
	var setup_grid: GridContainer = setup_view.get_node_or_null("SetupGrid") as GridContainer
	var grid_idx: int = setup_grid.get_index() if setup_grid != null else 1
	if setup_grid != null:
		setup_grid.add_theme_constant_override("v_separation", 6)
		for ch: Node in setup_grid.get_children():
			if ch is OptionButton:
				var ob: OptionButton = ch as OptionButton
				ob.custom_minimum_size = Vector2(180, 36)
				ob.clip_text = true
				ob.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			elif ch is LineEdit:
				(ch as Control).custom_minimum_size = Vector2(200, 36)

	# 4-Tab Switcher: Empire | World | Rules | Scenarios
	_setup_tab_bar = HBoxContainer.new()
	_setup_tab_bar.name = "SetupTabBar"
	_setup_tab_bar.add_theme_constant_override("separation", 8)
	for tdef: Array in [
		["empire", "Empire", "ic_city"],
		["world", "World", "ic_world"],
		["rules", "Rules", "ic_settings"],
		["scenarios", "Scenarios", "ic_chronicle"],
	]:
		var tid: String = str(tdef[0])
		var tb: Button = Button.new()
		tb.name = "SetupTabBtn_" + tid
		IconLibrary.apply_button_icon(tb, _icons.get_icon(str(tdef[2])), 18, str(tdef[1]), str(tdef[1]))
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 38)
		tb.pressed.connect(func() -> void: select_setup_tab(tid))
		_setup_tab_bar.add_child(tb)
		_setup_tab_buttons[tid] = tb
	setup_view.add_child(_setup_tab_bar)
	setup_view.move_child(_setup_tab_bar, grid_idx)

	# 6 Difficulty Presets + Custom badge (shown on Empire tab in 1 crisp row)
	_diff_box = VBoxContainer.new()
	_diff_box.name = "DifficultyPresetBox"
	_diff_box.add_theme_constant_override("separation", 4)
	var diff_hdr_row: HBoxContainer = HBoxContainer.new()
	diff_hdr_row.add_theme_constant_override("separation", 8)
	var diff_hdr: Label = Label.new()
	diff_hdr.text = "Difficulty Preset:"
	diff_hdr.add_theme_color_override("font_color", Color(0.95, 0.84, 0.45))
	diff_hdr_row.add_child(diff_hdr)
	_diff_custom_badge = Label.new()
	_diff_custom_badge.name = "DifficultyCustomBadge"
	_diff_custom_badge.text = "Custom (Rules Tab)"
	_diff_custom_badge.visible = false
	_diff_custom_badge.add_theme_color_override("font_color", Color(0.98, 0.68, 0.30))
	diff_hdr_row.add_child(_diff_custom_badge)
	_diff_desc_label = Label.new()
	_diff_desc_label.name = "DifficultyDescLabel"
	_diff_desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diff_desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_diff_desc_label.add_theme_color_override("font_color", Color(0.84, 0.86, 0.78))
	diff_hdr_row.add_child(_diff_desc_label)
	_diff_box.add_child(diff_hdr_row)

	_diff_btn_row = HBoxContainer.new()
	_diff_btn_row.name = "DifficultyPresetRow"
	_diff_btn_row.add_theme_constant_override("separation", 5)
	for pd: Dictionary in DIFFICULTY_PRESETS:
		var pid: String = str(pd["id"])
		var pb: Button = Button.new()
		pb.name = "DifficultyPresetBtn_" + pid
		_icons.apply_auto_button_icon(pb, str(pd["label"]), 16, str(pd["desc"]))
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.custom_minimum_size = Vector2(0, 36)
		pb.pressed.connect(func() -> void: apply_difficulty_preset(pid))
		_diff_btn_row.add_child(pb)
		_diff_buttons[pid] = pb
	_diff_box.add_child(_diff_btn_row)
	setup_view.add_child(_diff_box)
	setup_view.move_child(_diff_box, grid_idx + 1)

	# Rules Tab: Optional Mechanics toggles & Campaign Twists
	var actions_node: Node = setup_view.get_node_or_null("SetupActions")
	var act_idx: int = actions_node.get_index() if actions_node != null else setup_view.get_child_count()
	_mechanics_lbl = Label.new()
	_mechanics_lbl.name = "MechanicsLbl"
	_mechanics_lbl.text = "Optional Mechanics (tap to toggle):"
	_mechanics_lbl.add_theme_color_override("font_color", Color(0.95, 0.84, 0.45))
	setup_view.add_child(_mechanics_lbl)
	setup_view.move_child(_mechanics_lbl, act_idx)

	_mechanics_flow = HFlowContainer.new()
	_mechanics_flow.name = "MechanicsFlow"
	_mechanics_flow.add_theme_constant_override("h_separation", 6)
	_mechanics_flow.add_theme_constant_override("v_separation", 5)
	setup_view.add_child(_mechanics_flow)
	setup_view.move_child(_mechanics_flow, act_idx + 1)

	_twists_lbl = Label.new()
	_twists_lbl.name = "TwistsLbl"
	_twists_lbl.text = "Campaign Twists (optional replayability modes):"
	_twists_lbl.add_theme_color_override("font_color", Color(0.95, 0.84, 0.45))
	setup_view.add_child(_twists_lbl)
	setup_view.move_child(_twists_lbl, act_idx + 2)

	_twists_flow = HFlowContainer.new()
	_twists_flow.name = "TwistsFlow"
	_twists_flow.add_theme_constant_override("h_separation", 6)
	_twists_flow.add_theme_constant_override("v_separation", 5)
	setup_view.add_child(_twists_flow)
	setup_view.move_child(_twists_flow, act_idx + 3)

	# Scenarios Tab: 4 Curated 1-Tap Scenarios Grid (zero scrollbars!)
	_scenarios_box = VBoxContainer.new()
	_scenarios_box.name = "ScenariosTabBox"
	_scenarios_box.visible = false
	_scenarios_box.add_theme_constant_override("separation", 6)
	setup_view.add_child(_scenarios_box)
	setup_view.move_child(_scenarios_box, act_idx + 4)

	if nation_trait_label != null and nation_trait_label.get_parent() == setup_view:
		var nt_idx: int = nation_trait_label.get_index()
		_leader_preview_row = HBoxContainer.new()
		_leader_preview_row.name = "LeaderPreviewRow"
		_leader_preview_row.add_theme_constant_override("separation", 10)
		_leader_portrait_frame = PanelContainer.new()
		_leader_portrait_frame.name = "SetupLeaderPortraitFrame"
		_leader_portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_leader_portrait_frame.visible = false
		_leader_portrait_rect = TextureRect.new()
		_leader_portrait_rect.name = "SetupLeaderPortrait"
		_leader_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_leader_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_leader_portrait_rect.custom_minimum_size = Vector2(90, 90)
		_leader_portrait_frame.add_child(_leader_portrait_rect)
		_leader_preview_row.add_child(_leader_portrait_frame)
		setup_view.add_child(_leader_preview_row)
		setup_view.move_child(_leader_preview_row, nt_idx)
		setup_view.remove_child(nation_trait_label)
		nation_trait_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_leader_preview_row.add_child(nation_trait_label)
		nation_trait_label.owner = self

	if back_home_button != null:
		back_home_button.custom_minimum_size = Vector2(140, 44)
	if play_button != null:
		play_button.custom_minimum_size = Vector2(0, 44)
		IconLibrary.apply_button_icon(play_button, _icons.get_icon("attack"), 20, "Start", "⚔ Start")


func get_active_setup_tab() -> String:
	return _active_setup_tab


func get_active_difficulty_preset() -> String:
	return _active_difficulty_preset


func get_enabled_mechanics() -> Dictionary:
	return _enabled_mechanics.duplicate(true)


func set_mechanic_enabled(key: String, enabled: bool) -> void:
	_enabled_mechanics[key] = enabled
	_rebuild_mechanics_toggles()


func get_campaign_twists() -> Dictionary:
	return _campaign_twists.duplicate(true)


func set_campaign_twist(key: String, enabled: bool) -> void:
	_campaign_twists[key] = enabled
	_rebuild_twists_toggles()


func _rebuild_scenarios_grid() -> void:
	if _scenarios_box == null:
		return
	for c: Node in _scenarios_box.get_children():
		_scenarios_box.remove_child(c)
		c.queue_free()
	var r: Ruleset = AppState.ruleset
	var sc: float = AppState.get_ui_scale()
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))

	var hint_lbl: Label = Label.new()
	hint_lbl.text = "Curated 1-Tap Scenarios — launch using your selected Empire (%s) with bespoke maps, starting forces & twists:" % (
		str(r.get_nation(_nation_ids[clampi(nation_option.selected, 0, _nation_ids.size() - 1)]).get("name", "Empire"))
		if (not _nation_ids.is_empty() and nation_option != null) else "Empire"
	)
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * sc)), 11, 17))
	hint_lbl.add_theme_color_override("font_color", Color(0.92, 0.86, 0.74))
	_scenarios_box.add_child(hint_lbl)

	var grid: GridContainer = GridContainer.new()
	grid.name = "ScenariosGrid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)

	for sdef: Dictionary in ScenarioCatalog.get_all_scenarios():
		var sid: String = str(sdef["id"])
		var bcol: Color = Color.from_string(str(sdef.get("badge_color", "#eab308")), accent)
		var card_p: PanelContainer = PanelContainer.new()
		card_p.name = "ScenarioCard_" + sid
		card_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_p.add_theme_stylebox_override("panel", UITheme.make_cartographer_card_stylebox(Color(0.22, 0.145, 0.085, 0.94), bcol, 10, 8))
		var cvb: VBoxContainer = VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 4)

		var hdr_row: HBoxContainer = HBoxContainer.new()
		hdr_row.add_theme_constant_override("separation", 6)
		var ic_t: Texture2D = _icons.get_icon(str(sdef.get("icon", "ic_chronicle")))
		if ic_t != null:
			hdr_row.add_child(IconLibrary.make_icon_rect(ic_t, clampi(int(roundf(18.0 * sc)), 14, 24)))
		var title_l: Label = Label.new()
		UITheme.apply_display_font(title_l, r)
		title_l.text = str(sdef["title"])
		title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_l.add_theme_font_size_override("font_size", clampi(int(roundf(14.5 * sc)), 12, 20))
		title_l.add_theme_color_override("font_color", bcol.lightened(0.18))
		hdr_row.add_child(title_l)
		cvb.add_child(hdr_row)

		var sub_l: Label = Label.new()
		sub_l.text = str(sdef["subtitle"])
		sub_l.add_theme_font_size_override("font_size", clampi(int(roundf(11.0 * sc)), 10, 15))
		sub_l.add_theme_color_override("font_color", Color(0.95, 0.85, 0.58))
		cvb.add_child(sub_l)

		var desc_l: Label = Label.new()
		desc_l.text = str(sdef["description"])
		desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_l.add_theme_font_size_override("font_size", clampi(int(roundf(11.0 * sc)), 10, 15))
		desc_l.add_theme_color_override("font_color", Color(0.88, 0.84, 0.76))
		cvb.add_child(desc_l)

		var play_b: Button = Button.new()
		play_b.name = "ScenarioPlayBtn_" + sid
		play_b.custom_minimum_size = Vector2(0.0, roundf(32.0 * sc))
		play_b.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * sc)), 11, 17))
		IconLibrary.apply_button_icon(play_b, _icons.get_icon("attack"), clampi(int(roundf(15.0 * sc)), 13, 20), "Play Scenario", "Play Scenario")
		UITheme.style_primary_button(play_b, bcol)
		var cap_sid: String = sid
		play_b.pressed.connect(func() -> void: launch_scenario(cap_sid))
		cvb.add_child(play_b)

		card_p.add_child(cvb)
		grid.add_child(card_p)

	_scenarios_box.add_child(grid)


func launch_scenario(scenario_id: String) -> void:
	var sdef: Dictionary = ScenarioCatalog.get_scenario(scenario_id)
	if sdef.is_empty():
		return
	var nation_id: String = _nation_ids[clampi(nation_option.selected, 0, _nation_ids.size() - 1)] if (not _nation_ids.is_empty() and nation_option != null) else ""
	var max_ai: int = maxi(1, _nation_ids.size() - 1)
	var ai_cnt: int = clampi(int(sdef.get("ai_count", 3)), 1, max_ai)
	var cfg: Dictionary = ScenarioCatalog.build_match_config(scenario_id, _enabled_mechanics)
	AppState.start_new_game(nation_id, int(sdef.get("width", 22)), int(sdef.get("height", 16)), 0, ai_cnt, cfg)
	get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")


func select_setup_tab(tab_id: String) -> void:
	if not (tab_id in ["empire", "world", "rules", "scenarios"]):
		tab_id = "empire"
	_active_setup_tab = tab_id
	var accent: Color = AppState.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var ic_map: Dictionary = {"empire": "ic_city", "world": "ic_world", "rules": "ic_settings", "scenarios": "ic_chronicle"}
	for tid_v: Variant in _setup_tab_buttons.keys():
		var tid: String = str(tid_v)
		var btn: Button = _setup_tab_buttons[tid] as Button
		if btn == null:
			continue
		var lbl_map: Dictionary = {"empire": "Empire", "world": "World", "rules": "Rules", "scenarios": "Scenarios"}
		var is_cur: bool = (tid == tab_id)
		var txt_t: String = ("● " if is_cur else "") + str(lbl_map.get(tid, tid.capitalize()))
		IconLibrary.apply_button_icon(btn, _icons.get_icon(str(ic_map.get(tid, "ic_settings"))), 18, txt_t, txt_t)
		if is_cur:
			UITheme.style_primary_button(btn, accent)
		else:
			btn.remove_theme_stylebox_override("normal")
			btn.remove_theme_stylebox_override("hover")
			btn.remove_theme_stylebox_override("pressed")
			btn.remove_theme_color_override("font_color")
			btn.remove_theme_color_override("font_hover_color")
			btn.remove_theme_color_override("font_pressed_color")
			btn.remove_theme_color_override("font_focus_color")

	var setup_grid: GridContainer = setup_view.get_node_or_null("SetupGrid") as GridContainer
	var tab_rows: Dictionary = {
		"empire": ["NationLbl", "NationOption", "AILbl", "AIOption"],
		"world": ["MapTypeLbl", "MapTypeOption", "SizeLbl", "SizeOption", "ResourcesLbl", "ResourcesOption", "WrapLbl", "WrapOption", "SeedLbl", "SeedInput"],
		"rules": ["SkillLbl", "SkillOption", "HandicapLbl", "HandicapOption", "SpeedLbl", "SpeedOption", "TurnLimitLbl", "TurnLimitOption", "RuinsLbl", "RuinsOption", "RaidersLbl", "RaidersOption"],
		"scenarios": [],
	}
	var allowed: Array = tab_rows.get(tab_id, []) as Array
	if setup_grid != null:
		setup_grid.visible = (tab_id != "scenarios")
		setup_grid.columns = 4 if tab_id == "rules" else 2
		for ch: Node in setup_grid.get_children():
			if ch is Control:
				(ch as Control).visible = allowed.has(str(ch.name))

	if _diff_box != null:
		_diff_box.visible = (tab_id == "empire")
	if _leader_preview_row != null:
		_leader_preview_row.visible = (tab_id == "empire")
	if nation_trait_label != null:
		nation_trait_label.visible = (tab_id == "empire")
	var v_lbl: Control = setup_view.get_node_or_null("VictoryLbl") as Control
	if v_lbl != null:
		v_lbl.visible = (tab_id == "rules")
	if victory_flow != null:
		victory_flow.visible = (tab_id == "rules")
	if _mechanics_lbl != null:
		_mechanics_lbl.visible = (tab_id == "rules")
	if _mechanics_flow != null:
		_mechanics_flow.visible = (tab_id == "rules")
	if _twists_lbl != null:
		_twists_lbl.visible = (tab_id == "rules")
	if _twists_flow != null:
		_twists_flow.visible = (tab_id == "rules")
	if _scenarios_box != null:
		_scenarios_box.visible = (tab_id == "scenarios")
		if tab_id == "scenarios":
			_rebuild_scenarios_grid()


func apply_difficulty_preset(preset_id: String, save_setting: bool = true) -> void:
	var matched: Dictionary = {}
	for pd: Dictionary in DIFFICULTY_PRESETS:
		if str(pd["id"]) == preset_id:
			matched = pd
			break
	if matched.is_empty():
		matched = DIFFICULTY_PRESETS[2] # Strategist default
		preset_id = str(matched["id"])
	_active_difficulty_preset = preset_id
	if skill_option != null and skill_option.item_count > int(matched["skill_idx"]):
		skill_option.selected = int(matched["skill_idx"])
	if handicap_option != null and handicap_option.item_count > int(matched["handicap_idx"]):
		handicap_option.selected = int(matched["handicap_idx"])
	if save_setting:
		AppState.set_setting("last_difficulty_preset", preset_id)
	_refresh_difficulty_preset_ui()


func _sync_difficulty_preset_from_options() -> void:
	var s_idx: int = skill_option.selected if skill_option != null else 1
	var h_idx: int = handicap_option.selected if handicap_option != null else 0
	if _active_difficulty_preset == "adaptive" and s_idx == 0 and h_idx == 0:
		_refresh_difficulty_preset_ui()
		return
	var found: String = "custom"
	for pd: Dictionary in DIFFICULTY_PRESETS:
		if bool(pd.get("adaptive", false)):
			continue
		if int(pd["skill_idx"]) == s_idx and int(pd["handicap_idx"]) == h_idx:
			found = str(pd["id"])
			break
	_active_difficulty_preset = found
	if found != "custom":
		AppState.set_setting("last_difficulty_preset", found)
	_refresh_difficulty_preset_ui()


func _refresh_difficulty_preset_ui() -> void:
	var accent: Color = AppState.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var sc: float = AppState.get_ui_scale()
	var desc_txt: String = "Custom AI Skill & Handicap (configured in Rules)"
	for pd: Dictionary in DIFFICULTY_PRESETS:
		var pid: String = str(pd["id"])
		var pb: Button = _diff_buttons.get(pid, null) as Button
		var is_cur: bool = (_active_difficulty_preset == pid)
		if is_cur:
			desc_txt = str(pd["desc"])
		if pb != null:
			var parsed_p: Dictionary = _icons.extract_leading_icon(str(pd["label"]))
			var clean_p: String = ("● " if is_cur else "") + str(parsed_p.get("text", str(pd["label"])))
			IconLibrary.apply_button_icon(pb, parsed_p.get("tex", null) as Texture2D, clampi(int(roundf(16.0 * sc)), 13, 22), clean_p, ("● " if is_cur else "") + str(pd["label"]), str(pd["desc"]))
			pb.custom_minimum_size = Vector2(0.0, roundf(36.0 * sc))
			pb.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * sc)), 11, 19))
			if is_cur:
				UITheme.style_primary_button(pb, accent)
			else:
				pb.remove_theme_stylebox_override("normal")
				pb.remove_theme_stylebox_override("hover")
				pb.remove_theme_stylebox_override("pressed")
				pb.remove_theme_color_override("font_color")
				pb.remove_theme_color_override("font_hover_color")
				pb.remove_theme_color_override("font_pressed_color")
				pb.remove_theme_color_override("font_focus_color")
	if _diff_custom_badge != null:
		_diff_custom_badge.visible = (_active_difficulty_preset == "custom")
	if _diff_desc_label != null:
		_diff_desc_label.text = desc_txt
		_diff_desc_label.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * sc)), 11, 19))


func _rebuild_mechanics_toggles() -> void:
	if _mechanics_flow == null:
		return
	for c: Node in _mechanics_flow.get_children():
		_mechanics_flow.remove_child(c)
		c.queue_free()
	var accent: Color = AppState.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var sc: float = AppState.get_ui_scale()
	var mic_px: int = clampi(int(roundf(16.0 * sc)), 13, 22)
	var defs: Array = [
		["closed_borders", "Borders", "ic_quit", "Closed Borders: Peaceful foreign borders block military units (Open Borders grants transit)"],
		["stability", "Stability", "ic_dilemma", "City Stability (-10..+10), Conquest Unrest & 10-Turn Golden Ages"],
		["dilemmas", "Events", "ic_policies", "Cinematic Era Dilemmas & Post-Turn-20 Random World Events (60 total!)"],
		["eureka_boosts", "Eurekas", "ic_quick_play", "Gameplay milestones discount matching technologies by -30% Science"],
		["city_states", "City-States", "ic_fortress", "Independent City-States with personalities, unique buildings & Suzerain bonuses"],
		["natural_wonders", "Wonders", "ic_wonder", "Terrain-aware Natural Wonders with discovery rewards & empire passives"],
		["heroes", "Heroes", "star", "Randomly arriving Great Heroes with bespoke sprites, auras & active powers"],
	]
	for md: Array in defs:
		var mid: String = str(md[0])
		var mlbl: String = str(md[1])
		var mic_id: String = str(md[2])
		var mtip: String = str(md[3])
		var is_on: bool = bool(_enabled_mechanics.get(mid, true))
		var mb: Button = Button.new()
		mb.name = "MechanicToggle_" + mid
		var m_txt: String = ("● " if is_on else "○ ") + mlbl
		IconLibrary.apply_button_icon(mb, _icons.get_icon(mic_id), mic_px, m_txt, m_txt, mtip)
		mb.custom_minimum_size = Vector2(roundf(104.0 * sc), roundf(32.0 * sc))
		mb.add_theme_font_size_override("font_size", clampi(int(roundf(12.0 * sc)), 10, 17))
		if is_on:
			UITheme.style_primary_button(mb, accent)
		mb.pressed.connect(func() -> void:
			_enabled_mechanics[mid] = not is_on
			_rebuild_mechanics_toggles()
		)
		_mechanics_flow.add_child(mb)


func _rebuild_twists_toggles() -> void:
	if _twists_flow == null:
		return
	for c: Node in _twists_flow.get_children():
		_twists_flow.remove_child(c)
		c.queue_free()
	var sc: float = AppState.get_ui_scale()
	var twist_col: Color = Color(0.76, 0.42, 0.94)
	var tic_px: int = clampi(int(roundf(16.0 * sc)), 13, 22)
	var defs: Array = [
		["raider_surge", "Raider Surge", "ic_fire", "Double raider camp density & faster frontier skirmishes"],
		["one_city", "One-City", "ic_city", "One-City Challenge: No Settlers — grow one mighty capital to victory"],
		["wonder_mania", "Wonder Mania", "ic_wonder", "+2 Extra Natural Wonders spawned across the map"],
		["blitz", "Blitz", "ic_quick_play", "All units gain +1 Movement for fast, decisive campaigns"],
	]
	for td: Array in defs:
		var tid: String = str(td[0])
		var tlbl: String = str(td[1])
		var tic_id: String = str(td[2])
		var ttip: String = str(td[3])
		var is_on: bool = bool(_campaign_twists.get(tid, false))
		var tb: Button = Button.new()
		tb.name = "TwistToggle_" + tid
		var t_txt: String = ("● " if is_on else "○ ") + tlbl
		IconLibrary.apply_button_icon(tb, _icons.get_icon(tic_id), tic_px, t_txt, t_txt, ttip)
		tb.custom_minimum_size = Vector2(roundf(134.0 * sc), roundf(34.0 * sc))
		tb.add_theme_font_size_override("font_size", clampi(int(roundf(12.0 * sc)), 10, 17))
		if is_on:
			UITheme.style_primary_button(tb, twist_col)
		tb.pressed.connect(func() -> void:
			_campaign_twists[tid] = not is_on
			_rebuild_twists_toggles()
		)
		_twists_flow.add_child(tb)


func close_modal() -> void:
	if _modal_is_cinematic_fullscreen:
		_set_menu_cinematic_fullscreen(false)
	modal_backdrop.visible = false


func _clear_modal(title: String) -> void:
	if _modal_is_cinematic_fullscreen:
		_set_menu_cinematic_fullscreen(false)
	var tp: Dictionary = _icons.extract_leading_icon(title)
	var ttex: Texture2D = tp.get("tex", null) as Texture2D
	var clean_t: String = str(tp.get("text", title))
	var hdr_box: HBoxContainer = modal_title.get_parent() as HBoxContainer if modal_title != null else null
	if hdr_box != null:
		var tic: TextureRect = hdr_box.get_node_or_null("MenuModalTitleIcon") as TextureRect
		if tic == null:
			tic = TextureRect.new()
			tic.name = "MenuModalTitleIcon"
			tic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			tic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			tic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hdr_box.add_child(tic)
			hdr_box.move_child(tic, 0)
			hdr_box.add_theme_constant_override("separation", 8)
		if ttex != null:
			var px_t: float = roundf(clampf(26.0 * AppState.get_ui_scale(), 20.0, 34.0))
			tic.texture = ttex
			tic.custom_minimum_size = Vector2(px_t, px_t)
			tic.visible = true
		else:
			tic.texture = null
			tic.visible = false
	modal_title.text = clean_t
	if modal_scroll != null:
		modal_scroll.scroll_vertical = 0
	for c: Node in modal_list.get_children():
		modal_list.remove_child(c)
		c.queue_free()


func _set_menu_cinematic_fullscreen(enabled: bool) -> void:
	_modal_is_cinematic_fullscreen = enabled
	var mm: MarginContainer = modal_backdrop.get_node_or_null("Margin") as MarginContainer
	var pad: MarginContainer = modal_panel.get_node_or_null("Pad") as MarginContainer
	var hdr: Control = modal_panel.get_node_or_null("Pad/VBox/Header") as Control
	var list_pad: MarginContainer = modal_scroll.get_node_or_null("ListPad") as MarginContainer
	if enabled:
		if mm != null:
			mm.add_theme_constant_override("margin_left", 0)
			mm.add_theme_constant_override("margin_right", 0)
			mm.add_theme_constant_override("margin_top", 0)
			mm.add_theme_constant_override("margin_bottom", 0)
		if pad != null:
			pad.add_theme_constant_override("margin_left", 0)
			pad.add_theme_constant_override("margin_right", 0)
			pad.add_theme_constant_override("margin_top", 0)
			pad.add_theme_constant_override("margin_bottom", 0)
		if hdr != null:
			hdr.visible = false
		if modal_panel != null:
			modal_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
			modal_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			modal_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
			modal_panel.custom_minimum_size = Vector2.ZERO
		if modal_scroll != null:
			modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
			modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		if list_pad != null:
			list_pad.add_theme_constant_override("margin_right", 0)
	else:
		var vp_m: Vector2 = get_viewport().get_visible_rect().size if (is_inside_tree() and get_viewport() != null) else Vector2(1280.0, 720.0)
		if vp_m.x <= 100.0 or vp_m.y <= 100.0:
			vp_m = Vector2(1280.0, 720.0)
		var mh_m: int = int(roundf(clampf(vp_m.x * 0.052, 36.0, 96.0)))
		var mv_m: int = int(roundf(clampf(vp_m.y * 0.026, 16.0, 26.0)))
		if mm != null:
			mm.add_theme_constant_override("margin_left", mh_m)
			mm.add_theme_constant_override("margin_right", mh_m)
			mm.add_theme_constant_override("margin_top", mv_m)
			mm.add_theme_constant_override("margin_bottom", mv_m)
		if pad != null:
			pad.add_theme_constant_override("margin_left", 12)
			pad.add_theme_constant_override("margin_right", 12)
			pad.add_theme_constant_override("margin_top", 8)
			pad.add_theme_constant_override("margin_bottom", 8)
		if hdr != null:
			hdr.visible = true
		if modal_panel != null:
			var sc_r: float = AppState.get_ui_scale()
			modal_panel.add_theme_stylebox_override("panel", UITheme.make_panel_stylebox(AppState.ruleset, _get_menu_hud_primary_color(), sc_r, int(roundf(14.0 * sc_r))))


func _configure_menu_modal_layout(is_compact: bool, max_w: float = 720.0) -> void:
	if modal_panel == null or modal_scroll == null:
		return
	var sc: float = AppState.get_ui_scale()
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size if (is_inside_tree() and get_viewport() != null) else Vector2(1280.0, 720.0)
	if vp_sz.x <= 100.0 or vp_sz.y <= 100.0:
		vp_sz = Vector2(1280.0, 720.0)
	var mh_c: float = roundf(clampf(vp_sz.x * 0.052, 36.0, 96.0))
	var safe_w: float = maxf(320.0, vp_sz.x - mh_c * 2.0 - 8.0)
	var target_w: float = clampf(roundf(max_w * sc), 320.0, safe_w)
	var list_pad: MarginContainer = modal_scroll.get_node_or_null("ListPad") as MarginContainer
	modal_panel.clip_contents = true
	modal_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	modal_panel.custom_minimum_size = Vector2(target_w, 0.0)
	if not _modal_is_cinematic_fullscreen:
		UITheme.enforce_tree_text_wrapping(modal_panel, maxf(240.0, target_w - 20.0))
	if is_compact:
		modal_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		modal_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		if list_pad != null:
			list_pad.add_theme_constant_override("margin_right", 0)
	else:
		modal_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		if list_pad != null:
			list_pad.add_theme_constant_override("margin_right", 8)
	call_deferred("_enforce_menu_modal_viewport_bounds")


func _enforce_menu_modal_viewport_bounds() -> void:
	if modal_backdrop == null or not modal_backdrop.visible or modal_panel == null or modal_scroll == null or _modal_is_cinematic_fullscreen:
		return
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size if (is_inside_tree() and get_viewport() != null) else Vector2(1280.0, 720.0)
	if vp_sz.x <= 100.0 or vp_sz.y <= 100.0:
		return
	var mh_e: float = roundf(clampf(vp_sz.x * 0.052, 36.0, 96.0))
	var mv_e: float = roundf(clampf(vp_sz.y * 0.026, 16.0, 26.0))
	var safe_w: float = maxf(320.0, vp_sz.x - mh_e * 2.0 - 8.0)
	var safe_h: float = maxf(240.0, vp_sz.y - mv_e * 2.0 - 8.0)
	modal_panel.clip_contents = true
	if modal_panel.custom_minimum_size.x > safe_w:
		modal_panel.custom_minimum_size.x = safe_w
	var eff_w: float = minf(safe_w, modal_panel.custom_minimum_size.x if modal_panel.custom_minimum_size.x > 0.0 else safe_w)
	UITheme.enforce_tree_text_wrapping(modal_panel, maxf(240.0, eff_w - 20.0))
	var req_h: float = maxf(modal_panel.get_combined_minimum_size().y, modal_panel.size.y)
	if req_h > safe_h:
		modal_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		var list_pad: MarginContainer = modal_scroll.get_node_or_null("ListPad") as MarginContainer
		if list_pad != null:
			list_pad.add_theme_constant_override("margin_right", 8)
	if modal_panel.size.x > safe_w + 2.0:
		modal_panel.size = Vector2(safe_w, minf(modal_panel.size.y, safe_h))
		modal_panel.queue_sort()


func _get_menu_hud_primary_color() -> Color:
	var preset: String = str(AppState.get_setting("hud_color_preset", "walnut"))
	var custom_hex: String = str(AppState.get_setting("hud_custom_color", "#382315"))
	var civ_col: Color = Color(0.22, 0.137, 0.082)
	if not _nation_ids.is_empty() and nation_option != null and nation_option.selected >= 0 and nation_option.selected < _nation_ids.size():
		var nd: Dictionary = AppState.ruleset.get_nation(_nation_ids[nation_option.selected])
		civ_col = Color.from_string(str(nd.get("color", "#382315")), civ_col)
	return UITheme.resolve_hud_primary_color(preset, custom_hex, civ_col)


func _apply_theme_and_options() -> void:
	var r: Ruleset = AppState.ruleset
	_icons.initialize(r)
	_structures.initialize(r)
	_portraits.initialize(r)
	var sc: float = AppState.get_ui_scale()
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var hud_col: Color = _get_menu_hud_primary_color()
	theme = UITheme.create_theme(accent, sc, hud_col, r)
	var vp_now: Vector2 = get_viewport().get_visible_rect().size if (is_inside_tree() and get_viewport() != null) else Vector2(1280.0, 720.0)
	if vp_now.x <= 100.0 or vp_now.y <= 100.0:
		vp_now = Vector2(1280.0, 720.0)
	if card != null:
		card.clip_contents = true
		card.custom_minimum_size.x = minf(roundf(720.0 * sc), maxf(320.0, vp_now.x - 32.0))
		var card_sb: StyleBox = UITheme.make_panel_stylebox(r, hud_col, sc, int(roundf(16.0 * sc)))
		if card_sb is StyleBoxTexture:
			(card_sb as StyleBoxTexture).modulate_color = Color(1.0, 1.0, 1.0, 0.96 if (setup_view != null and setup_view.visible) else 0.72)
		card.add_theme_stylebox_override("panel", card_sb)
		UITheme.enforce_tree_text_wrapping(card, maxf(280.0, card.custom_minimum_size.x - 48.0))
	if modal_panel != null and not _modal_is_cinematic_fullscreen:
		modal_panel.add_theme_stylebox_override("panel", UITheme.make_panel_stylebox(r, hud_col, sc, int(roundf(14.0 * sc))))

	# M2 Candlelit Cartographer's War Table button choreography:
	# Sculpted hammered-brass scroll banner for Hero CTA + borderless smoked-walnut gold-hairline strips!
	var gold_hairline: Color = Color(0.88, 0.72, 0.34)
	UITheme.style_cta_banner_button(new_game_button, r)
	UITheme.style_cta_banner_button(play_button, r)
	UITheme.style_borderless_menu_strip(continue_button, gold_hairline)
	UITheme.style_borderless_menu_strip(load_game_button, gold_hairline)
	UITheme.style_borderless_menu_strip(quick_play_button, Color(0.92, 0.74, 0.30))
	UITheme.style_borderless_menu_strip(guided_tutorial_button, Color(0.42, 0.84, 0.68))
	UITheme.style_borderless_menu_strip(tutorial_button, Color(0.45, 0.80, 0.72))
	if event_gallery_button != null:
		UITheme.style_borderless_menu_strip(event_gallery_button, Color(0.96, 0.78, 0.34))
	UITheme.style_borderless_menu_strip(settings_button, gold_hairline)
	UITheme.style_borderless_menu_strip(mods_button, gold_hairline)
	UITheme.style_borderless_menu_strip(quit_button, Color(0.78, 0.44, 0.34))

	var m_ic_px: int = clampi(int(roundf(28.0 * sc)), 22, 40)
	new_game_button.icon = null
	new_game_button.text = "NEW GAME"
	new_game_button.tooltip_text = "Configure and start a new match"
	IconLibrary.apply_button_icon(tutorial_button, _icons.get_icon("btn_tutorial"), m_ic_px, "Tutorial", "Tutorial", "Tutorial & Icon Guide")
	IconLibrary.apply_button_icon(settings_button, _icons.get_icon("ic_settings"), m_ic_px, "Settings", "Settings", "UI Scale, HUD Color, Audio & Game Settings")
	if event_gallery_button != null:
		var total_evs: int = r.get_all_cinematic_events().size()
		var disc_evs: int = 0
		for ev_d: Dictionary in r.get_all_cinematic_events():
			if AppState.is_event_discovered(str(ev_d.get("id", ""))):
				disc_evs += 1
		var chr_txt: String = "Chronicle (%d/%d)" % [disc_evs, total_evs]
		IconLibrary.apply_button_icon(event_gallery_button, _icons.get_icon("ic_chronicle"), m_ic_px, chr_txt, chr_txt, "Explore the Event Chronicle Gallery — discover rare & mythic world events and relive how your rulers tackled them!")
	IconLibrary.apply_button_icon(quick_play_button, _icons.get_icon("ic_quick_play"), m_ic_px, "Quick Play", "Quick Play", "Jump straight into a balanced random match")
	var tut_done: bool = bool(AppState.get_setting("guided_tutorial_completed", false))
	var gt_txt: String = "Guided Tutorial (Done)" if tut_done else "Guided Tutorial"
	IconLibrary.apply_button_icon(guided_tutorial_button, _icons.get_icon("ic_graduate"), m_ic_px, gt_txt, gt_txt, "Step-by-step interactive walkthrough of every icon & mechanic on a live match")
	IconLibrary.apply_button_icon(mods_button, _icons.get_icon("ic_mods"), m_ic_px, "Mods", "Mods", "Browse, enable, import & validate mods and Total Conversions")
	IconLibrary.apply_button_icon(quit_button, _icons.get_icon("ic_quit"), m_ic_px, "Quit", "Quit", "Exit Modciv")

	background_rect.color = hud_col.darkened(0.68) if UITheme.has_textured_ui(r) else Color(0.08, 0.055, 0.035)
	var splash_tex: Texture2D = _structures.get_menu_backdrop_texture()
	if backdrop_tex_rect != null:
		backdrop_tex_rect.texture = splash_tex
		backdrop_tex_rect.visible = (splash_tex != null)
	if backdrop_vignette != null:
		backdrop_vignette.color = Color(0.05, 0.03, 0.015, 0.28)
		backdrop_vignette.visible = (splash_tex != null)
	title_label.text = str(r.theme.get("title", "MODCIV"))
	UITheme.apply_display_font(title_label, r)
	title_label.add_theme_color_override("font_color", Color(0.98, 0.85, 0.48))
	title_label.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.01, 0.96))
	title_label.add_theme_constant_override("outline_size", 4)
	title_label.add_theme_font_size_override("font_size", clampi(int(roundf(46.0 * sc)), 34, 64))
	subtitle_label.text = "Beta v0.4.4  •  " + str(r.theme.get("subtitle", "Hex 4X Strategy"))
	subtitle_label.add_theme_color_override("font_color", Color(0.92, 0.85, 0.72))
	subtitle_label.add_theme_font_size_override("font_size", clampi(int(roundf(18.0 * sc)), 14, 28))
	active_mods_label.add_theme_color_override("font_color", Color(0.76, 0.86, 0.64))
	active_mods_label.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * sc)), 12, 23))
	UITheme.apply_display_font(modal_title, r)
	modal_title.add_theme_font_size_override("font_size", clampi(int(roundf(21.0 * sc)), 17, 30))
	modal_close.custom_minimum_size = Vector2(roundf(56.0 * sc), roundf(44.0 * sc))
	nation_lbl.text = r.get_term("nation", "Civilization")

	var mod_names: PackedStringArray = PackedStringArray()
	for m: Dictionary in r.loaded_mods:
		mod_names.append(str(m.get("name", m.get("id", "mod"))))
	active_mods_label.text = "Ruleset: " + " + ".join(mod_names)

	# Continue & Load Game buttons reflect all manual slots + rolling autosaves!
	var has_save: bool = AppState.has_autosave()
	var has_any: bool = AppState.has_any_save()
	continue_button.disabled = not has_save
	load_game_button.disabled = not has_any
	var cont_txt: String = "Continue"
	if has_save:
		var sum: Dictionary = AppState.get_autosave_summary()
		if not sum.is_empty() and not str(sum.get("nation_name", "")).is_empty():
			cont_txt = "Continue • %s (T%d)" % [str(sum["nation_name"]), int(sum["turn"])]
	IconLibrary.apply_button_icon(continue_button, _icons.get_icon("ic_play_continue"), m_ic_px, cont_txt, cont_txt, "Resume your latest campaign")
	IconLibrary.apply_button_icon(load_game_button, _icons.get_icon("btn_save"), m_ic_px, "Load Game", "Load Game", "Load manual save slots & rolling autosaves")

	var prev_sel: int = nation_option.selected
	nation_option.clear()
	_nation_ids.clear()
	var crest_px: int = clampi(int(roundf(26.0 * sc)), 20, 36)
	var keys: Array[String] = []
	for k: Variant in r.nations.keys():
		keys.append(str(k))
	keys.sort()
	for nid: String in keys:
		var ndef: Dictionary = r.get_nation(nid)
		_nation_ids.append(nid)
		var label_n: String = "%s (%s)" % [str(ndef.get("name", nid)), str(ndef.get("leader", ""))]
		var cr_tex: Texture2D = _structures.get_crest_texture(nid)
		if cr_tex != null and cr_tex.get_image() != null:
			var cimg: Image = cr_tex.get_image().duplicate() as Image
			if cimg != null:
				cimg.resize(crest_px, crest_px, Image.INTERPOLATE_LANCZOS)
				nation_option.add_icon_item(ImageTexture.create_from_image(cimg), label_n)
			else:
				nation_option.add_item(label_n)
		else:
			nation_option.add_item(label_n)
	if nation_option.item_count > 0:
		nation_option.selected = clampi(prev_sel if prev_sel >= 0 else 0, 0, nation_option.item_count - 1)

	map_type_option.clear()
	map_type_option.add_item("🌍 Continents (Balanced Land & Sea)")
	map_type_option.add_item("🗺 Pangaea (One Grand Landmass)")
	map_type_option.add_item("🏝 Archipelago (Islands & Naval)")
	map_type_option.add_item("⛰ Highlands (Mountains, Hills & Rivers)")
	map_type_option.selected = 0

	size_option.clear()
	size_option.add_item("Tiny Duel (16 × 12)")
	size_option.add_item("Small (22 × 16)")
	size_option.add_item("Medium (28 × 20)")
	size_option.add_item("Large (34 × 22)")
	size_option.selected = 1

	ai_option.clear()
	var max_ai: int = maxi(1, mini(7, _nation_ids.size() - 1))
	for i: int in range(1, max_ai + 1):
		ai_option.add_item("%d AI %s" % [i, "Rival" if i == 1 else "Rivals"])
	ai_option.selected = mini(2, ai_option.item_count - 1)

	skill_option.clear()
	skill_option.add_item("Novice (Relaxed)")
	skill_option.add_item("Standard (Balanced, Fair AI)")
	skill_option.add_item("Tactical (Focus Fire & Siege, Fair AI)")
	skill_option.selected = 1

	handicap_option.clear()
	handicap_option.add_item("None — 0% Fair Play")
	handicap_option.add_item("Rival Advantage (+20% Yields)")
	handicap_option.add_item("Emperor Advantage (+40% Yields)")
	handicap_option.selected = 0

	speed_option.clear()
	speed_option.add_item("Blitz (0.6× Fast Pacing)")
	speed_option.add_item("Standard (1.0× Balanced)")
	speed_option.add_item("Marathon (1.6× Epic)")
	speed_option.selected = 1

	turn_limit_option.clear()
	turn_limit_option.add_item("Endless (No Turn Limit)")
	turn_limit_option.add_item("50 Turns (Quick Match)")
	turn_limit_option.add_item("100 Turns (Standard Cap)")
	turn_limit_option.add_item("150 Turns (Long Cap)")
	turn_limit_option.add_item("200 Turns (Epic Cap)")
	turn_limit_option.selected = 0

	resources_option.clear()
	resources_option.add_item("Scarce Resources")
	resources_option.add_item("Standard Resources")
	resources_option.add_item("Abundant Resources")
	resources_option.selected = 1

	wrap_option.clear()
	wrap_option.add_item("Spherical World Wrap (All Edges)")
	wrap_option.add_item("Cylindrical Wrap (East–West)")
	wrap_option.add_item("Flat Map Borders (OFF)")
	wrap_option.selected = 0

	ruins_option.clear()
	ruins_option.add_item("Ancient Ruins Enabled")
	ruins_option.add_item("Ancient Ruins Disabled")
	ruins_option.selected = 0

	raiders_option.clear()
	var raider_name: String = str((r.config.get("raiders", {}) as Dictionary).get("name", "Wildland Raiders"))
	raiders_option.add_item("☠ %s Enabled (Camps & Bounties)" % raider_name)
	raiders_option.add_item("Peaceful Wildlands (No Raiders)")
	raiders_option.selected = 0

	var saved_preset: String = str(AppState.get_setting("last_difficulty_preset", "strategist"))
	apply_difficulty_preset(saved_preset, false)
	_rebuild_victory_toggles()
	_rebuild_mechanics_toggles()
	_rebuild_twists_toggles()
	select_setup_tab(_active_setup_tab)
	_update_nation_trait_preview()


func _rebuild_victory_toggles() -> void:
	for c: Node in victory_flow.get_children():
		victory_flow.remove_child(c)
		c.queue_free()
	var r: Ruleset = AppState.ruleset
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var sc: float = AppState.get_ui_scale()
	for vv: Variant in r.victories.values():
		var v: Dictionary = vv as Dictionary
		if not bool(v.get("enabled", true)):
			continue
		var vid: String = str(v.get("id", str(v.get("type", ""))))
		var vname: String = str(v.get("name", vid.capitalize()))
		var is_on: bool = not _disabled_victories.has(vid)
		var btn: Button = Button.new()
		btn.text = ("✅ " if is_on else "☐ ") + vname
		btn.custom_minimum_size = Vector2(roundf(138.0 * sc), roundf(34.0 * sc))
		btn.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * sc)), 11, 19))
		if is_on:
			UITheme.style_primary_button(btn, accent)
		btn.pressed.connect(func() -> void:
			if _disabled_victories.has(vid):
				_disabled_victories.erase(vid)
			else:
				_disabled_victories[vid] = true
			_rebuild_victory_toggles()
		)
		victory_flow.add_child(btn)


func _update_nation_trait_preview() -> void:
	if _nation_ids.is_empty():
		nation_trait_label.text = ""
		if _leader_portrait_frame != null:
			_leader_portrait_frame.visible = false
		return
	var r: Ruleset = AppState.ruleset
	var nid: String = _nation_ids[clampi(nation_option.selected, 0, _nation_ids.size() - 1)]
	var ndef: Dictionary = r.get_nation(nid)
	var sc: float = AppState.get_ui_scale()
	var civ_col: Color = Color.from_string(str(ndef.get("color", "#facc15")), Color(0.95, 0.76, 0.12))
	if _leader_portrait_frame != null and _leader_portrait_rect != null:
		var ptex: Texture2D = _portraits.get_leader_portrait(nid)
		if ptex != null:
			_leader_portrait_rect.texture = ptex
			var ppx: float = roundf(92.0 * sc)
			_leader_portrait_rect.custom_minimum_size = Vector2(ppx, ppx)
			var pfsb: StyleBoxFlat = StyleBoxFlat.new()
			pfsb.bg_color = civ_col.darkened(0.65)
			pfsb.border_color = civ_col
			pfsb.set_border_width_all(3)
			pfsb.set_corner_radius_all(8)
			pfsb.set_content_margin_all(2)
			_leader_portrait_frame.add_theme_stylebox_override("panel", pfsb)
			_leader_portrait_frame.visible = true
		else:
			_leader_portrait_frame.visible = false

	var sp_id: String = str(ndef.get("species_id", ""))
	var sp_name: String = str(r.get_species(sp_id).get("name", sp_id.capitalize())) if not sp_id.is_empty() else "Standard"
	var tagline: String = str(ndef.get("tagline", ""))
	var leader_title: String = str(ndef.get("leader_title", ""))
	var pers_title: String = str(ndef.get("personality_title", ""))
	var pers_desc: String = str(ndef.get("personality_desc", ""))
	var techs: PackedStringArray = PackedStringArray()
	for tv: Variant in ndef.get("starting_techs", []):
		techs.append(str(r.get_tech(str(tv)).get("name", str(tv).capitalize())))

	var lines: PackedStringArray = PackedStringArray()
	var l_sub: String = (", " + leader_title) if not leader_title.is_empty() else ""
	lines.append("👑 %s%s • %s%s" % [
		str(ndef.get("leader", "Leader")),
		l_sub,
		sp_name,
		(" — " + tagline) if not tagline.is_empty() else "",
	])
	if not pers_title.is_empty():
		lines.append("🎭 Personality: %s — %s" % [pers_title, pers_desc])

	var pros: Array = ndef.get("pros", []) as Array
	var cons: Array = ndef.get("cons", []) as Array
	if not pros.is_empty():
		var p_txt: PackedStringArray = PackedStringArray()
		for pv: Variant in pros:
			p_txt.append(str(pv))
		lines.append("✅ Pros: " + " • ".join(p_txt))
	else:
		var abs_fb: PackedStringArray = PackedStringArray()
		for av: Variant in ndef.get("abilities", []):
			abs_fb.append(str(av).replace("_", " ").replace(":", " "))
		if not abs_fb.is_empty():
			lines.append("✅ Traits: " + ", ".join(abs_fb))
	if not cons.is_empty():
		var c_txt: PackedStringArray = PackedStringArray()
		for cv: Variant in cons:
			c_txt.append(str(cv))
		lines.append("⚠ Cons: " + " • ".join(c_txt))

	var uniques: Array[Dictionary] = r.get_nation_unique_units(nid)
	for uu: Dictionary in uniques:
		var rep_id: String = str(uu.get("replaces_unit", ""))
		var rep_s: String = (" (replaces %s)" % str(r.get_unit(rep_id).get("name", rep_id))) if not rep_id.is_empty() else ""
		var req_t: String = str(uu.get("required_tech", ""))
		var req_s: String = (" @ %s" % str(r.get_tech(req_t).get("name", req_t))) if not req_t.is_empty() else ""
		var u_stat: String = "🏹%d(R%d)" % [int(uu.get("ranged_strength", 0)), int(uu.get("range", 1))] if int(uu.get("ranged_strength", 0)) > 0 else "⚔%d" % int(uu.get("strength", 0))
		var unote: String = str(uu.get("unique_note", ""))
		lines.append("⭐ Unique Unit: %s%s%s [%s, 🏃%d]%s" % [
			str(uu.get("name", uu.get("id", ""))), rep_s, req_s, u_stat, int(uu.get("moves", 2)),
			(" — " + unote) if not unote.is_empty() else "",
		])
	lines.append("📜 Starting Techs: " + (", ".join(techs) if not techs.is_empty() else "None"))
	nation_trait_label.text = "\n".join(lines)


func open_tutorial_modal(chapter_id: String = "basics") -> void:
	_clear_modal("📖 Tutorial & Icon Guide")
	TutorialCodex.populate_modal(
		modal_list,
		AppState.ruleset,
		chapter_id,
		AppState.get_ui_scale(),
		func(next_ch: String) -> void: open_tutorial_modal(next_ch),
		func() -> void: close_modal()
	)
	_configure_menu_modal_layout(false, 840.0)
	modal_backdrop.visible = true


func open_settings_modal() -> void:
	_clear_modal("⚙ Settings & UI Scale")
	var accent: Color = AppState.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var sc: float = AppState.get_ui_scale()

	var info: Label = Label.new()
	info.text = "Settings save automatically and apply across menus and matches."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_color_override("font_color", Color(0.78, 0.86, 0.96))
	modal_list.add_child(info)

	# UI Scale Presets (85% | 100% | 115% | 130%)
	var slbl: Label = Label.new()
	slbl.text = "🔎 UI Scale: %d%%" % int(roundf(sc * 100.0))
	slbl.add_theme_color_override("font_color", Color(0.98, 0.95, 0.84))
	modal_list.add_child(slbl)

	var scale_row: HFlowContainer = HFlowContainer.new()
	scale_row.add_theme_constant_override("h_separation", 8)
	scale_row.add_theme_constant_override("v_separation", 8)
	for preset: Array in [
		[0.85, "85%"],
		[1.00, "100%"],
		[1.15, "115%"],
		[1.30, "130%"],
	]:
		var sval: float = float(preset[0])
		var plbl: String = str(preset[1])
		var sb: Button = Button.new()
		sb.text = ("● " if absf(sc - sval) < 0.04 else "") + plbl
		sb.custom_minimum_size = Vector2(roundf(102.0 * sc), roundf(48.0 * sc))
		if absf(sc - sval) < 0.04:
			UITheme.style_primary_button(sb, accent)
		sb.pressed.connect(func() -> void:
			AppState.set_setting("ui_scale", sval)
			_apply_theme_and_options()
			open_settings_modal()
		)
		scale_row.add_child(sb)
	modal_list.add_child(scale_row)

	# HUD & Menu Primary Color customizer (Dark Walnut Leather & Gold-Leaf Cartouche)
	var cur_col_preset: String = str(AppState.get_setting("hud_color_preset", "walnut"))
	var cur_custom_hex: String = str(AppState.get_setting("hud_custom_color", "#382315"))
	var clbl: Label = Label.new()
	clbl.text = "🎨 HUD & Menu Primary Color (Dark Walnut Leather & Gold-Leaf Cartouche)"
	clbl.add_theme_color_override("font_color", Color(0.98, 0.95, 0.84))
	modal_list.add_child(clbl)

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
		cb.custom_minimum_size = Vector2(roundf(134.0 * sc), roundf(44.0 * sc))
		cb.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * sc)), 12, 22))
		var preview_col: Color = Color.from_string(phex, _get_menu_hud_primary_color()) if not phex.is_empty() else _get_menu_hud_primary_color()
		if is_sel_c:
			UITheme.style_primary_button(cb, accent)
		else:
			cb.add_theme_stylebox_override("normal", UITheme.make_button_stylebox(AppState.ruleset, preview_col, "normal", accent, sc))
		cb.pressed.connect(func() -> void:
			AppState.set_setting("hud_color_preset", pid)
			_apply_theme_and_options()
			open_settings_modal()
		)
		col_row.add_child(cb)
	modal_list.add_child(col_row)

	var hex_row: HBoxContainer = HBoxContainer.new()
	hex_row.add_theme_constant_override("separation", 8)
	var hex_edit: LineEdit = LineEdit.new()
	hex_edit.name = "MenuCustomHudColorInput"
	hex_edit.placeholder_text = "Custom Hex (e.g. #2a4b6c)"
	hex_edit.text = cur_custom_hex
	hex_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hex_edit.custom_minimum_size = Vector2(roundf(160.0 * sc), roundf(44.0 * sc))
	hex_row.add_child(hex_edit)
	var hex_apply: Button = Button.new()
	hex_apply.name = "MenuApplyCustomHudColorButton"
	hex_apply.text = "✓ Apply Hex"
	hex_apply.tooltip_text = "Apply custom #RRGGBB primary color to HUD & Menus"
	hex_apply.custom_minimum_size = Vector2(roundf(124.0 * sc), roundf(44.0 * sc))
	if cur_col_preset == "custom":
		UITheme.style_primary_button(hex_apply, accent)
	hex_apply.pressed.connect(func() -> void:
		var raw_hx: String = hex_edit.text.strip_edges()
		if not raw_hx.begins_with("#"):
			raw_hx = "#" + raw_hx
		if Color.html_is_valid(raw_hx):
			AppState.set_setting("hud_custom_color", raw_hx)
			AppState.set_setting("hud_color_preset", "custom")
			_apply_theme_and_options()
			open_settings_modal()
	)
	hex_row.add_child(hex_apply)
	modal_list.add_child(hex_row)

	var aud_hdr: Label = Label.new()
	aud_hdr.text = "🔊 Audio Mixer (Master • Orchestral Music • City Founded Bell)"
	aud_hdr.add_theme_color_override("font_color", Color(0.98, 0.95, 0.84))
	modal_list.add_child(aud_hdr)
	for a_row_def: Array in [
		["master_volume", "🔊 Master", 0.85, "Overall audio loudness"],
		["music_volume", "🎵 Music", 0.65, "Grand Imperial Orchestra music (Main Menu & Eras)"],
		["sfx_volume", "🏰 City Bell", 0.85, "Bronze settlement bell & war drum when founding a city"],
	]:
		var akey: String = str(a_row_def[0])
		var albl_txt: String = str(a_row_def[1])
		var adef: float = float(a_row_def[2])
		var atip: String = str(a_row_def[3])
		var cur_v: float = clampf(float(AppState.get_setting(akey, adef)), 0.0, 1.0)
		if akey == "sfx_volume" and not bool(AppState.get_setting("sfx_enabled", true)):
			cur_v = 0.0
		var arow: HBoxContainer = HBoxContainer.new()
		arow.add_theme_constant_override("separation", 8)
		var albl: Label = Label.new()
		albl.text = albl_txt
		albl.custom_minimum_size = Vector2(roundf(128.0 * sc), 0)
		albl.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
		arow.add_child(albl)
		var slider: HSlider = HSlider.new()
		slider.name = "MenuAudioSlider_" + akey
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = 5.0
		slider.value = roundf(cur_v * 100.0)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size = Vector2(roundf(180.0 * sc), roundf(34.0 * sc))
		slider.tooltip_text = atip
		arow.add_child(slider)
		var pct_lbl: Label = Label.new()
		pct_lbl.text = "%d%%" % int(roundf(cur_v * 100.0))
		pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pct_lbl.custom_minimum_size = Vector2(roundf(54.0 * sc), 0)
		pct_lbl.add_theme_color_override("font_color", accent if cur_v > 0.001 else Color(0.58, 0.64, 0.74))
		arow.add_child(pct_lbl)
		slider.value_changed.connect(func(v: float) -> void:
			var nv: float = clampf(v / 100.0, 0.0, 1.0)
			pct_lbl.text = "%d%%" % int(roundf(v))
			pct_lbl.add_theme_color_override("font_color", accent if nv > 0.001 else Color(0.58, 0.64, 0.74))
			AppState.set_setting(akey, nv)
		)
		slider.drag_ended.connect(func(val_changed: bool) -> void:
			if val_changed and akey == "sfx_volume":
				var ad_p: Node = get_node_or_null("/root/AudioDirector")
				if ad_p != null:
					ad_p.call("play_sfx", "found")
		)
		modal_list.add_child(arow)

	var red_mot: bool = bool(AppState.get_setting("reduce_motion", false))
	var mot_btn: Button = _make_setting_btn(
		"✨ Reduce Motion: %s" % ("ON" if red_mot else "OFF"),
		red_mot, accent,
		func() -> void:
			AppState.set_setting("reduce_motion", not red_mot)
			open_settings_modal(),
		"Freeze ocean shimmer, campfire sparks & trade caravan animations"
	)
	mot_btn.name = "MenuReduceMotionToggleBtn"
	modal_list.add_child(mot_btn)

	var two_tap: bool = bool(AppState.get_setting("two_tap_move", true))
	var tap_btn: Button = _make_setting_btn(
		"👆 2-Tap Move: %s" % ("ON" if two_tap else "OFF"),
		two_tap, accent,
		func() -> void:
			AppState.set_setting("two_tap_move", not two_tap)
			open_settings_modal(),
		"Tap once to preview path, tap again to move" if two_tap else "Units move immediately on first tap"
	)
	modal_list.add_child(tap_btn)

	var strict_u: bool = bool(AppState.get_setting("strict_undo", false))
	var undo_btn: Button = _make_setting_btn(
		"↶ Strict Undo: %s" % ("ON" if strict_u else "OFF"),
		strict_u, Color(0.88, 0.36, 0.24),
		func() -> void:
			AppState.set_setting("strict_undo", not strict_u)
			open_settings_modal(),
		"Undo locked after combat or exploring fog" if strict_u else "Undo allowed freely within current turn"
	)
	modal_list.add_child(undo_btn)

	var cur_ai_spd: String = str(AppState.get_setting("ai_turn_speed", "normal"))
	var spd_hdr: Label = Label.new()
	spd_hdr.text = "AI Turn Speed"
	spd_hdr.add_theme_color_override("font_color", Color(0.98, 0.90, 0.56))
	modal_list.add_child(spd_hdr)
	var spd_row: HFlowContainer = HFlowContainer.new()
	spd_row.add_theme_constant_override("h_separation", 8)
	spd_row.add_theme_constant_override("v_separation", 6)
	for sp_item: Array in [
		["normal", "1× Normal", "Standard AI turn pacing with full visible animations"],
		["fast", "⚡ 2× Fast", "Double-speed AI turns"],
		["instant", "⏩ Instant", "Skip non-player AI turn delays; combat involving you still animates"],
	]:
		var sid: String = str(sp_item[0])
		var sb: Button = Button.new()
		var parsed_sp: Dictionary = _icons.extract_leading_icon(str(sp_item[1]))
		var clean_sp: String = ("● " if cur_ai_spd == sid else "") + str(parsed_sp.get("text", str(sp_item[1])))
		IconLibrary.apply_button_icon(sb, parsed_sp.get("tex", null) as Texture2D, clampi(int(roundf(18.0 * sc)), 14, 24), clean_sp, ("● " if cur_ai_spd == sid else "") + str(sp_item[1]), str(sp_item[2]))
		sb.custom_minimum_size = Vector2(roundf(126.0 * sc), roundf(46.0 * sc))
		if cur_ai_spd == sid:
			UITheme.style_primary_button(sb, accent)
		sb.pressed.connect(func() -> void:
			AppState.set_setting("ai_turn_speed", sid)
			open_settings_modal()
		)
		spd_row.add_child(sb)
	modal_list.add_child(spd_row)

	var hap_on: bool = bool(AppState.get_setting("haptics_enabled", true))
	var hap_btn: Button = _make_setting_btn(
		"⚙ Haptics: %s" % ("ON" if hap_on else "OFF"),
		hap_on, accent,
		func() -> void:
			AppState.set_setting("haptics_enabled", not hap_on)
			if not hap_on:
				AppState.trigger_haptic(18, 0.6)
			open_settings_modal(),
		"Tactile vibration for taps, combat impacts & city founding"
	)
	hap_btn.name = "MenuHapticsToggleBtn"
	modal_list.add_child(hap_btn)

	var cur_grid: String = str(AppState.get_setting("map_grid_mode", "subtle"))
	var grid_hdr: Label = Label.new()
	grid_hdr.text = "Map Hex Grid Overlay"
	grid_hdr.add_theme_color_override("font_color", Color(0.98, 0.90, 0.56))
	modal_list.add_child(grid_hdr)
	var grid_row: HFlowContainer = HFlowContainer.new()
	grid_row.add_theme_constant_override("h_separation", 8)
	grid_row.add_theme_constant_override("v_separation", 6)
	for g_item: Array in [
		["off", "Off", "Hide map hex borders for pure seamless landscape"],
		["subtle", "Subtle", "Ultra-light cartographic grid (default)"],
		["crisp", "Crisp", "Clear tactical hex borders across all land & sea tiles"],
	]:
		var gid: String = str(g_item[0])
		var gb: Button = Button.new()
		gb.name = "MenuMapGridBtn_" + gid
		gb.text = ("● " if cur_grid == gid else "") + str(g_item[1])
		gb.tooltip_text = str(g_item[2])
		gb.custom_minimum_size = Vector2(roundf(122.0 * sc), roundf(46.0 * sc))
		if cur_grid == gid:
			UITheme.style_primary_button(gb, accent)
		gb.pressed.connect(func() -> void:
			AppState.set_setting("map_grid_mode", gid)
			open_settings_modal()
		)
		grid_row.add_child(gb)
	modal_list.add_child(grid_row)

	var done_btn: Button = Button.new()
	IconLibrary.apply_button_icon(done_btn, _icons.get_icon("ic_check"), clampi(int(roundf(18.0 * sc)), 14, 24), "Done", "✓ Done")
	done_btn.custom_minimum_size = Vector2(0, roundf(48.0 * sc))
	done_btn.pressed.connect(close_modal)
	modal_list.add_child(done_btn)
	_configure_menu_modal_layout(false, 740.0)
	modal_backdrop.visible = true


func _make_setting_btn(label_txt: String, active: bool, accent: Color, cb: Callable, tip: String = "") -> Button:
	var btn: Button = Button.new()
	_icons.apply_auto_button_icon(btn, label_txt, clampi(int(roundf(18.0 * AppState.get_ui_scale())), 14, 24), tip)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(0, roundf(46.0 * AppState.get_ui_scale()))
	if active:
		UITheme.style_primary_button(btn, accent)
	btn.pressed.connect(cb)
	return btn


func open_load_game_modal() -> void:
	## Main Menu Load Screen showing Manual Save Slots (1–4) + 3-Turn Rolling Autosaves.
	_clear_modal("💾 Load Saved Campaign")
	var accent: Color = AppState.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var sc: float = AppState.get_ui_scale()
	var entries: Array[Dictionary] = AppState.list_save_entries()

	var hdr1: Label = Label.new()
	hdr1.text = "MANUAL SAVE SLOTS (1–4)"
	hdr1.add_theme_color_override("font_color", Color(0.98, 0.90, 0.56))
	modal_list.add_child(hdr1)

	var found_manual: int = 0
	for e: Dictionary in entries:
		if str(e.get("kind", "")) != "manual" or not bool(e.get("exists", false)):
			continue
		found_manual += 1
		modal_list.add_child(_build_save_entry_row(e, accent, sc))
	if found_manual == 0:
		var empty_m: Label = Label.new()
		empty_m.text = " • No manual save slots stored yet. Save anytime inside ☰ Game Menu → 💾 Save / Load."
		empty_m.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_m.add_theme_color_override("font_color", Color(0.74, 0.82, 0.92))
		modal_list.add_child(empty_m)

	var hdr2: Label = Label.new()
	hdr2.text = "🕒 3-TURN ROLLING AUTOSAVE HISTORY"
	hdr2.add_theme_color_override("font_color", Color(0.98, 0.90, 0.56))
	modal_list.add_child(hdr2)

	var found_auto: int = 0
	for e: Dictionary in entries:
		if str(e.get("kind", "")) != "autosave" or not bool(e.get("exists", false)):
			continue
		found_auto += 1
		modal_list.add_child(_build_save_entry_row(e, accent, sc))
	if found_auto == 0:
		var empty_a: Label = Label.new()
		empty_a.text = " • No rolling autosaves found yet."
		empty_a.add_theme_color_override("font_color", Color(0.74, 0.82, 0.92))
		modal_list.add_child(empty_a)

	var close_btn: Button = Button.new()
	close_btn.text = "✕ Close"
	close_btn.custom_minimum_size = Vector2(0, roundf(46.0 * sc))
	close_btn.pressed.connect(close_modal)
	modal_list.add_child(close_btn)
	_configure_menu_modal_layout(true, 700.0)
	modal_backdrop.visible = true


func _build_save_entry_row(e: Dictionary, accent: Color, sc: float) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var spath: String = str(e["path"])
	var mod_match: bool = bool(e.get("mod_match", true))
	var missing_mods: Array = e.get("missing_mods", []) as Array
	var mods_str: String = str(e.get("mods", ""))
	var mod_tag: String = ""
	if not missing_mods.is_empty():
		mod_tag = " • ⚠ Missing: %s" % ", ".join(missing_mods)
	elif not mod_match:
		mod_tag = " • ⚠ Mods: %s" % mods_str
	elif not mods_str.is_empty():
		mod_tag = " • %s" % mods_str
	var load_btn: Button = Button.new()
	load_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	load_btn.custom_minimum_size = Vector2(0, roundf(62.0 * sc))
	load_btn.text = "%s — %s • Turn %d • %d Cities\n   Map %s%s • %s" % [
		str(e["title"]),
		str(e.get("nation_name", "Empire")),
		int(e.get("turn", 1)),
		int(e.get("city_count", 0)),
		str(e.get("map_size", "")),
		mod_tag,
		str(e.get("saved_at", "")),
	]
	if not missing_mods.is_empty():
		UITheme.style_primary_button(load_btn, Color(0.84, 0.30, 0.24))
	elif not mod_match:
		UITheme.style_primary_button(load_btn, Color(0.92, 0.62, 0.16))
	else:
		UITheme.style_primary_button(load_btn, accent)
	load_btn.pressed.connect(func() -> void:
		_request_load_save_path(spath)
	)
	row.add_child(load_btn)

	var del_btn: Button = Button.new()
	del_btn.text = "🗑"
	del_btn.custom_minimum_size = Vector2(roundf(52.0 * sc), roundf(62.0 * sc))
	del_btn.pressed.connect(func() -> void:
		AppState.delete_save(spath)
		_apply_theme_and_options()
		open_load_game_modal()
	)
	row.add_child(del_btn)
	return row


func _request_load_save_path(spath: String) -> void:
	var compat: Dictionary = AppState.check_save_mod_compatibility(spath)
	if not bool(compat.get("ok", false)):
		return
	var missing: Array = compat.get("missing_mods", []) as Array
	if bool(compat.get("matches", true)) and missing.is_empty():
		if AppState.load_saved_game(spath):
			get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")
		return
	_open_save_mod_mismatch_modal(spath, compat)


func _open_save_mod_mismatch_modal(spath: String, compat: Dictionary) -> void:
	_clear_modal("⚠ Mod Profile Mismatch")
	var accent: Color = AppState.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var sc: float = AppState.get_ui_scale()
	var saved_ids: Array = compat.get("saved_mod_ids", []) as Array
	var cur_ids: Array = compat.get("current_mod_ids", []) as Array
	var missing: Array = compat.get("missing_mods", []) as Array

	var msg: Label = Label.new()
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.add_theme_color_override("font_color", Color(0.94, 0.96, 0.99))
	if not missing.is_empty():
		msg.text = "This save requires mod(s) that are not currently installed:\n• Missing: %s\n• Saved Profile: %s\n• Active Profile: %s" % [
			", ".join(missing), ", ".join(saved_ids), ", ".join(cur_ids)
		]
	else:
		msg.text = "This save was created with a different mod profile.\n• Saved Profile: %s\n• Active Profile: %s\nSwitch to the saved mod profile in 1 tap so units, techs, and assets match?" % [
			", ".join(saved_ids), ", ".join(cur_ids)
		]
	modal_list.add_child(msg)

	if missing.is_empty():
		var sw_btn: Button = Button.new()
		sw_btn.name = "SwitchModsAndLoadBtn"
		sw_btn.text = "✓ Switch Mods & Load"
		sw_btn.custom_minimum_size = Vector2(0, roundf(48.0 * sc))
		UITheme.style_primary_button(sw_btn, accent)
		sw_btn.pressed.connect(func() -> void:
			var res: Dictionary = AppState.load_saved_game_with_mod_sync(spath, true)
			if bool(res.get("ok", false)):
				get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")
		)
		modal_list.add_child(sw_btn)

	var anyway_btn: Button = Button.new()
	anyway_btn.text = "Load With Current Mods Anyway"
	anyway_btn.custom_minimum_size = Vector2(0, roundf(44.0 * sc))
	anyway_btn.pressed.connect(func() -> void:
		if AppState.load_saved_game(spath):
			get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")
	)
	modal_list.add_child(anyway_btn)

	var back_btn: Button = Button.new()
	back_btn.text = "← Back"
	back_btn.custom_minimum_size = Vector2(0, roundf(44.0 * sc))
	back_btn.pressed.connect(open_load_game_modal)
	modal_list.add_child(back_btn)
	_configure_menu_modal_layout(true, 620.0)
	modal_backdrop.visible = true


func _on_quick_play_pressed() -> void:
	var nation_id: String = _nation_ids[0] if not _nation_ids.is_empty() else ""
	var ai_count: int = mini(2, maxi(1, _nation_ids.size() - 1))
	AppState.start_new_game(nation_id, 22, 16, 0, ai_count, {
		"ai_skill": "standard",
		"ai_handicap_pct": 0,
		"difficulty_preset": "strategist",
		"adaptive_difficulty": false,
		"speed_multiplier": 1.0,
		"turn_limit": 0,
		"map_type": "continents",
		"resource_density": "standard",
		"wrap_x": true,
		"wrap_y": true,
		"enable_ruins": true,
		"enable_raiders": true,
		"enabled_mechanics": _enabled_mechanics.duplicate(true),
		"campaign_twists": {},
	})
	get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")


func _on_guided_tutorial_pressed() -> void:
	var nation_id: String = _nation_ids[0] if not _nation_ids.is_empty() else ""
	AppState.start_guided_tutorial_game(nation_id)
	get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")


func _on_play_pressed() -> void:
	var nation_id: String = _nation_ids[nation_option.selected] if (nation_option.selected >= 0 and nation_option.selected < _nation_ids.size()) else ""
	var map_sz: Vector2i = MAP_SIZES[clampi(size_option.selected, 0, MAP_SIZES.size() - 1)]
	var ai_count: int = clampi(ai_option.selected + 1, 1, maxi(1, _nation_ids.size() - 1))
	var seed_txt: String = seed_input.text.strip_edges()
	var custom_seed: int = int(seed_txt) if (not seed_txt.is_empty() and seed_txt.is_valid_int()) else 0
	var disabled_list: Array[String] = []
	for dvid: Variant in _disabled_victories.keys():
		disabled_list.append(str(dvid))
	var match_cfg: Dictionary = {
		"ai_skill": AI_SKILLS[clampi(skill_option.selected, 0, AI_SKILLS.size() - 1)],
		"ai_handicap_pct": AI_HANDICAPS[clampi(handicap_option.selected, 0, AI_HANDICAPS.size() - 1)],
		"difficulty_preset": _active_difficulty_preset,
		"adaptive_difficulty": _active_difficulty_preset == "adaptive",
		"speed_multiplier": SPEED_MULTS[clampi(speed_option.selected, 0, SPEED_MULTS.size() - 1)],
		"turn_limit": TURN_LIMITS[clampi(turn_limit_option.selected, 0, TURN_LIMITS.size() - 1)],
		"map_type": MAP_TYPES[clampi(map_type_option.selected, 0, MAP_TYPES.size() - 1)],
		"resource_density": RESOURCE_DENSITIES[clampi(resources_option.selected, 0, RESOURCE_DENSITIES.size() - 1)],
		"wrap_x": wrap_option.selected != 2,
		"wrap_y": wrap_option.selected == 0,
		"enable_ruins": ruins_option.selected == 0,
		"enable_raiders": raiders_option.selected == 0,
		"disabled_victory_ids": disabled_list,
		"enabled_mechanics": _enabled_mechanics.duplicate(true),
		"campaign_twists": _campaign_twists.duplicate(true),
	}
	AppState.start_new_game(nation_id, map_sz.x, map_sz.y, custom_seed, ai_count, match_cfg)
	get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")


func _on_continue_pressed() -> void:
	_request_load_save_path(AppState.AUTOSAVE_PATH)


func _on_mods_pressed() -> void:
	get_tree().change_scene_to_file("res://src/ui/mods_screen.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()


# ==============================================================================
# MAIN MENU EVENT CHRONICLE GALLERY (Locked Mysterious Titles -> Full-Screen Lore)
# ==============================================================================

static func _rarity_color(rarity: String) -> Color:
	match rarity:
		"mythic":
			return Color(1.0, 0.78, 0.18)
		"rare":
			return Color(0.76, 0.48, 1.0)
		"uncommon":
			return Color(0.28, 0.76, 0.96)
		_:
			return Color(0.76, 0.66, 0.48)


static func _rarity_badge_text(rarity: String) -> String:
	match rarity:
		"mythic":
			return "✦ MYTHIC"
		"rare":
			return "◆ RARE"
		"uncommon":
			return "◇ UNCOMMON"
		_:
			return "• COMMON"


func open_event_gallery_modal(rarity_filter: String = "all") -> void:
	var r: Ruleset = AppState.ruleset
	var sc: float = AppState.get_ui_scale()
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var all_events: Array[Dictionary] = r.get_all_cinematic_events()

	var discovered_total: int = 0
	var counts_by_rar: Dictionary = {"common": 0, "uncommon": 0, "rare": 0, "mythic": 0}
	var disc_by_rar: Dictionary = {"common": 0, "uncommon": 0, "rare": 0, "mythic": 0}
	for ev: Dictionary in all_events:
		var eid: String = str(ev.get("id", ""))
		var rar: String = str(ev.get("rarity", "common"))
		counts_by_rar[rar] = int(counts_by_rar.get(rar, 0)) + 1
		if AppState.is_event_discovered(eid):
			discovered_total += 1
			disc_by_rar[rar] = int(disc_by_rar.get(rar, 0)) + 1

	_clear_modal("📜 Royal Archives  •  %d / %d Events Discovered" % [discovered_total, all_events.size()])

	# 2-Tab Archive Switcher: Event Chronicle | Hall of Fame
	var arch_tabs: HBoxContainer = HBoxContainer.new()
	arch_tabs.name = "ArchiveModeTabs"
	arch_tabs.add_theme_constant_override("separation", 8)
	var hof_sum: Dictionary = AppState.get_hall_of_fame_summary()
	var ev_tab_b: Button = Button.new()
	ev_tab_b.name = "ArchiveTab_events"
	ev_tab_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ev_tab_b.custom_minimum_size = Vector2(0.0, roundf(36.0 * sc))
	IconLibrary.apply_button_icon(ev_tab_b, _icons.get_icon("ic_chronicle"), clampi(int(roundf(16.0 * sc)), 14, 22), "Event Chronicle (%d/%d)" % [discovered_total, all_events.size()], "Event Chronicle")
	UITheme.style_primary_button(ev_tab_b, accent)
	arch_tabs.add_child(ev_tab_b)
	var hof_tab_b: Button = Button.new()
	hof_tab_b.name = "ArchiveTab_hall_of_fame"
	hof_tab_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hof_tab_b.custom_minimum_size = Vector2(0.0, roundf(36.0 * sc))
	IconLibrary.apply_button_icon(hof_tab_b, _icons.get_icon("ic_trophy"), clampi(int(roundf(16.0 * sc)), 14, 22), "Hall of Fame (%d)" % int(hof_sum["total"]), "Hall of Fame")
	hof_tab_b.pressed.connect(open_hall_of_fame_modal)
	arch_tabs.add_child(hof_tab_b)
	modal_list.add_child(arch_tabs)

	# Compact discovery banner & rarity breakdown
	var summary_lbl: Label = Label.new()
	summary_lbl.name = "GallerySummaryLabel"
	summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 11, 20))
	summary_lbl.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
	summary_lbl.text = "Encounter legendary events across campaigns to reveal their portraits & record how YOUR ruler answered history.  Common %d/%d  •  Uncommon %d/%d  •  Rare %d/%d  •  ✦ Mythic %d/%d" % [
		int(disc_by_rar["common"]), int(counts_by_rar["common"]),
		int(disc_by_rar["uncommon"]), int(counts_by_rar["uncommon"]),
		int(disc_by_rar["rare"]), int(counts_by_rar["rare"]),
		int(disc_by_rar["mythic"]), int(counts_by_rar["mythic"]),
	]
	modal_list.add_child(summary_lbl)

	# Filter chips
	var filter_row: HFlowContainer = HFlowContainer.new()
	filter_row.name = "GalleryFilterRow"
	filter_row.add_theme_constant_override("h_separation", 6)
	filter_row.add_theme_constant_override("v_separation", 5)
	var gic_px: int = clampi(int(roundf(16.0 * sc)), 13, 22)
	for fdef: Array in [
		["all", "All (%d)" % all_events.size(), "ic_list"],
		["unlocked", "Unlocked (%d)" % discovered_total, "ic_check"],
		["common", "Common", "ic_policies"],
		["uncommon", "Uncommon", "ic_chronicle"],
		["rare", "Rare", "star"],
		["mythic", "Mythic", "ic_wonder"],
	]:
		var fid: String = str(fdef[0])
		var flbl: String = str(fdef[1])
		var fic: String = str(fdef[2])
		var fb: Button = Button.new()
		fb.name = "GalleryFilter_" + fid
		var ft_lbl: String = ("● " if rarity_filter == fid else "") + flbl
		IconLibrary.apply_button_icon(fb, _icons.get_icon(fic), gic_px, ft_lbl, ft_lbl)
		fb.custom_minimum_size = Vector2(roundf(104.0 * sc), roundf(34.0 * sc))
		fb.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * sc)), 10, 18))
		if rarity_filter == fid:
			UITheme.style_primary_button(fb, accent if fid != "mythic" else _rarity_color("mythic"))
		fb.pressed.connect(func() -> void: open_event_gallery_modal(fid))
		filter_row.add_child(fb)
	modal_list.add_child(filter_row)

	# Filter & sort events (unlocked first within rarity order so discoveries shine!)
	var rar_rank: Dictionary = {"mythic": 0, "rare": 1, "uncommon": 2, "common": 3}
	var filtered: Array[Dictionary] = []
	for ev: Dictionary in all_events:
		var eid: String = str(ev.get("id", ""))
		var rar: String = str(ev.get("rarity", "common"))
		var is_disc: bool = AppState.is_event_discovered(eid)
		if rarity_filter == "unlocked" and not is_disc:
			continue
		if rarity_filter in ["common", "uncommon", "rare", "mythic"] and rar != rarity_filter:
			continue
		filtered.append(ev)
	filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: bool = AppState.is_event_discovered(str(a.get("id", "")))
		var db: bool = AppState.is_event_discovered(str(b.get("id", "")))
		if da != db:
			return da
		var ra: int = int(rar_rank.get(str(a.get("rarity", "common")), 3))
		var rb: int = int(rar_rank.get(str(b.get("rarity", "common")), 3))
		if ra != rb:
			return ra < rb
		return str(a.get("mysterious_title", a.get("title", ""))) < str(b.get("mysterious_title", b.get("title", "")))
	)

	if filtered.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "No events discovered in this category yet — play past Turn 20 across different maps & difficulties to unlock rare & mythic events!"
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_color_override("font_color", Color(0.84, 0.84, 0.78))
		modal_list.add_child(empty_lbl)
	else:
		var vp_gal_w: float = get_viewport().get_visible_rect().size.x if (is_inside_tree() and get_viewport() != null and get_viewport().get_visible_rect().size.x > 100.0) else 1280.0
		var gal_cols: int = 3 if (vp_gal_w - 160.0) >= roundf(630.0 * sc) else 2
		var gal_card_min_w: float = minf(roundf(200.0 * sc), maxf(130.0, (vp_gal_w - 180.0) / float(gal_cols) - 16.0))
		var grid: GridContainer = GridContainer.new()
		grid.name = "EventGalleryGrid"
		grid.columns = gal_cols
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)

		for ev: Dictionary in filtered:
			var eid: String = str(ev.get("id", ""))
			var rar: String = str(ev.get("rarity", "common"))
			var rcol: Color = _rarity_color(rar)
			var is_disc: bool = AppState.is_event_discovered(eid)
			var myst_name: String = str(ev.get("mysterious_title", ev.get("title", eid)))
			var rec: Dictionary = AppState.get_event_chronicle_entry(eid) if is_disc else {}

			var tile_btn: Button = Button.new()
			tile_btn.name = "GalleryCard_" + eid
			tile_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tile_btn.custom_minimum_size = Vector2(gal_card_min_w, roundf(188.0 * sc) if is_disc else roundf(118.0 * sc))
			tile_btn.clip_contents = true
			var sb: StyleBoxFlat = StyleBoxFlat.new()
			sb.bg_color = Color(0.16, 0.11, 0.07, 0.94) if is_disc else Color(0.095, 0.068, 0.045, 0.88)
			sb.border_color = rcol if is_disc else Color(rcol.r, rcol.g, rcol.b, 0.45)
			sb.set_border_width_all(0)
			sb.border_width_left = 3 if (is_disc or rar == "mythic") else 2
			sb.border_width_bottom = 1
			sb.set_corner_radius_all(6)
			sb.set_content_margin_all(8)
			var sb_hi: StyleBoxFlat = sb.duplicate() as StyleBoxFlat
			sb_hi.bg_color = sb.bg_color.lightened(0.09)
			sb_hi.border_color = rcol.lightened(0.18)
			tile_btn.add_theme_stylebox_override("normal", sb)
			tile_btn.add_theme_stylebox_override("hover", sb_hi)
			tile_btn.add_theme_stylebox_override("pressed", sb_hi)
			tile_btn.add_theme_stylebox_override("focus", sb_hi)

			var vb: VBoxContainer = VBoxContainer.new()
			vb.set_anchors_preset(Control.PRESET_FULL_RECT)
			vb.offset_left = 8
			vb.offset_top = 8
			vb.offset_right = -8
			vb.offset_bottom = -8
			vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_theme_constant_override("separation", 5)

			var top_row: HBoxContainer = HBoxContainer.new()
			top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var rar_lbl: Label = Label.new()
			rar_lbl.text = _icons.strip_emojis(_rarity_badge_text(rar))
			rar_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(10.5 * sc)), 9, 15))
			rar_lbl.add_theme_color_override("font_color", rcol)
			rar_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top_row.add_child(rar_lbl)
			var sp_top: Control = Control.new()
			sp_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sp_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top_row.add_child(sp_top)
			var st_tex: Texture2D = _icons.get_icon("ic_check" if is_disc else "ic_lock")
			if st_tex != null:
				top_row.add_child(IconLibrary.make_icon_rect(st_tex, clampi(int(roundf(13.0 * sc)), 11, 18)))
			var st_lbl: Label = Label.new()
			st_lbl.text = "UNLOCKED" if is_disc else "LOCKED"
			st_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(10.0 * sc)), 9, 14))
			st_lbl.add_theme_color_override("font_color", Color(0.56, 0.94, 0.66) if is_disc else Color(0.68, 0.62, 0.54))
			st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top_row.add_child(st_lbl)
			vb.add_child(top_row)

			if is_disc:
				# Unlocked: Full hand-inked portrait (or Hero silhouette) + revealed title + personal campaign stamp!
				var p_center: CenterContainer = CenterContainer.new()
				p_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var p_frame: PanelContainer = PanelContainer.new()
				p_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var psb: StyleBoxFlat = StyleBoxFlat.new()
				psb.bg_color = Color(0.08, 0.055, 0.035, 0.92)
				psb.border_color = rcol
				psb.set_border_width_all(0)
				psb.border_width_bottom = 2
				psb.set_corner_radius_all(6)
				psb.set_content_margin_all(2)
				p_frame.add_theme_stylebox_override("panel", psb)
				var is_h_ev: bool = bool(ev.get("is_hero_arrival", false))
				var p_tex: Texture2D = null
				if is_h_ev:
					p_tex = _portraits.get_hero_portrait(str(ev.get("hero_id", rec.get("hero_id", ""))))
				if p_tex == null:
					p_tex = _portraits.get_portrait(str(ev.get("actor_id", rec.get("actor_id", ""))))
				var tr: TextureRect = TextureRect.new()
				tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
				tr.texture = p_tex
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if is_h_ev else TextureRect.STRETCH_KEEP_ASPECT_COVERED
				var p_px: float = roundf(88.0 * sc)
				tr.custom_minimum_size = Vector2(p_px, p_px)
				p_frame.add_child(tr)
				p_center.add_child(p_frame)
				vb.add_child(p_center)

				var t_lbl: Label = Label.new()
				t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				t_lbl.text = str(ev.get("title", myst_name))
				t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				t_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 11, 20))
				t_lbl.add_theme_color_override("font_color", Color(0.99, 0.94, 0.80))
				vb.add_child(t_lbl)

				var stamp_lbl: Label = Label.new()
				stamp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				stamp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				stamp_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(11.0 * sc)), 9, 15))
				stamp_lbl.add_theme_color_override("font_color", Color(0.86, 0.78, 0.62))
				stamp_lbl.text = "T%d • %s • Tap to Relive" % [int(rec.get("turn", 1)), str(rec.get("nation_name", "Realm"))]
				vb.add_child(stamp_lbl)

				tile_btn.tooltip_text = "Relive '%s' — click to open Full-Screen Chronicle" % str(ev.get("title", myst_name))
				tile_btn.pressed.connect(func() -> void: open_chronicle_cinematic_modal(eid))
			else:
				# Locked: rarity-distinct cartographic emblem + mysterious title + atmospheric whisper (zero spoilers!)
				var lock_ic_id: String = "ic_wonder" if rar == "mythic" else ("ic_chronicle" if rar == "rare" else ("btn_explore" if rar == "uncommon" else "ic_lock"))
				var whisper_txt: String = "MYTHIC PROPHECY" if rar == "mythic" else ("RARE LEGEND" if rar == "rare" else ("HIDDEN OMEN" if rar == "uncommon" else "UNEXPLORED CHRONICLE"))
				var lock_tex: Texture2D = _icons.get_icon(lock_ic_id)
				if lock_tex != null:
					var l_center: CenterContainer = CenterContainer.new()
					l_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
					var med_panel: PanelContainer = PanelContainer.new()
					med_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
					var msb: StyleBoxFlat = StyleBoxFlat.new()
					msb.bg_color = Color(rcol.r * 0.14, rcol.g * 0.11, rcol.b * 0.08, 0.72)
					msb.border_color = Color(rcol.r, rcol.g, rcol.b, 0.48)
					msb.set_border_width_all(1)
					msb.set_corner_radius_all(22)
					msb.set_content_margin_all(7)
					med_panel.add_theme_stylebox_override("panel", msb)
					var l_rect: TextureRect = IconLibrary.make_icon_rect(lock_tex, clampi(int(roundf(28.0 * sc)), 22, 36))
					l_rect.modulate = Color(rcol.r, rcol.g, rcol.b, 0.90)
					med_panel.add_child(l_rect)
					l_center.add_child(med_panel)
					vb.add_child(l_center)
				else:
					var lock_icon: Label = Label.new()
					lock_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
					lock_icon.text = whisper_txt
					lock_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
					lock_icon.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * sc)), 11, 18))
					lock_icon.add_theme_color_override("font_color", Color(rcol.r, rcol.g, rcol.b, 0.78))
					vb.add_child(lock_icon)

				var m_lbl: Label = Label.new()
				m_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				m_lbl.text = "“%s”" % myst_name
				m_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				m_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				m_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 11, 19))
				m_lbl.add_theme_color_override("font_color", Color(0.92, 0.87, 0.76))
				vb.add_child(m_lbl)

				var w_lbl: Label = Label.new()
				w_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				w_lbl.text = whisper_txt
				w_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				w_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(9.5 * sc)), 9, 13))
				w_lbl.add_theme_color_override("font_color", Color(rcol.r, rcol.g, rcol.b, 0.62))
				vb.add_child(w_lbl)

				tile_btn.disabled = true
				tile_btn.tooltip_text = "Unencountered Mystery — discover this event in a campaign to unlock its portrait & your chronicle"

			tile_btn.add_child(vb)
			grid.add_child(tile_btn)
		modal_list.add_child(grid)

	_configure_menu_modal_layout(false, 980.0)
	modal_backdrop.visible = true


func open_hall_of_fame_modal() -> void:
	## Persistent Career Hall of Fame inside the Royal Archives modal.
	var r: Ruleset = AppState.ruleset
	var sc: float = AppState.get_ui_scale()
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var entries: Array[Dictionary] = AppState.get_hall_of_fame()
	var sum: Dictionary = AppState.get_hall_of_fame_summary()
	var all_events: Array[Dictionary] = r.get_all_cinematic_events()
	var discovered_total: int = 0
	for ev: Dictionary in all_events:
		if AppState.is_event_discovered(str(ev.get("id", ""))):
			discovered_total += 1

	_clear_modal("🏆 Royal Archives  •  Hall of Fame (%d Campaigns)" % int(sum["total"]))

	# 2-Tab Archive Switcher: Event Chronicle | Hall of Fame
	var arch_tabs: HBoxContainer = HBoxContainer.new()
	arch_tabs.name = "ArchiveModeTabs"
	arch_tabs.add_theme_constant_override("separation", 8)
	var ev_tab_b: Button = Button.new()
	ev_tab_b.name = "ArchiveTab_events"
	ev_tab_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ev_tab_b.custom_minimum_size = Vector2(0.0, roundf(36.0 * sc))
	IconLibrary.apply_button_icon(ev_tab_b, _icons.get_icon("ic_chronicle"), clampi(int(roundf(16.0 * sc)), 14, 22), "Event Chronicle (%d/%d)" % [discovered_total, all_events.size()], "Event Chronicle")
	ev_tab_b.pressed.connect(func() -> void: open_event_gallery_modal("all"))
	arch_tabs.add_child(ev_tab_b)

	var hof_tab_b: Button = Button.new()
	hof_tab_b.name = "ArchiveTab_hall_of_fame"
	hof_tab_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hof_tab_b.custom_minimum_size = Vector2(0.0, roundf(36.0 * sc))
	IconLibrary.apply_button_icon(hof_tab_b, _icons.get_icon("ic_trophy"), clampi(int(roundf(16.0 * sc)), 14, 22), "Hall of Fame (%d)" % int(sum["total"]), "Hall of Fame")
	UITheme.style_primary_button(hof_tab_b, accent)
	arch_tabs.add_child(hof_tab_b)
	modal_list.add_child(arch_tabs)

	# Aged parchment career ledger header
	var sum_card: PanelContainer = PanelContainer.new()
	sum_card.name = "HallOfFameSummaryCard"
	sum_card.add_theme_stylebox_override("panel", UITheme.make_e4_parchment_stylebox(int(sum["wins"]) > 0, Color(0.99, 0.97, 0.93, 0.99), roundf(22.0 * sc), roundf(14.0 * sc), r))
	var sum_vb: VBoxContainer = VBoxContainer.new()
	sum_vb.add_theme_constant_override("separation", 4)
	var sum_hdr: Label = Label.new()
	sum_hdr.text = "Sovereign Career Ledger"
	UITheme.apply_display_font(sum_hdr, r)
	sum_hdr.add_theme_font_size_override("font_size", clampi(int(roundf(17.0 * sc)), 14, 24))
	sum_hdr.add_theme_color_override("font_color", Color(0.36, 0.19, 0.05))
	sum_vb.add_child(sum_hdr)
	var fastest_s: String = ("Turn %d" % int(sum["fastest_win"])) if int(sum["fastest_win"]) > 0 else "—"
	var stats_lbl: Label = Label.new()
	stats_lbl.name = "HallOfFameStatsLabel"
	stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 11, 19))
	stats_lbl.add_theme_color_override("font_color", Color(0.18, 0.11, 0.05))
	stats_lbl.text = "Campaigns: %d   •   Victories: %d (%d%%)   •   Best Score: %d   •   Fastest Victory: %s" % [
		int(sum["total"]), int(sum["wins"]), int(sum["win_rate_pct"]), int(sum["best_score"]), fastest_s
	]
	sum_vb.add_child(stats_lbl)
	sum_card.add_child(sum_vb)
	modal_list.add_child(sum_card)

	if entries.is_empty():
		var empty_card: PanelContainer = PanelContainer.new()
		empty_card.name = "HallOfFameEmptyCard"
		empty_card.add_theme_stylebox_override("panel", UITheme.make_cartographer_card_stylebox(Color(0.22, 0.14, 0.08, 0.92), Color(0.76, 0.60, 0.30, 0.78), 16, 12))
		var empty_lbl: Label = Label.new()
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(14.5 * sc)), 12, 20))
		empty_lbl.add_theme_color_override("font_color", Color(0.94, 0.89, 0.78))
		empty_lbl.text = "No completed campaigns are etched into the Hall of Fame yet.\nClaim Victory (or fall in glory) in any match or Scenario to enshrine your reign — complete with score, turn count, Empire Graphs, and Border Timelapse!"
		empty_card.add_child(empty_lbl)
		modal_list.add_child(empty_card)
	else:
		var list_vb: VBoxContainer = VBoxContainer.new()
		list_vb.name = "HallOfFameEntriesList"
		list_vb.add_theme_constant_override("separation", 8)
		for idx: int in range(entries.size()):
			var e: Dictionary = entries[idx]
			var won: bool = bool(e.get("won", false))
			var ncol: Color = Color.from_string(str(e.get("color", "#d8a848")), accent)
			var card_p: PanelContainer = PanelContainer.new()
			card_p.name = "HallOfFameCard_%d" % idx
			card_p.add_theme_stylebox_override(
				"panel",
				UITheme.make_cartographer_card_stylebox(
					Color(0.22, 0.17, 0.09, 0.95) if won else Color(0.20, 0.12, 0.09, 0.94),
					accent if won else Color(0.84, 0.36, 0.28, 0.85),
					14, 10
				)
			)
			var row: HBoxContainer = HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			var cr_tex: Texture2D = _structures.get_crest_texture(str(e.get("nation_id", "")))
			if cr_tex != null:
				row.add_child(IconLibrary.make_icon_rect(cr_tex, clampi(int(roundf(38.0 * sc)), 28, 48)))
			var info_vb: VBoxContainer = VBoxContainer.new()
			info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info_vb.add_theme_constant_override("separation", 3)
			var title_r: Label = Label.new()
			UITheme.apply_display_font(title_r, r)
			title_r.add_theme_font_size_override("font_size", clampi(int(roundf(15.5 * sc)), 13, 22))
			title_r.add_theme_color_override("font_color", Color(0.99, 0.88, 0.48) if won else Color(0.96, 0.66, 0.56))
			var scen_s: String = ""
			var scen_id: String = str(e.get("scenario_id", ""))
			if not scen_id.is_empty():
				scen_s = "  •  Scenario: %s" % scen_id.replace("_", " ").capitalize()
			title_r.text = "%s — %s (%s)%s" % [
				"VICTORY" if won else "DEFEAT",
				str(e.get("nation_name", "Empire")),
				str(e.get("leader_name", "Sovereign")),
				scen_s,
			]
			info_vb.add_child(title_r)

			var det_lbl: Label = Label.new()
			det_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			det_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * sc)), 11, 18))
			det_lbl.add_theme_color_override("font_color", Color(0.90, 0.86, 0.78))
			var reason_s: String = str(e.get("victory_reason", "Campaign Complete"))
			var winner_note: String = "" if won else (" (Winner: %s)" % str(e.get("winner_name", "Rival")))
			det_lbl.text = "%s%s  •  Turn %d  •  Score %d  •  %d Cities  •  %d Techs  •  %s / %s  •  %s" % [
				reason_s, winner_note,
				int(e.get("turn", 1)), int(e.get("score", 0)),
				int(e.get("cities", 0)), int(e.get("techs", 0)),
				str(e.get("map_type", "continents")).capitalize(),
				str(e.get("difficulty", "strategist")).capitalize(),
				str(e.get("recorded_at", "")).left(16),
			]
			info_vb.add_child(det_lbl)
			row.add_child(info_vb)

			var swatch: ColorRect = ColorRect.new()
			swatch.color = ncol
			swatch.custom_minimum_size = Vector2(6.0, 0.0)
			swatch.size_flags_vertical = Control.SIZE_EXPAND_FILL
			row.add_child(swatch)

			card_p.add_child(row)
			list_vb.add_child(card_p)
		modal_list.add_child(list_vb)

	_configure_menu_modal_layout(false, 940.0)
	modal_backdrop.visible = true


func open_chronicle_cinematic_modal(event_id: String) -> void:
	## Full-Screen Borderless E4 Diagonal-Split Event Chronicle Viewer!
	## Renders your Sovereign vs Event Petitioner / Great Hero across hand-inked woodcut backdrops
	## divided by a tilted gold-leaf sash, with your unique personal chronicle melted into the dark ink footer.
	var r: Ruleset = AppState.ruleset
	var sc: float = AppState.get_ui_scale()
	var accent: Color = r.get_theme_color("accent", Color(0.88, 0.72, 0.32))
	var ev: Dictionary = r.get_cinematic_event(event_id)
	var rec: Dictionary = AppState.get_event_chronicle_entry(event_id)
	if ev.is_empty() or rec.is_empty():
		open_event_gallery_modal("all")
		return

	var rar: String = str(ev.get("rarity", rec.get("rarity", "common")))
	var rcol: Color = _rarity_color(rar)
	var ev_title: String = str(ev.get("title", rec.get("title", event_id)))
	var myst_title: String = str(ev.get("mysterious_title", rec.get("mysterious_title", ev_title)))
	var is_hero_arr: bool = bool(ev.get("is_hero_arrival", false))
	var scene_bg_id: String = str(ev.get("scene_bg", rec.get("scene_bg", "bg_battlefield_dawn" if is_hero_arr else "bg_siege_archive")))
	var nation_col: Color = Color.from_string(str(rec.get("nation_color", "#d8a848")), accent)

	_clear_modal("📜 %s" % ev_title)
	_set_menu_cinematic_fullscreen(true)

	var vp_sz: Vector2 = get_viewport().get_visible_rect().size if (is_inside_tree() and get_viewport() != null) else Vector2(1280.0, 720.0)
	if vp_sz.x <= 100.0 or vp_sz.y <= 100.0:
		vp_sz = Vector2(1280.0, 720.0)
	var compact_h: bool = vp_sz.y < 650.0
	var footer_ratio: float = 0.44 if compact_h else 0.49

	var l_nid: String = str(rec.get("nation_id", ""))
	var l_tex: Texture2D = _portraits.get_leader_portrait(l_nid) if not l_nid.is_empty() else null
	if l_tex == null:
		l_tex = _portraits.get_portrait(str(rec.get("leader_portrait", "")))
	var r_tex: Texture2D = null
	if is_hero_arr:
		r_tex = _portraits.get_hero_portrait(str(ev.get("hero_id", rec.get("hero_id", ""))))
	if r_tex == null:
		r_tex = _portraits.get_portrait(str(ev.get("actor_id", rec.get("actor_id", ""))))

	var stage: E4DilemmaStage = E4DilemmaStage.new()
	stage.name = "ChroniclePortraitStage"
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size = vp_sz
	stage.configure_stage(
		_portraits.get_event_backdrop("bg_throne_warroom"),
		_portraits.get_event_backdrop(scene_bg_id),
		l_tex,
		r_tex,
		nation_col,
		rcol,
		is_hero_arr,
		is_hero_arr or rar == "mythic",
		footer_ratio
	)

	var inset_h_c: int = int(roundf(maxf(64.0, vp_sz.x * 0.068)))
	var inset_t_c: int = int(roundf(maxf(20.0, vp_sz.y * 0.032)))
	var inset_b_c: int = int(roundf(maxf(24.0, vp_sz.y * 0.040)))
	var root_margin: MarginContainer = MarginContainer.new()
	root_margin.name = "ChronicleContentMargin"
	root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", inset_h_c)
	root_margin.add_theme_constant_override("margin_right", inset_h_c)
	root_margin.add_theme_constant_override("margin_top", inset_t_c)
	root_margin.add_theme_constant_override("margin_bottom", inset_b_c)
	stage.add_child(root_margin)

	var full_vb: VBoxContainer = VBoxContainer.new()
	full_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	full_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	full_vb.add_theme_constant_override("separation", 0)
	root_margin.add_child(full_vb)

	# 1. Top Borderless Identity & Navigation Bar
	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)

	var back_btn: Button = Button.new()
	back_btn.name = "ChronicleBackToGalleryBtn"
	back_btn.text = "← Gallery"
	back_btn.custom_minimum_size = Vector2(roundf(112.0 * sc), roundf(36.0 * sc))
	UITheme.style_borderless_menu_strip(back_btn, rcol)
	back_btn.pressed.connect(func() -> void: open_event_gallery_modal("all"))
	top_row.add_child(back_btn)

	var l_plate: VBoxContainer = VBoxContainer.new()
	l_plate.add_theme_constant_override("separation", 1)
	var l_hdr_row: HBoxContainer = HBoxContainer.new()
	l_hdr_row.add_theme_constant_override("separation", 5)
	var cr_tex: Texture2D = _icons.get_icon("ic_crown")
	if cr_tex != null:
		l_hdr_row.add_child(IconLibrary.make_icon_rect(cr_tex, clampi(int(roundf(18.0 * sc)), 14, 24)))
	var l_name: Label = Label.new()
	UITheme.apply_display_font(l_name, r)
	l_name.add_theme_font_size_override("font_size", clampi(int(roundf(16.0 * sc)), 13, 22))
	l_name.add_theme_color_override("font_color", Color(0.99, 0.94, 0.80))
	l_name.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.95))
	l_name.add_theme_constant_override("outline_size", 3)
	l_name.text = str(rec.get("leader_name", "Your Sovereign"))
	l_hdr_row.add_child(l_name)
	l_plate.add_child(l_hdr_row)
	var l_sub: Label = Label.new()
	l_sub.add_theme_font_size_override("font_size", clampi(int(roundf(11.5 * sc)), 10, 16))
	l_sub.add_theme_color_override("font_color", nation_col.lightened(0.28))
	l_sub.text = str(rec.get("nation_name", "Empire"))
	l_plate.add_child(l_sub)
	top_row.add_child(l_plate)

	var top_sp: Control = Control.new()
	top_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(top_sp)

	var r_plate: VBoxContainer = VBoxContainer.new()
	r_plate.add_theme_constant_override("separation", 1)
	var r_hdr_row: HBoxContainer = HBoxContainer.new()
	r_hdr_row.alignment = BoxContainer.ALIGNMENT_END
	r_hdr_row.add_theme_constant_override("separation", 5)
	var r_name: Label = Label.new()
	r_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UITheme.apply_display_font(r_name, r)
	r_name.add_theme_font_size_override("font_size", clampi(int(roundf(16.0 * sc)), 13, 22))
	r_name.add_theme_color_override("font_color", rcol.lightened(0.20))
	r_name.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.95))
	r_name.add_theme_constant_override("outline_size", 3)
	r_name.text = str(ev.get("actor_name", rec.get("actor_name", "Envoy")))
	r_hdr_row.add_child(r_name)
	var act_ic_tex: Texture2D = _icons.get_icon("star" if is_hero_arr else "ic_dilemma")
	if act_ic_tex != null:
		r_hdr_row.add_child(IconLibrary.make_icon_rect(act_ic_tex, clampi(int(roundf(18.0 * sc)), 14, 24)))
	r_plate.add_child(r_hdr_row)
	var r_role: Label = Label.new()
	r_role.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r_role.add_theme_font_size_override("font_size", clampi(int(roundf(11.5 * sc)), 10, 16))
	r_role.add_theme_color_override("font_color", Color(0.90, 0.84, 0.72))
	r_role.text = str(ev.get("actor_role", rec.get("actor_role", "Petitioner")))
	r_plate.add_child(r_role)
	top_row.add_child(r_plate)

	var close_b: Button = Button.new()
	close_b.name = "ChronicleCloseBtn"
	close_b.text = "✕"
	close_b.custom_minimum_size = Vector2(roundf(40.0 * sc), roundf(36.0 * sc))
	UITheme.style_borderless_menu_strip(close_b, rcol)
	close_b.pressed.connect(close_modal)
	top_row.add_child(close_b)
	full_vb.add_child(top_row)

	# Artistic space showing the woodcut diagonal split, compass seal & feathered portraits
	var art_sp: Control = Control.new()
	art_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full_vb.add_child(art_sp)

	# 2. Lower Espresso Ink-Splatter Chronicle Deck (Borderless, Zero Scrollbars!)
	var foot_vb: VBoxContainer = VBoxContainer.new()
	foot_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot_vb.add_theme_constant_override("separation", int(roundf((4.0 if compact_h else 6.0) * sc)))

	var sub_lbl: Label = Label.new()
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(12.0 * sc)), 10, 17))
	sub_lbl.add_theme_color_override("font_color", rcol.lightened(0.22))
	sub_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.015, 0.008, 0.96))
	sub_lbl.add_theme_constant_override("outline_size", 2)
	sub_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.005, 0.90))
	sub_lbl.add_theme_constant_override("shadow_offset_y", 2)
	sub_lbl.text = "%s  •  Known in legend as “%s”  •  Encountered %d×  •  Turn %d (%s)  •  %s  •  %s" % [
		_icons.strip_emojis(_rarity_badge_text(rar)),
		myst_title,
		int(rec.get("times_seen", 1)),
		int(rec.get("turn", 1)),
		str(rec.get("era_name", "Ancient Era")),
		str(rec.get("map_type", "continents")).capitalize(),
		str(rec.get("difficulty_preset", "strategist")).capitalize(),
	]
	foot_vb.add_child(sub_lbl)

	var t_hdr: Label = Label.new()
	t_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UITheme.apply_display_font(t_hdr, r)
	t_hdr.add_theme_font_size_override("font_size", clampi(int(roundf((23.0 if compact_h else 27.0) * sc)), 18, 34))
	t_hdr.add_theme_color_override("font_color", Color(0.99, 0.89, 0.56))
	t_hdr.add_theme_color_override("font_outline_color", Color(0.03, 0.015, 0.008, 0.98))
	t_hdr.add_theme_constant_override("outline_size", 4)
	t_hdr.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.005, 0.92))
	t_hdr.add_theme_constant_override("shadow_offset_y", 2)
	t_hdr.text = ev_title.to_upper()
	foot_vb.add_child(t_hdr)

	var moral_mk: String = str(rec.get("moral_mark", "")).strip_edges()
	var eff_s: String = _icons.strip_emojis(str(rec.get("effect_summary", "")).strip_edges())
	var verdict_lbl: Label = Label.new()
	verdict_lbl.name = "ChronicleVerdictLabel"
	verdict_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	verdict_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	verdict_lbl.add_theme_font_size_override("font_size", clampi(int(roundf((13.5 if compact_h else 14.5) * sc)), 12, 20))
	verdict_lbl.add_theme_color_override("font_color", Color(0.72, 0.98, 0.80))
	verdict_lbl.add_theme_color_override("font_outline_color", Color(0.025, 0.015, 0.008, 0.96))
	verdict_lbl.add_theme_constant_override("outline_size", 2)
	verdict_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.005, 0.90))
	verdict_lbl.add_theme_constant_override("shadow_offset_y", 2)
	var v_parts: PackedStringArray = PackedStringArray(["Your Decree: %s" % str(rec.get("choice_label", "Answered the Call"))])
	if not moral_mk.is_empty():
		v_parts.append(moral_mk.to_upper())
	if not eff_s.is_empty():
		v_parts.append(eff_s)
	verdict_lbl.text = "  •  ".join(v_parts)
	foot_vb.add_child(verdict_lbl)

	# Two Hand-Aged Paper Parchment Chronicle Folios (zero code-generated flat boxes!)
	var body_cols: HBoxContainer = HBoxContainer.new()
	body_cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_cols.add_theme_constant_override("separation", 14)
	var c_pad_lr: float = roundf((24.0 if compact_h else 28.0) * sc)
	var c_pad_tb: float = roundf((18.0 if compact_h else 22.0) * sc)

	var lore_card: PanelContainer = PanelContainer.new()
	lore_card.name = "ChronicleLoreParchmentCard"
	lore_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lore_card.add_theme_stylebox_override("panel", UITheme.make_e4_parchment_stylebox(false, Color(0.99, 0.97, 0.93, 0.99), c_pad_lr, c_pad_tb, r))
	var lc_vb: VBoxContainer = VBoxContainer.new()
	lc_vb.add_theme_constant_override("separation", 4)
	var lc_hdr_row: HBoxContainer = HBoxContainer.new()
	lc_hdr_row.add_theme_constant_override("separation", 6)
	var tut_tex: Texture2D = _icons.get_icon("btn_tutorial")
	if tut_tex != null:
		lc_hdr_row.add_child(IconLibrary.make_icon_rect(tut_tex, clampi(int(roundf(16.0 * sc)), 13, 22)))
	var lc_hdr: Label = Label.new()
	lc_hdr.text = "The Dilemma & Petition"
	UITheme.apply_display_font(lc_hdr, r)
	lc_hdr.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * sc)), 12, 19))
	lc_hdr.add_theme_color_override("font_color", Color(0.45, 0.25, 0.06))
	lc_hdr_row.add_child(lc_hdr)
	lc_vb.add_child(lc_hdr_row)
	var quote_txt: String = str(ev.get("actor_quote", rec.get("actor_quote", ""))).strip_edges()
	var flavor_txt: String = str(ev.get("flavor", rec.get("flavor", ev.get("description", "")))).strip_edges()
	var lc_txt: Label = Label.new()
	lc_txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lc_txt.add_theme_font_size_override("font_size", clampi(int(roundf((12.5 if compact_h else 13.5) * sc)), 11, 18))
	lc_txt.add_theme_color_override("font_color", Color(0.16, 0.10, 0.05))
	lc_txt.text = ("%s\n“%s”" % [flavor_txt, quote_txt]) if not quote_txt.is_empty() else flavor_txt
	lc_vb.add_child(lc_txt)
	lore_card.add_child(lc_vb)
	body_cols.add_child(lore_card)

	var pers_card: PanelContainer = PanelContainer.new()
	pers_card.name = "ChroniclePersonalParchmentCard"
	pers_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pers_card.add_theme_stylebox_override("panel", UITheme.make_e4_parchment_stylebox(is_hero_arr or rar == "mythic", Color(1.01, 0.99, 0.95, 0.99), c_pad_lr, c_pad_tb, r))
	var pc_vb: VBoxContainer = VBoxContainer.new()
	pc_vb.add_theme_constant_override("separation", 4)
	var pc_hdr_row: HBoxContainer = HBoxContainer.new()
	pc_hdr_row.add_theme_constant_override("separation", 6)
	if cr_tex != null:
		pc_hdr_row.add_child(IconLibrary.make_icon_rect(cr_tex, clampi(int(roundf(16.0 * sc)), 13, 22)))
	var pc_hdr: Label = Label.new()
	pc_hdr.text = "Your Unique Chronicle"
	UITheme.apply_display_font(pc_hdr, r)
	pc_hdr.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * sc)), 12, 19))
	pc_hdr.add_theme_color_override("font_color", Color(0.50, 0.24, 0.06))
	pc_hdr_row.add_child(pc_hdr)
	pc_vb.add_child(pc_hdr_row)
	var pc_txt: Label = Label.new()
	pc_txt.name = "ChronicleUniqueNarrativeLabel"
	pc_txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pc_txt.add_theme_font_size_override("font_size", clampi(int(roundf((12.5 if compact_h else 13.5) * sc)), 11, 18))
	pc_txt.add_theme_color_override("font_color", Color(0.14, 0.085, 0.04))
	pc_txt.text = str(rec.get("player_chronicle", AppState.build_unique_chronicle_narrative(rec)))
	pc_vb.add_child(pc_txt)
	pers_card.add_child(pc_vb)
	body_cols.add_child(pers_card)

	foot_vb.add_child(body_cols)
	full_vb.add_child(foot_vb)
	modal_list.add_child(stage)
	modal_backdrop.visible = true

