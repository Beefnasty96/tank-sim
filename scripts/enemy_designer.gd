## The enemy's design bureau: puts together its own tank from the same parts list the player
## uses. It works like a real one: pick a doctrine (what the tank is for), sketch a dozen
## rough tanks, keep the most promising, then change one part at a time and keep whatever
## makes it better, all inside a points budget. It also remembers the last tank you fought
## with and may build the answer to it.
class_name EnemyDesigner
extends RefCounted

## share: how the doctrine wants its points spread. range: how far it likes to fight.
## style: how the AI crew drives it (see ai_driver.gd).
const DOCTRINES := {
	"breakthrough": {"name": "Breakthrough tank", "share": {"Firepower": 0.27, "Armor": 0.46, "Mobility": 0.19, "Equipment": 0.08},
		"range": [350.0, 650.0], "style": "push", "about": "Thick armor. It will come straight at you."},
	"sniper": {"name": "Long-range hunter", "share": {"Firepower": 0.46, "Armor": 0.2, "Mobility": 0.21, "Equipment": 0.13},
		"range": [950.0, 1400.0], "style": "hold", "about": "Strong gun and good optics. It will keep its distance."},
	"cavalry": {"name": "Fast flanker", "share": {"Firepower": 0.3, "Armor": 0.13, "Mobility": 0.47, "Equipment": 0.1},
		"range": [300.0, 600.0], "style": "flank", "about": "Quick and thin. It will try to get at your side."},
	"brawler": {"name": "Close-in brawler", "share": {"Firepower": 0.38, "Armor": 0.34, "Mobility": 0.2, "Equipment": 0.08},
		"range": [250.0, 500.0], "style": "push", "about": "Big gun, solid front. It wants to get close."},
	"balanced": {"name": "All-rounder", "share": {"Firepower": 0.32, "Armor": 0.3, "Mobility": 0.27, "Equipment": 0.11},
		"range": [500.0, 900.0], "style": "push", "about": "A bit of everything."},
	"glass": {"name": "Glass cannon", "share": {"Firepower": 0.6, "Armor": 0.09, "Mobility": 0.23, "Equipment": 0.08},
		"range": [800.0, 1200.0], "style": "scoot", "about": "The biggest gun they could carry on almost no armor. It shoots and backs off."},
	"wild": {"name": "Experiment", "share": {}, "range": [350.0, 1100.0], "style": "push", "about": "Nobody knows what they were thinking."},
	"counter": {"name": "Built to beat you", "share": {"Firepower": 0.36, "Armor": 0.32, "Mobility": 0.23, "Equipment": 0.09},
		"range": [400.0, 900.0], "style": "push", "about": "They studied the last tank you fought in and built the answer."},
}
## Chosen for looks and nation, not by the engineers (they still cost and do a little).
const LOOKS := ["paint", "camo", "marking", "crewkit"]
## The parts that decide what a tank is. The bureau spends half its changes on these and the
## armor thickness, the other half on the many small parts.
const MAJOR := ["hull", "turret", "gun", "engine", "transmission", "suspension", "steel", "steel_side", "steel_turret",
	"glacis", "sides", "tfront", "hull_addon", "skirts", "loading", "sight"]
const ROUGH_SKETCHES := 14
const IMPROVEMENTS := 150
const FIGHT_SENSE := 0.7
const MEMORY_PATH := "user://rival.json"

## A finished design inside about `budget` points. foe = tank data it will really meet, used
## only so that neither side is hopeless. intel = tank data of the last tank it saw the
## player use (for the counter doctrine), may be empty.
static func design(rng: RandomNumberGenerator, budget: float, doctrine := "", foe := {}, intel := {}) -> Dictionary:
	if doctrine == "":
		doctrine = pick_doctrine(rng, not intel.is_empty(), 0)
	if doctrine == "counter" and intel.is_empty():
		doctrine = "balanced"
	var goal := _goal(rng, budget, doctrine, foe, intel)
	var best := {}
	var best_s := -INF
	for i in ROUGH_SKETCHES:
		var d := _sketch(rng, budget)
		var s := _score(d, goal)
		if s > best_s:
			best = d
			best_s = s
	# The bureau falls in love with one big part of the sketch and builds around it.
	var fixed: String = ["hull", "turret", "gun"][rng.randi() % 3]
	_dress(rng, best)
	best_s = _score(best, goal)
	for i in IMPROVEMENTS:
		var d := best.duplicate()
		_change(rng, d, fixed, budget)
		if rng.randf() < 0.35:
			_change(rng, d, fixed, budget)
		var s := _score(d, goal)
		if s > best_s:
			best = d
			best_s = s
	_make_legal(best)
	best["doctrine"] = doctrine
	best["name"] = invent_name(rng, best)
	return best

