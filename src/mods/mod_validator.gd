class_name ModValidator
extends RefCounted
## Strict Play-Store-compliant validator for Modciv data-only mods & Total Conversions.
## Blocks executable/script payloads, checks JSON syntax & Abilities DSL, and validates
## cross-references across yields, species, city types, policies, promotions, victories, and map_gen.

const ALLOWED_EXTENSIONS: Array[String] = [
	"json",
	"png",
	"webp",
	"jpg",
	"jpeg",
	"svg",
	"ogg",
	"wav",
	"ttf",
	"otf",
	"txt",
	"md",
]

const BLOCKED_EXTENSIONS: Array[String] = [
	"gd",
	"gdc",
	"gdshader",
	"gdextension",
	"pck",
	"so",
	"dll",
	"dylib",
	"exe",
	"dex",
	"jar",
	"apk",
	"aab",
	"sh",
	"bat",
	"cmd",
	"ps1",
	"py",
	"js",
	"wasm",
	"tscn",
	"scn",
	"tres",
	"res",
]


static func is_allowed_mod_file(rel_path: String) -> Dictionary:
	var ext: String = rel_path.get_extension().to_lower()
	if ext.is_empty():
		return {"ok": false, "error": "File '%s' has no extension." % rel_path}
	if BLOCKED_EXTENSIONS.has(ext):
		return {"ok": false, "error": "Disallowed executable/engine file '%s' (.%s is forbidden)." % [rel_path, ext]}
	if not ALLOWED_EXTENSIONS.has(ext):
		return {"ok": false, "error": "Unsupported file type '.%s' in '%s'." % [ext, rel_path]}
	return {"ok": true, "error": ""}


static func validate_mod_directory(mod_dir: String) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []

	var manifest_res: Dictionary = ModManifest.parse_file(mod_dir.path_join("mod.json"))
	if not bool(manifest_res["ok"]):
		errors.append(str(manifest_res["error"]))
		return {"ok": false, "errors": errors, "warnings": warnings, "manifest": null}

	var manifest: ModManifest = manifest_res["manifest"] as ModManifest

	var files: Array[String] = []
	_collect_files_recursive(mod_dir, "", files)

	for rel: String in files:
		var check: Dictionary = is_allowed_mod_file(rel)
		if not bool(check["ok"]):
			errors.append(str(check["error"]))
			continue
		if rel.get_extension().to_lower() == "json":
			var full_path: String = mod_dir.path_join(rel)
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(full_path))
			if parsed == null:
				errors.append("Invalid JSON syntax in '%s'." % rel)
				continue
			_validate_json_content(rel, parsed, errors)

	return {
		"ok": errors.is_empty(),
		"errors": errors,
		"warnings": warnings,
		"manifest": manifest,
	}


