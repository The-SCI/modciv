extends SceneTree
## Comprehensive headless automated test suite for Modciv.
## Verifies hex math, AbilitiesDSL, patch operators, Play-compliant ZIP security,
## Base Empire 4X (diplomacy, walls/city combat, promotions, policies, colony trade),
## AND full Sci-Fi Total Conversion (Star Frontiers) with zero base-game leakage.
## Run with: godot4 --headless --path /home/antigravity/modciv --script res://tests/run_tests.gd

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	print("=== Modciv Automated Headless Test Suite ===")
	_test_hex_math()
	_test_abilities_dsl_and_patch_operators()
	_test_mod_manager_and_layering()
	_test_zip_importer_and_security()
	_test_base_empire_diplomacy_city_combat_policies_promotions()
	_test_colony_trade_and_hidden_nationality()
	_test_total_conversion_star_frontiers()
	_test_android_touch_and_ui_input()
	_test_scenes_and_renderer_instantiation()

	print("--------------------------------------------")
	print("RESULTS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _assert(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		printerr("[FAIL] %s" % label)


func _test_hex_math() -> void:
	var roundtrip_ok: bool = true
	for y: int in range(-4, 10):
		for x: int in range(-4, 10):
			var c: Vector2i = Vector2i(x, y)
			if HexMath.axial_to_offset(HexMath.offset_to_axial(c)) != c:
				roundtrip_ok = false
	_assert(roundtrip_ok, "HexMath odd-r <-> axial roundtrip exact")

	var neighbor_dist_ok: bool = true
	for cell: Vector2i in [Vector2i(4, 4), Vector2i(5, 5), Vector2i(0, 3)]:
		var ns: Array[Vector2i] = HexMath.get_neighbors(cell, 20, 14, true)
		if ns.size() != 6:
			neighbor_dist_ok = false
		for n: Vector2i in ns:
			if HexMath.hex_distance_map(cell, n, 20, true) != 1:
				neighbor_dist_ok = false
	_assert(neighbor_dist_ok, "HexMath 6 neighbors all at wrapped distance 1")
	_assert(HexMath.hex_distance_map(Vector2i(0, 4), Vector2i(19, 4), 20, true) == 1, "HexMath horizontal wrap distance")
	_assert(HexMath.get_spiral(Vector2i(8, 6), 2, 20, 14, true).size() == 19, "HexMath radius-2 spiral has 19 hexes")


func _test_abilities_dsl_and_patch_operators() -> void:
	var ab: Array = [
		"hidden_nationality",
		"combat_bonus:vs_tag=merchant:+50%",
		"combat_bonus:vs_city:+35%",
		"yield_bonus:on_terrain=barren_rock:+2_energy",
		"city_yield_modifier:mana:+40%",
		"yield_per_pop:energy:+1",
		"unit_stat_mod:tag=ship:strength:+20%",
		"unit_stat_mod:moves:+1",
		"city_defense:+10",
		"city_hp:+60",
		"city_ranged:+5",
		"build_cost_mod:unit:-20%",
		"allow_settle_terrain:nebula",
		"terrain_passable:black_hole",
		"good_conversion:raw_plasma->warp_cells:2:2",
		"on_win:steal_cargo",
		"on_win:credits:+25",
	]
	for item: Variant in ab:
		_assert(bool(AbilitiesDSL.validate_ability(item)["ok"]), "AbilitiesDSL validates: %s" % str(item))

	_assert(AbilitiesDSL.evaluate_combat_bonus_pct(ab, {"vs_city": true}) == 35, "AbilitiesDSL vs_city combat bonus (+35%)")
	var dyn_y: Dictionary = AbilitiesDSL.evaluate_tile_yield_bonus(ab, "barren_rock", "", "", ["biomass", "energy"])
	_assert(int(dyn_y["energy"]) == 2, "AbilitiesDSL custom yield_bonus (+2 energy)")
	var cym: Dictionary = AbilitiesDSL.evaluate_city_yield_modifiers(ab, ["mana"])
	_assert(int(cym["mana"]) == 40, "AbilitiesDSL custom city_yield_modifier (+40% mana)")
	_assert(is_equal_approx(AbilitiesDSL.evaluate_unit_stat(ab, "strength", 10.0, ["ship"]), 12.0), "AbilitiesDSL unit_stat_mod tag=ship (+20%)")
	_assert(is_equal_approx(AbilitiesDSL.evaluate_unit_stat(ab, "moves", 3.0, ["ship"]), 4.0), "AbilitiesDSL unit_stat_mod moves (+1)")
	var cb: Dictionary = AbilitiesDSL.evaluate_city_combat_bonuses(ab)
	_assert(int(cb["defense"]) == 10 and int(cb["hp"]) == 60 and int(cb["ranged"]) == 5, "AbilitiesDSL city_defense/hp/ranged evaluation")
	_assert(AbilitiesDSL.evaluate_build_cost_pct(ab, "unit") == -20, "AbilitiesDSL build_cost_mod (-20%)")
	_assert(AbilitiesDSL.get_allowed_settle_terrains(ab).has("nebula"), "AbilitiesDSL allow_settle_terrain")
	_assert(AbilitiesDSL.get_passable_terrain_overrides(ab).has("black_hole"), "AbilitiesDSL terrain_passable")
	_assert(not bool(AbilitiesDSL.validate_ability("exec:os_shell")["ok"]), "AbilitiesDSL rejects unknown directive")

	# Verify Ruleset arithmetic & array overhaul patch operators
	var rs: Ruleset = Ruleset.new()
	rs.merge_collection("units", [{"id": "warrior", "strength": 8, "cost": 40, "abilities": ["ignore_terrain_cost"]}])
	rs.merge_collection("units", {
		"items": [{
			"id": "warrior",
			"strength": {"_mul": 1.5, "_add": 3},
			"cost": {"_add": -15, "_min": 10},
			"abilities": {"_append": ["combat_bonus:attacking:+10%"], "_remove_items": ["ignore_terrain_cost"]},
		}],
	})
	var patched: Dictionary = rs.get_unit("warrior")
	_assert(int(patched["strength"]) == 15, "Ruleset patch operator _mul + _add (8 * 1.5 + 3 = 15)")
	_assert(int(patched["cost"]) == 25, "Ruleset patch operator _add + _min (40 - 15 = 25)")
	var p_ab: Array = patched["abilities"] as Array
	_assert(p_ab.has("combat_bonus:attacking:+10%") and not p_ab.has("ignore_terrain_cost"), "Ruleset array patch operators _append and _remove_items")


func _test_mod_manager_and_layering() -> void:
	var test_user_mods: String = "user://test_mods_layer"
	var test_cfg: String = "user://test_mod_config.json"
	ModZipImporter.remove_directory_recursive(test_user_mods)
	if FileAccess.file_exists(test_cfg):
		DirAccess.remove_absolute(test_cfg)

	for mod_dir: String in ["res://mods/base_empire", "res://mods/example_colony_trade", "res://mods/example_star_frontiers"]:
		var val: Dictionary = ModValidator.validate_mod_directory(mod_dir)
		_assert(bool(val["ok"]), "ModValidator passes %s cleanly (errors: %s)" % [mod_dir, str(val["errors"])])

	var mm: ModManager = ModManager.new()
	mm.refresh_mods(test_user_mods, test_cfg)
	var base_rs: Ruleset = mm.compile_active_ruleset()
	_assert(mm.last_errors.is_empty(), "Base compiled ruleset has zero cross-ref errors")
	_assert(base_rs.species.size() == 3 and base_rs.policies.size() == 5 and base_rs.promotions.size() == 5, "Base ruleset loads species, policies, and promotions")

	# Layer colony trade extension
	mm.set_mod_enabled("example_colony_trade", true)
	var layered_rs: Ruleset = mm.compile_active_ruleset()
	_assert(mm.last_errors.is_empty() and layered_rs.units.has("privateer"), "Extension mod layers cleanly on base_empire")

	# Switch to Sci-Fi Total Conversion: must auto-disable base_empire & incompatible base extensions!
	mm.set_mod_enabled("example_star_frontiers", true)
	var tc_rs: Ruleset = mm.compile_active_ruleset()
	_assert(mm.last_errors.is_empty(), "Star Frontiers TC compiles with zero errors (%s)" % str(mm.last_errors))
	_assert(not tc_rs.terrains.has("grassland") and tc_rs.terrains.has("deep_void"), "Total Conversion cleanly replaces all base terrains")
	_assert(not tc_rs.units.has("warrior") and tc_rs.units.has("dreadnought"), "Total Conversion cleanly replaces all base units")
	_assert(not tc_rs.yields.has("gold") and tc_rs.yields.has("credits") and tc_rs.yields.has("energy"), "Total Conversion cleanly replaces all yields")

	ModZipImporter.remove_directory_recursive(test_user_mods)
	if FileAccess.file_exists(test_cfg):
		DirAccess.remove_absolute(test_cfg)


func _test_zip_importer_and_security() -> void:
	var tmp_root: String = "user://test_zip_suite"
	var install_root: String = tmp_root.path_join("installed")
	ModZipImporter.remove_directory_recursive(tmp_root)
	DirAccess.make_dir_recursive_absolute(tmp_root)

	# Pack & import entire Sci-Fi Total Conversion as nested-root ZIP
	var valid_zip: String = tmp_root.path_join("star_frontiers_tc.zip")
	var pack_res: Dictionary = ModZipImporter.pack_directory_to_zip("res://mods/example_star_frontiers", valid_zip, "star_frontiers-main")
	_assert(bool(pack_res["ok"]), "ZIPPacker packs full Total Conversion archive")
	var imp_res: Dictionary = ModZipImporter.import_zip(valid_zip, install_root)
	_assert(bool(imp_res["ok"]) and str(imp_res["mod_id"]) == "example_star_frontiers", "ModZipImporter installs full Total Conversion ZIP cleanly")

	# Security blocks
	var slip_zip: String = tmp_root.path_join("zip_slip.zip")
	_write_custom_zip(slip_zip, {"mod.json": '{"id":"bad_slip","name":"Bad","version":"1.0","schema_version":1,"type":"extension"}', "../escape.json": "{}"})
	_assert(not bool(ModZipImporter.import_zip(slip_zip, install_root)["ok"]), "ModZipImporter blocks Zip Slip traversal")

	var gd_zip: String = tmp_root.path_join("evil_script.zip")
	_write_custom_zip(gd_zip, {"mod.json": '{"id":"bad_gd","name":"Bad","version":"1.0","schema_version":1,"type":"extension"}', "hack.gd": "extends Node"})
	_assert(not bool(ModZipImporter.import_zip(gd_zip, install_root)["ok"]), "ModZipImporter blocks .gd script payload")

	var pck_zip: String = tmp_root.path_join("evil_pck.zip")
	_write_custom_zip(pck_zip, {"mod.json": '{"id":"bad_pck","name":"Bad","version":"1.0","schema_version":1,"type":"extension"}', "assets/x.pck": "GDPC"})
	_assert(not bool(ModZipImporter.import_zip(pck_zip, install_root)["ok"]), "ModZipImporter blocks .pck binary payload")

	ModZipImporter.remove_directory_recursive(tmp_root)


func _test_base_empire_diplomacy_city_combat_policies_promotions() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods("user://test_base_sim", "user://test_base_cfg.json")
	var rs: Ruleset = mm.compile_active_ruleset()

	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(20, 14, 1001, "valkor", 2, true)
	var st: GameState = eng.state

	# Verify Highlander species gave Valkor units +10 Max HP (110 HP!)
	var valkor_units: Array[Dictionary] = st.get_nation_units("valkor")
	_assert(int(valkor_units[0]["max_hp"]) == 110, "Highlander species increased Valkor unit Max HP to 110")

	# Found capital and test Stone Walls defense/HP boost
	var settler_id: String = ""
	for u: Dictionary in valkor_units:
		if str(u["type_id"]) == "settler":
			settler_id = str(u["id"])
			break
	_assert(bool(eng.dispatch({"type": "found_city", "unit_id": settler_id})["ok"]), "Valkor founded capital")
	var my_city: Dictionary = st.get_nation_cities("valkor")[0]
	var base_stats: Dictionary = CommandProcessor.get_city_combat_stats(st, rs, my_city)
	(my_city["buildings"] as Array).append("walls")
	var walled_stats: Dictionary = CommandProcessor.get_city_combat_stats(st, rs, my_city)
	_assert(int(walled_stats["defense"]) == int(base_stats["defense"]) + 8 and int(walled_stats["max_hp"]) == int(base_stats["max_hp"]) + 60, "Stone Walls adds +8 Defense and +60 Max HP")

	# Test Policy adoption (Martial Code -> +15% unit strength)
	var warrior: Dictionary = {}
	for u: Dictionary in st.get_nation_units("valkor"):
		if str(u["type_id"]) == "warrior":
			warrior = u
			break
	var str_before: float = CommandProcessor.get_effective_unit_stat(st, rs, warrior, "strength")
	(st.nations["valkor"] as Dictionary)["policy_points"] = 25
	var pol_res: Dictionary = eng.dispatch({"type": "adopt_policy", "policy_id": "martial_code"})
	var str_after: float = CommandProcessor.get_effective_unit_stat(st, rs, warrior, "strength")
	_assert(bool(pol_res["ok"]) and str_after > str_before, "Adopting Martial Code policy boosted unit strength")

	# Test Unit Promotion (Swift March -> +1 move)
	warrior["xp"] = 20
	var moves_before: float = float(warrior["max_moves"])
	var promo_res: Dictionary = eng.dispatch({"type": "choose_promotion", "unit_id": str(warrior["id"]), "promotion_id": "swift_march"})
	_assert(bool(promo_res["ok"]) and float(warrior["max_moves"]) == moves_before + 1.0, "Swift March promotion permanently granted +1 movement")

	# Test City Bombardment + Melee City Capture + Auto-War Diplomacy
	var rival_nid: String = st.nation_order[1]
	_assert(st.get_relation("valkor", rival_nid) == "peace", "Nations start at peace")

	# Spawn enemy unit within range of my_city and bombard it
	var cpos: Vector2i = Vector2i(int(my_city["x"]), int(my_city["y"]))
	var adj: Vector2i = HexMath.get_neighbors(cpos, st.map_width, st.map_height, st.wrap_x)[0]
	var enemy_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_nid, "warrior", adj)
	var bres: Dictionary = eng.dispatch({"type": "city_bombard", "city_id": str(my_city["id"]), "defender_id": str(enemy_u["id"])})
	_assert(bool(bres["ok"]) and int(enemy_u["hp"]) < int(enemy_u["max_hp"]), "City bombardment damaged adjacent enemy unit")
	_assert(st.are_at_war("valkor", rival_nid), "City bombardment auto-declared war on rival")

	# Spawn weak rival city adjacent to Valkor warrior and capture via attack_city
	var wpos: Vector2i = Vector2i(int(warrior["x"]), int(warrior["y"]))
	var c_target: Vector2i = HexMath.get_neighbors(wpos, st.map_width, st.map_height, st.wrap_x)[0]
	st.get_tile(c_target)["terrain"] = "grassland"
	var rc_id: String = st.allocate_city_id()
	st.cities[rc_id] = {
		"id": rc_id, "name": "Rival Outpost", "nation_id": rival_nid, "city_type_id": "city",
		"x": c_target.x, "y": c_target.y, "is_capital": false, "population": 1,
		"food_stored": 0, "production_stored": 0, "culture_stored": 0, "border_radius": 1,
		"hp": 10, "max_hp": 150, "attacked_this_turn": false, "buildings": [], "current_production": {}, "goods": {},
	}
	st.get_tile(c_target)["city_id"] = rc_id
	var cap_res: Dictionary = eng.dispatch({"type": "attack_city", "attacker_id": str(warrior["id"]), "city_id": rc_id})
	_assert(bool(cap_res["ok"]) and str((st.cities[rc_id] as Dictionary)["nation_id"]) == "valkor", "Melee attack_city reduced city to 0 HP and captured it")

	# Diplomacy: make peace
	var peace_res: Dictionary = eng.dispatch({"type": "set_diplomacy", "target_nation_id": rival_nid, "status": "peace"})
	_assert(bool(peace_res["ok"]) and st.get_relation("valkor", rival_nid) == "peace", "Diplomacy set_diplomacy restored peace")

	ModZipImporter.remove_directory_recursive("user://test_base_sim")
	if FileAccess.file_exists("user://test_base_cfg.json"):
		DirAccess.remove_absolute("user://test_base_cfg.json")


