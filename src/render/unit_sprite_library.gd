class_name UnitSpriteLibrary
extends RefCounted
## Mod-overridable unit sprite & dynamic Nation Team-Color library for Modciv.
## Resolves hand-inked East-facing Idle & Attack sprites from Ruleset.asset_overrides:
##   units/<id>_idle.png (auto-flipped for West, or optional units/<id>_idle_west.png)
##   units/<id>_attack.png (auto-flipped for West, or optional units/<id>_attack_west.png)
##   units/<id>_idle_mask.png / units/<id>_attack_mask.png (optional smooth team-color mask)
## Gracefully returns empty for total conversions without PNG sprites so vector badges remain intact.

const TEAM_COLOR_SHADER_CODE: String = """
shader_type canvas_item;
uniform sampler2D mask_tex : filter_linear;
uniform vec4 team_color : source_color = vec4(0.16, 0.42, 0.90, 1.0);
uniform vec4 accent_color : source_color = vec4(0.10, 0.16, 0.28, 1.0);
uniform float has_mask = 0.0;
uniform float flash_amount = 0.0;

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	if (has_mask > 0.5 && base.a > 0.01) {
		float m = texture(mask_tex, UV).r;
		if (m > 0.02) {
			float lum = dot(base.rgb, vec3(0.30, 0.48, 0.22));
			float fold = clamp((lum - 0.14) / 0.56, 0.0, 1.0);
			float tc_lum = dot(team_color.rgb, vec3(0.299, 0.587, 0.114));
			vec3 shadow_col = mix(
				team_color.rgb * 0.38,
				mix(team_color.rgb * 0.62, accent_color.rgb * 0.55, 0.30),
				smoothstep(0.62, 0.92, tc_lum)
			);
			vec3 mid_col = team_color.rgb;
			vec3 hi_col = mix(
				mix(team_color.rgb, vec3(1.0), 0.42),
				mix(team_color.rgb + vec3(0.18), accent_color.rgb * 0.45 + vec3(0.28), 0.35),
				smoothstep(0.28, 0.08, tc_lum)
			);
			vec3 tinted = (fold < 0.55)
				? mix(shadow_col, mid_col, fold / 0.55)
				: mix(mid_col, hi_col, (fold - 0.55) / 0.45);
			base.rgb = mix(base.rgb, clamp(tinted, 0.0, 1.0), m);
		}
	}
	if (flash_amount > 0.001 && base.a > 0.01) {
		base.rgb = mix(base.rgb, vec3(1.0, 0.94, 0.80), clamp(flash_amount, 0.0, 0.85));
	}
	COLOR = base * COLOR;
}
"""

var _ruleset: Ruleset
var _tex_cache: Dictionary = {} # rel_path -> Texture2D (or null)
var _unit_sets: Dictionary = {} # type_id -> Dictionary
var _shader: Shader
var _material_cache: Dictionary = {} # key -> ShaderMaterial


func initialize(ruleset: Ruleset) -> void:
	clear_caches()
	_ruleset = ruleset
	if _ruleset == null:
		return
	if _shader == null:
		_shader = Shader.new()
		_shader.code = TEAM_COLOR_SHADER_CODE

	for uid_var: Variant in _ruleset.units.keys():
		var uid: String = str(uid_var)
		var udef: Dictionary = _ruleset.get_unit(uid)
		var sprite_key: String = str(udef.get("sprite_id", uid)).strip_edges()
		if sprite_key.is_empty():
			sprite_key = uid

		var idle_e: Texture2D = _load_unit_tex("units/%s_idle" % sprite_key)
		if idle_e == null:
			idle_e = _load_unit_tex("units/%s" % sprite_key)
		if idle_e == null:
			continue

		var atk_e: Texture2D = _load_unit_tex("units/%s_attack" % sprite_key)
		if atk_e == null:
			atk_e = idle_e

		var idle_w: Texture2D = _load_unit_tex("units/%s_idle_west" % sprite_key)
		var atk_w: Texture2D = _load_unit_tex("units/%s_attack_west" % sprite_key)

		var idle_mask_e: Texture2D = _load_unit_tex("units/%s_idle_mask" % sprite_key)
		var atk_mask_e: Texture2D = _load_unit_tex("units/%s_attack_mask" % sprite_key)
		if atk_mask_e == null:
			atk_mask_e = idle_mask_e
		var idle_mask_w: Texture2D = _load_unit_tex("units/%s_idle_west_mask" % sprite_key)
		var atk_mask_w: Texture2D = _load_unit_tex("units/%s_attack_west_mask" % sprite_key)

		_unit_sets[uid] = {
			"idle_east": idle_e,
			"attack_east": atk_e,
			"idle_west": idle_w,
			"attack_west": atk_w,
			"idle_mask_east": idle_mask_e,
			"attack_mask_east": atk_mask_e,
			"idle_mask_west": idle_mask_w,
			"attack_mask_west": atk_mask_w,
		}


