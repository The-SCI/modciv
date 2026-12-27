extends Node
## Global Autoload managing the active ModManager, compiled Ruleset, SimulationEngine,
## user settings, named manual save slots, and 3-turn rolling autosave history.

const SAVE_DIR: String = "user://saves"
const AUTOSAVE_PATH: String = "user://saves/autosave.json"
const AUTOSAVE_PREV_1_PATH: String = "user://saves/autosave_prev_1.json"
const AUTOSAVE_PREV_2_PATH: String = "user://saves/autosave_prev_2.json"
const MANUAL_SLOT_IDS: Array[String] = ["slot_1", "slot_2", "slot_3", "slot_4"]
const SETTINGS_PATH: String = "user://modciv_settings.json"
const EVENT_CHRONICLE_PATH: String = "user://event_chronicle.json"
const SAVE_SCHEMA_VERSION: int = 2
const APP_VERSION: String = "0.4.2-beta"

var mod_manager: ModManager
var ruleset: Ruleset
var engine: SimulationEngine
var show_resume_recap_on_enter: bool = false
var start_guided_tutorial_on_enter: bool = false
var event_chronicle: Dictionary = {}
var user_settings: Dictionary = {
	"sfx_enabled": true,
	"master_volume": 0.85,
	"sfx_volume": 0.85,
	"ambience_volume": 0.0,
	"music_volume": 0.65,
	"audio_migrated_v2": true,
	"audio_migrated_v215": true,
	"reduce_motion": false,
	"haptics_enabled": true,
	"two_tap_move": true,
	"strict_undo": false,
	"ui_scale": 1.0,
	"ai_turn_speed": "normal",
	"guided_tutorial_completed": false,
	"hud_color_preset": "walnut",
	"hud_custom_color": "#382315",
	"ui_migrated_v036": true,
	"map_grid_mode": "subtle",
	"last_difficulty_preset": "strategist",
	"city_build_templates": [],
}
var last_haptic_ms: int = 0
var haptic_trigger_count: int = 0


func _ready() -> void:
	load_settings()
	load_event_chronicle()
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
	if key == "sfx_enabled":
		var on: bool = bool(value)
		if not on:
			user_settings["sfx_volume"] = 0.0
		elif float(user_settings.get("sfx_volume", 0.0)) <= 0.001:
			user_settings["sfx_volume"] = 0.85
	elif key == "sfx_volume":
		user_settings["sfx_enabled"] = float(value) > 0.001
	elif key == "strict_undo" and engine != null:
		engine.strict_undo = bool(value)
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null and key in ["sfx_enabled", "master_volume", "sfx_volume", "ambience_volume", "music_volume"]:
		ad.call("sync_from_settings")
	save_settings()


func load_settings(path: String = SETTINGS_PATH) -> void:
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		var pd: Dictionary = parsed as Dictionary
		var had_v2: bool = bool(pd.get("audio_migrated_v2", false))
		var had_v215: bool = bool(pd.get("audio_migrated_v215", false))
		var had_v036: bool = bool(pd.get("ui_migrated_v036", false))
		for k: Variant in pd.keys():
			user_settings[str(k)] = pd[k]
		if not had_v2:
			# Migrate legacy single sfx_enabled toggle cleanly to audio buses
			if not bool(user_settings.get("sfx_enabled", true)):
				user_settings["sfx_volume"] = 0.0
				user_settings["ambience_volume"] = 0.0
			user_settings["audio_migrated_v2"] = true
		if not had_v215:
			# v0.2.15 audio refresh: remove ambient hiss and enable Option B orchestral Main Menu & Era music
			user_settings["ambience_volume"] = 0.0
			if float(user_settings.get("music_volume", 0.0)) <= 0.001 and bool(user_settings.get("sfx_enabled", true)):
				user_settings["music_volume"] = 0.65
			user_settings["audio_migrated_v215"] = true
		if not had_v036:
			# v0.3.6 Cartographer's Walnut & Gold-Leaf overhaul: migrate legacy default lapis to walnut once
			if str(user_settings.get("hud_color_preset", "lapis")) == "lapis":
				user_settings["hud_color_preset"] = "walnut"
				user_settings["hud_custom_color"] = "#382315"
			user_settings["ui_migrated_v036"] = true


func save_settings(path: String = SETTINGS_PATH) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(user_settings, "\t"))
		f.close()


