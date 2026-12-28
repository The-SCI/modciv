class_name HudPromotion
extends RefCounted
## Promotion picker, Unit Inspector, and Empire Hub modal builders.

var hud


func _init(p_hud) -> void:
	hud = p_hud


func open_unit_inspect_modal(cell: Vector2i, focus_unit_id: String = "") -> void:
	## Detailed fog-honest unit & army inspector showing full stats, strategic supply,
	## and every earned Promotion (with exact Promotion Name & stat effects) for friendly or enemy units!
	if hud._engine == null or hud._engine.state == null or not hud._engine.state.is_valid_cell(cell):
		return
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var tile: Dictionary = st.get_tile(cell)
	var is_visible: bool = hud._human_nid.is_empty() or (tile.get("visible_by", []) as Array).has(hud._human_nid)
	var units_here: Array[Dictionary] = []
	for u: Dictionary in st.get_units_at(cell):
		if str(u["nation_id"]) == hud._human_nid or is_visible:
			units_here.append(u)
	if units_here.is_empty():
		return

	units_here.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var af: int = 1 if str(a["id"]) == focus_unit_id else 0
		var bf: int = 1 if str(b["id"]) == focus_unit_id else 0
		if af != bf:
			return af > bf
		var fa: int = 1 if CombatResolver.is_frontline_class(CombatResolver.get_unit_combat_class(r, a)) else 0
		var fb: int = 1 if CombatResolver.is_frontline_class(CombatResolver.get_unit_combat_class(r, b)) else 0
		if fa != fb:
			return fa > fb
		return int(a.get("hp", 0)) > int(b.get("hp", 0))
	)

	var lead: Dictionary = units_here[0]
	var lead_nid: String = str(lead["nation_id"])
	var is_mine_lead: bool = (lead_nid == hud._human_nid)
	var lname: String = st.get_display_nation_name(hud._human_nid, lead_nid)
	var head_title: String = "🔍 %s — (%d,%d)" % [
		("%s Army (x%d)" % [lname, units_here.size()]) if units_here.size() > 1 else ("%s Unit Inspector" % lname),
		cell.x, cell.y,
	]
	hud._clear_modal(head_title)

	var curr_yid: String = r.get_yield_id_for_role("currency", "gold")
	var curr_short: String = r.get_yield_short(curr_yid)

	for u: Dictionary in units_here:
		var utype: String = str(u["type_id"])
		var udef: Dictionary = r.get_unit(utype)
		var unid: String = str(u["nation_id"])
		var u_disp: Dictionary = st.get_display_nation_info(hud._human_nid, unid)
		var uname: String = str(udef.get("name", utype))
		var ucls: String = CombatResolver.get_unit_combat_class(r, u).replace("_", " ").capitalize()
		var eff_str: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, u, "strength")))
		var eff_rng: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, u, "ranged_strength")))
		var eff_range: int = maxi(1, int(round(CommandProcessor.get_effective_unit_stat(st, r, u, "range"))))
		var eff_moves: float = CommandProcessor.get_effective_unit_stat(st, r, u, "moves")
		var eff_sight: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, u, "sight")))
		var lvl: int = int(u.get("level", 1))
		var xp_now: int = int(u.get("xp", 0))
		var xp_need: int = CommandProcessor.get_xp_for_next_level(r, lvl)
		var stance_s: String = str(u.get("stance", "balanced")).capitalize()
		if bool(u.get("fortified", false)):
			var ft: int = maxi(1, int(u.get("fortify_turns", 1)))
			var max_f: int = int(r.config.get("fortify_defense_bonus", 25))
			var f_pct: int = max_f if ft >= 2 else int(round(float(max_f) * 0.6))
			stance_s = "Fortified (T%d: +%d%% 🛡)" % [ft, f_pct]

		var is_unique_u: bool = r.is_unit_unique(utype)
		var rel_badge: String = "YOUR UNIT" if unid == hud._human_nid else ("☠ RAIDER" if st.is_raider_nation(unid) else ("WAR" if st.are_at_war(hud._human_nid, unid) else ("ALLY" if st.are_allied(hud._human_nid, unid) else "PEACE")))
		var thumb: TextureRect = hud._make_unit_thumb_rect(utype, 56.0 * hud._ui_scale)
		var u_prefix: String = "" if thumb != null else (hud._unit_icon(udef) + " ")
		var card_title: String = "%s%s%s  •  Level %d  •  %s (%s)" % [
			"⭐ " if is_unique_u else "", u_prefix, uname, lvl, str(u_disp.get("name", unid)), rel_badge,
		]

		var lines: PackedStringArray = PackedStringArray([
			"• HP: %d / %d  |  Class: %s (%s)" % [int(u["hp"]), int(u["max_hp"]), ucls, str(udef.get("domain", "land")).capitalize()],
			"• Melee Strength: %d%s" % [eff_str, ("  |  Ranged: %d (Range %d)" % [eff_rng, eff_range]) if eff_rng > 0 else ""],
			"• Moves: %.1f / %.1f  |  Sight: %d  |  XP: %d / %d" % [float(u.get("moves_left", 0.0)), eff_moves, eff_sight, xp_now, xp_need],
			"• Stance: %s  |  Upkeep: %d %s/turn" % [stance_s, int(udef.get("upkeep", 0)), curr_short],
		])
		if is_unique_u:
			var unote: String = str(udef.get("unique_note", ""))
			var rep_id: String = str(udef.get("replaces_unit", ""))
			var rep_s: String = ("Replaces %s" % str(r.get_unit(rep_id).get("name", rep_id))) if not rep_id.is_empty() else "Civilization Exclusive"
			lines.append("• ⭐ UNIQUE UNIT (%s)%s" % [rep_s, (": " + unote) if not unote.is_empty() else ""])

		var ch: int = int(u.get("charges", -1))
		if r.is_unit_infinite_charges(str(u.get("type_id", ""))):
			lines.append("• Builder Charges Remaining: ∞ (Infinite)")
		elif ch > 0:
			lines.append("• Builder Charges Remaining: %d" % ch)

		var sres: String = str(udef.get("strategic_resource", ""))
		if not sres.is_empty():
			var sname: String = str(r.get_resource(sres).get("name", sres.capitalize()))
			var supplied: bool = CommandProcessor.nation_has_resource_access(st, r, unid, sres)
			lines.append("• Strategic Supply (%s): %s" % [sname, "✓ Active (+15% Combat)" if supplied else "○ None"])

		var upg: String = str(udef.get("upgrades_to", ""))
		if not upg.is_empty() and r.units.has(upg):
			lines.append("• Upgrades To: %s (retains all ★ Promotions)" % str(r.get_unit(upg).get("name", upg.capitalize())))

		var promo_lines: PackedStringArray = hud._format_unit_promotions_detailed(r, u)
		if not promo_lines.is_empty():
			lines.append("★ Earned Promotions & Active Stats:")
			for pl: String in promo_lines:
				lines.append("   " + pl)
		else:
			lines.append("• ★ Promotions: None yet (earn %d XP for Level 2)" % xp_need)

		var u_ab_list: Array = udef.get("abilities", []) as Array
		if not u_ab_list.is_empty():
			var tr_parts: PackedStringArray = PackedStringArray()
			for ab_v: Variant in u_ab_list:
				tr_parts.append(hud._format_ability_readable(r, str(ab_v)))
			lines.append("• Unit Traits: %s" % ", ".join(tr_parts))

		var ncol: Color = Color.from_string(str(u_disp.get("color", "#eab308")), Color(0.95, 0.76, 0.12))
		var bg: Color = Color(0.09, 0.17, 0.24, 0.96) if unid == hud._human_nid else Color(0.20, 0.10, 0.12, 0.96)
		hud._add_modal_card(card_title, "\n".join(lines), bg, ncol, thumb)

	# Tile & Garrison Context Card
	var tdef2: Dictionary = r.get_terrain(str(tile["terrain"]))
	var t_def_b: int = int(tdef2.get("defense_bonus", 0))
	var f2: String = str(tile.get("feature", ""))
	if not f2.is_empty():
		t_def_b += int(r.get_feature(f2).get("defense_bonus", 0))
	var tile_lines: PackedStringArray = PackedStringArray([
		"• Terrain: %s%s  |  Defense Bonus: +%d%%  |  Move Cost: %d" % [
			str(tdef2.get("name", tile["terrain"])),
			(" (" + str(r.get_feature(f2).get("name", f2)) + ")") if not f2.is_empty() else "",
			t_def_b, int(tdef2.get("move_cost", 1)),
		],
	])
	var city_here: Dictionary = st.get_city_at(cell)
	if not city_here.is_empty():
		var cstats_h: Dictionary = CommandProcessor.get_city_combat_stats(st, r, city_here)
		var ch_name: String = str(city_here["name"]) if st.has_met(hud._human_nid, str(city_here["nation_id"])) else "Unknown Settlement"
		tile_lines.append("• Settlement: %s (Pop %d • DEF %d • HP %d/%d)" % [
			ch_name, int(city_here["population"]), int(cstats_h["defense"]), int(city_here["hp"]), int(city_here["max_hp"]),
		])
	if bool(tile.get("raider_camp", false)):
		tile_lines.append("• Guarded Raider Camp — Defeat guards and step onto tile to clear for bounty!")
	hud._add_modal_card("Tile Position (%d,%d)" % [cell.x, cell.y], "\n".join(tile_lines), Color(0.09, 0.13, 0.20, 0.96), Color(0.36, 0.48, 0.66, 0.90))

	if not is_mine_lead and not st.is_raider_nation(lead_nid) and st.has_met(hud._human_nid, lead_nid):
		hud._add_modal_button("🤝 Open Diplomacy with %s" % lname, func() -> void: hud.open_world_hub_modal("diplomacy"))
	hud._add_modal_button("✕ Close", func() -> void: hud.close_modal())
	hud._configure_modal_layout(true, 700.0)
	hud.modal_backdrop.visible = true



