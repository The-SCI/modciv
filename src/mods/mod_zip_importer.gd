class_name ModZipImporter
extends RefCounted
## Zero-permission, Play-Store-compliant ZIP / .modciv importer.
## Designed to receive Android SAF content:// URIs from Godot 4's native FileDialog
## as well as regular filesystem paths on Desktop.
## Protects against Zip Slip, Zip Bombs, executable payloads, and partial/corrupt installs.

const MAX_FILE_COUNT: int = 2000
const MAX_SINGLE_FILE_BYTES: int = 10 * 1024 * 1024 # 10 MB
const MAX_TOTAL_BYTES: int = 50 * 1024 * 1024       # 50 MB
const STREAM_CHUNK_BYTES: int = 262144              # 256 KB streaming chunks for Android SAF


static func is_content_uri(path: String) -> bool:
	var low: String = path.strip_edges().to_lower()
	return low.begins_with("content://") or low.begins_with("file://")


static func _cleanup_temp_file(path: String) -> void:
	if path.is_empty():
		return
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var glob: String = ProjectSettings.globalize_path(path)
	if not glob.is_empty() and glob != path and FileAccess.file_exists(glob):
		DirAccess.remove_absolute(glob)


static func stage_readable_zip_path(zip_path: String, install_root: String = "user://mods") -> Dictionary:
	## Copies Android SAF content:// URIs (or any path ZIPReader cannot seek directly) into a local
	## user:// cache file via FileAccess streaming, enforcing MAX_TOTAL_BYTES and checking ZIP magic bytes.
	var clean_path: String = zip_path.strip_edges()
	if clean_path.is_empty():
		return {"ok": false, "error": "No mod archive file path was provided.", "local_path": "", "temp_path": ""}

	DirAccess.make_dir_recursive_absolute(install_root)
	var needs_stage: bool = is_content_uri(clean_path) or (OS.get_name() == "Android" and not clean_path.begins_with("user://") and not clean_path.begins_with("res://"))
	if not needs_stage:
		# Fast-path check for normal local files: verify ZIPReader can open it; otherwise fall back to FileAccess staging
		var probe: ZIPReader = ZIPReader.new()
		if probe.open(clean_path) == OK:
			probe.close()
			return {"ok": true, "error": "", "local_path": clean_path, "temp_path": ""}

	var src: FileAccess = FileAccess.open(clean_path, FileAccess.READ)
	if src == null:
		var ferr: Error = FileAccess.get_open_error()
		return {
			"ok": false,
			"error": "Could not read selected archive '%s' (FileAccess error %d). Try saving the .zip to your phone's Downloads folder and selecting it again." % [clean_path.get_file(), ferr],
			"local_path": "",
			"temp_path": "",
		}

	var temp_zip: String = install_root.path_join("_import_cache_%d.zip" % Time.get_ticks_usec())
	var dst: FileAccess = FileAccess.open(temp_zip, FileAccess.WRITE)
	if dst == null:
		src.close()
		return {
			"ok": false,
			"error": "Could not create temporary staging archive in '%s'." % install_root,
			"local_path": "",
			"temp_path": "",
		}

	var copied: int = 0
	var header_bytes: PackedByteArray = PackedByteArray()
	while not src.eof_reached():
		var chunk: PackedByteArray = src.get_buffer(STREAM_CHUNK_BYTES)
		if chunk.is_empty():
			break
		if header_bytes.size() < 4:
			for b_i: int in range(mini(4 - header_bytes.size(), chunk.size())):
				header_bytes.append(chunk[b_i])
		copied += chunk.size()
		if copied > MAX_TOTAL_BYTES:
			dst.close()
			src.close()
			_cleanup_temp_file(temp_zip)
			return {
				"ok": false,
				"error": "Selected archive exceeds %d MB maximum size limit." % (MAX_TOTAL_BYTES / (1024 * 1024)),
				"local_path": "",
				"temp_path": "",
			}
		dst.store_buffer(chunk)

	dst.close()
	src.close()

	if copied < 22 or header_bytes.size() < 4 or header_bytes[0] != 0x50 or header_bytes[1] != 0x4B:
		_cleanup_temp_file(temp_zip)
		return {
			"ok": false,
			"error": "Selected file is not a valid ZIP / .modciv archive (%d bytes read)." % copied,
			"local_path": "",
			"temp_path": "",
		}

	return {
		"ok": true,
		"error": "",
		"local_path": temp_zip,
		"temp_path": temp_zip,
	}


