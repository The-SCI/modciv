extends Node
## Global Autoload managing the active ModManager, compiled Ruleset, SimulationEngine,
## and local JSON save files.

const SAVE_DIR: String = "user://saves"
const AUTOSAVE_PATH: String = "user://saves/autosave.json"
const SETTINGS_PATH: String = "user://modciv_settings.json"

var mod_manager: ModManager
var ruleset: Ruleset
var engine: SimulationEngine
var show_resume_recap_on_enter: bool = false
var user_settings: Dictionary = {
	"sfx_enabled": true,
	"two_tap_move": true,
	"strict_undo": false,
	"ui_scale": 1.0,
}


func _ready() -> void:
	load_settings()
	mod_manager = ModManager.new()
	reload_mods()


func get_setting(key: String, default_val: Variant = false) -> Variant:
	return user_settings.get(key, default_val)


func get_ui_scale() -> float:
	return clampf(float(user_settings.get("ui_scale", 1.0)), 0.85, 1.40)


func set_setting(key: String, value: Variant) -> void:
	user_settings[key] = value
	if key == "strict_undo" and engine != null:
		engine.strict_undo = bool(value)
	save_settings()


func load_settings(path: String = SETTINGS_PATH) -> void:
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		for k: Variant in (parsed as Dictionary).keys():
			user_settings[str(k)] = (parsed as Dictionary)[k]


func save_settings(path: String = SETTINGS_PATH) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(user_settings, "\t"))
		f.close()


func reload_mods() -> void:
	mod_manager.refresh_mods()
	ruleset = mod_manager.compile_active_ruleset()


func start_new_game(
	human_nation_id: String,
	map_width: int = 24,
	map_height: int = 16,
	seed_value: int = 0,
	ai_count: int = 3,
	match_config: Dictionary = {}
) -> void:
	if seed_value == 0:
		seed_value = int(Time.get_unix_time_from_system()) % 999999 + 1
	var wrap_x: bool = bool(match_config.get("wrap_x", true))
	engine = SimulationEngine.new(ruleset)
	engine.strict_undo = bool(get_setting("strict_undo", false))
	engine.new_game(map_width, map_height, seed_value, human_nation_id, ai_count, wrap_x, match_config)
	show_resume_recap_on_enter = false
	save_current_game()


func has_autosave() -> bool:
	return FileAccess.file_exists(AUTOSAVE_PATH)


func get_autosave_summary(path: String = AUTOSAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return {}
	var d: Dictionary = parsed as Dictionary
	var turn_num: int = int(d.get("turn", 1))
	var nation_name: String = ""
	var nations_d: Dictionary = d.get("nations", {}) as Dictionary
	for k: Variant in nations_d.keys():
		var nd: Dictionary = nations_d[k] as Dictionary
		if not bool(nd.get("is_ai", false)):
			nation_name = str(nd.get("name", str(k)))
			break
	return {
		"turn": turn_num,
		"nation_name": nation_name,
		"map_type": str(d.get("map_type", "continents")),
	}


func save_current_game(path: String = AUTOSAVE_PATH) -> bool:
	if engine == null or engine.state == null:
		return false
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(engine.save_to_json_string())
	f.close()
	return true


func load_saved_game(path: String = AUTOSAVE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var text: String = FileAccess.get_file_as_string(path)
	engine = SimulationEngine.new(ruleset)
	engine.strict_undo = bool(get_setting("strict_undo", false))
	var ok: bool = engine.load_from_json_string(text)
	if ok:
		show_resume_recap_on_enter = true
	return ok
