extends Control
## Clean, responsive Main Menu for Modciv Pre-Alpha.

@onready var background_rect: ColorRect = $Background
@onready var title_label: Label = %Title
@onready var subtitle_label: Label = %Subtitle
@onready var nation_lbl: Label = %NationLbl
@onready var active_mods_label: Label = %ActiveModsLabel
@onready var nation_option: OptionButton = %NationOption
@onready var size_option: OptionButton = %SizeOption
@onready var play_button: Button = %PlayButton
@onready var continue_button: Button = %ContinueButton
@onready var mods_button: Button = %ModsButton
@onready var quit_button: Button = %QuitButton

var _nation_ids: Array[String] = []
const MAP_SIZES: Array[Vector2i] = [
	Vector2i(18, 12),
	Vector2i(24, 16),
	Vector2i(30, 20),
]


func _ready() -> void:
	play_button.pressed.connect(_on_play_pressed)
	continue_button.pressed.connect(_on_continue_pressed)
	mods_button.pressed.connect(_on_mods_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

	if OS.has_feature("web") or OS.has_feature("android"):
		quit_button.visible = false

	_apply_theme_and_options()


func _apply_theme_and_options() -> void:
	var r: Ruleset = AppState.ruleset
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	theme = UITheme.create_theme(accent)
	UITheme.style_primary_button(play_button, accent)

	background_rect.color = r.get_theme_color("background", Color(0.059, 0.090, 0.141))
	title_label.text = str(r.theme.get("title", "MODCIV"))
	title_label.add_theme_color_override("font_color", accent)
	subtitle_label.text = "Pre-Alpha v0.1.1  •  " + str(r.theme.get("subtitle", "Hex 4X Strategy"))
	nation_lbl.text = r.get_term("nation", "Civilization")

	var mod_names: PackedStringArray = PackedStringArray()
	for m: Dictionary in r.loaded_mods:
		mod_names.append(str(m.get("name", m.get("id", "mod"))))
	active_mods_label.text = "Active Ruleset: " + " + ".join(mod_names)

	nation_option.clear()
	_nation_ids.clear()
	var keys: Array[String] = []
	for k: Variant in r.nations.keys():
		keys.append(str(k))
	keys.sort()
	for nid: String in keys:
		var ndef: Dictionary = r.get_nation(nid)
		_nation_ids.append(nid)
		nation_option.add_item("%s (%s)" % [str(ndef.get("name", nid)), str(ndef.get("leader", ""))])
	if nation_option.item_count > 0:
		nation_option.selected = 0

	size_option.clear()
	size_option.add_item("Small (18 x 12)")
	size_option.add_item("Medium (24 x 16)")
	size_option.add_item("Large (30 x 20)")
	size_option.selected = 0

	continue_button.disabled = not AppState.has_autosave()


func _on_play_pressed() -> void:
	var nation_id: String = _nation_ids[nation_option.selected] if (nation_option.selected >= 0 and nation_option.selected < _nation_ids.size()) else ""
	var map_sz: Vector2i = MAP_SIZES[clampi(size_option.selected, 0, MAP_SIZES.size() - 1)]
	var ai_count: int = mini(3, maxi(1, _nation_ids.size() - 1))
	AppState.start_new_game(nation_id, map_sz.x, map_sz.y, 0, ai_count)
	get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")


func _on_continue_pressed() -> void:
	if AppState.load_saved_game():
		get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")


func _on_mods_pressed() -> void:
	get_tree().change_scene_to_file("res://src/ui/mods_screen.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()