func open_empire_hub_modal(active_tab: String = "cities") -> void:
	## Unified Empire Hub with sub-menus: 🏙 Cities | ⚔ Units | 💎 Resources & Yields | 🐫 Trade Routes.
	if hud._engine == null or hud._engine.state == null:
		return
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var nation: Dictionary = st.nations.get(hud._human_nid, {}) as Dictionary
	var my_cities: Array[Dictionary] = st.get_nation_cities(hud._human_nid)
	var my_units: Array[Dictionary] = st.get_nation_units(hud._human_nid)
	var summary: Dictionary = hud._engine.get_nation_resources_summary(hud._human_nid)
	var trade_sum: Dictionary = hud._engine.get_nation_trade_summary(hud._human_nid)
	var tr_active: Array = trade_sum.get("active_routes", []) as Array
	var tr_cap: int = int(trade_sum.get("cap", 1))
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))

	hud._clear_modal("🏛 %s — Empire Hub" % str(nation.get("name", hud._human_nid)))

	var tab_row: HFlowContainer = HFlowContainer.new()
	tab_row.add_theme_constant_override("h_separation", 8)
	tab_row.add_theme_constant_override("v_separation", 6)
	var eic_px: int = clampi(int(roundf(18.0 * hud._ui_scale)), 14, 24)
	for tab_def: Array in [
		["cities", "Cities (%d)" % my_cities.size(), "btn_zoom_city"],
		["units", "Units (%d)" % my_units.size(), "attack"],
		["resources", "Resources (%d)" % int(summary.get("total_owned", 0)), "ic_gem"],
		["trade", "Trade (%d/%d)" % [tr_active.size(), tr_cap], "ic_caravan"],
	]:
		var tid_tab: String = str(tab_def[0])
		var tb: Button = Button.new()
		var tlbl_e: String = ("● " if active_tab == tid_tab else "") + str(tab_def[1])
		IconLibrary.apply_button_icon(tb, hud._icons.get_icon(str(tab_def[2])), eic_px, tlbl_e, tlbl_e)
		tb.custom_minimum_size = Vector2(138, 42)
		if active_tab == tid_tab:
			UITheme.style_primary_button(tb, accent)
		tb.pressed.connect(func() -> void: open_empire_hub_modal(tid_tab))
		tab_row.add_child(tb)
	hud.modal_list.add_child(tab_row)

	var civ_def: Dictionary = r.get_nation(hud._human_nid)
	var civ_lines: PackedStringArray = PackedStringArray()
	var c_pros: Array = civ_def.get("pros", []) as Array
	var c_cons: Array = civ_def.get("cons", []) as Array
	if not c_pros.is_empty():
		var cp_s: PackedStringArray = PackedStringArray()
		for pv: Variant in c_pros:
			cp_s.append(str(pv))
		civ_lines.append("✅ Pros: " + " • ".join(cp_s))
	if not c_cons.is_empty():
		var cc_s: PackedStringArray = PackedStringArray()
		for cv: Variant in c_cons:
			cc_s.append(str(cv))
		civ_lines.append("⚠ Cons: " + " • ".join(cc_s))
	for uu: Dictionary in r.get_nation_unique_units(hud._human_nid):
		var rep_id: String = str(uu.get("replaces_unit", ""))
		var rep_s: String = (" (replaces %s)" % str(r.get_unit(rep_id).get("name", rep_id))) if not rep_id.is_empty() else ""
		civ_lines.append("⭐ Unique Unit: %s%s — %s" % [str(uu.get("name", "")), rep_s, str(uu.get("unique_note", ""))])
	if not civ_lines.is_empty():
		hud._add_modal_card("👑 %s (%s)" % [str(civ_def.get("name", hud._human_nid)), str(civ_def.get("leader", ""))], "\n".join(civ_lines), Color(0.11, 0.14, 0.22, 0.96), Color(0.95, 0.76, 0.12, 0.85))

	if active_tab == "cities":
		if my_cities.is_empty():
			hud._add_modal_info("No cities founded yet. Select your Settler and tap 🏛 Found!")
		else:
			my_cities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var a_idle: int = 1 if (not bool(a.get("is_puppet", false)) and (a.get("current_production", {}) as Dictionary).is_empty()) else 0
				var b_idle: int = 1 if (not bool(b.get("is_puppet", false)) and (b.get("current_production", {}) as Dictionary).is_empty()) else 0
				if a_idle != b_idle:
					return a_idle > b_idle
				return int(a.get("population", 1)) > int(b.get("population", 1))
			)
			for city: Dictionary in my_cities:
				var cid: String = str(city["id"])
				var cpos: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
				var cy: Dictionary = CommandProcessor.compute_city_yields(st, r, city)
				var cur_p: Dictionary = city.get("current_production", {}) as Dictionary
				var is_puppet: bool = bool(city.get("is_puppet", false))
				var is_besieged: bool = CommandProcessor.is_city_besieged(st, r, city)
				var gov_tag: String = ""
				if bool(city.get("governor", false)):
					var gp_id: String = str(city.get("governor_personality", ""))
					var gp_def: Dictionary = r.get_governor(gp_id) if not gp_id.is_empty() else {}
					gov_tag = " • Gov: %s" % str(gp_def.get("name", "Auto"))
				var badge: String = " [P]" if is_puppet else (" [SIEGE]" if is_besieged else "")
				var build_s: String = "IDLE"
				if not cur_p.is_empty():
					var pinfo: Dictionary = hud._get_production_progress_info(st, r, city, cy)
					build_s = "%s" % str(pinfo["name"]) if bool(pinfo["is_project"]) else "%s %d%% (~%dT)" % [str(pinfo["name"]), int(pinfo["pct"]), int(pinfo["turns_left"])]

				var row: HBoxContainer = HBoxContainer.new()
				row.add_theme_constant_override("separation", 6)

				var jump_btn: Button = Button.new()
				jump_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				jump_btn.custom_minimum_size = Vector2(0, 54)
				jump_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				var y_clean_c: String = hud._format_yield_line(r, cy)
				var jump_txt: String = "%s%s%s • Pop %d • %d Bldgs\n   Building: %s  |  %s" % [
					str(city["name"]), badge, gov_tag, int(city["population"]), (city.get("buildings", []) as Array).size(),
					build_s, y_clean_c,
				]
				IconLibrary.apply_button_icon(jump_btn, hud._icons.get_icon("ic_city"), clampi(int(roundf(22.0 * hud._ui_scale)), 18, 28), jump_txt, jump_txt)
				if not is_puppet and cur_p.is_empty():
					UITheme.style_primary_button(jump_btn, accent)
				jump_btn.pressed.connect(func() -> void:
					hud.close_modal()
					hud.jump_to_cell_requested.emit(cpos)
				)
				row.add_child(jump_btn)

				var view_btn: Button = Button.new()
				IconLibrary.apply_button_icon(view_btn, hud._icons.get_icon("btn_zoom_city"), clampi(int(roundf(24.0 * hud._ui_scale)), 20, 30), "", "🏙", "Inspect City Grandeur View")
				view_btn.custom_minimum_size = Vector2(52, 54)
				view_btn.pressed.connect(func() -> void:
					hud.close_modal()
					hud.focus_city_grandeur_requested.emit(cid)
				)
				row.add_child(view_btn)

				var mng_btn: Button = Button.new()
				IconLibrary.apply_button_icon(mng_btn, hud._icons.get_icon("ic_settings"), clampi(int(roundf(24.0 * hud._ui_scale)), 20, 30), "", "⚙", "Manage City Production")
				mng_btn.custom_minimum_size = Vector2(52, 54)
				mng_btn.pressed.connect(func() -> void: hud.open_city_production_modal(cid))
				row.add_child(mng_btn)
				hud.modal_list.add_child(row)

	elif active_tab == "units":
		if my_units.is_empty():
			hud._add_modal_info("No active units in your empire.")
		else:
			my_units.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var a_prom: int = 1 if not hud._engine.get_available_promotions(a).is_empty() else 0
				var b_prom: int = 1 if not hud._engine.get_available_promotions(b).is_empty() else 0
				if a_prom != b_prom:
					return a_prom > b_prom
				var a_ready: int = 1 if (float(a.get("moves_left", 0.0)) > 0.001 and not bool(a.get("acted_this_turn", false))) else 0
				var b_ready: int = 1 if (float(b.get("moves_left", 0.0)) > 0.001 and not bool(b.get("acted_this_turn", false))) else 0
				if a_ready != b_ready:
					return a_ready > b_ready
				return int(a.get("hp", 0)) > int(b.get("hp", 0))
			)
			for u: Dictionary in my_units:
				var uid: String = str(u["id"])
				var utype: String = str(u["type_id"])
				var udef: Dictionary = r.get_unit(utype)
				var can_prom: bool = not hud._engine.get_available_promotions(u).is_empty()
				var ready: bool = float(u.get("moves_left", 0.0)) > 0.001 and not bool(u.get("acted_this_turn", false))
				var st_tag: String = " [★]" if can_prom else (" [▶]" if ready else " [✓]")
				var ch: int = int(u.get("charges", -1))
				var ch_s: String = " • ∞ Chg" if r.is_unit_infinite_charges(utype) else (" • %d Chg" % ch if ch > 0 else "")
				var lvl_u: int = int(u.get("level", 1))
				var promo_s: String = hud._format_unit_promotions_compact(r, u)
				var lvl_s: String = " L%d" % lvl_u if (lvl_u > 1 or not promo_s.is_empty()) else ""
				var eff_s: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, u, "strength")))
				var eff_r: int = int(round(CommandProcessor.get_effective_unit_stat(st, r, u, "ranged_strength")))
				var pwr_s: String = " • STR %d" % eff_s if eff_s > 0 else ""
				if eff_r > 0:
					pwr_s += "/RNG %d" % eff_r
				var promo_line: String = ("\n   " + promo_s) if not promo_s.is_empty() else ""
				var u_thumb: TextureRect = hud._make_unit_thumb_rect(utype, 42.0 * hud._ui_scale)
				var u_ic_pre: String = "" if u_thumb != null else (hud._unit_icon(udef) + " ")
				var urow: HBoxContainer = HBoxContainer.new()
				urow.add_theme_constant_override("separation", 8)
				if u_thumb != null:
					urow.add_child(u_thumb)
				var btn: Button = Button.new()
				btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				btn.custom_minimum_size = Vector2(0, roundf(50.0 * hud._ui_scale))
				btn.text = "%s%s%s%s — (%d,%d)\n   HP %d/%d%s • %.1f/%.1f MP • %s%s%s" % [
					u_ic_pre, str(udef.get("name", utype)), lvl_s, st_tag,
					int(u["x"]), int(u["y"]),
					int(u["hp"]), int(u["max_hp"]), pwr_s,
					float(u["moves_left"]), float(u["max_moves"]),
					str(u.get("stance", "balanced")).capitalize(), ch_s, promo_line,
				]
				btn.pressed.connect(func() -> void:
					hud.close_modal()
					hud.jump_to_unit_requested.emit(uid)
				)
				if can_prom:
					UITheme.style_primary_button(btn, accent)
				urow.add_child(btn)
				hud.modal_list.add_child(urow)

	elif active_tab == "trade":
		var acc_res: Dictionary = trade_sum.get("accessible", {}) as Dictionary
		var strat_l: Array = acc_res.get("strategic", []) as Array
		var lux_l: Array = acc_res.get("luxury", []) as Array
		var imp_l: Array = acc_res.get("imported", []) as Array
		var strat_names: PackedStringArray = PackedStringArray()
		for sr: Variant in strat_l:
			strat_names.append(str(r.get_resource(str(sr)).get("name", str(sr))))
		var lux_names: PackedStringArray = PackedStringArray()
		for lr: Variant in lux_l:
			lux_names.append(str(r.get_resource(str(lr)).get("name", str(lr))))
		var supply_lines: PackedStringArray = PackedStringArray([
			"• Trade Route Capacity: %d / %d Active (expand via Currency, Compass, Banking, Mercantile Charter, Republic)" % [tr_active.size(), tr_cap],
			"• Strategic Supply (+15%% Combat & -20%% Train Cost): %s" % (", ".join(strat_names) if not strat_names.is_empty() else "None yet — improve Iron/Horses or import in 🤝 Diplomacy"),
			"• Luxury Empire Bonus (+2🪙 & +2🎭 each): %s (%d unique = +%d🪙 +%d🎭/t)" % [
				", ".join(lux_names) if not lux_names.is_empty() else "None yet",
				lux_l.size(), lux_l.size() * 2, lux_l.size() * 2,
			],
		])
		if not imp_l.is_empty():
			supply_lines.append("• Active Diplomatic Imports: %s" % ", ".join(PackedStringArray(imp_l)))
		hud._add_modal_card("🐫 Trade Network & Strategic Supply", "\n".join(supply_lines), Color(0.09, 0.16, 0.24, 0.96), Color(0.92, 0.74, 0.24, 0.92))

		hud._add_modal_info("ACTIVE TRADE ROUTES (%d / %d)" % [tr_active.size(), tr_cap])
		if tr_active.is_empty():
			hud._add_modal_info(" • No active trade routes yet. Pick any destination below!")
		else:
			for rv: Variant in tr_active:
				var rt: Dictionary = rv as Dictionary
				var rid_route: String = str(rt["id"])
				var kind_s: String = "🌍 Intl" if str(rt["kind"]) == "international" else "🏠 Domestic"
				var y_s: String = hud._format_yield_icons(r, rt.get("sender_yields", {}) as Dictionary)
				var row_r: HBoxContainer = HBoxContainer.new()
				row_r.add_theme_constant_override("separation", 6)
				var info_l: Control = hud._icons.make_rich_label(
					"%s: %s → %s (%s)\n   Yields: %s" % [kind_s, str(rt["from_name"]), str(rt["to_name"]), str(rt["to_nation_name"]), y_s],
					clampi(int(roundf(14.0 * hud._ui_scale)), 12, 20),
					Color(0.95, 0.92, 0.85),
					clampi(int(roundf(16.0 * hud._ui_scale)), 13, 22),
					true
				)
				row_r.add_child(info_l)
				var cancel_b: Button = Button.new()
				hud._icons.apply_auto_button_icon(cancel_b, "✕ Cancel", clampi(int(roundf(18.0 * hud._ui_scale)), 14, 24))
				cancel_b.custom_minimum_size = Vector2(96, 44)
				cancel_b.pressed.connect(func() -> void:
					hud.cancel_trade_route_requested.emit(rid_route)
					open_empire_hub_modal("trade")
				)
				row_r.add_child(cancel_b)
				hud.modal_list.add_child(row_r)

		var cands: Array = trade_sum.get("candidates", []) as Array
		if tr_active.size() >= tr_cap:
			hud._add_modal_info("🔒 Capacity full (%d/%d). Cancel an active route or unlock more capacity." % [tr_active.size(), tr_cap])
		elif cands.is_empty():
			hud._add_modal_info(" • Found a 2nd city (Domestic 🌾⚒) or meet a peaceful rival city (International 🪙🔬) to open routes!")
		else:
			hud._add_modal_info("ESTABLISH NEW TRADE ROUTE (%d slot(s) free)" % (tr_cap - tr_active.size()))
			var shown_c: int = 0
			for cv: Variant in cands:
				var c: Dictionary = cv as Dictionary
				var fcid: String = str(c["from_city_id"])
				var tcid: String = str(c["to_city_id"])
				var kind_lbl: String = "🌍 Intl" if str(c["kind"]) == "international" else "🏠 Domestic"
				var y_s2: String = hud._format_yield_icons(r, c.get("sender_yields", {}) as Dictionary)
				var b_est: Button = hud._add_modal_button("🐫 %s: %s → %s (%s)\n   Grants %s  •  Tap to Start" % [
					kind_lbl, str(c["from_name"]), str(c["to_name"]), str(c["to_nation_name"]), y_s2,
				], func() -> void:
					hud.establish_trade_route_requested.emit(fcid, tcid)
					open_empire_hub_modal("trade")
				)
				if str(c["kind"]) == "international":
					UITheme.style_primary_button(b_est, accent)
				shown_c += 1
				if shown_c >= 12:
					break

		var deals: Array = trade_sum.get("active_deals", []) as Array
		if not deals.is_empty():
			hud._add_modal_info("💎 ACTIVE DIPLOMATIC RESOURCE DEALS (%d)" % deals.size())
			for dv: Variant in deals:
				var dl: Dictionary = dv as Dictionary
				var rname_d: String = str(r.get_resource(str(dl["resource_id"])).get("name", str(dl["resource_id"])))
				var dir_s: String = "Importing" if str(dl["to_nation_id"]) == hud._human_nid else "Exporting"
				var partner_id: String = str(dl["from_nation_id"]) if dir_s == "Importing" else str(dl["to_nation_id"])
				var partner_name: String = str((st.nations.get(partner_id, {}) as Dictionary).get("name", partner_id))
				hud._add_modal_info(" • %s %s (%s) — %d Turns remaining" % [dir_s, rname_d, partner_name, int(dl.get("turns_left", 0))])

	else:
		var income: Dictionary = hud._engine.get_nation_income(hud._human_nid)
		var stockpiles: Dictionary = nation.get("yield_stockpiles", {}) as Dictionary
		var curr_yid: String = r.get_yield_id_for_role("currency", "gold")
		var exp_yid: String = r.get_yield_id_for_role("expansion", "culture")

		var y_lines: PackedStringArray = PackedStringArray()
		for yid: String in r.get_yield_ids():
			var ydef: Dictionary = r.get_yield(yid)
			var yname: String = str(ydef.get("name", yid.capitalize()))
			var delta: int = int(income.get(yid, 0))
			var sign_s: String = "+" if delta >= 0 else ""
			var extra: String = ""
			if yid == curr_yid:
				extra = "  |  Treasury: %d (Upkeep -%d/t)" % [int(nation.get("treasury", 0)), int(summary.get("unit_upkeep", 0))]
			elif yid == exp_yid:
				extra = "  |  Policy Pts: %d" % int(nation.get("policy_points", 0))
			elif int(stockpiles.get(yid, 0)) > 0:
				extra = "  |  Stockpile: %d" % int(stockpiles.get(yid, 0))
			y_lines.append("• %s %s: %s%d/t%s" % [hud._yield_icon(r, yid), yname, sign_s, delta, extra])
		hud._add_modal_card("Empire Yields Per Turn", "\n".join(y_lines), Color(0.09, 0.15, 0.23, 0.96), Color(0.30, 0.48, 0.68, 0.90))

		if int(nation.get("deficit_turns", 0)) > 0:
			hud._add_modal_info("⚠ TREASURY DEFICIT ACTIVE: -10% unit combat strength until income turns positive!")

		hud._add_modal_info("💎 CONTROLLED RESOURCES (%d improved / %d owned)" % [int(summary["total_improved"]), int(summary["total_owned"])])
		var res_list: Array = summary.get("resources", []) as Array
		if res_list.is_empty():
			hud._add_modal_info(" • No map resources inside your borders yet. Found cities or Buy Tiles near resources!")
		else:
			for rv: Variant in res_list:
				var entry: Dictionary = rv as Dictionary
				var rcat_s: String = str(r.get_resource(str(entry["id"])).get("category", "bonus")).capitalize()
				var y_txt: String = hud._describe_yield_dict(r, entry.get("yields", {}) as Dictionary)
				var owned: int = int(entry["owned"])
				var imp: int = int(entry["improved"])
				var status_s: String = "Improved ✓" if imp >= owned else "%d Unimproved ★" % (owned - imp)
				var unimp_cells: Array = entry.get("unimproved_cells", []) as Array
				var all_cells: Array = entry.get("cells", []) as Array
				var jump_cell: Vector2i = (unimp_cells[0] as Vector2i) if not unimp_cells.is_empty() else (all_cells[0] as Vector2i)
				hud._add_modal_button("💎 %s [%s] — %d (%s)\n   %s  → Jump" % [str(entry["name"]), rcat_s, owned, status_s, y_txt], func() -> void:
					hud.close_modal()
					hud.jump_to_cell_requested.emit(jump_cell)
				)

		var goods_totals: Dictionary = summary.get("goods", {}) as Dictionary
		if not goods_totals.is_empty() or not r.goods.is_empty():
			hud._add_modal_info("⚖ TRADE GOODS STOCKPILES")
			if goods_totals.is_empty():
				hud._add_modal_info(" • No trade goods stockpiled yet.")
			else:
				for gid_var: Variant in goods_totals.keys():
					var gid: String = str(gid_var)
					var gdef: Dictionary = r.get_good(gid)
					hud._add_modal_info(" • %s: %d stored" % [str(gdef.get("name", gid.capitalize())), int(goods_totals[gid])])

	hud._configure_modal_layout(true, 800.0)
	hud.modal_backdrop.visible = true



