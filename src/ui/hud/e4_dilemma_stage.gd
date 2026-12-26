class_name E4DilemmaStage
extends Control
## E4 Woodcut Chronicle & Gold-Leaf Diagonal Split Full-Screen Canvas.
## Shared by In-Game Moral Dilemmas, Post-Turn-20 World Events, Mythic Hero Arrival Events,
## Royal Surrender Envoys, and the Main Menu Event Chronicle Cinematic Viewer.
##
## Renders:
## - Left diagonal panel: bg_throne_warroom woodcut + feathered Sovereign portrait (zero square box!)
## - Right diagonal panel: event-specific hand-inked woodcut scene_bg + feathered Petitioner or Hero art
## - Sweeping tilted antique gold-leaf diagonal sash with dark sepia ink drop-shadow & compass-star jewel
## - Organic dark espresso ink-splatter footer wash melting upward into the artwork for crisp borderless typography

static var _feathered_cache: Dictionary = {} # instance_id -> ImageTexture

var left_bg_tex: Texture2D = null
var right_bg_tex: Texture2D = null
var left_portrait_tex: Texture2D = null
var right_portrait_tex: Texture2D = null
var right_is_hero: bool = false
var left_accent: Color = Color(0.88, 0.72, 0.32)
var right_accent: Color = Color(0.86, 0.42, 0.24)
var split_top_ratio: float = 0.46
var split_bottom_ratio: float = 0.56
var footer_start_ratio: float = 0.49
var is_mythic: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)


func configure_stage(
	p_left_bg: Texture2D,
	p_right_bg: Texture2D,
	p_left_portrait: Texture2D,
	p_right_portrait: Texture2D,
	p_left_accent: Color = Color(0.88, 0.72, 0.32),
	p_right_accent: Color = Color(0.86, 0.44, 0.26),
	p_right_is_hero: bool = false,
	p_is_mythic: bool = false,
	p_footer_ratio: float = 0.49
) -> void:
	left_bg_tex = p_left_bg
	right_bg_tex = p_right_bg
	left_portrait_tex = p_left_portrait
	right_portrait_tex = p_right_portrait
	left_accent = p_left_accent
	right_accent = p_right_accent
	right_is_hero = p_right_is_hero
	is_mythic = p_is_mythic
	footer_start_ratio = clampf(p_footer_ratio, 0.38, 0.62)
	queue_redraw()


static func _cover_uv(screen_pt: Vector2, vp_sz: Vector2, tex_sz: Vector2) -> Vector2:
	if vp_sz.x <= 1.0 or vp_sz.y <= 1.0 or tex_sz.x <= 1.0 or tex_sz.y <= 1.0:
		return Vector2.ZERO
	var sx: float = screen_pt.x / vp_sz.x
	var sy: float = screen_pt.y / vp_sz.y
	var vp_ar: float = vp_sz.x / vp_sz.y
	var tex_ar: float = tex_sz.x / tex_sz.y
	if vp_ar > tex_ar:
		var scale_y: float = tex_ar / vp_ar
		return Vector2(sx, (sy - 0.5) * scale_y + 0.5)
	var scale_x: float = vp_ar / tex_ar
	return Vector2((sx - 0.5) * scale_x + 0.5, sy)


