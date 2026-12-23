class_name SfxSynth
extends Node
## Rich offline 16-bit PCM acoustic & tactile synthesizer for Modciv Wave 2 audio.
## Generates 20 categorized event SFX, 3 seamless zoom-adaptive ambience loops, and 3 optional
## era music loops with zero external copyrighted assets, zero APK bloat, and instant offline playback.
## Serves as both the default audio engine and graceful fallback when a mod omits custom .ogg/.wav clips.

const SAMPLE_RATE: int = 22050

const SFX_IDS: Array[String] = [
	"tap",
	"move",
	"move_naval",
	"combat_melee",
	"combat_ranged",
	"combat_siege",
	"combat_cavalry",
	"coin",
	"found",
	"grow",
	"promotion",
	"tech",
	"policy",
	"war_horn",
	"first_contact",
	"wonder",
	"turn",
	"victory",
	"defeat",
	"error",
]

const AMBIENCE_IDS: Array[String] = [
	"ambience_atlas",
	"ambience_regional",
	"ambience_city",
]

const MUSIC_IDS: Array[String] = [
	"music_ancient",
	"music_medieval",
	"music_renaissance",
]

var muted: bool = false
var _player: AudioStreamPlayer
var _clips: Dictionary = {}


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.volume_db = -6.0
	add_child(_player)


func play(clip_name: String) -> void:
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null and not muted:
		ad.call("play_sfx", clip_name)
		return
	if muted or _player == null:
		return
	if DisplayServer.get_name() == "headless":
		return
	var stream: AudioStreamWAV = get_sfx_stream(clip_name)
	if stream == null:
		return
	_player.stream = stream
	_player.play()


func get_sfx_stream(clip_name: String) -> AudioStreamWAV:
	var key: String = resolve_alias(clip_name)
	if _clips.has(key):
		return _clips[key] as AudioStreamWAV
	var built: AudioStreamWAV = build_sfx_clip(key)
	if built != null:
		_clips[key] = built
	return built


func get_ambience_stream(amb_id: String) -> AudioStreamWAV:
	if _clips.has(amb_id):
		return _clips[amb_id] as AudioStreamWAV
	var built: AudioStreamWAV = build_ambience_loop(amb_id)
	if built != null:
		_clips[amb_id] = built
	return built


func get_music_stream(music_id: String) -> AudioStreamWAV:
	if _clips.has(music_id):
		return _clips[music_id] as AudioStreamWAV
	var built: AudioStreamWAV = build_music_loop(music_id)
	if built != null:
		_clips[music_id] = built
	return built


static func resolve_alias(clip_name: String) -> String:
	match clip_name:
		"combat":
			return "combat_melee"
		"melee":
			return "combat_melee"
		"ranged":
			return "combat_ranged"
		"siege":
			return "combat_siege"
		"cavalry":
			return "combat_cavalry"
		_:
			return clip_name


