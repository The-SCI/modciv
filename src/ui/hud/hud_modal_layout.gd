class_name HudModalLayout
extends RefCounted
## Shared modal auto-sizing, viewport clamping, thumb builders, and yield/ability formatters.

var hud
var _last_wrapped_epoch: int = -1
var _last_wrapped_w: float = -1.0


func _init(p_hud) -> void:
	hud = p_hud


func _make_unit_thumb_rect(type_id: String, px: float) -> TextureRect:
	var tex: Texture2D = hud._get_unit_preview_tex(type_id)
	if tex == null:
		return null
	var tr: TextureRect = TextureRect.new()
	tr.name = "UnitSpriteThumb_" + type_id
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(roundf(px), roundf(px))
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr



func _make_building_thumb_rect(bid: String, px: float) -> TextureRect:
	if hud._structure_sprites == null:
		return null
	var tex: Texture2D = hud._structure_sprites.get_building_texture(bid)
	if tex == null:
		return null
	var tr: TextureRect = TextureRect.new()
	tr.name = "BuildingSpriteThumb_" + bid
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(roundf(px), roundf(px))
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr



func _make_improvement_thumb_rect(imp_id: String, px: float) -> TextureRect:
	if hud._structure_sprites == null:
		return null
	var tex: Texture2D = hud._structure_sprites.get_improvement_texture(imp_id)
	if tex == null:
		return null
	var tr: TextureRect = TextureRect.new()
	tr.name = "ImprovementSpriteThumb_" + imp_id
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(roundf(px), roundf(px))
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr



func _yield_icon(r: Ruleset, yid: String) -> String:
	var ydef: Dictionary = r.get_yield(yid)
	var custom: String = str(ydef.get("icon", ""))
	if not custom.is_empty():
		return custom
	var role: String = str(ydef.get("role", ""))
	if role == "growth" or yid == "food":
		return "🌾"
	if role == "production" or yid == "production":
		return "⚒"
	if role == "currency" or yid == "gold":
		return "🪙"
	if role == "research" or yid == "science":
		return "🔬"
	if role == "expansion" or yid == "culture":
		return "🎭"
	return "✦"



func _focus_icon(focus: String) -> String:
	match focus:
		"food":
			return "🌾"
		"production":
			return "⚒"
		"gold":
			return "🪙"
		"science":
			return "🔬"
		"culture":
			return "🎭"
		_:
			return "⚖"



func _building_icon(r: Ruleset, bid: String, bdef: Dictionary) -> String:
	var custom: String = str(bdef.get("icon", ""))
	if not custom.is_empty():
		return custom
	match bid:
		"palace":
			return "👑"
		"granary":
			return "🌾"
		"monument":
			return "🗿"
		"library":
			return "📚"
		"university":
			return "🎓"
		"barracks":
			return "⚔"
		"walls":
			return "🏰"
		"market":
			return "🪙"
		"workshop":
			return "⚒"
		"amphitheater":
			return "🎭"
		"aqueduct":
			return "💧"
		"harbor":
			return "⚓"
		"bank":
			return "🏦"
		"observatory":
			return "🔭"
		"grand_academy":
			return "🏛"
	var y: Dictionary = bdef.get("yields", {}) as Dictionary
	for yid: String in r.get_yield_ids():
		if int(y.get(yid, 0)) > 0:
			return _yield_icon(r, yid)
	return "🏛"



func _unit_icon(udef: Dictionary) -> String:
	var custom: String = str(udef.get("icon", ""))
	if not custom.is_empty():
		return custom
	var ab: Array = udef.get("abilities", []) as Array
	if AbilitiesDSL.has_flag(ab, "can_found_city"):
		return "⛺"
	if AbilitiesDSL.has_flag(ab, "can_build_improvements"):
		return "⚒"
	var cls: String = str(udef.get("combat_class", udef.get("role", "combat")))
	if cls == "ranged":
		return "🏹"
	if cls == "cavalry":
		return "🐎"
	if cls == "siege":
		return "☄"
	if cls == "anti_cavalry":
		return "🔱"
	if cls == "naval" or str(udef.get("domain", "land")) == "naval":
		return "⛵"
	if cls == "recon":
		return "🧭"
	return "⚔"



func _improvement_icon(iid: String, idef: Dictionary) -> String:
	var custom: String = str(idef.get("icon", ""))
	if not custom.is_empty():
		return custom
	match iid:
		"farm":
			return "🌾"
		"mine":
			return "⛏"
		"lumber_mill":
			return "🪵"
		"trading_post":
			return "🏪"
	return "⚒"



func _format_yield_icons(r: Ruleset, ydict: Dictionary) -> String:
	var segs: PackedStringArray = PackedStringArray()
	for yid: String in r.get_yield_ids():
		segs.append("%s%d" % [_yield_icon(r, yid), int(ydict.get(yid, 0))])
	return " ".join(segs)