func reload_mods() -> void:
	mod_manager.refresh_mods()
	ruleset = mod_manager.compile_active_ruleset()
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null:
		ad.call("reload_mod_audio", ruleset)


func get_active_mod_profile() -> Array[Dictionary]:
	var prof: Array[Dictionary] = []
	if ruleset != null and not ruleset.loaded_mods.is_empty():
		for md_v: Variant in ruleset.loaded_mods:
			if md_v is Dictionary:
				var md: Dictionary = md_v as Dictionary
				prof.append({
					"id": str(md.get("id", "")),
					"name": str(md.get("name", str(md.get("id", "")))),
					"version": str(md.get("version", "1.0.0")),
					"type": str(md.get("type", "base")),
				})
	elif mod_manager != null:
		for m: ModManifest in mod_manager.get_ordered_manifests():
			if m.enabled:
				prof.append({
					"id": m.id,
					"name": m.name,
					"version": m.version,
					"type": m.type,
				})
	return prof


func get_active_mod_ids() -> Array[String]:
	var ids: Array[String] = []
	for item: Dictionary in get_active_mod_profile():
		var mid: String = str(item.get("id", ""))
		if not mid.is_empty():
			ids.append(mid)
	return ids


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
		"wrap_y": true,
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


static func migrate_save_payload(raw_data: Dictionary) -> Dictionary:
	## Non-destructive migration for v0 (pre-v0.2.14) and future save schema versions.
	var data: Dictionary = raw_data.duplicate(true)
	var meta: Dictionary = data.get("_save_meta", {}) as Dictionary
	var orig_ver: int = int(meta.get("save_version", 0))
	if orig_ver < 1:
		# Synthesize pinned active_mods list from legacy top-level active_mod_ids
		var pinned: Array[Dictionary] = []
		var raw_ids: Array = data.get("active_mod_ids", []) as Array
		if raw_ids.is_empty():
			raw_ids = ["base_empire"]
			data["active_mod_ids"] = ["base_empire"]
		for mid_v: Variant in raw_ids:
			var mid: String = str(mid_v)
			if not mid.is_empty():
				pinned.append({"id": mid, "name": mid, "version": "legacy", "type": "base"})
		meta["active_mods"] = pinned
		meta["save_version"] = SAVE_SCHEMA_VERSION
		meta["migrated_from"] = orig_ver
		data["_save_meta"] = meta
		# Ensure legacy units/nations carry defaults for optional fields
		if data.has("units") and data["units"] is Dictionary:
			var ud: Dictionary = data["units"] as Dictionary
			for uk: Variant in ud.keys():
				var u: Dictionary = ud[uk] as Dictionary
				if not u.has("promotions"):
					u["promotions"] = []
				if not u.has("stance"):
					u["stance"] = "balanced"
	if orig_ver < 2:
		if not data.has("treaties"):
			data["treaties"] = []
		if not data.has("closed_borders_enabled"):
			data["closed_borders_enabled"] = false
		if not data.has("enabled_mechanics") or not (data["enabled_mechanics"] is Dictionary):
			data["enabled_mechanics"] = {
				"closed_borders": false,
				"stability": false,
				"dilemmas": false,
				"eureka_boosts": false,
				"city_states": false,
			}
		if data.has("cities") and data["cities"] is Dictionary:
			var cd: Dictionary = data["cities"] as Dictionary
			for ck: Variant in cd.keys():
				var c: Dictionary = cd[ck] as Dictionary
				if not c.has("governor"):
					c["governor"] = false
		if data.has("nations") and data["nations"] is Dictionary:
			var nd: Dictionary = data["nations"] as Dictionary
			for nk: Variant in nd.keys():
				var n: Dictionary = nd[nk] as Dictionary
				if not n.has("boosted_techs"):
					n["boosted_techs"] = []
		meta["save_version"] = SAVE_SCHEMA_VERSION
		if not meta.has("migrated_from"):
			meta["migrated_from"] = orig_ver
		data["_save_meta"] = meta
	return data


