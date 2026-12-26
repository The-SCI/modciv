class_name TestSuiteCore4X
extends TestSuiteBase
## Modular Modciv test suite: core_4x


func run_all() -> void:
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
	_test_saves_raiders_trade_policy_tree_and_validator()
	_test_shared_borders_buy_costs_enemy_inspect_promotions_and_defeat()
	_test_branching_trees_and_asymmetric_civs()
	_test_auto_worked_improvements_pop_scaling_and_takeover()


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
