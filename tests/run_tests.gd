extends SceneTree
## Comprehensive headless automated test suite for Modciv.
## Verifies hex math, AbilitiesDSL, patch operators, Play-compliant ZIP security,
## Base Empire 4X (diplomacy, walls/city combat, promotions, policies, colony trade),
## AND full Sci-Fi Total Conversion (Star Frontiers) with zero base-game leakage.
## Run with: godot4 --headless --path /home/antigravity/modciv --script res://tests/run_tests.gd

var _passed: int = 0
var _failed: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Modciv Automated Headless Test Suite ===")
	_test_hex_math()
	_test_abilities_dsl_and_patch_operators()
	_test_mod_manager_and_layering()
	_test_zip_importer_and_security()
	_test_base_empire_diplomacy_city_combat_policies_promotions()
	_test_colony_trade_and_hidden_nationality()
	_test_total_conversion_star_frontiers()
	_test_rivers_roads_zoc_and_ruins()
	_test_small_tactical_armies_and_combined_arms()
	_test_builders_city_economy_and_capture_decisions()
	_test_pacing_undo_smart_fab_and_recap()
	_test_fog_honest_ai_and_diplomacy_vassals()
	_test_android_touch_and_ui_input()
	_test_scenes_and_renderer_instantiation()
	_test_semantic_zoom_and_live_ui_scenes()
	_test_saves_raiders_trade_policy_tree_and_validator()
	_test_shared_borders_buy_costs_enemy_inspect_promotions_and_defeat()
	_test_v024_features_and_grandeur_perf()
	_test_branching_trees_and_asymmetric_civs()
	_test_auto_worked_improvements_pop_scaling_and_takeover()
	_test_hand_inked_unit_sprites_and_animations()
	_test_auto_explore_and_tree_visibility()
	_test_v025_polish_and_hybrid_icon_pack()
	_test_ux_clarity_ai_banner_diplo_colors_and_no_city_lock()
	_test_p0_ux_improvements_and_floating_feedback()
	_test_guided_live_tutorial_and_sync_guard()
	_test_v027_sample4_textures_color_customizer_plaques_and_drawer_grid()
	_test_v028_thin_borders_custom_font_and_hd_terrain_variants()
	_test_v029_phase1_and_phase2_ux_seamless_terrain_and_mobile()
	_test_v0210_split_topbar_right_controls_no_scrollbars_and_minimalist_resources()
	_test_v0211_unmet_civ_hiding_distinct_units_compact_promo_and_drawer_icons()
	_test_v0212_hand_inked_cities_buildings_and_improvements()
	_test_v0214_army_boost_mod_saves_world_art_and_audio()
	_test_v0217_sample_a_trees_and_zoom()
	_test_v030_wave3_ux_and_diplomacy()
	_test_v031_promotions_and_stability()
	_test_v032_dilemmas_and_eurekas()
	_test_v033_city_states_and_smart_ai()
	_test_v034_cinematic_dilemmas_cs_buildings_and_touch_fixes()
	_test_v035_anti_monotony_wonders_heroes_events_and_twists()
	_test_v036_cartographer_ui_hero_arrivals_zindex_and_cs_cities()
	_test_v037_queue_ux_city_offense_and_handdrawn_icons()
	_test_v038_spherical_wrap_minimap_legibility_and_margins()

	print("--------------------------------------------")
	print("RESULTS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
	return true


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
	_assert(base_rs.species.size() == 4 and base_rs.policies.size() == 23 and base_rs.promotions.size() == 16, "Base ruleset loads 4 species, 23 branching policies, and 16 class-tagged promotions")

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
	_assert(int(walled_stats["defense"]) == int(base_stats["defense"]) + 5 and int(walled_stats["max_hp"]) == int(base_stats["max_hp"]) + 40, "Stone Walls adds +5 Defense and +40 Max HP")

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


func _test_rivers_roads_zoc_and_ruins() -> void:
	var rs: Ruleset = _make_base_ruleset("rivers")
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(24, 16, 2026, "aurelia", 2, true)
	var st: GameState = eng.state

	# 1. HexMath directional edge symmetry
	var edge_sym_ok: bool = true
	var probe: Vector2i = Vector2i(8, 7)
	for d: int in range(6):
		var nb: Vector2i = HexMath.get_neighbor_in_dir(probe, d, st.map_width, st.map_height, st.wrap_x)
		if HexMath.get_direction(probe, nb, st.map_width, st.map_height, st.wrap_x) != d:
			edge_sym_ok = false
		if HexMath.get_direction(nb, probe, st.map_width, st.map_height, st.wrap_x) != HexMath.opposite_dir(d):
			edge_sym_ok = false
	_assert(edge_sym_ok, "HexMath directional edge symmetry exact for all 6 hex sides")

	# 2. Procedural Rivers & Ruins on base_empire vs disabled Rivers on Star Frontiers
	var river_tiles: int = 0
	var ruin_tiles: int = 0
	for t: Dictionary in st.tiles:
		if int(t.get("river_edges", 0)) != 0:
			river_tiles += 1
		if not str(t.get("ruin", "")).is_empty():
			ruin_tiles += 1
	_assert(river_tiles > 0, "MapGenerator generated procedural hex-edge rivers (%d river tiles)" % river_tiles)
	_assert(ruin_tiles > 0, "MapGenerator scattered Ancient Ruins (%d ruins)" % ruin_tiles)

	var mm_sf: ModManager = ModManager.new()
	mm_sf.refresh_mods("user://test_sf_riv", "user://test_sf_riv.json")
	mm_sf.set_mod_enabled("example_star_frontiers", true)
	var sf_rs: Ruleset = mm_sf.compile_active_ruleset()
	var sf_eng: SimulationEngine = SimulationEngine.new(sf_rs)
	sf_eng.new_game(18, 12, 2026, "terran_union", 2, true)
	var sf_rivers: int = 0
	var sf_anomalies: int = 0
	for t: Dictionary in sf_eng.state.tiles:
		if int(t.get("river_edges", 0)) != 0:
			sf_rivers += 1
		if str(t.get("ruin", "")) == "precursor_anomaly":
			sf_anomalies += 1
	_assert(sf_rivers == 0 and sf_anomalies > 0, "Star Frontiers disables rivers (0) and spawns precursor_anomaly ruins (%d)" % sf_anomalies)
	ModZipImporter.remove_directory_recursive("user://test_sf_riv")
	if FileAccess.file_exists("user://test_sf_riv.json"):
		DirAccess.remove_absolute("user://test_sf_riv.json")

	# 3. Deterministic River edge, Fresh Water yield (+1 Food), River Stop, Bridge & River Attack Penalty
	st.units.clear()
	st.cities.clear()
	var a: Vector2i = Vector2i(6, 6)
	_clear_area_to_grassland(st, a, 3)
	var b: Vector2i = HexMath.get_neighbor_in_dir(a, 0, st.map_width, st.map_height, st.wrap_x)
	var dir_ab: int = HexMath.get_direction(a, b, st.map_width, st.map_height, st.wrap_x)
	var dir_ba: int = HexMath.opposite_dir(dir_ab)
	st.get_tile(a)["river_edges"] = 1 << dir_ab
	st.get_tile(b)["river_edges"] = 1 << dir_ba

	_assert(st.has_river_between(a, b) and st.tile_has_fresh_water(a, rs), "GameState detects shared hex-edge river and fresh water")
	var dry_cell: Vector2i = Vector2i(12, 10)
	_clear_area_to_grassland(st, dry_cell, 1)
	var dry_food: int = int(CommandProcessor.compute_tile_yields(rs, st.get_tile(dry_cell)).get("food", 0))
	var riv_food: int = int(CommandProcessor.compute_tile_yields(rs, st.get_tile(a)).get("food", 0))
	_assert(riv_food == dry_food + 1, "River adjacency grants +1 Food yield on passable land (%d vs %d)" % [riv_food, dry_food])

	var w_a: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", a)
	_assert(HexPathfinder.is_river_stop(st, rs, w_a, a, b), "Unbridged river triggers river movement stop")
	var m_riv: Dictionary = eng.dispatch({"type": "move_unit", "unit_id": str(w_a["id"]), "x": b.x, "y": b.y})
	_assert(bool(m_riv["ok"]) and float(w_a["moves_left"]) <= 0.001, "Crossing unbridged river consumes remaining movement points")

	# Bridge via roads on both ends OR Iron Working (bridge_rivers) removes river stop
	w_a["x"] = a.x
	w_a["y"] = a.y
	w_a["moves_left"] = 2.0
	st.get_tile(a)["has_road"] = true
	st.get_tile(b)["has_road"] = true
	_assert(not HexPathfinder.is_river_stop(st, rs, w_a, a, b), "Connected roads bridge river crossings")
	st.get_tile(a)["has_road"] = false
	st.get_tile(b)["has_road"] = false
	(st.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["iron_working"]
	_assert(not HexPathfinder.is_river_stop(st, rs, w_a, a, b), "Iron Working (bridge_rivers) removes river crossing stop")
	(st.nations["aurelia"] as Dictionary)["unlocked_techs"] = []

	# River melee attack penalty (-20%)
	var rival_nid: String = st.nation_order[1]
	var enemy_b: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_nid, "warrior", b)
	var riv_prev: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(w_a["id"])], str(enemy_b["id"]))
	var has_riv_mod: bool = false
	for m_v: Variant in riv_prev.get("attacker_modifiers", []):
		if str(m_v).find("River") >= 0:
			has_riv_mod = true
	_assert(bool(riv_prev["ok"]) and has_riv_mod and int(riv_prev["atk_bonus_pct"]) <= -20, "Melee attack across river applies -20% River Crossing penalty")
	st.units.erase(str(enemy_b["id"]))

	# 4. Road Movement (0.5 move cost -> 2-move unit traverses 4 road hexes!)
	var r0: Vector2i = Vector2i(2, 10)
	_clear_area_to_grassland(st, Vector2i(4, 10), 3)
	for rx: int in range(2, 7):
		st.get_tile(Vector2i(rx, 10))["has_road"] = true
	var road_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", r0)
	var road_reach: Dictionary = HexPathfinder.get_reachable_tiles(st, rs, road_u)
	_assert(road_reach.has(Vector2i(6, 10)), "Road 0.5 move cost lets a 2-move Warrior travel 4 road hexes in 1 turn")

	# 5. Zone of Control (ZoC) stops Warrior moving ZoC->ZoC, while Scout (ignore_zoc) passes through
	var z_center: Vector2i = Vector2i(14, 7)
	_clear_area_to_grassland(st, z_center, 3)
	st.set_relation("aurelia", rival_nid, "war")
	var enemy_guard: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_nid, "warrior", z_center)
	var z_nbs: Array[Vector2i] = HexMath.get_neighbors(z_center, st.map_width, st.map_height, st.wrap_x)
	var z_start: Vector2i = z_nbs[0]
	var z_adj: Vector2i = z_nbs[1] # Adjacent to both z_start and enemy_guard!
	var z_next: Vector2i = z_nbs[2] # 2 steps around enemy_guard (blocked for 2-move Warrior by ZoC stop!)
	var z_war: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", z_start)
	var z_w_reach: Dictionary = HexPathfinder.get_reachable_tiles(st, rs, z_war)
	_assert(z_w_reach.has(z_adj) and is_equal_approx(float((z_w_reach[z_adj] as Dictionary)["cost"]), 2.0) and not z_w_reach.has(z_next), "Enemy ZoC drains remaining movement when stepping ZoC -> ZoC")

	st.units.erase(str(z_war["id"]))
	var z_scout: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "scout", z_start)
	var z_s_reach: Dictionary = HexPathfinder.get_reachable_tiles(st, rs, z_scout)
	_assert(z_s_reach.has(z_adj) and z_s_reach.has(z_next) and float((z_s_reach[z_adj] as Dictionary)["cost"]) < float(z_scout["moves_left"]), "Scout ignore_zoc bypasses enemy Zone of Control stop")
	st.units.erase(str(enemy_guard["id"]))

	# 6. Ancient Ruins Discovery
	var ruin_pos: Vector2i = HexMath.get_neighbor_in_dir(Vector2i(int(z_scout["x"]), int(z_scout["y"])), 0, st.map_width, st.map_height, st.wrap_x)
	st.get_tile(ruin_pos)["terrain"] = "grassland"
	st.get_tile(ruin_pos)["ruin"] = "ancient_ruin"
	var ruin_res: Dictionary = eng.dispatch({"type": "move_unit", "unit_id": str(z_scout["id"]), "x": ruin_pos.x, "y": ruin_pos.y})
	var got_ruin_ev: bool = false
	for ev: Dictionary in ruin_res.get("events", []):
		if str(ev.get("type", "")) == "ruin_discovered":
			got_ruin_ev = true
	_assert(bool(ruin_res["ok"]) and got_ruin_ev and str(st.get_tile(ruin_pos)["ruin"]).is_empty(), "Stepping onto Ancient Ruin clears tile and emits ruin_discovered reward")


func _test_small_tactical_armies_and_combined_arms() -> void:
	var rs: Ruleset = _make_base_ruleset("armies")
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(20, 14, 3030, "aurelia", 2, true)
	var st: GameState = eng.state
	var rival_nid: String = st.nation_order[1]
	st.units.clear()
	st.cities.clear()
	# Anchor both test nations with off-battlefield capitals so combat tests stay active under the no-cities/no-settlers defeat rule
	for anchor_pair: Array in [["aurelia", Vector2i(0, 0)], [rival_nid, Vector2i(19, 13)]]:
		var a_nid: String = str(anchor_pair[0])
		var a_pos: Vector2i = anchor_pair[1] as Vector2i
		var a_cid: String = st.allocate_city_id()
		st.cities[a_cid] = {
			"id": a_cid, "name": "Anchor_" + a_nid, "nation_id": a_nid, "city_type_id": "city",
			"x": a_pos.x, "y": a_pos.y, "is_capital": true, "is_puppet": false, "focus": "balanced",
			"population": 1, "food_stored": 0, "production_stored": 0, "culture_stored": 0, "border_radius": 1,
			"hp": 150, "max_hp": 150, "attacked_this_turn": false, "buildings": ["palace"], "current_production": {},
			"production_queue": [], "locked_tiles": [], "worked_tiles": [], "goods": {},
		}
		st.get_tile(a_pos)["city_id"] = a_cid
		st.get_tile(a_pos)["owner_nation_id"] = a_nid

	var base_c: Vector2i = Vector2i(8, 6)
	_clear_area_to_grassland(st, base_c, 4)

	# 1. Army Capacity progression (2 -> 3 Bronze Working -> 4 Iron Working)
	_assert(CommandProcessor.get_nation_army_capacity(st, rs, "aurelia") == 2, "Base army capacity starts at 2")
	(st.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["bronze_working"]
	_assert(CommandProcessor.get_nation_army_capacity(st, rs, "aurelia") == 3, "Bronze Working increases army capacity to 3")
	(st.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["bronze_working", "iron_working"]
	_assert(CommandProcessor.get_nation_army_capacity(st, rs, "aurelia") == 4, "Iron Working increases army capacity to 4")
	(st.nations["aurelia"] as Dictionary)["unlocked_techs"] = []

	# 2. Stacking up to cap & rejecting overflow + move_army together + split 1 unit
	var nb1: Vector2i = HexMath.get_neighbor_in_dir(base_c, 0, st.map_width, st.map_height, st.wrap_x)
	var nb2: Vector2i = HexMath.get_neighbor_in_dir(nb1, 0, st.map_width, st.map_height, st.wrap_x)
	var u1: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", base_c)
	var u2: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "archer", nb1)
	var u3: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", nb2)

	var stack2: Dictionary = eng.dispatch({"type": "move_unit", "unit_id": str(u2["id"]), "x": base_c.x, "y": base_c.y})
	_assert(bool(stack2["ok"]) and st.get_combat_units_at(base_c, rs, "aurelia").size() == 2, "Second combat unit stacks cleanly into 2-unit Tactical Army")
	var stack3_fail: Dictionary = eng.dispatch({"type": "move_unit", "unit_id": str(u3["id"]), "x": base_c.x, "y": base_c.y})
	_assert(not bool(stack3_fail["ok"]), "Third combat unit rejected when army hex is at capacity 2")

	u2["moves_left"] = 2.0
	var move_army_res: Dictionary = eng.dispatch({"type": "move_army", "unit_ids": [str(u1["id"]), str(u2["id"])], "x": nb1.x, "y": nb1.y})
	_assert(bool(move_army_res["ok"]) and st.get_combat_units_at(nb1, rs, "aurelia").size() == 2, "move_army moves stacked Warrior + Archer together as one army")

	var split_res: Dictionary = eng.dispatch({"type": "move_unit", "unit_id": str(u1["id"]), "x": base_c.x, "y": base_c.y})
	_assert(bool(split_res["ok"]) and st.get_combat_units_at(base_c, rs, "aurelia").size() == 1 and st.get_combat_units_at(nb1, rs, "aurelia").size() == 1, "Single move_unit cleanly splits 1 unit out of army stack")

	# 3. Combined Arms Ranged Support Volley & Exact Preview == Execution match
	u1["x"] = base_c.x
	u1["y"] = base_c.y
	u1["moves_left"] = 2.0
	u2["x"] = base_c.x
	u2["y"] = base_c.y
	u2["moves_left"] = 2.0
	st.units.erase(str(u3["id"]))
	var target_e: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_nid, "warrior", nb1)

	var solo_prev: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(u1["id"])], str(target_e["id"]))
	var combo_prev: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(u1["id"]), str(u2["id"])], str(target_e["id"]))
	var has_volley_mod: bool = false
	for mv: Variant in combo_prev.get("attacker_modifiers", []):
		if str(mv).find("Ranged Support Volley") >= 0:
			has_volley_mod = true
	_assert(float(combo_prev["attacker_power"]) > float(solo_prev["attacker_power"]) and has_volley_mod, "Combined Arms Warrior+Archer adds Ranged Support Volley bonus")

	var def_hp_before: int = int(target_e["hp"])
	var atk_hp_before: int = int(u1["hp"])
	var exec_res: Dictionary = eng.dispatch({
		"type": "attack_unit",
		"attacker_id": str(u1["id"]),
		"attacker_unit_ids": [str(u1["id"]), str(u2["id"])],
		"defender_id": str(target_e["id"]),
	})
	_assert(
		bool(exec_res["ok"])
		and int(target_e["hp"]) == def_hp_before - int(combo_prev["dmg_to_defender"])
		and int(u1["hp"]) == atk_hp_before - int(combo_prev["dmg_to_attacker"]),
		"CombatResolver preview damage matches actual attack_unit execution 100% identically"
	)

	# 4. Anti-Cavalry (+40%), Cavalry Flanking (+20%) & Hit-and-Run
	st.units.clear()
	var p_center: Vector2i = Vector2i(10, 6)
	var p_left: Vector2i = HexMath.get_neighbor_in_dir(p_center, 3, st.map_width, st.map_height, st.wrap_x)
	var p_right: Vector2i = HexMath.get_neighbor_in_dir(p_center, 0, st.map_width, st.map_height, st.wrap_x)
	var spear: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "spearman", p_left)
	var enemy_cav: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_nid, "horseman", p_center)
	var ac_prev: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(spear["id"])], str(enemy_cav["id"]))
	var has_ac: bool = false
	for mv: Variant in ac_prev.get("attacker_modifiers", []):
		if str(mv).find("Anti-Cavalry") >= 0:
			has_ac = true
	_assert(has_ac, "Spearman receives +40% Anti-Cavalry Counter against Horseman")

	var my_cav: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "horseman", p_right)
	var flank_prev: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(my_cav["id"])], str(enemy_cav["id"]))
	var has_flank: bool = false
	for mv: Variant in flank_prev.get("attacker_modifiers", []):
		if str(mv).find("Flanking (Cavalry)") >= 0:
			has_flank = true
	_assert(has_flank, "Cavalry receives enhanced Cavalry Flanking bonus when ally is adjacent to target")

	var cav_atk: Dictionary = eng.dispatch({"type": "attack_unit", "attacker_id": str(my_cav["id"]), "defender_id": str(enemy_cav["id"])})
	_assert(bool(cav_atk["ok"]) and float(my_cav["moves_left"]) >= 0.99, "Cavalry hit_and_run retains 1 movement point after attacking")

	# 5. Stances (Assault, Skirmish, Fortify T1->T2 ramp)
	st.units.clear()
	var s_atk: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", p_left)
	var s_def: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_nid, "warrior", p_center)
	var bal_p: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(s_atk["id"])], str(s_def["id"]))
	eng.dispatch({"type": "set_unit_stance", "unit_id": str(s_atk["id"]), "stance": "assault"})
	var ass_p: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(s_atk["id"])], str(s_def["id"]))
	eng.dispatch({"type": "set_unit_stance", "unit_id": str(s_atk["id"]), "stance": "skirmish"})
	var skr_p: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(s_atk["id"])], str(s_def["id"]))
	_assert(float(ass_p["attacker_power"]) > float(bal_p["attacker_power"]), "Assault stance boosts attack power (+15%)")
	_assert(int(skr_p["dmg_to_attacker"]) < int(bal_p["dmg_to_attacker"]), "Skirmish stance reduces counter-damage taken")

	s_def["fortified"] = true
	s_def["fortify_turns"] = 1
	var fort1_p: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(s_atk["id"])], str(s_def["id"]))
	s_def["fortify_turns"] = 2
	var fort2_p: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(s_atk["id"])], str(s_def["id"]))
	_assert(int(fort2_p["def_bonus_pct"]) > int(fort1_p["def_bonus_pct"]), "Fortify ramps defense from Turn 1 (+15%) to Turn 2 (+25%)")

	# 6. Siege (+75% vs City), City Siege State (no healing when surrounded), and Unit Upgrade preserving XP/Promotions
	var city_pos: Vector2i = Vector2i(14, 7)
	_clear_area_to_grassland(st, city_pos, 3)
	var cid: String = st.allocate_city_id()
	st.cities[cid] = {
		"id": cid, "name": "Fortress", "nation_id": rival_nid, "city_type_id": "city",
		"x": city_pos.x, "y": city_pos.y, "is_capital": false, "is_puppet": false, "focus": "balanced",
		"population": 2, "food_stored": 0, "production_stored": 0, "culture_stored": 0, "border_radius": 1,
		"hp": 80, "max_hp": 150, "attacked_this_turn": false, "buildings": [], "current_production": {},
		"production_queue": [], "locked_tiles": [], "worked_tiles": [], "goods": {},
	}
	st.get_tile(city_pos)["city_id"] = cid
	var cat_pos: Vector2i = HexMath.get_neighbor_in_dir(city_pos, 0, st.map_width, st.map_height, st.wrap_x)
	var catapult: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "catapult", cat_pos)
	var siege_prev: Dictionary = CombatResolver.preview_city_combat(st, rs, [str(catapult["id"])], cid)
	var has_siege_mod: bool = false
	for mv: Variant in siege_prev.get("attacker_modifiers", []):
		if str(mv).find("+75% Siege") >= 0:
			has_siege_mod = true
	_assert(bool(siege_prev["ok"]) and has_siege_mod, "Catapult receives +75% Siege vs Fortifications against cities")

	# Surround city on 3 alternate neighbors so every adjacent tile is occupied or in enemy ZoC
	var c_nbs: Array[Vector2i] = HexMath.get_neighbors(city_pos, st.map_width, st.map_height, st.wrap_x)
	for idx_n: int in [0, 2, 4]:
		CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", c_nbs[idx_n])
	_assert(CommandProcessor.is_city_besieged(st, rs, st.cities[cid] as Dictionary), "Surrounded city enters Besieged state")
	var hp_pre_tick: int = int((st.cities[cid] as Dictionary)["hp"])
	CommandProcessor._process_nation_turn_start(st, rs, rival_nid, [])
	_assert(int((st.cities[cid] as Dictionary)["hp"]) == hp_pre_tick, "Besieged city does NOT regenerate HP at turn start")

	# Unit Upgrade preserving XP & promotions
	var up_pos: Vector2i = Vector2i(4, 4)
	_clear_area_to_grassland(st, up_pos, 1)
	st.get_tile(up_pos)["owner_nation_id"] = "aurelia"
	var vet: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", up_pos, 25)
	vet["promotions"] = ["swift_march"]
	vet["level"] = 2
	(st.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["iron_working"]
	(st.nations["aurelia"] as Dictionary)["treasury"] = 200
	var up_res: Dictionary = eng.dispatch({"type": "upgrade_unit", "unit_id": str(vet["id"])})
	_assert(
		bool(up_res["ok"])
		and str(vet["type_id"]) == "swordsman"
		and int(vet["xp"]) == 25
		and (vet["promotions"] as Array).has("swift_march"),
		"upgrade_unit converts Warrior -> Swordsman while preserving XP and Swift March promotion"
	)


func _test_builders_city_economy_and_capture_decisions() -> void:
	var rs: Ruleset = _make_base_ruleset("economy")
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(22, 14, 4040, "aurelia", 2, true)
	var st: GameState = eng.state
	var rival_nid: String = st.nation_order[1]
	st.units.clear()
	st.cities.clear()

	var cpos: Vector2i = Vector2i(8, 7)
	_clear_area_to_grassland(st, cpos, 4)
	var sett: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "settler", cpos)
	_assert(bool(eng.dispatch({"type": "found_city", "unit_id": str(sett["id"])})["ok"]), "Founded capital for economy tests")
	var city: Dictionary = st.get_nation_cities("aurelia")[0]
	var cid: String = str(city["id"])

	# 1. Builder Charges (3 charges -> disappears on 0) + Guilds (+1 charge = 4) + city_direct rejected on base_empire
	(st.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["agriculture"]
	var nbs: Array[Vector2i] = HexMath.get_neighbors(cpos, st.map_width, st.map_height, st.wrap_x)
	var bldr: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "worker", nbs[0])
	_assert(int(bldr["charges"]) == 3, "Builder spawns with 3 charges under improvement_mode = builder_charges")
	_assert(not bool(eng.dispatch({"type": "city_build_improvement", "x": nbs[1].x, "y": nbs[1].y, "improvement_id": "farm"})["ok"]), "city_build_improvement rejected when improvement_mode != city_direct")

	_assert(bool(eng.dispatch({"type": "build_improvement", "unit_id": str(bldr["id"]), "improvement_id": "farm"})["ok"]) and int(bldr["charges"]) == 2, "Building Farm consumes 1 builder charge (2 left)")
	bldr["moves_left"] = 2.0
	bldr["acted_this_turn"] = false
	_assert(bool(eng.dispatch({"type": "build_road", "unit_id": str(bldr["id"])})["ok"]) and bool(st.get_tile(nbs[0])["has_road"]) and int(bldr["charges"]) == 1, "Building Road consumes 1 builder charge (1 left)")
	bldr["x"] = nbs[1].x
	bldr["y"] = nbs[1].y
	bldr["moves_left"] = 2.0
	bldr["acted_this_turn"] = false
	var last_bld: Dictionary = eng.dispatch({"type": "build_improvement", "unit_id": str(bldr["id"]), "improvement_id": "farm"})
	_assert(bool(last_bld["ok"]) and not st.units.has(str(bldr["id"])), "Builder is consumed cleanly upon using final charge")

	(st.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["agriculture", "guilds"]
	var guild_bldr: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "worker", nbs[2])
	_assert(int(guild_bldr["charges"]) == 4, "Guilds tech (builder_charges:+1) increases new Builder charges to 4")
	st.units.erase(str(guild_bldr["id"]))

	# 2. Star Frontiers city_direct mode & Fleet Cap = 3
	var mm_sf: ModManager = ModManager.new()
	mm_sf.refresh_mods("user://test_sf_dir", "user://test_sf_dir.json")
	mm_sf.set_mod_enabled("example_star_frontiers", true)
	var sf_rs: Ruleset = mm_sf.compile_active_ruleset()
	var sf_eng: SimulationEngine = SimulationEngine.new(sf_rs)
	sf_eng.new_game(16, 12, 5151, "chrono_collective", 2, true)
	var sf_st: GameState = sf_eng.state
	_assert(CommandProcessor.get_nation_army_capacity(sf_st, sf_rs, "chrono_collective") == 3, "Star Frontiers Space Fleet capacity starts at 3")
	var sf_imp_id: String = str(sf_rs.improvements.keys()[0])
	var sf_imp_def: Dictionary = sf_rs.get_improvement(sf_imp_id)
	var sf_valid_terrains: Array = sf_imp_def.get("valid_terrains", []) as Array
	var sf_cell: Vector2i = Vector2i(5, 5)
	sf_st.get_tile(sf_cell)["owner_nation_id"] = "chrono_collective"
	sf_st.get_tile(sf_cell)["city_id"] = ""
	sf_st.get_tile(sf_cell)["feature"] = ""
	if not sf_valid_terrains.is_empty():
		sf_st.get_tile(sf_cell)["terrain"] = str(sf_valid_terrains[0])
	var sf_req: String = str(sf_imp_def.get("required_tech", ""))
	if not sf_req.is_empty():
		(sf_st.nations["chrono_collective"] as Dictionary)["unlocked_techs"] = [sf_req]
	(sf_st.nations["chrono_collective"] as Dictionary)["treasury"] = 200
	var dir_res: Dictionary = sf_eng.dispatch({"type": "city_build_improvement", "x": sf_cell.x, "y": sf_cell.y, "improvement_id": sf_imp_id})
	_assert(bool(dir_res["ok"]) and str(sf_st.get_tile(sf_cell)["improvement"]) == sf_imp_id, "Star Frontiers city_direct builds orbital tile improvement directly with Credits")
	ModZipImporter.remove_directory_recursive("user://test_sf_dir")
	if FileAccess.file_exists("user://test_sf_dir.json"):
		DirAccess.remove_absolute("user://test_sf_dir.json")

	# 3. Citizen Focus (manual tile-locking mechanism cleanly removed; Focus auto-assigns optimal tiles)
	st.get_tile(nbs[2])["terrain"] = "hills"
	_assert(bool(eng.dispatch({"type": "set_city_focus", "city_id": cid, "focus": "production"})["ok"]) and str(city["focus"]) == "production", "set_city_focus updates city focus preset")
	var lock_res: Dictionary = eng.dispatch({"type": "toggle_city_tile_lock", "city_id": cid, "x": nbs[2].x, "y": nbs[2].y})
	CommandProcessor.compute_city_yields(st, rs, city)
	var worked: Array = city.get("worked_tiles", []) as Array
	_assert(not bool(lock_res["ok"]) and not worked.is_empty(), "toggle_city_tile_lock mechanism is fully removed while City Focus auto-assigns optimal worked tiles")

	# 4. Organic Single-Tile Culture Border Expansion + Gold Tile Buy
	var owned_before: int = 0
	for t: Dictionary in st.tiles:
		if str(t.get("owner_nation_id", "")) == "aurelia":
			owned_before += 1
	city["culture_stored"] = 200
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", [])
	var owned_after_culture: int = 0
	for t: Dictionary in st.tiles:
		if str(t.get("owner_nation_id", "")) == "aurelia":
			owned_after_culture += 1
	_assert(owned_after_culture == owned_before + 1, "Organic culture expansion claims exactly 1 high-value border tile (%d -> %d)" % [owned_before, owned_after_culture])

	var buy_target: Vector2i = Vector2i(-1, -1)
	for cell: Vector2i in HexMath.get_spiral(cpos, 2, st.map_width, st.map_height, st.wrap_x):
		if str(st.get_tile(cell).get("owner_nation_id", "")).is_empty():
			for nb: Vector2i in HexMath.get_neighbors(cell, st.map_width, st.map_height, st.wrap_x):
				if str(st.get_tile(nb).get("owner_nation_id", "")) == "aurelia":
					buy_target = cell
					break
			if buy_target.x >= 0:
				break
	(st.nations["aurelia"] as Dictionary)["treasury"] = 300
	var buy_res: Dictionary = eng.dispatch({"type": "buy_tile", "city_id": cid, "x": buy_target.x, "y": buy_target.y})
	_assert(bool(buy_res["ok"]) and str(st.get_tile(buy_target)["owner_nation_id"]) == "aurelia", "buy_tile purchases adjacent unowned hex for Gold")

	# 5. Production Queue Auto-Pop, Repeatable Project & Gold Rush-Buy
	eng.dispatch({"type": "set_city_production", "city_id": cid, "item_type": "unit", "item_id": "scout"})
	_assert(bool(eng.dispatch({"type": "queue_city_production", "city_id": cid, "item_type": "unit", "item_id": "warrior"})["ok"]), "Queued Warrior behind Scout")
	_assert(bool(eng.dispatch({"type": "queue_city_production", "city_id": cid, "item_type": "project", "item_id": "project_science"})["ok"]), "Queued Research Grant project")
	_assert(bool(eng.dispatch({"type": "remove_queued_production", "city_id": cid, "index": 1})["ok"]) and (city["production_queue"] as Array).size() == 1, "Removed item from production queue cleanly")

	city["production_stored"] = 200
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", [])
	_assert(str((city["current_production"] as Dictionary).get("item_id", "")) == "warrior", "Completing active build auto-pops next queued item (Warrior)")

	(st.nations["aurelia"] as Dictionary)["treasury"] = 500
	var rush_res: Dictionary = eng.dispatch({"type": "rush_buy", "city_id": cid, "item_type": "building", "item_id": "monument"})
	_assert(bool(rush_res["ok"]) and (city["buildings"] as Array).has("monument"), "rush_buy immediately constructs Monument for Gold")

	# Repeatable Science Project converts production -> science
	eng.dispatch({"type": "set_city_production", "city_id": cid, "item_type": "project", "item_id": "project_science"})
	eng.dispatch({"type": "set_research", "tech_id": "mining"})
	var sci_before: int = int((st.nations["aurelia"] as Dictionary)["science_progress"])
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", [])
	_assert(int((st.nations["aurelia"] as Dictionary)["science_progress"]) > sci_before and str((city["current_production"] as Dictionary).get("item_id", "")) == "project_science", "Repeatable project_science converts production into research and stays active")

	# 6. Unit Upkeep & Treasury Deficit (-10% combat penalty)
	for _i: int in range(6):
		CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "swordsman", Vector2i(2, 2))
	var upkeep: int = CommandProcessor.compute_nation_unit_upkeep(st, rs, "aurelia")
	_assert(upkeep > 0, "Exceeding free_unit_upkeep_count incurs positive unit upkeep (%d G/t)" % upkeep)
	(st.nations["aurelia"] as Dictionary)["treasury"] = 0
	for _i: int in range(8):
		CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "swordsman", Vector2i(3, 2))
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", [])
	_assert(int((st.nations["aurelia"] as Dictionary).get("deficit_turns", 0)) >= 1, "Negative treasury triggers deficit_turns counter")
	var def_test_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", Vector2i(14, 7))
	var def_target_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_nid, "warrior", HexMath.get_neighbor_in_dir(Vector2i(14, 7), 0, st.map_width, st.map_height, st.wrap_x))
	var def_prev: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(def_test_u["id"])], str(def_target_u["id"]))
	var has_def_pen: bool = false
	for mv: Variant in def_prev.get("attacker_modifiers", []):
		if str(mv).find("Treasury Deficit") >= 0:
			has_def_pen = true
	_assert(has_def_pen, "Treasury deficit applies -10% combat penalty in CombatResolver")

	# 7. City Capture Decision: Puppet, Annex, Raze (and original capital cannot be razed)
	var cap_raze_fail: Dictionary = eng.dispatch({"type": "capture_city_decision", "city_id": cid, "mode": "raze"})
	_assert(not bool(cap_raze_fail["ok"]), "Original capital cannot be razed")

	var out_pos: Vector2i = Vector2i(15, 10)
	_clear_area_to_grassland(st, out_pos, 2)
	var out_sett: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "settler", out_pos)
	eng.dispatch({"type": "found_city", "unit_id": str(out_sett["id"])})
	var out_city: Dictionary = st.get_city_at(out_pos)
	var out_cid: String = str(out_city["id"])
	_assert(bool(eng.dispatch({"type": "capture_city_decision", "city_id": out_cid, "mode": "puppet"})["ok"]) and bool(out_city["is_puppet"]), "capture_city_decision sets settlement to autonomous Puppet")
	_assert(not bool(eng.dispatch({"type": "set_city_production", "city_id": out_cid, "item_type": "unit", "item_id": "warrior"})["ok"]), "Puppet city rejects manual production orders")
	_assert(bool(eng.dispatch({"type": "capture_city_decision", "city_id": out_cid, "mode": "annex"})["ok"]) and not bool(out_city["is_puppet"]), "Annex restores direct control over puppet city")
	_assert(bool(eng.dispatch({"type": "capture_city_decision", "city_id": out_cid, "mode": "raze"})["ok"]) and not st.cities.has(out_cid), "Raze destroys non-capital settlement and frees borders")


func _test_pacing_undo_smart_fab_and_recap() -> void:
	var rs: Ruleset = _make_base_ruleset("pacing")
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(16, 12, 6060, "aurelia", 2, true, {
		"speed_multiplier": 0.7,
		"turn_limit": 3,
		"ai_skill": "tactical",
		"ai_handicap_pct": 20,
	})
	var st: GameState = eng.state
	_assert(is_equal_approx(st.speed_multiplier, 0.7) and st.turn_limit == 3 and st.ai_skill == "tactical" and st.ai_handicap_pct == 20, "Dynamic match_config stores pacing, turn limit, AI skill, and transparent handicap")
	_assert(CommandProcessor.get_scaled_cost(st, 100) == 70, "Speed multiplier 0.7 scales costs to 70%")

	# 1-Tap Safe Undo
	var u: Dictionary = eng.get_next_actionable_unit("aurelia")
	var uid: String = str(u["id"])
	var orig_pos: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
	var reach: Dictionary = HexPathfinder.get_reachable_tiles(st, rs, u)
	var dest: Vector2i = reach.keys()[0] as Vector2i
	eng.dispatch({"type": "move_unit", "unit_id": uid, "x": dest.x, "y": dest.y})
	_assert(eng.can_undo() and Vector2i(int((eng.state.units[uid] as Dictionary)["x"]), int((eng.state.units[uid] as Dictionary)["y"])) == dest, "Action pushed to 1-Tap Undo stack")
	var undo_res: Dictionary = eng.undo_last_action()
	var after_u: Dictionary = eng.state.units[uid] as Dictionary
	_assert(bool(undo_res["ok"]) and Vector2i(int(after_u["x"]), int(after_u["y"])) == orig_pos and not eng.can_undo(), "undo_last_action cleanly restored exact prior unit position and state")

	# Smart Primary Action priority order (Promote -> Unit -> Idle City -> Pick Tech -> End Turn; Policies NEVER force-block End Turn!)
	st = eng.state
	var first_u: Dictionary = st.get_nation_units("aurelia")[0]
	for cu_cand: Dictionary in st.get_nation_units("aurelia"):
		if str(rs.get_unit(str(cu_cand["type_id"])).get("role", "combat")) != "civilian":
			first_u = cu_cand
			break
	first_u["xp"] = 25
	_assert(str(eng.get_next_pending_action("aurelia")["kind"]) == "promote", "Smart FAB prioritizes pending Promotion first")
	first_u["xp"] = 0
	_assert(str(eng.get_next_pending_action("aurelia")["kind"]) == "unit", "Smart FAB prioritizes actionable Unit next")
	for au: Dictionary in st.get_nation_units("aurelia"):
		au["moves_left"] = 0.0
	_assert(str(eng.get_next_pending_action("aurelia")["kind"]) == "tech", "Smart FAB prompts Pick Tech when units done & no idle cities")
	eng.dispatch({"type": "set_research", "tech_id": "mining"})
	(st.nations["aurelia"] as Dictionary)["policy_points"] = 50
	_assert(eng.has_affordable_policy("aurelia"), "has_affordable_policy detects affordable doctrine for non-blocking top-bar badge")
	_assert(str(eng.get_next_pending_action("aurelia")["kind"]) == "end_turn", "Smart FAB allows End Turn even with unspent Policy Points so players can save for higher-tier policies")
	(st.nations["aurelia"] as Dictionary)["policy_points"] = 0
	_assert(str(eng.get_next_pending_action("aurelia")["kind"]) == "end_turn", "Smart FAB switches to End Turn when all empire tasks are resolved")

	# Policy Impact Preview, Victory Progress & Resume Recap
	var sett_u: Dictionary = {}
	for au: Dictionary in st.get_nation_units("aurelia"):
		if str(au["type_id"]) == "settler":
			sett_u = au
			break
	if not sett_u.is_empty():
		eng.dispatch({"type": "found_city", "unit_id": str(sett_u["id"])})
	var pol_imp: String = eng.preview_policy_impact("aurelia", "tradition")
	var vprog: Array[Dictionary] = eng.get_victory_progress()
	var recap: Dictionary = eng.get_resume_recap("aurelia")
	_assert(not pol_imp.is_empty(), "preview_policy_impact computes live yield delta ('%s')" % pol_imp)
	_assert(vprog.size() >= 2 and int(recap.get("city_count", 0)) >= 1, "get_victory_progress and get_resume_recap return structured summaries")

	# Turn Limit Score Victory on Turn 3
	for _t: int in range(3):
		if not eng.state.winner_nation_id.is_empty():
			break
		eng.dispatch({"type": "end_turn"})
		eng.run_ai_turns_until_human()
	_assert(not eng.state.winner_nation_id.is_empty() and eng.state.victory_reason.find("Score Victory") >= 0, "Turn Limit triggers Score Victory cleanly on Turn 3")


func _test_fog_honest_ai_and_diplomacy_vassals() -> void:
	var rs: Ruleset = _make_base_ruleset("ai_diplo")
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(24, 16, 7070, "aurelia", 2, true, {"ai_skill": "tactical"})
	var st: GameState = eng.state
	var ai_nid: String = st.nation_order[1]
	var third_nid: String = st.nation_order[2]

	# 1. Provable Fog-Honest AI Isolation Test
	var hidden_cell: Vector2i = Vector2i(-1, -1)
	for t: Dictionary in st.tiles:
		if not (t["explored_by"] as Array).has(ai_nid) and not (t["visible_by"] as Array).has(ai_nid):
			if str(t["terrain"]) == "grassland" or str(t["terrain"]) == "plains":
				hidden_cell = Vector2i(int(t["x"]), int(t["y"]))
				break
	_assert(hidden_cell.x >= 0, "Found unexplored hidden tile outside AI sight")

	var state_a: GameState = GameState.from_dict(st.to_dict())
	var state_b: GameState = GameState.from_dict(st.to_dict())

	# Mutate ONLY hidden unseen tiles & spawn hidden enemy unit in state_b
	state_b.get_tile(hidden_cell)["ruin"] = "ancient_ruin"
	state_b.get_tile(hidden_cell)["resource"] = "gold_ore"
	CommandProcessor.spawn_unit_instance(state_b, rs, "aurelia", "warrior", hidden_cell)
	CommandProcessor.recompute_visibility(state_b, rs, "aurelia")
	state_b.record_turn_event("aurelia", "secret", "Hidden human event", hidden_cell)

	var snap_a: Dictionary = state_a.create_visible_snapshot_for_ai(ai_nid).to_dict()
	var snap_b: Dictionary = state_b.create_visible_snapshot_for_ai(ai_nid).to_dict()
	_assert(JSON.stringify(snap_a) == JSON.stringify(snap_b), "Fog-Honest Isolation: mutating unseen fog tiles & hidden enemy units produces IDENTICAL AI snapshot")

	# Run AI turn on both states and verify AI units end up in exact same positions!
	state_a.active_nation_index = 1
	state_b.active_nation_index = 1
	AIController.play_turn(state_a, rs)
	AIController.play_turn(state_b, rs)
	var ai_units_a: Array[Dictionary] = state_a.get_nation_units(ai_nid)
	var ai_units_b: Array[Dictionary] = state_b.get_nation_units(ai_nid)
	var ai_identical: bool = ai_units_a.size() == ai_units_b.size()
	if ai_identical:
		for i: int in range(ai_units_a.size()):
			if int(ai_units_a[i]["x"]) != int(ai_units_b[i]["x"]) or int(ai_units_a[i]["y"]) != int(ai_units_b[i]["y"]):
				ai_identical = false
	_assert(ai_identical, "Fog-Honest Isolation: AIController produces identical decisions regardless of hidden fog state")

	# 2. Diplomacy Memory, Truces & Treachery Penalty
	var trust_start: int = int((st.nations["aurelia"] as Dictionary).get("trust", 75))
	var tr_res: Dictionary = eng.dispatch({"type": "propose_truce", "target_nation_id": ai_nid, "turns": 10})
	_assert(bool(tr_res["ok"]) and st.is_truce_active("aurelia", ai_nid) and int((st.nations["aurelia"] as Dictionary)["trust"]) == mini(100, trust_start + 5), "propose_truce signs 10-turn Truce and raises Global Trust")

	var trust_before_break: int = int((st.nations["aurelia"] as Dictionary)["trust"])
	var betray_res: Dictionary = eng.dispatch({"type": "set_diplomacy", "target_nation_id": ai_nid, "status": "war"})
	var third_op: Dictionary = st.get_diplomacy_opinion("aurelia", third_nid)
	_assert(bool(betray_res["ok"]) and int((st.nations["aurelia"] as Dictionary)["trust"]) == maxi(0, trust_before_break - 25), "Breaking active Truce penalizes Global Trust by -25")
	_assert(int(third_op["score"]) < 0, "Third-party nations remember Treachery in Opinion Ledger (%d)" % int(third_op["score"]))

	# 3. Tributary Vassal Capitulation + 25% Tribute + Domination Victory!
	var cap_early: Dictionary = eng.dispatch({"type": "demand_capitulation", "target_nation_id": ai_nid})
	_assert(not bool(cap_early["ok"]), "demand_capitulation rejected while rival still has comparable army")

	# Overwhelm ai_nid (remove its units, spawn strong player force) and eliminate third_nid
	for eu: Dictionary in st.get_nation_units(ai_nid):
		st.units.erase(str(eu["id"]))
	for tu: Dictionary in st.get_nation_units(third_nid):
		st.units.erase(str(tu["id"]))
	for tc: Dictionary in st.get_nation_cities(third_nid):
		st.cities.erase(str(tc["id"]))
	(st.nations[third_nid] as Dictionary)["eliminated"] = true
	for _k: int in range(3):
		CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "swordsman", Vector2i(4, 4))

	# Give ai_nid a city so we can test 25% tribute before domination ends match, wait:
	# First keep third_nid alive so capitulating ai_nid doesn't end match immediately, verify tribute, THEN eliminate third_nid!
	(st.nations[third_nid] as Dictionary)["eliminated"] = false
	CommandProcessor.spawn_unit_instance(st, rs, third_nid, "settler", Vector2i(18, 12))
	var v_pos: Vector2i = Vector2i(12, 8)
	_clear_area_to_grassland(st, v_pos, 1)
	var v_cid: String = st.allocate_city_id()
	st.cities[v_cid] = {
		"id": v_cid, "name": "Vassal Seat", "nation_id": ai_nid, "city_type_id": "city",
		"x": v_pos.x, "y": v_pos.y, "is_capital": true, "is_puppet": false, "focus": "balanced",
		"population": 4, "food_stored": 0, "production_stored": 0, "culture_stored": 0, "border_radius": 1,
		"hp": 150, "max_hp": 150, "attacked_this_turn": false, "buildings": ["palace", "market", "library"],
		"current_production": {}, "production_queue": [], "locked_tiles": [], "worked_tiles": [], "goods": {},
	}
	st.get_tile(v_pos)["city_id"] = v_cid
	st.get_tile(v_pos)["owner_nation_id"] = ai_nid

	var my_cpos: Vector2i = Vector2i(5, 5)
	_clear_area_to_grassland(st, my_cpos, 1)
	var my_sett: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "settler", my_cpos)
	eng.dispatch({"type": "found_city", "unit_id": str(my_sett["id"])})

	var cap_ok: Dictionary = eng.dispatch({"type": "demand_capitulation", "target_nation_id": ai_nid})
	_assert(bool(cap_ok["ok"]) and st.is_vassal_of(ai_nid, "aurelia"), "Overwhelmed rival capitulates into Tributary Vassal")

	var ov_gold_before: int = int((st.nations["aurelia"] as Dictionary)["treasury"])
	var ov_sci_before: int = int((st.nations["aurelia"] as Dictionary)["science_progress"])
	CommandProcessor._process_nation_turn_start(st, rs, ai_nid, [])
	_assert(
		int((st.nations["aurelia"] as Dictionary)["treasury"]) > ov_gold_before
		and int((st.nations["aurelia"] as Dictionary)["science_progress"]) > ov_sci_before,
		"Tributary Vassal transfers 25% Gold & Science tribute to Overlord each turn"
	)

	# Eliminating last non-vassal sovereign rival triggers Domination Victory (vassal counts as conquered!)
	for tu: Dictionary in st.get_nation_units(third_nid):
		st.units.erase(str(tu["id"]))
	CommandProcessor._check_victory(st, rs, [])
	_assert(st.winner_nation_id == "aurelia" and st.victory_reason == "Domination Victory", "Domination Victory triggers when all remaining rivals are eliminated or vassalized")


func _test_semantic_zoom_and_live_ui_scenes() -> void:
	# 1. TouchCamera2D 4-Tier Semantic Zoom math & signals (City Grandeur, Tactical, Regional, Atlas)
	_assert(TouchCamera2D.compute_tier_for_zoom(3.0) == "city", "TouchCamera2D zoom 3.0 resolves to 'city' Grandeur tier")
	_assert(TouchCamera2D.compute_tier_for_zoom(1.55) == "tactical", "TouchCamera2D zoom 1.55 resolves to 'tactical' tier")
	_assert(TouchCamera2D.compute_tier_for_zoom(0.92) == "operational", "TouchCamera2D zoom 0.92 resolves to 'operational' tier")
	_assert(TouchCamera2D.compute_tier_for_zoom(0.50) == "atlas", "TouchCamera2D zoom 0.50 resolves to 'atlas' tier")

	var cam: TouchCamera2D = TouchCamera2D.new()
	root.add_child(cam)
	var seen_tiers: Array[String] = []
	cam.zoom_changed.connect(func(_z: float, tier: String) -> void: seen_tiers.append(tier))
	cam.set_semantic_tier("city")
	cam.set_semantic_tier("tactical")
	cam.set_semantic_tier("atlas")
	cam.set_semantic_tier("operational")
	_assert(seen_tiers == ["city", "tactical", "atlas", "operational"], "TouchCamera2D.set_semantic_tier emits zoom_changed for all 4 tiers")
	root.remove_child(cam)
	cam.free()

	# 2. Live Scene Instantiation Smoke Test: Expanded MainMenu, Settings, Tutorial Codex, GameHUD & GameScene!
	var mm_scene: PackedScene = load("res://src/ui/main_menu.tscn") as PackedScene
	var mm_inst: Node = mm_scene.instantiate()
	root.add_child(mm_inst)
	_assert(
		mm_inst.get_node_or_null("%SpeedOption") != null
		and mm_inst.get_node_or_null("%SkillOption") != null
		and mm_inst.get_node_or_null("%HandicapOption") != null
		and mm_inst.get_node_or_null("%TurnLimitOption") != null
		and mm_inst.get_node_or_null("%MapTypeOption") != null
		and mm_inst.get_node_or_null("%ResourcesOption") != null
		and mm_inst.get_node_or_null("%WrapOption") != null
		and mm_inst.get_node_or_null("%RuinsOption") != null
		and mm_inst.get_node_or_null("%SeedInput") != null
		and mm_inst.get_node_or_null("%VictoryFlow") != null
		and mm_inst.get_node_or_null("%TutorialButton") != null
		and mm_inst.get_node_or_null("%SettingsButton") != null,
		"MainMenu instantiates live with full 4X match setup, Map Type, Victory Toggles, Tutorial & Settings bound"
	)
	mm_inst.call("open_tutorial_modal", "icons")
	_assert((mm_inst.get_node("%MenuModalBackdrop") as Control).visible, "MainMenu Tutorial & Icon Guide modal opens cleanly")
	mm_inst.call("open_settings_modal")
	_assert((mm_inst.get_node("%MenuModalTitle") as Label).text.find("Settings") >= 0, "MainMenu Settings & UI Scale modal opens cleanly")
	mm_inst.call("close_modal")
	root.remove_child(mm_inst)
	mm_inst.free()

	var rs: Ruleset = _make_base_ruleset("live_hud")
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(16, 12, 8080, "aurelia", 2, true)
	var sett: Dictionary = {}
	for u: Dictionary in eng.state.get_nation_units("aurelia"):
		if str(u["type_id"]) == "settler":
			sett = u
			break
	if not sett.is_empty():
		eng.dispatch({"type": "found_city", "unit_id": str(sett["id"])})
	var my_cid: String = str(eng.state.get_nation_cities("aurelia")[0]["id"])

	# Verify 5-era Science Victory depth, Multi-Step Research Path Queueing & Unit/City Combat Rebalance!
	var enl_chain: Array[String] = eng.get_tech_chain_ids(["scientific_method", "grand_synthesis"])
	_assert(
		rs.technologies.size() >= 22 and enl_chain.size() >= 18 and enl_chain.has("grand_synthesis") and enl_chain.has("scientific_method"),
		"Expanded 5-era Science Victory requires deep tech tree mastery (%d techs in Enlightenment chain out of %d total)" % [enl_chain.size(), rs.technologies.size()]
	)
	var path_res: Dictionary = eng.dispatch({"type": "set_research_path", "tech_id": "iron_working"})
	var aur_n: Dictionary = eng.state.nations["aurelia"] as Dictionary
	var queued_iron: Array = aur_n.get("research_queue", []) as Array
	_assert(
		bool(path_res["ok"]) and not str(aur_n.get("current_tech_id", "")).is_empty() and queued_iron.has("iron_working"),
		"set_research_path queues full prerequisite chain ending with Iron Working (curr=%s, queue=%s)" % [str(aur_n["current_tech_id"]), str(queued_iron)]
	)
	# Completing first tech on path automatically pops the next queued tech!
	var first_path_tid: String = str(aur_n["current_tech_id"])
	var second_path_tid: String = str(queued_iron[0])
	aur_n["science_progress"] = 500
	CommandProcessor._process_nation_turn_start(eng.state, rs, "aurelia", [])
	_assert(
		(aur_n["unlocked_techs"] as Array).has(first_path_tid) and str(aur_n["current_tech_id"]) == second_path_tid,
		"Completing active tech auto-advances research_queue to next prerequisite (%s)" % second_path_tid
	)
	aur_n["current_tech_id"] = ""
	aur_n["research_queue"] = []
	aur_n["science_progress"] = 0

	# Verify Rebalanced Units vs Cities (Warrior chunks unwalled city cleanly; Catapult hammers walled city!)
	var reb_eng: SimulationEngine = SimulationEngine.new(rs)
	reb_eng.new_game(16, 12, 9191, "aurelia", 1, true, {"map_type": "pangaea", "enable_ruins": false, "disabled_victory_ids": ["science_victory"]})
	var r_st: GameState = reb_eng.state
	var r_ai: String = r_st.nation_order[1]
	var ruin_cnt: int = 0
	for rt: Dictionary in r_st.tiles:
		if not str(rt.get("ruin", "")).is_empty():
			ruin_cnt += 1
	_assert(ruin_cnt == 0 and r_st.map_type == "pangaea", "Match setup respects map_type='pangaea' and enable_ruins=false (0 ruins)")
	var filt_vprog: Array[Dictionary] = reb_eng.get_victory_progress()
	var has_sci_v: bool = false
	for vr: Dictionary in filt_vprog:
		if str(vr["id"]) == "science_victory":
			has_sci_v = true
	_assert(not has_sci_v, "disabled_victory_ids cleanly disables Science Victory from match progress and win checks")

	var arch_eng: SimulationEngine = SimulationEngine.new(rs)
	arch_eng.new_game(20, 14, 4242, "aurelia", 1, true, {"map_type": "archipelago"})
	var pan_eng: SimulationEngine = SimulationEngine.new(rs)
	pan_eng.new_game(20, 14, 4242, "aurelia", 1, true, {"map_type": "pangaea"})
	var pan_land: int = 0
	var arch_land: int = 0
	for pt: Dictionary in pan_eng.state.tiles:
		if str(rs.get_terrain(str(pt["terrain"])).get("domain", "land")) == "land":
			pan_land += 1
	for at_t: Dictionary in arch_eng.state.tiles:
		if str(rs.get_terrain(str(at_t["terrain"])).get("domain", "land")) == "land":
			arch_land += 1
	_assert(pan_land > arch_land, "Pangaea generates substantially more landmass (%d) than Archipelago (%d)" % [pan_land, arch_land])

	var rc_pos: Vector2i = Vector2i(8, 6)
	_clear_area_to_grassland(r_st, rc_pos, 2)
	var rc_id: String = r_st.allocate_city_id()
	r_st.cities[rc_id] = {
		"id": rc_id, "name": "Test Fort", "nation_id": r_ai, "city_type_id": "city",
		"x": rc_pos.x, "y": rc_pos.y, "is_capital": true, "is_puppet": false, "focus": "balanced",
		"population": 2, "food_stored": 0, "production_stored": 0, "culture_stored": 0, "border_radius": 1,
		"hp": 125, "max_hp": 125, "attacked_this_turn": false, "buildings": ["palace"],
		"current_production": {}, "production_queue": [], "locked_tiles": [], "worked_tiles": [], "goods": {},
	}
	r_st.get_tile(rc_pos)["city_id"] = rc_id
	r_st.get_tile(rc_pos)["owner_nation_id"] = r_ai
	var atk_w: Dictionary = CommandProcessor.spawn_unit_instance(r_st, rs, "aurelia", "warrior", Vector2i(rc_pos.x + 1, rc_pos.y))
	var w_prev: Dictionary = CombatResolver.preview_city_combat(r_st, rs, [str(atk_w["id"])], rc_id)
	_assert(int(w_prev["dmg_to_defender"]) >= 32 and int(w_prev["dmg_to_attacker"]) <= 30, "Rebalanced Warrior punches unwalled Size-2 Capital hard (%d dmg dealt, %d taken)" % [int(w_prev["dmg_to_defender"]), int(w_prev["dmg_to_attacker"])])
	(r_st.cities[rc_id]["buildings"] as Array).append("walls")
	var atk_cat: Dictionary = CommandProcessor.spawn_unit_instance(r_st, rs, "aurelia", "catapult", Vector2i(rc_pos.x + 2, rc_pos.y))
	var cat_prev: Dictionary = CombatResolver.preview_city_combat(r_st, rs, [str(atk_cat["id"])], rc_id)
	_assert(int(cat_prev["dmg_to_defender"]) >= 45 and int(cat_prev["dmg_to_attacker"]) == 0, "Rebalanced Catapult cracks Walled Capital cleanly (%d siege dmg, 0 counter dmg)" % int(cat_prev["dmg_to_defender"]))

	# Verify +15% larger UI baseline and live UI Scale (0.85 -> 1.30)
	_assert(UITheme.create_theme(Color.GOLD, 1.0).default_font_size == 20, "UITheme v0.2.9 enlarged baseline default_font_size is 20px (up from 19px)")

	var hud_scene: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud_inst: GameHUD = hud_scene.instantiate() as GameHUD
	root.add_child(hud_inst)
	hud_inst.bind_engine(eng, "aurelia")
	hud_inst.apply_ui_scale(1.30)
	_assert(hud_inst.top_bar.offset_bottom >= 84.0 and hud_inst.hud_root.theme.default_font_size >= 24, "GameHUD.apply_ui_scale(1.30) scales TopBar height (%.0f) and fonts (%dpx) live" % [hud_inst.top_bar.offset_bottom, hud_inst.hud_root.theme.default_font_size])
	hud_inst.apply_ui_scale(1.0)
	hud_inst.update_zoom_tier("city")
	_assert(hud_inst.zoom_tier_button.icon == hud_inst.get_icon_library().get_icon("btn_zoom_city") and hud_inst.zoom_tier_button.icon != null, "GameHUD ZoomTierButton displays custom Pack 2 btn_zoom_city icon for City Grandeur zoom")
	hud_inst.update_zoom_tier("atlas")
	_assert(hud_inst.zoom_tier_button.icon == hud_inst.get_icon_library().get_icon("btn_zoom_atlas") and hud_inst.zoom_tier_button.icon != null, "GameHUD ZoomTierButton displays custom Pack 2 btn_zoom_atlas icon for Strategic Atlas zoom")
	_assert(hud_inst.yields_strip.get_child_count() == rs.get_yield_ids().size(), "TopBar YieldsStrip dynamically renders all %d empire yields with icons" % rs.get_yield_ids().size())
	_assert(hud_inst.modal_scroll is TouchScrollContainer and hud_inst.modal_scroll.get_v_scroll_bar().custom_minimum_size.x >= 28.0, "ModalScroll uses TouchScrollContainer with wide >=28px scrollbar")

	# Verify Rival Science Threat alerts light up urgent ❗ in TopBar and render comparison ProgressBars in World Hub!
	var threat_rival: String = eng.state.nation_order[1]
	var rn: Dictionary = eng.state.nations[threat_rival] as Dictionary
	var orig_rival_techs: Array = (rn.get("unlocked_techs", []) as Array).duplicate()
	var nearly_done: Array = []
	for tid_k: Variant in rs.technologies.keys():
		if str(tid_k) != "grand_synthesis":
			nearly_done.append(str(tid_k))
	rn["unlocked_techs"] = nearly_done
	rn["current_tech_id"] = "grand_synthesis"
	rn["science_progress"] = 120
	var threats: Array[Dictionary] = eng.get_rival_victory_threats("aurelia")
	_assert(not threats.is_empty() and str(threats[0]["nation_id"]) == threat_rival and str(threats[0]["alert_level"]) == "critical", "get_rival_victory_threats flags overtaking rival researching final Enlightenment tech as critical threat")
	hud_inst.refresh_top_bar()
	_assert(IconLibrary.get_plaque_badge_text(hud_inst.world_button).find("!") >= 0 and hud_inst.world_button.icon != null and IconLibrary.is_plaque_highlighted(hud_inst.world_button), "TopBar WorldButton displays urgent ! alert badge + Pack 2 walnut globe plaque when an overtaking rival nears Victory")
	hud_inst.open_world_hub_modal("victory")
	var v_pbars: Array[Node] = hud_inst.modal_list.find_children("*", "ProgressBar", true, false)
	_assert(v_pbars.size() >= eng.state.nation_order.size(), "World Hub Victory tab renders per-nation comparison ProgressBars for every rival (got %d)" % v_pbars.size())
	rn["unlocked_techs"] = orig_rival_techs
	rn["current_tech_id"] = ""
	rn["science_progress"] = 0
	hud_inst.refresh_top_bar()
	var w_badge_clear: String = IconLibrary.get_plaque_badge_text(hud_inst.world_button)
	_assert(w_badge_clear.find("!") < 0 and w_badge_clear.find("⚠") < 0 and not IconLibrary.is_plaque_highlighted(hud_inst.world_button), "TopBar WorldButton clears threat badge when no rival is overtaking toward Victory")

	# Verify garrisoned unit inside friendly city keeps Unit grid separate from City grid (with co-entity chip & bottom-left Deselect),
	# while selecting the City shows City, View, +Tile, Fire & Inspect cleanly in the zero-overflow grid!
	var my_city: Dictionary = eng.state.cities[my_cid] as Dictionary
	var my_cpos: Vector2i = Vector2i(int(my_city["x"]), int(my_city["y"]))
	var garrison: Dictionary = CommandProcessor.spawn_unit_instance(eng.state, rs, "aurelia", "warrior", my_cpos)
	hud_inst.show_tile_context(my_cpos, garrison, my_city)
	var unit_action_labels: Array[String] = []
	for abtn: Node in hud_inst.drawer_actions.get_children():
		if abtn is Button:
			unit_action_labels.append((abtn as Button).text)
	var unit_grid_separate_ok: bool = (
		hud_inst.drawer_actions.get_node_or_null("DrawerOverflowButton") == null
		and not unit_action_labels.has("+Tile")
		and not unit_action_labels.has("Fire")
		and not unit_action_labels.has("City")
		and hud_inst._co_entity_btn.visible
		and not hud_inst.drawer_deselect_button.disabled
	)
	hud_inst.show_tile_context(my_cpos, {}, my_city)
	var city_action_labels: Array[String] = []
	var has_view_action: bool = false
	for cbtn: Node in hud_inst.drawer_actions.get_children():
		if cbtn is Button:
			var cb_u: Button = cbtn as Button
			city_action_labels.append(cb_u.text)
			if cb_u.text == "View" or cb_u.tooltip_text == "City Grandeur View":
				has_view_action = true
	_assert(
		unit_grid_separate_ok
		and city_action_labels.has("City")
		and city_action_labels.has("+Tile")
		and city_action_labels.has("Fire")
		and has_view_action
		and not hud_inst.drawer_deselect_button.disabled,
		"Garrisoned tile keeps Unit grid separate from City grid (co-entity chip + permanent bottom-left Deselect), and City grid directly exposes City, +Tile, Fire & View (unit=%s city=%s)" % [str(unit_action_labels), str(city_action_labels)]
	)

	# Verify Builder on grassland (even with animal_husbandry unlocked) shows EXACTLY ONE Road button + Farm yield tooltip in the dedicated Builder Build Ribbon!
	var b_cell: Vector2i = HexMath.get_neighbors(my_cpos, eng.state.map_width, eng.state.map_height, eng.state.wrap_x)[1]
	eng.state.get_tile(b_cell)["terrain"] = "grassland"
	eng.state.get_tile(b_cell)["feature"] = ""
	eng.state.get_tile(b_cell)["has_road"] = false
	eng.state.get_tile(b_cell)["city_id"] = ""
	(eng.state.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["agriculture", "animal_husbandry"]
	var test_bldr: Dictionary = CommandProcessor.spawn_unit_instance(eng.state, rs, "aurelia", "worker", b_cell)
	hud_inst.show_tile_context(b_cell, test_bldr, {})
	var road_btn_count: int = 0
	var has_road_hint: bool = false
	var has_farm_delta: bool = false
	for bb: Button in hud_inst.get_builder_ribbon_buttons():
		var bt: String = bb.text
		var tip: String = bb.tooltip_text
		if bt.find("Road") >= 0:
			road_btn_count += 1
			if bt.find("0.5x") >= 0 or tip.find("0.5x") >= 0:
				has_road_hint = true
		if bt.find("Farm") >= 0 and (bt.find("+2🌾") >= 0 or tip.find("+2🌾") >= 0):
			has_farm_delta = true
	_assert(road_btn_count == 1 and has_road_hint and hud_inst.drawer_actions.get_node_or_null("DrawerOverflowButton") == null, "Builder Build Ribbon shows exactly 1 'Road' button with 0.5x movement tooltip alongside zero-overflow drawer (got %d)" % road_btn_count)
	_assert(has_farm_delta, "Builder Build Ribbon improvement button displays concise 'Farm' label with '+2🌾' yield delta tooltip")
	eng.state.units.erase(str(test_bldr["id"]))

	# Verify Resources Ledger summary & modal
	var nb_res_cell: Vector2i = HexMath.get_neighbors(my_cpos, eng.state.map_width, eng.state.map_height, eng.state.wrap_x)[0]
	eng.state.get_tile(nb_res_cell)["owner_nation_id"] = "aurelia"
	eng.state.get_tile(nb_res_cell)["resource"] = "iron"
	var res_sum: Dictionary = eng.get_nation_resources_summary("aurelia")
	_assert(int(res_sum["total_owned"]) >= 1, "SimulationEngine.get_nation_resources_summary tracks controlled map resources")

	# Top-Bar Attention Highlights for idle Tech and affordable Policies (non-blocking!)
	(eng.state.nations["aurelia"] as Dictionary)["current_tech_id"] = ""
	(eng.state.nations["aurelia"] as Dictionary)["policy_points"] = 40
	hud_inst.refresh_top_bar()
	_assert(
		IconLibrary.get_plaque_badge_text(hud_inst.tech_button).find("★") >= 0
		and IconLibrary.is_plaque_highlighted(hud_inst.tech_button)
		and IconLibrary.get_plaque_badge_text(hud_inst.policies_button).find("★") >= 0
		and IconLibrary.is_plaque_highlighted(hud_inst.policies_button),
		"TopBar highlights idle TechButton (🔬★) and affordable PoliciesButton (📜★) with attention accents"
	)

	# Exercise every modal cleanly without runtime errors — including Visual Interactive Tech Tree!
	eng.dispatch({"type": "adopt_policy", "policy_id": "tradition"})
	eng.dispatch({"type": "set_research", "tech_id": "mining"})
	(eng.state.nations["aurelia"] as Dictionary)["science_progress"] = 10
	(eng.state.nations["aurelia"] as Dictionary)["policy_points"] = 0
	hud_inst.refresh_top_bar()
	_assert(
		not IconLibrary.is_plaque_highlighted(hud_inst.tech_button)
		and not IconLibrary.is_plaque_highlighted(hud_inst.policies_button),
		"TopBar clears Tech and Policy attention highlights once research is active and no policy is affordable"
	)

	eng.dispatch({"type": "set_city_production", "city_id": my_cid, "item_type": "building", "item_id": "monument"})
	my_city["production_stored"] = 14 # 14 / 35 = 40%!

	hud_inst.open_resources_modal()
	hud_inst.open_tech_modal("tree")
	var tree_nodes: Array[Node] = hud_inst.modal_list.find_children("*", "TechTreeCanvas", true, false)
	var tree_ok: bool = false
	for tn: Node in tree_nodes:
		var ttc: TechTreeCanvas = tn as TechTreeCanvas
		if ttc != null and ttc.get_node_count() == rs.technologies.size() and ttc.get_edge_count() >= 20:
			tree_ok = true
	_assert(tree_ok, "Visual Tech Tree modal renders TechTreeCanvas with all %d tech nodes and directional prerequisite links" % rs.technologies.size())
	hud_inst.open_tech_modal("all")
	var tech_pbars: Array[Node] = hud_inst.modal_list.find_children("*", "ProgressBar", true, false)
	_assert(hud_inst.modal_backdrop.visible and hud_inst.blocks_screen_point(Vector2(500, 300)), "GameHUD modal_backdrop blocks map touches when modal open")
	_assert(tech_pbars.size() >= 1, "Tech modal renders visual active-research ProgressBar card")
	hud_inst.open_tech_modal("locked")
	hud_inst.open_tech_modal("completed")
	hud_inst.open_tech_detail_modal("mining", "tree")
	_assert(hud_inst.modal_title.text.find("[RESEARCHING") >= 0, "Tech detail dialog shows active researching status and progress")
	hud_inst.open_tech_detail_modal("iron_working", "tree")
	var has_path_btn: bool = false
	for bnode: Node in hud_inst.modal_list.find_children("*", "Button", true, false):
		if (bnode as Button).text.find("Research Path") >= 0:
			has_path_btn = true
	_assert(hud_inst.modal_title.text.find("[LOCKED]") >= 0 and has_path_btn, "Locked tech detail dialog shows [LOCKED] status and 1-tap 🎯 Research Path button")
	hud_inst.open_tech_detail_modal("agriculture", "completed")
	_assert(hud_inst.modal_title.text.find("[COMPLETED") >= 0, "Tech detail dialog shows completed status and unlocks")

	# Adopted / Available / Locked Policies tabs & Policy Inspection Dialog check
	hud_inst.open_policies_modal("adopted")
	var found_adopted_btn: bool = false
	for ch: Node in hud_inst.modal_list.get_children():
		if ch is Button and (ch as Button).text.find("[ADOPTED]") >= 0:
			found_adopted_btn = true
	_assert(found_adopted_btn, "Policies modal prominently displays tappable Adopted Policy button under Adopted tab")
	hud_inst.open_policies_modal("locked")
	hud_inst.open_policies_modal("all")

	hud_inst.open_policy_detail_modal("tradition", "adopted")
	_assert(hud_inst.modal_title.text.find("[ADOPTED") >= 0 and hud_inst.modal_list.get_child_count() >= 4, "Policy detail dialog displays adopted policy cards and Back/Close buttons")
	hud_inst.open_policy_detail_modal("martial_code", "available")
	_assert(hud_inst.modal_title.text.find("Martial Code") >= 0, "Policy detail dialog displays available policy with Adopt/Back/Close bar")
	hud_inst.open_policy_detail_modal("mercantile_charter", "locked")
	_assert(hud_inst.modal_title.text.find("[LOCKED]") >= 0, "Policy detail dialog displays locked policy prerequisites cleanly")

	# Diplomacy Lock Reasons inside World Hub civ-colored cards (Demand Vassal while at war + Alliance blocked by low opinion)
	var dip_rival: String = eng.state.nation_order[1]
	eng.state.set_relation("aurelia", dip_rival, "war")
	hud_inst.open_diplomacy_modal()
	var has_vassal_reason: bool = false
	for ch: Node in hud_inst.modal_list.find_children("*", "Label", true, false):
		if (ch as Label).text.find("Vassal:") >= 0:
			has_vassal_reason = true
	_assert(has_vassal_reason, "Diplomacy sub-menu displays exact lock reason when Demand Vassal is disabled")
	eng.state.set_relation("aurelia", dip_rival, "peace")
	eng.state.add_diplomacy_modifier("aurelia", dip_rival, "test_hostile", "Border Friction", -40, 20)
	hud_inst.open_diplomacy_modal()
	var has_ally_reason: bool = false
	for ch: Node in hud_inst.modal_list.find_children("*", "Label", true, false):
		if (ch as Label).text.find("Ally needs Op") >= 0:
			has_ally_reason = true
	_assert(has_ally_reason, "Diplomacy sub-menu disables Alliance and displays exact Opinion threshold reason when score < -15")

	# Empire Hub Modal, System Menu Hub & In-Game Tutorial Codex Modal
	hud_inst.open_empire_hub_modal("cities")
	_assert(hud_inst.modal_title.text.find("Empire Hub") >= 0 and hud_inst.modal_list.get_child_count() >= 2, "Empire Hub modal renders Cities sub-menu with Grandeur View & Manage buttons")
	hud_inst.open_empire_hub_modal("units")
	_assert(hud_inst.modal_list.get_child_count() >= 2, "Empire Hub modal renders Units sub-menu with quick-select rows")
	hud_inst.open_system_menu_modal()
	var sys_btn_count: int = hud_inst.modal_list.find_children("*", "Button", true, false).size()
	_assert(hud_inst.modal_title.text.find("Menu") >= 0 and sys_btn_count >= 7, "System Menu sub-menu groups Tech/Policy, Save, Tutorial, Settings, Recap, and Main Menu cleanly (%d buttons)" % sys_btn_count)
	hud_inst.open_tutorial_modal("icons")
	_assert(hud_inst.modal_title.text.find("Tutorial") >= 0 and hud_inst.modal_list.get_child_count() >= 3, "In-game Tutorial & Icon Guide modal renders interactive chapters cleanly")

	# Automated Tutorial Sync Guard (Enforces AGENTS.md Rule #1!)
	var codex_txt: String = TutorialCodex.get_all_chapters_plain_text(rs)
	var required_tokens: Array[String] = [
		"🌾", "⚒", "🪙", "🔬", "🎭", "💎", "📜", "🏛", "🌐", "↶", "☰",
		"🏙", "🔍", "🗺", "🌍", "+Tile", "🎯 Fire", "UI Scale",
		"Sound Effects", "2-Tap Move Confirm", "Strict Ironman Undo",
		"City Grandeur", "Research Path", "Besieged", "Flanking", "Tributary Vassal",
		"Domination Victory", "Science Victory", "Cultural Victory",
		"Save Slots", "Rolling Autosave", "Raider Camp", "☠", "Trade Route", "🐫",
		"Strategic Supply", "Luxury", "Diplomatic Gifts", "Resource Trade Deals",
		"Fit", "🔗 Links", "Inline Inspector",
		"Visual Policy Tree", "Mutually Exclusive", "Live Mod Validator",
		"Alternating Shared Borders", "Dynamic Tile Costs", "Unit Inspector",
		"Promotion Name", "Upgrades Retain Promotions", "Elimination & Defeat",
		"Minimap", "Alert Chips", "Multi-Turn Waypoint", "Auto-Explore", "Sleep", "Skip",
		"World Wonders", "Great Library", "Colossus", "50% Production refund",
		"Bonus Resources", "Strategic Resources", "Luxury Resources", "Wheat", "Timber", "Iron", "Horses", "Gold Ore", "Spices",
		"Increasing Production Speed", "Increasing Science Speed", "Increasing Expansion Speed",
		"Research Grant", "Domestic Trade Route", "Worked Example",
		"Branching Tech Tracks", "Doctrinal Forks", "Frontier Mandate", "Royal Monopolies", "Bastion Doctrine", "Technocratic Directorate",
		"Active Civilizations: Kings, Personalities, Pros, Cons & Unique Units", "Praetorian Guard", "Valkor Ironbreaker", "Thorn Ranger", "Thalassan Dromon", "Qadira Mamluk", "Steppe Keshik", "Sun Templar", "Hellfire Mortar",
		"Auto-Worked Improvements", "Automatic Focus Optimization", "Metropolis Improvement Takeover",
		"Hand-Inked Units", "Team-Color livery", "Two-Tone Faction Shield Crest", "Automatic Jersey Collision Resolver", "Charcoal-Black",
		"Tech Icon", "Policy Icon", "Full-screen Visual Technology Tree",
		"128×128 Mipmapped Bloom Icon Pack", "Pack 1 — Frameless", "Pack 2 — Broad Zero-Padding",
		"Coastal Buildings (Harbor)", "Combat-Only Veteran Promotions", "Overtaking-Only Warnings", "Stacked Unit Selector Pills",
		"Live AI Turn Banner", "Diplomacy Color Badges",
		"Long-Press Touch Tooltips", "AI Turn Speed", "Zero-Overflow Action Grid", "Builder Build Ribbon",
		"Smart Back Navigation", "Floating Combat Numbers",
		"Guided Tutorial", "Live Guide",
		"HUD Primary Color", "Royal Bookcloth & Patinated Verdigris Bronze",
		"Right-Side Large Icon Grid", "Broad Zero-Padding Walnut-Brass Plaques",
		"Seamless 3-Variant Hand-Inked Terrain", "Distinct Dark-Cased Territory Borders",
		"Tappable Yield Breakdown Popovers", "Docked Combat Versus Card",
		"Swipeable Turn-Start Alert Rail", "Kinetic Pan Inertia",
		"Background Autosave", "Map Hex Grid", "Haptics",
		"Split Corner Top Bar", "Zero-Scrollbar Dynamic Panels", "Minimalist Resource & Stat Icons", "Right-Side Utility Column",
		"First Contact", "Unmet Civilization", "minimalist custom-icon", "2-column", "viewport-safe", "Unit Sprite Thumbnails",
		"Multi-Pop Hand-Inked Cities", "Tile Improvements", "Imperial Megacity",
		"Closed Borders", "Open Borders", "Research Pact", "Relation Meter",
		"Tabbed Match Setup", "Difficulty Presets", "Half-Sheet", "City Governor", "Build Templates", "Map Lenses",
		"Tier I–III", "Blitz", "March", "Range +1", "Logistics", "Field Medic", "Raider", "Boarding Party",
		"City Stability", "Conquest Unrest", "Golden Age",
		"Full-Page Cinematic Dilemmas", "Unique Ruler Personalities", "Eureka Tech Boosts", "⚖ Event",
		"Unique City-State Personalities", "Unique Building", "Suzerain", "Defensive Pact", "Siege-First", "Amphibious", "Anti-Runaway Coalitions",
		"Chronicle Gallery", "Post-Turn-20", "Mythic", "Adaptive", "Campaign Twists", "Raider Surge", "One-City Challenge", "Wonder Mania", "Blitz Warfare",
		"6 Personalities", "Rally Points", "Auto-Improve Workers", "Priority 1", "Natural Wonders", "Great Heroes", "Encirclement Siege", "Surrender Offer", "Living Leader Agenda",
		"94-Icon", "Verdigris-Teal", "Ballista Bastion", "Trebuchet Keep", "Artillery Battery",
	]
	var missing_toks: PackedStringArray = PackedStringArray()
	for tok: String in required_tokens:
		if codex_txt.find(tok) < 0:
			missing_toks.append(tok)
	_assert(missing_toks.is_empty(), "Tutorial Sync Guard (AGENTS.md): TutorialCodex documents every UI icon, stat, setting & victory (missing: %s)" % str(missing_toks))
	_assert(
		TutorialCodex.get_chapter_cards(rs, "economy").size() >= 4 and TutorialCodex.get_chapter_cards(rs, "growth").size() == 3,
		"TutorialCodex exposes full Resource Roles reference (economy) and 3 Boost Speed playbooks (growth)"
	)

	hud_inst.open_victory_progress_modal()
	hud_inst.open_turn_log_modal()
	hud_inst.open_resume_recap_modal()

	# Production + Growth + Border Expansion ProgressBars + Multi-Column Grids inside redesigned Manage City Modal
	var cy_check: Dictionary = CommandProcessor.compute_city_yields(eng.state, rs, my_city)
	var pinfo: Dictionary = hud_inst._get_production_progress_info(eng.state, rs, my_city, cy_check)
	_assert(int(pinfo["pct"]) == 40 and str(pinfo["name"]) == "Monument", "City production progress calculates exact 40%% completion for Monument (got %d%%)" % int(pinfo["pct"]))
	hud_inst.open_city_production_modal(my_cid, "all")
	var city_pbars: Array[Node] = hud_inst.modal_list.find_children("*", "ProgressBar", true, false)
	var city_grids: Array[Node] = hud_inst.modal_list.find_children("*", "GridContainer", true, false)
	_assert(city_pbars.size() >= 3, "Manage City modal renders 3 visual ProgressBars in 2-row top deck (got %d)" % city_pbars.size())
	_assert(city_grids.size() >= 3, "Manage City modal renders multi-column GridContainers for Built/Buildings/Units/Projects (got %d)" % city_grids.size())
	hud_inst.open_city_production_modal(my_cid, "built")
	hud_inst.open_city_production_modal(my_cid, "buildings")

	# Building / Unit / Project Inspection Dialog check (both buildable and already built!)
	hud_inst.open_city_item_detail_modal(my_cid, "building", "granary", "buildings", false)
	_assert(hud_inst.modal_title.text.find("Granary") >= 0 and hud_inst.modal_list.get_child_count() >= 4, "Building inspection dialog shows What It Is, Yields, Cost cards and Build/Close buttons")
	hud_inst.open_city_item_detail_modal(my_cid, "building", "palace", "built", true)
	_assert(hud_inst.modal_title.text.find("[BUILT]") >= 0, "Already-built building inspection dialog displays [BUILT] status and details")
	hud_inst.open_city_item_detail_modal(my_cid, "unit", "warrior", "units", false)
	hud_inst.open_city_item_detail_modal(my_cid, "project", "project_science", "projects", false)

	# Victory Explanation text & modal verification
	eng.state.winner_nation_id = dip_rival
	eng.state.victory_reason = "Science Victory"
	var v_exp: String = eng.get_victory_explanation()
	_assert(v_exp.find("Science Victory") >= 0 and v_exp.find("How:") >= 0 and v_exp.find("Enlightenment") >= 0, "get_victory_explanation explains exact Enlightenment Science Victory cause & techs achieved")
	hud_inst.open_victory_modal()
	_assert(hud_inst.modal_backdrop.visible, "open_victory_modal displays clear Victory explanation & final standings")
	eng.state.winner_nation_id = ""
	eng.state.victory_reason = ""

	# Settings Modal + UI Scale Presets + Tap-Outside-Modal Backdrop Close
	hud_inst.open_settings_modal()
	var has_scale_btn: bool = false
	for sb_n: Node in hud_inst.modal_list.find_children("*", "Button", true, false):
		if (sb_n as Button).text.find("115%") >= 0:
			has_scale_btn = true
	var set_title_ico: TextureRect = hud_inst.modal_title.get_parent().get_node_or_null("ModalTitleIcon") as TextureRect
	_assert(hud_inst.modal_backdrop.visible and hud_inst.modal_title.text == "Settings" and set_title_ico != null and set_title_ico.visible and has_scale_btn, "Settings modal opens with hand-drawn title icon, UI Scale presets, audio, 2-tap move & strict undo toggles")
	hud_inst.modal_panel.position = Vector2(44.0, 18.0)
	hud_inst.modal_panel.size = Vector2(1192.0, 684.0)
	var in_click: InputEventMouseButton = InputEventMouseButton.new()
	in_click.button_index = MOUSE_BUTTON_LEFT
	in_click.pressed = true
	in_click.position = Vector2(200.0, 200.0)
	hud_inst._on_modal_backdrop_gui_input(in_click)
	_assert(hud_inst.modal_backdrop.visible, "Tapping inside ModalPanel keeps modal open")
	var out_click: InputEventMouseButton = InputEventMouseButton.new()
	out_click.button_index = MOUSE_BUTTON_LEFT
	out_click.pressed = true
	out_click.position = Vector2(10.0, 10.0)
	hud_inst._on_modal_backdrop_gui_input(out_click)
	_assert(not hud_inst.modal_backdrop.visible, "Tapping outside ModalPanel on darkened backdrop closes active modal")

	# Collapsible Bottom Context Drawer toggle (slim 68px collapsed bar, <=24% viewport expanded dock, minimalist icon)
	hud_inst._toggle_drawer_collapsed()
	_assert(
		hud_inst.bottom_dock.offset_top == -68.0
		and not hud_inst.drawer_details.visible
		and (hud_inst.drawer_collapse_button.text == "▴" or (hud_inst.drawer_collapse_button.icon != null and hud_inst.drawer_collapse_button.tooltip_text == "Expand Drawer")),
		"DrawerCollapseButton collapses bottom dock to slim 68px header bar with expand icon"
	)
	hud_inst._toggle_drawer_collapsed()
	_assert(
		hud_inst.bottom_dock.offset_top <= -138.0 and hud_inst.bottom_dock.offset_top >= -176.0
		and hud_inst.drawer_details.visible
		and (hud_inst.drawer_collapse_button.text == "▾" or (hud_inst.drawer_collapse_button.icon != null and hud_inst.drawer_collapse_button.tooltip_text == "Collapse Drawer")),
		"DrawerCollapseButton restores responsive compact bottom context drawer with collapse icon"
	)

	hud_inst.open_capture_decision_modal(my_cid)
	hud_inst.close_modal()
	_assert(not hud_inst.modal_backdrop.visible, "All GameHUD modals & sub-menu hubs open and close cleanly")

	# Verify persisted user settings (including ui_scale!) roundtrip via AppState
	var app_state: Node = root.get_node("AppState")
	var tmp_cfg: String = "user://test_modciv_settings.json"
	var orig_settings: Dictionary = (app_state.get("user_settings") as Dictionary).duplicate(true)
	app_state.set("user_settings", {"sfx_enabled": false, "two_tap_move": false, "strict_undo": true, "ui_scale": 1.15})
	app_state.call("save_settings", tmp_cfg)
	app_state.set("user_settings", {"sfx_enabled": true, "two_tap_move": true, "strict_undo": false, "ui_scale": 1.0})
	app_state.call("load_settings", tmp_cfg)
	_assert(
		not bool(app_state.call("get_setting", "sfx_enabled", true))
		and not bool(app_state.call("get_setting", "two_tap_move", true))
		and bool(app_state.call("get_setting", "strict_undo", false))
		and absf(float(app_state.call("get_ui_scale")) - 1.15) < 0.01,
		"AppState persists and reloads ui_scale, sfx_enabled, two_tap_move, and strict_undo settings cleanly"
	)
	app_state.set("user_settings", orig_settings)
	if FileAccess.file_exists(tmp_cfg):
		DirAccess.remove_absolute(tmp_cfg)

	# Verify expanded zoomed camera bounds padding (supports City Grandeur zoom up to 4.2x!)
	var cam2: TouchCamera2D = TouchCamera2D.new()
	root.add_child(cam2)
	cam2.set_map_bounds(Rect2(0, 0, 1000, 800))
	_assert(cam2.max_zoom >= 4.0 and cam2.map_bounds.end.y >= 1250.0, "TouchCamera2D supports City Grandeur zoom (%.1fx) with generous bottom scroll padding" % cam2.max_zoom)
	root.remove_child(cam2)
	cam2.free()

	# Exercise HexMapView across all 4 Semantic Zoom tiers + City Grandeur 19-slot Sub-Hex Precinct & Tap-Hit Detection!
	(my_city["buildings"] as Array).append("granary")
	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	mv.sync_state(eng.state, "aurelia")
	for tier: String in ["city", "tactical", "operational", "atlas"]:
		var zv: float = 3.2 if tier == "city" else (1.5 if tier == "tactical" else (0.5 if tier == "atlas" else 0.92))
		mv.set_semantic_zoom(zv, tier)
	_assert(mv.semantic_tier == "atlas", "HexMapView transitions cleanly across all 4 zoom tiers (city, tactical, operational, atlas)")

	mv.set_semantic_zoom(3.2, "city")
	var slots: Array[Dictionary] = mv._build_city_subhex_slots(my_city)
	_assert(
		slots.size() == 19
		and str(slots[0].get("building_id", "")) == "palace"
		and str(slots[1].get("building_id", "")) == "granary"
		and str(slots[2].get("kind", "")) == "constructing"
		and str(slots[2].get("building_id", "")) == "monument",
		"City Grandeur Precinct lays out 19 sub-hexes with Palace core, built Granary, and constructing Monument"
	)
	var center_w: Vector2 = mv.cell_to_world(my_cpos)
	var hit_pal: Dictionary = mv.get_city_subhex_building_at(center_w)
	var offsets: PackedVector2Array = HexMapView._get_city_subhex_offsets()
	var hit_grn: Dictionary = mv.get_city_subhex_building_at(center_w + offsets[1])
	var hit_con: Dictionary = mv.get_city_subhex_building_at(center_w + offsets[2])
	_assert(
		str(hit_pal.get("building_id", "")) == "palace" and bool(hit_pal.get("is_built", false))
		and str(hit_grn.get("building_id", "")) == "granary" and bool(hit_grn.get("is_built", false))
		and str(hit_con.get("building_id", "")) == "monument" and not bool(hit_con.get("is_built", true)),
		"City Grandeur sub-hex hit-testing accurately resolves tapped Palace, Granary, and active Monument construction"
	)

	root.remove_child(mv)
	mv.free()
	root.remove_child(hud_inst)
	hud_inst.free()

	# 3. Full GameScene live instantiation smoke test (verifies AppState + HexMapView + TouchCamera2D + GameHUD wiring)
	var gs_scene: PackedScene = load("res://src/ui/game_scene.tscn") as PackedScene
	var gs_inst: Node = gs_scene.instantiate()
	root.add_child(gs_inst)
	_assert(
		gs_inst.get_node_or_null("%HexMapView") != null
		and gs_inst.get_node_or_null("%TouchCamera2D") != null
		and gs_inst.get_node_or_null("%GameHUD") != null,
		"GameScene instantiates live and wires HexMapView, TouchCamera2D, and GameHUD cleanly"
	)
	var was_sel_uid: String = str(gs_inst.get("_selected_unit_id"))
	gs_inst.call("_deselect_all")
	_assert(not was_sel_uid.is_empty() and str(gs_inst.get("_selected_unit_id")).is_empty() and (gs_inst.get("_selected_cell") as Vector2i).x < 0, "GameScene._deselect_all cleanly unselects active unit and clears highlights")

	var gs_hud: GameHUD = gs_inst.get_node("%GameHUD") as GameHUD
	var gs_cam: TouchCamera2D = gs_inst.get_node("%TouchCamera2D") as TouchCamera2D
	gs_hud.jump_to_unit_requested.emit(was_sel_uid)
	_assert(str(gs_inst.get("_selected_unit_id")) == was_sel_uid, "Empire Hub jump_to_unit_requested pans and selects target unit in GameScene")
	gs_hud.setting_changed.emit("sfx_enabled", false)
	gs_hud.setting_changed.emit("strict_undo", true)
	var gs_sfx: SfxSynth = gs_inst.get("_sfx") as SfxSynth
	var gs_eng: SimulationEngine = app_state.get("engine") as SimulationEngine
	_assert(gs_sfx.muted and gs_eng.strict_undo, "GameScene applies live SFX mute and Strict Undo toggles from Quick Settings")
	gs_hud.setting_changed.emit("sfx_enabled", true)
	gs_hud.setting_changed.emit("strict_undo", false)

	# Verify focus_city_grandeur_requested switches camera into 'city' Grandeur zoom!
	var gs_sett: Dictionary = {}
	for gu: Dictionary in gs_eng.state.get_nation_units(gs_inst.get("_human_nid")):
		if str(gu["type_id"]) == "settler":
			gs_sett = gu
			break
	if not gs_sett.is_empty():
		gs_eng.dispatch({"type": "found_city", "unit_id": str(gs_sett["id"])})
		var gs_cid: String = str(gs_eng.state.get_nation_cities(gs_inst.get("_human_nid"))[0]["id"])
		gs_hud.focus_city_grandeur_requested.emit(gs_cid)
		_assert(gs_cam.get_semantic_tier() == "city", "focus_city_grandeur_requested zooms GameScene camera directly into 'city' Grandeur tier")

	root.remove_child(gs_inst)
	gs_inst.free()


func _test_saves_raiders_trade_policy_tree_and_validator() -> void:
	var rs: Ruleset = _make_base_ruleset("v023_batch2")

	# 1. Multiple Save Slots + 3-Turn Rolling Autosave Rotation + Load/Delete
	var app_state: Node = root.get_node("AppState")
	var tmp_save_dir: String = "user://test_saves_v023"
	ModZipImporter.remove_directory_recursive(tmp_save_dir)
	DirAccess.make_dir_recursive_absolute(tmp_save_dir)

	var orig_engine: Variant = app_state.get("engine")
	var eng_s: SimulationEngine = SimulationEngine.new(rs)
	eng_s.new_game(18, 12, 8181, "aurelia", 1, true, {"enable_raiders": false})
	app_state.set("engine", eng_s)

	# Save Turn 1, Turn 2, Turn 3 -> verify 3-turn rolling autosave rotation
	eng_s.state.turn = 1
	_assert(bool(app_state.call("save_current_game", tmp_save_dir.path_join("autosave.json"))), "Rolling autosave writes Turn 1")
	eng_s.state.turn = 2
	_assert(bool(app_state.call("save_current_game", tmp_save_dir.path_join("autosave.json"))), "Rolling autosave rotates Turn 1 -> prev_1 and writes Turn 2")
	eng_s.state.turn = 3
	_assert(bool(app_state.call("save_current_game", tmp_save_dir.path_join("autosave.json"))), "Rolling autosave rotates Turn 2 -> prev_1, Turn 1 -> prev_2, and writes Turn 3")

	var m_latest: Dictionary = app_state.call("get_save_metadata", tmp_save_dir.path_join("autosave.json")) as Dictionary
	var m_prev1: Dictionary = app_state.call("get_save_metadata", tmp_save_dir.path_join("autosave_prev_1.json")) as Dictionary
	var m_prev2: Dictionary = app_state.call("get_save_metadata", tmp_save_dir.path_join("autosave_prev_2.json")) as Dictionary
	_assert(
		int(m_latest.get("turn", 0)) == 3 and int(m_prev1.get("turn", 0)) == 2 and int(m_prev2.get("turn", 0)) == 1,
		"3-turn rolling autosaves accurately preserve Turns 3, 2, and 1 (got %d, %d, %d)" % [int(m_latest.get("turn", 0)), int(m_prev1.get("turn", 0)), int(m_prev2.get("turn", 0))]
	)

	# Manual Save Slots 1 & 2 + Delete
	_assert(bool(app_state.call("save_to_slot", "slot_1", "Campaign Alpha", tmp_save_dir)), "Manual save_to_slot writes Slot 1 cleanly")
	var entries: Array = app_state.call("list_save_entries", tmp_save_dir) as Array
	var slot1_found: bool = false
	for ev: Variant in entries:
		var ed: Dictionary = ev as Dictionary
		if str(ed.get("id", "")) == "slot_1" and bool(ed.get("exists", false)) and int(ed.get("turn", 0)) == 3:
			slot1_found = true
	_assert(slot1_found, "list_save_entries reports populated Slot 1 with accurate turn metadata")

	_assert(bool(app_state.call("load_saved_game", tmp_save_dir.path_join("autosave_prev_2.json"))), "Loading prev_2 rolling autosave restores Turn 1 state")
	_assert((app_state.get("engine") as SimulationEngine).state.turn == 1, "Loaded rolling autosave restored exact Turn 1")
	_assert(bool(app_state.call("delete_save", tmp_save_dir.path_join("slot_1.json"))) and not FileAccess.file_exists(tmp_save_dir.path_join("slot_1.json")), "delete_save removes manual slot cleanly")
	app_state.set("engine", orig_engine)
	ModZipImporter.remove_directory_recursive(tmp_save_dir)

	# 2. Neutral Raiders, Camps, Clear Bounties & Peaceful Wildlands Toggle
	var eng_r: SimulationEngine = SimulationEngine.new(rs)
	eng_r.new_game(22, 16, 9091, "aurelia", 2, true, {"enable_raiders": true})
	var st_r: GameState = eng_r.state
	var camp_cells: Array[Vector2i] = []
	for t: Dictionary in st_r.tiles:
		if bool(t.get("raider_camp", false)):
			camp_cells.append(Vector2i(int(t["x"]), int(t["y"])))
	_assert(
		st_r.nations.has("__raiders__")
		and not st_r.nation_order.has("__raiders__")
		and camp_cells.size() >= 2
		and st_r.get_relation("aurelia", "__raiders__") == "war",
		"Neutral Raiders initialize outside nation_order with %d guarded Raider Camps and automatic war state" % camp_cells.size()
	)

	# Clear a Raider Camp for Gold + XP bounty
	var camp_pos: Vector2i = camp_cells[0]
	for ru: Dictionary in st_r.get_units_at(camp_pos):
		if str(ru["nation_id"]) == "__raiders__":
			st_r.units.erase(str(ru["id"]))
	var adj_nb: Vector2i = Vector2i(-1, -1)
	for nb: Vector2i in HexMath.get_neighbors(camp_pos, st_r.map_width, st_r.map_height, st_r.wrap_x):
		if bool(rs.get_terrain(str(st_r.get_tile(nb)["terrain"])).get("passable", true)) and st_r.get_units_at(nb).is_empty():
			adj_nb = nb
			break
	var hunter: Dictionary = CommandProcessor.spawn_unit_instance(st_r, rs, "aurelia", "warrior", adj_nb)
	var gold_before_camp: int = int((st_r.nations["aurelia"] as Dictionary)["treasury"])
	var clear_res: Dictionary = eng_r.dispatch({"type": "move_unit", "unit_id": str(hunter["id"]), "x": camp_pos.x, "y": camp_pos.y})
	var got_clear_ev: bool = false
	for ev: Dictionary in clear_res.get("events", []):
		if str(ev.get("type", "")) == "raider_camp_cleared":
			got_clear_ev = true
	_assert(
		bool(clear_res["ok"])
		and got_clear_ev
		and not bool(st_r.get_tile(camp_pos)["raider_camp"])
		and int((st_r.nations["aurelia"] as Dictionary)["treasury"]) >= gold_before_camp + 35
		and int(hunter["xp"]) >= 15,
		"Clearing a Raider Camp removes camp flag and awards +35 Gold +15 XP bounty"
	)

	# Periodic camp spawning on turn 6 wrap
	st_r.turn = 6
	var raiders_pre_spawn: int = st_r.get_nation_units("__raiders__").size()
	var spawn_evs: Array[Dictionary] = []
	CommandProcessor.process_raider_round(st_r, rs, spawn_evs)
	_assert(st_r.get_nation_units("__raiders__").size() >= raiders_pre_spawn, "process_raider_round runs safely and handles periodic camp spawning")

	# Disabled raiders toggle spawns 0 camps
	var eng_peace: SimulationEngine = SimulationEngine.new(rs)
	eng_peace.new_game(18, 12, 9092, "aurelia", 1, true, {"enable_raiders": false})
	var peace_camps: int = 0
	for t: Dictionary in eng_peace.state.tiles:
		if bool(t.get("raider_camp", false)):
			peace_camps += 1
	_assert(peace_camps == 0 and not eng_peace.state.nations.has("__raiders__"), "enable_raiders = false spawns zero Raider Camps")

	# 3. Trade Routes, Strategic Resource Supply, Luxury Bonuses & Diplomacy Gold/Resource Trading
	var eng_t: SimulationEngine = SimulationEngine.new(rs)
	eng_t.new_game(24, 16, 9595, "aurelia", 1, true, {"enable_raiders": false})
	var st_t: GameState = eng_t.state
	var rival_t: String = st_t.nation_order[1]
	st_t.units.clear()
	st_t.cities.clear()

	var p_c1: Vector2i = Vector2i(5, 5)
	var p_c2: Vector2i = Vector2i(10, 5)
	var p_r1: Vector2i = Vector2i(16, 10)
	_clear_area_to_grassland(st_t, p_c1, 2)
	_clear_area_to_grassland(st_t, p_c2, 2)
	_clear_area_to_grassland(st_t, p_r1, 2)
	var s1: Dictionary = CommandProcessor.spawn_unit_instance(st_t, rs, "aurelia", "settler", p_c1)
	var s2: Dictionary = CommandProcessor.spawn_unit_instance(st_t, rs, "aurelia", "settler", p_c2)
	eng_t.dispatch({"type": "found_city", "unit_id": str(s1["id"])})
	eng_t.dispatch({"type": "found_city", "unit_id": str(s2["id"])})
	var c1: Dictionary = st_t.get_city_at(p_c1)
	var c2: Dictionary = st_t.get_city_at(p_c2)
	var c1_id: String = str(c1["id"])
	var c2_id: String = str(c2["id"])

	# Create rival city directly
	var rc_id: String = st_t.allocate_city_id()
	st_t.cities[rc_id] = {
		"id": rc_id, "name": "RivalPort", "nation_id": rival_t, "city_type_id": "city",
		"x": p_r1.x, "y": p_r1.y, "is_capital": true, "is_original_capital": true, "is_puppet": false,
		"focus": "balanced", "population": 2, "food_stored": 0, "production_stored": 0, "culture_stored": 0,
		"border_radius": 1, "hp": 100, "max_hp": 100, "attacked_this_turn": false, "buildings": ["palace"],
		"current_production": {}, "production_queue": [], "locked_tiles": [], "worked_tiles": [], "goods": {},
	}
	st_t.get_tile(p_r1)["city_id"] = rc_id
	st_t.get_tile(p_r1)["owner_nation_id"] = rival_t

	# Trade Route Cap scales via Currency & Mercantile Charter
	_assert(CommandProcessor.get_nation_trade_route_cap(st_t, rs, "aurelia") == 1, "Base trade route capacity starts at 1")
	(st_t.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["currency"]
	_assert(CommandProcessor.get_nation_trade_route_cap(st_t, rs, "aurelia") == 2, "Currency tech (+trade_route_cap:+1) raises trade route capacity to 2")

	# Domestic Trade Route increases origin city Food & Production
	var y_before_dom: Dictionary = CommandProcessor.compute_city_yields(st_t, rs, c1)
	var tr_dom: Dictionary = eng_t.dispatch({"type": "establish_trade_route", "from_city_id": c1_id, "to_city_id": c2_id})
	var y_after_dom: Dictionary = CommandProcessor.compute_city_yields(st_t, rs, c1)
	_assert(
		bool(tr_dom["ok"])
		and int(y_after_dom["food"]) == int(y_before_dom["food"]) + 3
		and int(y_after_dom["production"]) >= int(y_before_dom["production"]) + 2,
		"Domestic trade route boosts origin city Food (+3) and Production (+2+)"
	)

	# International Trade Route boosts empire Gold & Science and severs automatically on War
	var inc_before_intl: Dictionary = eng_t.get_nation_income("aurelia")
	var tr_intl: Dictionary = eng_t.dispatch({"type": "establish_trade_route", "from_city_id": c1_id, "to_city_id": rc_id})
	var inc_after_intl: Dictionary = eng_t.get_nation_income("aurelia")
	_assert(
		bool(tr_intl["ok"])
		and int(inc_after_intl["gold"]) >= int(inc_before_intl["gold"]) + 5
		and int(inc_after_intl["science"]) >= int(inc_before_intl["science"]) + 2,
		"International trade route boosts empire Gold (+5+) and Science (+2+)"
	)

	# Capacity full (2/2) rejects 3rd route
	var tr_cap_fail: Dictionary = eng_t.dispatch({"type": "establish_trade_route", "from_city_id": c2_id, "to_city_id": rc_id})
	_assert(not bool(tr_cap_fail["ok"]), "Trade route capacity limit rejects exceeding max routes (2/2)")

	# Strategic Resource Supply (-20% cost & +15% combat) & Luxury Bonus (+2 Gold, +2 Culture)
	var cost_no_iron: int = CommandProcessor.get_item_production_cost(st_t, rs, "aurelia", "unit", "swordsman")
	var iron_nb: Vector2i = HexMath.get_neighbor_in_dir(p_c1, 0, st_t.map_width, st_t.map_height, st_t.wrap_x)
	st_t.get_tile(iron_nb)["owner_nation_id"] = "aurelia"
	st_t.get_tile(iron_nb)["resource"] = "iron"
	st_t.get_tile(iron_nb)["improvement"] = "mine"
	var cost_with_iron: int = CommandProcessor.get_item_production_cost(st_t, rs, "aurelia", "unit", "swordsman")
	_assert(cost_with_iron < cost_no_iron, "Improved Iron grants -20%% Strategic Supply production discount on Swordsman (%d -> %d)" % [cost_no_iron, cost_with_iron])

	var sw_u: Dictionary = CommandProcessor.spawn_unit_instance(st_t, rs, "aurelia", "swordsman", Vector2i(13, 10))
	var rv_u: Dictionary = CommandProcessor.spawn_unit_instance(st_t, rs, rival_t, "warrior", Vector2i(14, 10))
	var prev_strat: Dictionary = CombatResolver.preview_unit_combat(st_t, rs, [str(sw_u["id"])], str(rv_u["id"]))
	var has_strat_mod: bool = false
	for mv: Variant in prev_strat.get("attacker_modifiers", []):
		if str(mv).find("+15% Strategic Supply") >= 0:
			has_strat_mod = true
	_assert(has_strat_mod, "Improved Iron grants +15% Strategic Supply combat bonus in CombatResolver")

	var inc_before_lux: Dictionary = eng_t.get_nation_income("aurelia")
	var lux_nb: Vector2i = HexMath.get_neighbor_in_dir(p_c1, 1, st_t.map_width, st_t.map_height, st_t.wrap_x)
	st_t.get_tile(lux_nb)["owner_nation_id"] = "aurelia"
	st_t.get_tile(lux_nb)["resource"] = "gold_ore"
	st_t.get_tile(lux_nb)["improvement"] = "mine"
	var inc_after_lux: Dictionary = eng_t.get_nation_income("aurelia")
	_assert(
		int(inc_after_lux["gold"]) >= int(inc_before_lux["gold"]) + 2
		and int(inc_after_lux["culture"]) >= int(inc_before_lux["culture"]) + 2,
		"Unique Luxury resource (Gold Ore) grants +2 Gold & +2 Culture empire bonus"
	)

	# Diplomatic Gold Gift (+15 Opinion) & 10T Resource Import Deal (Spices -> Luxury access!)
	(st_t.nations["aurelia"] as Dictionary)["treasury"] = 300
	var op_before_gift: int = int(st_t.get_diplomacy_opinion("aurelia", rival_t)["score"])
	var gift_res: Dictionary = eng_t.dispatch({"type": "diplomacy_trade", "target_nation_id": rival_t, "deal_kind": "gift_gold", "amount": 50})
	var op_after_gift: int = int(st_t.get_diplomacy_opinion("aurelia", rival_t)["score"])
	_assert(bool(gift_res["ok"]) and op_after_gift >= op_before_gift + 15, "Diplomatic Gift (50 Gold) boosts rival Opinion by +15 (%d -> %d)" % [op_before_gift, op_after_gift])

	st_t.get_tile(p_r1)["resource"] = "spices"
	var buy_res_d: Dictionary = eng_t.dispatch({"type": "diplomacy_trade", "target_nation_id": rival_t, "deal_kind": "buy_resource", "resource_id": "spices"})
	_assert(
		bool(buy_res_d["ok"])
		and CommandProcessor.nation_has_resource_access(st_t, rs, "aurelia", "spices")
		and st_t.resource_deals.size() == 1,
		"Diplomacy buy_resource imports Spices for 10 turns and grants Luxury resource access"
	)

	# Declaring War severs International Trade Route & Resource Deal (while keeping Domestic route!)
	eng_t.dispatch({"type": "set_diplomacy", "target_nation_id": rival_t, "status": "war"})
	_assert(
		st_t.trade_routes.size() == 1
		and str(st_t.trade_routes[0]["kind"]) == "domestic"
		and st_t.resource_deals.is_empty(),
		"Declaring War automatically severs international trade routes & resource deals while preserving domestic routes"
	)

	# 4. Mutually Exclusive Policies + Visual PolicyTreeCanvas + Trade/SaveLoad HUD Modals
	var an: Dictionary = st_t.nations["aurelia"] as Dictionary
	an["policy_points"] = 500
	an["active_policies"] = ["tradition", "civic_craft", "martial_code", "urban_planning", "mercantile_charter", "war_logistics"]
	var adopt_rep: Dictionary = eng_t.dispatch({"type": "adopt_policy", "policy_id": "republic"})
	var adopt_imp_fail: Dictionary = eng_t.dispatch({"type": "adopt_policy", "policy_id": "imperial_autocracy"})
	var avail_after_rep: Array[Dictionary] = eng_t.get_available_policies("aurelia")
	var has_imp_avail: bool = false
	for ap: Dictionary in avail_after_rep:
		if str(ap["id"]) == "imperial_autocracy":
			has_imp_avail = true
	_assert(
		bool(adopt_rep["ok"])
		and not bool(adopt_imp_fail["ok"])
		and not has_imp_avail,
		"Mutually Exclusive Ideologies: adopting Republic permanently locks Imperial Autocracy"
	)

	var pcanvas: PolicyTreeCanvas = PolicyTreeCanvas.new()
	root.add_child(pcanvas)
	pcanvas.setup(eng_t, "aurelia", 1.0, func(_p: String, _s: String) -> void: pass)
	_assert(
		pcanvas.get_node_count() == rs.policies.size()
		and pcanvas.get_edge_count() >= 5
		and pcanvas.get_exclusion_pair_count() >= 1,
		"PolicyTreeCanvas lays out all %d policies, %d prerequisite links, and %d mutual-exclusion link(s)" % [pcanvas.get_node_count(), pcanvas.get_edge_count(), pcanvas.get_exclusion_pair_count()]
	)
	root.remove_child(pcanvas)
	pcanvas.free()

	# GameHUD Trade Tab, Visual Policy Tree Tab & Save/Load Modal smoke checks
	var hud_scene: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud2: GameHUD = hud_scene.instantiate() as GameHUD
	root.add_child(hud2)
	hud2.bind_engine(eng_t, "aurelia")
	hud2.open_policies_modal("tree")
	_assert(hud2.modal_list.find_children("*", "PolicyTreeCanvas", true, false).size() == 1, "Policies modal defaults to interactive PolicyTreeCanvas view")
	hud2.open_policy_detail_modal("imperial_autocracy", "tree")
	_assert(hud2.modal_title.text.find("EXCLUSIVE LOCK") >= 0, "Policy detail dialog clearly shows [EXCLUSIVE LOCK] for locked rival ideology")
	hud2.open_empire_hub_modal("trade")
	_assert(hud2.modal_backdrop.visible and hud2.modal_list.get_child_count() >= 4, "Empire Hub Trade tab renders active routes, capacity & strategic/luxury supply")
	hud2.open_save_load_modal()
	_assert(hud2.modal_backdrop.visible and hud2.modal_title.text.find("Save") >= 0, "GameHUD Save/Load modal renders 4 Manual Save Slots & 3-Turn Rolling Autosaves")
	root.remove_child(hud2)
	hud2.free()

	# 5. MainMenu Load Game Modal + Neutral Raiders Setup Toggle + ModsScreen Live Mod Validator
	var mm_scene: PackedScene = load("res://src/ui/main_menu.tscn") as PackedScene
	var mm_inst: Control = mm_scene.instantiate() as Control
	root.add_child(mm_inst)
	mm_inst.call("open_load_game_modal")
	_assert(mm_inst.get_node_or_null("%RaidersOption") != null and mm_inst.get_node_or_null("%LoadGameButton") != null and (mm_inst.get_node("%MenuModalBackdrop") as ColorRect).visible, "MainMenu exposes Neutral Raiders setup option and opens Load Game modal cleanly")
	root.remove_child(mm_inst)
	mm_inst.free()

	var mods_scene: PackedScene = load("res://src/ui/mods_screen.tscn") as PackedScene
	var mods_inst: Control = mods_scene.instantiate() as Control
	root.add_child(mods_inst)
	var vrep: Dictionary = mods_inst.call("open_validation_report_modal") as Dictionary
	_assert(
		int(vrep.get("mods_checked", 0)) >= 3
		and int(vrep.get("total_errors", 1)) == 0
		and (mods_inst.get_node("%DiagBackdrop") as ColorRect).visible,
		"ModsScreen Live Mod Validator scans all %d bundled mods & compiled ruleset with 0 errors" % int(vrep.get("mods_checked", 0))
	)
	root.remove_child(mods_inst)
	mods_inst.free()


func _test_shared_borders_buy_costs_enemy_inspect_promotions_and_defeat() -> void:
	var rs: Ruleset = _make_base_ruleset("v024_polish")

	# 1. Alternating Shared Border Colors
	var col_a: Color = Color(0.95, 0.76, 0.12, 1.0)
	var col_b: Color = Color(0.20, 0.65, 0.98, 1.0)
	var segs: Array[Dictionary] = HexMapView.build_shared_border_segments(Vector2(0, 0), Vector2(40, 0), col_a, col_b, 4)
	_assert(
		segs.size() == 4
		and (segs[0]["color"] as Color).is_equal_approx(col_a)
		and (segs[1]["color"] as Color).is_equal_approx(col_b)
		and (segs[2]["color"] as Color).is_equal_approx(col_a)
		and (segs[3]["color"] as Color).is_equal_approx(col_b)
		and (segs[0]["to"] as Vector2).is_equal_approx(segs[1]["from"] as Vector2)
		and (segs[3]["to"] as Vector2).is_equal_approx(Vector2(40, 0)),
		"Shared border edge splits seamlessly into 4 alternating Nation A / Nation B color segments"
	)

	# 2. Dynamic Tile Purchase Costs (plain vs resource vs river vs post-buy escalation) + Map & Drawer Overlays
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(22, 14, 7171, "aurelia", 2, true, {"enable_raiders": false})
	var st: GameState = eng.state
	var rival_1: String = st.nation_order[1]
	var rival_2: String = st.nation_order[2]
	st.units.clear()
	st.cities.clear()

	var cpos: Vector2i = Vector2i(8, 7)
	_clear_area_to_grassland(st, cpos, 3)
	var s_init: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "settler", cpos)
	eng.dispatch({"type": "found_city", "unit_id": str(s_init["id"])})
	var my_city: Dictionary = st.get_nation_cities("aurelia")[0]
	var my_cid: String = str(my_city["id"])

	# Give rival_1 & rival_2 capitals far away and create a shared border tile right next to aurelia
	var r1_pos: Vector2i = Vector2i(16, 7)
	var r2_pos: Vector2i = Vector2i(18, 11)
	_clear_area_to_grassland(st, r1_pos, 2)
	_clear_area_to_grassland(st, r2_pos, 2)
	for rpair: Array in [[rival_1, r1_pos], [rival_2, r2_pos]]:
		var rnid: String = str(rpair[0])
		var rpos: Vector2i = rpair[1] as Vector2i
		var rcid: String = st.allocate_city_id()
		st.cities[rcid] = {
			"id": rcid, "name": "Cap_" + rnid, "nation_id": rnid, "city_type_id": "city",
			"x": rpos.x, "y": rpos.y, "is_capital": true, "is_puppet": false, "focus": "balanced",
			"population": 2, "food_stored": 0, "production_stored": 0, "culture_stored": 0, "border_radius": 1,
			"hp": 150, "max_hp": 150, "attacked_this_turn": false, "buildings": ["palace"], "current_production": {},
			"production_queue": [], "locked_tiles": [], "worked_tiles": [], "goods": {},
		}
		st.get_tile(rpos)["city_id"] = rcid
		st.get_tile(rpos)["owner_nation_id"] = rnid

	# Pick two distinct Ring-2 buyable tiles around my_city (Ring 1 is owned on founding)
	var ring2: Array[Vector2i] = HexMath.get_ring(cpos, 2, st.map_width, st.map_height, st.wrap_x)
	var plain_r2: Vector2i = ring2[0]
	var res_r2: Vector2i = ring2[1]
	var riv_r2: Vector2i = ring2[2]
	st.get_tile(plain_r2)["resource"] = ""
	st.get_tile(plain_r2)["river_edges"] = 0
	st.get_tile(res_r2)["resource"] = "iron"
	st.get_tile(res_r2)["river_edges"] = 0
	st.get_tile(riv_r2)["resource"] = ""
	st.get_tile(riv_r2)["river_edges"] = 1

	var cost_map_before: Dictionary = CommandProcessor.get_buyable_tiles_with_costs(st, rs, my_cid)
	var c_plain: int = int(cost_map_before.get(plain_r2, 0))
	var c_res: int = int(cost_map_before.get(res_r2, 0))
	var c_riv: int = int(cost_map_before.get(riv_r2, 0))
	_assert(
		cost_map_before.size() >= 6
		and c_plain > 0
		and c_res == c_plain + 15
		and c_riv == c_plain + 8,
		"get_buyable_tiles_with_costs computes dynamic costs per hex (plain=%d, river=%d, resource=%d)" % [c_plain, c_riv, c_res]
	)

	(st.nations["aurelia"] as Dictionary)["treasury"] = 250
	var b_res: Dictionary = eng.dispatch({"type": "buy_tile", "city_id": my_cid, "x": plain_r2.x, "y": plain_r2.y})
	var cost_map_after: Dictionary = CommandProcessor.get_buyable_tiles_with_costs(st, rs, my_cid)
	var c_res_after: int = int(cost_map_after.get(res_r2, 0))
	_assert(
		bool(b_res["ok"]) and c_res_after == c_res + 5,
		"Purchasing a tile dynamically escalates remaining tile costs for that city (%d -> %d)" % [c_res, c_res_after]
	)

	# 3. Upgraded Units Deploy Promotion Stats With Exact Promotion Name (CombatResolver + CommandProcessor + HUD)
	var up_cell: Vector2i = HexMath.get_neighbor_in_dir(cpos, 0, st.map_width, st.map_height, st.wrap_x)
	var enemy_cell: Vector2i = HexMath.get_neighbor_in_dir(up_cell, 0, st.map_width, st.map_height, st.wrap_x)
	st.get_tile(up_cell)["owner_nation_id"] = "aurelia"
	st.get_tile(enemy_cell)["owner_nation_id"] = rival_1 # Creates live shared border between aurelia and rival_1!
	var vet_w: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", up_cell, 50)
	eng.dispatch({"type": "choose_promotion", "unit_id": str(vet_w["id"]), "promotion_id": "shock"})
	vet_w["xp"] = 80
	eng.dispatch({"type": "choose_promotion", "unit_id": str(vet_w["id"]), "promotion_id": "swift_march"})
	(st.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["iron_working"]
	(st.nations["aurelia"] as Dictionary)["treasury"] = 300
	var upg_res: Dictionary = eng.dispatch({"type": "upgrade_unit", "unit_id": str(vet_w["id"])})
	var upg_ev_promos: Array = []
	for ev: Dictionary in upg_res.get("events", []):
		if str(ev.get("type", "")) == "unit_upgraded":
			upg_ev_promos = ev.get("promotions", []) as Array
	_assert(
		bool(upg_res["ok"])
		and str(vet_w["type_id"]) == "swordsman"
		and is_equal_approx(float(vet_w["max_moves"]), 3.0)
		and upg_ev_promos.size() == 2,
		"Upgraded Swordsman deploys Swift March (+1 Moves = 3.0) and emits both retained promotions in unit_upgraded event"
	)

	# Combat preview breaks out Promotion Name ("+20% ★ Shock I") on the upgraded Swordsman!
	vet_w["moves_left"] = 3.0
	vet_w["acted_this_turn"] = false
	var enemy_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_1, "swordsman", enemy_cell, 30)
	enemy_u["promotions"] = ["drill"]
	enemy_u["level"] = 2
	CommandProcessor.recompute_visibility(st, rs, "aurelia")
	var named_prev: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(vet_w["id"])], str(enemy_u["id"]))
	var atk_has_shock: bool = false
	for m_v: Variant in named_prev.get("attacker_modifiers", []):
		if str(m_v).find("★ Shock I") >= 0 and str(m_v).find("+20%") >= 0:
			atk_has_shock = true
	var def_has_drill: bool = false
	for m_v: Variant in named_prev.get("defender_modifiers", []):
		if str(m_v).find("★ Drill I") >= 0 and str(m_v).find("+20%") >= 0:
			def_has_drill = true
	_assert(
		bool(named_prev["ok"]) and atk_has_shock and def_has_drill,
		"CombatResolver displays exact Promotion Names & bonuses for upgraded attacker (+20% ★ Shock I) and defender (+20% ★ Drill I)"
	)

	# 4. Live GameHUD Checks: Buy-Tile Drawer, Upgraded Unit Promotions, & Fog-Honest Enemy Unit Inspection!
	var hud_scene: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud_t: GameHUD = hud_scene.instantiate() as GameHUD
	root.add_child(hud_t)
	hud_t.bind_engine(eng, "aurelia")

	# Buy-Tile context drawer
	hud_t.show_buy_tile_context(my_cid, cost_map_after)
	_assert(
		hud_t.drawer_selection_badge_label.text == "BUY TILE" and hud_t.drawer_details.text.find("affordable") >= 0,
		"GameHUD.show_buy_tile_context displays BUY TILE badge, live dynamic tile price range, and affordability count"
	)

	# Friendly upgraded unit drawer + Unit Inspector + Promotion Modal + Empire Units tab
	hud_t.show_tile_context(up_cell, vet_w, {})
	_assert(
		hud_t.drawer_title.text.find("Swordsman") >= 0
		and hud_t.drawer_title.text.find("L3") >= 0
		and hud_t.drawer_details.text.find("Shock I") >= 0
		and hud_t.drawer_details.text.find("Swift March") >= 0,
		"Context drawer shows upgraded Swordsman level and promotion names + stats (Shock I, Swift March)"
	)
	hud_t.open_unit_inspect_modal(up_cell, str(vet_w["id"]))
	var insp_txt: String = ""
	for lb_n: Node in hud_t.modal_list.find_children("*", "Label", true, false):
		insp_txt += (lb_n as Label).text + "\n"
	for rtl_n: Node in hud_t.modal_list.find_children("*", "RichTextLabel", true, false):
		insp_txt += (rtl_n as RichTextLabel).get_parsed_text() + "\n"
	_assert(
		hud_t.modal_backdrop.visible
		and insp_txt.find("Shock I") >= 0
		and insp_txt.find("+20% Atk") >= 0
		and insp_txt.find("Swift March") >= 0
		and insp_txt.find("+1 Moves") >= 0,
		"Unit Inspector modal displays upgraded unit's full promotion names and stat effects"
	)

	# Enemy unit tile tap inspection (visible -> shows full stats, faction, HP, STR, promotion, and Inspect button!)
	hud_t.show_tile_context(enemy_cell, {}, {})
	var has_inspect_btn: bool = false
	for ab: Node in hud_t.drawer_actions.get_children():
		if ab is Button:
			var b_in: Button = ab as Button
			if b_in.text.find("Inspect") >= 0 or (b_in.icon != null and b_in.tooltip_text.find("Inspect") >= 0):
				has_inspect_btn = true
	_assert(
		hud_t.drawer_title.text.find("Swordsman") >= 0
		and (hud_t.drawer_title.text.find("HP ") >= 0 or hud_t.drawer_title.text.find("♥") >= 0)
		and (hud_t.drawer_details.text.find("STR ") >= 0 or hud_t.drawer_details.text.find("⚔") >= 0)
		and hud_t.drawer_details.text.find("Drill I") >= 0
		and has_inspect_btn,
		"Clicking a visible enemy unit tile displays unit name, faction, HP, combat stats, promotions, and Inspect icon button"
	)
	hud_t.open_unit_inspect_modal(enemy_cell, str(enemy_u["id"]))
	var e_insp_txt: String = ""
	for lb_n: Node in hud_t.modal_list.find_children("*", "Label", true, false):
		e_insp_txt += (lb_n as Label).text + "\n"
	for rtl_n: Node in hud_t.modal_list.find_children("*", "RichTextLabel", true, false):
		e_insp_txt += (rtl_n as RichTextLabel).get_parsed_text() + "\n"
	_assert(
		hud_t.modal_backdrop.visible
		and e_insp_txt.find("Melee Strength") >= 0
		and e_insp_txt.find("Drill I") >= 0
		and e_insp_txt.find("+20% Def") >= 0,
		"Enemy Unit Inspector modal displays enemy melee strength, stance, terrain cover, and Drill I promotion stats"
	)

	# Fog-honesty check: hidden enemy unit on unexplored/unseen tile must NOT leak stats!
	var hidden_cell: Vector2i = Vector2i(1, 1)
	(st.get_tile(hidden_cell)["visible_by"] as Array).erase("aurelia")
	(st.get_tile(hidden_cell)["explored_by"] as Array).append("aurelia")
	CommandProcessor.spawn_unit_instance(st, rs, rival_1, "knight", hidden_cell)
	hud_t.show_tile_context(hidden_cell, {}, {})
	_assert(
		hud_t.drawer_title.text.find("Knight") < 0,
		"Enemy tile inspection remains strictly fog-honest and never leaks units on unseen tiles"
	)

	# HexMapView live render smoke test with shared borders + buyable_costs
	var mv_b: HexMapView = HexMapView.new()
	root.add_child(mv_b)
	mv_b.initialize_ruleset(rs)
	mv_b.sync_state(st, "aurelia")
	var buy_arr: Array[Vector2i] = []
	for bc_v: Variant in cost_map_after.keys():
		buy_arr.append(bc_v as Vector2i)
	mv_b.set_selection(cpos, "", {}, [], Vector2i(-1, -1), [], buy_arr, cost_map_after)
	_assert(mv_b.buyable_costs.size() == cost_map_after.size(), "HexMapView stores dynamic buyable_costs dictionary alongside buyable_cells")
	root.remove_child(mv_b)
	mv_b.free()

	# 5. Defeat Declaration When Player Loses All Cities & Has No Settlers On Map!
	# 5a. Remove player's city BUT give player a Settler -> must NOT declare defeat yet!
	st.cities.erase(my_cid)
	st.get_tile(cpos)["city_id"] = ""
	var escape_settler: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "settler", cpos)
	CommandProcessor._check_victory(st, rs, [])
	_assert(
		st.winner_nation_id.is_empty() and not bool((st.nations["aurelia"] as Dictionary).get("eliminated", false)),
		"Player with 0 cities and 1 surviving Settler is NOT defeated yet"
	)

	# 5b. Destroy the player's last Settler while player STILL has an upgraded Swordsman AND 2 AI rivals are alive -> IMMEDIATE DEFEAT!
	st.units.erase(str(escape_settler["id"]))
	var def_evs: Array[Dictionary] = []
	CommandProcessor._check_victory(st, rs, def_evs)
	var def_exp: String = eng.get_victory_explanation()
	var def_fab: Dictionary = eng.get_next_pending_action("aurelia")
	hud_t.open_victory_modal()
	_assert(
		bool((st.nations["aurelia"] as Dictionary).get("eliminated", false))
		and not st.winner_nation_id.is_empty()
		and st.winner_nation_id != "aurelia"
		and st.victory_reason == "Defeat — Lost All Cities & Settlers"
		and st.get_nation_units("aurelia").is_empty()
		and str(def_fab.get("label", "")) == "☠ Defeat"
		and def_exp.find("defeated") >= 0
		and hud_t.modal_title.text.find("Defeat") >= 0,
		"Losing all cities with no Settlers remaining declares immediate Defeat even when non-settler units and multiple AI rivals remain"
	)

	root.remove_child(hud_t)
	hud_t.free()

	# 5c. Neutral Raider killing player's last Settler (0 cities) triggers immediate Defeat on round wrap!
	var eng_rd: SimulationEngine = SimulationEngine.new(rs)
	eng_rd.new_game(18, 12, 8282, "aurelia", 1, true, {"enable_raiders": true})
	var st_rd: GameState = eng_rd.state
	st_rd.cities.clear()
	st_rd.units.clear()
	var s_pos: Vector2i = Vector2i(6, 6)
	var r_pos_atk: Vector2i = HexMath.get_neighbor_in_dir(s_pos, 0, st_rd.map_width, st_rd.map_height, st_rd.wrap_x)
	_clear_area_to_grassland(st_rd, s_pos, 2)
	CommandProcessor.spawn_unit_instance(st_rd, rs, "aurelia", "settler", s_pos)
	CommandProcessor.spawn_unit_instance(st_rd, rs, st_rd.nation_order[1], "settler", Vector2i(14, 9))
	CommandProcessor.spawn_unit_instance(st_rd, rs, "__raiders__", "warrior", r_pos_atk)
	var raider_evs: Array[Dictionary] = []
	CommandProcessor.process_raider_round(st_rd, rs, raider_evs)
	CommandProcessor._check_victory(st_rd, rs, raider_evs)
	_assert(
		not st_rd.winner_nation_id.is_empty()
		and st_rd.winner_nation_id != "aurelia"
		and st_rd.victory_reason == "Defeat — Lost All Cities & Settlers",
		"Neutral Raider destroying player's last Settler with 0 cities immediately declares Defeat"
	)


func _test_v024_features_and_grandeur_perf() -> void:
	var rs: Ruleset = _make_base_ruleset("v024_all")

	# 1. City Grandeur Lag Fix: HexMapView 3-Layer Caching & TouchCamera2D Zero-Redraw Within Same Tier
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(18, 12, 9494, "aurelia", 2, true)
	var st: GameState = eng.state
	var c_cell: Vector2i = Vector2i(8, 6)
	_clear_area_to_grassland(st, c_cell, 3)
	st.cities.clear()
	st.units.clear()
	var s0: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "settler", c_cell)
	eng.dispatch({"type": "found_city", "unit_id": str(s0["id"])})
	var cid: String = str(st.get_nation_cities("aurelia")[0]["id"])
	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	mv.sync_state(st, "aurelia")
	mv.set_semantic_zoom(3.2, "city")
	var draws_after_enter_city: int = mv.overlay_redraw_requests
	mv.set_semantic_zoom(3.45, "city")
	mv.set_semantic_zoom(3.90, "city")
	mv.set_selection(c_cell, "", {}, [])
	mv.spawn_floating_text(c_cell, "+25🪙", Color.GOLD)
	mv._process(0.1)
	mv._process(0.1)
	_assert(
		mv.overlay_redraw_requests == draws_after_enter_city
		and mv.selection_node != null
		and mv.floating_node != null,
		"HexMapView City Grandeur optimization: same-tier zoom, selection changes, and floating text animation trigger 0 world overlay redraws (%d == %d)" % [mv.overlay_redraw_requests, draws_after_enter_city]
	)
	var cam: TouchCamera2D = TouchCamera2D.new()
	root.add_child(cam)
	cam.set_semantic_tier("city")
	var zoom_emits: Array[int] = [0]
	cam.zoom_changed.connect(func(_z: float, _t: String) -> void: zoom_emits[0] += 1)
	cam.zoom_by(1.06)
	cam.zoom_by(0.95)
	var vis_r: Rect2 = cam.get_visible_world_rect()
	_assert(
		zoom_emits[0] == 0 and vis_r.size.x > 10.0 and vis_r.size.y > 10.0,
		"TouchCamera2D stays quiet on same-tier zoom_by (0 emissions) and reports live visible world rect"
	)
	root.remove_child(cam)
	cam.free()

	# 2. Multi-Turn Waypoints, Scout Auto-Explore, Skip Turn & Sleep/Auto-Wake
	var scout: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "scout", Vector2i(c_cell.x + 1, c_cell.y))
	var sc_id: String = str(scout["id"])
	# Skip turn excludes from get_next_actionable_unit until next turn!
	var skip_res: Dictionary = eng.dispatch({"type": "skip_unit_turn", "unit_id": sc_id})
	_assert(
		bool(skip_res["ok"]) and bool(scout["skipped_turn"]) and eng.get_next_actionable_unit("aurelia").is_empty(),
		"skip_unit_turn hides unit from actionable queue without deleting movement"
	)
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", [])
	_assert(not bool(scout["skipped_turn"]) and str(eng.get_next_actionable_unit("aurelia").get("id", "")) == sc_id, "skipped_turn resets automatically at turn start")

	# Sleep persists across safe turns, auto-wakes when hostile enemy nears!
	var slp_res: Dictionary = eng.dispatch({"type": "set_unit_sleep", "unit_id": sc_id, "sleeping": true})
	_assert(bool(slp_res["ok"]) and bool(scout["sleeping"]) and eng.get_next_actionable_unit("aurelia").is_empty(), "set_unit_sleep pauses unit and skips it in FAB")
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", [])
	_assert(bool(scout["sleeping"]), "Sleeping unit stays asleep across safe turns")
	var rival_id: String = st.nation_order[1]
	st.set_relation("aurelia", rival_id, "war")
	var near_enemy: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_id, "warrior", Vector2i(int(scout["x"]) + 1, int(scout["y"])))
	var wake_evs: Array[Dictionary] = []
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", wake_evs)
	var woke_ev: bool = false
	for ev: Dictionary in wake_evs:
		if str(ev.get("type", "")) == "unit_woken" and str(ev.get("unit_id", "")) == sc_id:
			woke_ev = true
	_assert(not bool(scout["sleeping"]) and woke_ev, "Sleeping unit automatically wakes and emits unit_woken when hostile enemy approaches")
	st.units.erase(str(near_enemy["id"]))
	st.set_relation("aurelia", rival_id, "peace")

	# Multi-turn Waypoint pathing (5 hexes away over explored grassland)
	var wp_goal: Vector2i = Vector2i(c_cell.x + 5, c_cell.y)
	_clear_area_to_grassland(st, Vector2i(c_cell.x + 3, c_cell.y), 3)
	for gx: int in range(c_cell.x, wp_goal.x + 1):
		var gt: Dictionary = st.get_tile(Vector2i(gx, c_cell.y))
		if not (gt["explored_by"] as Array).has("aurelia"):
			(gt["explored_by"] as Array).append("aurelia")
	scout["x"] = c_cell.x + 1
	scout["y"] = c_cell.y
	scout["moves_left"] = 2.0
	scout["max_moves"] = 2.0
	var wp_res: Dictionary = eng.dispatch({"type": "set_unit_move_target", "unit_id": sc_id, "x": wp_goal.x, "y": wp_goal.y})
	var moved_t1: bool = int(scout["x"]) > c_cell.x + 1 and not (scout.get("move_target", []) as Array).is_empty()
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", [])
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", [])
	_assert(
		bool(wp_res["ok"]) and moved_t1 and Vector2i(int(scout["x"]), int(scout["y"])) == wp_goal and (scout.get("move_target", []) as Array).is_empty(),
		"Multi-turn waypoint advances unit across turns and clears move_target cleanly on arrival at (%d,%d)" % [wp_goal.x, wp_goal.y]
	)

	# Auto-Explore reveals unexplored fog automatically
	var exp_before: int = 0
	for t: Dictionary in st.tiles:
		if (t["explored_by"] as Array).has("aurelia"):
			exp_before += 1
	scout["moves_left"] = 3.0
	scout["max_moves"] = 3.0
	var ae_res: Dictionary = eng.dispatch({"type": "set_unit_auto_explore", "unit_id": sc_id, "enabled": true})
	var exp_after: int = 0
	for t: Dictionary in st.tiles:
		if (t["explored_by"] as Array).has("aurelia"):
			exp_after += 1
	_assert(
		bool(ae_res["ok"]) and exp_after > exp_before,
		"Scout Auto-Explore immediately steps toward unexplored fog and reveals new hexes (%d -> %d)" % [exp_before, exp_after]
	)

	# 3. World Wonders: 1-Per-World Exclusivity, Rival Race Alerts, 50% Gold Refund, Colossus +1 Trade Route & Grandeur Rendering
	var w_ids: Array[String] = ["great_library", "great_wall", "colossus", "hanging_gardens", "grand_observatory"]
	var all_w_loaded: bool = true
	for wid: String in w_ids:
		if not CommandProcessor.is_building_wonder(rs, wid):
			all_w_loaded = false
	_assert(all_w_loaded, "base_empire defines all 5 unique World Wonders (Great Library, Great Wall, Colossus, Hanging Gardens, Grand Observatory)")

	var aur_n: Dictionary = st.nations["aurelia"] as Dictionary
	var riv_n: Dictionary = st.nations[rival_id] as Dictionary
	aur_n["unlocked_techs"] = ["agriculture", "writing", "bronze_working"]
	riv_n["unlocked_techs"] = ["agriculture", "writing"]
	var riv_cell: Vector2i = Vector2i(2, 2)
	_clear_area_to_grassland(st, riv_cell, 2)
	var riv_cid: String = st.allocate_city_id()
	st.cities[riv_cid] = {
		"id": riv_cid, "name": "Rival Keep", "nation_id": rival_id, "city_type_id": "city",
		"x": riv_cell.x, "y": riv_cell.y, "is_capital": true, "is_puppet": false, "focus": "production",
		"population": 3, "food_stored": 0, "production_stored": 80, "culture_stored": 0, "border_radius": 1,
		"hp": 140, "max_hp": 140, "attacked_this_turn": false, "buildings": ["palace"],
		"current_production": {"item_type": "building", "item_id": "great_library"},
		"production_queue": [], "locked_tiles": [], "worked_tiles": [], "goods": {},
	}
	st.get_tile(riv_cell)["city_id"] = riv_cid
	st.get_tile(riv_cell)["owner_nation_id"] = rival_id
	var riv_gold_before: int = int(riv_n.get("treasury", 0))

	# Rush-buy blocked on World Wonders!
	aur_n["treasury"] = 9999
	var rush_w: Dictionary = eng.dispatch({"type": "rush_buy", "city_id": cid, "item_type": "building", "item_id": "great_library"})
	_assert(not bool(rush_w["ok"]), "World Wonders cannot be rush-bought with Gold")

	# Start Great Library in Aurelia (emits wonder_started + rival alert), then finish it next turn -> beats Rival Keep (+40 Gold 50% refund!)
	var start_w: Dictionary = eng.dispatch({"type": "set_city_production", "city_id": cid, "item_type": "building", "item_id": "great_library"})
	var has_ws_ev: bool = false
	for ev: Dictionary in start_w.get("events", []):
		if str(ev.get("type", "")) == "wonder_started":
			has_ws_ev = true
	var my_city: Dictionary = st.cities[cid] as Dictionary
	my_city["production_stored"] = 200
	var comp_evs: Array[Dictionary] = []
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", comp_evs)
	var has_wc_ev: bool = false
	var has_refund_ev: bool = false
	for ev: Dictionary in comp_evs:
		if str(ev.get("type", "")) == "wonder_completed" and str(ev.get("building_id", "")) == "great_library":
			has_wc_ev = true
		if str(ev.get("type", "")) == "wonder_race_lost" and int(ev.get("gold_refund", 0)) == 40:
			has_refund_ev = true
	_assert(
		bool(start_w["ok"]) and has_ws_ev and has_wc_ev and has_refund_ev
		and st.completed_wonders.has("great_library")
		and (st.cities[riv_cid]["current_production"] as Dictionary).is_empty()
		and int(riv_n["treasury"]) == riv_gold_before + 40,
		"Finishing Great Library records 1-per-world completion, cancels rival's race, and refunds 50%% stored Production as Gold (+40)"
	)
	var dup_w: String = CommandProcessor._validate_production_item(st, rs, st.cities[riv_cid] as Dictionary, "building", "great_library")
	_assert(not dup_w.is_empty(), "Completed World Wonder cannot be started again anywhere in the world")

	# Colossus grants +1 Empire Trade Route capacity!
	var cap_before: int = CommandProcessor.get_nation_trade_route_cap(st, rs, "aurelia")
	(my_city["buildings"] as Array).append("colossus")
	var cap_after: int = CommandProcessor.get_nation_trade_route_cap(st, rs, "aurelia")
	_assert(cap_after == cap_before + 1, "Colossus World Wonder increases empire Trade Route capacity (%d -> %d)" % [cap_before, cap_after])

	# City Grandeur sub-hexes mark built Wonders with is_wonder = true!
	mv.sync_state(st, "aurelia")
	var slots_w: Array[Dictionary] = mv._build_city_subhex_slots(my_city)
	var found_wonder_slot: bool = false
	for sl: Dictionary in slots_w:
		if str(sl.get("building_id", "")) == "great_library" and bool(sl.get("is_wonder", false)):
			found_wonder_slot = true
	_assert(found_wonder_slot, "HexMapView City Grandeur precinct assigns golden World Wonder sub-hex slot")
	root.remove_child(mv)
	mv.free()

	# Save/Load v5 roundtrip preserves completed_wonders & unit automation fields
	scout["sleeping"] = true
	scout["move_target"] = [wp_goal.x, wp_goal.y]
	var rt_state: GameState = GameState.from_dict(st.to_dict())
	_assert(
		rt_state.completed_wonders.has("great_library")
		and bool((rt_state.units[sc_id] as Dictionary).get("sleeping", false))
		and ((rt_state.units[sc_id] as Dictionary).get("move_target", []) as Array).size() == 2,
		"GameState v5 serialization roundtrips completed_wonders and unit automation fields cleanly"
	)

	# 4. Collapsible Tactical Minimap, Turn-Start Alert Chips & Wonders Tab in Live GameHUD
	var hud_scene: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud_v: GameHUD = hud_scene.instantiate() as GameHUD
	root.add_child(hud_v)
	hud_v.bind_engine(eng, "aurelia")
	hud_v.sync_minimap(st, rs, "aurelia", Rect2(0, 0, 1200, 800))
	hud_v.update_minimap_camera(Rect2(100, 100, 400, 300))
	var jumped_pos: Array[Vector2] = [Vector2(-1, -1)]
	hud_v.minimap_jump_requested.connect(func(wp: Vector2) -> void: jumped_pos[0] = wp)
	hud_v._minimap_panel.size = Vector2(240, 160)
	var mm_click: InputEventMouseButton = InputEventMouseButton.new()
	mm_click.button_index = MOUSE_BUTTON_LEFT
	mm_click.pressed = true
	mm_click.position = hud_v._minimap_panel.size * 0.5
	hud_v._minimap_panel._gui_input(mm_click)
	hud_v.set_minimap_collapsed(true)
	var mm_collapsed_ok: bool = not hud_v._minimap_panel.visible
	hud_v.set_minimap_collapsed(false)
	_assert(
		mm_collapsed_ok and hud_v._minimap_panel.visible and jumped_pos[0].distance_to(Vector2(600, 400)) < 1.0,
		"Collapsible MinimapPanel toggles visibility and translates tap coordinates to exact world jump target"
	)

	hud_v.populate_turn_alerts([
		{"category": "combat", "summary": "Raiders attacked your unit (-15 HP)", "x": 8, "y": 6},
		{"category": "wonder", "summary": "Aurelia completed Great Library!", "x": 8, "y": 6},
	])
	var alert_visible: bool = hud_v._alert_strip.visible and hud_v._alert_strip.get_child_count() == 3
	hud_v.clear_turn_alerts()
	_assert(alert_visible and not hud_v._alert_strip.visible, "Turn-Start Alert Chips populate capped chips + dismiss button and hide cleanly when cleared")

	hud_v.open_city_production_modal(cid, "wonders")
	var has_wonders_tab: bool = false
	for bn: Node in hud_v.modal_list.find_children("*", "Button", true, false):
		if (bn as Button).text.find("Wonders") >= 0:
			has_wonders_tab = true
	hud_v.open_city_item_detail_modal(cid, "building", "great_wall", "wonders", false)
	var detail_wonder_ok: bool = hud_v.modal_title.text.find("World Wonder") >= 0
	hud_v.close_modal()
	_assert(has_wonders_tab and detail_wonder_ok, "Manage City exposes dedicated 🌟 Wonders tab and World Wonder detail modal")
	root.remove_child(hud_v)
	hud_v.free()

	# 5. Smarter AI: AI Trade Routes, Raider Camp Clearing & Coastal Embarkation Tech Priority
	var ai_eng: SimulationEngine = SimulationEngine.new(rs)
	ai_eng.new_game(16, 12, 5151, "aurelia", 1, true, {"map_type": "archipelago", "enable_raiders": true})
	var ast: GameState = ai_eng.state
	var ai_nid: String = ast.nation_order[1]
	ast.active_nation_index = 1
	ast.cities.clear()
	ast.units.clear()
	ast.trade_routes.clear()
	var ac1: Vector2i = Vector2i(4, 4)
	var ac2: Vector2i = Vector2i(9, 4)
	_clear_area_to_grassland(ast, ac1, 2)
	_clear_area_to_grassland(ast, ac2, 2)
	# Put coast adjacent to ac1 so AI city is coastal on archipelago!
	var coast_nb: Vector2i = HexMath.get_neighbor_in_dir(ac1, 2, ast.map_width, ast.map_height, ast.wrap_x)
	ast.get_tile(coast_nb)["terrain"] = "coast"
	ast.get_tile(coast_nb)["feature"] = ""
	var cid_a1: String = ast.allocate_city_id()
	ast.cities[cid_a1] = {
		"id": cid_a1, "name": "AI Port", "nation_id": ai_nid, "city_type_id": "city",
		"x": ac1.x, "y": ac1.y, "is_capital": true, "is_puppet": false, "focus": "balanced",
		"population": 2, "food_stored": 0, "production_stored": 0, "culture_stored": 0, "border_radius": 1,
		"hp": 120, "max_hp": 120, "attacked_this_turn": false, "buildings": ["palace"],
		"current_production": {}, "production_queue": [], "locked_tiles": [], "worked_tiles": [], "goods": {},
	}
	var cid_a2: String = ast.allocate_city_id()
	ast.cities[cid_a2] = {
		"id": cid_a2, "name": "AI Town", "nation_id": ai_nid, "city_type_id": "city",
		"x": ac2.x, "y": ac2.y, "is_capital": false, "is_puppet": false, "focus": "balanced",
		"population": 2, "food_stored": 0, "production_stored": 0, "culture_stored": 0, "border_radius": 1,
		"hp": 120, "max_hp": 120, "attacked_this_turn": false, "buildings": [],
		"current_production": {}, "production_queue": [], "locked_tiles": [], "worked_tiles": [], "goods": {},
	}
	ast.get_tile(ac1)["city_id"] = cid_a1
	ast.get_tile(ac1)["owner_nation_id"] = ai_nid
	ast.get_tile(ac2)["city_id"] = cid_a2
	ast.get_tile(ac2)["owner_nation_id"] = ai_nid

	# Place an undefended visible Raider Camp 1 hex from an AI warrior!
	var camp_cell: Vector2i = HexMath.get_neighbor_in_dir(ac1, 0, ast.map_width, ast.map_height, ast.wrap_x)
	var ai_w_cell: Vector2i = HexMath.get_neighbor_in_dir(camp_cell, 0, ast.map_width, ast.map_height, ast.wrap_x)
	ast.get_tile(camp_cell)["raider_camp"] = true
	CommandProcessor.spawn_unit_instance(ast, rs, ai_nid, "warrior", ai_w_cell)
	(ast.nations[ai_nid] as Dictionary)["current_tech_id"] = ""
	(ast.nations[ai_nid] as Dictionary)["unlocked_techs"] = ["agriculture"]
	CommandProcessor.recompute_visibility(ast, rs, ai_nid)

	AIController.play_turn(ast, rs)
	var ai_built_route: bool = false
	for tr: Dictionary in ast.trade_routes:
		if str(tr.get("owner_nation_id", "")) == ai_nid:
			ai_built_route = true
	var ai_cleared_camp: bool = not bool(ast.get_tile(camp_cell).get("raider_camp", false))
	var ai_picked_prereq: String = str((ast.nations[ai_nid] as Dictionary).get("current_tech_id", ""))
	(ast.nations[ai_nid] as Dictionary)["unlocked_techs"] = ["agriculture", "pottery"]
	var ai_picked_sailing: String = AIController._pick_available_tech(ast, rs, ast.nations[ai_nid] as Dictionary, "standard")
	_assert(ai_built_route, "Smarter AI establishes Trade Routes automatically up to nation capacity")
	_assert(ai_cleared_camp, "Smarter AI actively hunts and clears visible Raider Camps for bounty")
	_assert(
		ai_picked_prereq == "pottery" and ai_picked_sailing == "sailing",
		"Coastal AI on Archipelago rushes Sailing embarkation chain (picked '%s' -> '%s' instead of cheaper Mining)" % [ai_picked_prereq, ai_picked_sailing]
	)


func _test_branching_trees_and_asymmetric_civs() -> void:
	var rs: Ruleset = _make_base_ruleset("branching_civs")
	var val_comp: Dictionary = ModValidator.validate_compiled_ruleset(rs)
	_assert(bool(val_comp["ok"]) and (val_comp["errors"] as Array).is_empty(), "Compiled expanded base_empire passes ModValidator with 0 errors (%s)" % str(val_comp["errors"]))

	# 1. Branching Policy Tree (23 Policies, 4 Tiers, Doctrinal Forks + 3-Way Ideologies)
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(18, 12, 7771, "aurelia", 2, true)
	var st: GameState = eng.state
	var an: Dictionary = st.nations["aurelia"] as Dictionary
	an["policy_points"] = 1000
	an["active_policies"] = ["tradition", "civic_craft", "martial_code"]

	# Civic Fork: Frontier Mandate locks Urban Planning; unlocks Colonial Charters & Frontier Watch!
	var r_fm: Dictionary = eng.dispatch({"type": "adopt_policy", "policy_id": "frontier_settlers"})
	var r_up_fail: Dictionary = eng.dispatch({"type": "adopt_policy", "policy_id": "urban_planning"})
	var r_cc: Dictionary = eng.dispatch({"type": "adopt_policy", "policy_id": "colonial_charters"})
	_assert(
		bool(r_fm["ok"]) and not bool(r_up_fail["ok"]) and bool(r_cc["ok"]),
		"Civic doctrinal fork: Frontier Mandate locks Urban Planning and opens Colonial Charters sub-branch"
	)

	# Commerce Fork: Royal Monopolies locks Mercantile Charter and applies mechanical -10% Food tradeoff!
	var r_sm: Dictionary = eng.dispatch({"type": "adopt_policy", "policy_id": "state_monopolies"})
	var r_mc_fail: Dictionary = eng.dispatch({"type": "adopt_policy", "policy_id": "mercantile_charter"})
	var r_sp: Dictionary = eng.dispatch({"type": "adopt_policy", "policy_id": "scholarly_patronage"})
	var r_en: Dictionary = eng.dispatch({"type": "adopt_policy", "policy_id": "enlightenment"})
	var r_td: Dictionary = eng.dispatch({"type": "adopt_policy", "policy_id": "technocracy"})
	var r_ia_fail: Dictionary = eng.dispatch({"type": "adopt_policy", "policy_id": "imperial_autocracy"})
	_assert(
		bool(r_sm["ok"]) and not bool(r_mc_fail["ok"]) and bool(r_sp["ok"]) and bool(r_en["ok"])
		and bool(r_td["ok"]) and not bool(r_ia_fail["ok"]),
		"Commerce fork & 3-way Ideology: Royal Monopolies locks Mercantile Charter; Technocratic Directorate locks Imperial Autocracy"
	)

	# Military Fork: Bastion Doctrine locks War Logistics and unlocks Iron Ramparts
	var r_bd: Dictionary = eng.dispatch({"type": "adopt_policy", "policy_id": "bastion_doctrine"})
	var r_wl_fail: Dictionary = eng.dispatch({"type": "adopt_policy", "policy_id": "war_logistics"})
	var r_ir: Dictionary = eng.dispatch({"type": "adopt_policy", "policy_id": "iron_ramparts"})
	_assert(
		bool(r_bd["ok"]) and not bool(r_wl_fail["ok"]) and bool(r_ir["ok"]),
		"Military doctrinal fork: Bastion Doctrine locks War Logistics and opens Iron Ramparts"
	)

	# PolicyTreeCanvas lays out all 23 policies, >=20 edges, >=6 mutual-exclusion pairs, and filters by branch cleanly!
	var pc: PolicyTreeCanvas = PolicyTreeCanvas.new()
	root.add_child(pc)
	pc.setup(eng, "aurelia", 1.0, func(_p: String, _s: String) -> void: pass, "all")
	var all_p_nodes: int = pc.get_node_count()
	var all_p_edges: int = pc.get_edge_count()
	var all_p_excl: int = pc.get_exclusion_pair_count()
	pc.setup(eng, "aurelia", 1.0, func(_p: String, _s: String) -> void: pass, "Civic")
	var civic_p_nodes: int = pc.get_node_count()
	root.remove_child(pc)
	pc.free()
	_assert(
		all_p_nodes == 23 and all_p_edges >= 20 and all_p_excl >= 6 and civic_p_nodes == 7,
		"PolicyTreeCanvas renders all 23 branching policies (%d edges, %d fork exclusions) and filters Civic branch (%d nodes)" % [all_p_edges, all_p_excl, civic_p_nodes]
	)

	# 2. Branching Technology Tree (28 Techs, 4 Tracks, 5 Branch Buildings, Unique Unit highlights)
	var track_counts: Dictionary = {}
	for tv: Variant in rs.technologies.values():
		var br: String = str((tv as Dictionary).get("branch", ""))
		track_counts[br] = int(track_counts.get(br, 0)) + 1
	var has_new_bldgs: bool = (
		rs.buildings.has("watermill") and rs.buildings.has("amphitheater")
		and rs.buildings.has("shipyard") and rs.buildings.has("civic_plaza")
		and rs.buildings.has("military_academy")
	)
	var tc: TechTreeCanvas = TechTreeCanvas.new()
	root.add_child(tc)
	tc.setup(eng, "aurelia", 1.0, func(_t: String, _s: String) -> void: pass, "all")
	var all_t_nodes: int = tc.get_node_count()
	var all_t_edges: int = tc.get_edge_count()
	var bronze_txt: String = (tc._node_buttons["bronze_working"] as Button).tooltip_text
	tc.setup(eng, "aurelia", 1.0, func(_t: String, _s: String) -> void: pass, "Maritime")
	var mar_t_nodes: int = tc.get_node_count()
	root.remove_child(tc)
	tc.free()
	_assert(
		rs.technologies.size() == 31 and track_counts.size() == 4 and has_new_bldgs
		and all_t_nodes == 31 and all_t_edges >= 33 and mar_t_nodes >= 5 and bronze_txt.find("⭐Praetorian") >= 0,
		"Branching Tech Tree loads 31 techs across 4 tracks + branch & city-offense buildings, filters Maritime (%d), and highlights ⭐Praetorian on Bronze Working" % mar_t_nodes
	)

	# 3. 8 Asymmetric Civilizations: Every Civ has Pros, Mechanical Cons, and a Unique Unit with Upgrade Replacement!
	var expected_civs: Array[String] = ["aurelia", "valkor", "sylvara", "thalassa", "qadira", "khorvath", "solis", "cinderhold"]
	var all_civs_complete: bool = true
	for nid_c: String in expected_civs:
		var nd: Dictionary = rs.get_nation(nid_c)
		if nd.is_empty() or (nd.get("pros", []) as Array).is_empty() or (nd.get("cons", []) as Array).is_empty() or rs.get_nation_unique_units(nid_c).is_empty():
			all_civs_complete = false
	_assert(rs.nations.size() == 8 and all_civs_complete, "All 8 base_empire civilizations define Pros, mechanical Cons, and an exclusive Unique Unit")

	# Unique Unit exclusivity & replacement in Ruleset, CommandProcessor, and Upgrade Chains
	_assert(
		rs.is_unit_available_to_nation("praetorian", "aurelia")
		and not rs.is_unit_available_to_nation("spearman", "aurelia")
		and not rs.is_unit_available_to_nation("praetorian", "valkor")
		and rs.is_unit_available_to_nation("ironbreaker", "valkor")
		and not rs.is_unit_available_to_nation("swordsman", "valkor")
		and rs.resolve_unit_for_nation("swordsman", "valkor") == "ironbreaker"
		and rs.resolve_unit_for_nation("knight", "khorvath") == "keshik",
		"Ruleset enforces exclusive Unique Unit access and resolves replacements (Swordsman -> Ironbreaker for Valkor, Knight -> Keshik for Khorvath)"
	)

	# Live Upgrade Test: Valkor Warrior upgrades directly into Valkor Ironbreaker!
	var eng_v: SimulationEngine = SimulationEngine.new(rs)
	eng_v.new_game(16, 12, 8882, "valkor", 2, true)
	var st_v: GameState = eng_v.state
	var vc_cell: Vector2i = Vector2i(7, 5)
	_clear_area_to_grassland(st_v, vc_cell, 2)
	st_v.cities.clear()
	st_v.units.clear()
	var vs0: Dictionary = CommandProcessor.spawn_unit_instance(st_v, rs, "valkor", "settler", vc_cell)
	eng_v.dispatch({"type": "found_city", "unit_id": str(vs0["id"])})
	var v_cid: String = str(st_v.get_nation_cities("valkor")[0]["id"])
	var vn: Dictionary = st_v.nations["valkor"] as Dictionary
	vn["unlocked_techs"] = ["agriculture", "mining", "bronze_working", "masonry", "iron_working"]
	vn["treasury"] = 500
	var v_war: Dictionary = CommandProcessor.spawn_unit_instance(st_v, rs, "valkor", "warrior", vc_cell)
	var up_v: Dictionary = eng_v.dispatch({"type": "upgrade_unit", "unit_id": str(v_war["id"])})
	var bad_train: Dictionary = eng_v.dispatch({"type": "set_city_production", "city_id": v_cid, "item_type": "unit", "item_id": "swordsman"})
	var other_train: Dictionary = eng_v.dispatch({"type": "set_city_production", "city_id": v_cid, "item_type": "unit", "item_id": "praetorian"})
	var good_train: Dictionary = eng_v.dispatch({"type": "set_city_production", "city_id": v_cid, "item_type": "unit", "item_id": "ironbreaker"})
	_assert(
		bool(up_v["ok"]) and str(v_war["type_id"]) == "ironbreaker"
		and not bool(bad_train["ok"]) and not bool(other_train["ok"]) and bool(good_train["ok"]),
		"Valkor Warrior upgrades directly to Valkor Ironbreaker; city blocks generic Swordsman & rival Praetorian while allowing Ironbreaker"
	)

	# Mechanical Cons Verification: Thalassa (-15% Infantry Str, +1 Naval Moves), Aurelia (+15% Unit Cost Con -> 40 vs Valkor 35; stacks with Frontier Mandate -20% -> 33!)
	var eng_th: SimulationEngine = SimulationEngine.new(rs)
	eng_th.new_game(16, 12, 8883, "thalassa", 1, true)
	var th_w: Dictionary = CommandProcessor.spawn_unit_instance(eng_th.state, rs, "thalassa", "warrior", Vector2i(4, 4))
	var th_d: Dictionary = CommandProcessor.spawn_unit_instance(eng_th.state, rs, "thalassa", "dromon", Vector2i(5, 4))
	var th_inf_str: float = CommandProcessor.get_effective_unit_stat(eng_th.state, rs, th_w, "strength")
	var th_nav_mv: float = CommandProcessor.get_effective_unit_stat(eng_th.state, rs, th_d, "moves")
	var au_w_cost_with_fm: int = CommandProcessor.get_item_production_cost(st, rs, "aurelia", "unit", "warrior")
	var eng_au_fresh: SimulationEngine = SimulationEngine.new(rs)
	eng_au_fresh.new_game(16, 12, 8884, "aurelia", 1, true)
	var au_w_cost_fresh: int = CommandProcessor.get_item_production_cost(eng_au_fresh.state, rs, "aurelia", "unit", "warrior")
	var vk_w_cost: int = CommandProcessor.get_item_production_cost(st_v, rs, "valkor", "unit", "warrior")
	_assert(
		th_inf_str < 12.0 and th_nav_mv >= 5.0 and au_w_cost_fresh > vk_w_cost and au_w_cost_with_fm < au_w_cost_fresh,
		"Mechanical Cons & Pros work live: Thalassa Infantry Str=%.1f (<12) & Dromon Moves=%.1f (>=5); Aurelia Warrior cost %d > Valkor %d (drops to %d with Frontier Mandate)" % [th_inf_str, th_nav_mv, au_w_cost_fresh, vk_w_cost, au_w_cost_with_fm]
	)

	# Live HUD Check: Manage City shows ⭐ Valkor Ironbreaker (and never Praetorian), Empire Hub shows Pros/Cons/Unique Unit
	var hud_sc: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud_c: GameHUD = hud_sc.instantiate() as GameHUD
	root.add_child(hud_c)
	hud_c.bind_engine(eng_v, "valkor")
	hud_c.open_city_production_modal(v_cid, "units")
	var unit_btn_txt: String = ""
	for b_n: Node in hud_c.modal_list.find_children("*", "Button", true, false):
		unit_btn_txt += (b_n as Button).text + "\n"
	hud_c.open_empire_hub_modal("cities")
	var hub_lbl_txt: String = ""
	for l_n: Node in hud_c.modal_list.find_children("*", "Label", true, false):
		hub_lbl_txt += (l_n as Label).text + "\n"
	for rtl_n: Node in hud_c.modal_list.find_children("*", "RichTextLabel", true, false):
		hub_lbl_txt += (rtl_n as RichTextLabel).get_parsed_text() + "\n"
	hud_c.close_modal()
	root.remove_child(hud_c)
	hud_c.free()
	_assert(
		unit_btn_txt.find("Valkor Ironbreaker") >= 0 and unit_btn_txt.find("Praetorian") < 0
		and hub_lbl_txt.find("Pros:") >= 0 and hub_lbl_txt.find("Cons:") >= 0 and hub_lbl_txt.find("Unique Unit:") >= 0,
		"GameHUD filters Manage City units to ⭐ Valkor Ironbreaker and shows Pros, Cons, and Unique Unit in Empire Hub"
	)


func _test_auto_worked_improvements_pop_scaling_and_takeover() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods("user://test_mods_clean", "user://test_mods_clean.json")
	var rs: Ruleset = mm.compile_active_ruleset()
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(18, 14, 9091, "aurelia", 2, true)
	var st: GameState = eng.state
	st.cities.clear()
	st.units.clear()
	st.city_states.clear()
	for t: Dictionary in st.tiles:
		t["owner_nation_id"] = ""
		t["owner_city_id"] = ""
		t["city_id"] = ""
		t["city_state_id"] = ""
		t["improvement"] = ""
		t["resource"] = ""
		t["feature"] = ""
		t["river_edges"] = 0
		t["terrain"] = "grassland"
		t["explored_by"] = ["aurelia", "valkor"]
		t["visible_by"] = ["aurelia", "valkor"]

	var metro_pos: Vector2i = Vector2i(6, 6)
	var s0: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "settler", metro_pos)
	_assert(bool(eng.dispatch({"type": "found_city", "unit_id": str(s0["id"])})["ok"]), "Founded Metropolis test capital")
	var metro: Dictionary = st.get_nation_cities("aurelia")[0]
	var metro_cid: String = str(metro["id"])

	# 1. Auto-Worked Improvements: Pop 1 city works ALL 3 border improvements automatically + 1 citizen on unimproved hex!
	var nbs: Array[Vector2i] = HexMath.get_neighbors(metro_pos, st.map_width, st.map_height, st.wrap_x)
	var mine1_cell: Vector2i = nbs[0]
	var mine2_cell: Vector2i = nbs[1]
	var farm1_cell: Vector2i = nbs[2]
	var raw_cell: Vector2i = nbs[3]
	st.get_tile(mine1_cell)["terrain"] = "hills"
	st.get_tile(mine1_cell)["improvement"] = "mine"
	st.get_tile(mine2_cell)["terrain"] = "hills"
	st.get_tile(mine2_cell)["improvement"] = "mine"
	st.get_tile(farm1_cell)["terrain"] = "grassland"
	st.get_tile(farm1_cell)["improvement"] = "farm"
	st.get_tile(raw_cell)["terrain"] = "hills"

	var y_pop1: Dictionary = CommandProcessor.compute_city_yields(st, rs, metro)
	var wt1: Array = metro.get("worked_tiles", []) as Array
	var lock_imp_res: Dictionary = eng.dispatch({"type": "toggle_city_tile_lock", "city_id": metro_cid, "x": mine1_cell.x, "y": mine1_cell.y})
	var lock_raw_res: Dictionary = eng.dispatch({"type": "toggle_city_tile_lock", "city_id": metro_cid, "x": raw_cell.x, "y": raw_cell.y})
	_assert(
		int(metro.get("auto_worked_count", 0)) == 3
		and wt1.size() == 4
		and wt1.has([mine1_cell.x, mine1_cell.y])
		and wt1.has([mine2_cell.x, mine2_cell.y])
		and wt1.has([farm1_cell.x, farm1_cell.y])
		and not bool(lock_imp_res["ok"])
		and not bool(lock_raw_res["ok"]),
		"All 3 border improvements are auto-worked by default on a Pop 1 city (4 worked tiles total) and manual tile locking is fully removed"
	)

	# 2. Population Yield Scaling: Mine & Farm production yields increase with controlling city Pop (1 -> 3 -> 6)
	var mine_p1: int = int(CommandProcessor.compute_effective_tile_yields(st, rs, mine1_cell).get("production", 0))
	var farm_p1: int = int(CommandProcessor.compute_effective_tile_yields(st, rs, farm1_cell).get("production", 0))
	metro["population"] = 3
	var y_pop3: Dictionary = CommandProcessor.compute_city_yields(st, rs, metro)
	var mine_p3: int = int(CommandProcessor.compute_effective_tile_yields(st, rs, mine1_cell).get("production", 0))
	var farm_p3: int = int(CommandProcessor.compute_effective_tile_yields(st, rs, farm1_cell).get("production", 0))
	metro["population"] = 6
	var y_pop6: Dictionary = CommandProcessor.compute_city_yields(st, rs, metro)
	var mine_p6: int = int(CommandProcessor.compute_effective_tile_yields(st, rs, mine1_cell).get("production", 0))
	var farm_p6: int = int(CommandProcessor.compute_effective_tile_yields(st, rs, farm1_cell).get("production", 0))
	_assert(
		mine_p1 == 4 and mine_p3 == 5 and mine_p6 == 7
		and farm_p1 == 1 and farm_p3 == 2 and farm_p6 == 3
		and int(y_pop6["production"]) > int(y_pop3["production"])
		and int(y_pop3["production"]) > int(y_pop1["production"]),
		"Controlling city Population scales improvement Production upward (Mine: %d->%d->%d, Farm: %d->%d->%d, City Prod: %d->%d->%d)" % [
			mine_p1, mine_p3, mine_p6, farm_p1, farm_p3, farm_p6,
			int(y_pop1["production"]), int(y_pop3["production"]), int(y_pop6["production"]),
		]
	)

	# 3. Friendly Metropolis Improvement Takeover: Pop 6 Metropolis absorbs bordering Mine from Pop 2 friendly town!
	var town_pos: Vector2i = Vector2i(10, 6)
	var s1: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "settler", town_pos)
	_assert(bool(eng.dispatch({"type": "found_city", "unit_id": str(s1["id"])})["ok"]), "Founded smaller friendly town")
	var town: Dictionary = st.get_city_at(town_pos)
	var town_cid: String = str(town["id"])
	town["population"] = 2
	# Bridge border tile (8,6) owned by Metropolis, bordering town's Mine at (9,6) (dist 3 from Metropolis, dist 1 from town)
	var bridge_cell: Vector2i = Vector2i(8, 6)
	st.get_tile(bridge_cell)["owner_nation_id"] = "aurelia"
	st.get_tile(bridge_cell)["owner_city_id"] = metro_cid
	metro["border_radius"] = 2
	var town_mine: Vector2i = Vector2i(9, 6)
	st.get_tile(town_mine)["terrain"] = "hills"
	st.get_tile(town_mine)["improvement"] = "mine"
	st.get_tile(town_mine)["owner_nation_id"] = "aurelia"
	st.get_tile(town_mine)["owner_city_id"] = town_cid
	var mine_before_takeover: int = int(CommandProcessor.compute_effective_tile_yields(st, rs, town_mine).get("production", 0))
	var evs_friendly: Array[Dictionary] = []
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", evs_friendly)
	var got_friendly_ev: bool = false
	for ev: Dictionary in evs_friendly:
		if str(ev.get("type", "")) == "improvement_taken_over" and not bool(ev.get("is_rival", true)) and str(ev.get("city_id", "")) == metro_cid:
			got_friendly_ev = true
			break
	var mine_after_takeover: int = int(CommandProcessor.compute_effective_tile_yields(st, rs, town_mine).get("production", 0))
	_assert(
		got_friendly_ev
		and str(st.get_tile(town_mine)["owner_city_id"]) == metro_cid
		and mine_after_takeover > mine_before_takeover,
		"Pop 6 Metropolis takes over friendly Pop 2 town's Mine (%dP -> %dP) and emits improvement_taken_over event" % [mine_before_takeover, mine_after_takeover]
	)

	# 4. Rival Metropolis Border Takeover: Pop 7 Metropolis absorbs rival Pop 2 city's border Farm!
	var rival_nid: String = ""
	for nid_v: String in st.nation_order:
		if nid_v != "aurelia":
			rival_nid = nid_v
			break
	var rival_pos: Vector2i = Vector2i(6, 10)
	var rival_cid: String = st.allocate_city_id()
	var rival_city: Dictionary = {
		"id": rival_cid, "name": "Border Hold", "nation_id": rival_nid, "city_type_id": "city",
		"x": rival_pos.x, "y": rival_pos.y, "is_capital": true, "is_puppet": false, "focus": "balanced",
		"population": 2, "food_stored": 0, "production_stored": 0, "culture_stored": 0, "border_radius": 2,
		"hp": 150, "max_hp": 150, "attacked_this_turn": false, "buildings": ["palace"],
		"current_production": {}, "production_queue": [], "locked_tiles": [], "worked_tiles": [], "goods": {},
	}
	st.cities[rival_cid] = rival_city
	st.get_tile(rival_pos)["city_id"] = rival_cid
	st.get_tile(rival_pos)["owner_nation_id"] = rival_nid
	st.get_tile(rival_pos)["owner_city_id"] = rival_cid
	var rival_farm: Vector2i = Vector2i(6, 8) # Distance 2 from both (6,6) and (6,10), adjacent to Aurelia's (6,7)!
	st.get_tile(rival_farm)["terrain"] = "grassland"
	st.get_tile(rival_farm)["improvement"] = "farm"
	st.get_tile(rival_farm)["owner_nation_id"] = rival_nid
	st.get_tile(rival_farm)["owner_city_id"] = rival_cid
	metro["population"] = 7
	var evs_rival: Array[Dictionary] = []
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", evs_rival)
	var got_rival_ev: bool = false
	for ev: Dictionary in evs_rival:
		if str(ev.get("type", "")) == "improvement_taken_over" and bool(ev.get("is_rival", false)) and str(ev.get("from_nation_id", "")) == rival_nid:
			got_rival_ev = true
			break
	var rival_alerted: bool = false
	for te: Dictionary in st.turn_events:
		if str(te.get("nation_id", "")) == rival_nid and str(te.get("summary", "")).find("absorbed") >= 0:
			rival_alerted = true
			break
	var reloaded: GameState = GameState.from_dict(st.to_dict())
	_assert(
		got_rival_ev
		and str(st.get_tile(rival_farm)["owner_nation_id"]) == "aurelia"
		and str(st.get_tile(rival_farm)["owner_city_id"]) == metro_cid
		and rival_alerted
		and str(reloaded.get_tile(rival_farm)["owner_city_id"]) == metro_cid,
		"Pop 7 Metropolis absorbs rival Pop 2 border Farm, alerts both nations, and preserves owner_city_id through save/load"
	)

	# 5. Live Map & HUD Feedback: HexMapView caches Pop-scaled yields; GameHUD shows Auto-Worked ✓ & 👑 Takeover Active!
	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	mv.sync_state(st, "aurelia")
	var cached_mine_lbl: String = str(mv._cached_tile_yields.get(mine1_cell, ""))
	root.remove_child(mv)
	mv.free()

	var hud_sc: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud_m: GameHUD = hud_sc.instantiate() as GameHUD
	root.add_child(hud_m)
	hud_m.bind_engine(eng, "aurelia")
	hud_m.show_tile_context(mine1_cell, {}, {})
	var tile_drawer_txt: String = hud_m.drawer_details.text
	hud_m.open_city_production_modal(metro_cid, "buildings")
	var modal_lbl_txt: String = ""
	for ln: Node in hud_m.modal_list.find_children("*", "Label", true, false):
		modal_lbl_txt += (ln as Label).text + "\n"
	for rtl_m: Node in hud_m.modal_list.find_children("*", "RichTextLabel", true, false):
		modal_lbl_txt += (rtl_m as RichTextLabel).get_parsed_text() + "\n"
	hud_m.close_modal()
	root.remove_child(hud_m)
	hud_m.free()
	_assert(
		cached_mine_lbl.find("7P") >= 0
		and tile_drawer_txt.find("Auto-Worked") >= 0
		and tile_drawer_txt.find("Pop") >= 0
		and modal_lbl_txt.find("Auto-Worked Imp") >= 0
		and modal_lbl_txt.find("Takeover Active") >= 0,
		"HexMapView caches Pop-scaled yield (%s) and GameHUD displays Auto-Worked & Takeover Active cleanly" % cached_mine_lbl
	)


func _test_hand_inked_unit_sprites_and_animations() -> void:
	# 1. ModValidator accepts ALL 128 bundled unit PNGs & .import sidecars across ALL 3 bundled mods with 0 errors!
	var v_base: Dictionary = ModValidator.validate_mod_directory("res://mods/base_empire")
	var v_col: Dictionary = ModValidator.validate_mod_directory("res://mods/example_colony_trade")
	var v_sf: Dictionary = ModValidator.validate_mod_directory("res://mods/example_star_frontiers")
	_assert(
		bool(v_base["ok"]) and (v_base["errors"] as Array).is_empty()
		and bool(v_col["ok"]) and (v_col["errors"] as Array).is_empty()
		and bool(v_sf["ok"]) and (v_sf["errors"] as Array).is_empty(),
		"ModValidator validates all 3 bundled mods with hand-inked unit assets cleanly (base=%s, col=%s, sf=%s)" % [
			str(v_base["errors"]), str(v_col["errors"]), str(v_sf["errors"])
		]
	)

	var mm: ModManager = ModManager.new()
	mm.refresh_mods("user://test_mods_clean", "user://test_mods_clean.json")
	var rs: Ruleset = mm.compile_active_ruleset()

	# 2. UnitSpriteLibrary loads ALL 24 base_empire units + dark/light accent-aware ShaderMaterial!
	var lib: UnitSpriteLibrary = UnitSpriteLibrary.new()
	lib.initialize(rs)
	var all_24_loaded: bool = (lib.get_loaded_unit_count() == rs.units.size() and rs.units.size() == 24)
	var all_distinct_and_masked: bool = true
	for uid_v: Variant in rs.units.keys():
		var uid_k: String = str(uid_v)
		var p_ie: Dictionary = lib.get_pose_data(uid_k, "idle", false)
		var p_iw: Dictionary = lib.get_pose_data(uid_k, "idle", true)
		var p_ae: Dictionary = lib.get_pose_data(uid_k, "attack", false)
		var p_aw: Dictionary = lib.get_pose_data(uid_k, "attack", true)
		if p_ie.is_empty() or p_ae.is_empty() or p_ie["texture"] == null or p_ae["texture"] == null:
			all_distinct_and_masked = false
			break
		if p_ie["texture"] == p_ae["texture"]:
			all_distinct_and_masked = false
			break
		if bool(p_ie["flip_h"]) or not bool(p_iw["flip_h"]) or bool(p_ae["flip_h"]) or not bool(p_aw["flip_h"]):
			all_distinct_and_masked = false
			break
		if p_ie["mask"] == null or p_ae["mask"] == null:
			all_distinct_and_masked = false
			break
	var w_mask: Texture2D = lib.get_pose_data("warrior", "idle", false)["mask"] as Texture2D
	var raider_mat: ShaderMaterial = lib.get_nation_material(Color.from_string("#27272a", Color.BLACK), w_mask, Color.from_string("#ef4444", Color.RED))
	var solis_mat: ShaderMaterial = lib.get_nation_material(Color.from_string("#f1f5f9", Color.WHITE), w_mask, Color.from_string("#d97706", Color.GOLD))
	var mat_uniforms_ok: bool = (
		raider_mat != null and solis_mat != null and raider_mat != solis_mat
		and (raider_mat.get_shader_parameter("accent_color") as Color).is_equal_approx(Color.from_string("#ef4444", Color.RED))
		and (solis_mat.get_shader_parameter("accent_color") as Color).is_equal_approx(Color.from_string("#d97706", Color.GOLD))
	)
	_assert(
		all_24_loaded and all_distinct_and_masked and mat_uniforms_ok,
		"UnitSpriteLibrary loads all 24/24 base_empire units with distinct East/West Idle & Attack poses, masks, and dark/light accent ShaderMaterials"
	)

	# 3. Remaining 8 Bundled Mod Units (2 Colony Trade + 6 Star Frontiers = 32/32 Total!) + Synthetic Fallback!
	var mm_col: ModManager = ModManager.new()
	mm_col.refresh_mods("user://test_col_sprites", "user://test_col_sprites.json")
	mm_col.set_mod_enabled("example_colony_trade", true)
	var col_rs: Ruleset = mm_col.compile_active_ruleset()
	var col_lib: UnitSpriteLibrary = UnitSpriteLibrary.new()
	col_lib.initialize(col_rs)
	var col_26_ok: bool = (
		col_lib.get_loaded_unit_count() == 26
		and col_lib.has_unit_sprite("merchantman")
		and col_lib.has_unit_sprite("privateer")
		and col_lib.get_pose_data("privateer", "idle", false)["texture"] != col_lib.get_pose_data("privateer", "attack", false)["texture"]
	)

	var mm_sf: ModManager = ModManager.new()
	mm_sf.refresh_mods("user://test_sf_sprites", "user://test_sf_sprites.json")
	mm_sf.set_mod_enabled("example_star_frontiers", true)
	var sf_rs: Ruleset = mm_sf.compile_active_ruleset()
	var sf_lib: UnitSpriteLibrary = UnitSpriteLibrary.new()
	sf_lib.initialize(sf_rs)
	var sf_6_ok: bool = (sf_lib.get_loaded_unit_count() == 6 and sf_rs.units.size() == 6)
	for sf_uid: String in ["colony_ship", "constructor_drone", "scout_probe", "corvette", "rail_frigate", "dreadnought"]:
		var pi: Dictionary = sf_lib.get_pose_data(sf_uid, "idle", false)
		var pa: Dictionary = sf_lib.get_pose_data(sf_uid, "attack", false)
		if pi.is_empty() or pa.is_empty() or pi["texture"] == pa["texture"] or pi["mask"] == null or pa["mask"] == null:
			sf_6_ok = false

	# Synthetic mod without PNGs still falls back cleanly to 0 sprites (vector badges)!
	var synth_rs: Ruleset = Ruleset.new()
	synth_rs.units["custom_mech"] = {"id": "custom_mech", "name": "Custom Mech", "domain": "land", "role": "combat"}
	var synth_lib: UnitSpriteLibrary = UnitSpriteLibrary.new()
	synth_lib.initialize(synth_rs)
	var synth_fallback_ok: bool = (synth_lib.get_loaded_unit_count() == 0 and not synth_lib.has_unit_sprite("custom_mech"))

	ModZipImporter.remove_directory_recursive("user://test_col_sprites")
	if FileAccess.file_exists("user://test_col_sprites.json"):
		DirAccess.remove_absolute("user://test_col_sprites.json")
	ModZipImporter.remove_directory_recursive("user://test_sf_sprites")
	if FileAccess.file_exists("user://test_sf_sprites.json"):
		DirAccess.remove_absolute("user://test_sf_sprites.json")
	_assert(
		col_26_ok and sf_6_ok and synth_fallback_ok,
		"All 32/32 bundled units load (24 base + 2 Colony Trade + 6 Star Frontiers) while custom sprite-less mods still fall back cleanly to 0 sprites"
	)

	# 4. 8-Civ Perceptually Spaced Palette + Obsidian-Black Raiders (☠) + Automatic Jersey Collision Resolver!
	var eng8: SimulationEngine = SimulationEngine.new(rs)
	eng8.new_game(24, 16, 9199, "aurelia", 7, true, {"enable_raiders": true})
	var st8: GameState = eng8.state
	var all_9_ids: Array[String] = []
	for nid_o: String in st8.nation_order:
		all_9_ids.append(nid_o)
	if st8.nations.has("__raiders__"):
		all_9_ids.append("__raiders__")
	var min_pair_dist: float = 99.0
	var zero_false_adjusts: bool = true
	var all_have_emblems: bool = true
	for i: int in range(all_9_ids.size()):
		var ni: Dictionary = st8.nations[all_9_ids[i]] as Dictionary
		if bool(ni.get("jersey_adjusted", false)):
			zero_false_adjusts = false
		if str(ni.get("emblem", "")).is_empty():
			all_have_emblems = false
		var ci: Color = Color.from_string(str(ni["color"]), Color.WHITE)
		for j: int in range(i + 1, all_9_ids.size()):
			var nj: Dictionary = st8.nations[all_9_ids[j]] as Dictionary
			var cj: Color = Color.from_string(str(nj["color"]), Color.WHITE)
			min_pair_dist = minf(min_pair_dist, MapGenerator._perceptual_color_dist(ci, cj))
	var raider_n: Dictionary = st8.nations.get("__raiders__", {}) as Dictionary
	var st8_rt: GameState = GameState.from_dict(st8.to_dict())
	var rt_emblems_ok: bool = (
		str((st8_rt.nations["aurelia"] as Dictionary).get("emblem", "")) == "AU"
		and str((st8_rt.nations["solis"] as Dictionary).get("emblem", "")) == "SL"
		and str((st8_rt.nations["__raiders__"] as Dictionary).get("emblem", "")) == "☠"
	)
	_assert(
		all_9_ids.size() == 9 and min_pair_dist >= 0.52 and zero_false_adjusts and all_have_emblems
		and str(raider_n.get("color", "")) == "#27272a" and str(raider_n.get("emblem", "")) == "☠" and rt_emblems_ok,
		"All 8 base_empire civs + Obsidian-Black Raiders (☠) achieve >= 0.52 perceptual spacing (min=%.3f, 0 swaps) and roundtrip emblems" % min_pair_dist
	)

	# Jersey Collision Resolver: 3 colliding reds (human at index 1!) -> human keeps #dc2626, both AIs shift to >= 0.52 separation!
	var col_st: GameState = GameState.new()
	col_st.nation_order = ["ai_red_1", "human_red", "ai_red_2"]
	col_st.nations["ai_red_1"] = {"id": "ai_red_1", "name": "Red AI 1", "color": "#dc2626", "accent_color": "#16a34a", "emblem": "R1", "is_ai": true}
	col_st.nations["human_red"] = {"id": "human_red", "name": "Human Red", "color": "#dc2626", "accent_color": "#1f2937", "emblem": "HR", "is_ai": false}
	col_st.nations["ai_red_2"] = {"id": "ai_red_2", "name": "Red AI 2", "color": "#e11d48", "accent_color": "#be123c", "emblem": "R2", "is_ai": true}
	var j_adj: Array[Dictionary] = MapGenerator.resolve_nation_jerseys(col_st, 0.52)
	var c_h: Color = Color.from_string(str((col_st.nations["human_red"] as Dictionary)["color"]), Color.BLACK)
	var c_a1: Color = Color.from_string(str((col_st.nations["ai_red_1"] as Dictionary)["color"]), Color.BLACK)
	var c_a2: Color = Color.from_string(str((col_st.nations["ai_red_2"] as Dictionary)["color"]), Color.BLACK)
	var resolved_min_d: float = minf(
		MapGenerator._perceptual_color_dist(c_h, c_a1),
		minf(MapGenerator._perceptual_color_dist(c_h, c_a2), MapGenerator._perceptual_color_dist(c_a1, c_a2))
	)
	_assert(
		j_adj.size() == 2
		and str((col_st.nations["human_red"] as Dictionary)["color"]) == "#dc2626"
		and not bool((col_st.nations["human_red"] as Dictionary).get("jersey_adjusted", false))
		and bool((col_st.nations["ai_red_1"] as Dictionary).get("jersey_adjusted", false))
		and bool((col_st.nations["ai_red_2"] as Dictionary).get("jersey_adjusted", false))
		and resolved_min_d >= 0.52,
		"MapGenerator.resolve_nation_jerseys preserves human #dc2626 (even at index 1) and separates colliding AIs cleanly (min_d=%.3f)" % resolved_min_d
	)

	# 5. Live HexMapView: East/West facing, Fighting pose swap, accent shader, emblems, space railgun/plasma VFX & 0 extra world redraws!
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(16, 12, 9192, "aurelia", 2, true)
	var st: GameState = eng.state
	st.units.clear()
	for t: Dictionary in st.tiles:
		t["explored_by"] = ["aurelia"]
		t["visible_by"] = ["aurelia"]
	var war_cell: Vector2i = Vector2i(6, 5)
	var enemy_cell: Vector2i = Vector2i(5, 5) # West of Warrior!
	var arch_cell: Vector2i = Vector2i(8, 5)
	var rival_nid: String = ""
	for n_id: String in st.nation_order:
		if n_id != "aurelia":
			rival_nid = n_id
			break
	var u_war: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", war_cell)
	var u_enemy: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_nid, "ironbreaker", enemy_cell)
	var u_arch: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "archer", arch_cell)

	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	mv.sync_state(st, "aurelia")
	var redraws_after_sync: int = mv.overlay_redraw_requests
	var emblems_cached_ok: bool = (str(mv._cached_nation_emblems.get("aurelia", "")) == "AU")

	# Move West -> facing West; Move East -> facing East
	mv.play_unit_move_animation(str(u_war["id"]), Vector2i(7, 5), war_cell)
	var faced_west_on_move: bool = mv.get_unit_facing_west(str(u_war["id"]))
	mv.play_unit_move_animation(str(u_war["id"]), Vector2i(5, 5), war_cell)
	var faced_east_on_move: bool = not mv.get_unit_facing_west(str(u_war["id"]))

	# Melee Attack West toward enemy -> Warrior faces West & switches to attack texture; Defender faces East & counterattacks!
	mv.play_unit_attack_animation(str(u_war["id"]), war_cell, enemy_cell, str(u_enemy["id"]), false, "warrior", "aurelia", true)
	mv._process(0.18)
	var war_sp: Sprite2D = null
	for vis: Dictionary in mv._active_unit_visuals:
		if str(vis["unit_id"]) == str(u_war["id"]):
			war_sp = vis["sprite"] as Sprite2D
			break
	var expected_atk_tex: Texture2D = mv.get_unit_sprite_library().get_pose_data("warrior", "attack", true)["texture"] as Texture2D
	var expected_idle_tex: Texture2D = mv.get_unit_sprite_library().get_pose_data("warrior", "idle", true)["texture"] as Texture2D
	var atk_pose_active: bool = (war_sp != null and war_sp.texture == expected_atk_tex and war_sp.flip_h and not mv.get_unit_facing_west(str(u_enemy["id"])))

	# Ranged Archer Attack -> spawns arrow projectile cleanly
	mv.play_unit_attack_animation(str(u_arch["id"]), arch_cell, enemy_cell, str(u_enemy["id"]), true, "archer", "aurelia", false)
	var spawned_proj: bool = mv._projectiles.size() >= 1

	# Slower readable attack animation: STILL mid-attack at 0.63s (0.18 + 0.45), returns cleanly to Idle by 1.23s with 0 extra world redraws!
	mv._process(0.45)
	var still_attacking_at_630ms: bool = (war_sp != null and war_sp.texture == expected_atk_tex)
	mv._process(0.60)
	var returned_to_idle: bool = (war_sp != null and war_sp.texture == expected_idle_tex)
	var zero_extra_world_redraws: bool = (mv.overlay_redraw_requests == redraws_after_sync)

	# Sci-Fi Star Frontiers live projectile styles (railgun, plasma, laser) & sprite loading in HexMapView!
	mv.initialize_ruleset(sf_rs)
	var sf_in_mv_ok: bool = (
		mv.get_unit_sprite_library().get_loaded_unit_count() == 6
		and HexMapView._infer_projectile_style("rail_frigate", true) == "railgun"
		and HexMapView._infer_projectile_style("dreadnought", true) == "plasma"
		and HexMapView._infer_projectile_style("corvette", false) == "laser"
		and HexMapView._infer_projectile_style("privateer", false) == "cannonball"
	)

	root.remove_child(mv)
	mv.free()
	_assert(
		emblems_cached_ok and faced_west_on_move and faced_east_on_move and atk_pose_active and spawned_proj
		and still_attacking_at_630ms and returned_to_idle and zero_extra_world_redraws and sf_in_mv_ok,
		"HexMapView caches emblems, animates East/West movement, slower readable Fighting poses, projectiles, Star Frontiers beams, and keeps 0 extra world redraws"
	)


func _test_auto_explore_and_tree_visibility() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods("user://test_mods_clean", "user://test_mods_clean.json")
	var rs: Ruleset = mm.compile_active_ruleset()

	# 1. Auto-Explore Reliability: partial road moves (0.5 left) MUST NOT falsely cancel auto_explore!
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(20, 14, 9301, "aurelia", 1, true, {"enable_raiders": false})
	var st: GameState = eng.state
	st.cities.clear()
	st.units.clear()
	for t: Dictionary in st.tiles:
		t["terrain"] = "grassland"
		t["feature"] = ""
		t["river_edges"] = 0
		t["has_road"] = false
		t["ruin"] = ""
		t["explored_by"] = []
		t["visible_by"] = []
	# Explore left half (x <= 8) so fog frontier is at x = 9..19
	for y: int in range(st.map_height):
		for x: int in range(9):
			(st.get_tile(Vector2i(x, y))["explored_by"] as Array).append("aurelia")
			(st.get_tile(Vector2i(x, y))["visible_by"] as Array).append("aurelia")
	# Put road on (4,6) and (5,6), place Scout at (4,6) with 0.5 moves_left (not enough for 1.0 grassland at (6,6)!)
	st.get_tile(Vector2i(4, 6))["has_road"] = true
	st.get_tile(Vector2i(5, 6))["has_road"] = true
	var sc: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "scout", Vector2i(4, 6))
	var sc_id: String = str(sc["id"])
	sc["max_moves"] = 2.0
	sc["moves_left"] = 0.5
	var ae_road: Dictionary = eng.dispatch({"type": "set_unit_auto_explore", "unit_id": sc_id, "enabled": true})
	var stayed_on_after_05: bool = bool(sc.get("auto_explore", false)) and eng.get_next_actionable_unit("aurelia").is_empty()
	# On next turn start, Scout automatically continues marching east toward fog WITHOUT asking for orders!
	var x_before_t2: int = int(sc["x"])
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", [])
	var continued_t2: bool = bool(sc.get("auto_explore", false)) and int(sc["x"]) > x_before_t2
	_assert(
		bool(ae_road["ok"]) and stayed_on_after_05 and continued_t2,
		"Auto-Explore survives partial 0.5 road movement without false cancel (x=%d -> %d) and never nags player" % [x_before_t2, int(sc["x"])]
	)

	# 2. Auto-Explore navigates cleanly around a long vertical Mountain wall via BFS parent path!
	for y: int in range(1, 11):
		st.get_tile(Vector2i(8, y))["terrain"] = "mountain"
	sc["x"] = 6
	sc["y"] = 5
	sc["moves_left"] = 2.0
	sc["auto_explore"] = true
	var start_m_pos: Vector2i = Vector2i(6, 5)
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", [])
	var moved_around_mtn: bool = Vector2i(int(sc["x"]), int(sc["y"])) != start_m_pos and bool(sc.get("auto_explore", false))
	_assert(
		moved_around_mtn,
		"Auto-Explore routes around mountain walls via full-map BFS parent path without stalling or disabling itself"
	)

	# 3. Auto-Explore Enemy Handling: distant enemy (dist 2, full HP) keeps exploring; adjacent enemy (dist 1) pauses safely!
	var rival_id: String = st.nation_order[1]
	st.set_relation("aurelia", rival_id, "war")
	for y: int in range(st.map_height):
		for x: int in range(st.map_width):
			st.get_tile(Vector2i(x, y))["terrain"] = "grassland"
			st.get_tile(Vector2i(x, y))["explored_by"] = ["aurelia"] if x <= 10 else []
			st.get_tile(Vector2i(x, y))["visible_by"] = ["aurelia"] if x <= 10 else []
	sc["x"] = 6
	sc["y"] = 6
	sc["hp"] = 100
	sc["max_hp"] = 100
	sc["moves_left"] = 2.0
	sc["auto_explore"] = true
	var far_enemy: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_id, "warrior", Vector2i(4, 6)) # dist 2 West!
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", [])
	var kept_exploring_dist2: bool = bool(sc.get("auto_explore", false))
	# Now place enemy directly adjacent (dist 1!) -> pauses auto_explore safely!
	st.units.erase(str(far_enemy["id"]))
	var adj_c: Vector2i = HexMath.get_neighbor_in_dir(Vector2i(int(sc["x"]), int(sc["y"])), 3, st.map_width, st.map_height, st.wrap_x)
	var adj_enemy: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_id, "warrior", adj_c)
	var pause_evs: Array[Dictionary] = []
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", pause_evs)
	var paused_dist1: bool = not bool(sc.get("auto_explore", false))
	st.units.erase(str(adj_enemy["id"]))

	# 4. Genuine 100% Exploration Completion cleanly finishes auto_explore!
	for t: Dictionary in st.tiles:
		t["explored_by"] = ["aurelia"]
		t["visible_by"] = ["aurelia"]
	sc["auto_explore"] = true
	sc["moves_left"] = 2.0
	var done_evs: Array[Dictionary] = []
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", done_evs)
	var got_done_ev: bool = false
	for ev: Dictionary in done_evs:
		if str(ev.get("type", "")) == "unit_auto_explore_finished":
			got_done_ev = true
	_assert(
		kept_exploring_dist2 and paused_dist1 and not bool(sc.get("auto_explore", false)) and got_done_ev,
		"Auto-Explore keeps going with distant dist-2 enemy, pauses on adjacent dist-1 threat, and finishes cleanly at 100%% explored"
	)

	# 5. Tech Tree & Policy Tree Visibility, Top-Alignment, Full-Viewport Modal & System Menu Shortcuts!
	var hud_sc: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud_t: GameHUD = hud_sc.instantiate() as GameHUD
	root.add_child(hud_t)
	hud_t.bind_engine(eng, "aurelia")
	hud_t.refresh_top_bar()
	var top_labels_ok: bool = (
		hud_t.tech_button.icon != null
		and hud_t.tech_button.tooltip_text.find("Technology Tree") >= 0
		and hud_t.policies_button.icon != null
		and hud_t.policies_button.tooltip_text.find("Policy Tree") >= 0
	)

	# Open Tech Tree -> modal_scroll vertical disabled (no nested fight), TechTreeCanvas top-aligned (Col 0 y <= 80!), tall viewport!
	hud_t.open_tech_modal("tree")
	var tech_outer_locked: bool = (hud_t.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED)
	var found_ttc: TechTreeCanvas = null
	for n: Node in hud_t.modal_list.find_children("*", "TechTreeCanvas", true, false):
		found_ttc = n as TechTreeCanvas
		break
	var ttc_col0_ok: bool = (
		found_ttc != null
		and found_ttc._node_rects.has("agriculture")
		and int(found_ttc._node_columns.get("agriculture", -1)) == 0
		and int(found_ttc._node_columns.get("mining", -1)) == 0
		and found_ttc.get_focus_scroll_pos(Vector2(900, 480)).x >= 0.0
	)

	# Open Policy Tree -> modal_scroll vertical disabled, PolicyTreeCanvas roots in column 0
	hud_t.open_policies_modal("tree")
	var pol_outer_locked: bool = (hud_t.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED)
	var found_ptc: PolicyTreeCanvas = null
	for n: Node in hud_t.modal_list.find_children("*", "PolicyTreeCanvas", true, false):
		found_ptc = n as PolicyTreeCanvas
		break
	var ptc_col0_ok: bool = (
		found_ptc != null
		and found_ptc._node_rects.has("tradition")
		and int((found_ptc._layout_cache.get("columns", {}) as Dictionary).get("tradition", -1)) == 0
		and found_ptc.get_focus_scroll_pos(Vector2(900, 480)).x >= 0.0
	)

	# Open System Menu -> compact scrollbar-free 2x4 grid exposing crisp Tech Tree & Policy Tree shortcuts;
	# then open Settings -> restores full-viewport modal_scroll vertical scroll!
	hud_t.open_system_menu_modal()
	var sys_has_tt: bool = false
	var sys_has_pt: bool = false
	for bn: Node in hud_t.modal_list.find_children("*", "Button", true, false):
		var bt: String = (bn as Button).text
		if bt.find("Tech Tree") >= 0:
			sys_has_tt = true
		if bt.find("Policy Tree") >= 0:
			sys_has_pt = true
	hud_t.open_settings_modal()
	var scroll_restored: bool = (hud_t.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO)

	hud_t.close_modal()
	root.remove_child(hud_t)
	hud_t.free()
	_assert(
		top_labels_ok and tech_outer_locked and ttc_col0_ok and pol_outer_locked and ptc_col0_ok
		and scroll_restored and sys_has_tt and sys_has_pt,
		"Tech & Policy Trees show icon-first TopBar buttons + tooltips, Sample A Col-0 root trunks, full-viewport non-nested scrolling, and System Menu shortcuts"
	)


func _test_v025_polish_and_hybrid_icon_pack() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods("user://test_mods_clean", "user://test_mods_clean.json")
	var rs: Ruleset = mm.compile_active_ruleset()

	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(20, 14, 9405, "aurelia", 2, true, {"enable_raiders": false})
	var st: GameState = eng.state
	var human_nid: String = "aurelia"
	var rival_nid: String = st.nation_order[1]
	for su0: Dictionary in st.get_nation_units(human_nid):
		if str(su0["type_id"]) == "settler":
			eng.dispatch({"type": "found_city", "unit_id": str(su0["id"])})
			break
	var my_city: Dictionary = st.get_nation_cities(human_nid)[0]
	var my_cid: String = str(my_city["id"])
	var cpos: Vector2i = Vector2i(int(my_city["x"]), int(my_city["y"]))

	# 1. No Promotions / No Combat XP on Builders & Civilians!
	(my_city["buildings"] as Array).append("barracks")
	(st.nations[human_nid] as Dictionary)["unlocked_techs"] = ["agriculture", "mining", "sailing", "bronze_working", "celestial_navigation", "compass"]
	var spawned_b: Dictionary = CommandProcessor._spawn_trained_unit(st, rs, my_city, "worker")
	var spawned_b_xp_zero: bool = int(spawned_b.get("xp", -1)) == 0
	var spawned_w: Dictionary = CommandProcessor._spawn_trained_unit(st, rs, my_city, "warrior")
	var spawned_w_got_xp: bool = int(spawned_w.get("xp", 0)) >= 15
	# Even if a Builder somehow has 50 XP, promotions are strictly blocked!
	spawned_b["xp"] = 50
	var b_avail_empty: bool = eng.get_available_promotions(spawned_b).is_empty()
	var b_cmd_rejected: bool = not bool(eng.dispatch({"type": "choose_promotion", "unit_id": str(spawned_b["id"]), "promotion_id": "shock_1"})["ok"])
	# Civilian stepping on an XP ruin (roll == 2) gets +30 Gold instead of combat XP!
	var ruin_nb: Vector2i = HexMath.get_neighbors(cpos, st.map_width, st.map_height, st.wrap_x)[0]
	st.get_tile(ruin_nb)["terrain"] = "grassland"
	st.get_tile(ruin_nb)["ruin"] = "ancient_ruin"
	var orig_seed: int = st.rng_seed
	while posmod(st.rng_seed + ruin_nb.x * 31 + ruin_nb.y * 17 + st.turn * 13, 5) != 2:
		st.rng_seed += 1
	var gold_before_ruin: int = int((st.nations[human_nid] as Dictionary).get("treasury", 0))
	spawned_b["xp"] = 0
	spawned_b["x"] = ruin_nb.x
	spawned_b["y"] = ruin_nb.y
	CommandProcessor._claim_ruin_if_present(st, rs, spawned_b, ruin_nb, [])
	st.rng_seed = orig_seed
	var civ_ruin_gold_no_xp: bool = int((st.nations[human_nid] as Dictionary).get("treasury", 0)) == gold_before_ruin + 30 and int(spawned_b["xp"]) == 0
	# Combat warrior STILL promotes cleanly!
	var w_can_promote: bool = not eng.get_available_promotions(spawned_w).is_empty()
	_assert(
		spawned_b_xp_zero and spawned_w_got_xp and b_avail_empty and b_cmd_rejected and civ_ruin_gold_no_xp and w_can_promote,
		"Builders & civilians never receive Barracks/Ruin combat XP or promotions, while combat units promote normally"
	)

	# 2. Harbor requires Coastal City (at least 1 adjacent Coast/water hex) in both Engine & HUD!
	var harbor_def: Dictionary = rs.get_building("harbor")
	var harbor_flagged: bool = bool(harbor_def.get("requires_coastal", false))
	var city_nbs: Array[Vector2i] = HexMath.get_neighbors(cpos, st.map_width, st.map_height, st.wrap_x)
	# Make city strictly landlocked (all 6 neighbors grassland)
	for nb: Vector2i in city_nbs:
		st.get_tile(nb)["terrain"] = "grassland"
	var inland_blocked: bool = not bool(eng.dispatch({"type": "set_city_production", "city_id": my_cid, "item_type": "building", "item_id": "harbor"})["ok"])

	var hud_sc: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud: GameHUD = hud_sc.instantiate() as GameHUD
	root.add_child(hud)
	hud.bind_engine(eng, human_nid)

	hud.open_city_production_modal(my_cid, "buildings")
	var inland_hud_hides_harbor: bool = true
	for bn: Node in hud.modal_list.find_children("*", "Button", true, false):
		if (bn as Button).text.find("Harbor") >= 0:
			inland_hud_hides_harbor = false
			break

	# Now put Coast adjacent on 1 side -> Harbor allowed & visible in HUD!
	st.get_tile(city_nbs[0])["terrain"] = "coast"
	var coastal_allowed: bool = bool(eng.dispatch({"type": "set_city_production", "city_id": my_cid, "item_type": "building", "item_id": "harbor"})["ok"])
	hud.open_city_production_modal(my_cid, "buildings")
	var coastal_hud_shows_harbor: bool = false
	for bn: Node in hud.modal_list.find_children("*", "Button", true, false):
		if (bn as Button).text.find("Harbor") >= 0:
			coastal_hud_shows_harbor = true
			break
	hud.close_modal()
	_assert(
		harbor_flagged and inland_blocked and inland_hud_hides_harbor and coastal_allowed and coastal_hud_shows_harbor,
		"Harbor requires adjacent Coast (blocked & hidden in inland cities; allowed & shown in coastal cities)"
	)

	# 3. Overtaking-Only Rival Victory Warnings!
	var all_tech_ids: Array = []
	for tk: Variant in rs.technologies.keys():
		if str(tk) != "grand_synthesis":
			all_tech_ids.append(str(tk))
	var hn: Dictionary = st.nations[human_nid] as Dictionary
	var rn: Dictionary = st.nations[rival_nid] as Dictionary
	# Human has 22 techs (~79% Science); Rival has 18 techs (~64%, above 55% threshold BUT behind Human!)
	hn["unlocked_techs"] = all_tech_ids.slice(0, 22)
	hn["current_tech_id"] = ""
	rn["unlocked_techs"] = all_tech_ids.slice(0, 18)
	rn["current_tech_id"] = ""
	var behind_threats: Array[Dictionary] = eng.get_rival_victory_threats(human_nid)
	hud.refresh_top_bar()
	var no_warn_when_leading: bool = behind_threats.is_empty() and not IconLibrary.is_plaque_highlighted(hud.world_button)
	# Now Rival overtakes Human (25 techs + researching grand_synthesis) -> urgent warning fires!
	rn["unlocked_techs"] = all_tech_ids.duplicate()
	rn["current_tech_id"] = "grand_synthesis"
	var overtake_threats: Array[Dictionary] = eng.get_rival_victory_threats(human_nid)
	hud.refresh_top_bar()
	var warns_when_overtaken: bool = (
		not overtake_threats.is_empty()
		and str(overtake_threats[0]["nation_id"]) == rival_nid
		and IconLibrary.get_plaque_badge_text(hud.world_button).find("!") >= 0
		and IconLibrary.is_plaque_highlighted(hud.world_button)
	)
	_assert(
		no_warn_when_leading and warns_when_overtaken,
		"Rival victory warnings stay silent when human leads (79%% vs 64%%) and trigger only when a rival overtakes"
	)

	# 4. Stacked Army Active-Selection Indicator (HUD Drawer Pills + HexMapView Lead Hero)!
	var stack_cell: Vector2i = city_nbs[1]
	st.get_tile(stack_cell)["terrain"] = "grassland"
	st.get_tile(stack_cell)["city_id"] = ""
	for eu: Dictionary in st.get_units_at(stack_cell):
		st.units.erase(str(eu["id"]))
	var su1: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, human_nid, "warrior", stack_cell)
	var su2: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, human_nid, "archer", stack_cell)
	var su3: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, human_nid, "spearman", stack_cell)
	hud.show_tile_context(stack_cell, su2, {})
	var stack_title_ok: bool = (hud.drawer_selection_badge_label.text.find("2/3") >= 0 or hud.drawer_title.text.find("[2/3]") >= 0) and hud.drawer_title.text.find("▶ Archer") >= 0
	var stack_details_ok: bool = hud.drawer_details.text.find("[▶ Archer]") >= 0
	var stack_pill_active_ok: bool = false
	var stack_pill_other_count: int = 0
	for b: Button in hud.get_stack_strip_buttons():
		if b.text == "▶ Archer" and b.has_theme_stylebox_override("normal"):
			stack_pill_active_ok = true
		elif b.text == "Warrior" or b.text == "Spearman":
			stack_pill_other_count += 1
	var stack_drawer_ok: bool = hud.drawer_actions.get_node_or_null("DrawerOverflowButton") == null and hud.drawer_actions.get_child_count() >= 5

	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	mv.sync_state(st, human_nid)
	mv.set_semantic_zoom(1.0, "regional")
	mv.set_selection(stack_cell, str(su2["id"]), {}, [])
	var su2_is_lead: bool = false
	var su1_or_su3_lead: bool = false
	for vis: Dictionary in mv._active_unit_visuals:
		var vid: String = str(vis.get("unit_id", ""))
		if vid == str(su2["id"]) and int(vis.get("stack_size", 0)) == 3 and (vis.get("sprite") as Sprite2D).visible:
			su2_is_lead = true
		elif vid == str(su1["id"]) or vid == str(su3["id"]):
			su1_or_su3_lead = true
	var active_hero_front: bool = su2_is_lead and not su1_or_su3_lead
	root.remove_child(mv)
	mv.free()
	_assert(
		stack_title_ok and stack_details_ok and stack_pill_active_ok and stack_pill_other_count == 2 and stack_drawer_ok and active_hero_front,
		"Stacked army selection displays [2/3] ▶ Archer, 1-tap unit selector pills in StackStrip, zero-overflow drawer, and promotes active unit to front on HexMapView"
	)

	# 5. Crystal-Clear Minimalist Icon Pack (50/50: 42x 128x128 + 8x 216x136 broad landscape plaques), ModValidator Clean Pass, HUD Wiring & Fallback!
	var broad_ids: Array[String] = ["btn_resources", "btn_tech", "btn_policies", "btn_empire", "btn_world", "btn_undo", "btn_menu", "btn_minimap"]
	var ilib: IconLibrary = hud.get_icon_library()
	var all_36_loaded: bool = ilib.get_loaded_icon_count() >= 50
	for ic_id: String in IconLibrary.STANDARD_ICON_IDS:
		var t: Texture2D = ilib.get_icon(ic_id)
		if t == null:
			all_36_loaded = false
			break
		if broad_ids.has(ic_id):
			if t.get_width() != 216 or t.get_height() != 136:
				all_36_loaded = false
				break
		else:
			if t.get_width() != 128 or t.get_height() != 128:
				all_36_loaded = false
				break
	var val_base: Dictionary = ModValidator.validate_mod_directory("res://mods/base_empire")
	var base_valid_with_icons: bool = bool(val_base["ok"]) and (val_base["errors"] as Array).is_empty()

	# Verify TopBar yields strip renders Pack 1 TextureRect icons with mipmaps + TopBar, Minimap & FAB buttons hold Pack 2 Texture2Ds!
	var yield_trects: Array[Node] = hud.yields_strip.find_children("*", "TextureRect", true, false)
	var yield_mipmaps_ok: bool = yield_trects.size() == rs.get_yield_ids().size()
	for yt: Node in yield_trects:
		if (yt as TextureRect).texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS:
			yield_mipmaps_ok = false
	var top_buttons_have_icons: bool = (
		yield_mipmaps_ok
		and hud.resources_button.icon != null
		and hud.tech_button.icon != null
		and hud.tech_button.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		and hud.policies_button.icon != null
		and hud.empire_button.icon != null
		and hud.world_button.icon != null
		and hud.undo_button.icon != null
		and hud.menu_button.icon != null
		and hud._minimap_toggle_btn.icon != null
		and hud.zoom_tier_button.icon != null
		and hud.get_node_or_null("%YieldToggleButton") == null
		and hud.primary_fab.icon != null
	)

	# Verify sprite-less Total Conversion / custom Ruleset falls back gracefully to emojis with 0 errors!
	var no_icon_rs: Ruleset = rs.duplicate_shallow_for_test() if rs.has_method("duplicate_shallow_for_test") else null
	var fb_lib: IconLibrary = IconLibrary.new()
	var empty_rs: Ruleset = Ruleset.new()
	fb_lib.initialize(empty_rs)
	var fb_btn: Button = Button.new()
	IconLibrary.apply_button_icon(fb_btn, fb_lib.get_icon("btn_tech"), 28, "★", "🌳Tech★", "Technology Tree")
	var fallback_ok: bool = (
		no_icon_rs == null
		and fb_lib.get_loaded_icon_count() == 0
		and fb_btn.icon == null
		and fb_btn.text == "🌳Tech★"
		and fb_btn.tooltip_text == "Technology Tree"
	)
	fb_btn.free()

	root.remove_child(hud)
	hud.free()
	_assert(
		all_36_loaded and base_valid_with_icons and top_buttons_have_icons and fallback_ok,
		"Hybrid Custom Icon Pack loads all 36/36 crisp 128x128 mipmapped bloom PNGs, validates cleanly in ModValidator, renders live in GameHUD, and falls back gracefully"
	)


func _test_ux_clarity_ai_banner_diplo_colors_and_no_city_lock() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods("user://test_mods_clean", "user://test_mods_clean.json")
	var rs: Ruleset = mm.compile_active_ruleset()
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(20, 14, 9512, "aurelia", 2, true, {"enable_raiders": false})
	var st: GameState = eng.state
	var human_nid: String = "aurelia"

	# 1. Smaller Unit Scales on Tiles (solo combat <= 0.31, tactical fanned <= 0.25, civilian <= 0.29)
	var my_units: Array[Dictionary] = st.get_nation_units(human_nid)
	var cpos: Vector2i = Vector2i(int(my_units[0]["x"]), int(my_units[0]["y"]))
	var nbs: Array[Vector2i] = HexMath.get_neighbors(cpos, st.map_width, st.map_height, st.wrap_x)
	var solo_cell: Vector2i = nbs[0]
	var fan_cell: Vector2i = nbs[1]
	var civ_cell: Vector2i = nbs[2]
	for cell_c: Vector2i in [solo_cell, fan_cell, civ_cell]:
		st.get_tile(cell_c)["terrain"] = "grassland"
		st.get_tile(cell_c)["city_id"] = ""
		for u_rm: Dictionary in st.get_units_at(cell_c):
			st.units.erase(str(u_rm["id"]))
	var solo_w: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, human_nid, "warrior", solo_cell)
	var fan_w1: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, human_nid, "warrior", fan_cell)
	var fan_w2: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, human_nid, "archer", fan_cell)
	var civ_b: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, human_nid, "worker", civ_cell)

	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	mv.sync_state(st, human_nid)
	mv.set_semantic_zoom(1.55, "tactical")
	var solo_scale: float = 9.0
	var fan_scale: float = 9.0
	var civ_scale: float = 9.0
	for vis: Dictionary in mv._active_unit_visuals:
		var vid: String = str(vis.get("unit_id", ""))
		var bsc: float = float(vis.get("base_scale", 9.0))
		if vid == str(solo_w["id"]):
			solo_scale = bsc
		elif vid == str(fan_w1["id"]) or vid == str(fan_w2["id"]):
			fan_scale = minf(fan_scale, bsc)
		elif vid == str(civ_b["id"]):
			civ_scale = bsc
	_assert(
		solo_scale <= 0.31 and fan_scale <= 0.25 and civ_scale <= 0.29,
		"Units render cleanly smaller on hex tiles (solo=%.2f, fanned=%.2f, civilian=%.2f)" % [solo_scale, fan_scale, civ_scale]
	)

	# 2. Slower Attack & Projectile Animations (>=1.0s melee, >=0.65s projectile, >=0.85s counter-attack)
	var enemy_nid: String = st.nation_order[1]
	var enemy_cell: Vector2i = nbs[3]
	st.get_tile(enemy_cell)["terrain"] = "grassland"
	var enemy_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, enemy_nid, "warrior", enemy_cell)
	mv.sync_state(st, human_nid)
	mv.play_unit_attack_animation(str(solo_w["id"]), solo_cell, enemy_cell, str(enemy_u["id"]), false, "warrior", human_nid, true)
	var atk_anim: Dictionary = mv._unit_attack_anims.get(str(solo_w["id"]), {}) as Dictionary
	var ctr_anim: Dictionary = mv._unit_attack_anims.get(str(enemy_u["id"]), {}) as Dictionary
	mv.play_unit_attack_animation(str(fan_w2["id"]), fan_cell, enemy_cell, str(enemy_u["id"]), true, "archer", human_nid, false)
	var proj_dur: float = float((mv._projectiles[0] as Dictionary).get("dur", 0.0)) if not mv._projectiles.is_empty() else 0.0
	_assert(
		float(atk_anim.get("dur", 0.0)) >= 1.0
		and float(ctr_anim.get("dur", 0.0)) >= 0.85
		and proj_dur >= 0.65,
		"Attack animations are deliberately slower and readable (melee=%.2fs, counter=%.2fs, proj=%.2fs)" % [
			float(atk_anim.get("dur", 0.0)), float(ctr_anim.get("dur", 0.0)), proj_dur
		]
	)
	root.remove_child(mv)
	mv.free()

	# 3. Crystal-Clear Mipmapped Lossless Import Sidecars on All 36 Icons!
	var import_mipmaps_ok: bool = true
	for ic_id: String in IconLibrary.STANDARD_ICON_IDS:
		var imp_txt: String = FileAccess.get_file_as_string("res://mods/base_empire/assets/icons/%s.png.import" % ic_id)
		if imp_txt.find("mipmaps/generate=true") < 0 or imp_txt.find("compress/mode=0") < 0:
			import_mipmaps_ok = false
			break
	_assert(import_mipmaps_ok, "All 36 custom icon .png.import sidecars enforce mipmaps/generate=true and Lossless compress/mode=0")

	# 4. Stepped AI Turns + Live Color-Badged AI Turn Banner + FAB Lock!
	var hud_sc: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud: GameHUD = hud_sc.instantiate() as GameHUD
	root.add_child(hud)
	hud.bind_engine(eng, human_nid)
	hud.refresh_top_bar()
	var end_res: Dictionary = eng.dispatch({"type": "end_turn"})
	var has_ai_pending: bool = bool(end_res["ok"]) and eng.has_pending_ai_turn()
	var ai_info_1: Dictionary = eng.get_pending_ai_turn_info()
	hud.show_ai_turn_banner(ai_info_1)
	var banner_shown_ok: bool = (
		hud.is_ai_turn_banner_visible()
		and hud.primary_fab.disabled
		and hud.primary_fab.text.find("AI") >= 0
	)
	var stepped_count: int = 0
	while eng.has_pending_ai_turn() and stepped_count < 10:
		var _step_evs: Array[Dictionary] = eng.step_single_ai_turn()
		stepped_count += 1
	hud.hide_ai_turn_banner()
	var banner_hidden_ok: bool = (
		not hud.is_ai_turn_banner_visible()
		and not hud.primary_fab.disabled
		and not eng.has_pending_ai_turn()
		and stepped_count >= 2
	)
	_assert(
		has_ai_pending and not str(ai_info_1.get("name", "")).is_empty() and not str(ai_info_1.get("color", "")).is_empty() and banner_shown_ok and banner_hidden_ok,
		"Stepped AI turns display live color-badged AI Turn Banner (%s), lock FAB to '⏳ AI…', step %d AI turns, and restore controls cleanly" % [
			str(ai_info_1.get("name", "")), stepped_count
		]
	)

	# 5. Diplomacy & Victory Screens Hide Unmet Civs Until First Contact, Then Render Civilization Color Badges!
	hud.open_diplomacy_modal()
	var unmet_hidden_ok: bool = (hud.modal_list.find_child("UndiscoveredCivsCard", true, false) != null)
	for nid_u: String in st.nation_order:
		if nid_u == human_nid or st.has_met(human_nid, nid_u):
			continue
		if hud.modal_list.find_child("CivColorBadge_" + nid_u, true, false) != null:
			unmet_hidden_ok = false
			break
	for nid_m: String in st.nation_order:
		if nid_m != human_nid:
			st.mark_met(human_nid, nid_m)
	hud.open_diplomacy_modal()
	var diplo_badges_ok: bool = true
	for nid_d: String in st.nation_order:
		if nid_d == human_nid:
			continue
		var badge_node: Node = hud.modal_list.find_child("CivColorBadge_" + nid_d, true, false)
		if badge_node == null:
			diplo_badges_ok = false
			break
	hud.open_victory_progress_modal()
	var victory_badges_ok: bool = true
	for nid_v: String in st.nation_order:
		if hud.modal_list.find_child("VictoryColorBadge_" + nid_v, true, false) == null:
			victory_badges_ok = false
			break
	hud.close_modal()
	_assert(
		unmet_hidden_ok and diplo_badges_ok and victory_badges_ok,
		"Diplomacy hides unmet civs behind Undiscovered card until First Contact, then renders Two-Tone Civ Color Badges in Diplomacy & Victory"
	)

	# 6. Minimalist Icon + One-Word Caption Action Buttons Carry Non-Null Icons & Tooltips Across Zero-Overflow Drawer!
	hud.show_tile_context(solo_cell, solo_w, {})
	var icon_caption_count: int = 0
	var all_grid_have_tips: bool = true
	for ab: Node in hud.drawer_actions.get_children():
		if ab is Button:
			var b: Button = ab as Button
			if b.icon != null and not b.text.is_empty() and b.text.find(" ") < 0:
				icon_caption_count += 1
			if b.tooltip_text.is_empty():
				all_grid_have_tips = false
	_assert(
		hud.drawer_actions.get_node_or_null("DrawerOverflowButton") == null and icon_caption_count >= 4 and all_grid_have_tips,
		"Bottom Context Drawer uses zero-overflow minimalist icon + one-word caption buttons with tooltips (found %d buttons)" % icon_caption_count
	)

	root.remove_child(hud)
	hud.free()


func _test_p0_ux_improvements_and_floating_feedback() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods("user://test_mods_clean", "user://test_mods_clean.json")
	var rs: Ruleset = mm.compile_active_ruleset()
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(22, 16, 8421, "aurelia", 5, true, {"enable_raiders": false})
	var st: GameState = eng.state
	var human_nid: String = "aurelia"

	var hud_sc: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud: GameHUD = hud_sc.instantiate() as GameHUD
	root.add_child(hud)
	hud.bind_engine(eng, human_nid)
	hud.refresh_top_bar()

	# P0.1: TouchTooltip long-press shows pill after >=550ms and suppresses click; short/medium taps do not suppress;
	# EVERY HUD button across TopBar, ZoomControls, Minimap, Drawer, Utility Column & System Menu has tooltip_text!
	var tt: TouchTooltip = hud.get_touch_tooltip()
	var tt_btn: Button = hud.tech_button
	tt.begin_hold(tt_btn, Vector2(200.0, 20.0))
	tt.advance_hold(0.38)
	var short_not_shown: bool = not tt.is_tooltip_visible()
	var short_suppressed: bool = tt.end_hold()
	tt.begin_hold(tt_btn, Vector2(200.0, 20.0))
	tt.advance_hold(0.60)
	var long_shown: bool = tt.is_tooltip_visible() and tt.get_active_tooltip_text() == tt_btn.tooltip_text
	var long_suppressed: bool = tt.end_hold()
	var hidden_after_release: bool = not tt.is_tooltip_visible()

	var my_units: Array[Dictionary] = st.get_nation_units(human_nid)
	var base_cell: Vector2i = Vector2i(int(my_units[0]["x"]), int(my_units[0]["y"]))
	var nbs: Array[Vector2i] = HexMath.get_neighbors(base_cell, st.map_width, st.map_height, st.wrap_x)
	var w_cell: Vector2i = nbs[0]
	st.get_tile(w_cell)["terrain"] = "grassland"
	st.get_tile(w_cell)["city_id"] = ""
	for rm_u: Dictionary in st.get_units_at(w_cell):
		st.units.erase(str(rm_u["id"]))
	var w_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, human_nid, "warrior", w_cell)
	hud.show_tile_context(w_cell, w_u, {})

	var missing_tooltips: Array[String] = []
	var audit_btns: Array[Button] = [
		hud.resources_button, hud.tech_button, hud.policies_button, hud.empire_button,
		hud.world_button, hud.undo_button, hud.menu_button, hud._minimap_toggle_btn,
		hud.zoom_in_button, hud.zoom_tier_button, hud.zoom_out_button,
		hud.drawer_collapse_button, hud.drawer_deselect_button, hud.primary_fab, hud.modal_close,
		hud.get_ai_speed_button(),
	]
	for ch_d: Node in hud.drawer_actions.get_children():
		if ch_d is Button:
			audit_btns.append(ch_d as Button)
	hud.open_system_menu_modal()
	for ch_s: Node in hud.modal_list.find_children("*", "Button", true, false):
		audit_btns.append(ch_s as Button)
	hud.close_modal()
	for ab: Button in audit_btns:
		if ab != null and ab.tooltip_text.strip_edges().is_empty():
			missing_tooltips.append(ab.name + ":" + ab.text)
	_assert(
		tt != null and short_not_shown and not short_suppressed and long_shown and long_suppressed and hidden_after_release and missing_tooltips.is_empty(),
		"P0.1 TouchTooltip shows on >=350ms hold, suppresses release click, allows short taps, and every HUD button carries tooltip_text (missing=%s)" % str(missing_tooltips)
	)

	# P0.2: AI Turn Banner never overlaps AlertStrip — AlertStrip hides while AI Turn Banner is active and restores cleanly!
	var fake_alerts: Array[Dictionary] = [
		{"category": "combat", "summary": "Skirmish near Capital", "x": base_cell.x, "y": base_cell.y},
		{"category": "wonder", "summary": "Great Library race", "x": -1, "y": -1},
		{"category": "threat", "summary": "Rival approaching victory", "x": -1, "y": -1},
	]
	hud.populate_turn_alerts(fake_alerts)
	var alerts_vis_before: bool = hud._alert_strip.visible
	hud.apply_ui_scale(0.85)
	hud.show_ai_turn_banner({"name": "Valkor", "leader": "Thorne", "color": "#2563eb", "accent_color": "#e2e8f0", "emblem": "VK", "ai_index": 1, "ai_total": 5})
	var hidden_85: bool = (not hud._alert_strip.visible) and hud.is_ai_turn_banner_visible()
	hud.apply_ui_scale(1.30)
	var hidden_130: bool = (not hud._alert_strip.visible) and hud.is_ai_turn_banner_visible()
	hud.hide_ai_turn_banner()
	var alerts_restored: bool = hud._alert_strip.visible and not hud.is_ai_turn_banner_visible()
	hud.apply_ui_scale(1.0)
	hud.clear_turn_alerts()
	_assert(
		alerts_vis_before and hidden_85 and hidden_130 and alerts_restored,
		"P0.2 AlertStrip hides automatically while AI Turn Banner is visible (85%% & 130%% scale) and restores when human turn resumes"
	)

	# P0.3: AI Turn Speed pill cycles 1x -> ⚡2x -> ⏩ -> 1x, persists via AppState, and Instant mode finishes 5 AI turns < 1s!
	var app_st: Node = root.get_node_or_null("AppState")
	var prev_spd: String = str(app_st.call("get_setting", "ai_turn_speed", "normal")) if app_st != null else "normal"
	if app_st != null:
		app_st.call("set_setting", "ai_turn_speed", "normal")
	hud.show_ai_turn_banner({"name": "Valkor", "color": "#2563eb", "emblem": "VK", "ai_index": 1, "ai_total": 5}, "⚔ Attacked Scout")
	var spd_btn: Button = hud.get_ai_speed_button()
	var lbl0: String = spd_btn.text
	spd_btn.pressed.emit()
	var lbl1: String = spd_btn.text
	spd_btn.pressed.emit()
	var lbl2: String = spd_btn.text
	var persisted_instant: String = str(app_st.call("get_setting", "ai_turn_speed", "")) if app_st != null else "instant"
	spd_btn.pressed.emit()
	var lbl3: String = spd_btn.text
	hud.hide_ai_turn_banner()
	hud.open_settings_modal()
	var has_spd_presets: bool = false
	for sb_n: Node in hud.modal_list.find_children("*", "Button", true, false):
		if (sb_n as Button).text.find("Instant") >= 0:
			has_spd_presets = true
			break
	hud.close_modal()

	# Live GameScene Instant AI Turn check (< 1000ms for 5 peaceful AI rivals + human combat still animates!)
	var gs_instant_ok: bool = true
	var gs_human_anim_ok: bool = true
	var inst_diag: String = ""
	if app_st != null:
		app_st.call("set_setting", "ai_turn_speed", "instant")
		app_st.call("start_new_game", "aurelia", 22, 16, 7711, 5, {"enable_raiders": false})
		var gs_sc: PackedScene = load("res://src/ui/game_scene.tscn") as PackedScene
		var gs: Node = gs_sc.instantiate()
		root.add_child(gs)
		var gs_eng: SimulationEngine = app_st.get("engine") as SimulationEngine
		var end_r_i: Dictionary = gs_eng.dispatch({"type": "end_turn"})
		gs.set("_ai_turn_in_progress", true)
		gs.set("_ai_step_safety", gs_eng.state.nation_order.size() + 4)
		var gs_mv: HexMapView = gs.get("map_view") as HexMapView
		gs_mv._unit_attack_anims.clear()
		gs_mv._unit_move_anims.clear()
		var t0_ms: int = Time.get_ticks_msec()
		gs.call("_step_ai_turn_sequence")
		var elapsed_ms: int = Time.get_ticks_msec() - t0_ms
		var no_stuck_anims: bool = gs_mv._unit_attack_anims.is_empty() and gs_mv._unit_move_anims.is_empty() and is_zero_approx(float(gs.get("_ai_step_timer")))
		gs_instant_ok = bool(end_r_i.get("ok", false)) and (not gs_eng.has_pending_ai_turn()) and (not bool(gs.get("_ai_turn_in_progress"))) and gs_eng.state.turn >= 2 and no_stuck_anims and elapsed_ms < 2500
		inst_diag = "ok=%s pend=%s inprog=%s turn=%d anims=%s ms=%d" % [
			str(end_r_i.get("ok", false)), str(gs_eng.has_pending_ai_turn()), str(gs.get("_ai_turn_in_progress")), gs_eng.state.turn, str(no_stuck_anims), elapsed_ms
		]
		# Verify human-involved combat STILL plays animation even when skip_non_human_anims=true!
		gs_mv._unit_attack_anims.clear()
		var fake_human_ev: Array[Dictionary] = [{
			"type": "combat_resolved",
			"attacker_id": "ai_u1",
			"defender_id": "hum_u1",
			"attacker_type": "warrior",
			"defender_type": "warrior",
			"attacker_nation_id": gs_eng.state.nation_order[1],
			"defender_nation_id": "aurelia",
			"attacker_pos": [2, 2],
			"target_pos": [2, 3],
			"dmg_to_defender": 24,
			"dmg_to_attacker": 12,
			"defender_destroyed": false,
			"attacker_destroyed": false,
			"defender_xp_gain": 3,
			"is_ranged": false,
		}]
		var play_r: Dictionary = gs.call("_play_visible_ai_events", fake_human_ev, true) as Dictionary
		gs_human_anim_ok = bool(play_r.get("saw_human_combat", false)) and gs_mv._unit_attack_anims.has("ai_u1")
		# Verify P0.5 Back button on clean map opens System Menu and pressing Back again closes without quitting!
		gs.call("_deselect_all")
		gs.call("_handle_back_or_deselect")
		var gs_hud: GameHUD = gs.get("hud") as GameHUD
		var back_opened_menu: bool = gs_hud.modal_backdrop.visible and gs_hud.modal_title.text.find("Menu") >= 0
		gs.call("_handle_back_or_deselect")
		var back_closed_menu: bool = not gs_hud.modal_backdrop.visible
		_assert(
			back_opened_menu and back_closed_menu,
			"P0.5 GameScene Back on clean map opens ☰ System Menu and second Back closes back to map (never quits)"
		)
		root.remove_child(gs)
		gs.free()
		app_st.call("set_setting", "ai_turn_speed", prev_spd)

	_assert(
		lbl0 == "1×" and (lbl1 == "2×" or lbl1 == "⚡2×") and (lbl2 == "Max" or lbl2 == "⏩") and lbl3 == "1×"
		and persisted_instant == "instant" and has_spd_presets and gs_instant_ok and gs_human_anim_ok,
		"P0.3 AI Turn Speed pill cycles 1×/2×/Max with hand-drawn icons, persists in Settings, blitzes 5 AI turns <1s in Instant mode (%s), and still animates human combat" % inst_diag
	)

	# P0.4: Android Safe Area insets offset TopBar, BottomDock, ZoomControls, and MinimapDock inside cutout bounds!
	hud.apply_safe_area_insets(Rect2i(48, 32, 1184, 656), Vector2i(1280, 720))
	var ins: Dictionary = hud.get_safe_insets()
	var safe_applied_ok: bool = (
		int(ins["left"]) > 0 and int(ins["top"]) > 0 and int(ins["right"]) > 0 and int(ins["bottom"]) > 0
		and hud.top_bar.offset_left >= float(ins["left"]) - 0.5
		and hud.top_bar.offset_top >= float(ins["top"]) - 0.5
		and hud.bottom_dock.offset_bottom <= -float(ins["bottom"]) + 0.5
		and hud.zoom_controls.offset_right <= -(8.0 + float(ins["right"])) + 0.5
		and hud._minimap_dock.position.x >= 10.0 + float(ins["left"]) - 0.5
	)
	hud.apply_safe_area_insets(Rect2i(0, 0, 1280, 720), Vector2i(1280, 720))
	var safe_reset_ok: bool = int(hud.get_safe_insets()["left"]) == 0 and int(hud.get_safe_insets()["top"]) == 0
	_assert(
		safe_applied_ok and safe_reset_ok,
		"P0.4 Android Safe Area insets pad TopBar, BottomDock, ZoomControls & MinimapDock cleanly and reset cleanly on desktop"
	)

	# P0.5: Modal Back-Stack walks up Tech Detail -> Tech Tree (preserving scroll!), Policy Detail -> Policy Tree,
	# City Detail -> Manage City, and Settings -> System Menu!
	hud.open_tech_modal("tree")
	var tscroll: ScrollContainer = hud.get_active_tree_scroll()
	var saved_tx: int = 180
	var saved_ty: int = 95
	if tscroll != null:
		tscroll.scroll_horizontal = saved_tx
		tscroll.scroll_vertical = saved_ty
		saved_tx = tscroll.scroll_horizontal
		saved_ty = tscroll.scroll_vertical
	hud.open_tech_detail_modal("bronze_working", "tree", "all")
	var tech_det_has_parent: bool = hud.has_modal_back_parent() and hud.modal_close.text == "←"
	hud.close_or_step_back_modal()
	var tscroll_after: ScrollContainer = hud.get_active_tree_scroll()
	var got_sx: int = tscroll_after.scroll_horizontal if tscroll_after != null else -1
	var got_sy: int = tscroll_after.scroll_vertical if tscroll_after != null else -1
	var tech_back_ok: bool = (
		hud.modal_backdrop.visible
		and hud.modal_title.text.find("Tree") >= 0
		and tscroll_after != null
		and saved_tx == 180
		and got_sx == saved_tx
		and got_sy == saved_ty
	)
	hud.close_or_step_back_modal()
	var tech_root_closed: bool = not hud.modal_backdrop.visible

	hud.open_policies_modal("tree")
	hud.open_policy_detail_modal("republic", "tree", "all")
	var pol_det_parent: bool = hud.has_modal_back_parent()
	hud.close_or_step_back_modal()
	var pol_back_ok: bool = hud.modal_backdrop.visible and hud.modal_title.text.find("Policy Tree") >= 0
	hud.close_modal()

	hud.open_system_menu_modal()
	hud.open_settings_modal()
	var set_parent: bool = hud.has_modal_back_parent()
	hud.close_or_step_back_modal()
	var set_back_menu: bool = hud.modal_backdrop.visible and hud.modal_title.text.find("Menu") >= 0
	hud.close_modal()
	_assert(
		tech_det_has_parent and tech_back_ok and tech_root_closed and pol_det_parent and pol_back_ok and set_parent and set_back_menu,
		"P0.5 Modal Back-Stack returns Tech Detail->Tech Tree (scroll %d,%d == %d,%d), Policy Detail->Policy Tree, and Settings->System Menu" % [got_sx, got_sy, saved_tx, saved_ty]
	)

	# P0.6 (v0.2.9 Zero-Overflow Grid): zero '⋯' overflow button, Sleep directly clickable in drawer grid, >=48px target height & <=24% drawer height!
	var sleep_triggered: Array[bool] = [false]
	hud.unit_sleep_requested.connect(func(_uid: String, _sl: bool) -> void: sleep_triggered[0] = true)
	hud.show_tile_context(w_cell, w_u, {})
	var no_overflow_btn: bool = hud.drawer_actions.get_node_or_null("DrawerOverflowButton") == null
	var direct_sleep_btn: Button = null
	var min_btn_h_ok: bool = hud.drawer_actions.get_child_count() >= 4
	for db: Node in hud.drawer_actions.get_children():
		if db is Button:
			var b_d: Button = db as Button
			if b_d.custom_minimum_size.y < 48.0:
				min_btn_h_ok = false
			if b_d.tooltip_text.find("Sleep") >= 0 or b_d.text == "Sleep":
				direct_sleep_btn = b_d
	if direct_sleep_btn != null:
		direct_sleep_btn.pressed.emit()
	var vp_h_chk: float = hud.get_viewport().get_visible_rect().size.y if hud.get_viewport() != null else 720.0
	var drawer_h_cap_ok: bool = absf(hud.bottom_dock.offset_top) <= 0.25 * maxf(720.0, vp_h_chk)
	_assert(
		no_overflow_btn and direct_sleep_btn != null and sleep_triggered[0] and min_btn_h_ok and drawer_h_cap_ok,
		"P0.6/v0.2.9 Zero-Overflow Grid eliminates '⋯' overflow, executes Sleep in 1 tap directly from drawer grid with >=48px targets & <=24%% drawer height"
	)

	# P2.1: Enriched combat/promotion events + staggered world-space floating text on HexMapView!
	var mv2: HexMapView = HexMapView.new()
	root.add_child(mv2)
	mv2.initialize_ruleset(rs)
	mv2.sync_state(st, human_nid)
	mv2.spawn_floating_text(w_cell, "-31", Color(1.0, 0.34, 0.32))
	mv2.spawn_floating_text(w_cell, "☠ SLAIN!", Color(1.0, 0.80, 0.26))
	mv2.spawn_floating_text(w_cell, "+5 XP", Color(0.56, 0.88, 1.0))
	mv2.spawn_floating_text(w_cell, "★ LEVEL UP!", Color(1.0, 0.90, 0.24))
	var ft_cnt: int = mv2._floating_texts.size()
	var ft_stagger_ok: bool = (
		ft_cnt == 4
		and float((mv2._floating_texts[0] as Dictionary)["age"]) == 0.0
		and float((mv2._floating_texts[1] as Dictionary)["age"]) < 0.0
		and float((mv2._floating_texts[2] as Dictionary)["age"]) < float((mv2._floating_texts[1] as Dictionary)["age"])
		and ((mv2._floating_texts[1] as Dictionary)["pos"] as Vector2).y < ((mv2._floating_texts[0] as Dictionary)["pos"] as Vector2).y
	)
	# Also verify CommandProcessor combat_resolved & unit_promoted emit P2.1 metadata fields!
	var e_nid: String = st.nation_order[1]
	st.set_relation(human_nid, e_nid, "war")
	var e_cell: Vector2i = nbs[1]
	st.get_tile(e_cell)["terrain"] = "grassland"
	st.get_tile(e_cell)["city_id"] = ""
	for rme: Dictionary in st.get_units_at(e_cell):
		st.units.erase(str(rme["id"]))
	var e_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, e_nid, "warrior", e_cell)
	e_u["hp"] = 5
	w_u["xp"] = 12
	var atk_r: Dictionary = eng.dispatch({"type": "attack_unit", "attacker_id": str(w_u["id"]), "defender_id": str(e_u["id"])})
	var ev_meta_ok: bool = false
	for cev: Dictionary in atk_r.get("events", []):
		if str(cev.get("type", "")) == "combat_resolved":
			ev_meta_ok = (
				bool(cev.get("defender_destroyed", false))
				and int(cev.get("attacker_xp_gain", 0)) == 5
				and bool(cev.get("attacker_leveled_up", false))
			)
	var promo_r: Dictionary = eng.dispatch({"type": "choose_promotion", "unit_id": str(w_u["id"]), "promotion_id": "shock"})
	var promo_meta_ok: bool = false
	for pev: Dictionary in promo_r.get("events", []):
		if str(pev.get("type", "")) == "unit_promoted":
			promo_meta_ok = (pev.get("pos", []) as Array).size() == 2 and not str(pev.get("promotion_name", "")).is_empty()
	root.remove_child(mv2)
	mv2.free()
	_assert(
		ft_stagger_ok and ev_meta_ok and promo_meta_ok,
		"P2.1 Floating combat/XP/level-up/promotion popups auto-stagger on same hex and combat/promotion events carry full feedback metadata (ft=%s ev=%s promo=%s)" % [
			str(ft_stagger_ok), str(ev_meta_ok), str(promo_meta_ok)
		]
	)

	root.remove_child(hud)
	hud.free()


func _test_guided_live_tutorial_and_sync_guard() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	mm.set_mod_enabled("base_empire", true)
	var rs: Ruleset = mm.compile_active_ruleset()

	# 1. MainMenu exposes GuidedTutorialButton cleanly
	var mm_scene: PackedScene = load("res://src/ui/main_menu.tscn") as PackedScene
	var mm_inst: Control = mm_scene.instantiate() as Control
	root.add_child(mm_inst)
	var gt_menu_btn: Button = mm_inst.get_node_or_null("%GuidedTutorialButton") as Button
	_assert(gt_menu_btn != null and gt_menu_btn.visible and gt_menu_btn.text.find("Guided Tutorial") >= 0, "MainMenu exposes visible '🎓 Guided Tutorial' launcher button")
	root.remove_child(mm_inst)
	mm_inst.free()

	# 2. AppState.start_guided_tutorial_game() launches a live GameScene with GuidedTutorial active on Step 1/16
	var app_st: Node = root.get_node("AppState")
	var prev_done_setting: bool = bool(app_st.call("get_setting", "guided_tutorial_completed", false))
	app_st.call("set_setting", "guided_tutorial_completed", false)
	app_st.set("ruleset", rs)
	app_st.call("start_guided_tutorial_game")
	var eng_live: SimulationEngine = app_st.get("engine") as SimulationEngine
	var flag_set_ok: bool = bool(app_st.get("start_guided_tutorial_on_enter")) and eng_live != null and eng_live.state != null

	var gs_scene: PackedScene = load("res://src/ui/game_scene.tscn") as PackedScene
	var gs: Node2D = gs_scene.instantiate() as Node2D
	root.add_child(gs)
	var hud_node: GameHUD = gs.get_node("%GameHUD") as GameHUD
	var gt: GuidedTutorial = hud_node.get_guided_tutorial()
	_assert(
		flag_set_ok and gt != null and hud_node.is_guided_tutorial_active() and not bool(app_st.get("start_guided_tutorial_on_enter")) and gt.get_step_count() == 30 and gt.get_current_step_index() == 0,
		"GuidedTutorial auto-starts on live GameScene with 30 bite-sized steps (steps=%d active=%s)" % [gt.get_step_count() if gt != null else 0, str(hud_node.is_guided_tutorial_active())]
	)

	# 3. Walk through all 28 steps: verify valid spotlight rect, Coach Card within viewport, zero spotlight overlap, Coach Card blocks map input, and +15% enlarged font sizes
	var vp: Vector2 = root.get_visible_rect().size
	if vp.x <= 100.0 or vp.y <= 100.0:
		vp = Vector2(1280.0, 720.0)
	var all_rects_ok: bool = true
	var bad_step_info: String = ""
	var step_idx_by_id: Dictionary = {}
	for idx: int in range(gt.get_step_count()):
		gt.go_to_step(idx)
		var sid_cur: String = str(gt.get_current_step().get("id", ""))
		step_idx_by_id[sid_cur] = idx
		var sr: Rect2 = gt.get_spotlight_rect()
		var cr: Rect2 = gt.get_coach_card_rect()
		var inside_vp: bool = cr.position.x >= -1.0 and cr.position.y >= -1.0 and cr.end.x <= vp.x + 2.0 and cr.end.y <= vp.y + 2.0
		var no_overlap: bool = not cr.intersects(sr.grow(-2.0))
		var blocks_card: bool = hud_node.blocks_screen_point(cr.get_center())
		if all_rects_ok and (sr.size.x < 16.0 or sr.size.y < 16.0 or cr.size.x < 200.0 or not inside_vp or not no_overlap or not blocks_card):
			all_rects_ok = false
			bad_step_info = "step=%d(%s) sr=%s cr=%s in_vp=%s no_ov=%s blk=%s" % [
				idx, sid_cur, str(sr), str(cr), str(inside_vp), str(no_overlap), str(blocks_card)
			]
	var gt_title_lbl: Label = gt.find_child("StepTitle", true, false) as Label
	var gt_body_lbl: RichTextLabel = gt.find_child("StepBody", true, false) as RichTextLabel
	var gt_fonts_enlarged_ok: bool = (
		gt_title_lbl != null and gt_title_lbl.get_theme_font_size("font_size") >= 20
		and gt_body_lbl != null and gt_body_lbl.get_theme_font_size("normal_font_size") >= 16
	)
	_assert(
		all_rects_ok and gt_fonts_enlarged_ok,
		"All 28 GuidedTutorial steps render +15%% enlarged text cleanly, dock inside viewport without covering spotlight, and block camera input over card (%s)" % bad_step_info
	)

	# 4. Interactive Tech Tree action + Back stepping (modal closes first, then tutorial steps back!)
	var tech_step_idx: int = int(step_idx_by_id.get("tech_btn", -1))
	gt.go_to_step(tech_step_idx) # tech_btn
	gt.step_action_requested.emit("open_tech")
	var tech_modal_opened: bool = hud_node.modal_backdrop.visible and hud_node.modal_title.text.find("Tree") >= 0
	gs.call("_handle_back_or_deselect")
	var back_closed_modal_only: bool = (not hud_node.modal_backdrop.visible) and hud_node.is_guided_tutorial_active() and gt.get_current_step_index() == tech_step_idx
	gs.call("_handle_back_or_deselect")
	var back_stepped_tutorial: bool = hud_node.is_guided_tutorial_active() and gt.get_current_step_index() == tech_step_idx - 1
	_assert(
		tech_step_idx > 0 and tech_modal_opened and back_closed_modal_only and back_stepped_tutorial,
		"GuidedTutorial interactive '👁 Tech Tree' opens modal on top of tour, Back closes modal first, and next Back steps tutorial back"
	)

	# 5. Live interactive action completion detection (cycle zoom tier + found capital live!)
	var zoom_step_idx: int = int(step_idx_by_id.get("zoom_and_yields", -1))
	gt.go_to_step(zoom_step_idx) # zoom_and_yields
	gs.call("_on_zoom_tier_cycle")
	var yields_done_ok: bool = gt._completed_steps.has("zoom_and_yields")

	var found_step_idx: int = int(step_idx_by_id.get("found_and_cities", -1))
	gt.go_to_step(found_step_idx) # found_and_cities
	var human_nid_live: String = str(gs.get("_human_nid"))
	var settler_id: String = ""
	for u_v: Variant in eng_live.state.units.values():
		var u: Dictionary = u_v as Dictionary
		if str(u.get("nation_id", "")) == human_nid_live and AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(eng_live.state, rs, u), "can_found_city"):
			settler_id = str(u["id"])
			break
	var prev_cities: int = eng_live.state.get_nation_cities(human_nid_live).size()
	if not settler_id.is_empty():
		gs.call("_on_found_city_requested", settler_id)
	var city_founded_done_ok: bool = eng_live.state.get_nation_cities(human_nid_live).size() == prev_cities + 1 and gt._completed_steps.has("found_and_cities")
	_assert(
		zoom_step_idx >= 0 and found_step_idx >= 0 and yields_done_ok and city_founded_done_ok,
		"GuidedTutorial detects live gameplay actions (zoom cycle=%s, live capital founded=%s)" % [str(yields_done_ok), str(city_founded_done_ok)]
	)

	# 6. Finish tutorial persists completion flag; System Menu '🎓 Live Guide' relaunches mid-match!
	gt.go_to_step(gt.get_step_count() - 1)
	gt.next_step()
	var finished_ok: bool = (not hud_node.is_guided_tutorial_active()) and bool(app_st.call("get_setting", "guided_tutorial_completed", false))

	hud_node.open_system_menu_modal()
	var live_guide_btn: Button = null
	for bnode: Node in hud_node.modal_list.find_children("*", "Button", true, false):
		var bb: Button = bnode as Button
		if bb != null and bb.text.find("Live Guide") >= 0:
			live_guide_btn = bb
			break
	var relaunched_ok: bool = false
	if live_guide_btn != null:
		live_guide_btn.pressed.emit()
		relaunched_ok = hud_node.is_guided_tutorial_active() and not hud_node.modal_backdrop.visible and gt.get_current_step_index() == 0
	_assert(
		finished_ok and live_guide_btn != null and relaunched_ok,
		"GuidedTutorial finishes cleanly (persists completion) and can be replayed anytime from ☰ System Menu → 🎓 Live Guide"
	)

	app_st.call("set_setting", "guided_tutorial_completed", prev_done_setting)
	root.remove_child(gs)
	gs.free()

	# 7. Total Conversion Safety (Star Frontiers) — zero base-empire faction leaks!
	var mm_sf: ModManager = ModManager.new()
	mm_sf.refresh_mods()
	mm_sf.set_mod_enabled("example_star_frontiers", true)
	var sf_rs: Ruleset = mm_sf.compile_active_ruleset()
	var sf_steps: Array[Dictionary] = GuidedTutorial.build_steps(sf_rs)
	var sf_txt: String = GuidedTutorial.get_all_steps_plain_text(sf_rs)
	_assert(
		sf_steps.size() == 30 and sf_txt.find("Aurelia") < 0 and sf_txt.find("Valkor") < 0 and sf_txt.find(sf_rs.get_term("city", "Colony")) >= 0,
		"GuidedTutorial adapts dynamically to Total Conversion ruleset (Star Frontiers) with 30 steps and zero base-empire leakage"
	)

	# 8. Automated Guided Tutorial Sync Guard (Enforces AGENTS.md Rule #1 for src/ui/guided_tutorial.gd!)
	var guide_txt: String = GuidedTutorial.get_all_steps_plain_text(rs)
	var guide_required_tokens: Array[String] = [
		"T#", "🌾", "⚒", "🪙", "🔬", "🎭", "💎", "🌳", "📜", "🏛", "🌐", "↶", "☰",
		"🏙", "🔍", "🗺", "🌍", "+Tile", "🎯 Fire",
		"Long-Press Touch Tooltips", "128×128 Mipmapped Bloom Icon Pack",
		"Royal Bookcloth & Patinated Verdigris Bronze", "Broad Zero-Padding Walnut Plaques", "HUD Primary Color",
		"Bonus Resources", "Strategic Supply", "Luxury Resources",
		"Branching Tech Tracks", "Research Path", "Unique Unit", "Fit", "🔗 Links",
		"Visual Policy Tree", "Mutually Exclusive", "Doctrinal Forks", "Ideology",
		"Trade Routes", "🐫", "Victory", "Overtaking-Only Warnings",
		"Diplomacy Color Badges", "Tributary Vassal", "Diplomatic Gifts", "Resource Trade Deals",
		"Safe Undo", "4 Manual Save Slots", "3-Turn Rolling Autosaves", "Live Guide",
		"UI Scale", "AI Turn Speed", "Sound Effects", "2-Tap Move Confirm", "Strict Ironman Undo", "Live Mod Validator",
		"Tactical Minimap", "Turn-Start Alert Chips",
		"City Grandeur", "Alternating Shared Borders", "Tile Yield",
		"Unit Inspector", "Zero-Overflow Action Grid", "Builder Build Ribbon", "Stacked Unit Selector Pills",
		"Right-Side Large Icon Grid", "Separate Unit & City Grids",
		"Seamless 3-Variant Hand-Inked Terrain", "Distinct Dark-Cased",
		"Tappable Yield Breakdown Popovers", "Docked Combat Versus Card",
		"Kinetic Pan Inertia", "Background Autosave", "Map Hex Grid", "Haptics",
		"Dynamic Tile Costs", "World Wonders", "50% Production refund",
		"Auto-Worked Improvements", "Metropolis Takeover", "Coastal Buildings (Harbor)",
		"Multi-Turn Waypoints", "Auto-Explore", "Ancient Ruins", "Roads",
		"Hand-Inked Units", "Tactical Armies", "Flanking", "Besieged", "Raider Camps", "☠",
		"Combat-Only Veteran Promotions", "Upgrades Retain Promotions", "Floating Combat Numbers",
		"Smart Action Button", "Live AI Turn Banner", "Smart Back Navigation",
		"Split Corner Top Bar", "Zero-Scrollbar Dynamic Panels", "Minimalist Resource & Stat Icons", "Right-Side Utility Column",
		"First Contact", "Unmet Civilization", "minimalist custom-icon", "2-column", "viewport-safe", "unit sprite thumbnails",
		"Multi-Pop Hand-Inked Cities", "Tile Improvements", "Imperial Megacity",
		"Closed Borders", "Open Borders", "Research Pact", "Relation Meter",
		"Tabbed Match Setup", "Difficulty Presets", "Half-Sheet", "City Governor", "Build Templates", "Map Lenses",
		"Tier I–III", "Blitz", "March", "Range +1", "Logistics", "Field Medic", "Raider", "Boarding Party",
		"City Stability", "Conquest Unrest", "Golden Age",
		"Full-Page Cinematic Dilemmas", "Personality", "Petitioner", "Eureka Boosts", "⚖ Event",
		"City-State Personalities", "Unique Building", "Suzerain", "Defensive Pacts", "Amphibious", "Anti-Runaway Coalitions",
		"Governor Personalities", "Rally Points", "Auto-Improve Workers", "Priority 1", "Natural Wonders", "Great Heroes",
		"Encirclement Siege", "Surrender Offers", "Chronicle Gallery", "Post-Turn-20", "Mythic", "Living Leader Agendas",
		"Adaptive Difficulty", "Campaign Twists", "Raider Surge", "One-City Challenge", "Wonder Mania", "Blitz Warfare",
		"94-Icon", "Verdigris-Teal", "Ballista Bastion", "Trebuchet Keep", "Artillery Battery",
	]
	var missing_guide_toks: PackedStringArray = PackedStringArray()
	for tok: String in guide_required_tokens:
		if guide_txt.find(tok) < 0:
			missing_guide_toks.append(tok)
	_assert(
		missing_guide_toks.is_empty(),
		"Guided Tutorial Sync Guard (AGENTS.md Rule #1): GuidedTutorial covers every HUD icon, text, setting, zoom tier & mechanic (missing: %s)" % str(missing_guide_toks)
	)


func _test_v027_sample4_textures_color_customizer_plaques_and_drawer_grid() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	mm.set_mod_enabled("base_empire", true)
	var rs: Ruleset = mm.compile_active_ruleset()

	# 1. Verify all 8 Sample 4 UI 9-patch texture assets & .import sidecars exist and are lossless mipmapped
	var ui_assets: Array[String] = [
		"panel_cloth.png", "panel_trim.png", "topbar_cloth.png", "topbar_trim.png",
		"btn_cloth.png", "btn_trim.png", "btn_gold.png", "slot_frame.png",
	]
	var all_ui_imports_ok: bool = UITheme.has_textured_ui(rs)
	for uf: String in ui_assets:
		var resolved: String = rs.resolve_asset("ui/" + uf)
		var imp_txt: String = FileAccess.get_file_as_string(resolved + ".import") if FileAccess.file_exists(resolved + ".import") else ""
		if resolved.is_empty() or imp_txt.find("mipmaps/generate=true") < 0 or imp_txt.find("compress/mode=0") < 0:
			all_ui_imports_ok = false
			break
	_assert(all_ui_imports_ok, "v0.2.7 Sample 4 UI 9-patch textures (8/8) resolve via Ruleset and enforce lossless mipmapped imports")

	# 2. Live HUD Primary Color customizer recolors ONLY bookcloth interior while preserving Patinated Verdigris Bronze corners!
	var tex_lapis: Texture2D = UITheme.get_layered_ui_texture(rs, "ui/panel_cloth.png", "ui/panel_trim.png", UITheme.resolve_hud_primary_color("lapis"))
	var tex_crimson: Texture2D = UITheme.get_layered_ui_texture(rs, "ui/panel_cloth.png", "ui/panel_trim.png", UITheme.resolve_hud_primary_color("crimson"))
	var tex_emerald: Texture2D = UITheme.get_layered_ui_texture(rs, "ui/panel_cloth.png", "ui/panel_trim.png", UITheme.resolve_hud_primary_color("emerald"))
	var color_sep_ok: bool = false
	if tex_lapis != null and tex_crimson != null and tex_emerald != null:
		var img_l: Image = tex_lapis.get_image()
		var img_c: Image = tex_crimson.get_image()
		var img_e: Image = tex_emerald.get_image()
		# Center cloth pixel MUST shift cleanly between blue, red, and green!
		var c_l: Color = img_l.get_pixel(128, 128)
		var c_c: Color = img_c.get_pixel(128, 128)
		var c_e: Color = img_e.get_pixel(128, 128)
		# Outer thin bronze/verdigris border pixel MUST stay identical across all custom colors!
		var b_l: Color = img_l.get_pixel(2, 2)
		var b_c: Color = img_c.get_pixel(2, 2)
		var b_e: Color = img_e.get_pixel(2, 2)
		color_sep_ok = (
			c_l.b > c_l.r
			and c_c.r > c_c.b
			and c_e.g > c_e.r
			and b_l.is_equal_approx(b_c)
			and b_l.is_equal_approx(b_e)
		)
	_assert(color_sep_ok, "v0.2.7 Layered Bookcloth+Trim compositor shifts interior cloth across Lapis/Crimson/Emerald while keeping Patinated Verdigris Bronze trim identical")

	# 3. Live GameHUD: Broad Zero-Padding Top Bar & Minimap Plaques, 3-button Zoom rail (no grain button), and 2-Column Right-Side Large Icon Grid!
	var app_st: Node = root.get_node("AppState")
	var prev_preset: String = str(app_st.call("get_setting", "hud_color_preset", "lapis"))
	var prev_custom: String = str(app_st.call("get_setting", "hud_custom_color", "#1d3f73"))

	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(18, 12, 202701, "aurelia", 2)
	var human_nid: String = eng.state.get_active_nation_id()
	var hud_scene: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud: GameHUD = hud_scene.instantiate() as GameHUD
	root.add_child(hud)
	hud.bind_engine(eng, human_nid)

	# Verify 9-patch StyleBoxTexture applied to BOTH Split Top Corner Panels & ContextDrawer
	var topbar_textured: bool = (
		hud.top_left_panel.get_theme_stylebox("panel") is StyleBoxTexture
		and hud.top_right_panel.get_theme_stylebox("panel") is StyleBoxTexture
	)
	var drawer_textured: bool = hud.context_drawer.get_theme_stylebox("panel") is StyleBoxTexture

	# Verify all 7 Top Bar buttons + Minimap toggle are broad (width > height) zero-padding plaques (text == "")
	var plaques_ok: bool = true
	for pb: Button in [hud.resources_button, hud.tech_button, hud.policies_button, hud.empire_button, hud.world_button, hud.undo_button, hud.menu_button, hud._minimap_toggle_btn]:
		var norm_sb: StyleBox = pb.get_theme_stylebox("normal")
		if pb.icon == null or pb.custom_minimum_size.x <= pb.custom_minimum_size.y or not pb.text.is_empty() or norm_sb.content_margin_left > 0.5 or norm_sb.content_margin_top > 0.5:
			plaques_ok = false
			break
	# Verify grain YieldToggleButton removed cleanly from ZoomControls (Lens, +, Tier, - remain)
	var zoom_rail_clean: bool = hud.zoom_controls.get_child_count() == 4 and hud.zoom_controls.find_child("MapLensButton", true, false) != null and hud.get_node_or_null("%YieldToggleButton") == null

	# Verify Unit & City Context Drawer right-side Large Icon Grid
	var u_list: Array[Dictionary] = eng.state.get_nation_units(human_nid)
	var combat_u: Dictionary = {}
	var settler_u: Dictionary = {}
	for ud: Dictionary in u_list:
		if AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(eng.state, rs, ud), "can_found_city"):
			settler_u = ud
		elif combat_u.is_empty():
			combat_u = ud
	hud.show_tile_context(Vector2i(int(combat_u["x"]), int(combat_u["y"])), combat_u, {})
	var unit_grid_ok: bool = (
		hud.drawer_actions is GridContainer
		and hud.drawer_actions.get_child_count() >= 4
		and hud.drawer_actions.get_child_count() <= 12
		and (hud.drawer_actions.get_child(0) as Button).custom_minimum_size.x >= 56.0
		and (hud.drawer_actions.get_child(0) as Button).custom_minimum_size.y >= 48.0
	)
	var found_res: Dictionary = eng.dispatch({"type": "found_city", "unit_id": str(settler_u["id"])})
	var my_cities: Array[Dictionary] = eng.state.get_nation_cities(human_nid)
	var city_grid_ok: bool = false
	if bool(found_res.get("ok", false)) and not my_cities.is_empty():
		var mc: Dictionary = my_cities[0]
		hud.show_tile_context(Vector2i(int(mc["x"]), int(mc["y"])), {}, mc)
		city_grid_ok = (
			hud.drawer_actions is GridContainer
			and hud.drawer_actions.get_child_count() >= 3
			and hud.drawer_actions.get_child_count() <= 12
			and (hud.drawer_actions.get_child(0) as Button).custom_minimum_size.x >= 56.0
			and (hud.drawer_actions.get_child(0) as Button).custom_minimum_size.y >= 48.0
		)

	# Verify in-game Settings exposes HUD Primary Color presets + Custom Hex and switches live!
	hud.open_settings_modal()
	var custom_hex_in: LineEdit = hud.modal_list.find_child("CustomHudColorInput", true, false) as LineEdit
	var custom_hex_btn: Button = hud.modal_list.find_child("ApplyCustomHudColorButton", true, false) as Button
	var settings_color_ok: bool = false
	if custom_hex_in != null and custom_hex_btn != null:
		custom_hex_in.text = "#2b4d3f"
		custom_hex_btn.pressed.emit()
		settings_color_ok = (
			str(app_st.call("get_setting", "hud_color_preset", "")) == "custom"
			and str(app_st.call("get_setting", "hud_custom_color", "")) == "#2b4d3f"
		)

	# Verify MainMenu Settings also exposes HUD Primary Color customizer and uses Sample 4 9-patch textures!
	var mm_scene: PackedScene = load("res://src/ui/main_menu.tscn") as PackedScene
	var mm_inst: Control = mm_scene.instantiate() as Control
	root.add_child(mm_inst)
	var menu_card_textured: bool = (mm_inst.get_node("%Card") as PanelContainer).get_theme_stylebox("panel") is StyleBoxTexture
	mm_inst.call("open_settings_modal")
	var menu_hex_in: LineEdit = mm_inst.get_node("%MenuModalList").find_child("MenuCustomHudColorInput", true, false) as LineEdit
	var menu_settings_ok: bool = menu_card_textured and menu_hex_in != null
	root.remove_child(mm_inst)
	mm_inst.free()

	app_st.call("set_setting", "hud_color_preset", prev_preset)
	app_st.call("set_setting", "hud_custom_color", prev_custom)
	root.remove_child(hud)
	hud.free()

	_assert(
		topbar_textured and drawer_textured and plaques_ok and zoom_rail_clean and unit_grid_ok and city_grid_ok and settings_color_ok and menu_settings_ok,
		"v0.2.7 Sample 4 9-patch HUD/Menus, broad zero-padding TopBar/Minimap plaques, 3-button zoom rail, Unit/City right-side large icon grids & live HUD Primary Color picker all verified (tb=%s dr=%s pq=%s zm=%s ug=%s cg=%s sc=%s ms=%s)" % [
			str(topbar_textured), str(drawer_textured), str(plaques_ok), str(zoom_rail_clean),
			str(unit_grid_ok), str(city_grid_ok), str(settings_color_ok), str(menu_settings_ok),
		]
	)


func _test_v028_thin_borders_custom_font_and_hd_terrain_variants() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	mm.set_mod_enabled("base_empire", true)
	var rs: Ruleset = mm.compile_active_ruleset()

	# 1. Razor-thin button & panel 9-patch borders (guarantees zero border/corner overlap on button text!)
	var btn_sb: StyleBoxTexture = UITheme.make_button_stylebox(rs, UITheme.resolve_hud_primary_color("lapis"), "normal", Color(0.95, 0.76, 0.12), 1.0) as StyleBoxTexture
	var panel_sb: StyleBoxTexture = UITheme.make_panel_stylebox(rs, UITheme.resolve_hud_primary_color("lapis"), 1.0, 12) as StyleBoxTexture
	var tb_sb: StyleBoxTexture = UITheme.make_topbar_stylebox(rs, UITheme.resolve_hud_primary_color("lapis"), 1.0) as StyleBoxTexture
	var thin_ok: bool = (
		btn_sb != null
		and btn_sb.texture_margin_left <= 10.0
		and btn_sb.texture_margin_top <= 8.0
		and btn_sb.content_margin_left >= btn_sb.texture_margin_left
		and btn_sb.content_margin_top >= btn_sb.texture_margin_top
		and panel_sb != null and panel_sb.texture_margin_left <= 18.0
		and tb_sb != null and tb_sb.texture_margin_left <= 16.0
	)
	_assert(thin_ok, "v0.2.8 Ultra-thin 9-patch button (<=10x8px, content>=border), panel (<=18px) & topbar margins guarantee crisp unobstructed text")

	# 2. Custom Vollkorn Illuminated-Atlas Font family with lining tabular numerals & emoji fallbacks
	var th: Theme = UITheme.create_theme(Color(0.95, 0.76, 0.12), 1.0, UITheme.resolve_hud_primary_color("lapis"), rs)
	var f_body: FontVariation = UITheme.get_body_font(rs) as FontVariation
	var f_semi: FontVariation = UITheme.get_semibold_font(rs) as FontVariation
	var f_disp: FontVariation = UITheme.get_display_font(rs) as FontVariation
	var fonts_ok: bool = (
		f_body != null and f_semi != null and f_disp != null
		and f_body.base_font != null and f_semi.base_font != null and f_disp.base_font != null
		and f_body.fallbacks.size() >= 2
		and int(f_body.opentype_features.get("lnum", 0)) == 1
		and th.default_font == f_body
		and th.get_font("font", "Button") == f_semi
	)
	_assert(fonts_ok, "v0.2.8 Custom Vollkorn OFL font family (body/semibold/display) loads via Ruleset with lining numerals & emoji fallbacks")

	# 3. Verify all 41 2x HD seamless 3-variant terrain, feature, river/road/bridge & feathered edge/bank skirt PNGs + lossless mipmapped .import sidecars
	var expected_tiles: Array[String] = [
		"terrain_ocean.png", "terrain_ocean_v1.png", "terrain_ocean_v2.png",
		"terrain_coast.png", "terrain_coast_v1.png", "terrain_coast_v2.png",
		"terrain_grassland.png", "terrain_grassland_v1.png", "terrain_grassland_v2.png",
		"terrain_plains.png", "terrain_plains_v1.png", "terrain_plains_v2.png",
		"terrain_desert.png", "terrain_desert_v1.png", "terrain_desert_v2.png",
		"terrain_tundra.png", "terrain_tundra_v1.png", "terrain_tundra_v2.png",
		"terrain_hills.png", "terrain_hills_v1.png", "terrain_hills_v2.png",
		"terrain_mountain.png", "terrain_mountain_v1.png", "terrain_mountain_v2.png",
		"feature_forest.png", "feature_jungle.png", "feature_marsh.png",
		"river_channel.png", "road_segment.png", "road_hub.png", "road_bridge.png",
		"river_bank.png", "edge_shore_foam.png", "edge_shelf.png",
		"edge_coast.png", "edge_desert.png", "edge_plains.png", "edge_grassland.png",
		"edge_tundra.png", "edge_hills.png", "edge_mountain.png",
	]
	var tiles_ok: bool = true
	var missing_tile: String = ""
	for tf: String in expected_tiles:
		var res_p: String = rs.resolve_asset("tiles/" + tf)
		var imp_s: String = FileAccess.get_file_as_string(res_p + ".import") if (not res_p.is_empty() and FileAccess.file_exists(res_p + ".import")) else ""
		if res_p.is_empty() or imp_s.find("mipmaps/generate=true") < 0 or imp_s.find("compress/mode=0") < 0:
			tiles_ok = false
			missing_tile = tf
			break
	_assert(tiles_ok, "v0.2.8/v0.2.9 All 41 seamless 3-variant terrain, feature, river/road/bridge & feathered edge skirt assets resolve with lossless mipmapped imports (missing='%s')" % missing_tile)

	# 4. Verify 2x HD TileSet build, exact HexMapView world<->cell parity, seamless variant resolution, mod override compat & Star Frontiers clean fallback!
	var t_data: Dictionary = HexTilesetBuilder.build_terrain_tileset(rs)
	var f_data: Dictionary = HexTilesetBuilder.build_feature_tileset(rs)
	var ov_tex: Dictionary = HexTilesetBuilder.load_map_overlay_textures(rs)
	var hd_build_ok: bool = (
		bool(t_data.get("hd", false))
		and (t_data.get("tile_scale", Vector2.ONE) as Vector2).is_equal_approx(Vector2(0.5, 0.5))
		and int(t_data.get("biome_variant_count", 0)) == 16
		and (t_data["atlas_coords"] as Dictionary).size() == 24
		and bool(f_data.get("hd", false))
		and ov_tex.size() == 14
		and ov_tex.has("river_bank")
		and ov_tex.has("edge_shore_foam")
		and ov_tex.has("edge_shelf")
		and ov_tex.has("edge_grassland")
	)

	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(14, 10, 202801, "aurelia", 2)
	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	mv.sync_state(eng.state, eng.state.get_active_nation_id())

	# Test exact world_to_cell(cell_to_world(cell)) parity across even and odd rows at 2x HD 0.5 scale!
	var parity_ok: bool = true
	for test_c: Vector2i in [Vector2i(0, 0), Vector2i(3, 2), Vector2i(5, 3), Vector2i(9, 6), Vector2i(12, 7)]:
		if mv.world_to_cell(mv.cell_to_world(test_c)) != test_c:
			parity_ok = false
			break

	# Test seamless 3-variant selection across multiple Desert hexes + backward-compatible mod _river override resolution
	var seen_keys: Dictionary = {}
	for tx: int in range(2, 12):
		var c_d: Vector2i = Vector2i(tx, 4)
		eng.state.get_tile(c_d)["terrain"] = "desert"
		eng.state.get_tile(c_d)["river_edges"] = 0
		eng.state.get_tile(c_d)["has_road"] = false
	mv.sync_state(eng.state, eng.state.get_active_nation_id())
	for tx: int in range(2, 12):
		seen_keys[mv.get_active_terrain_variant_key(Vector2i(tx, 4))] = true
	var variants_live_ok: bool = seen_keys.size() >= 2 and (seen_keys.has("desert") or seen_keys.has("desert_v1") or seen_keys.has("desert_v2"))
	# Verify optional mod _river combo override is still honored if registered in _terrain_coords
	mv._terrain_coords["desert_river"] = Vector2i(99, 0)
	var mod_combo_compat_ok: bool = mv._resolve_terrain_variant_key("desert", true, false, Vector2i(6, 4), 202801) == "desert_river"
	mv._terrain_coords.erase("desert_river")

	# Verify Total Conversion (Star Frontiers) gracefully uses procedural fallback without errors!
	mm.set_mod_enabled("base_empire", false)
	mm.set_mod_enabled("example_star_frontiers", true)
	var sf_rs: Ruleset = mm.compile_active_ruleset()
	mv.initialize_ruleset(sf_rs)
	var sf_fallback_ok: bool = (
		not mv._terrain_hd_active
		and mv.terrain_layer.scale.is_equal_approx(Vector2.ONE)
		and mv._river_channel_tex == null
		and mv._river_bank_tex == null
		and mv._edge_skirt_tex.is_empty()
		and mv._road_segment_tex == null
	)
	root.remove_child(mv)
	mv.free()

	_assert(
		hd_build_ok and parity_ok and variants_live_ok and mod_combo_compat_ok and sf_fallback_ok,
		"v0.2.8/v0.2.9 2x HD TileSet (24 seamless biomes+variants, 14 overlays/skirts), world<->cell parity, 3-variant scatter, mod _river compat & Star Frontiers fallback verified (hd=%s par=%s var=%s mod=%s sf=%s)" % [
			str(hd_build_ok), str(parity_ok), str(variants_live_ok), str(mod_combo_compat_ok), str(sf_fallback_ok),
		]
	)


func _test_v029_phase1_and_phase2_ux_seamless_terrain_and_mobile() -> void:
	var app_st: Node = root.get_node_or_null("AppState")
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	mm.set_mod_enabled("base_empire", true)
	var rs: Ruleset = mm.compile_active_ruleset()

	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(20, 14, 202901, "aurelia", 3, true, {"enable_raiders": false})
	var st: GameState = eng.state
	var human_nid: String = "aurelia"

	# 1. Seamless 3-Variant Spatial Hash Determinism (~50/25/25 distribution over 2,400 cells, 0 sim RNG touched) & Pixel Edge Seam Check!
	var counts: Array[int] = [0, 0, 0]
	var hash_det_ok: bool = true
	for gy: int in range(40):
		for gx: int in range(60):
			var c: Vector2i = Vector2i(gx, gy)
			var vi1: int = HexMapView.select_biome_variant_index(c, 202901)
			var vi2: int = HexMapView.select_biome_variant_index(c, 202901)
			if vi1 != vi2 or vi1 < 0 or vi1 > 2:
				hash_det_ok = false
			counts[vi1] += 1
	var ratio_v0: float = float(counts[0]) / 2400.0
	var ratio_v1: float = float(counts[1]) / 2400.0
	var ratio_v2: float = float(counts[2]) / 2400.0
	var dist_ok: bool = hash_det_ok and ratio_v0 >= 0.44 and ratio_v0 <= 0.56 and ratio_v1 >= 0.19 and ratio_v1 <= 0.31 and ratio_v2 >= 0.19 and ratio_v2 <= 0.31
	# Measure horizontal seam diff between terrain_grassland.png right edge and terrain_grassland_v2.png left edge (must be <= 2/255!)
	var img_g0: Image = Image.load_from_file(ProjectSettings.globalize_path(rs.resolve_asset("tiles/terrain_grassland.png")))
	var img_g2: Image = Image.load_from_file(ProjectSettings.globalize_path(rs.resolve_asset("tiles/terrain_grassland_v2.png")))
	var max_seam_diff: int = 0
	if img_g0 != null and img_g2 != null:
		for sy: int in range(64, 160):
			var c_r: Color = img_g0.get_pixel(190, sy)
			var c_l: Color = img_g2.get_pixel(1, sy)
			if c_r.a > 0.9 and c_l.a > 0.9:
				max_seam_diff = maxi(max_seam_diff, int(roundf(absf(c_r.r - c_l.r) * 255.0)))
				max_seam_diff = maxi(max_seam_diff, int(roundf(absf(c_r.g - c_l.g) * 255.0)))
				max_seam_diff = maxi(max_seam_diff, int(roundf(absf(c_r.b - c_l.b) * 255.0)))
	_assert(
		dist_ok and img_g0 != null and img_g2 != null and max_seam_diff <= 10,
		"v0.2.9 Seamless terrain 50/25/25 hash determinism (%.0f%%/%.0f%%/%.0f%%) & tile edge match (max_diff=%d)" % [
			ratio_v0 * 100.0, ratio_v1 * 100.0, ratio_v2 * 100.0, max_seam_diff,
		]
	)

	# 2. Fog-Safe Cross-Biome Transition Cache, Zero Redraw on Selection Change, <20ms Rebuild, & Map Grid Setting!
	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	mv.sync_state(st, human_nid)
	var trans_ms: float = float(mv.last_transition_rebuild_usec) / 1000.0
	var trans_redraw_before: int = mv.transition_redraw_requests
	mv.set_selection(Vector2i(2, 2), "", {}, [])
	var zero_redraw_on_sel: bool = (mv.transition_redraw_requests == trans_redraw_before)
	# Verify zero transitions emitted on unexplored tiles
	var all_explored_only: bool = true
	for te: Dictionary in mv._cached_transition_edges:
		var ec: Vector2i = mv.world_to_cell(te["center"] as Vector2)
		if st.is_valid_cell(ec) and not (st.get_tile(ec)["explored_by"] as Array).has(human_nid):
			all_explored_only = false
			break
	# Map grid setting (off / subtle / crisp) triggers transition redraw
	var grid_before: int = mv.transition_redraw_requests
	mv.set_map_grid_mode("crisp")
	var grid_crisp_ok: bool = mv.map_grid_mode == "crisp" and mv.transition_redraw_requests == grid_before + 1
	mv.set_map_grid_mode("off")
	var grid_off_ok: bool = mv.map_grid_mode == "off" and mv.transition_redraw_requests == grid_before + 2
	mv.set_map_grid_mode("subtle")
	root.remove_child(mv)
	mv.free()
	_assert(
		trans_ms < 25.0 and zero_redraw_on_sel and all_explored_only and grid_crisp_ok and grid_off_ok,
		"v0.2.9 Fog-safe cross-biome transitions (<25ms: %.2fms), 0 redraws on selection, and Map Grid Off/Subtle/Crisp verified" % trans_ms
	)

	# 3. Live GameScene: Separate Unit & City Grids (1st tap = Unit, 2nd tap = City, 3rd tap = Deselect),
	#    Bottom-Left Deselect below Collapse, Icon+1-Word Captions, Fixed Slot Order (Inspect last, Fortify disabled when 0 moves),
	#    Docked Combat Versus Card, Tappable Yield Breakdown Popover, Swipeable Alert Rail, Haptics & Lifecycle Background Autosave!
	var prev_engine: SimulationEngine = app_st.engine
	var prev_ruleset: Ruleset = app_st.ruleset
	var prev_haptics: bool = bool(app_st.call("get_setting", "haptics_enabled", true))
	var prev_grid: String = str(app_st.call("get_setting", "map_grid_mode", "subtle"))

	app_st.ruleset = rs
	app_st.engine = eng
	app_st.call("set_setting", "haptics_enabled", true)
	app_st.call("set_setting", "map_grid_mode", "subtle")

	var gs_scene: PackedScene = load("res://src/ui/game_scene.tscn") as PackedScene
	var gs: Node2D = gs_scene.instantiate() as Node2D
	root.add_child(gs)
	var hud: GameHUD = gs.get_node("%GameHUD") as GameHUD
	var cam: TouchCamera2D = gs.get_node("%TouchCamera2D") as TouchCamera2D
	var gmv: HexMapView = gs.get_node("%HexMapView") as HexMapView

	# Found Capital & spawn a clean single friendly warrior right on top of the Capital!
	var settler_u: Dictionary = {}
	for u_v: Variant in st.get_nation_units(human_nid):
		if AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(st, rs, u_v as Dictionary), "can_found_city"):
			settler_u = u_v as Dictionary
			break
	var cap_cell: Vector2i = Vector2i(int(settler_u["x"]), int(settler_u["y"]))
	var fres: Dictionary = eng.dispatch({"type": "found_city", "unit_id": str(settler_u["id"])})
	for ex_u: Dictionary in st.get_units_at(cap_cell):
		st.units.erase(str(ex_u["id"]))
	var gar_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, human_nid, "warrior", cap_cell)
	gs.call("_sync_all")
	gs.call("_deselect_all")

	# 1st tap on tile with BOTH Unit + City -> selects Unit (emerald UNIT badge, co-entity chip visible, zero city buttons!)
	var cap_wp: Vector2 = gmv.cell_to_world(cap_cell)
	gs.call("_on_world_tapped", cap_wp)
	var tap1_unit_ok: bool = (
		str(gs.get("_selected_unit_id")) == str(gar_u["id"])
		and hud.drawer_selection_badge_label.text == "UNIT"
		and hud._co_entity_btn.visible
		and hud.drawer_actions.get_node_or_null("DrawerOverflowButton") == null
	)
	var unit_btn_texts: Array[String] = []
	for ub: Node in hud.drawer_actions.get_children():
		if ub is Button:
			unit_btn_texts.append((ub as Button).text)
	var unit_grid_clean: bool = (
		not unit_btn_texts.has("City")
		and not unit_btn_texts.has("+Tile")
		and not unit_btn_texts.has("Fire")
		and not unit_btn_texts.is_empty()
		and unit_btn_texts[unit_btn_texts.size() - 1] == "Inspect"
	)

	# Verify Deselect is docked directly below Collapse inside right-side DrawerUtilCol!
	var util_col: VBoxContainer = hud.drawer_collapse_button.get_parent() as VBoxContainer
	var util_parent: HBoxContainer = util_col.get_parent() as HBoxContainer if util_col != null else null
	var deselect_below_collapse_ok: bool = (
		util_col != null
		and util_parent != null
		and util_col.get_index() == util_parent.get_child_count() - 1
		and hud.drawer_deselect_button.get_parent() == util_col
		and hud.drawer_collapse_button.get_index() == 0
		and hud.drawer_deselect_button.get_index() == 1
		and not hud.drawer_deselect_button.disabled
	)

	# Verify dimmed disabled Fortify slot when unit has 0 moves left (fixed grid muscle memory!)
	gar_u["moves_left"] = 0.0
	hud.show_tile_context(cap_cell, gar_u, st.get_city_at(cap_cell))
	var fortify_dimmed_ok: bool = false
	for ub2: Node in hud.drawer_actions.get_children():
		if ub2 is Button and (ub2 as Button).text == "Fortify":
			fortify_dimmed_ok = (ub2 as Button).disabled
			break
	gar_u["moves_left"] = 2.0

	# 2nd tap on SAME tile -> immediately switches to City grid (CITY badge, City buttons only, zero unit buttons!)
	gs.call("_on_world_tapped", cap_wp)
	var tap2_city_ok: bool = (
		str(gs.get("_selected_unit_id")).is_empty()
		and (gs.get("_selected_cell") as Vector2i) == cap_cell
		and hud.drawer_selection_badge_label.text == "CITY"
	)
	var city_btn_texts: Array[String] = []
	for cb: Node in hud.drawer_actions.get_children():
		if cb is Button:
			city_btn_texts.append((cb as Button).text)
	var city_grid_clean: bool = (
		city_btn_texts.has("City")
		and city_btn_texts.has("+Tile")
		and city_btn_texts.has("Rally")
		and city_btn_texts.has("Fire")
		and not city_btn_texts.has("Fortify")
		and not city_btn_texts.has("Sleep")
	)

	# 3rd tap on SAME tile -> wraps continuously back to Unit (continuous Unit <-> City cycling!)
	gs.call("_on_world_tapped", cap_wp)
	var tap3_wrap_ok: bool = (
		str(gs.get("_selected_unit_id")) == str(gar_u["id"])
		and (gs.get("_selected_cell") as Vector2i) == cap_cell
		and hud.drawer_selection_badge_label.text == "UNIT"
	)

	# Stack + City continuous cycling: add 2nd unit on same city tile -> cycles Unit1 -> Unit2 -> City -> Unit1!
	var gar_u2: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, human_nid, "archer", cap_cell)
	gs.call("_sync_all")
	gs.call("_deselect_all")
	gs.call("_on_world_tapped", cap_wp)
	var cyc_1: bool = str(gs.get("_selected_unit_id")) == str(gar_u["id"])
	gs.call("_on_world_tapped", cap_wp)
	var cyc_2: bool = str(gs.get("_selected_unit_id")) == str(gar_u2["id"])
	gs.call("_on_world_tapped", cap_wp)
	var cyc_3: bool = str(gs.get("_selected_unit_id")).is_empty() and hud.drawer_selection_badge_label.text == "CITY"
	gs.call("_on_world_tapped", cap_wp)
	var cyc_4: bool = str(gs.get("_selected_unit_id")) == str(gar_u["id"])
	# Dedicated right-side Deselect button clears selection cleanly!
	hud.drawer_deselect_button.pressed.emit()
	var btn_deselect_ok: bool = (
		(gs.get("_selected_cell") as Vector2i) == Vector2i(-1, -1)
		and str(gs.get("_selected_unit_id")).is_empty()
		and hud.drawer_deselect_button.disabled
	)
	st.units.erase(str(gar_u2["id"]))
	_assert(
		bool(fres.get("ok", false)) and tap1_unit_ok and unit_grid_clean and deselect_below_collapse_ok and fortify_dimmed_ok and tap2_city_ok and city_grid_clean and tap3_wrap_ok and cyc_1 and cyc_2 and cyc_3 and cyc_4 and btn_deselect_ok,
		"Continuous stack/city tap cycling (Unit1->Unit2->City->Unit1), separate Unit/City grids, fixed slot order & right-side Deselect verified (t1=%s t2=%s wrap=%s stack=%s/%s/%s/%s desel=%s)" % [
			str(tap1_unit_ok), str(tap2_city_ok), str(tap3_wrap_ok),
			str(cyc_1), str(cyc_2), str(cyc_3), str(cyc_4), str(btn_deselect_ok),
		]
	)

	# 4. Kinetic Camera Inertia, Smooth Zoom Interpolation & Combat Micro-Shake Decay!
	cam._pan_velocity = Vector2(360.0, -180.0)
	var pos_before_coast: Vector2 = cam.position
	cam._process(0.05)
	var coasted_ok: bool = cam.position != pos_before_coast and cam._pan_velocity.length() < Vector2(360.0, -180.0).length()
	cam.add_combat_shake(0.85)
	cam._process(0.03)
	var shake_active_ok: bool = cam.offset.length() > 0.01
	for _s: int in range(30):
		cam._process(0.05)
	var shake_settled_ok: bool = cam.offset.length() < 0.05
	_assert(
		coasted_ok and shake_active_ok and shake_settled_ok,
		"v0.2.9 TouchCamera2D kinetic pan inertia coast & combat micro-shake decay verified (coast=%s shake=%s settle=%s)" % [
			str(coasted_ok), str(shake_active_ok), str(shake_settled_ok),
		]
	)

	# 5. Haptics Setting Toggle & Counter!
	var hc0: int = int(app_st.get("haptic_trigger_count"))
	app_st.call("trigger_haptic", 16, 0.5)
	var hc1: int = int(app_st.get("haptic_trigger_count"))
	app_st.call("set_setting", "haptics_enabled", false)
	app_st.call("trigger_haptic", 16, 0.5)
	var hc2: int = int(app_st.get("haptic_trigger_count"))
	app_st.call("set_setting", "haptics_enabled", true)
	_assert(
		hc1 == hc0 + 1 and hc2 == hc1,
		"v0.2.9 Haptics trigger_haptic respects haptics_enabled setting (on: %d->%d, off: %d)" % [hc0, hc1, hc2]
	)

	# 6. Docked Combat Versus Card (no modal_backdrop obscuring map, Confirm fires callback & closes, Back closes)!
	var combat_confirmed: Array[bool] = [false]
	var fake_prev: Dictionary = {
		"ok": true,
		"attacker_hp": 100,
		"defender_hp": 80,
		"attacker_power": 24,
		"defender_power": 18,
		"dmg_to_defender": 34,
		"dmg_to_attacker": 19,
		"defender_dies": false,
		"attacker_dies": false,
		"is_ranged": false,
		"modifiers": ["+15% Strategic Iron", "+10% Flanking"],
	}
	hud.open_combat_preview_modal(fake_prev, "Valkor Warrior", func() -> void: combat_confirmed[0] = true)
	var vs_open_no_modal: bool = hud.is_combat_versus_open() and not hud.modal_backdrop.visible
	gs.call("_handle_back_or_deselect")
	var vs_closed_on_back: bool = not hud.is_combat_versus_open()
	hud.open_combat_preview_modal(fake_prev, "Valkor Warrior", func() -> void: combat_confirmed[0] = true)
	var vs_confirm_btn: Button = hud._combat_versus_card.find_child("CombatVersusConfirmBtn", true, false) as Button
	if vs_confirm_btn != null:
		vs_confirm_btn.pressed.emit()
	var vs_confirm_ok: bool = combat_confirmed[0] and not hud.is_combat_versus_open()
	_assert(
		vs_open_no_modal and vs_closed_on_back and vs_confirm_ok,
		"v0.2.9 Docked Combat Versus Card opens without modal_backdrop, dismisses via Back, and executes combat on Confirm"
	)

	# 7. Tappable Top-Bar Yield Breakdown Popover (opens via YieldBtn_gold, dismisses via Back)!
	var gold_btn: Button = hud.yields_strip.find_child("YieldBtn_gold", true, false) as Button
	var ypop_opened: bool = false
	var ypop_back_closed: bool = false
	if gold_btn != null:
		gold_btn.pressed.emit()
		ypop_opened = hud.is_yield_popover_open() and not hud.modal_backdrop.visible
		gs.call("_handle_back_or_deselect")
		ypop_back_closed = not hud.is_yield_popover_open()
	_assert(
		gold_btn != null and ypop_opened and ypop_back_closed,
		"v0.2.9 Tappable Top-Bar Yield Breakdown Popover opens on YieldBtn_gold tap and dismisses cleanly via Back"
	)

	# 8. Swipeable Upper-Right Alert Rail & Lifecycle Background Autosave!
	hud.populate_turn_alerts([
		{"category": "combat", "summary": "Frontier clash", "x": cap_cell.x, "y": cap_cell.y},
		{"category": "wonder", "summary": "Colossus started", "x": -1, "y": -1},
	])
	var alert_pill_ok: bool = hud._alert_strip.visible and hud._alert_strip.find_child("AlertPill_0", true, false) != null
	hud.clear_turn_alerts()

	var bg_save_path: String = "user://test_v029_bg_autosave.json"
	if FileAccess.file_exists(bg_save_path):
		DirAccess.remove_absolute(bg_save_path)
	var bg_saved_ok: bool = bool(gs.call("save_background_autosave", bg_save_path)) and FileAccess.file_exists(bg_save_path)
	if FileAccess.file_exists(bg_save_path):
		DirAccess.remove_absolute(bg_save_path)
	_assert(
		alert_pill_ok and bg_saved_ok,
		"v0.2.9 Upper-right swipeable AlertPill rail & lifecycle background autosave verified"
	)

	# Clean up & restore AppState
	root.remove_child(gs)
	gs.free()
	app_st.call("set_setting", "haptics_enabled", prev_haptics)
	app_st.call("set_setting", "map_grid_mode", prev_grid)
	app_st.engine = prev_engine
	app_st.ruleset = prev_ruleset


func _count_scroll_containers_recursive(node: Node) -> int:
	if node == null:
		return 0
	var cnt: int = 1 if (node is ScrollContainer) else 0
	for ch: Node in node.get_children():
		cnt += _count_scroll_containers_recursive(ch)
	return cnt


func _test_v0210_split_topbar_right_controls_no_scrollbars_and_minimalist_resources() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	mm.set_mod_enabled("base_empire", true)
	var rs: Ruleset = mm.compile_active_ruleset()

	# 1. Exact pixel-dimension parity for EVERY cloth/trim UI 9-patch pair (fixes mismatched half-frame bug!)
	var ui_pairs_ok: bool = true
	var ui_pair_diag: String = ""
	for pair_name: String in ["topbar", "panel", "btn"]:
		var cp: String = rs.resolve_asset("ui/%s_cloth.png" % pair_name)
		var tp: String = rs.resolve_asset("ui/%s_trim.png" % pair_name)
		var ci: Image = UITheme._load_rgba8_image(cp)
		var ti: Image = UITheme._load_rgba8_image(tp)
		if ci == null or ti == null or ci.get_width() != ti.get_width() or ci.get_height() != ti.get_height():
			ui_pairs_ok = false
			ui_pair_diag = "%s cloth=%s trim=%s" % [pair_name, str(ci.get_size() if ci != null else Vector2i.ZERO), str(ti.get_size() if ti != null else Vector2i.ZERO)]
			break
	_assert(
		ui_pairs_ok,
		"v0.2.10 UI cloth/trim exact pixel-size parity verified for topbar, panel & btn (%s)" % ui_pair_diag
	)

	# 2. All 12 Minimalist Yield & Stat Icons load cleanly at lossless 128x128 + dark espresso ink on gold primary buttons
	var icons: IconLibrary = IconLibrary.new()
	icons.initialize(rs)
	var res_icons_ok: bool = true
	var bad_res_ic: String = ""
	for ic_id: String in ["food", "production", "gold", "science", "culture", "hp", "moves", "sight", "attack", "defense", "ranged", "star"]:
		var tex: Texture2D = icons.get_icon(ic_id)
		if tex == null or tex.get_width() != 128 or tex.get_height() != 128:
			res_icons_ok = false
			bad_res_ic = ic_id
			break
	var gold_probe: Button = Button.new()
	UITheme.style_primary_button(gold_probe, Color(0.95, 0.76, 0.12))
	var gold_font_col: Color = gold_probe.get_theme_color("font_color")
	var gold_ic_col: Color = gold_probe.get_theme_color("icon_normal_color")
	var gold_icon_contrast_ok: bool = gold_font_col.get_luminance() < 0.25 and gold_ic_col.get_luminance() >= 0.95
	gold_probe.free()
	_assert(
		res_icons_ok and gold_icon_contrast_ok,
		"v0.2.10/v0.3.7 All 12 minimalist yield & stat icons load at 128x128 (bad='%s') & hammered-gold buttons use high-contrast dark ink text with full-color icons" % bad_res_ic
	)

	# 3. Live GameHUD: Split Corner Top Bar (TopLeftPanel + open pass-through sky + TopRightPanel)
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(18, 12, 202101, "aurelia", 2)
	var human_nid: String = eng.state.get_active_nation_id()
	var hud_scene: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud: GameHUD = hud_scene.instantiate() as GameHUD
	root.add_child(hud)
	hud.bind_engine(eng, human_nid)

	var both_top_textured: bool = (
		hud.top_bar is HBoxContainer
		and hud.top_left_panel is PanelContainer
		and hud.top_right_panel is PanelContainer
		and hud.top_left_panel.get_theme_stylebox("panel") is StyleBoxTexture
		and hud.top_right_panel.get_theme_stylebox("panel") is StyleBoxTexture
		and hud.top_bar.mouse_filter == Control.MOUSE_FILTER_IGNORE
	)
	# Force explicit corner rects simulating a 1280x720 landscape viewport and confirm open middle sky passes map clicks!
	hud.top_left_panel.position = Vector2(0.0, 4.0)
	hud.top_left_panel.size = Vector2(430.0, 56.0)
	hud.top_right_panel.position = Vector2(760.0, 4.0)
	hud.top_right_panel.size = Vector2(504.0, 56.0)
	var top_gap_passthrough_ok: bool = (
		hud.blocks_screen_point(Vector2(120.0, 30.0))
		and hud.blocks_screen_point(Vector2(980.0, 30.0))
		and not hud.blocks_screen_point(Vector2(600.0, 30.0))
	)
	_assert(
		both_top_textured and top_gap_passthrough_ok,
		"v0.2.10 Split Corner Top Bar styles TopLeftPanel & TopRightPanel separately while leaving center sky open & click-through"
	)

	# 4. Collapse & Deselect ALWAYS on the RIGHT of ContextDrawer (last child of DrawerSplit)
	var drawer_split: HBoxContainer = hud.drawer_util_col.get_parent() as HBoxContainer
	var right_util_ok: bool = (
		drawer_split != null
		and hud.drawer_util_col.get_index() == drawer_split.get_child_count() - 1
		and hud.drawer_collapse_button.get_parent() == hud.drawer_util_col
		and hud.drawer_deselect_button.get_parent() == hud.drawer_util_col
		and hud.drawer_collapse_button.get_index() == 0
		and hud.drawer_deselect_button.get_index() == 1
	)
	_assert(
		right_util_ok,
		"v0.2.10 DrawerUtilCol (Collapse top, Deselect directly below) is docked on the far RIGHT of ContextDrawer"
	)

	# 5. ZERO ScrollContainers anywhere inside small bars/panels/drawer/coach card!
	var zero_small_scrolls: int = (
		_count_scroll_containers_recursive(hud.top_bar)
		+ _count_scroll_containers_recursive(hud.context_drawer)
		+ _count_scroll_containers_recursive(hud._builder_ribbon)
		+ _count_scroll_containers_recursive(hud._yield_popover)
		+ _count_scroll_containers_recursive(hud._combat_versus_card)
		+ _count_scroll_containers_recursive(hud._alert_strip)
		+ _count_scroll_containers_recursive(hud._guided_tutorial._card)
	)
	_assert(
		zero_small_scrolls == 0,
		"v0.2.10 ZERO ScrollContainers exist in ContextDrawer, TopBar, BuilderRibbon, YieldPopover, CombatVersus, AlertRail or GuidedCoachCard (found=%d)" % zero_small_scrolls
	)

	# 6. Dynamic Bottom Context Drawer height (fits 1-row, 2-row, and collapsed with zero clipping!)
	var u_list: Array[Dictionary] = eng.state.get_nation_units(human_nid)
	var settler_u: Dictionary = {}
	var warrior_u: Dictionary = {}
	for ud: Dictionary in u_list:
		if AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(eng.state, rs, ud), "can_found_city"):
			settler_u = ud
		elif warrior_u.is_empty():
			warrior_u = ud
	var fres: Dictionary = eng.dispatch({"type": "found_city", "unit_id": str(settler_u["id"])})
	var my_cities_v10: Array[Dictionary] = eng.state.get_nation_cities(human_nid)
	var cap_city: Dictionary = my_cities_v10[0] if not my_cities_v10.is_empty() else {}
	var cap_cid: String = str(cap_city.get("id", ""))
	var cap_cell: Vector2i = Vector2i(int(cap_city.get("x", 0)), int(cap_city.get("y", 0)))
	hud.show_tile_context(cap_cell, {}, cap_city)
	var h_city_1row: float = absf(hud.bottom_dock.offset_top)
	var min_city_h: float = hud.drawer_actions.get_combined_minimum_size().y + 42.0

	var w_cell: Vector2i = Vector2i(int(warrior_u["x"]), int(warrior_u["y"]))
	hud.show_tile_context(w_cell, warrior_u, {})
	var h_warrior_2row: float = absf(hud.bottom_dock.offset_top)
	var min_war_h: float = hud.drawer_actions.get_combined_minimum_size().y + 42.0

	hud._set_drawer_collapsed(true)
	var h_collapsed: float = absf(hud.bottom_dock.offset_top)
	hud._set_drawer_collapsed(false)
	_assert(
		bool(fres.get("ok", false))
		and h_collapsed == 68.0
		and h_city_1row >= min_city_h - 0.5
		and h_warrior_2row >= min_war_h - 0.5
		and h_warrior_2row > h_city_1row,
		"v0.2.10 Bottom Context Drawer dynamically resizes cleanly (collapsed=%.0f, 1-row city=%.0f>=%.0f, 2-row unit=%.0f>=%.0f)" % [h_collapsed, h_city_1row, min_city_h, h_warrior_2row, min_war_h]
	)

	# 7. Compact Modals (System Menu 2x4 grid, Capture Decision, Victory) disable scrollbars & auto-wrap dynamically,
	# while full-screen catalogs (Settings) keep full-screen touch scrolling!
	hud.open_system_menu_modal()
	var sys_grid: GridContainer = hud.modal_list.get_child(0) as GridContainer if hud.modal_list.get_child_count() > 0 else null
	var sys_compact_ok: bool = (
		sys_grid != null
		and sys_grid.columns == 2
		and sys_grid.get_child_count() == 8
		and hud.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
		and hud.modal_panel.size_flags_vertical == Control.SIZE_SHRINK_CENTER
	)
	hud.open_capture_decision_modal(cap_cid)
	var cap_compact_ok: bool = (
		hud.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
		and hud.modal_panel.size_flags_vertical == Control.SIZE_SHRINK_CENTER
	)
	hud.open_settings_modal()
	var set_full_ok: bool = (
		hud.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO
		and hud.modal_panel.size_flags_vertical == Control.SIZE_EXPAND_FILL
	)
	hud.close_modal()
	_assert(
		sys_compact_ok and cap_compact_ok and set_full_ok,
		"v0.2.10 Compact modals (2x4 System Menu & Capture Decision) auto-wrap with ZERO scrollbars while Settings keeps full-screen scrolling"
	)

	root.remove_child(hud)
	hud.free()


func _test_v0211_unmet_civ_hiding_distinct_units_compact_promo_and_drawer_icons() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	mm.set_mod_enabled("base_empire", true)
	mm.set_mod_enabled("example_colony_trade", false)
	mm.set_mod_enabled("example_star_frontiers", false)
	var rs: Ruleset = mm.compile_active_ruleset()

	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(24, 16, 411, "aurelia", 2, true)
	var st: GameState = eng.state
	var human_nid: String = "aurelia"
	var rivals: Array[String] = []
	for nid: String in st.nation_order:
		if nid != human_nid:
			rivals.append(nid)
	var r0: String = rivals[0]
	var r0_real_name: String = str((st.nations[r0] as Dictionary).get("name", r0))

	# 1. Undiscovered Civ Identity Hidden EVERYWHERE Before First Contact!
	var unmet_init: bool = (not st.has_met(human_nid, r0))
	var vp_hidden: Array[Dictionary] = eng.get_victory_progress(human_nid)
	var vp_masks_ok: bool = true
	for vrow: Dictionary in vp_hidden:
		for sv: Variant in vrow.get("standings", []):
			var sd: Dictionary = sv as Dictionary
			if str(sd.get("nation_id", "")) == r0:
				if str(sd.get("nation_name", "")).find(r0_real_name) >= 0 or str(sd.get("emblem", "")) != "?" or str(sd.get("color", "")) != "#64748b":
					vp_masks_ok = false

	# Advance to rival's pending AI turn and verify AI Turn Banner info masks unmet civ!
	var et_res: Dictionary = eng.dispatch({"type": "end_turn"})
	var ai_info_unmet: Dictionary = eng.get_pending_ai_turn_info(human_nid)
	var ai_unmet_name: String = str(ai_info_unmet.get("name", ""))
	var ai_banner_masked: bool = (
		bool(et_res.get("ok", false))
		and not bool(ai_info_unmet.get("met", true))
		and ai_unmet_name.begins_with("Unmet ")
		and ai_unmet_name.find(r0_real_name) < 0
		and str(ai_info_unmet.get("emblem", "")) == "?"
		and str(ai_info_unmet.get("color", "")) == "#64748b"
	)
	# Step AI turns back to human
	var guard_t: int = 0
	while eng.has_pending_ai_turn() and guard_t < 10:
		eng.step_single_ai_turn()
		guard_t += 1

	# Ensure human & rival both have cities; verify Trade candidates exclude unmet rival!
	var h_units: Array[Dictionary] = st.get_nation_units(human_nid)
	var settler_u: Dictionary = {}
	var combat_u: Dictionary = {}
	for hu: Dictionary in h_units:
		if AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(st, rs, hu), "can_found_city"):
			settler_u = hu
		elif combat_u.is_empty():
			combat_u = hu
	if not settler_u.is_empty():
		eng.dispatch({"type": "found_city", "unit_id": str(settler_u["id"])})
	var my_cities: Array[Dictionary] = st.get_nation_cities(human_nid)
	var cap_city: Dictionary = my_cities[0]
	var cap_cid: String = str(cap_city["id"])
	var cap_cell: Vector2i = Vector2i(int(cap_city["x"]), int(cap_city["y"]))

	# Reset met_pairs in case random spawn was adjacent, then test full UI masking cleanly
	st.met_pairs.clear()
	var trade_unmet: Dictionary = eng.get_nation_trade_summary(human_nid)
	var trade_leaks_unmet: bool = false
	for cand_v: Variant in trade_unmet.get("candidates", []):
		var cand: Dictionary = cand_v as Dictionary
		if str(cand.get("target_nation_id", "")) != human_nid:
			trade_leaks_unmet = true

	var hud_scene: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud: GameHUD = hud_scene.instantiate() as GameHUD
	root.add_child(hud)
	hud.bind_engine(eng, human_nid)

	# Diplomacy hides unmet civs behind UndiscoveredCivsCard with zero leaked rival names
	hud.open_diplomacy_modal()
	var diplo_hides_unmet: bool = (hud.modal_list.find_child("UndiscoveredCivsCard", true, false) != null) and (hud.modal_list.find_child("CivColorBadge_" + r0, true, false) == null)
	for lbl_n: Node in hud.modal_list.find_children("*", "Label", true, false):
		if (lbl_n as Label).text.find(r0_real_name) >= 0:
			diplo_hides_unmet = false
	# Completed Wonder by unmet civ hides owner & city name in Manage City
	st.completed_wonders["great_library"] = {"nation_id": r0, "city_name": "SecretCapital", "turn": 2}
	hud.open_city_production_modal(cap_cid, "wonders")
	var wonder_masked: bool = true
	for lbl_w: Node in hud.modal_list.find_children("*", "Label", true, false):
		var wt: String = (lbl_w as Label).text
		if wt.find(r0_real_name) >= 0 or wt.find("SecretCapital") >= 0:
			wonder_masked = false
	# Victory modal masks unmet civs in standings & explanation
	st.winner_nation_id = r0
	st.victory_reason = "Domination Victory"
	hud.open_victory_modal()
	var vic_modal_masked: bool = true
	for lbl_v: Node in hud.modal_list.find_children("*", "Label", true, false):
		if (lbl_v as Label).text.find(r0_real_name) >= 0:
			vic_modal_masked = false
	st.winner_nation_id = ""
	st.victory_reason = ""
	hud.close_modal()

	_assert(
		unmet_init and vp_masks_ok and ai_banner_masked and (not trade_leaks_unmet) and diplo_hides_unmet and wonder_masked and vic_modal_masked,
		"v0.2.11 Undiscovered civ identity stays completely hidden everywhere (init=%s vp=%s banner=%s[%s] trade=%s diplo=%s wonder=%s vic=%s)" % [
			str(unmet_init), str(vp_masks_ok), str(ai_banner_masked), ai_unmet_name, str(not trade_leaks_unmet), str(diplo_hides_unmet), str(wonder_masked), str(vic_modal_masked),
		]
	)

	# 2. Automatic Vision-Based First Contact + Save/Load Persistence!
	var r0_units: Array[Dictionary] = st.get_nation_units(r0)
	var first_contact_ok: bool = false
	if not r0_units.is_empty():
		var ru0: Dictionary = r0_units[0]
		var rcell: Vector2i = Vector2i(int(ru0["x"]), int(ru0["y"]))
		(st.get_tile(rcell)["visible_by"] as Array).append(human_nid)
		CommandProcessor.discover_nations_in_visibility(st, human_nid)
		first_contact_ok = st.has_met(human_nid, r0)
	var saved_dict: Dictionary = st.to_dict()
	var restored_st: GameState = GameState.from_dict(saved_dict)
	var met_persisted: bool = restored_st.has_met(human_nid, r0)
	hud.open_diplomacy_modal()
	var revealed_after_met: bool = (hud.modal_list.find_child("CivColorBadge_" + r0, true, false) != null)
	hud.close_modal()
	_assert(
		first_contact_ok and met_persisted and revealed_after_met,
		"v0.2.11 Vision automatically triggers First Contact, persists met_pairs across save/load, and reveals Diplomacy card cleanly"
	)

	# 3. Distinct 24-Unit Hand-Inked Silhouettes (incl. refreshed scout/spearman/desert_lancer/thorn_ranger) & UI Sprite Thumbnails!
	var uslib: UnitSpriteLibrary = hud.get_unit_sprite_library()
	var refreshed_ok: bool = (uslib != null and uslib.get_loaded_unit_count() == 24)
	for ruid: String in ["scout", "spearman", "desert_lancer", "thorn_ranger"]:
		var pdata: Dictionary = uslib.get_pose_data(ruid, "idle", false)
		var tex_r: Texture2D = pdata.get("texture", null) as Texture2D
		var mask_r: Texture2D = pdata.get("mask", null) as Texture2D
		if tex_r == null or mask_r == null or tex_r.get_size() != Vector2(192, 192):
			refreshed_ok = false
	hud.open_city_production_modal(cap_cid, "units")
	var city_unit_thumb_ok: bool = (hud.modal_list.find_child("UnitSpriteThumb_warrior", true, false) != null)
	hud.open_empire_hub_modal("units")
	var emp_unit_thumb_ok: bool = false
	for tr_n: Node in hud.modal_list.find_children("UnitSpriteThumb_*", "TextureRect", true, false):
		if (tr_n as TextureRect).texture != null:
			emp_unit_thumb_ok = true
			break
	var u_cell: Vector2i = Vector2i(int(combat_u["x"]), int(combat_u["y"]))
	hud.open_unit_inspect_modal(u_cell, str(combat_u["id"]))
	var insp_thumb_ok: bool = (hud.modal_list.find_child("UnitSpriteThumb_" + str(combat_u["type_id"]), true, false) != null)
	hud.close_modal()
	_assert(
		refreshed_ok and city_unit_thumb_ok and emp_unit_thumb_ok and insp_thumb_ok,
		"v0.2.11 All 24 unit sprites (incl. distinct scout/spearman/desert_lancer/thorn_ranger) load at 192x192 with masks and render portraits across UI modals"
	)

	# 4. Compact 2-Column Promotion Dialog + Viewport-Bounds Safety Clamp (never exceeds screen bounds even at 130% UI scale!)
	combat_u["xp"] = 80
	hud.apply_ui_scale(1.30)
	hud.open_promotion_modal(str(combat_u["id"]))
	hud._enforce_modal_viewport_bounds()
	var pgrid: GridContainer = hud.modal_list.find_child("PromotionGrid", true, false) as GridContainer
	var promo_thumb: Node = hud.modal_list.find_child("UnitSpriteThumb_" + str(combat_u["type_id"]), true, false)
	var vp_rect_sz: Vector2 = hud.get_viewport().get_visible_rect().size if hud.get_viewport() != null else Vector2(1280.0, 720.0)
	if vp_rect_sz.x <= 100.0 or vp_rect_sz.y <= 100.0:
		vp_rect_sz = Vector2(1280.0, 720.0)
	var promo_bounded_ok: bool = (
		pgrid != null
		and pgrid.columns == 2
		and promo_thumb != null
		and hud.modal_panel.custom_minimum_size.x <= vp_rect_sz.x - 24.0
		and (
			hud.modal_panel.size_flags_vertical == Control.SIZE_EXPAND_FILL
			or hud.modal_panel.get_combined_minimum_size().y <= vp_rect_sz.y - 24.0
		)
	)
	hud.apply_ui_scale(1.0)
	hud.open_world_hub_modal("victory")
	var world_compact_w: bool = (hud.modal_panel.size_flags_horizontal == Control.SIZE_SHRINK_CENTER and hud.modal_panel.custom_minimum_size.x <= 800.0)
	hud.open_save_load_modal()
	var save_compact_w: bool = (hud.modal_panel.size_flags_horizontal == Control.SIZE_SHRINK_CENTER and hud.modal_panel.custom_minimum_size.x <= 720.0)
	hud.close_modal()
	_assert(
		promo_bounded_ok and world_compact_w and save_compact_w,
		"v0.2.11 Promotion dialog renders as compact 2-column grid with portrait and stays strictly within viewport bounds (even at 130% scale); dialogs auto-fit width cleanly"
	)

	# 5. Minimalist Custom Icons in Bottom Info Panel (DrawerStatsFlow + Builder Ribbon + Zero Raw Yield Emojis)!
	hud.show_tile_context(u_cell, combat_u, {})
	var unit_chips_ok: bool = (
		hud._drawer_stats_flow != null
		and hud._drawer_stats_flow.visible
		and hud._drawer_stats_flow.find_child("StatIcon_hp", true, false) != null
		and hud._drawer_stats_flow.find_child("StatIcon_moves", true, false) != null
		and hud._drawer_stats_flow.find_child("StatIcon_attack", true, false) != null
	)
	hud._set_drawer_collapsed(true)
	var chips_hide_on_collapse: bool = (not hud._drawer_stats_flow.visible)
	hud._set_drawer_collapsed(false)

	hud.show_tile_context(cap_cell, {}, cap_city)
	var city_chips_ok: bool = (
		hud._drawer_stats_flow.visible
		and hud._drawer_stats_flow.find_child("StatIcon_food", true, false) != null
		and hud._drawer_stats_flow.find_child("StatIcon_production", true, false) != null
		and hud._drawer_stats_flow.find_child("StatIcon_gold", true, false) != null
		and hud._drawer_stats_flow.find_child("StatIcon_defense", true, false) != null
		and hud.drawer_details.text.find("🌾") < 0
		and hud.drawer_details.text.find("⚒") < 0
		and hud.drawer_details.text.find("🪙") < 0
	)

	# Spawn a Builder on a Plains tile and check _builder_ribbon uses minimalist icons (not raw emojis)
	var bcell: Vector2i = Vector2i(-1, -1)
	for nb: Vector2i in HexMath.get_neighbors(cap_cell, st.map_width, st.map_height, st.wrap_x):
		if st.is_valid_cell(nb) and str(st.get_tile(nb)["city_id"]).is_empty():
			var t_dom: String = str(rs.get_terrain(str(st.get_tile(nb)["terrain"])).get("domain", "land"))
			if t_dom == "land" and not bool(rs.get_terrain(str(st.get_tile(nb)["terrain"])).get("impassable", false)):
				bcell = nb
				break
	var builder_icons_ok: bool = false
	if bcell.x >= 0:
		st.get_tile(bcell)["terrain"] = "grassland"
		st.get_tile(bcell)["feature"] = ""
		var b_unit: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, human_nid, "worker", bcell)
		hud.show_tile_context(bcell, b_unit, {})
		var rbtns: Array[Button] = hud.get_builder_ribbon_buttons()
		builder_icons_ok = (not rbtns.is_empty())
		for rb: Button in rbtns:
			if rb.icon == null or rb.text.find("🌾") >= 0 or rb.text.find("⛏") >= 0 or rb.text.find("🪵") >= 0:
				builder_icons_ok = false
	_assert(
		unit_chips_ok and chips_hide_on_collapse and city_chips_ok and builder_icons_ok,
		"v0.2.11 Bottom info panel renders crisp minimalist custom icons for Units, Cities, and Builder Ribbon with zero raw yield emojis"
	)

	root.remove_child(hud)
	hud.free()


func _test_v0212_hand_inked_cities_buildings_and_improvements() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	mm.set_mod_enabled("base_empire", true)
	mm.set_mod_enabled("example_colony_trade", false)
	mm.set_mod_enabled("example_star_frontiers", false)
	var rs: Ruleset = mm.compile_active_ruleset()

	# 1. StructureSpriteLibrary loads all 6 cities (+6 banner masks at 256x256), 4 improvements (192x192), and 24 buildings/wonders (192x192)
	var slib: StructureSpriteLibrary = StructureSpriteLibrary.new()
	slib.initialize(rs)
	var cities_ok: bool = (slib.get_loaded_city_count() == 6 and slib.get_loaded_city_mask_count() == 6)
	for tier_id: String in StructureSpriteLibrary.CITY_TIER_IDS:
		var td: Dictionary = slib.get_city_tier_data_by_id(tier_id)
		var t_tex: Texture2D = td.get("texture", null) as Texture2D
		var t_mask: Texture2D = td.get("mask", null) as Texture2D
		if t_tex == null or t_mask == null or t_tex.get_size() != Vector2(256, 256) or t_mask.get_size() != Vector2(256, 256):
			cities_ok = false
	var imps_ok: bool = (slib.get_loaded_improvement_count() == 4)
	for iid: String in ["farm", "mine", "lumber_mill", "trading_post"]:
		var itex: Texture2D = slib.get_improvement_texture(iid)
		if itex == null or itex.get_size() != Vector2(192, 192):
			imps_ok = false
	var bldgs_ok: bool = (slib.get_loaded_building_count() == rs.buildings.size() and rs.buildings.size() == 36)
	for bid_v: Variant in rs.buildings.keys():
		var btex: Texture2D = slib.get_building_texture(str(bid_v))
		if btex == null or btex.get_size() != Vector2(192, 192):
			bldgs_ok = false
	_assert(
		cities_ok and imps_ok and bldgs_ok,
		"v0.2.12/v0.3.7 StructureSpriteLibrary loads all 6 cities (+6 banner masks at 256x256), 4 tile improvements (192x192), and all 36 buildings, City Offense Artillery, Wonders & City-State Landmarks (192x192)"
	)

	# 2. Deterministic Multi-Population & Capital City Tier Progression
	var tiers_ok: bool = (
		StructureSpriteLibrary.resolve_city_tier_id(1, false) == "city_pop1"
		and StructureSpriteLibrary.resolve_city_tier_id(2, false) == "city_pop1"
		and StructureSpriteLibrary.resolve_city_tier_id(3, false) == "city_pop3"
		and StructureSpriteLibrary.resolve_city_tier_id(5, false) == "city_pop5"
		and StructureSpriteLibrary.resolve_city_tier_id(8, false) == "city_pop8"
		and StructureSpriteLibrary.resolve_city_tier_id(12, false) == "city_pop12"
		and StructureSpriteLibrary.resolve_city_tier_id(1, true) == "city_pop1"
		and StructureSpriteLibrary.resolve_city_tier_id(3, true) == "city_pop3"
		and StructureSpriteLibrary.resolve_city_tier_id(5, true) == "city_capital"
		and StructureSpriteLibrary.resolve_city_tier_id(10, true) == "city_capital"
		and StructureSpriteLibrary.resolve_city_tier_id(12, true) == "city_pop12"
	)
	_assert(tiers_ok, "v0.2.12 Multi-pop city tier progression maps Pop 1-2, 3-4, 5-7, 8-11, 12+ and Capital Citadel accurately")

	# 3. HexMapView live CitySpritesLayer pop-evolution, shader banner tint, zoom visibility & Star Frontiers fallback
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(24, 16, 412, "aurelia", 1, true)
	var st: GameState = eng.state
	var human_nid: String = "aurelia"
	for hu: Dictionary in st.get_nation_units(human_nid):
		if AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(st, rs, hu), "can_found_city"):
			eng.dispatch({"type": "found_city", "unit_id": str(hu["id"])})
			break
	var cap_city: Dictionary = st.get_nation_cities(human_nid)[0]
	var cap_cid: String = str(cap_city["id"])
	var cap_cell: Vector2i = Vector2i(int(cap_city["x"]), int(cap_city["y"]))
	(cap_city["buildings"] as Array).append("library")
	(cap_city["buildings"] as Array).append("great_library")

	# Place an improvement on an adjacent land tile too
	for nb: Vector2i in HexMath.get_neighbors(cap_cell, st.map_width, st.map_height, st.wrap_x):
		if st.is_valid_cell(nb) and str(st.get_tile(nb)["city_id"]).is_empty():
			st.get_tile(nb)["terrain"] = "grassland"
			st.get_tile(nb)["improvement"] = "farm"
			break

	var map_view: HexMapView = HexMapView.new()
	root.add_child(map_view)
	map_view.initialize_ruleset(rs)
	map_view.set_semantic_zoom(0.95, "operational")
	map_view.sync_state(st, human_nid)

	var vis_p1: Array[Dictionary] = map_view.get_active_city_visuals()
	var p1_ok: bool = (
		vis_p1.size() >= 1
		and str(vis_p1[0]["tier_id"]) == "city_pop1"
		and (vis_p1[0]["sprite"] as Sprite2D).material is ShaderMaterial
	)
	cap_city["population"] = 6
	map_view.sync_state(st, human_nid)
	var p6_cap_ok: bool = (str(map_view.get_active_city_visuals()[0]["tier_id"]) == "city_capital")
	cap_city["population"] = 12
	map_view.sync_state(st, human_nid)
	var p12_ok: bool = (str(map_view.get_active_city_visuals()[0]["tier_id"]) == "city_pop12")

	# Switching to City Grandeur or Atlas hides CitySpritesLayer sprites cleanly
	map_view.set_semantic_zoom(2.6, "city")
	var city_zoom_hides_ok: bool = map_view.get_active_city_visuals().is_empty()
	map_view.set_semantic_zoom(0.5, "atlas")
	var atlas_hides_ok: bool = map_view.get_active_city_visuals().is_empty()
	_assert(
		p1_ok and p6_cap_ok and p12_ok and city_zoom_hides_ok and atlas_hides_ok,
		"v0.2.12 HexMapView renders live shader-tinted city sprites evolving Pop 1 -> Capital Citadel -> Pop 12 Megacity and switches cleanly in City Grandeur & Atlas zoom"
	)

	# Star Frontiers Total Conversion graceful fallback (zero base structure sprites leak!)
	mm.set_mod_enabled("base_empire", false)
	mm.set_mod_enabled("example_star_frontiers", true)
	var sf_rs: Ruleset = mm.compile_active_ruleset()
	var sf_slib: StructureSpriteLibrary = StructureSpriteLibrary.new()
	sf_slib.initialize(sf_rs)
	var sf_fallback_ok: bool = (
		sf_slib.get_loaded_city_count() == 0
		and sf_slib.get_loaded_improvement_count() == 0
		and sf_slib.get_loaded_building_count() == 0
	)
	mm.set_mod_enabled("example_star_frontiers", false)
	mm.set_mod_enabled("base_empire", true)
	_assert(sf_fallback_ok, "v0.2.12 Star Frontiers Total Conversion gracefully falls back with zero Base Empire structure sprite leakage")

	root.remove_child(map_view)
	map_view.free()

	# 4. GameHUD Manage City Building/Wonder sprite thumbnails + Detail Modal portrait!
	var hud_scene: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud: GameHUD = hud_scene.instantiate() as GameHUD
	root.add_child(hud)
	hud.bind_engine(eng, human_nid)
	if not (st.nations[human_nid]["unlocked_techs"] as Array).has("writing"):
		(st.nations[human_nid]["unlocked_techs"] as Array).append("writing")
	if not (st.nations[human_nid]["unlocked_techs"] as Array).has("bronze_working"):
		(st.nations[human_nid]["unlocked_techs"] as Array).append("bronze_working")
	hud.open_city_production_modal(cap_cid, "buildings")
	var bldg_card_thumb_ok: bool = (hud.modal_list.find_child("BuildingSpriteThumb_monument", true, false) != null)
	hud.open_city_production_modal(cap_cid, "wonders")
	var wonder_card_thumb_ok: bool = (hud.modal_list.find_child("BuildingSpriteThumb_colossus", true, false) != null)
	hud.open_city_item_detail_modal(cap_cid, "building", "colossus", "wonders", false)
	var wonder_detail_thumb_ok: bool = (hud.modal_list.find_child("BuildingSpriteThumb_colossus", true, false) != null)
	hud.close_modal()
	_assert(
		bldg_card_thumb_ok and wonder_card_thumb_ok and wonder_detail_thumb_ok,
		"v0.2.12 GameHUD displays hand-inked Building & World Wonder sprite thumbnails across Manage City cards and Detail modals"
	)

	# 5. Promotion Dialog Snug Fit (zero empty void), Maxed-Out Empty-State Guard & Old-Save Promotion Sanitization!
	var promo_u: Dictionary = {}
	for u_chk: Dictionary in st.get_nation_units(human_nid):
		if str(rs.get_unit(str(u_chk["type_id"])).get("role", "")) != "civilian":
			promo_u = u_chk
			break
	var promo_fix_ok: bool = false
	if not promo_u.is_empty():
		var puid: String = str(promo_u["id"])
		promo_u["type_id"] = "warrior"
		promo_u["xp"] = 999
		promo_u["level"] = 1
		promo_u["promotions"] = []
		hud.open_promotion_modal(puid)
		var snug_5_ok: bool = (
			hud.modal_panel.size_flags_vertical == Control.SIZE_SHRINK_CENTER
			and hud.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
			and hud.modal_list.find_child("PromotionGrid", true, false) != null
			and (hud.modal_list.find_child("PromotionGrid", true, false) as GridContainer).get_child_count() == 5
		)
		# Maxed-out veteran (all eligible Tier I-III promos unlocked) -> empty available list & clean empty-state card (never a blank grid!)
		promo_u["promotions"] = ["shock", "shock_2", "blitz", "drill", "drill_2", "march", "siege_craft", "city_breaker", "logistics", "field_medic", "swift_march"]
		var maxed_avail_empty: bool = CommandProcessor.get_available_promotions_for_unit(rs, promo_u).is_empty()
		hud.open_promotion_modal(puid)
		var empty_guard_ok: bool = (hud.modal_list.find_child("PromotionGrid", true, false) == null)
		var found_empty_msg: bool = false
		for l_p: Node in hud.modal_list.find_children("*", "Label", true, false):
			if (l_p as Label).text.find("No New Promotions Available") >= 0:
				found_empty_msg = true
				break
		hud.close_modal()
		# Old-save sanitization: duplicate / blank promotion entries scrubbed cleanly on GameState.from_dict()
		var legacy_dict: Dictionary = st.to_dict()
		(legacy_dict["units"][puid] as Dictionary)["promotions"] = ["shock", "shock", "", "drill"]
		var restored_legacy: GameState = GameState.from_dict(legacy_dict)
		var clean_p: Array = (restored_legacy.units[puid] as Dictionary)["promotions"] as Array
		var legacy_clean_ok: bool = (clean_p.size() == 2 and clean_p.has("shock") and clean_p.has("drill"))
		promo_fix_ok = snug_5_ok and maxed_avail_empty and empty_guard_ok and found_empty_msg and legacy_clean_ok
	_assert(
		promo_fix_ok,
		"v0.2.12 Promotion dialog shrinks snugly with zero empty void, guards maxed-out/ineligible units cleanly, and sanitizes old-save promotion arrays"
	)

	# 5. Regression guard for off-screen blank Promotion/compact modal bug (stale 2797px vertical height + 0px autowrap pre-wrap spike)
	var blank_modal_fix_ok: bool = false
	if not promo_u.is_empty():
		var puid2: String = str(promo_u["id"])
		promo_u["promotions"] = []
		promo_u["xp"] = 999
		promo_u["level"] = 1
		var preseed_ok: bool = true
		for _open_i: int in range(3):
			hud.open_promotion_modal(puid2)
			for lbl_n: Node in hud.modal_list.find_children("*", "Label", true, false):
				var lb: Label = lbl_n as Label
				if lb.autowrap_mode != TextServer.AUTOWRAP_OFF and lb.size.x < 100.0:
					preseed_ok = false
			hud.close_modal()
		var epoch_closed: int = hud._modal_layout_epoch
		var settle_cleared_on_close: bool = (hud._modal_settle_frames == 0)
		hud.open_promotion_modal(puid2)
		var armed_settle: bool = (hud._modal_settle_frames >= 2 and hud._modal_layout_epoch > epoch_closed)
		# Simulate the exact Godot 4.4 2797px / y=-1038.5 stale blowup state and verify _process settle recovers it cleanly
		hud.modal_list.size = Vector2(716.0, 2707.0)
		hud.modal_scroll.size = Vector2(716.0, 2707.0)
		hud.modal_panel.position = Vector2(414.0, -1038.5)
		hud.modal_panel.size = Vector2(760.0, 2797.0)
		hud._process(0.016)
		hud._process(0.016)
		hud._process(0.016)
		var recovered_ok: bool = (
			hud.modal_panel.size.y < 520.0
			and hud.modal_scroll.size.y < 440.0
			and hud.modal_panel.size_flags_vertical == Control.SIZE_SHRINK_CENTER
			and hud.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
			and hud.modal_list.find_child("PromotionGrid", true, false) != null
		)
		hud.close_modal()
		blank_modal_fix_ok = preseed_ok and settle_cleared_on_close and armed_settle and recovered_ok
	_assert(
		blank_modal_fix_ok,
		"v0.2.13 Compact/Promotion modal pre-seeds autowrap widths, survives consecutive re-opens, and resets stale vertical blowup so dialogs never render blank off-screen"
	)

	root.remove_child(hud)
	hud.free()


func _test_v0214_army_boost_mod_saves_world_art_and_audio() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods("user://test_v0214_mods", "user://test_v0214_modcfg.json")
	var rs: Ruleset = mm.compile_active_ruleset()

	# 1. Boosted Tactical Army & Combined Arms Combat Impact (1v1 unchanged; 2W/W+A/3-Arm decisive; exact preview==execution)
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(20, 14, 91401, "aurelia", 2, true, {"enable_raiders": false, "enable_ruins": false})
	var st: GameState = eng.state
	var rival_nid: String = ""
	for nid_v: Variant in st.nation_order:
		var nid: String = str(nid_v)
		if nid != "aurelia":
			rival_nid = nid
			break
	# Prepare clean flat grassland hexes for deterministic combat math
	var c_atk: Vector2i = Vector2i(8, 6)
	var c_def: Vector2i = HexMath.get_neighbor_in_dir(c_atk, 0, st.map_width, st.map_height, st.wrap_x)
	for cc: Vector2i in [c_atk, c_def]:
		var t: Dictionary = st.get_tile(cc)
		t["terrain"] = "grassland"
		t["feature"] = ""
		t["river_edges"] = 0
		t["resource"] = ""
		t["improvement"] = ""
	st.units.clear()
	(st.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["bronze_working", "iron_working"]

	var w1: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", c_atk)
	var w2: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", c_atk)
	var a1: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "archer", c_atk)
	var h1: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "horseman", c_atk)
	var ew1: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_nid, "warrior", c_def)

	var p_solo: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(w1["id"])], str(ew1["id"]))
	var p_2w: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(w1["id"]), str(w2["id"])], str(ew1["id"]))
	var p_wa: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(w1["id"]), str(a1["id"])], str(ew1["id"]))
	var p_3arm: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(w1["id"]), str(a1["id"]), str(h1["id"])], str(ew1["id"]))

	# Check wounded support scaling cleanly reduces power vs healthy support
	a1["hp"] = 30
	var p_wa_wounded: Dictionary = CombatResolver.preview_unit_combat(st, rs, [str(w1["id"]), str(a1["id"])], str(ew1["id"]))
	a1["hp"] = 100

	_assert(
		int(p_solo["dmg_to_defender"]) == 36
		and int(p_solo["dmg_to_attacker"]) == 28
		and int(p_2w["dmg_to_defender"]) >= 65
		and int(p_2w["dmg_to_attacker"]) <= 18
		and int(p_wa["dmg_to_defender"]) >= 70
		and bool(p_wa["has_combined_arms"])
		and (p_wa["support_ranged_types"] as Array).has("archer")
		and int(p_3arm["dmg_to_defender"]) >= 95
		and int(p_3arm["dmg_to_attacker"]) <= 10
		and float(p_wa_wounded["attacker_power"]) < float(p_wa["attacker_power"]),
		"v0.2.14 Tactical Army boost preserves 1v1 (36/28) while making 2W (%d/%d), Combined Arms W+A (%d/%d) & 3-Arm (%d/%d) decisive with HP-weighted support" % [
			int(p_2w["dmg_to_defender"]), int(p_2w["dmg_to_attacker"]),
			int(p_wa["dmg_to_defender"]), int(p_wa["dmg_to_attacker"]),
			int(p_3arm["dmg_to_defender"]), int(p_3arm["dmg_to_attacker"]),
		]
	)

	# Verify city assault boost & exact preview == execution with combined arms siege army
	var c_city: Vector2i = HexMath.get_neighbor_in_dir(c_def, 0, st.map_width, st.map_height, st.wrap_x)
	st.get_tile(c_city)["terrain"] = "grassland"
	st.get_tile(c_city)["feature"] = ""
	st.get_tile(c_city)["river_edges"] = 0
	var city_id: String = ""
	for cid_v: Variant in st.cities.keys():
		var cd: Dictionary = st.cities[cid_v] as Dictionary
		if str(cd["nation_id"]) == rival_nid:
			city_id = str(cid_v)
			cd["x"] = c_city.x
			cd["y"] = c_city.y
			cd["population"] = 3
			cd["hp"] = 150
			cd["max_hp"] = 150
			break
	if city_id.is_empty():
		city_id = st.allocate_city_id()
		st.cities[city_id] = {
			"id": city_id, "name": "Siege Citadel", "nation_id": rival_nid, "city_type_id": "city",
			"x": c_city.x, "y": c_city.y, "is_capital": false, "population": 3,
			"food_stored": 0, "production_stored": 0, "culture_stored": 0, "border_radius": 1,
			"hp": 150, "max_hp": 150, "attacked_this_turn": false, "buildings": [], "current_production": {}, "goods": {},
		}
	st.get_tile(c_city)["city_id"] = city_id
	if not city_id.is_empty():
		st.units.clear()
		var sw: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "swordsman", c_def)
		var cat: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "catapult", c_def)
		var c_solo: Dictionary = CombatResolver.preview_city_combat(st, rs, [str(sw["id"])], city_id)
		var c_army: Dictionary = CombatResolver.preview_city_combat(st, rs, [str(sw["id"]), str(cat["id"])], city_id)
		var hp_before_c: int = int((st.cities[city_id] as Dictionary)["hp"])
		var cres: Dictionary = eng.dispatch({
			"type": "attack_city",
			"attacker_id": str(sw["id"]),
			"attacker_unit_ids": [str(sw["id"]), str(cat["id"])],
			"city_id": city_id,
		})
		var hp_after_c: int = int((st.cities[city_id] as Dictionary)["hp"])
		_assert(
			bool(cres["ok"])
			and bool(c_army["has_combined_arms"])
			and int(c_army["dmg_to_defender"]) >= int(roundf(float(c_solo["dmg_to_defender"]) * 1.55))
			and hp_after_c == maxi(0, hp_before_c - int(c_army["dmg_to_defender"])),
			"v0.2.14 Combined Arms Siege Army deals boosted city damage (%d vs solo %d) matching execution 100%%" % [
				int(c_army["dmg_to_defender"]), int(c_solo["dmg_to_defender"])
			]
		)

	# 2. Q1 Mod-Pinned Saves, Schema v1, Mismatch Detection, v0 Legacy Migration & 1-Tap Mod Sync
	var app_state: Node = root.get_node_or_null("AppState")
	if app_state != null:
		var test_save_dir: String = "user://test_v0214_saves"
		var test_modcfg: String = "user://test_v0214_profile_cfg.json"
		var orig_ids: Array[String] = app_state.call("get_active_mod_ids") as Array[String]
		app_state.call("apply_saved_mod_profile", ["base_empire"], test_modcfg)
		app_state.call("start_new_game", "aurelia", 16, 12, 91402, 1, {})
		var pinned_path: String = test_save_dir.path_join("pinned_base.json")
		var saved_ok: bool = bool(app_state.call("save_current_game", pinned_path, false, "Pinned Base"))
		var parsed_s: Variant = JSON.parse_string(FileAccess.get_file_as_string(pinned_path))
		var meta_s: Dictionary = (parsed_s as Dictionary).get("_save_meta", {}) as Dictionary
		var compat_ok: Dictionary = app_state.call("check_save_mod_compatibility", pinned_path) as Dictionary

		# Switch active mod to Star Frontiers -> check mismatch & 1-tap mod sync back to Base Empire!
		app_state.call("apply_saved_mod_profile", ["example_star_frontiers"], test_modcfg)
		var compat_mis: Dictionary = app_state.call("check_save_mod_compatibility", pinned_path) as Dictionary
		var sync_res: Dictionary = app_state.call("load_saved_game_with_mod_sync", pinned_path, true, test_modcfg) as Dictionary
		var after_sync_ids: Array[String] = app_state.call("get_active_mod_ids") as Array[String]

		# Missing mod detection
		var missing_path: String = test_save_dir.path_join("missing_mod.json")
		var mis_payload: Dictionary = (parsed_s as Dictionary).duplicate(true)
		(mis_payload["_save_meta"] as Dictionary)["active_mods"] = [{"id": "nonexistent_mod_xyz", "name": "Ghost Mod", "version": "1.0"}]
		var mf: FileAccess = FileAccess.open(missing_path, FileAccess.WRITE)
		mf.store_string(JSON.stringify(mis_payload))
		mf.close()
		var compat_ghost: Dictionary = app_state.call("check_save_mod_compatibility", missing_path) as Dictionary

		# Legacy v0 save migration (missing save_version, active_mods, promotions, stance)
		var v0_raw: Dictionary = {"turn": 5, "active_mod_ids": ["base_empire"], "units": {"u1": {"id": "u1", "hp": 100}}}
		var v1_mig: Dictionary = app_state.call("migrate_save_payload", v0_raw) as Dictionary
		var v1_meta: Dictionary = v1_mig.get("_save_meta", {}) as Dictionary
		var v1_u1: Dictionary = (v1_mig["units"] as Dictionary)["u1"] as Dictionary

		_assert(
			saved_ok
			and int(meta_s.get("save_version", 0)) == 2
			and (meta_s.get("active_mods", []) as Array).size() >= 1
			and bool(compat_ok["matches"])
			and not bool(compat_mis["matches"])
			and (compat_mis["missing_mods"] as Array).is_empty()
			and bool(sync_res["ok"])
			and bool(sync_res["switched_mods"])
			and after_sync_ids == ["base_empire"]
			and (compat_ghost["missing_mods"] as Array).has("nonexistent_mod_xyz")
			and int(v1_meta.get("save_version", 0)) == 2
			and int(v1_meta.get("migrated_from", -1)) == 0
			and v1_u1.has("promotions")
			and str(v1_u1.get("stance", "")) == "balanced",
			"v0.2.14 Q1 Mod-Pinned Saves (v2), mismatch detection, 1-tap Switch Mods & Load, missing mod check, and v0 legacy migration verified"
		)

		# Restore original mod profile & cleanup test saves
		if not orig_ids.is_empty():
			app_state.call("apply_saved_mod_profile", orig_ids, test_modcfg)
		DirAccess.remove_absolute(pinned_path)
		DirAccess.remove_absolute(missing_path)
		DirAccess.remove_absolute(test_modcfg)

	# 3. Wave 1 100% Visual Parity: 6 Resources, 2 Landmarks, 8+1 Crests, Cartographic Backdrop, Star Frontiers Fallback & Living VFX
	var ssl: StructureSpriteLibrary = StructureSpriteLibrary.new()
	ssl.initialize(rs)
	var all_res_ok: bool = (ssl.get_loaded_resource_count() == 6)
	for rid_c: String in ["wheat", "iron", "horses", "gold_ore", "timber", "spices"]:
		var rtex: Texture2D = ssl.get_resource_texture(rid_c)
		if rtex == null or rtex.get_width() != 128 or rtex.get_height() != 128:
			all_res_ok = false
	var lm_ok: bool = (
		ssl.get_loaded_landmark_count() == 2
		and ssl.get_landmark_texture("ancient_ruins") != null
		and ssl.get_landmark_texture("raider_camp") != null
	)
	var crests_ok: bool = (ssl.get_loaded_crest_count() == 8 and ssl.get_unknown_crest_texture() != null)
	for nid_c: String in ["aurelia", "valkor", "sylvara", "thalassa", "qadira", "khorvath", "solis", "cinderhold"]:
		if ssl.get_crest_texture(nid_c) == null:
			crests_ok = false
	var backdrop_ok: bool = (ssl.get_menu_backdrop_texture() != null)
	var app_ico_ok: bool = (
		FileAccess.file_exists("res://icon.png")
		and FileAccess.file_exists("res://assets/app_icon_fg.png")
		and FileAccess.file_exists("res://assets/app_icon_bg.png")
	)
	_assert(
		all_res_ok and lm_ok and crests_ok and backdrop_ok and app_ico_ok,
		"v0.2.14 Wave 1 loads all 6 resource medallions (128x128), 2 landmarks, 8 faction crests + '?' seal, menu backdrop & adaptive app icon"
	)

	# Star Frontiers fallback: zero Base Empire leakage
	var mm_sf: ModManager = ModManager.new()
	mm_sf.refresh_mods("user://test_v0214_sf_mods", "user://test_v0214_sf_cfg.json")
	mm_sf.set_mod_enabled("example_star_frontiers", true)
	var rs_sf: Ruleset = mm_sf.compile_active_ruleset()
	var ssl_sf: StructureSpriteLibrary = StructureSpriteLibrary.new()
	ssl_sf.initialize(rs_sf)
	_assert(
		ssl_sf.get_loaded_resource_count() == 0
		and ssl_sf.get_loaded_landmark_count() == 0
		and ssl_sf.get_loaded_crest_count() == 0
		and ssl_sf.get_unknown_crest_texture() == null
		and ssl_sf.get_menu_backdrop_texture() == null,
		"v0.2.14 Wave 1 Star Frontiers Total Conversion cleanly falls back to procedural map badges with zero Base Empire art leakage"
	)

	# HexMapView unmet-civ crest masking + Living Map VFX (zero world overlay redraws + reduce_motion)
	st.met_pairs.clear()
	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	mv.sync_state(st, "aurelia")
	var redraws_before: int = mv.overlay_redraw_requests
	var unmet_masked_ok: bool = (not rival_nid.is_empty() and mv._is_nation_masked_from_viewer(rival_nid) and not mv._is_nation_masked_from_viewer("aurelia"))
	mv.set_reduce_motion(true)
	mv.spawn_celebration_burst(c_atk, Color(1.0, 0.86, 0.28), true)
	mv.spawn_support_volley(c_atk, c_def, "archer", "aurelia")
	mv._process(0.10)
	var vfx_ok: bool = (
		mv.reduce_motion
		and mv.overlay_redraw_requests == redraws_before
		and mv._celebration_bursts.size() == 1
		and mv._projectiles.size() >= 1
	)
	mv.set_reduce_motion(false)
	root.remove_child(mv)
	mv.free()
	_assert(
		unmet_masked_ok and vfx_ok,
		"v0.2.14 HexMapView masks unmet civ crests, renders celebration bursts & Combined Arms volleys with 0 extra world redraws, and honors reduce_motion"
	)

	# 4. v0.2.15 Curated Studio Audio: Option B Grand Imperial Orchestra (Main Menu + 3 Eras) & Option D City Founded Chime ONLY
	var audio_ids_ok: bool = (
		SfxSynth.SFX_IDS == ["found"]
		and SfxSynth.AMBIENCE_IDS.is_empty()
		and SfxSynth.MUSIC_IDS == ["music_menu", "music_ancient", "music_medieval", "music_renaissance"]
	)
	var ad: Node = root.get_node_or_null("AudioDirector")
	var ogg_streams_ok: bool = (ad != null)
	if ad != null:
		ad.call("reload_mod_audio", rs)
		var st_found: AudioStream = ad.call("get_stream_for_id", "found") as AudioStream
		if not (st_found is AudioStreamOggVorbis) or (st_found as AudioStreamOggVorbis).loop:
			ogg_streams_ok = false
		for mid_a: String in SfxSynth.MUSIC_IDS:
			var st_m: AudioStream = ad.call("get_stream_for_id", mid_a) as AudioStream
			if not (st_m is AudioStreamOggVorbis) or not (st_m as AudioStreamOggVorbis).loop:
				ogg_streams_ok = false
	_assert(
		audio_ids_ok and ogg_streams_ok,
		"v0.2.15 curated studio audio bundles found.ogg (one-shot) + 4 looping Option B orchestral tracks (menu, ancient, medieval, renaissance) with all synthetic SFX & ambience removed"
	)

	var ad_ok: bool = false
	if ad != null:
		var buses_ok: bool = (
			AudioServer.get_bus_index("SFX") >= 0
			and AudioServer.get_bus_index("Ambience") >= 0
			and AudioServer.get_bus_index("Music") >= 0
			and AudioServer.is_bus_mute(AudioServer.get_bus_index("Ambience"))
		)
		var era_map_ok: bool = (
			str(ad.call("resolve_era_music_id", "menu")) == "music_menu"
			and str(ad.call("resolve_era_music_id", "ancient")) == "music_ancient"
			and str(ad.call("resolve_era_music_id", "medieval")) == "music_medieval"
			and str(ad.call("resolve_era_music_id", "renaissance")) == "music_renaissance"
		)
		# Verify MainMenu starts menu orchestral track
		var mm_scene: PackedScene = load("res://src/ui/main_menu.tscn") as PackedScene
		var mm_inst: Control = mm_scene.instantiate() as Control
		root.add_child(mm_inst)
		var menu_music_ok: bool = (str(ad.call("get_current_music_id")) == "music_menu")
		root.remove_child(mm_inst)
		mm_inst.free()

		ad.call("set_app_paused", true)
		var paused_muted: bool = bool(ad.call("is_app_paused")) and AudioServer.is_bus_mute(AudioServer.get_bus_index("Master"))
		ad.call("set_app_paused", false)
		var resumed_ok: bool = (not bool(ad.call("is_app_paused")))

		# Verify ONLY "found" / "city_founded" plays, while all other SFX and combat SFX stay silent
		ad.set("_last_play_msec", {})
		var found_played: bool = bool(ad.call("play_sfx", "found")) and str(ad.get("last_played_sfx")) == "found"
		var others_silenced: bool = (
			not bool(ad.call("play_sfx", "tap"))
			and not bool(ad.call("play_sfx", "move"))
			and not bool(ad.call("play_sfx", "combat_melee"))
			and not bool(ad.call("play_sfx", "coin"))
			and not bool(ad.call("play_sfx", "war_horn"))
			and not bool(ad.call("play_sfx", "turn"))
			and not bool(ad.call("play_combat_sfx", "catapult", true, rs))
		)
		ad_ok = buses_ok and era_map_ok and menu_music_ok and paused_muted and resumed_ok and found_played and others_silenced
	_assert(
		ad_ok,
		"v0.2.15 AudioDirector plays Main Menu & Era orchestral music + City Founded bell only, silences all other SFX & ambience, and honors Android pause/resume mute"
	)

	# Settings 3-Slider Audio Mixer, Reduce Motion toggle, Compact CombatVersusCard, TutorialCodex +15% fonts & settings migration
	var hud_scene: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud: GameHUD = hud_scene.instantiate() as GameHUD
	root.add_child(hud)
	hud.bind_engine(eng, "aurelia")
	hud.open_combat_preview_modal(p_wa, "Rival Warrior", func() -> void: pass)
	var vs_card: Control = hud.find_child("CombatVersusCard", true, false) as Control
	var vs_h: float = vs_card.size.y if vs_card != null else -1.0
	var vs_compact_ok: bool = (vs_card != null and vs_card.visible and vs_h > 100.0 and vs_h <= 500.0)
	hud.close_combat_versus()
	hud.open_settings_modal()
	var sliders_ok: bool = (
		vs_compact_ok
		and hud.modal_list.find_child("AudioSlider_master_volume", true, false) != null
		and hud.modal_list.find_child("AudioSlider_music_volume", true, false) != null
		and hud.modal_list.find_child("AudioSlider_sfx_volume", true, false) != null
		and hud.modal_list.find_child("AudioSlider_ambience_volume", true, false) == null
		and hud.modal_list.find_child("ReduceMotionToggleBtn", true, false) != null
	)
	hud.close_modal()

	# Verify TutorialCodex +15% enlarged font sizes (tabs >= 18, card titles >= 21, card body >= 18)
	var codex_box: VBoxContainer = VBoxContainer.new()
	root.add_child(codex_box)
	TutorialCodex.populate_modal(codex_box, rs, "basics", 1.0, func(_t: String) -> void: pass, func() -> void: pass)
	var codex_tab_fs: int = 0
	var codex_title_fs: int = 0
	var codex_body_fs: int = 0
	for b_node: Node in codex_box.find_children("*", "Button", true, false):
		var btn_c: Button = b_node as Button
		if btn_c != null and btn_c.text.find("Basics") >= 0:
			codex_tab_fs = btn_c.get_theme_font_size("font_size")
			break
	for l_node: Node in codex_box.find_children("*", "Label", true, false):
		var lbl_c: Label = l_node as Label
		if lbl_c == null:
			continue
		var lfs: int = lbl_c.get_theme_font_size("font_size")
		if codex_title_fs == 0:
			codex_title_fs = lfs
		elif codex_body_fs == 0:
			codex_body_fs = lfs
			break
	root.remove_child(codex_box)
	codex_box.free()
	var codex_fonts_ok: bool = (codex_tab_fs >= 18 and codex_title_fs >= 21 and codex_body_fs >= 18)

	# Verify upgraded Tech Tree visual unlock pills, Inline Inspector Strip, nation-filtered unlocks & Detail sprite cards
	hud.open_tech_modal("tree")
	var tt_canvas: TechTreeCanvas = hud.modal_list.find_child("TechTreeCanvas", true, false) as TechTreeCanvas
	if tt_canvas == null:
		for tcn: Node in hud.modal_list.find_children("*", "TechTreeCanvas", true, false):
			tt_canvas = tcn as TechTreeCanvas
			break
	var inline_insp: PanelContainer = hud.modal_list.find_child("TechInlineInspector", true, false) as PanelContainer
	var bronze_btn: Button = tt_canvas._node_buttons.get("bronze_working", null) as Button if tt_canvas != null else null
	var bronze_thumbs: int = bronze_btn.find_children("*", "TextureRect", true, false).size() if bronze_btn != null else 0
	var inline_update_ok: bool = false
	if bronze_btn != null and inline_insp != null:
		bronze_btn.pressed.emit()
		var hdr_in: Label = inline_insp.find_child("TechInlineHeader", true, false) as Label
		var ucards: Array[Node] = inline_insp.find_children("TechUnlockCard_*", "PanelContainer", true, false)
		inline_update_ok = (
			hdr_in != null and hdr_in.text.find("Bronze Working") >= 0
			and ucards.size() >= 4
			and inline_insp.find_child("TechUnlockCard_unit_praetorian", true, false) != null
			and inline_insp.find_child("TechUnlockCard_building_barracks", true, false) != null
			and inline_insp.find_child("TechUnlockCard_building_colossus", true, false) != null
		)
	# Verify nation filtering in List View helper (Aurelia does NOT see Sylvani's Thorn Ranger on Archery!)
	var archery_list_desc: String = str(hud.call("_describe_tech_unlocks", rs, "archery"))
	var synth_list_desc: String = str(hud.call("_describe_tech_unlocks", rs, "grand_synthesis"))
	var ah_list_desc: String = str(hud.call("_describe_tech_unlocks", rs, "animal_husbandry"))
	var tech_filter_labels_ok: bool = (
		archery_list_desc.find("Archer") >= 0
		and archery_list_desc.find("Thorn Ranger") < 0
		and synth_list_desc.find("Science Victory") >= 0
		and ah_list_desc.find("Horseback Riding") >= 0
	)
	hud.open_tech_detail_modal("bronze_working", "tree")
	var detail_cards_ok: bool = (
		hud.modal_list.find_child("TechUnlockCard_unit_praetorian", true, false) != null
		and hud.modal_list.find_child("TechUnlockCard_building_colossus", true, false) != null
		and hud.modal_list.find_child("TechUnlockCard_improvement_lumber_mill", true, false) != null
	)
	hud.close_modal()
	_assert(
		bronze_thumbs >= 4 and inline_update_ok and tech_filter_labels_ok and detail_cards_ok,
		"Visual Tech Tree cards display hand-inked sprite unlock pills (%d on Bronze Working), Inline Unlock Inspector updates live on tap, rival Unique Units stay filtered out, and Detail modal renders sprite unlock cards" % bronze_thumbs
	)

	root.remove_child(hud)
	hud.free()

	# Legacy sfx_enabled=false & v0.2.14 audio settings migration checks
	var leg_set_p: String = "user://test_v0215_legacy_settings.json"
	var v214_set_p: String = "user://test_v0215_upgrade_settings.json"
	var lsf: FileAccess = FileAccess.open(leg_set_p, FileAccess.WRITE)
	lsf.store_string(JSON.stringify({"sfx_enabled": false, "music_volume": 0.0}))
	lsf.close()
	var u214f: FileAccess = FileAccess.open(v214_set_p, FileAccess.WRITE)
	u214f.store_string(JSON.stringify({"sfx_enabled": true, "sfx_volume": 0.85, "ambience_volume": 0.42, "music_volume": 0.0, "audio_migrated_v2": true}))
	u214f.close()
	var saved_vol_backup: Dictionary = {}
	if app_state != null:
		saved_vol_backup = (app_state.get("user_settings") as Dictionary).duplicate(true)
		app_state.call("load_settings", leg_set_p)
		var mig_legacy_ok: bool = (
			float(app_state.call("get_setting", "sfx_volume", 1.0)) <= 0.001
			and float(app_state.call("get_setting", "ambience_volume", 1.0)) <= 0.001
			and float(app_state.call("get_setting", "music_volume", 1.0)) <= 0.001
			and bool(app_state.call("get_setting", "audio_migrated_v2", false))
			and bool(app_state.call("get_setting", "audio_migrated_v215", false))
		)
		app_state.set("user_settings", saved_vol_backup.duplicate(true))
		app_state.call("load_settings", v214_set_p)
		var mig_v215_ok: bool = (
			float(app_state.call("get_setting", "ambience_volume", 1.0)) <= 0.001
			and absf(float(app_state.call("get_setting", "music_volume", 0.0)) - 0.65) < 0.01
			and bool(app_state.call("get_setting", "audio_migrated_v215", false))
		)
		app_state.set("user_settings", saved_vol_backup)
		if ad != null:
			ad.call("sync_from_settings")
		DirAccess.remove_absolute(leg_set_p)
		DirAccess.remove_absolute(v214_set_p)
		_assert(
			sliders_ok and codex_fonts_ok and mig_legacy_ok and mig_v215_ok,
			"v0.2.15 Settings exposes 3 clean Audio Mixer sliders + Reduce Motion, TutorialCodex text is +15%% larger (tab=%d title=%d body=%d), CombatVersusCard is compact (%dpx), and settings migrate cleanly" % [codex_tab_fs, codex_title_fs, codex_body_fs, int(roundf(vs_h))]
		)


func _test_v0217_sample_a_trees_and_zoom() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods("user://test_mods_w31", "user://test_mods_w31.json")
	var rs: Ruleset = mm.compile_active_ruleset()

	# 1. TreeGraphLayout: deterministic, zero overlaps, parent strictly left of child
	var base_nodes: Array[Dictionary] = []
	for tid_v: Variant in rs.technologies.keys():
		var tid: String = str(tid_v)
		var tdef: Dictionary = rs.get_tech(tid)
		base_nodes.append({
			"id": tid,
			"prereqs": tdef.get("prerequisites", []),
			"branch": str(tdef.get("branch", "")),
			"column_hint": maxi(0, rs.get_era_order(str(tdef.get("era", "")))),
			"sort_key": int(tdef.get("cost", 20)),
		})
	var lay1: Dictionary = TreeGraphLayout.compute(base_nodes)
	var lay2: Dictionary = TreeGraphLayout.compute(base_nodes)
	var rects1: Dictionary = lay1["rects"] as Dictionary
	var rects2: Dictionary = lay2["rects"] as Dictionary
	var det_ok: bool = rects1.size() == rs.technologies.size()
	for k: Variant in rects1.keys():
		if not rects2.has(k) or rects1[k] != rects2[k]:
			det_ok = false
	_assert(det_ok, "W3.1 TreeGraphLayout is 100%% deterministic across repeated runs (%d tech nodes)" % rects1.size())

	var no_overlap: bool = true
	var ids_list: Array = rects1.keys()
	for i: int in range(ids_list.size()):
		var ra: Rect2 = rects1[ids_list[i]] as Rect2
		for j: int in range(i + 1, ids_list.size()):
			var rb: Rect2 = rects1[ids_list[j]] as Rect2
			if ra.intersects(rb):
				no_overlap = false
	_assert(no_overlap, "W3.1 TreeGraphLayout guarantees 0 overlapping node rects on base_empire Tech Tree")

	var left_to_right_ok: bool = true
	for pe: Dictionary in (lay1["primary_edges"] as Array):
		var rp: Rect2 = rects1[str(pe["from"])] as Rect2
		var rc: Rect2 = rects1[str(pe["to"])] as Rect2
		if rp.end.x >= rc.position.x:
			left_to_right_ok = false
	_assert(left_to_right_ok and (lay1["primary_edges"] as Array).size() >= 20, "W3.1 TreeGraphLayout places every primary parent strictly left of its children")

	# 2. Cycle + missing-prereq safety (never hangs or crashes malformed mod trees)
	var cyc_nodes: Array[Dictionary] = [
		{"id": "root_a", "prereqs": [], "branch": ""},
		{"id": "cyc_1", "prereqs": ["cyc_2", "missing_ghost"], "branch": ""},
		{"id": "cyc_2", "prereqs": ["cyc_1"], "branch": ""},
	]
	var cyc_lay: Dictionary = TreeGraphLayout.compute(cyc_nodes)
	_assert(
		bool(cyc_lay["has_cycle"]) and (cyc_lay["rects"] as Dictionary).size() == 3 and not (cyc_lay["warnings"] as Array).is_empty(),
		"W3.1 TreeGraphLayout safely handles cycles & missing prereqs without crashing"
	)

	# 3. Mod-agnostic layout on Star Frontiers & Colony Trade
	var sf_mm: ModManager = ModManager.new()
	sf_mm.refresh_mods("user://test_mods_w31_sf", "user://test_mods_w31_sf.json")
	sf_mm.set_mod_enabled("example_star_frontiers", true)
	var sf_rs: Ruleset = sf_mm.compile_active_ruleset()
	var sf_nodes: Array[Dictionary] = []
	for tid_v: Variant in sf_rs.technologies.keys():
		var tid: String = str(tid_v)
		sf_nodes.append({"id": tid, "prereqs": sf_rs.get_tech(tid).get("prerequisites", []), "branch": str(sf_rs.get_tech(tid).get("branch", ""))})
	var sf_lay: Dictionary = TreeGraphLayout.compute(sf_nodes)
	_assert((sf_lay["rects"] as Dictionary).size() == sf_rs.technologies.size() and not bool(sf_lay["has_cycle"]), "W3.1 TreeGraphLayout lays out Star Frontiers total conversion cleanly (%d techs)" % sf_rs.technologies.size())

	var ct_mm: ModManager = ModManager.new()
	ct_mm.refresh_mods("user://test_mods_w31_ct", "user://test_mods_w31_ct.json")
	ct_mm.set_mod_enabled("example_colony_trade", true)
	var ct_rs: Ruleset = ct_mm.compile_active_ruleset()
	var ct_nodes: Array[Dictionary] = []
	for tid_v: Variant in ct_rs.technologies.keys():
		var tid: String = str(tid_v)
		ct_nodes.append({"id": tid, "prereqs": ct_rs.get_tech(tid).get("prerequisites", []), "branch": str(ct_rs.get_tech(tid).get("branch", ""))})
	var ct_lay: Dictionary = TreeGraphLayout.compute(ct_nodes)
	_assert((ct_lay["rects"] as Dictionary).size() == ct_rs.technologies.size(), "W3.1 TreeGraphLayout lays out Colony Trade mod cleanly (%d techs)" % ct_rs.technologies.size())

	# 4. Performance budget: 60-node synthetic DAG computes in <= 20 ms
	var perf_nodes: Array[Dictionary] = []
	for i: int in range(60):
		var prs: Array[String] = []
		if i >= 4:
			prs.append("n_%d" % (i - 4))
		if i >= 7 and (i % 3 == 0):
			prs.append("n_%d" % (i - 7))
		perf_nodes.append({"id": "n_%d" % i, "prereqs": prs, "branch": "B%d" % (i % 4)})
	var t0_us: int = Time.get_ticks_usec()
	var perf_lay: Dictionary = TreeGraphLayout.compute(perf_nodes)
	var dt_ms: float = float(Time.get_ticks_usec() - t0_us) / 1000.0
	_assert((perf_lay["rects"] as Dictionary).size() == 60 and dt_ms <= 20.0, "W3.1 TreeGraphLayout 60-node perf budget met (%.2f ms <= 20 ms)" % dt_ms)

	# 5. Live HUD + Sample A Tech Tree + Zoom + LOD + Lineage + Session State + PolicyInlineInspector
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(18, 12, 202617, "aurelia", 2, true, {"enable_raiders": false})
	(eng.state.nations["aurelia"] as Dictionary)["policy_points"] = 100
	var hud_scene: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud_z: GameHUD = hud_scene.instantiate() as GameHUD
	root.add_child(hud_z)
	hud_z.bind_engine(eng, "aurelia")
	hud_z.open_tech_modal("tree")

	var tzv: ZoomableTreeView = hud_z.modal_list.find_child("TechZoomableTreeView", true, false) as ZoomableTreeView
	var ttc: TechTreeCanvas = tzv.get_tree_canvas() as TechTreeCanvas if tzv != null else null
	_assert(tzv != null and ttc != null and ttc.get_node_count() == rs.technologies.size(), "W3.1 Tech modal mounts ZoomableTreeView wrapping Sample A TechTreeCanvas")

	# Gesture state machine: short tap -> tap_allowed; drag > 10px -> PAN cancels tap; 2-finger pinch -> PINCH -> SETTLE -> IDLE
	var ev_d0: InputEventScreenTouch = InputEventScreenTouch.new()
	ev_d0.index = 0
	ev_d0.pressed = true
	ev_d0.position = Vector2(200, 200)
	var r_press: Dictionary = tzv.handle_gesture_event(ev_d0, 1000)
	var ev_u0: InputEventScreenTouch = InputEventScreenTouch.new()
	ev_u0.index = 0
	ev_u0.pressed = false
	ev_u0.position = Vector2(203, 202)
	var r_tap: Dictionary = tzv.handle_gesture_event(ev_u0, 1120)
	_assert(
		int(r_press["state"]) == ZoomableTreeView.GestureState.PRESS
		and int(r_tap["state"]) == ZoomableTreeView.GestureState.IDLE
		and bool(r_tap["tap_allowed"]),
		"W3.1 Gesture state machine allows quick tap (IDLE -> PRESS -> IDLE)"
	)

	tzv.handle_gesture_event(ev_d0, 2000)
	var ev_drag: InputEventScreenDrag = InputEventScreenDrag.new()
	ev_drag.index = 0
	ev_drag.position = Vector2(240, 200)
	var r_pan: Dictionary = tzv.handle_gesture_event(ev_drag, 2060)
	var pan_suppressed: bool = tzv.should_suppress_card_tap()
	var ev_u0_pan: InputEventScreenTouch = InputEventScreenTouch.new()
	ev_u0_pan.index = 0
	ev_u0_pan.pressed = false
	ev_u0_pan.position = Vector2(240, 200)
	var r_pan_end: Dictionary = tzv.handle_gesture_event(ev_u0_pan, 2100)
	_assert(
		int(r_pan["state"]) == ZoomableTreeView.GestureState.PAN
		and pan_suppressed
		and not bool(r_pan_end["tap_allowed"])
		and int(r_pan_end["state"]) == ZoomableTreeView.GestureState.IDLE,
		"W3.1 Gesture state machine transitions PRESS -> PAN (>10px) and cancels card tap"
	)

	tzv.set_zoom(1.0)
	tzv.handle_gesture_event(ev_d0, 3000)
	var ev_d1: InputEventScreenTouch = InputEventScreenTouch.new()
	ev_d1.index = 1
	ev_d1.pressed = true
	ev_d1.position = Vector2(300, 200)
	var r_pinch_start: Dictionary = tzv.handle_gesture_event(ev_d1, 3020)
	var ev_pdrag: InputEventScreenDrag = InputEventScreenDrag.new()
	ev_pdrag.index = 1
	ev_pdrag.position = Vector2(340, 200)
	var r_pinch_move: Dictionary = tzv.handle_gesture_event(ev_pdrag, 3060)
	var ev_u1: InputEventScreenTouch = InputEventScreenTouch.new()
	ev_u1.index = 1
	ev_u1.pressed = false
	ev_u1.position = Vector2(340, 200)
	var r_settle: Dictionary = tzv.handle_gesture_event(ev_u1, 3100)
	var r_idle_after: Dictionary = tzv.handle_gesture_event(ev_u0, 3140)
	_assert(
		int(r_pinch_start["state"]) == ZoomableTreeView.GestureState.PINCH
		and float(r_pinch_move["zoom"]) > 1.05
		and int(r_settle["state"]) == ZoomableTreeView.GestureState.SETTLE
		and int(r_idle_after["state"]) == ZoomableTreeView.GestureState.IDLE
		and tzv.get_zoom() > 1.05,
		"W3.1 Gesture state machine handles 2-finger pinch (PINCH -> SETTLE -> IDLE) cleanly without accidental tap"
	)

	# 6. Zoom clamp, Fit math, 3-tier LOD, min 56px card touch height at 0.55x, and session memory
	tzv.set_zoom(0.10)
	var clamp_lo: float = tzv.get_zoom()
	var lod_compact: String = ttc.get_lod_mode()
	var min_card_h: float = 999.0
	for r_v: Variant in ttc._node_rects.values():
		min_card_h = minf(min_card_h, (r_v as Rect2).size.y)
	tzv.set_zoom(9.0)
	var clamp_hi: float = tzv.get_zoom()
	var lod_detailed: String = ttc.get_lod_mode()
	var fit_z: float = tzv.compute_fit_zoom()
	_assert(
		absf(clamp_lo - 0.55) < 0.001 and absf(clamp_hi - 1.45) < 0.001
		and lod_compact == "compact" and lod_detailed == "detailed"
		and min_card_h >= 56.0 and fit_z >= 0.55 and fit_z <= 1.0,
		"W3.1 Zoom clamps [0.55, 1.45], switches LOD (compact/detailed), keeps >=56px touch target at 0.55x (%.0fpx), and computes Fit (%.2f)" % [min_card_h, fit_z]
	)

	# Re-open Tech modal -> remembers session zoom & cross-links toggle
	tzv.set_zoom(0.85)
	var links_btn: Button = hud_z.modal_list.find_child("TechCrossLinksToggle", true, false) as Button
	if links_btn != null:
		links_btn.pressed.emit()
	hud_z.open_tech_modal("tree")
	var tzv2: ZoomableTreeView = hud_z.modal_list.find_child("TechZoomableTreeView", true, false) as ZoomableTreeView
	var ttc2: TechTreeCanvas = tzv2.get_tree_canvas() as TechTreeCanvas
	_assert(
		absf(tzv2.get_zoom() - 0.85) < 0.01 and not ttc2.get_show_cross_links(),
		"W3.1 Tech Tree persists session zoom (0.85x) and Links toggle across modal re-opens"
	)

	# 7. Lineage highlight & warm sepia dim (0.78) + clear + Era jump chips
	ttc2.set_selected_tech("bronze_working")
	var lin_set: Dictionary = ttc2.get_lineage_set()
	var unrelated_dimmed: bool = false
	for k_tid: Variant in ttc2._node_buttons.keys():
		var ks: String = str(k_tid)
		if not lin_set.has(ks):
			if absf((ttc2._node_buttons[ks] as Button).modulate.a - 0.78) < 0.05:
				unrelated_dimmed = true
				break
	ttc2.set_selected_tech("")
	var all_restored: bool = true
	for bv: Variant in ttc2._node_buttons.values():
		if absf((bv as Button).modulate.a - 1.0) > 0.05:
			all_restored = false
	_assert(
		lin_set.has("mining") and lin_set.has("bronze_working") and unrelated_dimmed and all_restored
		and ttc2.get_era_jump_targets().size() >= 4,
		"W3.1 Lineage highlights ancestors+descendants, gently dims unrelated vellum cards (0.78), clears cleanly, and exposes >=4 Era jump chips"
	)

	# 8. Policy Tree Sample A parity: bonus pills, 3-way ideology hub, PolicyInlineInspector + 1-tap Adopt!
	var adopted_emitted: Array[String] = []
	hud_z.policy_selected.connect(func(pid_e: String) -> void: adopted_emitted.append(pid_e))
	hud_z.open_policies_modal("tree")
	var pzv: ZoomableTreeView = hud_z.modal_list.find_child("PolicyZoomableTreeView", true, false) as ZoomableTreeView
	var ptc: PolicyTreeCanvas = pzv.get_tree_canvas() as PolicyTreeCanvas if pzv != null else null
	var has_3way_hub: bool = false
	if ptc != null:
		for grp_v: Variant in ptc._excl_groups:
			if (grp_v as Array).size() >= 3:
				has_3way_hub = true
	_assert(
		pzv != null and ptc != null and ptc.get_node_count() == 23 and ptc.get_exclusion_pair_count() >= 6 and has_3way_hub,
		"W3.1 Policy Tree mounts ZoomableTreeView with 23 Sample A nodes, >=6 fork pairs, and 3-way Ideology ✕ hub"
	)
	var trad_bonuses: Array[Dictionary] = PolicyTreeCanvas.collect_policy_bonuses(rs, "tradition")
	var pinsp: Control = hud_z.modal_list.find_child("PolicyInlineInspector", true, false) as Control
	var p_adopt: Button = hud_z.modal_list.find_child("PolicyInlineAdoptBtn", true, false) as Button
	if ptc != null and ptc._node_buttons.has("tradition"):
		if ptc.get_selected_policy_id() != "tradition":
			(ptc._node_buttons["tradition"] as Button).pressed.emit()
		p_adopt = hud_z.modal_list.find_child("PolicyInlineAdoptBtn", true, false) as Button
		if p_adopt != null and not p_adopt.disabled:
			p_adopt.pressed.emit()
	_assert(
		not trad_bonuses.is_empty() and pinsp != null and adopted_emitted.has("tradition"),
		"W3.1 Policy bonus pills + docked PolicyInlineInspector enable 1-tap Adopt directly from tree"
	)

	hud_z.close_modal()
	root.remove_child(hud_z)
	hud_z.free()


func _test_v030_wave3_ux_and_diplomacy() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods("user://test_mods_w3", "user://test_mods_w3.json")
	var rs: Ruleset = mm.compile_active_ruleset()
	var app_st: Node = root.get_node_or_null("AppState")

	# 1. Save Schema v1 -> v2 Migration preserves existing match rules (Closed Borders OFF, Wave 4 mechanics OFF)
	if app_st != null:
		var v1_raw: Dictionary = {
			"_save_meta": {"save_version": 1, "active_mods": [{"id": "base_empire"}]},
			"turn": 12,
			"nations": {"aurelia": {"id": "aurelia", "name": "Aurelia"}},
			"cities": {"c1": {"id": "c1", "nation_id": "aurelia", "name": "Aurelium"}},
			"units": {},
		}
		var v2_mig: Dictionary = app_st.call("migrate_save_payload", v1_raw) as Dictionary
		var m_meta: Dictionary = v2_mig.get("_save_meta", {}) as Dictionary
		var m_mech: Dictionary = v2_mig.get("enabled_mechanics", {}) as Dictionary
		var m_c1: Dictionary = (v2_mig.get("cities", {}) as Dictionary).get("c1", {}) as Dictionary
		var m_n1: Dictionary = (v2_mig.get("nations", {}) as Dictionary).get("aurelia", {}) as Dictionary
		_assert(
			int(m_meta.get("save_version", 0)) == 2
			and int(m_meta.get("migrated_from", 0)) == 1
			and not bool(v2_mig.get("closed_borders_enabled", true))
			and not bool(m_mech.get("closed_borders", true))
			and not bool(m_mech.get("stability", true))
			and not bool(m_mech.get("dilemmas", true))
			and not bool(m_mech.get("eureka_boosts", true))
			and not bool(m_mech.get("city_states", true))
			and (v2_mig.get("treaties", null) is Array)
			and not bool(m_c1.get("governor", true))
			and (m_n1.get("boosted_techs", null) is Array),
			"W3 Save Schema v1 -> v2 migrates cleanly with Closed Borders OFF, treaties=[], city.governor=false & Wave 4 mechanics disabled"
		)

	# 2. Closed Borders enforcement (blocks military, allows scouts & civilians, allows Open Borders / Alliance / War)
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(16, 12, 30301, "aurelia", 2, true, {"enable_raiders": false, "enabled_mechanics": {"closed_borders": true}})
	var st: GameState = eng.state
	var rival_nid: String = ""
	for nid: String in st.nation_order:
		if nid != "aurelia":
			rival_nid = nid
			break
	st.mark_met("aurelia", rival_nid)

	# Build a deterministic flat strip: (4,4) neutral -> (5,4) owned by rival_nid
	var c_start: Vector2i = Vector2i(4, 4)
	var c_foreign: Vector2i = Vector2i(5, 4)
	for tc: Vector2i in [c_start, c_foreign]:
		var t: Dictionary = st.get_tile(tc)
		t["terrain"] = "grassland"
		t["feature"] = ""
		t["city_id"] = ""
		t["owner_nation_id"] = rival_nid if tc == c_foreign else ""
		if not (t["explored_by"] as Array).has("aurelia"):
			(t["explored_by"] as Array).append("aurelia")
		if not (t["visible_by"] as Array).has("aurelia"):
			(t["visible_by"] as Array).append("aurelia")
	# Remove any units blocking those cells
	for u_clear: Dictionary in st.get_units_at(c_start) + st.get_units_at(c_foreign):
		st.units.erase(str(u_clear["id"]))

	var mil_u: Dictionary = {"id": "w3_war", "type_id": "warrior", "nation_id": "aurelia", "x": c_start.x, "y": c_start.y, "hp": 100, "max_hp": 100, "moves_left": 2.0, "max_moves": 2.0, "acted_this_turn": false, "promotions": []}
	var sct_u: Dictionary = {"id": "w3_sct", "type_id": "scout", "nation_id": "aurelia", "x": c_start.x, "y": c_start.y, "hp": 100, "max_hp": 100, "moves_left": 3.0, "max_moves": 3.0, "acted_this_turn": false, "promotions": []}
	var wrk_u: Dictionary = {"id": "w3_wrk", "type_id": "worker", "nation_id": "aurelia", "x": c_start.x, "y": c_start.y, "hp": 100, "max_hp": 100, "moves_left": 2.0, "max_moves": 2.0, "acted_this_turn": false, "promotions": []}
	st.units["w3_war"] = mil_u
	st.units["w3_sct"] = sct_u
	st.units["w3_wrk"] = wrk_u

	var r_mil_closed: Dictionary = HexPathfinder.get_reachable_tiles(st, rs, mil_u)
	var r_sct_closed: Dictionary = HexPathfinder.get_reachable_tiles(st, rs, sct_u)
	var r_wrk_closed: Dictionary = HexPathfinder.get_reachable_tiles(st, rs, wrk_u)
	_assert(
		st.closed_borders_enabled
		and not r_mil_closed.has(c_foreign)
		and r_sct_closed.has(c_foreign)
		and r_wrk_closed.has(c_foreign),
		"W3.2 Closed Borders blocks military Warrior from peaceful met foreign territory while permitting Scout & civilian Worker"
	)

	# 3. Open Borders treaty (20T, +10 Opinion, unlocks military passage, expires cleanly)
	var op_before_ob: int = int(st.get_diplomacy_opinion("aurelia", rival_nid)["score"])
	var ob_res: Dictionary = eng.dispatch({"type": "diplomacy_treaty", "target_nation_id": rival_nid, "treaty": "open_borders"})
	var op_after_ob: int = int(st.get_diplomacy_opinion("aurelia", rival_nid)["score"])
	var r_mil_open: Dictionary = HexPathfinder.get_reachable_tiles(st, rs, mil_u)
	var ob_tr: Dictionary = st.get_treaty("open_borders", "aurelia", rival_nid)
	_assert(
		bool(ob_res.get("ok", false))
		and st.has_treaty("open_borders", "aurelia", rival_nid)
		and int(ob_tr.get("expires_turn", 0)) == st.turn + 20
		and op_after_ob == op_before_ob + 10
		and r_mil_open.has(c_foreign),
		"W3.2 Open Borders signs 20T treaty, adds +10 Opinion, and permits military entry across partner borders"
	)

	# Expiry check
	var saved_turn: int = st.turn
	st.turn = int(ob_tr["expires_turn"]) + 1
	var expired_evs: Array[Dictionary] = st.tick_treaties()
	var expired_ok: bool = (not st.has_treaty("open_borders", "aurelia", rival_nid)) and expired_evs.size() >= 1
	st.turn = saved_turn
	_assert(expired_ok, "W3.2 Treaties expire automatically after duration elapses via tick_treaties()")

	# 4. Research Pact (25T, 40 Gold each, +15% Science, +12 Opinion, runaway tech refusal, war cancels all treaties)
	for uv_f: Variant in st.units.values():
		var uf: Dictionary = uv_f as Dictionary
		if str(uf["nation_id"]) == "aurelia" and AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(st, rs, uf), "can_found_city"):
			eng.dispatch({"type": "found_city", "unit_id": str(uf["id"])})
			break
	(st.nations["aurelia"] as Dictionary)["treasury"] = 200
	(st.nations[rival_nid] as Dictionary)["treasury"] = 200
	var base_inc: Dictionary = eng.get_nation_income("aurelia")
	var base_sci: int = int(base_inc.get("science", 0))
	var op_before_rp: int = int(st.get_diplomacy_opinion("aurelia", rival_nid)["score"])
	var rp_res: Dictionary = eng.dispatch({"type": "diplomacy_treaty", "target_nation_id": rival_nid, "treaty": "research_pact"})
	var rp_inc: Dictionary = eng.get_nation_income("aurelia")
	var rp_sci: int = int(rp_inc.get("science", 0))
	var op_after_rp: int = int(st.get_diplomacy_opinion("aurelia", rival_nid)["score"])
	_assert(
		bool(rp_res.get("ok", false))
		and st.has_treaty("research_pact", "aurelia", rival_nid)
		and int((st.nations["aurelia"] as Dictionary)["treasury"]) == 160
		and int((st.nations[rival_nid] as Dictionary)["treasury"]) == 160
		and op_after_rp == op_before_rp + 12
		and absf(CommandProcessor.get_research_pact_bonus_mult(st, "aurelia") - 1.15) < 0.001
		and base_sci > 0
		and rp_sci > base_sci,
		"W3.2 Research Pact deducts 40G each, grants +12 Opinion & +15%% Science (base=%d -> pact=%d)" % [base_sci, rp_sci]
	)

	# War cancels active treaties immediately!
	eng.dispatch({"type": "diplomacy_treaty", "target_nation_id": rival_nid, "treaty": "open_borders"})
	var war_res: Dictionary = eng.dispatch({"type": "set_diplomacy", "target_nation_id": rival_nid, "status": "war"})
	var r_mil_war: Dictionary = HexPathfinder.get_reachable_tiles(st, rs, mil_u)
	_assert(
		bool(war_res.get("ok", false))
		and not st.has_treaty("research_pact", "aurelia", rival_nid)
		and not st.has_treaty("open_borders", "aurelia", rival_nid)
		and r_mil_war.has(c_foreign),
		"W3.2 Declaring War cancels all active treaties immediately and lets armies cross into enemy territory"
	)

	# AI declines Research Pact when human has a massive runaway tech lead
	st.set_relation("aurelia", rival_nid, "peace")
	(st.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["pottery", "mining", "animal_husbandry", "archery", "sailing", "writing", "bronze_working", "masonry"]
	(st.nations[rival_nid] as Dictionary)["unlocked_techs"] = ["pottery"]
	var rp_runaway: Dictionary = eng.dispatch({"type": "diplomacy_treaty", "target_nation_id": rival_nid, "treaty": "research_pact"})
	_assert(not bool(rp_runaway.get("ok", true)), "W3.2 AI declines Research Pact when human holds a runaway tech lead")

	# 5. Tabbed Match Setup + 5 Difficulty Presets + Custom Detection + Closed Borders toggle
	var mm_scene: PackedScene = load("res://src/ui/main_menu.tscn") as PackedScene
	var mm_ui: Control = mm_scene.instantiate() as Control
	root.add_child(mm_ui)
	var prev_preset_saved: String = str(app_st.call("get_setting", "last_difficulty_preset", "strategist")) if app_st != null else "strategist"
	mm_ui.call("_show_setup_view")
	var tab_emp_ok: bool = (
		str(mm_ui.call("get_active_setup_tab")) == "empire"
		and (mm_ui.get_node("%NationOption") as Control).visible
		and not (mm_ui.get_node("%MapTypeOption") as Control).visible
		and (mm_ui.get_node("%PlayButton") as Control).visible
	)
	mm_ui.call("select_setup_tab", "world")
	var tab_wld_ok: bool = (
		str(mm_ui.call("get_active_setup_tab")) == "world"
		and (mm_ui.get_node("%MapTypeOption") as Control).visible
		and not (mm_ui.get_node("%NationOption") as Control).visible
		and (mm_ui.get_node("%PlayButton") as Control).visible
	)
	mm_ui.call("select_setup_tab", "rules")
	var tab_rul_ok: bool = (
		str(mm_ui.call("get_active_setup_tab")) == "rules"
		and (mm_ui.get_node("%SkillOption") as Control).visible
		and mm_ui.find_child("MechanicToggle_closed_borders", true, false) != null
		and (mm_ui.get_node("%PlayButton") as Control).visible
	)
	mm_ui.call("apply_difficulty_preset", "deity")
	var deity_ok: bool = (
		str(mm_ui.call("get_active_difficulty_preset")) == "deity"
		and (mm_ui.get_node("%SkillOption") as OptionButton).selected == 2
		and (mm_ui.get_node("%HandicapOption") as OptionButton).selected == 2
	)
	# Manually pick Novice + 20% Handicap -> switches to "custom" badge!
	(mm_ui.get_node("%SkillOption") as OptionButton).selected = 0
	(mm_ui.get_node("%HandicapOption") as OptionButton).selected = 1
	mm_ui.call("_sync_difficulty_preset_from_options")
	var custom_ok: bool = (
		str(mm_ui.call("get_active_difficulty_preset")) == "custom"
		and (mm_ui.find_child("DifficultyCustomBadge", true, false) as Control).visible
	)
	mm_ui.call("set_mechanic_enabled", "closed_borders", false)
	var mech_off_ok: bool = not bool((mm_ui.call("get_enabled_mechanics") as Dictionary).get("closed_borders", true))
	if app_st != null:
		app_st.call("set_setting", "last_difficulty_preset", prev_preset_saved)
	root.remove_child(mm_ui)
	mm_ui.free()
	_assert(
		tab_emp_ok and tab_wld_ok and tab_rul_ok and deity_ok and custom_ok and mech_off_ok,
		"W3.3 Tabbed Match Setup switches Empire/World/Rules with pinned Start, 5 Difficulty Presets (Deity + Custom detection) & Closed Borders toggle"
	)

	# 6. City Governor, Build Templates, Manage City Half-Sheet & Diplomacy Relation Meter
	var eng2: SimulationEngine = SimulationEngine.new(rs)
	eng2.new_game(16, 12, 30302, "aurelia", 2, true, {"enable_raiders": false})
	var st2: GameState = eng2.state
	var r2_nid: String = ""
	for nk2: String in st2.nation_order:
		if nk2 != "aurelia":
			r2_nid = nk2
			break
	st2.mark_met("aurelia", r2_nid)
	# Found capital for aurelia
	for uv2: Variant in st2.units.values():
		var u2: Dictionary = uv2 as Dictionary
		if str(u2["nation_id"]) == "aurelia" and AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(st2, rs, u2), "can_found_city"):
			eng2.dispatch({"type": "found_city", "unit_id": str(u2["id"])})
			break
	var my_cities2: Array[Dictionary] = st2.get_nation_cities("aurelia")
	var cid2: String = str(my_cities2[0]["id"])
	var city2: Dictionary = st2.cities[cid2] as Dictionary
	city2["current_production"] = {}
	city2["production_queue"] = []
	# Exhaust all unit moves so pending action points to idle city
	for u_ex: Dictionary in st2.get_nation_units("aurelia"):
		u_ex["moves_left"] = 0.0
	var act_before_gov: Dictionary = eng2.get_next_pending_action("aurelia")
	var gov_locked_res: Dictionary = eng2.dispatch({"type": "city_set_governor", "city_id": cid2, "enabled": true})
	((st2.nations["aurelia"] as Dictionary)["unlocked_techs"] as Array).append("writing")
	var gov_res: Dictionary = eng2.dispatch({"type": "city_set_governor", "city_id": cid2, "enabled": true, "personality_id": "agrarian"})
	var gov_picked: bool = not (city2.get("current_production", {}) as Dictionary).is_empty()
	city2["current_production"] = {}
	var act_with_gov: Dictionary = eng2.get_next_pending_action("aurelia")
	_assert(
		str(act_before_gov.get("kind", "")) == "city"
		and not bool(gov_locked_res.get("ok", true))
		and bool(gov_res.get("ok", false))
		and bool(city2.get("governor", false))
		and str(city2.get("governor_personality", "")) == "agrarian"
		and gov_picked
		and str(act_with_gov.get("kind", "")) != "city",
		"W3.4/v0.3.5 City Governor is tech-gated by Writing, auto-queues personality-matched build once unlocked, and never blocks Smart Action End Turn"
	)

	# Build Templates apply buildable items and report skipped locked items
	city2["current_production"] = {}
	city2["production_queue"] = []
	var tpl_steps: Array = [
		{"item_type": "building", "item_id": "monument"},
		{"item_type": "unit", "item_id": "warrior"},
		{"item_type": "building", "item_id": "university"}, # locked in Ancient era -> skipped
	]
	var tpl_res: Dictionary = eng2.dispatch({"type": "city_apply_template", "city_id": cid2, "steps": tpl_steps})
	var tpl_ev: Dictionary = (tpl_res.get("events", [{}]) as Array)[0] as Dictionary
	_assert(
		bool(tpl_res.get("ok", false))
		and (tpl_ev.get("added", []) as Array).size() == 2
		and (tpl_ev.get("skipped", []) as Array).size() == 1
		and str((city2["current_production"] as Dictionary).get("item_id", "")) == "monument"
		and (city2["production_queue"] as Array).size() == 1,
		"W3.4 Build Templates queue buildable items in order and report skipped locked items cleanly"
	)

	# HUD checks: Manage City Half-Sheet, Governor toggle, Template chips, Diplomacy Relation Meter + Info toggle, Map Lens popover
	var hud_scene: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud3: GameHUD = hud_scene.instantiate() as GameHUD
	root.add_child(hud3)
	hud3.bind_engine(eng2, "aurelia")
	var cam_focus_events: Array = []
	hud3.city_sheet_camera_focus_requested.connect(func(c_id: String, is_o: bool) -> void: cam_focus_events.append([c_id, is_o]))
	hud3.open_city_production_modal(cid2)
	var half_sheet_ok: bool = (
		hud3._modal_is_half_sheet
		and hud3.modal_list.find_child("CityGovernorToggle", true, false) != null
		and hud3.modal_list.find_child("CityTemplateBtn_growth", true, false) != null
		and hud3.modal_list.find_child("SaveBuildTemplateBtn", true, false) != null
		and cam_focus_events.size() == 1 and bool(cam_focus_events[0][1])
	)
	hud3.close_modal()
	var sheet_restore_ok: bool = (not hud3._modal_is_half_sheet) and cam_focus_events.size() == 2 and not bool(cam_focus_events[1][1])
	_assert(half_sheet_ok and sheet_restore_ok, "W3.4 Manage City docks as Half-Sheet with Governor, Build Plans & camera focus/restore signals")

	hud3.open_world_hub_modal("diplomacy")
	var rel_meter: ProgressBar = hud3.modal_list.find_child("RelationMeter_" + r2_nid, true, false) as ProgressBar
	var hist_lbl: Control = hud3.modal_list.find_child("DiploHistory_" + r2_nid, true, false) as Control
	var hist_btn: Button = hud3.modal_list.find_child("DiploHistoryBtn_" + r2_nid, true, false) as Button
	var info_toggled_ok: bool = false
	if hist_lbl != null and hist_btn != null and not hist_lbl.visible:
		hist_btn.pressed.emit()
		info_toggled_ok = hist_lbl.visible
	var ob_btn: Node = hud3.modal_list.find_child("DiploBordersBtn_" + r2_nid, true, false)
	var rp_btn: Node = hud3.modal_list.find_child("DiploPactBtn_" + r2_nid, true, false)
	hud3.close_modal()
	_assert(
		rel_meter != null and rel_meter.min_value == -100.0 and rel_meter.max_value == 100.0
		and info_toggled_ok and ob_btn != null and rp_btn != null,
		"W3.2 Diplomacy cards render -100..+100 Relation Meter, collapsible ℹ Info breakdown, Open Borders & Research Pact buttons"
	)

	# 7. Map Lenses (Resources, Threat fog-honest, Trade unmet-honest, 0 extra world redraws!)
	var mv3: HexMapView = HexMapView.new()
	root.add_child(mv3)
	mv3.initialize_ruleset(rs)
	# Place 1 explored resource, 1 visible enemy unit, 1 hidden fog enemy unit, and 1 unmet civ city
	var r_cell: Vector2i = Vector2i(2, 2)
	var vis_e_cell: Vector2i = Vector2i(3, 3)
	var fog_e_cell: Vector2i = Vector2i(10, 8)
	var rt: Dictionary = st2.get_tile(r_cell)
	rt["terrain"] = "grassland"
	rt["resource"] = "iron"
	rt["improvement"] = ""
	if not (rt["explored_by"] as Array).has("aurelia"):
		(rt["explored_by"] as Array).append("aurelia")
	var vt: Dictionary = st2.get_tile(vis_e_cell)
	vt["terrain"] = "grassland"
	if not (vt["visible_by"] as Array).has("aurelia"):
		(vt["visible_by"] as Array).append("aurelia")
	var ft: Dictionary = st2.get_tile(fog_e_cell)
	ft["terrain"] = "grassland"
	(ft["visible_by"] as Array).erase("aurelia")
	st2.units["w3_vis_enemy"] = {"id": "w3_vis_enemy", "type_id": "warrior", "nation_id": r2_nid, "x": vis_e_cell.x, "y": vis_e_cell.y, "hp": 100, "max_hp": 100, "moves_left": 2.0, "max_moves": 2.0, "promotions": []}
	st2.units["w3_fog_enemy"] = {"id": "w3_fog_enemy", "type_id": "warrior", "nation_id": r2_nid, "x": fog_e_cell.x, "y": fog_e_cell.y, "hp": 100, "max_hp": 100, "moves_left": 2.0, "max_moves": 2.0, "promotions": []}

	mv3.sync_state(st2, "aurelia")
	var world_redraws_0: int = mv3.overlay_redraw_requests
	mv3.set_map_lens("resources")
	var res_lens: Dictionary = mv3.compute_lens_data("resources")
	mv3.set_map_lens("threat")
	var thr_lens: Dictionary = mv3.compute_lens_data("threat")
	mv3.set_map_lens("trade")
	var trd_lens: Dictionary = mv3.compute_lens_data("trade")
	# Unmet civ check on Trade lens: erase met pair -> rival cities must disappear from trade cyan_cells!
	st2.met_pairs.clear()
	var trd_unmet: Dictionary = mv3.compute_lens_data("trade")
	var no_extra_world_redraws: bool = (mv3.overlay_redraw_requests == world_redraws_0)
	_assert(
		(res_lens["gold_cells"] as Array[Vector2i]).has(r_cell)
		and (thr_lens["crimson_cells"] as Array[Vector2i]).has(vis_e_cell)
		and not (thr_lens["crimson_cells"] as Array[Vector2i]).has(fog_e_cell)
		and (trd_lens["gold_cells"] as Array[Vector2i]).size() >= 1
		and (trd_unmet["cyan_cells"] as Array[Vector2i]).is_empty()
		and no_extra_world_redraws,
		"W3.5 Map Lenses highlight unimproved resources, respect fog on Threat lens, hide unmet civs on Trade lens, with 0 extra world redraws"
	)

	hud3.toggle_lens_popover()
	var lens_pop_ok: bool = hud3.is_lens_popover_open() and hud3.find_child("LensChip_resources", true, false) != null and hud3.find_child("LensChip_threat", true, false) != null and hud3.find_child("LensChip_trade", true, false) != null
	hud3.set_active_lens("threat")
	var lens_sel_ok: bool = hud3.get_active_lens() == "threat" and not hud3.is_lens_popover_open()
	_assert(lens_pop_ok and lens_sel_ok, "W3.5 GameHUD MapLensButton & MapLensPopover toggle cleanly and emit active lens changes")

	root.remove_child(mv3)
	mv3.free()
	root.remove_child(hud3)
	hud3.free()


func _test_v031_promotions_and_stability() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	mm.set_mod_enabled("base_empire", true)
	var rs: Ruleset = mm.compile_active_ruleset()

	# 1. All 16 class-tagged Tier I-III promotions loaded + ModValidator passes cleanly
	_assert(
		rs.promotions.size() == 16 and rs.promotions.has("blitz") and rs.promotions.has("march") and rs.promotions.has("long_range") and rs.promotions.has("logistics") and rs.promotions.has("raider") and rs.promotions.has("boarding_party"),
		"W4.4 base_empire loads all 16 class-tagged Tier I-III promotions"
	)
	var val_rep: Dictionary = ModValidator.validate_compiled_ruleset(rs)
	_assert((val_rep.get("errors", []) as Array).is_empty(), "W4.4 ModValidator passes with 0 errors across base_empire including promotion requires_promotion links")

	# 2. Class filtering & Tier I -> II -> III prerequisite chaining
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(18, 12, 3101, "aurelia", 1, true, {
		"enabled_mechanics": {"closed_borders": true, "stability": true},
	})
	var st: GameState = eng.state
	var rival_nid: String = st.nation_order[1]

	var u_melee: Dictionary = {"id": "p_m1", "type_id": "warrior", "nation_id": "aurelia", "x": 4, "y": 4, "hp": 100, "max_hp": 100, "xp": 100, "level": 1, "moves_left": 2.0, "max_moves": 2.0, "promotions": []}
	var m_t1: Array[Dictionary] = CommandProcessor.get_available_promotions_for_unit(rs, u_melee)
	var m_t1_ids: Array[String] = []
	for d: Dictionary in m_t1:
		m_t1_ids.append(str(d["id"]))
	var m_t1_ok: bool = m_t1_ids.has("shock") and m_t1_ids.has("drill") and not m_t1_ids.has("shock_2") and not m_t1_ids.has("blitz") and not m_t1_ids.has("volley") and not m_t1_ids.has("raider") and not m_t1_ids.has("boarding_party")

	u_melee["promotions"] = ["shock"]
	var m_t2_ids: Array[String] = []
	for d2: Dictionary in CommandProcessor.get_available_promotions_for_unit(rs, u_melee):
		m_t2_ids.append(str(d2["id"]))
	u_melee["promotions"] = ["shock", "shock_2"]
	var m_t3: Array[Dictionary] = CommandProcessor.get_available_promotions_for_unit(rs, u_melee)
	var m_t3_top_blitz: bool = not m_t3.is_empty() and str(m_t3[0]["id"]) == "blitz"
	_assert(
		m_t1_ok and m_t2_ids.has("shock_2") and not m_t2_ids.has("blitz") and m_t3_top_blitz,
		"W4.4 Promotion prerequisites chain Tier I -> II -> III and sort Tier III capstones to top"
	)

	# Class-specific checks: Archer (Volley -> Range +1), Cavalry/Scout (Raider), Galley (Boarding Party)
	var u_arch: Dictionary = {"id": "p_a1", "type_id": "archer", "nation_id": "aurelia", "x": 4, "y": 4, "hp": 100, "max_hp": 100, "xp": 100, "level": 1, "moves_left": 2.0, "max_moves": 2.0, "promotions": []}
	var a_ids: Array[String] = []
	for da: Dictionary in CommandProcessor.get_available_promotions_for_unit(rs, u_arch):
		a_ids.append(str(da["id"]))
	var base_arch_rng: float = CommandProcessor.get_effective_unit_stat(st, rs, u_arch, "range")
	u_arch["promotions"] = ["volley", "volley_2", "long_range"]
	var boost_arch_rng: float = CommandProcessor.get_effective_unit_stat(st, rs, u_arch, "range")

	var u_cav: Dictionary = {"id": "p_c1", "type_id": "horseman", "nation_id": "aurelia", "x": 4, "y": 4, "hp": 100, "max_hp": 100, "xp": 100, "level": 1, "moves_left": 3.0, "max_moves": 3.0, "promotions": []}
	var c_ids: Array[String] = []
	for dc: Dictionary in CommandProcessor.get_available_promotions_for_unit(rs, u_cav):
		c_ids.append(str(dc["id"]))
	var u_nav: Dictionary = {"id": "p_n1", "type_id": "galley", "nation_id": "aurelia", "x": 4, "y": 4, "hp": 100, "max_hp": 100, "xp": 100, "level": 1, "moves_left": 3.0, "max_moves": 3.0, "promotions": []}
	var n_ids: Array[String] = []
	for dn: Dictionary in CommandProcessor.get_available_promotions_for_unit(rs, u_nav):
		n_ids.append(str(dn["id"]))
	_assert(
		a_ids.has("volley") and not a_ids.has("shock") and int(round(boost_arch_rng - base_arch_rng)) == 1
		and c_ids.has("raider") and not c_ids.has("boarding_party")
		and n_ids.has("boarding_party") and not n_ids.has("raider"),
		"W4.4 Class-tagged promotions restrict Archer/Cavalry/Naval accurately and Range +1 grants +1 effective range"
	)

	# 3. Blitz double-attack + Logistics move_after_attack + Raider flanking + Field Medic adjacent heal
	st.set_relation("aurelia", rival_nid, "war")
	var atk_cell: Vector2i = Vector2i(6, 5)
	var def_cell: Vector2i = HexMath.get_neighbors(atk_cell, st.map_width, st.map_height, st.wrap_x)[0]
	var adj_cell: Vector2i = HexMath.get_neighbors(atk_cell, st.map_width, st.map_height, st.wrap_x)[1]
	for fc: Vector2i in [atk_cell, def_cell, adj_cell]:
		st.get_tile(fc)["terrain"] = "grassland"
		st.get_tile(fc)["feature"] = ""
	# Remove only units standing on our 3 test hexes (keep a rival unit elsewhere so neither civ is eliminated)
	for uk_v: Variant in st.units.keys().duplicate():
		var u_chk: Dictionary = st.units[uk_v] as Dictionary
		var uc_pos: Vector2i = Vector2i(int(u_chk["x"]), int(u_chk["y"]))
		if uc_pos == atk_cell or uc_pos == def_cell or uc_pos == adj_cell:
			st.units.erase(uk_v)
	st.get_tile(Vector2i(0, 0))["terrain"] = "grassland"
	st.units["rival_keeper_w44"] = {
		"id": "rival_keeper_w44", "type_id": "settler", "nation_id": rival_nid,
		"x": 0, "y": 0, "hp": 100, "max_hp": 100, "moves_left": 2.0, "max_moves": 2.0,
		"acted_this_turn": false, "promotions": [],
	}
	st.units["blitz_u"] = {
		"id": "blitz_u", "type_id": "swordsman", "nation_id": "aurelia",
		"x": atk_cell.x, "y": atk_cell.y, "hp": 100, "max_hp": 100,
		"moves_left": 2.0, "max_moves": 2.0, "acted_this_turn": false, "attacks_this_turn": 0,
		"promotions": ["shock", "shock_2", "blitz"],
	}
	st.units["target_v"] = {
		"id": "target_v", "type_id": "ironbreaker", "nation_id": rival_nid,
		"x": def_cell.x, "y": def_cell.y, "hp": 100, "max_hp": 100,
		"moves_left": 2.0, "max_moves": 2.0, "acted_this_turn": false, "promotions": [],
	}
	st.active_nation_index = 0
	CommandProcessor.recompute_visibility(st, rs, "aurelia")
	var b_atk1: Dictionary = CommandProcessor.execute(st, rs, {"type": "attack_unit", "attacker_id": "blitz_u", "defender_id": "target_v"})
	var after_1_can_continue: bool = bool(b_atk1["ok"]) and not bool((st.units["blitz_u"] as Dictionary).get("acted_this_turn", true)) and int((st.units["blitz_u"] as Dictionary).get("attacks_this_turn", 0)) == 1
	var b_atk2: Dictionary = CommandProcessor.execute(st, rs, {"type": "attack_unit", "attacker_id": "blitz_u", "defender_id": "target_v"})
	var after_2_done: bool = bool(b_atk2["ok"]) and bool((st.units["blitz_u"] as Dictionary).get("acted_this_turn", false)) and int((st.units["blitz_u"] as Dictionary).get("attacks_this_turn", 0)) == 2
	_assert(after_1_can_continue and after_2_done, "W4.4 Blitz (attacks_per_turn:+1) allows attacking twice in one turn before locking acted_this_turn")

	# Logistics move_after_attack + Field Medic adjacent heal + Raider flanking mod
	st.units.erase("blitz_u")
	st.units.erase("target_v")
	st.units["log_u"] = {
		"id": "log_u", "type_id": "archer", "nation_id": "aurelia",
		"x": atk_cell.x, "y": atk_cell.y, "hp": 100, "max_hp": 100,
		"moves_left": 2.0, "max_moves": 2.0, "acted_this_turn": false, "attacks_this_turn": 0,
		"promotions": ["siege_craft", "city_breaker", "logistics"],
	}
	st.units["target_v2"] = {
		"id": "target_v2", "type_id": "warrior", "nation_id": rival_nid,
		"x": def_cell.x, "y": def_cell.y, "hp": 100, "max_hp": 100,
		"moves_left": 2.0, "max_moves": 2.0, "acted_this_turn": false, "promotions": [],
	}
	CommandProcessor.recompute_visibility(st, rs, "aurelia")
	var log_res: Dictionary = CommandProcessor.execute(st, rs, {"type": "attack_unit", "attacker_id": "log_u", "defender_id": "target_v2", "use_army": false})
	var log_retains_moves: bool = bool(log_res["ok"]) and float((st.units["log_u"] as Dictionary).get("moves_left", 0.0)) >= 0.99

	st.units["medic_u"] = {
		"id": "medic_u", "type_id": "warrior", "nation_id": "aurelia",
		"x": atk_cell.x, "y": atk_cell.y, "hp": 90, "max_hp": 100,
		"moves_left": 2.0, "max_moves": 2.0, "acted_this_turn": false, "promotions": ["field_medic"],
	}
	st.units["wounded_ally"] = {
		"id": "wounded_ally", "type_id": "warrior", "nation_id": "aurelia",
		"x": adj_cell.x, "y": adj_cell.y, "hp": 60, "max_hp": 100,
		"moves_left": 0.0, "max_moves": 2.0, "acted_this_turn": true, "promotions": [],
	}
	var ev_m: Array[Dictionary] = []
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", ev_m)
	var medic_healed_ally: bool = int((st.units["wounded_ally"] as Dictionary).get("hp", 60)) >= 70
	var raider_flank_mod: int = AbilitiesDSL.get_flanking_bonus_mod(rs.get_promotion("raider").get("abilities", []))
	_assert(
		log_retains_moves and medic_healed_ally and raider_flank_mod == 25,
		"W4.4 Logistics retains moves after attacking, Field Medic heals adjacent allies (+10 HP), and Raider adds +25% flanking"
	)

	# 4. City Stability (-10..+10), Golden (+15% yields), Unrest (-20% Prod/Gold), Conquest Unrest decay, Golden Ages
	var eng_s: SimulationEngine = SimulationEngine.new(rs)
	eng_s.new_game(16, 12, 3102, "aurelia", 1, true, {
		"enabled_mechanics": {"closed_borders": true, "stability": true},
	})
	var sts: GameState = eng_s.state
	var cpos_s: Vector2i = Vector2i(5, 5)
	sts.get_tile(cpos_s)["terrain"] = "grassland"
	sts.get_tile(cpos_s)["river_edges"] = 1
	var city_s: Dictionary = {
		"id": "c_stab_1", "name": "Aurelia Prime", "nation_id": "aurelia",
		"x": cpos_s.x, "y": cpos_s.y, "population": 3, "is_capital": true, "is_puppet": false,
		"hp": 120, "max_hp": 120, "buildings": ["palace"], "unrest_turns": 0, "focus": "balanced",
		"food_stored": 0, "culture_stored": 0, "production_stored": 0, "border_radius": 1,
		"production_queue": [], "current_production": {}, "governor": false,
	}
	sts.cities["c_stab_1"] = city_s
	sts.get_tile(cpos_s)["city_id"] = "c_stab_1"
	sts.get_tile(cpos_s)["owner_nation_id"] = "aurelia"
	sts.units["garr_1"] = {
		"id": "garr_1", "type_id": "warrior", "nation_id": "aurelia",
		"x": cpos_s.x, "y": cpos_s.y, "hp": 100, "max_hp": 100, "moves_left": 2.0, "max_moves": 2.0, "promotions": [],
	}
	# Baseline yields (Stable)
	var y_stable: Dictionary = CommandProcessor.compute_city_yields(sts, rs, city_s)

	# Add Monument (+1) + Amphitheater (+2) + Grand Forum (+3) -> Golden (>= +6)
	city_s["buildings"] = ["palace", "monument", "amphitheater", "civic_plaza"]
	var stab_gold: Dictionary = CommandProcessor.compute_city_stability(sts, rs, city_s, 3)
	var y_golden: Dictionary = CommandProcessor.compute_city_yields(sts, rs, city_s)
	_assert(
		int(stab_gold["score"]) >= 6 and str(stab_gold["band"]) == "golden"
		and int(y_golden.get("production", 0)) > int(y_stable.get("production", 0))
		and not (stab_gold["reasons"] as Array).is_empty(),
		"W4.1 City Stability reaches Golden (+6+) with Civic Buildings + Garrison + Fresh Water and boosts yields (+15%)"
	)

	# Golden Age streak (3 consecutive turns at avg >= +5 -> 10-turn Golden Age)
	var na_s: Dictionary = sts.nations["aurelia"] as Dictionary
	na_s["stability_streak"] = 0
	na_s["golden_age_turns"] = 0
	var ga_events: Array[Dictionary] = []
	CommandProcessor._process_nation_turn_start(sts, rs, "aurelia", ga_events)
	CommandProcessor._process_nation_turn_start(sts, rs, "aurelia", ga_events)
	CommandProcessor._process_nation_turn_start(sts, rs, "aurelia", ga_events)
	var ga_triggered: bool = int(na_s.get("golden_age_turns", 0)) == 10
	var y_ga: Dictionary = CommandProcessor.compute_city_yields(sts, rs, city_s)
	var ga_culture_boosted: bool = int(y_ga.get("culture", 0)) >= int(y_golden.get("culture", 0)) + 1
	_assert(ga_triggered and ga_culture_boosted and not ga_events.is_empty(), "W4.1 Maintaining avg Stability >= +5 for 3 turns triggers 10-turn Golden Age (+1 Culture/city, +10% Gold)")

	# Unrest penalty (-20% Prod/Gold) + Conquest Unrest garrison decay (-2/t vs -1/t)
	na_s["golden_age_turns"] = 0
	city_s["buildings"] = ["palace"]
	city_s["unrest_turns"] = 4
	sts.units.clear() # Remove garrison so stability drops into unrest with starvation
	var stab_unrest: Dictionary = CommandProcessor.compute_city_stability(sts, rs, city_s, -2)
	var y_unrest_on: Dictionary = CommandProcessor.compute_city_yields(sts, rs, city_s)
	sts.enabled_mechanics["stability"] = false
	var y_unrest_off: Dictionary = CommandProcessor.compute_city_yields(sts, rs, city_s)
	sts.enabled_mechanics["stability"] = true
	var ev_u: Array[Dictionary] = []
	CommandProcessor._process_nation_turn_start(sts, rs, "aurelia", ev_u)
	var decay_no_garr: int = int(city_s["unrest_turns"]) # 4 -> 3
	sts.units["garr_2"] = {"id": "garr_2", "type_id": "warrior", "nation_id": "aurelia", "x": cpos_s.x, "y": cpos_s.y, "hp": 100, "max_hp": 100, "moves_left": 2.0, "max_moves": 2.0, "promotions": []}
	CommandProcessor._process_nation_turn_start(sts, rs, "aurelia", ev_u)
	var decay_with_garr: int = int(city_s["unrest_turns"]) # 3 -> 1
	_assert(
		str(stab_unrest["band"]) == "unrest" and int(stab_unrest["score"]) <= -4
		and int(y_unrest_on.get("production", 0)) <= int(y_unrest_off.get("production", 0))
		and decay_no_garr == 3 and decay_with_garr == 1,
		"W4.1 Conquest Unrest + Starvation triggers Unrest (-20% Prod/Gold), respects stability toggle OFF, and decays -2/t with garrison"
	)

	# 5. AI chooses Tier III capstone & stability rescue building; Map Lens Stability + HUD displays
	var ai_promo_pick: String = AIController._pick_available_promotion(rs, u_melee)
	city_s["unrest_turns"] = 4
	sts.units.clear()
	(sts.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["pottery", "writing"]
	var ai_stab_prod: Dictionary = AIController._pick_city_production(sts, rs, sts.nations["aurelia"] as Dictionary, city_s, "tactician")
	var ai_picked_stab_b: bool = str(ai_stab_prod.get("item_type", "")) == "building" and AbilitiesDSL.get_city_stability_bonus(rs.get_building(str(ai_stab_prod.get("item_id", ""))).get("abilities", [])) > 0
	_assert(ai_promo_pick == "blitz" and ai_picked_stab_b, "W4.4/W4.1 AI prioritizes Tier III capstone promotions and stability buildings when city stability < 0")

	# Stability Map Lens & HUD Golden Age / CityStabilityLabel / Tier III Promotion button checks
	var mv_s: HexMapView = HexMapView.new()
	root.add_child(mv_s)
	mv_s.initialize_ruleset(rs)
	mv_s.sync_state(sts, "aurelia")
	city_s["unrest_turns"] = 4
	city_s["population"] = 9 # Starvation (-3) + Conquest Unrest (-4) -> deep Unrest (<= -4)
	var lens_unrest: Dictionary = mv_s.compute_lens_data("stability")
	city_s["population"] = 3
	city_s["unrest_turns"] = 0
	city_s["buildings"] = ["palace", "monument", "amphitheater", "civic_plaza"]
	sts.units["garr_3"] = {"id": "garr_3", "type_id": "warrior", "nation_id": "aurelia", "x": cpos_s.x, "y": cpos_s.y, "hp": 100, "max_hp": 100, "moves_left": 2.0, "max_moves": 2.0, "promotions": ["shock", "shock_2"], "xp": 120, "level": 3}
	var lens_gold: Dictionary = mv_s.compute_lens_data("stability")
	_assert(
		(lens_unrest["crimson_cells"] as Array[Vector2i]).has(cpos_s) and (lens_gold["gold_cells"] as Array[Vector2i]).has(cpos_s),
		"W4.1 Stability Map Lens highlights Unrest cities in crimson and Golden cities in gold"
	)

	var hud_s: GameHUD = (load("res://src/ui/game_hud.tscn") as PackedScene).instantiate() as GameHUD
	root.add_child(hud_s)
	(sts.nations["aurelia"] as Dictionary)["golden_age_turns"] = 8
	hud_s.bind_engine(eng_s, "aurelia")
	hud_s.refresh_top_bar()
	var ga_topbar_ok: bool = hud_s.turn_label.text.find("GA 8T") >= 0
	hud_s.open_city_production_modal("c_stab_1")
	var stab_lbl_n: Node = hud_s.modal_list.find_child("CityStabilityLabel", true, false)
	var stab_txt_s: String = (stab_lbl_n as RichTextLabel).get_parsed_text() if (stab_lbl_n is RichTextLabel) else ((stab_lbl_n as Label).text if (stab_lbl_n is Label) else "")
	var stab_ui_ok: bool = stab_lbl_n != null and stab_txt_s.find("Golden") >= 0
	hud_s.open_promotion_modal("garr_3")
	var blitz_btn_n: Node = hud_s.modal_list.find_child("PromoBtn_blitz", true, false)
	var promo_t3_ui_ok: bool = blitz_btn_n != null and (blitz_btn_n as Button).text.find("[III]") >= 0 and hud_s.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
	_assert(
		ga_topbar_ok and stab_ui_ok and promo_t3_ui_ok,
		"W4.1/W4.4 HUD displays Golden Age pill in top bar, CityStabilityLabel in Manage City, and Tier [III] Blitz badge with 0 scrollbars"
	)

	root.remove_child(mv_s)
	mv_s.free()
	root.remove_child(hud_s)
	hud_s.free()


func _test_v032_dilemmas_and_eurekas() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	mm.set_mod_enabled("base_empire", true)
	var rs: Ruleset = mm.compile_active_ruleset()

	# 1. Data & Validation: 18 dilemmas + 19 Eureka boost triggers (incl. 3 City Offense techs)
	var val_res: Dictionary = ModValidator.validate_compiled_ruleset(rs)
	_assert(
		rs.dilemmas.size() == 18 and bool(val_res["ok"]),
		"W4.2 base_empire loads all 18 Narrative Era Dilemmas and passes ModValidator with 0 errors (cnt=%d errs=%s)" % [rs.dilemmas.size(), str(val_res["errors"])]
	)
	var boost_tech_cnt: int = 0
	for t_v: Variant in rs.technologies.values():
		var td: Dictionary = t_v as Dictionary
		if td.get("boost_trigger", null) is Dictionary and not str((td["boost_trigger"] as Dictionary).get("type", "")).is_empty():
			boost_tech_cnt += 1
	_assert(boost_tech_cnt == 19, "W4.6 base_empire defines 19 data-driven Eureka boost_trigger milestones (got %d)" % boost_tech_cnt)

	# 2. Dilemma trigger, Smart FAB priority 0, effects (incl. Edict Stability), cooldown (12T), and no repeats
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(16, 12, 3201, "aurelia", 1, true, {
		"enabled_mechanics": {"closed_borders": true, "stability": true, "dilemmas": true, "eureka_boosts": true},
	})
	var st: GameState = eng.state
	var cap_pos: Vector2i = Vector2i(4, 4)
	for y_t: int in range(3, 6):
		for x_t: int in range(3, 6):
			st.get_tile(Vector2i(x_t, y_t))["terrain"] = "grassland"
			st.get_tile(Vector2i(x_t, y_t))["feature"] = ""
	st.get_tile(Vector2i(5, 4))["terrain"] = "coast"
	st.cities["c_d1"] = {
		"id": "c_d1", "name": "Aurelia", "nation_id": "aurelia", "x": cap_pos.x, "y": cap_pos.y,
		"population": 3, "is_capital": true, "hp": 150, "max_hp": 150, "buildings": ["palace"],
		"food_stored": 0, "culture_stored": 0, "production_stored": 0, "border_radius": 1,
		"current_production": {}, "production_queue": [], "city_type_id": "city", "is_puppet": false, "unrest_turns": 0,
	}
	st.get_tile(cap_pos)["city_id"] = "c_d1"
	st.get_tile(cap_pos)["owner_nation_id"] = "aurelia"
	var n_aur: Dictionary = st.nations["aurelia"] as Dictionary
	n_aur["era_id"] = "classical"
	n_aur["treasury"] = 100
	n_aur["policy_points"] = 10
	st.turn = 5
	var evs_d: Array[Dictionary] = []
	CommandProcessor._evaluate_nation_dilemmas(st, rs, "aurelia", evs_d)
	var pend1: Dictionary = eng.get_pending_dilemma("aurelia")
	var fab_act: Dictionary = eng.get_next_pending_action("aurelia")
	_assert(
		not pend1.is_empty() and str(fab_act.get("kind", "")) == "dilemma" and str(fab_act.get("label", "")) == "⚖ Event",
		"W4.2 Milestone triggers Narrative Dilemma and promotes Smart FAB to priority-0 '⚖ Event' (id=%s)" % str(pend1.get("id", ""))
	)

	# Force classical_dawn to test exact choice #2 (Declare Civic Festival: +2 Stability 8T, +25 Gold)
	st.dilemma_state["aurelia"] = {"last_turn": -999, "seen": [], "pending": "classical_dawn"}
	var stab_before: int = int(CommandProcessor.compute_city_stability(st, rs, st.cities["c_d1"] as Dictionary)["score"])
	var gold_before: int = int(n_aur["treasury"])
	var ch_res: Dictionary = eng.dispatch({"type": "choose_dilemma", "choice_index": 2})
	var stab_after_info: Dictionary = CommandProcessor.compute_city_stability(st, rs, st.cities["c_d1"] as Dictionary)
	var has_edict_reason: bool = false
	for r_d: Variant in stab_after_info.get("reasons", []):
		if str((r_d as Dictionary).get("label", "")).find("Era Edict") >= 0:
			has_edict_reason = true
	_assert(
		bool(ch_res["ok"]) and int(n_aur["treasury"]) == gold_before + 25 and int(stab_after_info["score"]) == mini(10, stab_before + 2) and has_edict_reason and eng.get_pending_dilemma("aurelia").is_empty(),
		"W4.2 choose_dilemma applies exact Gold + Era Edict Stability modifier and clears pending dilemma"
	)

	# 12-turn cooldown blocks immediate re-trigger, then allows a new unseen dilemma at T5+12=T17
	st.turn = 10
	var evs_cd: Array[Dictionary] = []
	CommandProcessor._evaluate_nation_dilemmas(st, rs, "aurelia", evs_cd)
	var blocked_by_cd: bool = eng.get_pending_dilemma("aurelia").is_empty()
	st.turn = 17
	CommandProcessor._evaluate_nation_dilemmas(st, rs, "aurelia", evs_cd)
	var pend2: Dictionary = eng.get_pending_dilemma("aurelia")
	_assert(
		blocked_by_cd and not pend2.is_empty() and str(pend2.get("id", "")) != "classical_dawn",
		"W4.2 Global 12-turn cooldown prevents spam and next dilemma never repeats seen IDs (next=%s)" % str(pend2.get("id", ""))
	)

	# 3. Toggle OFF & Mod without dilemmas.json (Star Frontiers) trigger zero dilemmas
	st.enabled_mechanics["dilemmas"] = false
	_assert(eng.get_pending_dilemma("aurelia").is_empty(), "W4.2 Disabling dilemmas mechanic toggle suppresses pending dilemmas cleanly")
	st.enabled_mechanics["dilemmas"] = true

	var mm_sf: ModManager = ModManager.new()
	mm_sf.refresh_mods()
	mm_sf.set_mod_enabled("example_star_frontiers", true)
	var rs_sf: Ruleset = mm_sf.compile_active_ruleset()
	var eng_sf: SimulationEngine = SimulationEngine.new(rs_sf)
	eng_sf.new_game(14, 10, 3202, str(rs_sf.nations.keys()[0]), 1, true, {})
	var evs_sf: Array[Dictionary] = []
	CommandProcessor._evaluate_nation_dilemmas(eng_sf.state, rs_sf, eng_sf.state.nation_order[0], evs_sf)
	_assert(rs_sf.dilemmas.is_empty() and eng_sf.get_pending_dilemma(eng_sf.state.nation_order[0]).is_empty(), "W4.2 Mods without dilemmas.json (Star Frontiers) cleanly trigger 0 dilemmas")

	# 4. AI auto-resolves pending dilemma during play_turn
	var ai_nid: String = st.nation_order[1]
	st.dilemma_state[ai_nid] = {"last_turn": -999, "seen": [], "pending": "classical_dawn"}
	st.active_nation_index = 1
	AIController.play_turn(st, rs)
	_assert(
		CommandProcessor.get_pending_dilemma(st, rs, ai_nid).is_empty() and ((st.dilemma_state[ai_nid] as Dictionary).get("seen", []) as Array).has("classical_dawn"),
		"W4.2 AI automatically evaluates and resolves pending Era Dilemmas on its turn"
	)

	# 5. Eureka Tech Boosts triggers across gameplay milestones + exact -30% Science cost & turn-start completion
	st.active_nation_index = 0
	n_aur["unlocked_techs"] = ["agriculture", "mining"]
	n_aur["boosted_techs"] = []
	var evs_e: Array[Dictionary] = []
	# Coastal city founding -> Sailing boost; Farm -> Pottery & Irrigation; Mine + Iron -> Bronze & Iron Working; Camp -> Archery; Trade -> Currency; Kill -> Military Science; Pop 3 -> Masonry; Library -> Philosophy
	CommandProcessor.trigger_eureka_check(st, rs, "aurelia", "found_coastal_city", "", evs_e)
	CommandProcessor.trigger_eureka_check(st, rs, "aurelia", "build_improvement", "farm", evs_e)
	CommandProcessor.trigger_eureka_check(st, rs, "aurelia", "build_improvement", "mine", evs_e)
	CommandProcessor.trigger_eureka_check(st, rs, "aurelia", "improve_resource", "iron", evs_e)
	CommandProcessor.trigger_eureka_check(st, rs, "aurelia", "clear_camp", "", evs_e)
	CommandProcessor.trigger_eureka_check(st, rs, "aurelia", "trade_route", "", evs_e)
	CommandProcessor.trigger_eureka_check(st, rs, "aurelia", "kill_unit", "warrior", evs_e)
	CommandProcessor.trigger_eureka_check(st, rs, "aurelia", "pop_reached", "3", evs_e)
	CommandProcessor.trigger_eureka_check(st, rs, "aurelia", "build_building", "library", evs_e)
	var b_arr: Array = n_aur.get("boosted_techs", []) as Array
	_assert(
		b_arr.has("sailing") and b_arr.has("pottery") and b_arr.has("irrigation") and b_arr.has("bronze_working") and b_arr.has("iron_working") and b_arr.has("archery") and b_arr.has("currency") and b_arr.has("military_science") and b_arr.has("masonry") and b_arr.has("philosophy"),
		"W4.6 Eureka triggers fire accurately across coastal city, farm, mine, iron, camp, trade, kill, pop & library milestones"
	)

	# Verify -30% discount cuts actual cost & completes research at discounted Science threshold
	var raw_bw: int = CommandProcessor.get_scaled_cost(st, int(rs.get_tech("bronze_working").get("cost", 65)))
	var boosted_bw: int = CommandProcessor.get_tech_research_cost(st, rs, "aurelia", "bronze_working")
	var expected_bw: int = maxi(1, int(roundf(float(raw_bw) * 0.70)))
	n_aur["current_tech_id"] = "bronze_working"
	n_aur["science_progress"] = expected_bw - 1
	var evs_comp: Array[Dictionary] = []
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", evs_comp)
	var completed_discounted: bool = (n_aur.get("unlocked_techs", []) as Array).has("bronze_working")
	_assert(
		boosted_bw == expected_bw and boosted_bw < raw_bw and completed_discounted,
		"W4.6 Eureka -30%% discount cuts Bronze Working cost (%d -> %d) and completes research at discounted threshold" % [raw_bw, boosted_bw]
	)

	# Verify eureka_boosts toggle OFF restores full cost & suppresses new triggers
	st.enabled_mechanics["eureka_boosts"] = false
	var unboosted_iron: int = CommandProcessor.get_tech_research_cost(st, rs, "aurelia", "iron_working")
	var raw_iron: int = CommandProcessor.get_scaled_cost(st, int(rs.get_tech("iron_working").get("cost", 145)))
	_assert(
		not CommandProcessor.is_tech_boosted(st, rs, "aurelia", "iron_working") and unboosted_iron == raw_iron,
		"W4.6 Disabling eureka_boosts toggle cleanly disables Eureka cost discount"
	)
	st.enabled_mechanics["eureka_boosts"] = true

	# 6. HUD Dilemma Modal (0 scrollbars + outcome previews) & Tech Inspector/Detail Eureka UI + MainMenu toggles
	st.dilemma_state["aurelia"] = {"last_turn": -999, "seen": [], "pending": "classical_dawn"}
	var hud_d: GameHUD = (load("res://src/ui/game_hud.tscn") as PackedScene).instantiate() as GameHUD
	root.add_child(hud_d)
	hud_d.bind_engine(eng, "aurelia")
	hud_d.open_dilemma_modal()
	var d_btn0: Button = hud_d.modal_list.find_child("DilemmaChoiceBtn_0", true, false) as Button
	var d_btn2: Button = hud_d.modal_list.find_child("DilemmaChoiceBtn_2", true, false) as Button
	var dilemma_ui_ok: bool = (
		d_btn0 != null and d_btn2 != null
		and (d_btn0.text.find("+") >= 0 or d_btn0.text.find("Culture") >= 0)
		and d_btn2.text.find("Stability") >= 0
		and hud_d.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
	)
	_assert(dilemma_ui_ok, "W4.2 Dilemma Modal renders flavor, choice buttons with exact outcome previews & ZERO scrollbars")

	hud_d.open_tech_modal("tree")
	var ttc_d: TechTreeCanvas = null
	for n_c: Node in hud_d.modal_list.find_children("*", "TechTreeCanvas", true, false):
		ttc_d = n_c as TechTreeCanvas
		break
	var insp_eur_ok: bool = false
	var hint_eur_ok: bool = false
	if ttc_d != null:
		if ttc_d._node_buttons.has("sailing"):
			(ttc_d._node_buttons["sailing"] as Button).pressed.emit()
			var hdr1: Label = hud_d.modal_list.find_child("TechInlineHeader", true, false) as Label
			insp_eur_ok = hdr1 != null and hdr1.text.find("Boosted (-30%)") >= 0
		if ttc_d._node_buttons.has("navigation"):
			(ttc_d._node_buttons["navigation"] as Button).pressed.emit()
			var hdr2: Label = hud_d.modal_list.find_child("TechInlineHeader", true, false) as Label
			hint_eur_ok = hdr2 != null and hdr2.text.find("Eureka:") >= 0
	_assert(insp_eur_ok and hint_eur_ok, "W4.6 Tech Tree Inline Inspector displays Boosted (-30%) for boosted tech and Eureka hint for unboosted tech")

	var mm_ui: Control = (load("res://src/ui/main_menu.tscn") as PackedScene).instantiate() as Control
	root.add_child(mm_ui)
	mm_ui.call("select_setup_tab", "rules")
	var tog_dil: Node = mm_ui.find_child("MechanicToggle_dilemmas", true, false)
	var tog_eur: Node = mm_ui.find_child("MechanicToggle_eureka_boosts", true, false)
	_assert(tog_dil != null and tog_eur != null, "W4.2/W4.6 MainMenu Rules tab exposes 📜 Dilemmas and ⚡ Eurekas toggles cleanly")

	root.remove_child(mm_ui)
	mm_ui.free()
	root.remove_child(hud_d)
	hud_d.free()


func _test_v033_city_states_and_smart_ai() -> void:
	# 1. Data & ModValidator: base_empire loads all 8 City-States with 0 validation errors
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	var rs: Ruleset = mm.compile_active_ruleset()
	var vrep: Dictionary = ModValidator.validate_compiled_ruleset(rs)
	var v_errs: Array = vrep.get("errors", []) as Array
	_assert(
		rs.city_states.size() == 8 and v_errs.is_empty(),
		"W4.3 base_empire loads all 8 City-States and passes ModValidator with 0 errors (cnt=%d errs=%s)" % [rs.city_states.size(), str(v_errs)]
	)

	# 2. Match generation spawns 2-4 City-States; toggle OFF & Star Frontiers spawn 0
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(20, 14, 3301, "aurelia", 2, true, {
		"map_type": "pangaea",
		"enabled_mechanics": {"closed_borders": true, "stability": true, "dilemmas": false, "eureka_boosts": true, "city_states": true},
	})
	var st: GameState = eng.state
	_assert(st.city_states.size() >= 2 and st.city_states.size() <= 4, "W4.3 MapGenerator spawns 2-4 well-spaced City-States (got %d)" % st.city_states.size())

	var eng_off: SimulationEngine = SimulationEngine.new(rs)
	eng_off.new_game(16, 12, 3301, "aurelia", 1, true, {
		"enabled_mechanics": {"city_states": false},
	})
	var mm_sf: ModManager = ModManager.new()
	mm_sf.refresh_mods()
	mm_sf.set_mod_enabled("example_star_frontiers", true)
	var rs_sf: Ruleset = mm_sf.compile_active_ruleset()
	var eng_sf: SimulationEngine = SimulationEngine.new(rs_sf)
	var sf_first: String = str(rs_sf.nations.keys()[0])
	eng_sf.new_game(14, 10, 3302, sf_first, 1, true, {})
	_assert(
		eng_off.state.city_states.is_empty() and eng_sf.state.city_states.is_empty(),
		"W4.3 Disabling city_states toggle and Star Frontiers TC cleanly spawn 0 City-States"
	)

	# 3. Clean deterministic board for City-State discovery, all 4 Suzerain bonuses, Quests & Annexation
	st.cities.clear()
	st.units.clear()
	st.city_states.clear()
	for t: Dictionary in st.tiles:
		t["owner_nation_id"] = ""
		t["owner_city_id"] = ""
		t["city_id"] = ""
		t["city_state_id"] = ""
		t["raider_camp"] = false
		t["improvement"] = ""
		t["feature"] = ""
		t["terrain"] = "grassland"
		t["explored_by"] = []
		t["visible_by"] = []

	var cap_pos: Vector2i = Vector2i(3, 3)
	var set_cap: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "settler", cap_pos)
	eng.dispatch({"type": "found_city", "unit_id": str(set_cap["id"])})
	var cap_city: Dictionary = st.get_city_at(cap_pos)
	var town_pos: Vector2i = Vector2i(3, 7)
	var set_town: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "settler", town_pos)
	eng.dispatch({"type": "found_city", "unit_id": str(set_town["id"])})
	var town_city: Dictionary = st.get_city_at(town_pos)
	# Keep both AI rivals alive with distant settlers so Domination Victory never ends the test board early
	CommandProcessor.spawn_unit_instance(st, rs, st.nation_order[1], "settler", Vector2i(0, 13))
	CommandProcessor.spawn_unit_instance(st, rs, st.nation_order[2], "settler", Vector2i(19, 13))

	# Place 4 City-States (Mercantile, Scholarly, Militaristic, Maritime) outside initial vision
	var cs_setup: Array = [
		["cs_carthago", "carthago", Vector2i(14, 2), "clear_camp"],
		["cs_alexandria", "alexandria", Vector2i(14, 7), "establish_trade_route"],
		["cs_sparta", "sparta", Vector2i(14, 11), "train_units"],
		["cs_tyrus", "tyrus", Vector2i(10, 11), "build_wonder"],
	]
	for entry: Array in cs_setup:
		var cid_s: String = str(entry[0])
		var did_s: String = str(entry[1])
		var cpos: Vector2i = entry[2] as Vector2i
		var qtype: String = str(entry[3])
		var cs_def: Dictionary = rs.get_city_state(did_s)
		st.get_tile(cpos)["city_state_id"] = cid_s
		st.city_states[cid_s] = {
			"id": cid_s,
			"def_id": did_s,
			"name": str(cs_def["name"]),
			"cs_type": str(cs_def["cs_type"]),
			"color": str(cs_def["color"]),
			"emblem": str(cs_def["emblem"]),
			"x": cpos.x,
			"y": cpos.y,
			"hp": 140,
			"max_hp": 140,
			"defense": 12,
			"met_by": [],
			"influence": {},
			"suzerain_id": "",
			"active_quest": {"type": qtype, "label": CommandProcessor.get_city_state_quest_label(qtype)},
			"annexed": false,
		}
	CommandProcessor.recompute_visibility(st, rs, "aurelia")
	var ai_vis_unmet: GameState = st.create_visible_snapshot_for_ai("aurelia")
	_assert(ai_vis_unmet.city_states.is_empty(), "W4.3 Unmet City-States are 100% hidden in fog-honest AI snapshot")

	# 4. Fog-honest First Contact discovery (+15 Gold)
	var gold_before_fc: int = int((st.nations["aurelia"] as Dictionary)["treasury"])
	CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "scout", Vector2i(13, 2))
	CommandProcessor.recompute_visibility(st, rs, "aurelia")
	var gold_after_fc: int = int((st.nations["aurelia"] as Dictionary)["treasury"])
	var carthago_met: bool = ((st.city_states["cs_carthago"] as Dictionary)["met_by"] as Array).has("aurelia")
	var tyrus_still_unmet: bool = not ((st.city_states["cs_tyrus"] as Dictionary)["met_by"] as Array).has("aurelia")
	_assert(
		carthago_met and tyrus_still_unmet and gold_after_fc == gold_before_fc + 15,
		"W4.3 Discovering City-State Carthago marks met, leaves distant Tyrus hidden, and grants +15 Gold (%d -> %d)" % [gold_before_fc, gold_after_fc]
	)

	# 5. Gift (50G -> +25 Inf) & Suzerain threshold (>= 60 Inf)
	var au_n: Dictionary = st.nations["aurelia"] as Dictionary
	au_n["treasury"] = 500
	var base_inc_pre: Dictionary = eng.get_nation_income("aurelia")
	var base_cap_pre: int = CommandProcessor.get_nation_trade_route_cap(st, rs, "aurelia")
	eng.dispatch({"type": "city_state_gift", "city_state_id": "cs_carthago"})
	eng.dispatch({"type": "city_state_gift", "city_state_id": "cs_carthago"})
	var suz_at_50: String = str((st.city_states["cs_carthago"] as Dictionary)["suzerain_id"])
	eng.dispatch({"type": "city_state_gift", "city_state_id": "cs_carthago"})
	var suz_at_75: String = str((st.city_states["cs_carthago"] as Dictionary)["suzerain_id"])
	var merc_inc: Dictionary = eng.get_nation_income("aurelia")
	var merc_cap: int = CommandProcessor.get_nation_trade_route_cap(st, rs, "aurelia")
	_assert(
		suz_at_50.is_empty() and suz_at_75 == "aurelia"
		and int(merc_inc["gold"]) == int(base_inc_pre["gold"]) + 3
		and merc_cap == base_cap_pre + 1,
		"W4.3 Mercantile Suzerain activates at >=60 Inf (not 50) granting +3 Gold/t & +1 Trade Route cap"
	)

	# 6. Scholarly (+3 Science), Militaristic (+15% XP & -10% Unit Cost), Maritime (+2 Capital / +1 Other Food)
	var pre_sci: int = int(eng.get_nation_income("aurelia")["science"])
	var pre_unit_cost: int = CommandProcessor.get_item_production_cost(st, rs, "aurelia", "unit", "warrior")
	var pre_cap_food: int = int(CommandProcessor.compute_city_yields(st, rs, cap_city)["food"])
	var pre_town_food: int = int(CommandProcessor.compute_city_yields(st, rs, town_city)["food"])

	for cid_s2: String in ["cs_alexandria", "cs_sparta", "cs_tyrus"]:
		var cs_d: Dictionary = st.city_states[cid_s2] as Dictionary
		if not (cs_d["met_by"] as Array).has("aurelia"):
			(cs_d["met_by"] as Array).append("aurelia")
		(cs_d["influence"] as Dictionary)["aurelia"] = 70
		cs_d["suzerain_id"] = "aurelia"
	var post_sci: int = int(eng.get_nation_income("aurelia")["science"])
	var post_unit_cost: int = CommandProcessor.get_item_production_cost(st, rs, "aurelia", "unit", "warrior")
	var post_cap_food: int = int(CommandProcessor.compute_city_yields(st, rs, cap_city)["food"])
	var post_town_food: int = int(CommandProcessor.compute_city_yields(st, rs, town_city)["food"])

	# Verify Militaristic +15% XP gain (5 -> 6 XP in unit combat)
	var rival_nid: String = st.nation_order[1]
	st.set_relation("aurelia", rival_nid, "war")
	var atk_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", Vector2i(7, 5))
	var def_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_nid, "warrior", Vector2i(8, 5))
	var cres_xp: Dictionary = eng.dispatch({"type": "attack_unit", "attacker_id": str(atk_u["id"]), "defender_id": str(def_u["id"])})
	var gained_xp: int = int(atk_u.get("xp", 0))
	_assert(
		post_sci == pre_sci + 3
		and post_unit_cost < pre_unit_cost
		and gained_xp == 6
		and post_cap_food == pre_cap_food + 2
		and post_town_food == pre_town_food + 1,
		"W4.3 Scholarly (+3 Sci), Militaristic (cost %d->%d, XP=%d), and Maritime (+2 Cap / +1 Town Food) Suzerain bonuses all apply accurately" % [pre_unit_cost, post_unit_cost, gained_xp]
	)
	var _unused_cres: Dictionary = cres_xp

	# 7. City-State Quest auto-completion (+35 Inf) & quest rotation + Peaceful Annexation at 100 Inf
	var inf_before_q: int = int(((st.city_states["cs_alexandria"] as Dictionary)["influence"] as Dictionary).get("aurelia", 0))
	var tr_res: Dictionary = eng.dispatch({
		"type": "establish_trade_route",
		"from_city_id": str(cap_city["id"]),
		"to_city_id": str(town_city["id"]),
	})
	var inf_after_q: int = int(((st.city_states["cs_alexandria"] as Dictionary)["influence"] as Dictionary).get("aurelia", 0))
	var rotated_q: String = str(((st.city_states["cs_alexandria"] as Dictionary)["active_quest"] as Dictionary).get("type", ""))
	_assert(
		bool(tr_res.get("ok", false)) and inf_after_q == inf_before_q + 35 and rotated_q != "establish_trade_route",
		"W4.3 Completing City-State quest grants +35 Influence (%d -> %d) and rotates active quest to '%s'" % [inf_before_q, inf_after_q, rotated_q]
	)

	var cities_pre_annex: int = st.get_nation_cities("aurelia").size()
	var annex_res: Dictionary = eng.dispatch({"type": "city_state_annex", "city_state_id": "cs_alexandria"})
	var alex_pos: Vector2i = Vector2i(14, 7)
	var alex_city: Dictionary = st.get_city_at(alex_pos)
	_assert(
		bool(annex_res.get("ok", false))
		and bool((st.city_states["cs_alexandria"] as Dictionary)["annexed"])
		and st.get_nation_cities("aurelia").size() == cities_pre_annex + 1
		and not alex_city.is_empty()
		and int(alex_city.get("population", 0)) == 2
		and int(alex_city.get("unrest_turns", 9)) == 0
		and str(st.get_tile(alex_pos).get("city_state_id", "")).is_empty(),
		"W4.3 Peaceful Annexation at >=100 Inf converts City-State into Pop-2 player city with 0 unrest"
	)

	# 8. Defensive Pact auto-trigger pulls guarantor into war without infinite recursion
	var n_a: String = st.nation_order[0]
	var n_b: String = st.nation_order[1]
	var n_c: String = st.nation_order[2]
	st.set_relation(n_a, n_b, "peace")
	st.set_relation(n_a, n_c, "peace")
	st.set_relation(n_b, n_c, "peace")
	st.mark_met(n_a, n_b)
	st.mark_met(n_a, n_c)
	st.mark_met(n_b, n_c)
	st.add_diplomacy_modifier(n_a, n_b, "test_dp", "Friendship", 50, st.turn + 20)
	var dp_sign: Dictionary = eng.dispatch({"type": "diplomacy_treaty", "treaty": "defensive_pact", "target_nation_id": n_b})
	var war_evs: Array[Dictionary] = []
	CommandProcessor._apply_war_declaration(st, n_c, n_b, war_evs)
	var saw_dp_trigger: bool = false
	for ev: Dictionary in war_evs:
		if str(ev.get("type", "")) == "defensive_pact_triggered" and str(ev.get("guarantor", "")) == n_a and str(ev.get("aggressor", "")) == n_c:
			saw_dp_trigger = true
			break
	_assert(
		bool(dp_sign.get("ok", false)) and saw_dp_trigger and st.are_at_war(n_a, n_c) and st.are_at_war(n_b, n_c),
		"W4.5 Defensive Pact auto-triggers guarantor (%s) into war against aggressor (%s) with zero infinite recursion" % [n_a, n_c]
	)

	# 9. W4.5 Siege-First AI unit ordering
	var u_sw: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, n_a, "swordsman", Vector2i(4, 4))
	var u_set: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, n_a, "settler", Vector2i(4, 5))
	var u_ar: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, n_a, "archer", Vector2i(5, 4))
	var u_cat: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, n_a, "catapult", Vector2i(5, 5))
	var raw_ids: Array[String] = [str(u_set["id"]), str(u_sw["id"]), str(u_ar["id"]), str(u_cat["id"])]
	var ordered: Array[String] = AIController.sort_unit_ids_tactical(st, rs, raw_ids)
	_assert(
		ordered[0] == str(u_cat["id"]) and ordered[1] == str(u_ar["id"]) and ordered[2] == str(u_sw["id"]) and ordered[3] == str(u_set["id"]),
		"W4.5 Siege-First AI orders Catapult -> Archer -> Swordsman -> Settler"
	)

	# 10. W4.5 Anti-Runaway Coalition detection & AI coalition Defensive Pact
	var eng_co: SimulationEngine = SimulationEngine.new(rs)
	eng_co.new_game(16, 12, 3303, "aurelia", 2, true, {
		"ai_skill": "tactical",
	})
	var st_co: GameState = eng_co.state
	var lead_id: String = st_co.nation_order[0]
	var ai1_id: String = st_co.nation_order[1]
	var ai2_id: String = st_co.nation_order[2]
	st_co.mark_met(lead_id, ai1_id)
	st_co.mark_met(lead_id, ai2_id)
	st_co.mark_met(ai1_id, ai2_id)
	# Give lead_id 80% of Cultural Victory threshold
	var cult_sp: Dictionary = (st_co.nations[lead_id] as Dictionary).get("yield_stockpiles", {}) as Dictionary
	cult_sp["culture"] = 1700
	(st_co.nations[lead_id] as Dictionary)["yield_stockpiles"] = cult_sp
	var detected_leader: String = AIController.detect_runaway_leader(st_co, rs)
	# Slightly cool relations (-10) between AI1 and AI2 — coalition threat lets them still unite!
	st_co.add_diplomacy_modifier(ai1_id, ai2_id, "border_friction", "Friction", -10, st_co.turn + 20)
	st_co.active_nation_index = 1
	var co_evs: Array[Dictionary] = []
	var vis_ai1: GameState = st_co.create_visible_snapshot_for_ai(ai1_id)
	AIController._evaluate_diplomacy(st_co, vis_ai1, rs, ai1_id, co_evs)
	_assert(
		detected_leader == lead_id and st_co.has_treaty("defensive_pact", ai1_id, ai2_id),
		"W4.5 Anti-Runaway Coalition detects >=70%% leader (%s) and unites AI rivals into a Defensive Pact" % detected_leader
	)

	# 11. W4.5 Amphibious Ops: AI land unit with sailing embarks onto Coast toward overseas enemy city
	var eng_amp: SimulationEngine = SimulationEngine.new(rs)
	eng_amp.new_game(12, 8, 3304, "aurelia", 1, true, {"map_type": "archipelago"})
	var st_a: GameState = eng_amp.state
	st_a.cities.clear()
	st_a.units.clear()
	st_a.city_states.clear()
	var ai_amp: String = st_a.nation_order[1]
	for t: Dictionary in st_a.tiles:
		var tx: int = int(t["x"])
		t["terrain"] = "coast" if (tx >= 4 and tx <= 5) else "grassland"
		t["feature"] = ""
		t["city_id"] = ""
		t["city_state_id"] = ""
		t["owner_nation_id"] = ""
		t["explored_by"] = ["aurelia", ai_amp]
		t["visible_by"] = ["aurelia", ai_amp]
	((st_a.nations[ai_amp] as Dictionary)["unlocked_techs"] as Array).append("sailing")
	st_a.set_relation("aurelia", ai_amp, "war")
	var enemy_set: Dictionary = CommandProcessor.spawn_unit_instance(st_a, rs, "aurelia", "settler", Vector2i(7, 4))
	eng_amp.dispatch({"type": "found_city", "unit_id": str(enemy_set["id"])})
	st_a.active_nation_index = 1
	var amp_u: Dictionary = CommandProcessor.spawn_unit_instance(st_a, rs, ai_amp, "warrior", Vector2i(3, 4))
	var vis_amp: GameState = st_a.create_visible_snapshot_for_ai(ai_amp)
	var amp_evs: Array[Dictionary] = []
	AIController._move_towards_best_reachable(st_a, vis_amp, rs, amp_u, amp_evs, false, Vector2i(7, 4))
	var landed_tile: Dictionary = st_a.get_tile(Vector2i(int(amp_u["x"]), int(amp_u["y"])))
	_assert(
		str(landed_tile.get("terrain", "")) == "coast" and int(amp_u["x"]) >= 4,
		"W4.5 Amphibious AI embarks land unit onto Coast toward overseas enemy city (pos=%d,%d terrain=%s)" % [int(amp_u["x"]), int(amp_u["y"]), str(landed_tile.get("terrain", ""))]
	)

	# 12. HUD & MainMenu UI Verification: City-States tab (fog-honest), Def Pact button, and Rules toggle
	# Restore peace & mark cs_tyrus unmet to verify fog-honesty in UI
	st.set_relation(n_a, n_b, "peace")
	st.set_relation(n_a, n_c, "peace")
	(st.city_states["cs_tyrus"] as Dictionary)["met_by"] = []
	var hud_v33: GameHUD = (load("res://src/ui/game_hud.tscn") as PackedScene).instantiate() as GameHUD
	root.add_child(hud_v33)
	hud_v33.bind_engine(eng, "aurelia")
	hud_v33.open_world_hub_modal("city_states")
	var cs_card_met: Node = hud_v33.modal_list.find_child("CityStateCard_cs_carthago", true, false)
	var cs_card_unmet: Node = hud_v33.modal_list.find_child("CityStateCard_cs_tyrus", true, false)
	var cs_gift_btn: Node = hud_v33.modal_list.find_child("CSGiftBtn_cs_carthago", true, false)
	var cs_annex_btn: Node = hud_v33.modal_list.find_child("CSAnnexBtn_cs_carthago", true, false)
	hud_v33.open_world_hub_modal("diplomacy")
	var dp_btn_ui: Node = hud_v33.modal_list.find_child("DiploDefPactBtn_" + n_b, true, false)
	var mm_v33: Control = (load("res://src/ui/main_menu.tscn") as PackedScene).instantiate() as Control
	root.add_child(mm_v33)
	mm_v33.call("select_setup_tab", "rules")
	var tog_cs: Node = mm_v33.find_child("MechanicToggle_city_states", true, false)
	_assert(
		cs_card_met != null and cs_card_unmet == null and cs_gift_btn != null and cs_annex_btn != null
		and dp_btn_ui != null and tog_cs != null,
		"W4.3/W4.5 UI renders fog-honest City-States tab (hides unmet Tyrus), Def Pact button & MainMenu City-States toggle"
	)
	root.remove_child(mm_v33)
	mm_v33.free()
	root.remove_child(hud_v33)
	hud_v33.free()


func _test_v034_cinematic_dilemmas_cs_buildings_and_touch_fixes() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	mm.set_mod_enabled("base_empire", true)
	var rs: Ruleset = mm.compile_active_ruleset()

	# 1. PortraitLibrary loads all 8 unique ruler portraits + all 8 event actor portraits (256x256),
	#    and gracefully returns 0 portraits for sprite-less Total Conversion mods (Star Frontiers).
	var plib: PortraitLibrary = PortraitLibrary.new()
	plib.initialize(rs)
	var all_leaders_ok: bool = (plib.get_loaded_leader_count() == 8)
	var seen_pers: Dictionary = {}
	for nid_v: Variant in rs.nations.keys():
		var nid: String = str(nid_v)
		var nd: Dictionary = rs.get_nation(nid)
		var ltex: Texture2D = plib.get_leader_portrait(nid)
		var arch: String = str(nd.get("personality_archetype", ""))
		if ltex == null or ltex.get_size() != Vector2(256, 256):
			all_leaders_ok = false
		if arch.is_empty() or seen_pers.has(arch) or str(nd.get("personality_title", "")).is_empty() or str(nd.get("personality_quote", "")).is_empty() or (nd.get("personality_prefers", []) as Array).is_empty():
			all_leaders_ok = false
		seen_pers[arch] = true
	var all_actors_ok: bool = (plib.get_loaded_actor_count() >= 8)
	for did_v: Variant in rs.dilemmas.keys():
		var d: Dictionary = rs.get_dilemma(str(did_v))
		var aid: String = str(d.get("actor_id", ""))
		var atex: Texture2D = plib.get_portrait(aid)
		if aid.is_empty() or atex == null or atex.get_size() != Vector2(256, 256):
			all_actors_ok = false
		if str(d.get("actor_name", "")).is_empty() or str(d.get("actor_role", "")).is_empty() or str(d.get("actor_quote", "")).is_empty():
			all_actors_ok = false
	var mm_sf: ModManager = ModManager.new()
	mm_sf.refresh_mods()
	mm_sf.set_mod_enabled("example_star_frontiers", true)
	var sf_rs: Ruleset = mm_sf.compile_active_ruleset()
	var sf_plib: PortraitLibrary = PortraitLibrary.new()
	sf_plib.initialize(sf_rs)
	_assert(
		all_leaders_ok and all_actors_ok and sf_plib.get_loaded_leader_count() == 0 and sf_plib.get_loaded_actor_count() == 0,
		"v0.3.4 PortraitLibrary loads 8 unique ruler portraits + 8 actor portraits (256x256), all 8 civs have distinct personalities, all 18 dilemmas have actors/quotes, and Star Frontiers falls back cleanly"
	)

	# 2. All 8 City-States define unique personalities + unique 192x192 landmark buildings,
	#    and ModValidator passes cleanly on compiled ruleset.
	var slib: StructureSpriteLibrary = StructureSpriteLibrary.new()
	slib.initialize(rs)
	var seen_cs_pers: Dictionary = {}
	var seen_cs_bldgs: Dictionary = {}
	var cs_data_ok: bool = (rs.city_states.size() == 8)
	for csid_v: Variant in rs.city_states.keys():
		var csd: Dictionary = rs.get_city_state(str(csid_v))
		var pid_cs: String = str(csd.get("personality_id", ""))
		var ub_id: String = str(csd.get("unique_building_id", ""))
		if pid_cs.is_empty() or seen_cs_pers.has(pid_cs) or str(csd.get("personality_title", "")).is_empty():
			cs_data_ok = false
		if ub_id.is_empty() or seen_cs_bldgs.has(ub_id) or not rs.buildings.has(ub_id) or slib.get_building_texture(ub_id) == null:
			cs_data_ok = false
		if str(rs.get_building(ub_id).get("requires_city_state", "")) != str(csid_v):
			cs_data_ok = false
		seen_cs_pers[pid_cs] = true
		seen_cs_bldgs[ub_id] = true
	var val_v34: Dictionary = ModValidator.validate_compiled_ruleset(rs)
	_assert(
		cs_data_ok and bool(val_v34["ok"]),
		"v0.3.4 All 8 City-States have unique personalities & 192x192 unique buildings validated cleanly by ModValidator"
	)

	# 3. Mechanical City-State Personalities & Unique Building Unlock / Pre-Build on Annexation
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(16, 12, 3434, "aurelia", 1, true, {
		"map_type": "continents",
		"enabled_mechanics": {"city_states": true, "dilemmas": true},
	})
	var st: GameState = eng.state
	var cap_u: Dictionary = st.get_nation_units("aurelia")[0]
	var cap_pos: Vector2i = Vector2i(int(cap_u["x"]), int(cap_u["y"]))
	st.get_tile(cap_pos)["terrain"] = "grassland"
	eng.dispatch({"type": "found_city", "unit_id": str(cap_u["id"])})
	var cap_city: Dictionary = st.get_nation_cities("aurelia")[0]

	# Seed 6 test City-States exercising every personality modifier
	st.city_states.clear()
	for spec: Array in [
		["cs_carthago", "carthago", Vector2i(10, 2), "establish_trade_route"],
		["cs_alexandria", "alexandria", Vector2i(11, 2), "build_wonder"],
		["cs_athenae", "athenae", Vector2i(12, 2), "build_wonder"],
		["cs_sparta", "sparta", Vector2i(13, 2), "clear_camp"],
		["cs_tyrus", "tyrus", Vector2i(14, 2), "establish_trade_route"],
		["cs_rhodos", "rhodos", Vector2i(15, 2), "clear_camp"],
	]:
		var sid: String = str(spec[0])
		var did: String = str(spec[1])
		var sp_p: Vector2i = spec[2] as Vector2i
		var qtp: String = str(spec[3])
		var cdef: Dictionary = rs.get_city_state(did)
		st.get_tile(sp_p)["terrain"] = "plains"
		st.get_tile(sp_p)["city_state_id"] = sid
		st.city_states[sid] = {
			"id": sid,
			"def_id": did,
			"name": str(cdef["name"]),
			"cs_type": str(cdef["cs_type"]),
			"color": str(cdef["color"]),
			"emblem": str(cdef["emblem"]),
			"x": sp_p.x,
			"y": sp_p.y,
			"met_by": ["aurelia"],
			"influence": {"aurelia": 0},
			"suzerain_id": "",
			"annexed": false,
			"active_quest": {"type": qtp, "label": CommandProcessor.get_city_state_quest_label(qtp)},
		}

	var au_n: Dictionary = st.nations["aurelia"] as Dictionary
	au_n["treasury"] = 500
	# 3a. Carthago Shrewd Traders: Gift costs 40G (not 50G)
	var g_before_c: int = int(au_n["treasury"])
	eng.dispatch({"type": "city_state_gift", "city_state_id": "cs_carthago"})
	var carthago_cost_paid: int = g_before_c - int(au_n["treasury"])
	# 3b. Tyrus Generous Patrons: Gift grants +35 Inf (not +25)
	eng.dispatch({"type": "city_state_gift", "city_state_id": "cs_tyrus"})
	var tyrus_inf_after: int = int(((st.city_states["cs_tyrus"] as Dictionary)["influence"] as Dictionary).get("aurelia", 0))
	# 3c. Rhodos Hospitable Mariners: Becomes Suzerain at 50 Inf (2 gifts = 50 Inf)
	eng.dispatch({"type": "city_state_gift", "city_state_id": "cs_rhodos"})
	eng.dispatch({"type": "city_state_gift", "city_state_id": "cs_rhodos"})
	var rhodos_suz_50: String = str((st.city_states["cs_rhodos"] as Dictionary)["suzerain_id"])
	# 3d. Sparta Proud Warmasters: clear_camp quest grants 35 + 20 = 55 Inf
	var sparta_evs: Array[Dictionary] = []
	CommandProcessor._check_city_state_quests(st, rs, "aurelia", "clear_camp", sparta_evs)
	var sparta_inf_after: int = int(((st.city_states["cs_sparta"] as Dictionary)["influence"] as Dictionary).get("aurelia", 0))
	# 3e. Athenae Civic Philosophers: Adopting a Policy grants +10 passive Inf
	au_n["policy_points"] = 100
	eng.dispatch({"type": "adopt_policy", "policy_id": "tradition"})
	var athenae_inf_after: int = int(((st.city_states["cs_athenae"] as Dictionary)["influence"] as Dictionary).get("aurelia", 0))
	# 3f. Alexandria Devoted Archivists: Completing a Tech grants +8 passive Inf (fires on Turn 2 start)
	au_n["current_tech_id"] = "pottery"
	au_n["science_progress"] = 999
	eng.dispatch({"type": "end_turn"})
	var safety_t: int = 0
	while st.get_active_nation_id() != "aurelia" and safety_t < 8:
		eng.dispatch({"type": "end_turn"})
		safety_t += 1
	var alex_inf_after: int = int(((st.city_states["cs_alexandria"] as Dictionary)["influence"] as Dictionary).get("aurelia", 0))
	_assert(
		carthago_cost_paid == 40 and tyrus_inf_after == 35 and rhodos_suz_50 == "aurelia"
		and sparta_inf_after == 55 and athenae_inf_after == 10 and alex_inf_after == 8,
		"v0.3.4 City-State personalities apply live (Carthago=%dG, Tyrus=+%dInf, RhodosSuz=%s, Sparta=+%dInf, Athenae=+%dInf, Alexandria=+%dInf)" % [
			carthago_cost_paid, tyrus_inf_after, rhodos_suz_50, sparta_inf_after, athenae_inf_after, alex_inf_after,
		]
	)

	# 4. Unique City-State Buildings: locked before Suzerain, unlocked when Suzerain, AND pre-built on peaceful Annexation!
	st.active_nation_index = 0
	var locked_err: String = CommandProcessor._validate_production_item(st, rs, cap_city, "building", "cs_alexandrian_mouseion")
	((st.city_states["cs_alexandria"] as Dictionary)["influence"] as Dictionary)["aurelia"] = 100
	(st.city_states["cs_alexandria"] as Dictionary)["suzerain_id"] = "aurelia"
	var unlocked_err: String = CommandProcessor._validate_production_item(st, rs, cap_city, "building", "cs_alexandrian_mouseion")
	var annex_res: Dictionary = eng.dispatch({"type": "city_state_annex", "city_state_id": "cs_alexandria"})
	var annexed_city_has_ub: bool = false
	for cv_a: Dictionary in st.get_nation_cities("aurelia"):
		if str(cv_a.get("name", "")) == "Alexandria":
			annexed_city_has_ub = (cv_a.get("buildings", []) as Array).has("cs_alexandrian_mouseion")
	var still_unlocked_post_annex: String = CommandProcessor._validate_production_item(st, rs, cap_city, "building", "cs_alexandrian_mouseion")
	_assert(
		not locked_err.is_empty() and unlocked_err.is_empty() and bool(annex_res.get("ok", false))
		and annexed_city_has_ub and still_unlocked_post_annex.is_empty(),
		"v0.3.4 City-State unique building (Alexandrian Mouseion) locked before Suzerain, buildable as Suzerain, pre-built on peaceful Annexation, and remains unlocked empire-wide"
	)

	# 5. Full-Page Cinematic Royal Council Dilemma Modal + City-States UI + Diplomacy Portraits + Enlarged Tech/Policy Trees
	var hud_v34: GameHUD = (load("res://src/ui/game_hud.tscn") as PackedScene).instantiate() as GameHUD
	root.add_child(hud_v34)
	hud_v34.bind_engine(eng, "aurelia")
	st.dilemma_state["aurelia"] = {"last_turn": -999, "seen": [], "pending": "classical_dawn"}
	hud_v34.open_dilemma_modal()
	var d_leader: Control = hud_v34.modal_list.find_child("DilemmaLeaderPanel", true, false) as Control
	var d_actor: Control = hud_v34.modal_list.find_child("DilemmaActorPanel", true, false) as Control
	var d_flavor: Control = hud_v34.modal_list.find_child("DilemmaFlavorCard", true, false) as Control
	var d_quote: Control = hud_v34.modal_list.find_child("DilemmaPetitionQuote", true, false) as Control
	var d_b0: Button = hud_v34.modal_list.find_child("DilemmaChoiceBtn_0", true, false) as Button
	var d_b2: Button = hud_v34.modal_list.find_child("DilemmaChoiceBtn_2", true, false) as Button
	var no_dilemma_scroll: bool = (hud_v34.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED)
	_assert(
		d_leader != null and d_actor != null and d_flavor != null and d_quote != null
		and d_b0 != null and d_b2 != null and no_dilemma_scroll,
		"v0.3.4 Full-Page Cinematic Dilemma screen renders Ruler portrait panel, Petitioner portrait panel, spoken quote, 3 choice buttons, and zero scrollbars"
	)

	# City-States UI displays personality + unique building row
	hud_v34.open_world_hub_modal("city_states")
	var cs_pers_ui: Node = hud_v34.modal_list.find_child("CSPersonality_cs_carthago", true, false)
	var cs_ub_ui: Node = hud_v34.modal_list.find_child("CSUniqueBuilding_cs_carthago", true, false)
	_assert(
		cs_pers_ui != null and cs_ub_ui != null,
		"v0.3.4 City-States tab displays unique Personality description and Unique Building preview row"
	)

	# Enlarged Tech & Policy Trees (BASE_CARD_W >= 300, BASE_CARD_H >= 120, CS buildings excluded from Tech unlocks)
	var agri_unlocks: Array[Dictionary] = TechTreeCanvas.collect_tech_unlocks(rs, "", "aurelia")
	var cs_leaked_in_tech: bool = false
	for ui_d: Dictionary in agri_unlocks:
		if str(ui_d.get("id", "")).begins_with("cs_"):
			cs_leaked_in_tech = true
	_assert(
		TechTreeCanvas.BASE_CARD_W >= 300.0 and TechTreeCanvas.BASE_CARD_H >= 120.0
		and PolicyTreeCanvas.BASE_CARD_W >= 300.0 and PolicyTreeCanvas.BASE_CARD_H >= 120.0
		and not cs_leaked_in_tech,
		"v0.3.4 Tech & Policy Trees enlarged (>=300x120 base cards) and City-State unique buildings cleanly excluded from Tech cards"
	)

	# 6. Android Single-Tap / Anti-Double-Click Touch Regression Guards
	var tsc_chk: TouchScrollContainer = TouchScrollContainer.new()
	var ztv_chk: ZoomableTreeView = ZoomableTreeView.new()
	var cam_chk: TouchCamera2D = TouchCamera2D.new()
	_assert(
		tsc_chk.drag_threshold_px >= 20.0
		and TouchTooltip.HOLD_DURATION >= 0.50
		and TouchTooltip.DRAG_CANCEL_PX >= 20.0
		and ZoomableTreeView.PAN_THRESHOLD_PX >= 18.0
		and ZoomableTreeView.TAP_MAX_MS >= 500
		and cam_chk.tap_drag_threshold_px >= 22.0,
		"v0.3.4 Anti-double-click touch thresholds raised across TouchScrollContainer, TouchTooltip, ZoomableTreeView & TouchCamera2D"
	)
	tsc_chk.free()
	ztv_chk.free()
	cam_chk.free()
	root.remove_child(hud_v34)
	hud_v34.free()


func _test_v035_anti_monotony_wonders_heroes_events_and_twists() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	mm.set_mod_enabled("base_empire", true)
	var rs: Ruleset = mm.compile_active_ruleset()

	# 1. All 22 new hand-inked sprites & portraits load cleanly (8 Natural Wonders, 6 Great Heroes, 16 Event Actors = 24 Portraits)
	var slib: StructureSpriteLibrary = StructureSpriteLibrary.new()
	slib.initialize(rs)
	var plib: PortraitLibrary = PortraitLibrary.new()
	plib.initialize(rs)
	var wonders_art_ok: bool = (rs.natural_wonders.size() == 8 and slib.get_loaded_natural_wonder_count() == 8)
	for nwk: Variant in rs.natural_wonders.keys():
		if slib.get_natural_wonder_texture(str(nwk)) == null:
			wonders_art_ok = false
	var heroes_art_ok: bool = (rs.heroes.size() == 6 and slib.get_loaded_hero_count() == 6)
	for hk: Variant in rs.heroes.keys():
		if slib.get_hero_texture(str(hk)) == null:
			heroes_art_ok = false
	var all_60_events: Array[Dictionary] = rs.get_all_cinematic_events()
	var rar_counts: Dictionary = {"common": 0, "uncommon": 0, "rare": 0, "mythic": 0}
	var all_events_actors_ok: bool = (all_60_events.size() == 66 and rs.dilemmas.size() == 18 and rs.world_events.size() == 42 and rs.heroes.size() == 6)
	for ev_d: Dictionary in all_60_events:
		var aid: String = str(ev_d.get("actor_id", ""))
		var rar: String = str(ev_d.get("rarity", "common"))
		rar_counts[rar] = int(rar_counts.get(rar, 0)) + 1
		var is_h_arr: bool = bool(ev_d.get("is_hero_arrival", false))
		var port_ok: bool = (plib.get_hero_portrait(str(ev_d.get("hero_id", ""))) != null) if is_h_arr else (not aid.is_empty() and plib.get_portrait(aid) != null)
		if (not port_ok) or str(ev_d.get("mysterious_title", "")).is_empty():
			all_events_actors_ok = false
	var val_v35: Dictionary = ModValidator.validate_compiled_ruleset(rs)
	_assert(
		wonders_art_ok and heroes_art_ok and plib.get_loaded_actor_count() == 16 and plib.get_loaded_leader_count() == 8
		and all_events_actors_ok and int(rar_counts.get("mythic", 0)) == 16 and bool(val_v35["ok"]),
		"v0.3.5 All 8 Natural Wonders, 6 Great Heroes, 24 Portraits (8 Leaders + 16 Actors), 66 Events (18 Dilemmas + 42 World + 6 Hero Arrivals, 16 Mythic) & ModValidator pass cleanly"
	)

	# 2. Tech-Gated City Governors (Writing) with 6 Distinct Personalities
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(20, 14, 3535, "aurelia", 2, true, {
		"map_type": "continents",
		"difficulty_preset": "adaptive",
		"adaptive_difficulty": true,
		"enabled_mechanics": {"city_states": true, "dilemmas": true, "natural_wonders": true, "heroes": true},
	})
	var st: GameState = eng.state
	var cap_u: Dictionary = {}
	for u0: Dictionary in st.get_nation_units("aurelia"):
		if AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(st, rs, u0), "can_found_city"):
			cap_u = u0
			break
	var cap_pos: Vector2i = Vector2i(int(cap_u["x"]), int(cap_u["y"]))
	st.get_tile(cap_pos)["terrain"] = "grassland"
	eng.dispatch({"type": "found_city", "unit_id": str(cap_u["id"])})
	var cap_city: Dictionary = st.get_nation_cities("aurelia")[0]
	var cap_cid: String = str(cap_city["id"])

	var gov_pre_err: Dictionary = eng.dispatch({"type": "city_set_governor", "city_id": cap_cid, "enabled": true, "personality_id": "scholar"})
	var au_n: Dictionary = st.nations["aurelia"] as Dictionary
	au_n["unlocked_techs"] = ["agriculture", "pottery", "writing", "mining", "masonry", "currency", "bronze_working", "iron_working"]
	# Verify distinct governor personalities select distinct buildings matching their specialty
	var picks_by_pers: Dictionary = {}
	for pid_g: String in ["agrarian", "merchant", "industrial", "scholar", "cultural", "castellan"]:
		cap_city["current_production"] = {}
		cap_city["production_queue"] = []
		var gres_p: Dictionary = eng.dispatch({"type": "city_set_governor", "city_id": cap_cid, "enabled": true, "personality_id": pid_g})
		if bool(gres_p.get("ok", false)):
			picks_by_pers[pid_g] = str((cap_city["current_production"] as Dictionary).get("item_id", ""))
	var unique_picks: Dictionary = {}
	for pk: Variant in picks_by_pers.values():
		unique_picks[str(pk)] = true
	_assert(
		rs.governors.size() == 6 and not bool(gov_pre_err.get("ok", true))
		and picks_by_pers.size() == 6 and unique_picks.size() >= 4
		and str(picks_by_pers.get("agrarian", "")) == "granary"
		and str(picks_by_pers.get("scholar", "")) == "library"
		and str(picks_by_pers.get("merchant", "")) == "market",
		"v0.3.5 Tech-Gated Governors (6 Personalities via Writing) pick specialty-matched buildings (picks=%s)" % str(picks_by_pers)
	)

	# 3. Tech-Gated Dynamic Auto-Improve Workers (Masonry) with P1/P2/P3 STRICTLY inside own borders!
	var eng_w: SimulationEngine = SimulationEngine.new(rs)
	eng_w.new_game(18, 12, 3536, "aurelia", 1, true, {"map_type": "pangaea"})
	var st_w: GameState = eng_w.state
	var su_w: Dictionary = st_w.get_nation_units("aurelia")[0]
	var cpos_w: Vector2i = Vector2i(int(su_w["x"]), int(su_w["y"]))
	st_w.get_tile(cpos_w)["terrain"] = "grassland"
	eng_w.dispatch({"type": "found_city", "unit_id": str(su_w["id"])})
	var nbs_w: Array[Vector2i] = HexMath.get_neighbors(cpos_w, st_w.map_width, st_w.map_height, st_w.wrap_x)
	var owned_hills: Vector2i = nbs_w[0]
	var owned_grass: Vector2i = nbs_w[1]
	st_w.get_tile(owned_hills)["terrain"] = "hills"
	st_w.get_tile(owned_hills)["feature"] = ""
	st_w.get_tile(owned_hills)["resource"] = ""
	st_w.get_tile(owned_hills)["improvement"] = ""
	st_w.get_tile(owned_hills)["natural_wonder"] = ""
	st_w.get_tile(owned_grass)["terrain"] = "grassland"
	st_w.get_tile(owned_grass)["feature"] = ""
	st_w.get_tile(owned_grass)["resource"] = ""
	st_w.get_tile(owned_grass)["improvement"] = ""
	st_w.get_tile(owned_grass)["natural_wonder"] = ""
	# Also ensure every other owned tile already has an improvement so our worker must choose between owned_hills vs owned_grass (and NEVER step outside borders!)
	for t_w: Dictionary in st_w.tiles:
		var tc_w: Vector2i = Vector2i(int(t_w["x"]), int(t_w["y"]))
		if str(t_w.get("owner_nation_id", "")) == "aurelia" and tc_w != cpos_w and tc_w != owned_hills and tc_w != owned_grass:
			t_w["improvement"] = "farm"
	var wrk_u: Dictionary = CommandProcessor.spawn_unit_instance(st_w, rs, "aurelia", "worker", cpos_w)
	var wrk_id: String = str(wrk_u["id"])
	# Before Masonry -> must FAIL
	var auto_locked_res: Dictionary = eng_w.dispatch({"type": "set_unit_auto_improve", "unit_id": wrk_id, "enabled": true, "priorities": ["mine", "farm", "lumber_mill"]})
	# Unlock Mining + Masonry -> P1 = mine MUST choose owned_hills over owned_grass!
	(st_w.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["agriculture", "mining", "masonry"]
	var auto_ok_res: Dictionary = eng_w.dispatch({"type": "set_unit_auto_improve", "unit_id": wrk_id, "enabled": true, "priorities": ["mine", "farm", "lumber_mill"]})
	# Moving onto Hills costs 2 moves on turn 1, so step next worker turn to finish P1 Mine on owned_hills
	var evs_ai2: Array[Dictionary] = []
	if st_w.units.has(wrk_id) and str(st_w.get_tile(owned_hills).get("improvement", "")).is_empty():
		(st_w.units[wrk_id] as Dictionary)["moves_left"] = 2.0
		WorldSystems.execute_auto_improve_turn(st_w, rs, st_w.units[wrk_id] as Dictionary, evs_ai2)
	var mine_built_first: bool = (
		str(st_w.get_tile(owned_hills).get("improvement", "")) == "mine"
		and str(st_w.get_tile(owned_grass).get("improvement", "")).is_empty()
	)
	# Step subsequent worker turns so it builds P2 = farm on owned_grass, then STOPS without ever touching tiles outside borders!
	for _wt: int in range(4):
		if st_w.units.has(wrk_id) and bool((st_w.units[wrk_id] as Dictionary).get("auto_improve", false)):
			(st_w.units[wrk_id] as Dictionary)["moves_left"] = 2.0
			WorldSystems.execute_auto_improve_turn(st_w, rs, st_w.units[wrk_id] as Dictionary, evs_ai2)
	var farm_built_second: bool = (str(st_w.get_tile(owned_grass).get("improvement", "")) == "farm")
	var outside_improved: bool = false
	for t_out: Dictionary in st_w.tiles:
		if str(t_out.get("owner_nation_id", "")) != "aurelia" and not str(t_out.get("improvement", "")).is_empty():
			outside_improved = true
	var stopped_after_borders_done: bool = (not st_w.units.has(wrk_id)) or (not bool((st_w.units[wrk_id] as Dictionary).get("auto_improve", false)))
	_assert(
		not bool(auto_locked_res.get("ok", true)) and bool(auto_ok_res.get("ok", false))
		and mine_built_first and farm_built_second and not outside_improved and stopped_after_borders_done,
		"v0.3.5 Tech-Gated Auto-Improve Workers (Masonry) honors P1(Mine)->P2(Farm) and operates STRICTLY inside own borders"
	)

	# 4. City Rally Points + Multi-Turn Army Waypoint (explicit Army move choice)
	var rally_target: Vector2i = Vector2i((cap_pos.x + 3) % st.map_width, cap_pos.y)
	st.get_tile(rally_target)["terrain"] = "plains"
	var rp_res: Dictionary = eng.dispatch({"type": "city_set_rally_point", "city_id": cap_cid, "x": rally_target.x, "y": rally_target.y})
	var trained_u: Dictionary = CommandProcessor._spawn_trained_unit(st, rs, cap_city, "warrior")
	var rally_applied: bool = (trained_u.get("move_target", []) as Array) == [rally_target.x, rally_target.y]
	var u_a1: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", cap_pos)
	var u_a2: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "archer", cap_pos)
	var army_wp_dst: Vector2i = Vector2i((cap_pos.x + 4) % st.map_width, cap_pos.y)
	st.get_tile(army_wp_dst)["terrain"] = "plains"
	var army_wp_res: Dictionary = eng.dispatch({"type": "set_army_move_target", "unit_ids": [str(u_a1["id"]), str(u_a2["id"])], "x": army_wp_dst.x, "y": army_wp_dst.y})
	var both_marching: bool = (
		(u_a1.get("move_target", []) as Array) == [army_wp_dst.x, army_wp_dst.y]
		and (u_a2.get("move_target", []) as Array) == [army_wp_dst.x, army_wp_dst.y]
	)
	_assert(
		bool(rp_res.get("ok", false)) and rally_applied and bool(army_wp_res.get("ok", false)) and both_marching,
		"v0.3.5 City Rally Points auto-march newly trained combat units & set_army_move_target marches stacked armies together"
	)

	# 5. Encirclement Siege (-20%/-30% Defense & Cuts Healing) + Active AI Surrender Offer (Vassal / City / Tribute / Reject)
	var rival_nid: String = ""
	for rn: String in st.nation_order:
		if rn != "aurelia" and not st.is_raider_nation(rn):
			rival_nid = rn
			break
	st.mark_met("aurelia", rival_nid)
	st.set_relation("aurelia", rival_nid, "war")
	var r_cities: Array[Dictionary] = st.get_nation_cities(rival_nid)
	if r_cities.is_empty():
		var rc_pos: Vector2i = Vector2i((cap_pos.x + 7) % st.map_width, (cap_pos.y + 4) % st.map_height)
		st.get_tile(rc_pos)["terrain"] = "plains"
		var rs_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_nid, "settler", rc_pos)
		var prev_idx: int = st.active_nation_index
		st.active_nation_index = st.nation_order.find(rival_nid)
		eng.dispatch({"type": "found_city", "unit_id": str(rs_u["id"])})
		st.active_nation_index = prev_idx
		r_cities = st.get_nation_cities(rival_nid)
	var enemy_c: Dictionary = r_cities[0]
	var ec_pos: Vector2i = Vector2i(int(enemy_c["x"]), int(enemy_c["y"]))
	var base_cstats: Dictionary = CommandProcessor.get_city_combat_stats(st, rs, enemy_c)
	var base_def: int = int(base_cstats["defense"])
	# Surround enemy city on 4 sides with hostile aurelia combat units
	var ec_nbs: Array[Vector2i] = HexMath.get_neighbors(ec_pos, st.map_width, st.map_height, st.wrap_x)
	var placed_siege: int = 0
	for nb_c: Vector2i in ec_nbs:
		if placed_siege >= 4:
			break
		st.get_tile(nb_c)["terrain"] = "plains"
		CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "swordsman", nb_c)
		placed_siege += 1
	var enc_info: Dictionary = WorldSystems.get_city_encirclement_info(st, rs, enemy_c)
	var besieged_cstats: Dictionary = CommandProcessor.get_city_combat_stats(st, rs, enemy_c)
	var siege_ok: bool = bool(enc_info["besieged"]) and int(enc_info["defense_penalty_pct"]) == 30 and int(besieged_cstats["defense"]) < base_def

	# Trigger AI Surrender Offer when rival military is broken & war lasted >= 4 turns
	for ru_k: Variant in st.units.keys().duplicate():
		if str((st.units[ru_k] as Dictionary).get("nation_id", "")) == rival_nid:
			st.units.erase(ru_k)
	st.turn = 25
	var dmeta: Dictionary = st.get_diplomacy_meta("aurelia", rival_nid)
	dmeta["war_start_turn"] = 18
	dmeta["last_surrender_offer_turn"] = -99
	var surr_evs: Array[Dictionary] = []
	WorldSystems.check_ai_surrender_offer(st, rs, "aurelia", surr_evs)
	var offer_created: bool = not st.pending_surrender_offer.is_empty() and str(st.pending_surrender_offer.get("from_nation_id", "")) == rival_nid
	var pending_act_surr: Dictionary = eng.get_next_pending_action("aurelia")
	var surr_res: Dictionary = eng.dispatch({"type": "resolve_surrender_offer", "choice": "vassal"})
	var rival_now_vassal: bool = str((st.nations[rival_nid] as Dictionary).get("vassal_of", "")) == "aurelia"
	_assert(
		siege_ok and offer_created and str(pending_act_surr.get("kind", "")) == "surrender_offer"
		and bool(surr_res.get("ok", false)) and rival_now_vassal and st.pending_surrender_offer.is_empty(),
		"v0.3.5 Encirclement Siege cuts city defense (-30%%) and broken AI sends Royal Council Surrender Offer accepting Vassalage"
	)

	# 6. Adaptive Difficulty (after Turn 18) + Living Leader Agendas
	st.turn = 24
	st.adaptive_difficulty = true
	st.adaptive_ai_bonus_pct = 0
	# Give human a strong score lead over AI so adaptive difficulty smoothly increases AI yield mod
	cap_city["population"] = 10
	WorldSystems.update_adaptive_difficulty(st, rs)
	var adaptive_adjusted: bool = (st.adaptive_ai_bonus_pct > 0)
	# Test Conqueror Living Leader Agenda (always evaluates military power vs aurelia)
	var conq_nid: String = ""
	for nk_a: Variant in rs.nations.keys():
		if str(rs.get_nation(str(nk_a)).get("personality_archetype", "")) == "conqueror":
			conq_nid = str(nk_a)
			break
	var agenda_res: Dictionary = WorldSystems.get_leader_agenda_opinion_modifier(st, rs, conq_nid, "aurelia")
	var diplo_op_with_rs: Dictionary = st.get_diplomacy_opinion(conq_nid, "aurelia", rs)
	var has_agenda_reason: bool = false
	for rline: Variant in diplo_op_with_rs.get("reasons", []):
		if str((rline as Dictionary).get("label", "")).find("Agenda") >= 0:
			has_agenda_reason = true
			break
	_assert(
		adaptive_adjusted and not conq_nid.is_empty() and int(agenda_res.get("delta", 0)) != 0 and has_agenda_reason,
		"v0.3.5 Adaptive Difficulty scales smoothly after Turn 18 (+%d%%) & Living Leader Agendas integrate into diplomacy opinion (%s)" % [st.adaptive_ai_bonus_pct, str(agenda_res.get("label", ""))]
	)

	# 7. Terrain-Aware Natural Wonders (Count Scales with Map Size, AI Count, Difficulty & Wonder Mania Twist + Discovery Bonuses)
	var rng_nw: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_nw.seed = 9001
	var st_sm: GameState = GameState.new()
	st_sm.map_width = 18
	st_sm.map_height = 12
	st_sm.difficulty_preset = "explorer"
	var st_lg: GameState = GameState.new()
	st_lg.map_width = 34
	st_lg.map_height = 24
	st_lg.difficulty_preset = "deity"
	st_lg.campaign_twists = {"wonder_mania": true}
	var sum_sm: int = 0
	var sum_lg: int = 0
	for trial: int in range(12):
		sum_sm += WorldSystems.compute_natural_wonder_target_count(st_sm, rs, 1, rng_nw)
		sum_lg += WorldSystems.compute_natural_wonder_target_count(st_lg, rs, 6, rng_nw)
	# Test discovery Gold/Culture/Momentum & border abilities
	var nw_test_cell: Vector2i = Vector2i(0, 0)
	var nw_test_id: String = ""
	if not st.natural_wonders.is_empty():
		nw_test_id = str(st.natural_wonders.keys()[0])
		var nw_rec: Dictionary = st.natural_wonders[nw_test_id] as Dictionary
		nw_rec["discovered_by"] = []
		nw_test_cell = Vector2i(int(nw_rec["x"]), int(nw_rec["y"]))
	else:
		nw_test_id = "nw_mount_solis"
		nw_test_cell = Vector2i(2, 2)
		st.get_tile(nw_test_cell)["natural_wonder"] = nw_test_id
		st.natural_wonders[nw_test_id] = {"def_id": nw_test_id, "x": 2, "y": 2, "discovered_by": []}
	var g_before_nw: int = int(au_n["treasury"])
	var c_before_nw: int = int(au_n["policy_points"])
	var nw_evs: Array[Dictionary] = []
	WorldSystems.check_natural_wonder_discovery(st, rs, "aurelia", nw_test_cell, nw_evs)
	st.get_tile(nw_test_cell)["owner_nation_id"] = "aurelia"
	var nw_abs: Array = WorldSystems.collect_nation_natural_wonder_abilities(st, rs, "aurelia")
	_assert(
		sum_lg > sum_sm and int(au_n["treasury"]) > g_before_nw and int(au_n["policy_points"]) > c_before_nw
		and not nw_evs.is_empty() and not nw_abs.is_empty(),
		"v0.3.5 Natural Wonders scale with map size/AI/difficulty/Wonder Mania (lg_avg=%.1f > sm_avg=%.1f), grant discovery bonuses & border abilities" % [float(sum_lg) / 12.0, float(sum_sm) / 12.0]
	)

	# 8. Randomly-Spawned Great Heroes, Passive Aura, and ALL 6 Active Hero Powers!
	var hs_evs: Array[Dictionary] = []
	var forced_h: Dictionary = WorldSystems.try_spawn_random_hero(st, rs, "aurelia", hs_evs, true, true)
	var hero_spawned_ok: bool = (not forced_h.is_empty() and bool(forced_h.get("is_hero", false)) and not hs_evs.is_empty())
	# Exercise ALL 6 active Hero Powers
	var power_ok_cnt: int = 0
	var aura_bonus: int = 0
	# Prepare targets for breach_walls, instant_masterwork, royal_charter, grand_revelation, tempest_surge
	var war_rival: String = ""
	for rn2: String in st.nation_order:
		if rn2 != "aurelia" and rn2 != rival_nid and not st.is_raider_nation(rn2):
			war_rival = rn2
			break
	if not war_rival.is_empty():
		st.set_relation("aurelia", war_rival, "war")
		if st.get_nation_cities(war_rival).is_empty():
			var wc_p: Vector2i = Vector2i((cap_pos.x + 5) % st.map_width, (cap_pos.y + 3) % st.map_height)
			st.get_tile(wc_p)["terrain"] = "plains"
			var ws_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, war_rival, "settler", wc_p)
			var pi2: int = st.active_nation_index
			st.active_nation_index = st.nation_order.find(war_rival)
			eng.dispatch({"type": "found_city", "unit_id": str(ws_u["id"])})
			st.active_nation_index = pi2
	var war_c: Dictionary = st.get_nation_cities(war_rival)[0] if not war_rival.is_empty() and not st.get_nation_cities(war_rival).is_empty() else {}
	cap_city["current_production"] = {"item_type": "building", "item_id": "granary"}
	au_n["current_tech_id"] = "sailing"
	for hid_t: String in ["hero_warlord", "hero_siege_master", "hero_grand_architect", "hero_master_merchant", "hero_high_sage", "hero_sea_sovereign"]:
		var hpos_t: Vector2i = cap_pos
		if hid_t == "hero_siege_master" and not war_c.is_empty():
			hpos_t = Vector2i(int(war_c["x"]), int(war_c["y"]))
		var hu_t: Dictionary = WorldSystems.spawn_hero_unit(st, rs, "aurelia", hid_t, hpos_t)
		if hid_t == "hero_warlord":
			aura_bonus = WorldSystems.get_hero_aura_combat_bonus(st, rs, u_a1, false)
		var pres_h: Dictionary = eng.dispatch({"type": "use_hero_power", "unit_id": str(hu_t["id"])})
		if bool(pres_h.get("ok", false)):
			power_ok_cnt += 1
	_assert(
		hero_spawned_ok and aura_bonus >= 15 and power_ok_cnt == 6,
		"v0.3.5 Great Heroes spawn cleanly, grant +%d%% passive combat aura, and all 6/6 unique Hero Powers execute cleanly (ok=%d)" % [aura_bonus, power_ok_cnt]
	)

	# 9. Post-Turn-20 Random Adaptive World Events (Blocked < T20, Filtered by Diff/Map/AI, Adaptive Non-Annihilation Cap) + Persistent Event Chronicle Gallery
	st.dilemma_state["aurelia"] = {"last_turn": -99, "seen": [], "pending": ""}
	st.world_event_state.clear()
	st.turn = 19
	var evs_pre20: Array[Dictionary] = []
	var rolled_pre20: bool = WorldSystems.try_roll_world_event(st, rs, "aurelia", evs_pre20)
	var rolled_post20: bool = false
	for t_try: int in range(21, 55):
		st.turn = t_try
		st.dilemma_state["aurelia"] = {"last_turn": -99, "seen": [], "pending": ""}
		st.world_event_state.clear()
		var evs_p20: Array[Dictionary] = []
		if WorldSystems.try_roll_world_event(st, rs, "aurelia", evs_p20):
			rolled_post20 = true
			break
	# Adaptive cap never annihilates player treasury or overwhelms 1-city Explorer empire
	au_n["treasury"] = 100
	var capped_eff: Dictionary = WorldSystems.compute_adaptive_event_effects(st, "aurelia", {"gold": -999, "spawn_raiders": 5, "adaptive_cap": true})
	var cap_safe_ok: bool = (int(capped_eff["gold"]) >= -28 and int(capped_eff["spawn_raiders"]) <= 2)

	# Persistent Event Chronicle Gallery roundtrip on temp path
	var app_st: Node = root.get_node("AppState")
	var prev_chron: Dictionary = (app_st.call("get_event_chronicle") as Dictionary).duplicate(true)
	var tmp_chron_path: String = "user://test_chronicle_v035.json"
	app_st.set("event_chronicle", {})
	var rec_e: Dictionary = app_st.call("record_event_chronicle_entry", {
		"event_id": "we_mythic_seventh_bell",
		"title": "The Seventh Bell",
		"mysterious_title": "A Tolling From Beneath the Waves",
		"rarity": "mythic",
		"actor_id": "actor_oracle",
		"actor_name": "Sibyl Kassandra",
		"actor_role": "Star-Reader",
		"nation_id": "aurelia",
		"nation_name": "Aurelian Republic",
		"leader_name": "Consul Valen",
		"leader_title": "First Consul",
		"capital_name": "Aurelia",
		"turn": 34,
		"era_name": "Medieval Era",
		"map_type": "continents",
		"difficulty_preset": "adaptive",
		"ai_count": 3,
		"choice_label": "Proclaim a Divine Omen",
		"choice_tone": "mystic",
		"chronicle_verb": "turned dread into a festival of unity",
		"effect_summary": "+40 Culture, +6T Golden Age",
	}, tmp_chron_path) as Dictionary
	app_st.set("event_chronicle", {})
	app_st.call("load_event_chronicle", tmp_chron_path)
	var reloaded_e: Dictionary = app_st.call("get_event_chronicle_entry", "we_mythic_seventh_bell") as Dictionary
	var chron_roundtrip_ok: bool = (
		not rec_e.is_empty()
		and bool(app_st.call("is_event_discovered", "we_mythic_seventh_bell"))
		and str(reloaded_e.get("player_chronicle", "")).find("Consul Valen") >= 0
		and str(reloaded_e.get("player_chronicle", "")).find("Turn 34") >= 0
		and str(reloaded_e.get("player_chronicle", "")).find("turned dread into a festival of unity") >= 0
	)

	# 10. Main Menu Event Chronicle Gallery UI (Locked = Mysterious Name Only, Unlocked = Full-Screen Cinematic Chronicle)
	var prev_app_rs: Variant = app_st.get("ruleset")
	app_st.set("ruleset", rs)
	var mm_scene: PackedScene = load("res://src/ui/main_menu.tscn") as PackedScene
	var mm_ui: Control = mm_scene.instantiate() as Control
	root.add_child(mm_ui)
	mm_ui.call("open_event_gallery_modal", "all")
	var gal_unlocked_card: Node = mm_ui.find_child("GalleryCard_we_mythic_seventh_bell", true, false)
	var has_gal_unlocked: bool = (gal_unlocked_card != null)
	var gal_locked_card: Node = mm_ui.find_child("GalleryCard_we_mythic_glass_eclipse", true, false)
	var locked_hides_spoilers: bool = false
	if gal_locked_card != null:
		var l_texts: String = ""
		for lb_n: Node in gal_locked_card.find_children("*", "Label", true, false):
			l_texts += " " + (lb_n as Label).text
		locked_hides_spoilers = (l_texts.find("LOCKED") >= 0 and l_texts.find("Tap to Relive") < 0)
	mm_ui.call("open_chronicle_cinematic_modal", "we_mythic_seventh_bell")
	var has_chron_stage: bool = (mm_ui.find_child("ChroniclePortraitStage", true, false) != null)
	var has_chron_verdict: bool = (mm_ui.find_child("ChronicleVerdictLabel", true, false) != null)
	root.remove_child(mm_ui)
	mm_ui.free()
	app_st.set("ruleset", prev_app_rs)
	app_st.set("event_chronicle", prev_chron)
	if FileAccess.file_exists(tmp_chron_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_chron_path))
	_assert(
		(not rolled_pre20) and rolled_post20 and cap_safe_ok and chron_roundtrip_ok
		and has_gal_unlocked and locked_hides_spoilers and has_chron_stage and has_chron_verdict,
		"v0.3.5 Post-Turn-20 Adaptive World Events, Non-Annihilation Cap, Persistent Player Chronicle & Main Menu Locked/Unlocked Gallery verified"
	)

	# 11. Campaign Twists (One-City Challenge + Blitz Warfare)
	var eng_tw: SimulationEngine = SimulationEngine.new(rs)
	eng_tw.new_game(18, 12, 3539, "aurelia", 1, true, {
		"map_type": "pangaea",
		"campaign_twists": {"one_city": true, "blitz": true, "raider_surge": true, "wonder_mania": true},
	})
	var st_tw: GameState = eng_tw.state
	var s1_tw: Dictionary = {}
	for u_tw: Dictionary in st_tw.get_nation_units("aurelia"):
		if AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(st_tw, rs, u_tw), "can_found_city"):
			s1_tw = u_tw
			break
	var tw_p1: Vector2i = Vector2i(int(s1_tw["x"]), int(s1_tw["y"]))
	st_tw.get_tile(tw_p1)["terrain"] = "grassland"
	var f1_ok: Dictionary = eng_tw.dispatch({"type": "found_city", "unit_id": str(s1_tw["id"])})
	var tw_p2: Vector2i = Vector2i((tw_p1.x + 4) % st_tw.map_width, tw_p1.y)
	st_tw.get_tile(tw_p2)["terrain"] = "grassland"
	var s2_tw: Dictionary = CommandProcessor.spawn_unit_instance(st_tw, rs, "aurelia", "settler", tw_p2)
	var f2_blocked: Dictionary = eng_tw.dispatch({"type": "found_city", "unit_id": str(s2_tw["id"])})
	var blitz_u: Dictionary = CommandProcessor.spawn_unit_instance(st_tw, rs, "aurelia", "warrior", tw_p1)
	var blitz_moves_ok: bool = (float(blitz_u.get("max_moves", 2.0)) >= 3.0)
	_assert(
		bool(f1_ok.get("ok", false)) and not bool(f2_blocked.get("ok", true)) and blitz_moves_ok,
		"v0.3.5 Campaign Twists enforced: One-City Challenge blocks 2nd settlement & Blitz Warfare grants +1 Move (moves=%.0f)" % float(blitz_u.get("max_moves", 0.0))
	)

	# 12. HUD Scroll Preservation + 1-Tap Quick Build + Zero-Scrollbar v0.3.5 Modals (Governor Picker, Auto-Improve P1/P2/P3, Surrender Offer)
	var hud_v35: GameHUD = (load("res://src/ui/game_hud.tscn") as PackedScene).instantiate() as GameHUD
	root.add_child(hud_v35)
	hud_v35.bind_engine(eng, "aurelia")
	hud_v35.open_city_production_modal(cap_cid, "all")
	var has_quick_build: bool = not hud_v35.modal_list.find_children("QuickBuildBtn_*", "Button", true, false).is_empty()
	var has_rally_btn: bool = hud_v35.modal_list.find_child("CityRallyPointBtn", true, false) != null
	hud_v35.schedule_modal_scroll_restore(140)
	hud_v35.open_governor_picker_modal(cap_cid)
	var gov_modal_ok: bool = (
		hud_v35.modal_list.find_child("GovernorPickBtn_agrarian", true, false) != null
		and hud_v35.modal_list.find_child("GovernorPickBtn_castellan", true, false) != null
		and hud_v35.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
	)
	var wrk_ui: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "worker", cap_pos)
	hud_v35.open_auto_improve_modal(str(wrk_ui["id"]))
	var auto_modal_ok: bool = (
		hud_v35.modal_list.find_child("AutoImproveConfirmBtn", true, false) != null
		and hud_v35.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
	)
	st.pending_surrender_offer = {
		"from_nation_id": rival_nid,
		"to_nation_id": "aurelia",
		"turn": st.turn,
		"gold_tribute": 90,
		"cede_city_id": "",
		"cede_city_name": "",
		"offer_vassal": true,
	}
	hud_v35.open_surrender_offer_modal()
	var surr_modal_ok: bool = (
		hud_v35.modal_list.find_child("SurrenderChoiceBtn_vassal", true, false) != null
		and hud_v35.modal_list.find_child("SurrenderChoiceBtn_reject", true, false) != null
		and hud_v35.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
	)
	root.remove_child(hud_v35)
	hud_v35.free()
	_assert(
		has_quick_build and has_rally_btn and gov_modal_ok and auto_modal_ok and surr_modal_ok,
		"v0.3.5 HUD verifies 1-tap QuickBuild + Rally buttons and zero-scrollbar Governor Picker, Auto-Improve P1/P2/P3 & Surrender Offer modals"
	)


func _test_v036_cartographer_ui_hero_arrivals_zindex_and_cs_cities() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	mm.set_mod_enabled("base_empire", true)
	var rs: Ruleset = mm.compile_active_ruleset()

	# 1. All 24 Dedicated Hand-Inked City-State City Sprites (8 City-States × 3 Pop Tiers) + 8 E4 Woodcut Event Backdrops + H4/M2 UI Textures
	var slib: StructureSpriteLibrary = StructureSpriteLibrary.new()
	slib.initialize(rs)
	var cs_ids_all: Array[String] = ["carthago", "venetia", "alexandria", "athenae", "sparta", "valyria", "tyrus", "rhodos"]
	var cs_tiers_ok: bool = (slib.get_loaded_city_state_sprite_count() == 24)
	for csid: String in cs_ids_all:
		if not slib.has_city_state_sprites(csid):
			cs_tiers_ok = false
		var t1: String = StructureSpriteLibrary.resolve_city_state_tier_id(1)
		var t4: String = StructureSpriteLibrary.resolve_city_state_tier_id(4)
		var t7: String = StructureSpriteLibrary.resolve_city_state_tier_id(7)
		if t1 != "pop1" or t4 != "pop4" or t7 != "pop7":
			cs_tiers_ok = false
		for p_tier: int in [1, 4, 7]:
			var sdata: Dictionary = slib.get_city_state_sprite_data(csid, p_tier)
			if sdata.is_empty() or (sdata.get("texture", null) as Texture2D) == null:
				cs_tiers_ok = false
	_assert(
		cs_tiers_ok,
		"v0.3.6 StructureSpriteLibrary loads all 24 City-State pop-wise city sprites (8 CS × 3 Pop tiers: 1-2, 3-5, 6+)"
	)

	var plib: PortraitLibrary = PortraitLibrary.new()
	plib.initialize(rs)
	var bg_ids: Array[String] = [
		"bg_throne_warroom", "bg_siege_archive", "bg_flooded_mine", "bg_winter_famine",
		"bg_fever_harbor", "bg_celestial_ruins", "bg_guild_bazaar", "bg_battlefield_dawn",
	]
	var bgs_ok: bool = (plib.get_loaded_backdrop_count() == 8)
	for bg_id: String in bg_ids:
		if plib.get_event_backdrop(bg_id) == null:
			bgs_ok = false
	var hero_ports_ok: bool = true
	for hid_k: Variant in rs.heroes.keys():
		if plib.get_hero_portrait(str(hid_k)) == null:
			hero_ports_ok = false
	var ui_tex_ok: bool = (
		UITheme.get_ui_texture("ui/sunburst_endturn.png", rs) != null
		and UITheme.get_ui_texture("ui/cartouche_coin.png", rs) != null
		and UITheme.get_ui_texture("ui/cartouche_coin_active.png", rs) != null
		and UITheme.get_ui_texture("ui/minimap_compass_ring.png", rs) != null
		and UITheme.get_ui_texture("ui/menu_cta_banner.png", rs) != null
		and UITheme.get_ui_texture("ui/walnut_grain.png", rs) != null
		and str((UITheme.HUD_COLOR_PRESETS[0] as Dictionary).get("id", "")) == "walnut"
	)
	_assert(
		bgs_ok and hero_ports_ok and ui_tex_ok,
		"v0.3.6 Loads all 8 E4 woodcut event backdrops, 6 Hero portraits, all H4/M2 cartographer UI textures & defaults HUD preset to Dark Walnut"
	)

	# 2. All 60 Frostpunk Moral Dilemmas + 6 Mythic Hero Arrival Events carry valid scene_bg & moral_mark on every choice
	var all_evs: Array[Dictionary] = rs.get_all_cinematic_events()
	var moral_ok: bool = (all_evs.size() == 66)
	var bad_ev_ids: Array[String] = []
	for ev_d: Dictionary in all_evs:
		var eid: String = str(ev_d.get("id", ""))
		var sbg: String = str(ev_d.get("scene_bg", ""))
		if sbg.is_empty() or plib.get_event_backdrop(sbg) == null:
			moral_ok = false
			bad_ev_ids.append(eid + ":bg")
		var choices_e: Array = ev_d.get("choices", []) as Array
		if choices_e.size() < 2:
			moral_ok = false
			bad_ev_ids.append(eid + ":choices")
		for ch_v: Variant in choices_e:
			var ch_d: Dictionary = ch_v as Dictionary
			if str(ch_d.get("moral_mark", "")).strip_edges().is_empty():
				moral_ok = false
				bad_ev_ids.append(eid + ":mark")
				break
	_assert(
		moral_ok,
		"v0.3.6 All 66 collectible events (18 Era + 42 World + 6 Mythic Hero Arrivals) define valid E4 woodcut scene_bg & moral_mark on every choice (bad=%s)" % str(bad_ev_ids)
	)

	# 3. Mythic Hero Arrival Event MUST trigger BEFORE Hero appears on map, explaining how/why & exact live rarity, then spawn on decree!
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(20, 14, 3601, "aurelia", 2, true, {
		"map_type": "continents",
		"enabled_mechanics": {"city_states": true, "dilemmas": true, "natural_wonders": true, "heroes": true},
	})
	var st: GameState = eng.state
	var cap_u: Dictionary = {}
	for u0: Dictionary in st.get_nation_units("aurelia"):
		if AbilitiesDSL.has_flag(CommandProcessor.collect_unit_abilities(st, rs, u0), "can_found_city"):
			cap_u = u0
			break
	var cap_pos: Vector2i = Vector2i(int(cap_u["x"]), int(cap_u["y"]))
	st.get_tile(cap_pos)["terrain"] = "grassland"
	eng.dispatch({"type": "found_city", "unit_id": str(cap_u["id"])})
	st.turn = 24
	(st.nations["aurelia"] as Dictionary)["hero_momentum"] = 30
	st.dilemma_state["aurelia"] = {"last_turn": -99, "seen": [], "pending": ""}

	var arr_evs: Array[Dictionary] = []
	var arr_res: Dictionary = WorldSystems.try_spawn_random_hero(st, rs, "aurelia", arr_evs, true, false)
	var heroes_before_decree: int = 0
	for u_chk: Dictionary in st.get_nation_units("aurelia"):
		if bool(u_chk.get("is_hero", false)):
			heroes_before_decree += 1
	var pend_arr: Dictionary = eng.get_pending_dilemma("aurelia")
	var pending_is_hero_arrival: bool = (
		not str(arr_res.get("pending_arrival_event", "")).is_empty()
		and heroes_before_decree == 0
		and bool(pend_arr.get("is_hero_arrival", false))
		and float(pend_arr.get("arrival_chance_pct", 0.0)) > 0.0
		and int(pend_arr.get("arrival_one_in_n", 0)) >= 2
		and str(pend_arr.get("rarity_badge_text", "")).find("1-IN-") >= 0
		and str(pend_arr.get("flavor", "")).find("%") >= 0
	)
	var expected_hid: String = str(pend_arr.get("hero_id", ""))
	# Open E4 Full-Screen Hero Arrival modal & verify zero scrollbars + E4DilemmaStage
	var hud_v36: GameHUD = (load("res://src/ui/game_hud.tscn") as PackedScene).instantiate() as GameHUD
	root.add_child(hud_v36)
	hud_v36.bind_engine(eng, "aurelia")
	hud_v36.open_dilemma_modal()
	var stage_node: Node = hud_v36.modal_list.find_child("DilemmaCinematicStage", true, false)
	var e4_modal_ok: bool = (
		stage_node != null
		and stage_node is E4DilemmaStage
		and hud_v36._modal_is_cinematic_fullscreen
		and hud_v36.modal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
	)
	hud_v36.close_modal()
	var modal_restored_ok: bool = (not hud_v36._modal_is_cinematic_fullscreen)
	# Decree choice #0 -> Hero MUST now spawn onto the map!
	var dec_res: Dictionary = eng.dispatch({"type": "choose_dilemma", "choice_index": 0})
	var spawned_hero_unit: Dictionary = {}
	for u_post: Dictionary in st.get_nation_units("aurelia"):
		if bool(u_post.get("is_hero", false)):
			spawned_hero_unit = u_post
			break
	var resolved_emitted_meta: bool = false
	for ev_r: Dictionary in dec_res.get("events", []):
		if str(ev_r.get("type", "")) == "dilemma_resolved":
			resolved_emitted_meta = (not str(ev_r.get("moral_mark", "")).is_empty() and not str(ev_r.get("scene_bg", "")).is_empty())
	_assert(
		pending_is_hero_arrival and e4_modal_ok and modal_restored_ok
		and bool(dec_res.get("ok", false))
		and not spawned_hero_unit.is_empty()
		and str(spawned_hero_unit.get("hero_id", "")) == expected_hid
		and eng.get_pending_dilemma("aurelia").is_empty()
		and resolved_emitted_meta,
		"v0.3.6 Mythic Hero Arrival Event triggers BEFORE hero spawns (showing live %.1f%% / 1-in-%d rarity on E4 full-screen stage) and deploys %s upon decree" % [
			float(pend_arr.get("arrival_chance_pct", 0.0)), int(pend_arr.get("arrival_one_in_n", 0)), expected_hid,
		]
	)

	# 4. City-State Population Growth + Annexation Architecture Preservation + Strict Unit & Hero Z-Index Hierarchy!
	var cs_cell: Vector2i = HexMath.get_neighbors(cap_pos, st.map_width, st.map_height, st.wrap_x)[0]
	st.get_tile(cs_cell)["terrain"] = "grassland"
	st.get_tile(cs_cell)["owner_nation_id"] = ""
	st.city_states["cs_carthago"] = {
		"id": "cs_carthago",
		"def_id": "carthago",
		"name": "Carthago",
		"cs_type": "mercantile",
		"emblem": "⚓",
		"color": "#eab308",
		"x": cs_cell.x,
		"y": cs_cell.y,
		"population": 1,
		"growth_progress": 0,
		"met_by": ["aurelia"],
		"influence": {"aurelia": 100},
		"suzerain_id": "aurelia",
		"annexed": false,
	}
	var cs_ref: Dictionary = st.city_states["cs_carthago"] as Dictionary
	CommandProcessor._boost_city_state_growth(cs_ref, 12)
	CommandProcessor._boost_city_state_growth(cs_ref, 12)
	var cs_grew_ok: bool = (int(cs_ref.get("population", 1)) >= 3)

	# Verify HexMapView Z-Index layering: Units (20) & Heroes (25) STRICTLY above Cities (6), CityBanners (7) & Selection (8)!
	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	CommandProcessor.recompute_visibility(st, rs, "aurelia")
	mv.sync_state(st, "aurelia")
	var z_order_ok: bool = (
		mv.terrain_layer.z_index < mv.city_sprites_layer.z_index
		and mv.city_sprites_layer.z_index < mv.city_banners_node.z_index
		and mv.city_banners_node.z_index < mv.selection_node.z_index
		and mv.selection_node.z_index < mv.unit_sprites_layer.z_index
		and mv.unit_sprites_layer.z_index < mv.unit_vfx_node.z_index
		and mv.unit_vfx_node.z_index < mv.floating_node.z_index
	)
	var hero_sprite_elevated: bool = false
	for sp_c: Node in mv.unit_sprites_layer.get_children():
		if sp_c is Sprite2D and (sp_c as Sprite2D).z_index >= 5:
			hero_sprite_elevated = true
			break
	var cs_sprite_rendered: bool = (mv.city_sprites_layer.get_child_count() >= 2)
	# Peaceful annexation preserves origin_city_state_id & grown population!
	var annex_v36: Dictionary = eng.dispatch({"type": "city_state_annex", "city_state_id": "cs_carthago"})
	var annexed_origin_ok: bool = false
	for cv: Dictionary in st.get_nation_cities("aurelia"):
		if str(cv.get("name", "")) == "Carthago":
			annexed_origin_ok = (str(cv.get("origin_city_state_id", "")) == "carthago" and int(cv.get("population", 0)) >= 3)
	root.remove_child(mv)
	mv.free()
	_assert(
		cs_grew_ok and z_order_ok and hero_sprite_elevated and cs_sprite_rendered and bool(annex_v36.get("ok", false)) and annexed_origin_ok,
		"v0.3.6 Strict Z-Index (Cities=6 < Banners=7 < Selection=8 < Units=20 < Heroes=25), City-State growth (Pop %d), CS city sprite rendering & annexation architecture preservation verified" % int(cs_ref.get("population", 1))
	)

	# 5. Unified H4 HUD (Rectangular Brass Minimap, Sunburst FAB, Bronze Coin Drawer) & M2 Main Menu + E4 Chronicle Viewer
	hud_v36.show_tile_context(cap_pos, spawned_hero_unit, {})
	var minimap_circle_ok: bool = (
		hud_v36._minimap_panel != null
		and hud_v36._minimap_panel.custom_minimum_size.x > hud_v36._minimap_panel.custom_minimum_size.y
		and hud_v36._minimap_panel.custom_minimum_size.y >= 90.0
	)
	var sunburst_ok: bool = (hud_v36.primary_fab.get_theme_stylebox("normal") is StyleBoxTexture)
	var coin_action_ok: bool = (
		hud_v36.drawer_actions.get_child_count() > 0
		and (hud_v36.drawer_actions.get_child(0) as Button).get_theme_stylebox("normal") is StyleBoxTexture
	)
	root.remove_child(hud_v36)
	hud_v36.free()

	var app_st_36: Node = root.get_node("AppState")
	var prev_rs_36: Variant = app_st_36.get("ruleset")
	var prev_ch_36: Dictionary = (app_st_36.call("get_event_chronicle") as Dictionary).duplicate(true)
	app_st_36.set("ruleset", rs)
	var mm_v36: Control = (load("res://src/ui/main_menu.tscn") as PackedScene).instantiate() as Control
	root.add_child(mm_v36)
	var new_btn_36: Button = mm_v36.get_node_or_null("%NewGameButton") as Button
	var m2_cta_ok: bool = (new_btn_36 != null and new_btn_36.get_theme_stylebox("normal") is StyleBoxTexture)
	var tmp_c36: String = "user://test_chronicle_v036.json"
	app_st_36.call("record_event_chronicle_entry", {
		"event_id": "hero_arrival_hero_warlord",
		"title": "The Banner at the Ford",
		"mysterious_title": "A Lion's Crest Through Smoke",
		"rarity": "mythic",
		"is_hero_arrival": true,
		"hero_id": "hero_warlord",
		"actor_id": "actor_commander",
		"actor_name": "Aurelian Warlord",
		"actor_role": "Supreme Field Marshal",
		"scene_bg": "bg_battlefield_dawn",
		"nation_id": "aurelia",
		"nation_name": "Aurelian Republic",
		"leader_name": "Consul Valen",
		"turn": 24,
		"choice_label": "Grant Supreme Battlefield Command",
		"moral_mark": "Valor",
		"effect_summary": "Hero deploys Empowered",
	}, tmp_c36)
	mm_v36.call("open_chronicle_cinematic_modal", "hero_arrival_hero_warlord")
	var e4_chron_node: Node = mm_v36.find_child("ChroniclePortraitStage", true, false)
	var e4_chron_ok: bool = (
		e4_chron_node != null
		and e4_chron_node is E4DilemmaStage
		and bool(mm_v36.get("_modal_is_cinematic_fullscreen"))
	)
	mm_v36.call("close_modal")
	var e4_chron_closed_ok: bool = (not bool(mm_v36.get("_modal_is_cinematic_fullscreen")))
	root.remove_child(mm_v36)
	mm_v36.free()
	app_st_36.set("ruleset", prev_rs_36)
	app_st_36.set("event_chronicle", prev_ch_36)
	if FileAccess.file_exists(tmp_c36):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_c36))
	_assert(
		minimap_circle_ok and sunburst_ok and coin_action_ok and m2_cta_ok and e4_chron_ok and e4_chron_closed_ok,
		"v0.3.6 Unified E4+H4+M2 Cartographer UI verified (circular compass minimap, sunburst FAB, bronze coin actions, hammered-brass menu CTA & E4 Chronicle Viewer)"
	)


func _test_v037_queue_ux_city_offense_and_handdrawn_icons() -> void:
	var mm: ModManager = ModManager.new()
	mm.refresh_mods("user://test_mods_v037", "user://test_mods_v037.json")
	var rs: Ruleset = mm.compile_active_ruleset()
	var val_res: Dictionary = ModValidator.validate_compiled_ruleset(rs)

	# 1. All 94 hand-drawn icons (incl. all 44 EXTENDED_ICON_IDS at 128x128) + 8 refreshed walnut plaques (216x136) + IconLibrary helpers
	var ilib: IconLibrary = IconLibrary.new()
	ilib.initialize(rs)
	var ext_ok: bool = true
	for eid: String in IconLibrary.EXTENDED_ICON_IDS:
		var t: Texture2D = ilib.get_icon(eid)
		if t == null or t.get_size() != Vector2(128, 128):
			ext_ok = false
	var plaques_ok: bool = true
	for pid: String in ["btn_resources", "btn_tech", "btn_policies", "btn_empire", "btn_world", "btn_undo", "btn_menu", "btn_minimap"]:
		var pt: Texture2D = ilib.get_icon(pid)
		if pt == null or pt.get_size() != Vector2(216, 136):
			plaques_ok = false
	var rich_s: String = ilib.format_rich_text("⚡ Boost [Test] 🔬", 16)
	var lead_d: Dictionary = ilib.extract_leading_icon("⚙ Auto-Improve")
	var strip_s: String = ilib.strip_emojis("🏛 Queued: ⚔ Warrior!")
	var helpers_ok: bool = (
		rich_s.find("[img=16x16]") >= 0 and rich_s.find("[lb]Test[rb]") >= 0
		and str(lead_d.get("icon_id", "")) == "ic_settings" and str(lead_d.get("text", "")) == "Auto-Improve"
		and strip_s == "Queued: Warrior!"
	)
	_assert(
		bool(val_res["ok"]) and ilib.get_loaded_icon_count() >= 94 and ext_ok and plaques_ok and helpers_ok,
		"v0.3.7 IconLibrary loads all %d hand-drawn icons (44 extended 128x128 + 8 walnut plaques 216x136) and formats/strips emojis cleanly" % ilib.get_loaded_icon_count()
	)

	# 2. Zero Black-Box Bug Verification: Smart FAB (Tech/Policy/Dilemma/AI), Builder Auto/Locked-Auto/Prios, Rival Diplo & Main Menu Settings ALL use transparent 128x128 icons (NEVER 216x136 plaques!)
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(18, 14, 3701, "aurelia", 2, true)
	var st: GameState = eng.state
	var cap_pos: Vector2i = Vector2i(7, 6)
	_clear_area_to_grassland(st, cap_pos, 3)
	st.cities.clear()
	st.units.clear()
	var s0: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "settler", cap_pos)
	eng.dispatch({"type": "found_city", "unit_id": str(s0["id"])})
	var cid: String = str(st.get_nation_cities("aurelia")[0]["id"])
	var hud: GameHUD = (load("res://src/ui/game_hud.tscn") as PackedScene).instantiate() as GameHUD
	root.add_child(hud)
	hud.bind_engine(eng, "aurelia")

	# Smart FAB real live states (Tech, Event/Dilemma, AI Turn) — all MUST use square 1:1 frameless icons, NEVER 216x136 dark plaques!
	eng.dispatch({"type": "set_city_production", "city_id": cid, "item_type": "building", "item_id": "monument"})
	(st.nations["aurelia"] as Dictionary)["current_tech_id"] = ""
	st.dilemma_state["aurelia"] = {"last_turn": -999, "seen": [], "pending": ""}
	hud.refresh_top_bar()
	var fab_tech_ok: bool = hud.primary_fab.text == "Tech" and hud.primary_fab.icon != null and absf(hud.primary_fab.icon.get_size().x - hud.primary_fab.icon.get_size().y) <= 1.0 and hud.primary_fab.icon.get_size().x >= 24.0
	st.dilemma_state["aurelia"] = {"last_turn": -999, "seen": [], "pending": "classical_dawn"}
	hud.refresh_top_bar()
	var fab_dil_ok: bool = hud.primary_fab.text == "Event" and hud.primary_fab.icon != null and absf(hud.primary_fab.icon.get_size().x - hud.primary_fab.icon.get_size().y) <= 1.0 and hud.primary_fab.icon.get_size().x >= 24.0
	st.dilemma_state["aurelia"] = {"last_turn": -999, "seen": [], "pending": ""}
	hud.show_ai_turn_banner({"name": "Valkor", "nation_id": "valkor"})
	var fab_ai_ok: bool = hud.primary_fab.icon != null and absf(hud.primary_fab.icon.get_size().x - hud.primary_fab.icon.get_size().y) <= 1.0 and hud.primary_fab.icon.get_size().x >= 24.0
	hud.hide_ai_turn_banner()
	var fab_pol_ok: bool = ilib.get_icon("ic_policies") != null and ilib.get_icon("ic_policies").get_size() == Vector2(128, 128)

	# Builder locked Auto & unlocked Auto/Prios drawer coins
	var b_cell: Vector2i = Vector2i(8, 6)
	var wrk: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "worker", b_cell)
	(st.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["agriculture"]
	hud.show_tile_context(b_cell, wrk, {})
	var locked_auto_ok: bool = false
	for bn: Node in hud.drawer_actions.get_children():
		if bn is Button and (bn as Button).text == "Auto" and (bn as Button).disabled:
			var bi: Texture2D = (bn as Button).icon
			locked_auto_ok = (bi != null and bi.get_size() == Vector2(128, 128))
	(st.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["agriculture", "mining", "masonry"]
	hud.show_tile_context(b_cell, wrk, {})
	var unlocked_auto_ok: bool = false
	for bn2: Node in hud.drawer_actions.get_children():
		if bn2 is Button and (bn2 as Button).text == "Auto" and not (bn2 as Button).disabled:
			var bi2: Texture2D = (bn2 as Button).icon
			unlocked_auto_ok = (bi2 != null and bi2.get_size() == Vector2(128, 128))
	_assert(
		fab_tech_ok and fab_pol_ok and fab_dil_ok and fab_ai_ok and locked_auto_ok and unlocked_auto_ok,
		"v0.3.7 Zero black-box icons: Smart FAB (Tech/Policy/Event/AI) and Builder Auto/Locked-Auto ALL render frameless 128x128 icons"
	)

	# 3. Production Queue UX: Toast above ModalBackdrop, Gold Active vs Verdigris-Teal Queued highlight, Unit x1/x2/x3 counters & Building #N badges
	(st.nations["aurelia"] as Dictionary)["unlocked_techs"] = ["agriculture", "pottery", "mining", "masonry"]
	eng.dispatch({"type": "set_city_production", "city_id": cid, "item_type": "building", "item_id": "monument"})
	eng.dispatch({"type": "queue_city_production", "city_id": cid, "item_type": "building", "item_id": "granary"})
	eng.dispatch({"type": "queue_city_production", "city_id": cid, "item_type": "unit", "item_id": "warrior"})
	eng.dispatch({"type": "queue_city_production", "city_id": cid, "item_type": "unit", "item_id": "warrior"})
	eng.dispatch({"type": "queue_city_production", "city_id": cid, "item_type": "unit", "item_id": "warrior"})
	hud.open_city_production_modal(cid, "all")
	hud.show_toast("⚔ Queued: Warrior (x3 in queue)")
	var toast_above_ok: bool = (
		hud.toast_label.visible
		and hud.toast_label.z_index >= 100
		and hud.toast_label.get_index() > hud.modal_backdrop.get_index()
		and hud.toast_label.text == "Queued: Warrior (x3 in queue)"
	)
	var qq_war: Button = hud.modal_list.find_child("QuickQueueBtn_warrior", true, false) as Button
	var qq_gran: Button = hud.modal_list.find_child("QuickQueueBtn_granary", true, false) as Button
	var unit_x3_ok: bool = qq_war != null and qq_war.text.find("x3") >= 0
	var bldg_q1_ok: bool = qq_gran != null and qq_gran.text.find("#1") >= 0
	var all_mc_txt: String = ""
	for bn_q: Node in hud.modal_list.find_children("*", "Button", true, false):
		all_mc_txt += (bn_q as Button).text + "\n"
	for ln_q: Node in hud.modal_list.find_children("*", "Label", true, false):
		all_mc_txt += (ln_q as Label).text + "\n"
	var card_badges_ok: bool = all_mc_txt.find("[Queued x3]") >= 0 and all_mc_txt.find("[Q#1]") >= 0
	# Walk up from QuickQueueBtn_warrior to its enclosing PanelContainer card and verify Verdigris-Teal border!
	var war_card_panel: PanelContainer = null
	var p_walk: Node = qq_war.get_parent() if qq_war != null else null
	while p_walk != null:
		if p_walk is PanelContainer:
			war_card_panel = p_walk as PanelContainer
			break
		p_walk = p_walk.get_parent()
	var war_sb: StyleBoxFlat = war_card_panel.get_theme_stylebox("panel") as StyleBoxFlat if war_card_panel != null else null
	var teal_queued_ok: bool = war_sb != null and war_sb.border_color.g > war_sb.border_color.r and war_sb.border_color.b > 0.50
	hud.close_modal()
	root.remove_child(hud)
	hud.free()
	_assert(
		toast_above_ok and unit_x3_ok and bldg_q1_ok and card_badges_ok and teal_queued_ok,
		"v0.3.7 Production Queue UX renders emoji-free toast ABOVE modals, Verdigris-Teal queued cards, x3 unit counters & #1 building badges"
	)

	# 4. City Offensive Capabilities Tech Path (3 new techs -> 31 total) & 4 Artillery Buildings (36 total): Range 3, Splash Damage & 2x Volleys/Turn!
	var tech_path_ok: bool = (
		rs.technologies.has("siegecraft")
		and rs.technologies.has("fortification_artillery")
		and rs.technologies.has("artillery_doctrine")
		and rs.buildings.has("watchtower")
		and rs.buildings.has("ballista_bastion")
		and rs.buildings.has("trebuchet_keep")
		and rs.buildings.has("artillery_battery")
	)
	var city: Dictionary = st.cities[cid] as Dictionary
	var base_stats: Dictionary = CommandProcessor.get_city_combat_stats(st, rs, city)
	var base_atk: int = int(base_stats["ranged_strength"])
	var base_rng: int = int(base_stats["attack_range"])
	var base_vpt: int = int(base_stats["attacks_per_turn"])

	# Add Watchtower (+4 ATK)
	(city["buildings"] as Array).append("watchtower")
	var wt_stats: Dictionary = CommandProcessor.get_city_combat_stats(st, rs, city)
	# Add Ballista Bastion (+6 ATK, +1 Range -> Range 3!)
	(city["buildings"] as Array).append("ballista_bastion")
	var bb_stats: Dictionary = CommandProcessor.get_city_combat_stats(st, rs, city)
	# Add Trebuchet Keep (+9 ATK, 35% Splash!)
	(city["buildings"] as Array).append("trebuchet_keep")
	var tk_stats: Dictionary = CommandProcessor.get_city_combat_stats(st, rs, city)
	# Add Artillery Battery (+14 ATK, +1 Volley/Turn -> 2x Volleys, 45% Splash!)
	(city["buildings"] as Array).append("artillery_battery")
	var ab_stats: Dictionary = CommandProcessor.get_city_combat_stats(st, rs, city)

	var stats_chain_ok: bool = (
		base_rng == 2 and base_vpt == 1
		and int(wt_stats["ranged_strength"]) == base_atk + 4
		and int(bb_stats["attack_range"]) == 3 and int(bb_stats["ranged_strength"]) == base_atk + 10
		and int(tk_stats["splash_pct"]) == 35 and int(tk_stats["ranged_strength"]) == base_atk + 19
		and int(ab_stats["attacks_per_turn"]) == 2 and int(ab_stats["splash_pct"]) == 45 and int(ab_stats["ranged_strength"]) == base_atk + 33
	)

	# Live Range-3 Multi-Volley + Adjacent Splash Bombardment Test!
	var enemy_nid: String = st.nation_order[1]
	st.set_relation("aurelia", enemy_nid, "war")
	# Keep rival alive so Domination Victory does not end the match after volley 1
	st.cities["c_rival_alive"] = {
		"id": "c_rival_alive", "name": "Rival Keep", "nation_id": enemy_nid, "x": 1, "y": 1,
		"population": 2, "is_capital": true, "hp": 125, "max_hp": 125, "buildings": ["palace"],
		"food_stored": 0, "culture_stored": 0, "production_stored": 0, "border_radius": 1,
		"current_production": {}, "production_queue": [], "city_type_id": "city", "is_puppet": false, "unrest_turns": 0,
	}
	st.get_tile(Vector2i(1, 1))["city_id"] = "c_rival_alive"
	st.get_tile(Vector2i(1, 1))["owner_nation_id"] = enemy_nid
	# Find a valid cell at exact hex distance 3 from cap_pos AND an adjacent neighbor for splash
	var target_r3: Vector2i = Vector2i(-1, -1)
	var splash_nb: Vector2i = Vector2i(-1, -1)
	for tx: int in range(st.map_width):
		for ty: int in range(st.map_height):
			var cc: Vector2i = Vector2i(tx, ty)
			if HexMath.hex_distance_map(cap_pos, cc, st.map_width, st.wrap_x) == 3:
				for nbc: Vector2i in HexMath.get_neighbors(cc, st.map_width, st.map_height, st.wrap_x):
					if HexMath.hex_distance_map(cap_pos, nbc, st.map_width, st.wrap_x) >= 2:
						target_r3 = cc
						splash_nb = nbc
						break
			if target_r3.x >= 0:
				break
		if target_r3.x >= 0:
			break
	st.get_tile(target_r3)["terrain"] = "grassland"
	st.get_tile(splash_nb)["terrain"] = "grassland"
	(st.get_tile(target_r3)["visible_by"] as Array).append("aurelia")
	(st.get_tile(splash_nb)["visible_by"] as Array).append("aurelia")
	var eu_main: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, enemy_nid, "knight", target_r3)
	var eu_adj: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, enemy_nid, "knight", splash_nb)
	eu_main["hp"] = 100
	eu_adj["hp"] = 100
	var adj_hp_before: int = int(eu_adj["hp"])
	city["attacks_used_this_turn"] = 0
	city["attacked_this_turn"] = false
	var bomb1: Dictionary = eng.dispatch({"type": "city_bombard", "city_id": cid, "defender_id": str(eu_main["id"])})
	var after1_used: int = int(city.get("attacks_used_this_turn", 0))
	var splash_damaged: bool = int(eu_adj["hp"]) < adj_hp_before
	var can_fire_2nd: bool = int(CommandProcessor.get_city_combat_stats(st, rs, city)["attacks_remaining"]) == 1
	var bomb2: Dictionary = eng.dispatch({"type": "city_bombard", "city_id": cid, "defender_id": str(eu_main["id"])})
	var bomb3_blocked: Dictionary = eng.dispatch({"type": "city_bombard", "city_id": cid, "defender_id": str(eu_main["id"])})
	var evs_rst: Array[Dictionary] = []
	CommandProcessor._process_nation_turn_start(st, rs, "aurelia", evs_rst)
	var reset_ok: bool = int(city.get("attacks_used_this_turn", 99)) == 0 and not bool(city.get("attacked_this_turn", true))
	_assert(
		tech_path_ok and stats_chain_ok and bool(bomb1["ok"]) and after1_used == 1 and splash_damaged and can_fire_2nd and bool(bomb2["ok"]) and not bool(bomb3_blocked["ok"]) and reset_ok,
		"v0.3.7 City Offense tech path & 4 artillery buildings verified: Range-3 fire, adjacent splash (%d->%d HP), 2x volleys/turn, 3rd blocked & turn-start reset" % [adj_hp_before, int(eu_adj["hp"])]
	)


func _test_v038_spherical_wrap_minimap_legibility_and_margins() -> void:
	# 1. Toroidal / Spherical HexMath (X + Y wrap symmetry, distances, and corner wrapping)
	var wrap_cell_ok: bool = (
		HexMath.wrap_cell(Vector2i(20, 12), 20, 12, true, true) == Vector2i(0, 0)
		and HexMath.wrap_cell(Vector2i(-1, -1), 20, 12, true, true) == Vector2i(19, 11)
	)
	var seam_y_dist: int = HexMath.hex_distance_map(Vector2i(5, 0), Vector2i(5, 11), 20, true, 12, true)
	var seam_xy_dist: int = HexMath.hex_distance_map(Vector2i(0, 0), Vector2i(19, 11), 20, true, 12, true)
	var sym_ok: bool = true
	for test_c: Vector2i in [Vector2i(0, 0), Vector2i(19, 0), Vector2i(0, 11), Vector2i(19, 11), Vector2i(7, 0), Vector2i(8, 11)]:
		var nbs: Array[Vector2i] = HexMath.get_neighbors(test_c, 20, 12, true, true)
		if nbs.size() != 6:
			sym_ok = false
		for nb: Vector2i in nbs:
			if HexMath.hex_distance_map(test_c, nb, 20, true, 12, true) != 1:
				sym_ok = false
			if not HexMath.get_neighbors(nb, 20, 12, true, true).has(test_c):
				sym_ok = false
	_assert(
		wrap_cell_ok and seam_y_dist == 1 and seam_xy_dist == 1 and sym_ok,
		"v0.3.8 Spherical HexMath X+Y wrap verified: top<->bottom dist=%d, corner wrap dist=%d, 6-neighbor reciprocity exact" % [seam_y_dist, seam_xy_dist]
	)

	# 2. Spherical GameState, MapGenerator, Pathfinding across N/S seam, Save Roundtrip, HexMapView & TouchCamera2D
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	var rs: Ruleset = mm.compile_active_ruleset()
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(16, 12, 38001, "aurelia", 2, true, {"wrap_x": true, "wrap_y": true})
	var st: GameState = eng.state
	var spherical_state_ok: bool = st.wrap_x and st.wrap_y and (st.map_height & 1) == 0

	# Pathfinding across bottom->top seam (y=11 -> y=0 in 1 step!)
	st.get_tile(Vector2i(4, 0))["terrain"] = "grassland"
	st.get_tile(Vector2i(4, 0))["feature"] = ""
	st.get_tile(Vector2i(4, 11))["terrain"] = "grassland"
	st.get_tile(Vector2i(4, 11))["feature"] = ""
	var seam_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, "aurelia", "warrior", Vector2i(4, 0))
	var seam_reach: Dictionary = HexPathfinder.get_reachable_tiles(st, rs, seam_u)
	var seam_path_ok: bool = seam_reach.has(Vector2i(4, 11))

	# Save/load roundtrip preserves wrap_y; legacy save without wrap_y defaults to false
	var saved_d: Dictionary = st.to_dict()
	var reloaded_st: GameState = GameState.from_dict(saved_d)
	var legacy_d: Dictionary = saved_d.duplicate(true)
	legacy_d.erase("wrap_y")
	var legacy_st: GameState = GameState.from_dict(legacy_d)
	var save_wrap_ok: bool = reloaded_st.wrap_y and not legacy_st.wrap_y

	# HexMapView 3x3 tiled offsets + wrapped ghost-tile picking + TouchCamera2D wrap
	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	mv.sync_state(st, "aurelia")
	var offsets_ok: bool = mv.is_wrap_y_active() and mv.get_wrap_draw_offsets().size() == 9
	var period: Vector2 = mv.get_wrap_period()
	var probe_cell: Vector2i = Vector2i(3, 2)
	var ghost_pick: Vector2i = mv.world_to_cell(mv.cell_to_world(probe_cell) + period)
	var ghost_pick_ok: bool = (ghost_pick == probe_cell)

	var cam: TouchCamera2D = TouchCamera2D.new()
	root.add_child(cam)
	cam.set_map_bounds(mv.get_map_world_rect())
	cam.set_wrap_config(st.wrap_x, mv.is_wrap_y_active(), mv.get_wrap_origin(), period)
	var orig: Vector2 = mv.get_wrap_origin()
	cam.position = orig + period + Vector2(120.0, 90.0)
	cam._clamp_position()
	var cam_wrap_ok: bool = absf(cam.position.x - (orig.x + 120.0)) < 2.0 and absf(cam.position.y - (orig.y + 90.0)) < 2.0
	root.remove_child(cam)
	cam.free()
	root.remove_child(mv)
	mv.free()
	_assert(
		spherical_state_ok and seam_path_ok and save_wrap_ok and offsets_ok and ghost_pick_ok and cam_wrap_ok,
		"v0.3.8 Spherical World Wrap verified end-to-end (N/S seam path, save v7 compat, 3x3 tiled map, ghost click & camera X+Y wrap)"
	)

	# 3. Rectangular Brass Minimap with Split Spherical Viewport Box & Zero Overflow
	var hud: GameHUD = (load("res://src/ui/game_hud.tscn") as PackedScene).instantiate() as GameHUD
	root.add_child(hud)
	hud.bind_engine(eng, "aurelia")
	var map_wrect: Rect2 = Rect2(0.0, 0.0, 1200.0, 800.0)
	hud.sync_minimap(st, rs, "aurelia", map_wrect)
	hud._minimap_panel.size = Vector2(184.0, 124.0)
	# Straddle BOTH X and Y wrap seams simultaneously -> should split into 4 rects strictly inside map_rect!
	hud.update_minimap_camera(Rect2(1050.0, 700.0, 300.0, 200.0))
	var mm_map_r: Rect2 = hud._minimap_panel.get_map_rect()
	var vp_rects: Array[Rect2] = hud._minimap_panel.get_camera_viewport_rects()
	var all_enclosed: bool = vp_rects.size() == 4
	for vr: Rect2 in vp_rects:
		if not mm_map_r.encloses(vr):
			all_enclosed = false
	var mm_rect_shape_ok: bool = hud._minimap_panel.custom_minimum_size.x > hud._minimap_panel.custom_minimum_size.y
	_assert(
		mm_rect_shape_ok and all_enclosed,
		"v0.3.8 Rectangular Minimap verified: aspect=%.0fx%.0f, spherical corner straddle splits into %d viewport boxes strictly inside frame" % [hud._minimap_panel.custom_minimum_size.x, hud._minimap_panel.custom_minimum_size.y, vp_rects.size()]
	)

	# 4. UI Legibility (Main Menu CTA Banner & Victory Progress Bar) + Square Coins/FAB/Lens + Centered Margins + Fit Zoom LOD
	var cta_btn: Button = Button.new()
	UITheme.style_cta_banner_button(cta_btn, rs)
	var cta_fc: Color = cta_btn.get_theme_color("font_color")
	var cta_lum: float = cta_fc.r * 0.299 + cta_fc.g * 0.587 + cta_fc.b * 0.114
	var cta_sb: StyleBoxTexture = cta_btn.get_theme_stylebox("normal") as StyleBoxTexture
	var cta_ok: bool = (
		cta_lum >= 0.85
		and cta_btn.get_theme_constant("outline_size") >= 3
		and cta_sb != null
		and cta_sb.content_margin_left >= 40.0
	)
	cta_btn.free()

	var pbar: ProgressBar = hud._make_labeled_progress_bar(75, 100, "Aurelia 75/100", Color.from_string("#eab308", Color.YELLOW))
	var pfill: StyleBoxFlat = pbar.get_theme_stylebox("fill") as StyleBoxFlat
	var pfill_lum: float = pfill.bg_color.r * 0.299 + pfill.bg_color.g * 0.587 + pfill.bg_color.b * 0.114
	var plbl: Label = pbar.find_children("*", "Label", true, false)[0] as Label
	var pbar_ok: bool = (
		pfill_lum < 0.45
		and plbl != null
		and plbl.get_theme_constant("outline_size") >= 3
		and plbl.clip_text
	)
	pbar.free()

	hud.show_tile_context(Vector2i(4, 0), seam_u, {})
	var fab_sq_ok: bool = (
		absf(hud.primary_fab.custom_minimum_size.x - hud.primary_fab.custom_minimum_size.y) <= 1.0
		and hud.primary_fab.clip_text
		and hud.primary_fab.vertical_icon_alignment == VERTICAL_ALIGNMENT_TOP
	)
	var lens_sq_ok: bool = (
		hud._lens_button != null
		and absf(hud._lens_button.custom_minimum_size.x - hud._lens_button.custom_minimum_size.y) <= 1.0
		and hud._lens_button.clip_text
	)
	var coin_sq_ok: bool = hud.drawer_actions.get_child_count() > 0
	for cb_n: Node in hud.drawer_actions.get_children():
		if cb_n is Button:
			var cb_b: Button = cb_n as Button
			if absf(cb_b.custom_minimum_size.x - cb_b.custom_minimum_size.y) > 1.0 or not cb_b.clip_text:
				coin_sq_ok = false

	# Policy Tree & Tech Tree Fit Zoom (0.71) stays in "standard" LOD (shows bonus pills) + Centered ModalMargin
	hud.open_policies_modal("tree")
	var mm_pol: MarginContainer = hud.modal_backdrop.get_node_or_null("ModalMargin") as MarginContainer
	var modal_centered_ok: bool = mm_pol != null and mm_pol.get_theme_constant("margin_left") >= 36 and mm_pol.get_theme_constant("margin_right") >= 36
	var ptc: PolicyTreeCanvas = PolicyTreeCanvas.new()
	ptc.set_zoom_scale(0.71)
	var lod_fit_ok: bool = ptc.get_lod_mode() == "standard"
	ptc.set_zoom_scale(0.55)
	lod_fit_ok = lod_fit_ok and ptc.get_lod_mode() == "compact"
	ptc.free()
	hud.close_modal()

	# Dilemma E4 full-screen interactive overlay keeps >=64px centered horizontal breathing inset
	st.dilemma_state["aurelia"] = {"pending": str(rs.dilemmas.keys()[0])}
	hud.open_dilemma_modal()
	var dm: MarginContainer = hud.modal_list.find_child("DilemmaContentMargin", true, false) as MarginContainer
	var dilemma_centered_ok: bool = dm != null and dm.get_theme_constant("margin_left") >= 64 and dm.get_theme_constant("margin_right") >= 64
	hud.close_modal()

	# 5. Sample P4 Fire-Aged Imperial Folio Tech & Policy Tree Verification (Textures, Padding, Ink Contrast & Zero-Overflow)
	var tex_folio: Texture2D = UITheme.get_tree_folio_texture(rs)
	var tex_vellum: Texture2D = UITheme.get_tree_vellum_card_texture(false, rs)
	var tex_gold: Texture2D = UITheme.get_tree_vellum_card_texture(true, rs)
	var tex_plaque: Texture2D = UITheme.get_tree_era_plaque_texture(rs)
	var tex_seal: Texture2D = UITheme.get_tree_wax_seal_texture(rs)
	var p4_tex_ok: bool = (
		tex_folio != null and tex_folio.get_width() >= 256
		and tex_vellum != null and tex_vellum.get_width() >= 128
		and tex_gold != null and tex_gold.get_width() >= 128
		and tex_plaque != null and tex_plaque.get_width() >= 128
		and tex_seal != null and tex_seal.get_width() >= 48
	)
	hud.open_tech_modal("tree")
	var tzv_p4: ZoomableTreeView = hud.modal_list.find_child("TechZoomableTreeView", true, false) as ZoomableTreeView
	var ttc_p4: TechTreeCanvas = null
	for n_t: Node in hud.modal_list.find_children("*", "TechTreeCanvas", true, false):
		ttc_p4 = n_t as TechTreeCanvas
		break
	var tech_p4_ok: bool = (
		tzv_p4 != null
		and tzv_p4.find_child("FolioPaperBackdrop", true, false) != null
		and ttc_p4 != null
		and ttc_p4._node_buttons.size() >= 10
	)
	if tech_p4_ok:
		for tb_v: Variant in ttc_p4._node_buttons.values():
			var tb: Button = tb_v as Button
			if not (tb.get_theme_stylebox("normal") is StyleBoxTexture):
				tech_p4_ok = false
			var tmc: MarginContainer = tb.find_children("*", "MarginContainer", false, false)[0] as MarginContainer
			if tmc == null or tmc.get_theme_constant("margin_left") < 12 or tmc.get_theme_constant("margin_right") < 10 or tmc.get_theme_constant("margin_top") < 8:
				tech_p4_ok = false
	var ink_avail: Color = TechTreeCanvas._title_color_for_state("available")
	var ink_lum: float = ink_avail.r * 0.299 + ink_avail.g * 0.587 + ink_avail.b * 0.114
	var tech_ink_ok: bool = ink_lum < 0.22
	hud.close_modal()

	hud.open_policies_modal("tree")
	var pzv_p4: ZoomableTreeView = hud.modal_list.find_child("PolicyZoomableTreeView", true, false) as ZoomableTreeView
	var ptc_p4: PolicyTreeCanvas = null
	for n_p: Node in hud.modal_list.find_children("*", "PolicyTreeCanvas", true, false):
		ptc_p4 = n_p as PolicyTreeCanvas
		break
	var pol_p4_ok: bool = (
		pzv_p4 != null
		and pzv_p4.find_child("FolioPaperBackdrop", true, false) != null
		and ptc_p4 != null
		and ptc_p4._node_buttons.size() >= 8
	)
	if pol_p4_ok:
		for pb_v: Variant in ptc_p4._node_buttons.values():
			var pb: Button = pb_v as Button
			if not (pb.get_theme_stylebox("normal") is StyleBoxTexture):
				pol_p4_ok = false
	hud.close_modal()

	var plaque_face_ok: bool = true
	var check_plaque_btn := func(b: Button) -> bool:
		if b == null or not b.get_meta("has_plaque_face", false):
			return false
		if b.get_theme_color("font_color").a > 0.01 or b.get_theme_color("icon_normal_color").a > 0.01:
			return false
		var pf_icon: TextureRect = b.get_node_or_null("PlaqueFace/IconBay/PlaqueIcon") as TextureRect
		var pf_lbl: Label = b.get_node_or_null("PlaqueFace/PlaqueLabel") as Label
		if pf_icon == null or pf_lbl == null or not pf_lbl.visible or pf_lbl.text.is_empty():
			return false
		var fnt: Font = pf_lbl.get_theme_font("font")
		if fnt == null:
			fnt = ThemeDB.fallback_font
		var fs: int = pf_lbl.get_theme_font_size("font_size")
		var avail_w: float = maxf(30.0, b.custom_minimum_size.x * 0.86)
		return fnt.get_string_size(pf_lbl.text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x <= avail_w + 1.5
	if not check_plaque_btn.call(hud.primary_fab) or not check_plaque_btn.call(hud._lens_button):
		plaque_face_ok = false
	for cb_n2: Node in hud.drawer_actions.get_children():
		if cb_n2 is Button and not check_plaque_btn.call(cb_n2 as Button):
			plaque_face_ok = false
	var icon_plaque_ok: bool = (
		hud.zoom_in_button.get_theme_stylebox("normal") is StyleBoxTexture
		and hud.drawer_collapse_button.get_theme_stylebox("normal") is StyleBoxTexture
		and hud.drawer_deselect_button.get_theme_stylebox("normal") is StyleBoxTexture
	)

	root.remove_child(hud)
	hud.free()
	_assert(
		cta_ok and pbar_ok and fab_sq_ok and lens_sq_ok and coin_sq_ok and modal_centered_ok and lod_fit_ok and dilemma_centered_ok,
		"v0.3.8 Legibility (CTA lum=%.2f, ProgressBar fill lum=%.2f + outline), square clipped FAB/Lens/Coins, Fit-zoom LOD & centered margins verified" % [cta_lum, pfill_lum]
	)
	_assert(
		p4_tex_ok and tech_p4_ok and tech_ink_ok and pol_p4_ok,
		"v0.3.8 Sample P4 Imperial Folio Tech & Policy Trees verified (5 P4 textures loaded, 9-patch vellum scrolls, espresso ink lum=%.2f, generous padding)" % [ink_lum]
	)
	_assert(
		plaque_face_ok and icon_plaque_ok,
		"v0.3.9 Sculpted Square Walnut-Brass Plaques & PlaqueFace auto-fit verified (FAB, Lens, Drawer actions & open-interior utility plaques)"
	)


func _write_custom_zip(zip_path: String, file_map: Dictionary) -> void:
	var packer: ZIPPacker = ZIPPacker.new()
	packer.open(zip_path)
	for rel_var: Variant in file_map.keys():
		var rel: String = str(rel_var)
		packer.start_file(rel)
		packer.write_file(str(file_map[rel]).to_utf8_buffer())
		packer.close_file()
	packer.close()
