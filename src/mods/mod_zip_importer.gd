class_name ModZipImporter
extends RefCounted
## Zero-permission, Play-Store-compliant ZIP / .modciv importer.
## Designed to receive Android SAF content:// URIs from Godot 4's native FileDialog
## as well as regular filesystem paths on Desktop.
## Protects against Zip Slip, Zip Bombs, executable payloads, and partial/corrupt installs.

const MAX_FILE_COUNT: int = 2000
const MAX_SINGLE_FILE_BYTES: int = 10 * 1024 * 1024 # 10 MB
const MAX_TOTAL_BYTES: int = 50 * 1024 * 1024       # 50 MB


static func import_zip(zip_path: String, install_root: String = "user://mods") -> Dictionary:
	var reader: ZIPReader = ZIPReader.new()
	var open_err: Error = reader.open(zip_path)
	if open_err != OK:
		return {
			"ok": false,
			"error": "Could not open ZIP archive '%s' (error %d)." % [zip_path, open_err],
			"mod_id": "",
		}

	var raw_entries: PackedStringArray = reader.get_files()
	if raw_entries.is_empty():
		reader.close()
		return {"ok": false, "error": "ZIP archive is empty.", "mod_id": ""}
	if raw_entries.size() > MAX_FILE_COUNT:
		reader.close()
		return {"ok": false, "error": "ZIP contains too many files (%d > %d)." % [raw_entries.size(), MAX_FILE_COUNT], "mod_id": ""}

	# Detect optional single top-level wrapper folder (e.g. GitHub's "my-mod-main/mod.json")
	var strip_prefix: String = _detect_single_root_prefix(raw_entries)

	# Pre-flight validation pass (path sanitization + extension allowlist + size caps)
	var planned_files: Array[Dictionary] = []
	var total_bytes: int = 0
	var has_manifest: bool = false

	for raw_entry: String in raw_entries:
		if raw_entry.ends_with("/"):
			continue
		var sanitized: Dictionary = sanitize_zip_path(raw_entry, strip_prefix)
		if not bool(sanitized["ok"]):
			reader.close()
			return {"ok": false, "error": str(sanitized["error"]), "mod_id": ""}

		var rel_path: String = str(sanitized["path"])
		if rel_path.is_empty() or rel_path.begins_with("__MACOSX/") or rel_path.get_file() == ".DS_Store":
			continue

		var file_check: Dictionary = ModValidator.is_allowed_mod_file(rel_path)
		if not bool(file_check["ok"]):
			reader.close()
			return {"ok": false, "error": str(file_check["error"]), "mod_id": ""}

		var data: PackedByteArray = reader.read_file(raw_entry, true)
		if data.size() > MAX_SINGLE_FILE_BYTES:
			reader.close()
			return {"ok": false, "error": "File '%s' exceeds %d MB single-file limit." % [rel_path, MAX_SINGLE_FILE_BYTES / (1024 * 1024)], "mod_id": ""}

		total_bytes += data.size()
		if total_bytes > MAX_TOTAL_BYTES:
			reader.close()
			return {"ok": false, "error": "Mod archive exceeds %d MB total uncompressed limit." % (MAX_TOTAL_BYTES / (1024 * 1024)), "mod_id": ""}

		if rel_path == "mod.json":
			has_manifest = true
		planned_files.append({"rel_path": rel_path, "data": data})

	reader.close()

	if not has_manifest:
		return {"ok": false, "error": "ZIP archive does not contain a root mod.json file.", "mod_id": ""}

	# Stage extraction so invalid mods never leave partial files behind
	DirAccess.make_dir_recursive_absolute(install_root)
	var staging_dir: String = install_root.path_join("_staging_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(staging_dir)

	for item: Dictionary in planned_files:
		var rel_path: String = str(item["rel_path"])
		var dest_path: String = staging_dir.path_join(rel_path)
		DirAccess.make_dir_recursive_absolute(dest_path.get_base_dir())
		var f: FileAccess = FileAccess.open(dest_path, FileAccess.WRITE)
		if f == null:
			remove_directory_recursive(staging_dir)
			return {"ok": false, "error": "Failed to write staged file '%s'." % rel_path, "mod_id": ""}
		f.store_buffer(item["data"] as PackedByteArray)
		f.close()

	# Validate staged mod directory (mod.json schema, JSON syntax, Abilities DSL)
	var validation: Dictionary = ModValidator.validate_mod_directory(staging_dir)
	if not bool(validation["ok"]):
		remove_directory_recursive(staging_dir)
		var errs: Array = validation.get("errors", [])
		return {
			"ok": false,
			"error": "Mod validation failed: %s" % "; ".join(PackedStringArray(errs)),
			"mod_id": "",
		}

	var manifest: ModManifest = validation["manifest"] as ModManifest
	var final_dir: String = install_root.path_join(manifest.id)
	if DirAccess.dir_exists_absolute(final_dir):
		remove_directory_recursive(final_dir)

	var rename_err: Error = DirAccess.rename_absolute(staging_dir, final_dir)
	if rename_err != OK:
		remove_directory_recursive(staging_dir)
		return {"ok": false, "error": "Failed to finalize mod directory '%s' (err %d)." % [manifest.id, rename_err], "mod_id": ""}

	return {
		"ok": true,
		"error": "",
		"mod_id": manifest.id,
		"manifest": manifest,
		"install_path": final_dir,
	}


static func sanitize_zip_path(raw_entry: String, strip_prefix: String = "") -> Dictionary:
	# Reject backslashes, null bytes, absolute paths, drive letters, and '..' traversal
	if raw_entry.contains("\\") or raw_entry.to_utf8_buffer().has(0):
		return {"ok": false, "error": "Unsafe path characters in ZIP entry '%s'." % raw_entry, "path": ""}
	if raw_entry.begins_with("/") or raw_entry.contains(":"):
		return {"ok": false, "error": "Absolute or drive path rejected in ZIP entry '%s'." % raw_entry, "path": ""}

	var path: String = raw_entry
	if not strip_prefix.is_empty() and path.begins_with(strip_prefix):
		path = path.substr(strip_prefix.length())

	var clean_segments: PackedStringArray = []
	for seg: String in path.split("/"):
		if seg.is_empty() or seg == ".":
			continue
		if seg == "..":
			return {"ok": false, "error": "Zip Slip path traversal rejected in '%s'." % raw_entry, "path": ""}
		clean_segments.append(seg)

	return {"ok": true, "error": "", "path": "/".join(clean_segments)}


static func _detect_single_root_prefix(entries: PackedStringArray) -> String:
	var has_root_manifest: bool = false
	var first_dirs: Dictionary = {}
	for e: String in entries:
		if e == "mod.json":
			has_root_manifest = true
			break
		if e.begins_with("__MACOSX/"):
			continue
		var slash: int = e.find("/")
		if slash <= 0:
			return ""
		first_dirs[e.substr(0, slash + 1)] = true

	if has_root_manifest or first_dirs.size() != 1:
		return ""
	var prefix: String = str(first_dirs.keys()[0])
	if entries.has(prefix + "mod.json"):
		return prefix
	return ""


static func pack_directory_to_zip(src_dir: String, dst_zip_path: String, root_folder_name: String = "") -> Dictionary:
	DirAccess.make_dir_recursive_absolute(dst_zip_path.get_base_dir())
	var packer: ZIPPacker = ZIPPacker.new()
	var err: Error = packer.open(dst_zip_path)
	if err != OK:
		return {"ok": false, "error": "Failed to open ZIPPacker at '%s' (err %d)." % [dst_zip_path, err]}

	var files: Array[String] = []
	ModValidator._collect_files_recursive(src_dir, "", files)
	for rel: String in files:
		var entry_name: String = rel if root_folder_name.is_empty() else root_folder_name.path_join(rel)
		packer.start_file(entry_name)
		packer.write_file(FileAccess.get_file_as_bytes(src_dir.path_join(rel)))
		packer.close_file()

	packer.close()
	return {"ok": true, "error": "", "path": dst_zip_path}


static func remove_directory_recursive(dir_path: String) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if name != "." and name != "..":
			var full: String = dir_path.path_join(name)
			if dir.current_is_dir():
				remove_directory_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(dir_path)
