class_name MapBannerRenderer
extends RefCounted
## City & City-State banners, faction crests, living map VFX, unit/hero combat VFX, and fog-honest map lenses.


static func infer_projectile_style(type_id: String, is_ranged: bool) -> String:
	match type_id:
		"dromon":
			return "greek_fire"
		"hellfire_mortar":
			return "fireball"
		"cannon", "caravel", "privateer", "merchantman":
			return "cannonball"
		"catapult", "trebuchet":
			return "boulder"
		"musketeer":
			return "musket"
		"crossbowman":
			return "bolt"
		"archer", "thorn_ranger", "keshik", "galley":
			return "arrow"
		"rail_frigate":
			return "railgun"
		"dreadnought":
			return "plasma"
		"corvette", "scout_probe":
			return "laser"
		_:
			return "arrow" if is_ranged else "clash"


static func projectile_color(style: String) -> Color:
	match style:
		"greek_fire", "fireball":
			return Color(1.0, 0.56, 0.14)
		"cannonball":
			return Color(0.98, 0.72, 0.24)
		"boulder":
			return Color(0.84, 0.78, 0.68)
		"musket":
			return Color(1.0, 0.86, 0.42)
		"railgun":
			return Color(0.24, 0.90, 1.0)
		"plasma":
			return Color(1.0, 0.68, 0.18)
		"laser":
			return Color(1.0, 0.34, 0.26)
		_:
			return Color(0.98, 0.94, 0.76)


static func crest_text_color(bg: Color) -> Color:
	var lum: float = bg.r * 0.299 + bg.g * 0.587 + bg.b * 0.114
	return Color(0.06, 0.07, 0.10, 0.98) if lum > 0.56 else Color(0.98, 0.97, 0.94, 0.98)


static func shield_poly(c: Vector2, r: float) -> PackedVector2Array:
	var rx: float = r * 0.92
	return PackedVector2Array([
		c + Vector2(-rx, -r * 0.80),
		c + Vector2(rx, -r * 0.80),
		c + Vector2(rx, r * 0.16),
		c + Vector2(0.0, r * 1.06),
		c + Vector2(-rx, r * 0.16),
	])


static func draw_map_icon(view: HexMapView, canvas: Node2D, icon_id: String, center_pos: Vector2, px: float, fallback_str: String, fallback_col: Color) -> void:
	var tex: Texture2D = view._icons.get_icon(icon_id)
	if tex != null:
		canvas.draw_texture_rect(tex, Rect2(center_pos - Vector2(px * 0.5, px * 0.5), Vector2(px, px)), false, Color.WHITE)
	else:
		canvas.draw_string(view._font, center_pos + Vector2(-px * 0.35, px * 0.32), fallback_str, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, int(roundf(px * 0.8))), fallback_col)


static func draw_faction_crest(view: HexMapView, canvas: Node2D, center: Vector2, radius: float, primary: Color, accent: Color, emblem: String, nation_id: String = "", masked_unknown: bool = false) -> void:
	## Draws a crisp Hand-Inked Heraldic Faction Shield Crest (or neutral '?' crest for unmet civs),
	## falling back cleanly to a Two-Tone Vector Shield Crest for sprite-less total conversions!
	var crest_tex: Texture2D = null
	if view._structure_sprites != null:
		if masked_unknown:
			crest_tex = view._structure_sprites.get_unknown_crest_texture()
		elif not nation_id.is_empty():
			crest_tex = view._structure_sprites.get_crest_texture(nation_id)
	if crest_tex != null:
		var sz: float = maxf(16.0, radius * 2.55)
		canvas.draw_circle(center + Vector2(0.0, 0.8), sz * 0.44, Color(0.03, 0.04, 0.07, 0.72))
		canvas.draw_texture_rect(crest_tex, Rect2(center - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz)), false)
		return
	var use_p: Color = Color(0.36, 0.42, 0.50) if masked_unknown else primary
	var use_a: Color = Color(0.14, 0.18, 0.24) if masked_unknown else accent
	var use_e: String = "?" if masked_unknown else emblem
	canvas.draw_colored_polygon(shield_poly(center, radius + 1.6), Color(0.04, 0.05, 0.08, 0.96))
	canvas.draw_colored_polygon(shield_poly(center, radius + 0.3), use_a)
	canvas.draw_colored_polygon(shield_poly(center, maxf(2.0, radius - 1.5)), use_p)
	if not use_e.is_empty():
		var tcol: Color = crest_text_color(use_p)
		var is_single: bool = use_e.length() <= 1
		var fs: int = (10 if radius >= 7.0 else 8) if is_single else (8 if radius >= 7.0 else 7)
		var off: Vector2 = Vector2(-4.2, 3.4) if is_single else (Vector2(-5.6, 2.9) if radius >= 7.0 else Vector2(-4.9, 2.7))
		canvas.draw_string(view._font, center + off, use_e, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tcol)


static func _is_pos_visible_in_view(view: HexMapView, local_pos: Vector2, pad: float = 160.0) -> bool:
	if not view._has_visible_rect:
		return true
	var r: Rect2 = view._last_visible_rect
	var wx: float = local_pos.x + view._current_draw_wrap_offset.x
	var wy: float = local_pos.y + view._current_draw_wrap_offset.y
	return (
		wx >= r.position.x - pad
		and wx <= r.end.x + pad
		and wy >= r.position.y - pad
		and wy <= r.end.y + pad
	)


