extends Control
## Customizable Match Setup & Main Menu for Modciv Alpha v0.2.

@onready var background_rect: ColorRect = $Background
@onready var title_label: Label = %Title
@onready var subtitle_label: Label = %Subtitle
@onready var nation_lbl: Label = %NationLbl
@onready var active_mods_label: Label = %ActiveModsLabel
@onready var nation_option: OptionButton = %NationOption
@onready var size_option: OptionButton = %SizeOption
@onready var ai_option: OptionButton = %AIOption
@onready var skill_option: OptionButton = %SkillOption
@onready var handicap_option: OptionButton = %HandicapOption
@onready var speed_option: OptionButton = %SpeedOption
@onready var turn_limit_option: OptionButton = %TurnLimitOption
@onready var play_button: Button = %PlayButton
@onready var continue_button: Button = %ContinueButton
@onready var mods_button: Button = %ModsButton
@onready var quit_button: Button = %QuitButton

var _nation_ids: Array[String] = []
const MAP_SIZES: Array[Vector2i] = [
	Vector2i(16, 12),
	Vector2i(22, 16),
	Vector2i(28, 20),
	Vector2i(34, 22),
]
const AI_SKILLS: Array[String] = ["novice", "standard", "tactical"]
const AI_HANDICAPS: Array[int] = [0, 20, 40]
const SPEED_MULTS: Array[float] = [0.6, 1.0, 1.6]
const TURN_LIMITS: Array[int] = [0, 50, 100, 150]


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
	subtitle_label.text = "Alpha v0.2.1  •  " + str(r.theme.get("subtitle", "Hex 4X Strategy"))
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
	size_option.add_item("Tiny Duel (16 x 12)")
	size_option.add_item("Small (22 x 16)")
	size_option.add_item("Medium (28 x 20)")
	size_option.add_item("Large (34 x 22)")
	size_option.selected = 1

	ai_option.clear()
	var max_ai: int = maxi(1, mini(6, _nation_ids.size() - 1))
	for i: int in range(1, max_ai + 1):
		ai_option.add_item("%d AI %s" % [i, "Rival" if i == 1 else "Rivals"])
	ai_option.selected = mini(2, ai_option.item_count - 1)

	skill_option.clear()
	skill_option.add_item("Novice (Relaxed)")
	skill_option.add_item("Standard (Balanced, No Cheats)")
	skill_option.add_item("Tactical (Focus Fire & Siege, No Cheats)")
	skill_option.selected = 1

	handicap_option.clear()
	handicap_option.add_item("None — 0% Fair Play")
	handicap_option.add_item("Rival Advantage (+20% Yields)")
	handicap_option.add_item("Emperor Advantage (+40% Yields)")
	handicap_option.selected = 0

	speed_option.clear()
	speed_option.add_item("Blitz (0.6x Fast Pacing)")
	speed_option.add_item("Standard (1.0x Balanced)")
	speed_option.add_item("Marathon (1.6x Epic)")
	speed_option.selected = 1

	turn_limit_option.clear()
	turn_limit_option.add_item("Endless (No Turn Limit)")
	turn_limit_option.add_item("50 Turns (Quick Match)")
	turn_limit_option.add_item("100 Turns (Standard Cap)")
	turn_limit_option.add_item("150 Turns (Long Cap)")
	turn_limit_option.selected = 0

	continue_button.disabled = not AppState.has_autosave()


func _on_play_pressed() -> void:
	var nation_id: String = _nation_ids[nation_option.selected] if (nation_option.selected >= 0 and nation_option.selected < _nation_ids.size()) else ""
	var map_sz: Vector2i = MAP_SIZES[clampi(size_option.selected, 0, MAP_SIZES.size() - 1)]
	var ai_count: int = clampi(ai_option.selected + 1, 1, maxi(1, _nation_ids.size() - 1))
	var match_cfg: Dictionary = {
		"ai_skill": AI_SKILLS[clampi(skill_option.selected, 0, AI_SKILLS.size() - 1)],
		"ai_handicap_pct": AI_HANDICAPS[clampi(handicap_option.selected, 0, AI_HANDICAPS.size() - 1)],
		"speed_multiplier": SPEED_MULTS[clampi(speed_option.selected, 0, SPEED_MULTS.size() - 1)],
		"turn_limit": TURN_LIMITS[clampi(turn_limit_option.selected, 0, TURN_LIMITS.size() - 1)],
	}
	AppState.start_new_game(nation_id, map_sz.x, map_sz.y, 0, ai_count, match_cfg)
	get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")


func _on_continue_pressed() -> void:
	if AppState.load_saved_game():
		get_tree().change_scene_to_file("res://src/ui/game_scene.tscn")


func _on_mods_pressed() -> void:
	get_tree().change_scene_to_file("res://src/ui/mods_screen.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()
