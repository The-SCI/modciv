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
signal diplomacy_treaty_requested(treaty: String, target_nation_id: String)
signal city_governor_toggled(city_id: String, enabled: bool, personality_id: String)
signal city_rally_mode_requested(city_id: String)
signal city_rally_cleared(city_id: String)
signal unit_auto_improve_requested(unit_id: String, enabled: bool, priorities: Array)
signal hero_power_requested(unit_id: String)
signal surrender_offer_answered(choice: String)
signal city_template_applied(city_id: String, steps: Array)
signal city_sheet_camera_focus_requested(city_id: String, is_open: bool)
signal map_lens_changed(lens_id: String)
signal dilemma_choice_selected(choice_index: int)
signal city_state_gift_requested(city_state_id: String)
signal city_state_annex_requested(city_state_id: String)
signal plunder_trade_route_requested(unit_id: String, route_id: String)
signal deploy_spy_mission_requested(target_nation_id: String, target_city_id: String, mission_type: String)
signal cast_council_vote_requested(option_id: String)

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
var _portraits: PortraitLibrary = PortraitLibrary.new()
var _modal_is_compact: bool = false
var _modal_max_w: float = 0.0
var _modal_layout_epoch: int = 0
var _modal_settle_frames: int = 0
var _pending_modal_scroll_y: int = -1
var _pending_modal_scroll_frames: int = 0
var _yield_pill_cache: Dictionary = {} # yid -> {pill, lbl, icon}
var _yield_pill_scale: float = -1.0
var _cached_threat_sig: String = ""
var _cached_threats: Array[Dictionary] = []
var _yield_popover: PanelContainer
var _yield_popover_vbox: VBoxContainer
var _yield_popover_id: String = ""
var _yield_popover_anchor: Control = null
var _combat_versus_card: PanelContainer
var _combat_versus_vbox: VBoxContainer
var _tree_view_state: Dictionary = {
	"tech": {"zoom": 1.0, "links": true, "selected": ""},
	"policy": {"zoom": 1.0, "links": true, "selected": ""},
}
var _lens_button: Button
var _lens_popover: PanelContainer
var _active_lens: String = "normal"
var _modal_is_half_sheet: bool = false
var _modal_is_cinematic_fullscreen: bool = false
var _hud_modal_layout: HudModalLayout
var _hud_tech_policy: HudTechPolicy
var _hud_promotion: HudPromotion
var _hud_diplomacy: HudDiplomacy
var _hud_city: HudCity
var _hud_system: HudSystem
var _hud_drawer: HudDrawer


func _init() -> void:
	_hud_drawer = HudDrawer.new(self)
	_hud_system = HudSystem.new(self)
	_hud_city = HudCity.new(self)
	_hud_diplomacy = HudDiplomacy.new(self)
	_hud_promotion = HudPromotion.new(self)
	_hud_tech_policy = HudTechPolicy.new(self)
	_hud_modal_layout = HudModalLayout.new(self)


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
	_setup_map_lenses_ui()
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
		_co_entity_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_co_entity_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		drawer_info_col.add_child(_co_entity_btn)

	# Dedicated Builder Improvement Ribbon (floats cleanly above ContextDrawer only when Builder can improve)
	_builder_ribbon = PanelContainer.new()
	_builder_ribbon.name = "BuilderRibbon"
	_builder_ribbon.clip_contents = true
	_builder_ribbon.visible = false
	_builder_ribbon_flow = HFlowContainer.new()
	_builder_ribbon_flow.name = "BuilderRibbonFlow"
	_builder_ribbon_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_builder_ribbon_flow.add_theme_constant_override("h_separation", 6)
	_builder_ribbon_flow.add_theme_constant_override("v_separation", 5)
	_builder_ribbon.add_child(_builder_ribbon_flow)
	hud_root.add_child(_builder_ribbon)
	hud_root.move_child(_builder_ribbon, modal_idx)

	# Phase 2.4: Tappable Top-Bar Yield Breakdown Popover (drops cleanly right below TopBar)
	_yield_popover = PanelContainer.new()
	_yield_popover.name = "YieldBreakdownPopover"
	_yield_popover.clip_contents = true
	_yield_popover.visible = false
	_yield_popover.mouse_filter = Control.MOUSE_FILTER_STOP
	_yield_popover_vbox = VBoxContainer.new()
	_yield_popover_vbox.name = "YieldBreakdownVBox"
	_yield_popover_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_yield_popover_vbox.add_theme_constant_override("separation", 5)
	_yield_popover.add_child(_yield_popover_vbox)
	hud_root.add_child(_yield_popover)
	hud_root.move_child(_yield_popover, modal_idx + 1)

	# Phase 2.3: Docked Bottom-Center Combat Versus Card (map & units stay visible!)
	_combat_versus_card = PanelContainer.new()
	_combat_versus_card.name = "CombatVersusCard"
	_combat_versus_card.clip_contents = true
	_combat_versus_card.visible = false
	_combat_versus_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_combat_versus_vbox = VBoxContainer.new()
	_combat_versus_vbox.name = "CombatVersusVBox"
	_combat_versus_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	_ai_turn_banner.clip_contents = true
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
	_ai_turn_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ai_turn_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ai_turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
	_ai_turn_ticker_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ai_turn_ticker_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	var sp_px: int = clampi(int(roundf(16.0 * _ui_scale)), 13, 22)
	match spd:
		"fast":
			IconLibrary.apply_button_icon(_ai_speed_btn, _icons.get_icon("ic_quick_play"), sp_px, "2×", "⚡2×", "AI Speed: 2× Fast (Tap to switch)")
		"instant":
			IconLibrary.apply_button_icon(_ai_speed_btn, _icons.get_icon("btn_skip"), sp_px, "Max", "⏩", "AI Speed: Instant (Tap to switch)")
		_:
			_ai_speed_btn.icon = null
			_ai_speed_btn.text = "1×"
			_ai_speed_btn.tooltip_text = "AI Speed: 1× Normal (Tap to switch)"
	_ai_speed_btn.custom_minimum_size = Vector2(roundf(58.0 * _ui_scale), roundf(32.0 * _ui_scale))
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
	sb.bg_color = Color(0.11, 0.075, 0.045, 0.94)
	sb.border_color = ncol
	sb.set_border_width_all(0)
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(8)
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
		_ai_turn_label.text = "%s acting… (%d/%d)" % [cname, idx, tot]
	elif not leader.is_empty():
		_ai_turn_label.text = "%s (%s) playing… (%d/%d)" % [cname, leader, idx, tot]
	else:
		_ai_turn_label.text = "%s playing… (%d/%d)" % [cname, idx, tot]
	_ai_turn_label.add_theme_font_size_override("font_size", clampi(int(roundf(17.0 * _ui_scale)), 14, 26))
	_refresh_ai_speed_pill()
	if _ai_turn_ticker_label != null:
		if not ticker_msg.is_empty():
			_ai_turn_ticker_label.text = _icons.strip_emojis(ticker_msg)
			_ai_turn_ticker_label.visible = true
		else:
			_ai_turn_ticker_label.visible = false
		_ai_turn_ticker_label.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * _ui_scale)), 11, 19))
	_ai_turn_banner.visible = true
	if primary_fab != null:
		primary_fab.disabled = true
		var fab_px_ai: int = clampi(int(roundf(38.0 * _ui_scale)), 28, 52)
		IconLibrary.apply_grid_tile_button(primary_fab, _icons.get_icon("ic_hourglass"), fab_px_ai, "AI...", "AI...", "Waiting for AI Rivals")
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
	var edge_h: float = roundf(clampf(vp_w * 0.012, 12.0, 24.0))
	var ideal_w: float = roundf(66.0 * sc)
	var ideal_h: float = roundf(44.0 * sc)
	var left_w: float = top_left_panel.get_combined_minimum_size().x if top_left_panel != null else roundf(430.0 * sc)
	if left_w < 120.0:
		left_w = roundf(430.0 * sc)
	var min_gap: float = roundf(32.0 * sc)
	var safe_w: float = vp_w - sl - sr - edge_h * 2.0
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
		var tile_h: float = maxf(roundf(UITheme.dp_to_px(44.0, vp_h)), roundf(64.0 * sc))
		for ch: Node in drawer_actions.get_children():
			if ch is Control:
				tile_h = maxf(tile_h, (ch as Control).custom_minimum_size.y)
		grid_h = maxf(float(rows) * tile_h + float(maxi(0, rows - 1)) * 6.0, drawer_actions.get_combined_minimum_size().y)
	var info_h: float = roundf(64.0 * sc)
	if _drawer_stats_flow != null and _drawer_stats_flow.visible:
		info_h += roundf(26.0 * sc)
	if _stack_strip != null and _stack_strip.visible:
		info_h += roundf(30.0 * sc)
	if _co_entity_btn != null and _co_entity_btn.visible:
		info_h += roundf(28.0 * sc)
	if drawer_info_col != null and drawer_info_col.size.x >= 200.0:
		var measured_info_h: float = drawer_info_col.get_combined_minimum_size().y
		if measured_info_h < roundf(220.0 * sc):
			info_h = maxf(info_h, measured_info_h)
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
	var vp_w: float = get_viewport().get_visible_rect().size.x if (is_inside_tree() and get_viewport() != null) else 1280.0
	if vp_w <= 200.0:
		vp_w = 1280.0
	var edge_h: float = roundf(clampf(vp_w * 0.012, 12.0, 24.0))

	if top_bar != null:
		var top_h: float = roundf(62.0 * sc)
		if top_left_panel != null:
			top_h = maxf(top_h, ceilf(top_left_panel.get_combined_minimum_size().y))
		if top_right_panel != null:
			top_h = maxf(top_h, ceilf(top_right_panel.get_combined_minimum_size().y))
		top_bar.offset_left = sl + edge_h
		top_bar.offset_right = -(sr + edge_h)
		top_bar.offset_top = st_pad + 4.0
		top_bar.offset_bottom = st_pad + 4.0 + top_h
	if zoom_controls != null:
		var zw: float = roundf(60.0 * sc)
		zoom_controls.offset_right = -(edge_h + sr)
		zoom_controls.offset_left = -(zw + edge_h + sr)
	if bottom_dock != null:
		var dock_h: float = _get_drawer_dock_height()
		bottom_dock.offset_left = sl + edge_h
		bottom_dock.offset_right = -(sr + edge_h)
		bottom_dock.offset_bottom = -sb_pad
		bottom_dock.offset_top = -(sb_pad + dock_h)
	if modal_backdrop != null:
		var mm: MarginContainer = modal_backdrop.get_node_or_null("ModalMargin") as MarginContainer
		if mm != null and not _modal_is_cinematic_fullscreen and not _modal_is_half_sheet:
			var b_pad: Dictionary = _hud_modal_layout.get_modal_breathing_margins()
			mm.add_theme_constant_override("margin_left", int(b_pad["left"]))
			mm.add_theme_constant_override("margin_right", int(b_pad["right"]))
			mm.add_theme_constant_override("margin_top", int(b_pad["top"]))
			mm.add_theme_constant_override("margin_bottom", int(b_pad["bottom"]))
		if modal_backdrop.visible:
			_enforce_modal_viewport_bounds()
	_layout_minimap_and_alerts()
	_layout_drawer_extras()


