class_name TestSuiteV041Features
extends TestSuiteBase
## Modular Modciv test suite: v0.4.1-beta features
## - Pillar 1: Cartographer modal unification, path turn badges, siege plumes & hit-flash
## - Pillar 2: Wartime caravan raiding, Royal Covert Ops, Council of Sovereigns & Global Crises
## - Pillar 3: Compact RLE turn history, Post-Match Graphs & Timelapse, Persistent Hall of Fame
## - Pillar 4: 4 Curated Scenarios (incl. Total Conversion safety) & Custom Civilization Studio


func run_all() -> void:
	_test_v041_cartographer_cards_path_badges_and_siege_vfx()
	_test_v041_caravan_raiding_covert_ops_and_council_crises()
	_test_v041_chronicle_graphs_timelapse_and_hall_of_fame()
	_test_v041_scenarios_and_custom_civ_studio()
	_test_v042_auto_explore_wrap_and_atlas_fixes()
	_test_v043_android_saf_zip_import_and_loading_overlay()
	_test_v044_wrapping_player_only_and_infinite_charges()
	_test_v045_hero_overlay_modal_width_and_perf()


func _test_v041_cartographer_cards_path_badges_and_siege_vfx() -> void:
	# 1. Warm Cartographer card stylebox clamps cold slate-blue tones cleanly
	var warm_sb: StyleBoxFlat = UITheme.make_cartographer_card_stylebox(Color(0.08, 0.14, 0.28, 0.95), Color(0.92, 0.74, 0.26, 0.90))
	_assert(
		warm_sb.bg_color.r >= warm_sb.bg_color.b and warm_sb.border_width_left >= 2,
		"v0.4.1 Cartographer modal card clamps cold blue into warm walnut (r=%.2f >= b=%.2f) with brass accent spine" % [warm_sb.bg_color.r, warm_sb.bg_color.b]
	)

	# 2. HexMapView path turn badges, siege city caching & defender hit-flash tracking
	var rs: Ruleset = _make_base_ruleset("v041_map")
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(16, 12, 4101, "aurelia", 2, true)
	var st: GameState = eng.state
	var hid: String = st.nation_order[0]
	var rival_id: String = st.nation_order[1]
	for u: Dictionary in st.get_nation_units(hid):
		if str(u.get("type_id", "")) == "settler":
			CommandProcessor.execute(st, rs, {"type": "found_city", "unit_id": str(u["id"])})
			break
	var city: Dictionary = st.get_nation_cities(hid)[0]
	var ccell: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
	city["hp"] = int(int(city.get("max_hp", 100)) * 0.45)

	# Clear a 4-hex land corridor for deterministic multi-turn path badge calculation
	var path: Array[Vector2i] = []
	for step: int in range(1, 5):
		var c: Vector2i = Vector2i((ccell.x + step) % st.map_width, ccell.y)
		st.get_tile(c)["terrain"] = "grassland"
		st.get_tile(c)["feature"] = ""
		path.append(c)
	var u_march: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, hid, "warrior", ccell)
	u_march["moves_left"] = 2.0
	var badges: Array[Dictionary] = HexMapView.compute_path_turn_badges(st, rs, u_march, path)
	_assert(
		badges.size() >= 2 and int(badges[0]["turn"]) == 1 and int(badges[1]["turn"]) == 2,
		"v0.4.1 Multi-turn waypoint path computes sequential Turn badges (1, 2, ...; count=%d)" % badges.size()
	)

	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	mv.sync_state(st, hid)
	_assert(
		mv._cached_siege_cities.size() >= 1 and float(mv._cached_siege_cities[0].get("severity", 0.0)) > 0.2,
		"v0.4.1 HexMapView caches damaged/besieged visible cities for burning smoke & ember siege plumes"
	)

	var def_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, rival_id, "spearman", path[0])
	mv.sync_state(st, hid)
	mv.play_unit_attack_animation(str(u_march["id"]), ccell, path[0], str(def_u["id"]), true, "catapult", hid, false)
	_assert(
		mv._defender_hit_flashes.has(str(def_u["id"])) and mv._impact_bursts.size() >= 1,
		"v0.4.1 Combat attack registers defender hit-flash and impact burst shockwave"
	)
	root.remove_child(mv)
	mv.queue_free()


