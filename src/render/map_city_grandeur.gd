class_name MapCityGrandeur
extends RefCounted
## 19-sub-hex City Grandeur precinct geometry, slot layout, tap hit-testing, and rendering.

const SUB_HEX_RADIUS: float = 10.4
const SUB_HEX_PITCH: float = 18.8


static func get_city_subhex_offsets() -> PackedVector2Array:
	## 19-hex concentric axial cluster (Ring 0 + Ring 1 + Ring 2) packed inside one world hex!
	var coords: Array[Vector2i] = [
		Vector2i(0, 0),
		Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1),
		Vector2i(2, 0), Vector2i(1, 1), Vector2i(0, 2), Vector2i(-1, 2), Vector2i(-2, 2), Vector2i(-2, 1),
		Vector2i(-2, 0), Vector2i(-1, -1), Vector2i(0, -2), Vector2i(1, -2), Vector2i(2, -2), Vector2i(2, -1),
	]
	var out: PackedVector2Array = PackedVector2Array()
	var row_h: float = SUB_HEX_PITCH * 0.8660254
	for qr: Vector2i in coords:
		var px: float = SUB_HEX_PITCH * (float(qr.x) + float(qr.y) * 0.5)
		var py: float = row_h * float(qr.y)
		out.append(Vector2(px, py))
	return out


static func local_subhex_vertices(radius: float) -> PackedVector2Array:
	var hw: float = radius * 0.8660254
	var qh: float = radius * 0.5
	return PackedVector2Array([
		Vector2(0.0, -radius),
		Vector2(hw, -qh),
		Vector2(hw, qh),
		Vector2(0.0, radius),
		Vector2(-hw, qh),
		Vector2(-hw, -qh),
	])


static func get_city_subhex_building_at(view: HexMapView, world_pos: Vector2) -> Dictionary:
	## In 'city' Grandeur Zoom, detects if a tap landed directly on a built or under-construction building sub-hex inside a friendly city!
	if view._state == null or view._ruleset == null or view.terrain_layer == null or view.semantic_tier != "city":
		return {}
	var cell: Vector2i = view.world_to_cell(world_pos)
	if cell.x < 0:
		return {}
	var city: Dictionary = view._state.get_city_at(cell)
	if city.is_empty() or str(city["nation_id"]) != view._viewer_nation_id:
		return {}
	var local_tap: Vector2 = view.to_local(world_pos)
	var center: Vector2 = view._cell_center(cell)
	var rel: Vector2 = view._shortest_wrapped_pos(center, local_tap) - center
	var cid: String = str(city["id"])
	var slots: Array[Dictionary] = []
	if view._cached_cities.has(cid):
		slots = (view._cached_cities[cid] as Dictionary).get("slots", []) as Array[Dictionary]
	else:
		slots = build_city_subhex_slots(view._state, view._ruleset, city)
	var best_idx: int = -1
	var best_dist: float = SUB_HEX_RADIUS * 0.96
	for i: int in range(mini(slots.size(), view._subhex_offsets.size())):
		var d: float = rel.distance_to(view._subhex_offsets[i])
		if d <= best_dist:
			best_dist = d
			best_idx = i
	if best_idx < 0:
		return {}
	var slot: Dictionary = slots[best_idx]
	var kind: String = str(slot.get("kind", ""))
	if kind == "building" or kind == "constructing":
		return {
			"city_id": cid,
			"building_id": str(slot.get("building_id", "")),
			"is_built": kind == "building",
		}
	return {}