static func draw_living_map_vfx(view: HexMapView, canvas: Node2D) -> void:
	## Lightweight Living Map Micro-VFX (zero terrain redraws; viewport-culled; respects reduce_motion setting!):
	## 1. Gentle sunlit Coast/Ocean water shimmer wave glints
	## 2. Warm flickering Raider Camp campfire embers & drifting sparks
	## 3. Animated Trade Caravan tokens gliding along active Trade Routes
	var is_atlas: bool = (view.semantic_tier == "atlas")
	var t_clk: float = 0.0 if view.reduce_motion else view._anim_clock

	# 1. Sunlit Water Shimmer (Coast & Ocean, skipped in Atlas & Reduce Motion, strictly viewport-culled!)
	if not is_atlas and not view.reduce_motion and not view._cached_water_cells.is_empty():
		for wc: Dictionary in view._cached_water_cells:
			var wpos: Vector2 = wc["pos"] as Vector2
			if not _is_pos_visible_in_view(view, wpos, 96.0):
				continue
			var ph: float = float(wc["phase"])
			var wave: float = sin(t_clk * 1.85 + ph)
			if wave > 0.15:
				var alpha: float = (wave - 0.15) * (0.28 if bool(wc["is_coast"]) else 0.20)
				var sx: float = cos(t_clk * 0.9 + ph) * 6.0
				var gcol: Color = Color(0.84, 0.95, 1.0, alpha)
				canvas.draw_line(wpos + Vector2(-10.0 + sx, -6.0), wpos + Vector2(2.0 + sx, -6.0), gcol, 1.6, false)
				canvas.draw_line(wpos + Vector2(-3.0 - sx * 0.7, 9.0), wpos + Vector2(9.0 - sx * 0.7, 9.0), Color(0.84, 0.95, 1.0, alpha * 0.75), 1.3, false)

	# 2. Raider Camp Campfire Ember Glow & Rising Wisps
	if not is_atlas and not view._cached_raider_cells.is_empty():
		for rc_pos: Vector2 in view._cached_raider_cells:
			if not _is_pos_visible_in_view(view, rc_pos, 110.0):
				continue
			var fire_p: Vector2 = rc_pos + Vector2(0.0, 2.0)
			var flicker: float = 0.78 + 0.22 * sin(t_clk * 7.5 + rc_pos.x * 0.1)
			canvas.draw_circle(fire_p, 8.5 * flicker, Color(1.0, 0.46, 0.10, 0.22 * flicker))
			canvas.draw_circle(fire_p, 4.2 * flicker, Color(1.0, 0.78, 0.24, 0.48 * flicker))
			if not view.reduce_motion:
				for sp_i: int in range(2):
					var cycle: float = fmod(t_clk * 0.75 + float(sp_i) * 0.5 + rc_pos.y * 0.01, 1.0)
					var ex: float = sin(cycle * TAU + float(sp_i) * 2.1) * 4.5
					var ey: float = -4.0 - cycle * 22.0
					var ea: float = (1.0 - cycle) * 0.85
					canvas.draw_circle(fire_p + Vector2(ex, ey), 1.8 * (1.0 - cycle * 0.4), Color(1.0, 0.68, 0.22, ea))

	# 3. Animated Trade Caravan Medallions gliding along active Trade Routes
	if not view._cached_trade_segments.is_empty():
		for seg: Dictionary in view._cached_trade_segments:
			var pa: Vector2 = seg["a"] as Vector2
			var pb: Vector2 = seg["b"] as Vector2
			var is_intl: bool = bool(seg["is_intl"])
			var ph: float = float(seg["phase"])
			var ping: float = 0.5 if view.reduce_motion else (0.5 - 0.5 * cos((t_clk * 0.26 + ph) * TAU))
			var cpos: Vector2 = pa.lerp(pb, ping)
			if not _is_pos_visible_in_view(view, cpos, 96.0):
				continue
			var bob: float = 0.0 if view.reduce_motion else sin(t_clk * 5.2 + ph * 6.0) * 1.8
			cpos.y += bob
			var is_hostile_seg: bool = bool(seg.get("is_hostile", false))
			var rcol: Color = Color(0.98, 0.26, 0.22, 0.98) if is_hostile_seg else (Color(1.0, 0.84, 0.28, 0.98) if is_intl else Color(0.42, 0.94, 0.66, 0.98))
			var cr: float = 7.5 if is_atlas else 6.2
			canvas.draw_circle(cpos + Vector2(0.0, 1.0), cr + 1.8, Color(0.05, 0.07, 0.11, 0.88))
			canvas.draw_circle(cpos, cr, rcol)
			canvas.draw_circle(cpos + Vector2(-1.4, -1.4), cr * 0.34, Color(1.0, 0.98, 0.90, 0.85))

	# 4. Burning / Smoking Siege Damage Visuals on Besieged or Battered Cities (hp < 65% or encircled!)
	if not is_atlas and not view._cached_siege_cities.is_empty():
		for scity: Dictionary in view._cached_siege_cities:
			var spos: Vector2 = scity["pos"] as Vector2
			if not _is_pos_visible_in_view(view, spos, 120.0):
				continue
			var severity: float = clampf(float(scity.get("severity", 0.5)), 0.25, 1.0)
			var ph_s: float = float(scity.get("phase", 0.0))
			var fire_base: Vector2 = spos + Vector2(0.0, -10.0)
			var flk: float = 0.82 + 0.18 * sin(t_clk * 6.8 + ph_s)
			# Warm orange siege-fire glow along ramparts
			canvas.draw_circle(fire_base + Vector2(-10.0, 4.0), (10.0 + 7.0 * severity) * flk, Color(1.0, 0.36, 0.08, 0.22 * severity))
			canvas.draw_circle(fire_base + Vector2(9.0, 2.0), (8.0 + 6.0 * severity) * flk, Color(1.0, 0.54, 0.12, 0.26 * severity))
			var plume_cnt: int = 3 if severity >= 0.65 else 2
			for pi: int in range(plume_cnt):
				var cyc: float = (0.35 + float(pi) * 0.28) if view.reduce_motion else fmod(t_clk * 0.42 + float(pi) * (1.0 / float(plume_cnt)) + ph_s, 1.0)
				var sx_off: float = (-11.0 + float(pi) * 10.0) + sin(cyc * PI * 2.0 + ph_s) * 5.0
				var sy_off: float = -6.0 - cyc * (32.0 + 14.0 * severity)
				var sm_r: float = (4.8 + cyc * 9.5) * (0.75 + 0.35 * severity)
				var sm_a: float = sin(cyc * PI) * (0.42 * severity)
				canvas.draw_circle(fire_base + Vector2(sx_off, sy_off), sm_r, Color(0.14, 0.12, 0.11, sm_a))
				if not view.reduce_motion and cyc < 0.65:
					var emb_p: Vector2 = fire_base + Vector2(sx_off * 0.8 + cos(cyc * 9.0 + float(pi)) * 4.0, -4.0 - cyc * 28.0)
					canvas.draw_circle(emb_p, 2.2 * (1.0 - cyc), Color(1.0, 0.72, 0.22, (1.0 - cyc) * 0.90))



static func has_visible_unit_north_of(state: GameState, viewer_nation_id: String, cell: Vector2i) -> bool:
	if state == null:
		return false
	var ny: int = cell.y - 1
	if ny < 0:
		if not state.wrap_y:
			return false
		ny = wrapi(ny, 0, state.map_height)
	var xs: Array[int] = [cell.x, cell.x + (1 if (cell.y & 1) == 1 else -1)]
	for raw_x: int in xs:
		var nx: int = wrapi(raw_x, 0, state.map_width) if state.wrap_x else raw_x
		if nx < 0 or nx >= state.map_width:
			continue
		var ncell: Vector2i = Vector2i(nx, ny)
		var units_here: Array[Dictionary] = state.get_units_at(ncell)
		if units_here.is_empty():
			continue
		if viewer_nation_id.is_empty():
			return true
		var ntile: Dictionary = state.get_tile(ncell)
		if (ntile.get("visible_by", []) as Array).has(viewer_nation_id):
			return true
	return false