func open_promotion_modal(unit_id: String) -> void:
	if hud._engine == null or hud._engine.state == null or not hud._engine.state.units.has(unit_id):
		return
	var r: Ruleset = hud._engine.ruleset
	var unit: Dictionary = hud._engine.state.units[unit_id] as Dictionary
	var utype: String = str(unit["type_id"])
	var udef: Dictionary = r.get_unit(utype)
	var uname: String = str(udef.get("name", utype))
	var lvl: int = int(unit.get("level", 1))
	var avail_promos: Array[Dictionary] = hud._engine.get_available_promotions(unit)
	if avail_promos.is_empty():
		hud._clear_modal("★ %s — Veteran Status (L%d)" % [uname, lvl])
	else:
		hud._clear_modal("★ Promote %s (L%d → L%d • +25 HP)" % [uname, lvl, lvl + 1])

	var active_compact: String = hud._format_unit_promotions_compact(r, unit)
	var promo_summary: String = ("Active (persists on upgrade): %s" % active_compact) if not active_compact.is_empty() else "Choose a Veteran Promotion (+25 HP heal; persists across upgrades)."
	var u_thumb: TextureRect = hud._make_unit_thumb_rect(utype, 48.0 * hud._ui_scale)
	if u_thumb != null or not active_compact.is_empty():
		hud._add_modal_card(
			"%s • Level %d Veteran" % [uname, lvl],
			promo_summary,
			Color(0.09, 0.17, 0.18, 0.96),
			Color(0.95, 0.78, 0.22, 0.92),
			u_thumb
		)

	if avail_promos.is_empty():
		var is_civ_u: bool = str(udef.get("role", "combat")) == "civilian" or (int(udef.get("strength", 0)) <= 0 and int(udef.get("ranged_strength", 0)) <= 0)
		var xp_now: int = int(unit.get("xp", 0))
		var xp_need: int = CommandProcessor.get_xp_for_next_level(r, lvl)
		var empty_msg: String
		if is_civ_u:
			empty_msg = "Civilian units do not receive combat promotions."
		elif xp_now < xp_need:
			empty_msg = "Needs %d XP for Level %d (currently %d XP)." % [xp_need, lvl + 1, xp_now]
		else:
			empty_msg = "This veteran has already unlocked all eligible promotions for its unit class!"
		hud._add_modal_card("No New Promotions Available", empty_msg, Color(0.11, 0.15, 0.22, 0.96), Color(0.42, 0.56, 0.74, 0.90))
		hud._add_modal_button("✕ Close", func() -> void: hud.close_modal())
		hud._configure_modal_layout(true, 620.0)
		hud.modal_backdrop.visible = true
		return

	var vp_now: Vector2 = hud.get_viewport().get_visible_rect().size if (hud.is_inside_tree() and hud.get_viewport() != null) else Vector2(1280.0, 720.0)
	if vp_now.x <= 100.0:
		vp_now.x = 1280.0
	var promo_safe_w: float = maxf(320.0, vp_now.x - float(hud._safe_insets.get("left", 0.0)) - float(hud._safe_insets.get("right", 0.0)) - 44.0)
	var pgrid: GridContainer = GridContainer.new()
	pgrid.name = "PromotionGrid"
	pgrid.columns = 2 if (avail_promos.size() >= 2 and promo_safe_w >= roundf(440.0 * hud._ui_scale)) else 1
	pgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pgrid.add_theme_constant_override("h_separation", 8)
	pgrid.add_theme_constant_override("v_separation", 6)

	var accent_gold: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var tier_romans: Array[String] = ["I", "I", "II", "III"]
	var btn_min_w: float = roundf(180.0 * hud._ui_scale) if pgrid.columns >= 2 else 0.0
	for pdef: Dictionary in avail_promos:
		var pid: String = str(pdef["id"])
		var tier_i: int = clampi(int(pdef.get("tier", 1)), 1, 3)
		var tier_tag: String = "[%s]" % tier_romans[tier_i]
		var stat_s: String = hud._format_promotion_stat_short(r, pdef)
		var stat_tag: String = (" • %s" % stat_s) if not stat_s.is_empty() else ""
		var pbtn: Button = Button.new()
		pbtn.name = "PromoBtn_" + pid
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pbtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pbtn.custom_minimum_size = Vector2(btn_min_w, roundf(54.0 * hud._ui_scale))
		pbtn.add_theme_font_size_override("font_size", clampi(int(roundf(14.5 * hud._ui_scale)), 12, 21))
		var ptxt: String = "%s %s%s\n%s" % [tier_tag, str(pdef.get("name", pid)), stat_tag, str(pdef.get("description", ""))]
		IconLibrary.apply_button_icon(pbtn, hud._icons.get_icon("star"), clampi(int(roundf(22.0 * hud._ui_scale)), 18, 28), ptxt, "%s ★ %s%s\n%s" % [tier_tag, str(pdef.get("name", pid)), stat_tag, str(pdef.get("description", ""))])
		if tier_i >= 3:
			UITheme.style_primary_button(pbtn, accent_gold)
		elif tier_i == 2:
			var t2_sb: StyleBoxFlat = StyleBoxFlat.new()
			t2_sb.bg_color = Color(0.10, 0.22, 0.30, 0.96)
			t2_sb.border_color = Color(0.32, 0.80, 0.96, 0.92)
			t2_sb.set_border_width_all(2)
			t2_sb.set_corner_radius_all(8)
			t2_sb.set_content_margin_all(8)
			pbtn.add_theme_stylebox_override("normal", t2_sb)
		pbtn.pressed.connect(func() -> void:
			hud.promotion_selected.emit(unit_id, pid)
			hud.close_modal()
		)
		pgrid.add_child(pbtn)
	hud.modal_list.add_child(pgrid)
	hud._configure_modal_layout(true, 760.0)
	hud.modal_backdrop.visible = true