static func pick_doctrine(rng: RandomNumberGenerator, knows_you: bool, your_streak: int) -> String:
	if knows_you and rng.randf() < clampf(0.2 + 0.12 * your_streak, 0.2, 0.6):
		return "counter"
	var all: Array = DOCTRINES.keys()
	all.erase("counter")
	return all[rng.randi() % all.size()]

# ---------------------------------------------------------------- judging a design

static func _goal(rng: RandomNumberGenerator, budget: float, doctrine: String, foe: Dictionary, intel: Dictionary) -> Dictionary:
	var info: Dictionary = DOCTRINES[doctrine]
	var share: Dictionary = info["share"].duplicate()
	if share.is_empty():
		for k in ["Firepower", "Armor", "Mobility", "Equipment"]:
			share[k] = rng.randf_range(0.08, 0.6)
	for k in share:
		share[k] *= rng.randf_range(0.8, 1.25)  # every bureau has its own taste
	return {
		"budget": budget, "share": share, "doctrine": doctrine, "foe": foe, "intel": intel,
		"range": lerpf(info["range"][0], info["range"][1], 0.5),
		"nation": ["USA", "USSR", "Germany", "UK", "France", ""][rng.randi() % 6],
		"short": _shortages(rng),
	}

## Wartime shortages: for each design about four in ten of the big parts can't be had, so the
## bureau can't always end up at the same best answer.
static func _shortages(rng: RandomNumberGenerator) -> Dictionary:
	var out := {}
	for slot in ["hull", "turret", "gun", "engine", "suspension"]:
		for id in TankBuilder.ids(slot):
			if rng.randf() < 0.4:
				out[slot + ":" + id] = true
	return out

static func _score(d: Dictionary, goal: Dictionary) -> float:
	var t := TankBuilder.assemble(d)
	var st: Dictionary = t["stats"]
	var s := 0.0
	var total := 0.0
	for k in goal["share"]:
		s += goal["share"][k] * log(maxf(st["points_split"][k], 1.0))
		total += goal["share"][k]
	s = s / total * 3.0 + FIGHT_SENSE * fighting_worth(t)
	# Money: a little under budget is fine, over is not.
	var spent: float = float(st["points"]) / goal["budget"]
	s -= 14.0 * maxf(spent - 1.0, 0.0) + 5.0 * maxf(0.92 - spent, 0.0)
	# Practical limits any engineer would insist on.
	s -= 6.0 * maxf(float(st["load_ratio"]) - 1.0, 0.0) + (4.0 if not st["problems"].is_empty() else 0.0)
	s -= 0.35 * maxf(9.0 - float(st["hp_per_t"]), 0.0) + 0.05 * maxf(22.0 - float(t["top_speed_kmh"]), 0.0)
	s -= 0.12 * maxf(float(t["gun"]["reload_s"]) - 14.0, 0.0) + 0.08 * maxf(9.0 - float(t["turret_traverse_deg_s"]), 0.0)
	if goal["nation"] != "":
		for slot in ["hull", "turret", "gun", "engine"]:
			if TankBuilder.picked(d, slot)["nation"] == goal["nation"]:
				s += 0.06
	for slot in ["hull", "turret", "gun", "engine", "suspension"]:
		if goal["short"].has(slot + ":" + d[slot]):
			s -= 0.3
	# Facing what it knows about you.
	if goal["doctrine"] == "counter":
		s += 2.2 * front_chance(t, goal["intel"], goal["range"]) - 1.8 * front_chance(goal["intel"], t, goal["range"])
	# Neither side should be hopeless: each must be able to get through the other's side.
	if not goal["foe"].is_empty():
		s -= 4.0 * (1.0 - side_chance(t, goal["foe"], 300.0)) + 3.0 * (1.0 - side_chance(goal["foe"], t, 300.0))
	return s