static func draw_city_banners(view: HexMapView, canvas: Node2D) -> void:
	var is_atlas: bool = (view.semantic_tier == "atlas")
	if is_atlas:
		return
	var is_city_zoom: bool = (view.semantic_tier == "city")
	var st: GameState = view._state
	var rs: Ruleset = view._ruleset
	var vid: String = view._viewer_nation_id
	for city_var: Variant in st.cities.values():
		var city: Dictionary = city_var as Dictionary
		var ccell: Vector2i = Vector2i(int(city["x"]), int(city["y"]))
		var ctile: Dictionary = st.get_tile(ccell)
		if not vid.is_empty() and not (ctile["explored_by"] as Array).has(vid):
			continue
		var center: Vector2 = view._cell_center(ccell)
		if not _is_pos_visible_in_view(view, center, 200.0):
			continue
		var cnid: String = str(city["nation_id"])
		var masked: bool = view._is_nation_masked_from_viewer(cnid)
		var ncol: Color = Color(0.42, 0.48, 0.56) if masked else (view._cached_nation_colors.get(cnid, Color.YELLOW) as Color)
		var nacc: Color = view._cached_nation_accents.get(cnid, Color(0.12, 0.16, 0.25)) as Color
		var nemb: String = str(view._cached_nation_emblems.get(cnid, cnid.substr(0, 2).to_upper()))
		var ccache: Dictionary = view._cached_cities.get(str(city["id"]), {}) as Dictionary
		var is_cap: bool = bool(city.get("is_capital", false))
		var encircled: bool = bool(ccache.get("encircled", false))
		var besieged: bool = bool(ccache.get("besieged", false)) or encircled
		var has_hero_gar: bool = bool(ccache.get("has_hero_garrison", false))
		var cdef_val: int = int(ccache.get("defense", 10))

		var puppet_tag: String = " (P)" if bool(city.get("is_puppet", false)) else ""
		var status_icon_ids: Array[String] = []
		if encircled:
			status_icon_ids.append("ic_fire")
		elif besieged:
			status_icon_ids.append("attack")
		if not masked and st.is_mechanic_enabled("stability", rs, true):
			var sband: String = str(ccache.get("stability_band", "stable"))
			if sband == "golden":
				status_icon_ids.append("ic_growth")
			elif sband == "unrest":
				status_icon_ids.append("ic_warning")
		var cname_disp: String = "Unmet City" if masked else str(city["name"])
		var label_text: String = "%s%s [%d]" % [cname_disp, puppet_tag, int(city["population"])]
		var def_txt: String = str(cdef_val)
		var lbl_w: float = view._font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var def_w: float = view._font.get_string_size(def_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var crest_pad: float = 24.0
		var cap_pad: float = 14.0 if is_cap else 0.0
		var def_pad: float = def_w + 20.0
		var st_pad: float = float(status_icon_ids.size()) * 15.0
		var banner_w: float = maxf(128.0, lbl_w + crest_pad + cap_pad + def_pad + st_pad + 16.0)
		var banner_y_off: float = (-92.0 if has_hero_gar else -80.0) if is_city_zoom else (-84.0 if has_hero_gar else -68.0)
		var banner_rect: Rect2 = Rect2(center + Vector2(-banner_w * 0.5, banner_y_off), Vector2(banner_w, 23.0))
		canvas.draw_rect(banner_rect, Color(0.28, 0.06, 0.06, 0.94) if besieged else Color(0.11, 0.08, 0.05, 0.90))
		canvas.draw_line(banner_rect.position + Vector2(0.0, banner_rect.size.y), banner_rect.position + Vector2(banner_w, banner_rect.size.y), ncol, 2.0, false)
		draw_faction_crest(view, canvas, banner_rect.position + Vector2(12.0, 11.5), 7.6, ncol, nacc, nemb, cnid, masked)
		var cur_x: float = banner_rect.position.x + 24.0
		if is_cap:
			draw_map_icon(view, canvas, "star", Vector2(cur_x + 5.5, banner_rect.position.y + 11.5), 12.0, "★", Color(1.0, 0.86, 0.30))
			cur_x += 14.0
		canvas.draw_string(view._font, Vector2(cur_x, banner_rect.position.y + 16.5), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.98, 0.95, 0.86))
		var rx_end: float = banner_rect.position.x + banner_w - 6.0
		for si_i: int in range(status_icon_ids.size() - 1, -1, -1):
			rx_end -= 14.0
			draw_map_icon(view, canvas, status_icon_ids[si_i], Vector2(rx_end + 6.0, banner_rect.position.y + 11.5), 13.0, "!", Color(1.0, 0.86, 0.36))
		rx_end -= def_w + 16.0
		draw_map_icon(view, canvas, "defense", Vector2(rx_end + 6.0, banner_rect.position.y + 11.5), 13.0, "D", Color(0.78, 0.88, 0.96))
		canvas.draw_string(view._font, Vector2(rx_end + 14.0, banner_rect.position.y + 16.0), def_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.92, 0.94, 0.96))

		var prat: float = float(ccache.get("prod_ratio", -1.0))
		if prat >= 0.0 and not masked:
			canvas.draw_rect(Rect2(banner_rect.position + Vector2(0, 23), Vector2(banner_w, 3)), Color(0.12, 0.10, 0.08, 0.9))
			canvas.draw_rect(Rect2(banner_rect.position + Vector2(0, 23), Vector2(banner_w * prat, 3)), Color(0.95, 0.72, 0.24, 0.95))

		var chp_ratio: float = clampf(float(city["hp"]) / float(maxi(1, int(city["max_hp"]))), 0.0, 1.0)
		if chp_ratio < 0.999:
			var hp_rect: Rect2 = Rect2(banner_rect.position + Vector2(0, 24), Vector2(banner_w, 4))
			canvas.draw_rect(hp_rect, Color(0.08, 0.08, 0.10, 0.95))
			canvas.draw_rect(Rect2(hp_rect.position, Vector2(banner_w * chp_ratio, 4)), Color(0.25, 0.9, 0.45) if chp_ratio > 0.5 else Color(0.95, 0.3, 0.25))

		# Selected city golden frame + smart north-unit-aware CITY SELECTED pill (rendered cleanly on z=12 above hex outlines, below units!)
		if view.selected_unit_id.is_empty() and view.selected_cell == ccell:
			canvas.draw_rect(banner_rect.grow(3.5), Color(0.04, 0.05, 0.08, 0.94), false, 3.0)
			canvas.draw_rect(banner_rect.grow(1.5), Color(1.0, 0.90, 0.26, 1.0), false, 2.8)
			var pill_w_s: float = maxf(120.0, ceilf(view._font.get_string_size("CITY SELECTED", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x) + 32.0)
			var dock_below: bool = has_visible_unit_north_of(st, vid, ccell)
			var pill_y_s: float = (banner_rect.end.y + (8.0 if (prat >= 0.0 and not masked) or chp_ratio < 0.999 else 5.0)) if dock_below else (banner_rect.position.y - 20.0)
			var pill_r_s: Rect2 = Rect2(Vector2(center.x - pill_w_s * 0.5, pill_y_s), Vector2(pill_w_s, 17.0))
			canvas.draw_rect(pill_r_s, Color(0.16, 0.12, 0.03, 0.96))
			canvas.draw_rect(pill_r_s, Color(1.0, 0.88, 0.28, 1.0), false, 1.8)
			draw_map_icon(view, canvas, "star", pill_r_s.position + Vector2(11.0, 8.5), 11.0, "*", Color(1.0, 0.90, 0.38))
			canvas.draw_string(view._font, pill_r_s.position + Vector2(21.0, 12.5), "CITY SELECTED", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.96, 0.72))

	# Independent City-States (strictly hidden under fog of war!)
	if st.is_mechanic_enabled("city_states", rs, true) and not st.city_states.is_empty():
		var cs_type_icons: Dictionary = {"mercantile": "gold", "scientific": "science", "militaristic": "attack", "maritime": "ic_anchor"}
		for cs_v: Variant in st.city_states.values():
			var cs: Dictionary = cs_v as Dictionary
			if bool(cs.get("annexed", false)):
				continue
			var cs_cell: Vector2i = Vector2i(int(cs.get("x", 0)), int(cs.get("y", 0)))
			var cs_tile: Dictionary = st.get_tile(cs_cell)
			if not vid.is_empty() and not (cs_tile.get("explored_by", []) as Array).has(vid):
				continue
			var center_cs: Vector2 = view._cell_center(cs_cell)
			if not _is_pos_visible_in_view(view, center_cs, 180.0):
				continue
			var cs_col: Color = Color.from_string(str(cs.get("color", "#eab308")), Color(0.92, 0.74, 0.20))
			var cs_type_s: String = str(cs.get("cs_type", "mercantile"))
			var cs_ic_id: String = str(cs_type_icons.get(cs_type_s, "ic_fortress"))
			var suz_id: String = str(cs.get("suzerain_id", ""))
			var suz_emb: String = ""
			if not suz_id.is_empty():
				var suz_masked: bool = view._is_nation_masked_from_viewer(suz_id)
				suz_emb = "?" if suz_masked else str((st.nations.get(suz_id, {}) as Dictionary).get("emblem", "★"))
			var def_id: String = str(cs.get("def_id", ""))
			var cs_pop: int = maxi(1, int(cs.get("population", 1)))
			if not view._structure_sprites.has_city_state_sprites(def_id):
				canvas.draw_circle(center_cs, 18.0, Color(0.11, 0.08, 0.05, 0.92))
				canvas.draw_arc(center_cs, 18.0, 0.0, TAU, 24, cs_col, 2.5, true)
				draw_map_icon(view, canvas, cs_ic_id, center_cs, 20.0, str(cs.get("emblem", "CS")), Color(0.99, 0.97, 0.90))
			var cs_lbl: String = "%s [%d]" % [str(cs.get("name", "City-State")), cs_pop]
			var cs_lbl_w: float = view._font.get_string_size(cs_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			var suz_w: float = view._font.get_string_size(suz_emb, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x if not suz_id.is_empty() else 0.0
			var suz_extra: float = (20.0 + suz_w) if not suz_id.is_empty() else 0.0
			var bw: float = maxf(118.0, cs_lbl_w + 30.0 + suz_extra)
			var brect: Rect2 = Rect2(center_cs + Vector2(-bw * 0.5, -52.0), Vector2(bw, 21.0))
			canvas.draw_rect(brect, Color(0.12, 0.09, 0.06, 0.90))
			canvas.draw_line(brect.position + Vector2(0.0, brect.size.y), brect.position + Vector2(bw, brect.size.y), cs_col, 2.0, false)
			draw_map_icon(view, canvas, cs_ic_id, brect.position + Vector2(11.0, 10.5), 14.0, "CS", cs_col)
			canvas.draw_string(view._font, brect.position + Vector2(21.0, 15.0), cs_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.98, 0.94, 0.82))
			if not suz_id.is_empty():
				var sx_c: float = brect.position.x + bw - suz_extra
				draw_map_icon(view, canvas, "ic_crown", Vector2(sx_c + 7.0, brect.position.y + 10.5), 13.0, "K", Color(1.0, 0.86, 0.30))
				canvas.draw_string(view._font, Vector2(sx_c + 15.0, brect.position.y + 15.0), suz_emb, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.90, 0.44))


