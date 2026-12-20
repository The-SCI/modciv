class_name GameState
extends RefCounted
## Pure, deterministic, JSON-serializable state of a Modciv match.
## Supports dynamic mod-defined yields, species, city types, promotions, policies, and diplomacy.

var map_width: int = 24
var map_height: int = 16
var wrap_x: bool = true
var rng_seed: int = 1337
var turn: int = 1
var active_nation_index: int = 0
var nation_order: Array[String] = []
var next_unit_id: int = 1
var next_city_id: int = 1
var winner_nation_id: String = ""
var victory_reason: String = ""
var active_mod_ids: Array[String] = []

## Flat array of length map_width * map_height; index = y * map_width + x.
var tiles: Array[Dictionary] = []
## nation_id -> NationState dict
var nations: Dictionary = {}
## unit_id -> UnitState dict
var units: Dictionary = {}
## city_id -> CityState dict
var cities: Dictionary = {}
## Symmetric sorted pair key "a|b" -> "peace" | "war" | "alliance"
var diplomacy: Dictionary = {}


func tile_index(cell: Vector2i) -> int:
	return cell.y * map_width + cell.x


func is_valid_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < map_width and cell.y >= 0 and cell.y < map_height


func get_tile(cell: Vector2i) -> Dictionary:
	if not is_valid_cell(cell):
		return {}
	return tiles[tile_index(cell)]


func get_active_nation_id() -> String:
	if nation_order.is_empty():
		return ""
	return nation_order[active_nation_index % nation_order.size()]


func get_active_nation() -> Dictionary:
	var nid: String = get_active_nation_id()
	return nations.get(nid, {}) as Dictionary


static func diplomacy_key(a: String, b: String) -> String:
	return ("%s|%s" % [a, b]) if a < b else ("%s|%s" % [b, a])


func get_relation(a: String, b: String) -> String:
	if a == b:
		return "self"
	return str(diplomacy.get(diplomacy_key(a, b), "peace"))


func set_relation(a: String, b: String, status: String) -> void:
	if a == b:
		return
	diplomacy[diplomacy_key(a, b)] = status


func are_at_war(a: String, b: String) -> bool:
	return get_relation(a, b) == "war"


func are_allied(a: String, b: String) -> bool:
	return get_relation(a, b) == "alliance"


func get_units_at(cell: Vector2i) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for u_var: Variant in units.values():
		var u: Dictionary = u_var as Dictionary
		if int(u["x"]) == cell.x and int(u["y"]) == cell.y:
			found.append(u)
	return found


func get_unit_at_for_nation(cell: Vector2i, nation_id: String) -> Dictionary:
	for u: Dictionary in get_units_at(cell):
		if str(u["nation_id"]) == nation_id:
			return u
	return {}