## How much a fight depends on each figure, measured from 1,300 AI duels between designs of
## equal points: getting through and loading fast matter most, then what the front stops.
## It keeps a bureau from spending its whole budget on things that look good on paper.
static func fighting_worth(t: Dictionary) -> float:
	var a: Dictionary = t["armor"]
	return 1.57 * log(maxf(float(t["stats"]["pen_500"]), 10.0)) - 0.88 * log(float(t["gun"]["reload_s"])) \
		+ 0.36 * log(TankBuilder.los_mm(a["hull_front_upper"])) + 0.34 * log(TankBuilder.los_mm(a["turret_front"])) \
		+ 0.17 * log(maxf(float(t["stats"]["side_mm"]), 5.0)) + 0.32 * log(maxf(float(t["top_speed_kmh"]), 5.0)) \
		- 0.29 * float(t["sight"]["error"])

## Best chance (0..1) of any of the tank's shells getting through one plate, square on.
static func plate_chance(shooter: Dictionary, target: Dictionary, zone: String, range_m: float) -> float:
	var a: Dictionary = target["armor"][zone]
	var best := 0.0
	for id in shooter["gun"]["ammo"]:
		best = maxf(best, shell_chance(TankDB.ammo(id), a, range_m, 0.0))
	return best

## Chance that this shell gets through a plate seen `yaw` degrees off square.
static func shell_chance(ammo: Dictionary, plate: Dictionary, range_m: float, yaw: float) -> float:
	var ang := Ballistics.compound_obliquity(float(plate["angle_deg"]), yaw)
	var mm := Ballistics.plate_mm(ammo, plate)
	var eff := Ballistics.effective_thickness(ammo, mm, ang)
	var ratio := Ballistics.penetration_at(ammo, range_m) / maxf(eff, 1.0)
	return clampf((ratio - 0.92) / 0.16, 0.0, 1.0) * (1.0 - Ballistics.ricochet_chance(ammo, mm, ang))

static func front_chance(shooter: Dictionary, target: Dictionary, range_m: float) -> float:
	return 0.4 * plate_chance(shooter, target, "hull_front_upper", range_m) + 0.2 * plate_chance(shooter, target, "hull_front_lower", range_m) \
		+ 0.4 * plate_chance(shooter, target, "turret_front", range_m)

static func side_chance(shooter: Dictionary, target: Dictionary, range_m: float) -> float:
	return maxf(plate_chance(shooter, target, "hull_side_upper", range_m), plate_chance(shooter, target, "hull_side_lower", range_m))

# ---------------------------------------------------------------- drawing and changing designs

static func _sketch(rng: RandomNumberGenerator, budget: float) -> Dictionary:
	var d := {}
	if rng.randf() < 0.55:
		# Start from a known tank of about the right size and swap in pieces of others.
		d = _known_tank(rng, budget)
		var other := _known_tank(rng, budget)
		for group in [["turret", "armor_tfront", "armor_tside", "steel_turret", "cupola", "traverse", "basket"],
				["gun", "sight", "loading", "elevation"], ["engine", "transmission", "cooling"], ["suspension", "tracks", "wheels"],
				["stowage", "fuel", "firekit", "radio", "intercom"], ["steel", "steel_side", "glacis"]]:
			if rng.randf() < 0.45:
				for s in group:
					d[s] = other[s]
	else:
		for s in TankBuilder.slots():
			if s["kind"] == "part":
				var ids := TankBuilder.ids(s["id"])
				d[s["id"]] = ids[rng.randi() % ids.size()]
		# The three steels are one order from one mill more often than not.
		if rng.randf() < 0.5:
			d["steel_side"] = d["steel"]
			d["steel_turret"] = d["steel"]
	TankBuilder.repair(d)
	for s in TankBuilder.slots():
		if s["kind"] == "mm":
			var r := TankBuilder.armor_range(d, s["id"])
			d[s["id"]] = _step(lerpf(r[0], r[2], rng.randf() * rng.randf_range(0.4, 1.0)))
	_carry(rng, d)
	return d

static func _known_tank(rng: RandomNumberGenerator, budget: float) -> Dictionary:
	var all := TankBuilder.presets()
	var pick := {}
	for i in 6:
		var p: Dictionary = all[rng.randi() % all.size()]
		pick = p
		if absf(preset_points(p["id"]) - budget) < budget * 0.35:
			break
	return pick["design"].duplicate()

static func _step(mm: float) -> float:
	return snappedf(mm, 5.0) if mm >= 20.0 else roundf(mm)