static func validate_compiled_ruleset(ruleset: Ruleset) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []

	if ruleset.terrains.is_empty():
		errors.append("Compiled ruleset has no terrains.")
	if ruleset.nations.is_empty():
		errors.append("Compiled ruleset has no playable nations.")
	if ruleset.units.is_empty():
		errors.append("Compiled ruleset has no units.")

	# Cross-reference units
	for uid_var: Variant in ruleset.units.keys():
		var uid: String = str(uid_var)
		var u: Dictionary = ruleset.get_unit(uid)
		var req_tech: String = str(u.get("required_tech", ""))
		if not req_tech.is_empty() and not ruleset.technologies.has(req_tech):
			errors.append("Unit '%s' references unknown required_tech '%s'." % [uid, req_tech])
		var rep_u: String = str(u.get("replaces_unit", ""))
		if not rep_u.is_empty() and not ruleset.units.has(rep_u):
			errors.append("Unit '%s' references unknown replaces_unit '%s'." % [uid, rep_u])
		var upg_u: String = str(u.get("upgrades_to", ""))
		if not upg_u.is_empty() and not ruleset.units.has(upg_u):
			errors.append("Unit '%s' references unknown upgrades_to '%s'." % [uid, upg_u])
		for nid_u_var: Variant in u.get("nation_ids", []):
			var nid_u: String = str(nid_u_var)
			if not ruleset.nations.has(nid_u):
				errors.append("Unit '%s' references unknown nation_id '%s'." % [uid, nid_u])

	# Cross-reference buildings
	for bid_var: Variant in ruleset.buildings.keys():
		var bid: String = str(bid_var)
		var b: Dictionary = ruleset.get_building(bid)
		var req_tech: String = str(b.get("required_tech", ""))
		if not req_tech.is_empty() and not ruleset.technologies.has(req_tech):
			errors.append("Building '%s' references unknown required_tech '%s'." % [bid, req_tech])
		var req_cs: String = str(b.get("requires_city_state", ""))
		if not req_cs.is_empty() and not ruleset.city_states.has(req_cs):
			errors.append("Building '%s' references unknown requires_city_state '%s'." % [bid, req_cs])
		for conv: Dictionary in AbilitiesDSL.get_good_conversions(b.get("abilities", [])):
			if not ruleset.goods.has(str(conv["input_good"])):
				warnings.append("Building '%s' converts unknown input good '%s'." % [bid, str(conv["input_good"])])
			if not ruleset.goods.has(str(conv["output_good"])):
				warnings.append("Building '%s' converts unknown output good '%s'." % [bid, str(conv["output_good"])])

	# Cross-reference technologies
	for tid_var: Variant in ruleset.technologies.keys():
		var tid: String = str(tid_var)
		var t: Dictionary = ruleset.get_tech(tid)
		var era: String = str(t.get("era", ""))
		if not era.is_empty() and not ruleset.eras.has(era):
			errors.append("Tech '%s' references unknown era '%s'." % [tid, era])
		for pre_var: Variant in t.get("prerequisites", []):
			if not ruleset.technologies.has(str(pre_var)):
				errors.append("Tech '%s' references unknown prerequisite '%s'." % [tid, str(pre_var)])

	# Cross-reference species
	for sp_var: Variant in ruleset.species.keys():
		var sp_id: String = str(sp_var)
		var sp: Dictionary = ruleset.get_species(sp_id)
		var gy: String = str(sp.get("growth_yield_id", ""))
		if not gy.is_empty() and not ruleset.yields.is_empty() and not ruleset.yields.has(gy):
			errors.append("Species '%s' references unknown growth_yield_id '%s'." % [sp_id, gy])
		var dct: String = str(sp.get("default_city_type_id", ""))
		if not dct.is_empty() and not ruleset.city_types.is_empty() and not ruleset.city_types.has(dct):
			errors.append("Species '%s' references unknown default_city_type_id '%s'." % [sp_id, dct])

	# Cross-reference nations
	for nid_var: Variant in ruleset.nations.keys():
		var nid: String = str(nid_var)
		var n: Dictionary = ruleset.get_nation(nid)
		var sp_id: String = str(n.get("species_id", ""))
		if not sp_id.is_empty() and not ruleset.species.has(sp_id):
			errors.append("Nation '%s' references unknown species_id '%s'." % [nid, sp_id])
		for u_var: Variant in n.get("starting_units", []):
			if not ruleset.units.has(str(u_var)):
				errors.append("Nation '%s' references unknown starting unit '%s'." % [nid, str(u_var)])
		for t_var: Variant in n.get("starting_techs", []):
			if not ruleset.technologies.has(str(t_var)):
				errors.append("Nation '%s' references unknown starting tech '%s'." % [nid, str(t_var)])

	# Cross-reference policies
	for pid_var: Variant in ruleset.policies.keys():
		var pid: String = str(pid_var)
		var p: Dictionary = ruleset.get_policy(pid)
		for pre_var: Variant in p.get("prerequisites", []):
			if not ruleset.policies.has(str(pre_var)):
				errors.append("Policy '%s' references unknown prerequisite '%s'." % [pid, str(pre_var)])
		for ex_var: Variant in p.get("mutually_exclusive", []):
			if not ruleset.policies.has(str(ex_var)):
				errors.append("Policy '%s' references unknown mutually_exclusive policy '%s'." % [pid, str(ex_var)])

	# Cross-reference promotions (Tier II-III requires_promotion)
	for pr_var: Variant in ruleset.promotions.keys():
		var pr_id: String = str(pr_var)
		var pr: Dictionary = ruleset.get_promotion(pr_id)
		var req_pr: String = str(pr.get("requires_promotion", ""))
		if not req_pr.is_empty():
			if req_pr == pr_id:
				errors.append("Promotion '%s' cannot require itself." % pr_id)
			elif not ruleset.promotions.has(req_pr):
				errors.append("Promotion '%s' references unknown requires_promotion '%s'." % [pr_id, req_pr])

	# Cross-reference victories
	for vid_var: Variant in ruleset.victories.keys():
		var vid: String = str(vid_var)
		var v: Dictionary = ruleset.get_victory(vid)
		var vtype: String = str(v.get("type", ""))
		if vtype == "tech_era" and not ruleset.eras.has(str(v.get("era_id", ""))):
			errors.append("Victory '%s' references unknown era_id '%s'." % [vid, str(v.get("era_id", ""))])
		elif vtype == "tech_id" and not ruleset.technologies.has(str(v.get("tech_id", ""))):
			errors.append("Victory '%s' references unknown tech_id '%s'." % [vid, str(v.get("tech_id", ""))])
		elif vtype == "building_built" and not ruleset.buildings.has(str(v.get("building_id", ""))):
			errors.append("Victory '%s' references unknown building_id '%s'." % [vid, str(v.get("building_id", ""))])
		elif vtype == "yield_threshold" and not ruleset.yields.is_empty() and not ruleset.yields.has(str(v.get("yield_id", ""))):
			errors.append("Victory '%s' references unknown yield_id '%s'." % [vid, str(v.get("yield_id", ""))])

	# Cross-reference dilemmas (W4.2 Narrative Era Dilemmas)
	for did_var: Variant in ruleset.dilemmas.keys():
		var did: String = str(did_var)
		var d: Dictionary = ruleset.get_dilemma(did)
		if str(d.get("title", "")).strip_edges().is_empty():
			errors.append("Dilemma '%s' missing non-empty 'title'." % did)
		if str(d.get("flavor", "")).strip_edges().is_empty():
			errors.append("Dilemma '%s' missing non-empty 'flavor'." % did)
		var trig: Variant = d.get("trigger", {})
		if not (trig is Dictionary) or str((trig as Dictionary).get("type", "")).is_empty():
			errors.append("Dilemma '%s' missing valid trigger object with 'type'." % did)
		else:
			var ttype: String = str((trig as Dictionary).get("type", ""))
			var ttgt: String = str((trig as Dictionary).get("target", ""))
			if ttype == "tech_unlocked" and not ttgt.is_empty() and not ruleset.technologies.has(ttgt):
				errors.append("Dilemma '%s' trigger references unknown tech '%s'." % [did, ttgt])
			elif ttype == "era_entered" and not ttgt.is_empty() and not ruleset.eras.has(ttgt):
				errors.append("Dilemma '%s' trigger references unknown era '%s'." % [did, ttgt])
		var choices: Variant = d.get("choices", [])
		if not (choices is Array) or (choices as Array).size() < 2:
			errors.append("Dilemma '%s' must have at least 2 choices." % did)
		else:
			for ci: int in range((choices as Array).size()):
				var ch_v: Variant = (choices as Array)[ci]
				if not (ch_v is Dictionary):
					errors.append("Dilemma '%s' choice #%d must be an object." % [did, ci])
					continue
				var ch: Dictionary = ch_v as Dictionary
				if str(ch.get("label", "")).strip_edges().is_empty():
					errors.append("Dilemma '%s' choice #%d missing non-empty 'label'." % [did, ci])
				var eff: Variant = ch.get("effects", {})
				if not (eff is Dictionary):
					errors.append("Dilemma '%s' choice #%d missing 'effects' object." % [did, ci])
				else:
					var fu: String = str((eff as Dictionary).get("free_unit", ""))
					if not fu.is_empty() and not ruleset.units.has(fu):
						errors.append("Dilemma '%s' choice #%d references unknown free_unit '%s'." % [did, ci, fu])

	# Cross-reference city-states (W4.3 Independent City-States + v0.3.4 Unique Buildings)
	for csid_var: Variant in ruleset.city_states.keys():
		var csid: String = str(csid_var)
		var cs: Dictionary = ruleset.get_city_state(csid)
		if str(cs.get("name", "")).strip_edges().is_empty():
			errors.append("City-State '%s' missing non-empty 'name'." % csid)
		var cst: String = str(cs.get("cs_type", ""))
		if not (cst in ["mercantile", "scholarly", "militaristic", "maritime"]):
			errors.append("City-State '%s' has invalid cs_type '%s'." % [csid, cst])
		var qpool: Variant = cs.get("quest_pool", [])
		if not (qpool is Array) or (qpool as Array).is_empty():
			errors.append("City-State '%s' must define a non-empty 'quest_pool'." % csid)
		var ub_id: String = str(cs.get("unique_building_id", ""))
		if not ub_id.is_empty() and not ruleset.buildings.has(ub_id):
			errors.append("City-State '%s' references unknown unique_building_id '%s'." % [csid, ub_id])

	# Cross-reference v0.3.5 World Events
	for weid_var: Variant in ruleset.world_events.keys():
		var weid: String = str(weid_var)
		var we: Dictionary = ruleset.get_world_event(weid)
		if str(we.get("title", "")).strip_edges().is_empty():
			errors.append("World event '%s' missing non-empty 'title'." % weid)
		if str(we.get("mysterious_title", "")).strip_edges().is_empty():
			errors.append("World event '%s' missing non-empty 'mysterious_title'." % weid)
		var we_ch: Variant = we.get("choices", [])
		if not (we_ch is Array) or (we_ch as Array).size() < 2:
			errors.append("World event '%s' must have at least 2 choices." % weid)

	# Cross-reference v0.3.5 Natural Wonders & Great Heroes
	for nwid_var: Variant in ruleset.natural_wonders.keys():
		var nwid: String = str(nwid_var)
		var nw: Dictionary = ruleset.get_natural_wonder(nwid)
		if str(nw.get("name", "")).strip_edges().is_empty():
			errors.append("Natural Wonder '%s' missing non-empty 'name'." % nwid)
	for hid_var: Variant in ruleset.heroes.keys():
		var hid: String = str(hid_var)
		var h: Dictionary = ruleset.get_hero(hid)
		if str(h.get("name", "")).strip_edges().is_empty() or str(h.get("power_id", "")).strip_edges().is_empty():
			errors.append("Hero '%s' missing 'name' or 'power_id'." % hid)

	# Cross-reference map_gen terrain_rules
	if not ruleset.map_gen.is_empty():
		for tr_var: Variant in ruleset.map_gen.get("terrain_rules", []):
			if tr_var is Dictionary:
				var tid: String = str((tr_var as Dictionary).get("terrain", ""))
				if not tid.is_empty() and not ruleset.terrains.has(tid):
					warnings.append("map_gen terrain_rule references unknown terrain '%s'." % tid)

	return {
		"ok": errors.is_empty(),
		"errors": errors,
		"warnings": warnings,
	}


