class_name CustomCivBuilder
extends RefCounted
## In-game Play-Store-safe Custom Civilization Studio builder (v0.4.1).
## Compiles player-chosen Civ Name, Leader, Banner Color, Personality & Trait Preset into a valid,
## ModValidator-verified data-only Extension mod inside user://mods/<mod_id>/.

const COLOR_PRESETS: Array[Dictionary] = [
	{"id": "royal_gold", "name": "Royal Gold", "color": "#eab308", "accent": "#1e3a8a"},
	{"id": "crimson_banner", "name": "Crimson Banner", "color": "#dc2626", "accent": "#fef08a"},
	{"id": "cobalt_sea", "name": "Cobalt Sea", "color": "#2563eb", "accent": "#f8fafc"},
	{"id": "emerald_grove", "name": "Emerald Grove", "color": "#16a34a", "accent": "#fef08a"},
	{"id": "amethyst_crown", "name": "Amethyst Crown", "color": "#9333ea", "accent": "#fde68a"},
	{"id": "copper_forge", "name": "Copper Forge", "color": "#ea580c", "accent": "#1f2937"},
	{"id": "teal_horizon", "name": "Teal Horizon", "color": "#0891b2", "accent": "#fef3c7"},
	{"id": "obsidian_brass", "name": "Obsidian Brass", "color": "#d97706", "accent": "#1c1917"},
]

const PERSONALITY_PRESETS: Array[Dictionary] = [
	{
		"id": "statesman",
		"title": "Magnanimous Statesman",
		"portrait": "leader_aurelia",
		"desc": "Favors civic prosperity, diplomatic trust, and steady constitutional order.",
		"quote": "A realm endures when its people believe in the banner above them.",
		"prefers": ["civic", "commerce", "diplomacy"],
	},
	{
		"id": "ironlord",
		"title": "Unyielding Ironlord",
		"portrait": "leader_valkor",
		"desc": "Favors decisive military strength, iron discipline, and fortified strongholds.",
		"quote": "Borders are drawn by courage and held by tempered steel.",
		"prefers": ["military", "civic"],
	},
	{
		"id": "visionary",
		"title": "Astrolabe Visionary",
		"portrait": "leader_thalassa",
		"desc": "Favors bold scientific inquiry, grand academies, and far-reaching expeditions.",
		"quote": "Every unmapped horizon is a theorem waiting to be solved.",
		"prefers": ["science", "commerce"],
	},
	{
		"id": "merchant_prince",
		"title": "Shrewd Caravan Prince",
		"portrait": "leader_qadira",
		"desc": "Favors lucrative trade treaties, golden coin, and opportunistic statecraft.",
		"quote": "Gold opens stronger gates than any battering ram.",
		"prefers": ["commerce", "diplomacy"],
	},
	{
		"id": "steward",
		"title": "Mystic Hearth Steward",
		"portrait": "leader_sylvara",
		"desc": "Favors cultural radiance, living heritage, and patient mastery of the land.",
		"quote": "Deep roots outlast every storm that sweeps the continent.",
		"prefers": ["culture", "civic", "diplomacy"],
	},
]