static func build_sfx_clip(clip_id: String) -> AudioStreamWAV:
	match resolve_alias(clip_id):
		"tap":
			# Crisp tactile stone/brass button click
			return _synth_layers(0.052, [
				{"kind": "tone", "f0": 780.0, "f1": 460.0, "amp": 0.24, "decay": 3.4, "harm2": 0.25},
				{"kind": "noise", "amp": 0.14, "decay": 6.0, "lp": 0.42},
			])
		"move":
			# Soft warm double-step march token
			return _synth_sequence(0.14, [
				{"t0": 0.0, "dur": 0.065, "f0": 210.0, "f1": 125.0, "amp": 0.24, "noise": 0.12, "lp": 0.18},
				{"t0": 0.065, "dur": 0.070, "f0": 245.0, "f1": 140.0, "amp": 0.20, "noise": 0.10, "lp": 0.20},
			])
		"move_naval":
			# Soft ocean hull splash & wooden oar stroke
			return _synth_layers(0.24, [
				{"kind": "noise", "amp": 0.28, "decay": 1.6, "lp": 0.22, "attack": 0.04},
				{"kind": "tone", "f0": 175.0, "f1": 115.0, "amp": 0.14, "decay": 2.2, "harm2": 0.2},
			])
		"combat_melee":
			# Steel sword clash (inharmonic metallic ring + shield impact thud)
			return _synth_layers(0.28, [
				{"kind": "metal", "f0": 1620.0, "f1": 2380.0, "f2": 3290.0, "amp": 0.26, "decay": 2.4},
				{"kind": "tone", "f0": 195.0, "f1": 62.0, "amp": 0.34, "decay": 3.2, "harm2": 0.3},
				{"kind": "noise", "amp": 0.26, "decay": 4.0, "lp": 0.55},
			])
		"combat_ranged":
			# Taut bowstring twang + arrow air whoosh
			return _synth_layers(0.24, [
				{"kind": "tone", "f0": 265.0, "f1": 168.0, "amp": 0.24, "decay": 2.8, "harm2": 0.40, "harm3": 0.18},
				{"kind": "noise", "amp": 0.26, "decay": 1.9, "lp": 0.48, "attack": 0.035},
			])
		"combat_siege":
			# Heavy cannon / catapult boom + deep sub-rumble
			return _synth_layers(0.42, [
				{"kind": "tone", "f0": 122.0, "f1": 36.0, "amp": 0.44, "decay": 1.7, "harm2": 0.28},
				{"kind": "noise", "amp": 0.38, "decay": 1.5, "lp": 0.16},
			])
		"combat_cavalry":
			# Rapid hoofbeats + steel charge impact
			return _synth_sequence(0.32, [
				{"t0": 0.0, "dur": 0.06, "f0": 165.0, "f1": 90.0, "amp": 0.24, "noise": 0.14, "lp": 0.22},
				{"t0": 0.075, "dur": 0.06, "f0": 180.0, "f1": 95.0, "amp": 0.28, "noise": 0.16, "lp": 0.24},
				{"t0": 0.15, "dur": 0.16, "f0": 240.0, "f1": 78.0, "amp": 0.34, "noise": 0.24, "lp": 0.45, "metal": 1880.0},
			])
		"coin":
			# Twin bright gold coin clink
			return _synth_arpeggio([2489.0, 3322.4], 0.055, 0.17, 0.22, true)
		"found":
			# Warm brass founding triad (C4 - G4 - C5)
			return _synth_arpeggio([261.63, 392.0, 523.25], 0.06, 0.34, 0.28, false)
		"grow":
			# Gentle ascending harp chime (C5 - E5 - G5)
			return _synth_arpeggio([523.25, 659.25, 783.99], 0.055, 0.22, 0.22, true)
		"promotion":
			# Shimmering rising brass/bell promotion fanfare (D4 - A4 - D5 - F#5)
			return _synth_arpeggio([293.66, 440.0, 587.33, 739.99], 0.06, 0.28, 0.26, true)
		"tech":
			# Illuminated discovery chime (E4 - B4 - E5 - G#5)
			return _synth_arpeggio([329.63, 493.88, 659.25, 830.61], 0.065, 0.30, 0.24, true)
		"policy":
			# Regal wax-seal cadence (G3 - D4 - B4)
			return _synth_arpeggio([196.0, 293.66, 493.88], 0.055, 0.28, 0.26, false)
		"war_horn":
			# Deep resonant low brass war horn swell (G2 -> D3)
			return _synth_horn(98.0, 146.83, 0.62, 0.34)
		"first_contact":
			# Mysterious resonant modal fifth chime (A3 - E4 - B4)
			return _synth_arpeggio([220.0, 329.63, 493.88], 0.09, 0.34, 0.24, true)
		"wonder":
			# Majestic World Wonder orchestral fanfare
			return _synth_arpeggio([261.63, 329.63, 392.0, 523.25, 659.25, 783.99], 0.075, 0.42, 0.28, true)
		"turn":
			# Crisp parchment page flip + soft wooden drum beat
			return _synth_layers(0.20, [
				{"kind": "noise", "amp": 0.22, "decay": 2.4, "lp": 0.58, "attack": 0.025},
				{"kind": "tone", "f0": 290.0, "f1": 392.0, "amp": 0.18, "decay": 2.2, "harm2": 0.25},
			])
		"victory":
			# Triumphant grand brass & bell chord progression
			return _synth_arpeggio([261.63, 392.0, 523.25, 659.25, 783.99, 1046.5], 0.08, 0.48, 0.30, true)
		"defeat":
			# Somber descending minor horn cadence (A3 -> G3 -> F3 -> E3)
			return _synth_arpeggio([220.0, 196.0, 174.61, 164.81], 0.13, 0.28, 0.26, false)
		"error":
			# Soft muted double-knock
			return _synth_sequence(0.14, [
				{"t0": 0.0, "dur": 0.055, "f0": 220.0, "f1": 165.0, "amp": 0.20, "noise": 0.04, "lp": 0.25},
				{"t0": 0.068, "dur": 0.065, "f0": 175.0, "f1": 130.0, "amp": 0.18, "noise": 0.04, "lp": 0.22},
			])
		_:
			return null


