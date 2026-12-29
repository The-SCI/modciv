class_name IconLibrary
extends RefCounted
## Mod-overridable Hybrid Custom Icon Pack library for Modciv.
## Resolves hand-inked 64x64 transparent PNG/WebP UI icons from Ruleset.asset_overrides:
##   - Pack 1 (Frameless Gouache Yields & Combat Stats):
##       icons/food.png, icons/production.png, icons/gold.png, icons/science.png, icons/culture.png,
##       icons/hp.png, icons/moves.png, icons/sight.png, icons/attack.png, icons/defense.png,
##       icons/ranged.png, icons/star.png
##   - Pack 2 (Antique Brass & Cloisonné Enamel Circular HUD & Action Tokens):
##       icons/btn_tech.png, icons/btn_policies.png, icons/btn_resources.png, icons/btn_empire.png,
##       icons/btn_world.png, icons/btn_undo.png, icons/btn_menu.png, icons/btn_save.png,
##       icons/btn_zoom_city.png, icons/btn_zoom_tactical.png, icons/btn_zoom_regional.png,
##       icons/btn_zoom_atlas.png, icons/btn_explore.png, icons/btn_sleep.png, icons/btn_skip.png,
##       icons/btn_fortify.png, icons/btn_manage.png, icons/btn_buy_tile.png, icons/btn_bombard.png,
##       icons/btn_inspect.png, icons/btn_upgrade.png, icons/btn_road.png, icons/btn_end_turn.png,
##       icons/btn_tutorial.png
## Mods may override any icon (or add new icons/<yield_id>.png) via their assets/icons/ directory.
## Gracefully returns null for custom total conversions without icon PNGs so emoji fallbacks remain intact.

const STANDARD_ICON_IDS: Array[String] = [
	# Pack 1: Frameless Hand-Inked Gouache Yields & Stats (12)
	"food", "production", "gold", "science", "culture",
	"hp", "moves", "sight", "attack", "defense", "ranged", "star",
	# Pack 2: Minimalist Illuminated Emblem Top Bar & Minimap Broad Plaques (8x 216x136)
	"btn_tech", "btn_policies", "btn_resources", "btn_empire",
	"btn_world", "btn_undo", "btn_menu", "btn_minimap",
	# Pack 2: Minimalist 128x128 Drawer, Action, Stance & Utility Icons (30x 128x128)
	"btn_save", "btn_zoom_city", "btn_zoom_tactical", "btn_zoom_regional", "btn_zoom_atlas",
	"btn_explore", "btn_sleep", "btn_wake", "btn_skip", "btn_fortify",
	"btn_manage", "btn_buy_tile", "btn_bombard", "btn_inspect",
	"btn_upgrade", "btn_road", "btn_end_turn", "btn_tutorial",
	"btn_found", "btn_army", "btn_split", "btn_market", "btn_cancel_wp",
	"btn_close", "btn_collapse", "btn_expand", "btn_confirm",
	"btn_stance_assault", "btn_stance_skirmish", "btn_stance_balanced",
]

const EXTENDED_ICON_IDS: Array[String] = [
	# v0.3.7 Complete Hand-Drawn Cartographic UI & Infographic Icons (44x 128x128 transparent)
	"ic_tech", "ic_policies", "ic_settings", "ic_auto_work",
	"ic_lock", "ic_world", "ic_diplomacy", "ic_rally",
	"ic_governor", "ic_dilemma", "ic_crown", "ic_chronicle",
	"ic_play_continue", "ic_quick_play", "ic_mods", "ic_quit",
	"ic_city", "ic_population", "ic_building", "ic_wonder",
	"ic_warning", "ic_trophy", "ic_gift", "ic_locate",
	"ic_anchor", "ic_hourglass", "ic_surrender", "ic_eureka",
	"ic_link", "ic_list", "ic_skull", "ic_caravan",
	"ic_fire", "ic_graduate", "ic_queue", "ic_check",
	"ic_city_artillery", "ic_growth", "ic_fortress", "ic_scholar",
	"ic_hammer", "ic_ship", "ic_target", "ic_gem",
]