static func _build_ellipse_ring(center: Vector2, rx: float, ry: float, segs: int = 24) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segs + 1)
	for i: int in range(segs + 1):
		var a: float = float(i) * (TAU / float(segs))
		pts[i] = center + Vector2(cos(a) * rx, sin(a) * ry)
	return pts


static func draw_hero_ground_auras(view: HexMapView, canvas: Node2D) -> void:
	## Draws Great Hero radiant golden ground ellipses strictly BENEATH unit sprites (z=12 < z=20)
	## so the hero's horse, rider, face, and banner remain 100% unobstructed!
	if view._state == null or view._active_unit_visuals.is_empty():
		return
	for vis: Dictionary in view._active_unit_visuals:
		if bool(vis.get("is_ephemeral", false)) or not bool(vis.get("is_hero", false)):
			continue
		var sp: Sprite2D = vis["sprite"] as Sprite2D
		if sp == null or not sp.visible:
			continue
		if not _is_pos_visible_in_view(view, sp.position, 140.0):
			continue
		var ground_c: Vector2 = sp.position + Vector2(0.0, 1.5)
		var pulse_h: float = 0.78 if view.reduce_motion else (0.72 + 0.28 * sin(view._anim_clock * 2.6 + float(vis.get("phase", 0.0))))
		var inner_poly: PackedVector2Array = _build_ellipse_ring(ground_c, 27.0, 11.0, 22)
		canvas.draw_colored_polygon(inner_poly, Color(1.0, 0.84, 0.26, 0.14 * pulse_h))
		canvas.draw_polyline(inner_poly, Color(1.0, 0.85, 0.24, 0.62 * pulse_h), 2.1, true)
		var outer_poly: PackedVector2Array = _build_ellipse_ring(ground_c, 32.0, 13.5, 22)
		canvas.draw_polyline(outer_poly, Color(1.0, 0.94, 0.56, 0.28 * pulse_h), 1.3, true)
		if not view.reduce_motion:
			for sk: int in range(2):
				var ang_s: float = view._anim_clock * 1.6 + float(sk) * PI
				var orb_p: Vector2 = ground_c + Vector2(cos(ang_s) * 30.0, sin(ang_s) * 12.5)
				canvas.draw_circle(orb_p, 2.1, Color(1.0, 0.96, 0.68, 0.85))