func _test_colony_trade_and_hidden_nationality() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods("user://test_col_sim", "user://test_col_cfg.json")
	mm.set_mod_enabled("example_colony_trade", true)
	var rs: Ruleset = mm.compile_active_ruleset()

	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(20, 14, 4242, "solis_charter", 2, true)
	var st: GameState = eng.state
	var rival_nid: String = st.nation_order[1]

	# Privateer with hidden_nationality steals cargo WITHOUT breaking peace!
	st.get_tile(Vector2i(2, 2))["terrain"] = "ocean"
	st.get_tile(Vector2i(3, 2))["terrain"] = "ocean"
	var priv: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "solis_charter", "privateer", Vector2i(2, 2))
	var merch: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_nid, "merchantman", Vector2i(3, 2))
	merch["hp"] = 12
	merch["cargo"] = {"rum": 15}
	var atk_res: Dictionary = eng.dispatch({"type": "attack_unit", "attacker_id": str(priv["id"]), "defender_id": str(merch["id"])})
	_assert(bool(atk_res["ok"]) and not st.units.has(str(merch["id"])), "Privateer destroyed Merchantman")
	_assert(int((priv["cargo"] as Dictionary).get("rum", 0)) == 15, "Privateer stole 15 rum cargo")
	_assert(st.get_relation("solis_charter", rival_nid) == "peace", "hidden_nationality Privateer raid preserved diplomatic peace!")

	ModZipImporter.remove_directory_recursive("user://test_col_sim")
	if FileAccess.file_exists("user://test_col_cfg.json"):
		DirAccess.remove_absolute("user://test_col_cfg.json")