func check_save_mod_compatibility(path: String) -> Dictionary:
	var empty_res: Dictionary = {
		"ok": false,
		"matches": false,
		"version_warnings": [],
		"missing_mods": [],
		"saved_mod_ids": [],
		"current_mod_ids": get_active_mod_ids(),
		"saved_mods": [],
		"save_version": 0,
		"summary": "Save file not found or unreadable.",
	}
	if not FileAccess.file_exists(path):
		return empty_res
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return empty_res
	var raw_d: Dictionary = parsed as Dictionary
	var raw_meta: Dictionary = raw_d.get("_save_meta", {}) as Dictionary
	var orig_ver: int = int(raw_meta.get("save_version", 0))
	var d: Dictionary = migrate_save_payload(raw_d)
	var meta: Dictionary = d.get("_save_meta", {}) as Dictionary
	var saved_mods: Array[Dictionary] = []
	var saved_ids: Array[String] = []
	for mv: Variant in meta.get("active_mods", []):
		if mv is Dictionary:
			var md: Dictionary = mv as Dictionary
			var mid: String = str(md.get("id", ""))
			if not mid.is_empty():
				saved_mods.append(md)
				saved_ids.append(mid)
	if saved_ids.is_empty():
		for mv2: Variant in d.get("active_mod_ids", []):
			var mid2: String = str(mv2)
			if not mid2.is_empty():
				saved_ids.append(mid2)
				saved_mods.append({"id": mid2, "name": mid2, "version": "legacy"})

	var cur_ids: Array[String] = get_active_mod_ids()
	var matches: bool = (saved_ids == cur_ids)
	var missing: Array[String] = []
	var version_warnings: Array[String] = []
	for md: Dictionary in saved_mods:
		var mid: String = str(md.get("id", ""))
		var sver: String = str(md.get("version", ""))
		if mod_manager != null and not mod_manager.discovered_mods.has(mid):
			missing.append(mid)
		elif mod_manager != null and mod_manager.discovered_mods.has(mid):
			var installed: ModManifest = mod_manager.discovered_mods[mid] as ModManifest
			if not sver.is_empty() and sver != "legacy" and sver != installed.version:
				version_warnings.append("%s (%s -> %s)" % [installed.name, sver, installed.version])

	var summary: String = "Mods match"
	if not missing.is_empty():
		summary = "Missing mod(s): %s" % ", ".join(missing)
	elif not matches:
		summary = "Saved with: %s" % ", ".join(saved_ids)
	elif not version_warnings.is_empty():
		summary = "Updated mod version: %s" % ", ".join(version_warnings)

	return {
		"ok": true,
		"matches": matches,
		"version_warnings": version_warnings,
		"missing_mods": missing,
		"saved_mod_ids": saved_ids,
		"current_mod_ids": cur_ids,
		"saved_mods": saved_mods,
		"save_version": orig_ver,
		"summary": summary,
	}


