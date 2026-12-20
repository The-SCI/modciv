class_name ModManager
extends RefCounted
## Discovers built-in and user-installed mods (Base, Extensions, Total Conversions),
## manages clean Total Conversion switching, persists load order, and compiles the Ruleset.

const USER_MODS_DIR: String = "user://mods"
const MOD_CONFIG_PATH: String = "user://mod_config.json"
const BUILTIN_MOD_PATHS: Array[String] = [
	"res://mods/base_empire",
	"res://mods/example_colony_trade",
	"res://mods/example_star_frontiers",
]

var discovered_mods: Dictionary = {} # mod_id -> ModManifest
var mod_order: Array[String] = []
var last_errors: Array[String] = []
var last_warnings: Array[String] = []


func refresh_mods(user_mods_dir: String = USER_MODS_DIR, config_path: String = MOD_CONFIG_PATH) -> void:
	discovered_mods.clear()
	last_errors.clear()
	last_warnings.clear()

	for builtin_path: String in BUILTIN_MOD_PATHS:
		_try_register_mod(builtin_path, true)

	DirAccess.make_dir_recursive_absolute(user_mods_dir)
	_scan_mod_root(user_mods_dir, false)

	if not OS.has_feature("android") and not OS.has_feature("ios") and not OS.has_feature("web"):
		var exe_mods: String = OS.get_executable_path().get_base_dir().path_join("mods")
		if DirAccess.dir_exists_absolute(exe_mods):
			_scan_mod_root(exe_mods, false)

	_apply_saved_config(config_path)


func _scan_mod_root(root_path: String, is_builtin: bool) -> void:
	var dir: DirAccess = DirAccess.open(root_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != ".." and not entry.begins_with("_staging_") and dir.current_is_dir():
			_try_register_mod(root_path.path_join(entry), is_builtin)
		entry = dir.get_next()
	dir.list_dir_end()


func _try_register_mod(mod_dir: String, is_builtin: bool) -> void:
	if not FileAccess.file_exists(mod_dir.path_join("mod.json")):
		return
	var res: Dictionary = ModManifest.parse_file(mod_dir.path_join("mod.json"))
	if not bool(res["ok"]):
		last_warnings.append("Skipped invalid mod at '%s': %s" % [mod_dir, str(res["error"])])
		return
	var m: ModManifest = res["manifest"] as ModManifest
	m.source_dir = mod_dir
	m.is_builtin = is_builtin
	m.enabled = (m.id == "base_empire")
	discovered_mods[m.id] = m


func _apply_saved_config(config_path: String) -> void:
	var saved_enabled: Dictionary = {}
	var saved_order: Array[String] = []
	if FileAccess.file_exists(config_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(config_path))
		if parsed is Dictionary:
			var d: Dictionary = parsed as Dictionary
			if d.has("enabled") and d["enabled"] is Dictionary:
				saved_enabled = d["enabled"] as Dictionary
			if d.has("order") and d["order"] is Array:
				for item: Variant in d["order"]:
					saved_order.append(str(item))

	for mid_var: Variant in discovered_mods.keys():
		var mid: String = str(mid_var)
		var m: ModManifest = discovered_mods[mid] as ModManifest
		if saved_enabled.has(mid):
			m.enabled = bool(saved_enabled[mid])
		elif mid == "base_empire":
			m.enabled = true

	_ensure_active_base()

	mod_order.clear()
	for mid: String in saved_order:
		if discovered_mods.has(mid) and not mod_order.has(mid):
			mod_order.append(mid)

	var remaining: Array[ModManifest] = []
	for m_var: Variant in discovered_mods.values():
		var m: ModManifest = m_var as ModManifest
		if not mod_order.has(m.id):
			remaining.append(m)
	remaining.sort_custom(func(a: ModManifest, b: ModManifest) -> bool:
		var ta: int = 0 if a.type == "base" else (1 if a.type == "total_conversion" else 2)
		var tb: int = 0 if b.type == "base" else (1 if b.type == "total_conversion" else 2)
		if ta != tb:
			return ta < tb
		if a.load_order != b.load_order:
			return a.load_order < b.load_order
		return a.id < b.id
	)
	for m: ModManifest in remaining:
		mod_order.append(m.id)


func _ensure_active_base() -> void:
	var has_base: bool = false
	for m_var: Variant in discovered_mods.values():
		var m: ModManifest = m_var as ModManifest
		if m.enabled and (m.type == "base" or m.type == "total_conversion"):
			has_base = true
			break
	if not has_base and discovered_mods.has("base_empire"):
		(discovered_mods["base_empire"] as ModManifest).enabled = true


func save_config(config_path: String = MOD_CONFIG_PATH) -> void:
	var enabled_map: Dictionary = {}
	for mid_var: Variant in discovered_mods.keys():
		var mid: String = str(mid_var)
		enabled_map[mid] = (discovered_mods[mid] as ModManifest).enabled
	var payload: Dictionary = {
		"enabled": enabled_map,
		"order": mod_order,
	}
	var f: FileAccess = FileAccess.open(config_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "\t"))
		f.close()


func set_mod_enabled(mod_id: String, enabled: bool) -> void:
	if not discovered_mods.has(mod_id):
		return
	var target: ModManifest = discovered_mods[mod_id] as ModManifest

	if enabled and (target.type == "total_conversion" or target.type == "base"):
		# Switching to a new Base or Total Conversion cleanly replaces other bases/TCs
		for other_var: Variant in discovered_mods.values():
			var other: ModManifest = other_var as ModManifest
			if other.id != mod_id and (other.type == "base" or other.type == "total_conversion"):
				other.enabled = false
		target.enabled = true
		# Auto-disable extensions whose explicit dependencies are no longer active
		for ext_var: Variant in discovered_mods.values():
			var ext: ModManifest = ext_var as ModManifest
			if ext.type == "extension" and ext.enabled:
				for dep: String in ext.dependencies:
					if discovered_mods.has(dep) and not (discovered_mods[dep] as ModManifest).enabled:
						ext.enabled = false
						break
		return

	target.enabled = enabled
	_ensure_active_base()


