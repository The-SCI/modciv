class_name HudDiplomacy
extends RefCounted
## World Hub (Diplomacy, Treaties, Victory race, Turn Log) and Victory summary modals.

var hud


func _init(p_hud) -> void:
	hud = p_hud


func open_world_hub_modal(active_tab: String = "victory", restore_scroll_y: int = -1) -> void:
	## Unified World & Rivals Hub with sub-menus: 🏆 Victory Race | 🤝 Diplomacy | 🏰 City-States | 📰 Turn Log.
	if hud._engine == null or hud._engine.state == null:
		return
	var st: GameState = hud._engine.state
	var r: Ruleset = hud._engine.ruleset
	var my_n: Dictionary = st.nations[hud._human_nid] as Dictionary
	var accent: Color = r.get_theme_color("accent", Color(0.95, 0.76, 0.12))
	var threats: Array[Dictionary] = hud._engine.get_rival_victory_threats(hud._human_nid)
	var title_tag: String = "  ⚠ %d THREAT" % threats.size() if not threats.is_empty() else ""

	hud._clear_modal("🌐 World & Rivals%s" % title_tag)

	var tab_row: HFlowContainer = HFlowContainer.new()
	tab_row.add_theme_constant_override("h_separation", 6)
	tab_row.add_theme_constant_override("v_separation", 6)
	var vic_lbl: String = "Race (!)" if not threats.is_empty() else "Victory"
	var hub_tabs: Array = [
		["victory", vic_lbl, "ic_trophy"],
		["diplomacy", "Diplomacy (Trust %d)" % int(my_n.get("trust", 75)), "ic_diplomacy"],
	]
	if st.is_mechanic_enabled("city_states", r, true) and not r.city_states.is_empty():
		var met_cs_cnt: int = 0
		for cs_v0: Variant in st.city_states.values():
			var cs0: Dictionary = cs_v0 as Dictionary
			if not bool(cs0.get("annexed", false)) and (cs0.get("met_by", []) as Array).has(hud._human_nid):
				met_cs_cnt += 1
		var cs_tab_lbl: String = "City-States (%d)" % met_cs_cnt if met_cs_cnt > 0 else "City-States"
		hub_tabs.append(["city_states", cs_tab_lbl, "ic_fortress"])
	hub_tabs.append(["log", "Turn Log", "ic_list"])
	var tab_fs_w: int = clampi(int(roundf(14.5 * hud._ui_scale)), 12, 20)
	var tab_ic_w: int = clampi(int(roundf(18.0 * hud._ui_scale)), 14, 24)
	for tab_def: Array in hub_tabs:
		var tid_tab: String = str(tab_def[0])
		var tb: Button = Button.new()
		tb.name = "WorldHubTab_" + tid_tab
		IconLibrary.apply_button_icon(tb, hud._icons.get_icon(str(tab_def[2])), tab_ic_w, str(tab_def[1]), str(tab_def[1]), str(tab_def[1]))
		tb.custom_minimum_size = Vector2(114, 42)
		tb.add_theme_font_size_override("font_size", tab_fs_w)
		if active_tab == tid_tab:
			UITheme.style_primary_button(tb, accent)
		tb.pressed.connect(func() -> void: open_world_hub_modal(tid_tab))
		tab_row.add_child(tb)
	hud.modal_list.add_child(tab_row)

	if active_tab == "victory":
		if not threats.is_empty():
			var alert_lines: PackedStringArray = PackedStringArray()
			for th: Dictionary in threats:
				var icon_a: String = "🔴" if str(th["alert_level"]) == "critical" else "🟠"
				alert_lines.append("%s %s — %s (%d%%): %s" % [
					icon_a, str(th["nation_name"]), str(th["victory_name"]), int(th["pct"]), str(th["detail"]),
				])
			alert_lines.append("Tip: Slow rivals by declaring war in 🤝 Diplomacy, capturing their key cities, or racing ahead!")
			hud._add_modal_card(
				"⚠ RIVAL VICTORY THREAT ALERT",
				"\n".join(alert_lines),
				Color(0.26, 0.08, 0.08, 0.96),
				Color(0.95, 0.30, 0.24, 0.95)
			)

		for row: Dictionary in hud._engine.get_victory_progress(hud._human_nid):
			var vcard: PanelContainer = PanelContainer.new()
			var vsb: StyleBoxFlat = StyleBoxFlat.new()
			vsb.bg_color = Color(0.15, 0.10, 0.065, 0.94)
			vsb.border_color = Color(0.84, 0.68, 0.34, 0.78)
			vsb.set_border_width_all(0)
			vsb.border_width_left = 3
			vsb.border_width_bottom = 1
			vsb.set_corner_radius_all(6)
			vsb.set_content_margin_all(8)
			vcard.add_theme_stylebox_override("panel", vsb)

			var vvb: VBoxContainer = VBoxContainer.new()
			vvb.add_theme_constant_override("separation", 5)

			var vhead: Label = Label.new()
			vhead.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vhead.add_theme_font_size_override("font_size", 15)
			vhead.add_theme_color_override("font_color", Color(0.98, 0.94, 0.78))
			var vdesc: String = str(row.get("description", ""))
			vhead.text = "★ %s%s" % [str(row["name"]), (" — " + vdesc) if not vdesc.is_empty() else ""]
			vvb.add_child(vhead)

			var standings: Array = row.get("standings", []) as Array
			if standings.is_empty():
				var sum_l: Label = Label.new()
				sum_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				sum_l.text = str(row.get("summary", ""))
				vvb.add_child(sum_l)
			else:
				for s_var: Variant in standings:
					var s: Dictionary = s_var as Dictionary
					var nid: String = str(s["nation_id"])
					var pct: int = int(s["pct"])
					var is_me: bool = (nid == hud._human_nid)
					var col_h: String = str(s.get("color", "#64748b"))
					var acc_h: String = str(s.get("accent_color", "#1e293b"))
					var semb: String = str(s.get("emblem", "?"))
					var ncol: Color = Color.from_string(col_h, accent)
					var warn_s: String = " 🔴" if (not is_me and str(s.get("alert_level", "none")) == "critical") else (" 🟠" if (not is_me and str(s.get("alert_level", "none")) == "warning") else "")
					var bar_txt: String = "%s%s: %d%% — %s%s" % [
						str(s["nation_name"]), " (YOU)" if is_me else "", pct, str(s["detail"]), warn_s,
					]
					var srow: HBoxContainer = HBoxContainer.new()
					srow.add_theme_constant_override("separation", 8)
					var v_is_unmet: bool = (not is_me) and (semb == "?" or not st.has_met(hud._human_nid, nid))
					var vbadge: PanelContainer = hud._make_civ_color_badge(col_h, acc_h, semb, roundf(28.0 * hud._ui_scale), nid, v_is_unmet)
					vbadge.name = "VictoryColorBadge_" + nid
					srow.add_child(vbadge)
					var sbar: ProgressBar = hud._make_labeled_progress_bar(pct, 100, bar_txt, ncol.darkened(0.18))
					sbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					srow.add_child(sbar)
					vvb.add_child(srow)

			vcard.add_child(vvb)
			hud.modal_list.add_child(vcard)

	elif active_tab == "diplomacy":
		var unmet_cnt: int = 0
		for other: String in st.nation_order:
			if other == hud._human_nid:
				continue
			if not st.has_met(hud._human_nid, other):
				unmet_cnt += 1
				continue
			var on: Dictionary = st.nations[other] as Dictionary
			var col_hex: String = str(on.get("color", "#64748b"))
			var acc_hex: String = str(on.get("accent_color", "#1e293b"))
			var civ_emb: String = str(on.get("emblem", other.substr(0, 2).to_upper()))
			var civ_col: Color = Color.from_string(col_hex, Color(0.35, 0.55, 0.85))
			var status: String = st.get_relation(hud._human_nid, other).to_upper()
			if bool(on.get("eliminated", false)):
				status = "ELIMINATED"
			elif st.is_vassal_of(other, hud._human_nid):
				status = "VASSAL (25%)"
			var op: Dictionary = st.get_diplomacy_opinion(other, hud._human_nid, hud._engine.ruleset)
			var score: int = int(op["score"])
			var reason_parts: PackedStringArray = PackedStringArray()
			for rr_v: Variant in op.get("reasons", []):
				var rr: Dictionary = rr_v as Dictionary
				var d: int = int(rr["delta"])
				reason_parts.append("%s (%s%d)" % [str(rr["label"]), "+" if d >= 0 else "", d])
			var reasons_txt: String = ", ".join(reason_parts) if not reason_parts.is_empty() else "Neutral history"
			var r_civ: Dictionary = hud._engine.ruleset.get_nation(other)
			var trait_lines: PackedStringArray = PackedStringArray()
			var r_pros: Array = r_civ.get("pros", []) as Array
			var r_cons: Array = r_civ.get("cons", []) as Array
			if not r_pros.is_empty():
				trait_lines.append("✅ " + str(r_pros[0]))
			if not r_cons.is_empty():
				trait_lines.append("⚠ " + str(r_cons[0]))
			var r_uunits: Array[Dictionary] = hud._engine.ruleset.get_nation_unique_units(other)
			if not r_uunits.is_empty():
				trait_lines.append("⭐ %s" % str(r_uunits[0].get("name", "")))

			# Styled Civilization Diplomacy Card in warm espresso-walnut with civ-colored left banner stripe!
			var dcard: PanelContainer = PanelContainer.new()
			var dsb: StyleBoxFlat = StyleBoxFlat.new()
			dsb.bg_color = Color(0.15, 0.10, 0.065, 0.94)
			dsb.border_color = civ_col
			dsb.set_border_width_all(0)
			dsb.border_width_left = 5
			dsb.border_width_bottom = 1
			dsb.set_corner_radius_all(6)
			dsb.set_content_margin_all(int(roundf(9.0 * hud._ui_scale)))
			dcard.add_theme_stylebox_override("panel", dsb)

			var dvb: VBoxContainer = VBoxContainer.new()
			dvb.add_theme_constant_override("separation", 5)

			var head_row: HBoxContainer = HBoxContainer.new()
			head_row.add_theme_constant_override("separation", 8)
			var cbadge: PanelContainer = hud._make_civ_color_badge(col_hex, acc_hex, civ_emb, roundf(36.0 * hud._ui_scale), other, false)
			cbadge.name = "CivColorBadge_" + other
			head_row.add_child(cbadge)

			var portraits_lib: PortraitLibrary = hud.get_portrait_library()
			var r_ptex: Texture2D = portraits_lib.get_leader_portrait(other) if portraits_lib != null else null
			if r_ptex != null:
				var pframe_d: PanelContainer = PanelContainer.new()
				pframe_d.name = "DiploLeaderPortrait_" + other
				pframe_d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				var pfsb_d: StyleBoxFlat = StyleBoxFlat.new()
				pfsb_d.bg_color = civ_col.darkened(0.65)
				pfsb_d.border_color = civ_col
				pfsb_d.set_border_width_all(2)
				pfsb_d.set_corner_radius_all(6)
				pfsb_d.set_content_margin_all(2)
				pframe_d.add_theme_stylebox_override("panel", pfsb_d)
				var ptr_d: TextureRect = TextureRect.new()
				ptr_d.texture = r_ptex
				ptr_d.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				ptr_d.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
				var ppx_d: float = roundf(46.0 * hud._ui_scale)
				ptr_d.custom_minimum_size = Vector2(ppx_d, ppx_d)
				pframe_d.add_child(ptr_d)
				head_row.add_child(pframe_d)

			var head_mid: VBoxContainer = VBoxContainer.new()
			head_mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			head_mid.add_theme_constant_override("separation", 3)

			var r_pers_title: String = str(r_civ.get("personality_title", ""))
			var r_pers_desc: String = str(r_civ.get("personality_desc", ""))
			var r_pers_quote: String = str(r_civ.get("personality_quote", ""))

			var name_fs_d: int = clampi(int(roundf(16.5 * hud._ui_scale)), 13, 25)
			var name_rtl: RichTextLabel = hud._icons.make_rich_label(
				"%s • %s • 🔬 %d  🏛 %d" % [
					str(on.get("name", other)), status,
					(on.get("unlocked_techs", []) as Array).size(),
					st.get_nation_cities(other).size(),
				],
				name_fs_d, Color(0.98, 0.96, 0.90), clampi(int(roundf(17.0 * hud._ui_scale)), 14, 24), false
			)
			name_rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			head_mid.add_child(name_rtl)

			var sub_fs_d: int = clampi(int(roundf(13.0 * hud._ui_scale)), 11, 19)
			var sub_leader_rtl: RichTextLabel = hud._icons.make_rich_label(
				"👑 %s%s" % [
					str(on.get("leader", "")),
					("  •  ★ " + r_pers_title) if not r_pers_title.is_empty() else "",
				],
				sub_fs_d, Color(0.96, 0.86, 0.56), clampi(int(roundf(15.0 * hud._ui_scale)), 12, 20), false
			)
			sub_leader_rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			head_mid.add_child(sub_leader_rtl)

			# Visual -100 ... +100 Relation Meter
			var rel_row: HBoxContainer = HBoxContainer.new()
			rel_row.add_theme_constant_override("separation", 6)
			var meter: ProgressBar = ProgressBar.new()
			meter.name = "RelationMeter_" + other
			meter.min_value = -100.0
			meter.max_value = 100.0
			meter.value = float(clampi(score, -100, 100))
			meter.show_percentage = false
			meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			meter.custom_minimum_size = Vector2(120.0, roundf(12.0 * hud._ui_scale))
			meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var m_bg: StyleBoxFlat = StyleBoxFlat.new()
			m_bg.bg_color = Color(0.10, 0.12, 0.18, 0.95)
			m_bg.set_corner_radius_all(5)
			var m_fill: StyleBoxFlat = StyleBoxFlat.new()
			m_fill.bg_color = Color(0.24, 0.84, 0.48) if score >= 20 else (Color(0.94, 0.72, 0.22) if score >= -15 else Color(0.92, 0.28, 0.30))
			m_fill.set_corner_radius_all(5)
			meter.add_theme_stylebox_override("background", m_bg)
			meter.add_theme_stylebox_override("fill", m_fill)
			rel_row.add_child(meter)

			var op_lbl: Label = Label.new()
			op_lbl.text = "Op %s%d" % ["+" if score >= 0 else "", score]
			op_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * hud._ui_scale)), 11, 19))
			op_lbl.add_theme_color_override("font_color", m_fill.bg_color.lightened(0.20))
			rel_row.add_child(op_lbl)
			head_mid.add_child(rel_row)
			head_row.add_child(head_mid)

			# Collapsible Deal & Opinion History toggle (keeps card compact even with 7 rivals!)
			var pers_lines: PackedStringArray = PackedStringArray()
			if not r_pers_title.is_empty():
				pers_lines.append("👑 %s — %s" % [r_pers_title, r_pers_desc])
			if not r_pers_quote.is_empty():
				pers_lines.append("“%s”" % r_pers_quote)
			var pers_block: String = ("\n" + "\n".join(pers_lines)) if not pers_lines.is_empty() else ""
			var hist_raw: String = reasons_txt + pers_block + (("\n" + "  •  ".join(trait_lines)) if not trait_lines.is_empty() else "")
			var hist_box: RichTextLabel = hud._icons.make_rich_label(
				hist_raw,
				clampi(int(roundf(13.5 * hud._ui_scale)), 11, 20),
				Color(0.88, 0.86, 0.78)
			)
			hist_box.name = "DiploHistory_" + other
			hist_box.visible = false
			hist_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL

			var dic_px: int = clampi(int(roundf(16.0 * hud._ui_scale)), 13, 22)
			var hist_btn: Button = Button.new()
			hist_btn.name = "DiploHistoryBtn_" + other
			IconLibrary.apply_button_icon(hist_btn, hud._icons.get_icon("btn_inspect"), dic_px, "Info", "ℹ Info", "Show / Hide Leader Personality, Opinion Breakdown & Civ Traits")
			hist_btn.custom_minimum_size = Vector2(roundf(76.0 * hud._ui_scale), roundf(34.0 * hud._ui_scale))
			hist_btn.add_theme_font_size_override("font_size", clampi(int(roundf(12.5 * hud._ui_scale)), 10, 18))
			hist_btn.pressed.connect(func() -> void:
				hist_box.visible = not hist_box.visible
				hist_btn.text = "▾ Info" if hist_box.visible else "Info"
			)
			head_row.add_child(hist_btn)
			dvb.add_child(head_row)

			# Active Treaties badges strip (if any)
			var active_tr: Array[Dictionary] = st.get_active_treaties_for(hud._human_nid, other)
			if not active_tr.is_empty():
				var tr_parts: PackedStringArray = PackedStringArray()
				for td: Dictionary in active_tr:
					var tt: String = str(td.get("type", ""))
					var rem_t: int = maxi(1, int(td.get("expires_turn", st.turn)) - st.turn + 1)
					if tt == "open_borders":
						tr_parts.append("🚪 Open Borders (%dT)" % rem_t)
					elif tt == "research_pact":
						tr_parts.append("🔬 Research Pact +15%% Sci (%dT)" % rem_t)
					elif tt == "defensive_pact":
						tr_parts.append("🛡 Defensive Pact (%dT)" % rem_t)
				var tr_lbl: RichTextLabel = hud._icons.make_rich_label(
					"  •  ".join(tr_parts),
					clampi(int(roundf(13.0 * hud._ui_scale)), 11, 19),
					Color(0.54, 0.94, 0.78)
				)
				tr_lbl.name = "DiploTreaties_" + other
				tr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				dvb.add_child(tr_lbl)

			dvb.add_child(hist_box)

			if not bool(on.get("eliminated", false)) and not st.is_vassal_of(other, hud._human_nid):
				var row: HFlowContainer = HFlowContainer.new()
				row.add_theme_constant_override("h_separation", 6)
				row.add_theme_constant_override("v_separation", 5)
				var lock_notes: PackedStringArray = PackedStringArray()
				var btn_h_d: float = roundf(38.0 * hud._ui_scale)
				var btn_fs_d: int = clampi(int(roundf(13.0 * hud._ui_scale)), 11, 19)
				if st.are_at_war(hud._human_nid, other):
					var truce_b: Button = Button.new()
					IconLibrary.apply_button_icon(truce_b, hud._icons.get_icon("ic_diplomacy"), dic_px, "Peace", "🕊 Peace", "Propose 10-Turn Peace Truce")
					truce_b.custom_minimum_size = Vector2(roundf(92.0 * hud._ui_scale), btn_h_d)
					truce_b.add_theme_font_size_override("font_size", btn_fs_d)
					truce_b.pressed.connect(func() -> void:
						var sy: int = hud.get_modal_scroll_y()
						hud.diplomacy_action_requested.emit("truce", other)
						open_world_hub_modal("diplomacy", sy)
					)
					row.add_child(truce_b)

					var cap_check: Dictionary = CommandProcessor.can_demand_capitulation(st, hud._engine.ruleset, hud._human_nid, other)
					var cap_ok: bool = bool(cap_check.get("ok", false))
					var cap_b: Button = Button.new()
					IconLibrary.apply_button_icon(cap_b, hud._icons.get_icon("ic_crown"), dic_px, "Vassal", "👑 Vassal")
					cap_b.custom_minimum_size = Vector2(roundf(98.0 * hud._ui_scale), btn_h_d)
					cap_b.add_theme_font_size_override("font_size", btn_fs_d)
					cap_b.disabled = not cap_ok
					cap_b.pressed.connect(func() -> void:
						var sy: int = hud.get_modal_scroll_y()
						hud.diplomacy_action_requested.emit("capitulate", other)
						open_world_hub_modal("diplomacy", sy)
					)
					row.add_child(cap_b)
					if not cap_ok:
						lock_notes.append("Vassal: %s" % str(cap_check.get("reason", "Requires stronger military.")))
				else:
					var has_ob: bool = st.has_treaty("open_borders", hud._human_nid, other)
					var ob_b: Button = Button.new()
					ob_b.name = "DiploBordersBtn_" + other
					IconLibrary.apply_button_icon(ob_b, hud._icons.get_icon("ic_check" if has_ob else "ic_quit"), dic_px, "Borders", "✅ Borders" if has_ob else "🚪 Borders", "Open Borders (20 Turns, +10 Opinion, peaceful military transit)")
					ob_b.custom_minimum_size = Vector2(roundf(102.0 * hud._ui_scale), btn_h_d)
					ob_b.add_theme_font_size_override("font_size", btn_fs_d)
					ob_b.disabled = has_ob or (bool(on.get("is_ai", false)) and score < -10)
					ob_b.pressed.connect(func() -> void:
						var sy: int = hud.get_modal_scroll_y()
						hud.diplomacy_treaty_requested.emit("open_borders", other)
						open_world_hub_modal("diplomacy", sy)
					)
					row.add_child(ob_b)

					var has_rp: bool = st.has_treaty("research_pact", hud._human_nid, other)
					var rp_b: Button = Button.new()
					rp_b.name = "DiploPactBtn_" + other
					IconLibrary.apply_button_icon(rp_b, hud._icons.get_icon("ic_check" if has_rp else "science"), dic_px, "Pact", "✅ Pact" if has_rp else "🔬 Pact", "Research Pact (25 Turns, 40 Gold each, +15% Science while at peace)")
					rp_b.custom_minimum_size = Vector2(roundf(90.0 * hud._ui_scale), btn_h_d)
					rp_b.add_theme_font_size_override("font_size", btn_fs_d)
					rp_b.disabled = has_rp or int(my_n.get("treasury", 0)) < 40 or int(on.get("treasury", 0)) < 40 or (bool(on.get("is_ai", false)) and score < 0)
					rp_b.pressed.connect(func() -> void:
						var sy: int = hud.get_modal_scroll_y()
						hud.diplomacy_treaty_requested.emit("research_pact", other)
						open_world_hub_modal("diplomacy", sy)
					)
					row.add_child(rp_b)

					var has_dp: bool = st.has_treaty("defensive_pact", hud._human_nid, other)
					var runaway_d: String = CommandProcessor.detect_runaway_leader(st, hud._engine.ruleset)
					var min_dp_op_ui: int = -25 if (not runaway_d.is_empty() and runaway_d != hud._human_nid and runaway_d != other) else 0
					var dp_b: Button = Button.new()
					dp_b.name = "DiploDefPactBtn_" + other
					IconLibrary.apply_button_icon(dp_b, hud._icons.get_icon("ic_check" if has_dp else "defense"), dic_px, "Defense", "✅ Defense" if has_dp else "🛡 Defense", "Defensive Pact (25 Turns, auto-joins war if either empire is attacked)")
					dp_b.custom_minimum_size = Vector2(roundf(104.0 * hud._ui_scale), btn_h_d)
					dp_b.add_theme_font_size_override("font_size", btn_fs_d)
					dp_b.disabled = has_dp or (bool(on.get("is_ai", false)) and score < min_dp_op_ui)
					dp_b.pressed.connect(func() -> void:
						var sy: int = hud.get_modal_scroll_y()
						hud.diplomacy_treaty_requested.emit("defensive_pact", other)
						open_world_hub_modal("diplomacy", sy)
					)
					row.add_child(dp_b)

					if not st.are_allied(hud._human_nid, other):
						var ally_blocked: bool = bool(on.get("is_ai", false)) and score < -15
						var ally_b: Button = Button.new()
						IconLibrary.apply_button_icon(ally_b, hud._icons.get_icon("ic_diplomacy"), dic_px, "Ally", "🤝 Ally")
						ally_b.custom_minimum_size = Vector2(roundf(86.0 * hud._ui_scale), btn_h_d)
						ally_b.add_theme_font_size_override("font_size", btn_fs_d)
						ally_b.disabled = ally_blocked
						ally_b.pressed.connect(func() -> void:
							var sy: int = hud.get_modal_scroll_y()
							hud.diplomacy_action_requested.emit("alliance", other)
							open_world_hub_modal("diplomacy", sy)
						)
						row.add_child(ally_b)
						if ally_blocked:
							lock_notes.append("Ally needs Op ≥ -15 (%d)" % score)

					var war_b: Button = Button.new()
					IconLibrary.apply_button_icon(war_b, hud._icons.get_icon("attack"), dic_px, "War", "⚔ War")
					war_b.custom_minimum_size = Vector2(roundf(82.0 * hud._ui_scale), btn_h_d)
					war_b.add_theme_font_size_override("font_size", btn_fs_d)
					war_b.pressed.connect(func() -> void:
						var sy: int = hud.get_modal_scroll_y()
						hud.diplomacy_action_requested.emit("war", other)
						open_world_hub_modal("diplomacy", sy)
					)
					row.add_child(war_b)

					# Compact Icon Trade Chips
					var gift_b: Button = Button.new()
					IconLibrary.apply_button_icon(gift_b, hud._icons.get_icon("ic_gift"), dic_px, "Gift", "🎁 Gift", "Send 50 Gold (+15 Opinion)")
					gift_b.custom_minimum_size = Vector2(roundf(86.0 * hud._ui_scale), btn_h_d)
					gift_b.add_theme_font_size_override("font_size", btn_fs_d)
					gift_b.disabled = int(my_n.get("treasury", 0)) < 50
					gift_b.pressed.connect(func() -> void:
						var sy: int = hud.get_modal_scroll_y()
						hud.diplomacy_trade_requested.emit(other, "gift_gold", "")
						open_world_hub_modal("diplomacy", sy)
					)
					row.add_child(gift_b)

				# Resource Trading Chips (compact Buy/Sell)
				if not st.are_at_war(hud._human_nid, other):
					var trade_opts: Dictionary = hud._engine.get_diplomacy_trade_options(hud._human_nid, other)
					for bitem_v: Variant in trade_opts.get("can_buy", []):
						var bi: Dictionary = bitem_v as Dictionary
						var bid_r: String = str(bi["id"])
						var bcost: int = int(bi["cost"])
						var bb: Button = Button.new()
						IconLibrary.apply_button_icon(bb, hud._icons.get_icon("ic_gem"), dic_px, str(bi["name"]), "💎 %s" % str(bi["name"]), "Buy %s for %d Gold (10 Turns)" % [str(bi["name"]), bcost])
						bb.custom_minimum_size = Vector2(roundf(108.0 * hud._ui_scale), btn_h_d)
						bb.add_theme_font_size_override("font_size", btn_fs_d)
						bb.disabled = int(my_n.get("treasury", 0)) < bcost
						bb.pressed.connect(func() -> void:
							var sy: int = hud.get_modal_scroll_y()
							hud.diplomacy_trade_requested.emit(other, "buy_resource", bid_r)
							open_world_hub_modal("diplomacy", sy)
						)
						row.add_child(bb)
					for sitem_v: Variant in trade_opts.get("can_sell", []):
						var si: Dictionary = sitem_v as Dictionary
						var sid_r: String = str(si["id"])
						var sprice: int = int(si["price"])
						var sb_t: Button = Button.new()
						IconLibrary.apply_button_icon(sb_t, hud._icons.get_icon("gold"), dic_px, str(si["name"]), "🪙 %s" % str(si["name"]), "Sell %s for +%d Gold & +10 Opinion (10 Turns)" % [str(si["name"]), sprice])
						sb_t.custom_minimum_size = Vector2(roundf(108.0 * hud._ui_scale), btn_h_d)
						sb_t.add_theme_font_size_override("font_size", btn_fs_d)
						sb_t.pressed.connect(func() -> void:
							var sy: int = hud.get_modal_scroll_y()
							hud.diplomacy_trade_requested.emit(other, "sell_resource", sid_r)
							open_world_hub_modal("diplomacy", sy)
						)
						row.add_child(sb_t)

				dvb.add_child(row)
				if not lock_notes.is_empty():
					var ln_row: HBoxContainer = HBoxContainer.new()
					ln_row.add_theme_constant_override("separation", 5)
					var lck_tex: Texture2D = hud._icons.get_icon("ic_lock")
					if lck_tex != null:
						ln_row.add_child(IconLibrary.make_icon_rect(lck_tex, clampi(int(roundf(14.0 * hud._ui_scale)), 12, 19)))
					var ln_lbl: Label = Label.new()
					ln_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					ln_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					ln_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * hud._ui_scale)), 11, 19))
					ln_lbl.add_theme_color_override("font_color", Color(0.86, 0.74, 0.56))
					ln_lbl.text = "  •  ".join(lock_notes)
					ln_row.add_child(ln_lbl)
					dvb.add_child(ln_row)

			dcard.add_child(dvb)
			hud.modal_list.add_child(dcard)

		if unmet_cnt > 0:
			var ucard: PanelContainer = PanelContainer.new()
			ucard.name = "UndiscoveredCivsCard"
			var usb: StyleBoxFlat = StyleBoxFlat.new()
			usb.bg_color = Color(0.13, 0.09, 0.06, 0.92)
			usb.border_color = Color(0.66, 0.54, 0.34, 0.78)
			usb.set_border_width_all(0)
			usb.border_width_left = 4
			usb.border_width_bottom = 1
			usb.set_corner_radius_all(6)
			usb.set_content_margin_all(int(roundf(10.0 * hud._ui_scale)))
			ucard.add_theme_stylebox_override("panel", usb)

			var uhb: HBoxContainer = HBoxContainer.new()
			uhb.add_theme_constant_override("separation", 10)
			var ubadge: PanelContainer = hud._make_civ_color_badge("#64748b", "#1e293b", "?", roundf(34.0 * hud._ui_scale), "", true)
			ubadge.name = "UndiscoveredCivBadge"
			uhb.add_child(ubadge)
			var ulbl: RichTextLabel = hud._icons.make_rich_label(
				"🗺 Undiscovered Civilizations (%d)\nExplore the map to establish First Contact. Identities, borders, and diplomacy stay hidden until discovered." % unmet_cnt,
				clampi(int(roundf(15.5 * hud._ui_scale)), 13, 23),
				Color(0.90, 0.86, 0.76)
			)
			ulbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			uhb.add_child(ulbl)
			ucard.add_child(uhb)
			hud.modal_list.add_child(ucard)

	elif active_tab == "city_states":
		var rs_cs: Ruleset = hud._engine.ruleset
		var my_n_cs: Dictionary = st.nations.get(hud._human_nid, {}) as Dictionary
		var my_gold_cs: int = int(my_n_cs.get("treasury", 0))
		var gift_cost: int = int(rs_cs.config.get("city_state_gift_cost", 50))
		var gift_inf: int = int(rs_cs.config.get("city_state_gift_influence", 25))
		var suz_req: int = int(rs_cs.config.get("city_state_suzerain_threshold", 60))
		var annex_req: int = int(rs_cs.config.get("city_state_annex_threshold", 100))
		var curr_short_cs: String = rs_cs.get_yield_short(rs_cs.get_yield_id_for_role("currency", "gold"))

		# Fog-honest: ONLY render discovered, non-annexed City-States (never leak unmet names or counts)
		var met_cs_list: Array[Dictionary] = []
		for cs_v: Variant in st.city_states.values():
			var cs: Dictionary = cs_v as Dictionary
			if bool(cs.get("annexed", false)):
				continue
			if not (cs.get("met_by", []) as Array).has(hud._human_nid):
				continue
			met_cs_list.append(cs)
		met_cs_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return str(a.get("name", "")) < str(b.get("name", ""))
		)

		if met_cs_list.is_empty():
			hud._add_modal_card(
				"🏰 No City-States Discovered Yet",
				"Explore the map to meet Independent City-States (+15 %s First Contact).\nComplete Quests (+35 Inf) or send Gifts (%d %s → +%d Inf) to become Suzerain at %d Inf, or peacefully Annex at %d Inf." % [
					curr_short_cs, gift_cost, curr_short_cs, gift_inf, suz_req, annex_req,
				],
				Color(0.14, 0.095, 0.06, 0.94),
				Color(0.84, 0.68, 0.34, 0.85)
			)
		else:
			var btn_h_cs: float = roundf(38.0 * hud._ui_scale)
			var btn_fs_cs: int = clampi(int(roundf(13.0 * hud._ui_scale)), 11, 19)
			var cs_ic_px: int = clampi(int(roundf(16.0 * hud._ui_scale)), 13, 22)
			var cs_type_icon_map: Dictionary = {
				"mercantile": "gold",
				"scientific": "science",
				"militaristic": "attack",
				"maritime": "ic_anchor",
			}
			for cs: Dictionary in met_cs_list:
				var cs_id: String = str(cs.get("id", ""))
				var cs_name: String = str(cs.get("name", cs_id))
				var cs_type: String = str(cs.get("cs_type", "mercantile"))
				var cs_col_hex: String = str(cs.get("color", "#eab308"))
				var cs_col: Color = Color.from_string(cs_col_hex, Color(0.92, 0.70, 0.03))
				var cs_def: Dictionary = rs_cs.get_city_state(str(cs.get("def_id", "")))
				var bonus_sum: String = str(cs_def.get("bonus_summary", "Suzerain Bonus"))
				var cs_pers_title: String = str(cs_def.get("personality_title", ""))
				var cs_pers_desc: String = str(cs_def.get("personality_desc", ""))
				var cs_gift_terms: Dictionary = CommandProcessor.get_city_state_gift_terms(rs_cs, cs)
				var cs_gift_cost: int = int(cs_gift_terms["cost"])
				var cs_gift_inf: int = int(cs_gift_terms["influence"])
				var cs_suz_req: int = CommandProcessor.get_city_state_suzerain_threshold(rs_cs, cs)
				var my_inf: int = int((cs.get("influence", {}) as Dictionary).get(hud._human_nid, 0))
				var suz_id: String = str(cs.get("suzerain_id", ""))
				var is_my_suz: bool = (suz_id == hud._human_nid)
				var suz_txt: String = "👑 Suzerain: YOU" if is_my_suz else ("👑 Suzerain: %s" % st.get_display_nation_name(hud._human_nid, suz_id) if not suz_id.is_empty() else "Suzerain: None (Need %d Inf)" % cs_suz_req)
				var aq: Dictionary = cs.get("active_quest", {}) as Dictionary
				var q_lbl: String = str(aq.get("label", CommandProcessor.get_city_state_quest_label(str(aq.get("type", "")))))
				var cs_cell: Vector2i = Vector2i(int(cs.get("x", 0)), int(cs.get("y", 0)))

				var cscard: PanelContainer = PanelContainer.new()
				cscard.name = "CityStateCard_" + cs_id
				var csb: StyleBoxFlat = StyleBoxFlat.new()
				csb.bg_color = Color(0.11, 0.16, 0.10, 0.95) if is_my_suz else Color(0.15, 0.10, 0.065, 0.94)
				csb.border_color = cs_col
				csb.set_border_width_all(0)
				csb.border_width_left = 5
				csb.border_width_bottom = 1
				csb.set_corner_radius_all(6)
				csb.set_content_margin_all(int(roundf(10.0 * hud._ui_scale)))
				cscard.add_theme_stylebox_override("panel", csb)

				var cvb: VBoxContainer = VBoxContainer.new()
				cvb.add_theme_constant_override("separation", 6)

				var hdr_cs: HBoxContainer = HBoxContainer.new()
				hdr_cs.add_theme_constant_override("separation", 8)
				var cs_type_tex: Texture2D = hud._icons.get_icon(str(cs_type_icon_map.get(cs_type, "ic_fortress")))
				if cs_type_tex != null:
					var cs_pill: PanelContainer = PanelContainer.new()
					var cpsb: StyleBoxFlat = StyleBoxFlat.new()
					cpsb.bg_color = cs_col.darkened(0.68)
					cpsb.border_color = cs_col
					cpsb.set_border_width_all(2)
					cpsb.set_corner_radius_all(18)
					cpsb.set_content_margin_all(4)
					cs_pill.add_theme_stylebox_override("panel", cpsb)
					cs_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					cs_pill.add_child(IconLibrary.make_icon_rect(cs_type_tex, clampi(int(roundf(26.0 * hud._ui_scale)), 22, 34)))
					hdr_cs.add_child(cs_pill)
				else:
					hdr_cs.add_child(hud._make_civ_color_badge(cs_col_hex, "#0f172a", cs_name.substr(0, 2).to_upper(), roundf(32.0 * hud._ui_scale), "", false))
				var pers_hdr_s: String = ("  •  🎭 " + cs_pers_title) if not cs_pers_title.is_empty() else ""
				var title_cs: RichTextLabel = hud._icons.make_rich_label(
					"%s  •  %s%s\n%s  •  %s" % [cs_name, cs_type.capitalize(), pers_hdr_s, bonus_sum, suz_txt],
					clampi(int(roundf(15.5 * hud._ui_scale)), 13, 22),
					Color(0.98, 0.96, 0.88)
				)
				title_cs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				hdr_cs.add_child(title_cs)
				cvb.add_child(hdr_cs)

				if not cs_pers_desc.is_empty():
					var pdesc_lbl: RichTextLabel = hud._icons.make_rich_label(
						"🎭 %s: %s" % [cs_pers_title, cs_pers_desc],
						clampi(int(roundf(13.0 * hud._ui_scale)), 11, 19),
						Color(0.86, 0.90, 0.96)
					)
					pdesc_lbl.name = "CSPersonality_" + cs_id
					pdesc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					cvb.add_child(pdesc_lbl)

				# Unique City-State Landmark Building preview row (sprite + name + yields/unlock rule)
				var ub_id: String = str(cs_def.get("unique_building_id", ""))
				if not ub_id.is_empty() and rs_cs.buildings.has(ub_id):
					var ub_def: Dictionary = rs_cs.get_building(ub_id)
					var ub_row: HBoxContainer = HBoxContainer.new()
					ub_row.name = "CSUniqueBuilding_" + cs_id
					ub_row.add_theme_constant_override("separation", 8)
					var ub_thumb: TextureRect = hud._make_building_thumb_rect(ub_id, roundf(32.0 * hud._ui_scale))
					if ub_thumb != null:
						ub_row.add_child(ub_thumb)
					var ub_parts: PackedStringArray = PackedStringArray()
					var uby: Dictionary = ub_def.get("yields", {}) as Dictionary
					for yk_u: Variant in uby.keys():
						var yv_u: int = int(uby[yk_u])
						if yv_u != 0:
							ub_parts.append("%+d %s" % [yv_u, rs_cs.get_yield_short(str(yk_u))])
					for uab: Variant in ub_def.get("abilities", []):
						var ab_l: String = TechTreeCanvas._short_ability_label(str(uab))
						if not ab_l.is_empty():
							ub_parts.append(ab_l)
					var ub_status: String = "✅ Unlocked to build!" if is_my_suz else "Suzerain unlock / Pre-built on Annex"
					var ub_lbl: RichTextLabel = hud._icons.make_rich_label(
						"🏛 Unique: %s (%s) — %s" % [
							str(ub_def.get("name", ub_id.capitalize())),
							", ".join(ub_parts),
							ub_status,
						],
						clampi(int(roundf(13.0 * hud._ui_scale)), 11, 19),
						Color(0.68, 0.98, 0.78) if is_my_suz else Color(0.95, 0.86, 0.58)
					)
					ub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					ub_row.add_child(ub_lbl)
					cvb.add_child(ub_row)

				# Influence ProgressBar (0..100)
				var inf_row: HBoxContainer = HBoxContainer.new()
				inf_row.add_theme_constant_override("separation", 8)
				var inf_bar: ProgressBar = ProgressBar.new()
				inf_bar.min_value = 0.0
				inf_bar.max_value = float(annex_req)
				inf_bar.value = float(mini(annex_req, my_inf))
				inf_bar.show_percentage = false
				inf_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				inf_bar.custom_minimum_size = Vector2(0.0, roundf(12.0 * hud._ui_scale))
				var bg_pb: StyleBoxFlat = StyleBoxFlat.new()
				bg_pb.bg_color = Color(0.14, 0.18, 0.25, 0.95)
				bg_pb.set_corner_radius_all(5)
				var fill_pb: StyleBoxFlat = StyleBoxFlat.new()
				fill_pb.bg_color = Color(0.24, 0.85, 0.48) if my_inf >= annex_req else (cs_col if is_my_suz else Color(0.36, 0.68, 0.96))
				fill_pb.set_corner_radius_all(5)
				inf_bar.add_theme_stylebox_override("background", bg_pb)
				inf_bar.add_theme_stylebox_override("fill", fill_pb)
				inf_row.add_child(inf_bar)
				var inf_lbl: Label = Label.new()
				inf_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(13.0 * hud._ui_scale)), 11, 19))
				inf_lbl.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
				inf_lbl.text = "Influence: %d / %d" % [my_inf, annex_req]
				inf_row.add_child(inf_lbl)
				cvb.add_child(inf_row)

				var quest_lbl: RichTextLabel = hud._icons.make_rich_label(
					"📜 Quest: %s  •  🎁 Gift: %d %s (+%d Inf)" % [q_lbl, cs_gift_cost, curr_short_cs, cs_gift_inf],
					clampi(int(roundf(13.0 * hud._ui_scale)), 11, 19),
					Color(0.90, 0.84, 0.58)
				)
				quest_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				cvb.add_child(quest_lbl)

				var act_row: HFlowContainer = HFlowContainer.new()
				act_row.add_theme_constant_override("h_separation", 8)
				act_row.add_theme_constant_override("v_separation", 6)

				var gift_btn: Button = Button.new()
				gift_btn.name = "CSGiftBtn_" + cs_id
				IconLibrary.apply_button_icon(gift_btn, hud._icons.get_icon("ic_gift"), cs_ic_px, "Gift (%d)" % cs_gift_cost, "🎁 Gift (%d)" % cs_gift_cost, "Send %d %s for +%d Influence" % [cs_gift_cost, curr_short_cs, cs_gift_inf])
				gift_btn.custom_minimum_size = Vector2(roundf(110.0 * hud._ui_scale), btn_h_cs)
				gift_btn.add_theme_font_size_override("font_size", btn_fs_cs)
				gift_btn.disabled = my_gold_cs < cs_gift_cost
				gift_btn.pressed.connect(func() -> void:
					var sy: int = hud.get_modal_scroll_y()
					hud.city_state_gift_requested.emit(cs_id)
					open_world_hub_modal("city_states", sy)
				)
				act_row.add_child(gift_btn)

				var annex_btn: Button = Button.new()
				annex_btn.name = "CSAnnexBtn_" + cs_id
				IconLibrary.apply_button_icon(annex_btn, hud._icons.get_icon("ic_city"), cs_ic_px, "Annex", "🏛 Annex", "Peacefully integrate %s into your empire with its unique landmark pre-built (requires Suzerain & %d Influence)" % [cs_name, annex_req])
				annex_btn.custom_minimum_size = Vector2(roundf(102.0 * hud._ui_scale), btn_h_cs)
				annex_btn.add_theme_font_size_override("font_size", btn_fs_cs)
				annex_btn.disabled = not (is_my_suz and my_inf >= annex_req)
				annex_btn.pressed.connect(func() -> void:
					var sy: int = hud.get_modal_scroll_y()
					hud.city_state_annex_requested.emit(cs_id)
					open_world_hub_modal("city_states", sy)
				)
				act_row.add_child(annex_btn)

				var loc_btn: Button = Button.new()
				loc_btn.name = "CSLocateBtn_" + cs_id
				IconLibrary.apply_button_icon(loc_btn, hud._icons.get_icon("ic_locate"), cs_ic_px, "Locate", "📍 Locate")
				loc_btn.custom_minimum_size = Vector2(roundf(94.0 * hud._ui_scale), btn_h_cs)
				loc_btn.add_theme_font_size_override("font_size", btn_fs_cs)
				loc_btn.pressed.connect(func() -> void:
					hud.close_modal()
					hud.jump_to_cell_requested.emit(cs_cell)
				)
				act_row.add_child(loc_btn)

				cvb.add_child(act_row)
				cscard.add_child(cvb)
				hud.modal_list.add_child(cscard)

	else:
		var evs: Array[Dictionary] = st.turn_events
		var shown: int = 0
		for i: int in range(evs.size() - 1, -1, -1):
			var ev: Dictionary = evs[i]
			var ev_nid: String = str(ev.get("nation_id", ""))
			if ev_nid != hud._human_nid and ev_nid != "global":
				continue
			var txt: String = "[T%d] %s" % [int(ev.get("turn", 1)), str(ev.get("summary", ""))]
			var ex: int = int(ev.get("x", -1))
			var ey: int = int(ev.get("y", -1))
			if ex >= 0 and ey >= 0:
				var target_c: Vector2i = Vector2i(ex, ey)
				hud._add_modal_button(txt + "  → Jump", func() -> void:
					hud.close_modal()
					hud.jump_to_cell_requested.emit(target_c)
				)
			else:
				hud._add_modal_info(txt)
			shown += 1
			if shown >= 25:
				break
		if shown == 0:
			hud._add_modal_info("No major events logged yet.")

	hud._configure_modal_layout(true, 780.0)
	hud.schedule_modal_scroll_restore(restore_scroll_y)
	hud.modal_backdrop.visible = true