func _test_v041_caravan_raiding_covert_ops_and_council_crises() -> void:
	var rs: Ruleset = _make_base_ruleset("v041_depth")
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(16, 12, 4102, "aurelia", 2, true)
	var st: GameState = eng.state
	var hid: String = st.nation_order[0]
	var rid: String = st.nation_order[1]
	st.mark_met(hid, rid)

	# Found capitals for both nations
	for n_i: int in range(2):
		st.active_nation_index = n_i
		var nid: String = st.nation_order[n_i]
		for u: Dictionary in st.get_nation_units(nid):
			if str(u.get("type_id", "")) == "settler":
				CommandProcessor.execute(st, rs, {"type": "found_city", "unit_id": str(u["id"])})
				break
	st.active_nation_index = 0
	var r_city: Dictionary = st.get_nation_cities(rid)[0]
	var r_pos: Vector2i = Vector2i(int(r_city["x"]), int(r_city["y"]))
	var adj: Array[Vector2i] = HexMath.get_neighbors(r_pos, st.map_width, st.map_height, st.wrap_x, st.wrap_y)
	var caravan_cell: Vector2i = adj[0]
	st.get_tile(caravan_cell)["terrain"] = "grassland"
	st.get_tile(caravan_cell)["feature"] = ""

	# 1. Wartime Caravan Raiding (blocked at peace, succeeds at war!)
	st.trade_routes.append({
		"id": "tr_test_1",
		"owner_nation_id": rid,
		"from_city_id": str(r_city["id"]),
		"to_city_id": str(r_city["id"]),
		"is_domestic": true,
		"turns_left": 15,
		"caravan_x": caravan_cell.x,
		"caravan_y": caravan_cell.y,
		"caravan_step": 0,
		"caravan_dir": 1,
	})
	var raider: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, hid, "horseman", caravan_cell)
	raider["hp"] = 80
	var peace_plunder: Array[Dictionary] = EspionageCouncilProcessor.get_plunderable_routes_for_unit(st, rs, raider)
	_assert(peace_plunder.is_empty(), "v0.4.1 Caravan raiding blocked while at peace with route owner")

	st.set_relation(hid, rid, "war")
	var war_plunder: Array[Dictionary] = EspionageCouncilProcessor.get_plunderable_routes_for_unit(st, rs, raider)
	var gold_before: int = int((st.nations[hid] as Dictionary).get("treasury", 0))
	var raid_res: Dictionary = CommandProcessor.execute(st, rs, {
		"type": "plunder_trade_route",
		"unit_id": str(raider["id"]),
		"route_id": "tr_test_1",
	})
	var gold_after: int = int((st.nations[hid] as Dictionary).get("treasury", 0))
	_assert(
		not war_plunder.is_empty() and bool(raid_res.get("ok", false)) and gold_after > gold_before and int(raider["hp"]) == 90 and st.trade_routes.is_empty(),
		"v0.4.1 Wartime Caravan Raid grants Gold bounty (+%dG), heals +10 HP (80->%d), and removes route" % [gold_after - gold_before, int(raider["hp"])]
	)

	# 2. Royal Covert Ops (agent cap 1 -> 2 at 6 techs, Intel / Steal Eureka / Sabotage / Incite Unrest)
	var h_nation: Dictionary = st.nations[hid] as Dictionary
	var r_nation: Dictionary = st.nations[rid] as Dictionary
	var cap_early: int = EspionageCouncilProcessor.get_spy_cap(st, rs, hid)
	h_nation["unlocked_techs"] = ["agriculture", "mining", "pottery", "animal_husbandry", "archery", "writing"]
	var cap_late: int = EspionageCouncilProcessor.get_spy_cap(st, rs, hid)
	_assert(cap_early == 1 and cap_late == 2, "v0.4.1 Royal Agent cap scales from 1 -> 2 at 6 technologies (%d -> %d)" % [cap_early, cap_late])

	h_nation["treasury"] = 500
	var r_cid: String = str(r_city["id"])
	var def_normal: int = int(CommandProcessor.get_city_combat_stats(st, rs, r_city).get("defense", 10))
	var stab_normal: int = int(CommandProcessor.compute_city_stability(st, rs, r_city).get("score", 0))
	r_nation["unlocked_techs"] = ["agriculture", "sailing", "bronze_working", "masonry"]

	var dep_intel: Dictionary = CommandProcessor.execute(st, rs, {"type": "deploy_spy_mission", "target_nation_id": rid, "target_city_id": r_cid, "mission_type": "intel"})
	var dep_sab: Dictionary = CommandProcessor.execute(st, rs, {"type": "deploy_spy_mission", "target_nation_id": rid, "target_city_id": r_cid, "mission_type": "sabotage"})
	_assert(bool(dep_intel.get("ok", false)) and bool(dep_sab.get("ok", false)), "v0.4.1 Can deploy up to 2 Royal Agents concurrently on Covert Ops")

	# Fast-resolve both active missions
	for m: Dictionary in st.spy_missions:
		m["turns_left"] = 1
	var spy_evs: Array[Dictionary] = []
	EspionageCouncilProcessor.process_spy_missions_for_nation(st, rs, hid, spy_evs)
	var def_sab: int = int(CommandProcessor.get_city_combat_stats(st, rs, r_city).get("defense", 10))
	var intel_srcs: Array[Dictionary] = EspionageCouncilProcessor.get_intel_reveal_sources(st, hid)
	_assert(
		EspionageCouncilProcessor.is_city_sabotaged(st, r_cid) and def_sab < def_normal and not intel_srcs.is_empty(),
		"v0.4.1 Resolved Covert Ops apply Intel fog reveal (%d src) and Sabotage Defenses (%d -> %d DEF)" % [intel_srcs.size(), def_normal, def_sab]
	)

	# Deploy & resolve Incite Unrest + Steal Eureka
	var dep_unr: Dictionary = CommandProcessor.execute(st, rs, {"type": "deploy_spy_mission", "target_nation_id": rid, "target_city_id": r_cid, "mission_type": "incite_unrest"})
	var dep_eur: Dictionary = CommandProcessor.execute(st, rs, {"type": "deploy_spy_mission", "target_nation_id": rid, "target_city_id": r_cid, "mission_type": "steal_eureka"})
	for m2: Dictionary in st.spy_missions:
		m2["turns_left"] = 1
	EspionageCouncilProcessor.process_spy_missions_for_nation(st, rs, hid, spy_evs)
	var stab_unrest: int = int(CommandProcessor.compute_city_stability(st, rs, r_city).get("score", 0))
	var eureka_boosts: Array = h_nation.get("boosted_techs", []) as Array
	_assert(
		bool(dep_unr.get("ok", false)) and bool(dep_eur.get("ok", false)) and EspionageCouncilProcessor.get_city_spy_unrest_penalty(st, r_cid) == -3 and stab_unrest <= stab_normal - 3 and not eureka_boosts.is_empty(),
		"v0.4.1 Incite Unrest (-3 Stability: %d -> %d) and Steal Eureka (%d boost(s)) resolve cleanly" % [stab_normal, stab_unrest, eureka_boosts.size()]
	)

	# 3. Council of Sovereigns (Voting Power, Ballot, Resolution & Global Yield Modifier) + Turn 42+ Global Crisis
	h_nation["golden_age_turns"] = 5
	st.city_states["cs_test_vote"] = {"id": "cs_test_vote", "suzerain_id": hid, "annexed": false}
	var v_pow: int = EspionageCouncilProcessor.get_council_voting_power(st, hid)
	_assert(v_pow == 3, "v0.4.1 Council voting power = 1 base + 1 Suzerain CS + 1 Golden Age (= %d)" % v_pow)

	var c_evs: Array[Dictionary] = []
	EspionageCouncilProcessor.open_council_session(st, c_evs)
	var av: Dictionary = st.world_council.get("active_vote", {}) as Dictionary
	var opt0_id: String = str(((av.get("options", []) as Array)[0] as Dictionary)["id"])
	var vote_res: Dictionary = CommandProcessor.execute(st, rs, {"type": "cast_council_vote", "option_id": opt0_id})
	st.turn = int(av.get("deadline_turn", st.turn + 3))
	EspionageCouncilProcessor.process_world_council_and_crisis(st, rs, c_evs)
	var dec: Dictionary = st.world_council.get("active_decree", {}) as Dictionary
	var gmods: Dictionary = EspionageCouncilProcessor.get_active_global_yield_modifiers(st, rs)
	_assert(
		bool(vote_res.get("ok", false)) and not dec.is_empty() and str(dec.get("option_id", "")) == opt0_id and not gmods.is_empty(),
		"v0.4.1 Council of Sovereigns resolves ballot into active 12T global decree '%s'" % str(dec.get("title", ""))
	)

	# Trigger Turn 42+ Global Crisis & verify save/load serialization round-trip!
	st.turn = 44
	EspionageCouncilProcessor.process_world_council_and_crisis(st, rs, c_evs)
	var roundtrip: GameState = GameState.from_dict(st.to_dict())
	_assert(
		not st.active_crisis.is_empty() and str(roundtrip.active_crisis.get("id", "")) == str(st.active_crisis.get("id", "")) and (roundtrip.world_council.get("history", []) as Array).size() >= 1,
		"v0.4.1 Turn-42+ Global Crisis ('%s') & Council/Espionage state survive save/load round-trip" % str(st.active_crisis.get("title", ""))
	)


func _test_v041_chronicle_graphs_timelapse_and_hall_of_fame() -> void:
	var rs: Ruleset = _make_base_ruleset("v041_chronicle")
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(16, 12, 4103, "aurelia", 2, true)
	var st: GameState = eng.state
	var hid: String = st.nation_order[0]
	for u: Dictionary in st.get_nation_units(hid):
		if str(u.get("type_id", "")) == "settler":
			CommandProcessor.execute(st, rs, {"type": "found_city", "unit_id": str(u["id"])})
			break

	# 1. RLE border ownership encode/decode exact round-trip + turn_history recording
	var rle: Array = EspionageCouncilProcessor.encode_owner_rle(st)
	var decoded: PackedInt32Array = EspionageCouncilProcessor.decode_owner_rle(rle, st.map_width * st.map_height)
	var match_all: bool = decoded.size() == st.tiles.size()
	for i: int in range(mini(decoded.size(), st.tiles.size())):
		var own: String = str((st.tiles[i] as Dictionary).get("owner_nation_id", ""))
		var expected_idx: int = st.nation_order.find(own) if not own.is_empty() else -1
		if decoded[i] != expected_idx:
			match_all = false
			break
	st.turn = 2
	EspionageCouncilProcessor.record_turn_history_snapshot(st, rs, true)
	st.turn = 4
	EspionageCouncilProcessor.record_turn_history_snapshot(st, rs, true)
	_assert(
		match_all and st.turn_history.size() >= 3,
		"v0.4.1 Compact RLE border encoding round-trips %d tiles cleanly & records %d turn snapshots" % [st.tiles.size(), st.turn_history.size()]
	)

	# 2. CampaignChronicleView (Graphs + Timelapse) & 3-Tab Victory Modal
	var cv: CampaignChronicleView = CampaignChronicleView.new()
	cv.custom_minimum_size = Vector2(720, 300)
	cv.configure_from_state(st, rs, "graphs", "s")
	root.add_child(cv)
	cv.configure_from_state(st, rs, "timelapse", "s")
	cv.set_timelapse_frame(1)
	var spd_after: float = cv.cycle_speed()
	_assert(
		cv.history.size() >= 3 and cv.rle_frames.size() >= 3 and cv.frame_idx == 1 and spd_after >= 2.0,
		"v0.4.1 CampaignChronicleView configures Empire Graphs and interactive Border Timelapse cleanly"
	)
	root.remove_child(cv)
	cv.queue_free()

	# 3. Persistent Hall of Fame save/load/dedup & MainMenu Hall of Fame modal
	var app_st: Node = root.get_node_or_null("AppState")
	if app_st != null:
		var prev_hof: Array = (app_st.get("hall_of_fame") as Array).duplicate(true)
		var prev_loaded: bool = bool(app_st.get("_hall_of_fame_loaded"))
		var tmp_hof: String = "user://test_v041_hof_tmp.json"
		app_st.set("hall_of_fame", [] as Array[Dictionary])
		app_st.set("_hall_of_fame_loaded", true)
		st.winner_nation_id = hid
		st.victory_reason = "Domination Victory"
		var e1: Dictionary = app_st.call("record_hall_of_fame_entry", st, rs, hid, tmp_hof)
		var _e2: Dictionary = app_st.call("record_hall_of_fame_entry", st, rs, hid, tmp_hof) # duplicate sig -> dedup
		app_st.set("_hall_of_fame_loaded", false)
		var reloaded: Array = app_st.call("get_hall_of_fame", tmp_hof)
		var hsum: Dictionary = app_st.call("get_hall_of_fame_summary", tmp_hof)
		_assert(
			not e1.is_empty() and reloaded.size() == 1 and int(hsum["wins"]) == 1 and int(hsum["win_rate_pct"]) == 100 and int(hsum["fastest_win"]) == st.turn,
			"v0.4.1 Persistent Hall of Fame saves, reloads, deduplicates match_sig, and computes career stats"
		)
		# Restore AppState & clean temp file
		var restored: Array[Dictionary] = []
		for it: Variant in prev_hof:
			if it is Dictionary:
				restored.append((it as Dictionary).duplicate(true))
		app_st.set("hall_of_fame", restored)
		app_st.set("_hall_of_fame_loaded", prev_loaded)
		if FileAccess.file_exists(tmp_hof):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_hof))