func move_mod_order(mod_id: String, delta: int) -> void:
	var idx: int = mod_order.find(mod_id)
	if idx < 0:
		return
	var target: int = clampi(idx + delta, 0, mod_order.size() - 1)
	if target == idx:
		return
	mod_order.remove_at(idx)
	mod_order.insert(target, mod_id)


func import_mod_zip(zip_path: String, user_mods_dir: String = USER_MODS_DIR, config_path: String = MOD_CONFIG_PATH) -> Dictionary:
	var res: Dictionary = ModZipImporter.import_zip(zip_path, user_mods_dir)
	if bool(res["ok"]):
		refresh_mods(user_mods_dir, config_path)
		var imported_id: String = str(res["mod_id"])
		set_mod_enabled(imported_id, true)
		save_config(config_path)
	return res


func delete_user_mod(mod_id: String, user_mods_dir: String = USER_MODS_DIR, config_path: String = MOD_CONFIG_PATH) -> bool:
	if not discovered_mods.has(mod_id):
		return false
	var m: ModManifest = discovered_mods[mod_id] as ModManifest
	if m.is_builtin:
		return false
	ModZipImporter.remove_directory_recursive(m.source_dir)
	refresh_mods(user_mods_dir, config_path)
	save_config(config_path)
	return true


func get_ordered_manifests() -> Array[ModManifest]:
	var out: Array[ModManifest] = []
	for mid: String in mod_order:
		if discovered_mods.has(mid):
			out.append(discovered_mods[mid] as ModManifest)
	return out


func compile_active_ruleset() -> Ruleset:
	last_errors.clear()
	last_warnings.clear()
	var ruleset: Ruleset = Ruleset.new()

	var active: Array[ModManifest] = []
	for m: ModManifest in get_ordered_manifests():
		if m.enabled:
			active.append(m)

	active.sort_custom(func(a: ModManifest, b: ModManifest) -> bool:
		var pa: int = 0 if a.type == "base" else (1 if a.type == "total_conversion" else 2)
		var pb: int = 0 if b.type == "base" else (1 if b.type == "total_conversion" else 2)
		if pa != pb:
			return pa < pb
		return mod_order.find(a.id) < mod_order.find(b.id)
	)

	var active_ids: Array[String] = []
	for m: ModManifest in active:
		active_ids.append(m.id)

	for m: ModManifest in active:
		for dep: String in m.dependencies:
			if not active_ids.has(dep):
				last_warnings.append("Mod '%s' expects dependency '%s' which is not enabled." % [m.id, dep])
		for conf: String in m.conflicts:
			if active_ids.has(conf):
				last_warnings.append("Mod '%s' declares a conflict with '%s'." % [m.id, conf])

	for m: ModManifest in active:
		if m.type == "total_conversion":
			ruleset.clear_all()
		_apply_mod_to_ruleset(m, ruleset)
		ruleset.loaded_mods.append(m.to_dict())

	var validation: Dictionary = ModValidator.validate_compiled_ruleset(ruleset)
	for e: Variant in validation.get("errors", []):
		last_errors.append(str(e))
	for w: Variant in validation.get("warnings", []):
		last_warnings.append(str(w))

	return ruleset


func _apply_mod_to_ruleset(m: ModManifest, ruleset: Ruleset) -> void:
	var cfg_path: String = m.source_dir.path_join("config.json")
	if FileAccess.file_exists(cfg_path):
		var parsed_cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string(cfg_path))
		if parsed_cfg is Dictionary:
			ruleset.merge_config(parsed_cfg as Dictionary)

	var mg_path: String = m.source_dir.path_join("map_gen.json")
	if FileAccess.file_exists(mg_path):
		var parsed_mg: Variant = JSON.parse_string(FileAccess.get_file_as_string(mg_path))
		if parsed_mg is Dictionary:
			ruleset.merge_map_gen(parsed_mg as Dictionary)

	var theme_path: String = m.source_dir.path_join("theme.json")
	if FileAccess.file_exists(theme_path):
		var parsed_theme: Variant = JSON.parse_string(FileAccess.get_file_as_string(theme_path))
		if parsed_theme is Dictionary:
			ruleset.merge_theme(parsed_theme as Dictionary)

	for col: String in Ruleset.CONTENT_COLLECTIONS:
		var col_path: String = m.source_dir.path_join(col + ".json")
		if FileAccess.file_exists(col_path):
			var parsed_col: Variant = JSON.parse_string(FileAccess.get_file_as_string(col_path))
			if parsed_col != null:
				ruleset.merge_collection(col, parsed_col)

	var str_path: String = m.source_dir.path_join("strings/en.json")
	if FileAccess.file_exists(str_path):
		var parsed_str: Variant = JSON.parse_string(FileAccess.get_file_as_string(str_path))
		if parsed_str is Dictionary:
			ruleset.merge_strings(parsed_str as Dictionary)

	if not m.assets_root.is_empty():
		var assets_dir: String = m.source_dir.path_join(m.assets_root)
		if DirAccess.dir_exists_absolute(assets_dir):
			var asset_files: Array[String] = []
			ModValidator._collect_files_recursive(assets_dir, "", asset_files)
			for rel: String in asset_files:
				if bool(ModValidator.is_allowed_mod_file(rel)["ok"]):
					ruleset.asset_overrides[rel] = assets_dir.path_join(rel)
