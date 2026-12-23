extends Node
## Global Autoload AudioDirector for Modciv Wave 2 Audio & Atmosphere:
## - 4 independent AudioServer buses: Master, SFX, Ambience, Music
## - 6-voice polyphonic SFX pool with per-clip cooldown rate-limiting
## - Zoom-adaptive ambient soundscape crossfading (Atlas <-> Regional <-> City)
## - Optional era-adaptive acoustic music loops (muted by default on first launch)
## - 100% mod-overridable via mods/<mod>/assets/audio/<id>.ogg|.wav with SfxSynth fallback
## - Clean Android lifecycle pause/resume muting

const SFX_POOL_SIZE: int = 6
const SFX_MIN_INTERVAL_MSEC: int = 38

var _synth: SfxSynth
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _last_play_msec: Dictionary = {} # clip_id -> int
var _mod_overrides: Dictionary = {} # audio_id -> AudioStream

var _amb_players: Dictionary = {} # tier ("atlas"|"regional"|"city") -> AudioStreamPlayer
var _amb_weights: Dictionary = {"atlas": 0.0, "regional": 1.0, "city": 0.0}
var _target_amb_tier: String = "regional"
var _amb_active: bool = false

var _music_player: AudioStreamPlayer
var _current_music_id: String = ""
var _current_era: String = "ancient"

var _app_paused: bool = false
var _bus_volumes: Dictionary = {
	"Master": 0.85,
	"SFX": 0.85,
	"Ambience": 0.45,
	"Music": 0.0,
}
var last_played_sfx: String = ""
var sfx_play_count: int = 0


func _ready() -> void:
	_ensure_audio_buses()
	_synth = SfxSynth.new()
	add_child(_synth)

	for i: int in range(SFX_POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "SfxVoice_%d" % i
		p.bus = _safe_bus_name("SFX")
		add_child(p)
		_sfx_pool.append(p)

	for tier: String in ["atlas", "regional", "city"]:
		var ap: AudioStreamPlayer = AudioStreamPlayer.new()
		ap.name = "Ambience_%s" % tier
		ap.bus = _safe_bus_name("Ambience")
		ap.volume_db = -80.0
		add_child(ap)
		_amb_players[tier] = ap

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "EraMusic"
	_music_player.bus = _safe_bus_name("Music")
	_music_player.volume_db = -6.0
	add_child(_music_player)

	sync_from_settings()
	var app_state: Node = get_node_or_null("/root/AppState")
	if app_state != null and app_state.get("ruleset") != null:
		reload_mod_audio(app_state.get("ruleset") as Ruleset)


func _ensure_audio_buses() -> void:
	for bname: String in ["SFX", "Ambience", "Music"]:
		if AudioServer.get_bus_index(bname) == -1:
			var idx: int = AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bname)
			AudioServer.set_bus_send(idx, "Master")


static func _safe_bus_name(bname: String) -> StringName:
	return StringName(bname) if AudioServer.get_bus_index(bname) >= 0 else &"Master"


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			set_app_paused(true)
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			set_app_paused(false)


func set_app_paused(paused: bool) -> void:
	_app_paused = paused
	_apply_bus_volumes()


func is_app_paused() -> bool:
	return _app_paused


func sync_from_settings() -> void:
	var app_state: Node = get_node_or_null("/root/AppState")
	if app_state != null:
		_bus_volumes["Master"] = clampf(float(app_state.call("get_setting", "master_volume", 0.85)), 0.0, 1.0)
		var sfx_on: bool = bool(app_state.call("get_setting", "sfx_enabled", true))
		var sfx_v: float = clampf(float(app_state.call("get_setting", "sfx_volume", 0.85)), 0.0, 1.0)
		_bus_volumes["SFX"] = sfx_v if sfx_on else 0.0
		_bus_volumes["Ambience"] = clampf(float(app_state.call("get_setting", "ambience_volume", 0.45)), 0.0, 1.0)
		_bus_volumes["Music"] = clampf(float(app_state.call("get_setting", "music_volume", 0.0)), 0.0, 1.0)
	_apply_bus_volumes()
	_sync_music_playback()
	_sync_ambience_playback()


func _apply_bus_volumes() -> void:
	for bname: String in ["Master", "SFX", "Ambience", "Music"]:
		var idx: int = AudioServer.get_bus_index(bname)
		if idx < 0:
			continue
		var vol: float = float(_bus_volumes.get(bname, 0.85))
		var effective_mute: bool = _app_paused or vol <= 0.001
		AudioServer.set_bus_mute(idx, effective_mute)
		if not effective_mute:
			AudioServer.set_bus_volume_db(idx, linear_to_db(vol))


func get_bus_volumes() -> Dictionary:
	return _bus_volumes.duplicate()


func get_available_sfx_ids() -> Array[String]:
	return SfxSynth.SFX_IDS.duplicate()


func reload_mod_audio(ruleset: Ruleset) -> void:
	_mod_overrides.clear()
	if ruleset == null:
		return
	var all_ids: Array[String] = []
	all_ids.append_array(SfxSynth.SFX_IDS)
	all_ids.append_array(SfxSynth.AMBIENCE_IDS)
	all_ids.append_array(SfxSynth.MUSIC_IDS)
	for aid: String in all_ids:
		for ext: String in [".ogg", ".wav"]:
			var resolved: String = ruleset.resolve_asset("audio/%s%s" % [aid, ext])
			if resolved.is_empty():
				continue
			var stream: AudioStream = _load_mod_audio_file(resolved)
			if stream != null:
				_mod_overrides[aid] = stream
				break


