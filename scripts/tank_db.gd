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

static var _shells: Dictionary = {}

## Id of a shell fired faster or slower than standard, or with a better or worse nose. The
## same shell when nothing changes.
static func tuned(id: String, speed: float, pen: float) -> String:
	if absf(speed - 1.0) < 0.0005 and absf(pen - 1.0) < 0.0005:
		return id
	return "%s@%.3f@%.3f" % [id, speed, pen]

## Rounds that work by explosive or smoke instead of speed.
const CHEMICAL := ["HEAT", "HE", "HESH", "SMOKE"]
## What each kind of round is for, in a few words.
const AMMO_USE := {
	"AP": "solid shot", "APHE": "goes through, then bursts inside", "APCBC": "capped, good against slopes",
	"APCR": "tungsten, best up close, hurts less", "APDS": "tungsten dart, goes through the most",
	"HEAT": "same at any range, skirts weaken it", "HE": "wrecks thin tanks, breaks tracks and sights",
	"HESH": "slope doesn't help, showers the crew", "SMOKE": "blinds the enemy for half a minute",
}

## The ammo entry merged with the behaviour of its type (AP, APHE, APCBC, APCR, APDS, HEAT,
## HE, HESH, SMOKE).
## Shared between callers: read it, don't change it.
static func ammo(id: String) -> Dictionary:
	if _shells.has(id):
		return _shells[id]
	var bits := id.split("@")
	var a: Dictionary = data()["ammo"][bits[0]].duplicate(true)
	a.merge(data()["ammo_types"][a["type"]])
	a["id"] = id
	if bits.size() == 3:
		var speed := float(bits[1])
		var pen := float(bits[2])
		a["muzzle_velocity_ms"] = float(a["muzzle_velocity_ms"]) * speed
		if not a["type"] in CHEMICAL:
			pen *= pow(speed, 1.43)  # solid shot lives off its speed; explosive does not care
		for r in a["penetration_0deg"]:
			a["penetration_0deg"][r] = float(a["penetration_0deg"][r]) * pen
	_shells[id] = a
	return a

static func armor(tank_id: String, zone: String) -> Dictionary:
	return tank(tank_id)["armor"][zone]
