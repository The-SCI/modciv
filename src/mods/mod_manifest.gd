class_name ModManifest
extends RefCounted
## Typed representation and schema validator for a Modciv mod.json manifest.

const SUPPORTED_SCHEMA_VERSION: int = 1
const VALID_TYPES: Array[String] = ["base", "extension", "total_conversion"]

var id: String = ""
var name: String = ""
var version: String = "1.0.0"
var schema_version: int = 1
var author: String = ""
var description: String = ""
var type: String = "extension"
var load_order: int = 100
var dependencies: Array[String] = []
var conflicts: Array[String] = []
var assets_root: String = "assets"

# Runtime metadata (not persisted in mod.json)
var source_dir: String = ""
var is_builtin: bool = false
var enabled: bool = false


static func parse_file(mod_json_path: String) -> Dictionary:
	if not FileAccess.file_exists(mod_json_path):
		return {"ok": false, "error": "Missing mod.json at '%s'." % mod_json_path, "manifest": null}
	var text: String = FileAccess.get_file_as_string(mod_json_path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return {"ok": false, "error": "mod.json is not valid JSON object.", "manifest": null}
	return from_dict(parsed as Dictionary)


static func from_dict(data: Dictionary) -> Dictionary:
	var m: ModManifest = ModManifest.new()
	m.id = str(data.get("id", "")).strip_edges()
	m.name = str(data.get("name", "")).strip_edges()
	m.version = str(data.get("version", "1.0.0")).strip_edges()
	m.schema_version = int(data.get("schema_version", 0))
	m.author = str(data.get("author", "Unknown")).strip_edges()
	m.description = str(data.get("description", "")).strip_edges()
	m.type = str(data.get("type", "extension")).strip_edges()
	m.load_order = int(data.get("load_order", 100))
	m.assets_root = str(data.get("assets_root", "assets")).strip_edges()

	var id_regex: RegEx = RegEx.new()
	id_regex.compile("^[a-z0-9][a-z0-9_-]{1,47}$")
	if id_regex.search(m.id) == null:
		return {
			"ok": false,
			"error": "Invalid mod id '%s'. Use 2-48 lowercase letters, digits, '_' or '-'. " % m.id,
			"manifest": null,
		}
	if m.name.is_empty():
		return {"ok": false, "error": "mod.json missing non-empty 'name'.", "manifest": null}
	if m.schema_version != SUPPORTED_SCHEMA_VERSION:
		return {
			"ok": false,
			"error": "Unsupported schema_version %d (expected %d)." % [m.schema_version, SUPPORTED_SCHEMA_VERSION],
			"manifest": null,
		}
	if not VALID_TYPES.has(m.type):
		return {"ok": false, "error": "Invalid mod type '%s' (must be base, extension, or total_conversion)." % m.type, "manifest": null}

	m.dependencies = []
	if data.has("dependencies") and data["dependencies"] is Array:
		for d: Variant in data["dependencies"]:
			m.dependencies.append(str(d))

	m.conflicts = []
	if data.has("conflicts") and data["conflicts"] is Array:
		for c: Variant in data["conflicts"]:
			m.conflicts.append(str(c))

	return {"ok": true, "error": "", "manifest": m}


func to_dict() -> Dictionary:
	return {
		"id": id,
		"name": name,
		"version": version,
		"schema_version": schema_version,
		"author": author,
		"description": description,
		"type": type,
		"load_order": load_order,
		"dependencies": dependencies.duplicate(),
		"conflicts": conflicts.duplicate(),
		"assets_root": assets_root,
		"source_dir": source_dir,
		"is_builtin": is_builtin,
		"enabled": enabled,
	}