func _layout_minimap_and_alerts() -> void:
	var sc: float = _ui_scale
	var sl: float = float(_safe_insets.get("left", 0.0))
	var st_pad: float = float(_safe_insets.get("top", 0.0))
	var sr: float = float(_safe_insets.get("right", 0.0))
	var vp_w: float = get_viewport().get_visible_rect().size.x if (is_inside_tree() and get_viewport() != null) else 1280.0
	if vp_w <= 200.0:
		vp_w = 1280.0
	var edge_h: float = roundf(clampf(vp_w * 0.012, 12.0, 24.0))
	var top_y: float = (top_bar.offset_bottom if top_bar != null else (st_pad + roundf(66.0 * sc))) + 6.0
	if _minimap_dock != null:
		_minimap_dock.position = Vector2(edge_h + sl, top_y)
		if _minimap_panel != null:
			var mm_w: float = roundf(184.0 * sc)
			var aspect_h: float = 0.67
			if _engine != null and _engine.state != null and _engine.state.map_width > 0:
				aspect_h = clampf(float(_engine.state.map_height) / float(_engine.state.map_width), 0.56, 0.78)
			var mm_h: float = roundf(clampf(mm_w * aspect_h, 102.0 * sc, 140.0 * sc))
			_minimap_panel.custom_minimum_size = Vector2(mm_w, mm_h)
		_refresh_minimap_toggle_plaque()
		_minimap_dock.reset_size()
	if _alert_strip != null:
		# Compact vertical icon-pill alert rail dynamically sized to its active alerts (never crosses viewport bounds!)
		var vp_h: float = get_viewport().get_visible_rect().size.y if (is_inside_tree() and get_viewport() != null and get_viewport().get_visible_rect().size.y > 100.0) else 720.0
		var rail_w: float = minf(roundf(188.0 * sc), maxf(136.0, vp_w - sl - sr - edge_h * 2.0 - 200.0))
		if _alert_strip.visible:
			UITheme.enforce_tree_text_wrapping(_alert_strip, maxf(120.0, rail_w))
		var max_rail_h: float = maxf(64.0, vp_h - top_y - 120.0)
		var rail_h: float = clampf(ceilf(_alert_strip.get_combined_minimum_size().y + 6.0), roundf(44.0 * sc), max_rail_h)
		_alert_strip.offset_right = -(sr + edge_h)
		_alert_strip.offset_left = -(sr + edge_h + rail_w)
		_alert_strip.offset_top = top_y
		_alert_strip.offset_bottom = top_y + rail_h
		if _ai_turn_active:
			_alert_strip.visible = false
	if _ai_turn_banner != null:
		var has_ticker: bool = _ai_turn_ticker_label != null and _ai_turn_ticker_label.visible
		var half_w: float = roundf(250.0 * sc)
		if vp_w > 200.0:
			var max_half: float = maxf(150.0, vp_w * 0.5 - maxf(sl, sr) - roundf(82.0 * sc))
			half_w = minf(half_w, max_half)
		var banner_w: float = half_w * 2.0
		if _ai_turn_banner.visible:
			UITheme.enforce_tree_text_wrapping(_ai_turn_banner, maxf(220.0, banner_w))
		var base_bh: float = roundf(68.0 * sc) if has_ticker else roundf(48.0 * sc)
		var measured_bh: float = ceilf(_ai_turn_banner.get_combined_minimum_size().y)
		var banner_h: float = maxf(base_bh, minf(measured_bh, roundf(136.0 * sc)))
		_ai_turn_banner.offset_left = -half_w
		_ai_turn_banner.offset_right = half_w
		_ai_turn_banner.offset_top = top_y + 2.0
		_ai_turn_banner.offset_bottom = top_y + 2.0 + banner_h
	_position_toast_label()