func _test_v041_scenarios_and_custom_civ_studio() -> void:
	# 1. All 4 curated Scenarios initialize cleanly on base_empire
	var rs: Ruleset = _make_base_ruleset("v041_scen")
	var sc_list: Array[Dictionary] = ScenarioCatalog.get_all_scenarios()
	var all_scen_ok: bool = sc_list.size() == 4
	for sc: Dictionary in sc_list:
		var sid: String = str(sc["id"])
		var eng: SimulationEngine = SimulationEngine.new(rs)
		var cfg: Dictionary = ScenarioCatalog.build_match_config(sid)
		eng.new_game(int(sc["width"]), int(sc["height"]), 4110 + sc_list.find(sc), "aurelia", mini(2, int(sc["ai_count"])), true, cfg)
		var st: GameState = eng.state
		var hid: String = st.nation_order[0]
		if st.scenario_id != sid:
			all_scen_ok = false
		if bool(sc.get("prefound_capital", false)) and st.get_nation_cities(hid).is_empty():
			all_scen_ok = false
		if sid == "twilight_empires" and int(st.world_council.get("next_session_turn", 99)) != 6:
			all_scen_ok = false
		if sid == "golden_metropolis" and not st.is_twist_enabled("one_city"):
			all_scen_ok = false
	_assert(all_scen_ok, "v0.4.1 All 4 curated Scenarios (Archipelago, Iron Pass, Golden Metropolis, Twilight) initialize cleanly")

	# 2. Mod-Agnostic Scenario Safety on Total Conversion (example_star_frontiers)
	var sf_mm: ModManager = ModManager.new()
	sf_mm.refresh_mods("user://test_v041_empty_mods", "user://test_v041_sf_cfg.json")
	sf_mm.set_mod_enabled("example_star_frontiers", true)
	var sf_rs: Ruleset = sf_mm.compile_active_ruleset()
	var sf_eng: SimulationEngine = SimulationEngine.new(sf_rs)
	var sf_first_nid: String = str(sf_rs.nations.keys()[0])
	sf_eng.new_game(16, 12, 4120, sf_first_nid, 1, true, ScenarioCatalog.build_match_config("twilight_empires"))
	_assert(
		sf_eng.state != null and sf_eng.state.scenario_id == "twilight_empires" and sf_eng.state.get_nation_cities(sf_first_nid).size() >= 1,
		"v0.4.1 Scenarios run safely on Total Conversion rulesets (example_star_frontiers)"
	)
	if FileAccess.file_exists("user://test_v041_sf_cfg.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_v041_sf_cfg.json"))

	# 3. CustomCivBuilder writes a valid ModValidator-clean Extension mod that compiles cleanly into Ruleset
	var tmp_mods_dir: String = "user://test_v041_custom_civ_mods"
	var tmp_cfg_path: String = "user://test_v041_custom_civ_cfg.json"
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(tmp_mods_dir)):
		ModZipImporter.remove_directory_recursive(tmp_mods_dir)
	var bres: Dictionary = CustomCivBuilder.build_custom_civ_mod({
		"name": "Aetherium League",
		"leader": "Magister Cassian",
		"leader_title": "Keeper of the Astrolabe",
		"capital_name": "Aetheris",
		"color_id": "cobalt_sea",
		"personality_id": "visionary",
		"trait_id": "grand_scholars",
	}, rs, tmp_mods_dir)
	var built_ok: bool = bool(bres.get("ok", false))
	var custom_nid: String = str(bres.get("nation_id", ""))
	var custom_mid: String = str(bres.get("mod_id", ""))
	var compile_ok: bool = false
	if built_ok:
		var cmm: ModManager = ModManager.new()
		cmm.refresh_mods(tmp_mods_dir, tmp_cfg_path)
		cmm.set_mod_enabled(custom_mid, true)
		var compiled: Ruleset = cmm.compile_active_ruleset()
		var vcomp: Dictionary = ModValidator.validate_compiled_ruleset(compiled)
		compile_ok = compiled.nations.has(custom_nid) and (vcomp.get("errors", []) as Array).is_empty() and cmm.last_errors.is_empty()
	_assert(
		built_ok and compile_ok,
		"v0.4.1 CustomCivBuilder creates ModValidator-clean extension mod ('%s' -> nation '%s') & compiles with 0 errors" % [custom_mid, custom_nid]
	)

	# Cleanup temp mod dir & config
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(tmp_mods_dir)):
		ModZipImporter.remove_directory_recursive(tmp_mods_dir)
	if FileAccess.file_exists(tmp_cfg_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_cfg_path))


