extends Node
## Global Autoload AudioDirector for Modciv v0.2.15-alpha:
## - Plays Option B Grand Imperial Orchestra music on Main Menu & across game Eras (seamless stereo OGG loops)
## - Plays ONLY Option D's City Founded bell/drum chime ("found.ogg"); all other SFX & map ambience are removed
## - 4 AudioServer buses (Master, SFX, Ambience, Music) with clean Android pause/resume muting
## - 100% mod-overridable via mods/<mod>/assets/audio/<id>.ogg|.wav with base_empire OGG fallback

const SFX_POOL_SIZE: int = 4
const SFX_MIN_INTERVAL_MSEC: int = 80
const ENABLED_SFX_IDS: Array[String] = ["found"]
const MUSIC_IDS: Array[String] = [
	"music_menu",
	"music_ancient",
	"music_medieval",
	"music_renaissance",
]
const BASE_AUDIO_DIR: String = "res://mods/base_empire/assets/audio"

var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _last_play_msec: Dictionary = {} # clip_id -> int
var _mod_overrides: Dictionary = {} # audio_id -> AudioStream
var _base_fallbacks: Dictionary = {} # audio_id -> AudioStream

var _music_player: AudioStreamPlayer
var _current_music_id: String = ""
var _current_era: String = "menu"

var _app_paused: bool = false
var _bus_volumes: Dictionary = {
	"Master": 0.85,
	"SFX": 0.85,
	"Ambience": 0.0,
	"Music": 0.65,
}
var last_played_sfx: String = ""
var sfx_play_count: int = 0


func _ready() -> void:
	_ensure_audio_buses()
	_load_base_audio_fallbacks()

	for i: int in range(SFX_POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "SfxVoice_%d" % i
		p.bus = _safe_bus_name("SFX")
		add_child(p)
		_sfx_pool.append(p)

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "EraMusic"
	_music_player.bus = _safe_bus_name("Music")
	_music_player.volume_db = -3.0
	add_child(_music_player)

	sync_from_settings()
	var app_state: Node = get_node_or_null("/root/AppState")
	if app_state != null and app_state.get("ruleset") != null:
		reload_mod_audio(app_state.get("ruleset") as Ruleset)
	_sync_music_playback()


func _ensure_audio_buses() -> void:
	for bname: String in ["SFX", "Ambience", "Music"]:
		if AudioServer.get_bus_index(bname) == -1:
			var idx: int = AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bname)
			AudioServer.set_bus_send(idx, "Master")


static func _safe_bus_name(bname: String) -> StringName:
	return StringName(bname) if AudioServer.get_bus_index(bname) >= 0 else &"Master"


func _load_base_audio_fallbacks() -> void:
	_base_fallbacks.clear()
	for sid: String in ENABLED_SFX_IDS:
		var st: AudioStream = _load_mod_audio_file(BASE_AUDIO_DIR.path_join(sid + ".ogg"), false)
		if st != null:
			_base_fallbacks[sid] = st
	for mid: String in MUSIC_IDS:
		var mt: AudioStream = _load_mod_audio_file(BASE_AUDIO_DIR.path_join(mid + ".ogg"), true)
		if mt != null:
			_base_fallbacks[mid] = mt


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			set_app_paused(true)
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			set_app_paused(false)


func set_app_paused(paused: bool) -> void:
	_app_paused = paused
	_apply_bus_volumes()
	_sync_music_playback()


func is_app_paused() -> bool:
	return _app_paused


func sync_from_settings() -> void:
	var app_state: Node = get_node_or_null("/root/AppState")
	if app_state != null:
		_bus_volumes["Master"] = clampf(float(app_state.call("get_setting", "master_volume", 0.85)), 0.0, 1.0)
		var sfx_on: bool = bool(app_state.call("get_setting", "sfx_enabled", true))
		var sfx_v: float = clampf(float(app_state.call("get_setting", "sfx_volume", 0.85)), 0.0, 1.0)
		_bus_volumes["SFX"] = sfx_v if sfx_on else 0.0
		_bus_volumes["Ambience"] = 0.0
		_bus_volumes["Music"] = clampf(float(app_state.call("get_setting", "music_volume", 0.65)), 0.0, 1.0)
	_apply_bus_volumes()
	_sync_music_playback()


func _apply_bus_volumes() -> void:
	for bname: String in ["Master", "SFX", "Ambience", "Music"]:
		var idx: int = AudioServer.get_bus_index(bname)
		if idx < 0:
			continue
		var vol: float = float(_bus_volumes.get(bname, 0.85))
		var should_mute: bool = _app_paused or vol <= 0.001
		AudioServer.set_bus_mute(idx, should_mute)
		if not should_mute:
			AudioServer.set_bus_volume_db(idx, linear_to_db(vol))


func get_bus_volumes() -> Dictionary:
	return _bus_volumes.duplicate()


func get_available_sfx_ids() -> Array[String]:
	return ENABLED_SFX_IDS.duplicate()


func get_loaded_audio_ids() -> Array[String]:
	var ids: Array[String] = []
	for k: Variant in _base_fallbacks.keys():
		ids.append(str(k))
	for k2: Variant in _mod_overrides.keys():
		var s2: String = str(k2)
		if not ids.has(s2):
			ids.append(s2)
	ids.sort()
	return ids