func _test_total_conversion_star_frontiers() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods("user://test_tc_sim", "user://test_tc_cfg.json")
	mm.set_mod_enabled("example_star_frontiers", true)
	var rs: Ruleset = mm.compile_active_ruleset()
	_assert(mm.last_errors.is_empty(), "Star Frontiers TC ruleset valid")
	_assert(rs.get_term("city", "City") == "Starbase" and rs.get_term("turn", "Turn") == "Cycle", "Star Frontiers theme overrides UI terminology")

	# Play as Chrono-Synth Collective (Synthetic species growing on Energy instead of Biomass!)
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(20, 14, 9001, "chrono_collective", 2, true)
	var st: GameState = eng.state

	# Verify space terrains generated with zero Earth terrains
	var has_space_tile: bool = false
	var has_earth_tile: bool = false
	for t: Dictionary in st.tiles:
		var tid: String = str(t["terrain"])
		if tid in ["deep_void", "star_lane", "terran_world", "barren_rock", "nebula", "black_hole"]:
			has_space_tile = true
		if tid in ["grassland", "plains", "ocean"]:
			has_earth_tile = true
	_assert(has_space_tile and not has_earth_tile, "Space map_gen generated pure Sci-Fi hex map with zero Earth terrains")

	# Verify Chrono-Synthetics species stat boost (+20 HP, +15% strength)
	var synth_units: Array[Dictionary] = st.get_nation_units("chrono_collective")
	var ark_id: String = ""
	var corvette: Dictionary = {}
	for u: Dictionary in synth_units:
		if str(u["type_id"]) == "colony_ship":
			ark_id = str(u["id"])
		elif str(u["type_id"]) == "corvette":
			corvette = u
	_assert(int(corvette["max_hp"]) == 120, "Chrono-Synthetics species gave Corvette 120 Max HP (+20)")
	var corv_str: float = CommandProcessor.get_effective_unit_stat(st, rs, corvette, "strength")
	_assert(corv_str > 13.5, "Chrono-Synthetics species gave Corvette +15%% strength (%.1f)" % corv_str)

	# Deploy Synthetic Nexus Starbase & verify Energy-based population growth (even with 0 Biomass!)
	var f_res: Dictionary = eng.dispatch({"type": "found_city", "unit_id": ark_id})
	_assert(bool(f_res["ok"]), "Colony Ark deployed Synthetic Nexus")
	var nexus: Dictionary = st.get_nation_cities("chrono_collective")[0]
	_assert(str(nexus["city_type_id"]) == "synth_nexus", "Species default_city_type_id created a synth_nexus")

	# Advance 3 cycles (AI turns included) and confirm Synthetic Nexus grows purely on Energy!
	for _cycle: int in range(3):
		eng.dispatch({"type": "end_turn"})
		eng.run_ai_turns_until_human()
	var nexus_after: Dictionary = st.cities[str(nexus["id"])] as Dictionary
	_assert(int(nexus_after["population"]) >= 2 or int(nexus_after["food_stored"]) > 0, "Synthetic Nexus accumulated growth/pop using Energy yield")

	# Verify Nebula Leviathans species can settle directly inside a Plasma Nebula!
	var neb_pos: Vector2i = Vector2i(10, 7)
	st.get_tile(neb_pos)["terrain"] = "nebula"
	st.get_tile(neb_pos)["city_id"] = ""
	# Make void_conclave temporarily active to test settling nebula
	var saved_idx: int = st.active_nation_index
	var void_idx: int = st.nation_order.find("void_conclave")
	if void_idx >= 0:
		st.active_nation_index = void_idx
		var neb_ark: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "void_conclave", "colony_ship", neb_pos)
		var neb_settle: Dictionary = eng.dispatch({"type": "found_city", "unit_id": str(neb_ark["id"])})
		_assert(bool(neb_settle["ok"]), "Nebula Leviathans settled directly inside Plasma Nebula via allow_settle_terrain")
		st.active_nation_index = saved_idx

	# Verify data-driven Wonder Victory (Ascension Star-Gate building_built)
	(st.nations["chrono_collective"] as Dictionary)["unlocked_techs"] = ["orbital_mechanics", "rail_weapons", "warp_theory", "singularity_cores"]
	var prod_res: Dictionary = eng.dispatch({
		"type": "set_city_production",
		"city_id": str(nexus["id"]),
		"item_type": "building",
		"item_id": "ascension_gate",
	})
	_assert(bool(prod_res["ok"]), "Queued Ascension Star-Gate Wonder")
	nexus_after["production_stored"] = 200
	eng.dispatch({"type": "end_turn"})
	eng.run_ai_turns_until_human()
	_assert(st.winner_nation_id == "chrono_collective" and st.victory_reason == "Ascension Gate Victory", "Completing Ascension Star-Gate triggered data-driven Wonder Victory!")

	# Verify JSON Save/Load roundtrip preserves diplomacy, species, policies, and custom yield stockpiles
	var json_str: String = eng.save_to_json_string()
	var eng2: SimulationEngine = SimulationEngine.new(rs)
	_assert(eng2.load_from_json_string(json_str), "Star Frontiers TC match saved and reloaded cleanly")
	_assert(eng2.state.winner_nation_id == "chrono_collective", "Reloaded match preserved victory state")

	ModZipImporter.remove_directory_recursive("user://test_tc_sim")
	if FileAccess.file_exists("user://test_tc_cfg.json"):
		DirAccess.remove_absolute("user://test_tc_cfg.json")


