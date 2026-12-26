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