static func build_ambience_loop(amb_id: String) -> AudioStreamWAV:
	## Generates a seamless looping (zero-click) ambient soundscape for a semantic zoom tier.
	var dur: float = 3.2
	var count: int = int(SAMPLE_RATE * dur)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = amb_id.hash()
	var lp1: float = 0.0
	var lp2: float = 0.0

	for i: int in range(count):
		var frac: float = float(i) / float(count)
		var t_sec: float = float(i) / float(SAMPLE_RATE)
		var wn: float = rng.randf_range(-1.0, 1.0)
		var sig: float = 0.0
		if amb_id == "ambience_atlas":
			# High-altitude sweeping ocean & sea breeze
			lp1 += (wn - lp1) * 0.045
			lp2 += (lp1 - lp2) * 0.045
			var swell: float = 0.55 + 0.45 * sin(frac * TAU)
			sig = lp2 * 0.34 * swell + sin(t_sec * TAU * 73.42) * 0.025 * swell
		elif amb_id == "ambience_city":
			# Cozy warm town hearth & distant anvil/murmur
			lp1 += (wn - lp1) * 0.09
			lp2 += (lp1 - lp2) * 0.06
			var warmth: float = 0.72 + 0.28 * sin(frac * TAU * 2.0)
			var crackle: float = (rng.randf_range(-1.0, 1.0) * 0.18) if rng.randf() < 0.0028 else 0.0
			sig = lp2 * 0.24 * warmth + crackle + sin(t_sec * TAU * 110.0) * 0.022
		else:
			# Regional pastoral gentle meadow breeze + subtle harmonic air
			lp1 += (wn - lp1) * 0.065
			lp2 += (lp1 - lp2) * 0.055
			var breeze: float = 0.60 + 0.40 * sin(frac * TAU)
			# Soft distant pastoral chirp envelope around 35% of the loop
			var chirp_d: float = absf(frac - 0.35)
			var chirp: float = 0.0
			if chirp_d < 0.025:
				var ce: float = cos((chirp_d / 0.025) * PI * 0.5)
				chirp = sin(t_sec * TAU * (1320.0 + sin(frac * TAU * 12.0) * 140.0)) * 0.028 * ce
			sig = lp2 * 0.22 * breeze + chirp
		buf[i] = sig

	# Seamless crossfade at loop boundaries (12% overlap) to guarantee zero click
	return _finalize_loop_wav(buf, int(float(count) * 0.10))


static func build_music_loop(music_id: String) -> AudioStreamWAV:
	## Generates a warm, gentle, seamless acoustic-style modal loop (harp/lute + soft pad).
	var dur: float = 6.4
	var count: int = int(SAMPLE_RATE * dur)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)

	# 8-step modal arpeggio & drone per era (exact harmonic multiples so loop wraps cleanly!)
	var drone_f: float = 146.83 # D3
	var fifth_f: float = 220.0  # A3
	var notes: Array[float] = [293.66, 349.23, 440.0, 392.0, 329.63, 440.0, 392.0, 349.23] # Dorian Ancient
	if music_id == "music_medieval":
		drone_f = 130.81 # C3
		fifth_f = 196.0  # G3
		notes = [261.63, 311.13, 392.0, 349.23, 311.13, 392.0, 466.16, 392.0] # Aeolian Medieval
	elif music_id == "music_renaissance":
		drone_f = 164.81 # E3
		fifth_f = 246.94 # B3
		notes = [329.63, 415.30, 493.88, 659.25, 554.37, 493.88, 415.30, 493.88] # Bright Chamber Renaissance

	var step_len: float = dur / float(notes.size())
	for i: int in range(count):
		var t_sec: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(count)
		# Gentle warm bowed drone pad
		var pad_sw: float = 0.72 + 0.28 * sin(frac * TAU)
		var pad: float = (sin(TAU * drone_f * t_sec) * 0.08 + sin(TAU * fifth_f * t_sec) * 0.055) * pad_sw

		# Plucked acoustic harp/lute note with natural harmonic decay
		var step_idx: int = mini(notes.size() - 1, int(t_sec / step_len))
		var local_t: float = t_sec - float(step_idx) * step_len
		var nf: float = notes[step_idx]
		var pluck_env: float = minf(1.0, local_t / 0.018) * exp(-local_t * 3.4)
		var pluck: float = (
			sin(TAU * nf * local_t) * 0.65
			+ sin(TAU * nf * 2.0 * local_t) * 0.24 * exp(-local_t * 2.5)
			+ sin(TAU * nf * 3.0 * local_t) * 0.11 * exp(-local_t * 5.0)
		) * 0.14 * pluck_env

		buf[i] = pad + pluck

	return _finalize_loop_wav(buf, int(float(count) * 0.08))