func _test_v042_auto_explore_wrap_and_atlas_fixes() -> void:
	var rs: Ruleset = _make_base_ruleset("v042_fixes")

	# 1. Multi-Unit Coordinated Auto-Explore: 2 & 3 explorers fan out in distinct directions instead of clumping!
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(24, 18, 4201, "aurelia", 1, true, {"wrap_x": true, "wrap_y": true})
	var st: GameState = eng.state
	var hid: String = st.nation_order[0]
	for t: Dictionary in st.tiles:
		t["terrain"] = "grassland"
		t["feature"] = ""
		t["ruin"] = ""
		t["raider_camp"] = false
		t["explored_by"] = []
		t["visible_by"] = []
	for uid_k: Variant in st.units.keys().duplicate():
		st.units.erase(uid_k)
	var origin: Vector2i = Vector2i(12, 9)
	# Keep a settler for each nation so TurnProcessor does not trigger Turn-1 zero-settler defeat!
	CommandProcessor.spawn_unit_instance(st, rs, hid, "settler", origin)
	if st.nation_order.size() > 1:
		CommandProcessor.spawn_unit_instance(st, rs, st.nation_order[1], "settler", Vector2i(0, 0))
	var sc1: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, hid, "scout", origin)
	var sc2: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, hid, "scout", origin)
	var sc3: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, hid, "scout", Vector2i(13, 9))
	CommandProcessor.recompute_visibility(st, rs, hid)

	var r1: Dictionary = eng.dispatch({"type": "set_unit_auto_explore", "unit_id": str(sc1["id"]), "enabled": true})
	var r2: Dictionary = eng.dispatch({"type": "set_unit_auto_explore", "unit_id": str(sc2["id"]), "enabled": true})
	var p1_t1: Vector2i = Vector2i(int(sc1["x"]), int(sc1["y"]))
	var p2_t1: Vector2i = Vector2i(int(sc2["x"]), int(sc2["y"]))
	var v1_t1: Vector2 = HexPathfinder._wrapped_hex_vec(origin, p1_t1, st.map_width, st.map_height, st.wrap_x, st.wrap_y)
	var v2_t1: Vector2 = HexPathfinder._wrapped_hex_vec(origin, p2_t1, st.map_width, st.map_height, st.wrap_x, st.wrap_y)
	var t1_dot: float = v1_t1.normalized().dot(v2_t1.normalized()) if (v1_t1.length() > 0.1 and v2_t1.length() > 0.1) else 1.0
	var r3: Dictionary = eng.dispatch({"type": "set_unit_auto_explore", "unit_id": str(sc3["id"]), "enabled": true})

	# Run 3 full turns so TurnProcessor coordinates all 3 explorers with shared claimed_targets!
	for _t: int in range(3):
		eng.dispatch({"type": "end_turn"})
		var guard: int = 0
		while st.get_active_nation_id() != hid and guard < 8:
			guard += 1
			eng.dispatch({"type": "end_turn"})

	var p1_end: Vector2i = Vector2i(int(sc1["x"]), int(sc1["y"]))
	var p2_end: Vector2i = Vector2i(int(sc2["x"]), int(sc2["y"]))
	var p3_end: Vector2i = Vector2i(int(sc3["x"]), int(sc3["y"]))
	var d12: int = HexMath.hex_distance_map(p1_end, p2_end, st.map_width, st.wrap_x, st.map_height, st.wrap_y)
	var d13: int = HexMath.hex_distance_map(p1_end, p3_end, st.map_width, st.wrap_x, st.map_height, st.wrap_y)
	var d23: int = HexMath.hex_distance_map(p2_end, p3_end, st.map_width, st.wrap_x, st.map_height, st.wrap_y)
	var avg_sep: float = float(d12 + d13 + d23) / 3.0
	var rt_st: GameState = GameState.from_dict(st.to_dict())
	var rt_u1: Dictionary = rt_st.units.get(str(sc1["id"]), {}) as Dictionary
	var goal_rt_ok: bool = (rt_u1.get("auto_explore_goal", []) as Array).size() == 2

	_assert(
		bool(r1.get("ok", false)) and bool(r2.get("ok", false)) and bool(r3.get("ok", false))
		and p1_t1 != p2_t1 and t1_dot < 0.25 and d12 >= 5 and avg_sep >= 5.0 and goal_rt_ok,
		"v0.4.2 Multi-unit Auto-Explore fans explorers out in distinct directions (T1 dot=%.2f, 3T sep d12=%d avg=%.1f, goal roundtrips)" % [t1_dot, d12, avg_sep]
	)

	# 2. 2D Power-Of-Two Terrain & Feature Atlases strictly <= 2048px (fixes Android >4096px GPU texture corruption!)
	var t_data: Dictionary = HexTilesetBuilder.build_terrain_tileset(rs)
	var f_data: Dictionary = HexTilesetBuilder.build_feature_tileset(rs)
	var t_sz: Vector2i = t_data.get("atlas_size", Vector2i.ZERO) as Vector2i
	var f_sz: Vector2i = f_data.get("atlas_size", Vector2i.ZERO) as Vector2i
	var t_pow2: bool = t_sz.x > 0 and (t_sz.x & (t_sz.x - 1)) == 0 and t_sz.y > 0 and (t_sz.y & (t_sz.y - 1)) == 0
	var f_pow2: bool = f_sz.x > 0 and (f_sz.x & (f_sz.x - 1)) == 0 and f_sz.y > 0 and (f_sz.y & (f_sz.y - 1)) == 0
	var t_ts: TileSet = t_data["tileset"] as TileSet
	var t_src: TileSetAtlasSource = t_ts.get_source(0) as TileSetAtlasSource
	var all_coords_valid: bool = true
	for k_v: Variant in (t_data["atlas_coords"] as Dictionary).keys():
		var tc: Vector2i = (t_data["atlas_coords"] as Dictionary)[k_v] as Vector2i
		if not t_src.has_tile(tc):
			all_coords_valid = false
			break
	_assert(
		t_pow2 and f_pow2 and t_sz.x <= 2048 and t_sz.y <= 2048 and f_sz.x <= 2048 and f_sz.y <= 2048 and all_coords_valid,
		"v0.4.2 2D POT tileset atlases stay <= 2048px for mobile GLES3 safety (terrain=%dx%d, feature=%dx%d)" % [t_sz.x, t_sz.y, f_sz.x, f_sz.y]
	)

	# 3. Spherical Wrap Seam Preservation, Batched Transition Meshes, Active Wrap Culling & Zero Territory Tint!
	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	# Seed diverse biomes + a city right on the X-wrap seam (x = W - 1) so borders & skirts cross the seam!
	st.get_tile(Vector2i(st.map_width - 1, 9))["terrain"] = "plains"
	st.get_tile(Vector2i(0, 9))["terrain"] = "coast"
	st.get_tile(Vector2i(st.map_width - 1, 9))["owner_nation_id"] = hid
	st.get_tile(Vector2i(0, 9))["owner_nation_id"] = hid
	for tile_all: Dictionary in st.tiles:
		tile_all["explored_by"] = [hid]
		tile_all["visible_by"] = [hid]
	mv.sync_state(st, hid)
	var period: Vector2 = mv.get_wrap_period()
	var orig: Vector2 = mv.get_wrap_origin()
	var full_offsets_9: bool = mv.get_wrap_draw_offsets().size() == 9
	# Center viewport sees 1 wrap copy; seam viewport sees 2 wrap copies; corner sees 4!
	mv.set_visible_world_rect(Rect2(orig + period * 0.5 - Vector2(300, 200), Vector2(600, 400)))
	var center_vis_n: int = mv.get_active_wrap_draw_offsets().size()
	mv.set_visible_world_rect(Rect2(orig + Vector2(period.x - 100.0, period.y * 0.5 - 200.0), Vector2(400, 400)))
	var xseam_vis_n: int = mv.get_active_wrap_draw_offsets().size()
	mv.set_visible_world_rect(Rect2(orig + Vector2(period.x - 100.0, period.y - 100.0), Vector2(400, 400)))
	var corner_vis_n: int = mv.get_active_wrap_draw_offsets().size()

	var mv_src: String = FileAccess.get_file_as_string("res://src/render/hex_map_view.gd")
	var no_territory_tint: bool = mv_src.find("var fill_alpha: float") < 0
	var strip_fn_idx: int = mv_src.find("static func _draw_textured_strip(")
	var skirt_fn_end: int = mv_src.find("static func _draw_hex_fill(", strip_fn_idx)
	var strip_block: String = mv_src.substr(strip_fn_idx, skirt_fn_end - strip_fn_idx) if (strip_fn_idx >= 0 and skirt_fn_end > strip_fn_idx) else ""
	var no_transform_clobber: bool = (not strip_block.is_empty()) and (strip_block.find("canvas.draw_set_transform") < 0)

	_assert(
		full_offsets_9 and center_vis_n == 1 and xseam_vis_n == 2 and corner_vis_n == 4
		and not mv._cached_transition_meshes.is_empty() and not mv._cached_grid_lines.is_empty()
		and no_territory_tint and no_transform_clobber,
		"v0.4.2 Batched wrap rendering preserves seams (vis=%d/%d/%d, meshes=%d), removes territory tint, and eliminates nested draw_set_transform clobbering" % [center_vis_n, xseam_vis_n, corner_vis_n, mv._cached_transition_meshes.size()]
	)
	root.remove_child(mv)
	mv.queue_free()