func _describe_building_effects_short(r: Ruleset, bdef: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var y: Dictionary = bdef.get("yields", {}) as Dictionary
	for yid: String in r.get_yield_ids():
		var amt: int = int(y.get(yid, 0))
		if amt != 0:
			parts.append("%s%d%s" % ["+" if amt > 0 else "", amt, _yield_icon(r, yid)])
	for ab_v: Variant in bdef.get("abilities", []):
		var s: String = str(ab_v)
		if s.begins_with("city_ranged:"):
			parts.append("ATK" + s.split(":")[1])
		elif s.begins_with("city_attack_range:"):
			parts.append("RNG" + s.split(":")[1])
		elif s.begins_with("city_attacks_per_turn:"):
			parts.append(s.split(":")[1] + " Volley")
		elif s.begins_with("city_bombard_splash:"):
			parts.append("Splash " + s.split(":")[1])
		elif s.begins_with("city_defense:"):
			parts.append("DEF" + s.split(":")[1])
		elif s.begins_with("city_hp:"):
			parts.append("HP" + s.split(":")[1])
		elif s.begins_with("new_unit_xp:"):
			parts.append(s.split(":")[1] + " XP")
		elif s.begins_with("city_stability:"):
			parts.append("Stab " + s.split(":")[1])
		elif s.begins_with("city_yield_modifier:"):
			var tok: PackedStringArray = s.split(":")
			if tok.size() >= 3:
				parts.append(tok[2] + " " + r.get_yield_short(tok[1]))
	return " · ".join(parts) if not parts.is_empty() else "Civic"



func _format_yield_line(r: Ruleset, ydict: Dictionary) -> String:
	var segs: PackedStringArray = PackedStringArray()
	for yid: String in r.get_yield_ids():
		segs.append("%s %d" % [r.get_yield_short(yid), int(ydict.get(yid, 0))])
	return " | ".join(segs)



func _format_prod_item_name(r: Ruleset, prod: Dictionary) -> String:
	var itype: String = str(prod.get("item_type", ""))
	var iid: String = str(prod.get("item_id", ""))
	if itype == "unit":
		return str(r.get_unit(iid).get("name", iid))
	if itype == "building":
		return str(r.get_building(iid).get("name", iid))
	return iid.replace("project_", "Project: ").capitalize()



func _describe_building_effects(r: Ruleset, bdef: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var y: Dictionary = bdef.get("yields", {}) as Dictionary
	for yid: String in r.get_yield_ids():
		var amt: int = int(y.get(yid, 0))
		if amt != 0:
			parts.append("%s%d %s" % ["+" if amt > 0 else "", amt, r.get_yield_short(yid)])
	for ab: Variant in bdef.get("abilities", []):
		parts.append(_format_ability_readable(r, str(ab)))
	return ", ".join(parts) if not parts.is_empty() else "Civic infrastructure"



func _describe_tech_unlocks(r: Ruleset, tech_id: String) -> String:
	var items: PackedStringArray = PackedStringArray()
	for u: Dictionary in TechTreeCanvas.collect_tech_unlocks(r, tech_id, hud._human_nid):
		var kind: String = str(u.get("kind", ""))
		var nm: String = str(u.get("name", ""))
		if kind == "unit":
			items.append(("⭐ " if bool(u.get("unique", false)) else "⚔ ") + nm + " (Unit)")
		elif kind == "building":
			items.append(("🌟 " if bool(u.get("wonder", false)) else "🏛 ") + nm + (" (Wonder)" if bool(u.get("wonder", false)) else " (Building)"))
		elif kind == "improvement":
			items.append("⚒ " + nm + " (Improvement)")
		elif kind == "victory":
			items.append("🏆 " + nm)
		elif kind == "leads_to":
			items.append("→ " + nm)
		else:
			items.append(nm)
	return " · ".join(items) if not items.is_empty() else "Era advancement"



func _describe_yield_dict(r: Ruleset, ydict: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for yid: String in r.get_yield_ids():
		var amt: int = int(ydict.get(yid, 0))
		if amt != 0:
			parts.append("%s%d %s" % ["+" if amt > 0 else "", amt, r.get_yield_short(yid)])
	return ", ".join(parts) if not parts.is_empty() else "Strategic bonus"



func _describe_yield_deltas_compact(r: Ruleset, ydict: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for yid: String in r.get_yield_ids():
		var amt: int = int(ydict.get(yid, 0))
		if amt != 0:
			parts.append("%s%d%s" % ["+" if amt > 0 else "", amt, _yield_icon(r, yid)])
	return " ".join(parts)



func _make_labeled_progress_bar(stored: int, total: int, label_text: String, fill_col: Color) -> ProgressBar:
	var sc: float = hud._ui_scale if hud != null else 1.0
	var bar: ProgressBar = ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = float(maxi(1, total))
	bar.value = float(clampi(stored, 0, maxi(1, total)))
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, roundf(26.0 * sc))

	var bg_sb: StyleBoxFlat = StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.09, 0.065, 0.045, 0.96)
	bg_sb.border_color = Color(0.56, 0.46, 0.28, 0.88)
	bg_sb.set_border_width_all(1)
	bg_sb.set_corner_radius_all(7)
	bar.add_theme_stylebox_override("background", bg_sb)

	# Tone down luminous fills (like Aurelian yellow-gold) so bright ivory text stays crystal-clear
	var lum: float = fill_col.r * 0.299 + fill_col.g * 0.587 + fill_col.b * 0.114
	var toned_fill: Color = fill_col.darkened(0.36) if lum > 0.46 else fill_col.darkened(0.16)
	var fill_sb: StyleBoxFlat = StyleBoxFlat.new()
	fill_sb.bg_color = toned_fill
	fill_sb.border_color = fill_col.lightened(0.14)
	fill_sb.set_border_width_all(1)
	fill_sb.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("fill", fill_sb)

	var mc: MarginContainer = MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_theme_constant_override("margin_left", 6)
	mc.add_theme_constant_override("margin_right", 6)

	var lbl: Label = Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", clampi(int(roundf(13.5 * sc)), 12, 19))
	lbl.add_theme_color_override("font_color", Color(1.0, 0.99, 0.94))
	lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.98))
	lbl.add_theme_constant_override("outline_size", 3)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	lbl.text = label_text
	mc.add_child(lbl)
	bar.add_child(mc)
	return bar



func _get_production_progress_info(st: GameState, r: Ruleset, city: Dictionary, cy: Dictionary) -> Dictionary:
	var cur_p: Dictionary = city.get("current_production", {}) as Dictionary
	if cur_p.is_empty():
		return {"name": "Idle", "is_project": false, "stored": 0, "cost": 1, "pct": 0, "turns_left": 0}
	var itype: String = str(cur_p.get("item_type", ""))
	var iid: String = str(cur_p.get("item_id", ""))
	var nm: String = _format_prod_item_name(r, cur_p)
	if itype == "project":
		return {"name": nm, "is_project": true, "stored": 0, "cost": 1, "pct": 100, "turns_left": 1}
	var prod_yid: String = r.get_yield_id_for_role("production", "production")
	var prod_per_turn: int = maxi(1, int(cy.get(prod_yid, 1)))
	var total_cost: int = maxi(1, CommandProcessor.get_item_production_cost(st, r, str(city["nation_id"]), itype, iid))
	var stored: int = maxi(0, int(city.get("production_stored", 0)))
	var pct: int = clampi(int(round(float(stored) * 100.0 / float(total_cost))), 0, 99 if stored < total_cost else 100)
	var rem: int = maxi(1, total_cost - stored)
	var turns_left: int = maxi(1, int(ceil(float(rem) / float(prod_per_turn))))
	return {
		"name": nm,
		"is_project": false,
		"stored": stored,
		"cost": total_cost,
		"pct": pct,
		"turns_left": turns_left,
	}



