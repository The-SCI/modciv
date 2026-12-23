extends Node
## Global Autoload managing the active ModManager, compiled Ruleset, SimulationEngine,
## user settings, named manual save slots, and 3-turn rolling autosave history.

const SAVE_DIR: String = "user://saves"
const AUTOSAVE_PATH: String = "user://saves/autosave.json"
const AUTOSAVE_PREV_1_PATH: String = "user://saves/autosave_prev_1.json"
const AUTOSAVE_PREV_2_PATH: String = "user://saves/autosave_prev_2.json"
const MANUAL_SLOT_IDS: Array[String] = ["slot_1", "slot_2", "slot_3", "slot_4"]
const SETTINGS_PATH: String = "user://modciv_settings.json"

var mod_manager: ModManager
var ruleset: Ruleset
var engine: SimulationEngine
var show_resume_recap_on_enter: bool = false
var start_guided_tutorial_on_enter: bool = false
var user_settings: Dictionary = {
	"sfx_enabled": true,
	"haptics_enabled": true,
	"two_tap_move": true,
	"strict_undo": false,
	"ui_scale": 1.0,
	"ai_turn_speed": "normal",
	"guided_tutorial_completed": false,
	"hud_color_preset": "lapis",
	"hud_custom_color": "#1d3f73",
	"map_grid_mode": "subtle",
}
var last_haptic_ms: int = 0
var haptic_trigger_count: int = 0


func _ready() -> void:
	load_settings()
	mod_manager = ModManager.new()
	reload_mods()


func get_setting(key: String, default_val: Variant = false) -> Variant:
	return user_settings.get(key, default_val)


func get_ui_scale() -> float:
	return clampf(float(user_settings.get("ui_scale", 1.0)), 0.85, 1.40)


func trigger_haptic(duration_ms: int = 12, amplitude: float = 0.5) -> bool:
	if not bool(get_setting("haptics_enabled", true)):
		return false
	var clamped_ms: int = clampi(duration_ms, 5, 80)
	last_haptic_ms = clamped_ms
	haptic_trigger_count += 1
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		Input.vibrate_handheld(clamped_ms, clampf(amplitude, 0.1, 1.0))
	return true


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
	start_guided_tutorial_on_enter = false
	save_current_game(AUTOSAVE_PATH, false)


func start_guided_tutorial_game(human_nation_id: String = "") -> void:
	var chosen_nid: String = human_nation_id
	if chosen_nid.is_empty() or not ruleset.nations.has(chosen_nid):
		if ruleset.nations.has("aurelia"):
			chosen_nid = "aurelia"
		elif not ruleset.nations.is_empty():
			var nkeys: Array[String] = []
			for k: Variant in ruleset.nations.keys():
				nkeys.append(str(k))
			nkeys.sort()
			chosen_nid = nkeys[0]
	var ai_cnt: int = mini(2, maxi(1, ruleset.nations.size() - 1))
	start_new_game(chosen_nid, 18, 12, 202604, ai_cnt, {
		"ai_skill": "novice",
		"ai_handicap_pct": 0,
		"speed_multiplier": 1.0,
		"turn_limit": 0,
		"map_type": "continents",
		"resource_density": "standard",
		"wrap_x": true,
		"enable_ruins": true,
		"enable_raiders": true,
	})
	start_guided_tutorial_on_enter = true


func has_autosave() -> bool:
	return FileAccess.file_exists(AUTOSAVE_PATH)


func has_any_save() -> bool:
	if has_autosave() or FileAccess.file_exists(AUTOSAVE_PREV_1_PATH) or FileAccess.file_exists(AUTOSAVE_PREV_2_PATH):
		return true
	for sid: String in MANUAL_SLOT_IDS:
		if FileAccess.file_exists(get_slot_path(sid)):
			return true
	return false


func get_slot_path(slot_id: String, save_dir: String = SAVE_DIR) -> String:
	return save_dir.path_join(slot_id + ".json")


func get_autosave_summary(path: String = AUTOSAVE_PATH) -> Dictionary:
	return get_save_metadata(path)