func _test_v043_android_saf_zip_import_and_loading_overlay() -> void:
	# 1. Android SAF URI detection
	var saf_ok: bool = ModZipImporter.is_content_uri("content://com.android.providers.downloads.documents/document/raw%3A%2FDownload%2Fmodern_industrial_pack.zip")
	var file_uri_ok: bool = ModZipImporter.is_content_uri("file:///storage/emulated/0/Download/pack.zip")
	var local_not_uri: bool = (not ModZipImporter.is_content_uri("/tmp/mod.zip")) and (not ModZipImporter.is_content_uri("user://mods/pack.zip")) and (not ModZipImporter.is_content_uri(""))
	_assert(
		saf_ok and file_uri_ok and local_not_uri,
		"v0.4.3 ModZipImporter.is_content_uri accurately classifies Android content:// & file:// URIs vs local paths"
	)

	# 2. Build a valid mini extension mod ZIP + invalid non-ZIP file in a temp folder
	var tmp_root: String = "user://test_v043_saf"
	var tmp_mods_dir: String = tmp_root.path_join("mods")
	var tmp_cfg_path: String = tmp_root.path_join("mods_config.json")
	if DirAccess.dir_exists_absolute(tmp_root):
		ModZipImporter.remove_directory_recursive(tmp_root)
	DirAccess.make_dir_recursive_absolute(tmp_mods_dir)

	var valid_zip: String = tmp_root.path_join("v043_saf_pack.zip")
	var manifest_json: String = JSON.stringify({
		"id": "v043_saf_pack",
		"name": "SAF Test Pack",
		"version": "1.0.0",
		"schema_version": 1,
		"type": "extension",
		"author": "Test",
		"description": "Mini extension mod for Android SAF staging verification.",
		"dependencies": ["base_empire"],
	})
	var packer: ZIPPacker = ZIPPacker.new()
	var perr: Error = packer.open(valid_zip)
	if perr == OK:
		packer.start_file("v043_saf_pack/mod.json")
		packer.write_file(manifest_json.to_utf8_buffer())
		packer.close_file()
		packer.close()

	var bad_file: String = tmp_root.path_join("not_a_zip.zip")
	var bf: FileAccess = FileAccess.open(bad_file, FileAccess.WRITE)
	bf.store_string("this is definitely not a pkzip archive payload 1234567890")
	bf.close()

	# 3. stage_readable_zip_path + import_zip_from_bytes + non-ZIP rejection + zero temp leaks
	var stage_ok: Dictionary = ModZipImporter.stage_readable_zip_path(valid_zip, tmp_mods_dir)
	var raw_bytes: PackedByteArray = FileAccess.get_file_as_bytes(valid_zip)
	var bytes_res: Dictionary = ModZipImporter.import_zip_from_bytes(raw_bytes, tmp_mods_dir)
	var bad_stage: Dictionary = ModZipImporter.stage_readable_zip_path(bad_file, tmp_mods_dir)
	var bad_bytes: Dictionary = ModZipImporter.import_zip_from_bytes(PackedByteArray([1, 2, 3, 4, 5]), tmp_mods_dir)

	var leftover_temps: int = 0
	var d_chk: DirAccess = DirAccess.open(tmp_mods_dir)
	if d_chk != null:
		d_chk.list_dir_begin()
		var fn: String = d_chk.get_next()
		while not fn.is_empty():
			if fn.begins_with("_import_") or fn.begins_with("_staging_"):
				leftover_temps += 1
			fn = d_chk.get_next()
		d_chk.list_dir_end()

	_assert(
		bool(stage_ok.get("ok", false))
		and bool(bytes_res.get("ok", false))
		and str(bytes_res.get("mod_id", "")) == "v043_saf_pack"
		and FileAccess.file_exists(tmp_mods_dir.path_join("v043_saf_pack/mod.json"))
		and (not bool(bad_stage.get("ok", true)))
		and str(bad_stage.get("error", "")).find("not a valid ZIP") >= 0
		and (not bool(bad_bytes.get("ok", true)))
		and leftover_temps == 0,
		"v0.4.3 ModZipImporter SAF staging & byte import extract valid mod ZIP, reject non-ZIPs cleanly, and leave 0 temp files"
	)

	# 4. ModsScreen Android SAF MIME filters, Cartographer Loading Overlay animation & import_mod_zip_async feedback
	var app_st: Node = root.get_node("AppState")
	var prev_mm: ModManager = app_st.get("mod_manager") as ModManager
	var prev_rs: Ruleset = app_st.get("ruleset") as Ruleset
	var iso_mm: ModManager = ModManager.new()
	iso_mm.refresh_mods(tmp_mods_dir, tmp_cfg_path)
	app_st.set("mod_manager", iso_mm)
	app_st.set("ruleset", iso_mm.compile_active_ruleset())

	var mods_scene: PackedScene = load("res://src/ui/mods_screen.tscn") as PackedScene
	var ms: Control = mods_scene.instantiate() as Control
	root.add_child(ms)

	var filters: PackedStringArray = ms.get("ANDROID_MOD_FILTERS") as PackedStringArray
	var f_str: String = ";".join(filters)
	var mime_ok: bool = (
		filters.size() == 1
		and f_str.find("*.zip") >= 0
		and f_str.find("*.modciv") >= 0
		and f_str.find("application/zip") >= 0
		and f_str.find("application/octet-stream") >= 0
		and f_str.find(";*;") < 0
	)
	var init_hidden: bool = not bool(ms.call("is_loading_overlay_visible"))
	ms.call("_show_loading", "IMPORTING MOD", "Step 1/4 — Reading pack.zip", 25.0)
	var shown_ok: bool = bool(ms.call("is_loading_overlay_visible"))
	var spin_before: float = (ms.get("_loading_spinner") as Control).rotation
	ms.call("_process", 0.15)
	var spin_after: float = (ms.get("_loading_spinner") as Control).rotation
	ms.call("_update_loading", "Step 2/4 — Validating", 60.0)
	var bar_val: float = (ms.get("_loading_bar") as ProgressBar).value
	ms.call("_hide_loading")
	var hidden_after: bool = not bool(ms.call("is_loading_overlay_visible"))

	# Cancel callback updates status clearly without getting stuck
	ms.call("_handle_native_dialog_result", false, PackedStringArray())
	var cancel_txt: String = (ms.get("status_label") as Label).text

	# Detach from tree so import_mod_zip_async executes synchronously in headless unit tests (no frame yields)
	root.remove_child(ms)
	var ok_imp: Dictionary = ms.call("import_mod_zip_async", valid_zip, tmp_mods_dir, tmp_cfg_path, true) as Dictionary
	var ok_modal_vis: bool = (ms.get("diag_backdrop") as ColorRect).visible
	var ok_modal_title: String = (ms.get("diag_title") as Label).text
	var fail_imp: Dictionary = ms.call("import_mod_zip_async", bad_file, tmp_mods_dir, tmp_cfg_path, true) as Dictionary
	var fail_modal_vis: bool = (ms.get("diag_backdrop") as ColorRect).visible
	var fail_modal_title: String = (ms.get("diag_title") as Label).text
	var idle_after: bool = (not bool(ms.call("is_loading_overlay_visible"))) and (not bool(ms.get("_import_busy")))

	ms.queue_free()
	app_st.set("mod_manager", prev_mm)
	app_st.set("ruleset", prev_rs)
	ModZipImporter.remove_directory_recursive(tmp_root)

	_assert(
		mime_ok and init_hidden and shown_ok and spin_after != spin_before
		and is_equal_approx(bar_val, 60.0) and hidden_after
		and cancel_txt.find("cancelled") >= 0
		and bool(ok_imp.get("ok", false)) and ok_modal_vis and ok_modal_title.find("Imported") >= 0
		and (not bool(fail_imp.get("ok", true))) and fail_modal_vis and fail_modal_title.find("Failed") >= 0
		and idle_after,
		"v0.4.3 ModsScreen Android SAF MIME filters, animated Cartographer Loading Overlay & Success/Error result modals verified"
	)