static func _change(rng: RandomNumberGenerator, d: Dictionary, fixed: String, _budget: float) -> void:
	var s: Dictionary = {}
	var major := rng.randf() < 0.5
	while s.is_empty() or s["id"] == fixed or s["id"] in LOOKS or major != (s["kind"] == "mm" or s["id"] in MAJOR):
		s = TankBuilder.slots()[rng.randi() % TankBuilder.slots().size()]
	var slot: String = s["id"]
	if s["kind"] == "mm":
		var r := TankBuilder.armor_range(d, slot)
		d[slot] = clampf(_step(float(d[slot]) * rng.randf_range(0.6, 1.5)), r[0], r[2])
		return
	var ids := TankBuilder.ids(slot)
	var id: String = ids[rng.randi() % ids.size()]
	if slot != "hull" and slot != "turret" and TankBuilder.why_not(d, slot, id) != "":
		return
	var kept: String = d.get(fixed, "")
	var home: String = TankBuilder.picked(d, "hull")["nation"]
	d[slot] = id
	TankBuilder.repair(d, slot)
	if d[fixed] != kept:
		# The change would have cost them their favourite part: take it back.
		d[slot] = ids[0] if slot not in ["hull", "turret"] else d[slot]
	if TankBuilder.picked(d, "hull")["nation"] != home:
		_dress(rng, d)
	if slot in ["hull", "turret", "gun"] and rng.randf() < 0.6:
		_carry(rng, d)

## Gives the tank a suspension that can carry it.
static func _carry(rng: RandomNumberGenerator, d: Dictionary) -> void:
	var mass := float(TankBuilder.assemble(d)["mass_t"])
	var fit: Array = []
	for id in TankBuilder.ids("suspension"):
		var cap := float(TankBuilder.part("suspension", id)["capacity_t"])
		if cap >= mass * 1.02 and cap <= mass * 1.7:
			fit.append(id)
	if not fit.is_empty():
		d["suspension"] = fit[rng.randi() % fit.size()]

## Last check: thin the armor until the suspension can carry it.
static func _make_legal(d: Dictionary) -> void:
	TankBuilder.repair(d)
	for i in 30:
		if TankBuilder.assemble(d)["stats"]["problems"].is_empty():
			return
		for s in TankBuilder.slots():
			if s["kind"] == "mm":
				d[s["id"]] = maxf(float(d[s["id"]]) * 0.88, TankBuilder.armor_range(d, s["id"])[0])
	# Still too heavy at its thinnest: put it on the strongest suspension there is.
	var best := ""
	for id in TankBuilder.ids("suspension"):
		if best == "" or float(TankBuilder.part("suspension", id)["capacity_t"]) > float(TankBuilder.part("suspension", best)["capacity_t"]):
			best = id
	d["suspension"] = best

# ---------------------------------------------------------------- looks and names

static func _dress(rng: RandomNumberGenerator, d: Dictionary) -> void:
	var nation: String = TankBuilder.picked(d, "hull")["nation"]
	d["crewkit"] = {"USSR": "su", "Germany": "de", "UK": "uk", "France": "fr", "Italy": "it", "Japan": "jp", "Sweden": "se"}.get(nation, "us")
	var same: Array = []
	for p in TankBuilder.presets():
		if TankBuilder.part("hull", p["design"]["hull"])["nation"] == nation:
			same.append(p["design"])
	var like: Dictionary = same[rng.randi() % same.size()]
	for slot in ["paint", "camo", "marking"]:
		d[slot] = like[slot]
	var camos := TankBuilder.ids("camo")
	var paints := TankBuilder.ids("paint")
	if rng.randf() < 0.6:
		d["camo"] = camos[rng.randi() % camos.size()]
	if rng.randf() < 0.35:
		d["paint"] = paints[rng.randi() % paints.size()]
	if rng.randf() < 0.3:
		var plain := ["num", "band", "none", "kills", "name", "slogan", "lowvis", "chevron"]
		d["marking"] = plain[rng.randi() % plain.size()]