func _format_ability_readable(r: Ruleset, raw_ab: String) -> String:
	var s: String = raw_ab.strip_edges()
	match s:
		"can_found_city":
			return "Can found new %s" % r.get_term("city", "Cities")
		"can_build_improvements":
			return "Can construct tile improvements"
		"can_build_road":
			return "Can build roads (0.5x movement cost)"
		"ignore_terrain_cost":
			return "Ignores rough terrain movement penalties"
		"ignore_zoc":
			return "Ignores enemy Zone of Control"
		"hit_and_run":
			return "Hit-and-Run (retains 1 move after attacking)"
		"bridge_rivers":
			return "Can cross rivers without movement penalty"
		"siege_expert":
			return "Siege Expert (+75% attack vs cities)"
		"frontline_screen":
			return "Frontline Screen (protects ranged support in army)"
		"anti_cavalry":
			return "Anti-Cavalry (+40% combat vs cavalry)"
		"can_embark":
			return "Land units can embark onto coastal water"
		"coastal_only":
			return "Restricted to shallow coastal waters"
		"ocean_capable":
			return "Can sail across deep ocean tiles"
		"hidden_nationality":
			return "Hidden Nationality (raids without declaring war)"
		"heals_every_turn":
			return "Automatically heals every turn"
		"move_after_attack":
			return "Can move after attacking"
		"unlock_auto_workers":
			return "Unlocks Dynamic Auto-Improve Workers (P1/P2/P3 priorities inside borders)"
		"unlock_governors":
			return "Unlocks City Governors (6 distinct personalities to manage cities)"
		"player_only":
			return "Player Exclusive (cannot be trained or used by AI)"
		"infinite_charges":
			return "Infinite Builder Charges (never consumed by improvements or roads)"

	var tokens: PackedStringArray = s.split(":")
	if tokens.size() >= 2:
		var head: String = tokens[0]
		if head == "city_defense":
			return "%s City Defense" % tokens[1]
		if head == "city_hp":
			return "%s City Max HP" % tokens[1]
		if head == "city_ranged":
			return "%s City Bombardment Strength" % tokens[1]
		if head == "city_attack_range":
			return "%s City Bombardment Range (Hexes)" % tokens[1]
		if head == "city_attacks_per_turn":
			return "%s Extra City Bombardment Volley per Turn" % tokens[1]
		if head == "city_bombard_splash":
			return "%s Artillery Splash Damage to Adjacent Enemies" % tokens[1]
		if head == "city_stability":
			return "%s City Stability" % tokens[1]
		if head == "new_unit_xp":
			return "%s Starting XP for trained units" % tokens[1]
		if head == "army_capacity":
			return "%s Tactical Army Stack Capacity" % tokens[1]
		if head == "trade_route_cap":
			return "%s Trade Route Capacity" % tokens[1]
		if head == "builder_charges":
			return "%s Builder Charges" % tokens[1]
		if head == "attacks_per_turn":
			return "%s Extra Attack per Turn" % tokens[1]
		if head == "adjacent_heal":
			return "%s HP/turn Heal to Adjacent Allies" % tokens[1]
		if head == "flanking_bonus":
			return "%s Flanking Combat Bonus" % tokens[1]
		if head == "city_yield_modifier" and tokens.size() >= 3:
			var yname: String = str(r.get_yield(tokens[1]).get("name", tokens[1].capitalize()))
			return "%s City %s" % [tokens[2], yname]
		if head == "yield_per_pop" and tokens.size() >= 3:
			var yname: String = str(r.get_yield(tokens[1]).get("name", tokens[1].capitalize()))
			return "%s %s per Population" % [tokens[2], yname]
		if head == "build_cost_mod" and tokens.size() >= 3:
			return "%s %s Production Cost" % [tokens[2], tokens[1].capitalize()]
		if head == "unit_stat_mod":
			if tokens.size() == 3:
				return "%s Unit %s" % [tokens[2], tokens[1].capitalize()]
			elif tokens.size() >= 4:
				return "%s %s (%s)" % [tokens[3], tokens[2].capitalize(), tokens[1].replace("=", " ")]
		if head == "yield_bonus" and tokens.size() >= 3:
			var cond_txt: String = tokens[1].replace("on_terrain=", "on ").replace("on_feature=", "on ").replace("on_resource=", "on ").replace("_", " ")
			var y_txt: String = tokens[2].replace("_", " ")
			return "%s %s" % [y_txt, cond_txt]
		if head == "combat_bonus" and tokens.size() >= 3:
			var ctx_txt: String = tokens[1].replace("vs_tag=", "vs ").replace("on_terrain=", "on ").replace("on_feature=", "in ").replace("_", " ")
			return "%s Combat (%s)" % [tokens[2], ctx_txt]
		if head == "on_turn_start" and tokens.size() >= 3 and tokens[1] == "heal":
			return "%s HP/turn healing" % tokens[2]
		if head == "good_conversion" and tokens.size() >= 4:
			var pair: PackedStringArray = tokens[1].split("->")
			if pair.size() == 2:
				return "Converts %s %s -> %s %s/turn" % [tokens[2], pair[0].capitalize(), tokens[3], pair[1].capitalize()]
	return s.replace("_", " ").replace(":", " ")



func _format_promotion_stat_short(r: Ruleset, pdef: Dictionary) -> String:
	## Formats a promotion's stats concisely (e.g. '+20% Atk', '+1 Moves', '+10 HP/t') for any mod ruleset.
	var parts: PackedStringArray = PackedStringArray()
	for ab_v: Variant in pdef.get("abilities", []):
		var s: String = str(ab_v).strip_edges()
		if s == "heals_every_turn":
			continue
		if s == "move_after_attack":
			parts.append("Move after Atk")
			continue
		var tok: PackedStringArray = s.split(":")
		if tok.size() >= 2 and tok[0] == "attacks_per_turn":
			parts.append("%s Atk/t" % tok[1])
		elif tok.size() >= 2 and tok[0] == "adjacent_heal":
			parts.append("%s Adj Heal" % tok[1])
		elif tok.size() >= 2 and tok[0] == "flanking_bonus":
			parts.append("%s Flank" % tok[1])
		elif tok.size() >= 3 and tok[0] == "combat_bonus":
			var cond: String = tok[1]
			var short_c: String = "Atk" if cond == "attacking" else ("Def" if cond == "defending" else ("vs City" if cond == "vs_city" else cond.replace("vs_tag=", "vs ").replace("_", " ")))
			parts.append("%s %s" % [tok[2], short_c])
		elif tok.size() >= 3 and tok[0] == "unit_stat_mod":
			var stat_nm: String = tok[1] if tok.size() == 3 else tok[2]
			var stat_val: String = tok[2] if tok.size() == 3 else tok[3]
			var short_st: String = "Moves" if stat_nm == "moves" else ("Max HP" if stat_nm == "max_hp" else ("Range" if stat_nm == "range" else stat_nm.capitalize()))
			parts.append("%s %s" % [stat_val, short_st])
		elif tok.size() >= 3 and tok[0] == "on_turn_start" and tok[1] == "heal":
			parts.append("%s HP/t" % tok[2])
		else:
			parts.append(_format_ability_readable(r, s))
	if parts.is_empty():
		return str(pdef.get("description", ""))
	return ", ".join(parts)



func _format_unit_promotions_compact(r: Ruleset, unit: Dictionary) -> String:
	## Returns compact '★ Name (Stat), Name2 (Stat2)' string for drawer & unit lists.
	var promos: Array = unit.get("promotions", []) as Array
	if promos.is_empty():
		return ""
	var items: PackedStringArray = PackedStringArray()
	for pr_v: Variant in promos:
		var pid: String = str(pr_v)
		var pdef: Dictionary = r.get_promotion(pid)
		var pname: String = str(pdef.get("name", pid.capitalize()))
		var stat_s: String = _format_promotion_stat_short(r, pdef)
		if not stat_s.is_empty():
			items.append("%s (%s)" % [pname, stat_s])
		else:
			items.append(pname)
	return "★ " + ", ".join(items)