const EMOJI_TO_ICON_ID: Dictionary = {
	"🌾": "food",
	"⚒": "production",
	"🔨": "ic_hammer",
	"🪙": "gold",
	"🔬": "science",
	"🎭": "culture",
	"⚔": "attack",
	"🛡": "defense",
	"🏹": "ranged",
	"♥": "hp",
	"❤": "hp",
	"⭐": "star",
	"★": "star",
	"🌟": "ic_wonder",
	"✨": "ic_wonder",
	"🏛": "ic_city",
	"🏙": "btn_zoom_city",
	"🏰": "ic_fortress",
	"🏗": "ic_building",
	"👥": "ic_population",
	"👤": "btn_split",
	"🔒": "ic_lock",
	"🔓": "ic_lock",
	"⚙": "ic_settings",
	"🤖": "ic_governor",
	"📜": "ic_policies",
	"🚩": "ic_rally",
	"⚖": "ic_dilemma",
	"👑": "ic_crown",
	"⚠": "ic_warning",
	"❗": "ic_warning",
	"🏆": "ic_trophy",
	"🎁": "ic_gift",
	"📍": "ic_locate",
	"⚓": "ic_anchor",
	"⏳": "ic_hourglass",
	"🏳": "ic_surrender",
	"💡": "ic_eureka",
	"🔗": "ic_link",
	"📋": "ic_list",
	"☠": "ic_skull",
	"🐫": "ic_caravan",
	"🔥": "ic_fire",
	"🎓": "ic_graduate",
	"💎": "ic_gem",
	"🌐": "ic_world",
	"🌍": "ic_world",
	"🗺": "btn_buy_tile",
	"🌳": "ic_tech",
	"🤝": "ic_diplomacy",
	"⏩": "ic_play_continue",
	"⚡": "ic_quick_play",
	"💾": "btn_save",
	"📖": "btn_tutorial",
	"📚": "ic_scholar",
	"🚪": "ic_quit",
	"🧩": "ic_mods",
	"🔍": "btn_inspect",
	"🎯": "ic_target",
	"🌱": "ic_growth",
	"🌿": "ic_growth",
	"⛵": "ic_ship",
	"🌊": "ic_anchor",
	"✅": "ic_check",
	"🧭": "btn_explore",
	"👁": "sight",
	"💤": "btn_sleep",
	"🏃": "moves",
	"⏭": "btn_end_turn",
	"💧": "ic_growth",
	"🏺": "ic_chronicle",
	"🗽": "ic_wonder",
	"🏯": "ic_fortress",
	"🐴": "attack",
	"🌉": "btn_road",
	"📰": "ic_list",
	"📣": "ic_rally",
	"⛏": "production",
	"🪵": "production",
	"🗿": "ic_wonder",
	"🏦": "gold",
	"🎉": "ic_trophy",
	"🕊": "ic_diplomacy",
	"❓": "btn_tutorial",
	"❌": "btn_close",
	"🔊": "ic_settings",
	"🔇": "ic_settings",
	"🎵": "culture",
	"📐": "ic_settings",
	"👆": "ic_target",
	"⏱": "ic_hourglass",
	"🕒": "ic_hourglass",
	"🧪": "science",
	"🗡": "attack",
	"💣": "ic_city_artillery",
	"💥": "ic_city_artillery",
	"🌲": "ic_growth",
	"⛰": "ic_fortress",
	"🌋": "ic_fire",
	"🏕": "gold",
	"🛤": "btn_road",
	"🏘": "ic_city",
	"🏠": "ic_city",
	"🎖": "star",
	"🏅": "star",
	"🥇": "star",
	"🥈": "star",
	"🥉": "star",
	"🚢": "ic_ship",
	"✦": "star",
	"🎲": "ic_dilemma",
	"🕹": "ic_settings",
	"📌": "ic_locate",
	"🔄": "ic_auto_work",
	"🚀": "ic_play_continue",
	"📈": "ic_growth",
	"🔎": "btn_inspect",
	"🎨": "ic_wonder",
	"✓": "ic_check",
	"⏹": "btn_close",
	"📁": "btn_save",
	"📂": "btn_save",
	"🗑": "btn_close",
	"📳": "ic_settings",
	"☰": "ic_list",
	"↶": "btn_undo",
}