static func draw_city_subhex_precinct(
	view: HexMapView,
	canvas: Node2D,
	center: Vector2,
	ccache: Dictionary,
	ncol: Color,
	accent: Color
) -> void:
	## Draws a 19-slot City Precinct using pre-cached vertices & slots for locked 60 FPS mobile rendering.
	HexMapView._draw_hex_fill(canvas, center, view._plaza_verts, Color(0.11, 0.14, 0.20, 0.94))

	if bool(ccache.get("has_walls", false)):
		HexMapView._draw_hex_outline(canvas, center, view._wall_verts, Color(0.76, 0.78, 0.84, 0.96), 3.2, false)
		HexMapView._draw_hex_outline(canvas, center, view._inner_wall_verts, Color(ncol.r, ncol.g, ncol.b, 0.72), 1.2, false)
		for v: Vector2 in view._wall_verts:
			canvas.draw_circle(center + v, 3.0, Color(0.84, 0.86, 0.90, 0.98))
			canvas.draw_circle(center + v, 1.8, ncol)
	else:
		HexMapView._draw_hex_outline(canvas, center, view._wall_verts, Color(ncol.r, ncol.g, ncol.b, 0.80), 1.8, false)

	var slots: Array[Dictionary] = ccache.get("slots", []) as Array[Dictionary]
	for i: int in range(mini(slots.size(), view._subhex_offsets.size())):
		var sc: Vector2 = center + view._subhex_offsets[i]
		var slot: Dictionary = slots[i]
		var kind: String = str(slot.get("kind", "empty"))

		if kind == "building":
			var bcol: Color = slot["color"] as Color
			var is_center: bool = (i == 0)
			var is_wonder: bool = bool(slot.get("is_wonder", false))
			var bid_slot: String = str(slot.get("building_id", ""))
			var btex: Texture2D = view._structure_sprites.get_building_texture(bid_slot)
			if is_wonder:
				HexMapView._draw_hex_fill(canvas, sc, view._wonder_halo_verts, Color(1.0, 0.84, 0.20, 0.34))
				HexMapView._draw_hex_fill(canvas, sc, view._subhex_verts, Color(0.32, 0.23, 0.06, 0.96))
				HexMapView._draw_hex_outline(canvas, sc, view._subhex_verts, Color(1.0, 0.90, 0.26, 1.0), 2.0, false)
			else:
				HexMapView._draw_hex_fill(canvas, sc, view._subhex_verts, bcol.darkened(0.55) if btex != null else bcol.darkened(0.45))
				HexMapView._draw_hex_outline(canvas, sc, view._subhex_verts, Color(1.0, 0.88, 0.28, 0.98) if is_center else bcol.lightened(0.25), 1.6 if is_center else 1.1, false)
			var code_s: String = str(slot.get("code", "BLD"))
			if btex != null:
				var bsz: float = 19.0 if (is_wonder or is_center) else 17.4
				canvas.draw_texture_rect(btex, Rect2(sc + Vector2(-bsz * 0.5, -bsz * 0.5 - 1.6), Vector2(bsz, bsz)), false)
				canvas.draw_string(view._font, sc + Vector2(-6.6, 8.2), code_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 5, Color(0.03, 0.04, 0.06, 0.92))
				canvas.draw_string(view._font, sc + Vector2(-7.0, 7.8), code_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 5, Color(1.0, 0.95, 0.68) if is_wonder else Color(0.96, 0.98, 1.0))
			else:
				var icon_s: String = str(slot.get("icon", "🌟" if is_wonder else "🏛"))
				canvas.draw_string(view._font, sc + Vector2(-5.2, 0.2), icon_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1.0, 0.99, 0.94))
				canvas.draw_string(view._font, sc + Vector2(-7.0, 6.8), code_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(1.0, 0.95, 0.65) if is_wonder else Color(0.94, 0.97, 1.0))

		elif kind == "core":
			HexMapView._draw_hex_fill(canvas, sc, view._subhex_verts, accent.lightened(0.08))
			HexMapView._draw_hex_outline(canvas, sc, view._subhex_verts, ncol, 1.5, false)
			canvas.draw_string(view._font, sc + Vector2(-5.2, 2.0), "🏛", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.98, 0.96, 0.88))

		elif kind == "constructing":
			var pct: int = int(slot.get("pct", 0))
			var is_w_build: bool = bool(slot.get("is_wonder", false))
			var cbid_slot: String = str(slot.get("building_id", ""))
			var ctex: Texture2D = view._structure_sprites.get_building_texture(cbid_slot)
			HexMapView._draw_hex_fill(canvas, sc, view._subhex_verts, Color(0.30, 0.21, 0.05, 0.96) if is_w_build else Color(0.24, 0.17, 0.06, 0.94))
			HexMapView._draw_hex_outline(canvas, sc, view._subhex_verts, Color(1.0, 0.86, 0.20, 1.0) if is_w_build else Color(0.98, 0.76, 0.18, 0.98), 1.8 if is_w_build else 1.4, false)
			if ctex != null:
				var csz: float = 17.6 if is_w_build else 16.4
				canvas.draw_texture_rect(ctex, Rect2(sc + Vector2(-csz * 0.5, -csz * 0.5 - 1.6), Vector2(csz, csz)), false, Color(1.0, 0.94, 0.72, 0.58))
				canvas.draw_string(view._font, sc + Vector2(-6.6, 8.2), "%d%%" % pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 5, Color(0.03, 0.04, 0.06, 0.95))
				canvas.draw_string(view._font, sc + Vector2(-7.0, 7.8), "%d%%" % pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 5, Color(1.0, 0.95, 0.74))
			else:
				canvas.draw_string(view._font, sc + Vector2(-4.8, 0.0), "🌟" if is_w_build else "🔨", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1.0, 0.92, 0.50))
				canvas.draw_string(view._font, sc + Vector2(-7.0, 6.8), "%d%%" % pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(1.0, 0.94, 0.72))

		elif kind == "housing":
			HexMapView._draw_hex_fill(canvas, sc, view._subhex_verts, Color(0.20, 0.22, 0.27, 0.92))
			canvas.draw_rect(Rect2(sc + Vector2(-3.6, -2.6), Vector2(3.2, 3.0)), Color(0.68, 0.46, 0.34, 0.92))
			canvas.draw_rect(Rect2(sc + Vector2(0.8, -1.6), Vector2(3.0, 3.2)), Color(0.58, 0.40, 0.32, 0.92))
			canvas.draw_rect(Rect2(sc + Vector2(-1.8, 1.4), Vector2(3.4, 2.6)), Color(0.76, 0.58, 0.40, 0.90))

		else:
			HexMapView._draw_hex_fill(canvas, sc, view._subhex_verts, Color(0.14, 0.17, 0.23, 0.44))