static func compute_unit_badge_layout(anchor: Vector2, is_hero_v: bool, is_civ: bool, sc: float) -> Dictionary:
	## Deterministic perimeter-docked anchor geometry keeping 100% of unit & Great Hero silhouettes unobstructed!
	var bar_w: float = 28.0 if is_hero_v else (22.0 if sc < 0.26 else 26.0)
	var footer_y: float = 10.5 if is_hero_v else 7.0
	var side_x: float = 31.0 if is_hero_v else (20.0 if sc < 0.26 else 23.0)
	var bar_p: Vector2 = anchor + Vector2(-bar_w * 0.5 + (0.0 if is_hero_v else 2.5), footer_y)
	var crest_r: float = 7.2 if is_hero_v else (6.2 if sc < 0.26 else 7.0)
	var crest_pos: Vector2 = (anchor + Vector2(-15.0, 7.5)) if is_civ else (bar_p + Vector2(-crest_r - 2.0, 1.8))
	return {
		"bar_w": bar_w,
		"bar_pos": bar_p,
		"crest_r": crest_r,
		"crest_pos": crest_pos,
		"hero_star_pos": bar_p + Vector2(bar_w + 8.5, 1.8),
		"stack_pos": anchor + Vector2(side_x, -2.0),
		"stance_pos": anchor + Vector2(-side_x, -11.0),
		"vet_pos": anchor + Vector2(-side_x, -25.0),
		"promo_pos": anchor + Vector2(-side_x, -37.0),
		"status_pos": anchor + Vector2(side_x, -16.0) if not is_civ else (anchor + Vector2(21.0, -16.0)),
		"charges_pos": anchor + Vector2(15.0, 7.5),
	}