var _ruleset: Ruleset
var _icons: Dictionary = {} # icon_id -> Texture2D
var _icon_paths: Dictionary = {} # icon_id -> String (res:// path for RichTextLabel [img])


func initialize(ruleset: Ruleset) -> void:
	clear_caches()
	_ruleset = ruleset
	if _ruleset == null:
		return

	# Auto-discover every icons/<id>.png or .webp registered in Ruleset.asset_overrides
	# so both base_empire and custom mods (including brand-new yield icons) load seamlessly!
	var discovered_ids: Dictionary = {}
	for rel_var: Variant in _ruleset.asset_overrides.keys():
		var rel: String = str(rel_var)
		if not rel.begins_with("icons/"):
			continue
		var fname: String = rel.substr(6)
		if fname.contains("/"):
			continue
		var lower: String = fname.to_lower()
		var id_stem: String = ""
		if lower.ends_with(".png"):
			id_stem = fname.substr(0, fname.length() - 4)
		elif lower.ends_with(".webp"):
			id_stem = fname.substr(0, fname.length() - 5)
		if not id_stem.is_empty():
			discovered_ids[id_stem] = true

	for icon_id_var: Variant in discovered_ids.keys():
		var icon_id: String = str(icon_id_var)
		var res_p: String = _resolve_icon_path(icon_id)
		var tex: Texture2D = _load_icon_tex(icon_id)
		if tex != null:
			_icons[icon_id] = tex
			if not res_p.is_empty():
				_icon_paths[icon_id] = res_p


func clear_caches() -> void:
	_icons.clear()
	_icon_paths.clear()
	_ruleset = null


func has_icon(icon_id: String) -> bool:
	return _icons.has(icon_id)


func get_icon(icon_id: String) -> Texture2D:
	if icon_id.is_empty() or not _icons.has(icon_id):
		return null
	return _icons[icon_id] as Texture2D


func get_icon_path(icon_id: String) -> String:
	return str(_icon_paths.get(icon_id, ""))


func get_loaded_icon_count() -> int:
	return _icons.size()


func format_rich_text(raw_text: String, icon_px: int = 16) -> String:
	## Replaces Unicode emojis with inline hand-drawn cartographic [img] icons for RichTextLabel!
	## Gracefully leaves text intact for sprite-less Total Conversion mods with 0 loaded icons.
	if raw_text.is_empty():
		return ""
	var cleaned: String = raw_text.replace("]", "\u0001").replace("[", "[lb]").replace("\u0001", "[rb]").replace("\ufe0f", "")
	if _icon_paths.is_empty():
		return cleaned
	var px: int = clampi(icon_px, 12, 36)
	var out: String = cleaned
	for emo_k: Variant in EMOJI_TO_ICON_ID.keys():
		var emo: String = str(emo_k)
		if out.find(emo) < 0:
			continue
		var iid: String = str(EMOJI_TO_ICON_ID[emo])
		var rp: String = str(_icon_paths.get(iid, ""))
		if not rp.is_empty():
			out = out.replace(emo, "[img=%dx%d]%s[/img]" % [px, px, rp])
	return out