func _position_toast_label() -> void:
	if toast_label == null:
		return
	var sc: float = _ui_scale
	var sl: float = float(_safe_insets.get("left", 0.0))
	var st_pad: float = float(_safe_insets.get("top", 0.0))
	var sr: float = float(_safe_insets.get("right", 0.0))
	var sb_pad: float = float(_safe_insets.get("bottom", 0.0))
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() and get_viewport() != null else Vector2(1280.0, 720.0)
	if vp_sz.x <= 1.0 or vp_sz.y <= 1.0:
		vp_sz = Vector2(1280.0, 720.0)
	var vp_w: float = vp_sz.x
	var top_y: float = (top_bar.offset_bottom if top_bar != null else (st_pad + roundf(66.0 * sc))) + 6.0
	var ai_extra: float = 0.0
	if _ai_turn_banner != null and _ai_turn_banner.visible:
		ai_extra = maxf(roundf(52.0 * sc), (_ai_turn_banner.offset_bottom - _ai_turn_banner.offset_top) + 6.0)
	var toast_y: float = top_y + ai_extra
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tw: float = 360.0
	if _modal_is_half_sheet and modal_backdrop != null and modal_backdrop.visible and modal_panel != null:
		var sheet_left: float = modal_panel.position.x
		if sheet_left <= sl + 120.0:
			sheet_left = vp_w * maxf(0.45, modal_panel.anchor_left)
		var avail_w: float = maxf(200.0, sheet_left - sl - 24.0)
		tw = minf(avail_w, roundf(460.0 * sc))
		var cx: float = clampf(sl + 12.0 + avail_w * 0.5, sl + 8.0 + tw * 0.5, maxf(sl + 8.0 + tw * 0.5, vp_w - sr - 8.0 - tw * 0.5))
		toast_label.anchor_left = 0.0
		toast_label.anchor_right = 0.0
		toast_label.offset_left = cx - tw * 0.5
		toast_label.offset_right = cx + tw * 0.5
	else:
		var half_tw: float = minf(roundf(320.0 * sc), maxf(150.0, (vp_w - sl - sr) * 0.44))
		tw = half_tw * 2.0
		toast_label.anchor_left = 0.5
		toast_label.anchor_right = 0.5
		toast_label.offset_left = -half_tw
		toast_label.offset_right = half_tw
	UITheme.reshape_autowrap_control(toast_label, maxf(140.0, tw - 36.0))
	var toast_h: float = clampf(ceilf(toast_label.get_combined_minimum_size().y + 6.0), roundf(38.0 * sc), maxf(roundf(44.0 * sc), vp_sz.y - toast_y - sb_pad - 24.0))
	toast_label.offset_top = toast_y
	toast_label.offset_bottom = toast_y + toast_h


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
	var avail_mid_h: float = maxf(140.0, drawer_top_y - top_bottom_y - 12.0)

	if _builder_ribbon != null and _builder_ribbon.visible:
		var max_rib_w: float = maxf(220.0, vp_sz.x - sl - sr - roundf(166.0 * sc))
		var target_rib_w: float = minf(max_rib_w, roundf(680.0 * sc))
		_builder_ribbon.custom_minimum_size = Vector2(target_rib_w, 0.0)
		_builder_ribbon.size = Vector2(target_rib_w, roundf(56.0 * sc))
		if _builder_ribbon_flow != null:
			_builder_ribbon_flow.size = Vector2(maxf(180.0, target_rib_w - 16.0), 0.0)
			_builder_ribbon_flow.queue_sort()
		_builder_ribbon.reset_size()
		var rsz: Vector2 = _builder_ribbon.get_combined_minimum_size()
		var final_rw: float = minf(max_rib_w, maxf(rsz.x, roundf(220.0 * sc)))
		var final_rh: float = minf(maxf(rsz.y, roundf(52.0 * sc)), maxf(80.0, avail_mid_h))
		_builder_ribbon.custom_minimum_size = Vector2(final_rw, 0.0)
		_builder_ribbon.size = Vector2(final_rw, final_rh)
		_builder_ribbon.position = Vector2(sl + 10.0, maxf(top_bottom_y, drawer_top_y - final_rh - 6.0))
		UITheme.clamp_control_to_viewport(_builder_ribbon, vp_sz, _safe_insets, 8.0)

	if _yield_popover != null and _yield_popover.visible:
		var max_yw: float = maxf(220.0, vp_sz.x - sl - sr - 20.0)
		var yw: float = minf(roundf(320.0 * sc), max_yw)
		UITheme.enforce_tree_text_wrapping(_yield_popover, yw)
		_preseed_modal_autowrap_widths(_yield_popover, yw)
		if _yield_popover_vbox != null:
			_yield_popover_vbox.size = Vector2(maxf(120.0, yw - 22.0), 0.0)
			_yield_popover_vbox.reset_size()
			_yield_popover_vbox.queue_sort()
		_yield_popover.custom_minimum_size = Vector2(yw, 0.0)
		_yield_popover.size = Vector2(yw, 0.0)
		_yield_popover.reset_size()
		var ysz: Vector2 = _yield_popover.get_combined_minimum_size()
		var pw: float = minf(maxf(yw, ysz.x), max_yw)
		var ph: float = minf(ysz.y, maxf(160.0, vp_sz.y - top_bottom_y - sb_pad - 16.0))
		_yield_popover.size = Vector2(pw, ph)
		var ax: float = sl + 16.0
		if _yield_popover_anchor != null and is_instance_valid(_yield_popover_anchor):
			ax = _yield_popover_anchor.get_global_rect().position.x
		ax = clampf(ax, sl + 10.0, maxf(sl + 10.0, vp_sz.x - sr - pw - 10.0))
		_yield_popover.position = Vector2(ax, top_bottom_y)
		UITheme.clamp_control_to_viewport(_yield_popover, vp_sz, _safe_insets, 8.0)

	if _combat_versus_card != null and _combat_versus_card.visible:
		var max_cw: float = maxf(280.0, vp_sz.x - sl - sr - 24.0)
		var cw: float = minf(roundf(620.0 * sc), max_cw)
		UITheme.enforce_tree_text_wrapping(_combat_versus_card, cw)
		_preseed_modal_autowrap_widths(_combat_versus_card, cw)
		if _combat_versus_vbox != null:
			_combat_versus_vbox.size = Vector2(maxf(200.0, cw - 24.0), 0.0)
			_combat_versus_vbox.reset_size()
			_combat_versus_vbox.queue_sort()
		_combat_versus_card.custom_minimum_size = Vector2(cw, 0.0)
		_combat_versus_card.size = Vector2(cw, 0.0)
		_combat_versus_card.reset_size()
		var csz: Vector2 = _combat_versus_card.get_combined_minimum_size()
		var card_w: float = minf(maxf(cw, csz.x), max_cw)
		var card_h: float = minf(csz.y, maxf(160.0, avail_mid_h))
		_combat_versus_card.size = Vector2(card_w, card_h)
		var cx: float = clampf((vp_sz.x - card_w) * 0.5, sl + 12.0, maxf(sl + 12.0, vp_sz.x - sr - card_w - 12.0))
		var cy: float = maxf(top_bottom_y, drawer_top_y - card_h - 10.0)
		_combat_versus_card.position = Vector2(cx, cy)
		UITheme.clamp_control_to_viewport(_combat_versus_card, vp_sz, _safe_insets, 8.0)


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
		_icons.apply_auto_button_icon(chip, "%s %s" % [ic, short_s], clampi(int(roundf(18.0 * _ui_scale)), 14, 24), "%s (Tap to jump • Swipe right to dismiss)" % (summary if not summary.is_empty() else "View Event"))
		chip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		chip.custom_minimum_size = Vector2(0.0, pill_h)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_font_size_override("font_size", fs)
		var bcol: Color = _alert_category_color(cat)
		var csb: StyleBoxFlat = StyleBoxFlat.new()
		csb.bg_color = Color(0.11, 0.075, 0.045, 0.92)
		csb.border_color = bcol
		csb.set_border_width_all(0)
		csb.border_width_left = 3
		csb.border_width_bottom = 1
		csb.set_corner_radius_all(6)
		csb.content_margin_left = 10
		csb.content_margin_right = 10
		csb.content_margin_top = 4
		csb.content_margin_bottom = 4
		chip.add_theme_stylebox_override("normal", csb)
		var hsb: StyleBoxFlat = csb.duplicate() as StyleBoxFlat
		hsb.bg_color = Color(0.20, 0.13, 0.07, 0.96)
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
		if mb.device != InputEvent.DEVICE_ID_EMULATION and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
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
		UITheme.style_square_icon_plaque_button(drawer_collapse_button, false, r)
	if drawer_deselect_button != null:
		drawer_deselect_button.custom_minimum_size = Vector2(u_px, u_px)
		var cls_ic: Texture2D = _icons.get_icon("btn_close")
		IconLibrary.apply_button_icon(
			drawer_deselect_button, cls_ic, ic_px, "", "✕",
			"Cancel Preview" if _drawer_preview_active else "Deselect"
		)
		UITheme.style_square_icon_plaque_button(drawer_deselect_button, false, r)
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
	_hud_drawer.open_yield_popover(yield_id, anchor_ctrl)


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
		if mb_e.device != InputEvent.DEVICE_ID_EMULATION and mb_e.pressed and mb_e.button_index == MOUSE_BUTTON_LEFT:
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
	if _pending_modal_scroll_frames > 0 and _pending_modal_scroll_y >= 0:
		_pending_modal_scroll_frames -= 1
		if modal_backdrop != null and modal_backdrop.visible and modal_scroll != null:
			var vbar: VScrollBar = modal_scroll.get_v_scroll_bar()
			var max_v: int = int(maxf(0.0, vbar.max_value - vbar.page)) if vbar != null else _pending_modal_scroll_y
			modal_scroll.scroll_vertical = clampi(_pending_modal_scroll_y, 0, maxi(0, max_v))
		if _pending_modal_scroll_frames <= 0:
			_pending_modal_scroll_y = -1


