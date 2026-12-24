extends SceneTree
## 100-Turn Headless AI-vs-AI Balance Simulation Harness (v0.3.1+)
## Runs 5 fixed seeds (1001..1005) on Small 22x16 maps with 4 AI civs for up to 100 turns,
## plus 20-turn smoke simulations on bundled extension & total-conversion mods.
## Asserts zero crashes, pacing health (<= 20% early eliminations before T60), and victory diversity.

const SEEDS: Array[int] = [1001, 1002, 1003, 1004, 1005]
const MAX_TURNS: int = 100


func _initialize() -> void:
	print("=== Modciv 100-Turn Headless AI Balance Simulation ===")
	var mm: ModManager = ModManager.new()
	mm.refresh_mods()
	mm.set_mod_enabled("base_empire", true)
	var rs: Ruleset = mm.compile_active_ruleset()
	if rs == null:
		printerr("FAIL: Could not compile base_empire ruleset")
		quit(1)
		return

	var total_t0: int = Time.get_ticks_msec()
	var early_elim_seeds: int = 0
	var victory_counts: Dictionary = {}
	var finished_runs: int = 0
	var total_golden_ages: int = 0
	var total_t2_promos: int = 0
	var total_dilemmas_seen: int = 0
	var total_eurekas: int = 0
	var total_cs_suz: int = 0
	var total_cs_annex: int = 0
	var total_turns_run: int = 0
	var failures: PackedStringArray = PackedStringArray()

	for seed_val: int in SEEDS:
		var t0: int = Time.get_ticks_msec()
		var eng: SimulationEngine = SimulationEngine.new(rs)
		var first_nid: String = str(rs.nations.keys()[0])
		eng.new_game(22, 16, seed_val, first_nid, 3, true, {
			"map_type": "continents",
			"ai_skill": "tactician",
			"ai_handicap": "none",
			"turn_limit": 0,
			"enabled_mechanics": {"closed_borders": true, "stability": true, "dilemmas": true, "eureka_boosts": true, "city_states": true},
		})
		for nid: String in eng.state.nation_order:
			var nd0: Dictionary = eng.state.nations[nid] as Dictionary
			nd0["is_human"] = false
			nd0["is_ai"] = true

		var had_early_elim: bool = false
		var ga_triggered_seen: Dictionary = {}
		var turns_run: int = 0

		for _t: int in range(MAX_TURNS):
			if not eng.state.winner_nation_id.is_empty():
				break
			turns_run += 1
			for _n_idx: int in range(eng.state.nation_order.size()):
				if not eng.state.winner_nation_id.is_empty():
					break
				var active_nid: String = eng.state.get_active_nation_id()
				var n_dict: Dictionary = eng.state.nations.get(active_nid, {}) as Dictionary
				if not bool(n_dict.get("eliminated", false)):
					AIController.play_turn(eng.state, rs)
				else:
					CommandProcessor.execute(eng.state, rs, {"type": "end_turn"})
			# Track metrics
			for nid: String in eng.state.nation_order:
				var nd: Dictionary = eng.state.nations[nid] as Dictionary
				if bool(nd.get("eliminated", false)) and eng.state.turn < 60:
					had_early_elim = true
				if int(nd.get("golden_age_turns", 0)) > 0 and not ga_triggered_seen.has(nid):
					ga_triggered_seen[nid] = true
					total_golden_ages += 1

		var seed_t2: int = 0
		for u_v: Variant in eng.state.units.values():
			var u: Dictionary = u_v as Dictionary
			for pid_v: Variant in (u.get("promotions", []) as Array):
				var pdef: Dictionary = rs.get_promotion(str(pid_v))
				if int(pdef.get("tier", 1)) >= 2:
					seed_t2 += 1
		var seed_dil: int = 0
		var seed_eur: int = 0
		for nid_m: String in eng.state.nation_order:
			var dr: Dictionary = eng.state.dilemma_state.get(nid_m, {}) as Dictionary
			seed_dil += (dr.get("seen", []) as Array).size()
			seed_eur += ((eng.state.nations[nid_m] as Dictionary).get("boosted_techs", []) as Array).size()
		var seed_cs_suz: int = 0
		var seed_cs_ann: int = 0
		for cs_v: Variant in eng.state.city_states.values():
			var cs: Dictionary = cs_v as Dictionary
			if bool(cs.get("annexed", false)):
				seed_cs_ann += 1
			elif not str(cs.get("suzerain_id", "")).is_empty():
				seed_cs_suz += 1
		total_t2_promos += seed_t2
		total_dilemmas_seen += seed_dil
		total_eurekas += seed_eur
		total_cs_suz += seed_cs_suz
		total_cs_annex += seed_cs_ann
		total_turns_run += turns_run

		if had_early_elim:
			early_elim_seeds += 1
		var win_id: String = eng.state.winner_nation_id
		var win_reason: String = eng.state.victory_reason
		if not win_id.is_empty():
			finished_runs += 1
			var vkey: String = win_reason.split(":")[0].strip_edges()
			victory_counts[vkey] = int(victory_counts.get(vkey, 0)) + 1

		var dt_ms: int = Time.get_ticks_msec() - t0
		var alive_cnt: int = 0
		var total_cities: int = eng.state.cities.size()
		for nid: String in eng.state.nation_order:
			if not bool((eng.state.nations[nid] as Dictionary).get("eliminated", false)):
				alive_cnt += 1
		print("  Seed %d: %dT (state T%d) in %dms (%.1f ms/T) | Alive %d/4 | Cities %d | T2+ %d | GA %d | Dil %d | Eur %d | CS Suz/Ann %d/%d | Winner: %s (%s)" % [
			seed_val, turns_run, eng.state.turn, dt_ms, float(dt_ms) / float(maxi(1, turns_run)),
			alive_cnt, total_cities, seed_t2, ga_triggered_seen.size(), seed_dil, seed_eur, seed_cs_suz, seed_cs_ann,
			win_id if not win_id.is_empty() else "none",
			win_reason if not win_reason.is_empty() else "ongoing",
		])

	# Archipelago Amphibious Ops Smoke (25T with sailing unlocked)
	var eng_arch: SimulationEngine = SimulationEngine.new(rs)
	eng_arch.new_game(20, 14, 4501, str(rs.nations.keys()[0]), 2, true, {
		"map_type": "archipelago",
		"ai_skill": "tactician",
		"enabled_mechanics": {"closed_borders": true, "stability": true, "dilemmas": true, "eureka_boosts": true, "city_states": true},
	})
	for nid_a: String in eng_arch.state.nation_order:
		var nda: Dictionary = eng_arch.state.nations[nid_a] as Dictionary
		nda["is_human"] = false
		nda["is_ai"] = true
		var ul_a: Array = nda.get("unlocked_techs", []) as Array
		if not ul_a.has("sailing"):
			ul_a.append("sailing")
		nda["unlocked_techs"] = ul_a
	var embarked_seen: int = 0
	for _ta: int in range(25):
		if not eng_arch.state.winner_nation_id.is_empty():
			break
		for _nia: int in range(eng_arch.state.nation_order.size()):
			if not eng_arch.state.winner_nation_id.is_empty():
				break
			var an_a: String = eng_arch.state.get_active_nation_id()
			if not bool((eng_arch.state.nations[an_a] as Dictionary).get("eliminated", false)):
				AIController.play_turn(eng_arch.state, rs)
			else:
				CommandProcessor.execute(eng_arch.state, rs, {"type": "end_turn"})
		for uv_a: Variant in eng_arch.state.units.values():
			var ud_a: Dictionary = uv_a as Dictionary
			var udef_a: Dictionary = rs.get_unit(str(ud_a.get("type_id", "")))
			if str(udef_a.get("domain", "land")) == "land":
				var tt_a: Dictionary = eng_arch.state.get_tile(Vector2i(int(ud_a["x"]), int(ud_a["y"])))
				if str(rs.get_terrain(str(tt_a.get("terrain", ""))).get("domain", "land")) == "naval":
					embarked_seen += 1
	print("  Archipelago Amphibious Smoke (25T): OK | Cities %d | Units %d | Embarked land-unit turns %d" % [
		eng_arch.state.cities.size(), eng_arch.state.units.size(), embarked_seen,
	])

	# Mod smoke sims (20 turns each on Colony Trade & Star Frontiers)
	for mod_id: String in ["example_colony_trade", "example_star_frontiers"]:
		var mm2: ModManager = ModManager.new()
		mm2.refresh_mods()
		for mid_v: Variant in mm2.discovered_mods.keys():
			var mid: String = str(mid_v)
			mm2.set_mod_enabled(mid, mid == mod_id or (mod_id == "example_colony_trade" and mid == "base_empire"))
		var rs2: Ruleset = mm2.compile_active_ruleset()
		if rs2 == null:
			failures.append("Failed compiling mod ruleset: " + mod_id)
			continue
		var eng2: SimulationEngine = SimulationEngine.new(rs2)
		var first_nid2: String = str(rs2.nations.keys()[0])
		eng2.new_game(18, 14, 2026, first_nid2, 2, true, {"ai_skill": "tactician"})
		for nid2: String in eng2.state.nation_order:
			var nd2: Dictionary = eng2.state.nations[nid2] as Dictionary
			nd2["is_human"] = false
			nd2["is_ai"] = true
		for _t2: int in range(20):
			if not eng2.state.winner_nation_id.is_empty():
				break
			for _ni: int in range(eng2.state.nation_order.size()):
				if not eng2.state.winner_nation_id.is_empty():
					break
				var anid: String = eng2.state.get_active_nation_id()
				if not bool((eng2.state.nations[anid] as Dictionary).get("eliminated", false)):
					AIController.play_turn(eng2.state, rs2)
				else:
					CommandProcessor.execute(eng2.state, rs2, {"type": "end_turn"})
		print("  Mod Smoke [%s]: 20T OK | Cities %d | Units %d" % [mod_id, eng2.state.cities.size(), eng2.state.units.size()])

	var total_ms: int = Time.get_ticks_msec() - total_t0
	var early_elim_pct: float = float(early_elim_seeds) * 100.0 / float(SEEDS.size())
	print("--------------------------------------------")
	print("AI SIM SUMMARY: %d seeds (%d turns) in %dms | Early Elim (<T60): %d/%d (%.0f%%) | Finished: %d | GA: %d | T2+: %d | Dilemmas: %d | Eurekas: %d | CS Suz/Ann: %d/%d | Victories: %s" % [
		SEEDS.size(), total_turns_run, total_ms, early_elim_seeds, SEEDS.size(), early_elim_pct,
		finished_runs, total_golden_ages, total_t2_promos, total_dilemmas_seen, total_eurekas, total_cs_suz, total_cs_annex, str(victory_counts),
	])

	if early_elim_seeds > 1:
		failures.append("Too many early eliminations before T60: %d/%d (>20%%)" % [early_elim_seeds, SEEDS.size()])
	if finished_runs >= 3:
		for vk: Variant in victory_counts.keys():
			if float(int(victory_counts[vk])) / float(finished_runs) > 0.80:
				failures.append("Victory dominance > 80%% by %s (%d/%d)" % [str(vk), int(victory_counts[vk]), finished_runs])

	if failures.is_empty():
		print("AI SIM PASSED!")
		quit(0)
	else:
		for f: String in failures:
			printerr("FAIL: " + f)
		quit(1)