func make_rich_label(
	raw_text: String,
	font_size: int = 14,
	color: Color = Color(0.94, 0.89, 0.78),
	icon_px: int = 0,
	autowrap: bool = true,
	h_align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> RichTextLabel:
	## Creates a zero-scrollbar, auto-sizing RichTextLabel rendering inline hand-drawn cartographic icons!
	var rtl: RichTextLabel = RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.selection_enabled = false
	rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if autowrap else TextServer.AUTOWRAP_OFF
	if autowrap:
		rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rtl.horizontal_alignment = h_align
	rtl.add_theme_font_size_override("normal_font_size", font_size)
	rtl.add_theme_font_size_override("bold_font_size", font_size)
	rtl.add_theme_color_override("default_color", color)
	var ipx: int = icon_px if icon_px > 0 else clampi(int(roundf(float(font_size) * 1.15)), 14, 30)
	rtl.text = format_rich_text(raw_text, ipx)
	return rtl


func extract_leading_icon(raw_text: String) -> Dictionary:
	## Extracts a leading emoji (if any) into its hand-drawn icon Texture2D and returns cleaned text.
	var s: String = raw_text.replace("\ufe0f", "").strip_edges()
	var found_id: String = ""
	for emo_k: Variant in EMOJI_TO_ICON_ID.keys():
		var emo: String = str(emo_k)
		if s.begins_with(emo):
			var iid: String = str(EMOJI_TO_ICON_ID[emo])
			if has_icon(iid):
				found_id = iid
				s = s.substr(emo.length()).strip_edges()
				break
	return {
		"icon_id": found_id,
		"tex": get_icon(found_id) if not found_id.is_empty() else null,
		"text": strip_emojis(s) if not _icons.is_empty() else raw_text,
	}


func strip_emojis(raw_text: String) -> String:
	## Strips mapped Unicode emojis cleanly when hand-drawn icons are active (preserves text for sprite-less mods).
	if _icons.is_empty() or raw_text.is_empty():
		return raw_text
	var out: String = raw_text.replace("\ufe0f", "")
	for emo_k: Variant in EMOJI_TO_ICON_ID.keys():
		var emo: String = str(emo_k)
		if out.find(emo) >= 0:
			out = out.replace(emo + " ", "").replace(emo, "")
	while out.find("  ") >= 0:
		out = out.replace("  ", " ")
	return out.strip_edges()


func has_mapped_emoji(raw_text: String) -> bool:
	if _icons.is_empty() or raw_text.is_empty():
		return false
	var s: String = raw_text.replace("\ufe0f", "")
	for emo_k: Variant in EMOJI_TO_ICON_ID.keys():
		var emo: String = str(emo_k)
		if s.find(emo) >= 0 and has_icon(str(EMOJI_TO_ICON_ID[emo])):
			return true
	return false


static func make_icon_rect(tex: Texture2D, px: int) -> TextureRect:
	var tr: TextureRect = TextureRect.new()
	tr.texture = tex
	tr.custom_minimum_size = Vector2(float(px), float(px))
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func apply_auto_button_icon(btn: Button, raw_text: String, max_px: int = 20, tooltip: String = "") -> void:
	## Automatically converts leading emoji on any Button into a crisp hand-drawn icon and strips inline emojis.
	if btn == null:
		return
	var parsed: Dictionary = extract_leading_icon(raw_text)
	var tex: Texture2D = parsed.get("tex", null) as Texture2D
	var clean_txt: String = str(parsed.get("text", raw_text))
	if tex != null:
		IconLibrary.apply_button_icon(btn, tex, max_px, clean_txt, raw_text, tooltip)
	else:
		if not tooltip.is_empty():
			btn.tooltip_text = tooltip
		btn.text = clean_txt


func _resolve_icon_path(icon_id: String) -> String:
	if _ruleset == null:
		return ""
	for ext: String in [".png", ".webp"]:
		var resolved: String = _ruleset.resolve_asset("icons/%s%s" % [icon_id, ext])
		if not resolved.is_empty():
			return resolved
	return ""


func get_yield_icon_tex(ruleset: Ruleset, yield_id: String) -> Texture2D:
	if ruleset != null:
		var ydef: Dictionary = ruleset.get_yield(yield_id)
		var explicit_id: String = str(ydef.get("icon_id", "")).strip_edges()
		if not explicit_id.is_empty() and has_icon(explicit_id):
			return get_icon(explicit_id)
		if has_icon(yield_id):
			return get_icon(yield_id)
		var role: String = str(ydef.get("role", ""))
		match role:
			"growth":
				return get_icon("food")
			"production":
				return get_icon("production")
			"currency":
				return get_icon("gold")
			"research":
				return get_icon("science")
			"expansion":
				return get_icon("culture")
	if has_icon(yield_id):
		return get_icon(yield_id)
	return null


static var _scaled_icon_cache: Dictionary = {}


static func _get_scaled_button_icon(tex: Texture2D, target_px: int) -> Texture2D:
	if tex == null or target_px <= 0:
		return tex
	var sz: Vector2 = tex.get_size()
	if sz.x <= 0.0 or sz.y <= 0.0 or absf(sz.x - sz.y) > 2.0:
		return tex
	if int(roundf(sz.x)) == target_px and int(roundf(sz.y)) == target_px:
		return tex
	var cache_key: String = "%d_%d" % [tex.get_instance_id(), target_px]
	if _scaled_icon_cache.has(cache_key):
		return _scaled_icon_cache[cache_key] as Texture2D
	var img: Image = tex.get_image()
	if img == null:
		return tex
	var copy_img: Image = img.duplicate() as Image
	if copy_img.is_compressed():
		copy_img.decompress()
	copy_img.resize(target_px, target_px, Image.INTERPOLATE_LANCZOS)
	var out_tex: ImageTexture = ImageTexture.create_from_image(copy_img)
	if _scaled_icon_cache.size() >= 512:
		_scaled_icon_cache.clear()
	_scaled_icon_cache[cache_key] = out_tex
	return out_tex


static func apply_button_icon(
	btn: Button,
	tex: Texture2D,
	max_px: int,
	text_when_icon: String,
	text_fallback: String,
	tooltip: String = ""
) -> void:
	if btn == null:
		return
	if not tooltip.is_empty():
		btn.tooltip_text = tooltip
	if tex != null:
		if not text_when_icon.is_empty():
			# Fixed-size Lanczos texture with expand_icon=false guarantees Godot's Button::get_minimum_size()
			# ALWAYS reserves full icon width alongside text (never squishing icons to 0px in HFlow/HBox!).
			btn.icon = _get_scaled_button_icon(tex, max_px)
			btn.expand_icon = false
		else:
			btn.icon = tex
			btn.expand_icon = true
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		btn.add_theme_constant_override("icon_max_width", max_px)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if text_when_icon.is_empty() else HORIZONTAL_ALIGNMENT_LEFT
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		btn.text = text_when_icon
	else:
		btn.icon = null
		btn.expand_icon = false
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		btn.text = text_fallback


static func apply_grid_tile_button(
	btn: Button,
	tex: Texture2D,
	icon_px: int,
	caption: String,
	text_fallback: String,
	tooltip: String = ""
) -> void:
	## Sculpted Square Walnut & Brass Plaque tile:
	## Renders an internal PlaqueFace (upper dark walnut IconBay + lower riveted Nameplate Label)
	## with guaranteed auto-fit Vollkorn typography so icons and captions NEVER touch borders or clip.
	## Preserves btn.text and btn.icon (transparent native draw) for full test/API compatibility.
	if btn == null:
		return
	if not tooltip.is_empty():
		btn.tooltip_text = tooltip
	var final_cap: String = caption if not caption.is_empty() else text_fallback
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if tex != null:
		btn.icon = tex
		btn.expand_icon = true
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		btn.add_theme_constant_override("icon_max_width", icon_px)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP if not caption.is_empty() else VERTICAL_ALIGNMENT_CENTER
		btn.text = caption
	else:
		btn.icon = null
		btn.expand_icon = false
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		btn.text = final_cap

	# Suppress Godot's misaligned native icon/text draw; PlaqueFace draws crisp centered layers instead.
	btn.set_meta("has_plaque_face", true)
	var clear_col: Color = Color(0.0, 0.0, 0.0, 0.0)
	for ck: String in [
		"font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color",
		"font_outline_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color",
		"icon_focus_color", "icon_disabled_color"
	]:
		btn.add_theme_color_override(ck, clear_col)
	btn.add_theme_constant_override("outline_size", 0)

	var face: Control = btn.get_node_or_null("PlaqueFace") as Control
	if face == null:
		face = Control.new()
		face.name = "PlaqueFace"
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.set_anchors_preset(Control.PRESET_FULL_RECT)
		face.offset_left = 0.0
		face.offset_top = 0.0
		face.offset_right = 0.0
		face.offset_bottom = 0.0
		btn.add_child(face)

		var ibay: CenterContainer = CenterContainer.new()
		ibay.name = "IconBay"
		ibay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.add_child(ibay)

		var picon: TextureRect = TextureRect.new()
		picon.name = "PlaqueIcon"
		picon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ibay.add_child(picon)

		var plbl: Label = Label.new()
		plbl.name = "PlaqueLabel"
		plbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		plbl.clip_text = true
		plbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		face.add_child(plbl)

	var btn_w: float = maxf(btn.custom_minimum_size.x, btn.size.x)
	var btn_h: float = maxf(btn.custom_minimum_size.y, btn.size.y)
	if btn_w < 36.0:
		btn_w = 68.0
	if btn_h < 36.0:
		btn_h = 68.0

	var show_cap: bool = not final_cap.is_empty()
	var ibay_node: CenterContainer = face.get_node_or_null("IconBay") as CenterContainer
	var picon_node: TextureRect = ibay_node.get_node_or_null("PlaqueIcon") as TextureRect if ibay_node != null else null
	var plbl_node: Label = face.get_node_or_null("PlaqueLabel") as Label

	if ibay_node != null and picon_node != null:
		if tex != null:
			ibay_node.visible = true
			ibay_node.anchor_left = 0.09
			ibay_node.anchor_right = 0.91
			ibay_node.anchor_top = 0.08 if show_cap else 0.10
			ibay_node.anchor_bottom = 0.70 if show_cap else 0.90
			ibay_node.offset_left = 0.0
			ibay_node.offset_top = 0.0
			ibay_node.offset_right = 0.0
			ibay_node.offset_bottom = 0.0
			var max_bay_px: int = maxi(14, int(floorf(minf(btn_w * 0.72, btn_h * (0.52 if show_cap else 0.66)))))
			var safe_ic_px: int = clampi(icon_px, 14, max_bay_px)
			picon_node.texture = tex
			picon_node.custom_minimum_size = Vector2(float(safe_ic_px), float(safe_ic_px))
		else:
			ibay_node.visible = false
			picon_node.texture = null

	if plbl_node != null:
		if show_cap:
			plbl_node.visible = true
			plbl_node.anchor_left = 0.06
			plbl_node.anchor_right = 0.94
			plbl_node.anchor_top = 0.735 if tex != null else 0.12
			plbl_node.anchor_bottom = 0.955 if tex != null else 0.88
			plbl_node.offset_left = 0.0
			plbl_node.offset_top = 0.0
			plbl_node.offset_right = 0.0
			plbl_node.offset_bottom = 0.0
			plbl_node.text = final_cap
			UITheme.apply_display_font(plbl_node)
			var fnt: Font = plbl_node.get_theme_font("font")
			if fnt == null:
				fnt = ThemeDB.fallback_font
			var avail_w: float = maxf(30.0, btn_w * 0.84 - 2.0)
			var avail_h: float = maxf(11.0, btn_h * (0.215 if tex != null else 0.45))
			var target_fs: int = clampi(int(roundf(btn_h * (0.175 if tex != null else 0.22))), 10, 18)
			var fit_fs: int = target_fs
			if fnt != null:
				while fit_fs > 8:
					var str_sz: Vector2 = fnt.get_string_size(final_cap, HORIZONTAL_ALIGNMENT_CENTER, -1, fit_fs)
					if str_sz.x <= avail_w and float(fit_fs) <= avail_h + 1.5:
						break
					fit_fs -= 1
			plbl_node.add_theme_font_size_override("font_size", fit_fs)
			plbl_node.set_meta("fitted_font_size", fit_fs)
			plbl_node.add_theme_color_override("font_color", Color(0.99, 0.95, 0.80))
			plbl_node.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.98))
			plbl_node.add_theme_constant_override("outline_size", 2)
		else:
			plbl_node.visible = false
			plbl_node.text = ""