func get_enemy_units_at(cell: Vector2i, nation_id: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for u: Dictionary in get_units_at(cell):
		var other_nid: String = str(u["nation_id"])
		if other_nid != nation_id and not are_allied(nation_id, other_nid):
			found.append(u)
	return found


func get_city_at(cell: Vector2i) -> Dictionary:
	for c_var: Variant in cities.values():
		var c: Dictionary = c_var as Dictionary
		if int(c["x"]) == cell.x and int(c["y"]) == cell.y:
			return c
	return {}


func get_nation_units(nation_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for u_var: Variant in units.values():
		var u: Dictionary = u_var as Dictionary
		if str(u["nation_id"]) == nation_id:
			out.append(u)
	return out


func get_nation_cities(nation_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c_var: Variant in cities.values():
		var c: Dictionary = c_var as Dictionary
		if str(c["nation_id"]) == nation_id:
			out.append(c)
	return out


func allocate_unit_id() -> String:
	var id: String = "u_%d" % next_unit_id
	next_unit_id += 1
	return id


func allocate_city_id() -> String:
	var id: String = "c_%d" % next_city_id
	next_city_id += 1
	return id


func to_dict() -> Dictionary:
	return {
		"format_version": 2,
		"map_width": map_width,
		"map_height": map_height,
		"wrap_x": wrap_x,
		"rng_seed": rng_seed,
		"turn": turn,
		"active_nation_index": active_nation_index,
		"nation_order": nation_order.duplicate(),
		"next_unit_id": next_unit_id,
		"next_city_id": next_city_id,
		"winner_nation_id": winner_nation_id,
		"victory_reason": victory_reason,
		"active_mod_ids": active_mod_ids.duplicate(),
		"tiles": tiles.duplicate(true),
		"nations": nations.duplicate(true),
		"units": units.duplicate(true),
		"cities": cities.duplicate(true),
		"diplomacy": diplomacy.duplicate(true),
	}


static func from_dict(data: Dictionary) -> GameState:
	var s: GameState = GameState.new()
	s.map_width = int(data.get("map_width", 24))
	s.map_height = int(data.get("map_height", 16))
	s.wrap_x = bool(data.get("wrap_x", true))
	s.rng_seed = int(data.get("rng_seed", 1337))
	s.turn = int(data.get("turn", 1))
	s.active_nation_index = int(data.get("active_nation_index", 0))
	s.next_unit_id = int(data.get("next_unit_id", 1))
	s.next_city_id = int(data.get("next_city_id", 1))
	s.winner_nation_id = str(data.get("winner_nation_id", ""))
	s.victory_reason = str(data.get("victory_reason", ""))

	s.nation_order = []
	for nid: Variant in data.get("nation_order", []):
		s.nation_order.append(str(nid))

	s.active_mod_ids = []
	for mid: Variant in data.get("active_mod_ids", []):
		s.active_mod_ids.append(str(mid))

	s.tiles = []
	for t_var: Variant in data.get("tiles", []):
		var t: Dictionary = (t_var as Dictionary).duplicate(true)
		t["x"] = int(t.get("x", 0))
		t["y"] = int(t.get("y", 0))
		s.tiles.append(t)

	s.nations = {}
	for k: Variant in (data.get("nations", {}) as Dictionary).keys():
		var n: Dictionary = (data["nations"][k] as Dictionary).duplicate(true)
		n["species_id"] = str(n.get("species_id", ""))
		n["treasury"] = int(n.get("treasury", 0))
		n["science_progress"] = int(n.get("science_progress", 0))
		n["policy_points"] = int(n.get("policy_points", 0))
		n["next_city_name_index"] = int(n.get("next_city_name_index", 0))
		n["goods"] = _normalize_int_dict(n.get("goods", {}))
		n["yield_stockpiles"] = _normalize_int_dict(n.get("yield_stockpiles", {}))
		if not n.has("active_policies"):
			n["active_policies"] = []
		s.nations[str(k)] = n

	s.units = {}
	for k: Variant in (data.get("units", {}) as Dictionary).keys():
		var u: Dictionary = (data["units"][k] as Dictionary).duplicate(true)
		u["x"] = int(u.get("x", 0))
		u["y"] = int(u.get("y", 0))
		u["hp"] = int(u.get("hp", 100))
		u["max_hp"] = int(u.get("max_hp", 100))
		u["moves_left"] = float(u.get("moves_left", 0.0))
		u["max_moves"] = float(u.get("max_moves", 2.0))
		u["xp"] = int(u.get("xp", 0))
		u["level"] = int(u.get("level", 1))
		if not u.has("promotions"):
			u["promotions"] = []
		u["cargo"] = _normalize_int_dict(u.get("cargo", {}))
		s.units[str(k)] = u

	s.cities = {}
	for k: Variant in (data.get("cities", {}) as Dictionary).keys():
		var c: Dictionary = (data["cities"][k] as Dictionary).duplicate(true)
		c["x"] = int(c.get("x", 0))
		c["y"] = int(c.get("y", 0))
		c["city_type_id"] = str(c.get("city_type_id", "default_city"))
		c["population"] = int(c.get("population", 1))
		c["food_stored"] = int(c.get("food_stored", 0))
		c["production_stored"] = int(c.get("production_stored", 0))
		c["culture_stored"] = int(c.get("culture_stored", 0))
		c["border_radius"] = int(c.get("border_radius", 1))
		c["hp"] = int(c.get("hp", 150))
		c["max_hp"] = int(c.get("max_hp", 150))
		c["attacked_this_turn"] = bool(c.get("attacked_this_turn", false))
		c["goods"] = _normalize_int_dict(c.get("goods", {}))
		s.cities[str(k)] = c

	s.diplomacy = {}
	if data.has("diplomacy") and data["diplomacy"] is Dictionary:
		for dk: Variant in (data["diplomacy"] as Dictionary).keys():
			s.diplomacy[str(dk)] = str((data["diplomacy"] as Dictionary)[dk])

	return s


static func _normalize_int_dict(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if raw is Dictionary:
		for k: Variant in (raw as Dictionary).keys():
			out[str(k)] = int((raw as Dictionary)[k])
	return out