func blocks_screen_point(screen_pos: Vector2) -> bool:
	if modal_backdrop != null and modal_backdrop.visible:
		return true
	if _guided_tutorial != null and _guided_tutorial.is_active():
		if _guided_tutorial.get_coach_card_rect().has_point(screen_pos):
			return true
	for ctrl: Control in [top_left_panel, top_right_panel, context_drawer, primary_fab, zoom_controls, _minimap_dock, _ai_turn_banner, _builder_ribbon, _yield_popover, _lens_popover, _combat_versus_card]:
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
	_yield_pill_cache.clear()
	_yield_pill_scale = -1.0
	_cached_threat_sig = ""
	_cached_threats.clear()
	_tree_view_state = {
		"tech": {"zoom": 1.0, "links": true, "selected": ""},
		"policy": {"zoom": 1.0, "links": true, "selected": ""},
	}
	var r: Ruleset = _engine.ruleset if _engine != null else null
	_icons.initialize(r)
	_unit_sprites.initialize(r)
	_structure_sprites.initialize(r)
	_portraits.initialize(r)
	apply_ui_scale(float(_get_user_setting("ui_scale", 1.0)))


func get_icon_library() -> IconLibrary:
	return _icons


func get_unit_sprite_library() -> UnitSpriteLibrary:
	return _unit_sprites


func get_structure_sprite_library() -> StructureSpriteLibrary:
	return _structure_sprites


func get_portrait_library() -> PortraitLibrary:
	return _portraits


func _get_unit_preview_tex(type_id: String) -> Texture2D:
	if _unit_sprites == null or not _unit_sprites.has_unit_sprite(type_id):
		return null
	var pdata: Dictionary = _unit_sprites.get_pose_data(type_id, "idle", false)
	return pdata.get("texture", null) as Texture2D


func _make_unit_thumb_rect(type_id: String, px: float) -> TextureRect:
	return _hud_modal_layout._make_unit_thumb_rect(type_id, px)


func _make_building_thumb_rect(bid: String, px: float) -> TextureRect:
	return _hud_modal_layout._make_building_thumb_rect(bid, px)


func _make_improvement_thumb_rect(imp_id: String, px: float) -> TextureRect:
	return _hud_modal_layout._make_improvement_thumb_rect(imp_id, px)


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
	var preset: String = str(_get_user_setting("hud_color_preset", "walnut"))
	var custom_hex: String = str(_get_user_setting("hud_custom_color", "#382315"))
	var civ_col: Color = Color(0.220, 0.137, 0.082)
	if _engine != null and _engine.state != null and _engine.state.nations.has(_human_nid):
		var nd: Dictionary = _engine.state.nations[_human_nid] as Dictionary
		civ_col = Color.from_string(str(nd.get("color", "#382315")), civ_col)
	return UITheme.resolve_hud_primary_color(preset, custom_hex, civ_col)


func apply_hud_theme() -> void:
	apply_ui_scale(_ui_scale)