static func draw_unit_vfx(view: HexMapView, canvas: Node2D) -> void:
	if view._state == null or view._ruleset == null or view.terrain_layer == null or view.terrain_layer.tile_set == null:
		return

	# 1. Clean perimeter-docked unit/hero badges (strictly below hooves/feet and outside flanks so sprites stay 100% clear!)
	for vis: Dictionary in view._active_unit_visuals:
		if bool(vis.get("is_ephemeral", false)):
			continue
		var sp: Sprite2D = vis["sprite"] as Sprite2D
		if sp == null or not sp.visible:
			continue
		var anchor: Vector2 = sp.position
		if not _is_pos_visible_in_view(view, anchor, 140.0):
			continue
		var is_civ: bool = bool(vis["is_civilian"])
		var is_hero_v: bool = bool(vis.get("is_hero", false))
		var nid: String = str(vis["nation_id"])
		var masked_u: bool = view._is_nation_masked_from_viewer(nid)
		var ncol: Color = view._cached_nation_colors.get(nid, Color.YELLOW) as Color
		var nacc: Color = view._cached_nation_accents.get(nid, Color(0.12, 0.16, 0.25)) as Color
		var nemb: String = str(view._cached_nation_emblems.get(nid, nid.substr(0, 2).to_upper()))
		var sc: float = float(vis["base_scale"])
		var lay: Dictionary = compute_unit_badge_layout(anchor, is_hero_v, is_civ, sc)

		if not is_civ:
			var bar_w: float = float(lay["bar_w"])
			var bar_p: Vector2 = lay["bar_pos"] as Vector2
			var hp_r: float = float(vis["hp_ratio"])
			canvas.draw_rect(Rect2(bar_p - Vector2(1.0, 1.0), Vector2(bar_w + 2.0, 5.5)), Color(0.05, 0.07, 0.11, 0.94))
			var hp_c: Color = Color(0.24, 0.90, 0.42) if hp_r > 0.6 else (Color(0.96, 0.74, 0.16) if hp_r > 0.3 else Color(0.95, 0.26, 0.24))
			canvas.draw_rect(Rect2(bar_p, Vector2(bar_w * hp_r, 3.5)), hp_c)

			var crest_r: float = float(lay["crest_r"])
			draw_faction_crest(view, canvas, lay["crest_pos"] as Vector2, crest_r, ncol, nacc, nemb, nid, masked_u)

			# Compact golden Hero ★ medallion symmetrically docked at right end of footer bar (never over face/body!)
			if is_hero_v:
				var star_p: Vector2 = lay["hero_star_pos"] as Vector2
				canvas.draw_circle(star_p, 7.6, Color(0.07, 0.05, 0.02, 0.96))
				canvas.draw_circle(star_p, 6.2, Color(0.28, 0.18, 0.06, 0.98))
				canvas.draw_arc(star_p, 6.8, 0.0, TAU, 18, Color(1.0, 0.86, 0.28, 0.94), 1.3, true)
				draw_map_icon(view, canvas, "star", star_p, 10.5, "★", Color(1.0, 0.88, 0.28))

			var stack_sz: int = int(vis["stack_size"])
			if stack_sz > 1:
				var sb: Vector2 = lay["stack_pos"] as Vector2
				canvas.draw_circle(sb, 7.6, Color(0.06, 0.09, 0.14, 0.96))
				canvas.draw_circle(sb, 6.2, Color(0.98, 0.82, 0.22))
				canvas.draw_string(view._font, sb + Vector2(-4.8, 3.2), "x%d" % stack_sz, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.05, 0.06, 0.09))

			var stance: String = str(vis["stance"])
			var has_stance_badge: bool = (stance == "fortify" or stance == "assault")
			if stance == "fortify":
				draw_map_icon(view, canvas, "defense", lay["stance_pos"] as Vector2, 13.0, "🛡", Color(0.68, 0.90, 1.0))
			elif stance == "assault":
				draw_map_icon(view, canvas, "attack", lay["stance_pos"] as Vector2, 13.0, "⚔", Color(1.0, 0.48, 0.35))

			var max_p: int = int(vis["max_promos"])
			if max_p > 0:
				var vb: Vector2 = (lay["vet_pos"] as Vector2) if has_stance_badge else (lay["stance_pos"] as Vector2)
				canvas.draw_circle(vb, 7.0, Color(0.06, 0.08, 0.13, 0.96))
				canvas.draw_circle(vb, 5.8, Color(0.98, 0.80, 0.18, 0.98))
				canvas.draw_string(view._font, vb + Vector2(-4.8, 2.8), "L%d" % (max_p + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.06, 0.07, 0.10))

			var status_p: Vector2 = lay["status_pos"] as Vector2
			if bool(vis["any_ready"]):
				canvas.draw_circle(status_p, 4.6, Color(0.06, 0.10, 0.08, 0.92))
				canvas.draw_circle(status_p, 3.4, Color(0.25, 1.0, 0.55))
			elif bool(vis["any_auto"]):
				draw_map_icon(view, canvas, "btn_explore", status_p, 13.5, "🧭", Color(0.32, 0.92, 1.0))
			elif bool(vis["any_sleeping"]):
				draw_map_icon(view, canvas, "btn_sleep", status_p, 13.5, "Z", Color(0.74, 0.84, 1.0))
			if bool(vis["any_promo"]):
				var pp: Vector2 = lay["promo_pos"] as Vector2
				canvas.draw_circle(pp, 5.8, Color(0.06, 0.05, 0.02, 0.94))
				canvas.draw_circle(pp, 4.3, Color(1.0, 0.85, 0.15))
		else:
			var is_esc: bool = bool(vis.get("is_escorted_civ", false))
			if not is_esc:
				draw_faction_crest(view, canvas, lay["crest_pos"] as Vector2, 6.8, ncol, nacc, nemb, nid, masked_u)
			var ch: int = int(vis["charges"])
			if ch > 0:
				var cb: Vector2 = (anchor + Vector2(10.0, 7.5)) if is_esc else (lay["charges_pos"] as Vector2)
				canvas.draw_circle(cb, 6.4, Color(0.07, 0.10, 0.14, 0.95))
				canvas.draw_string(view._font, cb + Vector2(-3.2, 3.2), str(ch), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.98, 0.92, 0.45))
			var c_stat_p: Vector2 = lay["status_pos"] as Vector2
			if not is_esc and bool(vis["any_ready"]):
				canvas.draw_circle(c_stat_p, 4.4, Color(0.06, 0.10, 0.08, 0.92))
				canvas.draw_circle(c_stat_p, 3.3, Color(0.25, 1.0, 0.55))
			elif bool(vis.get("auto_improve", false)):
				draw_map_icon(view, canvas, "ic_auto_work", c_stat_p, 14.0, "⚙", Color(0.35, 0.95, 0.80))
			elif bool(vis.get("has_move_target", false)):
				draw_map_icon(view, canvas, "ic_rally", c_stat_p, 13.5, "🚩", Color(0.32, 0.92, 1.0))
			elif not is_esc and bool(vis["any_sleeping"]):
				draw_map_icon(view, canvas, "btn_sleep", c_stat_p, 13.5, "Z", Color(0.74, 0.84, 1.0))

	# 2. Active Combat Projectiles
	for p: Dictionary in view._projectiles:
		var t: float = clampf(float(p["age"]) / maxf(0.01, float(p["dur"])), 0.0, 1.0)
		var from_p: Vector2 = p["from"] as Vector2
		var to_p: Vector2 = p["to"] as Vector2
		var style: String = str(p["style"])
		var col: Color = p["color"] as Color
		var is_beam: bool = (style == "railgun" or style == "plasma" or style == "laser")
		var arc_h: float = 0.0 if is_beam else (34.0 if (style == "boulder" or style == "fireball") else (18.0 if (style == "arrow" or style == "bolt") else 6.0))
		var cur: Vector2 = from_p.lerp(to_p, t) + Vector2(0.0, -sin(t * PI) * arc_h)
		var prev_t: float = maxf(0.0, t - (0.28 if is_beam else 0.12))
		var prev: Vector2 = from_p.lerp(to_p, prev_t) + Vector2(0.0, -sin(prev_t * PI) * arc_h)

		if style == "railgun":
			canvas.draw_line(prev, cur, Color(col.r, col.g, col.b, 0.52), 7.5, false)
			canvas.draw_line(prev, cur, Color(0.88, 0.98, 1.0, 0.98), 2.8, false)
			canvas.draw_circle(cur, 4.8, col)
		elif style == "plasma":
			canvas.draw_line(prev, cur, Color(1.0, 0.45, 0.12, 0.65), 8.0, false)
			canvas.draw_circle(cur, 7.2, Color(1.0, 0.56, 0.14, 0.92))
			canvas.draw_circle(cur, 4.0, Color(1.0, 0.96, 0.72, 0.98))
		elif style == "laser":
			canvas.draw_line(prev, cur, Color(col.r, col.g, col.b, 0.65), 5.0, false)
			canvas.draw_line(prev, cur, Color(1.0, 0.92, 0.82, 0.98), 2.0, false)
			canvas.draw_circle(cur, 3.2, Color(1.0, 0.95, 0.85))
		elif style == "boulder":
			canvas.draw_line(prev, cur, Color(0.95, 0.90, 0.78, 0.45), 3.0, false)
			canvas.draw_circle(cur, 6.5, Color(0.18, 0.15, 0.12, 0.95))
			canvas.draw_circle(cur, 5.0, col)
		elif style == "fireball" or style == "greek_fire":
			canvas.draw_line(prev, cur, Color(1.0, 0.42, 0.10, 0.75), 6.0, false)
			canvas.draw_circle(cur, 7.5, Color(1.0, 0.38, 0.08, 0.90))
			canvas.draw_circle(cur, 4.2, Color(1.0, 0.92, 0.48, 0.98))
		elif style == "cannonball":
			canvas.draw_line(prev, cur, Color(0.95, 0.92, 0.85, 0.50), 4.0, false)
			canvas.draw_circle(cur, 5.5, Color(0.14, 0.15, 0.18, 0.98))
			canvas.draw_circle(cur + Vector2(-1.5, -1.5), 1.8, Color(0.75, 0.78, 0.84, 0.90))
		else:
			canvas.draw_line(prev, cur, Color(0.18, 0.12, 0.08, 0.90), 3.2, false)
			canvas.draw_line(prev, cur, col, 1.8, false)
			canvas.draw_circle(cur, 2.8, Color(1.0, 0.98, 0.88))

	# 3. Impact / Steel Clash / Shield-Break & Wall-Breach Spark Bursts
	for b: Dictionary in view._impact_bursts:
		var age: float = float(b["age"])
		if age < 0.0:
			continue
		var t: float = clampf(age / maxf(0.01, float(b["dur"])), 0.0, 1.0)
		var pos: Vector2 = b["pos"] as Vector2
		var col: Color = b["color"] as Color
		var is_breach: bool = bool(b.get("is_siege", false))
		var fade: float = 1.0 - t
		var r: float = (8.0 if is_breach else 6.0) + (28.0 if is_breach else 20.0) * t
		# Crisp initial flash core on impact
		if t < 0.42:
			var flash_a: float = (1.0 - t / 0.42) * 0.88
			canvas.draw_circle(pos, (14.0 if is_breach else 10.0) * (1.0 - t * 0.5), Color(1.0, 0.97, 0.84, flash_a))
		canvas.draw_arc(pos, r, 0.0, TAU, 20, Color(col.r, col.g, col.b, fade), (3.4 if is_breach else 2.8) * (1.0 - t * 0.55), false)
		canvas.draw_arc(pos, r * 0.62, 0.0, TAU, 16, Color(1.0, 0.95, 0.78, fade * 0.75), 1.8, false)
		var ray_n: int = 10 if is_breach else 8
		for k: int in range(ray_n):
			var ang: float = float(k) * (TAU / float(ray_n)) + 0.35
			var p0: Vector2 = pos + Vector2(cos(ang), sin(ang)) * (r * 0.42)
			var p1: Vector2 = pos + Vector2(cos(ang), sin(ang)) * (r * (1.28 if (k % 2) == 0 else 0.98))
			canvas.draw_line(p0, p1, Color(col.r, col.g, col.b, fade), 2.4 if (k % 2) == 0 else 1.7, false)
			canvas.draw_circle(p1, 2.2 * fade, Color(1.0, 0.92, 0.64, fade))

	# 4. Celebratory Golden Sparkle Bursts
	for cb: Dictionary in view._celebration_bursts:
		var t: float = clampf(float(cb["age"]) / maxf(0.01, float(cb["dur"])), 0.0, 1.0)
		var pos: Vector2 = cb["pos"] as Vector2
		var col: Color = cb["color"] as Color
		var is_big: bool = bool(cb.get("big", false))
		var fade: float = 1.0 - t
		var ring_r: float = (12.0 if is_big else 8.0) + (44.0 if is_big else 26.0) * t
		canvas.draw_arc(pos, ring_r, 0.0, TAU, 24, Color(col.r, col.g, col.b, fade * 0.85), 3.0 if is_big else 2.2, false)
		var sparks: int = 12 if is_big else 8
		for k: int in range(sparks):
			var ang: float = float(k) * (TAU / float(sparks)) + t * 0.8
			var dist_s: float = ring_r * (0.75 + 0.25 * sin(float(k) * 1.7))
			var sp_p: Vector2 = pos + Vector2(cos(ang) * dist_s, sin(ang) * dist_s - t * 18.0)
			var s_rad: float = (3.4 if is_big else 2.4) * (1.0 - t * 0.5)
			canvas.draw_circle(sp_p, s_rad, Color(1.0, 0.96, 0.72, fade))
			canvas.draw_circle(sp_p, s_rad * 0.55, Color(col.r, col.g, col.b, fade))

	# 5. Bespoke Great Hero Special Power VFX
	for hb: Dictionary in view._hero_vfx_bursts:
		var t: float = clampf(float(hb["age"]) / maxf(0.01, float(hb["dur"])), 0.0, 1.0)
		var pos: Vector2 = hb["pos"] as Vector2
		var col: Color = hb["color"] as Color
		var kind: String = str(hb.get("kind", "gold_shockwave"))
		var fade: float = 1.0 - t
		var r_outer: float = 18.0 + 98.0 * t
		var r_inner: float = 10.0 + 62.0 * t
		canvas.draw_arc(pos, r_outer, 0.0, TAU, 36, Color(col.r, col.g, col.b, fade * 0.92), 4.2 * (1.0 - t * 0.45), true)
		canvas.draw_arc(pos, r_inner, 0.0, TAU, 32, Color(1.0, 0.97, 0.82, fade * 0.85), 2.4, true)
		if kind == "gold_pillar":
			var beam_w: float = 34.0 * (1.0 - t * 0.6)
			canvas.draw_rect(Rect2(pos + Vector2(-beam_w * 0.5, -135.0), Vector2(beam_w, 145.0)), Color(col.r, col.g, col.b, fade * 0.36))
			canvas.draw_rect(Rect2(pos + Vector2(-beam_w * 0.22, -135.0), Vector2(beam_w * 0.44, 145.0)), Color(1.0, 0.98, 0.84, fade * 0.65))
		elif kind == "arcane_starlight":
			for ray_i: int in range(8):
				var ang_r: float = float(ray_i) * (TAU / 8.0) + t * 1.4
				canvas.draw_line(pos, pos + Vector2(cos(ang_r), sin(ang_r)) * (r_outer * 0.92), Color(0.84, 0.76, 1.0, fade * 0.78), 2.4, true)
		elif kind == "ember_blast":
			for ek: int in range(14):
				var ang_e: float = float(ek) * (TAU / 14.0) + t * 0.6
				var ep: Vector2 = pos + Vector2(cos(ang_e) * r_outer * 0.78, sin(ang_e) * r_outer * 0.78 - t * 24.0)
				canvas.draw_circle(ep, 4.2 * fade, Color(1.0, 0.52, 0.14, fade))
				canvas.draw_circle(ep, 2.0 * fade, Color(1.0, 0.96, 0.62, fade))
		elif kind == "tidal_ring":
			canvas.draw_arc(pos, r_outer * 0.72, 0.0, TAU, 32, Color(0.55, 0.95, 1.0, fade * 0.75), 3.0, true)
			for wk: int in range(10):
				var ang_w: float = float(wk) * (TAU / 10.0) - t * 1.8
				var wp: Vector2 = pos + Vector2(cos(ang_w), sin(ang_w)) * r_inner
				canvas.draw_circle(wp, 3.6 * fade, Color(0.75, 0.98, 1.0, fade))
		else:
			for sk2: int in range(14):
				var ang_c: float = float(sk2) * (TAU / 14.0) + t * 1.1
				var cp: Vector2 = pos + Vector2(cos(ang_c) * r_inner, sin(ang_c) * r_inner - t * 26.0)
				canvas.draw_circle(cp, 3.6 * fade, Color(1.0, 0.92, 0.42, fade))