static func apply_plaque_button(
	btn: Button,
	tex: Texture2D,
	plaque_size: Vector2,
	text_fallback: String,
	tooltip: String = "",
	badge_text: String = "",
	highlight_color: Color = Color(0.0, 0.0, 0.0, 0.0),
	ui_scale: float = 1.0
) -> void:
	## Turns a broad landscape sculpted plaque icon into the button itself with ZERO outer button padding.
	## Optional compact corner badge (e.g. resource count, ★, 42%, ⚠, ▴/▾) overlays cleanly in the bottom-right corner.
	if btn == null:
		return
	if not tooltip.is_empty():
		btn.tooltip_text = tooltip
	btn.set_meta("plaque_highlighted", highlight_color.a > 0.05)
	var badge: PanelContainer = btn.get_node_or_null("PlaqueBadge") as PanelContainer
	if tex != null:
		btn.custom_minimum_size = plaque_size
		btn.icon = tex
		btn.expand_icon = true
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		btn.add_theme_constant_override("icon_max_width", int(roundf(plaque_size.x)))
		btn.add_theme_constant_override("h_separation", 0)
		btn.text = ""
		UITheme.style_frameless_plaque_button(btn, highlight_color)

		if not badge_text.is_empty():
			if badge == null:
				badge = PanelContainer.new()
				badge.name = "PlaqueBadge"
				badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
				badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
				badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
				badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
				var blbl: Label = Label.new()
				blbl.name = "BadgeLbl"
				blbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				blbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				badge.add_child(blbl)
				btn.add_child(badge)
			var bsb: StyleBoxFlat = StyleBoxFlat.new()
			var has_hi: bool = highlight_color.a > 0.05
			bsb.bg_color = highlight_color.darkened(0.48) if has_hi else Color(0.11, 0.075, 0.045, 0.94)
			bsb.bg_color.a = 0.95
			bsb.border_color = highlight_color.lightened(0.18) if has_hi else Color(0.86, 0.70, 0.34, 0.95)
			bsb.set_border_width_all(1)
			bsb.set_corner_radius_all(5)
			bsb.content_margin_left = 4
			bsb.content_margin_right = 4
			bsb.content_margin_top = 0
			bsb.content_margin_bottom = 1
			badge.add_theme_stylebox_override("panel", bsb)
			badge.offset_right = -2.0
			badge.offset_bottom = -1.0
			var bl: Label = badge.get_node_or_null("BadgeLbl") as Label
			if bl != null:
				bl.text = badge_text
				bl.add_theme_font_size_override("font_size", clampi(int(roundf(12.0 * ui_scale)), 10, 18))
				bl.add_theme_color_override("font_color", Color(1.0, 0.97, 0.84))
			badge.visible = true
		elif badge != null:
			badge.visible = false
	else:
		if badge != null:
			badge.visible = false
		btn.icon = null
		btn.expand_icon = false
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = text_fallback
		UITheme.clear_primary_button_style(btn)
		if highlight_color.a > 0.05:
			UITheme.style_primary_button(btn, highlight_color)


static func get_plaque_badge_text(btn: Button) -> String:
	if btn == null:
		return ""
	var badge: PanelContainer = btn.get_node_or_null("PlaqueBadge") as PanelContainer
	if badge != null and badge.visible:
		var bl: Label = badge.get_node_or_null("BadgeLbl") as Label
		if bl != null:
			return bl.text
	return btn.text


static func is_plaque_highlighted(btn: Button) -> bool:
	if btn == null:
		return false
	if btn.has_meta("plaque_highlighted"):
		return bool(btn.get_meta("plaque_highlighted"))
	return btn.has_theme_stylebox_override("normal")


func _load_icon_tex(icon_id: String) -> Texture2D:
	if _ruleset == null:
		return null
	for ext: String in [".png", ".webp"]:
		var rel: String = "icons/%s%s" % [icon_id, ext]
		var resolved: String = _ruleset.resolve_asset(rel)
		if resolved.is_empty():
			continue
		var tex: Texture2D = UnitSpriteLibrary._load_texture_from_path(resolved)
		if tex != null:
			return tex
	return null
