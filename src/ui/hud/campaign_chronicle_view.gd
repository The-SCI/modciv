class_name CampaignChronicleView
extends Control
## Cartographer Post-Match Campaign Graphs & Animated Border Ownership Timelapse canvas.
## Renders cleanly on aged vellum paper with dark-ink typography and civ-colored lines/territories.

var view_mode: String = "graphs" # "graphs" | "timelapse"
var metric_key: String = "s" # "s" Score | "m" Military | "sci" Science | "cul" Culture | "t" Territory
var history: Array[Dictionary] = []
var nation_order: Array[String] = []
var nation_meta: Dictionary = {} # nid -> {name, color}
var map_width: int = 24
var map_height: int = 16
var water_mask: PackedByteArray = PackedByteArray()
var ruleset: Ruleset = null

# Timelapse playback state
var rle_frames: Array[Dictionary] = [] # [{turn, owners: PackedInt32Array}]
var frame_idx: int = 0
var is_playing: bool = true
var playback_speed: float = 2.0 # frames per second
var _accum: float = 0.0
var _font: Font = null


func _ready() -> void:
	_font = ThemeDB.fallback_font
	custom_minimum_size = Vector2(560.0, 270.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	set_process(view_mode == "timelapse")


func configure_from_state(st: GameState, r: Ruleset, p_mode: String = "graphs", p_metric: String = "s") -> void:
	ruleset = r
	view_mode = p_mode
	metric_key = p_metric
	history.clear()
	for h: Dictionary in st.turn_history:
		history.append(h)
	# Ensure at least one live frame exists even if match ended on Turn 1
	if history.is_empty():
		EspionageCouncilProcessor.record_turn_history_snapshot(st, r, true)
		for h2: Dictionary in st.turn_history:
			history.append(h2)
	nation_order.clear()
	nation_meta.clear()
	for nid: String in st.nation_order:
		if st.is_raider_nation(nid):
			continue
		nation_order.append(nid)
		var nd: Dictionary = st.nations.get(nid, {}) as Dictionary
		nation_meta[nid] = {
			"name": str(nd.get("name", nid)),
			"color": Color.from_string(str(nd.get("color", "#c8963e")), Color(0.80, 0.58, 0.24)),
		}
	map_width = st.map_width
	map_height = st.map_height
	var total_t: int = map_width * map_height
	water_mask.resize(total_t)
	for i: int in range(mini(total_t, st.tiles.size())):
		var tid: String = str((st.tiles[i] as Dictionary).get("terrain", ""))
		water_mask[i] = 1 if (tid == "ocean" or tid == "coast") else 0

	rle_frames.clear()
	for h3: Dictionary in history:
		if h3.has("owner_rle"):
			rle_frames.append({
				"turn": int(h3.get("turn", 1)),
				"owners": EspionageCouncilProcessor.decode_owner_rle(h3["owner_rle"] as Array, total_t),
			})
	if rle_frames.is_empty():
		rle_frames.append({
			"turn": st.turn,
			"owners": EspionageCouncilProcessor.decode_owner_rle(EspionageCouncilProcessor.encode_owner_rle(st), total_t),
		})
	frame_idx = 0 if view_mode == "timelapse" else maxi(0, rle_frames.size() - 1)
	set_process(view_mode == "timelapse")
	queue_redraw()


func set_metric(p_metric: String) -> void:
	metric_key = p_metric
	queue_redraw()


func set_timelapse_frame(idx: int) -> void:
	if rle_frames.is_empty():
		return
	frame_idx = clampi(idx, 0, rle_frames.size() - 1)
	queue_redraw()


func toggle_play() -> bool:
	is_playing = not is_playing
	return is_playing


func cycle_speed() -> float:
	if playback_speed < 2.5:
		playback_speed = 4.0
	elif playback_speed < 6.0:
		playback_speed = 8.0
	else:
		playback_speed = 2.0
	return playback_speed


func _process(delta: float) -> void:
	if view_mode != "timelapse" or not is_playing or rle_frames.size() <= 1:
		return
	_accum += delta * playback_speed
	if _accum >= 1.0:
		var steps: int = int(floor(_accum))
		_accum -= float(steps)
		frame_idx = (frame_idx + steps) % rle_frames.size()
		queue_redraw()


func _draw() -> void:
	if _font == null:
		_font = ThemeDB.fallback_font
	var w: float = size.x
	var h: float = size.y
	if w < 60.0 or h < 60.0:
		return

	# Warm antique vellum canvas ground with sepia border
	var bg_rect: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(bg_rect, Color(0.92, 0.86, 0.73, 0.98), true)
	draw_rect(bg_rect.grow(-2.0), Color(0.42, 0.29, 0.15, 0.90), false, 2.0)
	draw_rect(bg_rect.grow(-6.0), Color(0.56, 0.42, 0.24, 0.42), false, 1.0)

	if view_mode == "timelapse":
		_draw_timelapse(w, h)
	else:
		_draw_graphs(w, h)


func _draw_graphs(w: float, h: float) -> void:
	var pad_l: float = 54.0
	var pad_r: float = 20.0
	var pad_t: float = 34.0
	var pad_b: float = 46.0
	var plot: Rect2 = Rect2(pad_l, pad_t, maxf(40.0, w - pad_l - pad_r), maxf(40.0, h - pad_t - pad_b))

	var metric_titles: Dictionary = {
		"s": "Empire Score Over Time",
		"m": "Military Strength Over Time",
		"sci": "Science / Turn Over Time",
		"cul": "Culture / Turn Over Time",
		"t": "Controlled Territory (Hexes)",
	}
	var hdr: String = str(metric_titles.get(metric_key, "Campaign History"))
	draw_string(_font, Vector2(pad_l, 22.0), hdr, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.14, 0.08, 0.03))

	# Determine max Y and Turn bounds
	var max_v: float = 10.0
	var min_t: int = int(history[0].get("turn", 1)) if not history.is_empty() else 1
	var max_t: int = int(history[history.size() - 1].get("turn", 1)) if not history.is_empty() else 1
	for h_item: Dictionary in history:
		var nmap: Dictionary = h_item.get("nations", {}) as Dictionary
		for nid: String in nation_order:
			var nd: Dictionary = nmap.get(nid, {}) as Dictionary
			max_v = maxf(max_v, float(nd.get(metric_key, 0)))
	max_v = ceilf(max_v * 1.12)

	# Horizontal gridlines & espresso ink ticks
	for gi: int in range(5):
		var frac: float = float(gi) / 4.0
		var gy: float = plot.end.y - plot.size.y * frac
		draw_line(Vector2(plot.position.x, gy), Vector2(plot.end.x, gy), Color(0.38, 0.27, 0.15, 0.25), 1.0)
		var lbl_v: String = str(int(roundf(max_v * frac)))
		draw_string(_font, Vector2(8.0, gy + 4.0), lbl_v, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.24, 0.16, 0.08))
	draw_line(Vector2(plot.position.x, plot.position.y), Vector2(plot.position.x, plot.end.y), Color(0.26, 0.18, 0.09, 0.80), 1.6)
	draw_line(Vector2(plot.position.x, plot.end.y), Vector2(plot.end.x, plot.end.y), Color(0.26, 0.18, 0.09, 0.80), 1.6)

	# Turn X ticks
	draw_string(_font, Vector2(plot.position.x, plot.end.y + 16.0), "T%d" % min_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.24, 0.16, 0.08))
	if max_t > min_t:
		var mid_t: int = int((min_t + max_t) / 2)
		draw_string(_font, Vector2(plot.position.x + plot.size.x * 0.5 - 12.0, plot.end.y + 16.0), "T%d" % mid_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.24, 0.16, 0.08))
		draw_string(_font, Vector2(plot.end.x - 28.0, plot.end.y + 16.0), "T%d" % max_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.24, 0.16, 0.08))

	# Plot each civilization's curve
	var t_span: float = maxf(1.0, float(max_t - min_t))
	for nid: String in nation_order:
		var col: Color = (nation_meta[nid] as Dictionary).get("color", Color(0.5, 0.3, 0.1)) as Color
		# Deepen pale colors slightly for crisp contrast on cream parchment
		var ink_col: Color = col.darkened(0.18)
		var pts: PackedVector2Array = PackedVector2Array()
		for h_item: Dictionary in history:
			var t_val: int = int(h_item.get("turn", min_t))
			var nmap: Dictionary = h_item.get("nations", {}) as Dictionary
			var v_val: float = float((nmap.get(nid, {}) as Dictionary).get(metric_key, 0))
			var px: float = plot.position.x + (float(t_val - min_t) / t_span) * plot.size.x
			var py: float = plot.end.y - clampf(v_val / max_v, 0.0, 1.0) * plot.size.y
			pts.append(Vector2(px, py))
		if pts.size() >= 2:
			draw_polyline(pts, Color(0.12, 0.08, 0.04, 0.35), 4.2, true)
			draw_polyline(pts, ink_col, 2.6, true)
		elif pts.size() == 1:
			draw_circle(pts[0], 4.0, ink_col)
		if not pts.is_empty():
			draw_circle(pts[pts.size() - 1], 4.2, Color(0.12, 0.08, 0.04, 0.90))
			draw_circle(pts[pts.size() - 1], 3.0, ink_col)

	# Bottom Civ Legend
	var lx: float = pad_l
	var ly: float = h - 14.0
	for nid: String in nation_order:
		var meta: Dictionary = nation_meta[nid] as Dictionary
		var lcol: Color = (meta["color"] as Color).darkened(0.18)
		var lname: String = str(meta["name"])
		draw_circle(Vector2(lx + 5.0, ly - 4.0), 4.5, lcol)
		draw_string(_font, Vector2(lx + 13.0, ly), lname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.16, 0.10, 0.05))
		lx += _font.get_string_size(lname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 26.0
		if lx > w - 80.0:
			break


func _draw_timelapse(w: float, h: float) -> void:
	if rle_frames.is_empty() or map_width <= 0 or map_height <= 0:
		return
	var fr: Dictionary = rle_frames[clampi(frame_idx, 0, rle_frames.size() - 1)]
	var owners: PackedInt32Array = fr["owners"] as PackedInt32Array
	var t_num: int = int(fr.get("turn", 1))

	draw_string(_font, Vector2(18.0, 22.0), "Animated Empire Border Timelapse  •  Turn %d  (%d / %d)" % [t_num, frame_idx + 1, rle_frames.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.14, 0.08, 0.03))

	var map_area: Rect2 = Rect2(18.0, 32.0, maxf(40.0, w - 36.0), maxf(40.0, h - 62.0))
	var cell_w: float = minf(map_area.size.x / float(map_width + 0.6), map_area.size.y / float(map_height))
	var grid_w: float = cell_w * (float(map_width) + 0.5)
	var grid_h: float = cell_w * float(map_height)
	var ox: float = map_area.position.x + (map_area.size.x - grid_w) * 0.5
	var oy: float = map_area.position.y + (map_area.size.y - grid_h) * 0.5

	# Subtle sea-chart backing
	draw_rect(Rect2(ox - 4.0, oy - 4.0, grid_w + 8.0, grid_h + 8.0), Color(0.14, 0.21, 0.27, 0.92), true)
	draw_rect(Rect2(ox - 4.0, oy - 4.0, grid_w + 8.0, grid_h + 8.0), Color(0.44, 0.31, 0.16, 0.95), false, 2.0)

	var civ_cols: Array[Color] = []
	for nid: String in nation_order:
		civ_cols.append((nation_meta[nid] as Dictionary).get("color", Color(0.8, 0.6, 0.2)) as Color)

	var idx: int = 0
	for gy: int in range(map_height):
		var stagger: float = (cell_w * 0.5) if (gy & 1) == 1 else 0.0
		for gx: int in range(map_width):
			var own_i: int = owners[idx] if idx < owners.size() else -1
			var is_w: bool = (idx < water_mask.size() and water_mask[idx] == 1)
			var c: Color = Color(0.18, 0.29, 0.38, 0.95) if is_w else Color(0.76, 0.70, 0.56, 0.94)
			if own_i >= 0 and own_i < civ_cols.size():
				c = civ_cols[own_i]
			draw_rect(Rect2(ox + float(gx) * cell_w + stagger, oy + float(gy) * cell_w, maxf(1.5, cell_w - 0.6), maxf(1.5, cell_w - 0.6)), c, true)
			idx += 1

	# Bottom Civ Legend
	var lx: float = 18.0
	var ly: float = h - 10.0
	for i: int in range(nation_order.size()):
		var lname: String = str((nation_meta[nation_order[i]] as Dictionary).get("name", nation_order[i]))
		draw_circle(Vector2(lx + 5.0, ly - 4.0), 4.5, civ_cols[i])
		draw_string(_font, Vector2(lx + 13.0, ly), lname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.16, 0.10, 0.05))
		lx += _font.get_string_size(lname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 24.0
		if lx > w - 80.0:
			break