static func compute_lens_data(view: HexMapView, lens_id: String = "") -> Dictionary:
	## Pure, fog-honest lens data generator (Resources, Threat Range, Trade Network, Stability).
	## Unmet civs and fog-hidden enemy units/cities are NEVER leaked!
	var mode: String = view.active_lens if lens_id.is_empty() else lens_id
	var out: Dictionary = {
		"mode": mode,
		"dim_cells": [] as Array[Vector2i],
		"gold_cells": [] as Array[Vector2i],
		"emerald_cells": [] as Array[Vector2i],
		"crimson_cells": [] as Array[Vector2i],
		"cyan_cells": [] as Array[Vector2i],
		"trade_lines": [] as Array[Dictionary],
	}
	var st: GameState = view._state
	var rs: Ruleset = view._ruleset
	if st == null or rs == null or mode == "normal":
		return out
	var vid: String = view._viewer_nation_id

	if mode == "resources":
		for t: Dictionary in st.tiles:
			var explored: bool = vid.is_empty() or (t.get("explored_by", []) as Array).has(vid)
			if not explored:
				continue
			var cell: Vector2i = Vector2i(int(t["x"]), int(t["y"]))
			var res_id: String = str(t.get("resource", ""))
			var nw_id_l: String = str(t.get("natural_wonder", ""))
			if not nw_id_l.is_empty():
				(out["gold_cells"] as Array[Vector2i]).append(cell)
			elif res_id.is_empty():
				(out["dim_cells"] as Array[Vector2i]).append(cell)
			elif not str(t.get("improvement", "")).is_empty():
				(out["emerald_cells"] as Array[Vector2i]).append(cell)
			else:
				(out["gold_cells"] as Array[Vector2i]).append(cell)
		return out

	if mode == "threat":
		var threat_set: Dictionary = {}
		for u_var: Variant in st.units.values():
			var u: Dictionary = u_var as Dictionary
			var unid: String = str(u.get("nation_id", ""))
			if unid == vid or (not vid.is_empty() and st.are_allied(vid, unid)):
				continue
			var ucell: Vector2i = Vector2i(int(u["x"]), int(u["y"]))
			var ut: Dictionary = st.get_tile(ucell)
			if not vid.is_empty() and not (ut.get("visible_by", []) as Array).has(vid):
				continue
			var udef: Dictionary = rs.get_unit(str(u.get("type_id", "")))
			var atk_r: int = maxi(1, int(udef.get("range", 1))) if int(udef.get("ranged_strength", 0)) > 0 else (1 if int(udef.get("strength", 0)) > 0 else 0)
			if atk_r <= 0:
				continue
			for tc: Vector2i in HexMath.get_spiral(ucell, atk_r, st.map_width, st.map_height, st.wrap_x, st.wrap_y):
				threat_set[tc] = true
		for c_var: Variant in st.cities.values():
			var c: Dictionary = c_var as Dictionary
			var cnid: String = str(c.get("nation_id", ""))
			if cnid == vid or (not vid.is_empty() and not st.are_at_war(vid, cnid)):
				continue
			var ccell: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
			var ct: Dictionary = st.get_tile(ccell)
			if not vid.is_empty() and not (ct.get("visible_by", []) as Array).has(vid):
				continue
			var cstats: Dictionary = CommandProcessor.get_city_combat_stats(st, rs, c)
			var cr: int = int(cstats.get("attack_range", 2)) if int(cstats.get("ranged_strength", 0)) > 0 else 1
			for tc2: Vector2i in HexMath.get_spiral(ccell, cr, st.map_width, st.map_height, st.wrap_x, st.wrap_y):
				threat_set[tc2] = true
		for ck: Variant in threat_set.keys():
			(out["crimson_cells"] as Array[Vector2i]).append(ck as Vector2i)
		return out

	if mode == "trade":
		for c_var: Variant in st.cities.values():
			var c: Dictionary = c_var as Dictionary
			var cnid: String = str(c.get("nation_id", ""))
			var ccell: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
			if cnid == vid:
				(out["gold_cells"] as Array[Vector2i]).append(ccell)
			elif not vid.is_empty() and st.has_met(vid, cnid) and not st.are_at_war(vid, cnid):
				var ct: Dictionary = st.get_tile(ccell)
				if (ct.get("explored_by", []) as Array).has(vid):
					(out["cyan_cells"] as Array[Vector2i]).append(ccell)
		for tr: Dictionary in st.trade_routes:
			if not vid.is_empty() and str(tr.get("owner_nation_id", "")) != vid:
				continue
			var fc: Dictionary = st.cities.get(str(tr.get("from_city_id", "")), {}) as Dictionary
			var tc: Dictionary = st.cities.get(str(tr.get("to_city_id", "")), {}) as Dictionary
			if not fc.is_empty() and not tc.is_empty():
				(out["trade_lines"] as Array[Dictionary]).append({
					"from": Vector2i(int(fc["x"]), int(fc["y"])),
					"to": Vector2i(int(tc["x"]), int(tc["y"])),
					"intl": str(tc.get("nation_id", "")) != vid,
				})
		return out

	if mode == "stability":
		for c: Dictionary in st.get_nation_cities(vid):
			var ccell: Vector2i = Vector2i(int(c["x"]), int(c["y"]))
			var sinfo: Dictionary = CommandProcessor.compute_city_stability(st, rs, c)
			var sband: String = str(sinfo.get("band", "stable"))
			if sband == "golden":
				(out["gold_cells"] as Array[Vector2i]).append(ccell)
			elif sband == "unrest":
				(out["crimson_cells"] as Array[Vector2i]).append(ccell)
			else:
				(out["emerald_cells"] as Array[Vector2i]).append(ccell)
		return out

	return out