func _format_unit_promotions_detailed(r: Ruleset, unit: Dictionary) -> PackedStringArray:
	## Returns itemized promotion lines with Promotion Name + full stat breakdown for modals.
	var out: PackedStringArray = PackedStringArray()
	for pr_v: Variant in unit.get("promotions", []):
		var pid: String = str(pr_v)
		var pdef: Dictionary = r.get_promotion(pid)
		var pname: String = str(pdef.get("name", pid.capitalize()))
		var stat_s: String = _format_promotion_stat_short(r, pdef)
		var pdesc: String = str(pdef.get("description", ""))
		if not stat_s.is_empty() and not pdesc.is_empty():
			out.append("• ★ %s [%s] — %s" % [pname, stat_s, pdesc])
		elif not stat_s.is_empty():
			out.append("• ★ %s — %s" % [pname, stat_s])
		else:
			out.append("• ★ %s — %s" % [pname, pdesc if not pdesc.is_empty() else "Veteran Promotion"])
	return out



func _auto_unit_description(udef: Dictionary, cls_str: String) -> String:
	var role: String = str(udef.get("role", "combat"))
	var ab: Array = udef.get("abilities", []) as Array
	if AbilitiesDSL.has_flag(ab, "can_found_city"):
		return "Civilian expedition that establishes a brand-new settlement on habitable land."
	if AbilitiesDSL.has_flag(ab, "can_build_improvements"):
		return "Civilian engineering unit that builds tile improvements and roads to boost yields and logistics."
	if cls_str == "Siege":
		return "Heavy bombardment unit built to shatter city walls and fortifications (+75% vs cities)."
	if cls_str == "Ranged" or role == "ranged":
		return "Fires volleys from range without taking counter-damage; adds Ranged Support Volley when stacked with frontline infantry."
	if cls_str == "Cavalry":
		return "Fast flanking strike unit with enhanced Flanking bonuses and Hit-and-Run maneuverability."
	if cls_str == "Anti Cavalry":
		return "Disciplined spear formation that counters Cavalry charges (+40% vs Cavalry) and screens support units."
	if cls_str == "Naval":
		return "Seafaring warship controlling coastal lanes, trade routes, and ocean exploration."
	if role == "recon":
		return "Nimble explorer that uncovers fog quickly, claims Ancient Ruins, and ignores rough terrain."
	return "Frontline combat unit that holds territory, screens ranged allies inside Tactical Armies, and captures enemy settlements."



func _add_modal_card(title: String, body: String, bg_col: Color, border_col: Color, lead_ctrl: Control = null) -> void:
	var sc: float = hud._ui_scale
	var card: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = UITheme.make_cartographer_card_stylebox(border_col, bg_col, roundf(11.0 * sc), roundf(9.0 * sc), 4)
	card.add_theme_stylebox_override("panel", sb)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", int(roundf(4.0 * sc)))

	var tl_parsed: Dictionary = hud._icons.extract_leading_icon(title)
	var tl_tex: Texture2D = tl_parsed.get("tex", null) as Texture2D
	var tl_clean: String = str(tl_parsed.get("text", title))
	var tl: Label = Label.new()
	tl.text = tl_clean
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UITheme.apply_display_font(tl, hud._engine.ruleset if hud._engine != null else null)
	tl.add_theme_font_size_override("font_size", clampi(int(roundf(17.5 * sc)), 14, 27))
	tl.add_theme_color_override("font_color", Color(0.99, 0.94, 0.80))
	if tl_tex != null:
		var thb: HBoxContainer = HBoxContainer.new()
		thb.add_theme_constant_override("separation", int(roundf(6.0 * sc)))
		thb.add_child(IconLibrary.make_icon_rect(tl_tex, clampi(int(roundf(20.0 * sc)), 16, 28)))
		thb.add_child(tl)
		vb.add_child(thb)
	else:
		vb.add_child(tl)

	var body_fs: int = clampi(int(roundf(15.5 * sc)), 12, 24)
	var body_col: Color = Color(0.92, 0.88, 0.80)
	if hud._icons.has_mapped_emoji(body):
		var rtl: RichTextLabel = hud._icons.make_rich_label(body, body_fs, body_col, clampi(int(roundf(float(body_fs) * 1.15)), 15, 26))
		rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_child(rtl)
	else:
		var bl: Label = Label.new()
		bl.text = body
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.add_theme_font_size_override("font_size", body_fs)
		bl.add_theme_color_override("font_color", body_col)
		vb.add_child(bl)

	if lead_ctrl != null:
		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", int(roundf(10.0 * sc)))
		hb.add_child(lead_ctrl)
		hb.add_child(vb)
		card.add_child(hb)
	else:
		card.add_child(vb)
	hud.modal_list.add_child(card)



func _estimate_button_height(btn: Button, avail_w: float) -> float:
	var fs: int = btn.get_theme_font_size("font_size")
	if fs <= 0:
		fs = int(roundf(16.0 * hud._ui_scale))
	var cpl: float = maxf(14.0, (avail_w - 22.0) / maxf(8.0, float(fs) * 0.56))
	var est_lines: int = 0
	for ln: String in btn.text.split("\n"):
		if btn.autowrap_mode != TextServer.AUTOWRAP_OFF:
			est_lines += maxi(1, int(ceil(float(maxi(1, ln.length())) / cpl)))
		else:
			est_lines += 1
	var text_h: float = float(maxi(1, est_lines)) * (float(fs) * 1.38) + 18.0
	if btn.autowrap_mode != TextServer.AUTOWRAP_OFF:
		return maxf(text_h, btn.custom_minimum_size.y)
	return maxf(text_h, maxf(btn.custom_minimum_size.y, btn.get_combined_minimum_size().y))