func apply_ui_scale(scale: float) -> void:
	_ui_scale = clampf(scale, 0.85, 1.40)
	var sc: float = _ui_scale
	var r: Ruleset = _engine.ruleset if _engine != null else null
	var accent: Color = r.get_theme_color("accent", Color(0.88, 0.72, 0.32)) if r != null else Color(0.88, 0.72, 0.32)
	var hud_col: Color = get_hud_primary_color()
	hud_root.theme = UITheme.create_theme(accent, sc, hud_col, r)

	# H4 Dark Walnut Leather & Gold-Leaf Cartouche Borderless Washes:
	# Split Top Bar melts into map edges; circular compass minimap floats borderless with ZERO box frame!
	var top_sb: StyleBox = UITheme.make_topbar_stylebox(r, hud_col, sc)
	if top_left_panel != null:
		top_left_panel.add_theme_stylebox_override("panel", top_sb)
	if top_right_panel != null:
		top_right_panel.add_theme_stylebox_override("panel", top_sb)
	if context_drawer != null:
		context_drawer.add_theme_stylebox_override("panel", UITheme.make_panel_stylebox(r, hud_col, sc, int(roundf(10.0 * sc))))
	if _minimap_dock != null:
		_minimap_dock.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	if _builder_ribbon != null:
		_builder_ribbon.add_theme_stylebox_override("panel", UITheme.make_panel_stylebox(r, hud_col.darkened(0.08), sc, int(roundf(8.0 * sc))))
	if _yield_popover != null:
		_yield_popover.add_theme_stylebox_override("panel", UITheme.make_panel_stylebox(r, hud_col.darkened(0.12), sc, int(roundf(12.0 * sc))))
	if _combat_versus_card != null:
		_combat_versus_card.add_theme_stylebox_override("panel", UITheme.make_panel_stylebox(r, hud_col.darkened(0.16), sc, int(roundf(12.0 * sc))))

	UITheme.style_sunburst_fab(primary_fab, Color(1.0, 1.0, 1.0), r)
	UITheme.apply_display_font(turn_label, r)
	turn_label.add_theme_color_override("font_color", Color(0.98, 0.86, 0.50))
	if _ai_turn_label != null:
		UITheme.apply_display_font(_ai_turn_label, r)

	# Split Top Corner Panels — broad landscape zero-padding minimalist plaque buttons
	turn_label.add_theme_font_size_override("font_size", clampi(int(roundf(20.0 * sc)), 16, 30))
	var plaque_sz: Vector2 = _compute_topbar_plaque_size()
	for tb_btn: Button in [resources_button, tech_button, policies_button, empire_button, world_button, undo_button, menu_button]:
		if tb_btn != null:
			tb_btn.custom_minimum_size = plaque_sz

	# Toast & Right-edge Sculpted Square Walnut & Brass Controls (Lens / + / Tier / −)
	toast_label.add_theme_font_size_override("font_size", clampi(int(roundf(19.0 * sc)), 15, 28))
	var zsz: float = roundf(60.0 * sc)
	if _lens_button != null:
		_lens_button.custom_minimum_size = Vector2(zsz, zsz)
		_lens_button.add_theme_font_size_override("font_size", clampi(int(roundf(11.0 * sc)), 9, 15))
		_lens_button.add_theme_constant_override("v_separation", 0)
		_lens_button.clip_text = true
		_lens_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_refresh_lens_button_visual()
		UITheme.style_cartouche_coin_button(_lens_button, _active_lens != "normal", r)
	zoom_in_button.custom_minimum_size = Vector2(zsz, zsz)
	zoom_in_button.add_theme_font_size_override("font_size", clampi(int(roundf(24.0 * sc)), 18, 34))
	UITheme.style_square_icon_plaque_button(zoom_in_button, false, r)
	zoom_tier_button.custom_minimum_size = Vector2(zsz, zsz)
	zoom_tier_button.add_theme_font_size_override("font_size", clampi(int(roundf(20.0 * sc)), 16, 30))
	UITheme.style_square_icon_plaque_button(zoom_tier_button, false, r)
	zoom_out_button.custom_minimum_size = Vector2(zsz, zsz)
	zoom_out_button.add_theme_font_size_override("font_size", clampi(int(roundf(24.0 * sc)), 18, 34))
	UITheme.style_square_icon_plaque_button(zoom_out_button, false, r)

	# Bottom Context Drawer: Info Left | Sculpted Square Walnut & Brass Action Grid | Utility Plaques & Royal Gold Square FAB
	UITheme.apply_display_font(drawer_title, r)
	drawer_title.add_theme_font_size_override("font_size", clampi(int(roundf(22.0 * sc)), 18, 32))
	drawer_title.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.94))
	drawer_title.add_theme_constant_override("outline_size", 2)
	drawer_details.add_theme_font_size_override("font_size", clampi(int(roundf(17.0 * sc)), 14, 25))
	drawer_details.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.88))
	drawer_details.add_theme_constant_override("outline_size", 1)
	if drawer_selection_badge_label != null:
		UITheme.apply_display_font(drawer_selection_badge_label, r)
		drawer_selection_badge_label.add_theme_font_size_override("font_size", clampi(int(roundf(15.0 * sc)), 13, 22))
	_refresh_drawer_utility_buttons()
	var fab_sz: float = roundf(94.0 * sc)
	primary_fab.custom_minimum_size = Vector2(fab_sz, fab_sz)
	primary_fab.add_theme_font_size_override("font_size", clampi(int(roundf(14.0 * sc)), 11, 19))
	primary_fab.add_theme_constant_override("v_separation", 0)
	primary_fab.clip_text = true
	primary_fab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UITheme.apply_display_font(primary_fab, r)
	UITheme.style_sunburst_fab(primary_fab, Color(1.0, 1.0, 1.0), r)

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
	toast_label.text = _icons.strip_emojis(message) if _icons != null else message
	toast_label.z_index = 120
	var tsb: StyleBoxFlat = StyleBoxFlat.new()
	tsb.bg_color = Color(0.11, 0.072, 0.044, 0.94)
	tsb.border_color = Color(0.92, 0.74, 0.30, 0.88)
	tsb.set_border_width_all(0)
	tsb.border_width_bottom = 2
	tsb.border_width_left = 3
	tsb.set_corner_radius_all(8)
	tsb.content_margin_left = 18
	tsb.content_margin_right = 18
	tsb.content_margin_top = 6
	tsb.content_margin_bottom = 6
	toast_label.add_theme_stylebox_override("normal", tsb)
	_position_toast_label()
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

	var ga_turns: int = int(nation.get("golden_age_turns", 0))
	var base_turn_txt: String = "%s%d%s" % [turn_term.substr(0, 1), st.turn, "/%d" % st.turn_limit if st.turn_limit > 0 else ""]
	if ga_turns > 0 and st.is_mechanic_enabled("stability", r, true):
		turn_label.text = "%s • GA %dT" % [base_turn_txt, ga_turns]
		turn_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.44))
		turn_label.tooltip_text = "Golden Age Active (%d turns remaining): +1 Culture per city and +10%% Gold empire-wide!" % ga_turns
	else:
		turn_label.text = base_turn_txt
		turn_label.remove_theme_color_override("font_color")
		turn_label.tooltip_text = ""

	# Single-row tappable yields strip (reuses pill nodes in-place instead of freeing/rebuilding every tap!)
	var yield_ids: Array[String] = r.get_yield_ids()
	var need_rebuild_pills: bool = (absf(_yield_pill_scale - _ui_scale) > 0.005 or _yield_pill_cache.size() != yield_ids.size())
	if not need_rebuild_pills:
		for yid_chk: String in yield_ids:
			if not _yield_pill_cache.has(yid_chk) or not is_instance_valid(_yield_pill_cache[yid_chk]["pill"]):
				need_rebuild_pills = true
				break

	var curr_yid: String = r.get_yield_id_for_role("currency", "gold")
	var exp_yid: String = r.get_yield_id_for_role("expansion", "culture")
	var growth_yid: String = r.get_yield_id_for_role("growth", "food")
	var prod_yid: String = r.get_yield_id_for_role("production", "production")
	var sci_yid: String = r.get_yield_id_for_role("research", "science")

	var y_fs: int = clampi(int(roundf(19.0 * _ui_scale)), 15, 28)
	var y_ic_px: float = roundf(26.0 * _ui_scale)
	if need_rebuild_pills:
		_yield_pill_cache.clear()
		_yield_pill_scale = _ui_scale
		for child: Node in yields_strip.get_children():
			yields_strip.remove_child(child)
			child.queue_free()
		for yid: String in yield_ids:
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
			var ytex: Texture2D = _icons.get_yield_icon_tex(r, yid)
			var ydef: Dictionary = r.get_yield(yid)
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
				ybox.add_child(lbl)
				pill.add_child(ybox)
			else:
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
			_yield_pill_cache[yid] = {"pill": pill, "lbl": lbl, "has_tex": ytex != null}

	for yid: String in yield_ids:
		var entry: Dictionary = _yield_pill_cache[yid] as Dictionary
		var lbl: Label = entry["lbl"] as Label
		var has_tex: bool = bool(entry["has_tex"])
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
		lbl.text = val_txt if has_tex else (_yield_icon(r, yid) + val_txt)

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
		var tcost: int = CommandProcessor.get_tech_research_cost(st, r, _human_nid, curr_tech_id)
		var tpct: int = clampi(int(round(float(nation.get("science_progress", 0)) * 100.0 / float(tcost))), 0, 99)
		var b_suf: String = " ⚡" if CommandProcessor.is_tech_boosted(st, r, _human_nid, curr_tech_id) else ""
		IconLibrary.apply_plaque_button(tech_button, tech_tex, plaque_sz, "🌳%d%%" % tpct, "Researching: %s%s" % [str(tdef.get("name", curr_tech_id)), b_suf], "%d%%" % tpct, no_hi, _ui_scale)

	var pol_tex: Texture2D = _icons.get_icon("btn_policies")
	if _engine.has_affordable_policy(_human_nid):
		IconLibrary.apply_plaque_button(policies_button, pol_tex, plaque_sz, "📜★", "Policy Tree (Ready to Adopt)", "★", accent, _ui_scale)
	else:
		IconLibrary.apply_plaque_button(policies_button, pol_tex, plaque_sz, "📜", "Policy Tree", "", no_hi, _ui_scale)

	IconLibrary.apply_plaque_button(empire_button, _icons.get_icon("btn_empire"), plaque_sz, "🏛", "Empire Hub", "", no_hi, _ui_scale)

	# Rival Victory Threat alert on World Hub plaque (memoized per global match-progression signature!)
	var world_tex: Texture2D = _icons.get_icon("btn_world")
	var total_tech_cnt: int = 0
	for n_v_sig: Variant in st.nations.values():
		total_tech_cnt += ((n_v_sig as Dictionary).get("unlocked_techs", []) as Array).size()
	var threat_sig: String = "%d|%d|%d|%d|%s|%d" % [
		st.turn, st.cities.size(), st.completed_wonders.size(), total_tech_cnt,
		_human_nid, st.met_pairs.size(),
	]
	if threat_sig != _cached_threat_sig:
		_cached_threat_sig = threat_sig
		_cached_threats = _engine.get_rival_victory_threats(_human_nid)
	var threats: Array[Dictionary] = _cached_threats
	if not threats.is_empty():
		var top_lvl: String = str(threats[0].get("alert_level", "warning"))
		if top_lvl == "critical":
			IconLibrary.apply_plaque_button(world_button, world_tex, plaque_sz, "World!", "World & Diplomacy (Critical Threat!)", "!", Color(0.92, 0.24, 0.20), _ui_scale)
		else:
			IconLibrary.apply_plaque_button(world_button, world_tex, plaque_sz, "World!", "World & Diplomacy (Rival Overtaking)", "!", Color(0.94, 0.62, 0.14), _ui_scale)
	else:
		IconLibrary.apply_plaque_button(world_button, world_tex, plaque_sz, "World", "World, Victory & Diplomacy", "", no_hi, _ui_scale)

	IconLibrary.apply_plaque_button(undo_button, _icons.get_icon("btn_undo"), plaque_sz, "Undo", "Undo", "", no_hi, _ui_scale)
	IconLibrary.apply_plaque_button(menu_button, _icons.get_icon("btn_menu"), plaque_sz, "Menu", "Game Menu", "", no_hi, _ui_scale)
	undo_button.disabled = _ai_turn_active or not _engine.can_undo()

	var fab_px: int = clampi(int(roundf(38.0 * _ui_scale)), 28, 52)
	if _ai_turn_active:
		primary_fab.disabled = true
		IconLibrary.apply_grid_tile_button(primary_fab, _icons.get_icon("ic_hourglass"), fab_px, "AI...", "AI...", "Waiting for AI Rivals")
		return

	var next_act: Dictionary = _engine.get_next_pending_action(_human_nid)
	var act_kind: String = str(next_act.get("kind", "end_turn"))
	var act_lbl: String = str(next_act.get("label", "Turn"))
	var fab_ic_id: String = "btn_end_turn"
	var fab_txt_ic: String = "Turn"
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
			fab_ic_id = "ic_tech"
			fab_txt_ic = "Tech"
			fab_tip = "Choose Technology"
		"policy":
			fab_ic_id = "ic_policies"
			fab_txt_ic = "Policy"
			fab_tip = "Adopt New Policy"
		"dilemma":
			fab_ic_id = "ic_dilemma"
			fab_txt_ic = "Event"
			fab_tip = "Resolve Royal Council Event"
		"surrender":
			fab_ic_id = "ic_surrender"
			fab_txt_ic = "Envoy"
			fab_tip = "Answer Rival Surrender Envoy"
		"promote":
			fab_ic_id = "star"
			fab_txt_ic = "Promo"
			fab_tip = "Promote Veteran Unit"
		"victory":
			fab_ic_id = "ic_trophy"
			fab_txt_ic = "Victory"
			fab_tip = "View Victory Chronicle"
	IconLibrary.apply_grid_tile_button(primary_fab, _icons.get_icon(fab_ic_id), fab_px, fab_txt_ic, act_lbl, fab_tip)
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
	csb.bg_color = Color(0.13, 0.085, 0.05, 0.90)
	csb.border_color = Color(0.86, 0.70, 0.32, 0.85)
	csb.set_border_width_all(0)
	csb.border_width_bottom = 1
	csb.set_corner_radius_all(4)
	csb.content_margin_left = 8
	csb.content_margin_right = 8
	csb.content_margin_top = 2
	csb.content_margin_bottom = 2
	_co_entity_btn.add_theme_stylebox_override("normal", csb)
	var hsb: StyleBoxFlat = csb.duplicate() as StyleBoxFlat
	hsb.bg_color = Color(0.24, 0.15, 0.08, 0.95)
	_co_entity_btn.add_theme_stylebox_override("hover", hsb)
	_co_entity_btn.add_theme_stylebox_override("pressed", hsb)
	_co_entity_btn.add_theme_color_override("font_color", Color(0.98, 0.90, 0.62))
	if cb.is_valid():
		_co_entity_btn.pressed.connect(cb)
	_co_entity_btn.visible = not _drawer_collapsed


