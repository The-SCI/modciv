extends Control
## Main Menu screen dynamically styled by the active Ruleset theme (supports Total Conversions).

@onready var background_rect: ColorRect = $Background
@onready var title_label: Label = $Center/Card/Margin/VBox/Title
@onready var subtitle_label: Label = $Center/Card/Margin/VBox/Subtitle
@onready var nation_lbl: Label = $Center/Card/Margin/VBox/SetupGrid/NationLbl
@onready var active_mods_label: Label = %ActiveModsLabel
@onready var nation_option: OptionButton = %NationOption
@onready var size_option: OptionButton = %SizeOption
@onready var seed_input: LineEdit = %SeedInput
@onready var quick_demo_button: Button = %QuickDemoButton
@onready var new_game_button: Button = %NewGameButton
@onready var continue_button: Button = %ContinueButton
@onready var mods_button: Button = %ModsButton
@onready var quit_button: Button = %QuitButton

var _nation_ids: Array[String] = []
const MAP_SIZES: Array[Vector2i] = [
	Vector2i(20, 14),
	Vector2i(26, 18),
	Vector2i(34, 22),
]


func _ready() -> void:
	quick_demo_button.pressed.connect(_on_quick_demo_pressed)
	new_game_button.pressed.connect(_on_new_game_pressed)
	continue_button.pressed.connect(_on_continue_pressed)
	mods_button.pressed.connect(_on_mods_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

	if OS.has_feature("web"):
		quit_button.visible = false

	_apply_theme_and_options()


func _apply_theme_and_options() -> void:
	var r: Ruleset = AppState.ruleset
	background_rect.color = r.get_theme_color("background", Color(0.059, 0.090, 0.141))
	title_label.text = str(r.theme.get("title", "MODCIV"))
	title_label.add_theme_color_override("font_color", r.get_theme_color("accent", Color(0.98, 0.80, 0.08)))
	subtitle_label.text = str(r.theme.get("subtitle", "4X Empire Strategy — 100% Data-Driven & Moddable"))
	nation_lbl.text = r.get_term("nation", "Civilization")

	var mod_names: PackedStringArray = PackedStringArray()
	for m: Dictionary in r.loaded_mods:
		mod_names.append(str(m.get("name", m.get("id", "mod"))))
	active_mods_label.text = "Pre-Alpha v0.1  •  Ruleset: " + " + ".join(mod_names)

	nation_option.clear()
	_nation_ids.clear()
	var keys: Array[String] = []
	for k: Variant in r.nations.keys():
		keys.append(str(k))
	keys.sort()
	for nid: String in keys:
		var ndef: Dictionary = r.get_nation(nid)
		var sp_def: Dictionary = r.get_nation_species(nid)
		var sp_suffix: String = (" [%s]" % str(sp_def.get("name", ""))) if not sp_def.is_empty() else ""
		_nation_ids.append(nid)
		nation_option.add_item("%s — %s%s" % [str(ndef.get("name", nid)), str(ndef.get("leader", "")), sp_suffix])

	size_option.clear()
	size_option.add_item("Small (20x14)")
	size_option.add_item("Standard (26x18)")
	size_option.add_item("Large (34x22)")
	size_option.selected = 0

	continue_button.disabled = not AppState.has_autosave()


func _on_quick_demo_pressed() -> void:
	var nation_id: String = _nation_ids[nation_option.selected] if (nation_option.selected >= 0 and nation_option.selected < _nation_ids.size()) else ""
	var ai_count: int = mini(3, maxi(1, _nation_ids.size() - 1))
	AppState.start_new_game(nation_id, 20, 14, 2026, ai_count)
	get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")


func _on_new_game_pressed() -> void:
	var nation_id: String = _nation_ids[nation_option.selected] if (nation_option.selected >= 0 and nation_option.selected < _nation_ids.size()) else ""
	var map_sz: Vector2i = MAP_SIZES[clampi(size_option.selected, 0, MAP_SIZES.size() - 1)]
	var seed_text: String = seed_input.text.strip_edges()
	var seed_val: int = int(seed_text) if seed_text.is_valid_int() else 0
	var ai_count: int = mini(3, maxi(1, _nation_ids.size() - 1))
	AppState.start_new_game(nation_id, map_sz.x, map_sz.y, seed_val, ai_count)
	get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")


func _on_continue_pressed() -> void:
	if AppState.load_saved_game():
		get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")


func _on_mods_pressed() -> void:
	get_tree().change_scene_to_file("res://src/ui/mods_screen.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()