func get_stream_for_id(audio_id: String) -> AudioStream:
	if _mod_overrides.has(audio_id):
		return _mod_overrides[audio_id] as AudioStream
	if _base_fallbacks.has(audio_id):
		return _base_fallbacks[audio_id] as AudioStream
	return null


func reload_mod_audio(ruleset: Ruleset) -> void:
	_mod_overrides.clear()
	if ruleset == null:
		return
	for sid: String in ENABLED_SFX_IDS:
		for ext: String in [".ogg", ".wav"]:
			var resolved: String = ruleset.resolve_asset("audio/%s%s" % [sid, ext])
			if resolved.is_empty():
				continue
			var stream: AudioStream = _load_mod_audio_file(resolved, false)
			if stream != null:
				_mod_overrides[sid] = stream
				break
	for mid: String in MUSIC_IDS:
		for ext: String in [".ogg", ".wav"]:
			var resolved_m: String = ruleset.resolve_asset("audio/%s%s" % [mid, ext])
			if resolved_m.is_empty():
				continue
			var stream_m: AudioStream = _load_mod_audio_file(resolved_m, true)
			if stream_m != null:
				_mod_overrides[mid] = stream_m
				break
	_current_music_id = ""
	_sync_music_playback()


static func _load_mod_audio_file(path: String, should_loop: bool = false) -> AudioStream:
	var stream: AudioStream = null
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is AudioStream:
			stream = res as AudioStream
	elif FileAccess.file_exists(path):
		var ext: String = path.get_extension().to_lower()
		if ext == "ogg":
			stream = AudioStreamOggVorbis.load_from_file(path)
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = should_loop
	return stream


func play_sfx(clip_name: String, _pitch_jitter: float = 0.0) -> bool:
	## Only plays the curated City Founded chime ("found"); all other SFX are intentionally silenced.
	var key: String = SfxSynth.resolve_alias(clip_name)
	if not ENABLED_SFX_IDS.has(key):
		return false
	var now_ms: int = Time.get_ticks_msec()
	var prev_ms: int = int(_last_play_msec.get(key, -10000))
	if now_ms - prev_ms < SFX_MIN_INTERVAL_MSEC:
		return false
	_last_play_msec[key] = now_ms
	last_played_sfx = key
	sfx_play_count += 1

	if _app_paused or float(_bus_volumes["Master"]) <= 0.001 or float(_bus_volumes["SFX"]) <= 0.001:
		return false
	if DisplayServer.get_name() == "headless":
		return true

	var stream: AudioStream = get_stream_for_id(key)
	if stream == null or _sfx_pool.is_empty():
		return false

	var voice: AudioStreamPlayer = _sfx_pool[_sfx_cursor % _sfx_pool.size()]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_pool.size()
	voice.stream = stream
	voice.pitch_scale = 1.0
	voice.volume_db = -2.0
	voice.play()
	return true


func play_combat_sfx(_unit_type_id: String, _is_ranged: bool, _ruleset: Ruleset = null) -> bool:
	# Combat SFX intentionally silenced per player preference
	return false


func set_ambience_active(_active: bool) -> void:
	# Map ambience intentionally silenced per player preference
	pass


func set_in_match_ambience(_active: bool) -> void:
	# Compatibility no-op: map ambience intentionally silenced in v0.2.15
	pass


func set_zoom_tier(_tier: String) -> void:
	# Map ambience intentionally silenced per player preference
	pass


func set_era(era_id: String) -> void:
	var norm: String = era_id.to_lower()
	if norm.is_empty():
		norm = "menu"
	if norm == _current_era and not _current_music_id.is_empty() and _music_player != null and _music_player.playing:
		return
	_current_era = norm
	_sync_music_playback()


func get_current_era() -> String:
	return _current_era


func get_current_music_id() -> String:
	return resolve_era_music_id(_current_era)


static func resolve_era_music_id(era_id: String) -> String:
	var e: String = era_id.to_lower()
	if e == "menu" or e == "main_menu" or e == "title":
		return "music_menu"
	if e.find("medieval") >= 0 or e.find("feudal") >= 0 or e.find("colon") >= 0:
		return "music_medieval"
	if e.find("renaissance") >= 0 or e.find("industrial") >= 0 or e.find("modern") >= 0 or e.find("stellar") >= 0 or e.find("galactic") >= 0:
		return "music_renaissance"
	return "music_ancient"


func _sync_music_playback() -> void:
	if _music_player == null or DisplayServer.get_name() == "headless":
		return
	var should_play: bool = not _app_paused and float(_bus_volumes["Master"]) > 0.001 and float(_bus_volumes["Music"]) > 0.001
	if not should_play:
		if _music_player.playing:
			_music_player.stop()
		return
	var target_id: String = resolve_era_music_id(_current_era)
	if _current_music_id != target_id or _music_player.stream == null:
		var strm: AudioStream = get_stream_for_id(target_id)
		_music_player.stream = strm
		_current_music_id = target_id
	if _music_player.stream != null and not _music_player.playing:
		_music_player.play()