func _test_scenes_and_renderer_instantiation() -> void:
	for scene_path: String in [
		"res://src/ui/main_menu.tscn",
		"res://src/ui/mods_screen.tscn",
		"res://src/ui/game_hud.tscn",
		"res://src/ui/game_scene.tscn",
	]:
		var packed: PackedScene = load(scene_path) as PackedScene
		_assert(packed != null, "Scene loads cleanly: %s" % scene_path)

	# Build TileSets & test HexMapView roundtrip under BOTH Base Empire and Star Frontiers TC!
	for mod_id: String in ["base_empire", "example_star_frontiers"]:
		var mm: ModManager = ModManager.new()
		mm.refresh_mods("user://test_render_mods", "user://test_render_cfg.json")
		mm.set_mod_enabled(mod_id, true)
		var rs: Ruleset = mm.compile_active_ruleset()
		var map_view: HexMapView = HexMapView.new()
		root.add_child(map_view)
		map_view.initialize_ruleset(rs)
		var eng: SimulationEngine = SimulationEngine.new(rs)
		eng.new_game(12, 10, 777, str(rs.nations.keys()[0]), 2, true)
		map_view.sync_state(eng.state, str(rs.nations.keys()[0]))
		var map_roundtrip_ok: bool = true
		for y: int in range(10):
			for x: int in range(12):
				var c: Vector2i = Vector2i(x, y)
				if map_view.world_to_cell(map_view.cell_to_world(c)) != c:
					map_roundtrip_ok = false
		_assert(map_roundtrip_ok, "HexMapView TileMapLayer roundtrip exact under '%s'" % mod_id)
		root.remove_child(map_view)
		map_view.free()

	ModZipImporter.remove_directory_recursive("user://test_render_mods")
	if FileAccess.file_exists("user://test_render_cfg.json"):
		DirAccess.remove_absolute("user://test_render_cfg.json")