static func _synth_layers(duration: float, layers: Array) -> AudioStreamWAV:
	var count: int = maxi(1, int(SAMPLE_RATE * duration))
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(count * 2)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1337 + count
	var lp_states: Array[float] = []
	var phases: Array[float] = []
	for _l: Variant in layers:
		lp_states.append(0.0)
		phases.append(0.0)

	for i: int in range(count):
		var t: float = float(i) / float(count)
		var t_sec: float = float(i) / float(SAMPLE_RATE)
		var sum: float = 0.0
		for li: int in range(layers.size()):
			var layer: Dictionary = layers[li] as Dictionary
			var kind: String = str(layer.get("kind", "tone"))
			var amp: float = float(layer.get("amp", 0.25))
			var decay: float = float(layer.get("decay", 2.0))
			var attack: float = float(layer.get("attack", 0.008))
			var att_e: float = minf(1.0, t_sec / maxf(0.001, attack))
			var env: float = att_e * pow(maxf(0.0, 1.0 - t), decay)
			if kind == "noise":
				var raw: float = rng.randf_range(-1.0, 1.0)
				var alpha: float = clampf(float(layer.get("lp", 0.35)), 0.02, 1.0)
				lp_states[li] = lp_states[li] + (raw - lp_states[li]) * alpha
				sum += lp_states[li] * amp * env
			elif kind == "metal":
				var f0: float = float(layer.get("f0", 1600.0))
				var f1: float = float(layer.get("f1", 2350.0))
				var f2: float = float(layer.get("f2", 3310.0))
				var m: float = (
					sin(TAU * f0 * t_sec) * 0.45
					+ sin(TAU * f1 * t_sec) * 0.35
					+ sin(TAU * f2 * t_sec) * 0.20
				)
				sum += m * amp * env
			else:
				var f0: float = float(layer.get("f0", 440.0))
				var f1: float = float(layer.get("f1", f0))
				var freq: float = lerpf(f0, f1, t)
				phases[li] = phases[li] + TAU * freq / float(SAMPLE_RATE)
				var ph: float = phases[li]
				var s: float = sin(ph)
				var h2: float = float(layer.get("harm2", 0.0))
				var h3: float = float(layer.get("harm3", 0.0))
				if h2 > 0.0:
					s += sin(ph * 2.0) * h2
				if h3 > 0.0:
					s += sin(ph * 3.0) * h3
				sum += s * amp * env
		pcm.encode_s16(i * 2, clampi(int(clampf(sum, -0.98, 0.98) * 32767.0), -32768, 32767))
	return _wrap_wav(pcm, false)


static func _synth_sequence(total_dur: float, hits: Array) -> AudioStreamWAV:
	var count: int = maxi(1, int(SAMPLE_RATE * total_dur))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4242 + count

	for h_v: Variant in hits:
		var h: Dictionary = h_v as Dictionary
		var start_i: int = int(float(h.get("t0", 0.0)) * float(SAMPLE_RATE))
		var h_len: int = maxi(1, int(float(h.get("dur", 0.06)) * float(SAMPLE_RATE)))
		var f0: float = float(h.get("f0", 200.0))
		var f1: float = float(h.get("f1", 100.0))
		var amp: float = float(h.get("amp", 0.24))
		var n_amp: float = float(h.get("noise", 0.0))
		var lp_a: float = clampf(float(h.get("lp", 0.25)), 0.02, 1.0)
		var metal_f: float = float(h.get("metal", 0.0))
		var lp: float = 0.0
		var ph: float = 0.0
		for j: int in range(h_len):
			var idx: int = start_i + j
			if idx >= count:
				break
			var u: float = float(j) / float(h_len)
			var env: float = minf(1.0, u * 24.0) * pow(maxf(0.0, 1.0 - u), 2.4)
			ph += TAU * lerpf(f0, f1, u) / float(SAMPLE_RATE)
			var s: float = sin(ph) * amp * env
			if n_amp > 0.0:
				lp += (rng.randf_range(-1.0, 1.0) - lp) * lp_a
				s += lp * n_amp * env
			if metal_f > 0.0:
				var ts: float = float(j) / float(SAMPLE_RATE)
				s += (sin(TAU * metal_f * ts) * 0.6 + sin(TAU * metal_f * 1.47 * ts) * 0.4) * 0.16 * env
			buf[idx] += s

	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(count * 2)
	for i: int in range(count):
		pcm.encode_s16(i * 2, clampi(int(clampf(buf[i], -0.98, 0.98) * 32767.0), -32768, 32767))
	return _wrap_wav(pcm, false)