func _estimate_compact_modal_height(inner_w: float) -> float:
	if hud.modal_list == null:
		return 0.0
	var total_h: float = 0.0
	var sep: float = 6.0
	var n: int = hud.modal_list.get_child_count()
	for i: int in range(n):
		var ch: Control = hud.modal_list.get_child(i) as Control
		if ch == null or not ch.visible:
			continue
		if i > 0:
			total_h += sep
		if ch is Label:
			var lb: Label = ch as Label
			var fs: int = lb.get_theme_font_size("font_size")
			if fs <= 0:
				fs = int(roundf(17.5 * hud._ui_scale))
			var cpl: float = maxf(18.0, inner_w / maxf(8.0, float(fs) * 0.56))
			var est_lines: int = 0
			for ln: String in lb.text.split("\n"):
				est_lines += maxi(1, int(ceil(float(maxi(1, ln.length())) / cpl)))
			total_h += float(maxi(1, est_lines)) * (float(fs) * 1.38) + 4.0
		elif ch is RichTextLabel:
			var rl: RichTextLabel = ch as RichTextLabel
			var rfs: int = rl.get_theme_font_size("normal_font_size")
			if rfs <= 0:
				rfs = int(roundf(17.0 * hud._ui_scale))
			var plain_r: String = rl.get_parsed_text()
			var rcpl: float = maxf(18.0, inner_w / maxf(8.0, float(rfs) * 0.58))
			var rlines: int = 0
			for rln: String in plain_r.split("\n"):
				rlines += maxi(1, int(ceil(float(maxi(1, rln.length())) / rcpl)))
			total_h += maxf(rl.get_combined_minimum_size().y, float(maxi(1, rlines)) * (float(rfs) * 1.42) + 6.0)
		elif ch is Button:
			total_h += _estimate_button_height(ch as Button, inner_w)
		elif ch is GridContainer:
			var gr: GridContainer = ch as GridContainer
			var cols: int = maxi(1, gr.columns)
			var col_w: float = maxf(120.0, (inner_w - float(cols - 1) * 8.0) / float(cols))
			var row_h: float = 0.0
			var row_cnt: int = 0
			var ci: int = 0
			for sub_v: Node in gr.get_children():
				var sc_ctrl: Control = sub_v as Control
				if sc_ctrl == null or not sc_ctrl.visible:
					continue
				var sh: float = _estimate_button_height(sc_ctrl as Button, col_w) if sc_ctrl is Button else maxf(sc_ctrl.custom_minimum_size.y, sc_ctrl.get_combined_minimum_size().y)
				row_h = maxf(row_h, sh)
				ci += 1
				if ci % cols == 0:
					total_h += row_h + (6.0 if row_cnt > 0 else 0.0)
					row_cnt += 1
					row_h = 0.0
			if row_h > 0.0:
				total_h += row_h + (6.0 if row_cnt > 0 else 0.0)
		elif ch is HFlowContainer:
			var hf: HFlowContainer = ch as HFlowContainer
			var row_x: float = 0.0
			var row_h2: float = 0.0
			var rows_h: float = 0.0
			for sub_f: Node in hf.get_children():
				var fc: Control = sub_f as Control
				if fc == null or not fc.visible:
					continue
				var fw: float = maxf(fc.custom_minimum_size.x, fc.get_combined_minimum_size().x)
				var fh: float = maxf(fc.custom_minimum_size.y, fc.get_combined_minimum_size().y)
				if row_x > 0.0 and row_x + fw > inner_w:
					rows_h += row_h2 + 6.0
					row_x = fw + 8.0
					row_h2 = fh
				else:
					row_x += fw + 8.0
					row_h2 = maxf(row_h2, fh)
			total_h += rows_h + row_h2
		elif ch is HBoxContainer:
			var max_ch_h: float = 0.0
			for sub_h: Node in ch.get_children():
				var hc: Control = sub_h as Control
				if hc == null or not hc.visible:
					continue
				if hc is Button:
					max_ch_h = maxf(max_ch_h, _estimate_button_height(hc as Button, maxf(120.0, inner_w - 64.0)))
				else:
					max_ch_h = maxf(max_ch_h, maxf(hc.custom_minimum_size.y, hc.get_combined_minimum_size().y))
			total_h += maxf(max_ch_h, 42.0)
		elif ch is PanelContainer:
			var card_h: float = 22.0
			for sub: Node in ch.find_children("*", "Label", true, false):
				var slb: Label = sub as Label
				var sfs: int = slb.get_theme_font_size("font_size")
				if sfs <= 0:
					sfs = int(roundf(15.5 * hud._ui_scale))
				var scpl: float = maxf(18.0, (inner_w - 32.0) / maxf(8.0, float(sfs) * 0.56))
				var sub_lines: int = 0
				for sln: String in slb.text.split("\n"):
					sub_lines += maxi(1, int(ceil(float(maxi(1, sln.length())) / scpl)))
				card_h += float(maxi(1, sub_lines)) * (float(sfs) * 1.38) + 4.0
			for sub_f2: Node in ch.find_children("*", "HFlowContainer", true, false):
				var sf2: HFlowContainer = sub_f2 as HFlowContainer
				if sf2.get_child_count() > 0:
					card_h += roundf(46.0 * hud._ui_scale)
			for sub_pb: Node in ch.find_children("*", "ProgressBar", true, false):
				card_h += roundf(28.0 * hud._ui_scale)
			total_h += maxf(card_h, 48.0)
		else:
			total_h += maxf(ch.custom_minimum_size.y, ch.get_combined_minimum_size().y)
	return total_h



func _preseed_modal_autowrap_widths(node: Node, avail_w: float) -> void:
	## Pre-seeds horizontal width on newly created autowrapped Labels/Buttons before the first
	## container sort so Godot 4 never computes a 1-char-per-line (~2500px tall) minimum height
	## spike that can push compact modals off the top of the screen.
	if node == null or avail_w <= 64.0:
		return
	var next_w: float = avail_w
	if node is GridContainer:
		var cols: int = maxi(1, (node as GridContainer).columns)
		next_w = maxf(120.0, (avail_w - float(cols - 1) * 8.0) / float(cols))
	elif node is PanelContainer:
		next_w = maxf(120.0, avail_w - 22.0)
	elif node is HBoxContainer:
		var hbc: HBoxContainer = node as HBoxContainer
		var fixed_w: float = 0.0
		var flex_cnt: int = 0
		for hch: Node in hbc.get_children():
			var hc: Control = hch as Control
			if hc == null or not hc.visible:
				continue
			if (hc.size_flags_horizontal & Control.SIZE_EXPAND) != 0:
				flex_cnt += 1
			else:
				fixed_w += maxf(hc.custom_minimum_size.x, hc.get_combined_minimum_size().x) + 10.0
		if flex_cnt > 0:
			next_w = maxf(120.0, (avail_w - fixed_w) / float(flex_cnt))
	for ch: Node in node.get_children():
		if ch is Label:
			var lb: Label = ch as Label
			if lb.autowrap_mode != TextServer.AUTOWRAP_OFF and lb.size.x < 64.0:
				var prev_lw: float = lb.custom_minimum_size.x
				lb.size = Vector2(next_w, 0.0)
				if prev_lw < next_w:
					lb.custom_minimum_size.x = next_w
					var shaped_l: Vector2 = lb.get_combined_minimum_size()
					lb.custom_minimum_size.x = prev_lw
					lb.size = Vector2(next_w, shaped_l.y)
		elif ch is Button:
			var bt: Button = ch as Button
			if bt.autowrap_mode != TextServer.AUTOWRAP_OFF and bt.size.x < 64.0:
				var prev_bw: float = bt.custom_minimum_size.x
				bt.size = Vector2(next_w, 0.0)
				if prev_bw < next_w:
					bt.custom_minimum_size.x = next_w
					var shaped_b: Vector2 = bt.get_combined_minimum_size()
					bt.custom_minimum_size.x = prev_bw
					bt.size = Vector2(next_w, shaped_b.y)
		else:
			_preseed_modal_autowrap_widths(ch, next_w)