static func draw_lens_overlay(view: HexMapView, canvas: Node2D) -> void:
	view._lens_dirty = false
	if view.active_lens == "normal" or view._state == null or view._ruleset == null or view._hex_verts.is_empty():
		return
	var data: Dictionary = compute_lens_data(view, view.active_lens)
	var dim_col: Color = Color(0.02, 0.04, 0.09, 0.38)
	for cell: Vector2i in (data["dim_cells"] as Array[Vector2i]):
		canvas.draw_colored_polygon(view._translated_hex(view._cell_center(cell)), dim_col)
	for cell: Vector2i in (data["gold_cells"] as Array[Vector2i]):
		var ctr: Vector2 = view._cell_center(cell)
		canvas.draw_colored_polygon(view._translated_hex(ctr), Color(0.98, 0.78, 0.18, 0.28))
		canvas.draw_polyline(view._closed_hex_ring(ctr), Color(1.0, 0.86, 0.26, 0.94), 3.0, true)
	for cell: Vector2i in (data["emerald_cells"] as Array[Vector2i]):
		var ctr2: Vector2 = view._cell_center(cell)
		canvas.draw_colored_polygon(view._translated_hex(ctr2), Color(0.20, 0.86, 0.50, 0.25))
		canvas.draw_polyline(view._closed_hex_ring(ctr2), Color(0.32, 0.96, 0.58, 0.92), 2.8, true)
	for cell: Vector2i in (data["crimson_cells"] as Array[Vector2i]):
		var ctr3: Vector2 = view._cell_center(cell)
		canvas.draw_colored_polygon(view._translated_hex(ctr3), Color(0.94, 0.18, 0.24, 0.30))
		canvas.draw_polyline(view._closed_hex_ring(ctr3), Color(1.0, 0.34, 0.38, 0.88), 2.4, true)
	for cell: Vector2i in (data["cyan_cells"] as Array[Vector2i]):
		var ctr4: Vector2 = view._cell_center(cell)
		canvas.draw_colored_polygon(view._translated_hex(ctr4), Color(0.22, 0.78, 0.96, 0.25))
		canvas.draw_polyline(view._closed_hex_ring(ctr4), Color(0.42, 0.90, 1.0, 0.92), 2.8, true)
	for tl: Dictionary in (data["trade_lines"] as Array[Dictionary]):
		var p0: Vector2 = view._cell_center(tl["from"] as Vector2i)
		var p1: Vector2 = view._shortest_wrapped_pos(p0, view._cell_center(tl["to"] as Vector2i))
		var lcol: Color = Color(1.0, 0.84, 0.26, 0.92) if bool(tl.get("intl", false)) else Color(0.42, 0.90, 1.0, 0.86)
		canvas.draw_dashed_line(p0, p1, lcol, 3.6, 8.0)
