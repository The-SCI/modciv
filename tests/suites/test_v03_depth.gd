class_name TestSuiteV03Depth
extends TestSuiteBase
## Modular Modciv test suite: v03_depth


func run_all() -> void:
	_test_v034_cinematic_dilemmas_cs_buildings_and_touch_fixes()
	_test_v035_anti_monotony_wonders_heroes_events_and_twists()
	_test_v036_cartographer_ui_hero_arrivals_zindex_and_cs_cities()
	_test_v037_queue_ux_city_offense_and_handdrawn_icons()
	_test_v038_spherical_wrap_minimap_legibility_and_margins()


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

	# Verify HexMapView Z-Index layering: Cities (6) < Ground Selection (7) < CityBanners (12) < Units (20) < Heroes (25)!
	var mv: HexMapView = HexMapView.new()
	root.add_child(mv)
	mv.initialize_ruleset(rs)
	CommandProcessor.recompute_visibility(st, rs, "aurelia")
	mv.sync_state(st, "aurelia")
	var z_order_ok: bool = (
		mv.terrain_layer.z_index < mv.city_sprites_layer.z_index
		and mv.city_sprites_layer.z_index < mv.selection_node.z_index
		and mv.selection_node.z_index < mv.city_banners_node.z_index
		and mv.city_banners_node.z_index < mv.unit_sprites_layer.z_index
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
		"v0.3.6/v0.4.0 Strict Z-Index (Cities=6 < Selection=7 < Banners=12 < Units=20 < Heroes=25), City-State growth (Pop %d), CS city sprite rendering & annexation architecture preservation verified" % int(cs_ref.get("population", 1))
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