static func _get_feathered_portrait(src_tex: Texture2D) -> Texture2D:
	if src_tex == null:
		return null
	var cid: int = src_tex.get_instance_id()
	if _feathered_cache.has(cid):
		return _feathered_cache[cid] as Texture2D
	var img: Image = src_tex.get_image()
	if img == null or img.is_empty():
		return src_tex
	if img.is_compressed():
		img.decompress()
	if img.has_mipmaps():
		img.clear_mipmaps()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width()
	var h: int = img.get_height()
	if w > 256 or h > 256:
		img.resize(256, 256, Image.INTERPOLATE_LANCZOS)
		w = 256
		h = 256
	var bytes: PackedByteArray = img.get_data()
	var cx: float = float(w) * 0.5
	var cy: float = float(h) * 0.44
	var rx: float = float(w) * 0.44
	var ry: float = float(h) * 0.47
	for py: int in range(h):
		var yn: float = float(py) / float(maxi(1, h - 1))
		var dy: float = (float(py) - cy) / ry
		# Smooth bottom fade so bust dissolves organically into the ink-splatter footer
		var bot_fade: float = clampf((0.95 - yn) / 0.28, 0.0, 1.0)
		var top_fade: float = clampf(yn / 0.10, 0.0, 1.0)
		for px: int in range(w):
			var dx: float = (float(px) - cx) / rx
			var r_ell: float = sqrt(dx * dx + dy * dy)
			var ell_fade: float = clampf((1.0 - r_ell) / 0.30, 0.0, 1.0)
			var mask_a: float = ell_fade * bot_fade * top_fade
			var idx: int = (py * w + px) * 4 + 3
			bytes[idx] = int(roundf(float(bytes[idx]) * mask_a))
	var out_img: Image = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes)
	out_img.generate_mipmaps()
	var out_tex: ImageTexture = ImageTexture.create_from_image(out_img)
	_feathered_cache[cid] = out_tex
	return out_tex


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 10.0 or h < 10.0:
		return

	# Base deep candlelit espresso ground
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.035, 0.025, 1.0))

	var x_top: float = w * split_top_ratio
	var x_bot: float = w * split_bottom_ratio
	var left_poly: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(x_top, 0.0),
		Vector2(x_bot, h),
		Vector2(0.0, h),
	])
	var right_poly: PackedVector2Array = PackedVector2Array([
		Vector2(x_top, 0.0),
		Vector2(w, 0.0),
		Vector2(w, h),
		Vector2(x_bot, h),
	])

	# 1. Left Diagonal Woodcut Scene (Sovereign's Throne & War Table)
	if left_bg_tex != null:
		var l_sz: Vector2 = left_bg_tex.get_size()
		var l_uvs: PackedVector2Array = PackedVector2Array([
			_cover_uv(left_poly[0], size, l_sz),
			_cover_uv(left_poly[1], size, l_sz),
			_cover_uv(left_poly[2], size, l_sz),
			_cover_uv(left_poly[3], size, l_sz),
		])
		draw_polygon(left_poly, PackedColorArray([
			Color(0.86, 0.78, 0.68, 0.92),
			Color(0.76, 0.68, 0.58, 0.92),
			Color(0.45, 0.36, 0.28, 0.95),
			Color(0.42, 0.34, 0.26, 0.95),
		]), l_uvs, left_bg_tex)
	else:
		draw_colored_polygon(left_poly, Color(0.11, 0.08, 0.05, 0.98))

	# 2. Right Diagonal Woodcut Scene (Event Crisis / Hero Arrival Scene)
	if right_bg_tex != null:
		var r_sz: Vector2 = right_bg_tex.get_size()
		var r_uvs: PackedVector2Array = PackedVector2Array([
			_cover_uv(right_poly[0], size, r_sz),
			_cover_uv(right_poly[1], size, r_sz),
			_cover_uv(right_poly[2], size, r_sz),
			_cover_uv(right_poly[3], size, r_sz),
		])
		draw_polygon(right_poly, PackedColorArray([
			Color(0.82, 0.76, 0.68, 0.94),
			Color(0.92, 0.86, 0.78, 0.94),
			Color(0.48, 0.40, 0.32, 0.96),
			Color(0.45, 0.36, 0.28, 0.96),
		]), r_uvs, right_bg_tex)
	else:
		draw_colored_polygon(right_poly, Color(0.13, 0.09, 0.06, 0.98))

	# Soft warm candlelit sepia-amber lantern glow behind Sovereign & Petitioner/Hero (zero cold navy halo!)
	var port_h: float = clampf(h * 0.44, 180.0, 310.0)
	var port_y: float = clampf(h * 0.055, 22.0, 48.0)
	var left_cx: float = w * 0.22
	var right_cx: float = w * 0.78
	var left_cy: float = port_y + port_h * 0.48
	var right_cy: float = port_y + port_h * 0.48

	var l_glow: Color = left_accent.lerp(Color(0.86, 0.64, 0.30), 0.74)
	var r_glow: Color = Color(1.0, 0.84, 0.28) if (right_is_hero or is_mythic) else right_accent.lerp(Color(0.84, 0.60, 0.28), 0.70)
	for gi: int in range(8):
		var gt: float = 1.0 - (float(gi) / 8.0)
		var l_rad: float = port_h * lerpf(0.24, 0.56, gt)
		var l_alpha: float = (1.0 - gt) * (1.0 - gt) * 0.036
		draw_circle(Vector2(left_cx, left_cy), l_rad, Color(l_glow.r, l_glow.g, l_glow.b, l_alpha))
		var r_rad: float = port_h * lerpf(0.24, 0.60 if right_is_hero else 0.54, gt)
		var r_alpha: float = (1.0 - gt) * (1.0 - gt) * (0.058 if right_is_hero else 0.034)
		draw_circle(Vector2(right_cx, right_cy), r_rad, Color(r_glow.r, r_glow.g, r_glow.b, r_alpha))

	# 3. Sovereign Portrait (Left — organically feathered into the throne scene, zero boxy border!)
	if left_portrait_tex != null:
		var l_feath: Texture2D = _get_feathered_portrait(left_portrait_tex)
		var l_rect: Rect2 = Rect2(Vector2(left_cx - port_h * 0.50, port_y), Vector2(port_h, port_h))
		draw_texture_rect(l_feath, l_rect, false, Color(1.0, 0.98, 0.94, 0.98))

	# 4. Petitioner or Mythic Great Hero Portrait (Right — Hero stands full-silhouette in golden aura!)
	if right_portrait_tex != null:
		if right_is_hero:
			# Radiant golden filigree rings behind Great Hero!
			draw_arc(Vector2(right_cx, right_cy), port_h * 0.44, 0.0, TAU, 48, Color(0.96, 0.80, 0.34, 0.52), 2.2, true)
			draw_arc(Vector2(right_cx, right_cy), port_h * 0.37, 0.0, TAU, 48, Color(1.0, 0.92, 0.58, 0.32), 1.4, true)
			var hero_h: float = port_h * 1.06
			var h_rect: Rect2 = Rect2(Vector2(right_cx - hero_h * 0.50, port_y - 6.0), Vector2(hero_h, hero_h))
			draw_texture_rect(right_portrait_tex, h_rect, false, Color(1.0, 0.99, 0.95, 1.0))
		else:
			var r_feath: Texture2D = _get_feathered_portrait(right_portrait_tex)
			var r_rect: Rect2 = Rect2(Vector2(right_cx - port_h * 0.50, port_y), Vector2(port_h, port_h))
			draw_texture_rect(r_feath, r_rect, false, Color(1.0, 0.98, 0.94, 0.98))

	# 5. Sweeping Tilted Antique Gold-Leaf Diagonal Sash dividing Sovereign & Petitioner!
	var sash_top: Vector2 = Vector2(x_top, -6.0)
	var sash_bot: Vector2 = Vector2(x_bot, h + 6.0)
	# Deep ink shadow casing
	draw_line(sash_top, sash_bot, Color(0.03, 0.02, 0.01, 0.92), 16.0, true)
	# Burnished antique bronze outer trim
	draw_line(sash_top, sash_bot, Color(0.54, 0.39, 0.16, 0.95), 9.0, true)
	# Luminous antique gold-leaf spine
	var gold_spine: Color = Color(0.98, 0.84, 0.42, 0.98) if (is_mythic or right_is_hero) else Color(0.88, 0.72, 0.34, 0.96)
	draw_line(sash_top, sash_bot, gold_spine, 4.5, true)
	# Specular highlight thread
	draw_line(sash_top + Vector2(-1.0, 0.0), sash_bot + Vector2(-1.0, 0.0), Color(1.0, 0.96, 0.78, 0.72), 1.4, true)

	# Small ornate cartographer compass-star seal anchored along upper-middle of diagonal sash
	var star_t: float = clampf(footer_start_ratio * 0.58, 0.22, 0.34)
	var star_c: Vector2 = sash_top.lerp(sash_bot, star_t)
	draw_circle(star_c, 16.0, Color(0.06, 0.04, 0.02, 0.92))
	draw_arc(star_c, 15.0, 0.0, TAU, 32, gold_spine, 2.2, true)
	for k: int in range(8):
		var ang: float = float(k) * (TAU / 8.0)
		var r_len: float = 13.0 if (k % 2) == 0 else 7.5
		draw_line(star_c, star_c + Vector2(cos(ang), sin(ang)) * r_len, gold_spine, 1.8 if (k % 2) == 0 else 1.2, true)
	draw_circle(star_c, 3.5, Color(1.0, 0.95, 0.74, 0.98))

	# 6. Organic Dark Espresso Ink-Splatter Footer Wash melting seamlessly upward into the scene!
	var fade_top: float = h * (footer_start_ratio - 0.14)
	var solid_top: float = h * (footer_start_ratio + 0.03)
	const STRIPS: int = 24
	for si: int in range(STRIPS):
		var t0: float = float(si) / float(STRIPS)
		var t1: float = float(si + 1) / float(STRIPS)
		var y0: float = lerpf(fade_top, solid_top, t0)
		var y1: float = lerpf(fade_top, solid_top, t1)
		var sm: float = t0 * t0 * (3.0 - 2.0 * t0)
		var alpha: float = sm * 0.93
		draw_rect(Rect2(Vector2(0.0, y0), Vector2(w, y1 - y0 + 1.0)), Color(0.055, 0.038, 0.026, alpha))
	draw_rect(Rect2(Vector2(0.0, solid_top), Vector2(w, h - solid_top)), Color(0.055, 0.038, 0.026, 0.95))

	# Subtle top chiaroscuro vignette so top captions & close button read crisply
	for ti: int in range(8):
		var tt: float = float(ti) / 8.0
		var ta: float = (1.0 - tt) * (1.0 - tt) * 0.52
		var ty: float = tt * 64.0
		draw_rect(Rect2(Vector2(0.0, ty), Vector2(w, 9.0)), Color(0.04, 0.025, 0.015, ta))

	# Delicate antique gold filigree accent hairline right above the narrative title (centered, fading at ends)
	var rule_y: float = h * footer_start_ratio + 4.0
	var rule_w: float = minf(w * 0.52, 560.0)
	var rx0: float = (w - rule_w) * 0.5
	draw_line(Vector2(rx0, rule_y), Vector2(rx0 + rule_w, rule_y), Color(gold_spine.r, gold_spine.g, gold_spine.b, 0.42), 1.4, true)
	draw_circle(Vector2(w * 0.5, rule_y), 3.0, gold_spine)
