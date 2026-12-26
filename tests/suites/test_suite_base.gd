class_name TestSuiteBase
extends RefCounted
## Shared base class for modular Modciv headless test suites.

var root: Window
var _runner: Object


func _init(p_runner: Object, p_root: Window) -> void:
	_runner = p_runner
	root = p_root


func _assert(cond: bool, label: String) -> void:
	_runner.call("_assert", cond, label)


func run_all() -> void:
	pass


func _make_base_ruleset(tag: String) -> Ruleset:
	var dir_p: String = "user://test_v02_" + tag
	var cfg_p: String = "user://test_v02_%s_cfg.json" % tag
	ModZipImporter.remove_directory_recursive(dir_p)
	if FileAccess.file_exists(cfg_p):
		DirAccess.remove_absolute(cfg_p)
	var mm: ModManager = ModManager.new()
	mm.refresh_mods(dir_p, cfg_p)
	var rs: Ruleset = mm.compile_active_ruleset()
	ModZipImporter.remove_directory_recursive(dir_p)
	if FileAccess.file_exists(cfg_p):
		DirAccess.remove_absolute(cfg_p)
	return rs


func _clear_area_to_grassland(st: GameState, center: Vector2i, radius: int) -> void:
	for cell: Vector2i in HexMath.get_spiral(center, radius, st.map_width, st.map_height, st.wrap_x, st.wrap_y):
		var t: Dictionary = st.get_tile(cell)
		t["terrain"] = "grassland"
		t["feature"] = ""
		t["resource"] = ""
		t["improvement"] = ""
		t["natural_wonder"] = ""
		t["river_edges"] = 0
		t["has_road"] = false
		t["ruin"] = ""
	for cs_k: Variant in st.city_states.keys().duplicate():
		var cs_d: Dictionary = st.city_states[cs_k] as Dictionary
		var cs_c: Vector2i = Vector2i(int(cs_d.get("x", -100)), int(cs_d.get("y", -100)))
		if HexMath.hex_distance_map(center, cs_c, st.map_width, st.wrap_x, st.map_height, st.wrap_y) <= radius + 2:
			st.city_states.erase(cs_k)
	for nw_k: Variant in st.natural_wonders.keys().duplicate():
		var nw_d: Dictionary = st.natural_wonders[nw_k] as Dictionary
		var nw_c: Vector2i = Vector2i(int(nw_d.get("x", -100)), int(nw_d.get("y", -100)))
		if HexMath.hex_distance_map(center, nw_c, st.map_width, st.wrap_x, st.map_height, st.wrap_y) <= radius:
			st.natural_wonders.erase(nw_k)


func _count_scroll_containers_recursive(node: Node) -> int:
	if node == null:
		return 0
	var cnt: int = 1 if (node is ScrollContainer) else 0
	for ch: Node in node.get_children():
		cnt += _count_scroll_containers_recursive(ch)
	return cnt


func _write_custom_zip(zip_path: String, file_map: Dictionary) -> void:
	var packer: ZIPPacker = ZIPPacker.new()
	packer.open(zip_path)
	for rel_var: Variant in file_map.keys():
		var rel: String = str(rel_var)
		packer.start_file(rel)
		packer.write_file(str(file_map[rel]).to_utf8_buffer())
		packer.close_file()
	packer.close()