const TRAIT_PRESETS: Array[Dictionary] = [
	{
		"id": "maritime_guilds",
		"name": "Maritime Guilds",
		"tagline": "Wealthy Port-Republic & Swift Naval Charts",
		"pros": ["+20% Gold in all cities", "+1 Science on Coast tiles & +1 Naval Movement"],
		"cons": ["+15% Unit production cost"],
		"starting_techs": ["agriculture", "sailing"],
		"abilities": [
			"city_yield_modifier:gold:+20%",
			"yield_bonus:on_terrain=coast:+1_science",
			"unit_stat_mod:tag=naval:moves:+1",
			"build_cost_mod:unit:+15%",
		],
	},
	{
		"id": "iron_legion",
		"name": "Iron Legion",
		"tagline": "Disciplined Siege Vanguard & Mountain Forges",
		"pros": ["+15% Attacking Combat Strength", "+1 Production on Hills hexes"],
		"cons": ["-15% Food in all cities"],
		"starting_techs": ["agriculture", "mining"],
		"abilities": [
			"combat_bonus:attacking:+15%",
			"yield_bonus:on_terrain=hills:+1_production",
			"city_yield_modifier:food:-15%",
		],
	},
	{
		"id": "grand_scholars",
		"name": "Grand Scholars",
		"tagline": "Illuminated Academies & Rapid Discovery",
		"pros": ["+20% Science in all cities", "+10% Culture in all cities"],
		"cons": ["-10% Attacking Combat Strength"],
		"starting_techs": ["agriculture", "pottery"],
		"abilities": [
			"city_yield_modifier:science:+20%",
			"city_yield_modifier:culture:+10%",
			"combat_bonus:attacking:-10%",
		],
	},
	{
		"id": "patron_of_arts",
		"name": "Patron of Arts",
		"tagline": "Golden Age Splendor & War Trophy Galleries",
		"pros": ["+25% Culture in all cities", "+15 Gold bounty on every combat victory"],
		"cons": ["+15% Building production cost"],
		"starting_techs": ["agriculture"],
		"abilities": [
			"city_yield_modifier:culture:+25%",
			"on_win:gold:+15",
			"build_cost_mod:building:+15%",
		],
	},
	{
		"id": "master_builders",
		"name": "Master Builders",
		"tagline": "Stone Fortresses & Industrial Craft Guilds",
		"pros": ["+20% Production in all cities", "+2 City Defense in all settlements"],
		"cons": ["-10% Gold in all cities"],
		"starting_techs": ["agriculture", "mining"],
		"abilities": [
			"city_yield_modifier:production:+20%",
			"city_defense:+2",
			"city_yield_modifier:gold:-10%",
		],
	},
	{
		"id": "frontier_riders",
		"name": "Frontier Riders",
		"tagline": "Swift Mounted Clans & Plunder Banners",
		"pros": ["+15% Cavalry Combat Strength", "+15 Gold on win & +1 Food on Plains"],
		"cons": ["-2 City Defense (open nomadic settlements)"],
		"starting_techs": ["agriculture", "animal_husbandry"],
		"abilities": [
			"unit_stat_mod:tag=cavalry:strength:+15%",
			"on_win:gold:+15",
			"yield_bonus:on_terrain=plains:+1_food",
			"city_defense:-2",
		],
	},
]


