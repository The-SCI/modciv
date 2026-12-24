class_name SfxSynth
extends Node
## Lightweight compatibility bridge forwarding ONLY the curated City Founded chime ("found")
## to AudioDirector (which plays mods/base_empire/assets/audio/found.ogg).
## All procedural sine-beep SFX & synthetic ambience noise have been removed in v0.2.15-alpha.

const SFX_IDS: Array[String] = [
	"found",
]

const AMBIENCE_IDS: Array[String] = []

const MUSIC_IDS: Array[String] = [
	"music_menu",
	"music_ancient",
	"music_medieval",
	"music_renaissance",
]

var muted: bool = false


func play(clip_name: String) -> void:
	if muted:
		return
	if resolve_alias(clip_name) != "found":
		return
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null:
		ad.call("play_sfx", "found")


static func resolve_alias(clip_name: String) -> String:
	match clip_name:
		"city_founded":
			return "found"
		_:
			return clip_name