func show_buy_tile_context(city_id: String, cost_map: Dictionary) -> void:
	_hud_drawer.show_buy_tile_context(city_id, cost_map)


func show_tile_context(
	cell: Vector2i,
	selected_unit: Dictionary,
	selected_city: Dictionary,
	preview_move_cell: Vector2i = Vector2i(-1, -1),
	preview_move_cost: float = 0.0,
	preview_turns: int = 0
) -> void:
	_hud_drawer.show_tile_context(cell, selected_unit, selected_city, preview_move_cell, preview_move_cost, preview_turns)


func open_unit_inspect_modal(cell: Vector2i, focus_unit_id: String = "") -> void:
	_hud_promotion.open_unit_inspect_modal(cell, focus_unit_id)


func _build_versus_hp_bar(hp_before: int, hp_after: int, max_hp: int, is_attacker: bool) -> Control:
	return _hud_drawer._build_versus_hp_bar(hp_before, hp_after, max_hp, is_attacker)


func open_combat_preview_modal(preview: Dictionary, target_label: String, on_confirm: Callable) -> void:
	_hud_drawer.open_combat_preview_modal(preview, target_label, on_confirm)


func open_capture_decision_modal(city_id: String) -> void:
	_hud_city.open_capture_decision_modal(city_id)


func open_tech_modal(filter_tab: String = "tree", branch_filter: String = "all", restore_scroll: Vector2i = Vector2i(-1, -1)) -> void:
	_hud_tech_policy.open_tech_modal(filter_tab, branch_filter, restore_scroll)


func _build_tech_unlock_card(item: Dictionary, compact: bool, sc: float) -> PanelContainer:
	return _hud_tech_policy._build_tech_unlock_card(item, compact, sc)


func _populate_tech_inline_inspector(panel: PanelContainer, tech_id: String, branch_filter: String) -> void:
	_hud_tech_policy._populate_tech_inline_inspector(panel, tech_id, branch_filter)


func open_tech_detail_modal(tech_id: String, return_tab: String = "tree", return_branch: String = "all") -> void:
	_hud_tech_policy.open_tech_detail_modal(tech_id, return_tab, return_branch)


func open_policies_modal(filter_tab: String = "tree", branch_filter: String = "all", restore_scroll: Vector2i = Vector2i(-1, -1)) -> void:
	_hud_tech_policy.open_policies_modal(filter_tab, branch_filter, restore_scroll)


func open_policy_detail_modal(policy_id: String, return_tab: String = "tree", return_branch: String = "all") -> void:
	_hud_tech_policy.open_policy_detail_modal(policy_id, return_tab, return_branch)


func open_world_hub_modal(active_tab: String = "victory") -> void:
	_hud_diplomacy.open_world_hub_modal(active_tab)


func open_diplomacy_modal() -> void:
	open_world_hub_modal("diplomacy")


func open_victory_progress_modal() -> void:
	open_world_hub_modal("victory")


func open_turn_log_modal() -> void:
	open_world_hub_modal("log")


func open_empire_hub_modal(active_tab: String = "cities") -> void:
	_hud_promotion.open_empire_hub_modal(active_tab)


func open_empire_roster_modal(filter_tab: String = "cities") -> void:
	open_empire_hub_modal(filter_tab)


func open_resources_modal() -> void:
	open_empire_hub_modal("resources")


func open_system_menu_modal() -> void:
	_hud_system.open_system_menu_modal()


func open_save_load_modal() -> void:
	_hud_system.open_save_load_modal()


func _request_load_with_mod_check(spath: String) -> void:
	_hud_system._request_load_with_mod_check(spath)


func open_save_mod_mismatch_modal(spath: String, compat: Dictionary) -> void:
	_hud_system.open_save_mod_mismatch_modal(spath, compat)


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
	_hud_system.open_settings_modal()


func open_resume_recap_modal(from_system_menu: bool = false) -> void:
	_hud_system.open_resume_recap_modal(from_system_menu)


func open_dilemma_modal() -> void:
	_hud_system.open_dilemma_modal()