func _reset_modal_vertical_sizes() -> void:
	## Forces Godot 4's ScrollContainer / PanelContainer / MarginContainer chain to release any
	## stale expanded vertical height so compact dialogs shrink tightly and stay centered on-screen.
	if hud.modal_list != null:
		hud.modal_list.size = Vector2(hud.modal_list.size.x, 0.0)
		hud.modal_list.reset_size()
	if hud.modal_scroll != null:
		var list_pad: MarginContainer = hud.modal_scroll.get_node_or_null("ListPad") as MarginContainer
		if list_pad != null:
			list_pad.size = Vector2(list_pad.size.x, 0.0)
			list_pad.reset_size()
		hud.modal_scroll.size = Vector2(hud.modal_scroll.size.x, 0.0)
		hud.modal_scroll.reset_size()
	if hud.modal_panel != null:
		var vbox: Container = hud.modal_panel.get_node_or_null("Margin/VBox") as Container
		if vbox != null:
			vbox.size = Vector2(vbox.size.x, 0.0)
			vbox.reset_size()
			vbox.queue_sort()
		var inner_m: Container = hud.modal_panel.get_node_or_null("Margin") as Container
		if inner_m != null:
			inner_m.size = Vector2(inner_m.size.x, 0.0)
			inner_m.reset_size()
			inner_m.queue_sort()
		hud.modal_panel.size = Vector2(hud.modal_panel.custom_minimum_size.x if hud.modal_panel.custom_minimum_size.x > 0.0 else hud.modal_panel.size.x, 0.0)
		hud.modal_panel.reset_size()
		hud.modal_panel.queue_sort()
	if hud.modal_backdrop != null:
		var mm: Container = hud.modal_backdrop.get_node_or_null("ModalMargin") as Container
		if mm != null:
			mm.queue_sort()



func get_modal_breathing_margins() -> Dictionary:
	## Proportional inset margins that pull modals, Tech Tree, and Policy Tree cleanly
	## inward from curved ultrawide Android phone edges while staying crisp on 16:9 screens.
	var sl: float = float(hud._safe_insets.get("left", 0.0))
	var st_pad: float = float(hud._safe_insets.get("top", 0.0))
	var sr: float = float(hud._safe_insets.get("right", 0.0))
	var sb_pad: float = float(hud._safe_insets.get("bottom", 0.0))
	var vp_sz: Vector2 = hud.get_viewport().get_visible_rect().size if (hud.is_inside_tree() and hud.get_viewport() != null) else Vector2(1280.0, 720.0)
	if vp_sz.x <= 100.0 or vp_sz.y <= 100.0:
		vp_sz = Vector2(1280.0, 720.0)
	var extra_h: float = roundf(clampf(vp_sz.x * 0.052, 36.0, 96.0))
	var extra_v: float = roundf(clampf(vp_sz.y * 0.026, 16.0, 26.0))
	return {
		"left": int(roundf(extra_h + sl)),
		"right": int(roundf(extra_h + sr)),
		"top": int(roundf(extra_v + st_pad)),
		"bottom": int(roundf(extra_v + sb_pad)),
	}



func _configure_modal_layout(is_compact: bool, compact_w: float = 680.0) -> void:
	## Sizes compact menus and dialogs dynamically to their exact content with ZERO scrollbars
	## whenever they fit inside the safe viewport, and clamps/scrolls cleanly when taller or wider!
	if hud.modal_panel == null or hud.modal_scroll == null:
		return
	hud._modal_layout_epoch += 1
	hud._modal_is_compact = is_compact
	hud._modal_max_w = compact_w
	var sc: float = hud._ui_scale
	var b_pad: Dictionary = get_modal_breathing_margins()
	var vp_sz: Vector2 = hud.get_viewport().get_visible_rect().size if (hud.is_inside_tree() and hud.get_viewport() != null) else Vector2(1280.0, 720.0)
	if vp_sz.x <= 100.0 or vp_sz.y <= 100.0:
		vp_sz = Vector2(1280.0, 720.0)
	var safe_w: float = maxf(340.0, vp_sz.x - float(b_pad["left"]) - float(b_pad["right"]) - 8.0)
	var safe_h: float = maxf(240.0, vp_sz.y - float(b_pad["top"]) - float(b_pad["bottom"]) - 8.0)
	var list_pad: MarginContainer = hud.modal_scroll.get_node_or_null("ListPad") as MarginContainer

	if not is_compact:
		hud._modal_settle_frames = 0
		var wrap_w: float = safe_w
		if compact_w > 0.0:
			var bound_w: float = clampf(roundf(compact_w * sc), 360.0, safe_w)
			hud.modal_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			hud.modal_panel.custom_minimum_size = Vector2(bound_w, 0.0)
			wrap_w = bound_w
		else:
			hud.modal_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hud.modal_panel.custom_minimum_size = Vector2.ZERO
		hud.modal_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		hud.modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		hud.modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		hud.modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		hud.modal_scroll.custom_minimum_size = Vector2.ZERO
		if list_pad != null:
			list_pad.add_theme_constant_override("margin_right", 8)
		if not hud._modal_is_cinematic_fullscreen and hud._active_tree_scroll == null:
			var wrap_target: float = maxf(280.0, wrap_w)
			UITheme.enforce_tree_text_wrapping(hud.modal_panel, wrap_target)
			_last_wrapped_epoch = hud._modal_layout_epoch
			_last_wrapped_w = wrap_target
		_reset_modal_vertical_sizes()
		hud.call_deferred("_enforce_modal_viewport_bounds", hud._modal_layout_epoch, 0)
		return

	var target_w: float = clampf(roundf(compact_w * sc), 340.0, safe_w)
	hud.modal_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	hud.modal_panel.custom_minimum_size = Vector2(target_w, 0.0)
	if list_pad != null:
		list_pad.add_theme_constant_override("margin_right", 0)

	var inner_w: float = maxf(260.0, target_w - 44.0)
	UITheme.enforce_tree_text_wrapping(hud.modal_panel, maxf(280.0, target_w))
	_last_wrapped_epoch = hud._modal_layout_epoch
	_last_wrapped_w = maxf(280.0, target_w)
	_preseed_modal_autowrap_widths(hud.modal_list, inner_w)
	var est_list_h: float = _estimate_compact_modal_height(inner_w)
	var chrome_h: float = roundf(56.0 * sc) + 36.0
	if est_list_h + chrome_h <= safe_h:
		hud.modal_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hud.modal_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		hud.modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		hud.modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		hud.modal_scroll.custom_minimum_size = Vector2.ZERO
	else:
		hud.modal_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		hud.modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		hud.modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		hud.modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		hud.modal_scroll.custom_minimum_size = Vector2.ZERO
		if list_pad != null:
			list_pad.add_theme_constant_override("margin_right", 8)
	_reset_modal_vertical_sizes()
	hud._modal_settle_frames = 3
	hud.call_deferred("_enforce_modal_viewport_bounds", hud._modal_layout_epoch, 0)