static func build_city_subhex_slots(state: GameState, ruleset: Ruleset, city: Dictionary) -> Array[Dictionary]:
	## Deterministically assigns the 19 precinct sub-hexes:
	## Slot 0 = Palace (if built) or Civic Core; Slots 1..N = World Wonders first then other built Buildings;
	## Next slot = Active Building/Wonder Construction Site; Remaining slots up to Pop = Housing Quarters.
	var slots: Array[Dictionary] = []
	slots.resize(19)
	for i: int in range(19):
		slots[i] = {"kind": "empty"}

	var built_ids: Array = city.get("buildings", []) as Array
	var wonder_buildings: Array[String] = []
	var other_buildings: Array[String] = []
	var has_palace: bool = false
	for bid_v: Variant in built_ids:
		var bid: String = str(bid_v)
		if bid == "palace" and not has_palace:
			has_palace = true
		elif bool(ruleset.get_building(bid).get("is_wonder", false)):
			wonder_buildings.append(bid)
		else:
			other_buildings.append(bid)

	if has_palace:
		var pstyle: Dictionary = building_visual_style(ruleset, "palace", ruleset.get_building("palace"))
		slots[0] = {
			"kind": "building",
			"building_id": "palace",
			"icon": str(pstyle["icon"]),
			"code": str(pstyle["code"]),
			"color": pstyle["color"],
			"is_wonder": false,
		}
	else:
		slots[0] = {"kind": "core"}

	var cursor: int = 1
	for bid: String in wonder_buildings:
		if cursor >= 19:
			break
		var bdef: Dictionary = ruleset.get_building(bid)
		var st_info: Dictionary = building_visual_style(ruleset, bid, bdef)
		slots[cursor] = {
			"kind": "building",
			"building_id": bid,
			"icon": str(st_info["icon"]),
			"code": str(st_info["code"]),
			"color": st_info["color"],
			"is_wonder": true,
		}
		cursor += 1

	for bid: String in other_buildings:
		if cursor >= 19:
			break
		var bdef: Dictionary = ruleset.get_building(bid)
		var st_info: Dictionary = building_visual_style(ruleset, bid, bdef)
		slots[cursor] = {
			"kind": "building",
			"building_id": bid,
			"icon": str(st_info["icon"]),
			"code": str(st_info["code"]),
			"color": st_info["color"],
			"is_wonder": false,
		}
		cursor += 1

	var cur_p: Dictionary = city.get("current_production", {}) as Dictionary
	if cursor < 19 and str(cur_p.get("item_type", "")) == "building":
		var cbid: String = str(cur_p.get("item_id", ""))
		var bcost: int = maxi(1, CommandProcessor.get_item_production_cost(state, ruleset, str(city["nation_id"]), "building", cbid))
		var bpct: int = clampi(int(round(float(city.get("production_stored", 0)) * 100.0 / float(bcost))), 0, 99)
		var is_wb: bool = bool(ruleset.get_building(cbid).get("is_wonder", false))
		slots[cursor] = {
			"kind": "constructing",
			"building_id": cbid,
			"pct": bpct,
			"is_wonder": is_wb,
		}
		cursor += 1

	var pop_quarters: int = mini(19 - cursor, maxi(1, int(city.get("population", 1))))
	for _q: int in range(pop_quarters):
		if cursor >= 19:
			break
		slots[cursor] = {"kind": "housing"}
		cursor += 1

	return slots