static func sanitize_slug(raw_name: String) -> String:
	var lower: String = raw_name.strip_edges().to_lower()
	var out: String = ""
	var prev_us: bool = false
	for i: int in range(lower.length()):
		var ch: String = lower.substr(i, 1)
		var is_alnum: bool = (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9")
		if is_alnum:
			out += ch
			prev_us = false
		elif not prev_us and not out.is_empty():
			out += "_"
			prev_us = true
	out = out.trim_suffix("_").left(30)
	if out.length() < 2:
		out = "realm_%d" % (abs(raw_name.hash()) % 9999)
	return out


static func _make_emblem(civ_name: String) -> String:
	var words: PackedStringArray = civ_name.strip_edges().split(" ", false)
	if words.size() >= 2:
		return (words[0].left(1) + words[1].left(1)).to_upper()
	var clean: String = civ_name.strip_edges().replace(" ", "")
	if clean.length() >= 2:
		return clean.left(2).to_upper()
	return "CV"


static func _find_preset(list: Array[Dictionary], preset_id: String) -> Dictionary:
	for d: Dictionary in list:
		if str(d.get("id", "")) == preset_id:
			return d
	return list[0] if not list.is_empty() else {}


static func build_custom_civ_mod(
	spec: Dictionary,
	base_ruleset: Ruleset,
	user_mods_dir: String = ModManager.USER_MODS_DIR
) -> Dictionary:
	var civ_name: String = str(spec.get("name", "")).strip_edges()
	var leader_name: String = str(spec.get("leader", "")).strip_edges()
	var leader_title: String = str(spec.get("leader_title", "Sovereign of the Realm")).strip_edges()
	if civ_name.length() < 2:
		return {"ok": false, "error": "Enter a Civilization Name (at least 2 characters)."}
	if leader_name.length() < 2:
		return {"ok": false, "error": "Enter a Leader Name (at least 2 characters)."}
	if leader_title.is_empty():
		leader_title = "Sovereign of %s" % civ_name

	var slug: String = sanitize_slug(civ_name)
	var nation_id: String = "custom_" + slug
	var mod_id: String = "custom_civ_" + slug
	if mod_id.length() > 46:
		mod_id = mod_id.left(46).trim_suffix("_")

	var col_p: Dictionary = _find_preset(COLOR_PRESETS, str(spec.get("color_id", "royal_gold")))
	var pers_p: Dictionary = _find_preset(PERSONALITY_PRESETS, str(spec.get("personality_id", "statesman")))
	var trait_p: Dictionary = _find_preset(TRAIT_PRESETS, str(spec.get("trait_id", "maritime_guilds")))

	var primary_hex: String = str(spec.get("color", col_p.get("color", "#eab308")))
	var accent_hex: String = str(spec.get("accent_color", col_p.get("accent", "#1e3a8a")))

	# Resolve mod-safe species, starting units, starting techs, and active base dependency
	var species_id: String = "human"
	var start_units: Array[String] = ["settler", "warrior", "scout"]
	var start_techs: Array[String] = []
	var base_dep: String = "base_empire"
	if base_ruleset != null:
		for lm: Dictionary in base_ruleset.loaded_mods:
			var lt: String = str(lm.get("type", ""))
			if lt == "base" or lt == "total_conversion":
				base_dep = str(lm.get("id", "base_empire"))
				break
		if not base_ruleset.species.has(species_id) and not base_ruleset.species.is_empty():
			species_id = str(base_ruleset.species.keys()[0])
		# Starting units fallback for Total Conversions
		var valid_units: Array[String] = []
		for u_id: String in start_units:
			if base_ruleset.units.has(u_id):
				valid_units.append(u_id)
		if valid_units.is_empty() and not base_ruleset.nations.is_empty():
			var sample_n: Dictionary = base_ruleset.nations.values()[0] as Dictionary
			for su: Variant in sample_n.get("starting_units", []):
				if base_ruleset.units.has(str(su)):
					valid_units.append(str(su))
		start_units = valid_units
		for tv: Variant in trait_p.get("starting_techs", []):
			var tid: String = str(tv)
			if base_ruleset.technologies.has(tid):
				start_techs.append(tid)

	var capital_name: String = str(spec.get("capital_name", "")).strip_edges()
	if capital_name.is_empty():
		capital_name = civ_name.split(" ", false)[0] + " Prime"
	var city_names: Array[String] = [
		capital_name,
		capital_name + " Haven",
		"High " + civ_name.split(" ", false)[0],
		"Goldgate",
		"Sunspire",
		"Ironwatch",
	]

	var nation_def: Dictionary = {
		"id": nation_id,
		"name": civ_name,
		"leader": leader_name,
		"leader_title": leader_title,
		"portrait": str(pers_p.get("portrait", "leader_aurelia")),
		"personality_archetype": str(pers_p.get("id", "statesman")),
		"personality_title": str(pers_p.get("title", "Magnanimous Statesman")),
		"personality_desc": str(pers_p.get("desc", "")),
		"personality_quote": str(pers_p.get("quote", "")),
		"personality_prefers": (pers_p.get("prefers", ["civic"]) as Array).duplicate(),
		"tagline": str(spec.get("tagline", trait_p.get("tagline", "Custom Sovereign Empire"))),
		"species_id": species_id,
		"color": primary_hex,
		"accent_color": accent_hex,
		"emblem": _make_emblem(civ_name),
		"city_names": city_names,
		"starting_units": start_units,
		"starting_techs": start_techs,
		"pros": (trait_p.get("pros", []) as Array).duplicate(),
		"cons": (trait_p.get("cons", []) as Array).duplicate(),
		"abilities": (trait_p.get("abilities", []) as Array).duplicate(),
	}

	var manifest_dict: Dictionary = {
		"id": mod_id,
		"name": "%s (Custom Civ)" % civ_name,
		"version": "1.0.0",
		"schema_version": 1,
		"author": "Custom Civ Studio",
		"description": "%s led by %s — %s." % [civ_name, leader_name, str(trait_p.get("name", "Custom"))],
		"type": "extension",
		"load_order": 150,
		"dependencies": [base_dep],
		"conflicts": [],
		"assets_root": "assets",
	}

	var mod_dir: String = user_mods_dir.path_join(mod_id)
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(mod_dir)
	if mk_err != OK:
		return {"ok": false, "error": "Could not create custom mod directory '%s'." % mod_dir}

	var mf: FileAccess = FileAccess.open(mod_dir.path_join("mod.json"), FileAccess.WRITE)
	if mf == null:
		return {"ok": false, "error": "Could not write mod.json."}
	mf.store_string(JSON.stringify(manifest_dict, "\t"))
	mf.close()

	var nf: FileAccess = FileAccess.open(mod_dir.path_join("nations.json"), FileAccess.WRITE)
	if nf == null:
		return {"ok": false, "error": "Could not write nations.json."}
	nf.store_string(JSON.stringify([nation_def], "\t"))
	nf.close()

	var vres: Dictionary = ModValidator.validate_mod_directory(mod_dir)
	if not bool(vres.get("ok", false)):
		return {
			"ok": false,
			"error": "Validation failed: %s" % "; ".join(PackedStringArray(vres.get("errors", []))),
			"dir": mod_dir,
		}

	return {
		"ok": true,
		"error": "",
		"mod_id": mod_id,
		"nation_id": nation_id,
		"dir": mod_dir,
		"nation": nation_def,
	}