func apply_saved_mod_profile(saved_mod_ids: Array, config_path: String = ModManager.MOD_CONFIG_PATH) -> Dictionary:
	## Switches enabled mods & load order to exactly match a saved profile, then recompiles the active Ruleset.
	var norm_ids: Array[String] = []
	for mv: Variant in saved_mod_ids:
		var sid: String = str(mv)
		if not sid.is_empty():
			norm_ids.append(sid)
	if mod_manager == null:
		return {"ok": false, "missing": norm_ids.duplicate()}
	var missing: Array[String] = []
	for mid: String in norm_ids:
		if not mod_manager.discovered_mods.has(mid):
			missing.append(mid)
	if not missing.is_empty():
		return {"ok": false, "missing": missing}

	# Disable all first, then enable requested mods in exact saved order
	for m_var: Variant in mod_manager.discovered_mods.values():
		(m_var as ModManifest).enabled = false
	var new_order: Array[String] = []
	for mid: String in norm_ids:
		(mod_manager.discovered_mods[mid] as ModManifest).enabled = true
		if not new_order.has(mid):
			new_order.append(mid)
	for mid_old: String in mod_manager.mod_order:
		if not new_order.has(mid_old):
			new_order.append(mid_old)
	mod_manager.mod_order = new_order
	mod_manager._ensure_active_base()
	mod_manager.save_config(config_path)
	ruleset = mod_manager.compile_active_ruleset()
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null:
		ad.call("reload_mod_audio", ruleset)
	return {"ok": true, "missing": []}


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
	var compat: Dictionary = check_save_mod_compatibility(path)
	var saved_mod_ids: Array[String] = []
	for mv: Variant in compat.get("saved_mod_ids", []):
		saved_mod_ids.append(str(mv))
	var mod_names: PackedStringArray = PackedStringArray()
	for md_v: Variant in compat.get("saved_mods", []):
		if md_v is Dictionary:
			mod_names.append(str((md_v as Dictionary).get("name", (md_v as Dictionary).get("id", ""))))
	return {
		"path": path,
		"turn": turn_num,
		"nation_name": nation_name,
		"city_count": city_cnt,
		"map_type": str(d.get("map_type", "continents")),
		"map_size": "%dx%d" % [int(d.get("map_width", 22)), int(d.get("map_height", 16))],
		"mods": ", ".join(mod_names) if not mod_names.is_empty() else ", ".join(saved_mod_ids),
		"saved_mod_ids": saved_mod_ids,
		"save_version": int(meta.get("save_version", 0)),
		"mod_match": bool(compat.get("matches", true)),
		"missing_mods": compat.get("missing_mods", []),
		"version_warnings": compat.get("version_warnings", []),
		"mod_summary": str(compat.get("summary", "")),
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
			"mods": str(meta.get("mods", "")),
			"saved_mod_ids": meta.get("saved_mod_ids", []),
			"save_version": int(meta.get("save_version", 0)),
			"mod_match": bool(meta.get("mod_match", true)),
			"missing_mods": meta.get("missing_mods", []),
			"mod_summary": str(meta.get("mod_summary", "")),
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
			"mods": str(meta.get("mods", "")),
			"saved_mod_ids": meta.get("saved_mod_ids", []),
			"save_version": int(meta.get("save_version", 0)),
			"mod_match": bool(meta.get("mod_match", true)),
			"missing_mods": meta.get("missing_mods", []),
			"mod_summary": str(meta.get("mod_summary", "")),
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
	var active_ids: Array[String] = get_active_mod_ids()
	if not active_ids.is_empty():
		engine.state.active_mod_ids = active_ids
	var payload: Dictionary = engine.state.to_dict()
	payload["_save_meta"] = {
		"save_version": SAVE_SCHEMA_VERSION,
		"app_version": APP_VERSION,
		"label": custom_label,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"active_mods": get_active_mod_profile(),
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
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return false
	var migrated: Dictionary = migrate_save_payload(parsed as Dictionary)
	engine = SimulationEngine.new(ruleset)
	engine.strict_undo = bool(get_setting("strict_undo", false))
	var ok: bool = engine.load_from_json_string(JSON.stringify(migrated))
	if ok:
		show_resume_recap_on_enter = true
		start_guided_tutorial_on_enter = false
	return ok


func load_saved_game_with_mod_sync(path: String, auto_switch_mods: bool = false, config_path: String = ModManager.MOD_CONFIG_PATH) -> Dictionary:
	var compat: Dictionary = check_save_mod_compatibility(path)
	if not bool(compat.get("ok", false)):
		return {"ok": false, "error": "Save file unreadable.", "compat": compat}
	var missing: Array = compat.get("missing_mods", []) as Array
	var switched: bool = false
	if auto_switch_mods and not bool(compat.get("matches", true)):
		if not missing.is_empty():
			return {"ok": false, "error": "Missing required mod(s): %s" % ", ".join(missing), "compat": compat}
		var saved_ids: Array[String] = []
		for mv: Variant in compat.get("saved_mod_ids", []):
			saved_ids.append(str(mv))
		var sw: Dictionary = apply_saved_mod_profile(saved_ids, config_path)
		if not bool(sw.get("ok", false)):
			return {"ok": false, "error": "Could not switch mod profile.", "compat": compat}
		switched = true
	var ok: bool = load_saved_game(path)
	return {"ok": ok, "switched_mods": switched, "compat": compat}


func delete_save(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(path) == OK


func load_event_chronicle(path: String = EVENT_CHRONICLE_PATH) -> void:
	event_chronicle = {}
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		var pd: Dictionary = parsed as Dictionary
		if pd.has("entries") and pd["entries"] is Dictionary:
			event_chronicle = (pd["entries"] as Dictionary).duplicate(true)
		else:
			event_chronicle = pd.duplicate(true)


func save_event_chronicle(path: String = EVENT_CHRONICLE_PATH) -> bool:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	var payload: Dictionary = {
		"schema_version": 1,
		"updated_at": Time.get_datetime_string_from_system(false, true),
		"entries": event_chronicle,
	}
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true


func get_event_chronicle() -> Dictionary:
	return event_chronicle


func get_event_chronicle_entry(event_id: String) -> Dictionary:
	return event_chronicle.get(event_id, {}) as Dictionary


func is_event_discovered(event_id: String) -> bool:
	return event_chronicle.has(event_id)


func get_discovered_event_count() -> int:
	return event_chronicle.size()


static func build_unique_chronicle_narrative(entry: Dictionary) -> String:
	## Synthesizes a player-specific historical chronicle describing how THIS ruler tackled THIS event.
	var ruler: String = str(entry.get("leader_name", "The Sovereign"))
	var ruler_title: String = str(entry.get("leader_title", "")).strip_edges()
	var ruler_full: String = "%s (%s)" % [ruler, ruler_title] if not ruler_title.is_empty() else ruler
	var nation: String = str(entry.get("nation_name", "the Realm"))
	var capital: String = str(entry.get("capital_name", "the Capital"))
	var turn_num: int = int(entry.get("turn", 1))
	var era_name: String = str(entry.get("era_name", "Ancient Era"))
	var map_type: String = str(entry.get("map_type", "continents")).replace("_", " ").capitalize()
	var diff_lbl: String = str(entry.get("difficulty_preset", "strategist")).replace("_", " ").capitalize()
	var ai_cnt: int = int(entry.get("ai_count", 3))
	var title: String = str(entry.get("title", "An Unforeseen Crisis"))
	var choice_lbl: String = str(entry.get("choice_label", "Decided the Realm's Course"))
	var tone: String = str(entry.get("choice_tone", "balanced"))
	var moral_mark: String = str(entry.get("moral_mark", "")).strip_edges()
	var verb: String = str(entry.get("chronicle_verb", "")).strip_edges()
	var outcome: String = str(entry.get("effect_summary", "")).strip_edges()

	var stance_phrase: String = "with measured resolve"
	match tone:
		"bold", "martial", "war":
			stance_phrase = "with iron audacity"
		"civic", "diplomacy":
			stance_phrase = "with shrewd statecraft"
		"mystic", "culture":
			stance_phrase = "by heeding the omens"
		"commerce", "mercantile", "craft":
			stance_phrase = "with a guildmaster's eye"
		"science":
			stance_phrase = "with scholarly foresight"
		"cautious":
			stance_phrase = "with patient prudence"

	var mark_clause: String = ""
	if not moral_mark.is_empty():
		mark_clause = " — bearing the mark of %s" % moral_mark

	var para1: String = "In Turn %d (%s), %s of %s confronted \"%s\" across %s (%s, %d Rivals)." % [
		turn_num, era_name, ruler_full, nation, title, map_type, diff_lbl, ai_cnt
	]
	var action_clause: String = (" and %s" % verb) if not verb.is_empty() else ""
	var para2: String = "From the seat of %s, the Crown answered %s%s — choosing \"%s\"%s." % [
		capital, stance_phrase, mark_clause, choice_lbl, action_clause
	]
	var para3: String = ""
	if not outcome.is_empty():
		para3 = " History recorded the consequence: %s." % outcome
	return para1 + "\n\n" + para2 + para3


func record_event_chronicle_entry(raw_entry: Dictionary, path: String = EVENT_CHRONICLE_PATH) -> Dictionary:
	var eid: String = str(raw_entry.get("event_id", ""))
	if eid.is_empty():
		return {}
	var now_str: String = Time.get_datetime_string_from_system(false, true)
	var prev: Dictionary = event_chronicle.get(eid, {}) as Dictionary
	var times_seen: int = int(prev.get("times_seen", 0)) + 1
	var first_seen: String = str(prev.get("first_seen_at", now_str))

	var entry: Dictionary = raw_entry.duplicate(true)
	entry["event_id"] = eid
	entry["times_seen"] = times_seen
	entry["first_seen_at"] = first_seen
	entry["last_seen_at"] = now_str
	if str(entry.get("player_chronicle", "")).is_empty():
		entry["player_chronicle"] = build_unique_chronicle_narrative(entry)

	var history: Array = []
	if prev.has("choices_history") and prev["choices_history"] is Array:
		history = (prev["choices_history"] as Array).duplicate(true)
	var rec_summary: Dictionary = {
		"turn": int(entry.get("turn", 1)),
		"nation_name": str(entry.get("nation_name", "")),
		"leader_name": str(entry.get("leader_name", "")),
		"difficulty_preset": str(entry.get("difficulty_preset", "")),
		"map_type": str(entry.get("map_type", "")),
		"choice_label": str(entry.get("choice_label", "")),
		"moral_mark": str(entry.get("moral_mark", "")),
		"effect_summary": str(entry.get("effect_summary", "")),
		"recorded_at": now_str,
	}
	history.push_front(rec_summary)
	while history.size() > 6:
		history.pop_back()
	entry["choices_history"] = history

	event_chronicle[eid] = entry
	save_event_chronicle(path)
	return entry


# ==============================================================================
# Persistent Hall of Fame (v0.4.1)
# ==============================================================================
const HALL_OF_FAME_PATH: String = "user://hall_of_fame.json"
var hall_of_fame: Array[Dictionary] = []
var _hall_of_fame_loaded: bool = false


func load_hall_of_fame(path: String = HALL_OF_FAME_PATH) -> Array[Dictionary]:
	hall_of_fame.clear()
	_hall_of_fame_loaded = true
	if not FileAccess.file_exists(path):
		return hall_of_fame
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Array:
		for item: Variant in (parsed as Array):
			if item is Dictionary:
				hall_of_fame.append((item as Dictionary).duplicate(true))
	return hall_of_fame


func save_hall_of_fame(path: String = HALL_OF_FAME_PATH) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(hall_of_fame, "\t"))
		f.close()


func get_hall_of_fame(path: String = HALL_OF_FAME_PATH) -> Array[Dictionary]:
	if not _hall_of_fame_loaded:
		load_hall_of_fame(path)
	return hall_of_fame


func record_hall_of_fame_entry(st: GameState, r: Ruleset, human_nid: String, path: String = HALL_OF_FAME_PATH) -> Dictionary:
	if st == null or st.winner_nation_id.is_empty():
		return {}
	if not _hall_of_fame_loaded:
		load_hall_of_fame(path)
	var match_sig: String = "%d|%d|%s|%s" % [st.rng_seed, st.turn, human_nid, st.winner_nation_id]
	for existing: Dictionary in hall_of_fame:
		if str(existing.get("match_sig", "")) == match_sig:
			return existing

	var my_n: Dictionary = st.nations.get(human_nid, {}) as Dictionary
	var ndef: Dictionary = r.get_nation(human_nid) if r != null else {}
	var is_win: bool = (st.winner_nation_id == human_nid)
	var entry: Dictionary = {
		"match_sig": match_sig,
		"recorded_at": Time.get_datetime_string_from_system(false, true),
		"won": is_win,
		"nation_id": human_nid,
		"nation_name": str(my_n.get("name", ndef.get("name", human_nid))),
		"leader_name": str(ndef.get("leader", my_n.get("leader", "Sovereign"))),
		"color": str(my_n.get("color", ndef.get("color", "#d8a848"))),
		"victory_reason": st.victory_reason,
		"winner_name": st.get_display_nation_name(human_nid, st.winner_nation_id),
		"turn": st.turn,
		"score": CommandProcessor.compute_nation_score(st, human_nid),
		"cities": st.get_nation_cities(human_nid).size(),
		"techs": (my_n.get("unlocked_techs", []) as Array).size(),
		"difficulty": st.difficulty_preset,
		"map_type": st.map_type,
		"scenario_id": st.scenario_id,
		"mod_ids": st.active_mod_ids.duplicate(),
	}
	hall_of_fame.push_front(entry)
	while hall_of_fame.size() > 40:
		hall_of_fame.pop_back()
	save_hall_of_fame(path)
	return entry


func get_hall_of_fame_summary(path: String = HALL_OF_FAME_PATH) -> Dictionary:
	var list: Array[Dictionary] = get_hall_of_fame(path)
	var wins: int = 0
	var best_score: int = 0
	var fastest_win: int = 0
	for e: Dictionary in list:
		var sc: int = int(e.get("score", 0))
		if sc > best_score:
			best_score = sc
		if bool(e.get("won", false)):
			wins += 1
			var t_w: int = int(e.get("turn", 0))
			if t_w > 0 and (fastest_win == 0 or t_w < fastest_win):
				fastest_win = t_w
	return {
		"total": list.size(),
		"wins": wins,
		"win_rate_pct": int(roundf(100.0 * float(wins) / float(maxi(1, list.size())))) if not list.is_empty() else 0,
		"best_score": best_score,
		"fastest_win": fastest_win,
	}


