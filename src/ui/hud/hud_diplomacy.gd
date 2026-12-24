class_name HudDiplomacy
extends RefCounted
## World Hub (Diplomacy, Treaties, Victory race, Turn Log) and Victory summary modals.

var hud


func _init(p_hud) -> void:
	hud = p_hud


func open_world_hub_modal(active_tab: String = "victory") -> void:
	## Unified World & Rivals Hub with sub-menus: 🏆 Victory Race | 🤝 Diplomacy | 📰 Turn Log.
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
	tab_row.add_theme_constant_override("h_separation", 8)
	tab_row.add_theme_constant_override("v_separation", 6)
	var vic_lbl: String = "🏆 Race ⚠" if not threats.is_empty() else "🏆 Victory Race"
	for tab_def: Array in [
		["victory", vic_lbl],
		["diplomacy", "🤝 Diplomacy (Trust %d)" % int(my_n.get("trust", 75))],
		["log", "📰 Turn Log"],
	]:
		var tid_tab: String = str(tab_def[0])
		var tb: Button = Button.new()
		tb.text = ("● " if active_tab == tid_tab else "") + str(tab_def[1])
		tb.custom_minimum_size = Vector2(150, 42)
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
			vsb.bg_color = Color(0.09, 0.14, 0.22, 0.96)
			vsb.border_color = Color(0.28, 0.42, 0.60, 0.90)
			vsb.set_border_width_all(1)
			vsb.set_corner_radius_all(10)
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
			var op: Dictionary = st.get_diplomacy_opinion(hud._human_nid, other)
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

			# Styled Civilization Diplomacy Card with prominent Two-Tone Color Badge & Civ-Colored Border!
			var dcard: PanelContainer = PanelContainer.new()
			var dsb: StyleBoxFlat = StyleBoxFlat.new()
			dsb.bg_color = Color(0.08, 0.12, 0.20, 0.96)
			dsb.border_color = civ_col
			dsb.border_width_left = 6
			dsb.border_width_top = 2
			dsb.border_width_right = 2
			dsb.border_width_bottom = 2
			dsb.set_corner_radius_all(10)
			dsb.set_content_margin_all(int(roundf(9.0 * hud._ui_scale)))
			dcard.add_theme_stylebox_override("panel", dsb)

			var dvb: VBoxContainer = VBoxContainer.new()
			dvb.add_theme_constant_override("separation", 5)

			var head_row: HBoxContainer = HBoxContainer.new()
			head_row.add_theme_constant_override("separation", 10)
			var cbadge: PanelContainer = hud._make_civ_color_badge(col_hex, acc_hex, civ_emb, roundf(36.0 * hud._ui_scale), other, false)
			cbadge.name = "CivColorBadge_" + other
			head_row.add_child(cbadge)

			var name_lbl: Label = Label.new()
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			name_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(18.0 * hud._ui_scale)), 14, 27))
			name_lbl.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90))
			name_lbl.text = "%s (%s) — %s  •  Op %s%d  •  🔬%d  🏛%d" % [
				str(on.get("name", other)), str(on.get("leader", "")), status,
				"+" if score >= 0 else "", score,
				(on.get("unlocked_techs", []) as Array).size(),
				st.get_nation_cities(other).size(),
			]
			head_row.add_child(name_lbl)
			dvb.add_child(head_row)

			var sub_lbl: Label = Label.new()
			sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sub_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(14.5 * hud._ui_scale)), 12, 22))
			sub_lbl.add_theme_color_override("font_color", Color(0.78, 0.86, 0.96))
			sub_lbl.text = reasons_txt + (("\n" + "  •  ".join(trait_lines)) if not trait_lines.is_empty() else "")
			dvb.add_child(sub_lbl)

			if not bool(on.get("eliminated", false)) and not st.is_vassal_of(other, hud._human_nid):
				var row: HFlowContainer = HFlowContainer.new()
				row.add_theme_constant_override("h_separation", 6)
				row.add_theme_constant_override("v_separation", 6)
				var lock_notes: PackedStringArray = PackedStringArray()
				if st.are_at_war(hud._human_nid, other):
					var truce_b: Button = Button.new()
					truce_b.text = "🕊 Truce"
					truce_b.custom_minimum_size = Vector2(roundf(98.0 * hud._ui_scale), roundf(42.0 * hud._ui_scale))
					truce_b.pressed.connect(func() -> void:
						hud.diplomacy_action_requested.emit("truce", other)
						open_world_hub_modal("diplomacy")
					)
					row.add_child(truce_b)

					var cap_check: Dictionary = CommandProcessor.can_demand_capitulation(st, hud._engine.ruleset, hud._human_nid, other)
					var cap_ok: bool = bool(cap_check.get("ok", false))
					var cap_b: Button = Button.new()
					cap_b.text = "👑 Vassal"
					cap_b.custom_minimum_size = Vector2(roundf(106.0 * hud._ui_scale), roundf(42.0 * hud._ui_scale))
					cap_b.disabled = not cap_ok
					cap_b.pressed.connect(func() -> void:
						hud.diplomacy_action_requested.emit("capitulate", other)
						open_world_hub_modal("diplomacy")
					)
					row.add_child(cap_b)
					if not cap_ok:
						lock_notes.append("🔒 Vassal: %s" % str(cap_check.get("reason", "Requires stronger military.")))
				else:
					var war_b: Button = Button.new()
					war_b.text = "⚔ War"
					war_b.custom_minimum_size = Vector2(roundf(90.0 * hud._ui_scale), roundf(42.0 * hud._ui_scale))
					war_b.pressed.connect(func() -> void:
						hud.diplomacy_action_requested.emit("war", other)
						open_world_hub_modal("diplomacy")
					)
					row.add_child(war_b)

					if not st.are_allied(hud._human_nid, other):
						var ally_blocked: bool = bool(on.get("is_ai", false)) and score < -15
						var ally_b: Button = Button.new()
						ally_b.text = "🤝 Ally"
						ally_b.custom_minimum_size = Vector2(roundf(94.0 * hud._ui_scale), roundf(42.0 * hud._ui_scale))
						ally_b.disabled = ally_blocked
						ally_b.pressed.connect(func() -> void:
							hud.diplomacy_action_requested.emit("alliance", other)
							open_world_hub_modal("diplomacy")
						)
						row.add_child(ally_b)
						if ally_blocked:
							lock_notes.append("🔒 Ally needs Op ≥ -15 (%d)" % score)

					var gift_b: Button = Button.new()
					gift_b.text = "🪙 Gift 50"
					gift_b.tooltip_text = "Send 50 Gold (+15 Opinion)"
					gift_b.custom_minimum_size = Vector2(roundf(108.0 * hud._ui_scale), roundf(42.0 * hud._ui_scale))
					gift_b.disabled = int(my_n.get("treasury", 0)) < 50
					gift_b.pressed.connect(func() -> void:
						hud.diplomacy_trade_requested.emit(other, "gift_gold", "")
						open_world_hub_modal("diplomacy")
					)
					row.add_child(gift_b)

				# Resource Trading Buttons (compact Buy/Sell)
				if not st.are_at_war(hud._human_nid, other):
					var trade_opts: Dictionary = hud._engine.get_diplomacy_trade_options(hud._human_nid, other)
					for bitem_v: Variant in trade_opts.get("can_buy", []):
						var bi: Dictionary = bitem_v as Dictionary
						var bid_r: String = str(bi["id"])
						var bcost: int = int(bi["cost"])
						var bb: Button = Button.new()
						bb.text = "💎 Buy %s (%d)" % [str(bi["name"]), bcost]
						bb.tooltip_text = "Import %s for %d Gold (10 Turns)" % [str(bi["name"]), bcost]
						bb.custom_minimum_size = Vector2(roundf(138.0 * hud._ui_scale), roundf(40.0 * hud._ui_scale))
						bb.disabled = int(my_n.get("treasury", 0)) < bcost
						bb.pressed.connect(func() -> void:
							hud.diplomacy_trade_requested.emit(other, "buy_resource", bid_r)
							open_world_hub_modal("diplomacy")
						)
						row.add_child(bb)
					for sitem_v: Variant in trade_opts.get("can_sell", []):
						var si: Dictionary = sitem_v as Dictionary
						var sid_r: String = str(si["id"])
						var sprice: int = int(si["price"])
						var sb_t: Button = Button.new()
						sb_t.text = "💎 Sell %s (+%d)" % [str(si["name"]), sprice]
						sb_t.tooltip_text = "Export %s for +%d Gold & +10 Opinion (10 Turns)" % [str(si["name"]), sprice]
						sb_t.custom_minimum_size = Vector2(roundf(142.0 * hud._ui_scale), roundf(40.0 * hud._ui_scale))
						sb_t.pressed.connect(func() -> void:
							hud.diplomacy_trade_requested.emit(other, "sell_resource", sid_r)
							open_world_hub_modal("diplomacy")
						)
						row.add_child(sb_t)

				dvb.add_child(row)
				if not lock_notes.is_empty():
					var ln_lbl: Label = Label.new()
					ln_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					ln_lbl.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * hud._ui_scale)), 11, 20))
					ln_lbl.add_theme_color_override("font_color", Color(0.84, 0.72, 0.56))
					ln_lbl.text = "  •  ".join(lock_notes)
					dvb.add_child(ln_lbl)

			dcard.add_child(dvb)
			hud.modal_list.add_child(dcard)

		if unmet_cnt > 0:
			var ucard: PanelContainer = PanelContainer.new()
			ucard.name = "UndiscoveredCivsCard"
			var usb: StyleBoxFlat = StyleBoxFlat.new()
			usb.bg_color = Color(0.08, 0.11, 0.17, 0.94)
			usb.border_color = Color(0.42, 0.50, 0.62, 0.85)
			usb.border_width_left = 5
			usb.border_width_top = 1
			usb.border_width_right = 1
			usb.border_width_bottom = 1
			usb.set_corner_radius_all(10)
			usb.set_content_margin_all(int(roundf(10.0 * hud._ui_scale)))
			ucard.add_theme_stylebox_override("panel", usb)

			var uhb: HBoxContainer = HBoxContainer.new()
			uhb.add_theme_constant_override("separation", 10)
			var ubadge: PanelContainer = hud._make_civ_color_badge("#64748b", "#1e293b", "?", roundf(34.0 * hud._ui_scale), "", true)
			ubadge.name = "UndiscoveredCivBadge"
			uhb.add_child(ubadge)
			var ulbl: Label = Label.new()
			ulbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ulbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ulbl.add_theme_font_size_override("font_size", clampi(int(roundf(15.5 * hud._ui_scale)), 13, 23))
			ulbl.add_theme_color_override("font_color", Color(0.82, 0.88, 0.96))
			ulbl.text = "🗺 Undiscovered Civilizations (%d)\nExplore the map to establish First Contact. Identities, borders, and diplomacy stay hidden until discovered." % unmet_cnt
			uhb.add_child(ulbl)
			ucard.add_child(uhb)
			hud.modal_list.add_child(ucard)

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