static func _synth_arpeggio(freqs: Array[float], step_sec: float, note_dur: float, amp: float, bright_bell: bool) -> AudioStreamWAV:
	var total_dur: float = float(maxi(0, freqs.size() - 1)) * step_sec + note_dur
	var count: int = maxi(1, int(SAMPLE_RATE * total_dur))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)

	for ni: int in range(freqs.size()):
		var f: float = freqs[ni]
		var start_i: int = int(float(ni) * step_sec * float(SAMPLE_RATE))
		var n_len: int = maxi(1, int(note_dur * float(SAMPLE_RATE)))
		for j: int in range(n_len):
			var idx: int = start_i + j
			if idx >= count:
				break
			var lt: float = float(j) / float(SAMPLE_RATE)
			var u: float = float(j) / float(n_len)
			var env: float = minf(1.0, lt / 0.012) * pow(maxf(0.0, 1.0 - u), 1.8 if bright_bell else 1.4)
			var s: float = sin(TAU * f * lt) * 0.64
			if bright_bell:
				s += sin(TAU * f * 2.0 * lt) * 0.26 * exp(-lt * 4.0)
				s += sin(TAU * f * 3.0 * lt) * 0.10 * exp(-lt * 7.0)
			else:
				# Warm brass harmonics
				s += sin(TAU * f * 2.0 * lt) * 0.28
				s += sin(TAU * f * 3.0 * lt) * 0.14 * exp(-lt * 2.0)
			buf[idx] += s * amp * env * (0.82 / sqrt(maxf(1.0, float(freqs.size()) * 0.45)))

	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(count * 2)
	for i: int in range(count):
		pcm.encode_s16(i * 2, clampi(int(clampf(buf[i], -0.98, 0.98) * 32767.0), -32768, 32767))
	return _wrap_wav(pcm, false)


static func _synth_horn(f_start: float, f_end: float, duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(1, int(SAMPLE_RATE * duration))
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(count * 2)
	var ph: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var f: float = lerpf(f_start, f_end, clampf(t * 2.2, 0.0, 1.0))
		ph += TAU * f / float(SAMPLE_RATE)
		var swell: float = minf(1.0, t / 0.16) * pow(maxf(0.0, 1.0 - maxf(0.0, t - 0.55) / 0.45), 1.4)
		var sig: float = (
			sin(ph) * 0.50
			+ sin(ph * 2.0) * 0.28
			+ sin(ph * 3.0) * 0.15
			+ sin(ph * 4.0) * 0.07
		) * amp * swell
		pcm.encode_s16(i * 2, clampi(int(clampf(sig, -0.98, 0.98) * 32767.0), -32768, 32767))
	return _wrap_wav(pcm, false)


static func _finalize_loop_wav(buf: PackedFloat32Array, xfade_samples: int) -> AudioStreamWAV:
	var n: int = buf.size()
	var xf: int = clampi(xfade_samples, 16, n / 4)
	var out_n: int = n - xf
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(out_n * 2)
	for i: int in range(out_n):
		var s: float = buf[i]
		if i < xf:
			var w: float = float(i) / float(xf)
			s = buf[i] * w + buf[out_n + i] * (1.0 - w)
		pcm.encode_s16(i * 2, clampi(int(clampf(s, -0.95, 0.95) * 32767.0), -32768, 32767))
	return _wrap_wav(pcm, true)


static func _wrap_wav(pcm: PackedByteArray, loop: bool = false) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = pcm.size() / 2
	return wav
