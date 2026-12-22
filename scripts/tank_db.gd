## Loads tank, gun and ammunition data from data/tanks.json, and holds custom tanks.
class_name TankDB
extends RefCounted

const DATA_PATH := "res://data/tanks.json"

static var _data: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		assert(f != null, "Cannot open " + DATA_PATH)
		_data = JSON.parse_string(f.get_as_text())
		# Shells for the guns in the custom tank parts list.
		var parts := TankBuilder.data()
		_data["ammo"].merge(parts["ammo"])
		_data["ammo_types"].merge(parts["ammo_types"])
	return _data

## Tanks put together from parts this session: id -> tank data (see TankBuilder).
static var _custom: Dictionary = {}

static func add_custom(id: String, d: Dictionary) -> void:
	_custom[id] = d

static func has_tank(id: String) -> bool:
	return _custom.has(id) or data()["tanks"].has(id)

static func tank(id: String) -> Dictionary:
	if _custom.has(id):
		return _custom[id]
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