static func _validate_json_content(rel_path: String, parsed: Variant, errors: Array[String]) -> void:
	var file_name: String = rel_path.get_file()
	if file_name in ["mod.json", "config.json", "map_gen.json", "theme.json"] or rel_path.begins_with("strings/"):
		if not (parsed is Dictionary):
			errors.append("'%s' must be a JSON object." % rel_path)
		return

	var base_name: String = file_name.get_basename()
	if not Ruleset.CONTENT_COLLECTIONS.has(base_name):
		return

	var items: Array = []
	if parsed is Array:
		items = parsed as Array
	elif parsed is Dictionary and (parsed as Dictionary).has("items") and (parsed as Dictionary)["items"] is Array:
		items = (parsed as Dictionary)["items"] as Array
	elif parsed is Dictionary and (parsed as Dictionary).has("remove"):
		items = []
	else:
		errors.append("'%s' must be a JSON array or {\"items\": [...]} object." % rel_path)
		return

	for i: int in range(items.size()):
		var item_var: Variant = items[i]
		if not (item_var is Dictionary):
			errors.append("'%s' item #%d must be an object." % [rel_path, i])
			continue
		var item: Dictionary = item_var as Dictionary
		if str(item.get("id", "")).strip_edges().is_empty():
			errors.append("'%s' item #%d missing non-empty 'id'." % [rel_path, i])
		if item.has("abilities"):
			var ab_val: Variant = item["abilities"]
			var ab_list: Array = []
			if ab_val is Array:
				ab_list = ab_val as Array
			elif ab_val is Dictionary and (ab_val as Dictionary).has("_append") and (ab_val as Dictionary)["_append"] is Array:
				ab_list = (ab_val as Dictionary)["_append"] as Array
			elif not (ab_val is Dictionary and (ab_val as Dictionary).has("_remove_items")):
				errors.append("'%s' item '%s' has invalid 'abilities' format." % [rel_path, str(item.get("id", ""))])
				continue
			for ab: Variant in ab_list:
				var check: Dictionary = AbilitiesDSL.validate_ability(ab)
				if not bool(check["ok"]):
					errors.append("'%s' item '%s': %s" % [rel_path, str(item.get("id", "")), str(check["error"])])


static func _collect_files_recursive(root_dir: String, rel_prefix: String, out: Array[String]) -> void:
	var current_path: String = root_dir if rel_prefix.is_empty() else root_dir.path_join(rel_prefix)
	var dir: DirAccess = DirAccess.open(current_path)
	if dir == null:
		return
	var is_builtin_res: bool = root_dir.begins_with("res://")
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			if is_builtin_res and entry.ends_with(".uid"):
				entry = dir.get_next()
				continue
			var rel: String = entry if rel_prefix.is_empty() else rel_prefix.path_join(entry)
			if dir.current_is_dir():
				_collect_files_recursive(root_dir, rel, out)
			else:
				if is_builtin_res and rel.ends_with(".import"):
					rel = rel.trim_suffix(".import")
				if not out.has(rel):
					out.append(rel)
		entry = dir.get_next()
	dir.list_dir_end()