func _enforce_modal_viewport_bounds(epoch: int = -1, pass_idx: int = 0) -> void:
	## Post-layout safety guard ensuring NO dialog box can ever exceed screen bounds,
	## drift off-screen (blank modal box), shrink iteratively across settle passes, or keep
	## stale vertical height on any device resolution, aspect ratio, UI Scale, or transition!
	if epoch != -1 and epoch != hud._modal_layout_epoch:
		return
	if hud.modal_backdrop == null or not hud.modal_backdrop.visible or hud.modal_panel == null or hud.modal_scroll == null or hud.modal_list == null:
		return
	if hud._modal_is_cinematic_fullscreen:
		return
	var b_pad: Dictionary = get_modal_breathing_margins()
	var vp_sz: Vector2 = hud.get_viewport().get_visible_rect().size if (hud.is_inside_tree() and hud.get_viewport() != null) else Vector2(1280.0, 720.0)
	if vp_sz.x <= 100.0 or vp_sz.y <= 100.0:
		return
	var mm: MarginContainer = hud.modal_backdrop.get_node_or_null("ModalMargin") as MarginContainer
	var ml: float = float(mm.get_theme_constant("margin_left")) if mm != null else float(b_pad["left"])
	var mr: float = float(mm.get_theme_constant("margin_right")) if mm != null else float(b_pad["right"])
	var mt: float = float(mm.get_theme_constant("margin_top")) if mm != null else float(b_pad["top"])
	var mb: float = float(mm.get_theme_constant("margin_bottom")) if mm != null else float(b_pad["bottom"])
	var safe_w: float = maxf(300.0, vp_sz.x - ml - mr - 6.0)
	var safe_h: float = maxf(220.0, vp_sz.y - mt - mb - 6.0)
	hud.modal_panel.clip_contents = true
	var eff_panel_w: float = safe_w
	if not hud._modal_is_half_sheet and (hud._modal_is_compact or hud._modal_max_w > 0.0):
		var min_floor: float = 340.0 if hud._modal_is_compact else 360.0
		eff_panel_w = clampf(roundf(hud._modal_max_w * hud._ui_scale), minf(min_floor, safe_w), safe_w)
		hud.modal_panel.custom_minimum_size.x = eff_panel_w
	elif hud.modal_panel.custom_minimum_size.x > safe_w:
		hud.modal_panel.custom_minimum_size.x = safe_w
	if hud._active_tree_scroll == null:
		var wrap_w_now: float = maxf(280.0, eff_panel_w)
		if _last_wrapped_epoch != hud._modal_layout_epoch or absf(_last_wrapped_w - wrap_w_now) >= 2.0:
			UITheme.enforce_tree_text_wrapping(hud.modal_panel, wrap_w_now)
			_last_wrapped_epoch = hud._modal_layout_epoch
			_last_wrapped_w = wrap_w_now
	if hud._modal_is_compact:
		# Wait until horizontal layout has settled so autowrapped labels/buttons report true wrapped height
		if hud.modal_list.size.x < 180.0:
			var target_inner_w: float = maxf(240.0, eff_panel_w - 44.0)
			_preseed_modal_autowrap_widths(hud.modal_list, target_inner_w)
			if hud._modal_settle_frames <= 0 and pass_idx < 3:
				hud._modal_settle_frames = 2
			return
		var header_node: Control = hud.modal_panel.get_node_or_null("Margin/VBox/Header") as Control
		var hdr_h: float = header_node.get_combined_minimum_size().y if header_node != null else roundf(48.0 * hud._ui_scale)
		var chrome_h: float = maxf(roundf(56.0 * hud._ui_scale) + 34.0, hdr_h + 44.0)
		var settled_content_h: float = hud.modal_list.get_combined_minimum_size().y
		var list_pad: MarginContainer = hud.modal_scroll.get_node_or_null("ListPad") as MarginContainer
		if settled_content_h + chrome_h > safe_h:
			hud.modal_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
			hud.modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
			hud.modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
			if list_pad != null:
				list_pad.add_theme_constant_override("margin_right", 8)
		else:
			hud.modal_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hud.modal_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			hud.modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			if list_pad != null:
				list_pad.add_theme_constant_override("margin_right", 0)
		var panel_min_y: float = hud.modal_panel.get_combined_minimum_size().y
		var needs_shrink_reset: bool = (
			hud.modal_panel.size.y > safe_h + 2.0
			or hud.modal_panel.size.x > safe_w + 2.0
			or hud.modal_panel.position.y < -1.0
			or (
				hud.modal_panel.size_flags_vertical == Control.SIZE_SHRINK_CENTER
				and absf(hud.modal_panel.size.y - panel_min_y) > 4.0
			)
		)
		if needs_shrink_reset:
			_reset_modal_vertical_sizes()
			if hud._modal_settle_frames <= 0 and pass_idx < 2:
				hud._modal_settle_frames = 1
	elif hud.modal_panel.size.x > safe_w + 2.0:
		hud.modal_panel.size = Vector2(safe_w, minf(hud.modal_panel.size.y, safe_h))
		hud.modal_panel.queue_sort()



func _clear_modal(title: String, back_cb: Callable = Callable()) -> void:
	hud.close_yield_popover()
	hud.close_combat_versus()
	hud.close_lens_popover()
	if hud._modal_is_half_sheet:
		configure_half_sheet_layout(false)
	if hud._modal_is_cinematic_fullscreen:
		configure_cinematic_fullscreen_layout(false)
	hud._active_tree_scroll = null
	hud._modal_back_stack.clear()
	if back_cb.is_valid():
		hud._modal_back_stack.append(back_cb)
	if hud.modal_close != null:
		if hud._modal_back_stack.is_empty():
			hud.modal_close.text = "✕"
			hud.modal_close.tooltip_text = "Close"
		else:
			hud.modal_close.text = "←"
			hud.modal_close.tooltip_text = "Back to Previous Screen"
	var title_parsed: Dictionary = hud._icons.extract_leading_icon(title)
	var title_tex: Texture2D = title_parsed.get("tex", null) as Texture2D
	var title_clean: String = str(title_parsed.get("text", title))
	var hdr_box: HBoxContainer = hud.modal_title.get_parent() as HBoxContainer if hud.modal_title != null else null
	if hdr_box != null:
		var title_ic: TextureRect = hdr_box.get_node_or_null("ModalTitleIcon") as TextureRect
		if title_ic == null:
			title_ic = TextureRect.new()
			title_ic.name = "ModalTitleIcon"
			title_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			title_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			title_ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			title_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			title_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hdr_box.add_child(title_ic)
			hdr_box.move_child(title_ic, 0)
			hdr_box.add_theme_constant_override("separation", int(roundf(8.0 * hud._ui_scale)))
		if title_tex != null:
			var ic_px: float = roundf(clampf(26.0 * hud._ui_scale, 20.0, 34.0))
			title_ic.texture = title_tex
			title_ic.custom_minimum_size = Vector2(ic_px, ic_px)
			title_ic.visible = true
		else:
			title_ic.texture = null
			title_ic.visible = false
	hud.modal_title.text = title_clean
	for c: Node in hud.modal_list.get_children():
		hud.modal_list.remove_child(c)
		c.queue_free()
	if hud.modal_scroll != null:
		hud.modal_scroll.scroll_vertical = 0
	hud._pending_modal_scroll_y = -1
	hud._pending_modal_scroll_frames = 0
	_configure_modal_layout(false, 0.0)


