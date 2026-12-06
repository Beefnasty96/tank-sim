## Loads tank, gun and ammunition data from data/tanks.json.
class_name TankDB
extends RefCounted

const DATA_PATH := "res://data/tanks.json"

static var _data: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		assert(f != null, "Cannot open " + DATA_PATH)
		_data = JSON.parse_string(f.get_as_text())
	return _data

static func tank(id: String) -> Dictionary:
	return data()["tanks"][id]

static func tank_ids() -> Array:
	return data()["tanks"].keys()

## Returns the ammo entry merged with the behaviour of its type (AP, APHE, APCBC, APCR).
static func ammo(id: String) -> Dictionary:
	var a: Dictionary = data()["ammo"][id].duplicate(true)
	a.merge(data()["ammo_types"][a["type"]])
	a["id"] = id
	return a

static func armor(tank_id: String, zone: String) -> Dictionary:
	return tank(tank_id)["armor"][zone]