func _test_v044_wrapping_player_only_and_infinite_charges() -> void:
	# 1. AbilitiesDSL flags + Ruleset helpers for player_only & infinite_charges
	var v_po: Dictionary = AbilitiesDSL.validate_ability("player_only")
	var v_inf: Dictionary = AbilitiesDSL.validate_ability("infinite_charges")
	_assert(
		bool(v_po.get("ok", false)) and bool(v_inf.get("ok", false)),
		"v0.4.4 AbilitiesDSL validates 'player_only' and 'infinite_charges' flags with 0 errors"
	)

	var rs: Ruleset = _make_base_ruleset("v044_mod_rules")
	# Inject synthetic mod units (super_tank: player_only combat; super_crane: player_only + infinite_charges builder/settler)
	# and a player_only building (royal_vault) + upgrade target check (warrior -> super_tank)
	rs.merge_collection("units", [
		{
			"id": "super_tank",
			"name": "Super Tank",
			"domain": "all",
			"role": "combat",
			"combat_class": "melee",
			"cost": 15,
			"upkeep": 0,
			"max_hp": 160,
			"strength": 95,
			"ranged_strength": 80,
			"range": 2,
			"moves": 7,
			"sight": 4,
			"required_tech": "",
			"player_only": true,
			"abilities": ["player_only", "can_embark", "ocean_capable", "ignore_terrain_cost"],
		},
		{
			"id": "super_crane",
			"name": "Super Crane",
			"domain": "land",
			"role": "civilian",
			"combat_class": "civilian",
			"cost": 12,
			"upkeep": 0,
			"max_hp": 100,
			"strength": 0,
			"moves": 4,
			"sight": 3,
			"charges": -1,
			"infinite_charges": true,
			"required_tech": "",
			"player_only": true,
			"abilities": ["player_only", "infinite_charges", "can_found_city", "can_build_improvements", "can_build_road"],
		},
		{
			"id": "warrior",
			"upgrades_to": "super_tank",
		},
	])
	rs.merge_collection("buildings", [
		{
			"id": "royal_vault",
			"name": "Royal Vault",
			"cost": 10,
			"buildable": true,
			"player_only": true,
			"yields": {"gold": 25, "science": 25},
			"abilities": ["player_only"],
		},
	])

	var helpers_ok: bool = (
		rs.is_unit_player_only("super_tank")
		and rs.is_unit_player_only("super_crane")
		and not rs.is_unit_player_only("warrior")
		and rs.is_building_player_only("royal_vault")
		and not rs.is_building_player_only("granary")
		and rs.is_unit_infinite_charges("super_crane")
		and not rs.is_unit_infinite_charges("worker")
		and CommandProcessor.get_improvement_mode(rs) == "builder_charges"
	)
	_assert(helpers_ok, "v0.4.4 Ruleset helpers accurately detect player_only units/buildings and infinite_charges builders")

	# 2. Engine enforcement: Human CAN train/upgrade player_only; AI/Raiders/Scenarios strictly CANNOT!
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(20, 14, 4401, "aurelia", 2, true, {"ai_skill": "tactical"})
	var st: GameState = eng.state
	var hid: String = st.nation_order[0]
	var ai_id: String = st.nation_order[1]

	# Found capitals for both human and AI
	for u_h: Dictionary in st.get_nation_units(hid):
		if str(u_h["type_id"]) == "settler":
			eng.dispatch({"type": "found_city", "unit_id": str(u_h["id"])})
			break
	eng.dispatch({"type": "end_turn"})
	for u_a: Dictionary in st.get_nation_units(ai_id):
		if str(u_a["type_id"]) == "settler":
			eng.dispatch({"type": "found_city", "unit_id": str(u_a["id"])})
			break

	var hcity: Dictionary = st.get_nation_cities(hid)[0]
	var acity: Dictionary = st.get_nation_cities(ai_id)[0]
	var ai_nation: Dictionary = st.nations[ai_id] as Dictionary

	# Human validation passes; AI validation rejects super_tank, super_crane & royal_vault
	var h_val_tank: String = CommandProcessor._validate_production_item(st, rs, hcity, "unit", "super_tank")
	var h_val_crane: String = CommandProcessor._validate_production_item(st, rs, hcity, "unit", "super_crane")
	var h_val_bldg: String = CommandProcessor._validate_production_item(st, rs, hcity, "building", "royal_vault")
	var ai_val_tank: String = CommandProcessor._validate_production_item(st, rs, acity, "unit", "super_tank")
	var ai_val_crane: String = CommandProcessor._validate_production_item(st, rs, acity, "unit", "super_crane")
	var ai_val_bldg: String = CommandProcessor._validate_production_item(st, rs, acity, "building", "royal_vault")

	# AI production picker must NEVER choose super_tank (even though STR 95 >> Warrior STR 12) or super_crane or royal_vault
	var ai_pick: Dictionary = AIController._pick_city_production(st, rs, ai_nation, acity, "tactical", "domination")
	var ai_pick_id: String = str(ai_pick.get("item_id", ""))

	# AI upgrade check blocked when upgrades_to points to a player_only unit, while Human upgrade succeeds
	var hpos: Vector2i = Vector2i(int(hcity["x"]), int(hcity["y"]))
	var apos: Vector2i = Vector2i(int(acity["x"]), int(acity["y"]))
	var h_war: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, hid, "warrior", hpos, 0)
	var a_war: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, ai_id, "warrior", apos, 0)
	var h_upg: Dictionary = CommandProcessor.get_unit_upgrade_info(st, rs, h_war)
	var a_upg: Dictionary = CommandProcessor.get_unit_upgrade_info(st, rs, a_war)

	# Raiders & ScenarioCatalog fallbacks must NEVER pick super_tank or super_crane
	var raider_t: String = TurnProcessor._pick_raider_unit_for_turn(st, rs, {"unit_types": ["super_tank"]}, "land")
	var raider_m: String = MapGenerator._pick_raider_unit_type(rs, {"unit_types": ["super_tank"]}, "land")
	var scen_u: String = ScenarioCatalog._resolve_unit_for_ruleset(rs, "super_tank")

	_assert(
		h_val_tank.is_empty() and h_val_crane.is_empty() and h_val_bldg.is_empty()
		and not ai_val_tank.is_empty() and not ai_val_crane.is_empty() and not ai_val_bldg.is_empty()
		and ai_pick_id != "super_tank" and ai_pick_id != "super_crane" and ai_pick_id != "royal_vault"
		and bool(h_upg.get("ok", false)) and not bool(a_upg.get("ok", true))
		and raider_t != "super_tank" and raider_m != "super_tank" and scen_u != "super_tank",
		"v0.4.4 player_only units & buildings work for humans and are strictly blocked across AI production, upgrades, Raiders & Scenarios"
	)

	# 3. Infinite builder charges vs standard Worker charges in builder_charges mode
	while st.get_active_nation_id() != hid:
		eng.dispatch({"type": "end_turn"})
	var crane_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, hid, "super_crane", hpos, 0)
	var worker_u: Dictionary = CommandProcessor.spawn_unit_instance(st, rs, hid, "worker", hpos, 0)
	var crane_init_ok: bool = int(crane_u["charges"]) == -1 and int(worker_u["charges"]) == 3

	var land_cells: Array[Vector2i] = []
	for cell: Vector2i in HexMath.get_spiral(hpos, 5, st.map_width, st.map_height, st.wrap_x, st.wrap_y):
		if cell == hpos:
			continue
		var t: Dictionary = st.get_tile(cell)
		var td: Dictionary = rs.get_terrain(str(t["terrain"]))
		if bool(td.get("passable", true)) and str(td.get("domain", "land")) == "land" and str(t.get("city_id", "")).is_empty():
			land_cells.append(cell)

	# Build 8 improvements + 1 road with Super Crane (incl. legacy-save charges=1 normalization test)
	var crane_all_ok: bool = land_cells.size() >= 8
	for i: int in range(mini(8, land_cells.size())):
		var cc: Vector2i = land_cells[i]
		var ct: Dictionary = st.get_tile(cc)
		ct["terrain"] = "grassland"
		ct["feature"] = "none"
		ct["improvement"] = ""
		crane_u["x"] = cc.x
		crane_u["y"] = cc.y
		crane_u["moves_left"] = 4.0
		crane_u["acted_this_turn"] = false
		if i == 7:
			# Simulate legacy save where Crane had charges=1 -> must normalize to -1 and NOT get consumed!
			crane_u["charges"] = 1
		var br: Dictionary = eng.dispatch({"type": "build_improvement", "unit_id": str(crane_u["id"]), "improvement_id": "farm"})
		if not bool(br.get("ok", false)) or not st.units.has(str(crane_u["id"])) or int(crane_u["charges"]) != -1:
			crane_all_ok = false
			break
	crane_u["moves_left"] = 4.0
	crane_u["acted_this_turn"] = false
	var rd_r: Dictionary = eng.dispatch({"type": "build_road", "unit_id": str(crane_u["id"])})
	crane_all_ok = crane_all_ok and bool(rd_r.get("ok", false)) and st.units.has(str(crane_u["id"])) and int(crane_u["charges"]) == -1

	# Normal Worker still consumes 3 charges and disappears after 3 builds
	var wid: String = str(worker_u["id"])
	var worker_ok: bool = true
	for j: int in range(3):
		var wc: Vector2i = land_cells[j]
		st.get_tile(wc)["improvement"] = ""
		worker_u["x"] = wc.x
		worker_u["y"] = wc.y
		worker_u["moves_left"] = 2.0
		worker_u["acted_this_turn"] = false
		var wbr: Dictionary = eng.dispatch({"type": "build_improvement", "unit_id": wid, "improvement_id": "farm"})
		if not bool(wbr.get("ok", false)):
			worker_ok = false
	worker_ok = worker_ok and not st.units.has(wid)

	_assert(
		crane_init_ok and crane_all_ok and worker_ok,
		"v0.4.4 infinite_charges Crane survives 8 improvements + road (incl. legacy charge=1 save) while normal Worker consumes 3 charges"
	)

	# 4. Universal Text-Wrapping & Viewport-Boundary Safety across GameHUD, TouchTooltip & ∞ Chg HUD badge
	var hud_scene: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud: GameHUD = hud_scene.instantiate() as GameHUD
	root.add_child(hud)
	hud.bind_engine(eng, hid)
	hud.apply_ui_scale(1.30)

	# Verify Crane displays '∞ Chg' in drawer stat chips
	var crane_pos: Vector2i = Vector2i(int(crane_u["x"]), int(crane_u["y"]))
	hud.show_tile_context(crane_pos, crane_u, {})
	var found_inf_chip: bool = false
	for ch_node: Node in hud._drawer_stats_flow.get_children():
		for sub: Node in ch_node.find_children("*", "Label", true, false):
			if (sub as Label).text.find("∞ Chg") >= 0:
				found_inf_chip = true

	var vp: Vector2 = root.get_visible_rect().size
	if vp.x <= 100.0:
		vp = Vector2(1280.0, 720.0)

	# Long Toast wraps & stays strictly inside viewport bounds
	var long_txt: String = "This is an intentionally very long status notification sentence with many words designed to verify automatic multi-line wrapping and strict viewport boundary clamping without overflowing off the screen."
	hud.show_toast(long_txt, 3.0)
	var toast_rect: Rect2 = Rect2(hud.toast_label.position, hud.toast_label.size)
	var toast_ok: bool = (
		hud.toast_label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART
		and toast_rect.position.x >= 0.0
		and toast_rect.end.x <= vp.x + 1.0
		and toast_rect.end.y <= vp.y + 1.0
	)

	# Long Modal Title + Card + Modal Button wraps & stays strictly within viewport bounds
	hud._clear_modal("Ultra Long Royal Imperial Proclamation Title That Would Previously Overflow Beyond The Viewport Screen Edge")
	hud._add_modal_card("Long Section Header That Must Wrap Cleanly Inside Card Width", long_txt + " " + long_txt, Color(0.14, 0.10, 0.06, 0.96), Color(0.86, 0.70, 0.30, 0.90))
	var mbtn: Button = hud._add_modal_button(long_txt, func() -> void: pass)
	hud._configure_modal_layout(false, 700.0)
	hud.modal_backdrop.visible = true
	hud._enforce_modal_viewport_bounds()
	var mp_rect: Rect2 = hud.modal_panel.get_global_rect()
	var modal_ok: bool = (
		hud.modal_panel.clip_contents
		and hud.modal_title.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART
		and mbtn.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART
		and mp_rect.position.x >= -1.0
		and mp_rect.end.x <= vp.x + 1.0
		and mp_rect.end.y <= vp.y + 1.0
	)
	hud.close_modal()

	# Map Lens Popover stays strictly inside viewport bounds
	hud.toggle_lens_popover()
	var lens_rect: Rect2 = Rect2(hud._lens_popover.position, hud._lens_popover.size)
	var lens_ok: bool = (
		hud._lens_popover.visible
		and lens_rect.position.x >= 0.0
		and lens_rect.end.x <= vp.x + 1.0
		and lens_rect.end.y <= vp.y + 1.0
	)
	hud.close_lens_popover()

	# TouchTooltip wraps ultra-long tooltip & stays strictly inside viewport bounds
	var tt_ok: bool = true
	if hud._touch_tooltip != null:
		var edge_btn: Button = Button.new()
		edge_btn.tooltip_text = long_txt
		edge_btn.position = Vector2(vp.x - 40.0, 12.0)
		edge_btn.size = Vector2(36.0, 36.0)
		hud.hud_root.add_child(edge_btn)
		hud._touch_tooltip._show_for_target(edge_btn, false)
		var t_rect: Rect2 = Rect2(hud._touch_tooltip.position, hud._touch_tooltip.size)
		tt_ok = (
			hud._touch_tooltip.visible
			and t_rect.position.x >= 0.0
			and t_rect.end.x <= vp.x + 1.0
			and t_rect.position.y >= 0.0
			and t_rect.end.y <= vp.y + 1.0
		)
		hud._touch_tooltip.cancel_hold()
		edge_btn.queue_free()

	# UITheme.clamp_control_to_viewport hard-clamps any offscreen oversized control
	var dummy_ctrl: PanelContainer = PanelContainer.new()
	dummy_ctrl.position = Vector2(vp.x - 40.0, vp.y - 20.0)
	dummy_ctrl.size = Vector2(vp.x + 300.0, vp.y + 200.0)
	UITheme.clamp_control_to_viewport(dummy_ctrl, vp, {}, 12.0)
	var clamp_ok: bool = (
		dummy_ctrl.position.x >= 12.0 - 0.5
		and dummy_ctrl.position.y >= 12.0 - 0.5
		and dummy_ctrl.position.x + dummy_ctrl.size.x <= vp.x - 12.0 + 0.5
		and dummy_ctrl.position.y + dummy_ctrl.size.y <= vp.y - 12.0 + 0.5
	)
	dummy_ctrl.queue_free()
	hud.queue_free()

	_assert(
		found_inf_chip and toast_ok and modal_ok and lens_ok and tt_ok and clamp_ok,
		"v0.4.4 HUD ∞ Chg badge, universal text-wrapping & strict viewport-boundary clamping verified at 130%% scale (inf=%s toast=%s modal=%s lens=%s tt=%s clamp=%s)" % [
			str(found_inf_chip), str(toast_ok), str(modal_ok), str(lens_ok), str(tt_ok), str(clamp_ok)
		]
	)