func configure_cinematic_fullscreen_layout(is_fullscreen: bool) -> void:
	## Full-bleed borderless E4 Woodcut Diagonal-Split canvas mode (ZERO outer modal box or header bar!).
	hud._modal_is_cinematic_fullscreen = is_fullscreen
	if hud.modal_backdrop == null or hud.modal_panel == null:
		return
	var mm: MarginContainer = hud.modal_backdrop.get_node_or_null("ModalMargin") as MarginContainer
	var inner_m: MarginContainer = hud.modal_panel.get_node_or_null("Margin") as MarginContainer
	var hdr: Control = hud.modal_panel.get_node_or_null("Margin/VBox/Header") as Control
	var list_pad: MarginContainer = hud.modal_scroll.get_node_or_null("ListPad") as MarginContainer if hud.modal_scroll != null else null
	var b_pad: Dictionary = get_modal_breathing_margins()

	if not is_fullscreen:
		hud.modal_backdrop.color = Color(0.03, 0.02, 0.015, 0.78)
		if mm != null:
			mm.add_theme_constant_override("margin_left", int(b_pad["left"]))
			mm.add_theme_constant_override("margin_top", int(b_pad["top"]))
			mm.add_theme_constant_override("margin_right", int(b_pad["right"]))
			mm.add_theme_constant_override("margin_bottom", int(b_pad["bottom"]))
		if inner_m != null:
			inner_m.add_theme_constant_override("margin_left", 12)
			inner_m.add_theme_constant_override("margin_top", 8)
			inner_m.add_theme_constant_override("margin_right", 12)
			inner_m.add_theme_constant_override("margin_bottom", 8)
		if hdr != null:
			hdr.visible = true
		hud.modal_panel.remove_theme_stylebox_override("panel")
		return

	hud._modal_is_compact = false
	hud._modal_settle_frames = 0
	hud.modal_backdrop.color = Color(0.03, 0.02, 0.015, 0.96)
	if mm != null:
		mm.add_theme_constant_override("margin_left", 0)
		mm.add_theme_constant_override("margin_top", 0)
		mm.add_theme_constant_override("margin_right", 0)
		mm.add_theme_constant_override("margin_bottom", 0)
	if inner_m != null:
		inner_m.add_theme_constant_override("margin_left", 0)
		inner_m.add_theme_constant_override("margin_top", 0)
		inner_m.add_theme_constant_override("margin_right", 0)
		inner_m.add_theme_constant_override("margin_bottom", 0)
	if hdr != null:
		hdr.visible = false
	hud.modal_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	hud.modal_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud.modal_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud.modal_panel.custom_minimum_size = Vector2.ZERO
	if hud.modal_scroll != null:
		hud.modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		hud.modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		hud.modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if list_pad != null:
		list_pad.add_theme_constant_override("margin_right", 0)
		list_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if hud.modal_list != null:
		hud.modal_list.size_flags_vertical = Control.SIZE_EXPAND_FILL


func configure_half_sheet_layout(is_half_sheet: bool) -> void:
	## Docks Manage City as a clean bottom 58% half-sheet (or right half on ultra-wide aspect >= 2.0)
	## leaving the live hex map & city clearly framed in the open upper/left window!
	hud._modal_is_half_sheet = is_half_sheet
	if hud.modal_backdrop == null or hud.modal_panel == null:
		return
	var mm: MarginContainer = hud.modal_backdrop.get_node_or_null("ModalMargin") as MarginContainer
	var b_pad: Dictionary = get_modal_breathing_margins()
	if not is_half_sheet:
		hud.modal_backdrop.color = Color(0.03, 0.02, 0.015, 0.78)
		if mm != null:
			mm.add_theme_constant_override("margin_left", int(b_pad["left"]))
			mm.add_theme_constant_override("margin_top", int(b_pad["top"]))
			mm.add_theme_constant_override("margin_right", int(b_pad["right"]))
			mm.add_theme_constant_override("margin_bottom", int(b_pad["bottom"]))
		return

	var vp_sz: Vector2 = hud.get_viewport().get_visible_rect().size if (hud.is_inside_tree() and hud.get_viewport() != null) else Vector2(1280.0, 720.0)
	if vp_sz.x <= 100.0 or vp_sz.y <= 100.0:
		vp_sz = Vector2(1280.0, 720.0)
	var aspect: float = vp_sz.x / maxf(1.0, vp_sz.y)
	hud.modal_backdrop.color = Color(0.03, 0.02, 0.015, 0.24)
	if mm != null:
		if aspect >= 2.0:
			# Right-docked half-sheet on ultra-wide phones/tablets
			var left_m: int = int(roundf(vp_sz.x * 0.44))
			mm.add_theme_constant_override("margin_left", maxi(left_m, int(b_pad["left"])))
			mm.add_theme_constant_override("margin_top", int(b_pad["top"]))
			mm.add_theme_constant_override("margin_right", int(b_pad["right"]))
			mm.add_theme_constant_override("margin_bottom", int(b_pad["bottom"]))
		else:
			# Bottom-docked 58% half-sheet keeping city clearly framed in top 42%
			var top_m: int = int(roundf(vp_sz.y * 0.40))
			mm.add_theme_constant_override("margin_left", int(b_pad["left"]))
			mm.add_theme_constant_override("margin_top", maxi(top_m, int(b_pad["top"])))
			mm.add_theme_constant_override("margin_right", int(b_pad["right"]))
			mm.add_theme_constant_override("margin_bottom", int(b_pad["bottom"]))
	hud.modal_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud.modal_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud.modal_panel.custom_minimum_size = Vector2.ZERO
	if hud.modal_scroll != null:
		hud.modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		hud.modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_reset_modal_vertical_sizes()



func _add_modal_info(text: String) -> void:
	var fs: int = clampi(int(roundf(17.0 * hud._ui_scale)), 13, 26)
	var col: Color = Color(0.92, 0.87, 0.77)
	if hud._icons.has_mapped_emoji(text):
		var rtl: RichTextLabel = hud._icons.make_rich_label(text, fs, col, clampi(int(roundf(float(fs) * 1.15)), 16, 28))
		rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hud.modal_list.add_child(rtl)
	else:
		var lbl: Label = Label.new()
		lbl.text = text
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", fs)
		lbl.add_theme_color_override("font_color", col)
		hud.modal_list.add_child(lbl)



func _add_modal_button(text: String, cb: Callable) -> Button:
	var btn: Button = Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.custom_minimum_size = Vector2(0, roundf(48.0 * hud._ui_scale))
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	hud._icons.apply_auto_button_icon(btn, text, clampi(int(roundf(22.0 * hud._ui_scale)), 16, 28))
	btn.pressed.connect(cb)
	hud.modal_list.add_child(btn)
	return btn