func open_surrender_offer_modal() -> void:
	_hud_system.open_surrender_offer_modal()


func show_rally_point_context(city_id: String) -> void:
	_hud_drawer.show_rally_point_context(city_id)


func open_auto_improve_modal(unit_id: String) -> void:
	_hud_drawer.open_auto_improve_modal(unit_id)


func open_governor_picker_modal(city_id: String, return_tab: String = "all", return_scroll_y: int = -1) -> void:
	_hud_city.open_governor_picker_modal(city_id, return_tab, return_scroll_y)


func open_promotion_modal(unit_id: String) -> void:
	_hud_promotion.open_promotion_modal(unit_id)


func open_city_production_modal(city_id: String, filter_tab: String = "all", restore_scroll_y: int = -1) -> void:
	_hud_city.open_city_production_modal(city_id, filter_tab, restore_scroll_y)


func open_city_item_detail_modal(
	city_id: String,
	item_type: String,
	item_id: String,
	return_tab: String = "all",
	is_already_built: bool = false
) -> void:
	_hud_city.open_city_item_detail_modal(city_id, item_type, item_id, return_tab, is_already_built)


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
	_hud_city._add_item_detail_actions(city_id, item_type, item_id, return_tab, is_already_built, is_currently_building, rush_cost, can_rush, curr_short, accent, saved_scroll_y)


func get_modal_scroll_y() -> int:
	if _pending_modal_scroll_frames > 0 and _pending_modal_scroll_y >= 0:
		return _pending_modal_scroll_y
	if modal_scroll != null:
		return modal_scroll.scroll_vertical
	return -1


func schedule_modal_scroll_restore(sy: int) -> void:
	if sy < 0 or modal_scroll == null:
		_pending_modal_scroll_y = -1
		_pending_modal_scroll_frames = 0
		return
	_pending_modal_scroll_y = sy
	_pending_modal_scroll_frames = 3
	modal_scroll.scroll_vertical = sy
	modal_scroll.set_deferred("scroll_vertical", sy)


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
	return _hud_city._make_production_grid_card(city_id, item_type, item_id, head_text, sub_text, rush_cost, can_rush, return_tab, is_active, is_wonder_card)


func open_market_modal(city_id: String) -> void:
	_hud_city.open_market_modal(city_id)


func open_victory_modal(active_tab: String = "summary", metric: String = "s") -> void:
	_hud_diplomacy.open_victory_modal(active_tab, metric)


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
	_pending_modal_scroll_y = -1
	_pending_modal_scroll_frames = 0
	_modal_back_stack.clear()
	_active_tree_scroll = null
	var was_half_sheet: bool = _modal_is_half_sheet
	if _modal_is_cinematic_fullscreen:
		_hud_modal_layout.configure_cinematic_fullscreen_layout(false)
	if _modal_is_half_sheet:
		_hud_modal_layout.configure_half_sheet_layout(false)
	if modal_close != null:
		modal_close.text = "✕"
		modal_close.tooltip_text = "Close"
	if modal_scroll != null:
		modal_scroll.scroll_vertical = 0
	modal_backdrop.visible = false
	_reset_modal_vertical_sizes()
	_position_toast_label()
	if was_half_sheet:
		city_sheet_camera_focus_requested.emit("", false)


func _configure_half_sheet_layout(is_half: bool) -> void:
	_hud_modal_layout.configure_half_sheet_layout(is_half)
	_position_toast_label()


func _setup_map_lenses_ui() -> void:
	if zoom_controls == null or hud_root == null:
		return
	_lens_button = Button.new()
	_lens_button.name = "MapLensButton"
	_lens_button.text = "Lens"
	_lens_button.tooltip_text = "Map Lenses (Resources, Threat Range, Trade Network)"
	_lens_button.custom_minimum_size = Vector2(58, 58)
	_lens_button.add_theme_font_size_override("font_size", 10)
	_lens_button.add_theme_constant_override("v_separation", 0)
	_lens_button.clip_text = true
	_lens_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_lens_button.pressed.connect(toggle_lens_popover)
	zoom_controls.add_child(_lens_button)
	zoom_controls.move_child(_lens_button, 0)

	_lens_popover = PanelContainer.new()
	_lens_popover.name = "MapLensPopover"
	_lens_popover.clip_contents = true
	_lens_popover.visible = false
	_lens_popover.mouse_filter = Control.MOUSE_FILTER_STOP
	var lsb: StyleBoxFlat = StyleBoxFlat.new()
	lsb.bg_color = Color(0.11, 0.075, 0.045, 0.95)
	lsb.border_color = Color(0.86, 0.70, 0.32, 0.85)
	lsb.set_border_width_all(0)
	lsb.border_width_left = 2
	lsb.border_width_bottom = 1
	lsb.set_corner_radius_all(8)
	lsb.set_content_margin_all(8)
	_lens_popover.add_theme_stylebox_override("panel", lsb)
	var modal_idx: int = modal_backdrop.get_index() if modal_backdrop != null else hud_root.get_child_count()
	hud_root.add_child(_lens_popover)
	hud_root.move_child(_lens_popover, maxi(0, modal_idx - 1))


func is_lens_popover_open() -> bool:
	return _lens_popover != null and _lens_popover.visible


func close_lens_popover() -> void:
	if _lens_popover != null:
		_lens_popover.visible = false


func get_active_lens() -> String:
	return _active_lens


func _refresh_lens_button_visual() -> void:
	if _lens_button == null:
		return
	var lens_defs: Dictionary = {
		"normal": ["sight", "Lens", "Lens"],
		"resources": ["ic_gem", "Res", "Res"],
		"threat": ["attack", "Threat", "Threat"],
		"trade": ["ic_caravan", "Trade", "Trade"],
		"stability": ["ic_dilemma", "Stab", "Stab"],
	}
	var entry: Array = lens_defs.get(_active_lens, ["sight", "Lens", "Lens"]) as Array
	var tex: Texture2D = _icons.get_icon(str(entry[0]))
	IconLibrary.apply_grid_tile_button(_lens_button, tex, clampi(int(roundf(26.0 * _ui_scale)), 20, 36), str(entry[1]), str(entry[2]), "Map Lenses (Resources, Threat Range, Trade Network)")
	var r_lens: Ruleset = _engine.ruleset if _engine != null else null
	UITheme.style_cartouche_coin_button(_lens_button, _active_lens != "normal", r_lens)


func set_active_lens(lens_id: String) -> void:
	_active_lens = lens_id
	_refresh_lens_button_visual()
	map_lens_changed.emit(lens_id)
	close_lens_popover()


