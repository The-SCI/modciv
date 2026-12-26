class_name TestSuiteV03Waves
extends TestSuiteBase
## Modular Modciv test suite: v03_waves


func run_all() -> void:
	_test_v0214_army_boost_mod_saves_world_art_and_audio()
	_test_v0217_sample_a_trees_and_zoom()
	_test_v030_wave3_ux_and_diplomacy()
	_test_v031_promotions_and_stability()
	_test_v032_dilemmas_and_eurekas()
	_test_v033_city_states_and_smart_ai()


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
	var cult_thresh: int = int((rs.victories.get("cultural_ascendancy", {}) as Dictionary).get("threshold", 2650))
	var cult_sp: Dictionary = (st_co.nations[lead_id] as Dictionary).get("yield_stockpiles", {}) as Dictionary
	cult_sp["culture"] = int(round(float(cult_thresh) * 0.80))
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
