class_name GameHUD
extends CanvasLayer
## Streamlined icon-first touch HUD for Modciv Alpha v0.2.2:
## - Single-row Top Bar: Turn, Icon Yields (🌾⚒🪙🔬🎭), 💎 Resources, 🔬 Tech, 📜 Policies, 🏛 Empire Hub, 🌐 World & Rival Threats Hub, ↶ Undo, ☰ System Menu
## - Slim Right Icon Zoom Controls: +, 4-Tier Zoom Pill (🏙 City / 🔍 Tactical / 🗺 Regional / 🌍 Atlas), −, 🌾 Yields Toggle
## - Collapsible Icon-Led Bottom Context Drawer + Compact Smart FAB
## - Organized Sub-Menus & Grid-Based Manage City Dialog (2-row status top + multi-column building/unit grid)

signal primary_fab_pressed
signal undo_requested
signal tech_selected(tech_id: String)
signal tech_path_selected(tech_id: String)
signal policy_selected(policy_id: String)
signal promotion_selected(unit_id: String, promotion_id: String)
signal city_production_selected(city_id: String, item_type: String, item_id: String)
signal city_queue_added(city_id: String, item_type: String, item_id: String)
signal city_queue_removed(city_id: String, idx: int)
signal city_rush_buy_requested(city_id: String, item_type: String, item_id: String)
signal city_focus_selected(city_id: String, focus: String)
signal city_buy_tile_mode_requested(city_id: String)
signal city_capture_decision_selected(city_id: String, mode: String)
signal city_bombard_mode_requested(city_id: String)
signal city_direct_improve_requested(cell: Vector2i, improvement_id: String)
signal inspect_city_requested(city_id: String)
signal focus_city_grandeur_requested(city_id: String)
signal found_city_requested(unit_id: String)
signal build_improvement_requested(unit_id: String, improvement_id: String)
signal build_road_requested(unit_id: String)
signal unit_stance_requested(unit_id: String, stance: String, apply_to_army: bool)
signal unit_sleep_requested(unit_id: String, sleeping: bool)
signal unit_skip_requested(unit_id: String)
signal unit_auto_explore_requested(unit_id: String, enabled: bool)
signal unit_cancel_waypoint_requested(unit_id: String)
signal unit_upgrade_requested(unit_id: String)
signal army_split_mode_toggled
signal confirm_move_requested
signal confirm_waypoint_requested
signal cancel_preview_requested
signal inspect_preview_tile_requested(cell: Vector2i)
signal deselect_requested
signal diplomacy_action_requested(action: String, target_nation_id: String)
signal diplomacy_trade_requested(target_nation_id: String, deal_kind: String, resource_id: String)
signal establish_trade_route_requested(from_city_id: String, to_city_id: String)
signal cancel_trade_route_requested(route_id: String)
signal trade_goods_requested(city_id: String, good_id: String, action: String, amount: int)
signal jump_to_cell_requested(cell: Vector2i)
signal jump_to_unit_requested(unit_id: String)
signal select_city_on_cell_requested(cell: Vector2i)
signal minimap_jump_requested(world_pos: Vector2)
signal setting_changed(key: String, value: Variant)
signal zoom_in_requested
signal zoom_out_requested
signal zoom_tier_cycle_requested
signal save_requested
signal save_slot_requested(slot_id: String, label: String)
signal load_save_requested(path: String)
signal delete_save_requested(path: String)
signal menu_requested
signal guided_tutorial_requested

@onready var hud_root: Control = %HUDRoot
@onready var top_bar: HBoxContainer = %TopBar
@onready var top_left_panel: PanelContainer = %TopLeftPanel
@onready var top_right_panel: PanelContainer = %TopRightPanel
@onready var bottom_dock: MarginContainer = %BottomDock
@onready var context_drawer: PanelContainer = %ContextDrawer
@onready var zoom_controls: VBoxContainer = %ZoomControls
@onready var zoom_in_button: Button = %ZoomInButton
@onready var zoom_tier_button: Button = %ZoomTierButton
@onready var zoom_out_button: Button = %ZoomOutButton

@onready var turn_label: Label = %TurnLabel
@onready var yields_strip: HBoxContainer = %YieldsStrip
@onready var resources_button: Button = %ResourcesButton
@onready var tech_button: Button = %TechButton
@onready var policies_button: Button = %PoliciesButton
@onready var empire_button: Button = %EmpireButton
@onready var world_button: Button = %WorldButton
@onready var undo_button: Button = %UndoButton
@onready var menu_button: Button = %MenuButton
@onready var toast_label: Label = %ToastLabel

@onready var drawer_util_col: VBoxContainer = %DrawerUtilCol
@onready var drawer_collapse_button: Button = %DrawerCollapseButton
@onready var drawer_deselect_button: Button = %DrawerDeselectButton
@onready var drawer_info_col: VBoxContainer = %DrawerInfoCol
@onready var drawer_selection_badge: PanelContainer = %DrawerSelectionBadge
@onready var drawer_selection_badge_label: Label = %DrawerSelectionBadgeLabel
@onready var drawer_title: Label = %DrawerTitle
@onready var drawer_details: Label = %DrawerDetails
@onready var drawer_actions: GridContainer = %DrawerActions
@onready var primary_fab: Button = %PrimaryFAB

@onready var modal_backdrop: ColorRect = %ModalBackdrop
@onready var modal_panel: PanelContainer = %ModalPanel
@onready var modal_title: Label = %ModalTitle
@onready var modal_scroll: ScrollContainer = %ModalScroll
@onready var modal_list: VBoxContainer = %ModalList
@onready var modal_close: Button = %ModalClose

var _engine: SimulationEngine
var _human_nid: String = ""
var _icons: IconLibrary = IconLibrary.new()
var _toast_timer: float = 0.0
var _split_single_unit: bool = false
var _drawer_collapsed: bool = false
var _drawer_preview_active: bool = false
var _drawer_has_selection: bool = false
var _ui_scale: float = 1.0
var _last_zoom_tier: String = "regional"

var _minimap_dock: PanelContainer
var _minimap_toggle_btn: Button
var _minimap_panel: MinimapPanel
var _minimap_collapsed: bool = false
var _alert_strip: VBoxContainer
var _ai_turn_banner: PanelContainer
var _ai_turn_vbox: VBoxContainer
var _ai_turn_row: HBoxContainer
var _ai_turn_badge_slot: HBoxContainer
var _ai_turn_label: Label
var _ai_speed_btn: Button
var _ai_turn_ticker_label: Label
var _ai_turn_active: bool = false
var _touch_tooltip: TouchTooltip
var _guided_tutorial: GuidedTutorial
var _safe_insets: Dictionary = {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
var _modal_back_stack: Array[Callable] = []
var _active_tree_scroll: ScrollContainer = null
var _builder_ribbon: PanelContainer
var _builder_ribbon_flow: HFlowContainer
var _drawer_stats_flow: HFlowContainer
var _stack_strip: HFlowContainer
var _co_entity_btn: Button
var _unit_sprites: UnitSpriteLibrary = UnitSpriteLibrary.new()
var _structure_sprites: StructureSpriteLibrary = StructureSpriteLibrary.new()
var _modal_is_compact: bool = false
var _modal_max_w: float = 0.0
var _modal_layout_epoch: int = 0
var _modal_settle_frames: int = 0
var _yield_popover: PanelContainer
var _yield_popover_vbox: VBoxContainer
var _yield_popover_id: String = ""
var _yield_popover_anchor: Control = null
var _combat_versus_card: PanelContainer
var _combat_versus_vbox: VBoxContainer


func _ready() -> void:
	resources_button.pressed.connect(func() -> void: open_empire_hub_modal("resources"))
	tech_button.pressed.connect(func() -> void: open_tech_modal("tree"))
	policies_button.pressed.connect(func() -> void: open_policies_modal("tree"))
	empire_button.pressed.connect(func() -> void: open_empire_hub_modal("cities"))
	world_button.pressed.connect(func() -> void: open_world_hub_modal("victory"))
	undo_button.pressed.connect(func() -> void: undo_requested.emit())
	menu_button.pressed.connect(open_system_menu_modal)
	zoom_in_button.pressed.connect(func() -> void: zoom_in_requested.emit())
	zoom_tier_button.pressed.connect(func() -> void: zoom_tier_cycle_requested.emit())
	zoom_out_button.pressed.connect(func() -> void: zoom_out_requested.emit())
	drawer_collapse_button.pressed.connect(_toggle_drawer_collapsed)
	drawer_deselect_button.pressed.connect(_on_drawer_deselect_pressed)
	primary_fab.pressed.connect(func() -> void: primary_fab_pressed.emit())
	modal_close.pressed.connect(close_or_step_back_modal)
	modal_backdrop.gui_input.connect(_on_modal_backdrop_gui_input)
	modal_backdrop.visible = false
	toast_label.visible = false

	# Ensure every static icon/symbol button has a descriptive tooltip for TouchTooltip long-press.
	zoom_in_button.tooltip_text = "Zoom In"
	zoom_out_button.tooltip_text = "Zoom Out"
	drawer_collapse_button.tooltip_text = "Collapse / Expand Drawer"
	drawer_deselect_button.tooltip_text = "Deselect"
	drawer_deselect_button.disabled = true
	modal_close.tooltip_text = "Close"
	primary_fab.tooltip_text = "Next Pending Action / End Turn"

	_setup_minimap_and_alerts()
	_setup_drawer_extras()
	_setup_guided_tutorial()
	_setup_touch_tooltip()
	if get_viewport() != null:
		get_viewport().size_changed.connect(func() -> void: apply_safe_area_insets())
	apply_safe_area_insets()


func _setup_guided_tutorial() -> void:
	if hud_root == null:
		return
	var modal_idx: int = modal_backdrop.get_index() if modal_backdrop != null else hud_root.get_child_count()
	_guided_tutorial = GuidedTutorial.new()
	_guided_tutorial.setup(_resolve_tutorial_target_rect, _ui_scale)
	_guided_tutorial.step_action_requested.connect(_on_guided_tutorial_action)
	hud_root.add_child(_guided_tutorial)
	# Place right before modal_backdrop so opening Tech/Policy/Empire/World modals during a step
	# renders cleanly on top of the tour scrim and returns to the Coach Card on close!
	hud_root.move_child(_guided_tutorial, modal_idx)


func get_guided_tutorial() -> GuidedTutorial:
	return _guided_tutorial


func start_guided_tutorial(start_index: int = 0) -> void:
	if _guided_tutorial == null or _engine == null:
		return
	close_modal()
	close_yield_popover()
	close_combat_versus()
	if _drawer_collapsed:
		_set_drawer_collapsed(false)
	if _minimap_collapsed:
		set_minimap_collapsed(false)
	_guided_tutorial.set_ui_scale(_ui_scale)
	_guided_tutorial.set_safe_insets(
		float(_safe_insets.get("left", 0.0)),
		float(_safe_insets.get("top", 0.0)),
		float(_safe_insets.get("right", 0.0)),
		float(_safe_insets.get("bottom", 0.0))
	)
	_guided_tutorial.start(_engine.ruleset, start_index)


func stop_guided_tutorial(completed: bool = false) -> void:
	if _guided_tutorial != null:
		_guided_tutorial.stop(completed)


func is_guided_tutorial_active() -> bool:
	return _guided_tutorial != null and _guided_tutorial.is_active()


func _resolve_tutorial_target_rect(target_key: String) -> Rect2:
	var vp: Vector2 = get_viewport().get_visible_rect().size if (is_inside_tree() and get_viewport() != null) else Vector2(1280.0, 720.0)
	if vp.x <= 100.0 or vp.y <= 100.0:
		vp = Vector2(1280.0, 720.0)
	var sl: float = float(_safe_insets.get("left", 0.0))
	var st_p: float = float(_safe_insets.get("top", 0.0))
	var sr: float = float(_safe_insets.get("right", 0.0))
	var sb_p: float = float(_safe_insets.get("bottom", 0.0))

	if target_key == "map_center":
		var mw: float = clampf(vp.x - sl - sr - 300.0, 220.0, 560.0)
		var mh: float = clampf(vp.y * 0.25, 130.0, 190.0)
		return Rect2((vp.x - mw) * 0.5, st_p + roundf(78.0 * _ui_scale), mw, mh)

	if target_key == "undo_menu_pair":
		var ru: Rect2 = undo_button.get_global_rect() if undo_button != null else Rect2()
		var rm: Rect2 = menu_button.get_global_rect() if menu_button != null else Rect2()
		if ru.size.x > 4.0 and rm.size.x > 4.0 and rm.position.x > vp.x * 0.4:
			return ru.merge(rm)
		return Rect2(vp.x - sr - 116.0, st_p + 6.0, 108.0, 52.0)

	var ctrl: Control = null
	var fallback: Rect2 = Rect2()
	match target_key:
		"turn_label":
			ctrl = turn_label
			fallback = Rect2(sl + 10.0, st_p + 8.0, 80.0, 48.0)
		"yields_strip":
			ctrl = yields_strip
			fallback = Rect2(sl + 98.0, st_p + 8.0, 420.0, 48.0)
		"resources_button":
			ctrl = resources_button
			fallback = Rect2(sl + 528.0, st_p + 8.0, 62.0, 48.0)
		"tech_button":
			ctrl = tech_button
			fallback = Rect2(sl + 600.0, st_p + 8.0, 72.0, 48.0)
		"policies_button":
			ctrl = policies_button
			fallback = Rect2(sl + 680.0, st_p + 8.0, 60.0, 48.0)
		"empire_button":
			ctrl = empire_button
			fallback = Rect2(sl + 750.0, st_p + 8.0, 54.0, 48.0)
		"world_button":
			ctrl = world_button
			fallback = Rect2(sl + 812.0, st_p + 8.0, 56.0, 48.0)
		"minimap_dock":
			ctrl = _minimap_dock
			fallback = Rect2(sl + 8.0, st_p + 72.0, 196.0, 152.0)
		"zoom_controls":
			ctrl = zoom_controls
			fallback = Rect2(vp.x - sr - 74.0, vp.y * 0.34, 66.0, 212.0)
		"context_drawer":
			if _drawer_collapsed:
				_set_drawer_collapsed(false)
			ctrl = context_drawer
			fallback = Rect2(sl + 10.0, vp.y - sb_p - 172.0, vp.x - sl - sr - 170.0, 164.0)
		"primary_fab":
			ctrl = primary_fab
			fallback = Rect2(vp.x - sr - 148.0, vp.y - sb_p - 90.0, 136.0, 76.0)
	if ctrl != null and ctrl.visible:
		var r: Rect2 = ctrl.get_global_rect()
		var laid_out: bool = r.size.x >= 8.0 and r.size.y >= 8.0
		if laid_out and (target_key == "primary_fab" or target_key == "context_drawer") and r.position.y < vp.y * 0.4:
			laid_out = false
		if laid_out and target_key == "zoom_controls" and r.position.x < vp.x * 0.5:
			laid_out = false
		if laid_out and target_key in ["resources_button", "tech_button", "policies_button", "empire_button", "world_button"] and r.position.x < 10.0:
			laid_out = false
		if laid_out:
			return r
	return fallback


func _on_guided_tutorial_action(action_kind: String) -> void:
	match action_kind:
		"open_resources":
			open_empire_hub_modal("resources")
		"open_tech":
			open_tech_modal("tree")
		"open_policies":
			open_policies_modal("tree")
		"open_empire":
			open_empire_hub_modal("cities")
		"open_world":
			open_world_hub_modal("victory")
		"cycle_zoom":
			zoom_tier_cycle_requested.emit()


func _setup_touch_tooltip() -> void:
	if hud_root == null:
		return
	_touch_tooltip = TouchTooltip.new()
	_touch_tooltip.setup(hud_root, _ui_scale)
	hud_root.add_child(_touch_tooltip)


func get_touch_tooltip() -> TouchTooltip:
	return _touch_tooltip


func _setup_drawer_extras() -> void:
	if hud_root == null:
		return
	var modal_idx: int = modal_backdrop.get_index() if modal_backdrop != null else hud_root.get_child_count()

	# Dedicated Minimalist Stat/Yield Chip Row + Stack Strip + Co-Entity Chip inside DrawerInfoCol
	if drawer_info_col != null:
		_drawer_stats_flow = HFlowContainer.new()
		_drawer_stats_flow.name = "DrawerStatsFlow"
		_drawer_stats_flow.add_theme_constant_override("h_separation", 8)
		_drawer_stats_flow.add_theme_constant_override("v_separation", 3)
		_drawer_stats_flow.visible = false
		drawer_info_col.add_child(_drawer_stats_flow)
		drawer_info_col.move_child(_drawer_stats_flow, 1)

		_stack_strip = HFlowContainer.new()
		_stack_strip.name = "StackStrip"
		_stack_strip.add_theme_constant_override("h_separation", 5)
		_stack_strip.add_theme_constant_override("v_separation", 4)
		_stack_strip.visible = false
		drawer_info_col.add_child(_stack_strip)

		# Clickable co-entity hint chip (e.g. "Also here: Aurelia — tap hex again for City")
		_co_entity_btn = Button.new()
		_co_entity_btn.name = "CoEntityChip"
		_co_entity_btn.visible = false
		_co_entity_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_co_entity_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		drawer_info_col.add_child(_co_entity_btn)

	# Dedicated Builder Improvement Ribbon (floats cleanly above ContextDrawer only when Builder can improve)
	_builder_ribbon = PanelContainer.new()
	_builder_ribbon.name = "BuilderRibbon"
	_builder_ribbon.visible = false
	_builder_ribbon_flow = HFlowContainer.new()
	_builder_ribbon_flow.name = "BuilderRibbonFlow"
	_builder_ribbon_flow.add_theme_constant_override("h_separation", 6)
	_builder_ribbon_flow.add_theme_constant_override("v_separation", 5)
	_builder_ribbon.add_child(_builder_ribbon_flow)
	hud_root.add_child(_builder_ribbon)
	hud_root.move_child(_builder_ribbon, modal_idx)

	# Phase 2.4: Tappable Top-Bar Yield Breakdown Popover (drops cleanly right below TopBar)
	_yield_popover = PanelContainer.new()
	_yield_popover.name = "YieldBreakdownPopover"
	_yield_popover.visible = false
	_yield_popover.mouse_filter = Control.MOUSE_FILTER_STOP
	_yield_popover_vbox = VBoxContainer.new()
	_yield_popover_vbox.name = "YieldBreakdownVBox"
	_yield_popover_vbox.add_theme_constant_override("separation", 5)
	_yield_popover.add_child(_yield_popover_vbox)
	hud_root.add_child(_yield_popover)
	hud_root.move_child(_yield_popover, modal_idx + 1)

	# Phase 2.3: Docked Bottom-Center Combat Versus Card (map & units stay visible!)
	_combat_versus_card = PanelContainer.new()
	_combat_versus_card.name = "CombatVersusCard"
	_combat_versus_card.visible = false
	_combat_versus_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_combat_versus_vbox = VBoxContainer.new()
	_combat_versus_vbox.name = "CombatVersusVBox"
	_combat_versus_vbox.add_theme_constant_override("separation", 8)
	_combat_versus_card.add_child(_combat_versus_vbox)
	hud_root.add_child(_combat_versus_card)
	hud_root.move_child(_combat_versus_card, modal_idx + 1)


func _setup_minimap_and_alerts() -> void:
	if hud_root == null:
		return
	var modal_idx: int = modal_backdrop.get_index() if modal_backdrop != null else hud_root.get_child_count()

	# Collapsible Tactical Minimap Dock (Top-Left below TopBar)
	_minimap_dock = PanelContainer.new()
	_minimap_dock.name = "MinimapDock"

	var mvbox: VBoxContainer = VBoxContainer.new()
	mvbox.add_theme_constant_override("separation", 4)

	_minimap_toggle_btn = Button.new()
	_minimap_toggle_btn.name = "MinimapToggleButton"
	_minimap_toggle_btn.text = "🗺 ▴"
	_minimap_toggle_btn.tooltip_text = "Toggle Minimap"
	_minimap_toggle_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_minimap_toggle_btn.custom_minimum_size = Vector2(78, 40)
	_minimap_toggle_btn.pressed.connect(func() -> void: set_minimap_collapsed(not _minimap_collapsed))
	mvbox.add_child(_minimap_toggle_btn)

	_minimap_panel = MinimapPanel.new()
	_minimap_panel.name = "MinimapPanel"
	_minimap_panel.custom_minimum_size = Vector2(182, 116)
	_minimap_panel.jump_to_world_requested.connect(func(wp: Vector2) -> void: minimap_jump_requested.emit(wp))
	mvbox.add_child(_minimap_panel)

	_minimap_dock.add_child(mvbox)
	hud_root.add_child(_minimap_dock)
	hud_root.move_child(_minimap_dock, modal_idx)

	# Phase 2.5: Swipeable Compact Alert Pill Rail along the upper-right edge (frees vertical map space!)
	_alert_strip = VBoxContainer.new()
	_alert_strip.name = "AlertStrip"
	_alert_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alert_strip.add_theme_constant_override("separation", 6)
	_alert_strip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_alert_strip.offset_left = -210.0
	_alert_strip.offset_top = 74.0
	_alert_strip.offset_right = -10.0
	_alert_strip.offset_bottom = 260.0
	_alert_strip.visible = false
	hud_root.add_child(_alert_strip)
	hud_root.move_child(_alert_strip, modal_idx + 1)

	# Live AI / Other Player Turn Indicator Banner (Top-Center below TopBar) + 1x/2x/Instant Speed Pill + Micro-Ticker
	_ai_turn_banner = PanelContainer.new()
	_ai_turn_banner.name = "AITurnBanner"
	_ai_turn_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	_ai_turn_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_ai_turn_banner.offset_left = -240.0
	_ai_turn_banner.offset_right = 240.0
	_ai_turn_banner.offset_top = 74.0
	_ai_turn_banner.offset_bottom = 126.0
	_ai_turn_banner.visible = false
	_ai_turn_vbox = VBoxContainer.new()
	_ai_turn_vbox.add_theme_constant_override("separation", 3)
	_ai_turn_row = HBoxContainer.new()
	_ai_turn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_ai_turn_row.add_theme_constant_override("separation", 10)
	_ai_turn_badge_slot = HBoxContainer.new()
	_ai_turn_row.add_child(_ai_turn_badge_slot)
	_ai_turn_label = Label.new()
	_ai_turn_label.add_theme_color_override("font_color", Color(0.99, 0.97, 0.90))
	_ai_turn_label.add_theme_font_size_override("font_size", 17)
	_ai_turn_row.add_child(_ai_turn_label)
	_ai_speed_btn = Button.new()
	_ai_speed_btn.name = "AISpeedButton"
	_ai_speed_btn.tooltip_text = "Cycle AI Turn Speed (1× Normal / 2× Fast / ⏩ Instant)"
	_ai_speed_btn.pressed.connect(_on_ai_speed_pill_pressed)
	_ai_turn_row.add_child(_ai_speed_btn)
	_ai_turn_vbox.add_child(_ai_turn_row)
	_ai_turn_ticker_label = Label.new()
	_ai_turn_ticker_label.name = "AITurnTicker"
	_ai_turn_ticker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ai_turn_ticker_label.add_theme_color_override("font_color", Color(0.95, 0.86, 0.56))
	_ai_turn_ticker_label.add_theme_font_size_override("font_size", 13)
	_ai_turn_ticker_label.visible = false
	_ai_turn_vbox.add_child(_ai_turn_ticker_label)
	_ai_turn_banner.add_child(_ai_turn_vbox)
	hud_root.add_child(_ai_turn_banner)
	hud_root.move_child(_ai_turn_banner, modal_idx + 2)
	_refresh_ai_speed_pill()

	_layout_minimap_and_alerts()


func _get_ai_turn_speed() -> String:
	var spd: String = str(_get_user_setting("ai_turn_speed", "normal"))
	if spd != "normal" and spd != "fast" and spd != "instant":
		return "normal"
	return spd


func _on_ai_speed_pill_pressed() -> void:
	var cur: String = _get_ai_turn_speed()
	var nxt: String = "fast" if cur == "normal" else ("instant" if cur == "fast" else "normal")
	_set_user_setting("ai_turn_speed", nxt)
	_refresh_ai_speed_pill()
	setting_changed.emit("ai_turn_speed", nxt)


func _refresh_ai_speed_pill() -> void:
	if _ai_speed_btn == null:
		return
	var spd: String = _get_ai_turn_speed()
	match spd:
		"fast":
			_ai_speed_btn.text = "⚡2×"
		"instant":
			_ai_speed_btn.text = "⏩"
		_:
			_ai_speed_btn.text = "1×"
	_ai_speed_btn.custom_minimum_size = Vector2(roundf(52.0 * _ui_scale), roundf(32.0 * _ui_scale))
	_ai_speed_btn.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * _ui_scale)), 12, 22))


func set_ai_turn_ticker(msg: String) -> void:
	if _ai_turn_ticker_label == null:
		return
	var cleaned: String = msg.strip_edges()
	_ai_turn_ticker_label.text = cleaned
	_ai_turn_ticker_label.visible = not cleaned.is_empty()
	_layout_minimap_and_alerts()


func show_ai_turn_banner(info: Dictionary, ticker_msg: String = "") -> void:
	_ai_turn_active = true
	close_yield_popover()
	close_combat_versus()
	if _alert_strip != null:
		_alert_strip.visible = false
	if _ai_turn_banner == null:
		return
	var cname: String = str(info.get("name", "AI Rival"))
	var leader: String = str(info.get("leader", ""))
	var is_raider: bool = bool(info.get("is_raider", false))
	var idx: int = int(info.get("ai_index", 1))
	var tot: int = maxi(1, int(info.get("ai_total", 1)))
	var col_hex: String = str(info.get("color", "#eab308"))
	var acc_hex: String = str(info.get("accent_color", "#1e293b"))
	var emb: String = str(info.get("emblem", "AI"))
	var ncol: Color = Color.from_string(col_hex, Color(0.95, 0.76, 0.12))

	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.15, 0.96)
	sb.border_color = ncol
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = int(roundf(14.0 * _ui_scale))
	sb.content_margin_right = int(roundf(14.0 * _ui_scale))
	sb.content_margin_top = int(roundf(6.0 * _ui_scale))
	sb.content_margin_bottom = int(roundf(6.0 * _ui_scale))
	_ai_turn_banner.add_theme_stylebox_override("panel", sb)

	for ch: Node in _ai_turn_badge_slot.get_children():
		_ai_turn_badge_slot.remove_child(ch)
		ch.queue_free()
	var ai_nid: String = str(info.get("nation_id", ""))
	var ai_unknown: bool = bool(info.get("is_unmet", false)) or emb == "?"
	_ai_turn_badge_slot.add_child(_make_civ_color_badge(col_hex, acc_hex, emb, roundf(30.0 * _ui_scale), ai_nid, ai_unknown))

	if is_raider:
		_ai_turn_label.text = "⏳ %s acting… (%d/%d)" % [cname, idx, tot]
	elif not leader.is_empty():
		_ai_turn_label.text = "⏳ %s (%s) playing… (%d/%d)" % [cname, leader, idx, tot]
	else:
		_ai_turn_label.text = "⏳ %s playing… (%d/%d)" % [cname, idx, tot]
	_ai_turn_label.add_theme_font_size_override("font_size", clampi(int(roundf(17.0 * _ui_scale)), 14, 26))
	_refresh_ai_speed_pill()
	if _ai_turn_ticker_label != null:
		if not ticker_msg.is_empty():
			_ai_turn_ticker_label.text = ticker_msg
			_ai_turn_ticker_label.visible = true
		else:
			_ai_turn_ticker_label.visible = false
		_ai_turn_ticker_label.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * _ui_scale)), 11, 19))
	_ai_turn_banner.visible = true
	if primary_fab != null:
		primary_fab.disabled = true
		primary_fab.icon = null
		primary_fab.text = "⏳ AI…"
		primary_fab.tooltip_text = "Waiting for AI Rivals"
	if undo_button != null:
		undo_button.disabled = true
	_layout_minimap_and_alerts()


func hide_ai_turn_banner() -> void:
	_ai_turn_active = false
	if _ai_turn_banner != null:
		_ai_turn_banner.visible = false
	if _ai_turn_ticker_label != null:
		_ai_turn_ticker_label.text = ""
		_ai_turn_ticker_label.visible = false
	if _alert_strip != null:
		_alert_strip.visible = (_alert_strip.get_child_count() > 0)
	if primary_fab != null:
		primary_fab.disabled = false
	_layout_minimap_and_alerts()


func is_ai_turn_banner_visible() -> bool:
	return _ai_turn_active and _ai_turn_banner != null and _ai_turn_banner.visible


func get_ai_speed_button() -> Button:
	return _ai_speed_btn


func _make_civ_color_badge(color_hex: String, accent_hex: String, emblem: String, size_px: float = 26.0, nation_id: String = "", is_unknown: bool = false) -> PanelContainer:
	## Crisp Hand-Inked Heraldic Faction Crest (or '?' unknown seal for unmet civs) with clean Two-Tone fallback
	## for Diplomacy, Victory Race, and AI Turn Banner.
	var badge: PanelContainer = PanelContainer.new()
	badge.custom_minimum_size = Vector2(size_px, size_px)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var crest_tex: Texture2D = null
	if _structure_sprites != null:
		if is_unknown or emblem == "?":
			crest_tex = _structure_sprites.get_unknown_crest_texture()
		elif not nation_id.is_empty():
			crest_tex = _structure_sprites.get_crest_texture(nation_id)
	if crest_tex != null:
		var tsb: StyleBoxEmpty = StyleBoxEmpty.new()
		badge.add_theme_stylebox_override("panel", tsb)
		var tr: TextureRect = TextureRect.new()
		tr.texture = crest_tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(size_px, size_px)
		badge.add_child(tr)
		return badge
	var pcol: Color = Color.from_string(color_hex, Color(0.24, 0.56, 0.96))
	var acol: Color = Color.from_string(accent_hex, pcol.darkened(0.45))
	var bsb: StyleBoxFlat = StyleBoxFlat.new()
	bsb.bg_color = pcol
	bsb.border_color = acol
	bsb.set_border_width_all(2)
	bsb.set_corner_radius_all(int(roundf(size_px * 0.28)))
	bsb.set_content_margin_all(1)
	badge.add_theme_stylebox_override("panel", bsb)
	var lbl: Label = Label.new()
	lbl.text = "?" if is_unknown else emblem.substr(0, 2)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var lum: float = pcol.r * 0.299 + pcol.g * 0.587 + pcol.b * 0.114
	lbl.add_theme_color_override("font_color", Color(0.06, 0.07, 0.10) if lum > 0.56 else Color(0.98, 0.97, 0.94))
	lbl.add_theme_font_size_override("font_size", clampi(int(roundf(size_px * 0.44)), 9, 16))
	badge.add_child(lbl)
	return badge


func _refresh_minimap_toggle_plaque() -> void:
	if _minimap_toggle_btn == null:
		return
	var sc: float = _ui_scale
	var m_sz: Vector2 = Vector2(roundf(76.0 * sc), roundf(40.0 * sc))
	IconLibrary.apply_plaque_button(
		_minimap_toggle_btn,
		_icons.get_icon("btn_minimap"),
		m_sz,
		"🗺" if _minimap_collapsed else "🗺 ▴",
		"Expand Minimap" if _minimap_collapsed else "Collapse Minimap",
		"▾" if _minimap_collapsed else "▴",
		Color(0.0, 0.0, 0.0, 0.0),
		sc
	)


func set_minimap_collapsed(collapsed: bool) -> void:
	_minimap_collapsed = collapsed
	if _minimap_panel != null:
		_minimap_panel.visible = not _minimap_collapsed
	_refresh_minimap_toggle_plaque()
	if _minimap_dock != null:
		_minimap_dock.size = Vector2.ZERO
	_layout_minimap_and_alerts()


func apply_safe_area_insets(
	override_safe_rect: Rect2i = Rect2i(-1, -1, -1, -1),
	override_win_size: Vector2i = Vector2i(-1, -1)
) -> void:
	var left: float = 0.0
	var top: float = 0.0
	var right: float = 0.0
	var bottom: float = 0.0
	var safe_r: Rect2i = override_safe_rect
	var win_sz: Vector2i = override_win_size
	if safe_r.size.x <= 0 or win_sz.x <= 0:
		safe_r = DisplayServer.get_display_safe_area()
		win_sz = DisplayServer.window_get_size()
	if safe_r.size.x > 0 and safe_r.size.y > 0 and win_sz.x > 0 and win_sz.y > 0:
		var vp_sz: Vector2 = Vector2(float(win_sz.x), float(win_sz.y))
		if is_inside_tree() and get_viewport() != null:
			var vr: Vector2 = get_viewport().get_visible_rect().size
			if vr.x > 1.0 and vr.y > 1.0:
				vp_sz = vr
		var sx: float = vp_sz.x / float(win_sz.x)
		var sy: float = vp_sz.y / float(win_sz.y)
		left = clampf(float(safe_r.position.x) * sx, 0.0, vp_sz.x * 0.25)
		top = clampf(float(safe_r.position.y) * sy, 0.0, vp_sz.y * 0.25)
		right = clampf(float(win_sz.x - safe_r.end.x) * sx, 0.0, vp_sz.x * 0.25)
		bottom = clampf(float(win_sz.y - safe_r.end.y) * sy, 0.0, vp_sz.y * 0.25)
	_safe_insets = {
		"left": roundf(left),
		"top": roundf(top),
		"right": roundf(right),
		"bottom": roundf(bottom),
	}
	if _touch_tooltip != null:
		_touch_tooltip.set_safe_insets(_safe_insets["left"], _safe_insets["top"], _safe_insets["right"], _safe_insets["bottom"])
	if _guided_tutorial != null:
		_guided_tutorial.set_safe_insets(_safe_insets["left"], _safe_insets["top"], _safe_insets["right"], _safe_insets["bottom"])
	_apply_safe_chrome_offsets()


func get_safe_insets() -> Dictionary:
	return _safe_insets.duplicate()


func _compute_topbar_plaque_size() -> Vector2:
	var sc: float = _ui_scale
	var sl: float = float(_safe_insets.get("left", 0.0))
	var sr: float = float(_safe_insets.get("right", 0.0))
	var vp_w: float = get_viewport().get_visible_rect().size.x if (is_inside_tree() and get_viewport() != null) else 1280.0
	if vp_w <= 200.0:
		vp_w = 1280.0
	var ideal_w: float = roundf(66.0 * sc)
	var ideal_h: float = roundf(44.0 * sc)
	var left_w: float = top_left_panel.get_combined_minimum_size().x if top_left_panel != null else roundf(430.0 * sc)
	if left_w < 120.0:
		left_w = roundf(430.0 * sc)
	var min_gap: float = roundf(32.0 * sc)
	var safe_w: float = vp_w - sl - sr - 16.0
	var avail_right_w: float = safe_w - left_w - min_gap
	var chrome_w: float = 6.0 * 5.0 + 30.0
	var btn_w: float = ideal_w
	if 7.0 * btn_w + chrome_w > avail_right_w:
		btn_w = clampf(floorf((avail_right_w - chrome_w) / 7.0), 46.0, ideal_w)
	return Vector2(btn_w, ideal_h)


func _get_drawer_dock_height() -> float:
	var sc: float = _ui_scale
	if _drawer_collapsed:
		return roundf(68.0 * sc)
	var vp_h: float = get_viewport().get_visible_rect().size.y if is_inside_tree() and get_viewport() != null else 720.0
	if vp_h <= 100.0:
		vp_h = 720.0
	var util_btn_h: float = roundf(48.0 * sc)
	var util_h: float = util_btn_h * 2.0 + 6.0
	var grid_h: float = 0.0
	if drawer_actions != null and drawer_actions.visible and drawer_actions.get_child_count() > 0:
		var act_cnt: int = drawer_actions.get_child_count()
		var cols: int = maxi(1, drawer_actions.columns)
		var rows: int = int(ceil(float(act_cnt) / float(cols)))
		var tile_h: float = maxf(roundf(UITheme.dp_to_px(42.0, vp_h)), roundf(58.0 * sc))
		for ch: Node in drawer_actions.get_children():
			if ch is Control:
				tile_h = maxf(tile_h, (ch as Control).custom_minimum_size.y)
		grid_h = maxf(float(rows) * tile_h + float(maxi(0, rows - 1)) * 6.0, drawer_actions.get_combined_minimum_size().y)
	var info_h: float = roundf(80.0 * sc)
	if _drawer_stats_flow != null and _drawer_stats_flow.visible:
		info_h += roundf(28.0 * sc)
	if _stack_strip != null and _stack_strip.visible:
		info_h += roundf(34.0 * sc)
	if _co_entity_btn != null and _co_entity_btn.visible:
		info_h += roundf(32.0 * sc)
	if drawer_info_col != null and drawer_info_col.size.x >= 200.0:
		info_h = maxf(info_h, drawer_info_col.get_combined_minimum_size().y)
	var chrome_v_pad: float = 14.0 + 8.0 + roundf(20.0 * sc)
	var needed: float = ceilf(maxf(util_h, maxf(grid_h, info_h)) + chrome_v_pad)
	var max_safe_h: float = maxf(180.0, vp_h - float(_safe_insets.get("top", 0.0)) - float(_safe_insets.get("bottom", 0.0)) - roundf(110.0 * sc))
	return minf(needed, max_safe_h)


func _apply_safe_chrome_offsets() -> void:
	var sc: float = _ui_scale
	var sl: float = float(_safe_insets.get("left", 0.0))
	var st_pad: float = float(_safe_insets.get("top", 0.0))
	var sr: float = float(_safe_insets.get("right", 0.0))
	var sb_pad: float = float(_safe_insets.get("bottom", 0.0))

	if top_bar != null:
		var top_h: float = roundf(62.0 * sc)
		if top_left_panel != null:
			top_h = maxf(top_h, ceilf(top_left_panel.get_combined_minimum_size().y))
		if top_right_panel != null:
			top_h = maxf(top_h, ceilf(top_right_panel.get_combined_minimum_size().y))
		top_bar.offset_left = sl + 8.0
		top_bar.offset_right = -(sr + 8.0)
		top_bar.offset_top = st_pad + 4.0
		top_bar.offset_bottom = st_pad + 4.0 + top_h
	if zoom_controls != null:
		var zw: float = roundf(66.0 * sc)
		zoom_controls.offset_right = -(8.0 + sr)
		zoom_controls.offset_left = -(zw + 8.0 + sr)
	if bottom_dock != null:
		var dock_h: float = _get_drawer_dock_height()
		bottom_dock.offset_left = sl
		bottom_dock.offset_right = -sr
		bottom_dock.offset_bottom = -sb_pad
		bottom_dock.offset_top = -(sb_pad + dock_h)
	if modal_backdrop != null:
		var mm: MarginContainer = modal_backdrop.get_node_or_null("ModalMargin") as MarginContainer
		if mm != null:
			mm.add_theme_constant_override("margin_left", int(roundf(14.0 + sl)))
			mm.add_theme_constant_override("margin_right", int(roundf(14.0 + sr)))
			mm.add_theme_constant_override("margin_top", int(roundf(12.0 + st_pad)))
			mm.add_theme_constant_override("margin_bottom", int(roundf(12.0 + sb_pad)))
		if modal_backdrop.visible:
			_enforce_modal_viewport_bounds()
	_layout_minimap_and_alerts()
	_layout_drawer_extras()


func _layout_minimap_and_alerts() -> void:
	var sc: float = _ui_scale
	var sl: float = float(_safe_insets.get("left", 0.0))
	var st_pad: float = float(_safe_insets.get("top", 0.0))
	var sr: float = float(_safe_insets.get("right", 0.0))
	var top_y: float = (top_bar.offset_bottom if top_bar != null else (st_pad + roundf(66.0 * sc))) + 6.0
	if _minimap_dock != null:
		_minimap_dock.position = Vector2(10.0 + sl, top_y)
		if _minimap_panel != null:
			_minimap_panel.custom_minimum_size = Vector2(roundf(182.0 * sc), roundf(116.0 * sc))
		_refresh_minimap_toggle_plaque()
		_minimap_dock.reset_size()
	if _alert_strip != null:
		# Compact vertical icon-pill alert rail dynamically sized to its active alerts (never clips or scrolls!)
		var rail_w: float = roundf(188.0 * sc)
		var rail_h: float = maxf(roundf(44.0 * sc), ceilf(_alert_strip.get_combined_minimum_size().y + 6.0))
		_alert_strip.offset_right = -(sr + 10.0)
		_alert_strip.offset_left = -(sr + 10.0 + rail_w)
		_alert_strip.offset_top = top_y
		_alert_strip.offset_bottom = top_y + rail_h
		if _ai_turn_active:
			_alert_strip.visible = false
	if _ai_turn_banner != null:
		var has_ticker: bool = _ai_turn_ticker_label != null and _ai_turn_ticker_label.visible
		var banner_h: float = roundf(68.0 * sc) if has_ticker else roundf(48.0 * sc)
		var half_w: float = roundf(250.0 * sc)
		var vp_w: float = get_viewport().get_visible_rect().size.x if is_inside_tree() and get_viewport() != null else 1280.0
		if vp_w > 200.0:
			var max_half: float = maxf(160.0, vp_w * 0.5 - maxf(sl, sr) - roundf(82.0 * sc))
			half_w = minf(half_w, max_half)
		_ai_turn_banner.offset_left = -half_w
		_ai_turn_banner.offset_right = half_w
		_ai_turn_banner.offset_top = top_y + 2.0
		_ai_turn_banner.offset_bottom = top_y + banner_h
	if toast_label != null:
		var ai_extra: float = (roundf(72.0 * sc) if (_ai_turn_ticker_label != null and _ai_turn_ticker_label.visible) else roundf(52.0 * sc))
		var extra_y: float = ai_extra if (_ai_turn_banner != null and _ai_turn_banner.visible) else 0.0
		var toast_y: float = top_y + extra_y
		toast_label.offset_top = toast_y
		toast_label.offset_bottom = toast_y + roundf(38.0 * sc)


func _layout_drawer_extras() -> void:
	var sc: float = _ui_scale
	var sl: float = float(_safe_insets.get("left", 0.0))
	var st_pad: float = float(_safe_insets.get("top", 0.0))
	var sr: float = float(_safe_insets.get("right", 0.0))
	var sb_pad: float = float(_safe_insets.get("bottom", 0.0))
	var dock_h: float = _get_drawer_dock_height()
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() and get_viewport() != null else Vector2(1280.0, 720.0)
	if vp_sz.x <= 1.0 or vp_sz.y <= 1.0:
		vp_sz = Vector2(1280.0, 720.0)
	var top_bottom_y: float = (top_bar.offset_bottom if top_bar != null else (st_pad + roundf(66.0 * sc))) + 6.0
	var drawer_top_y: float = vp_sz.y - sb_pad - dock_h
	var avail_mid_h: float = maxf(160.0, drawer_top_y - top_bottom_y - 12.0)

	if _builder_ribbon != null and _builder_ribbon.visible:
		var rib_w: float = maxf(240.0, vp_sz.x - sl - sr - roundf(166.0 * sc))
		_builder_ribbon.custom_minimum_size = Vector2(minf(rib_w, roundf(680.0 * sc)), 0.0)
		_builder_ribbon.size = Vector2(minf(rib_w, roundf(680.0 * sc)), roundf(56.0 * sc))
		_builder_ribbon.reset_size()
		var rsz: Vector2 = _builder_ribbon.get_combined_minimum_size()
		_builder_ribbon.size = Vector2(minf(rib_w, maxf(rsz.x, roundf(220.0 * sc))), maxf(rsz.y, roundf(52.0 * sc)))
		_builder_ribbon.position = Vector2(sl + 10.0, maxf(top_bottom_y, drawer_top_y - _builder_ribbon.size.y - 6.0))

	if _yield_popover != null and _yield_popover.visible:
		var yw: float = minf(roundf(320.0 * sc), vp_sz.x - sl - sr - 20.0)
		_preseed_modal_autowrap_widths(_yield_popover, yw)
		if _yield_popover_vbox != null:
			_yield_popover_vbox.size = Vector2(maxf(120.0, yw - 22.0), 0.0)
			_yield_popover_vbox.reset_size()
			_yield_popover_vbox.queue_sort()
		_yield_popover.custom_minimum_size = Vector2(yw, 0.0)
		_yield_popover.size = Vector2(yw, 0.0)
		_yield_popover.reset_size()
		var ysz: Vector2 = _yield_popover.get_combined_minimum_size()
		var pw: float = maxf(yw, ysz.x)
		var ph: float = minf(ysz.y, maxf(180.0, vp_sz.y - top_bottom_y - sb_pad - 16.0))
		_yield_popover.size = Vector2(pw, ph)
		var ax: float = sl + 16.0
		if _yield_popover_anchor != null and is_instance_valid(_yield_popover_anchor):
			ax = _yield_popover_anchor.get_global_rect().position.x
		ax = clampf(ax, sl + 10.0, maxf(sl + 10.0, vp_sz.x - sr - pw - 10.0))
		_yield_popover.position = Vector2(ax, top_bottom_y)

	if _combat_versus_card != null and _combat_versus_card.visible:
		var cw: float = minf(roundf(620.0 * sc), vp_sz.x - sl - sr - 28.0)
		_preseed_modal_autowrap_widths(_combat_versus_card, cw)
		if _combat_versus_vbox != null:
			_combat_versus_vbox.size = Vector2(maxf(200.0, cw - 24.0), 0.0)
			_combat_versus_vbox.reset_size()
			_combat_versus_vbox.queue_sort()
		_combat_versus_card.custom_minimum_size = Vector2(cw, 0.0)
		_combat_versus_card.size = Vector2(cw, 0.0)
		_combat_versus_card.reset_size()
		var csz: Vector2 = _combat_versus_card.get_combined_minimum_size()
		var card_w: float = maxf(cw, minf(csz.x, vp_sz.x - sl - sr - 24.0))
		var card_h: float = minf(csz.y, maxf(180.0, avail_mid_h))
		_combat_versus_card.size = Vector2(card_w, card_h)
		var cx: float = clampf((vp_sz.x - card_w) * 0.5, sl + 12.0, maxf(sl + 12.0, vp_sz.x - sr - card_w - 12.0))
		var cy: float = maxf(top_bottom_y, drawer_top_y - card_h - 10.0)
		_combat_versus_card.position = Vector2(cx, cy)


func sync_minimap(state: GameState, ruleset: Ruleset, viewer_nation_id: String, map_world_rect: Rect2) -> void:
	if _minimap_panel != null:
		_minimap_panel.sync_state(state, ruleset, viewer_nation_id, map_world_rect)


func update_minimap_camera(visible_world_rect: Rect2) -> void:
	if _minimap_panel != null:
		_minimap_panel.set_camera_rect(visible_world_rect)


func clear_turn_alerts() -> void:
	if _alert_strip == null:
		return
	for c: Node in _alert_strip.get_children():
		_alert_strip.remove_child(c)
		c.queue_free()
	_alert_strip.visible = false
	_layout_minimap_and_alerts()


func _dismiss_alert_pill(pill: Control) -> void:
	if pill == null or _alert_strip == null:
		return
	if pill.get_parent() == _alert_strip:
		_alert_strip.remove_child(pill)
		pill.queue_free()
	var remaining_alerts: int = 0
	for ch: Node in _alert_strip.get_children():
		if str(ch.name) != "DismissAlertsBtn":
			remaining_alerts += 1
	if remaining_alerts <= 0:
		clear_turn_alerts()


func populate_turn_alerts(alerts: Array[Dictionary]) -> void:
	clear_turn_alerts()
	if _alert_strip == null or alerts.is_empty():
		return
	var shown: int = mini(4, alerts.size())
	var fs: int = clampi(int(roundf(14.0 * _ui_scale)), 12, 21)
	var pill_h: float = roundf(40.0 * _ui_scale)
	for i: int in range(shown):
		var ev: Dictionary = alerts[i]
		var cat: String = str(ev.get("category", "event"))
		var summary: String = str(ev.get("summary", ""))
		var ex: int = int(ev.get("x", -1))
		var ey: int = int(ev.get("y", -1))
		var short_s: String = summary if summary.length() <= 16 else (summary.substr(0, 15) + "…")
		var ic: String = _alert_category_icon(cat)
		var chip: Button = Button.new()
		chip.name = "AlertPill_%d" % i
		chip.text = "%s %s" % [ic, short_s]
		chip.tooltip_text = "%s (Tap to jump • Swipe right to dismiss)" % (summary if not summary.is_empty() else "View Event")
		chip.custom_minimum_size = Vector2(roundf(156.0 * _ui_scale), pill_h)
		chip.size_flags_horizontal = Control.SIZE_SHRINK_END
		chip.add_theme_font_size_override("font_size", fs)
		var bcol: Color = _alert_category_color(cat)
		var csb: StyleBoxFlat = StyleBoxFlat.new()
		csb.bg_color = Color(0.06, 0.09, 0.15, 0.94)
		csb.border_color = bcol
		csb.set_border_width_all(2)
		csb.set_corner_radius_all(18)
		csb.content_margin_left = 10
		csb.content_margin_right = 10
		csb.content_margin_top = 4
		csb.content_margin_bottom = 4
		chip.add_theme_stylebox_override("normal", csb)
		var hsb: StyleBoxFlat = csb.duplicate() as StyleBoxFlat
		hsb.bg_color = Color(0.12, 0.18, 0.28, 0.96)
		chip.add_theme_stylebox_override("hover", hsb)
		chip.add_theme_stylebox_override("pressed", hsb)
		var swipe_state: Dictionary = {"start_x": 0.0, "tracking": false, "swiped": false}
		chip.gui_input.connect(func(ev_in: InputEvent) -> void:
			if ev_in is InputEventScreenTouch:
				var st_in: InputEventScreenTouch = ev_in as InputEventScreenTouch
				if st_in.pressed:
					swipe_state["start_x"] = st_in.position.x
					swipe_state["tracking"] = true
					swipe_state["swiped"] = false
				else:
					swipe_state["tracking"] = false
			elif ev_in is InputEventScreenDrag and bool(swipe_state["tracking"]):
				var sd: InputEventScreenDrag = ev_in as InputEventScreenDrag
				if sd.position.x - float(swipe_state["start_x"]) > 36.0:
					swipe_state["swiped"] = true
					swipe_state["tracking"] = false
					_dismiss_alert_pill(chip)
		)
		chip.pressed.connect(func() -> void:
			if bool(swipe_state["swiped"]):
				return
			_dismiss_alert_pill(chip)
			if ex >= 0 and ey >= 0:
				jump_to_cell_requested.emit(Vector2i(ex, ey))
			elif cat == "threat":
				open_world_hub_modal("victory")
			elif cat == "diplomacy":
				open_world_hub_modal("diplomacy")
			else:
				open_world_hub_modal("log")
		)
		_alert_strip.add_child(chip)

	var dismiss_btn: Button = Button.new()
	dismiss_btn.name = "DismissAlertsBtn"
	dismiss_btn.text = "✕ Clear"
	dismiss_btn.tooltip_text = "Dismiss All Alerts"
	dismiss_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	dismiss_btn.custom_minimum_size = Vector2(roundf(76.0 * _ui_scale), roundf(32.0 * _ui_scale))
	dismiss_btn.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * _ui_scale)), 11, 19))
	dismiss_btn.pressed.connect(clear_turn_alerts)
	_alert_strip.add_child(dismiss_btn)

	_alert_strip.visible = not _ai_turn_active
	_layout_minimap_and_alerts()


static func _alert_category_icon(cat: String) -> String:
	match cat:
		"combat", "capture":
			return "⚔"
		"wonder":
			return "🌟"
		"threat", "elimination":
			return "⚠"
		"diplomacy":
			return "🤝"
		"unit":
			return "🧭"
		"tech":
			return "🔬"
		"build", "city":
			return "🏛"
		_:
			return "📰"


static func _alert_category_color(cat: String) -> Color:
	match cat:
		"combat", "capture", "threat", "elimination":
			return Color(0.95, 0.32, 0.28, 0.96)
		"wonder", "tech":
			return Color(0.98, 0.82, 0.24, 0.96)
		"diplomacy":
			return Color(0.76, 0.52, 0.98, 0.96)
		_:
			return Color(0.30, 0.82, 0.95, 0.96)


func _on_modal_backdrop_gui_input(event: InputEvent) -> void:
	if not modal_backdrop.visible:
		return
	var tapped_pos: Vector2 = Vector2(-9999.0, -9999.0)
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			tapped_pos = modal_backdrop.global_position + mb.position
	elif event is InputEventScreenTouch:
		var st_ev: InputEventScreenTouch = event as InputEventScreenTouch
		if st_ev.pressed:
			tapped_pos = modal_backdrop.global_position + st_ev.position
	if tapped_pos.x > -9000.0 and not modal_panel.get_global_rect().has_point(tapped_pos):
		close_modal()
		modal_backdrop.accept_event()


func _on_drawer_deselect_pressed() -> void:
	if _drawer_preview_active:
		cancel_preview_requested.emit()
	else:
		deselect_requested.emit()


func _refresh_drawer_utility_buttons() -> void:
	var r: Ruleset = _engine.ruleset if _engine != null else null
	var u_px: float = maxf(roundf(46.0 * _ui_scale), roundf(UITheme.dp_to_px(40.0) * 0.92))
	var ic_px: int = clampi(int(roundf(26.0 * _ui_scale)), 20, 38)
	if drawer_collapse_button != null:
		drawer_collapse_button.custom_minimum_size = Vector2(u_px, u_px)
		var col_ic: Texture2D = _icons.get_icon("btn_expand" if _drawer_collapsed else "btn_collapse")
		IconLibrary.apply_button_icon(
			drawer_collapse_button, col_ic, ic_px, "",
			"▴" if _drawer_collapsed else "▾",
			"Expand Drawer" if _drawer_collapsed else "Collapse Drawer"
		)
		UITheme.style_slot_icon_button(drawer_collapse_button, Color(0, 0, 0, 0), r)
	if drawer_deselect_button != null:
		drawer_deselect_button.custom_minimum_size = Vector2(u_px, u_px)
		var cls_ic: Texture2D = _icons.get_icon("btn_close")
		IconLibrary.apply_button_icon(
			drawer_deselect_button, cls_ic, ic_px, "", "✕",
			"Cancel Preview" if _drawer_preview_active else "Deselect"
		)
		UITheme.style_slot_icon_button(drawer_deselect_button, Color(0, 0, 0, 0), r)
		drawer_deselect_button.disabled = not _drawer_has_selection
		drawer_deselect_button.visible = not _drawer_collapsed


func _toggle_drawer_collapsed() -> void:
	_set_drawer_collapsed(not _drawer_collapsed)


func _set_drawer_collapsed(collapsed: bool) -> void:
	_drawer_collapsed = collapsed
	drawer_details.visible = not _drawer_collapsed
	drawer_actions.visible = (not _drawer_collapsed) and drawer_actions.get_child_count() > 0
	if _drawer_stats_flow != null:
		_drawer_stats_flow.visible = (not _drawer_collapsed) and _drawer_stats_flow.get_child_count() > 0
	if _stack_strip != null:
		_stack_strip.visible = (not _drawer_collapsed) and _stack_strip.get_child_count() > 0
	if _co_entity_btn != null:
		_co_entity_btn.visible = (not _drawer_collapsed) and not _co_entity_btn.text.is_empty()
	if _builder_ribbon != null:
		_builder_ribbon.visible = (not _drawer_collapsed) and _builder_ribbon_flow != null and _builder_ribbon_flow.get_child_count() > 0
	_refresh_drawer_utility_buttons()
	_apply_safe_chrome_offsets()


func is_yield_popover_open() -> bool:
	return _yield_popover != null and _yield_popover.visible


func close_yield_popover() -> void:
	if _yield_popover != null:
		_yield_popover.visible = false
	_yield_popover_id = ""
	_yield_popover_anchor = null


func open_yield_popover(yield_id: String, anchor_ctrl: Control = null) -> void:
	## Phase 2.4: Tappable Top-Bar Yield Breakdown Popover showing per-city & empire sources!
	if _engine == null or _engine.state == null or _yield_popover == null or _yield_popover_vbox == null:
		return
	if _yield_popover.visible and _yield_popover_id == yield_id:
		close_yield_popover()
		return
	close_combat_versus()
	_yield_popover_id = yield_id
	_yield_popover_anchor = anchor_ctrl
	for ch: Node in _yield_popover_vbox.get_children():
		_yield_popover_vbox.remove_child(ch)
		ch.queue_free()

	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var ydef: Dictionary = r.get_yield(yield_id)
	var yname: String = str(ydef.get("name", yield_id.capitalize()))
	var yic: String = _yield_icon(r, yield_id)
	var income: Dictionary = _engine.get_nation_income(_human_nid)
	var net_val: int = int(income.get(yield_id, 0))
	var nation: Dictionary = st.nations.get(_human_nid, {}) as Dictionary
	var curr_yid: String = r.get_yield_id_for_role("currency", "gold")
	var exp_yid: String = r.get_yield_id_for_role("expansion", "culture")

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 8)
	var h_lbl: Label = Label.new()
	h_lbl.text = "%s %s Breakdown" % [yic, yname]
	h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(18.0 * _ui_scale)), 15, 26))
	h_lbl.add_theme_color_override("font_color", Color(0.99, 0.90, 0.45))
	UITheme.apply_display_font(h_lbl, r)
	hdr_row.add_child(h_lbl)
	var close_p: Button = Button.new()
	close_p.text = "✕"
	close_p.custom_minimum_size = Vector2(roundf(34.0 * _ui_scale), roundf(34.0 * _ui_scale))
	close_p.pressed.connect(close_yield_popover)
	hdr_row.add_child(close_p)
	_yield_popover_vbox.add_child(hdr_row)

	var body_fs: int = clampi(int(roundf(15.0 * _ui_scale)), 13, 22)
	var city_total: int = 0
	var cities_list: Array[Dictionary] = st.get_nation_cities(_human_nid)
	var shown_cities: int = 0
	for c: Dictionary in cities_list:
		var cy: Dictionary = CommandProcessor.compute_city_yields(st, r, c)
		var cv: int = int(cy.get(yield_id, 0))
		city_total += cv
		if shown_cities < 4:
			var cl: Label = Label.new()
			cl.text = "  • %s: %s%d" % [str(c["name"]), "+" if cv >= 0 else "", cv]
			cl.add_theme_font_size_override("font_size", body_fs)
			cl.add_theme_color_override("font_color", Color(0.88, 0.93, 0.98))
			_yield_popover_vbox.add_child(cl)
			shown_cities += 1
	if cities_list.size() > 4:
		var more_l: Label = Label.new()
		more_l.text = "  • (+%d more cities)" % (cities_list.size() - 4)
		more_l.add_theme_font_size_override("font_size", clampi(body_fs - 1, 12, 20))
		more_l.add_theme_color_override("font_color", Color(0.72, 0.80, 0.90))
		_yield_popover_vbox.add_child(more_l)

	var other_delta: int = net_val - city_total
	if other_delta != 0 or cities_list.is_empty():
		var ol: Label = Label.new()
		var other_lbl: String = "Upkeep / Policies / Trade" if other_delta < 0 else "Policies / Trade / Palace"
		ol.text = "  • %s: %s%d" % [other_lbl, "+" if other_delta >= 0 else "", other_delta]
		ol.add_theme_font_size_override("font_size", body_fs)
		ol.add_theme_color_override("font_color", Color(1.0, 0.54, 0.48) if other_delta < 0 else Color(0.58, 0.94, 0.72))
		_yield_popover_vbox.add_child(ol)

	var net_l: Label = Label.new()
	var bank_txt: String = ""
	if yield_id == curr_yid:
		bank_txt = "  (Treasury: %d)" % int(nation.get("treasury", 0))
	elif yield_id == exp_yid:
		bank_txt = "  (Bank: %d)" % int(nation.get("policy_points", 0))
	net_l.text = "Net %s: %s%d / turn%s" % [yname, "+" if net_val >= 0 else "", net_val, bank_txt]
	net_l.add_theme_font_size_override("font_size", clampi(int(roundf(16.0 * _ui_scale)), 14, 24))
	net_l.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82))
	_yield_popover_vbox.add_child(net_l)

	var det_btn: Button = Button.new()
	det_btn.name = "YieldDetailsButton"
	det_btn.text = "Empire Details →"
	det_btn.custom_minimum_size = Vector2(0, roundf(42.0 * _ui_scale))
	det_btn.pressed.connect(func() -> void:
		close_yield_popover()
		open_empire_hub_modal("cities")
	)
	_yield_popover_vbox.add_child(det_btn)

	_yield_popover.visible = true
	_layout_drawer_extras()


func is_combat_versus_open() -> bool:
	return _combat_versus_card != null and _combat_versus_card.visible


func close_combat_versus() -> void:
	if _combat_versus_card != null:
		_combat_versus_card.visible = false


func get_builder_ribbon_buttons() -> Array[Button]:
	var out: Array[Button] = []
	if _builder_ribbon_flow != null:
		for ch: Node in _builder_ribbon_flow.get_children():
			if ch is Button:
				out.append(ch as Button)
	return out


func get_stack_strip_buttons() -> Array[Button]:
	var out: Array[Button] = []
	if _stack_strip != null:
		for ch: Node in _stack_strip.get_children():
			if ch is Button:
				out.append(ch as Button)
	return out


func _input(event: InputEvent) -> void:
	# Dismiss Yield Breakdown Popover when tapping anywhere outside it (and outside TopBar).
	if not is_yield_popover_open():
		return
	var tap_pos: Vector2 = Vector2(-9999.0, -9999.0)
	if event is InputEventScreenTouch:
		var st_e: InputEventScreenTouch = event as InputEventScreenTouch
		if st_e.pressed:
			tap_pos = st_e.position
	elif event is InputEventMouseButton:
		var mb_e: InputEventMouseButton = event as InputEventMouseButton
		if mb_e.pressed and mb_e.button_index == MOUSE_BUTTON_LEFT:
			tap_pos = mb_e.position
	if tap_pos.x > -9000.0:
		var in_pop: bool = _yield_popover.get_global_rect().has_point(tap_pos)
		var in_top_l: bool = top_left_panel != null and top_left_panel.visible and top_left_panel.get_global_rect().has_point(tap_pos)
		var in_top_r: bool = top_right_panel != null and top_right_panel.visible and top_right_panel.get_global_rect().has_point(tap_pos)
		if not in_pop and not in_top_l and not in_top_r:
			close_yield_popover()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_label.visible = false
	if _modal_settle_frames > 0:
		_modal_settle_frames -= 1
		if modal_backdrop != null and modal_backdrop.visible and _modal_is_compact:
			_enforce_modal_viewport_bounds(_modal_layout_epoch, 1)


func blocks_screen_point(screen_pos: Vector2) -> bool:
	if modal_backdrop != null and modal_backdrop.visible:
		return true
	if _guided_tutorial != null and _guided_tutorial.is_active():
		if _guided_tutorial.get_coach_card_rect().has_point(screen_pos):
			return true
	for ctrl: Control in [top_left_panel, top_right_panel, context_drawer, primary_fab, zoom_controls, _minimap_dock, _ai_turn_banner, _builder_ribbon, _yield_popover, _combat_versus_card]:
		if ctrl != null and ctrl.visible and ctrl.get_global_rect().has_point(screen_pos):
			return true
	if _alert_strip != null and _alert_strip.visible:
		for ch: Node in _alert_strip.get_children():
			if ch is Control and (ch as Control).visible and (ch as Control).get_global_rect().has_point(screen_pos):
				return true
	return false


func bind_engine(engine: SimulationEngine, human_nation_id: String) -> void:
	_engine = engine
	_human_nid = human_nation_id
	var r: Ruleset = _engine.ruleset if _engine != null else null
	_icons.initialize(r)
	_unit_sprites.initialize(r)
	_structure_sprites.initialize(r)
	apply_ui_scale(float(_get_user_setting("ui_scale", 1.0)))


func get_icon_library() -> IconLibrary:
	return _icons


func get_unit_sprite_library() -> UnitSpriteLibrary:
	return _unit_sprites


func get_structure_sprite_library() -> StructureSpriteLibrary:
	return _structure_sprites


func _get_unit_preview_tex(type_id: String) -> Texture2D:
	if _unit_sprites == null or not _unit_sprites.has_unit_sprite(type_id):
		return null
	var pdata: Dictionary = _unit_sprites.get_pose_data(type_id, "idle", false)
	return pdata.get("texture", null) as Texture2D


func _make_unit_thumb_rect(type_id: String, px: float) -> TextureRect:
	var tex: Texture2D = _get_unit_preview_tex(type_id)
	if tex == null:
		return null
	var tr: TextureRect = TextureRect.new()
	tr.name = "UnitSpriteThumb_" + type_id
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(roundf(px), roundf(px))
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _make_building_thumb_rect(bid: String, px: float) -> TextureRect:
	if _structure_sprites == null:
		return null
	var tex: Texture2D = _structure_sprites.get_building_texture(bid)
	if tex == null:
		return null
	var tr: TextureRect = TextureRect.new()
	tr.name = "BuildingSpriteThumb_" + bid
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(roundf(px), roundf(px))
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _make_improvement_thumb_rect(imp_id: String, px: float) -> TextureRect:
	if _structure_sprites == null:
		return null
	var tex: Texture2D = _structure_sprites.get_improvement_texture(imp_id)
	if tex == null:
		return null
	var tr: TextureRect = TextureRect.new()
	tr.name = "ImprovementSpriteThumb_" + imp_id
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(roundf(px), roundf(px))
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _yield_minimalist_icon_id(r: Ruleset, yid: String) -> String:
	var ydef: Dictionary = r.get_yield(yid) if r != null else {}
	var role: String = str(ydef.get("role", ""))
	if _icons.has_icon(yid):
		return yid
	match role:
		"growth":
			return "food"
		"production":
			return "production"
		"currency":
			return "gold"
		"research":
			return "science"
		"expansion":
			return "culture"
	return "star"


func _improvement_minimalist_icon_id(iid: String) -> String:
	match iid:
		"farm":
			return "food"
		"mine":
			return "production"
		"lumber_mill":
			return "production"
		"trading_post":
			return "gold"
	return "production"


func _clear_drawer_stat_chips() -> void:
	if _drawer_stats_flow == null:
		return
	for c: Node in _drawer_stats_flow.get_children():
		_drawer_stats_flow.remove_child(c)
		c.queue_free()
	_drawer_stats_flow.visible = false


func _set_drawer_stat_chips(chips: Array[Dictionary]) -> void:
	_clear_drawer_stat_chips()
	if _drawer_stats_flow == null or chips.is_empty():
		return
	var sc: float = _ui_scale
	var ic_px: float = roundf(clampf(18.0 * sc, 15.0, 26.0))
	var fs: int = clampi(int(roundf(14.5 * sc)), 12, 22)
	for chip: Dictionary in chips:
		var hb: HBoxContainer = HBoxContainer.new()
		hb.name = "StatChip_" + str(chip.get("icon", "stat"))
		hb.add_theme_constant_override("separation", 3)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic_id: String = str(chip.get("icon", ""))
		var tex: Texture2D = _icons.get_icon(ic_id) if not ic_id.is_empty() else null
		if tex != null:
			var tr: TextureRect = TextureRect.new()
			tr.name = "StatIcon_" + ic_id
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.custom_minimum_size = Vector2(ic_px, ic_px)
			tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hb.add_child(tr)
		var lbl: Label = Label.new()
		lbl.text = str(chip.get("text", ""))
		lbl.add_theme_font_size_override("font_size", fs)
		lbl.add_theme_color_override("font_color", chip.get("color", Color(0.95, 0.96, 0.98)) as Color)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(lbl)
		_drawer_stats_flow.add_child(hb)
	_drawer_stats_flow.visible = not _drawer_collapsed


func get_hud_primary_color() -> Color:
	var preset: String = str(_get_user_setting("hud_color_preset", "lapis"))
	var custom_hex: String = str(_get_user_setting("hud_custom_color", "#1d3f73"))
	var civ_col: Color = Color(0.114, 0.247, 0.451)
	if _engine != null and _engine.state != null and _engine.state.nations.has(_human_nid):
		var nd: Dictionary = _engine.state.nations[_human_nid] as Dictionary
		civ_col = Color.from_string(str(nd.get("color", "#1d3f73")), civ_col)
	return UITheme.resolve_hud_primary_color(preset, custom_hex, civ_col)


func apply_hud_theme() -> void:
	apply_ui_scale(_ui_scale)


func apply_ui_scale(scale: float) -> void:
	_ui_scale = clampf(scale, 0.85, 1.40)
	var sc: float = _ui_scale
	var r: Ruleset = _engine.ruleset if _engine != null else null
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12)) if r != null else Color(0.95, 0.76, 0.12)
	var hud_col: Color = get_hud_primary_color()
	hud_root.theme = UITheme.create_theme(accent, sc, hud_col, r)

	# Apply Sample 4 layered 9-patch Bookcloth + Distinct Dark-Framed Verdigris Bronze surfaces
	# Split Top Bar: two separate corner panels (TopLeftPanel + TopRightPanel) with open empty sky in the center!
	var top_sb: StyleBox = UITheme.make_topbar_stylebox(r, hud_col, sc)
	if top_left_panel != null:
		top_left_panel.add_theme_stylebox_override("panel", top_sb)
	if top_right_panel != null:
		top_right_panel.add_theme_stylebox_override("panel", top_sb)
	if context_drawer != null:
		context_drawer.add_theme_stylebox_override("panel", UITheme.make_panel_stylebox(r, hud_col, sc, int(roundf(10.0 * sc))))
	if _minimap_dock != null:
		_minimap_dock.add_theme_stylebox_override("panel", UITheme.make_panel_stylebox(r, hud_col, sc, int(roundf(8.0 * sc))))
	if _builder_ribbon != null:
		_builder_ribbon.add_theme_stylebox_override("panel", UITheme.make_panel_stylebox(r, hud_col.darkened(0.08), sc, int(roundf(8.0 * sc))))
	if _yield_popover != null:
		_yield_popover.add_theme_stylebox_override("panel", UITheme.make_panel_stylebox(r, hud_col.darkened(0.12), sc, int(roundf(12.0 * sc))))
	if _combat_versus_card != null:
		_combat_versus_card.add_theme_stylebox_override("panel", UITheme.make_panel_stylebox(r, hud_col.darkened(0.16), sc, int(roundf(12.0 * sc))))

	UITheme.style_primary_button(primary_fab, accent)
	UITheme.apply_display_font(turn_label, r)
	turn_label.add_theme_color_override("font_color", accent)
	if _ai_turn_label != null:
		UITheme.apply_display_font(_ai_turn_label, r)

	# Split Top Corner Panels — broad landscape zero-padding minimalist plaque buttons
	turn_label.add_theme_font_size_override("font_size", clampi(int(roundf(20.0 * sc)), 16, 30))
	var plaque_sz: Vector2 = _compute_topbar_plaque_size()
	for tb_btn: Button in [resources_button, tech_button, policies_button, empire_button, world_button, undo_button, menu_button]:
		if tb_btn != null:
			tb_btn.custom_minimum_size = plaque_sz

	# Toast & Right-edge 3-Button Zoom Controls (+ / Tier / −)
	toast_label.add_theme_font_size_override("font_size", clampi(int(roundf(19.0 * sc)), 15, 28))
	var zw: float = roundf(64.0 * sc)
	var zh: float = roundf(50.0 * sc)
	zoom_in_button.custom_minimum_size = Vector2(zw, zh)
	zoom_in_button.add_theme_font_size_override("font_size", clampi(int(roundf(23.0 * sc)), 18, 34))
	zoom_tier_button.custom_minimum_size = Vector2(zw, zh)
	zoom_tier_button.add_theme_font_size_override("font_size", clampi(int(roundf(21.0 * sc)), 16, 32))
	zoom_out_button.custom_minimum_size = Vector2(zw, zh)
	zoom_out_button.add_theme_font_size_override("font_size", clampi(int(roundf(23.0 * sc)), 18, 34))

	# Bottom Context Drawer: Info Left | Zero-Overflow Action Grid | Right Utility Column (Collapse + Deselect) & Thumb-Arc FAB
	UITheme.apply_display_font(drawer_title, r)
	drawer_title.add_theme_font_size_override("font_size", clampi(int(roundf(22.0 * sc)), 18, 32))
	drawer_title.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.08, 0.92))
	drawer_title.add_theme_constant_override("outline_size", 2)
	drawer_details.add_theme_font_size_override("font_size", clampi(int(roundf(17.0 * sc)), 14, 25))
	drawer_details.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.08, 0.85))
	drawer_details.add_theme_constant_override("outline_size", 1)
	if drawer_selection_badge_label != null:
		UITheme.apply_display_font(drawer_selection_badge_label, r)
		drawer_selection_badge_label.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * sc)), 13, 22))
	_refresh_drawer_utility_buttons()
	primary_fab.custom_minimum_size = Vector2(roundf(142.0 * sc), roundf(76.0 * sc))
	primary_fab.add_theme_font_size_override("font_size", clampi(int(roundf(21.0 * sc)), 16, 30))

	# Modal Header
	UITheme.apply_display_font(modal_title, r)
	modal_title.add_theme_font_size_override("font_size", clampi(int(roundf(23.0 * sc)), 18, 34))
	modal_close.custom_minimum_size = Vector2(roundf(64.0 * sc), roundf(48.0 * sc))
	modal_close.add_theme_font_size_override("font_size", clampi(int(roundf(21.0 * sc)), 16, 30))

	if _touch_tooltip != null:
		_touch_tooltip.set_ui_scale(sc)
	if _guided_tutorial != null:
		_guided_tutorial.set_ui_scale(sc)
		_guided_tutorial.apply_theme_style(r, hud_col)
	_refresh_ai_speed_pill()
	_apply_safe_chrome_offsets()
	update_zoom_tier(_last_zoom_tier)
	refresh_top_bar()


func set_split_mode(is_split: bool) -> void:
	_split_single_unit = is_split


func update_zoom_tier(tier: String) -> void:
	_last_zoom_tier = tier
	var ic_id: String = "btn_zoom_regional"
	var fallback_txt: String = "🗺"
	match tier:
		"city":
			ic_id = "btn_zoom_city"
			fallback_txt = "🏙"
		"tactical":
			ic_id = "btn_zoom_tactical"
			fallback_txt = "🔍"
		"atlas":
			ic_id = "btn_zoom_atlas"
			fallback_txt = "🌍"
	var zpx: int = clampi(int(roundf(36.0 * _ui_scale)), 26, 54)
	IconLibrary.apply_button_icon(zoom_tier_button, _icons.get_icon(ic_id), zpx, "", fallback_txt, "Cycle Zoom Tier")


func show_toast(message: String, duration: float = 3.2) -> void:
	toast_label.text = message
	toast_label.visible = true
	_toast_timer = duration


func refresh_top_bar() -> void:
	if _engine == null or _engine.state == null:
		return
	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var nation: Dictionary = st.nations.get(_human_nid, {}) as Dictionary
	var income: Dictionary = _engine.get_nation_income(_human_nid)
	var stockpiles: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
	var turn_term: String = r.get_term("turn", "T")

	turn_label.text = "%s%d%s" % [turn_term.substr(0, 1), st.turn, "/%d" % st.turn_limit if st.turn_limit > 0 else ""]

	# Single-row tappable yields strip (Phase 2.4): tapping any yield opens its breakdown popover!
	for child: Node in yields_strip.get_children():
		yields_strip.remove_child(child)
		child.queue_free()

	var curr_yid: String = r.get_yield_id_for_role("currency", "gold")
	var exp_yid: String = r.get_yield_id_for_role("expansion", "culture")
	var growth_yid: String = r.get_yield_id_for_role("growth", "food")
	var prod_yid: String = r.get_yield_id_for_role("production", "production")
	var sci_yid: String = r.get_yield_id_for_role("research", "science")

	var y_fs: int = clampi(int(roundf(19.0 * _ui_scale)), 15, 28)
	var y_ic_px: float = roundf(26.0 * _ui_scale)
	for yid: String in r.get_yield_ids():
		var pill: PanelContainer = PanelContainer.new()
		pill.name = "YieldPill_" + yid
		var psb: StyleBoxFlat = StyleBoxFlat.new()
		psb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		psb.content_margin_left = 4
		psb.content_margin_right = 4
		psb.content_margin_top = 2
		psb.content_margin_bottom = 2
		pill.add_theme_stylebox_override("panel", psb)

		var lbl: Label = Label.new()
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_font_size_override("font_size", y_fs)
		lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.09, 0.85))
		lbl.add_theme_constant_override("outline_size", 1)
		var yicon: String = _yield_icon(r, yid)
		var ytex: Texture2D = _icons.get_yield_icon_tex(r, yid)
		var delta: int = int(income.get(yid, 0))
		var sign_s: String = "+" if delta >= 0 else ""
		var ydef: Dictionary = r.get_yield(yid)
		var ycol: Color = Color.from_string(str(ydef.get("color", "")), _default_yield_color(yid, curr_yid, growth_yid, prod_yid, sci_yid, exp_yid))
		var val_txt: String = ""
		if yid == curr_yid:
			val_txt = "%d(%s%d)" % [int(nation.get("treasury", 0)), sign_s, delta]
			if delta < 0:
				ycol = Color(1.0, 0.42, 0.36)
		elif yid == exp_yid:
			val_txt = "%d(%s%d)" % [int(nation.get("policy_points", 0)), sign_s, delta]
		elif int(stockpiles.get(yid, 0)) > 0 and yid != growth_yid and yid != prod_yid and yid != sci_yid:
			val_txt = "%d(%s%d)" % [int(stockpiles.get(yid, 0)), sign_s, delta]
		else:
			val_txt = "%s%d" % [sign_s, delta]
		lbl.add_theme_color_override("font_color", ycol)
		if ytex != null:
			var ybox: HBoxContainer = HBoxContainer.new()
			ybox.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ybox.add_theme_constant_override("separation", 3)
			var trect: TextureRect = TextureRect.new()
			trect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			trect.texture = ytex
			trect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			trect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			trect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			trect.custom_minimum_size = Vector2(y_ic_px, y_ic_px)
			trect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ybox.add_child(trect)
			lbl.text = val_txt
			ybox.add_child(lbl)
			pill.add_child(ybox)
		else:
			lbl.text = yicon + val_txt
			pill.add_child(lbl)

		var hit_btn: Button = Button.new()
		hit_btn.name = "YieldBtn_" + yid
		hit_btn.text = ""
		hit_btn.tooltip_text = "Tap for %s breakdown" % str(ydef.get("name", yid.capitalize()))
		var h_norm: StyleBoxFlat = StyleBoxFlat.new()
		h_norm.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		var h_hov: StyleBoxFlat = StyleBoxFlat.new()
		h_hov.bg_color = Color(1.0, 0.94, 0.72, 0.14)
		h_hov.set_corner_radius_all(6)
		hit_btn.add_theme_stylebox_override("normal", h_norm)
		hit_btn.add_theme_stylebox_override("hover", h_hov)
		hit_btn.add_theme_stylebox_override("pressed", h_hov)
		hit_btn.add_theme_stylebox_override("focus", h_hov)
		var cap_yid: String = yid
		hit_btn.pressed.connect(func() -> void: open_yield_popover(cap_yid, pill))
		pill.add_child(hit_btn)
		yields_strip.add_child(pill)

	# Broad Landscape Zero-Padding Sculpted Plaque Buttons (the wide icon itself IS the button!)
	var plaque_sz: Vector2 = _compute_topbar_plaque_size()
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var no_hi: Color = Color(0.0, 0.0, 0.0, 0.0)

	var res_sum: Dictionary = _engine.get_nation_resources_summary(_human_nid)
	var owned_r: int = int(res_sum.get("total_owned", 0))
	var imp_r: int = int(res_sum.get("total_improved", 0))
	var res_suffix: String = "★" if owned_r > imp_r else ""
	IconLibrary.apply_plaque_button(
		resources_button, _icons.get_icon("btn_resources"), plaque_sz,
		"💎%d%s" % [owned_r, res_suffix],
		"Resources Ledger",
		"%d%s" % [owned_r, res_suffix],
		accent if owned_r > imp_r else no_hi,
		_ui_scale
	)

	var curr_tech_id: String = str(nation.get("current_tech_id", ""))
	var avail_techs: Array[Dictionary] = _engine.get_available_techs(_human_nid)
	var tech_tex: Texture2D = _icons.get_icon("btn_tech")
	if curr_tech_id.is_empty():
		if not avail_techs.is_empty():
			IconLibrary.apply_plaque_button(tech_button, tech_tex, plaque_sz, "🌳★", "Technology Tree (Idle)", "★", accent, _ui_scale)
		else:
			IconLibrary.apply_plaque_button(tech_button, tech_tex, plaque_sz, "🌳✓", "Technology Tree (Complete)", "✓", no_hi, _ui_scale)
	else:
		var tdef: Dictionary = r.get_tech(curr_tech_id)
		var tcost: int = maxi(1, CommandProcessor.get_scaled_cost(st, int(tdef.get("cost", 20))))
		var tpct: int = clampi(int(round(float(nation.get("science_progress", 0)) * 100.0 / float(tcost))), 0, 99)
		IconLibrary.apply_plaque_button(tech_button, tech_tex, plaque_sz, "🌳%d%%" % tpct, "Researching: %s" % str(tdef.get("name", curr_tech_id)), "%d%%" % tpct, no_hi, _ui_scale)

	var pol_tex: Texture2D = _icons.get_icon("btn_policies")
	if _engine.has_affordable_policy(_human_nid):
		IconLibrary.apply_plaque_button(policies_button, pol_tex, plaque_sz, "📜★", "Policy Tree (Ready to Adopt)", "★", accent, _ui_scale)
	else:
		IconLibrary.apply_plaque_button(policies_button, pol_tex, plaque_sz, "📜", "Policy Tree", "", no_hi, _ui_scale)

	IconLibrary.apply_plaque_button(empire_button, _icons.get_icon("btn_empire"), plaque_sz, "🏛", "Empire Hub", "", no_hi, _ui_scale)

	# Rival Victory Threat alert on World Hub plaque (only fires when a rival is actively overtaking!)
	var world_tex: Texture2D = _icons.get_icon("btn_world")
	var threats: Array[Dictionary] = _engine.get_rival_victory_threats(_human_nid)
	if not threats.is_empty():
		var top_lvl: String = str(threats[0].get("alert_level", "warning"))
		if top_lvl == "critical":
			IconLibrary.apply_plaque_button(world_button, world_tex, plaque_sz, "🌐❗", "World & Diplomacy (Critical Threat!)", "❗", Color(0.92, 0.24, 0.20), _ui_scale)
		else:
			IconLibrary.apply_plaque_button(world_button, world_tex, plaque_sz, "🌐⚠", "World & Diplomacy (Rival Overtaking)", "⚠", Color(0.94, 0.62, 0.14), _ui_scale)
	else:
		IconLibrary.apply_plaque_button(world_button, world_tex, plaque_sz, "🌐", "World, Victory & Diplomacy", "", no_hi, _ui_scale)

	IconLibrary.apply_plaque_button(undo_button, _icons.get_icon("btn_undo"), plaque_sz, "↶", "Undo", "", no_hi, _ui_scale)
	IconLibrary.apply_plaque_button(menu_button, _icons.get_icon("btn_menu"), plaque_sz, "☰", "Game Menu", "", no_hi, _ui_scale)
	undo_button.disabled = _ai_turn_active or not _engine.can_undo()

	if _ai_turn_active:
		primary_fab.disabled = true
		primary_fab.icon = null
		primary_fab.text = "⏳ AI…"
		primary_fab.tooltip_text = "Waiting for AI Rivals"
		return

	var next_act: Dictionary = _engine.get_next_pending_action(_human_nid)
	var act_kind: String = str(next_act.get("kind", "end_turn"))
	var act_lbl: String = str(next_act.get("label", "✓ Turn"))
	var fab_ic_id: String = ""
	var fab_txt_ic: String = act_lbl
	var fab_tip: String = "Next Pending Action"
	match act_kind:
		"end_turn":
			fab_ic_id = "btn_end_turn"
			fab_txt_ic = "Turn"
			fab_tip = "End Turn"
		"unit":
			fab_ic_id = "attack"
			fab_txt_ic = "Unit"
			fab_tip = "Jump to Next Ready Unit"
		"city":
			fab_ic_id = "btn_manage"
			fab_txt_ic = "City"
			fab_tip = "Choose City Production"
		"tech":
			fab_ic_id = "btn_tech"
			fab_txt_ic = "Tech"
			fab_tip = "Choose Technology"
		"promote":
			fab_ic_id = "star"
			fab_txt_ic = "Promo"
			fab_tip = "Promote Veteran Unit"
	var fab_px: int = clampi(int(roundf(34.0 * _ui_scale)), 26, 50)
	IconLibrary.apply_button_icon(primary_fab, _icons.get_icon(fab_ic_id), fab_px, fab_txt_ic, act_lbl, fab_tip)
	if act_kind == "victory":
		open_victory_modal()


func _default_yield_color(yid: String, curr_yid: String, growth_yid: String, prod_yid: String, sci_yid: String, exp_yid: String) -> Color:
	if yid == curr_yid:
		return Color(0.98, 0.84, 0.25)
	if yid == growth_yid:
		return Color(0.45, 0.92, 0.52)
	if yid == prod_yid:
		return Color(0.98, 0.62, 0.28)
	if yid == sci_yid:
		return Color(0.45, 0.82, 0.98)
	if yid == exp_yid:
		return Color(0.84, 0.62, 0.98)
	return Color(0.88, 0.92, 0.96)


func _make_action_spec(
	text: String,
	cb: Callable,
	is_primary: bool = false,
	icon_id: String = "",
	text_with_icon: String = "__KEEP__",
	tooltip: String = "",
	disabled: bool = false
) -> Dictionary:
	return {
		"text": text,
		"cb": cb,
		"is_primary": is_primary,
		"icon_id": icon_id,
		"text_with_icon": text_with_icon,
		"tooltip": tooltip if not tooltip.is_empty() else text,
		"disabled": disabled,
	}


func _set_selection_badge(tag: String, bg_col: Color, border_col: Color) -> void:
	if drawer_selection_badge == null or drawer_selection_badge_label == null:
		return
	if tag.is_empty():
		drawer_selection_badge.visible = false
		return
	var bsb: StyleBoxFlat = StyleBoxFlat.new()
	bsb.bg_color = bg_col
	bsb.border_color = border_col
	bsb.set_border_width_all(2)
	bsb.set_corner_radius_all(6)
	bsb.content_margin_left = 8
	bsb.content_margin_right = 8
	bsb.content_margin_top = 2
	bsb.content_margin_bottom = 2
	drawer_selection_badge.add_theme_stylebox_override("panel", bsb)
	drawer_selection_badge_label.text = tag
	drawer_selection_badge_label.add_theme_color_override("font_color", Color(1.0, 0.99, 0.94))
	drawer_selection_badge.visible = true


func _set_co_entity_chip(label_text: String, cb: Callable, tip: String = "", icon_id: String = "") -> void:
	if _co_entity_btn == null:
		return
	for conn: Dictionary in _co_entity_btn.pressed.get_connections():
		_co_entity_btn.pressed.disconnect(conn["callable"] as Callable)
	if label_text.is_empty():
		_co_entity_btn.text = ""
		_co_entity_btn.icon = null
		_co_entity_btn.visible = false
		return
	var ic_tex: Texture2D = _icons.get_icon(icon_id) if not icon_id.is_empty() else null
	if ic_tex != null:
		IconLibrary.apply_button_icon(_co_entity_btn, ic_tex, clampi(int(roundf(18.0 * _ui_scale)), 14, 26), label_text, label_text, tip if not tip.is_empty() else label_text)
	else:
		_co_entity_btn.icon = null
		_co_entity_btn.text = label_text
		_co_entity_btn.tooltip_text = tip if not tip.is_empty() else label_text
	_co_entity_btn.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * _ui_scale)), 12, 21))
	_co_entity_btn.custom_minimum_size = Vector2(0, roundf(30.0 * _ui_scale))
	var csb: StyleBoxFlat = StyleBoxFlat.new()
	csb.bg_color = Color(0.08, 0.13, 0.22, 0.92)
	csb.border_color = Color(0.86, 0.70, 0.30, 0.92)
	csb.set_border_width_all(1)
	csb.set_corner_radius_all(6)
	csb.content_margin_left = 8
	csb.content_margin_right = 8
	csb.content_margin_top = 2
	csb.content_margin_bottom = 2
	_co_entity_btn.add_theme_stylebox_override("normal", csb)
	var hsb: StyleBoxFlat = csb.duplicate() as StyleBoxFlat
	hsb.bg_color = Color(0.14, 0.22, 0.36, 0.96)
	_co_entity_btn.add_theme_stylebox_override("hover", hsb)
	_co_entity_btn.add_theme_stylebox_override("pressed", hsb)
	_co_entity_btn.add_theme_color_override("font_color", Color(0.98, 0.89, 0.56))
	if cb.is_valid():
		_co_entity_btn.pressed.connect(cb)
	_co_entity_btn.visible = not _drawer_collapsed


func show_buy_tile_context(city_id: String, cost_map: Dictionary) -> void:
	_clear_drawer_containers()
	if _engine == null or _engine.state == null or not _engine.state.cities.has(city_id):
		return
	if _drawer_collapsed:
		_set_drawer_collapsed(false)
	_drawer_has_selection = true
	_drawer_preview_active = false
	_refresh_drawer_utility_buttons()
	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var city: Dictionary = st.cities[city_id] as Dictionary
	var nation: Dictionary = st.nations.get(_human_nid, {}) as Dictionary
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
	_set_selection_badge("BUY TILE", Color(0.58, 0.36, 0.06, 0.96), Color(0.99, 0.84, 0.32, 0.98))
	drawer_title.text = "%s • Buy Border Tile" % str(city["name"])
	_set_drawer_stat_chips([
		{"icon": _yield_minimalist_icon_id(r, curr_yid), "text": "%d %s" % [treasury, curr_short], "color": Color(0.99, 0.88, 0.44)},
		{"icon": "btn_buy_tile", "text": "%d/%d (%s)" % [affordable_n, cost_map.size(), range_txt], "color": Color(0.86, 0.94, 1.0)},
	])
	drawer_details.text = "%d tiles (%d affordable) • Gold = Buy, Red = Need %s" % [
		cost_map.size(), affordable_n, curr_short,
	]
	_populate_drawer_actions([
		_make_action_spec("Done", func() -> void: deselect_requested.emit(), true, "btn_confirm", "Done", "Exit Buy Tile Mode"),
	])


func show_tile_context(
	cell: Vector2i,
	selected_unit: Dictionary,
	selected_city: Dictionary,
	preview_move_cell: Vector2i = Vector2i(-1, -1),
	preview_move_cost: float = 0.0,
	preview_turns: int = 0
) -> void:
	_clear_drawer_containers()

	if _engine == null or _engine.state == null or cell.x < 0:
		_drawer_has_selection = false
		_drawer_preview_active = false
		_set_selection_badge("", Color.TRANSPARENT, Color.TRANSPARENT)
		_refresh_drawer_utility_buttons()
		drawer_title.text = "Tap any hex"
		drawer_details.text = "Drag to pan • Pinch: City / Tactical / Regional / Atlas"
		return

	_drawer_has_selection = true
	_drawer_preview_active = (preview_move_cell.x >= 0 and not selected_unit.is_empty())
	_refresh_drawer_utility_buttons()

	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var tile: Dictionary = st.get_tile(cell)
	var city_term: String = r.get_term("city", "City")

	# Multi-Turn Waypoint Confirmation Banner
	if preview_move_cell.x >= 0 and preview_turns > 1 and not selected_unit.is_empty():
		if _drawer_collapsed:
			_set_drawer_collapsed(false)
		var udef_w: Dictionary = r.get_unit(str(selected_unit["type_id"]))
		_set_selection_badge("MARCH", Color(0.10, 0.42, 0.56, 0.96), Color(0.45, 0.92, 1.0, 0.98))
		drawer_title.text = "Waypoint (%d,%d)" % [preview_move_cell.x, preview_move_cell.y]
		_set_drawer_stat_chips([
			{"icon": "moves", "text": "~%dT" % preview_turns, "color": Color(0.62, 0.94, 1.0)},
		])
		drawer_details.text = "Tap hex again or March to auto-move %s across %d turns" % [
			str(udef_w.get("name", selected_unit["type_id"])), preview_turns,
		]
		var target_c: Vector2i = preview_move_cell
		_populate_drawer_actions([
			_make_action_spec("March", func() -> void: confirm_waypoint_requested.emit(), true, "btn_confirm", "March", "Confirm Multi-Turn March (~%dT)" % preview_turns),
			_make_action_spec("Tile", func() -> void: inspect_preview_tile_requested.emit(target_c), false, "btn_inspect", "Tile", "Inspect Target Tile"),
		])
		return

	# 2-Tap Move Confirmation Banner
	if preview_move_cell.x >= 0 and not selected_unit.is_empty():
		if _drawer_collapsed:
			_set_drawer_collapsed(false)
		var udef_p: Dictionary = r.get_unit(str(selected_unit["type_id"]))
		_set_selection_badge("MOVE", Color(0.58, 0.36, 0.06, 0.96), Color(0.99, 0.84, 0.32, 0.98))
		drawer_title.text = "Move → (%d,%d)" % [preview_move_cell.x, preview_move_cell.y]
		_set_drawer_stat_chips([
			{"icon": "moves", "text": "%.1f MP" % preview_move_cost, "color": Color(0.99, 0.88, 0.44)},
		])
		drawer_details.text = "Tap hex again or Move to send %s" % str(udef_p.get("name", selected_unit["type_id"]))
		_populate_drawer_actions([
			_make_action_spec("Move", func() -> void: confirm_move_requested.emit(), true, "btn_confirm", "Move", "Confirm Unit Move"),
		])
		return

	# =========================================================================
	# FRIENDLY UNIT SELECTED — Dedicated Separate Unit Grid (never mixed with City buttons!)
	# =========================================================================
	if not selected_unit.is_empty() and str(selected_unit["nation_id"]) == _human_nid:
		var udef: Dictionary = r.get_unit(str(selected_unit["type_id"]))
		var abilities: Array = CommandProcessor.collect_unit_abilities(st, r, selected_unit)
		var eff_str: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, selected_unit, "strength")))
		var eff_rng: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, selected_unit, "ranged_strength")))
		var eff_range: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(st, r, selected_unit, "range"))))
		var eff_sight: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, selected_unit, "sight")))
		var is_civ: bool = str(udef.get("role", "combat")) == "civilian"
		var army_here: Array[Dictionary] = st.get_combat_units_at(cell, r, _human_nid)
		var cap: int = CommandProcessor.get_nation_army_capacity(st, r, _human_nid)
		var ch: int = int(selected_unit.get("charges", -1))
		var lvl: int = int(selected_unit.get("level", 1))
		var promo_compact: String = _format_unit_promotions_compact(r, selected_unit)
		var lvl_tag: String = " L%d" % lvl if (lvl > 1 or not promo_compact.is_empty()) else ""
		var promo_suffix: String = (" • " + promo_compact) if not promo_compact.is_empty() else ""

		var is_sleeping: bool = bool(selected_unit.get("sleeping", false))
		var is_skipped: bool = bool(selected_unit.get("skipped_turn", false))
		var is_auto_exp: bool = bool(selected_unit.get("auto_explore", false))
		var mt_arr: Array = selected_unit.get("move_target", []) as Array
		var has_waypoint: bool = mt_arr.size() == 2
		var order_tag: String = ""
		if has_waypoint:
			order_tag = " • March→(%d,%d)" % [int(mt_arr[0]), int(mt_arr[1])]
		elif is_auto_exp:
			order_tag = " • Exploring"
		elif is_sleeping:
			order_tag = " • Sleeping"
		elif is_skipped:
			order_tag = " • Skipped"

		var friendly_here: Array[Dictionary] = []
		for u_fh: Dictionary in st.get_units_at(cell):
			if str(u_fh["nation_id"]) == _human_nid:
				friendly_here.append(u_fh)
		var sel_stack_idx: int = 0
		for fi_idx: int in range(friendly_here.size()):
			if str(friendly_here[fi_idx]["id"]) == str(selected_unit["id"]):
				sel_stack_idx = fi_idx + 1
				break

		var badge_tag: String = "UNIT %d/%d" % [sel_stack_idx, friendly_here.size()] if friendly_here.size() > 1 else "UNIT"
		_set_selection_badge(badge_tag, Color(0.11, 0.45, 0.27, 0.96), Color(0.52, 0.95, 0.68, 0.98))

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
		if ch > 0:
			u_chips.append({"icon": "production", "text": "%d Chg" % ch, "color": Color(0.98, 0.84, 0.48)})
		if lvl > 1 or not promo_compact.is_empty():
			u_chips.append({"icon": "star", "text": "L%d" % lvl, "color": Color(1.0, 0.90, 0.40)})
		_set_drawer_stat_chips(u_chips)

		if friendly_here.size() > 1:
			drawer_title.text = "▶ %s%s" % [
				str(udef.get("name", selected_unit["type_id"])), lvl_tag,
			]
			var stack_names: PackedStringArray = PackedStringArray()
			for fu: Dictionary in friendly_here:
				var f_name: String = str(r.get_unit(str(fu["type_id"])).get("name", fu["type_id"]))
				if str(fu["id"]) == str(selected_unit["id"]):
					stack_names.append("[▶ %s]" % f_name)
				else:
					stack_names.append(f_name)
			drawer_details.text = "%s%s%s  |  %s" % [
				str(selected_unit.get("stance", "balanced")).capitalize(), promo_suffix, order_tag,
				" • ".join(stack_names),
			]
		else:
			drawer_title.text = "%s%s" % [
				str(udef.get("name", selected_unit["type_id"])), lvl_tag,
			]
			var cls_name: String = CombatResolver.get_unit_combat_class(r, selected_unit).replace("_", " ").capitalize()
			drawer_details.text = "%s • %s • Army Cap %d%s%s" % [
				cls_name, str(selected_unit.get("stance", "balanced")).capitalize(), cap, promo_suffix, order_tag,
			]

		var uid: String = str(selected_unit["id"])
		# Stacked Unit Selector Strip — highlights active unit in stack
		if friendly_here.size() > 1 and _stack_strip != null:
			for fu: Dictionary in friendly_here:
				var fu_id: String = str(fu["id"])
				var fu_def: Dictionary = r.get_unit(str(fu["type_id"]))
				var is_sel_u: bool = (fu_id == uid)
				var fu_lbl: String = "%s%s" % [
					"▶ " if is_sel_u else "",
					str(fu_def.get("name", fu["type_id"])),
				]
				var sbtn: Button = _create_action_btn_node(
					fu_lbl,
					func() -> void: jump_to_unit_requested.emit(fu_id),
					is_sel_u, "", "__KEEP__",
					"Select %s (HP %d/%d)" % [str(fu_def.get("name", fu["type_id"])), int(fu["hp"]), int(fu["max_hp"])]
				)
				sbtn.custom_minimum_size = Vector2(roundf(68.0 * _ui_scale), roundf(32.0 * _ui_scale))
				sbtn.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * _ui_scale)), 12, 21))
				_stack_strip.add_child(sbtn)
			_stack_strip.visible = not _drawer_collapsed

		# If standing inside a friendly city, show clear clickable hint (2nd tap on hex or tap chip -> City grid!)
		var has_friendly_city: bool = (not selected_city.is_empty() and str(selected_city["nation_id"]) == _human_nid)
		if has_friendly_city:
			var c_cell: Vector2i = cell
			_set_co_entity_chip(
				"Also here: %s (tap hex again for %s)" % [str(selected_city["name"]), city_term],
				func() -> void: select_city_on_cell_requested.emit(c_cell),
				"Switch selection to %s" % str(selected_city["name"]),
				"btn_manage"
			)

		# Dedicated Builder Build Ribbon (floats cleanly above the drawer with minimalist icons)
		var builder_acts: Array[Dictionary] = []
		if AbilitiesDSL.has_flag(abilities, "can_build_improvements") and float(selected_unit["moves_left"]) > 0.001 and str(tile.get("city_id", "")).is_empty():
			var nation: Dictionary = st.nations[_human_nid] as Dictionary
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
					var y_delta: String = _describe_yield_deltas_compact(r, idef.get("yields", {}) as Dictionary)
					var imp_name: String = str(idef.get("name", iid))
					var imp_ic_id: String = _improvement_minimalist_icon_id(iid)
					var imp_tip: String = "%s (%s)" % [imp_name, y_delta] if not y_delta.is_empty() else imp_name
					builder_acts.append(_make_action_spec(imp_name, func() -> void:
						build_improvement_requested.emit(uid, iid)
					, false, imp_ic_id, imp_name, imp_tip))
			if AbilitiesDSL.has_flag(abilities, "can_build_road") and not bool(tile.get("has_road", false)) and str(r.get_terrain(str(tile["terrain"])).get("domain", "land")) == "land":
				builder_acts.append(_make_action_spec("Road", func() -> void: build_road_requested.emit(uid), false, "btn_road", "Road", "Build Road (0.5x movement cost)"))

		# Fixed-Order Zero-Overflow Unit Action Grid (Unit actions ONLY — max 10, Icon + 1-Word Caption!)
		var unit_acts: Array[Dictionary] = []
		var has_moves: bool = float(selected_unit["moves_left"]) > 0.001

		if AbilitiesDSL.has_flag(abilities, "can_found_city"):
			var f_lbl: String = r.get_term("found_city", "Found")
			unit_acts.append(_make_action_spec(f_lbl, func() -> void: found_city_requested.emit(uid), true, "btn_found", f_lbl, "Found new settlement"))

		if not _engine.get_available_promotions(selected_unit).is_empty():
			unit_acts.append(_make_action_spec("Promo", func() -> void: open_promotion_modal(uid), true, "star", "Promo", "Choose Veteran Promotion"))

		if not is_civ:
			var curr_st: String = str(selected_unit.get("stance", "balanced"))
			var next_st: String = "assault" if curr_st == "balanced" else ("skirmish" if curr_st == "assault" else "balanced")
			var st_ic_id: String = "btn_stance_assault" if next_st == "assault" else ("btn_stance_skirmish" if next_st == "skirmish" else "btn_stance_balanced")
			var st_cap: String = "Assault" if next_st == "assault" else ("Skirmish" if next_st == "skirmish" else "Balanced")
			unit_acts.append(_make_action_spec(st_cap, func() -> void:
				unit_stance_requested.emit(uid, next_st, not _split_single_unit)
			, false, st_ic_id, st_cap, "Switch stance to %s" % next_st.capitalize()))

			unit_acts.append(_make_action_spec(
				"Fortify",
				func() -> void: unit_stance_requested.emit(uid, "fortify", not _split_single_unit),
				false, "btn_fortify", "Fortify",
				"Fortify (+15% to +25% Defense)" if has_moves else "Fortify (No moves left)",
				not has_moves
			))

			if is_auto_exp:
				unit_acts.append(_make_action_spec("Stop", func() -> void: unit_auto_explore_requested.emit(uid, false), true, "btn_explore", "Stop", "Stop Auto-Explore"))
			else:
				unit_acts.append(_make_action_spec("Explore", func() -> void: unit_auto_explore_requested.emit(uid, true), false, "btn_explore", "Explore", "Auto-Explore Fog"))

		var can_skip: bool = has_moves and not is_skipped and not is_sleeping
		unit_acts.append(_make_action_spec(
			"Skip",
			func() -> void: unit_skip_requested.emit(uid),
			false, "btn_skip", "Skip",
			"Skip Turn" if can_skip else "Skip (Already resting or out of moves)",
			not can_skip
		))

		if is_sleeping:
			unit_acts.append(_make_action_spec("Wake", func() -> void: unit_sleep_requested.emit(uid, false), true, "btn_wake", "Wake", "Wake Unit"))
		else:
			unit_acts.append(_make_action_spec("Sleep", func() -> void: unit_sleep_requested.emit(uid, true), false, "btn_sleep", "Sleep", "Sleep Until Enemy Near"))

		var up_info: Dictionary = CommandProcessor.get_unit_upgrade_info(st, r, selected_unit)
		if bool(up_info.get("ok", false)) and has_moves:
			unit_acts.append(_make_action_spec(
				"Upgrade",
				func() -> void: unit_upgrade_requested.emit(uid),
				false, "btn_upgrade", "Upgrade",
				"Upgrade to %s (%d Gold)" % [str(up_info["next_name"]), int(up_info["gold_cost"])]
			))

		if not is_civ and army_here.size() > 1:
			unit_acts.append(_make_action_spec(
				"Split" if _split_single_unit else "Army",
				func() -> void: army_split_mode_toggled.emit(),
				false,
				"btn_split" if _split_single_unit else "btn_army",
				"Split" if _split_single_unit else "Army",
				"Toggle single-unit vs whole-army orders"
			))

		if has_waypoint:
			unit_acts.append(_make_action_spec("Unmark", func() -> void: unit_cancel_waypoint_requested.emit(uid), false, "btn_cancel_wp", "Unmark", "Cancel Waypoint Path"))

		# Inspect is ALWAYS last for rock-solid muscle memory!
		unit_acts.append(_make_action_spec("Inspect", func() -> void: open_unit_inspect_modal(cell, uid), false, "btn_inspect", "Inspect", "Inspect Unit Details"))

		_populate_drawer_actions(unit_acts, builder_acts)
		return

	# =========================================================================
	# FRIENDLY CITY SELECTED — Dedicated Separate City Grid!
	# =========================================================================
	if not selected_city.is_empty() and str(selected_city["nation_id"]) == _human_nid:
		var cid: String = str(selected_city["id"])
		var cy: Dictionary = CommandProcessor.compute_city_yields(st, r, selected_city)
		var cstats: Dictionary = CommandProcessor.get_city_combat_stats(st, r, selected_city)
		var prod: Dictionary = selected_city.get("current_production", {}) as Dictionary
		var prod_txt: String = "Idle"
		if not prod.is_empty():
			var pinfo: Dictionary = _get_production_progress_info(st, r, selected_city, cy)
			if bool(pinfo["is_project"]):
				prod_txt = str(pinfo["name"])
			else:
				prod_txt = "%s %d%% (~%dT)" % [str(pinfo["name"]), int(pinfo["pct"]), int(pinfo["turns_left"])]
		var besieged: bool = CommandProcessor.is_city_besieged(st, r, selected_city)
		var status_str: String = " [P]" if bool(selected_city.get("is_puppet", false)) else (" [BESIEGED]" if besieged else "")
		_set_selection_badge(city_term.to_upper(), Color(0.58, 0.38, 0.05, 0.96), Color(1.0, 0.88, 0.32, 0.98))
		drawer_title.text = "%s%s • Pop %d • %s" % [
			str(selected_city["name"]), status_str,
			int(selected_city["population"]), prod_txt,
		]
		var c_chips: Array[Dictionary] = [
			{"icon": "defense", "text": "%d" % int(cstats["defense"]), "color": Color(0.84, 0.92, 1.0)},
		]
		for yid: String in r.get_yield_ids():
			var ydef_c: Dictionary = r.get_yield(yid)
			var ycol_c: Color = Color.from_string(str(ydef_c.get("color", "#e2e8f0")), Color(0.92, 0.95, 0.98))
			c_chips.append({"icon": _yield_minimalist_icon_id(r, yid), "text": "+%d" % int(cy.get(yid, 0)), "color": ycol_c})
		_set_drawer_stat_chips(c_chips)
		var q_sz: int = (selected_city.get("production_queue", []) as Array).size()
		drawer_details.text = "HP %d/%d  •  Queue %d  •  Bldgs %d" % [
			int(selected_city["hp"]), int(selected_city["max_hp"]), q_sz, (selected_city.get("buildings", []) as Array).size(),
		]

		# If friendly unit(s) are garrisoned here, show clear clickable switch-back hint!
		var garrison_here: Array[Dictionary] = []
		for u_gh: Dictionary in st.get_units_at(cell):
			if str(u_gh["nation_id"]) == _human_nid:
				garrison_here.append(u_gh)
		if not garrison_here.is_empty():
			var first_u: Dictionary = garrison_here[0]
			var first_uid: String = str(first_u["id"])
			var first_uname: String = str(r.get_unit(str(first_u["type_id"])).get("name", first_u["type_id"]))
			var g_lbl: String = "Garrison: %s (x%d) — tap to select Unit" % [first_uname, garrison_here.size()] if garrison_here.size() > 1 else "Garrison: %s — tap to select Unit" % first_uname
			_set_co_entity_chip(g_lbl, func() -> void: jump_to_unit_requested.emit(first_uid), "Select garrisoned unit", "btn_army")

		var city_acts: Array[Dictionary] = [
			_make_action_spec("City", func() -> void: open_city_production_modal(cid), true, "btn_manage", "City", "Manage %s Production & Info" % city_term),
			_make_action_spec("View", func() -> void: focus_city_grandeur_requested.emit(cid), false, "btn_zoom_city", "View", "City Grandeur View"),
			_make_action_spec("+Tile", func() -> void: city_buy_tile_mode_requested.emit(cid), false, "btn_buy_tile", "+Tile", "Buy Adjacent Border Tile"),
		]
		if int(cstats["ranged_strength"]) > 0:
			var fired_already: bool = bool(selected_city.get("attacked_this_turn", false))
			city_acts.append(_make_action_spec(
				"Fire",
				func() -> void: city_bombard_mode_requested.emit(cid),
				false, "btn_bombard", "Fire",
				"City Bombardment" if not fired_already else "Fire (Already bombarded this turn)",
				fired_already
			))
		if r.is_mechanic_enabled("home_market", CommandProcessor.collect_nation_abilities(st, r, _human_nid)):
			city_acts.append(_make_action_spec("Market", func() -> void: open_market_modal(cid), false, "btn_market", "Market", "Home Market"))
		city_acts.append(_make_action_spec("Inspect", func() -> void: inspect_city_requested.emit(cid), false, "btn_inspect", "Inspect", "Inspect %s" % city_term))
		_populate_drawer_actions(city_acts)
		return

	# Fog-Honest Visible Enemy / Neutral / Raider Unit Inspection!
	var is_explored: bool = _human_nid.is_empty() or (tile.get("explored_by", []) as Array).has(_human_nid)
	var is_visible: bool = _human_nid.is_empty() or (tile.get("visible_by", []) as Array).has(_human_nid)
	var foreign_units: Array[Dictionary] = []
	if is_visible:
		for u: Dictionary in st.get_units_at(cell):
			if str(u["nation_id"]) != _human_nid:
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
		var ename: String = st.get_display_nation_name(_human_nid, enid)
		var rel_tag: String = "RAIDER" if st.is_raider_nation(enid) else ("WAR" if st.are_at_war(_human_nid, enid) else ("VASSAL" if st.is_vassal_of(enid, _human_nid) else ("ALLY" if st.are_allied(_human_nid, enid) else "PEACE")))
		var e_str: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, lead, "strength")))
		var e_rng: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, lead, "ranged_strength")))
		var e_range: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(st, r, lead, "range"))))
		var e_moves: float = CommandProcessor.get_effective_unit_stat(st, r, lead, "moves")
		var e_sight: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, lead, "sight")))
		var e_cls: String = CombatResolver.get_unit_combat_class(r, lead).replace("_", " ").capitalize()
		var e_lvl: int = int(lead.get("level", 1))
		var e_promos: String = _format_unit_promotions_compact(r, lead)
		var e_lvl_s: String = " L%d" % e_lvl if (e_lvl > 1 or not e_promos.is_empty()) else ""
		var e_rng_s: String = " • RNG %d(R%d)" % [e_rng, e_range] if e_rng > 0 else ""

		_set_selection_badge(rel_tag, Color(0.56, 0.12, 0.14, 0.96), Color(0.98, 0.56, 0.52, 0.98))
		if foreign_units.size() > 1:
			drawer_title.text = "%s x%d • %s%s • HP %d/%d" % [
				ename, foreign_units.size(),
				str(ludef.get("name", lead["type_id"])), e_lvl_s,
				int(lead["hp"]), int(lead["max_hp"]),
			]
		else:
			drawer_title.text = "%s%s (%s) • HP %d/%d" % [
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
		_set_drawer_stat_chips(e_chips)

		var det_parts: PackedStringArray = PackedStringArray([
			"%s • STR %d%s • %s" % [
				e_cls, e_str, e_rng_s, str(lead.get("stance", "balanced")).capitalize(),
			],
		])
		if not e_promos.is_empty():
			det_parts.append(e_promos)
		if not selected_city.is_empty() and str(selected_city["nation_id"]) != _human_nid:
			var ecstats: Dictionary = CommandProcessor.get_city_combat_stats(st, r, selected_city)
			var ec_lbl: String = str(selected_city["name"]) if st.has_met(_human_nid, str(selected_city["nation_id"])) else "Unknown City"
			det_parts.append("%s DEF %d HP %d/%d" % [ec_lbl, int(ecstats["defense"]), int(selected_city["hp"]), int(selected_city["max_hp"])])
		if bool(tile.get("raider_camp", false)):
			det_parts.append("Raider Camp")
		det_parts.append("%s +%d%% DEF" % [str(tdef.get("name", tile["terrain"])), total_def_bonus])
		drawer_details.text = " • ".join(det_parts)

		var insp_ic_lbl: String = "Inspect"
		var lead_id: String = str(lead["id"])
		var foreign_acts: Array[Dictionary] = [
			_make_action_spec("Inspect", func() -> void: open_unit_inspect_modal(cell, lead_id), true, "btn_inspect", insp_ic_lbl, "Inspect Enemy Unit / Army (x%d)" % foreign_units.size()),
		]
		if not st.is_raider_nation(enid) and st.has_met(_human_nid, enid):
			foreign_acts.append(_make_action_spec("Diplo", func() -> void: open_world_hub_modal("diplomacy"), false, "btn_world", "Diplo", "Open Diplomacy"))
		_populate_drawer_actions(foreign_acts)
		return

	# Explored Rival / Enemy City Inspection (when no visible unit is garrisoned on top)
	if is_explored and not selected_city.is_empty() and str(selected_city["nation_id"]) != _human_nid:
		var ec_nid: String = str(selected_city["nation_id"])
		var ec_met: bool = st.has_met(_human_nid, ec_nid)
		var ec_name: String = st.get_display_nation_name(_human_nid, ec_nid)
		var ec_city_name: String = str(selected_city["name"]) if ec_met else "Unmet Settlement"
		var ec_rel: String = "WAR" if st.are_at_war(_human_nid, ec_nid) else ("VASSAL" if st.is_vassal_of(ec_nid, _human_nid) else ("ALLY" if st.are_allied(_human_nid, ec_nid) else "PEACE"))
		var ecstats2: Dictionary = CommandProcessor.get_city_combat_stats(st, r, selected_city)
		var ec_besieged: bool = CommandProcessor.is_city_besieged(st, r, selected_city)
		var siege_s: String = " [BESIEGED]" if ec_besieged else ""
		_set_selection_badge("RIVAL " + ec_rel, Color(0.54, 0.14, 0.16, 0.96), Color(0.98, 0.62, 0.54, 0.98))
		drawer_title.text = "%s (%s) • Pop %d%s" % [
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
				rc_chips.append({"icon": _yield_minimalist_icon_id(r, yid), "text": "+%d" % yv, "color": ycol_rc})
		_set_drawer_stat_chips(rc_chips)
		drawer_details.text = "%s • %d Bldgs" % [
			str(tdef.get("name", tile["terrain"])),
			(selected_city.get("buildings", []) as Array).size(),
		]
		var rival_city_acts: Array[Dictionary] = []
		if ec_met:
			rival_city_acts.append(_make_action_spec("Diplo", func() -> void: open_world_hub_modal("diplomacy"), false, "btn_world", "Diplo", "Open Diplomacy"))
		_populate_drawer_actions(rival_city_acts)
		return

	# Empty or Neutral/Unexplored Tile Inspection
	if not is_explored:
		_set_selection_badge("FOG", Color(0.16, 0.20, 0.28, 0.96), Color(0.56, 0.64, 0.76, 0.92))
		drawer_title.text = "(%d,%d) Unexplored Fog" % [cell.x, cell.y]
		drawer_details.text = "Move a Scout or combat unit nearby to uncover this territory."
		_populate_drawer_actions([])
		return

	_set_selection_badge("TILE", Color(0.16, 0.26, 0.40, 0.96), Color(0.76, 0.64, 0.36, 0.95))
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
	drawer_title.text = "(%d,%d) %s" % [cell.x, cell.y, " • ".join(parts)]

	# Minimalist yield & terrain stat chips for the tile
	var t_chips: Array[Dictionary] = []
	for yid: String in r.get_yield_ids():
		var tv: int = int(ty.get(yid, 0))
		if tv != 0:
			var ycol_t: Color = Color.from_string(str(r.get_yield(yid).get("color", "#e2e8f0")), Color(0.92, 0.95, 0.98))
			t_chips.append({"icon": _yield_minimalist_icon_id(r, yid), "text": "+%d" % tv, "color": ycol_t})
	t_chips.append({"icon": "moves", "text": "%d" % int(tdef.get("move_cost", 1)), "color": Color(0.68, 0.90, 1.0)})
	t_chips.append({"icon": "defense", "text": "+%d%%" % total_def_bonus, "color": Color(0.84, 0.92, 1.0)})
	_set_drawer_stat_chips(t_chips)

	var tile_notes: PackedStringArray = PackedStringArray()
	if not str(tile.get("improvement", "")).is_empty() and not str(tile.get("owner_nation_id", "")).is_empty():
		var ctrl_cid: String = CommandProcessor.get_controlling_city_id(st, cell)
		if not ctrl_cid.is_empty() and st.cities.has(ctrl_cid):
			var cc: Dictionary = st.cities[ctrl_cid] as Dictionary
			var cpop: int = int(cc.get("population", 1))
			var pop_b: Dictionary = CommandProcessor.compute_improvement_pop_bonus(r, tile, cpop)
			var pop_b_txt: String = _describe_yield_deltas_compact(r, pop_b)
			var auto_tag: String = " • Auto-Worked ✓" if bool(r.config.get("auto_work_improvements", true)) else ""
			var bonus_tag: String = (" (%s Pop)" % pop_b_txt) if not pop_b_txt.is_empty() else ""
			var cc_owner: String = str(cc.get("nation_id", ""))
			var cc_label: String = str(cc["name"]) if (_human_nid.is_empty() or st.has_met(_human_nid, cc_owner)) else "Unmet City"
			tile_notes.append("%s (Pop %d)%s%s" % [cc_label, cpop, auto_tag, bonus_tag])
	if bool(tile.get("raider_camp", false)):
		var rcfg: Dictionary = r.config.get("raiders", {}) as Dictionary
		tile_notes.append("Bounty: +%d Gold +%d XP" % [int(rcfg.get("clear_bounty_gold", 35)), int(rcfg.get("clear_bounty_xp", 15))])
	if tile_notes.is_empty():
		var owner_id: String = str(tile.get("owner_nation_id", ""))
		if owner_id.is_empty():
			tile_notes.append("Unclaimed Territory")
		elif owner_id == _human_nid:
			tile_notes.append("Your Territory")
		else:
			tile_notes.append("%s Territory" % st.get_display_nation_name(_human_nid, owner_id))
	drawer_details.text = "  •  ".join(tile_notes)

	# Direct city tile building when improvement_mode == "city_direct" (e.g., Star Frontiers TC!)
	var direct_acts: Array[Dictionary] = []
	if CommandProcessor.get_improvement_mode(r) == "city_direct" and str(tile.get("owner_nation_id", "")) == _human_nid and str(tile.get("city_id", "")).is_empty():
		var nation: Dictionary = st.nations[_human_nid] as Dictionary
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
				var y_delta: String = _describe_yield_deltas_compact(r, idef.get("yields", {}) as Dictionary)
				var imp_name2: String = str(idef.get("name", iid))
				var dir_lbl: String = "%s (%d)" % [imp_name2, gcost]
				direct_acts.append(_make_action_spec(dir_lbl, func() -> void:
					city_direct_improve_requested.emit(cell, iid)
				, false, _improvement_minimalist_icon_id(iid), dir_lbl, "Build %s (%s • %d)" % [imp_name2, y_delta, gcost]))
	_populate_drawer_actions(direct_acts)


func open_unit_inspect_modal(cell: Vector2i, focus_unit_id: String = "") -> void:
	## Detailed fog-honest unit & army inspector showing full stats, strategic supply,
	## and every earned Promotion (with exact Promotion Name & stat effects) for friendly or enemy units!
	if _engine == null or _engine.state == null or not _engine.state.is_valid_cell(cell):
		return
	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var tile: Dictionary = st.get_tile(cell)
	var is_visible: bool = _human_nid.is_empty() or (tile.get("visible_by", []) as Array).has(_human_nid)
	var units_here: Array[Dictionary] = []
	for u: Dictionary in st.get_units_at(cell):
		if str(u["nation_id"]) == _human_nid or is_visible:
			units_here.append(u)
	if units_here.is_empty():
		return

	units_here.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var af: int = 1 if str(a["id"]) == focus_unit_id else 0
		var bf: int = 1 if str(b["id"]) == focus_unit_id else 0
		if af != bf:
			return af > bf
		var fa: int = 1 if CombatResolver.is_frontline_class(CombatResolver.get_unit_combat_class(r, a)) else 0
		var fb: int = 1 if CombatResolver.is_frontline_class(CombatResolver.get_unit_combat_class(r, b)) else 0
		if fa != fb:
			return fa > fb
		return int(a.get("hp", 0)) > int(b.get("hp", 0))
	)

	var lead: Dictionary = units_here[0]
	var lead_nid: String = str(lead["nation_id"])
	var is_mine_lead: bool = (lead_nid == _human_nid)
	var lname: String = st.get_display_nation_name(_human_nid, lead_nid)
	var head_title: String = "🔍 %s — (%d,%d)" % [
		("%s Army (x%d)" % [lname, units_here.size()]) if units_here.size() > 1 else ("%s Unit Inspector" % lname),
		cell.x, cell.y,
	]
	_clear_modal(head_title)

	var curr_yid: String = r.get_yield_id_for_role("currency", "gold")
	var curr_short: String = r.get_yield_short(curr_yid)

	for u: Dictionary in units_here:
		var utype: String = str(u["type_id"])
		var udef: Dictionary = r.get_unit(utype)
		var unid: String = str(u["nation_id"])
		var u_disp: Dictionary = st.get_display_nation_info(_human_nid, unid)
		var uname: String = str(udef.get("name", utype))
		var ucls: String = CombatResolver.get_unit_combat_class(r, u).replace("_", " ").capitalize()
		var eff_str: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, u, "strength")))
		var eff_rng: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, u, "ranged_strength")))
		var eff_range: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(st, r, u, "range"))))
		var eff_moves: float = CommandProcessor.get_effective_unit_stat(st, r, u, "moves")
		var eff_sight: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, u, "sight")))
		var lvl: int = int(u.get("level", 1))
		var xp_now: int = int(u.get("xp", 0))
		var xp_need: int = CommandProcessor.get_xp_for_next_level(r, lvl)
		var stance_s: String = str(u.get("stance", "balanced")).capitalize()
		if bool(u.get("fortified", false)):
			var ft: int = maxi(1, int(u.get("fortify_turns", 1)))
			var max_f: int = int(r.config.get("fortify_defense_bonus", 25))
			var f_pct: int = max_f if ft >= 2 else int(round(float(max_f) * 0.6))
			stance_s = "Fortified (T%d: +%d%% 🛡)" % [ft, f_pct]

		var is_unique_u: bool = r.is_unit_unique(utype)
		var rel_badge: String = "YOUR UNIT" if unid == _human_nid else ("☠ RAIDER" if st.is_raider_nation(unid) else ("WAR" if st.are_at_war(_human_nid, unid) else ("ALLY" if st.are_allied(_human_nid, unid) else "PEACE")))
		var thumb: TextureRect = _make_unit_thumb_rect(utype, 56.0 * _ui_scale)
		var u_prefix: String = "" if thumb != null else (_unit_icon(udef) + " ")
		var card_title: String = "%s%s%s  •  Level %d  •  %s (%s)" % [
			"⭐ " if is_unique_u else "", u_prefix, uname, lvl, str(u_disp.get("name", unid)), rel_badge,
		]

		var lines: PackedStringArray = PackedStringArray([
			"• HP: %d / %d  |  Class: %s (%s)" % [int(u["hp"]), int(u["max_hp"]), ucls, str(udef.get("domain", "land")).capitalize()],
			"• Melee Strength: %d%s" % [eff_str, ("  |  Ranged: %d (Range %d)" % [eff_rng, eff_range]) if eff_rng > 0 else ""],
			"• Moves: %.1f / %.1f  |  Sight: %d  |  XP: %d / %d" % [float(u.get("moves_left", 0.0)), eff_moves, eff_sight, xp_now, xp_need],
			"• Stance: %s  |  Upkeep: %d %s/turn" % [stance_s, int(udef.get("upkeep", 0)), curr_short],
		])
		if is_unique_u:
			var unote: String = str(udef.get("unique_note", ""))
			var rep_id: String = str(udef.get("replaces_unit", ""))
			var rep_s: String = ("Replaces %s" % str(r.get_unit(rep_id).get("name", rep_id))) if not rep_id.is_empty() else "Civilization Exclusive"
			lines.append("• ⭐ UNIQUE UNIT (%s)%s" % [rep_s, (": " + unote) if not unote.is_empty() else ""])

		var ch: int = int(u.get("charges", -1))
		if ch > 0:
			lines.append("• Builder Charges Remaining: %d" % ch)

		var sres: String = str(udef.get("strategic_resource", ""))
		if not sres.is_empty():
			var sname: String = str(r.get_resource(sres).get("name", sres.capitalize()))
			var supplied: bool = CommandProcessor.nation_has_resource_access(st, r, unid, sres)
			lines.append("• Strategic Supply (%s): %s" % [sname, "✓ Active (+15% Combat)" if supplied else "○ None"])

		var upg: String = str(udef.get("upgrades_to", ""))
		if not upg.is_empty() and r.units.has(upg):
			lines.append("• Upgrades To: %s (retains all ★ Promotions)" % str(r.get_unit(upg).get("name", upg.capitalize())))

		var promo_lines: PackedStringArray = _format_unit_promotions_detailed(r, u)
		if not promo_lines.is_empty():
			lines.append("★ Earned Promotions & Active Stats:")
			for pl: String in promo_lines:
				lines.append("   " + pl)
		else:
			lines.append("• ★ Promotions: None yet (earn %d XP for Level 2)" % xp_need)

		var u_ab_list: Array = udef.get("abilities", []) as Array
		if not u_ab_list.is_empty():
			var tr_parts: PackedStringArray = PackedStringArray()
			for ab_v: Variant in u_ab_list:
				tr_parts.append(_format_ability_readable(r, str(ab_v)))
			lines.append("• Unit Traits: %s" % ", ".join(tr_parts))

		var ncol: Color = Color.from_string(str(u_disp.get("color", "#eab308")), Color(0.95, 0.76, 0.12))
		var bg: Color = Color(0.09, 0.17, 0.24, 0.96) if unid == _human_nid else Color(0.20, 0.10, 0.12, 0.96)
		_add_modal_card(card_title, "\n".join(lines), bg, ncol, thumb)

	# Tile & Garrison Context Card
	var tdef2: Dictionary = r.get_terrain(str(tile["terrain"]))
	var t_def_b: int = int(tdef2.get("defense_bonus", 0))
	var f2: String = str(tile.get("feature", ""))
	if not f2.is_empty():
		t_def_b += int(r.get_feature(f2).get("defense_bonus", 0))
	var tile_lines: PackedStringArray = PackedStringArray([
		"• Terrain: %s%s  |  Defense Bonus: +%d%%  |  Move Cost: %d" % [
			str(tdef2.get("name", tile["terrain"])),
			(" (" + str(r.get_feature(f2).get("name", f2)) + ")") if not f2.is_empty() else "",
			t_def_b, int(tdef2.get("move_cost", 1)),
		],
	])
	var city_here: Dictionary = st.get_city_at(cell)
	if not city_here.is_empty():
		var cstats_h: Dictionary = CommandProcessor.get_city_combat_stats(st, r, city_here)
		var ch_name: String = str(city_here["name"]) if st.has_met(_human_nid, str(city_here["nation_id"])) else "Unknown Settlement"
		tile_lines.append("• Settlement: %s (Pop %d • DEF %d • HP %d/%d)" % [
			ch_name, int(city_here["population"]), int(cstats_h["defense"]), int(city_here["hp"]), int(city_here["max_hp"]),
		])
	if bool(tile.get("raider_camp", false)):
		tile_lines.append("• Guarded Raider Camp — Defeat guards and step onto tile to clear for bounty!")
	_add_modal_card("Tile Position (%d,%d)" % [cell.x, cell.y], "\n".join(tile_lines), Color(0.09, 0.13, 0.20, 0.96), Color(0.36, 0.48, 0.66, 0.90))

	if not is_mine_lead and not st.is_raider_nation(lead_nid) and st.has_met(_human_nid, lead_nid):
		_add_modal_button("🤝 Open Diplomacy with %s" % lname, func() -> void: open_world_hub_modal("diplomacy"))
	_add_modal_button("✕ Close", func() -> void: close_modal())
	_configure_modal_layout(true, 700.0)
	modal_backdrop.visible = true


func _build_versus_hp_bar(hp_before: int, hp_after: int, max_hp: int, is_attacker: bool) -> Control:
	var mhp: float = maxf(1.0, float(maxi(max_hp, hp_before)))
	var rem_ratio: float = clampf(float(maxi(0, hp_after)) / mhp, 0.0, 1.0)
	var dmg_ratio: float = clampf(float(maxi(0, hp_before - maxi(0, hp_after))) / mhp, 0.0, 1.0 - rem_ratio)
	var bar_h: float = roundf(14.0 * _ui_scale)
	var track: PanelContainer = PanelContainer.new()
	track.custom_minimum_size = Vector2(roundf(180.0 * _ui_scale), bar_h)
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
	close_yield_popover()
	if _combat_versus_card == null or _combat_versus_vbox == null:
		return
	for ch: Node in _combat_versus_vbox.get_children():
		_combat_versus_vbox.remove_child(ch)
		ch.queue_free()

	var r: Ruleset = _engine.ruleset if _engine != null else null
	var is_ranged: bool = bool(preview.get("is_ranged", false))

	# Compact Title Header
	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	var title_l: Label = Label.new()
	title_l.text = "%s vs %s" % ["Ranged Volley" if is_ranged else "Battle", target_label]
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_l.add_theme_font_size_override("font_size", clampi(int(roundf(19.0 * _ui_scale)), 15, 28))
	title_l.add_theme_color_override("font_color", Color(1.0, 0.92, 0.48))
	UITheme.apply_display_font(title_l, r)
	hdr.add_child(title_l)
	var x_btn: Button = Button.new()
	x_btn.name = "CombatVersusCloseBtn"
	x_btn.text = "✕"
	x_btn.custom_minimum_size = Vector2(roundf(38.0 * _ui_scale), roundf(36.0 * _ui_scale))
	x_btn.pressed.connect(close_combat_versus)
	hdr.add_child(x_btn)
	_combat_versus_vbox.add_child(hdr)

	# Truce / War Warning Strip (only when applicable!)
	if bool(preview.get("breaks_truce", false)) or bool(preview.get("will_declare_war", false)):
		var warn_l: Label = Label.new()
		warn_l.text = "⚠ WARNING: Breaks active TRUCE (-25 Trust)!" if bool(preview.get("breaks_truce", false)) else "⚠ This attack will DECLARE WAR!"
		warn_l.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * _ui_scale)), 13, 22))
		warn_l.add_theme_color_override("font_color", Color(1.0, 0.44, 0.36))
		_combat_versus_vbox.add_child(warn_l)

	# Side-by-Side Attacker vs Defender Columns
	var vs_row: HBoxContainer = HBoxContainer.new()
	vs_row.add_theme_constant_override("separation", 12)

	var atk_col: VBoxContainer = VBoxContainer.new()
	atk_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	atk_col.add_theme_constant_override("separation", 4)
	var atk_lethal: String = "  ☠ RISK" if bool(preview.get("attacker_lethal", false)) else ""
	var atk_hdr: Label = Label.new()
	atk_hdr.text = "YOUR FORCES • PWR %.1f%s" % [float(preview.get("attacker_power", 0.0)), atk_lethal]
	atk_hdr.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * _ui_scale)), 13, 22))
	atk_hdr.add_theme_color_override("font_color", Color(0.56, 0.96, 0.68))
	atk_col.add_child(atk_hdr)
	var dmg_to_atk: int = int(preview.get("dmg_to_attacker", 0))
	var atk_hp_b: int = int(preview.get("attacker_hp_before", preview.get("attacker_hp", 100)))
	var atk_hp_a: int = int(preview.get("attacker_hp_after", maxi(0, atk_hp_b - dmg_to_atk)))
	atk_col.add_child(_build_versus_hp_bar(atk_hp_b, atk_hp_a, maxi(100, atk_hp_b), true))
	var atk_hp_l: Label = Label.new()
	atk_hp_l.text = "HP %d → %d (-%d)" % [atk_hp_b, atk_hp_a, dmg_to_atk]
	atk_hp_l.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * _ui_scale)), 12, 20))
	atk_col.add_child(atk_hp_l)
	var vp_w_vs: float = get_viewport().get_visible_rect().size.x if is_inside_tree() and get_viewport() != null and get_viewport().get_visible_rect().size.x > 1.0 else 1280.0
	var card_w_est: float = minf(roundf(620.0 * _ui_scale), vp_w_vs - 28.0)
	var mod_min_w: float = maxf(130.0, (card_w_est - roundf(76.0 * _ui_scale)) * 0.46)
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
		am_l.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * _ui_scale)), 11, 19))
		am_l.add_theme_color_override("font_color", Color(0.76, 0.88, 0.96))
		atk_col.add_child(am_l)

	var vs_badge: Label = Label.new()
	vs_badge.text = "VS"
	vs_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vs_badge.add_theme_font_size_override("font_size", clampi(int(roundf(18.0 * _ui_scale)), 14, 26))
	vs_badge.add_theme_color_override("font_color", Color(0.96, 0.78, 0.24))
	UITheme.apply_display_font(vs_badge, r)

	var def_col: VBoxContainer = VBoxContainer.new()
	def_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	def_col.add_theme_constant_override("separation", 4)
	var def_lethal: String = "  ☠ LETHAL" if bool(preview.get("defender_lethal", false)) else ""
	var def_hdr: Label = Label.new()
	def_hdr.text = "%s • PWR %.1f%s" % [target_label, float(preview.get("defender_power", 0.0)), def_lethal]
	def_hdr.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * _ui_scale)), 13, 22))
	def_hdr.add_theme_color_override("font_color", Color(1.0, 0.56, 0.50))
	def_col.add_child(def_hdr)
	var dmg_to_def: int = int(preview.get("dmg_to_defender", 0))
	var def_hp_b: int = int(preview.get("defender_hp_before", preview.get("defender_hp", 100)))
	var def_hp_a: int = int(preview.get("defender_hp_after", maxi(0, def_hp_b - dmg_to_def)))
	def_col.add_child(_build_versus_hp_bar(def_hp_b, def_hp_a, maxi(100, def_hp_b), false))
	var def_hp_l: Label = Label.new()
	def_hp_l.text = "HP %d → %d (-%d)" % [def_hp_b, def_hp_a, dmg_to_def]
	def_hp_l.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * _ui_scale)), 12, 20))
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
		dm_l.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * _ui_scale)), 11, 19))
		dm_l.add_theme_color_override("font_color", Color(0.86, 0.84, 0.92))
		def_col.add_child(dm_l)

	vs_row.add_child(atk_col)
	vs_row.add_child(vs_badge)
	vs_row.add_child(def_col)
	_combat_versus_vbox.add_child(vs_row)

	# 1-Tap Action Footer
	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	var confirm_btn: Button = Button.new()
	confirm_btn.name = "CombatVersusConfirmBtn"
	confirm_btn.text = "Attack"
	confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_btn.custom_minimum_size = Vector2(roundf(160.0 * _ui_scale), roundf(50.0 * _ui_scale))
	IconLibrary.apply_button_icon(confirm_btn, _icons.get_icon("btn_stance_assault"), clampi(int(roundf(26.0 * _ui_scale)), 20, 38), "Attack", "⚔ Confirm Attack", "Execute Attack")
	UITheme.style_primary_button(confirm_btn, Color(0.90, 0.26, 0.20))
	confirm_btn.pressed.connect(func() -> void:
		close_combat_versus()
		if on_confirm.is_valid():
			on_confirm.call()
	)
	var cancel_btn: Button = Button.new()
	cancel_btn.name = "CombatVersusCancelBtn"
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(roundf(116.0 * _ui_scale), roundf(50.0 * _ui_scale))
	cancel_btn.pressed.connect(close_combat_versus)
	btn_row.add_child(confirm_btn)
	btn_row.add_child(cancel_btn)
	_combat_versus_vbox.add_child(btn_row)

	_combat_versus_card.visible = true
	_layout_drawer_extras()
	call_deferred("_layout_drawer_extras")


func open_capture_decision_modal(city_id: String) -> void:
	if _engine == null or not _engine.state.cities.has(city_id):
		return
	var city: Dictionary = _engine.state.cities[city_id] as Dictionary
	_clear_modal("Captured %s — Choose Fate" % str(city["name"]))
	_add_modal_info("Choose how to govern this conquered settlement:")
	_add_modal_button("Annex — Full direct control of production & tiles", func() -> void:
		city_capture_decision_selected.emit(city_id, "annex")
		close_modal()
	)
	_add_modal_button("Puppet — Zero micro! Auto-governed tributary (75% Gold/Science)", func() -> void:
		city_capture_decision_selected.emit(city_id, "puppet")
		close_modal()
	)
	if not bool(city.get("is_capital", false)):
		_add_modal_button("Raze — Burn settlement to the ground", func() -> void:
			city_capture_decision_selected.emit(city_id, "raze")
			close_modal()
		)
	_configure_modal_layout(true, 640.0)
	modal_backdrop.visible = true


func open_tech_modal(filter_tab: String = "tree", branch_filter: String = "all", restore_scroll: Vector2i = Vector2i(-1, -1)) -> void:
	if _engine == null or _engine.state == null:
		return
	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var nation: Dictionary = st.nations[_human_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var rqueue: Array = nation.get("research_queue", []) as Array
	var available: Array[Dictionary] = _engine.get_available_techs(_human_nid)
	var avail_ids: Dictionary = {}
	for at: Dictionary in available:
		avail_ids[str(at["id"])] = true
	var locked_list: Array[Dictionary] = []
	for tid_var: Variant in r.technologies.keys():
		var tid: String = str(tid_var)
		if not unlocked.has(tid) and not avail_ids.has(tid):
			locked_list.append(r.get_tech(tid))
	locked_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ea: int = r.get_era_order(str(a.get("era", "")))
		var eb: int = r.get_era_order(str(b.get("era", "")))
		if ea != eb:
			return ea < eb
		return int(a.get("cost", 0)) < int(b.get("cost", 0))
	)

	var tech_term: String = r.get_term("tech", "Technology")
	var sci_yid: String = r.get_yield_id_for_role("research", "science")
	var sci_short: String = r.get_yield_short(sci_yid)
	var sci_inc: int = maxi(1, int(_engine.get_nation_income(_human_nid).get(sci_yid, 1)))
	var curr_tid: String = str(nation.get("current_tech_id", ""))
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var sc: float = _ui_scale

	_clear_modal("🌳 %s Tree — +%d🔬/t • %d/%d" % [tech_term, sci_inc, unlocked.size(), r.technologies.size()])

	# 0. Interactive Full-Viewport Visual Technology Tree Graph (default view — fills screen immediately!)
	if filter_tab == "tree":
		if modal_scroll != null:
			modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

		# Slim Row 1: Compact Active Research Status + Tree/List Switcher
		var top_bar_tree: HBoxContainer = HBoxContainer.new()
		top_bar_tree.add_theme_constant_override("separation", 6)
		var status_lbl: Label = Label.new()
		status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		status_lbl.clip_text = true
		status_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * sc)), 12, 22))
		if curr_tid.is_empty():
			status_lbl.text = "✅ All Researched!" if available.is_empty() else "⚠ Idle (+%d🔬/t) — Tap any 🔓 blue card below to start!" % sci_inc
			status_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.34))
		else:
			var cdef0: Dictionary = r.get_tech(curr_tid)
			var ccost0: int = maxi(1, CommandProcessor.get_scaled_cost(st, int(cdef0.get("cost", 20))))
			var cstored0: int = maxi(0, int(nation.get("science_progress", 0)))
			var cpct0: int = clampi(int(round(float(cstored0) * 100.0 / float(ccost0))), 0, 99 if cstored0 < ccost0 else 100)
			var cturns0: int = maxi(1, int(ceil(float(maxi(1, ccost0 - cstored0)) / float(sci_inc))))
			var q_suf: String = (" • 🎯+%d queued" % rqueue.size()) if not rqueue.is_empty() else ""
			status_lbl.text = "🔬 %s: %d%% (~%dT)%s" % [str(cdef0.get("name", curr_tid)), cpct0, cturns0, q_suf]
			status_lbl.add_theme_color_override("font_color", Color(0.56, 0.92, 1.0))
		top_bar_tree.add_child(status_lbl)

		if not curr_tid.is_empty():
			var insp0: Button = Button.new()
			insp0.text = "🔍"
			insp0.custom_minimum_size = Vector2(roundf(42.0 * sc), roundf(36.0 * sc))
			insp0.pressed.connect(func() -> void: open_tech_detail_modal(curr_tid, "tree"))
			top_bar_tree.add_child(insp0)

		var btn_tree_tab: Button = Button.new()
		btn_tree_tab.text = "● 🌳 Tree"
		btn_tree_tab.custom_minimum_size = Vector2(roundf(94.0 * sc), roundf(36.0 * sc))
		btn_tree_tab.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 11, 20))
		UITheme.style_primary_button(btn_tree_tab, accent)
		top_bar_tree.add_child(btn_tree_tab)

		var btn_list_tab: Button = Button.new()
		btn_list_tab.text = "📋 List"
		btn_list_tab.custom_minimum_size = Vector2(roundf(82.0 * sc), roundf(36.0 * sc))
		btn_list_tab.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 11, 20))
		btn_list_tab.pressed.connect(func() -> void: open_tech_modal("all", branch_filter))
		top_bar_tree.add_child(btn_list_tab)
		modal_list.add_child(top_bar_tree)

		# Slim Row 2: Branch Track Filters (horizontal single strip)
		var tech_branches: Array[String] = []
		for tv_b: Variant in r.technologies.values():
			var br_s: String = str((tv_b as Dictionary).get("branch", ""))
			if not br_s.is_empty() and not tech_branches.has(br_s):
				tech_branches.append(br_s)
		if tech_branches.size() > 1:
			var br_row: HFlowContainer = HFlowContainer.new()
			br_row.add_theme_constant_override("h_separation", 5)
			br_row.add_theme_constant_override("v_separation", 4)
			var br_defs: Array = [["all", "🌐 All"]]
			for bname: String in ["Civic", "Maritime", "Scholarship", "Military"]:
				if tech_branches.has(bname):
					var bic: String = "🌾" if bname == "Civic" else ("⛵" if bname == "Maritime" else ("📜" if bname == "Scholarship" else "⚔"))
					br_defs.append([bname, "%s %s" % [bic, bname]])
			for b_other: String in tech_branches:
				if not (b_other in ["Civic", "Maritime", "Scholarship", "Military"]):
					br_defs.append([b_other, "🔬 " + b_other])
			for bd: Array in br_defs:
				var bid_f: String = str(bd[0])
				var bbtn: Button = Button.new()
				bbtn.text = ("● " if branch_filter == bid_f else "") + str(bd[1])
				bbtn.custom_minimum_size = Vector2(roundf(88.0 * sc), roundf(32.0 * sc))
				bbtn.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * sc)), 11, 19))
				if branch_filter == bid_f:
					UITheme.style_primary_button(bbtn, Color(0.24, 0.72, 0.94))
				bbtn.pressed.connect(func() -> void: open_tech_modal("tree", bid_f))
				br_row.add_child(bbtn)
			modal_list.add_child(br_row)

		var vp_sz: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280.0, 720.0)
		var chrome_h: float = roundf(298.0 * sc)
		var tree_h: float = maxf(236.0, vp_sz.y - chrome_h)

		# Pick a sensible initial inspected tech so the inline unlock inspector is useful immediately
		var initial_sel: String = ""
		if not curr_tid.is_empty() and (branch_filter == "all" or str(r.get_tech(curr_tid).get("branch", "")) == branch_filter):
			initial_sel = curr_tid
		if initial_sel.is_empty():
			for av_t: Dictionary in available:
				var av_tid: String = str(av_t.get("id", ""))
				if not av_tid.is_empty() and (branch_filter == "all" or str(av_t.get("branch", "")) == branch_filter):
					initial_sel = av_tid
					break
		if initial_sel.is_empty():
			for k_tid: Variant in r.technologies.keys():
				var ks: String = str(k_tid)
				if branch_filter == "all" or str(r.get_tech(ks).get("branch", "")) == branch_filter:
					initial_sel = ks
					break

		var tree_frame: PanelContainer = PanelContainer.new()
		var tf_sb: StyleBoxFlat = StyleBoxFlat.new()
		tf_sb.bg_color = Color(0.05, 0.08, 0.13, 0.98)
		tf_sb.border_color = Color(0.26, 0.42, 0.62, 0.95)
		tf_sb.set_border_width_all(2)
		tf_sb.set_corner_radius_all(10)
		tf_sb.set_content_margin_all(4)
		tree_frame.add_theme_stylebox_override("panel", tf_sb)
		tree_frame.custom_minimum_size = Vector2(0.0, tree_h)
		tree_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tree_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL

		var tree_scroll: TouchScrollContainer = TouchScrollContainer.new()
		tree_scroll.name = "TechTreeScroll"
		tree_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		tree_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		tree_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tree_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tree_scroll.custom_minimum_size = Vector2(0.0, maxf(224.0, tree_h - 10.0))
		tree_scroll.size = Vector2(maxf(420.0, vp_sz.x - 110.0), maxf(224.0, tree_h - 10.0))
		_active_tree_scroll = tree_scroll

		# Docked Inline Unlock Preview Inspector Strip (zero-scrollbar — shows full sprites, stats & 1-tap Research!)
		var insp_panel: PanelContainer = PanelContainer.new()
		insp_panel.name = "TechInlineInspector"
		insp_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var isb: StyleBoxFlat = StyleBoxFlat.new()
		isb.bg_color = Color(0.07, 0.12, 0.20, 0.98)
		isb.border_color = Color(0.95, 0.76, 0.18, 0.90)
		isb.set_border_width_all(2)
		isb.set_corner_radius_all(10)
		isb.content_margin_left = int(roundf(10.0 * sc))
		isb.content_margin_right = int(roundf(10.0 * sc))
		isb.content_margin_top = int(roundf(7.0 * sc))
		isb.content_margin_bottom = int(roundf(7.0 * sc))
		insp_panel.add_theme_stylebox_override("panel", isb)

		var tree_canvas: TechTreeCanvas = TechTreeCanvas.new()
		var on_tech_tap: Callable = func(tapped_tid: String, _st_str: String) -> void:
			if tapped_tid == tree_canvas.get_selected_tech_id():
				open_tech_detail_modal(tapped_tid, "tree", branch_filter)
				return
			tree_canvas.set_selected_tech(tapped_tid)
			_populate_tech_inline_inspector(insp_panel, tapped_tid, branch_filter)
		tree_canvas.setup(_engine, _human_nid, sc, on_tech_tap, branch_filter, _unit_sprites, _structure_sprites, initial_sel)
		tree_canvas.size = tree_canvas.custom_minimum_size
		tree_scroll.add_child(tree_canvas)
		tree_frame.add_child(tree_scroll)
		modal_list.add_child(tree_frame)

		if not initial_sel.is_empty():
			_populate_tech_inline_inspector(insp_panel, initial_sel, branch_filter)
		modal_list.add_child(insp_panel)

		if restore_scroll.x >= 0 or restore_scroll.y >= 0:
			var rx: int = maxi(0, restore_scroll.x)
			var ry: int = maxi(0, restore_scroll.y)
			tree_scroll.scroll_horizontal = rx
			tree_scroll.scroll_vertical = ry
			tree_scroll.set_deferred("scroll_horizontal", rx)
			tree_scroll.set_deferred("scroll_vertical", ry)
		else:
			var focus_off: Vector2 = tree_canvas.get_focus_scroll_pos(Vector2(maxf(420.0, vp_sz.x - 110.0), tree_h))
			tree_scroll.set_deferred("scroll_horizontal", int(focus_off.x))
			tree_scroll.set_deferred("scroll_vertical", int(focus_off.y))
		modal_backdrop.visible = true
		return

	# Active Research Progress Card (List views)
	var rcard: PanelContainer = PanelContainer.new()
	var rsb: StyleBoxFlat = StyleBoxFlat.new()
	rsb.bg_color = Color(0.09, 0.16, 0.27, 0.98) if not curr_tid.is_empty() else Color(0.16, 0.12, 0.10, 0.96)
	rsb.border_color = Color(0.32, 0.74, 0.98, 0.95) if not curr_tid.is_empty() else Color(0.85, 0.55, 0.22, 0.92)
	rsb.set_border_width_all(2)
	rsb.set_corner_radius_all(10)
	rsb.set_content_margin_all(int(roundf(10.0 * sc)))
	rcard.add_theme_stylebox_override("panel", rsb)

	var rvbox: VBoxContainer = VBoxContainer.new()
	rvbox.add_theme_constant_override("separation", 6)

	var rhead: HBoxContainer = HBoxContainer.new()
	rhead.add_theme_constant_override("separation", 8)
	var rtitle: Label = Label.new()
	rtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rtitle.add_theme_font_size_override("font_size", clampi(int(roundf(18.0 * sc)), 14, 28))
	rtitle.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))

	if curr_tid.is_empty():
		rtitle.text = "✅ All %s Researched!" % tech_term if available.is_empty() else "⚠ Idle — Pick a technology below"
		rhead.add_child(rtitle)
		rvbox.add_child(rhead)
	else:
		var cdef: Dictionary = r.get_tech(curr_tid)
		var ccost: int = maxi(1, CommandProcessor.get_scaled_cost(st, int(cdef.get("cost", 20))))
		var cstored: int = maxi(0, int(nation.get("science_progress", 0)))
		var cpct: int = clampi(int(round(float(cstored) * 100.0 / float(ccost))), 0, 99 if cstored < ccost else 100)
		var crem: int = maxi(1, ccost - cstored)
		var cturns: int = maxi(1, int(ceil(float(crem) / float(sci_inc))))
		rtitle.text = "🔬 %s (%s) — %d%%" % [
			str(cdef.get("name", curr_tid)), str(cdef.get("era", "ancient")).capitalize(), cpct,
		]
		rhead.add_child(rtitle)
		var insp_btn: Button = Button.new()
		insp_btn.text = "🔍 Inspect"
		insp_btn.custom_minimum_size = Vector2(roundf(108.0 * sc), roundf(40.0 * sc))
		insp_btn.pressed.connect(func() -> void: open_tech_detail_modal(curr_tid, filter_tab))
		rhead.add_child(insp_btn)
		rvbox.add_child(rhead)

		var tbar: ProgressBar = _make_labeled_progress_bar(
			cstored,
			ccost,
			"%d / %d %s (%d%%)  •  ~%d %s Left (+%d/t)" % [
				cstored, ccost, sci_short, cpct, cturns, "Turn" if cturns == 1 else "Turns", sci_inc,
			],
			Color(0.20, 0.58, 0.86)
		)
		rvbox.add_child(tbar)

		if not rqueue.is_empty():
			var q_names: PackedStringArray = PackedStringArray()
			for qv: Variant in rqueue:
				var qid: String = str(qv)
				q_names.append(str(r.get_tech(qid).get("name", qid.capitalize())))
			var qlbl: Label = Label.new()
			qlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			qlbl.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * sc)), 12, 23))
			qlbl.add_theme_color_override("font_color", Color(0.42, 0.90, 0.98))
			qlbl.text = "🎯 Queued Path: %s" % " → ".join(q_names)
			rvbox.add_child(qlbl)

	rcard.add_child(rvbox)
	modal_list.add_child(rcard)

	# View & Filter Tabs: 🌳 Visual Tree | 📋 All | 🔓 Avail | 🔒 Locked | ✅ Done
	var tab_row: HFlowContainer = HFlowContainer.new()
	tab_row.add_theme_constant_override("h_separation", 8)
	tab_row.add_theme_constant_override("v_separation", 6)
	for tab_def: Array in [
		["tree", "🌳 Visual Tree"],
		["all", "📋 All"],
		["available", "🔓 Avail (%d)" % available.size()],
		["locked", "🔒 Locked (%d)" % locked_list.size()],
		["completed", "✅ Done (%d)" % unlocked.size()],
	]:
		var tid_tab: String = str(tab_def[0])
		var tb: Button = Button.new()
		tb.text = ("● " if filter_tab == tid_tab else "") + str(tab_def[1])
		tb.custom_minimum_size = Vector2(roundf(126.0 * sc), roundf(44.0 * sc))
		if filter_tab == tid_tab:
			UITheme.style_primary_button(tb, accent)
		tb.pressed.connect(func() -> void: open_tech_modal(tid_tab, branch_filter))
		tab_row.add_child(tb)
	modal_list.add_child(tab_row)

	# 1. Available Technologies (List View)
	if filter_tab == "all" or filter_tab == "available":
		_add_modal_info("🔓 AVAILABLE %s (%d) — Tap any item to inspect & research" % [tech_term.to_upper(), available.size()])
		if available.is_empty():
			_add_modal_info(" • All technologies have been researched!")
		else:
			for tdef: Dictionary in available:
				var tid: String = str(tdef["id"])
				var is_curr: bool = curr_tid == tid
				var tcost: int = maxi(1, CommandProcessor.get_scaled_cost(st, int(tdef.get("cost", 20))))
				var stored: int = int(nation.get("science_progress", 0)) if is_curr else 0
				var pct: int = clampi(int(round(float(stored) * 100.0 / float(tcost))), 0, 99 if stored < tcost else 100)
				var rem: int = maxi(1, tcost - stored)
				var turns: int = maxi(1, int(ceil(float(rem) / float(sci_inc))))
				var unlocks: String = _describe_tech_unlocks(r, tid)
				var status_tag: String = "  [RESEARCHING %d%%]" % pct if is_curr else ""
				var btn: Button = _add_modal_button("%s (%s) — %d %s (~%dT)%s\n   Unlocks: %s  ▶" % [
					str(tdef.get("name", tid)),
					str(tdef.get("era", "ancient")).capitalize(),
					tcost, sci_short, turns, status_tag, unlocks,
				], func() -> void:
					open_tech_detail_modal(tid, filter_tab)
				)
				if is_curr:
					UITheme.style_primary_button(btn, accent)

	# 2. Locked Future Technologies (List View — tappable to queue full path!)
	if (filter_tab == "all" or filter_tab == "locked") and not locked_list.is_empty():
		_add_modal_info("🔒 LOCKED %s (%d) — Tap to inspect or queue full research path" % [tech_term.to_upper(), locked_list.size()])
		for tdef: Dictionary in locked_list:
			var tid: String = str(tdef["id"])
			var tcost: int = maxi(1, CommandProcessor.get_scaled_cost(st, int(tdef.get("cost", 20))))
			var pre_names: PackedStringArray = PackedStringArray()
			for pre_v: Variant in tdef.get("prerequisites", []):
				var pre_id: String = str(pre_v)
				pre_names.append(str(r.get_tech(pre_id).get("name", pre_id.capitalize())))
			var unlocks: String = _describe_tech_unlocks(r, tid)
			var q_idx: int = rqueue.find(tid)
			var q_tag: String = " [QUEUED #%d]" % (q_idx + 1) if q_idx >= 0 else ""
			var lbtn: Button = _add_modal_button("%s %s (%s)%s — %d %s (Req: %s)\n   Unlocks: %s  ▶" % [
				"🎯" if q_idx >= 0 else "🔒",
				str(tdef.get("name", tid)),
				str(tdef.get("era", "ancient")).capitalize(),
				q_tag, tcost, sci_short, ", ".join(pre_names), unlocks,
			], func() -> void:
				open_tech_detail_modal(tid, filter_tab)
			)
			if q_idx >= 0:
				UITheme.style_primary_button(lbtn, Color(0.20, 0.68, 0.84))

	# 3. Completed Technologies (List View)
	if filter_tab == "all" or filter_tab == "completed":
		_add_modal_info("✅ COMPLETED %s (%d) — Tap any item for details" % [tech_term.to_upper(), unlocked.size()])
		if unlocked.is_empty():
			_add_modal_info(" • No technologies completed yet.")
		else:
			for tid_var: Variant in unlocked:
				var tid: String = str(tid_var)
				var tdef: Dictionary = r.get_tech(tid)
				var unlocks: String = _describe_tech_unlocks(r, tid)
				var btn: Button = _add_modal_button("✅ %s (%s)  [COMPLETED]\n   Unlocks: %s  ▶" % [
					str(tdef.get("name", tid.capitalize())),
					str(tdef.get("era", "ancient")).capitalize(),
					unlocks,
				], func() -> void:
					open_tech_detail_modal(tid, filter_tab)
				)
				UITheme.style_primary_button(btn, Color(0.24, 0.72, 0.44))

	modal_backdrop.visible = true


func _build_tech_unlock_card(item: Dictionary, compact: bool, sc: float) -> PanelContainer:
	var kind: String = str(item.get("kind", "ability"))
	var item_id: String = str(item.get("id", ""))
	var is_unique: bool = bool(item.get("unique", false))
	var is_wonder: bool = bool(item.get("wonder", false))
	var colors: Dictionary = TechTreeCanvas.get_unlock_pill_colors(kind, is_unique, is_wonder)

	var card: PanelContainer = PanelContainer.new()
	card.name = "TechUnlockCard_%s_%s" % [kind, item_id]
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = colors["bg"] as Color
	sb.border_color = colors["border"] as Color
	sb.set_border_width_all(1 if compact else 2)
	sb.set_corner_radius_all(7 if compact else 9)
	sb.content_margin_left = int(roundf((7.0 if compact else 10.0) * sc))
	sb.content_margin_right = int(roundf((8.0 if compact else 10.0) * sc))
	sb.content_margin_top = int(roundf((4.0 if compact else 7.0) * sc))
	sb.content_margin_bottom = int(roundf((4.0 if compact else 7.0) * sc))
	card.add_theme_stylebox_override("panel", sb)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", int(roundf((6.0 if compact else 10.0) * sc)))

	var thumb_px: float = (30.0 if compact else 44.0) * sc
	var thumb: TextureRect = null
	if kind == "unit":
		thumb = _make_unit_thumb_rect(item_id, thumb_px)
	elif kind == "building":
		thumb = _make_building_thumb_rect(item_id, thumb_px)
	elif kind == "improvement":
		thumb = _make_improvement_thumb_rect(item_id, thumb_px)
	if thumb != null:
		hb.add_child(thumb)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 1 if compact else 2)

	var top_line: HBoxContainer = HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 5)

	var tag_lbl: Label = Label.new()
	tag_lbl.text = "[%s]" % str(item.get("tag", kind.to_upper()))
	tag_lbl.add_theme_font_size_override("font_size", clampi(int(roundf((10.5 if compact else 12.0) * sc)), 9, 18))
	tag_lbl.add_theme_color_override("font_color", (colors["border"] as Color).lightened(0.20))
	top_line.add_child(tag_lbl)

	var nm_lbl: Label = Label.new()
	var nm_pref: String = str(item.get("fallback_icon", "")) if thumb == null else ""
	nm_lbl.text = nm_pref + str(item.get("name", item_id.capitalize()))
	nm_lbl.add_theme_font_size_override("font_size", clampi(int(roundf((13.0 if compact else 15.5) * sc)), 11, 24))
	nm_lbl.add_theme_color_override("font_color", colors["text"] as Color)
	top_line.add_child(nm_lbl)
	vb.add_child(top_line)

	var sub_parts: PackedStringArray = PackedStringArray()
	var stats_s: String = str(item.get("stats", ""))
	if not stats_s.is_empty():
		if stats_s == str(item.get("name", "")):
			sub_parts.append("Empire-wide passive")
		else:
			sub_parts.append(stats_s)
	var up_from: String = str(item.get("upgrades_from", ""))
	if not up_from.is_empty():
		sub_parts.append("⬆ from " + up_from)
	var note_s: String = str(item.get("note", ""))
	if not compact and not note_s.is_empty():
		sub_parts.append(note_s)
	if not sub_parts.is_empty():
		var sub_lbl: Label = Label.new()
		sub_lbl.text = " · ".join(sub_parts)
		sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if not compact else TextServer.AUTOWRAP_OFF
		sub_lbl.add_theme_font_size_override("font_size", clampi(int(roundf((11.5 if compact else 13.5) * sc)), 10, 21))
		sub_lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.98))
		vb.add_child(sub_lbl)

	hb.add_child(vb)
	card.add_child(hb)
	return card


func _populate_tech_inline_inspector(panel: PanelContainer, tech_id: String, branch_filter: String) -> void:
	## Refreshes the docked inline Tech Tree preview bar with visual Unit/Building/Wonder sprites & 1-tap Research.
	for ch: Node in panel.get_children():
		panel.remove_child(ch)
		ch.queue_free()
	if _engine == null or _engine.state == null or not _engine.ruleset.technologies.has(tech_id):
		return

	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var nation: Dictionary = st.nations[_human_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var rqueue: Array = nation.get("research_queue", []) as Array
	var tdef: Dictionary = r.get_tech(tech_id)
	var tname: String = str(tdef.get("name", tech_id.capitalize()))
	var era_str: String = str(tdef.get("era", "ancient")).capitalize()
	var is_completed: bool = unlocked.has(tech_id)
	var is_active: bool = str(nation.get("current_tech_id", "")) == tech_id
	var sci_yid: String = r.get_yield_id_for_role("research", "science")
	var sci_inc: int = maxi(1, int(_engine.get_nation_income(_human_nid).get(sci_yid, 1)))
	var tcost: int = maxi(1, CommandProcessor.get_scaled_cost(st, int(tdef.get("cost", 20))))
	var stored: int = maxi(0, int(nation.get("science_progress", 0))) if is_active else 0
	var pct: int = clampi(int(round(float(stored) * 100.0 / float(tcost))), 0, 99 if stored < tcost else 100)
	var turns: int = maxi(1, int(ceil(float(maxi(1, tcost - stored)) / float(sci_inc))))
	var missing_prereqs: PackedStringArray = PackedStringArray()
	for pre_v: Variant in tdef.get("prerequisites", []):
		var pre_id: String = str(pre_v)
		if not unlocked.has(pre_id):
			missing_prereqs.append(str(r.get_tech(pre_id).get("name", pre_id.capitalize())))
	var is_locked: bool = (not is_completed) and (not missing_prereqs.is_empty())
	var sc: float = _ui_scale
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))

	var root_hb: HBoxContainer = HBoxContainer.new()
	root_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_hb.add_theme_constant_override("separation", int(roundf(10.0 * sc)))

	# Left/Center: Tech Title + Prereq status + Visual Unlock Cards Row
	var left_vb: VBoxContainer = VBoxContainer.new()
	left_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vb.add_theme_constant_override("separation", int(roundf(5.0 * sc)))

	var hdr_lbl: Label = Label.new()
	hdr_lbl.name = "TechInlineHeader"
	var st_tag: String = "✅ Completed" if is_completed else ("🔬 Active %d%% (~%dT)" % [pct, turns] if is_active else ("🔒 Needs: %s" % ", ".join(missing_prereqs) if is_locked else "🔓 %d🔬 (~%dT)" % [tcost, turns]))
	hdr_lbl.text = "%s (%s) — %s" % [tname, era_str, st_tag]
	hdr_lbl.clip_text = true
	hdr_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hdr_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(14.5 * sc)), 12, 22))
	hdr_lbl.add_theme_color_override("font_color", Color(0.99, 0.96, 0.86))
	left_vb.add_child(hdr_lbl)

	var unlocks_flow: HFlowContainer = HFlowContainer.new()
	unlocks_flow.name = "TechInlineUnlocks"
	unlocks_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unlocks_flow.add_theme_constant_override("h_separation", int(roundf(6.0 * sc)))
	unlocks_flow.add_theme_constant_override("v_separation", int(roundf(4.0 * sc)))
	for u_item: Dictionary in TechTreeCanvas.collect_tech_unlocks(r, tech_id, _human_nid):
		unlocks_flow.add_child(_build_tech_unlock_card(u_item, true, sc))
	left_vb.add_child(unlocks_flow)
	root_hb.add_child(left_vb)

	# Right: Action buttons (1-tap Research / Research Path + Full Details)
	var act_vb: VBoxContainer = VBoxContainer.new()
	act_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	act_vb.add_theme_constant_override("separation", int(roundf(5.0 * sc)))

	var btn_fs: int = clampi(int(roundf(13.0 * sc)), 11, 20)
	var act_w: float = roundf(152.0 * sc)
	var act_h: float = roundf(36.0 * sc)

	if not is_completed:
		var cta: Button = Button.new()
		cta.name = "TechInlineResearchBtn"
		cta.custom_minimum_size = Vector2(act_w, act_h)
		cta.add_theme_font_size_override("font_size", btn_fs)
		if is_active:
			cta.text = "✓ Researching"
			cta.disabled = true
		elif is_locked:
			var fpath: Array[String] = _engine.get_ordered_tech_path(_human_nid, tech_id)
			var pcost: int = 0
			for ptid: String in fpath:
				pcost += CommandProcessor.get_scaled_cost(st, int(r.get_tech(ptid).get("cost", 20)))
			var pturns: int = maxi(1, int(ceil(float(maxi(1, pcost)) / float(sci_inc))))
			cta.text = "🎯 Path (~%dT)" % pturns
			UITheme.style_primary_button(cta, Color(0.18, 0.72, 0.92))
			cta.pressed.connect(func() -> void:
				tech_path_selected.emit(tech_id)
				close_modal()
			)
		else:
			cta.text = "🔬 Research"
			UITheme.style_primary_button(cta, accent)
			cta.pressed.connect(func() -> void:
				tech_selected.emit(tech_id)
				close_modal()
			)
		act_vb.add_child(cta)

	var det_btn: Button = Button.new()
	det_btn.name = "TechInlineDetailsBtn"
	det_btn.text = "ℹ Full Details"
	det_btn.custom_minimum_size = Vector2(act_w, act_h)
	det_btn.add_theme_font_size_override("font_size", btn_fs)
	det_btn.pressed.connect(func() -> void:
		open_tech_detail_modal(tech_id, "tree", branch_filter)
	)
	act_vb.add_child(det_btn)
	root_hb.add_child(act_vb)

	panel.add_child(root_hb)


func open_tech_detail_modal(tech_id: String, return_tab: String = "tree", return_branch: String = "all") -> void:
	## Dedicated inspection dialog for Available, Active, Queued, Locked, and Completed technologies.
	if _engine == null or _engine.state == null or not _engine.ruleset.technologies.has(tech_id):
		return
	var saved_scroll: Vector2i = Vector2i(_active_tree_scroll.scroll_horizontal, _active_tree_scroll.scroll_vertical) if _active_tree_scroll != null else Vector2i(-1, modal_scroll.scroll_vertical if modal_scroll != null else -1)
	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var nation: Dictionary = st.nations[_human_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var rqueue: Array = nation.get("research_queue", []) as Array
	var tdef: Dictionary = r.get_tech(tech_id)
	var tech_term: String = r.get_term("tech", "Technology")
	var tname: String = str(tdef.get("name", tech_id.capitalize()))
	var era_str: String = str(tdef.get("era", "ancient")).capitalize()
	var is_completed: bool = unlocked.has(tech_id)
	var is_active: bool = str(nation.get("current_tech_id", "")) == tech_id
	var q_pos: int = rqueue.find(tech_id)
	var sci_yid: String = r.get_yield_id_for_role("research", "science")
	var sci_short: String = r.get_yield_short(sci_yid)
	var sci_inc: int = maxi(1, int(_engine.get_nation_income(_human_nid).get(sci_yid, 1)))
	var tcost: int = maxi(1, CommandProcessor.get_scaled_cost(st, int(tdef.get("cost", 20))))
	var stored: int = maxi(0, int(nation.get("science_progress", 0))) if is_active else 0
	var pct: int = clampi(int(round(float(stored) * 100.0 / float(tcost))), 0, 99 if stored < tcost else 100)
	var rem: int = maxi(1, tcost - stored)
	var turns: int = maxi(1, int(ceil(float(rem) / float(sci_inc))))
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var sc: float = _ui_scale

	var missing_prereqs: PackedStringArray = PackedStringArray()
	var prereq_lines: PackedStringArray = PackedStringArray()
	for pre_v: Variant in tdef.get("prerequisites", []):
		var pre_id: String = str(pre_v)
		var pre_name: String = str(r.get_tech(pre_id).get("name", pre_id.capitalize()))
		if unlocked.has(pre_id):
			prereq_lines.append("• ✅ %s (Completed)" % pre_name)
		else:
			missing_prereqs.append(pre_name)
			prereq_lines.append("• 🔒 %s (Required first)" % pre_name)
	var is_locked: bool = (not is_completed) and (not missing_prereqs.is_empty())

	var badge: String = " [COMPLETED ✓]" if is_completed else (" [RESEARCHING %d%%]" % pct if is_active else (" [LOCKED]" if is_locked else ""))
	if q_pos >= 0 and not is_active and not is_completed:
		badge += " [QUEUED #%d]" % (q_pos + 1)
	var return_cb: Callable = func() -> void: open_tech_modal(return_tab, return_branch, saved_scroll)
	_clear_modal("%s — %s%s" % [tname, tech_term, badge], return_cb)

	# Card 1: Overview
	var desc_txt: String = str(tdef.get("description", ""))
	if desc_txt.is_empty():
		desc_txt = "%s-era %s advancing your empire's capabilities and unlocking downstream discoveries." % [era_str, tech_term]
	_add_modal_card("Overview (%s Era)" % era_str, desc_txt, Color(0.10, 0.15, 0.24, 0.96), Color(0.32, 0.48, 0.70, 0.90))

	# Card 2: Visual Structured Unlocks (Hand-Inked Sprites + Color-Coded Category Badges + Stats/Yields)
	var unlock_box_card: PanelContainer = PanelContainer.new()
	var usb: StyleBoxFlat = StyleBoxFlat.new()
	usb.bg_color = Color(0.08, 0.15, 0.13, 0.96)
	usb.border_color = Color(0.30, 0.76, 0.52, 0.94)
	usb.set_border_width_all(2)
	usb.set_corner_radius_all(10)
	usb.set_content_margin_all(int(roundf(10.0 * sc)))
	unlock_box_card.add_theme_stylebox_override("panel", usb)

	var u_vb: VBoxContainer = VBoxContainer.new()
	u_vb.add_theme_constant_override("separation", int(roundf(7.0 * sc)))
	var u_hdr: Label = Label.new()
	u_hdr.text = "What It Unlocks"
	UITheme.apply_display_font(u_hdr, r)
	u_hdr.add_theme_font_size_override("font_size", clampi(int(roundf(18.0 * sc)), 14, 28))
	u_hdr.add_theme_color_override("font_color", Color(0.84, 1.0, 0.90))
	u_vb.add_child(u_hdr)

	for u_item: Dictionary in TechTreeCanvas.collect_tech_unlocks(r, tech_id, _human_nid):
		u_vb.add_child(_build_tech_unlock_card(u_item, false, sc))
	unlock_box_card.add_child(u_vb)
	modal_list.add_child(unlock_box_card)

	# Card 3: Cost, Prerequisites, Full Auto-Path & Downstream Techs
	var tree_lines: PackedStringArray = PackedStringArray()
	var full_path: Array[String] = []
	if not is_completed:
		full_path = _engine.get_ordered_tech_path(_human_nid, tech_id)
	var path_total_cost: int = 0
	for ptid: String in full_path:
		path_total_cost += CommandProcessor.get_scaled_cost(st, int(r.get_tech(ptid).get("cost", 20)))
	var path_turns: int = maxi(1, int(ceil(float(maxi(1, path_total_cost - (stored if is_active else 0))) / float(sci_inc))))

	if is_completed:
		tree_lines.append("• Status: Researched & Permanently Active ✓")
	else:
		tree_lines.append("• Research Cost: %d %s (~%d %s at +%d/t)" % [tcost, sci_short, turns, "Turn" if turns == 1 else "Turns", sci_inc])
		if is_active:
			tree_lines.append("• Current Progress: %d / %d %s (%d%% Complete)" % [stored, tcost, sci_short, pct])
		if is_locked and full_path.size() > 1:
			var pnames: PackedStringArray = PackedStringArray()
			for ptid: String in full_path:
				pnames.append(str(r.get_tech(ptid).get("name", ptid.capitalize())))
			tree_lines.append("• 🎯 Auto-Research Path (%d techs, %d %s, ~%dT):\n   %s" % [
				full_path.size(), path_total_cost, sci_short, path_turns, " → ".join(pnames),
			])
	if prereq_lines.is_empty():
		tree_lines.append("• Prerequisites: None")
	else:
		tree_lines.append("• Direct Prerequisites:")
		for pl: String in prereq_lines:
			tree_lines.append("   " + pl)

	var leads_to: PackedStringArray = PackedStringArray()
	for other_var: Variant in r.technologies.keys():
		var other_id: String = str(other_var)
		var odef: Dictionary = r.get_tech(other_id)
		if (odef.get("prerequisites", []) as Array).has(tech_id):
			leads_to.append(str(odef.get("name", other_id.capitalize())))
	if not leads_to.is_empty():
		tree_lines.append("• Leads To: %s" % ", ".join(leads_to))
	_add_modal_card("Cost & Tech Tree", "\n".join(tree_lines), Color(0.11, 0.14, 0.21, 0.96), Color(0.38, 0.48, 0.64, 0.90))

	# Action Row: Research / Research Path / Back / Close
	var btn_row: HFlowContainer = HFlowContainer.new()
	btn_row.add_theme_constant_override("h_separation", 8)
	btn_row.add_theme_constant_override("v_separation", 8)

	if not is_completed:
		var res_btn: Button = Button.new()
		res_btn.custom_minimum_size = Vector2(roundf(220.0 * sc), roundf(54.0 * sc))
		if is_active:
			res_btn.text = "✓ Researching (%d%%)" % pct
			res_btn.disabled = true
		elif is_locked and not full_path.is_empty():
			res_btn.text = "🎯 Research Path (%d Techs, ~%dT)" % [full_path.size(), path_turns]
			UITheme.style_primary_button(res_btn, Color(0.18, 0.72, 0.92))
			res_btn.pressed.connect(func() -> void:
				tech_path_selected.emit(tech_id)
				close_modal()
			)
		elif is_locked:
			res_btn.text = "🔒 Requires %s" % missing_prereqs[0]
			res_btn.disabled = true
		else:
			res_btn.text = "🔬 Research Now (~%dT)" % turns
			UITheme.style_primary_button(res_btn, accent)
			res_btn.pressed.connect(func() -> void:
				tech_selected.emit(tech_id)
				close_modal()
			)
		btn_row.add_child(res_btn)

	var back_btn: Button = Button.new()
	back_btn.text = "← Tech Tree"
	back_btn.custom_minimum_size = Vector2(roundf(148.0 * sc), roundf(54.0 * sc))
	back_btn.pressed.connect(return_cb)
	btn_row.add_child(back_btn)

	var close_btn: Button = Button.new()
	close_btn.text = "✕ Close"
	close_btn.custom_minimum_size = Vector2(roundf(112.0 * sc), roundf(54.0 * sc))
	close_btn.pressed.connect(close_modal)
	btn_row.add_child(close_btn)

	modal_list.add_child(btn_row)
	_configure_modal_layout(true, 740.0)
	modal_backdrop.visible = true


func open_policies_modal(filter_tab: String = "tree", branch_filter: String = "all", restore_scroll: Vector2i = Vector2i(-1, -1)) -> void:
	if _engine == null or _engine.state == null:
		return
	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var nation: Dictionary = st.nations[_human_nid] as Dictionary
	var pts: int = int(nation.get("policy_points", 0))
	var active: Array = nation.get("active_policies", []) as Array
	var available: Array[Dictionary] = _engine.get_available_policies(_human_nid)
	var avail_ids: Dictionary = {}
	for ap: Dictionary in available:
		avail_ids[str(ap["id"])] = true
	var locked_list: Array[Dictionary] = []
	for pid_var: Variant in r.policies.keys():
		var pid: String = str(pid_var)
		if not active.has(pid) and not avail_ids.has(pid):
			locked_list.append(r.get_policy(pid))
	locked_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("cost", 0)) < int(b.get("cost", 0))
	)

	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var cul_yid: String = r.get_yield_id_for_role("expansion", "culture")
	var cul_inc: int = int(_engine.get_nation_income(_human_nid).get(cul_yid, 0))
	var sc: float = _ui_scale

	_clear_modal("📜 Policy Tree — %d🎭 (+%d/t) • %d Adopted" % [pts, maxi(0, cul_inc), active.size()])

	# 0. Interactive Full-Viewport Visual Policy Tree Graph (default view — fills screen immediately!)
	if filter_tab == "tree":
		if modal_scroll != null:
			modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

		# Slim Row 1: Compact Status + Tree/List Switcher
		var top_bar_pol: HBoxContainer = HBoxContainer.new()
		top_bar_pol.add_theme_constant_override("separation", 6)
		var p_status: Label = Label.new()
		p_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p_status.clip_text = true
		p_status.add_theme_font_size_override("font_size", clampi(int(roundf(14.5 * sc)), 12, 21))
		p_status.add_theme_color_override("font_color", Color(0.86, 0.80, 1.0))
		p_status.text = "Drag to pan • ✅ Adopted • 🔓 Ready • ✕ Red = Doctrinal Fork"
		top_bar_pol.add_child(p_status)

		var btn_ptree: Button = Button.new()
		btn_ptree.text = "● 🌳 Tree"
		btn_ptree.custom_minimum_size = Vector2(roundf(94.0 * sc), roundf(36.0 * sc))
		btn_ptree.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 11, 20))
		UITheme.style_primary_button(btn_ptree, accent)
		top_bar_pol.add_child(btn_ptree)

		var btn_plist: Button = Button.new()
		btn_plist.text = "📋 List"
		btn_plist.custom_minimum_size = Vector2(roundf(82.0 * sc), roundf(36.0 * sc))
		btn_plist.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 11, 20))
		btn_plist.pressed.connect(func() -> void: open_policies_modal("all", branch_filter))
		top_bar_pol.add_child(btn_plist)
		modal_list.add_child(top_bar_pol)

		# Slim Row 2: Branch Filter Strip
		var pol_branches: Array[String] = []
		for pv_b: Variant in r.policies.values():
			var pbr: String = str((pv_b as Dictionary).get("branch", "Civic"))
			if not pbr.is_empty() and not pol_branches.has(pbr):
				pol_branches.append(pbr)
		if pol_branches.size() > 1:
			var pbr_row: HFlowContainer = HFlowContainer.new()
			pbr_row.add_theme_constant_override("h_separation", 5)
			pbr_row.add_theme_constant_override("v_separation", 4)
			var pbr_defs: Array = [["all", "🌐 All"]]
			for bname: String in ["Civic", "Commerce", "Military", "Ideology"]:
				if pol_branches.has(bname):
					pbr_defs.append([bname, "%s %s" % [PolicyTreeCanvas._branch_icon(bname), bname]])
			for b_other: String in pol_branches:
				if not (b_other in ["Civic", "Commerce", "Military", "Ideology"]):
					pbr_defs.append([b_other, "📜 " + b_other])
			for bd: Array in pbr_defs:
				var bid_f: String = str(bd[0])
				var bbtn: Button = Button.new()
				bbtn.text = ("● " if branch_filter == bid_f else "") + str(bd[1])
				bbtn.custom_minimum_size = Vector2(roundf(88.0 * sc), roundf(32.0 * sc))
				bbtn.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * sc)), 11, 19))
				if branch_filter == bid_f:
					UITheme.style_primary_button(bbtn, Color(0.72, 0.48, 0.94))
				bbtn.pressed.connect(func() -> void: open_policies_modal("tree", bid_f))
				pbr_row.add_child(bbtn)
			modal_list.add_child(pbr_row)

		var vp_sz: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280.0, 720.0)
		var chrome_h: float = roundf(192.0 * sc)
		var tree_h: float = maxf(350.0, vp_sz.y - chrome_h)

		var tree_frame: PanelContainer = PanelContainer.new()
		var tf_sb: StyleBoxFlat = StyleBoxFlat.new()
		tf_sb.bg_color = Color(0.05, 0.08, 0.13, 0.98)
		tf_sb.border_color = Color(0.32, 0.40, 0.62, 0.95)
		tf_sb.set_border_width_all(2)
		tf_sb.set_corner_radius_all(10)
		tf_sb.set_content_margin_all(4)
		tree_frame.add_theme_stylebox_override("panel", tf_sb)
		tree_frame.custom_minimum_size = Vector2(0.0, tree_h)
		tree_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tree_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL

		var tree_scroll: TouchScrollContainer = TouchScrollContainer.new()
		tree_scroll.name = "PolicyTreeScroll"
		tree_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		tree_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		tree_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tree_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tree_scroll.custom_minimum_size = Vector2(0.0, maxf(336.0, tree_h - 10.0))
		tree_scroll.size = Vector2(maxf(420.0, vp_sz.x - 110.0), maxf(336.0, tree_h - 10.0))
		_active_tree_scroll = tree_scroll

		var tree_canvas: PolicyTreeCanvas = PolicyTreeCanvas.new()
		tree_canvas.setup(_engine, _human_nid, sc, func(tapped_pid: String, _st: String) -> void:
			open_policy_detail_modal(tapped_pid, "tree", branch_filter)
		, branch_filter)
		tree_canvas.size = tree_canvas.custom_minimum_size
		tree_scroll.add_child(tree_canvas)
		tree_frame.add_child(tree_scroll)
		modal_list.add_child(tree_frame)

		if restore_scroll.x >= 0 or restore_scroll.y >= 0:
			var rx: int = maxi(0, restore_scroll.x)
			var ry: int = maxi(0, restore_scroll.y)
			tree_scroll.scroll_horizontal = rx
			tree_scroll.scroll_vertical = ry
			tree_scroll.set_deferred("scroll_horizontal", rx)
			tree_scroll.set_deferred("scroll_vertical", ry)
		else:
			var focus_off: Vector2 = tree_canvas.get_focus_scroll_pos(Vector2(maxf(420.0, vp_sz.x - 110.0), tree_h))
			tree_scroll.set_deferred("scroll_horizontal", int(focus_off.x))
			tree_scroll.set_deferred("scroll_vertical", int(focus_off.y))
		modal_backdrop.visible = true
		return

	# Filter Tabs (List Views): 🌳 Visual Tree | All | Adopted | Available | Locked
	var tab_row: HFlowContainer = HFlowContainer.new()
	tab_row.add_theme_constant_override("h_separation", 8)
	tab_row.add_theme_constant_override("v_separation", 6)
	for tab_def: Array in [
		["tree", "🌳 Visual Tree"],
		["all", "All"],
		["adopted", "✅ Adopted (%d)" % active.size()],
		["available", "🔓 Avail (%d)" % available.size()],
		["locked", "🔒 Locked (%d)" % locked_list.size()],
	]:
		var tid_tab: String = str(tab_def[0])
		var tb: Button = Button.new()
		tb.text = ("● " if filter_tab == tid_tab else "") + str(tab_def[1])
		tb.custom_minimum_size = Vector2(roundf(124.0 * sc), roundf(44.0 * sc))
		if filter_tab == tid_tab:
			UITheme.style_primary_button(tb, accent)
		tb.pressed.connect(func() -> void: open_policies_modal(tid_tab, branch_filter))
		tab_row.add_child(tb)
	modal_list.add_child(tab_row)

	# 1. Adopted Policies
	if filter_tab == "all" or filter_tab == "adopted":
		_add_modal_info("✓ ADOPTED POLICIES (%d) — Tap any policy for details" % active.size())
		if active.is_empty():
			_add_modal_info(" • No policies adopted yet. Earn Culture to unlock Empire Policies below!")
		else:
			for pid_var: Variant in active:
				var pid: String = str(pid_var)
				var pdef: Dictionary = r.get_policy(pid)
				var pname: String = str(pdef.get("name", pid.capitalize()))
				var pdesc: String = str(pdef.get("description", ""))
				var btn: Button = _add_modal_button("✓ %s  [ADOPTED] • %s\n   %s  ▶" % [pname, str(pdef.get("branch", "Civic")), pdesc], func() -> void:
					open_policy_detail_modal(pid, filter_tab)
				)
				UITheme.style_primary_button(btn, Color(0.24, 0.72, 0.44))

	# 2. Available Policies
	if filter_tab == "all" or filter_tab == "available":
		_add_modal_info("AVAILABLE POLICIES (%d) — Tap any policy to inspect & adopt" % available.size())
		if available.is_empty():
			_add_modal_info(" • No additional policies currently available.")
		else:
			for pdef: Dictionary in available:
				var pid: String = str(pdef["id"])
				var cost: int = CommandProcessor.get_scaled_cost(st, int(pdef.get("cost", 20)))
				var impact: String = _engine.preview_policy_impact(_human_nid, pid)
				var imp_str: String = ("  | Impact: " + impact) if not impact.is_empty() else ""
				var can_buy: bool = pts >= cost
				var status_s: String = "READY ★" if can_buy else "Need %d more pts" % (cost - pts)
				var excl_tag: String = " 🚫Excl" if not (pdef.get("mutually_exclusive", []) as Array).is_empty() else ""
				var btn: Button = _add_modal_button("%s [%s%s] — %d🎭 (%s)%s\n   %s  ▶" % [
					str(pdef.get("name", pid)), str(pdef.get("branch", "Civic")), excl_tag, cost, status_s, imp_str, str(pdef.get("description", "")),
				], func() -> void:
					open_policy_detail_modal(pid, filter_tab)
				)
				if can_buy:
					UITheme.style_primary_button(btn, accent)

	# 3. Future / Locked / Mutually Exclusive Policies
	if (filter_tab == "all" or filter_tab == "locked") and not locked_list.is_empty():
		_add_modal_info("LOCKED / EXCLUSIVE POLICIES (%d) — Tap to inspect" % locked_list.size())
		for pdef: Dictionary in locked_list:
			var pid: String = str(pdef["id"])
			var cost: int = CommandProcessor.get_scaled_cost(st, int(pdef.get("cost", 20)))
			var blocked_excl: String = ""
			for ev: Variant in pdef.get("mutually_exclusive", []):
				if active.has(str(ev)):
					blocked_excl = str(r.get_policy(str(ev)).get("name", str(ev)))
					break
			if not blocked_excl.is_empty():
				_add_modal_button("🚫 %s — Locked (Mutually Exclusive with %s)\n   %s  ▶" % [
					str(pdef.get("name", pid)), blocked_excl, str(pdef.get("description", "")),
				], func() -> void:
					open_policy_detail_modal(pid, filter_tab)
				)
			else:
				var pre_names: PackedStringArray = PackedStringArray()
				for pre_v: Variant in pdef.get("prerequisites", []):
					var pre_id: String = str(pre_v)
					pre_names.append(str(r.get_policy(pre_id).get("name", pre_id.capitalize())))
				_add_modal_button("🔒 %s — %d🎭 (Requires: %s)\n   %s  ▶" % [
					str(pdef.get("name", pid)), cost, ", ".join(pre_names), str(pdef.get("description", "")),
				], func() -> void:
					open_policy_detail_modal(pid, filter_tab)
				)

	modal_backdrop.visible = true


func open_policy_detail_modal(policy_id: String, return_tab: String = "tree", return_branch: String = "all") -> void:
	## Dedicated inspection dialog for Adopted, Available, Locked, and Mutually Exclusive policies.
	if _engine == null or _engine.state == null or not _engine.ruleset.policies.has(policy_id):
		return
	var saved_scroll: Vector2i = Vector2i(_active_tree_scroll.scroll_horizontal, _active_tree_scroll.scroll_vertical) if _active_tree_scroll != null else Vector2i(-1, modal_scroll.scroll_vertical if modal_scroll != null else -1)
	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var nation: Dictionary = st.nations[_human_nid] as Dictionary
	var pts: int = int(nation.get("policy_points", 0))
	var active: Array = nation.get("active_policies", []) as Array
	var pdef: Dictionary = r.get_policy(policy_id)
	var pname: String = str(pdef.get("name", policy_id.capitalize()))
	var branch_name: String = str(pdef.get("branch", "Civic"))
	var is_adopted: bool = active.has(policy_id)
	var cost: int = CommandProcessor.get_scaled_cost(st, int(pdef.get("cost", 20)))
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))

	var prereqs: Array = pdef.get("prerequisites", []) as Array
	var missing_prereqs: PackedStringArray = PackedStringArray()
	var prereq_lines: PackedStringArray = PackedStringArray()
	for pre_v: Variant in prereqs:
		var pre_id: String = str(pre_v)
		var pre_name: String = str(r.get_policy(pre_id).get("name", pre_id.capitalize()))
		if active.has(pre_id):
			prereq_lines.append("• ✓ %s (Adopted)" % pre_name)
		else:
			missing_prereqs.append(pre_name)
			prereq_lines.append("• 🔒 %s (Required first)" % pre_name)

	var excl_names: PackedStringArray = PackedStringArray()
	var blocked_by_excl: String = ""
	for ev: Variant in pdef.get("mutually_exclusive", []):
		var eid: String = str(ev)
		var ename: String = str(r.get_policy(eid).get("name", eid.capitalize()))
		excl_names.append(ename)
		if active.has(eid):
			blocked_by_excl = ename

	var is_excl_locked: bool = (not is_adopted) and (not blocked_by_excl.is_empty())
	var is_locked: bool = (not is_adopted) and (not missing_prereqs.is_empty())

	var status_badge: String = " [ADOPTED ✓]" if is_adopted else (" [EXCLUSIVE LOCK]" if is_excl_locked else (" [LOCKED]" if is_locked else (" [READY ★]" if pts >= cost else "")))
	var return_cb: Callable = func() -> void: open_policies_modal(return_tab, return_branch, saved_scroll)
	_clear_modal("%s (%s)%s" % [pname, branch_name, status_badge], return_cb)

	# Card 1: What It Is
	var desc_txt: String = str(pdef.get("description", ""))
	if desc_txt.is_empty():
		desc_txt = "Permanent empire-wide civic doctrine granting lasting strategic bonuses."
	if not excl_names.is_empty():
		desc_txt += "\n⚠ Mutually Exclusive Ideology: Choosing this permanently locks %s." % ", ".join(excl_names)
	_add_modal_card("Policy Overview • %s Branch" % branch_name, desc_txt, Color(0.10, 0.15, 0.24, 0.96), Color(0.32, 0.48, 0.70, 0.90))

	# Card 2: Effects & Live Empire Yield Impact
	var eff_lines: PackedStringArray = PackedStringArray()
	for ab_v: Variant in pdef.get("abilities", []):
		eff_lines.append("• %s" % _format_ability_readable(r, str(ab_v)))
	if not is_adopted and not is_excl_locked:
		var live_imp: String = _engine.preview_policy_impact(_human_nid, policy_id)
		if not live_imp.is_empty():
			eff_lines.append("• Immediate Live Empire Impact: %s" % live_imp)
	if eff_lines.is_empty():
		eff_lines.append("• Grants empire doctrine bonuses")
	_add_modal_card(
		"Active Bonuses" if is_adopted else "Effects & Live Empire Impact",
		"\n".join(eff_lines),
		Color(0.09, 0.20, 0.15, 0.96),
		Color(0.30, 0.76, 0.52, 0.94)
	)

	# Card 3: Cost, Prerequisites & Downstream Unlocks
	var cul_yid: String = r.get_yield_id_for_role("expansion", "culture")
	var cul_inc: int = int(_engine.get_nation_income(_human_nid).get(cul_yid, 0))
	var info_lines: PackedStringArray = PackedStringArray()
	if is_adopted:
		info_lines.append("• Status: Permanently active across your empire ✓")
	elif is_excl_locked:
		info_lines.append("• 🚫 Permanently locked because you adopted %s." % blocked_by_excl)
	else:
		var turns_txt: String = ""
		if pts < cost and cul_inc > 0:
			var t_need: int = int(ceil(float(cost - pts) / float(cul_inc)))
			turns_txt = " (~%d %s at +%d/t)" % [t_need, "Turn" if t_need == 1 else "Turns", cul_inc]
		info_lines.append("• Adoption Cost: %d🎭 Policy Points (You have %d)%s" % [cost, pts, turns_txt])
	if prereq_lines.is_empty():
		info_lines.append("• Prerequisites: None")
	else:
		info_lines.append("• Prerequisites:")
		for pl: String in prereq_lines:
			info_lines.append("   " + pl)
	if not excl_names.is_empty():
		info_lines.append("• Mutually Exclusive With: %s" % ", ".join(excl_names))

	var unlocks_next: PackedStringArray = PackedStringArray()
	for other_var: Variant in r.policies.keys():
		var other_id: String = str(other_var)
		var odef: Dictionary = r.get_policy(other_id)
		if (odef.get("prerequisites", []) as Array).has(policy_id):
			unlocks_next.append(str(odef.get("name", other_id.capitalize())))
	if not unlocks_next.is_empty():
		info_lines.append("• Unlocks Next: %s" % ", ".join(unlocks_next))
	_add_modal_card("Cost & Policy Tree", "\n".join(info_lines), Color(0.11, 0.14, 0.21, 0.96), Color(0.38, 0.48, 0.64, 0.90))

	# Bottom Actions: Adopt / Back / Close
	var btn_row: HFlowContainer = HFlowContainer.new()
	btn_row.add_theme_constant_override("h_separation", 8)
	btn_row.add_theme_constant_override("v_separation", 8)

	if not is_adopted:
		var adopt_btn: Button = Button.new()
		adopt_btn.custom_minimum_size = Vector2(210, 50)
		if is_excl_locked:
			adopt_btn.text = "🚫 Locked by %s" % blocked_by_excl
			adopt_btn.disabled = true
		elif is_locked:
			adopt_btn.text = "🔒 Requires %s" % missing_prereqs[0]
			adopt_btn.disabled = true
		elif pts < cost:
			adopt_btn.text = "Need %d More🎭" % (cost - pts)
			adopt_btn.disabled = true
		else:
			adopt_btn.text = "★ Adopt Policy (%d🎭)" % cost
			UITheme.style_primary_button(adopt_btn, accent)
			adopt_btn.pressed.connect(func() -> void:
				policy_selected.emit(policy_id)
				open_policies_modal(return_tab)
			)
		btn_row.add_child(adopt_btn)

	var back_btn: Button = Button.new()
	back_btn.text = "← Policy Tree"
	back_btn.custom_minimum_size = Vector2(150, 50)
	back_btn.pressed.connect(return_cb)
	btn_row.add_child(back_btn)

	var close_btn: Button = Button.new()
	close_btn.text = "✕ Close"
	close_btn.custom_minimum_size = Vector2(104, 50)
	close_btn.pressed.connect(close_modal)
	btn_row.add_child(close_btn)

	modal_list.add_child(btn_row)
	_configure_modal_layout(true, 740.0)
	modal_backdrop.visible = true


func open_world_hub_modal(active_tab: String = "victory") -> void:
	## Unified World & Rivals Hub with sub-menus: 🏆 Victory Race | 🤝 Diplomacy | 📰 Turn Log.
	if _engine == null or _engine.state == null:
		return
	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var my_n: Dictionary = st.nations[_human_nid] as Dictionary
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var threats: Array[Dictionary] = _engine.get_rival_victory_threats(_human_nid)
	var title_tag: String = "  ⚠ %d THREAT" % threats.size() if not threats.is_empty() else ""

	_clear_modal("🌐 World & Rivals%s" % title_tag)

	var tab_row: HFlowContainer = HFlowContainer.new()
	tab_row.add_theme_constant_override("h_separation", 8)
	tab_row.add_theme_constant_override("v_separation", 6)
	var vic_lbl: String = "🏆 Race ⚠" if not threats.is_empty() else "🏆 Victory Race"
	for tab_def: Array in [
		["victory", vic_lbl],
		["diplomacy", "🤝 Diplomacy (Trust %d)" % int(my_n.get("trust", 75))],
		["log", "📰 Turn Log"],
	]:
		var tid_tab: String = str(tab_def[0])
		var tb: Button = Button.new()
		tb.text = ("● " if active_tab == tid_tab else "") + str(tab_def[1])
		tb.custom_minimum_size = Vector2(150, 42)
		if active_tab == tid_tab:
			UITheme.style_primary_button(tb, accent)
		tb.pressed.connect(func() -> void: open_world_hub_modal(tid_tab))
		tab_row.add_child(tb)
	modal_list.add_child(tab_row)

	if active_tab == "victory":
		if not threats.is_empty():
			var alert_lines: PackedStringArray = PackedStringArray()
			for th: Dictionary in threats:
				var icon_a: String = "🔴" if str(th["alert_level"]) == "critical" else "🟠"
				alert_lines.append("%s %s — %s (%d%%): %s" % [
					icon_a, str(th["nation_name"]), str(th["victory_name"]), int(th["pct"]), str(th["detail"]),
				])
			alert_lines.append("Tip: Slow rivals by declaring war in 🤝 Diplomacy, capturing their key cities, or racing ahead!")
			_add_modal_card(
				"⚠ RIVAL VICTORY THREAT ALERT",
				"\n".join(alert_lines),
				Color(0.26, 0.08, 0.08, 0.96),
				Color(0.95, 0.30, 0.24, 0.95)
			)

		for row: Dictionary in _engine.get_victory_progress(_human_nid):
			var vcard: PanelContainer = PanelContainer.new()
			var vsb: StyleBoxFlat = StyleBoxFlat.new()
			vsb.bg_color = Color(0.09, 0.14, 0.22, 0.96)
			vsb.border_color = Color(0.28, 0.42, 0.60, 0.90)
			vsb.set_border_width_all(1)
			vsb.set_corner_radius_all(10)
			vsb.set_content_margin_all(8)
			vcard.add_theme_stylebox_override("panel", vsb)

			var vvb: VBoxContainer = VBoxContainer.new()
			vvb.add_theme_constant_override("separation", 5)

			var vhead: Label = Label.new()
			vhead.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vhead.add_theme_font_size_override("font_size", 15)
			vhead.add_theme_color_override("font_color", Color(0.98, 0.94, 0.78))
			var vdesc: String = str(row.get("description", ""))
			vhead.text = "★ %s%s" % [str(row["name"]), (" — " + vdesc) if not vdesc.is_empty() else ""]
			vvb.add_child(vhead)

			var standings: Array = row.get("standings", []) as Array
			if standings.is_empty():
				var sum_l: Label = Label.new()
				sum_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				sum_l.text = str(row.get("summary", ""))
				vvb.add_child(sum_l)
			else:
				for s_var: Variant in standings:
					var s: Dictionary = s_var as Dictionary
					var nid: String = str(s["nation_id"])
					var pct: int = int(s["pct"])
					var is_me: bool = (nid == _human_nid)
					var col_h: String = str(s.get("color", "#64748b"))
					var acc_h: String = str(s.get("accent_color", "#1e293b"))
					var semb: String = str(s.get("emblem", "?"))
					var ncol: Color = Color.from_string(col_h, accent)
					var warn_s: String = " 🔴" if (not is_me and str(s.get("alert_level", "none")) == "critical") else (" 🟠" if (not is_me and str(s.get("alert_level", "none")) == "warning") else "")
					var bar_txt: String = "%s%s: %d%% — %s%s" % [
						str(s["nation_name"]), " (YOU)" if is_me else "", pct, str(s["detail"]), warn_s,
					]
					var srow: HBoxContainer = HBoxContainer.new()
					srow.add_theme_constant_override("separation", 8)
					var v_is_unmet: bool = (not is_me) and (semb == "?" or not st.has_met(_human_nid, nid))
					var vbadge: PanelContainer = _make_civ_color_badge(col_h, acc_h, semb, roundf(28.0 * _ui_scale), nid, v_is_unmet)
					vbadge.name = "VictoryColorBadge_" + nid
					srow.add_child(vbadge)
					var sbar: ProgressBar = _make_labeled_progress_bar(pct, 100, bar_txt, ncol.darkened(0.18))
					sbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					srow.add_child(sbar)
					vvb.add_child(srow)

			vcard.add_child(vvb)
			modal_list.add_child(vcard)

	elif active_tab == "diplomacy":
		var unmet_cnt: int = 0
		for other: String in st.nation_order:
			if other == _human_nid:
				continue
			if not st.has_met(_human_nid, other):
				unmet_cnt += 1
				continue
			var on: Dictionary = st.nations[other] as Dictionary
			var col_hex: String = str(on.get("color", "#64748b"))
			var acc_hex: String = str(on.get("accent_color", "#1e293b"))
			var civ_emb: String = str(on.get("emblem", other.substr(0, 2).to_upper()))
			var civ_col: Color = Color.from_string(col_hex, Color(0.35, 0.55, 0.85))
			var status: String = st.get_relation(_human_nid, other).to_upper()
			if bool(on.get("eliminated", false)):
				status = "ELIMINATED"
			elif st.is_vassal_of(other, _human_nid):
				status = "VASSAL (25%)"
			var op: Dictionary = st.get_diplomacy_opinion(_human_nid, other)
			var score: int = int(op["score"])
			var reason_parts: PackedStringArray = PackedStringArray()
			for rr_v: Variant in op.get("reasons", []):
				var rr: Dictionary = rr_v as Dictionary
				var d: int = int(rr["delta"])
				reason_parts.append("%s (%s%d)" % [str(rr["label"]), "+" if d >= 0 else "", d])
			var reasons_txt: String = ", ".join(reason_parts) if not reason_parts.is_empty() else "Neutral history"
			var r_civ: Dictionary = _engine.ruleset.get_nation(other)
			var trait_lines: PackedStringArray = PackedStringArray()
			var r_pros: Array = r_civ.get("pros", []) as Array
			var r_cons: Array = r_civ.get("cons", []) as Array
			if not r_pros.is_empty():
				trait_lines.append("✅ " + str(r_pros[0]))
			if not r_cons.is_empty():
				trait_lines.append("⚠ " + str(r_cons[0]))
			var r_uunits: Array[Dictionary] = _engine.ruleset.get_nation_unique_units(other)
			if not r_uunits.is_empty():
				trait_lines.append("⭐ %s" % str(r_uunits[0].get("name", "")))

			# Styled Civilization Diplomacy Card with prominent Two-Tone Color Badge & Civ-Colored Border!
			var dcard: PanelContainer = PanelContainer.new()
			var dsb: StyleBoxFlat = StyleBoxFlat.new()
			dsb.bg_color = Color(0.08, 0.12, 0.20, 0.96)
			dsb.border_color = civ_col
			dsb.border_width_left = 6
			dsb.border_width_top = 2
			dsb.border_width_right = 2
			dsb.border_width_bottom = 2
			dsb.set_corner_radius_all(10)
			dsb.set_content_margin_all(int(roundf(9.0 * _ui_scale)))
			dcard.add_theme_stylebox_override("panel", dsb)

			var dvb: VBoxContainer = VBoxContainer.new()
			dvb.add_theme_constant_override("separation", 5)

			var head_row: HBoxContainer = HBoxContainer.new()
			head_row.add_theme_constant_override("separation", 10)
			var cbadge: PanelContainer = _make_civ_color_badge(col_hex, acc_hex, civ_emb, roundf(36.0 * _ui_scale), other, false)
			cbadge.name = "CivColorBadge_" + other
			head_row.add_child(cbadge)

			var name_lbl: Label = Label.new()
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			name_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(18.0 * _ui_scale)), 14, 27))
			name_lbl.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90))
			name_lbl.text = "%s (%s) — %s  •  Op %s%d  •  🔬%d  🏛%d" % [
				str(on.get("name", other)), str(on.get("leader", "")), status,
				"+" if score >= 0 else "", score,
				(on.get("unlocked_techs", []) as Array).size(),
				st.get_nation_cities(other).size(),
			]
			head_row.add_child(name_lbl)
			dvb.add_child(head_row)

			var sub_lbl: Label = Label.new()
			sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sub_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(14.5 * _ui_scale)), 12, 22))
			sub_lbl.add_theme_color_override("font_color", Color(0.78, 0.86, 0.96))
			sub_lbl.text = reasons_txt + (("\n" + "  •  ".join(trait_lines)) if not trait_lines.is_empty() else "")
			dvb.add_child(sub_lbl)

			if not bool(on.get("eliminated", false)) and not st.is_vassal_of(other, _human_nid):
				var row: HFlowContainer = HFlowContainer.new()
				row.add_theme_constant_override("h_separation", 6)
				row.add_theme_constant_override("v_separation", 6)
				var lock_notes: PackedStringArray = PackedStringArray()
				if st.are_at_war(_human_nid, other):
					var truce_b: Button = Button.new()
					truce_b.text = "🕊 Truce"
					truce_b.custom_minimum_size = Vector2(roundf(98.0 * _ui_scale), roundf(42.0 * _ui_scale))
					truce_b.pressed.connect(func() -> void:
						diplomacy_action_requested.emit("truce", other)
						open_world_hub_modal("diplomacy")
					)
					row.add_child(truce_b)

					var cap_check: Dictionary = CommandProcessor.can_demand_capitulation(st, _engine.ruleset, _human_nid, other)
					var cap_ok: bool = bool(cap_check.get("ok", false))
					var cap_b: Button = Button.new()
					cap_b.text = "👑 Vassal"
					cap_b.custom_minimum_size = Vector2(roundf(106.0 * _ui_scale), roundf(42.0 * _ui_scale))
					cap_b.disabled = not cap_ok
					cap_b.pressed.connect(func() -> void:
						diplomacy_action_requested.emit("capitulate", other)
						open_world_hub_modal("diplomacy")
					)
					row.add_child(cap_b)
					if not cap_ok:
						lock_notes.append("🔒 Vassal: %s" % str(cap_check.get("reason", "Requires stronger military.")))
				else:
					var war_b: Button = Button.new()
					war_b.text = "⚔ War"
					war_b.custom_minimum_size = Vector2(roundf(90.0 * _ui_scale), roundf(42.0 * _ui_scale))
					war_b.pressed.connect(func() -> void:
						diplomacy_action_requested.emit("war", other)
						open_world_hub_modal("diplomacy")
					)
					row.add_child(war_b)

					if not st.are_allied(_human_nid, other):
						var ally_blocked: bool = bool(on.get("is_ai", false)) and score < -15
						var ally_b: Button = Button.new()
						ally_b.text = "🤝 Ally"
						ally_b.custom_minimum_size = Vector2(roundf(94.0 * _ui_scale), roundf(42.0 * _ui_scale))
						ally_b.disabled = ally_blocked
						ally_b.pressed.connect(func() -> void:
							diplomacy_action_requested.emit("alliance", other)
							open_world_hub_modal("diplomacy")
						)
						row.add_child(ally_b)
						if ally_blocked:
							lock_notes.append("🔒 Ally needs Op ≥ -15 (%d)" % score)

					var gift_b: Button = Button.new()
					gift_b.text = "🪙 Gift 50"
					gift_b.tooltip_text = "Send 50 Gold (+15 Opinion)"
					gift_b.custom_minimum_size = Vector2(roundf(108.0 * _ui_scale), roundf(42.0 * _ui_scale))
					gift_b.disabled = int(my_n.get("treasury", 0)) < 50
					gift_b.pressed.connect(func() -> void:
						diplomacy_trade_requested.emit(other, "gift_gold", "")
						open_world_hub_modal("diplomacy")
					)
					row.add_child(gift_b)

				# Resource Trading Buttons (compact Buy/Sell)
				if not st.are_at_war(_human_nid, other):
					var trade_opts: Dictionary = _engine.get_diplomacy_trade_options(_human_nid, other)
					for bitem_v: Variant in trade_opts.get("can_buy", []):
						var bi: Dictionary = bitem_v as Dictionary
						var bid_r: String = str(bi["id"])
						var bcost: int = int(bi["cost"])
						var bb: Button = Button.new()
						bb.text = "💎 Buy %s (%d)" % [str(bi["name"]), bcost]
						bb.tooltip_text = "Import %s for %d Gold (10 Turns)" % [str(bi["name"]), bcost]
						bb.custom_minimum_size = Vector2(roundf(138.0 * _ui_scale), roundf(40.0 * _ui_scale))
						bb.disabled = int(my_n.get("treasury", 0)) < bcost
						bb.pressed.connect(func() -> void:
							diplomacy_trade_requested.emit(other, "buy_resource", bid_r)
							open_world_hub_modal("diplomacy")
						)
						row.add_child(bb)
					for sitem_v: Variant in trade_opts.get("can_sell", []):
						var si: Dictionary = sitem_v as Dictionary
						var sid_r: String = str(si["id"])
						var sprice: int = int(si["price"])
						var sb_t: Button = Button.new()
						sb_t.text = "💎 Sell %s (+%d)" % [str(si["name"]), sprice]
						sb_t.tooltip_text = "Export %s for +%d Gold & +10 Opinion (10 Turns)" % [str(si["name"]), sprice]
						sb_t.custom_minimum_size = Vector2(roundf(142.0 * _ui_scale), roundf(40.0 * _ui_scale))
						sb_t.pressed.connect(func() -> void:
							diplomacy_trade_requested.emit(other, "sell_resource", sid_r)
							open_world_hub_modal("diplomacy")
						)
						row.add_child(sb_t)

				dvb.add_child(row)
				if not lock_notes.is_empty():
					var ln_lbl: Label = Label.new()
					ln_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					ln_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * _ui_scale)), 11, 20))
					ln_lbl.add_theme_color_override("font_color", Color(0.84, 0.72, 0.56))
					ln_lbl.text = "  •  ".join(lock_notes)
					dvb.add_child(ln_lbl)

			dcard.add_child(dvb)
			modal_list.add_child(dcard)

		if unmet_cnt > 0:
			var ucard: PanelContainer = PanelContainer.new()
			ucard.name = "UndiscoveredCivsCard"
			var usb: StyleBoxFlat = StyleBoxFlat.new()
			usb.bg_color = Color(0.08, 0.11, 0.17, 0.94)
			usb.border_color = Color(0.42, 0.50, 0.62, 0.85)
			usb.border_width_left = 5
			usb.border_width_top = 1
			usb.border_width_right = 1
			usb.border_width_bottom = 1
			usb.set_corner_radius_all(10)
			usb.set_content_margin_all(int(roundf(10.0 * _ui_scale)))
			ucard.add_theme_stylebox_override("panel", usb)

			var uhb: HBoxContainer = HBoxContainer.new()
			uhb.add_theme_constant_override("separation", 10)
			var ubadge: PanelContainer = _make_civ_color_badge("#64748b", "#1e293b", "?", roundf(34.0 * _ui_scale), "", true)
			ubadge.name = "UndiscoveredCivBadge"
			uhb.add_child(ubadge)
			var ulbl: Label = Label.new()
			ulbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ulbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ulbl.add_theme_font_size_override("font_size", clampi(int(roundf(15.5 * _ui_scale)), 13, 23))
			ulbl.add_theme_color_override("font_color", Color(0.82, 0.88, 0.96))
			ulbl.text = "🗺 Undiscovered Civilizations (%d)\nExplore the map to establish First Contact. Identities, borders, and diplomacy stay hidden until discovered." % unmet_cnt
			uhb.add_child(ulbl)
			ucard.add_child(uhb)
			modal_list.add_child(ucard)

	else:
		var evs: Array[Dictionary] = st.turn_events
		var shown: int = 0
		for i: int in range(evs.size() - 1, -1, -1):
			var ev: Dictionary = evs[i]
			var ev_nid: String = str(ev.get("nation_id", ""))
			if ev_nid != _human_nid and ev_nid != "global":
				continue
			var txt: String = "[T%d] %s" % [int(ev.get("turn", 1)), str(ev.get("summary", ""))]
			var ex: int = int(ev.get("x", -1))
			var ey: int = int(ev.get("y", -1))
			if ex >= 0 and ey >= 0:
				var target_c: Vector2i = Vector2i(ex, ey)
				_add_modal_button(txt + "  → Jump", func() -> void:
					close_modal()
					jump_to_cell_requested.emit(target_c)
				)
			else:
				_add_modal_info(txt)
			shown += 1
			if shown >= 25:
				break
		if shown == 0:
			_add_modal_info("No major events logged yet.")

	_configure_modal_layout(true, 780.0)
	modal_backdrop.visible = true


func open_diplomacy_modal() -> void:
	open_world_hub_modal("diplomacy")


func open_victory_progress_modal() -> void:
	open_world_hub_modal("victory")


func open_turn_log_modal() -> void:
	open_world_hub_modal("log")


func open_empire_hub_modal(active_tab: String = "cities") -> void:
	## Unified Empire Hub with sub-menus: 🏙 Cities | ⚔ Units | 💎 Resources & Yields | 🐫 Trade Routes.
	if _engine == null or _engine.state == null:
		return
	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var nation: Dictionary = st.nations.get(_human_nid, {}) as Dictionary
	var my_cities: Array[Dictionary] = st.get_nation_cities(_human_nid)
	var my_units: Array[Dictionary] = st.get_nation_units(_human_nid)
	var summary: Dictionary = _engine.get_nation_resources_summary(_human_nid)
	var trade_sum: Dictionary = _engine.get_nation_trade_summary(_human_nid)
	var tr_active: Array = trade_sum.get("active_routes", []) as Array
	var tr_cap: int = int(trade_sum.get("cap", 1))
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))

	_clear_modal("🏛 %s — Empire Hub" % str(nation.get("name", _human_nid)))

	var tab_row: HFlowContainer = HFlowContainer.new()
	tab_row.add_theme_constant_override("h_separation", 8)
	tab_row.add_theme_constant_override("v_separation", 6)
	for tab_def: Array in [
		["cities", "🏙 Cities (%d)" % my_cities.size()],
		["units", "⚔ Units (%d)" % my_units.size()],
		["resources", "💎 Resources (%d)" % int(summary.get("total_owned", 0))],
		["trade", "🐫 Trade (%d/%d)" % [tr_active.size(), tr_cap]],
	]:
		var tid_tab: String = str(tab_def[0])
		var tb: Button = Button.new()
		tb.text = ("● " if active_tab == tid_tab else "") + str(tab_def[1])
		tb.custom_minimum_size = Vector2(138, 42)
		if active_tab == tid_tab:
			UITheme.style_primary_button(tb, accent)
		tb.pressed.connect(func() -> void: open_empire_hub_modal(tid_tab))
		tab_row.add_child(tb)
	modal_list.add_child(tab_row)

	var civ_def: Dictionary = r.get_nation(_human_nid)
	var civ_lines: PackedStringArray = PackedStringArray()
	var c_pros: Array = civ_def.get("pros", []) as Array
	var c_cons: Array = civ_def.get("cons", []) as Array
	if not c_pros.is_empty():
		var cp_s: PackedStringArray = PackedStringArray()
		for pv: Variant in c_pros:
			cp_s.append(str(pv))
		civ_lines.append("✅ Pros: " + " • ".join(cp_s))
	if not c_cons.is_empty():
		var cc_s: PackedStringArray = PackedStringArray()
		for cv: Variant in c_cons:
			cc_s.append(str(cv))
		civ_lines.append("⚠ Cons: " + " • ".join(cc_s))
	for uu: Dictionary in r.get_nation_unique_units(_human_nid):
		var rep_id: String = str(uu.get("replaces_unit", ""))
		var rep_s: String = (" (replaces %s)" % str(r.get_unit(rep_id).get("name", rep_id))) if not rep_id.is_empty() else ""
		civ_lines.append("⭐ Unique Unit: %s%s — %s" % [str(uu.get("name", "")), rep_s, str(uu.get("unique_note", ""))])
	if not civ_lines.is_empty():
		_add_modal_card("👑 %s (%s)" % [str(civ_def.get("name", _human_nid)), str(civ_def.get("leader", ""))], "\n".join(civ_lines), Color(0.11, 0.14, 0.22, 0.96), Color(0.95, 0.76, 0.12, 0.85))

	if active_tab == "cities":
		if my_cities.is_empty():
			_add_modal_info("No cities founded yet. Select your Settler and tap 🏛 Found!")
		else:
			my_cities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var a_idle: int = 1 if (not bool(a.get("is_puppet", false)) and (a.get("current_production", {}) as Dictionary).is_empty()) else 0
				var b_idle: int = 1 if (not bool(b.get("is_puppet", false)) and (b.get("current_production", {}) as Dictionary).is_empty()) else 0
				if a_idle != b_idle:
					return a_idle > b_idle
				return int(a.get("population", 1)) > int(b.get("population", 1))
			)
			for city: Dictionary in my_cities:
				var cid: String = str(city["id"])
				var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
				var cy: Dictionary = CommandProcessor.compute_city_yields(st, r, city)
				var cur_p: Dictionary = city.get("current_production", {}) as Dictionary
				var is_puppet: bool = bool(city.get("is_puppet", false))
				var is_besieged: bool = CommandProcessor.is_city_besieged(st, r, city)
				var badge: String = " [P]" if is_puppet else (" [⚔]" if is_besieged else "")
				var build_s: String = "⚠ IDLE"
				if not cur_p.is_empty():
					var pinfo: Dictionary = _get_production_progress_info(st, r, city, cy)
					build_s = "%s" % str(pinfo["name"]) if bool(pinfo["is_project"]) else "%s %d%% (~%dT)" % [str(pinfo["name"]), int(pinfo["pct"]), int(pinfo["turns_left"])]

				var row: HBoxContainer = HBoxContainer.new()
				row.add_theme_constant_override("separation", 6)

				var jump_btn: Button = Button.new()
				jump_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				jump_btn.custom_minimum_size = Vector2(0, 54)
				jump_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				jump_btn.text = "🏛 %s%s • 👥%d • 🏛%d\n   🔨 %s  |  %s" % [
					str(city["name"]), badge, int(city["population"]), (city.get("buildings", []) as Array).size(),
					build_s, _format_yield_icons(r, cy),
				]
				if not is_puppet and cur_p.is_empty():
					UITheme.style_primary_button(jump_btn, accent)
				jump_btn.pressed.connect(func() -> void:
					close_modal()
					jump_to_cell_requested.emit(cpos)
				)
				row.add_child(jump_btn)

				var view_btn: Button = Button.new()
				view_btn.text = "🏙"
				view_btn.custom_minimum_size = Vector2(52, 54)
				view_btn.pressed.connect(func() -> void:
					close_modal()
					focus_city_grandeur_requested.emit(cid)
				)
				row.add_child(view_btn)

				var mng_btn: Button = Button.new()
				mng_btn.text = "⚙"
				mng_btn.custom_minimum_size = Vector2(52, 54)
				mng_btn.pressed.connect(func() -> void: open_city_production_modal(cid))
				row.add_child(mng_btn)
				modal_list.add_child(row)

	elif active_tab == "units":
		if my_units.is_empty():
			_add_modal_info("No active units in your empire.")
		else:
			my_units.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var a_prom: int = 1 if not _engine.get_available_promotions(a).is_empty() else 0
				var b_prom: int = 1 if not _engine.get_available_promotions(b).is_empty() else 0
				if a_prom != b_prom:
					return a_prom > b_prom
				var a_ready: int = 1 if (float(a.get("moves_left", 0.0)) > 0.001 and not bool(a.get("acted_this_turn", false))) else 0
				var b_ready: int = 1 if (float(b.get("moves_left", 0.0)) > 0.001 and not bool(b.get("acted_this_turn", false))) else 0
				if a_ready != b_ready:
					return a_ready > b_ready
				return int(a.get("hp", 0)) > int(b.get("hp", 0))
			)
			for u: Dictionary in my_units:
				var uid: String = str(u["id"])
				var utype: String = str(u["type_id"])
				var udef: Dictionary = r.get_unit(utype)
				var can_prom: bool = not _engine.get_available_promotions(u).is_empty()
				var ready: bool = float(u.get("moves_left", 0.0)) > 0.001 and not bool(u.get("acted_this_turn", false))
				var st_tag: String = " [★]" if can_prom else (" [▶]" if ready else " [✓]")
				var ch: int = int(u.get("charges", -1))
				var ch_s: String = " • %d Chg" % ch if ch > 0 else ""
				var lvl_u: int = int(u.get("level", 1))
				var promo_s: String = _format_unit_promotions_compact(r, u)
				var lvl_s: String = " L%d" % lvl_u if (lvl_u > 1 or not promo_s.is_empty()) else ""
				var eff_s: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, u, "strength")))
				var eff_r: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, u, "ranged_strength")))
				var pwr_s: String = " • STR %d" % eff_s if eff_s > 0 else ""
				if eff_r > 0:
					pwr_s += "/RNG %d" % eff_r
				var promo_line: String = ("\n   " + promo_s) if not promo_s.is_empty() else ""
				var u_thumb: TextureRect = _make_unit_thumb_rect(utype, 42.0 * _ui_scale)
				var u_ic_pre: String = "" if u_thumb != null else (_unit_icon(udef) + " ")
				var urow: HBoxContainer = HBoxContainer.new()
				urow.add_theme_constant_override("separation", 8)
				if u_thumb != null:
					urow.add_child(u_thumb)
				var btn: Button = Button.new()
				btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				btn.custom_minimum_size = Vector2(0, roundf(50.0 * _ui_scale))
				btn.text = "%s%s%s%s — (%d,%d)\n   HP %d/%d%s • %.1f/%.1f MP • %s%s%s" % [
					u_ic_pre, str(udef.get("name", utype)), lvl_s, st_tag,
					int(u["x"]), int(u["y"]),
					int(u["hp"]), int(u["max_hp"]), pwr_s,
					float(u["moves_left"]), float(u["max_moves"]),
					str(u.get("stance", "balanced")).capitalize(), ch_s, promo_line,
				]
				btn.pressed.connect(func() -> void:
					close_modal()
					jump_to_unit_requested.emit(uid)
				)
				if can_prom:
					UITheme.style_primary_button(btn, accent)
				urow.add_child(btn)
				modal_list.add_child(urow)

	elif active_tab == "trade":
		var acc_res: Dictionary = trade_sum.get("accessible", {}) as Dictionary
		var strat_l: Array = acc_res.get("strategic", []) as Array
		var lux_l: Array = acc_res.get("luxury", []) as Array
		var imp_l: Array = acc_res.get("imported", []) as Array
		var strat_names: PackedStringArray = PackedStringArray()
		for sr: Variant in strat_l:
			strat_names.append(str(r.get_resource(str(sr)).get("name", str(sr))))
		var lux_names: PackedStringArray = PackedStringArray()
		for lr: Variant in lux_l:
			lux_names.append(str(r.get_resource(str(lr)).get("name", str(lr))))
		var supply_lines: PackedStringArray = PackedStringArray([
			"• Trade Route Capacity: %d / %d Active (expand via Currency, Compass, Banking, Mercantile Charter, Republic)" % [tr_active.size(), tr_cap],
			"• Strategic Supply (+15%% Combat & -20%% Train Cost): %s" % (", ".join(strat_names) if not strat_names.is_empty() else "None yet — improve Iron/Horses or import in 🤝 Diplomacy"),
			"• Luxury Empire Bonus (+2🪙 & +2🎭 each): %s (%d unique = +%d🪙 +%d🎭/t)" % [
				", ".join(lux_names) if not lux_names.is_empty() else "None yet",
				lux_l.size(), lux_l.size() * 2, lux_l.size() * 2,
			],
		])
		if not imp_l.is_empty():
			supply_lines.append("• Active Diplomatic Imports: %s" % ", ".join(PackedStringArray(imp_l)))
		_add_modal_card("🐫 Trade Network & Strategic Supply", "\n".join(supply_lines), Color(0.09, 0.16, 0.24, 0.96), Color(0.92, 0.74, 0.24, 0.92))

		_add_modal_info("ACTIVE TRADE ROUTES (%d / %d)" % [tr_active.size(), tr_cap])
		if tr_active.is_empty():
			_add_modal_info(" • No active trade routes yet. Pick any destination below!")
		else:
			for rv: Variant in tr_active:
				var rt: Dictionary = rv as Dictionary
				var rid_route: String = str(rt["id"])
				var kind_s: String = "🌍 Intl" if str(rt["kind"]) == "international" else "🏠 Domestic"
				var y_s: String = _format_yield_icons(r, rt.get("sender_yields", {}) as Dictionary)
				var row_r: HBoxContainer = HBoxContainer.new()
				row_r.add_theme_constant_override("separation", 6)
				var info_l: Label = Label.new()
				info_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				info_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				info_l.text = "%s: %s → %s (%s)\n   Yields: %s" % [kind_s, str(rt["from_name"]), str(rt["to_name"]), str(rt["to_nation_name"]), y_s]
				row_r.add_child(info_l)
				var cancel_b: Button = Button.new()
				cancel_b.text = "✕ Cancel"
				cancel_b.custom_minimum_size = Vector2(96, 44)
				cancel_b.pressed.connect(func() -> void:
					cancel_trade_route_requested.emit(rid_route)
					open_empire_hub_modal("trade")
				)
				row_r.add_child(cancel_b)
				modal_list.add_child(row_r)

		var cands: Array = trade_sum.get("candidates", []) as Array
		if tr_active.size() >= tr_cap:
			_add_modal_info("🔒 Capacity full (%d/%d). Cancel an active route or unlock more capacity." % [tr_active.size(), tr_cap])
		elif cands.is_empty():
			_add_modal_info(" • Found a 2nd city (Domestic 🌾⚒) or meet a peaceful rival city (International 🪙🔬) to open routes!")
		else:
			_add_modal_info("ESTABLISH NEW TRADE ROUTE (%d slot(s) free)" % (tr_cap - tr_active.size()))
			var shown_c: int = 0
			for cv: Variant in cands:
				var c: Dictionary = cv as Dictionary
				var fcid: String = str(c["from_city_id"])
				var tcid: String = str(c["to_city_id"])
				var kind_lbl: String = "🌍 Intl" if str(c["kind"]) == "international" else "🏠 Domestic"
				var y_s2: String = _format_yield_icons(r, c.get("sender_yields", {}) as Dictionary)
				var b_est: Button = _add_modal_button("🐫 %s: %s → %s (%s)\n   Grants %s  •  Tap to Start" % [
					kind_lbl, str(c["from_name"]), str(c["to_name"]), str(c["to_nation_name"]), y_s2,
				], func() -> void:
					establish_trade_route_requested.emit(fcid, tcid)
					open_empire_hub_modal("trade")
				)
				if str(c["kind"]) == "international":
					UITheme.style_primary_button(b_est, accent)
				shown_c += 1
				if shown_c >= 12:
					break

		var deals: Array = trade_sum.get("active_deals", []) as Array
		if not deals.is_empty():
			_add_modal_info("💎 ACTIVE DIPLOMATIC RESOURCE DEALS (%d)" % deals.size())
			for dv: Variant in deals:
				var dl: Dictionary = dv as Dictionary
				var rname_d: String = str(r.get_resource(str(dl["resource_id"])).get("name", str(dl["resource_id"])))
				var dir_s: String = "Importing" if str(dl["to_nation_id"]) == _human_nid else "Exporting"
				var partner_id: String = str(dl["from_nation_id"]) if dir_s == "Importing" else str(dl["to_nation_id"])
				var partner_name: String = str((st.nations.get(partner_id, {}) as Dictionary).get("name", partner_id))
				_add_modal_info(" • %s %s (%s) — %d Turns remaining" % [dir_s, rname_d, partner_name, int(dl.get("turns_left", 0))])

	else:
		var income: Dictionary = _engine.get_nation_income(_human_nid)
		var stockpiles: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
		var curr_yid: String = r.get_yield_id_for_role("currency", "gold")
		var exp_yid: String = r.get_yield_id_for_role("expansion", "culture")

		var y_lines: PackedStringArray = PackedStringArray()
		for yid: String in r.get_yield_ids():
			var ydef: Dictionary = r.get_yield(yid)
			var yname: String = str(ydef.get("name", yid.capitalize()))
			var delta: int = int(income.get(yid, 0))
			var sign_s: String = "+" if delta >= 0 else ""
			var extra: String = ""
			if yid == curr_yid:
				extra = "  |  Treasury: %d (Upkeep -%d/t)" % [int(nation.get("treasury", 0)), int(summary.get("unit_upkeep", 0))]
			elif yid == exp_yid:
				extra = "  |  Policy Pts: %d" % int(nation.get("policy_points", 0))
			elif int(stockpiles.get(yid, 0)) > 0:
				extra = "  |  Stockpile: %d" % int(stockpiles.get(yid, 0))
			y_lines.append("• %s %s: %s%d/t%s" % [_yield_icon(r, yid), yname, sign_s, delta, extra])
		_add_modal_card("Empire Yields Per Turn", "\n".join(y_lines), Color(0.09, 0.15, 0.23, 0.96), Color(0.30, 0.48, 0.68, 0.90))

		if int(nation.get("deficit_turns", 0)) > 0:
			_add_modal_info("⚠ TREASURY DEFICIT ACTIVE: -10% unit combat strength until income turns positive!")

		_add_modal_info("💎 CONTROLLED RESOURCES (%d improved / %d owned)" % [int(summary["total_improved"]), int(summary["total_owned"])])
		var res_list: Array = summary.get("resources", []) as Array
		if res_list.is_empty():
			_add_modal_info(" • No map resources inside your borders yet. Found cities or Buy Tiles near resources!")
		else:
			for rv: Variant in res_list:
				var entry: Dictionary = rv as Dictionary
				var rcat_s: String = str(r.get_resource(str(entry["id"])).get("category", "bonus")).capitalize()
				var y_txt: String = _describe_yield_dict(r, entry.get("yields", {}) as Dictionary)
				var owned: int = int(entry["owned"])
				var imp: int = int(entry["improved"])
				var status_s: String = "Improved ✓" if imp >= owned else "%d Unimproved ★" % (owned - imp)
				var unimp_cells: Array = entry.get("unimproved_cells", []) as Array
				var all_cells: Array = entry.get("cells", []) as Array
				var jump_cell: Vector2i = (unimp_cells[0] as Vector2i) if not unimp_cells.is_empty() else (all_cells[0] as Vector2i)
				_add_modal_button("💎 %s [%s] — %d (%s)\n   %s  → Jump" % [str(entry["name"]), rcat_s, owned, status_s, y_txt], func() -> void:
					close_modal()
					jump_to_cell_requested.emit(jump_cell)
				)

		var goods_totals: Dictionary = summary.get("goods", {}) as Dictionary
		if not goods_totals.is_empty() or not r.goods.is_empty():
			_add_modal_info("⚖ TRADE GOODS STOCKPILES")
			if goods_totals.is_empty():
				_add_modal_info(" • No trade goods stockpiled yet.")
			else:
				for gid_var: Variant in goods_totals.keys():
					var gid: String = str(gid_var)
					var gdef: Dictionary = r.get_good(gid)
					_add_modal_info(" • %s: %d stored" % [str(gdef.get("name", gid.capitalize())), int(goods_totals[gid])])

	_configure_modal_layout(true, 800.0)
	modal_backdrop.visible = true


func open_empire_roster_modal(filter_tab: String = "cities") -> void:
	open_empire_hub_modal(filter_tab)


func open_resources_modal() -> void:
	open_empire_hub_modal("resources")


func open_system_menu_modal() -> void:
	## Clean System & Campaign Sub-Menu behind ☰ (Tech/Policy Trees, Save/Load, Tutorial, Settings, Recap, Main Menu).
	_clear_modal("☰ Menu")
	var accent: Color = _engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)) if _engine != null else Color(0.95, 0.76, 0.12)
	var m_px: int = clampi(int(roundf(28.0 * _ui_scale)), 22, 42)
	var btn_h: float = roundf(54.0 * _ui_scale)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)

	var b_tt: Button = Button.new()
	IconLibrary.apply_button_icon(b_tt, _icons.get_icon("btn_tech"), m_px, "Tech Tree", "🌳 Tech Tree", "Open full-screen Visual Technology Tree")
	b_tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_tt.custom_minimum_size = Vector2(0, btn_h)
	b_tt.pressed.connect(func() -> void: open_tech_modal("tree"))
	grid.add_child(b_tt)

	var b_pt: Button = Button.new()
	IconLibrary.apply_button_icon(b_pt, _icons.get_icon("btn_policies"), m_px, "Policy Tree", "📜 Policy Tree", "Open full-screen Visual Policy Tree")
	b_pt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_pt.custom_minimum_size = Vector2(0, btn_h)
	b_pt.pressed.connect(func() -> void: open_policies_modal("tree"))
	grid.add_child(b_pt)

	var save_b: Button = Button.new()
	IconLibrary.apply_button_icon(save_b, _icons.get_icon("btn_save"), m_px, "Save / Load", "💾 Save / Load", "4 Manual Save Slots & 3-Turn Rolling Autosaves")
	save_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_b.custom_minimum_size = Vector2(0, btn_h)
	UITheme.style_primary_button(save_b, accent)
	save_b.pressed.connect(func() -> void: open_save_load_modal())
	grid.add_child(save_b)

	var tut_b: Button = Button.new()
	IconLibrary.apply_button_icon(tut_b, _icons.get_icon("btn_tutorial"), m_px, "Tutorial", "📖 Tutorial", "Icons, stats, zoom tiers, trees, trade & victory rules")
	tut_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tut_b.custom_minimum_size = Vector2(0, btn_h)
	tut_b.pressed.connect(func() -> void: open_tutorial_modal("basics", true))
	grid.add_child(tut_b)

	var set_b: Button = Button.new()
	IconLibrary.apply_button_icon(set_b, _icons.get_icon("btn_menu"), m_px, "Settings", "⚙ Settings", "UI Scale, Sound, 2-Tap Move, Undo & AI Turn Speed")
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
		close_modal()
		guided_tutorial_requested.emit()
	)
	grid.add_child(guide_b)

	var main_b: Button = Button.new()
	main_b.text = "🏠 Main Menu"
	main_b.tooltip_text = "Auto-save match and return to title screen"
	main_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_b.custom_minimum_size = Vector2(0, btn_h)
	main_b.pressed.connect(func() -> void:
		close_modal()
		menu_requested.emit()
	)
	grid.add_child(main_b)

	modal_list.add_child(grid)
	_configure_modal_layout(true, 620.0)
	modal_backdrop.visible = true


func open_save_load_modal() -> void:
	## In-match Save & Load Manager supporting 4 Manual Save Slots + 3-Turn Rolling Autosaves.
	_clear_modal("💾 Save / Load", func() -> void: open_system_menu_modal())
	var accent: Color = _engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)) if _engine != null else Color(0.95, 0.76, 0.12)
	var q_btn: Button = _add_modal_button("⚡ Quick Autosave", func() -> void:
		save_requested.emit()
		open_save_load_modal()
	)
	q_btn.tooltip_text = "Save current turn immediately to latest rolling autosave"
	UITheme.style_primary_button(q_btn, accent)

	var app_state: Node = get_node_or_null("/root/AppState")
	var entries: Array = app_state.call("list_save_entries") if app_state != null else []

	_add_modal_info("📁 MANUAL SAVE SLOTS (1–4)")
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
			save_slot_requested.emit(sid, slot_title)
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
				delete_save_requested.emit(spath)
				open_save_load_modal()
			)
			row.add_child(del_s)
		modal_list.add_child(row)

	_add_modal_info("🕒 3-TURN ROLLING AUTOSAVE HISTORY")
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
		var ab: Button = _add_modal_button("🕒 %s • %s (T%d, %d Cities)%s" % [
			str(e["title"]), str(e.get("nation_name", "Empire")), int(e.get("turn", 1)),
			int(e.get("city_count", 0)), a_tag,
		], func() -> void:
			_request_load_with_mod_check(spath)
		)
		ab.tooltip_text = "Saved %s — Tap to restore" % str(e.get("saved_at", ""))
	if auto_found == 0:
		_add_modal_info(" • Rolling autosaves are recorded automatically at the end of each turn.")

	_add_modal_button("← Back", func() -> void: open_system_menu_modal())
	_configure_modal_layout(true, 700.0)
	modal_backdrop.visible = true


func _request_load_with_mod_check(spath: String) -> void:
	var app_state: Node = get_node_or_null("/root/AppState")
	if app_state == null:
		close_modal()
		load_save_requested.emit(spath)
		return
	var compat: Dictionary = app_state.call("check_save_mod_compatibility", spath) as Dictionary
	var missing: Array = compat.get("missing_mods", []) as Array
	if bool(compat.get("matches", true)) and missing.is_empty():
		close_modal()
		load_save_requested.emit(spath)
		return
	open_save_mod_mismatch_modal(spath, compat)


func open_save_mod_mismatch_modal(spath: String, compat: Dictionary) -> void:
	_clear_modal("⚠ Mod Profile Mismatch", func() -> void: open_save_load_modal())
	var accent: Color = _engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)) if _engine != null else Color(0.95, 0.76, 0.12)
	var saved_ids: Array = compat.get("saved_mod_ids", []) as Array
	var cur_ids: Array = compat.get("current_mod_ids", []) as Array
	var missing: Array = compat.get("missing_mods", []) as Array
	if not missing.is_empty():
		_add_modal_card(
			"Missing Mod(s)",
			"Required: %s\nSaved Profile: %s\nActive Profile: %s" % [", ".join(missing), ", ".join(saved_ids), ", ".join(cur_ids)],
			Color(0.24, 0.08, 0.08, 0.96),
			Color(0.92, 0.34, 0.28, 0.96)
		)
	else:
		_add_modal_card(
			"Different Mod Profile",
			"Saved Profile: %s\nActive Profile: %s\nSwitch mods automatically in 1 tap so all sprites, techs, and rules match?" % [", ".join(saved_ids), ", ".join(cur_ids)],
			Color(0.22, 0.16, 0.06, 0.96),
			Color(0.96, 0.74, 0.22, 0.96)
		)
		var sw_b: Button = _add_modal_button("✓ Switch Mods & Load", func() -> void:
			var app_state: Node = get_node_or_null("/root/AppState")
			if app_state != null:
				var sw_ids: Array[String] = []
				for mv: Variant in saved_ids:
					sw_ids.append(str(mv))
				app_state.call("apply_saved_mod_profile", sw_ids)
			close_modal()
			load_save_requested.emit(spath)
		)
		sw_b.name = "HudSwitchModsAndLoadBtn"
		UITheme.style_primary_button(sw_b, accent)
	_add_modal_button("Load With Current Mods Anyway", func() -> void:
		close_modal()
		load_save_requested.emit(spath)
	)
	_add_modal_button("← Back", func() -> void: open_save_load_modal())
	_configure_modal_layout(true, 620.0)
	modal_backdrop.visible = true


func open_tutorial_modal(chapter_id: String = "basics", from_system_menu: bool = false) -> void:
	var back_cb: Callable = (func() -> void: open_system_menu_modal()) if from_system_menu else Callable()
	_clear_modal("📖 Tutorial & Icon Guide", back_cb)
	var r: Ruleset = _engine.ruleset if _engine != null else null
	TutorialCodex.populate_modal(
		modal_list,
		r,
		chapter_id,
		_ui_scale,
		func(next_ch: String) -> void: open_tutorial_modal(next_ch, from_system_menu),
		func() -> void: close_or_step_back_modal()
	)
	_configure_modal_layout(false, 860.0)
	modal_backdrop.visible = true


func _get_user_setting(key: String, default_val: Variant = false) -> Variant:
	var app_state: Node = get_node_or_null("/root/AppState")
	if app_state != null:
		return app_state.call("get_setting", key, default_val)
	return default_val


func _set_user_setting(key: String, value: Variant) -> void:
	var app_state: Node = get_node_or_null("/root/AppState")
	if app_state != null:
		app_state.call("set_setting", key, value)


func open_settings_modal() -> void:
	## Persisted touch, UI Scale, AI Turn Speed & gameplay quick settings accessible inside ☰ Game Menu.
	_clear_modal("⚙ Settings", func() -> void: open_system_menu_modal())
	var accent: Color = _engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)) if _engine != null else Color(0.95, 0.76, 0.12)

	# Global UI Scale selector (85% | 100% | 115% | 130%)
	var cur_scale: float = clampf(float(_get_user_setting("ui_scale", 1.0)), 0.85, 1.40)
	_add_modal_info("🔎 UI Scale: %d%%" % int(roundf(cur_scale * 100.0)))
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
		sb.custom_minimum_size = Vector2(roundf(98.0 * _ui_scale), roundf(44.0 * _ui_scale))
		if absf(cur_scale - sval) < 0.04:
			UITheme.style_primary_button(sb, accent)
		sb.pressed.connect(func() -> void:
			_set_user_setting("ui_scale", sval)
			apply_ui_scale(sval)
			setting_changed.emit("ui_scale", sval)
			open_settings_modal()
		)
		scale_row.add_child(sb)
	modal_list.add_child(scale_row)

	# HUD & Menu Primary Color customizer (recolors woven bookcloth while keeping Patinated Verdigris Bronze trim!)
	var cur_col_preset: String = str(_get_user_setting("hud_color_preset", "lapis"))
	var cur_custom_hex: String = str(_get_user_setting("hud_custom_color", "#1d3f73"))
	var r_ref: Ruleset = _engine.ruleset if _engine != null else null
	_add_modal_info("🎨 HUD Primary Color (Bookcloth & Verdigris Bronze)")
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
		cb.custom_minimum_size = Vector2(roundf(132.0 * _ui_scale), roundf(42.0 * _ui_scale))
		cb.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * _ui_scale)), 12, 22))
		var preview_col: Color = Color.from_string(phex, get_hud_primary_color()) if not phex.is_empty() else get_hud_primary_color()
		if is_sel_c:
			UITheme.style_primary_button(cb, accent)
		else:
			cb.add_theme_stylebox_override("normal", UITheme.make_button_stylebox(r_ref, preview_col, "normal", accent, _ui_scale))
		cb.pressed.connect(func() -> void:
			_set_user_setting("hud_color_preset", pid)
			apply_hud_theme()
			setting_changed.emit("hud_color_preset", pid)
			open_settings_modal()
		)
		col_row.add_child(cb)
	modal_list.add_child(col_row)

	var hex_row: HBoxContainer = HBoxContainer.new()
	hex_row.add_theme_constant_override("separation", 8)
	var hex_edit: LineEdit = LineEdit.new()
	hex_edit.name = "CustomHudColorInput"
	hex_edit.placeholder_text = "Custom Hex (e.g. #2a4b6c)"
	hex_edit.text = cur_custom_hex
	hex_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hex_edit.custom_minimum_size = Vector2(roundf(160.0 * _ui_scale), roundf(42.0 * _ui_scale))
	hex_row.add_child(hex_edit)
	var hex_apply: Button = Button.new()
	hex_apply.name = "ApplyCustomHudColorButton"
	hex_apply.text = "✓ Apply Hex"
	hex_apply.tooltip_text = "Apply custom #RRGGBB primary color to HUD & Menus"
	hex_apply.custom_minimum_size = Vector2(roundf(124.0 * _ui_scale), roundf(42.0 * _ui_scale))
	if cur_col_preset == "custom":
		UITheme.style_primary_button(hex_apply, accent)
	hex_apply.pressed.connect(func() -> void:
		var raw_hx: String = hex_edit.text.strip_edges()
		if not raw_hx.begins_with("#"):
			raw_hx = "#" + raw_hx
		if Color.html_is_valid(raw_hx):
			_set_user_setting("hud_custom_color", raw_hx)
			_set_user_setting("hud_color_preset", "custom")
			apply_hud_theme()
			setting_changed.emit("hud_custom_color", raw_hx)
			open_settings_modal()
		else:
			show_toast("Enter a valid hex color like #1d3f73")
	)
	hex_row.add_child(hex_apply)
	modal_list.add_child(hex_row)

	# AI Turn Speed selector (1x Normal | 2x Fast | Instant)
	var cur_ai_spd: String = _get_ai_turn_speed()
	_add_modal_info("⏩ AI Turn Speed")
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
		spb.custom_minimum_size = Vector2(roundf(126.0 * _ui_scale), roundf(44.0 * _ui_scale))
		if cur_ai_spd == sid:
			UITheme.style_primary_button(spb, accent)
		spb.pressed.connect(func() -> void:
			_set_user_setting("ai_turn_speed", sid)
			_refresh_ai_speed_pill()
			setting_changed.emit("ai_turn_speed", sid)
			open_settings_modal()
		)
		spd_row.add_child(spb)
	modal_list.add_child(spd_row)

	var cur_grid: String = str(_get_user_setting("map_grid_mode", "subtle"))
	_add_modal_info("🗺 Map Hex Grid")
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
		gb.custom_minimum_size = Vector2(roundf(114.0 * _ui_scale), roundf(44.0 * _ui_scale))
		if cur_grid == gid:
			UITheme.style_primary_button(gb, accent)
		gb.pressed.connect(func() -> void:
			_set_user_setting("map_grid_mode", gid)
			setting_changed.emit("map_grid_mode", gid)
			open_settings_modal()
		)
		grid_row.add_child(gb)
	modal_list.add_child(grid_row)

	_add_modal_info("🔊 Audio Mixer (Master • Orchestral Music • City Founded Bell)")
	for a_row_def: Array in [
		["master_volume", "🔊 Master", 0.85, "Overall audio loudness"],
		["music_volume", "🎵 Music", 0.65, "Grand Imperial Orchestra music (Main Menu & Eras)"],
		["sfx_volume", "🏰 City Bell", 0.85, "Bronze settlement bell & war drum when founding a city"],
	]:
		var akey: String = str(a_row_def[0])
		var albl_txt: String = str(a_row_def[1])
		var adef: float = float(a_row_def[2])
		var atip: String = str(a_row_def[3])
		var cur_v: float = clampf(float(_get_user_setting(akey, adef)), 0.0, 1.0)
		if akey == "sfx_volume" and not bool(_get_user_setting("sfx_enabled", true)):
			cur_v = 0.0
		var arow: HBoxContainer = HBoxContainer.new()
		arow.add_theme_constant_override("separation", 8)
		var albl: Label = Label.new()
		albl.text = albl_txt
		albl.custom_minimum_size = Vector2(roundf(128.0 * _ui_scale), 0)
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
		slider.custom_minimum_size = Vector2(roundf(180.0 * _ui_scale), roundf(34.0 * _ui_scale))
		slider.tooltip_text = atip
		arow.add_child(slider)
		var pct_lbl: Label = Label.new()
		pct_lbl.text = "%d%%" % int(roundf(cur_v * 100.0))
		pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pct_lbl.custom_minimum_size = Vector2(roundf(54.0 * _ui_scale), 0)
		pct_lbl.add_theme_color_override("font_color", accent if cur_v > 0.001 else Color(0.58, 0.64, 0.74))
		arow.add_child(pct_lbl)
		slider.value_changed.connect(func(v: float) -> void:
			var nv: float = clampf(v / 100.0, 0.0, 1.0)
			pct_lbl.text = "%d%%" % int(roundf(v))
			pct_lbl.add_theme_color_override("font_color", accent if nv > 0.001 else Color(0.58, 0.64, 0.74))
			_set_user_setting(akey, nv)
			setting_changed.emit(akey, nv)
		)
		slider.drag_ended.connect(func(val_changed: bool) -> void:
			if val_changed and akey == "sfx_volume":
				var ad_p: Node = get_node_or_null("/root/AudioDirector")
				if ad_p != null:
					ad_p.call("play_sfx", "found")
		)
		modal_list.add_child(arow)

	var haptics_on: bool = bool(_get_user_setting("haptics_enabled", true))
	var hap_btn: Button = _add_modal_button(
		"📳 Haptics: %s" % ("ON" if haptics_on else "OFF"),
		func() -> void:
			var nxt: bool = not bool(_get_user_setting("haptics_enabled", true))
			_set_user_setting("haptics_enabled", nxt)
			setting_changed.emit("haptics_enabled", nxt)
			open_settings_modal()
	)
	hap_btn.name = "HapticsToggleBtn"
	hap_btn.tooltip_text = "Tactile vibration feedback for taps, moves, combat impacts & empire milestones"
	if haptics_on:
		UITheme.style_primary_button(hap_btn, accent)

	var red_mot: bool = bool(_get_user_setting("reduce_motion", false))
	var mot_btn: Button = _add_modal_button(
		"✨ Reduce Motion: %s" % ("ON" if red_mot else "OFF"),
		func() -> void:
			var nxt: bool = not bool(_get_user_setting("reduce_motion", false))
			_set_user_setting("reduce_motion", nxt)
			setting_changed.emit("reduce_motion", nxt)
			open_settings_modal()
	)
	mot_btn.name = "ReduceMotionToggleBtn"
	mot_btn.tooltip_text = "Freeze ocean shimmer, campfire sparks & trade caravan animations for battery saving or motion comfort"
	if red_mot:
		UITheme.style_primary_button(mot_btn, accent)

	var two_tap: bool = bool(_get_user_setting("two_tap_move", true))
	var tap_btn: Button = _add_modal_button(
		"👆 2-Tap Move: %s" % ("ON" if two_tap else "OFF"),
		func() -> void:
			var nxt: bool = not bool(_get_user_setting("two_tap_move", true))
			_set_user_setting("two_tap_move", nxt)
			setting_changed.emit("two_tap_move", nxt)
			open_settings_modal()
	)
	tap_btn.tooltip_text = "Tap once to preview path, tap again to move" if two_tap else "Units move immediately on first tap"
	if two_tap:
		UITheme.style_primary_button(tap_btn, accent)

	var strict_u: bool = bool(_get_user_setting("strict_undo", false))
	var undo_btn: Button = _add_modal_button(
		"↶ Strict Undo: %s" % ("ON" if strict_u else "OFF"),
		func() -> void:
			var nxt: bool = not bool(_get_user_setting("strict_undo", false))
			_set_user_setting("strict_undo", nxt)
			setting_changed.emit("strict_undo", nxt)
			open_settings_modal()
	)
	undo_btn.tooltip_text = "Lock undo after combat or fog reveal" if strict_u else "Allow undo freely within current turn"
	if strict_u:
		UITheme.style_primary_button(undo_btn, Color(0.88, 0.36, 0.24))

	_add_modal_button("← Back", func() -> void: open_system_menu_modal())
	_configure_modal_layout(false, 760.0)
	modal_backdrop.visible = true


func open_resume_recap_modal(from_system_menu: bool = false) -> void:
	if _engine == null or _engine.state == null:
		return
	var recap: Dictionary = _engine.get_resume_recap(_human_nid)
	if recap.is_empty():
		return
	var back_cb: Callable = (func() -> void: open_system_menu_modal()) if from_system_menu else Callable()
	_clear_modal("📖 Previously On... Turn %d (%s)" % [int(recap["turn"]), str(recap["nation_name"])], back_cb)
	_add_modal_info("Empire: %d Cities • %d Units • Army Stack Cap: %d" % [
		int(recap["city_count"]), int(recap["unit_count"]), int(recap["army_cap"]),
	])
	_add_modal_info("Research: %s" % str(recap["research"]))
	var wars: Array = recap.get("wars", []) as Array
	var allies: Array = recap.get("allies", []) as Array
	var vassals: Array = recap.get("vassals", []) as Array
	_add_modal_info("Active Wars: %s" % (", ".join(PackedStringArray(wars)) if not wars.is_empty() else "At Peace"))
	if not allies.is_empty():
		_add_modal_info("Loyal Allies: %s" % ", ".join(PackedStringArray(allies)))
	if not vassals.is_empty():
		_add_modal_info("Tributary Vassals: %s" % ", ".join(PackedStringArray(vassals)))
	var rec: Array = recap.get("recent_events", []) as Array
	if not rec.is_empty():
		_add_modal_info("Recent Events:")
		for ev_v: Variant in rec:
			var ev: Dictionary = ev_v as Dictionary
			_add_modal_info(" • [T%d] %s" % [int(ev.get("turn", 1)), str(ev.get("summary", ""))])
	var go_btn: Button = _add_modal_button("▶ Resume Campaign", func() -> void: close_modal())
	UITheme.style_primary_button(go_btn, _engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)))
	_configure_modal_layout(true, 680.0)
	modal_backdrop.visible = true


func open_promotion_modal(unit_id: String) -> void:
	if _engine == null or _engine.state == null or not _engine.state.units.has(unit_id):
		return
	var r: Ruleset = _engine.ruleset
	var unit: Dictionary = _engine.state.units[unit_id] as Dictionary
	var utype: String = str(unit["type_id"])
	var udef: Dictionary = r.get_unit(utype)
	var uname: String = str(udef.get("name", utype))
	var lvl: int = int(unit.get("level", 1))
	var avail_promos: Array[Dictionary] = _engine.get_available_promotions(unit)
	if avail_promos.is_empty():
		_clear_modal("★ %s — Veteran Status (L%d)" % [uname, lvl])
	else:
		_clear_modal("★ Promote %s (L%d → L%d • +25 HP)" % [uname, lvl, lvl + 1])

	var active_compact: String = _format_unit_promotions_compact(r, unit)
	var promo_summary: String = ("Active (persists on upgrade): %s" % active_compact) if not active_compact.is_empty() else "Choose a Veteran Promotion (+25 HP heal; persists across upgrades)."
	var u_thumb: TextureRect = _make_unit_thumb_rect(utype, 48.0 * _ui_scale)
	if u_thumb != null or not active_compact.is_empty():
		_add_modal_card(
			"%s • Level %d Veteran" % [uname, lvl],
			promo_summary,
			Color(0.09, 0.17, 0.18, 0.96),
			Color(0.95, 0.78, 0.22, 0.92),
			u_thumb
		)

	if avail_promos.is_empty():
		var is_civ_u: bool = str(udef.get("role", "combat")) == "civilian" or (int(udef.get("strength", 0)) <= 0 and int(udef.get("ranged_strength", 0)) <= 0)
		var xp_now: int = int(unit.get("xp", 0))
		var xp_need: int = CommandProcessor.get_xp_for_next_level(r, lvl)
		var empty_msg: String
		if is_civ_u:
			empty_msg = "Civilian units do not receive combat promotions."
		elif xp_now < xp_need:
			empty_msg = "Needs %d XP for Level %d (currently %d XP)." % [xp_need, lvl + 1, xp_now]
		else:
			empty_msg = "This veteran has already unlocked all eligible promotions for its unit class!"
		_add_modal_card("No New Promotions Available", empty_msg, Color(0.11, 0.15, 0.22, 0.96), Color(0.42, 0.56, 0.74, 0.90))
		_add_modal_button("✕ Close", func() -> void: close_modal())
		_configure_modal_layout(true, 620.0)
		modal_backdrop.visible = true
		return

	var vp_now: Vector2 = get_viewport().get_visible_rect().size if (is_inside_tree() and get_viewport() != null) else Vector2(1280.0, 720.0)
	if vp_now.x <= 100.0:
		vp_now.x = 1280.0
	var promo_safe_w: float = maxf(320.0, vp_now.x - float(_safe_insets.get("left", 0.0)) - float(_safe_insets.get("right", 0.0)) - 44.0)
	var pgrid: GridContainer = GridContainer.new()
	pgrid.name = "PromotionGrid"
	pgrid.columns = 2 if (avail_promos.size() >= 2 and promo_safe_w >= roundf(440.0 * _ui_scale)) else 1
	pgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pgrid.add_theme_constant_override("h_separation", 8)
	pgrid.add_theme_constant_override("v_separation", 6)

	var btn_min_w: float = roundf(180.0 * _ui_scale) if pgrid.columns >= 2 else 0.0
	for pdef: Dictionary in avail_promos:
		var pid: String = str(pdef["id"])
		var stat_s: String = _format_promotion_stat_short(r, pdef)
		var stat_tag: String = (" [%s]" % stat_s) if not stat_s.is_empty() else ""
		var pbtn: Button = Button.new()
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pbtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pbtn.custom_minimum_size = Vector2(btn_min_w, roundf(58.0 * _ui_scale))
		pbtn.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * _ui_scale)), 12, 22))
		pbtn.text = "★ %s%s\n%s" % [str(pdef.get("name", pid)), stat_tag, str(pdef.get("description", ""))]
		pbtn.pressed.connect(func() -> void:
			promotion_selected.emit(unit_id, pid)
			close_modal()
		)
		pgrid.add_child(pbtn)
	modal_list.add_child(pgrid)
	_configure_modal_layout(true, 760.0)
	modal_backdrop.visible = true


func open_city_production_modal(city_id: String, filter_tab: String = "all", restore_scroll_y: int = -1) -> void:
	## Streamlined Manage City modal:
	## - Top Row 1: City Navigation, Quick Icon Actions (🏙 View, 🗺+ Tile, 🎯 Fire, ⚖ Mkt) + Icon Focus Strip (⚖🌾⚒🪙🔬🎭)
	## - Top Row 2: 2-Column Side-by-Side Status Deck (Left: Active Production + Queue | Right: Growth & Border Bars + Icon Yields)
	## - Below: Filter Tabs + Clean Multi-Column GridContainers (3-col Built/Projects, 2-col Buildings/Units cards)
	if _engine == null or _engine.state == null or not _engine.state.cities.has(city_id):
		return
	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var city: Dictionary = st.cities[city_id] as Dictionary
	var nation: Dictionary = st.nations[_human_nid] as Dictionary
	var unlocked: Array = nation.get("unlocked_techs", []) as Array
	var built: Array = city.get("buildings", []) as Array
	var prod_yid: String = r.get_yield_id_for_role("production", "production")
	var prod_icon: String = _yield_icon(r, prod_yid)
	var cy: Dictionary = CommandProcessor.compute_city_yields(st, r, city)
	var cstats: Dictionary = CommandProcessor.get_city_combat_stats(st, r, city)
	var prod_per_turn: int = maxi(1, int(cy.get(prod_yid, 1)))
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))

	_clear_modal("🏛 %s  •  👥%d  •  🛡%d" % [str(city["name"]), int(city["population"]), int(cstats["defense"])])

	# === TOP ROW 1: Quick City Actions (Left) + Icon Citizen Focus Strip (Right) ===
	var row1: HFlowContainer = HFlowContainer.new()
	row1.add_theme_constant_override("h_separation", 6)
	row1.add_theme_constant_override("v_separation", 5)

	var my_cities: Array[Dictionary] = st.get_nation_cities(_human_nid)
	if my_cities.size() > 1:
		var idx: int = 0
		for i: int in range(my_cities.size()):
			if str(my_cities[i]["id"]) == city_id:
				idx = i
				break
		var prev_cid: String = str(my_cities[(idx - 1 + my_cities.size()) % my_cities.size()]["id"])
		var next_cid: String = str(my_cities[(idx + 1) % my_cities.size()]["id"])
		var pb: Button = Button.new()
		pb.text = "◀"
		pb.custom_minimum_size = Vector2(44, 40)
		pb.pressed.connect(func() -> void: open_city_production_modal(prev_cid, filter_tab))
		var nb: Button = Button.new()
		nb.text = "▶"
		nb.custom_minimum_size = Vector2(44, 40)
		nb.pressed.connect(func() -> void: open_city_production_modal(next_cid, filter_tab))
		row1.add_child(pb)
		row1.add_child(nb)

	var grandeur_b: Button = Button.new()
	grandeur_b.text = "🏙 View"
	grandeur_b.custom_minimum_size = Vector2(86, 40)
	grandeur_b.pressed.connect(func() -> void:
		close_modal()
		focus_city_grandeur_requested.emit(city_id)
	)
	row1.add_child(grandeur_b)

	var buy_tile_b: Button = Button.new()
	buy_tile_b.text = "🗺+ Tile"
	buy_tile_b.custom_minimum_size = Vector2(88, 40)
	buy_tile_b.pressed.connect(func() -> void:
		close_modal()
		city_buy_tile_mode_requested.emit(city_id)
	)
	row1.add_child(buy_tile_b)

	if int(cstats["ranged_strength"]) > 0 and not bool(city.get("attacked_this_turn", false)):
		var bomb_b: Button = Button.new()
		bomb_b.text = "🎯 Fire"
		bomb_b.custom_minimum_size = Vector2(82, 40)
		bomb_b.pressed.connect(func() -> void:
			close_modal()
			city_bombard_mode_requested.emit(city_id)
		)
		row1.add_child(bomb_b)

	if r.is_mechanic_enabled("home_market", CommandProcessor.collect_nation_abilities(st, r, _human_nid)):
		var mkt_b: Button = Button.new()
		mkt_b.text = "⚖ Mkt"
		mkt_b.custom_minimum_size = Vector2(78, 40)
		mkt_b.pressed.connect(func() -> void: open_market_modal(city_id))
		row1.add_child(mkt_b)

	# City Status & Puppet/Annex Toggle
	if bool(city.get("is_puppet", false)):
		modal_list.add_child(row1)
		_add_modal_info("Autonomous PUPPET (zero micro, contributes 75% Gold/Sci).")
		_add_modal_button("🏛 Annex Settlement (Direct Control)", func() -> void:
			city_capture_decision_selected.emit(city_id, "annex")
			open_city_production_modal(city_id, filter_tab)
		)
		modal_backdrop.visible = true
		return

	var focus_sep: Label = Label.new()
	focus_sep.text = "  |"
	focus_sep.add_theme_color_override("font_color", Color(0.45, 0.55, 0.68))
	row1.add_child(focus_sep)

	var curr_focus: String = str(city.get("focus", "balanced"))
	for f: String in ["balanced", "food", "production", "gold", "science", "culture"]:
		var fb: Button = Button.new()
		fb.text = _focus_icon(f)
		fb.custom_minimum_size = Vector2(44, 40)
		if curr_focus == f:
			UITheme.style_primary_button(fb, accent)
		fb.pressed.connect(func() -> void:
			city_focus_selected.emit(city_id, f)
			open_city_production_modal(city_id, filter_tab)
		)
		row1.add_child(fb)

	modal_list.add_child(row1)

	# === TOP ROW 2: 2-Column Side-by-Side Status Deck ===
	var cur_p: Dictionary = city.get("current_production", {}) as Dictionary
	var q: Array = city.get("production_queue", []) as Array
	var cur_type: String = str(cur_p.get("item_type", ""))
	var cur_id: String = str(cur_p.get("item_id", ""))
	var pinfo: Dictionary = _get_production_progress_info(st, r, city, cy)

	var row2: HBoxContainer = HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)

	# Left Column: Active Production + Inline Queue Chips
	var prod_card: PanelContainer = PanelContainer.new()
	prod_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var prod_sb: StyleBoxFlat = StyleBoxFlat.new()
	prod_sb.bg_color = Color(0.10, 0.16, 0.26, 0.96) if not cur_p.is_empty() else Color(0.16, 0.12, 0.10, 0.96)
	prod_sb.border_color = accent if not cur_p.is_empty() else Color(0.85, 0.55, 0.22, 0.92)
	prod_sb.set_border_width_all(2)
	prod_sb.set_corner_radius_all(10)
	prod_sb.set_content_margin_all(8)
	prod_card.add_theme_stylebox_override("panel", prod_sb)

	var pc_vbox: VBoxContainer = VBoxContainer.new()
	pc_vbox.add_theme_constant_override("separation", 5)

	var pc_head: HBoxContainer = HBoxContainer.new()
	pc_head.add_theme_constant_override("separation", 6)
	var pc_title: Label = Label.new()
	pc_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pc_title.add_theme_font_size_override("font_size", 14)
	pc_title.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82))
	if cur_p.is_empty():
		pc_title.text = "⚠ Idle — Pick Build Below"
	elif bool(pinfo["is_project"]):
		pc_title.text = "⚙ %s" % str(pinfo["name"])
	else:
		pc_title.text = "🔨 %s (%d%%)" % [str(pinfo["name"]), int(pinfo["pct"])]
	pc_head.add_child(pc_title)

	if not cur_p.is_empty():
		var insp_cur: Button = Button.new()
		insp_cur.text = "🔍"
		insp_cur.custom_minimum_size = Vector2(40, 32)
		insp_cur.pressed.connect(func() -> void: open_city_item_detail_modal(city_id, cur_type, cur_id, filter_tab, false))
		pc_head.add_child(insp_cur)
	pc_vbox.add_child(pc_head)

	if not cur_p.is_empty() and not bool(pinfo["is_project"]):
		pc_vbox.add_child(_make_labeled_progress_bar(
			int(pinfo["stored"]),
			int(pinfo["cost"]),
			"%d/%d %s (%d%%) • ~%dT" % [int(pinfo["stored"]), int(pinfo["cost"]), prod_icon, int(pinfo["pct"]), int(pinfo["turns_left"])],
			accent.darkened(0.12)
		))
	elif not cur_p.is_empty() and bool(pinfo["is_project"]):
		var proj_lbl: Label = Label.new()
		proj_lbl.add_theme_font_size_override("font_size", 12)
		proj_lbl.add_theme_color_override("font_color", Color(0.80, 0.90, 1.0))
		proj_lbl.text = "Converting 60%% %s (+%d/t)" % [prod_icon, maxi(1, int(round(float(prod_per_turn) * 0.6)))]
		pc_vbox.add_child(proj_lbl)

	if not q.is_empty():
		var qflow: HFlowContainer = HFlowContainer.new()
		qflow.add_theme_constant_override("h_separation", 4)
		qflow.add_theme_constant_override("v_separation", 4)
		for qi: int in range(q.size()):
			var qitem: Dictionary = q[qi] as Dictionary
			var qchip: Button = Button.new()
			qchip.text = "%d.%s ✕" % [qi + 1, _format_prod_item_name(r, qitem).substr(0, 10)]
			qchip.custom_minimum_size = Vector2(0, 28)
			qchip.add_theme_font_size_override("font_size", 12)
			var idx_cap: int = qi
			qchip.pressed.connect(func() -> void:
				city_queue_removed.emit(city_id, idx_cap)
				open_city_production_modal(city_id, filter_tab)
			)
			qflow.add_child(qchip)
		pc_vbox.add_child(qflow)

	prod_card.add_child(pc_vbox)
	row2.add_child(prod_card)

	# Right Column: Population Growth + Culture Borders + Icon Yields
	var growth_yid: String = r.get_yield_id_for_role("growth", "food")
	var growth_icon: String = _yield_icon(r, growth_yid)
	var exp_yid: String = r.get_yield_id_for_role("expansion", "culture")
	var exp_icon: String = _yield_icon(r, exp_yid)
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
		growth_txt = "%s %d→%d (%d%%) +%d/t ~%dT%s" % [growth_icon, pop, pop + 1, food_pct, net_food, g_turns, " 💧" if has_fw else ""]
	elif net_food == 0:
		growth_txt = "%s Pop %d Stagnant (%d%%)" % [growth_icon, pop, food_pct]
	else:
		growth_txt = "⚠ %s %d/t" % [growth_icon, net_food]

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
		border_txt = "%s Max Borders ✓" % exp_icon
	elif cul_per_turn > 0:
		var b_turns: int = maxi(1, int(ceil(float(maxi(1, border_need - cul_stored)) / float(cul_per_turn))))
		border_txt = "%s Border (%d%%) +%d/t ~%dT" % [exp_icon, border_pct, cul_per_turn, b_turns]
	else:
		border_txt = "%s Border (%d%%)" % [exp_icon, border_pct]

	var gt_card: PanelContainer = PanelContainer.new()
	gt_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gt_sb: StyleBoxFlat = StyleBoxFlat.new()
	gt_sb.bg_color = Color(0.08, 0.14, 0.21, 0.96)
	gt_sb.border_color = Color(0.26, 0.44, 0.56, 0.90)
	gt_sb.set_border_width_all(1)
	gt_sb.set_corner_radius_all(10)
	gt_sb.set_content_margin_all(8)
	gt_card.add_theme_stylebox_override("panel", gt_sb)
	var gt_vbox: VBoxContainer = VBoxContainer.new()
	gt_vbox.add_theme_constant_override("separation", 5)
	gt_vbox.add_child(_make_labeled_progress_bar(
		food_stored,
		food_need,
		growth_txt,
		Color(0.20, 0.66, 0.36) if net_food >= 0 else Color(0.82, 0.26, 0.22)
	))
	gt_vbox.add_child(_make_labeled_progress_bar(
		border_need if not has_unclaimed else cul_stored,
		border_need,
		border_txt,
		Color(0.54, 0.34, 0.80)
	))
	var y_lbl: Label = Label.new()
	y_lbl.add_theme_font_size_override("font_size", 13)
	y_lbl.add_theme_color_override("font_color", Color(0.80, 0.90, 0.98))
	y_lbl.text = _format_yield_icons(r, cy)
	gt_vbox.add_child(y_lbl)
	var aw_cnt: int = int(city.get("auto_worked_count", 0))
	var scale_pct_v: int = int(r.config.get("improvement_pop_scale_pct", 25))
	var pop_bonus_pct: int = maxi(0, (pop - 1) * scale_pct_v)
	var inf_r: int = CommandProcessor.get_city_influence_radius(r, city)
	var min_to_pop: int = int(r.config.get("takeover_min_pop", 5))
	var takeover_tag: String = " • 👑 Takeover Active" if (bool(r.config.get("enable_improvement_takeover", true)) and pop >= min_to_pop and not bool(city.get("is_puppet", false))) else (" • Takeover @👥%d" % min_to_pop if bool(r.config.get("enable_improvement_takeover", true)) else "")
	var imp_lbl: Label = Label.new()
	imp_lbl.add_theme_font_size_override("font_size", 12)
	imp_lbl.add_theme_color_override("font_color", Color(0.98, 0.88, 0.45) if pop >= min_to_pop else Color(0.72, 0.88, 0.78))
	imp_lbl.text = "⚙ %d Auto-Worked Imp (+%d%% Pop) • Reach R%d%s" % [aw_cnt, pop_bonus_pct, inf_r, takeover_tag]
	gt_vbox.add_child(imp_lbl)
	gt_card.add_child(gt_vbox)
	row2.add_child(gt_card)

	modal_list.add_child(row2)

	# === FILTER TABS ===
	var has_any_wonders: bool = false
	for bid_chk: Variant in r.buildings.keys():
		if bool(r.get_building(str(bid_chk)).get("is_wonder", false)):
			has_any_wonders = true
			break
	var tab_row: HFlowContainer = HFlowContainer.new()
	tab_row.add_theme_constant_override("h_separation", 6)
	tab_row.add_theme_constant_override("v_separation", 5)
	var tab_defs: Array = [
		["all", "All"],
		["built", "🏛 Built (%d)" % built.size()],
		["buildings", "🏗 Build"],
	]
	if has_any_wonders:
		tab_defs.append(["wonders", "🌟 Wonders"])
	tab_defs.append(["units", "⚔ Units"])
	tab_defs.append(["projects", "⚙ Proj"])
	for tab_def: Array in tab_defs:
		var tid_tab: String = str(tab_def[0])
		var tb: Button = Button.new()
		tb.text = ("● " if filter_tab == tid_tab else "") + str(tab_def[1])
		tb.custom_minimum_size = Vector2(96, 38)
		if filter_tab == tid_tab:
			UITheme.style_primary_button(tb, accent)
		tb.pressed.connect(func() -> void: open_city_production_modal(city_id, tid_tab))
		tab_row.add_child(tb)
	modal_list.add_child(tab_row)

	# === 3-COLUMN GRID: BUILT STRUCTURES ===
	if filter_tab == "all" or filter_tab == "built":
		_add_modal_info("🏛 BUILT (%d) — Tap to inspect" % built.size())
		if built.is_empty():
			_add_modal_info(" • None built yet.")
		else:
			var bgrid: GridContainer = GridContainer.new()
			bgrid.columns = 3
			bgrid.add_theme_constant_override("h_separation", 6)
			bgrid.add_theme_constant_override("v_separation", 6)
			for bid_var: Variant in built:
				var bid: String = str(bid_var)
				var bdef: Dictionary = r.get_building(bid)
				var bbtn: Button = Button.new()
				bbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				bbtn.custom_minimum_size = Vector2(0, 52)
				bbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				var btex: Texture2D = _structure_sprites.get_building_texture(bid)
				var w_pre: String = "🌟" if bool(bdef.get("is_wonder", false)) else "✓"
				if btex != null:
					bbtn.icon = btex
					bbtn.expand_icon = true
					bbtn.add_theme_constant_override("icon_max_width", int(roundf(34.0 * _ui_scale)))
					bbtn.text = "%s %s\n%s" % [
						w_pre,
						str(bdef.get("name", bid)),
						_describe_building_effects_short(r, bdef),
					]
				else:
					bbtn.text = "%s %s %s\n   %s" % [
						w_pre,
						_building_icon(r, bid, bdef),
						str(bdef.get("name", bid)),
						_describe_building_effects_short(r, bdef),
					]
				if bool(bdef.get("is_wonder", false)):
					UITheme.style_primary_button(bbtn, Color(0.85, 0.64, 0.14))
				bbtn.pressed.connect(func() -> void:
					open_city_item_detail_modal(city_id, "building", bid, filter_tab, true)
				)
				bgrid.add_child(bbtn)
			modal_list.add_child(bgrid)

	# === 2-COLUMN GRID: AVAILABLE BUILDINGS ===
	if filter_tab == "all" or filter_tab == "buildings":
		_add_modal_info("🏗 BUILDINGS — Tap card to inspect & build")
		var abgrid: GridContainer = GridContainer.new()
		abgrid.columns = 2
		abgrid.add_theme_constant_override("h_separation", 8)
		abgrid.add_theme_constant_override("v_separation", 8)
		var avail_b: int = 0
		for bid_var: Variant in r.buildings.keys():
			var bid: String = str(bid_var)
			if not r.is_building_available_to_nation(bid, _human_nid):
				continue
			var bdef: Dictionary = r.get_building(bid)
			if not bool(bdef.get("buildable", true)) or built.has(bid) or bool(bdef.get("is_wonder", false)):
				continue
			var req: String = str(bdef.get("required_tech", ""))
			if not req.is_empty() and not unlocked.has(req):
				continue
			if bool(bdef.get("requires_coastal", false)) and not CommandProcessor._is_city_coastal(st, r, city):
				continue
			var pcost: int = CommandProcessor.get_item_production_cost(st, r, _human_nid, "building", bid)
			var is_cur_item: bool = (cur_type == "building" and cur_id == bid)
			var rem_cost: int = maxi(1, pcost - int(city.get("production_stored", 0))) if is_cur_item else pcost
			var turns: int = maxi(1, int(ceil(float(rem_cost) / float(prod_per_turn))))
			var rcost: int = CommandProcessor.get_rush_buy_cost(st, r, city, "building", bid)
			var active_tag: String = " [%d%%]" % int(pinfo["pct"]) if is_cur_item else ""
			var b_ic_prefix: String = "" if _structure_sprites.has_building_sprite(bid) else (_building_icon(r, bid, bdef) + " ")
			var head_s: String = "%s%s • ~%dT%s" % [b_ic_prefix, str(bdef.get("name", bid)), turns, active_tag]
			var sub_s: String = "%s • %d%s • -%d🪙" % [_describe_building_effects_short(r, bdef), pcost, prod_icon, int(bdef.get("maintenance", 0))]
			abgrid.add_child(_make_production_grid_card(city_id, "building", bid, head_s, sub_s, rcost, int(nation["treasury"]) >= rcost, filter_tab, is_cur_item, false))
			avail_b += 1
		if avail_b > 0:
			modal_list.add_child(abgrid)
		else:
			abgrid.free()
			_add_modal_info(" • All unlocked buildings are built!")

	# === 2-COLUMN GRID: WORLD WONDERS (1-Per-World Landmarks) ===
	if has_any_wonders and (filter_tab == "all" or filter_tab == "wonders"):
		_add_modal_info("🌟 WORLD WONDERS (Unique 1-Per-World • 50% Gold Refund If Beaten)")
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
				var w_met: bool = st.has_met(_human_nid, w_nid)
				var w_nname: String = st.get_display_nation_name(_human_nid, w_nid)
				var w_cname: String = str(winfo.get("city_name", "")) if w_met else "Faraway Land"
				built_world_lines.append("🏆 %s — %s (%s, T%d)" % [
					str(bdef.get("name", bid)), w_nname, w_cname, int(winfo.get("turn", 1)),
				])
				continue
			var req: String = str(bdef.get("required_tech", ""))
			if not req.is_empty() and not unlocked.has(req):
				continue
			var pcost: int = CommandProcessor.get_item_production_cost(st, r, _human_nid, "building", bid)
			var is_cur_item: bool = (cur_type == "building" and cur_id == bid)
			var rem_cost: int = maxi(1, pcost - int(city.get("production_stored", 0))) if is_cur_item else pcost
			var turns: int = maxi(1, int(ceil(float(rem_cost) / float(prod_per_turn))))
			var builders: Array[Dictionary] = CommandProcessor.get_wonder_builders(st, bid)
			var rival_racing: bool = false
			var own_other_city: String = ""
			for bc: Dictionary in builders:
				if str(bc["id"]) == city_id:
					continue
				if str(bc["nation_id"]) == _human_nid:
					own_other_city = str(bc["name"])
				else:
					rival_racing = true
			var race_tag: String = " ⚠RIVAL!" if rival_racing else (" [%s]" % own_other_city if not own_other_city.is_empty() else "")
			var active_tag: String = " [%d%%]" % int(pinfo["pct"]) if is_cur_item else ""
			var head_s: String = "🌟 %s • ~%dT%s%s" % [str(bdef.get("name", bid)), turns, active_tag, race_tag]
			var sub_s: String = "%s • %d%s" % [_describe_building_effects_short(r, bdef), pcost, prod_icon]
			wgrid.add_child(_make_production_grid_card(city_id, "building", bid, head_s, sub_s, 0, false, filter_tab, is_cur_item, true))
			avail_w += 1
		if avail_w > 0:
			modal_list.add_child(wgrid)
		else:
			wgrid.free()
			if built_world_lines.is_empty():
				_add_modal_info(" • Unlock Writing, Masonry, Bronze Working, Engineering, or Astronomy to race for World Wonders.")
		if not built_world_lines.is_empty():
			_add_modal_info("   " + "  •  ".join(built_world_lines))

	# === 2-COLUMN GRID: UNITS ===
	if filter_tab == "all" or filter_tab == "units":
		_add_modal_info("⚔ UNITS — Tap card to inspect & train (⭐ = Civilization Unique)")
		var ugrid: GridContainer = GridContainer.new()
		ugrid.columns = 2
		ugrid.add_theme_constant_override("h_separation", 8)
		ugrid.add_theme_constant_override("v_separation", 8)
		for uid_var: Variant in r.units.keys():
			var uid: String = str(uid_var)
			if not r.is_unit_available_to_nation(uid, _human_nid):
				continue
			var udef: Dictionary = r.get_unit(uid)
			var req: String = str(udef.get("required_tech", ""))
			if not req.is_empty() and not unlocked.has(req):
				continue
			if str(udef.get("domain", "land")) == "naval" and not CommandProcessor._is_city_coastal(st, r, city):
				continue
			var pcost: int = CommandProcessor.get_item_production_cost(st, r, _human_nid, "unit", uid)
			var is_cur_item: bool = (cur_type == "unit" and cur_id == uid)
			var is_u_unique: bool = r.is_unit_unique(uid)
			var rem_cost: int = maxi(1, pcost - int(city.get("production_stored", 0))) if is_cur_item else pcost
			var turns: int = maxi(1, int(ceil(float(rem_cost) / float(prod_per_turn))))
			var rcost: int = CommandProcessor.get_rush_buy_cost(st, r, city, "unit", uid)
			var active_tag: String = " [%d%%]" % int(pinfo["pct"]) if is_cur_item else ""
			var u_ic_prefix: String = "" if _unit_sprites.has_unit_sprite(uid) else (_unit_icon(udef) + " ")
			var head_s: String = "%s%s%s • ~%dT%s" % ["⭐ " if is_u_unique else "", u_ic_prefix, str(udef.get("name", uid)), turns, active_tag]
			var sub_s: String = "STR %d • %d MP • %d%s%s" % [
				maxi(int(udef.get("strength", 0)), int(udef.get("ranged_strength", 0))),
				int(udef.get("moves", 2)), pcost, prod_icon,
				" • UNIQUE" if is_u_unique else "",
			]
			ugrid.add_child(_make_production_grid_card(city_id, "unit", uid, head_s, sub_s, rcost, int(nation["treasury"]) >= rcost, filter_tab, is_cur_item, is_u_unique))
		modal_list.add_child(ugrid)

	# === 3-COLUMN GRID: REPEATABLE PROJECTS ===
	if filter_tab == "all" or filter_tab == "projects":
		_add_modal_info("⚙ REPEATABLE PROJECTS (60% Prod Conversion)")
		var pgrid: GridContainer = GridContainer.new()
		pgrid.columns = 3
		pgrid.add_theme_constant_override("h_separation", 8)
		pgrid.add_theme_constant_override("v_separation", 6)
		for proj: Array in [
			["project_gold", "🪙 Gold Grant"],
			["project_science", "🔬 Research Grant"],
			["project_culture", "🎭 Cultural Fest"],
		]:
			var pid: String = str(proj[0])
			var is_cur_proj: bool = (cur_type == "project" and cur_id == pid)
			var pbtn: Button = Button.new()
			pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pbtn.custom_minimum_size = Vector2(0, 48)
			pbtn.text = str(proj[1]) + (" [ON]" if is_cur_proj else "")
			if is_cur_proj:
				UITheme.style_primary_button(pbtn, accent)
			pbtn.pressed.connect(func() -> void:
				open_city_item_detail_modal(city_id, "project", pid, filter_tab, false)
			)
			pgrid.add_child(pbtn)
		modal_list.add_child(pgrid)

	_configure_modal_layout(false, 940.0)
	if restore_scroll_y >= 0 and modal_scroll != null:
		modal_scroll.scroll_vertical = restore_scroll_y
		modal_scroll.set_deferred("scroll_vertical", restore_scroll_y)
	modal_backdrop.visible = true


func open_city_item_detail_modal(
	city_id: String,
	item_type: String,
	item_id: String,
	return_tab: String = "all",
	is_already_built: bool = false
) -> void:
	## Dedicated inspection dialog for Buildings, World Wonders, Units, and Projects before committing to build or closing.
	if _engine == null or _engine.state == null or not _engine.state.cities.has(city_id):
		return
	var saved_sy: int = modal_scroll.scroll_vertical if modal_scroll != null else -1
	var return_city_cb: Callable = func() -> void: open_city_production_modal(city_id, return_tab, saved_sy)
	var st: GameState = _engine.state
	var r: Ruleset = _engine.ruleset
	var city: Dictionary = st.cities[city_id] as Dictionary
	var nation: Dictionary = st.nations[_human_nid] as Dictionary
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
		_clear_modal("%s %s — %s%s" % ["🌟" if is_wonder else _building_icon(r, item_id, bdef), bname, kind_lbl, status_tag], return_city_cb)

		var desc_txt: String = str(bdef.get("description", ""))
		if desc_txt.is_empty():
			desc_txt = "City structure providing permanent local bonuses while maintained in %s." % str(city["name"])
		var b_detail_thumb: TextureRect = _make_building_thumb_rect(item_id, 72.0 * _ui_scale)
		_add_modal_card("What It Is", desc_txt, Color(0.16, 0.13, 0.06, 0.96) if is_wonder else Color(0.10, 0.15, 0.24, 0.96), Color(0.95, 0.78, 0.22, 0.95) if is_wonder else Color(0.32, 0.48, 0.70, 0.90), b_detail_thumb)

		var wonder_blocked: bool = false
		if is_wonder:
			var w_lines: PackedStringArray = PackedStringArray(["• Unique 1-Per-World Landmark — only one empire can finish it."])
			if st.completed_wonders.has(item_id):
				var wi: Dictionary = st.completed_wonders[item_id] as Dictionary
				var wi_nid: String = str(wi.get("nation_id", ""))
				var wi_met: bool = st.has_met(_human_nid, wi_nid)
				var wn: String = st.get_display_nation_name(_human_nid, wi_nid)
				var wc: String = str(wi.get("city_name", "")) if wi_met else "a faraway land"
				w_lines.append("• 🏆 Completed by %s in %s (Turn %d)" % [wn, wc, int(wi.get("turn", 1))])
				wonder_blocked = true
			else:
				var builders: Array[Dictionary] = CommandProcessor.get_wonder_builders(st, item_id)
				var rivals: PackedStringArray = PackedStringArray()
				for bc: Dictionary in builders:
					if str(bc["id"]) == city_id:
						continue
					if str(bc["nation_id"]) == _human_nid:
						w_lines.append("• Already under construction in your city %s" % str(bc["name"]))
						wonder_blocked = true
					else:
						var rn: String = st.get_display_nation_name(_human_nid, str(bc["nation_id"]))
						rivals.append(rn)
				if not rivals.is_empty():
					w_lines.append("• ⚠ WONDER RACE ALERT: %s is currently building this Wonder!" % ", ".join(rivals))
				else:
					w_lines.append("• Status: Available to build — if beaten, 50%% of stored Production is refunded as %s." % curr_short)
			_add_modal_card("🌟 World Wonder Race Status", "\n".join(w_lines), Color(0.20, 0.14, 0.05, 0.96), Color(0.98, 0.82, 0.24, 0.96))

		# Yields & Abilities
		var eff_lines: PackedStringArray = PackedStringArray()
		var ydict: Dictionary = bdef.get("yields", {}) as Dictionary
		for yid: String in r.get_yield_ids():
			var amt: int = int(ydict.get(yid, 0))
			if amt != 0:
				var yname: String = str(r.get_yield(yid).get("name", yid.capitalize()))
				eff_lines.append("• %s %s%d %s per turn" % [_yield_icon(r, yid), "+" if amt > 0 else "", amt, yname])
		for ab_v: Variant in bdef.get("abilities", []):
			eff_lines.append("• %s" % _format_ability_readable(r, str(ab_v)))
		if eff_lines.is_empty():
			eff_lines.append("• Core civic infrastructure")
		_add_modal_card("Yields & Special Effects", "\n".join(eff_lines), Color(0.09, 0.18, 0.16, 0.96), Color(0.28, 0.72, 0.56, 0.90))

		# Cost & Maintenance
		var pcost: int = CommandProcessor.get_item_production_cost(st, r, _human_nid, "building", item_id)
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
				var pinfo: Dictionary = _get_production_progress_info(st, r, city, cy)
				econ_lines.append("• Current Progress: %d / %d %s (%d%% Complete)" % [int(pinfo["stored"]), int(pinfo["cost"]), prod_short, int(pinfo["pct"])])
			if is_wonder:
				econ_lines.append("• Rush-Buy: Disabled for World Wonders (must be built with Production)")
			else:
				econ_lines.append("• Instant Rush-Buy: %d %s (Treasury: %d)" % [rcost, curr_short, int(nation["treasury"])])
		econ_lines.append("• Maintenance: %s" % ("Free (0 %s/turn)" % curr_short if maint <= 0 else "-%d %s/turn" % [maint, curr_short]))
		econ_lines.append("• Unlocked By: %s" % req_lbl)
		_add_modal_card("Cost & Requirements", "\n".join(econ_lines), Color(0.11, 0.14, 0.21, 0.96), Color(0.38, 0.48, 0.64, 0.90))

		_add_item_detail_actions(city_id, "building", item_id, return_tab, is_already_built or wonder_blocked, is_currently_building, rcost, (not is_wonder) and int(nation["treasury"]) >= rcost, curr_short, accent)

	elif item_type == "unit":
		var udef: Dictionary = r.get_unit(item_id)
		var uname: String = str(udef.get("name", item_id.capitalize()))
		var is_u_unique: bool = r.is_unit_unique(item_id)
		var cls_str: String = str(udef.get("combat_class", udef.get("role", "combat"))).replace("_", " ").capitalize()
		var status_tag: String = " [TRAINING]" if is_currently_building else ""
		var u_detail_thumb: TextureRect = _make_unit_thumb_rect(item_id, 64.0 * _ui_scale)
		var u_head_ic: String = "" if u_detail_thumb != null else (_unit_icon(udef) + " ")
		_clear_modal("%s%s%s — %s%s" % ["⭐ " if is_u_unique else "", u_head_ic, uname, ("Unique %s Unit" % cls_str) if is_u_unique else ("%s Unit" % cls_str), status_tag], return_city_cb)

		var desc_txt: String = str(udef.get("description", ""))
		if desc_txt.is_empty():
			desc_txt = _auto_unit_description(udef, cls_str)
		_add_modal_card("Role & Overview", desc_txt, Color(0.10, 0.15, 0.24, 0.96), Color(0.32, 0.48, 0.70, 0.90), u_detail_thumb)

		if is_u_unique:
			var rep_id: String = str(udef.get("replaces_unit", ""))
			var rep_name: String = str(r.get_unit(rep_id).get("name", rep_id)) if not rep_id.is_empty() else "Standard Class"
			var unote: String = str(udef.get("unique_note", "Exclusive elite unit of your civilization."))
			_add_modal_card(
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
		if ch > 0:
			stat_lines.append("• Builder Charges: %d" % ch)
		var upg: String = str(udef.get("upgrades_to", ""))
		if not upg.is_empty():
			stat_lines.append("• Upgrades To: %s" % str(r.get_unit(upg).get("name", upg.capitalize())))
		for ab_v: Variant in udef.get("abilities", []):
			stat_lines.append("• Trait: %s" % _format_ability_readable(r, str(ab_v)))
		_add_modal_card("Combat Stats & Traits", "\n".join(stat_lines), Color(0.09, 0.18, 0.16, 0.96), Color(0.28, 0.72, 0.56, 0.90))

		var pcost: int = CommandProcessor.get_item_production_cost(st, r, _human_nid, "unit", item_id)
		var rcost: int = CommandProcessor.get_rush_buy_cost(st, r, city, "unit", item_id)
		var rem_c: int = maxi(1, pcost - int(city.get("production_stored", 0))) if is_currently_building else pcost
		var turns: int = maxi(1, int(ceil(float(rem_c) / float(prod_per_turn))))
		var cost_lines: PackedStringArray = PackedStringArray([
			"• Training Cost: %d %s (~%d %s in %s)" % [pcost, prod_short, turns, "Turn" if turns == 1 else "Turns", str(city["name"])],
			"• Instant Rush-Buy: %d %s (Treasury: %d)" % [rcost, curr_short, int(nation["treasury"])],
		])
		if is_currently_building:
			var pinfo: Dictionary = _get_production_progress_info(st, r, city, cy)
			cost_lines.append("• Current Progress: %d / %d %s (%d%% Complete)" % [int(pinfo["stored"]), int(pinfo["cost"]), prod_short, int(pinfo["pct"])])
		_add_modal_card("Cost & Training", "\n".join(cost_lines), Color(0.11, 0.14, 0.21, 0.96), Color(0.38, 0.48, 0.64, 0.90))

		_add_item_detail_actions(city_id, "unit", item_id, return_tab, false, is_currently_building, rcost, int(nation["treasury"]) >= rcost, curr_short, accent)

	else:
		var pname: String = _format_prod_item_name(r, {"item_type": "project", "item_id": item_id})
		_clear_modal("⚙ %s — Repeatable Project" % pname, return_city_cb)
		var yield_gain: int = maxi(1, int(round(float(prod_per_turn) * 0.6)))
		var target_y: String = curr_short if item_id == "project_gold" else (r.get_yield_short(r.get_yield_id_for_role("research", "science")) if item_id == "project_science" else r.get_yield_short(r.get_yield_id_for_role("expansion", "culture")))
		_add_modal_card(
			"Continuous Production Conversion",
			"Converts 60%% of %s's Production directly into +%d %s every turn.\nStays active until you switch to another build." % [str(city["name"]), yield_gain, target_y],
			Color(0.10, 0.15, 0.24, 0.96), Color(0.32, 0.48, 0.70, 0.90)
		)
		_add_item_detail_actions(city_id, "project", item_id, return_tab, false, is_currently_building, 0, false, curr_short, accent)

	_configure_modal_layout(true, 740.0)
	modal_backdrop.visible = true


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
	accent: Color
) -> void:
	var btn_row: HFlowContainer = HFlowContainer.new()
	btn_row.add_theme_constant_override("h_separation", 8)
	btn_row.add_theme_constant_override("v_separation", 8)

	if not is_already_built:
		var build_btn: Button = Button.new()
		build_btn.custom_minimum_size = Vector2(160, 48)
		if is_currently_building:
			build_btn.text = "✓ In Production"
			build_btn.disabled = true
		else:
			build_btn.text = "🔨 Build Now" if item_type == "building" else ("⚔ Train Now" if item_type == "unit" else "⚙ Start Project")
			UITheme.style_primary_button(build_btn, accent)
			build_btn.pressed.connect(func() -> void:
				city_production_selected.emit(city_id, item_type, item_id)
				close_modal()
			)
		btn_row.add_child(build_btn)

		var q_btn: Button = Button.new()
		q_btn.text = "+ Queue"
		q_btn.custom_minimum_size = Vector2(110, 48)
		q_btn.pressed.connect(func() -> void:
			city_queue_added.emit(city_id, item_type, item_id)
			open_city_production_modal(city_id, return_tab)
		)
		btn_row.add_child(q_btn)

		if item_type != "project" and rush_cost > 0:
			var rush_btn: Button = Button.new()
			rush_btn.text = "⚡ %d %s" % [rush_cost, curr_short]
			rush_btn.custom_minimum_size = Vector2(124, 48)
			rush_btn.disabled = not can_rush
			rush_btn.pressed.connect(func() -> void:
				city_rush_buy_requested.emit(city_id, item_type, item_id)
				open_city_production_modal(city_id, return_tab)
			)
			btn_row.add_child(rush_btn)

	var back_btn: Button = Button.new()
	back_btn.text = "← City"
	back_btn.custom_minimum_size = Vector2(104, 48)
	back_btn.pressed.connect(func() -> void: open_city_production_modal(city_id, return_tab))
	btn_row.add_child(back_btn)

	var close_btn: Button = Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(60, 48)
	close_btn.pressed.connect(close_modal)
	btn_row.add_child(close_btn)

	modal_list.add_child(btn_row)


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
	is_wonder_card: bool = false
) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	if is_wonder_card:
		sb.bg_color = Color(0.18, 0.14, 0.06, 0.96) if is_active else Color(0.14, 0.11, 0.06, 0.95)
		sb.border_color = Color(1.0, 0.86, 0.24, 0.98) if is_active else Color(0.84, 0.66, 0.18, 0.92)
		sb.set_border_width_all(2)
	else:
		sb.bg_color = Color(0.11, 0.16, 0.25, 0.96) if is_active else Color(0.08, 0.12, 0.19, 0.94)
		sb.border_color = (_engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)) if _engine != null else Color(0.95, 0.76, 0.12)) if is_active else Color(0.24, 0.34, 0.48, 0.85)
		sb.set_border_width_all(2 if is_active else 1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(6)
	card.add_theme_stylebox_override("panel", sb)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	if item_type == "unit":
		var u_thumb: TextureRect = _make_unit_thumb_rect(item_id, 44.0 * _ui_scale)
		if u_thumb != null:
			top_row.add_child(u_thumb)
	elif item_type == "building":
		var b_thumb: TextureRect = _make_building_thumb_rect(item_id, 46.0 * _ui_scale)
		if b_thumb != null:
			top_row.add_child(b_thumb)

	var main_btn: Button = Button.new()
	main_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_btn.custom_minimum_size = Vector2(0, 50)
	main_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	main_btn.text = "%s\n%s" % [head_text, sub_text]
	if is_active and _engine != null:
		UITheme.style_primary_button(main_btn, _engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)))
	main_btn.pressed.connect(func() -> void:
		open_city_item_detail_modal(city_id, item_type, item_id, return_tab, false)
	)
	top_row.add_child(main_btn)
	vb.add_child(top_row)

	var actions_r: HBoxContainer = HBoxContainer.new()
	actions_r.add_theme_constant_override("separation", 5)

	var q_btn: Button = Button.new()
	q_btn.text = "+Q"
	q_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_btn.custom_minimum_size = Vector2(0, 34)
	q_btn.pressed.connect(func() -> void:
		city_queue_added.emit(city_id, item_type, item_id)
		open_city_production_modal(city_id, return_tab)
	)
	actions_r.add_child(q_btn)

	var buy_btn: Button = Button.new()
	buy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy_btn.custom_minimum_size = Vector2(0, 34)
	if rush_cost <= 0:
		buy_btn.text = "🌟 1/World"
		buy_btn.disabled = true
	else:
		buy_btn.text = "⚡%d🪙" % rush_cost
		buy_btn.disabled = not can_rush
		buy_btn.pressed.connect(func() -> void:
			city_rush_buy_requested.emit(city_id, item_type, item_id)
			open_city_production_modal(city_id, return_tab)
		)
	actions_r.add_child(buy_btn)

	vb.add_child(actions_r)
	card.add_child(vb)
	return card


func open_market_modal(city_id: String) -> void:
	if _engine == null or _engine.state == null or not _engine.state.cities.has(city_id):
		return
	var city: Dictionary = _engine.state.cities[city_id] as Dictionary
	var stock: Dictionary = city.get("goods", {}) as Dictionary
	_clear_modal("⚖ Market — %s" % str(city["name"]))
	for gid_var: Variant in _engine.ruleset.goods.keys():
		var gid: String = str(gid_var)
		var gdef: Dictionary = _engine.ruleset.get_good(gid)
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
			trade_goods_requested.emit(city_id, gid, "buy", 1)
			open_market_modal(city_id)
		)
		row.add_child(buy_btn)

		var sell_btn: Button = Button.new()
		sell_btn.text = "Sell 1"
		sell_btn.custom_minimum_size = Vector2(90, 46)
		sell_btn.disabled = qty <= 0
		sell_btn.pressed.connect(func() -> void:
			trade_goods_requested.emit(city_id, gid, "sell", 1)
			open_market_modal(city_id)
		)
		row.add_child(sell_btn)
		modal_list.add_child(row)
	_configure_modal_layout(true, 680.0)
	modal_backdrop.visible = true


func open_victory_modal() -> void:
	if _engine == null or _engine.state == null:
		return
	var st: GameState = _engine.state
	var winner_id: String = st.winner_nation_id
	var is_player_win: bool = (winner_id == _human_nid)
	var reason_s: String = st.victory_reason
	var modal_head: String = ("🏆 VICTORY — " + reason_s) if is_player_win else (("☠ " + reason_s) if reason_s.begins_with("Defeat") or reason_s.begins_with("DEFEAT") else ("☠ DEFEAT — " + reason_s))
	_clear_modal(modal_head)
	_add_modal_card(
		"Match Outcome",
		_engine.get_victory_explanation(_human_nid),
		Color(0.09, 0.22, 0.14, 0.96) if is_player_win else Color(0.24, 0.09, 0.09, 0.96),
		Color(0.30, 0.85, 0.48, 0.95) if is_player_win else Color(0.92, 0.30, 0.26, 0.95)
	)
	var stand_lines: PackedStringArray = PackedStringArray()
	for nid: String in st.nation_order:
		var n: Dictionary = st.nations[nid] as Dictionary
		var sc: int = CommandProcessor.compute_nation_score(st, nid)
		var tags: PackedStringArray = PackedStringArray()
		if nid == winner_id:
			tags.append("WINNER")
		if nid == _human_nid:
			tags.append("YOU")
		if bool(n.get("eliminated", false)):
			tags.append("ELIMINATED")
		var tag_s: String = (" (" + ", ".join(tags) + ")") if not tags.is_empty() else ""
		stand_lines.append("• %s%s — Score %d • %d Cities • %d Techs" % [
			st.get_display_nation_name(_human_nid, nid), tag_s,
			sc, st.get_nation_cities(nid).size(), (n.get("unlocked_techs", []) as Array).size(),
		])
	_add_modal_card("Final Empire Standings", "\n".join(stand_lines), Color(0.09, 0.14, 0.22, 0.96), Color(0.32, 0.46, 0.66, 0.90))
	_add_modal_button("🏠 Return to Main Menu", func() -> void: menu_requested.emit())
	_configure_modal_layout(true, 680.0)
	modal_backdrop.visible = true


func has_modal_back_parent() -> bool:
	return not _modal_back_stack.is_empty()


func get_active_tree_scroll() -> ScrollContainer:
	return _active_tree_scroll


func close_or_step_back_modal() -> bool:
	if not modal_backdrop.visible:
		return false
	if not _modal_back_stack.is_empty():
		var cb: Callable = _modal_back_stack.pop_back()
		if cb.is_valid():
			cb.call()
			return true
	close_modal()
	return true


func close_modal() -> void:
	_modal_layout_epoch += 1
	_modal_settle_frames = 0
	_modal_back_stack.clear()
	_active_tree_scroll = null
	if modal_close != null:
		modal_close.text = "✕"
		modal_close.tooltip_text = "Close"
	if modal_scroll != null:
		modal_scroll.scroll_vertical = 0
	modal_backdrop.visible = false
	_reset_modal_vertical_sizes()


## Centralized Temporary Icon Registry (easy 1-spot swap to hand-inked sprites later!)
func _yield_icon(r: Ruleset, yid: String) -> String:
	var ydef: Dictionary = r.get_yield(yid)
	var custom: String = str(ydef.get("icon", ""))
	if not custom.is_empty():
		return custom
	var role: String = str(ydef.get("role", ""))
	if role == "growth" or yid == "food":
		return "🌾"
	if role == "production" or yid == "production":
		return "⚒"
	if role == "currency" or yid == "gold":
		return "🪙"
	if role == "research" or yid == "science":
		return "🔬"
	if role == "expansion" or yid == "culture":
		return "🎭"
	return "✦"


func _focus_icon(focus: String) -> String:
	match focus:
		"food":
			return "🌾"
		"production":
			return "⚒"
		"gold":
			return "🪙"
		"science":
			return "🔬"
		"culture":
			return "🎭"
		_:
			return "⚖"


func _building_icon(r: Ruleset, bid: String, bdef: Dictionary) -> String:
	var custom: String = str(bdef.get("icon", ""))
	if not custom.is_empty():
		return custom
	match bid:
		"palace":
			return "👑"
		"granary":
			return "🌾"
		"monument":
			return "🗿"
		"library":
			return "📚"
		"university":
			return "🎓"
		"barracks":
			return "⚔"
		"walls":
			return "🏰"
		"market":
			return "🪙"
		"workshop":
			return "⚒"
		"amphitheater":
			return "🎭"
		"aqueduct":
			return "💧"
		"harbor":
			return "⚓"
		"bank":
			return "🏦"
		"observatory":
			return "🔭"
		"grand_academy":
			return "🏛"
	var y: Dictionary = bdef.get("yields", {}) as Dictionary
	for yid: String in r.get_yield_ids():
		if int(y.get(yid, 0)) > 0:
			return _yield_icon(r, yid)
	return "🏛"


func _unit_icon(udef: Dictionary) -> String:
	var custom: String = str(udef.get("icon", ""))
	if not custom.is_empty():
		return custom
	var ab: Array = udef.get("abilities", []) as Array
	if AbilitiesDSL.has_flag(ab, "can_found_city"):
		return "⛺"
	if AbilitiesDSL.has_flag(ab, "can_build_improvements"):
		return "⚒"
	var cls: String = str(udef.get("combat_class", udef.get("role", "combat")))
	if cls == "ranged":
		return "🏹"
	if cls == "cavalry":
		return "🐎"
	if cls == "siege":
		return "☄"
	if cls == "anti_cavalry":
		return "🔱"
	if cls == "naval" or str(udef.get("domain", "land")) == "naval":
		return "⛵"
	if cls == "recon":
		return "🧭"
	return "⚔"


func _improvement_icon(iid: String, idef: Dictionary) -> String:
	var custom: String = str(idef.get("icon", ""))
	if not custom.is_empty():
		return custom
	match iid:
		"farm":
			return "🌾"
		"mine":
			return "⛏"
		"lumber_mill":
			return "🪵"
		"trading_post":
			return "🏪"
	return "⚒"


func _format_yield_icons(r: Ruleset, ydict: Dictionary) -> String:
	var segs: PackedStringArray = PackedStringArray()
	for yid: String in r.get_yield_ids():
		segs.append("%s%d" % [_yield_icon(r, yid), int(ydict.get(yid, 0))])
	return " ".join(segs)


func _describe_building_effects_short(r: Ruleset, bdef: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var y: Dictionary = bdef.get("yields", {}) as Dictionary
	for yid: String in r.get_yield_ids():
		var amt: int = int(y.get(yid, 0))
		if amt != 0:
			parts.append("%s%d%s" % ["+" if amt > 0 else "", amt, _yield_icon(r, yid)])
	for ab_v: Variant in bdef.get("abilities", []):
		var s: String = str(ab_v)
		if s.begins_with("city_defense:"):
			parts.append("🛡" + s.split(":")[1])
		elif s.begins_with("city_hp:"):
			parts.append("♥" + s.split(":")[1])
		elif s.begins_with("new_unit_xp:"):
			parts.append("★" + s.split(":")[1] + "XP")
		elif s.begins_with("city_yield_modifier:"):
			var tok: PackedStringArray = s.split(":")
			if tok.size() >= 3:
				parts.append(tok[2] + _yield_icon(r, tok[1]))
	return " ".join(parts) if not parts.is_empty() else "Civic"


func _format_yield_line(r: Ruleset, ydict: Dictionary) -> String:
	var segs: PackedStringArray = PackedStringArray()
	for yid: String in r.get_yield_ids():
		segs.append("%s %d" % [r.get_yield_short(yid), int(ydict.get(yid, 0))])
	return " | ".join(segs)


func _format_prod_item_name(r: Ruleset, prod: Dictionary) -> String:
	var itype: String = str(prod.get("item_type", ""))
	var iid: String = str(prod.get("item_id", ""))
	if itype == "unit":
		return str(r.get_unit(iid).get("name", iid))
	if itype == "building":
		return str(r.get_building(iid).get("name", iid))
	return iid.replace("project_", "Project: ").capitalize()


func _describe_building_effects(r: Ruleset, bdef: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var y: Dictionary = bdef.get("yields", {}) as Dictionary
	for yid: String in r.get_yield_ids():
		var amt: int = int(y.get(yid, 0))
		if amt != 0:
			parts.append("%s%d %s" % ["+" if amt > 0 else "", amt, r.get_yield_short(yid)])
	for ab: Variant in bdef.get("abilities", []):
		parts.append(_format_ability_readable(r, str(ab)))
	return ", ".join(parts) if not parts.is_empty() else "Civic infrastructure"


func _describe_tech_unlocks(r: Ruleset, tech_id: String) -> String:
	var items: PackedStringArray = PackedStringArray()
	for u: Dictionary in TechTreeCanvas.collect_tech_unlocks(r, tech_id, _human_nid):
		var kind: String = str(u.get("kind", ""))
		var nm: String = str(u.get("name", ""))
		if kind == "unit":
			items.append(("⭐ " if bool(u.get("unique", false)) else "⚔ ") + nm + " (Unit)")
		elif kind == "building":
			items.append(("🌟 " if bool(u.get("wonder", false)) else "🏛 ") + nm + (" (Wonder)" if bool(u.get("wonder", false)) else " (Building)"))
		elif kind == "improvement":
			items.append("⚒ " + nm + " (Improvement)")
		elif kind == "victory":
			items.append("🏆 " + nm)
		elif kind == "leads_to":
			items.append("→ " + nm)
		else:
			items.append(nm)
	return " · ".join(items) if not items.is_empty() else "Era advancement"


func _describe_yield_dict(r: Ruleset, ydict: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for yid: String in r.get_yield_ids():
		var amt: int = int(ydict.get(yid, 0))
		if amt != 0:
			parts.append("%s%d %s" % ["+" if amt > 0 else "", amt, r.get_yield_short(yid)])
	return ", ".join(parts) if not parts.is_empty() else "Strategic bonus"


func _describe_yield_deltas_compact(r: Ruleset, ydict: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for yid: String in r.get_yield_ids():
		var amt: int = int(ydict.get(yid, 0))
		if amt != 0:
			parts.append("%s%d%s" % ["+" if amt > 0 else "", amt, _yield_icon(r, yid)])
	return " ".join(parts)


func _make_labeled_progress_bar(stored: int, total: int, label_text: String, fill_col: Color) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = float(maxi(1, total))
	bar.value = float(clampi(stored, 0, maxi(1, total)))
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 22)
	var fill_sb: StyleBoxFlat = StyleBoxFlat.new()
	fill_sb.bg_color = fill_col
	fill_sb.border_color = fill_col.lightened(0.22)
	fill_sb.set_border_width_all(1)
	fill_sb.set_corner_radius_all(7)
	bar.add_theme_stylebox_override("fill", fill_sb)
	var lbl: Label = Label.new()
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.99, 0.95))
	lbl.text = label_text
	bar.add_child(lbl)
	return bar


func _get_production_progress_info(st: GameState, r: Ruleset, city: Dictionary, cy: Dictionary) -> Dictionary:
	var cur_p: Dictionary = city.get("current_production", {}) as Dictionary
	if cur_p.is_empty():
		return {"name": "Idle", "is_project": false, "stored": 0, "cost": 1, "pct": 0, "turns_left": 0}
	var itype: String = str(cur_p.get("item_type", ""))
	var iid: String = str(cur_p.get("item_id", ""))
	var nm: String = _format_prod_item_name(r, cur_p)
	if itype == "project":
		return {"name": nm, "is_project": true, "stored": 0, "cost": 1, "pct": 100, "turns_left": 1}
	var prod_yid: String = r.get_yield_id_for_role("production", "production")
	var prod_per_turn: int = maxi(1, int(cy.get(prod_yid, 1)))
	var total_cost: int = maxi(1, CommandProcessor.get_item_production_cost(st, r, str(city["nation_id"]), itype, iid))
	var stored: int = maxi(0, int(city.get("production_stored", 0)))
	var pct: int = clampi(int(round(float(stored) * 100.0 / float(total_cost))), 0, 99 if stored < total_cost else 100)
	var rem: int = maxi(1, total_cost - stored)
	var turns_left: int = maxi(1, int(ceil(float(rem) / float(prod_per_turn))))
	return {
		"name": nm,
		"is_project": false,
		"stored": stored,
		"cost": total_cost,
		"pct": pct,
		"turns_left": turns_left,
	}


func _format_ability_readable(r: Ruleset, raw_ab: String) -> String:
	var s: String = raw_ab.strip_edges()
	match s:
		"can_found_city":
			return "Can found new %s" % r.get_term("city", "Cities")
		"can_build_improvements":
			return "Can construct tile improvements"
		"can_build_road":
			return "Can build roads (0.5x movement cost)"
		"ignore_terrain_cost":
			return "Ignores rough terrain movement penalties"
		"ignore_zoc":
			return "Ignores enemy Zone of Control"
		"hit_and_run":
			return "Hit-and-Run (retains 1 move after attacking)"
		"bridge_rivers":
			return "Can cross rivers without movement penalty"
		"siege_expert":
			return "Siege Expert (+75% attack vs cities)"
		"frontline_screen":
			return "Frontline Screen (protects ranged support in army)"
		"anti_cavalry":
			return "Anti-Cavalry (+40% combat vs cavalry)"
		"can_embark":
			return "Land units can embark onto coastal water"
		"coastal_only":
			return "Restricted to shallow coastal waters"
		"ocean_capable":
			return "Can sail across deep ocean tiles"
		"hidden_nationality":
			return "Hidden Nationality (raids without declaring war)"
		"heals_every_turn":
			return "Automatically heals every turn"

	var tokens: PackedStringArray = s.split(":")
	if tokens.size() >= 2:
		var head: String = tokens[0]
		if head == "city_defense":
			return "%s City Defense" % tokens[1]
		if head == "city_hp":
			return "%s City Max HP" % tokens[1]
		if head == "city_ranged":
			return "%s City Bombardment Strength" % tokens[1]
		if head == "new_unit_xp":
			return "%s Starting XP for trained units" % tokens[1]
		if head == "army_capacity":
			return "%s Tactical Army Stack Capacity" % tokens[1]
		if head == "trade_route_cap":
			return "%s Trade Route Capacity" % tokens[1]
		if head == "builder_charges":
			return "%s Builder Charges" % tokens[1]
		if head == "city_yield_modifier" and tokens.size() >= 3:
			var yname: String = str(r.get_yield(tokens[1]).get("name", tokens[1].capitalize()))
			return "%s City %s" % [tokens[2], yname]
		if head == "yield_per_pop" and tokens.size() >= 3:
			var yname: String = str(r.get_yield(tokens[1]).get("name", tokens[1].capitalize()))
			return "%s %s per Population" % [tokens[2], yname]
		if head == "build_cost_mod" and tokens.size() >= 3:
			return "%s %s Production Cost" % [tokens[2], tokens[1].capitalize()]
		if head == "unit_stat_mod":
			if tokens.size() == 3:
				return "%s Unit %s" % [tokens[2], tokens[1].capitalize()]
			elif tokens.size() >= 4:
				return "%s %s (%s)" % [tokens[3], tokens[2].capitalize(), tokens[1].replace("=", " ")]
		if head == "yield_bonus" and tokens.size() >= 3:
			var cond_txt: String = tokens[1].replace("on_terrain=", "on ").replace("on_feature=", "on ").replace("on_resource=", "on ").replace("_", " ")
			var y_txt: String = tokens[2].replace("_", " ")
			return "%s %s" % [y_txt, cond_txt]
		if head == "combat_bonus" and tokens.size() >= 3:
			var ctx_txt: String = tokens[1].replace("vs_tag=", "vs ").replace("on_terrain=", "on ").replace("on_feature=", "in ").replace("_", " ")
			return "%s Combat (%s)" % [tokens[2], ctx_txt]
		if head == "on_turn_start" and tokens.size() >= 3 and tokens[1] == "heal":
			return "%s HP/turn healing" % tokens[2]
		if head == "good_conversion" and tokens.size() >= 4:
			var pair: PackedStringArray = tokens[1].split("->")
			if pair.size() == 2:
				return "Converts %s %s -> %s %s/turn" % [tokens[2], pair[0].capitalize(), tokens[3], pair[1].capitalize()]
	return s.replace("_", " ").replace(":", " ")


func _format_promotion_stat_short(r: Ruleset, pdef: Dictionary) -> String:
	## Formats a promotion's stats concisely (e.g. '+20% Atk', '+1 Moves', '+10 HP/t') for any mod ruleset.
	var parts: PackedStringArray = PackedStringArray()
	for ab_v: Variant in pdef.get("abilities", []):
		var s: String = str(ab_v).strip_edges()
		if s == "heals_every_turn":
			continue
		var tok: PackedStringArray = s.split(":")
		if tok.size() >= 3 and tok[0] == "combat_bonus":
			var cond: String = tok[1]
			var short_c: String = "Atk" if cond == "attacking" else ("Def" if cond == "defending" else ("vs City" if cond == "vs_city" else cond.replace("vs_tag=", "vs ").replace("_", " ")))
			parts.append("%s %s" % [tok[2], short_c])
		elif tok.size() >= 3 and tok[0] == "unit_stat_mod":
			var stat_nm: String = tok[1] if tok.size() == 3 else tok[2]
			var stat_val: String = tok[2] if tok.size() == 3 else tok[3]
			var short_st: String = "Moves" if stat_nm == "moves" else ("Max HP" if stat_nm == "max_hp" else stat_nm.capitalize())
			parts.append("%s %s" % [stat_val, short_st])
		elif tok.size() >= 3 and tok[0] == "on_turn_start" and tok[1] == "heal":
			parts.append("%s HP/t" % tok[2])
		else:
			parts.append(_format_ability_readable(r, s))
	if parts.is_empty():
		return str(pdef.get("description", ""))
	return ", ".join(parts)


func _format_unit_promotions_compact(r: Ruleset, unit: Dictionary) -> String:
	## Returns compact '★ Name (Stat), Name2 (Stat2)' string for drawer & unit lists.
	var promos: Array = unit.get("promotions", []) as Array
	if promos.is_empty():
		return ""
	var items: PackedStringArray = PackedStringArray()
	for pr_v: Variant in promos:
		var pid: String = str(pr_v)
		var pdef: Dictionary = r.get_promotion(pid)
		var pname: String = str(pdef.get("name", pid.capitalize()))
		var stat_s: String = _format_promotion_stat_short(r, pdef)
		if not stat_s.is_empty():
			items.append("%s (%s)" % [pname, stat_s])
		else:
			items.append(pname)
	return "★ " + ", ".join(items)


func _format_unit_promotions_detailed(r: Ruleset, unit: Dictionary) -> PackedStringArray:
	## Returns itemized promotion lines with Promotion Name + full stat breakdown for modals.
	var out: PackedStringArray = PackedStringArray()
	for pr_v: Variant in unit.get("promotions", []):
		var pid: String = str(pr_v)
		var pdef: Dictionary = r.get_promotion(pid)
		var pname: String = str(pdef.get("name", pid.capitalize()))
		var stat_s: String = _format_promotion_stat_short(r, pdef)
		var pdesc: String = str(pdef.get("description", ""))
		if not stat_s.is_empty() and not pdesc.is_empty():
			out.append("• ★ %s [%s] — %s" % [pname, stat_s, pdesc])
		elif not stat_s.is_empty():
			out.append("• ★ %s — %s" % [pname, stat_s])
		else:
			out.append("• ★ %s — %s" % [pname, pdesc if not pdesc.is_empty() else "Veteran Promotion"])
	return out


func _auto_unit_description(udef: Dictionary, cls_str: String) -> String:
	var role: String = str(udef.get("role", "combat"))
	var ab: Array = udef.get("abilities", []) as Array
	if AbilitiesDSL.has_flag(ab, "can_found_city"):
		return "Civilian expedition that establishes a brand-new settlement on habitable land."
	if AbilitiesDSL.has_flag(ab, "can_build_improvements"):
		return "Civilian engineering unit that builds tile improvements and roads to boost yields and logistics."
	if cls_str == "Siege":
		return "Heavy bombardment unit built to shatter city walls and fortifications (+75% vs cities)."
	if cls_str == "Ranged" or role == "ranged":
		return "Fires volleys from range without taking counter-damage; adds Ranged Support Volley when stacked with frontline infantry."
	if cls_str == "Cavalry":
		return "Fast flanking strike unit with enhanced Flanking bonuses and Hit-and-Run maneuverability."
	if cls_str == "Anti Cavalry":
		return "Disciplined spear formation that counters Cavalry charges (+40% vs Cavalry) and screens support units."
	if cls_str == "Naval":
		return "Seafaring warship controlling coastal lanes, trade routes, and ocean exploration."
	if role == "recon":
		return "Nimble explorer that uncovers fog quickly, claims Ancient Ruins, and ignores rough terrain."
	return "Frontline combat unit that holds territory, screens ranged allies inside Tactical Armies, and captures enemy settlements."


func _add_modal_card(title: String, body: String, bg_col: Color, border_col: Color, lead_ctrl: Control = null) -> void:
	var sc: float = _ui_scale
	var card: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(int(roundf(9.0 * sc)))
	card.add_theme_stylebox_override("panel", sb)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", int(roundf(4.0 * sc)))

	var tl: Label = Label.new()
	tl.text = title
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.add_theme_font_size_override("font_size", clampi(int(roundf(17.5 * sc)), 14, 27))
	tl.add_theme_color_override("font_color", Color(0.98, 0.96, 0.88))
	vb.add_child(tl)

	var bl: Label = Label.new()
	bl.text = body
	bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bl.add_theme_font_size_override("font_size", clampi(int(roundf(15.5 * sc)), 12, 24))
	bl.add_theme_color_override("font_color", Color(0.84, 0.91, 0.98))
	vb.add_child(bl)

	if lead_ctrl != null:
		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", int(roundf(10.0 * sc)))
		hb.add_child(lead_ctrl)
		hb.add_child(vb)
		card.add_child(hb)
	else:
		card.add_child(vb)
	modal_list.add_child(card)


func _estimate_button_height(btn: Button, avail_w: float) -> float:
	var fs: int = btn.get_theme_font_size("font_size")
	if fs <= 0:
		fs = int(roundf(16.0 * _ui_scale))
	var cpl: float = maxf(14.0, (avail_w - 22.0) / maxf(8.0, float(fs) * 0.56))
	var est_lines: int = 0
	for ln: String in btn.text.split("\n"):
		if btn.autowrap_mode != TextServer.AUTOWRAP_OFF:
			est_lines += maxi(1, int(ceil(float(maxi(1, ln.length())) / cpl)))
		else:
			est_lines += 1
	var text_h: float = float(maxi(1, est_lines)) * (float(fs) * 1.38) + 18.0
	if btn.autowrap_mode != TextServer.AUTOWRAP_OFF:
		return maxf(text_h, btn.custom_minimum_size.y)
	return maxf(text_h, maxf(btn.custom_minimum_size.y, btn.get_combined_minimum_size().y))


func _estimate_compact_modal_height(inner_w: float) -> float:
	if modal_list == null:
		return 0.0
	var total_h: float = 0.0
	var sep: float = 6.0
	var n: int = modal_list.get_child_count()
	for i: int in range(n):
		var ch: Control = modal_list.get_child(i) as Control
		if ch == null or not ch.visible:
			continue
		if i > 0:
			total_h += sep
		if ch is Label:
			var lb: Label = ch as Label
			var fs: int = lb.get_theme_font_size("font_size")
			if fs <= 0:
				fs = int(roundf(17.5 * _ui_scale))
			var cpl: float = maxf(18.0, inner_w / maxf(8.0, float(fs) * 0.56))
			var est_lines: int = 0
			for ln: String in lb.text.split("\n"):
				est_lines += maxi(1, int(ceil(float(maxi(1, ln.length())) / cpl)))
			total_h += float(maxi(1, est_lines)) * (float(fs) * 1.38) + 4.0
		elif ch is Button:
			total_h += _estimate_button_height(ch as Button, inner_w)
		elif ch is GridContainer:
			var gr: GridContainer = ch as GridContainer
			var cols: int = maxi(1, gr.columns)
			var col_w: float = maxf(120.0, (inner_w - float(cols - 1) * 8.0) / float(cols))
			var row_h: float = 0.0
			var row_cnt: int = 0
			var ci: int = 0
			for sub_v: Node in gr.get_children():
				var sc_ctrl: Control = sub_v as Control
				if sc_ctrl == null or not sc_ctrl.visible:
					continue
				var sh: float = _estimate_button_height(sc_ctrl as Button, col_w) if sc_ctrl is Button else maxf(sc_ctrl.custom_minimum_size.y, sc_ctrl.get_combined_minimum_size().y)
				row_h = maxf(row_h, sh)
				ci += 1
				if ci % cols == 0:
					total_h += row_h + (6.0 if row_cnt > 0 else 0.0)
					row_cnt += 1
					row_h = 0.0
			if row_h > 0.0:
				total_h += row_h + (6.0 if row_cnt > 0 else 0.0)
		elif ch is HFlowContainer:
			var hf: HFlowContainer = ch as HFlowContainer
			var row_x: float = 0.0
			var row_h2: float = 0.0
			var rows_h: float = 0.0
			for sub_f: Node in hf.get_children():
				var fc: Control = sub_f as Control
				if fc == null or not fc.visible:
					continue
				var fw: float = maxf(fc.custom_minimum_size.x, fc.get_combined_minimum_size().x)
				var fh: float = maxf(fc.custom_minimum_size.y, fc.get_combined_minimum_size().y)
				if row_x > 0.0 and row_x + fw > inner_w:
					rows_h += row_h2 + 6.0
					row_x = fw + 8.0
					row_h2 = fh
				else:
					row_x += fw + 8.0
					row_h2 = maxf(row_h2, fh)
			total_h += rows_h + row_h2
		elif ch is HBoxContainer:
			var max_ch_h: float = 0.0
			for sub_h: Node in ch.get_children():
				var hc: Control = sub_h as Control
				if hc == null or not hc.visible:
					continue
				if hc is Button:
					max_ch_h = maxf(max_ch_h, _estimate_button_height(hc as Button, maxf(120.0, inner_w - 64.0)))
				else:
					max_ch_h = maxf(max_ch_h, maxf(hc.custom_minimum_size.y, hc.get_combined_minimum_size().y))
			total_h += maxf(max_ch_h, 42.0)
		elif ch is PanelContainer:
			var card_h: float = 22.0
			for sub: Node in ch.find_children("*", "Label", true, false):
				var slb: Label = sub as Label
				var sfs: int = slb.get_theme_font_size("font_size")
				if sfs <= 0:
					sfs = int(roundf(15.5 * _ui_scale))
				var scpl: float = maxf(18.0, (inner_w - 32.0) / maxf(8.0, float(sfs) * 0.56))
				var sub_lines: int = 0
				for sln: String in slb.text.split("\n"):
					sub_lines += maxi(1, int(ceil(float(maxi(1, sln.length())) / scpl)))
				card_h += float(maxi(1, sub_lines)) * (float(sfs) * 1.38) + 4.0
			for sub_f2: Node in ch.find_children("*", "HFlowContainer", true, false):
				var sf2: HFlowContainer = sub_f2 as HFlowContainer
				if sf2.get_child_count() > 0:
					card_h += roundf(46.0 * _ui_scale)
			for sub_pb: Node in ch.find_children("*", "ProgressBar", true, false):
				card_h += roundf(28.0 * _ui_scale)
			total_h += maxf(card_h, 48.0)
		else:
			total_h += maxf(ch.custom_minimum_size.y, ch.get_combined_minimum_size().y)
	return total_h


func _preseed_modal_autowrap_widths(node: Node, avail_w: float) -> void:
	## Pre-seeds horizontal width on newly created autowrapped Labels/Buttons before the first
	## container sort so Godot 4 never computes a 1-char-per-line (~2500px tall) minimum height
	## spike that can push compact modals off the top of the screen.
	if node == null or avail_w <= 64.0:
		return
	var next_w: float = avail_w
	if node is GridContainer:
		var cols: int = maxi(1, (node as GridContainer).columns)
		next_w = maxf(120.0, (avail_w - float(cols - 1) * 8.0) / float(cols))
	elif node is PanelContainer:
		next_w = maxf(120.0, avail_w - 22.0)
	elif node is HBoxContainer:
		var hbc: HBoxContainer = node as HBoxContainer
		var fixed_w: float = 0.0
		var flex_cnt: int = 0
		for hch: Node in hbc.get_children():
			var hc: Control = hch as Control
			if hc == null or not hc.visible:
				continue
			if (hc.size_flags_horizontal & Control.SIZE_EXPAND) != 0:
				flex_cnt += 1
			else:
				fixed_w += maxf(hc.custom_minimum_size.x, hc.get_combined_minimum_size().x) + 10.0
		if flex_cnt > 0:
			next_w = maxf(120.0, (avail_w - fixed_w) / float(flex_cnt))
	for ch: Node in node.get_children():
		if ch is Label:
			var lb: Label = ch as Label
			if lb.autowrap_mode != TextServer.AUTOWRAP_OFF and lb.size.x < 64.0:
				lb.size.x = next_w
		elif ch is Button:
			var bt: Button = ch as Button
			if bt.autowrap_mode != TextServer.AUTOWRAP_OFF and bt.size.x < 64.0:
				bt.size.x = next_w
		else:
			_preseed_modal_autowrap_widths(ch, next_w)


func _reset_modal_vertical_sizes() -> void:
	## Forces Godot 4's ScrollContainer / PanelContainer / MarginContainer chain to release any
	## stale expanded vertical height so compact dialogs shrink tightly and stay centered on-screen.
	if modal_list != null:
		modal_list.size = Vector2(modal_list.size.x, 0.0)
		modal_list.reset_size()
	if modal_scroll != null:
		var list_pad: MarginContainer = modal_scroll.get_node_or_null("ListPad") as MarginContainer
		if list_pad != null:
			list_pad.size = Vector2(list_pad.size.x, 0.0)
			list_pad.reset_size()
		modal_scroll.size = Vector2(modal_scroll.size.x, 0.0)
		modal_scroll.reset_size()
	if modal_panel != null:
		var vbox: Container = modal_panel.get_node_or_null("Margin/VBox") as Container
		if vbox != null:
			vbox.size = Vector2(vbox.size.x, 0.0)
			vbox.reset_size()
			vbox.queue_sort()
		var inner_m: Container = modal_panel.get_node_or_null("Margin") as Container
		if inner_m != null:
			inner_m.size = Vector2(inner_m.size.x, 0.0)
			inner_m.reset_size()
			inner_m.queue_sort()
		modal_panel.size = Vector2(modal_panel.custom_minimum_size.x if modal_panel.custom_minimum_size.x > 0.0 else modal_panel.size.x, 0.0)
		modal_panel.reset_size()
		modal_panel.queue_sort()
	if modal_backdrop != null:
		var mm: Container = modal_backdrop.get_node_or_null("ModalMargin") as Container
		if mm != null:
			mm.queue_sort()


func _configure_modal_layout(is_compact: bool, compact_w: float = 680.0) -> void:
	## Sizes compact menus and dialogs dynamically to their exact content with ZERO scrollbars
	## whenever they fit inside the safe viewport, and clamps/scrolls cleanly when taller or wider!
	if modal_panel == null or modal_scroll == null:
		return
	_modal_layout_epoch += 1
	_modal_is_compact = is_compact
	_modal_max_w = compact_w
	var sc: float = _ui_scale
	var sl: float = float(_safe_insets.get("left", 0.0))
	var st_pad: float = float(_safe_insets.get("top", 0.0))
	var sr: float = float(_safe_insets.get("right", 0.0))
	var sb_pad: float = float(_safe_insets.get("bottom", 0.0))
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size if (is_inside_tree() and get_viewport() != null) else Vector2(1280.0, 720.0)
	if vp_sz.x <= 100.0 or vp_sz.y <= 100.0:
		vp_sz = Vector2(1280.0, 720.0)
	var safe_w: float = maxf(340.0, vp_sz.x - sl - sr - 36.0)
	var safe_h: float = maxf(240.0, vp_sz.y - st_pad - sb_pad - 32.0)
	var list_pad: MarginContainer = modal_scroll.get_node_or_null("ListPad") as MarginContainer

	if not is_compact:
		_modal_settle_frames = 0
		if compact_w > 0.0:
			var bound_w: float = clampf(roundf(compact_w * sc), 360.0, safe_w)
			modal_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			modal_panel.custom_minimum_size = Vector2(bound_w, 0.0)
		else:
			modal_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			modal_panel.custom_minimum_size = Vector2.ZERO
		modal_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		modal_scroll.custom_minimum_size = Vector2.ZERO
		if list_pad != null:
			list_pad.add_theme_constant_override("margin_right", 8)
		_reset_modal_vertical_sizes()
		return

	var target_w: float = clampf(roundf(compact_w * sc), 340.0, safe_w)
	modal_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	modal_panel.custom_minimum_size = Vector2(target_w, 0.0)
	if list_pad != null:
		list_pad.add_theme_constant_override("margin_right", 0)

	var inner_w: float = maxf(260.0, target_w - 44.0)
	_preseed_modal_autowrap_widths(modal_list, inner_w)
	var est_list_h: float = _estimate_compact_modal_height(inner_w)
	var chrome_h: float = roundf(56.0 * sc) + 36.0
	if est_list_h + chrome_h <= safe_h:
		modal_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		modal_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		modal_scroll.custom_minimum_size = Vector2.ZERO
	else:
		modal_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		modal_scroll.custom_minimum_size = Vector2.ZERO
		if list_pad != null:
			list_pad.add_theme_constant_override("margin_right", 8)
	_reset_modal_vertical_sizes()
	_modal_settle_frames = 3
	call_deferred("_enforce_modal_viewport_bounds", _modal_layout_epoch, 0)


func _enforce_modal_viewport_bounds(epoch: int = -1, pass_idx: int = 0) -> void:
	## Post-layout safety guard ensuring NO dialog box can ever exceed screen bounds,
	## drift off-screen (blank modal box), or keep stale vertical height on any device
	## resolution, aspect ratio, UI Scale, or consecutive open/close transition!
	if epoch != -1 and epoch != _modal_layout_epoch:
		return
	if modal_backdrop == null or not modal_backdrop.visible or modal_panel == null or modal_scroll == null or modal_list == null:
		return
	var sl: float = float(_safe_insets.get("left", 0.0))
	var st_pad: float = float(_safe_insets.get("top", 0.0))
	var sr: float = float(_safe_insets.get("right", 0.0))
	var sb_pad: float = float(_safe_insets.get("bottom", 0.0))
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size if (is_inside_tree() and get_viewport() != null) else Vector2(1280.0, 720.0)
	if vp_sz.x <= 100.0 or vp_sz.y <= 100.0:
		return
	var safe_w: float = maxf(320.0, vp_sz.x - sl - sr - 32.0)
	var safe_h: float = maxf(240.0, vp_sz.y - st_pad - sb_pad - 28.0)
	if modal_panel.custom_minimum_size.x > safe_w:
		modal_panel.custom_minimum_size.x = safe_w
	if _modal_is_compact:
		# Wait until horizontal layout has settled so autowrapped labels/buttons report true wrapped height
		if modal_list.size.x < 180.0:
			var target_inner_w: float = maxf(240.0, (modal_panel.custom_minimum_size.x if modal_panel.custom_minimum_size.x > 0.0 else safe_w) - 44.0)
			_preseed_modal_autowrap_widths(modal_list, target_inner_w)
			if _modal_settle_frames <= 0 and pass_idx < 3:
				_modal_settle_frames = 2
			return
		var header_node: Control = modal_panel.get_node_or_null("Margin/VBox/Header") as Control
		var hdr_h: float = header_node.get_combined_minimum_size().y if header_node != null else roundf(48.0 * _ui_scale)
		var chrome_h: float = maxf(roundf(56.0 * _ui_scale) + 34.0, hdr_h + 44.0)
		var settled_content_h: float = modal_list.get_combined_minimum_size().y
		var list_pad: MarginContainer = modal_scroll.get_node_or_null("ListPad") as MarginContainer
		if settled_content_h + chrome_h > safe_h:
			modal_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
			modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
			modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
			if list_pad != null:
				list_pad.add_theme_constant_override("margin_right", 8)
		else:
			modal_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			modal_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			if list_pad != null:
				list_pad.add_theme_constant_override("margin_right", 0)
		var panel_min_y: float = modal_panel.get_combined_minimum_size().y
		var needs_shrink_reset: bool = (
			modal_panel.size.y > safe_h + 2.0
			or modal_panel.position.y < -1.0
			or (
				modal_panel.size_flags_vertical == Control.SIZE_SHRINK_CENTER
				and absf(modal_panel.size.y - panel_min_y) > 4.0
			)
		)
		if needs_shrink_reset:
			_reset_modal_vertical_sizes()
			if _modal_settle_frames <= 0 and pass_idx < 2:
				_modal_settle_frames = 1


func _clear_modal(title: String, back_cb: Callable = Callable()) -> void:
	close_yield_popover()
	close_combat_versus()
	_active_tree_scroll = null
	_modal_back_stack.clear()
	if back_cb.is_valid():
		_modal_back_stack.append(back_cb)
	if modal_close != null:
		if _modal_back_stack.is_empty():
			modal_close.text = "✕"
			modal_close.tooltip_text = "Close"
		else:
			modal_close.text = "←"
			modal_close.tooltip_text = "Back to Previous Screen"
	modal_title.text = title
	for c: Node in modal_list.get_children():
		modal_list.remove_child(c)
		c.queue_free()
	if modal_scroll != null:
		modal_scroll.scroll_vertical = 0
	_configure_modal_layout(false, 0.0)


func _add_modal_info(text: String) -> void:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", clampi(int(roundf(17.0 * _ui_scale)), 13, 26))
	lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.97))
	modal_list.add_child(lbl)


func _add_modal_button(text: String, cb: Callable) -> Button:
	var btn: Button = Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, roundf(48.0 * _ui_scale))
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.pressed.connect(cb)
	modal_list.add_child(btn)
	return btn


func _create_action_btn_node(
	text: String,
	cb: Callable,
	is_primary: bool = false,
	icon_id: String = "",
	text_with_icon: String = "__KEEP__",
	tooltip: String = "",
	in_drawer_grid: bool = false,
	is_disabled: bool = false
) -> Button:
	var btn: Button = Button.new()
	var ic_tex: Texture2D = _icons.get_icon(icon_id) if not icon_id.is_empty() else null
	var final_tip: String = tooltip if not tooltip.is_empty() else text
	var r: Ruleset = _engine.ruleset if _engine != null else null
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12)) if r != null else Color(0.95, 0.76, 0.12)
	var vp_h: float = get_viewport().get_visible_rect().size.y if is_inside_tree() and get_viewport() != null else 720.0
	if vp_h <= 100.0:
		vp_h = 720.0

	if in_drawer_grid:
		# Zero-scrollbar minimalist drawer grid tile: crisp icon stacked ABOVE 1-word caption, DPI-aware touch target!
		var min_dp_w: float = UITheme.dp_to_px(44.0, vp_h)
		var min_dp_h: float = UITheme.dp_to_px(42.0, vp_h)
		var tile_w: float = maxf(min_dp_w, roundf(74.0 * _ui_scale))
		var tile_h: float = maxf(min_dp_h, roundf(58.0 * _ui_scale))
		btn.custom_minimum_size = Vector2(tile_w, tile_h)
		btn.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * _ui_scale)), 12, 20))
		btn.add_theme_constant_override("v_separation", 2)
		var cap_lbl: String = text if text_with_icon == "__KEEP__" else text_with_icon
		var act_px: int = clampi(int(roundf(28.0 * _ui_scale)), 22, 40)
		IconLibrary.apply_grid_tile_button(btn, ic_tex, act_px, cap_lbl, text, final_tip)
		if is_primary and not is_disabled:
			UITheme.style_primary_button(btn, accent)
		else:
			UITheme.style_slot_icon_button(btn, Color(0, 0, 0, 0), r)
	else:
		var want_icon_only: bool = (ic_tex != null and text_with_icon == "")
		btn.custom_minimum_size = Vector2(roundf(50.0 * _ui_scale) if want_icon_only else roundf(58.0 * _ui_scale), roundf(46.0 * _ui_scale))
		btn.add_theme_font_size_override("font_size", clampi(int(roundf(16.0 * _ui_scale)), 13, 25))
		if ic_tex != null:
			var act_px2: int = clampi(int(roundf(30.0 * _ui_scale)), 22, 44) if want_icon_only else clampi(int(roundf(25.0 * _ui_scale)), 19, 38)
			var lbl_ic2: String = text if text_with_icon == "__KEEP__" else text_with_icon
			IconLibrary.apply_button_icon(btn, ic_tex, act_px2, lbl_ic2, text, final_tip)
		else:
			btn.text = text
			btn.tooltip_text = final_tip
		if is_primary and not is_disabled and _engine != null:
			UITheme.style_primary_button(btn, accent)

	btn.disabled = is_disabled
	if is_disabled:
		btn.modulate = Color(0.72, 0.76, 0.82, 0.56)
	btn.pressed.connect(cb)
	return btn


func _add_action_btn(
	text: String,
	cb: Callable,
	is_primary: bool = false,
	icon_id: String = "",
	text_with_icon: String = "__KEEP__",
	tooltip: String = "",
	is_disabled: bool = false
) -> void:
	var btn: Button = _create_action_btn_node(text, cb, is_primary, icon_id, text_with_icon, tooltip, true, is_disabled)
	drawer_actions.add_child(btn)


func _clear_drawer_containers() -> void:
	close_combat_versus()
	_clear_drawer_stat_chips()
	for c: Node in drawer_actions.get_children():
		drawer_actions.remove_child(c)
		c.queue_free()
	drawer_actions.visible = false
	if _builder_ribbon_flow != null:
		for c: Node in _builder_ribbon_flow.get_children():
			_builder_ribbon_flow.remove_child(c)
			c.queue_free()
	if _builder_ribbon != null:
		_builder_ribbon.visible = false
	if _stack_strip != null:
		for c: Node in _stack_strip.get_children():
			_stack_strip.remove_child(c)
			c.queue_free()
		_stack_strip.visible = false
	if _co_entity_btn != null:
		_co_entity_btn.text = ""
		_co_entity_btn.icon = null
		_co_entity_btn.visible = false
	_apply_safe_chrome_offsets()


func _populate_drawer_actions(actions: Array[Dictionary], builder_actions: Array[Dictionary] = []) -> void:
	## Zero-Overflow, Zero-Scrollbar Dynamic Direct Action Grid:
	## Every action for the selected Unit or City renders directly in a clean 1-2 row grid
	## with zero '⋯' overflow menu and zero scrollbar; ContextDrawer dynamically sizes to fit all rows!
	if not builder_actions.is_empty() and _builder_ribbon_flow != null and _builder_ribbon != null:
		for ba: Dictionary in builder_actions:
			var bbtn: Button = _create_action_btn_node(
				str(ba.get("text", "")),
				ba["cb"] as Callable,
				bool(ba.get("is_primary", false)),
				str(ba.get("icon_id", "")),
				str(ba.get("text_with_icon", "__KEEP__")),
				str(ba.get("tooltip", "")),
				false,
				bool(ba.get("disabled", false))
			)
			_builder_ribbon_flow.add_child(bbtn)
		_builder_ribbon.visible = not _drawer_collapsed

	for act: Dictionary in actions:
		_add_action_btn(
			str(act.get("text", "")),
			act["cb"] as Callable,
			bool(act.get("is_primary", false)),
			str(act.get("icon_id", "")),
			str(act.get("text_with_icon", "__KEEP__")),
			str(act.get("tooltip", "")),
			bool(act.get("disabled", false))
		)

	var direct_cnt: int = drawer_actions.get_child_count()
	if direct_cnt > 0:
		var vp_sz: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() and get_viewport() != null else Vector2(1280.0, 720.0)
		if vp_sz.x <= 100.0:
			vp_sz = Vector2(1280.0, 720.0)
		var sl: float = float(_safe_insets.get("left", 0.0))
		var sr: float = float(_safe_insets.get("right", 0.0))
		var tile_w: float = maxf(UITheme.dp_to_px(44.0, vp_sz.y), roundf(74.0 * _ui_scale))
		var max_cols_fit: int = clampi(int(floorf((vp_sz.x - sl - sr - roundf(410.0 * _ui_scale)) / (tile_w + 6.0))), 3, 5)
		var cols: int = 1
		if direct_cnt <= max_cols_fit:
			cols = direct_cnt
		elif direct_cnt <= 8:
			cols = mini(max_cols_fit, 4)
		else:
			cols = max_cols_fit
		drawer_actions.columns = maxi(1, cols)
		drawer_actions.visible = not _drawer_collapsed
	else:
		drawer_actions.visible = false
	_apply_safe_chrome_offsets()