func toggle_lens_popover() -> void:
	if _lens_popover == null:
		return
	if _lens_popover.visible:
		_lens_popover.visible = false
		return
	close_yield_popover()
	for c: Node in _lens_popover.get_children():
		_lens_popover.remove_child(c)
		c.queue_free()
	var sc: float = _ui_scale
	var accent: Color = _engine.ruleset.get_theme_color("accent", Color(0.95, 0.76, 0.12)) if _engine != null else Color(0.95, 0.76, 0.12)
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	var lenses: Array = [
		["normal", "Normal", "btn_buy_tile", "Default atlas map view"],
		["resources", "Resources", "ic_gem", "Highlight improved (green) & unimproved (gold) resources"],
		["threat", "Threat", "attack", "Show visible enemy unit & city attack ranges (respects fog)"],
		["trade", "Trade", "ic_caravan", "Highlight trade corridors & met partner cities"],
	]
	if _engine != null and _engine.state != null and _engine.state.is_mechanic_enabled("stability", _engine.ruleset, false):
		lenses.append(["stability", "Stability", "ic_dilemma", "Highlight city stability bands (Golden / Stable / Unrest)"])
	var lic_px: int = clampi(int(roundf(18.0 * sc)), 14, 24)
	for ld: Array in lenses:
		var lid: String = str(ld[0])
		var b: Button = Button.new()
		b.name = "LensChip_" + lid
		var lbl_l: String = ("● " if _active_lens == lid else "") + str(ld[1])
		IconLibrary.apply_button_icon(b, _icons.get_icon(str(ld[2])), lic_px, lbl_l, lbl_l, str(ld[3]))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(roundf(138.0 * sc), roundf(36.0 * sc))
		b.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * sc)), 11, 19))
		if _active_lens == lid:
			UITheme.style_primary_button(b, accent)
		b.pressed.connect(func() -> void: set_active_lens(lid))
		vb.add_child(b)
	_lens_popover.add_child(vb)
	var vp: Vector2 = get_viewport().get_visible_rect().size if (is_inside_tree() and get_viewport() != null) else Vector2(1280.0, 720.0)
	if vp.x <= 100.0 or vp.y <= 100.0:
		vp = Vector2(1280.0, 720.0)
	var pop_w: float = minf(roundf(164.0 * sc), maxf(132.0, vp.x - 24.0))
	UITheme.enforce_tree_text_wrapping(_lens_popover, maxf(110.0, pop_w - 16.0))
	var measured_h: float = ceilf(_lens_popover.get_combined_minimum_size().y)
	var pop_h: float = clampf(maxf(float(lenses.size()) * roundf(41.0 * sc) + 18.0, measured_h), 80.0, maxf(100.0, vp.y - 90.0))
	var anchor_r: Rect2 = _lens_button.get_global_rect() if (_lens_button != null and _lens_button.is_visible_in_tree()) else Rect2(vp.x - 74.0, vp.y * 0.34, 58.0, 58.0)
	var px: float = clampf(anchor_r.position.x - pop_w - 8.0, 12.0, maxf(12.0, vp.x - pop_w - 12.0))
	var py: float = clampf(anchor_r.position.y, 70.0, maxf(70.0, vp.y - pop_h - 16.0))
	_lens_popover.position = Vector2(px, py)
	_lens_popover.size = Vector2(pop_w, pop_h)
	UITheme.clamp_control_to_viewport(_lens_popover, vp, _safe_insets, 12.0)
	_lens_popover.visible = true


## Centralized Temporary Icon Registry (easy 1-spot swap to hand-inked sprites later!)
func _yield_icon(r: Ruleset, yid: String) -> String:
	return _hud_modal_layout._yield_icon(r, yid)


func _focus_icon(focus: String) -> String:
	return _hud_modal_layout._focus_icon(focus)


func _building_icon(r: Ruleset, bid: String, bdef: Dictionary) -> String:
	return _hud_modal_layout._building_icon(r, bid, bdef)


func _unit_icon(udef: Dictionary) -> String:
	return _hud_modal_layout._unit_icon(udef)


func _improvement_icon(iid: String, idef: Dictionary) -> String:
	return _hud_modal_layout._improvement_icon(iid, idef)


func _format_yield_icons(r: Ruleset, ydict: Dictionary) -> String:
	return _hud_modal_layout._format_yield_icons(r, ydict)


func _describe_building_effects_short(r: Ruleset, bdef: Dictionary) -> String:
	return _hud_modal_layout._describe_building_effects_short(r, bdef)


func _format_yield_line(r: Ruleset, ydict: Dictionary) -> String:
	return _hud_modal_layout._format_yield_line(r, ydict)


func _format_prod_item_name(r: Ruleset, prod: Dictionary) -> String:
	return _hud_modal_layout._format_prod_item_name(r, prod)


func _describe_building_effects(r: Ruleset, bdef: Dictionary) -> String:
	return _hud_modal_layout._describe_building_effects(r, bdef)


func _describe_tech_unlocks(r: Ruleset, tech_id: String) -> String:
	return _hud_modal_layout._describe_tech_unlocks(r, tech_id)


func _describe_yield_dict(r: Ruleset, ydict: Dictionary) -> String:
	return _hud_modal_layout._describe_yield_dict(r, ydict)


func _describe_yield_deltas_compact(r: Ruleset, ydict: Dictionary) -> String:
	return _hud_modal_layout._describe_yield_deltas_compact(r, ydict)


func _make_labeled_progress_bar(stored: int, total: int, label_text: String, fill_col: Color) -> ProgressBar:
	return _hud_modal_layout._make_labeled_progress_bar(stored, total, label_text, fill_col)


func _get_production_progress_info(st: GameState, r: Ruleset, city: Dictionary, cy: Dictionary) -> Dictionary:
	return _hud_modal_layout._get_production_progress_info(st, r, city, cy)


func _format_ability_readable(r: Ruleset, raw_ab: String) -> String:
	return _hud_modal_layout._format_ability_readable(r, raw_ab)


func _format_promotion_stat_short(r: Ruleset, pdef: Dictionary) -> String:
	return _hud_modal_layout._format_promotion_stat_short(r, pdef)


func _format_unit_promotions_compact(r: Ruleset, unit: Dictionary) -> String:
	return _hud_modal_layout._format_unit_promotions_compact(r, unit)


func _format_unit_promotions_detailed(r: Ruleset, unit: Dictionary) -> PackedStringArray:
	return _hud_modal_layout._format_unit_promotions_detailed(r, unit)


func _auto_unit_description(udef: Dictionary, cls_str: String) -> String:
	return _hud_modal_layout._auto_unit_description(udef, cls_str)


func _add_modal_card(title: String, body: String, bg_col: Color, border_col: Color, lead_ctrl: Control = null) -> void:
	_hud_modal_layout._add_modal_card(title, body, bg_col, border_col, lead_ctrl)


func _estimate_button_height(btn: Button, avail_w: float) -> float:
	return _hud_modal_layout._estimate_button_height(btn, avail_w)


func _estimate_compact_modal_height(inner_w: float) -> float:
	return _hud_modal_layout._estimate_compact_modal_height(inner_w)


func _preseed_modal_autowrap_widths(node: Node, avail_w: float) -> void:
	_hud_modal_layout._preseed_modal_autowrap_widths(node, avail_w)


func _reset_modal_vertical_sizes() -> void:
	_hud_modal_layout._reset_modal_vertical_sizes()


func _configure_modal_layout(is_compact: bool, compact_w: float = 680.0) -> void:
	_hud_modal_layout._configure_modal_layout(is_compact, compact_w)


func _enforce_modal_viewport_bounds(epoch: int = -1, pass_idx: int = 0) -> void:
	_hud_modal_layout._enforce_modal_viewport_bounds(epoch, pass_idx)


func _clear_modal(title: String, back_cb: Callable = Callable()) -> void:
	_hud_modal_layout._clear_modal(title, back_cb)


func _add_modal_info(text: String) -> void:
	_hud_modal_layout._add_modal_info(text)


func _add_modal_button(text: String, cb: Callable) -> Button:
	return _hud_modal_layout._add_modal_button(text, cb)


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
		# H4 Sculpted Square Walnut & Hammered-Brass Riveted Action Plaque with centered IconBay + auto-fit Nameplate
		var min_dp: float = UITheme.dp_to_px(44.0, vp_h)
		var tile_sz: float = maxf(min_dp, roundf(68.0 * _ui_scale))
		btn.custom_minimum_size = Vector2(tile_sz, tile_sz)
		btn.add_theme_font_size_override("font_size", clampi(int(roundf(11.5 * _ui_scale)), 9, 16))
		btn.add_theme_constant_override("v_separation", 0)
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var cap_lbl: String = text if text_with_icon == "__KEEP__" else text_with_icon
		var act_px: int = clampi(int(roundf(30.0 * _ui_scale)), 22, 40)
		IconLibrary.apply_grid_tile_button(btn, ic_tex, act_px, cap_lbl, text, final_tip)
		UITheme.style_cartouche_coin_button(btn, is_primary and not is_disabled, r)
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
		var max_cols_fit: int = clampi(int(floorf((vp_sz.x - sl - sr - roundf(410.0 * _ui_scale)) / (tile_w + 6.0))), 2, 5)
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