func _test_v045_hero_overlay_modal_width_and_perf() -> void:
	# 1. Hero & Unit perimeter-docked overlay layout leaves 100% of sprite silhouette unobstructed
	var anchor: Vector2 = Vector2(200.0, 200.0)
	var h_lay: Dictionary = MapBannerRenderer.compute_unit_badge_layout(anchor, true, false, 0.30)
	var u_lay: Dictionary = MapBannerRenderer.compute_unit_badge_layout(anchor, false, false, 0.30)
	var hero_bar: Vector2 = h_lay["bar_pos"] as Vector2
	var hero_star: Vector2 = h_lay["hero_star_pos"] as Vector2
	var hero_crest: Vector2 = h_lay["crest_pos"] as Vector2
	var hero_stance: Vector2 = h_lay["stance_pos"] as Vector2
	var hero_status: Vector2 = h_lay["status_pos"] as Vector2
	var hero_stack: Vector2 = h_lay["stack_pos"] as Vector2
	var hero_geom_ok: bool = (
		hero_bar.y > anchor.y + 8.0
		and hero_star.y > anchor.y + 8.0
		and hero_crest.y > anchor.y + 8.0
		and absf(hero_stance.x - anchor.x) >= 28.0
		and absf(hero_status.x - anchor.x) >= 28.0
		and absf(hero_stack.x - anchor.x) >= 28.0
		and (u_lay["bar_pos"] as Vector2).y > anchor.y + 4.0
	)
	_assert(
		hero_geom_ok,
		"v0.4.5 Hero & Unit badge layout docks HP/crest/star below hooves and stance/status/stack strictly outside sprite silhouette"
	)

	# 2. Modal width non-shrink stability across 15 repeated bounds/chrome enforcement cycles + Hero drawer title emoji-free + Garrison city flag
	var rs: Ruleset = _make_base_ruleset("v045_perf_ui")
	var eng: SimulationEngine = SimulationEngine.new(rs)
	eng.new_game(20, 14, 4501, "aurelia", 3, true)
	var st: GameState = eng.state
	var hid: String = st.nation_order[0]
	for u: Dictionary in st.get_nation_units(hid):
		if str(u.get("type_id", "")) == "settler":
			CommandProcessor.execute(st, rs, {"type": "found_city", "unit_id": str(u["id"])})
			break
	var cap: Dictionary = st.get_nation_cities(hid)[0]
	var cap_cell: Vector2i = Vector2i(int(cap["x"]), int(cap["y"]))
	var cap_id: String = str(cap["id"])
	var hero_id: String = str(rs.heroes.keys()[0]) if not rs.heroes.is_empty() else ""
	var hero_u: Dictionary = WorldSystems.spawn_hero_unit(st, rs, hid, hero_id, cap_cell) if not hero_id.is_empty() else {}
	var hero_uid: String = str(hero_u.get("id", ""))

	# Verify UITheme.enforce_tree_text_wrapping depth==0 PanelContainer never self-shrinks
	var root_pc: PanelContainer = PanelContainer.new()
	root_pc.custom_minimum_size = Vector2(780.0, 200.0)
	UITheme.enforce_tree_text_wrapping(root_pc, 764.0, 0)
	var pc_no_shrink: bool = absf(root_pc.custom_minimum_size.x - 780.0) < 0.1
	root_pc.queue_free()

	var hud_scn: PackedScene = load("res://src/ui/game_hud.tscn") as PackedScene
	var hud: GameHUD = hud_scn.instantiate() as GameHUD
	root.add_child(hud)
	hud.bind_engine(eng, hid)
	hud.apply_ui_scale(1.0)
	hud.open_world_hub_modal("victory")
	var w0: float = hud.modal_panel.custom_minimum_size.x
	for _i: int in range(15):
		hud._enforce_modal_viewport_bounds()
		hud._apply_safe_chrome_offsets()
	var w15: float = hud.modal_panel.custom_minimum_size.x
	var modal_stable: bool = pc_no_shrink and w0 >= 700.0 and absf(w15 - w0) < 1.0
	hud.close_modal()

	# Hero drawer title has ZERO raw horn/crown emoji
	var drawer_clean: bool = true
	if not hero_uid.is_empty():
		hud.show_tile_context(cap_cell, hero_u, {})
		var dtxt: String = hud.drawer_title.text
		drawer_clean = (not dtxt.is_empty()) and dtxt.find("🎺") < 0 and dtxt.find("👑") < 0

	# IconLibrary scaled button icon cache hits on repeated calls
	var btn_ic_a: Button = Button.new()
	var btn_ic_b: Button = Button.new()
	var sample_ic: Texture2D = hud._icons.get_icon("science")
	IconLibrary._scaled_icon_cache.clear()
	IconLibrary.apply_button_icon(btn_ic_a, sample_ic, 18, "Sci", "Sci")
	var cache_sz_1: int = IconLibrary._scaled_icon_cache.size()
	IconLibrary.apply_button_icon(btn_ic_b, sample_ic, 18, "Sci", "Sci")
	var cache_sz_2: int = IconLibrary._scaled_icon_cache.size()
	var icon_cache_ok: bool = (sample_ic == null) or (cache_sz_1 == 1 and cache_sz_2 == 1 and btn_ic_a.icon == btn_ic_b.icon)
	btn_ic_a.queue_free()
	btn_ic_b.queue_free()
	hud.queue_free()

	_assert(
		modal_stable and drawer_clean and icon_cache_ok,
		"v0.4.5 Modal width non-shrink stability (%.1f->%.1f), emoji-free Hero drawer title & IconLibrary scaled-icon cache verified" % [w0, w15]
	)

	# 3. Core optimization equivalence & incremental HexMapView sync
	var map_view: HexMapView = HexMapView.new()
	root.add_child(map_view)
	map_view.initialize_ruleset(rs)
	map_view.sync_state(st, hid)
	var has_hero_garr_cached: bool = bool((map_view._cached_cities.get(cap_id, {}) as Dictionary).get("has_hero_garrison", false))
	var tr_before: int = map_view.transition_redraw_requests
	map_view.sync_state(st, hid)
	var tr_after: int = map_view.transition_redraw_requests
	var map_inc_ok: bool = (tr_after == tr_before) and (hero_uid.is_empty() or has_hero_garr_cached)
	map_view.queue_free()

	# HexMath.get_spiral exact ring counts on wrapped map + Ruleset O(1) cache invalidation + get_reachable_tile_cost parity
	var sp1: Array[Vector2i] = HexMath.get_spiral(Vector2i(0, 0), 1, 20, 14, true, true)
	var sp2: Array[Vector2i] = HexMath.get_spiral(Vector2i(0, 0), 2, 20, 14, true, true)
	var sp3: Array[Vector2i] = HexMath.get_spiral(Vector2i(0, 0), 3, 20, 14, true, true)
	var spiral_ok: bool = sp1.size() == 7 and sp2.size() == 19 and sp3.size() == 37

	var rs_cache_ok: bool = (
		rs.get_yield_ids().size() >= 5
		and rs.get_yield_id_for_role("currency", "gold") == "gold"
		and rs.is_terrain_deep_water("ocean")
		and not rs.is_terrain_deep_water("plains")
	)

	var reach_parity_ok: bool = true
	var test_u: Dictionary = {}
	for u2: Dictionary in st.get_nation_units(hid):
		if float(u2.get("moves_left", 0.0)) > 0.5:
			test_u = u2
			break
	if not test_u.is_empty():
		var all_reach: Dictionary = HexPathfinder.get_reachable_tiles(st, rs, test_u)
		for rc_v: Variant in all_reach.keys():
			var rc: Vector2i = rc_v as Vector2i
			var expected_c: float = float((all_reach[rc] as Dictionary)["cost"])
			var fast_c: float = HexPathfinder.get_reachable_tile_cost(st, rs, test_u, rc)
			if absf(fast_c - expected_c) > 0.01:
				reach_parity_ok = false
				break
		# Far cell should be unreachable (-1.0)
		var far_cell: Vector2i = Vector2i((int(test_u["x"]) + 10) % st.map_width, (int(test_u["y"]) + 7) % st.map_height)
		if not all_reach.has(far_cell) and HexPathfinder.get_reachable_tile_cost(st, rs, test_u, far_cell) >= 0.0:
			reach_parity_ok = false

	_assert(
		map_inc_ok and spiral_ok and rs_cache_ok and reach_parity_ok,
		"v0.4.5 Incremental HexMapView sync (hero_garr=%s, delta_tr=%d), direct-axial spiral, Ruleset caches & get_reachable_tile_cost parity verified" % [
			str(has_hero_garr_cached), tr_after - tr_before
		]
	)