func get_save_metadata(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return {}
	var d: Dictionary = parsed as Dictionary
	var turn_num: int = int(d.get("turn", 1))
	var nation_name: String = ""
	var human_nid: String = ""
	var nations_d: Dictionary = d.get("nations", {}) as Dictionary
	for k: Variant in nations_d.keys():
		var nd: Dictionary = nations_d[k] as Dictionary
		if not bool(nd.get("is_ai", false)) and not bool(nd.get("is_raider", false)):
			human_nid = str(k)
			nation_name = str(nd.get("name", str(k)))
			break
	var city_cnt: int = 0
	var cities_d: Dictionary = d.get("cities", {}) as Dictionary
	for ck: Variant in cities_d.keys():
		var cd: Dictionary = cities_d[ck] as Dictionary
		if str(cd.get("nation_id", "")) == human_nid:
			city_cnt += 1
	var meta: Dictionary = d.get("_save_meta", {}) as Dictionary
	var mod_ids: PackedStringArray = PackedStringArray()
	for mv: Variant in d.get("active_mod_ids", []):
		mod_ids.append(str(mv))
	return {
		"path": path,
		"turn": turn_num,
		"nation_name": nation_name,
		"city_count": city_cnt,
		"map_type": str(d.get("map_type", "continents")),
		"map_size": "%dx%d" % [int(d.get("map_width", 22)), int(d.get("map_height", 16))],
		"mods": ", ".join(mod_ids),
		"label": str(meta.get("label", "")),
		"saved_at": str(meta.get("saved_at", "")),
	}


func list_save_entries(save_dir: String = SAVE_DIR) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var auto_defs: Array = [
		["autosave", "⚡ Latest Autosave", save_dir.path_join("autosave.json")],
		["autosave_prev_1", "⏪ Autosave (-1 Turn)", save_dir.path_join("autosave_prev_1.json")],
		["autosave_prev_2", "⏪ Autosave (-2 Turns)", save_dir.path_join("autosave_prev_2.json")],
	]
	for ad: Array in auto_defs:
		var p: String = str(ad[2])
		var meta: Dictionary = get_save_metadata(p)
		entries.append({
			"id": str(ad[0]),
			"slot_id": str(ad[0]),
			"kind": "autosave",
			"title": str(ad[1]),
			"path": p,
			"is_autosave": true,
			"exists": not meta.is_empty(),
			"turn": int(meta.get("turn", 0)),
			"nation_name": str(meta.get("nation_name", "")),
			"city_count": int(meta.get("city_count", 0)),
			"map_size": str(meta.get("map_size", "")),
			"saved_at": str(meta.get("saved_at", "")),
			"meta": meta,
		})
	for i: int in range(MANUAL_SLOT_IDS.size()):
		var sid: String = MANUAL_SLOT_IDS[i]
		var p: String = get_slot_path(sid, save_dir)
		var meta: Dictionary = get_save_metadata(p)
		entries.append({
			"id": sid,
			"slot_id": sid,
			"kind": "manual",
			"title": "💾 Save Slot %d" % (i + 1),
			"path": p,
			"is_autosave": false,
			"exists": not meta.is_empty(),
			"turn": int(meta.get("turn", 0)),
			"nation_name": str(meta.get("nation_name", "")),
			"city_count": int(meta.get("city_count", 0)),
			"map_size": str(meta.get("map_size", "")),
			"saved_at": str(meta.get("saved_at", "")),
			"meta": meta,
		})
	return entries


func _rotate_rolling_autosaves(save_dir: String = SAVE_DIR) -> void:
	var p0: String = save_dir.path_join("autosave.json")
	var p1: String = save_dir.path_join("autosave_prev_1.json")
	var p2: String = save_dir.path_join("autosave_prev_2.json")
	if not FileAccess.file_exists(p0):
		return
	# Only rotate if the incoming turn differs from the existing autosave turn (avoid clobbering history on mid-turn saves)
	var old_meta: Dictionary = get_save_metadata(p0)
	if engine != null and engine.state != null and int(old_meta.get("turn", -1)) == engine.state.turn:
		return
	if FileAccess.file_exists(p1):
		var raw1: String = FileAccess.get_file_as_string(p1)
		var f2: FileAccess = FileAccess.open(p2, FileAccess.WRITE)
		if f2 != null:
			f2.store_string(raw1)
			f2.close()
	var raw0: String = FileAccess.get_file_as_string(p0)
	var f1: FileAccess = FileAccess.open(p1, FileAccess.WRITE)
	if f1 != null:
		f1.store_string(raw0)
		f1.close()


func save_current_game(path: String = AUTOSAVE_PATH, rotate_history: bool = true, custom_label: String = "") -> bool:
	if engine == null or engine.state == null:
		return false
	var target_dir: String = path.get_base_dir()
	DirAccess.make_dir_recursive_absolute(target_dir)
	if rotate_history and path.get_file() == "autosave.json":
		_rotate_rolling_autosaves(target_dir)
	var payload: Dictionary = engine.state.to_dict()
	payload["_save_meta"] = {
		"label": custom_label,
		"saved_at": Time.get_datetime_string_from_system(false, true),
	}
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true


func save_to_slot(slot_id: String, custom_label: String = "", save_dir: String = SAVE_DIR) -> bool:
	return save_current_game(get_slot_path(slot_id, save_dir), false, custom_label)


func load_saved_game(path: String = AUTOSAVE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var text: String = FileAccess.get_file_as_string(path)
	engine = SimulationEngine.new(ruleset)
	engine.strict_undo = bool(get_setting("strict_undo", false))
	var ok: bool = engine.load_from_json_string(text)
	if ok:
		show_resume_recap_on_enter = true
		start_guided_tutorial_on_enter = false
	return ok


func delete_save(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(path) == OK