static func building_visual_style(ruleset: Ruleset, bid: String, bdef: Dictionary) -> Dictionary:
	var icon_s: String = str(bdef.get("icon", ""))
	var bname: String = str(bdef.get("name", bid))
	var code_s: String = bname.replace(" ", "").substr(0, 3).to_upper()
	var col: Color = Color(0.45, 0.62, 0.82)

	if bool(bdef.get("is_wonder", false)):
		return {"icon": "🌟" if icon_s.is_empty() else icon_s, "code": code_s, "color": Color(0.98, 0.82, 0.22)}

	if bid == "palace":
		return {"icon": "👑" if icon_s.is_empty() else icon_s, "code": "PAL", "color": Color(0.96, 0.78, 0.20)}
	if bid == "granary":
		return {"icon": "🌾" if icon_s.is_empty() else icon_s, "code": "GRN", "color": Color(0.32, 0.80, 0.42)}
	if bid == "monument":
		return {"icon": "🗿" if icon_s.is_empty() else icon_s, "code": "MON", "color": Color(0.76, 0.48, 0.95)}
	if bid == "library":
		return {"icon": "📚" if icon_s.is_empty() else icon_s, "code": "LIB", "color": Color(0.28, 0.78, 0.96)}
	if bid == "university":
		return {"icon": "🎓" if icon_s.is_empty() else icon_s, "code": "UNI", "color": Color(0.22, 0.68, 0.98)}
	if bid == "barracks":
		return {"icon": "⚔" if icon_s.is_empty() else icon_s, "code": "BRK", "color": Color(0.90, 0.36, 0.32)}
	if bid == "walls":
		return {"icon": "🏰" if icon_s.is_empty() else icon_s, "code": "WLL", "color": Color(0.72, 0.76, 0.84)}
	if bid == "market":
		return {"icon": "🪙" if icon_s.is_empty() else icon_s, "code": "MKT", "color": Color(0.96, 0.80, 0.24)}
	if bid == "workshop":
		return {"icon": "⚒" if icon_s.is_empty() else icon_s, "code": "WRK", "color": Color(0.96, 0.58, 0.24)}
	if bid == "amphitheater":
		return {"icon": "🎭" if icon_s.is_empty() else icon_s, "code": "AMP", "color": Color(0.84, 0.50, 0.96)}
	if bid == "aqueduct":
		return {"icon": "💧" if icon_s.is_empty() else icon_s, "code": "AQU", "color": Color(0.24, 0.78, 0.74)}
	if bid == "harbor":
		return {"icon": "⚓" if icon_s.is_empty() else icon_s, "code": "HRB", "color": Color(0.26, 0.66, 0.92)}
	if bid == "bank":
		return {"icon": "🏦" if icon_s.is_empty() else icon_s, "code": "BNK", "color": Color(0.98, 0.82, 0.20)}
	if bid == "observatory":
		return {"icon": "🔭" if icon_s.is_empty() else icon_s, "code": "OBS", "color": Color(0.38, 0.72, 0.98)}
	if bid == "grand_academy":
		return {"icon": "🏛" if icon_s.is_empty() else icon_s, "code": "ACD", "color": Color(0.22, 0.88, 0.72)}

	# Generic mod-driven fallback based on primary yield or combat abilities!
	var y: Dictionary = bdef.get("yields", {}) as Dictionary
	var best_y: String = ""
	var best_v: int = 0
	for k: Variant in y.keys():
		if int(y[k]) > best_v:
			best_v = int(y[k])
			best_y = str(k)
	if not best_y.is_empty():
		var role: String = str(ruleset.get_yield(best_y).get("role", ""))
		if role == "growth":
			col = Color(0.32, 0.80, 0.42)
			if icon_s.is_empty():
				icon_s = "🌾"
		elif role == "production":
			col = Color(0.96, 0.58, 0.24)
			if icon_s.is_empty():
				icon_s = "⚒"
		elif role == "currency":
			col = Color(0.96, 0.80, 0.24)
			if icon_s.is_empty():
				icon_s = "🪙"
		elif role == "research":
			col = Color(0.28, 0.78, 0.96)
			if icon_s.is_empty():
				icon_s = "🔬"
		elif role == "expansion":
			col = Color(0.78, 0.50, 0.96)
			if icon_s.is_empty():
				icon_s = "🎭"
	if icon_s.is_empty():
		icon_s = "🏛"
	return {"icon": icon_s, "code": code_s, "color": col}