func open_victory_modal() -> void:
	if hud._engine == null or hud._engine.state == null:
		return
	var st: GameState = hud._engine.state
	var winner_id: String = st.winner_nation_id
	var is_player_win: bool = (winner_id == hud._human_nid)
	var reason_s: String = st.victory_reason
	var modal_head: String = ("🏆 VICTORY — " + reason_s) if is_player_win else (("☠ " + reason_s) if reason_s.begins_with("Defeat") or reason_s.begins_with("DEFEAT") else ("☠ DEFEAT — " + reason_s))
	hud._clear_modal(modal_head)
	hud._add_modal_card(
		"Match Outcome",
		hud._engine.get_victory_explanation(hud._human_nid),
		Color(0.09, 0.22, 0.14, 0.96) if is_player_win else Color(0.24, 0.09, 0.09, 0.96),
		Color(0.30, 0.85, 0.48, 0.95) if is_player_win else Color(0.92, 0.30, 0.26, 0.95)
	)
	var stand_lines: PackedStringArray = PackedStringArray()
	for nid: String in st.nation_order:
		var n: Dictionary = st.nations[nid] as Dictionary
		var sc: int = CommandProcessor.compute_nation_score(st, nid)
		var tags: PackedStringArray = PackedStringArray()
		if nid == winner_id:
			tags.append("WINNER")
		if nid == hud._human_nid:
			tags.append("YOU")
		if bool(n.get("eliminated", false)):
			tags.append("ELIMINATED")
		var tag_s: String = (" (" + ", ".join(tags) + ")") if not tags.is_empty() else ""
		stand_lines.append("• %s%s — Score %d • %d Cities • %d Techs" % [
			st.get_display_nation_name(hud._human_nid, nid), tag_s,
			sc, st.get_nation_cities(nid).size(), (n.get("unlocked_techs", []) as Array).size(),
		])
	hud._add_modal_card("Final Empire Standings", "\n".join(stand_lines), Color(0.09, 0.14, 0.22, 0.96), Color(0.32, 0.46, 0.66, 0.90))
	hud._add_modal_button("🏠 Return to Main Menu", func() -> void: hud.menu_requested.emit())
	hud._configure_modal_layout(true, 680.0)
	hud.modal_backdrop.visible = true