func clear_caches() -> void:
	_tex_cache.clear()
	_unit_sets.clear()
	_material_cache.clear()


func has_unit_sprite(type_id: String) -> bool:
	return _unit_sets.has(type_id)


func get_loaded_unit_count() -> int:
	return _unit_sets.size()


func get_pose_data(type_id: String, pose: String, facing_west: bool) -> Dictionary:
	## Returns {"texture": Texture2D, "mask": Texture2D, "flip_h": bool} for East/West Idle or Attack.
	if not _unit_sets.has(type_id):
		return {}
	var uset: Dictionary = _unit_sets[type_id] as Dictionary
	var is_attack: bool = (pose == "attack")

	if facing_west:
		var custom_w: Texture2D = (uset["attack_west"] if is_attack else uset["idle_west"]) as Texture2D
		if custom_w != null:
			var custom_wm: Texture2D = (uset["attack_mask_west"] if is_attack else uset["idle_mask_west"]) as Texture2D
			return {"texture": custom_w, "mask": custom_wm, "flip_h": false}
		var base_e: Texture2D = (uset["attack_east"] if is_attack else uset["idle_east"]) as Texture2D
		var mask_e: Texture2D = (uset["attack_mask_east"] if is_attack else uset["idle_mask_east"]) as Texture2D
		return {"texture": base_e, "mask": mask_e, "flip_h": true}

	var tex_e: Texture2D = (uset["attack_east"] if is_attack else uset["idle_east"]) as Texture2D
	var m_e: Texture2D = (uset["attack_mask_east"] if is_attack else uset["idle_mask_east"]) as Texture2D
	return {"texture": tex_e, "mask": m_e, "flip_h": false}


func get_nation_material(nation_color: Color, mask_tex: Texture2D, accent_color: Color = Color(0.12, 0.16, 0.25)) -> ShaderMaterial:
	if _shader == null or mask_tex == null:
		return null
	var key: String = "%s|%s|%d" % [nation_color.to_html(false), accent_color.to_html(false), mask_tex.get_instance_id()]
	if _material_cache.has(key):
		return _material_cache[key] as ShaderMaterial
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("mask_tex", mask_tex)
	mat.set_shader_parameter("team_color", nation_color)
	mat.set_shader_parameter("accent_color", accent_color)
	mat.set_shader_parameter("has_mask", 1.0)
	mat.set_shader_parameter("flash_amount", 0.0)
	_material_cache[key] = mat
	return mat


func _load_unit_tex(base_rel_no_ext: String) -> Texture2D:
	for ext: String in [".png", ".webp"]:
		var rel: String = base_rel_no_ext + ext
		var resolved: String = _ruleset.resolve_asset(rel)
		if resolved.is_empty():
			continue
		if _tex_cache.has(resolved):
			return _tex_cache[resolved] as Texture2D
		var tex: Texture2D = _load_texture_from_path(resolved)
		_tex_cache[resolved] = tex
		if tex != null:
			return tex
	return null


static func _load_texture_from_path(path: String) -> Texture2D:
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is Texture2D:
			return loaded as Texture2D
	if FileAccess.file_exists(path):
		var img: Image = Image.new()
		if img.load(path) == OK:
			return ImageTexture.create_from_image(img)
	return null