const NICKNAMES := {
	"USA": ["Bison", "Badger", "Rattler", "Mustang", "Cougar", "Bulldozer", "Longhorn", "Coyote", "Grizzly", "Wolverine"],
	"USSR": ["Molot", "Buran", "Taran", "Medved", "Grom", "Kaban", "Sokol", "Utyos", "Volk", "Zubr"],
	"Germany": ["Keiler", "Wolf", "Luchs", "Habicht", "Dachs", "Hornisse", "Bison", "Otter", "Bär", "Falke"],
	"UK": ["Cavalier", "Crossbow", "Claymore", "Cutlass", "Cyclone", "Corsair", "Champion", "Condor", "Cobra", "Castle"],
	"France": ["Lynx", "Sanglier", "Mistral", "Faucon", "Bélier", "Tonnerre", "Loup", "Vipère"],
	"Italy": ["Cinghiale", "Lupo", "Falco", "Toro", "Vespa", "Ariete"],
	"Japan": ["Kuma", "Tora", "Raiden", "Taka", "Okami", "Hayabusa"],
	"Sweden": ["Järv", "Älg", "Varg", "Björn", "Lo", "Hök"],
}

## A project number in the style of the hull's home country, plus a nickname.
static func invent_name(rng: RandomNumberGenerator, d: Dictionary) -> String:
	var nation: String = TankBuilder.picked(d, "hull")["nation"]
	var mass := int(TankBuilder.assemble(d)["mass_t"])
	var code: String
	match nation:
		"USSR": code = "Object %d" % rng.randi_range(210, 799)
		"Germany": code = "VK %d.%02d" % [mass, rng.randi_range(3, 12)]
		"USA": code = "T%dE%d" % [rng.randi_range(20, 99), rng.randi_range(1, 6)]
		"UK": code = "A%d" % rng.randi_range(50, 95)
		"France": code = "Projet %d" % rng.randi_range(30, 99)
		"Italy": code = "P%d/%d" % [mass, rng.randi_range(41, 45)]
		"Japan": code = "Type %d" % rng.randi_range(2, 9)
		_: code = "Strv %d" % rng.randi_range(50, 99)
	var nick: Array = NICKNAMES.get(nation, NICKNAMES["USA"])
	return "%s %s" % [code, nick[rng.randi() % nick.size()]]

# ---------------------------------------------------------------- points for any tank

static var _points := {}

static func preset_points(id: String) -> float:
	if not _points.has(id):
		_points[id] = float(TankBuilder.assemble(TankBuilder.preset(id))["stats"]["points"])
	return _points[id]

const STOCK := {"m4a3_75w": "p_m4a3", "t34_85": "p_t34_85", "panther_g": "p_panther"}

## Points of a tank that can be fielded: custom ones carry theirs, the three historical
## tanks are worth what the same tank costs when built from parts.
static func tank_points(tank_id: String) -> float:
	var d := TankDB.tank(tank_id)
	if d.has("stats"):
		return float(d["stats"]["points"])
	return preset_points(STOCK[tank_id]) if STOCK.has(tank_id) else 280.0

# ---------------------------------------------------------------- what they remember of you

static func load_memory() -> Dictionary:
	if not FileAccess.file_exists(MEMORY_PATH):
		return {}
	var v = JSON.parse_string(FileAccess.get_file_as_string(MEMORY_PATH))
	return v if v is Dictionary else {}

## After a battle: remember which tank you used and who won.
static func remember(tank_id: String, player_won: bool) -> void:
	var mem := load_memory()
	var d := TankDB.tank(tank_id)
	mem["last"] = d["design"] if d.has("design") else tank_id
	mem["streak"] = int(mem.get("streak", 0)) + 1 if player_won else 0
	mem["won"] = int(mem.get("won", 0)) + (1 if player_won else 0)
	mem["lost"] = int(mem.get("lost", 0)) + (0 if player_won else 1)
	var f := FileAccess.open(MEMORY_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(mem))

## Tank data of the last tank you used, or {} if they have not met you.
static func intel(mem: Dictionary) -> Dictionary:
	var last = mem.get("last", "")
	if last is Dictionary and not last.is_empty():
		var d: Dictionary = last.duplicate()
		TankBuilder.repair(d)  # the parts list may have changed since
		return TankBuilder.assemble(d)
	if last is String and last != "" and TankDB.has_tank(last):
		return TankDB.tank(last)
	return {}

## The enemy's tank for the next battle against `player_tank`. strength 1.0 = equal points.
static func for_battle(player_tank: String, strength: float, rng: RandomNumberGenerator) -> Dictionary:
	var mem := load_memory()
	var known := intel(mem)
	var doctrine := pick_doctrine(rng, not known.is_empty(), int(mem.get("streak", 0)))
	return design(rng, tank_points(player_tank) * strength, doctrine, TankDB.tank(player_tank), known)