static func import_zip_from_bytes(raw_bytes: PackedByteArray, install_root: String = "user://mods") -> Dictionary:
	if raw_bytes.size() < 22 or raw_bytes[0] != 0x50 or raw_bytes[1] != 0x4B:
		return {"ok": false, "error": "Data buffer is not a valid ZIP archive.", "mod_id": ""}
	if raw_bytes.size() > MAX_TOTAL_BYTES:
		return {"ok": false, "error": "Mod archive exceeds %d MB total size limit." % (MAX_TOTAL_BYTES / (1024 * 1024)), "mod_id": ""}
	DirAccess.make_dir_recursive_absolute(install_root)
	var temp_zip: String = install_root.path_join("_import_bytes_%d.zip" % Time.get_ticks_usec())
	var f: FileAccess = FileAccess.open(temp_zip, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "Could not stage mod bytes into '%s'." % install_root, "mod_id": ""}
	f.store_buffer(raw_bytes)
	f.close()
	var res: Dictionary = import_zip(temp_zip, install_root)
	_cleanup_temp_file(temp_zip)
	return res


static func import_zip(zip_path: String, install_root: String = "user://mods") -> Dictionary:
	var staged: Dictionary = stage_readable_zip_path(zip_path, install_root)
	if not bool(staged.get("ok", false)):
		return {
			"ok": false,
			"error": str(staged.get("error", "Could not read selected mod archive.")),
			"mod_id": "",
		}
	var readable_path: String = str(staged.get("local_path", zip_path))
	var temp_cache_path: String = str(staged.get("temp_path", ""))

	var reader: ZIPReader = ZIPReader.new()
	var open_err: Error = reader.open(readable_path)
	if open_err != OK:
		_cleanup_temp_file(temp_cache_path)
		return {
			"ok": false,
			"error": "Could not open ZIP archive '%s' (error %d)." % [zip_path.get_file(), open_err],
			"mod_id": "",
		}

	var raw_entries: PackedStringArray = reader.get_files()
	if raw_entries.is_empty():
		reader.close()
		_cleanup_temp_file(temp_cache_path)
		return {"ok": false, "error": "ZIP archive is empty.", "mod_id": ""}
	if raw_entries.size() > MAX_FILE_COUNT:
		reader.close()
		_cleanup_temp_file(temp_cache_path)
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
			_cleanup_temp_file(temp_cache_path)
			return {"ok": false, "error": str(sanitized["error"]), "mod_id": ""}

		var rel_path: String = str(sanitized["path"])
		if rel_path.is_empty() or rel_path.begins_with("__MACOSX/") or rel_path.get_file() == ".DS_Store":
			continue

		var file_check: Dictionary = ModValidator.is_allowed_mod_file(rel_path)
		if not bool(file_check["ok"]):
			reader.close()
			_cleanup_temp_file(temp_cache_path)
			return {"ok": false, "error": str(file_check["error"]), "mod_id": ""}

		var data: PackedByteArray = reader.read_file(raw_entry, true)
		if data.size() > MAX_SINGLE_FILE_BYTES:
			reader.close()
			_cleanup_temp_file(temp_cache_path)
			return {"ok": false, "error": "File '%s' exceeds %d MB single-file limit." % [rel_path, MAX_SINGLE_FILE_BYTES / (1024 * 1024)], "mod_id": ""}

		total_bytes += data.size()
		if total_bytes > MAX_TOTAL_BYTES:
			reader.close()
			_cleanup_temp_file(temp_cache_path)
			return {"ok": false, "error": "Mod archive exceeds %d MB total uncompressed limit." % (MAX_TOTAL_BYTES / (1024 * 1024)), "mod_id": ""}

		if rel_path == "mod.json":
			has_manifest = true
		planned_files.append({"rel_path": rel_path, "data": data})

	reader.close()
	_cleanup_temp_file(temp_cache_path)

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