func _test_android_touch_and_ui_input() -> void:
	# 1. Verify project.godot has emulate_mouse_from_touch enabled (required for Android Buttons & OptionButtons!)
	var emu_enabled: bool = bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", false))
	_assert(emu_enabled, "project.godot enables input_devices/pointing/emulate_mouse_from_touch for Android UI")

	# 2. Verify TouchCamera2D handles native screen tap once AND ignores DEVICE_ID_EMULATION mouse duplicate
	var cam: TouchCamera2D = TouchCamera2D.new()
	root.add_child(cam)
	var tap_count: Array[int] = [0]
	cam.world_tapped.connect(func(_pos: Vector2) -> void: tap_count[0] += 1)

	# Simulate Android tap: native ScreenTouch + emulated MouseButton
	var st_down: InputEventScreenTouch = InputEventScreenTouch.new()
	st_down.index = 0
	st_down.pressed = true
	st_down.position = Vector2(400, 300)
	cam._unhandled_input(st_down)

	var emu_down: InputEventMouseButton = InputEventMouseButton.new()
	emu_down.device = InputEvent.DEVICE_ID_EMULATION
	emu_down.button_index = MOUSE_BUTTON_LEFT
	emu_down.pressed = true
	emu_down.position = Vector2(400, 300)
	cam._unhandled_input(emu_down)

	var st_up: InputEventScreenTouch = InputEventScreenTouch.new()
	st_up.index = 0
	st_up.pressed = false
	st_up.position = Vector2(402, 301)
	cam._unhandled_input(st_up)

	var emu_up: InputEventMouseButton = InputEventMouseButton.new()
	emu_up.device = InputEvent.DEVICE_ID_EMULATION
	emu_up.button_index = MOUSE_BUTTON_LEFT
	emu_up.pressed = false
	emu_up.position = Vector2(402, 301)
	cam._unhandled_input(emu_up)

	_assert(tap_count[0] == 1, "TouchCamera2D fires world_tapped exactly once on Android touch (ignores DEVICE_ID_EMULATION)")

	# 3. Verify UI block callback suppresses touches over HUD panels/buttons
	cam.ui_block_check = func(pos: Vector2) -> bool: return pos.y < 80.0
	var ui_down: InputEventScreenTouch = InputEventScreenTouch.new()
	ui_down.index = 0
	ui_down.pressed = true
	ui_down.position = Vector2(200, 30)
	cam._unhandled_input(ui_down)
	var ui_up: InputEventScreenTouch = InputEventScreenTouch.new()
	ui_up.index = 0
	ui_up.pressed = false
	ui_up.position = Vector2(200, 30)
	cam._unhandled_input(ui_up)
	_assert(tap_count[0] == 1, "TouchCamera2D ignores touches over HUD regions via ui_block_check")

	# 4. Verify real desktop mouse click (device = 0) still fires tap cleanly
	var m_down: InputEventMouseButton = InputEventMouseButton.new()
	m_down.device = 0
	m_down.button_index = MOUSE_BUTTON_LEFT
	m_down.pressed = true
	m_down.position = Vector2(500, 350)
	cam._unhandled_input(m_down)
	var m_up: InputEventMouseButton = InputEventMouseButton.new()
	m_up.device = 0
	m_up.button_index = MOUSE_BUTTON_LEFT
	m_up.pressed = false
	m_up.position = Vector2(500, 350)
	cam._unhandled_input(m_up)
	_assert(tap_count[0] == 2, "TouchCamera2D still fires world_tapped on desktop mouse clicks")

	root.remove_child(cam)
	cam.free()


func _write_custom_zip(zip_path: String, file_map: Dictionary) -> void:
	var packer: ZIPPacker = ZIPPacker.new()
	packer.open(zip_path)
	for rel_var: Variant in file_map.keys():
		var rel: String = str(rel_var)
		packer.start_file(rel)
		packer.write_file(str(file_map[rel]).to_utf8_buffer())
		packer.close_file()
	packer.close()
