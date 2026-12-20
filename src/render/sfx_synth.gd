class_name SfxSynth
extends Node
## Lightweight procedural 16-bit PCM SFX synthesizer for Pre-Alpha feedback.
## Zero external audio files required; works offline on Android, Desktop, and Web.

const SAMPLE_RATE: int = 22050

var muted: bool = false
var _player: AudioStreamPlayer
var _clips: Dictionary = {}


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.volume_db = -8.0
	add_child(_player)
	_clips["tap"] = _make_tone(540.0, 660.0, 0.055, 0.22)
	_clips["move"] = _make_tone(320.0, 440.0, 0.09, 0.25)
	_clips["combat"] = _make_noise_burst(180.0, 0.16, 0.35)
	_clips["found"] = _make_chord([392.0, 493.88, 587.33], 0.26, 0.28)
	_clips["turn"] = _make_chord([330.0, 440.0], 0.14, 0.22)
	_clips["victory"] = _make_chord([523.25, 659.25, 783.99, 1046.5], 0.42, 0.30)


func play(clip_name: String) -> void:
	if muted or _player == null or not _clips.has(clip_name):
		return
	if DisplayServer.get_name() == "headless":
		return
	_player.stream = _clips[clip_name] as AudioStreamWAV
	_player.play()


static func _make_tone(freq_start: float, freq_end: float, duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(1, int(SAMPLE_RATE * duration))
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(count * 2)
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(freq_start, freq_end, t)
		var env: float = (1.0 - t) * minf(1.0, t * 18.0)
		phase += TAU * freq / float(SAMPLE_RATE)
		var sample: int = clampi(int(sin(phase) * amp * env * 32767.0), -32768, 32767)
		pcm.encode_s16(i * 2, sample)
	return _wrap_wav(pcm)


static func _make_chord(freqs: Array[float], duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(1, int(SAMPLE_RATE * duration))
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(count * 2)
	var n_inv: float = 1.0 / maxf(1.0, float(freqs.size()))
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var env: float = (1.0 - t) * minf(1.0, t * 24.0)
		var sum: float = 0.0
		for f: float in freqs:
			sum += sin(TAU * f * (float(i) / float(SAMPLE_RATE)))
		var sample: int = clampi(int(sum * n_inv * amp * env * 32767.0), -32768, 32767)
		pcm.encode_s16(i * 2, sample)
	return _wrap_wav(pcm)


static func _make_noise_burst(base_freq: float, duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(1, int(SAMPLE_RATE * duration))
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(count * 2)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 42
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var env: float = pow(1.0 - t, 1.8)
		var tone: float = sin(TAU * lerpf(base_freq, 55.0, t) * (float(i) / float(SAMPLE_RATE)))
		var sig: float = (tone * 0.65 + rng.randf_range(-1.0, 1.0) * 0.35) * amp * env
		pcm.encode_s16(i * 2, clampi(int(sig * 32767.0), -32768, 32767))
	return _wrap_wav(pcm)


static func _wrap_wav(pcm: PackedByteArray) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm
	return wav