static func _load_mod_audio_file(path: String) -> AudioStream:
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is AudioStream:
			return res as AudioStream
	if not FileAccess.file_exists(path):
		return null
	var ext: String = path.get_extension().to_lower()
	if ext == "ogg":
		return AudioStreamOggVorbis.load_from_file(path)
	return null


func play_sfx(clip_name: String, pitch_jitter: float = 0.03) -> bool:
	var key: String = SfxSynth.resolve_alias(clip_name)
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

	var stream: AudioStream = _mod_overrides.get(key, null) as AudioStream
	if stream == null and _synth != null:
		stream = _synth.get_sfx_stream(key)
	if stream == null or _sfx_pool.is_empty():
		return false

	var voice: AudioStreamPlayer = _sfx_pool[_sfx_cursor % _sfx_pool.size()]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_pool.size()
	voice.stream = stream
	voice.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter) if pitch_jitter > 0.0 else 1.0
	voice.play()
	return true


func play_combat_sfx(unit_type_id: String, is_ranged: bool, ruleset: Ruleset = null) -> bool:
	var tid: String = unit_type_id.to_lower()
	var ucls: String = ""
	if ruleset != null:
		var udef: Dictionary = ruleset.get_unit(unit_type_id)
		var tags: Array = udef.get("tags", []) as Array
		if tags.has("siege"):
			ucls = "siege"
		elif tags.has("cavalry"):
			ucls = "cavalry"
	if ucls == "siege" or tid.find("catapult") >= 0 or tid.find("trebuchet") >= 0 or tid.find("cannon") >= 0 or tid.find("mortar") >= 0:
		return play_sfx("combat_siege", 0.04)
	if is_ranged:
		return play_sfx("combat_ranged", 0.04)
	if ucls == "cavalry" or tid.find("horse") >= 0 or tid.find("knight") >= 0 or tid.find("lancer") >= 0 or tid.find("keshik") >= 0:
		return play_sfx("combat_cavalry", 0.04)
	return play_sfx("combat_melee", 0.05)


func set_in_match_ambience(active: bool) -> void:
	_amb_active = active
	_sync_ambience_playback()


func set_zoom_tier(tier: String) -> void:
	match tier:
		"atlas":
			_target_amb_tier = "atlas"
		"city":
			_target_amb_tier = "city"
		_:
			_target_amb_tier = "regional"


func get_target_ambience_tier() -> String:
	return _target_amb_tier


func set_era(era_id: String) -> void:
	var norm: String = era_id.to_lower()
	if norm == _current_era and not _current_music_id.is_empty():
		return
	_current_era = norm
	_sync_music_playback()


static func resolve_era_music_id(era_id: String) -> String:
	var e: String = era_id.to_lower()
	if e.find("medieval") >= 0 or e.find("feudal") >= 0 or e.find("colon") >= 0:
		return "music_medieval"
	if e.find("renaissance") >= 0 or e.find("industrial") >= 0 or e.find("modern") >= 0 or e.find("stellar") >= 0 or e.find("galactic") >= 0:
		return "music_renaissance"
	return "music_ancient"


func _sync_ambience_playback() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var should_run: bool = _amb_active and not _app_paused and float(_bus_volumes["Master"]) > 0.001 and float(_bus_volumes["Ambience"]) > 0.001
	for tier: String in ["atlas", "regional", "city"]:
		var ap: AudioStreamPlayer = _amb_players.get(tier, null) as AudioStreamPlayer
		if ap == null:
			continue
		if not should_run:
			if ap.playing:
				ap.stop()
			continue
		var amb_id: String = "ambience_" + tier
		if ap.stream == null:
			var strm: AudioStream = _mod_overrides.get(amb_id, null) as AudioStream
			if strm == null and _synth != null:
				strm = _synth.get_ambience_stream(amb_id)
			ap.stream = strm
		if ap.stream != null and not ap.playing:
			ap.play()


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
		var strm: AudioStream = _mod_overrides.get(target_id, null) as AudioStream
		if strm == null and _synth != null:
			strm = _synth.get_music_stream(target_id)
		_music_player.stream = strm
		_current_music_id = target_id
	if _music_player.stream != null and not _music_player.playing:
		_music_player.play()


func _process(delta: float) -> void:
	if not _amb_active or DisplayServer.get_name() == "headless":
		return
	if float(_bus_volumes["Ambience"]) <= 0.001:
		return
	for tier: String in ["atlas", "regional", "city"]:
		var target_w: float = 1.0 if tier == _target_amb_tier else 0.0
		var cur_w: float = float(_amb_weights.get(tier, 0.0))
		var nxt_w: float = move_toward(cur_w, target_w, delta * 1.4)
		_amb_weights[tier] = nxt_w
		var ap: AudioStreamPlayer = _amb_players.get(tier, null) as AudioStreamPlayer
		if ap != null:
			ap.volume_db = linear_to_db(maxf(0.0001, nxt_w * 0.48))
