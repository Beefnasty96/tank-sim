## Custom tanks: reads data/parts.json and turns a design (a dictionary of slot -> part id,
## or millimetres for the armor slots) into the same kind of tank data that data/tanks.json
## holds, so battles, the damage model, interiors and the hit camera treat it like any other
## tank. Weight comes from the real plate areas and thicknesses, speed from power and weight,
## turret speed from the drive and what it has to turn, reload from the shell and the room.
class_name TankBuilder
extends RefCounted

const DATA_PATH := "res://data/parts.json"
const STEEL_T_M3 := 7.85
const OVERLOAD_LIMIT := 1.2  # over this share of the suspension's rating the tank can't be fielded

static var _data: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		assert(f != null, "Cannot open " + DATA_PATH)
		_data = JSON.parse_string(f.get_as_text())
	return _data

static func slots() -> Array:
	return data()["slots"]

static func slot_info(slot: String) -> Dictionary:
	for s in slots():
		if s["id"] == slot:
			return s
	return {}

static func ids(slot: String) -> Array:
	return data()["parts"][slot].keys()

static func part(slot: String, id: String) -> Dictionary:
	return data()["parts"][slot].get(id, {})

static func picked(design: Dictionary, slot: String) -> Dictionary:
	return part(slot, String(design.get(slot, "")))

static func presets() -> Array:
	return data()["presets"]

static func preset(id: String) -> Dictionary:
	for p in presets():
		if p["id"] == id:
			var d: Dictionary = p["design"].duplicate()
			d["name"] = p["name"]
			return d
	return {}

static func part_count() -> int:
	var n := 0
	for s in data()["parts"]:
		n += data()["parts"][s].size()
	return n

# ---------------------------------------------------------------- fitting parts together

## [thinnest, standard, thickest] plate for one of the armor slots of this design.
static func armor_range(design: Dictionary, slot: String) -> Array:
	var s := slot_info(slot)
	return picked(design, s["on"])[s["key"]]

## Why a part can't go on this design, or "" when it fits.
static func why_not(design: Dictionary, slot: String, id: String) -> String:
	var p := part(slot, id)
	if p.is_empty():
		return "unknown part"
	match slot:
		"turret":
			var h := picked(design, "hull")
			if float(p["ring_mm"]) > float(h["ring_mm"]):
				return "needs a %d mm turret ring, this hull has %d" % [p["ring_mm"], h["ring_mm"]]
		"gun":
			var t := picked(design, "turret")
			if float(p["bulk"]) > float(t["gun_max"]):
				return "too big for this turret"
		"engine", "transmission":
			var bay := float(picked(design, "hull")["bay_m3"])
			var need := _bay_need(design, slot, id)
			if need > bay + 0.001:
				return "needs %.1f m³ of engine bay, this hull has %.1f" % [need, bay]
		"loading":
			if id == "twoload" and int(picked(design, "turret")["crew"]) < 3:
				return "needs a three-man turret"
	return ""

static func _bay_need(design: Dictionary, slot := "", id := "") -> float:
	var e := part("engine", id if slot == "engine" else String(design["engine"]))
	var t := part("transmission", id if slot == "transmission" else String(design["transmission"]))
	return float(e["vol_m3"]) + float(t["vol_m3"])

## Makes every part fit after a change to `keep` (the slot the builder just picked): swaps
## anything that no longer fits for the closest part that does. Returns what was swapped.
static func repair(design: Dictionary, keep := "") -> Array:
	var notes: Array = []
	for s in slots():
		var id: String = s["id"]
		if s["kind"] == "part" and part(id, String(design.get(id, ""))).is_empty():
			design[id] = ids(id)[0]
	if why_not(design, "turret", design["turret"]) != "":
		var ring := float(picked(design, "hull")["ring_mm"])
		_swap(design, "turret", "ring_mm", ring, notes)
	if why_not(design, "gun", design["gun"]) != "":
		_swap(design, "gun", "bulk", float(picked(design, "turret")["gun_max"]), notes)
	if why_not(design, "engine", design["engine"]) != "":
		var bay := float(picked(design, "hull")["bay_m3"])
		# Try another gearbox before giving up power, unless the gearbox was the choice.
		if keep != "transmission" and float(picked(design, "engine")["vol_m3"]) <= bay:
			_swap(design, "transmission", "max_hp", 1e9, notes)
		else:
			var smallest := 1e9
			for id in ids("engine"):
				smallest = minf(smallest, float(part("engine", id)["vol_m3"]))
			if float(picked(design, "transmission")["vol_m3"]) + smallest > bay:
				design["transmission"] = "wilson_l"
				notes.append("Transmission: " + part("transmission", "wilson_l")["name"])
			_swap(design, "engine", "hp", 1e9, notes)
	if why_not(design, "loading", design["loading"]) != "":
		design["loading"] = "plain"
		notes.append("Loading gear: " + part("loading", "plain")["name"])
	for s in slots():
		if s["kind"] == "mm":
			var r := armor_range(design, s["id"])
			design[s["id"]] = clampf(float(design.get(s["id"], r[1])), float(r[0]), float(r[2]))
	return notes

## Replaces a part with the fitting one whose `key` is the highest that is still allowed.
static func _swap(design: Dictionary, slot: String, key: String, limit: float, notes: Array) -> void:
	var best := ""
	var best_v := -1.0
	for id in ids(slot):
		var v := float(part(slot, id)[key])
		if v <= limit + 0.001 and v > best_v and why_not(design, slot, id) == "":
			best = id
			best_v = v
	if best != "" and best != design[slot]:
		design[slot] = best
		notes.append("%s: %s" % [slot_info(slot)["name"], part(slot, best)["name"]])

# ---------------------------------------------------------------- design -> tank data

const ZONES_HULL := ["hull_front_upper", "hull_front_lower", "hull_side_upper", "hull_side_lower", "hull_rear", "hull_roof"]

## Works out the whole tank. Never fails: an overweight tank just comes out slow, and
## stats.problems says why it can't be fielded.
static func assemble(design: Dictionary) -> Dictionary:
	var h := picked(design, "hull")
	var t := picked(design, "turret")
	var g := picked(design, "gun")
	var e := picked(design, "engine")
	var tr := picked(design, "transmission")
	var su := picked(design, "suspension")
	var tk := picked(design, "tracks")
	var st := picked(design, "steel")
	var hadd := picked(design, "hull_addon")
	var tadd := picked(design, "turret_addon")
	var cup := picked(design, "cupola")
	var sight := picked(design, "sight")
	var stow := picked(design, "stowage")
	var fuel := picked(design, "fuel")
	var stab := picked(design, "stabilizer")
	var load := picked(design, "loading")
	var drive := picked(design, "traverse")

	# ---- armor
	var fr := float(design["armor_front"])
	var sd := float(design["armor_side"])
	var rr := float(design["armor_rear"])
	var tf := float(design["armor_tfront"])
	var ts := float(design["armor_tside"])
	var trr: Array = t["rear_mm"]
	var turret_rear := clampf(ts, float(trr[0]), float(trr[2]))
	var bare := {
		"hull_front_upper": [fr, h["front_deg"]],
		"hull_front_lower": [fr * float(h.get("lower_ratio", 0.8)), h["lower_deg"]],
		"hull_side_upper": [sd, h["side_deg"]],
		"hull_side_lower": [sd * float(h.get("side_lower_ratio", 1.0)), 0],
		"hull_rear": [rr, h["rear_deg"]],
		"hull_roof": [h["roof_mm"], 90],
		"turret_front": [tf, t["front_deg"]],
		"mantlet": [tf * float(t.get("mantlet_ratio", 0.95)), 0],
		"turret_side": [ts, t["side_deg"]],
		"turret_rear": [turret_rear, t["rear_deg"]],
		"turret_roof": [t["roof_mm"], 90],
	}
	var q := float(st["quality"])
	var armor := {}
	for z in bare:
		var add := float(hadd["add_mm"].get(z, 0.0)) + float(tadd["add_mm"].get(z, 0.0))
		var heat := float(hadd["heat_mm"].get(z, 0.0)) + float(tadd["heat_mm"].get(z, 0.0))
		armor[z] = {"thickness_mm": snappedf(float(bare[z][0]) * q + add, 0.5), "angle_deg": bare[z][1],
			"plate_mm": float(bare[z][0])}
		if heat > 0.0:
			armor[z]["heat_mm"] = heat

	# ---- model dimensions (what tank.gd builds its plates from)
	var model := _model(design, h, t, g, cup, stow, fuel, tr, tk)

	# ---- weight, from plate areas
	var ar := plate_areas(model, armor)
	var hull_armor := 0.0
	for z in ZONES_HULL:
		hull_armor += ar[z] * float(bare[z][0])
	hull_armor += ar["floor"] * float(h["floor_mm"]) + ar["sponson_floor"] * 10.0
	var turret_armor := 0.0
	for z in ["turret_front", "turret_side", "turret_rear", "turret_roof", "mantlet"]:
		turret_armor += ar[z] * float(bare[z][0])
	hull_armor *= STEEL_T_M3 / 1000.0
	turret_armor *= STEEL_T_M3 / 1000.0 * (0.8 if t["style"] == "dome" else 1.0)  # curved plates cover the same space with less steel
	var track_t := 2.0 * 2.3 * float(h["length"]) * float(tk["width_m"]) * float(tk["kg_m2"]) / 1000.0
	var ammo_t := 0.25 + 0.011 * float(g["caliber_mm"])
	var parts_t := {
		"Hull armor": hull_armor,
		"Turret armor": turret_armor,
		"Gun and ammunition": float(g["mass_t"]) + ammo_t + float(stow["mass_t"]) + float(load["mass_t"]) + float(stab["mass_t"]),
		"Engine and drive": float(e["mass_t"]) * 1.35 + float(tr["mass_t"]) + float(fuel["mass_t"]) + (0.25 if tr["layout"] == "front" else 0.0),
		"Suspension and tracks": float(su["mass_t"]) + track_t,
		"Add-on armor": float(hadd["mass_t"]) + float(tadd["mass_t"]),
	}
	# Hull framing, final drives, hatches, seats, crew, tools: grows with the hull.
	parts_t["Structure, crew and gear"] = 0.4 + float(h.get("frame", 1.0)) * 0.0105 * pow(float(h["length"]) * float(h["width"]), 2.0) + 0.035 * (hull_armor + turret_armor) \
		+ float(cup["mass_t"]) + float(drive["mass_t"]) + float(picked(design, "radio")["mass_t"]) \
		+ float(picked(design, "firekit")["mass_t"]) + float(picked(design, "kit")["mass_t"])
	var mass := 0.0
	for k in parts_t:
		mass += parts_t[k]

	# ---- mobility
	var hp := minf(float(e["hp"]), float(tr["max_hp"]))
	var hpt := hp / mass
	var load_ratio := mass / float(su["capacity_t"])
	var over := clampf((load_ratio - 1.0) / (OVERLOAD_LIMIT - 1.0), 0.0, 1.0)
	var contact := 0.62 * float(h["length"])
	var pressure := mass / (2.0 * float(tk["width_m"]) * contact) / 10.0  # kg/cm2
	var soft := clampf(1.0 - 0.16 * maxf(0.0, pressure - 0.95), 0.7, 1.0)
	var slow := (1.0 - 0.5 * over) * soft
	var top := minf(3.25 * hpt, minf(float(tr["top_speed_kmh"]), float(su["top_speed_kmh"]))) * slow
	var hull_turn := 28.0 * float(tr["turn"]) * float(su["turn"]) * float(tk["grip"]) \
		* pow(clampf(hpt / 14.0, 0.4, 1.7), 0.4) * pow(35.0 / maxf(mass, 12.0), 0.25) * slow
	var turret_t: float = turret_armor + float(g["mass_t"]) + float(tadd["mass_t"]) + float(cup["mass_t"]) + 0.6
	var traverse := minf(float(drive["deg_s"]) * pow(7.0 / turret_t, 0.55), float(drive["max_deg_s"]))

	# ---- gun handling
	var crew_n := int(t["crew"])
	var cramped := clampf((float(g["bulk"]) / float(t["gun_max"]) - 0.85) / 0.15, 0.0, 1.0)
	var big := float(g["caliber_mm"]) >= 75.0
	var reload := float(g["reload_s"])
	if t.has("autoloader"):
		reload *= float(t["autoloader"])
	else:
		reload *= {1: 1.8, 2: 1.3}.get(crew_n, 1.0) * (1.0 + 0.18 * cramped)
		reload *= float(load["reload"]) if big else lerpf(float(load["reload"]), 1.0, 0.6)
		if int(t.get("loaders", 1)) > 1 and float(g["caliber_mm"]) >= 100.0:
			reload *= 0.82
	reload *= float(stow["reload"])
	reload = snappedf(maxf(reload, 2.0), 0.1)
	var elev: Array = t["elevation_deg"].duplicate()
	elev[0] = float(elev[0]) * (1.0 - 0.3 * cramped)  # a big breech hits the roof sooner

	var out := {
		"name": String(design.get("name", "Custom tank")),
		"nation": {"us": "USA", "su": "USSR", "de": "Germany"}.get(design["crewkit"], "USA"),
		"year": _newest_year(design),
		"mass_t": snappedf(mass, 0.1),
		"engine_hp": hp,
		"top_speed_kmh": snappedf(maxf(top, 4.0), 0.1),
		"turret_traverse_deg_s": snappedf(traverse, 0.1),
		"hull_traverse_deg_s": snappedf(hull_turn, 0.1),
		"crew": 5,
		"armor": armor,
		"gun": {"name": g["name"], "caliber_mm": g["caliber_mm"], "reload_s": reload, "elevation_deg": elev, "ammo": g["ammo"]},
		"model": model,
		"ammo_fire_chance": 0.1,
		"design": design.duplicate(),
		# Equipment effects read by tank.gd, ai_driver.gd, damage_model.gd and main.gd.
		"sight": {"low_fov": sight["low_fov"], "high_fov": sight["high_fov"], "error": float(sight["error"]) * (1.25 if crew_n == 1 else 1.0),
			"spotting": sight["spotting"]},
		"vision": {"open": float(cup["vision"]) * {1: 0.6, 2: 0.8}.get(crew_n, 1.0), "closed": float(cup["closed_vision"]) * {1: 0.6, 2: 0.8}.get(crew_n, 1.0)},
		"move_spread_mrad": snappedf(10.0 * (1.0 - float(stab["hold"])) / float(su["ride"]), 0.1),
		"fire_speed_ms": 8.0 if float(stab["hold"]) >= 0.7 else (5.0 if float(stab["hold"]) >= 0.5 else 1.0),
		"reverse": tr["reverse"],
		"report_error_m": picked(design, "radio")["report_m"],
		"fire_fighting": picked(design, "firekit")["fight"],
		"fire_factor": float(fuel["fire"]) * (0.55 if e["fuel"] == "diesel" else 1.0),
		"detonation_factor": stow["det"],
		"spall_factor": st["spall"],
	}
	out["interior"] = _interior(h, t, g, cup, tr, stow, out)
	out["stats"] = _stats(design, out, parts_t, load_ratio, pressure, float(su["capacity_t"]), hull_armor + turret_armor)
	return out

static func _newest_year(design: Dictionary) -> int:
	var y := 1930
	for s in slots():
		if s["kind"] == "part":
			y = maxi(y, int(picked(design, s["id"])["year"]))
	return y

## Plate areas in square metres, from the same shape tank.gd builds.
static func plate_areas(m: Dictionary, armor: Dictionary) -> Dictionary:
	var L := float(m["hull_length"])
	var W := float(m["upper_width"])
	var WL := float(m["lower_width"])
	var H := float(m["hull_height"])
	var hl := H * float(m["nose_frac"])
	var hu := H - hl
	var du := minf(hu * tan(deg_to_rad(float(armor["hull_front_upper"]["angle_deg"]))), L * 0.3)
	var dl := minf(hl * tan(deg_to_rad(float(armor["hull_front_lower"]["angle_deg"]))), L * 0.15)
	var dr := minf(H * tan(deg_to_rad(float(armor["hull_rear"]["angle_deg"]))), L * 0.15)
	var hs := H * float(m["sponson_frac"])
	var su := H - hs
	var inset := minf(su * tan(deg_to_rad(float(armor["hull_side_upper"]["angle_deg"]))), W * 0.15)
	var tl := float(m["turret_length"])
	var tw := float(m["turret_width"])
	var th := float(m["turret_height"])
	var side_len := L - (du + dl) * 0.4
	return {
		"hull_front_upper": W * Vector2(hu, du).length(),
		"hull_front_lower": WL * Vector2(hl, dl).length(),
		"hull_side_upper": 2.0 * side_len * Vector2(su, inset).length(),
		"hull_side_lower": 2.0 * side_len * hs,
		"hull_rear": (W * 0.6 + WL * 0.4) * Vector2(H, dr).length(),
		"hull_roof": (W - inset * 2.0) * maxf(L - du - dr, 1.0) * 0.8,  # minus the turret ring and grilles
		"floor": WL * (L - dl),
		"sponson_floor": (W - WL) * side_len,
		"turret_front": float(m["turret_front_width"]) * th * 0.8 / maxf(cos(deg_to_rad(float(armor["turret_front"]["angle_deg"]))), 0.6),
		"mantlet": 0.42 * tw * 0.72 * th * 0.8,
		"turret_side": 2.0 * tl * 0.85 * th,
		"turret_rear": tw * 0.85 * th,
		"turret_roof": tw * tl * 0.75,
	}

# ---------------------------------------------------------------- model data

## Horizontal slices of a turret: [height, [half width front, half width rear, length
## forward, length back, squareness, front squareness]]. The outside model, the inner walls
## and the crew positions all use these. inner = leave off the narrow top of a dome.
static func turret_rings(t: Dictionary, inner := false) -> Array:
	var h := float(t["height"])
	var hf := float(t["front_width"]) * 0.5
	var hr := float(t["rear_width"]) * 0.5
	var lf := float(t["len_front"])
	var lr := float(t["len_rear"])
	var ts := tan(deg_to_rad(float(t["side_deg"])))
	var tf := tan(deg_to_rad(float(t["front_deg"])))
	var tr := tan(deg_to_rad(float(t["rear_deg"])))
	var style: String = t["style"]
	var p := 9.0
	var pf := 9.0
	match style:
		"cast", "osc":
			p = 2.6
			pf = 2.6
		"dome":
			p = 2.1
			pf = 2.1
		"needle":
			p = 2.4
			pf = 1.7
		"horseshoe":
			p = 2.1
			pf = 9.0
		"hex":
			p = 3.6
			pf = 3.2
		"wedge":
			p = 6.0
			pf = 2.8 if float(t["front_deg"]) == 11.0 else 7.0
	var out := []
	if style == "dome":
		var us := [0.0, 0.25, 0.5, 0.68, 0.8] if inner else [0.0, 0.2, 0.4, 0.58, 0.74, 0.87, 0.96, 1.0]
		for u in us:
			var f := (1.0 - sqrt(maxf(1.0 - u * u * 0.97, 0.0))) * 0.86
			out.append([u * h, [hf * (1.0 - f), hr * (1.0 - f), lf * (1.0 - f), lr * (1.0 - f), p, pf]])
		return out
	var steps := [[0.0, 0.0], [0.6, 0.0], [1.0, 0.0]]
	if style in ["cast", "osc", "needle"]:
		# Rounded shoulders: [height share, extra inset in metres].
		steps = [[0.0, 0.07], [0.15, 0.0], [0.55, 0.01], [0.78, 0.07], [0.92, 0.18], [1.0, 0.33]]
		if inner:
			steps = [[0.0, 0.07], [0.15, 0.0], [0.55, 0.01], [0.78, 0.07], [0.95, 0.18]]
	for s in steps:
		var y: float = s[0] * h
		var ex: float = s[1]
		var ix := minf(y * ts, hf * 0.45) + ex
		out.append([y, [maxf(hf - ix, 0.2), maxf(hr - ix, 0.2), maxf(lf - minf(y * tf, lf * 0.45) - ex, 0.25),
			maxf(lr - minf(y * tr, lr * 0.4) - ex, 0.3), p, pf]])
	return out

## Height of the turret's outside surface above the point (x, z).
static func top_at(t: Dictionary, x: float, z: float) -> float:
	var rings := turret_rings(t)
	var inside_y := 0.0
	var prev := 9.0
	for r in rings:
		var a: Array = r[1]
		var lz: float = a[2] if z < 0.0 else a[3]
		var zz := absf(z) / lz
		var hw := lerpf(a[1], a[0], clampf(-z / lz * 0.5 + 0.5, 0.0, 1.0))
		var v := pow(absf(x) / hw, a[4]) + pow(zz, a[4])  # superellipse: 1 on the outline
		if v <= 1.0:
			inside_y = r[0]
		else:
			if prev <= 1.0:
				inside_y = lerpf(inside_y, r[0], clampf((1.0 - prev) / (v - prev), 0.0, 1.0))
			break
		prev = v
	return inside_y

static func barrel_length(g: Dictionary) -> float:
	return maxf(float(g["caliber_mm"]) / 1000.0 * float(g["barrel_cal"]) * 0.95 - 0.85, 0.75)

static func _model(design: Dictionary, h: Dictionary, t: Dictionary, g: Dictionary, cup: Dictionary,
		stow: Dictionary, fuel: Dictionary, tr: Dictionary, tk: Dictionary) -> Dictionary:
	var L := float(h["length"])
	var H := float(h["height"])
	var cl := float(h["clearance"])
	var roof := cl + H
	var th := float(t["height"])
	var lf := float(t["len_front"])
	var lr := float(t["len_rear"])
	var hu := H * (1.0 - float(h["nose_frac"]))
	var du := minf(hu * tan(deg_to_rad(float(h["front_deg"]))), L * 0.3)
	if h.has("pike_deg"):
		du += float(h["upper_width"]) * 0.12 * tan(deg_to_rad(float(h["pike_deg"])))
	du += float(h.get("front_step", 0.0))
	var cp: Array = t["cupola_pos"]
	var cx := float(cp[0])
	var cz := float(cp[1])
	var ctop := top_at(t, cx, cz) + float(cup["height_m"]) + 0.02
	# Engine bay: behind the firewall, which sits behind the turret ring.
	var tz := float(h["turret_z"])
	var gear := 0.55 if tr["layout"] == "rear" else 0.1
	var fire_z := clampf(L * 0.5 - gear - 1.65, tz + float(t["ring_mm"]) / 2000.0 + 0.08, L * 0.5 - gear - 0.75)
	var eng_len := minf(1.4, L * 0.5 - gear - fire_z - 0.15)
	# The gunner sits beside the gun on the commander's side, the loader opposite.
	var gs := signf(cx) if absf(cx) > 0.05 else -1.0
	var narrow := minf(float(t["front_width"]), float(t["rear_width"])) * 0.5
	var lx := -gs * minf(0.42, narrow - 0.25)
	var dx := minf(0.55, float(h["upper_width"]) * 0.5 - 0.42)
	var paint: Array = picked(design, "paint")["colors"]
	var m := {
		"hull_length": L, "hull_width": float(h["width"]), "upper_width": float(h["upper_width"]),
		"lower_width": float(h["lower_width"]), "hull_height": H, "clearance": cl,
		"nose_frac": float(h["nose_frac"]), "sponson_frac": float(h.get("sponson_frac", 0.45)),
		"turret_width": maxf(float(t["front_width"]), float(t["rear_width"])),
		"turret_front_width": float(t["front_width"]),
		"turret_length": lf + lr, "turret_shift": (lr - lf) * 0.5,
		"turret_height": th, "turret_z": float(h["turret_z"]),
		"barrel_length": barrel_length(g), "color": paint[0],
		"layout": {"transmission": tr["layout"], "ammo": stow["racks"], "fuel": fuel["layout"]},
		"commander_eye": [cx, ctop + 0.42, cz],
		"commander_eye_closed": [cx, ctop - 0.06, cz],
		"cupola_radius": 0.37,
		"gunner_eye": [gs * 0.22, 0.1, -0.4],
		"loader_eye": [lx, top_at(t, lx, -0.3) + 0.1, -0.3],
		"firewall": fire_z, "engine_box": [fire_z + 0.1 + eng_len * 0.5, eng_len],
		"driver_eye": [-dx, roof + 0.14, -L * 0.5 + du + 0.12],
		"gun_pivot": [th * 0.5, -lf + minf(tan(deg_to_rad(float(t["front_deg"]))) * th * 0.4, lf * 0.3)],
	}
	if h.has("pike_deg"):
		m["pike_deg"] = float(h["pike_deg"])
	if h.has("front_step"):
		m["front_step"] = float(h["front_step"])
	return m

## What tank_interior.gd needs to line the hull and turret and place the fittings.
static func _interior(h: Dictionary, t: Dictionary, g: Dictionary, cup: Dictionary, tr: Dictionary, stow: Dictionary, d: Dictionary) -> Dictionary:
	var m: Dictionary = d["model"]
	var L := float(m["hull_length"])
	var H := float(m["hull_height"])
	var cl := float(m["clearance"])
	var yn := cl + H * float(m["nose_frac"])
	var step := float(m.get("front_step", 0.0))
	var hu := cl + H - yn
	var du := minf(hu * tan(deg_to_rad(float(h["front_deg"]))), L * 0.3)
	var dl := minf(H * float(m["nose_frac"]) * tan(deg_to_rad(float(h["lower_deg"]))), L * 0.15)
	# A pike nose is deepest in the middle: line the inside along its swept-back shoulders.
	var back := float(m["upper_width"]) * 0.34 * tan(deg_to_rad(float(m.get("pike_deg", 0.0))))
	var cal := float(g["caliber_mm"]) / 1000.0
	var ce: Array = m["commander_eye"]
	var gs := signf(float(m["gunner_eye"][0]))
	var bustle := float(t["len_rear"]) - float(t["len_front"]) > 0.3
	var radio := "turret_rear" if bustle and not ("turret_rear" in stow["racks"]) else "hull_right"
	var floor_kind: String = {"USSR": "boxes", "Germany": "turntable"}.get(t["nation"], "basket")
	if floor_kind == "boxes" and not ("floor" in stow["racks"]):
		floor_kind = "turntable"
	return {
		"paint": {"Germany": [0.9, 0.87, 0.76], "USSR": [0.88, 0.88, 0.83]}.get(h["nation"], [0.9, 0.89, 0.82]),
		"fy": cl + H * float(m["sponson_frac"]), "hwb": float(m["upper_width"]) * 0.5, "side_slope": float(h["side_deg"]),
		"glacis": [Vector2(-L * 0.5 + step + back, yn), Vector2(-L * 0.5 + step + back + maxf(du, 0.02), cl + H)],
		"firewall": m["firewall"], "ring_r": float(t["ring_mm"]) / 2000.0, "floor_front": -L * 0.5 + step + maxf(dl, 0.15) + 0.2 + back * 0.6,
		"turret_floor": floor_kind, "shaft": tr["layout"] == "front", "round_len": clampf(cal * 9.3, 0.3, 1.1),
		"cupola": Vector3(float(ce[0]), float(ce[1]) - 0.42, float(ce[2])), "cupola_r": 0.28, "radio": radio, "coax_x": -gs * 0.2,
		"breech": [0.2 + cal * 1.6, 0.2 + cal * 1.5, 0.2 + cal * 1.2, clampf(0.45 + cal * 5.5, 0.55, 1.25)], "recoil_m": 0.2 + cal * 1.6,
		"blocks": 7 if cup["style"] in ["cast", "vision"] else 5, "turret_rings": turret_rings(t, true),
	}

# ---------------------------------------------------------------- numbers for people

static func los_mm(a: Dictionary) -> float:
	return float(a["thickness_mm"]) / cos(deg_to_rad(minf(float(a["angle_deg"]), 80.0)))

static func _stats(design: Dictionary, d: Dictionary, parts_t: Dictionary, load_ratio: float, pressure: float,
		capacity: float, armor_t: float) -> Dictionary:
	var ammo0 := TankDB.ammo(d["gun"]["ammo"][0])
	var best := 0.0
	for a in d["gun"]["ammo"]:
		best = maxf(best, Ballistics.penetration_at(TankDB.ammo(a), 500.0))
	var pen := Ballistics.penetration_at(ammo0, 500.0)
	var a: Dictionary = d["armor"]
	var front := minf(los_mm(a["hull_front_upper"]), los_mm(a["turret_front"]))
	var problems: Array = []
	if load_ratio > OVERLOAD_LIMIT:
		problems.append("Too heavy: %.1f t on a suspension rated for %d t" % [d["mass_t"], capacity])
	var warnings: Array = []
	if load_ratio > 1.0 and load_ratio <= OVERLOAD_LIMIT:
		warnings.append("Overloaded suspension: slower")
	if float(picked(design, "engine")["hp"]) > float(picked(design, "transmission")["max_hp"]):
		warnings.append("Gearbox only takes %d hp" % picked(design, "transmission")["max_hp"])
	if pressure > 1.25:
		warnings.append("Narrow tracks: sinks in soft ground")
	if d["engine_hp"] / d["mass_t"] < 7.0:
		warnings.append("Underpowered")
	# Points: what the tank is worth. The enemy designs to the same number.
	var gun_pts := pow(maxf(pen * 0.75 + best * 0.25, 20.0) / 10.0, 1.6) * pow(8.0 / float(d["gun"]["reload_s"]), 0.6)
	gun_pts *= 1.0 + 0.12 * (1.0 - float(d["sight"]["error"])) + 0.1 * float(picked(design, "stabilizer")["hold"])
	var armor_pts := armor_t * 6.0 * float(picked(design, "steel")["cost"]) + float(parts_t["Add-on armor"]) * 5.0
	var drive_pts := float(d["engine_hp"]) * 0.08 + float(d["top_speed_kmh"]) * 0.6 + float(d["turret_traverse_deg_s"]) * 0.6
	var kit_pts := 10.0 * float(d["vision"]["open"]) + 8.0 * float(d["vision"]["closed"]) + 4.0 * float(d["fire_fighting"]) \
		+ 12.0 * (1.1 - float(d["detonation_factor"])) + (430.0 - float(d["report_error_m"])) * 0.03
	return {
		"weights": parts_t, "load_ratio": load_ratio, "capacity_t": capacity, "pressure": pressure,
		"hp_per_t": float(d["engine_hp"]) / float(d["mass_t"]), "pen_500": pen, "pen_best": best,
		"front_mm": front, "side_mm": minf(los_mm(a["hull_side_upper"]), los_mm(a["turret_side"])),
		"problems": problems, "warnings": warnings,
		"points": int(round(gun_pts + armor_pts + drive_pts + kit_pts)),
		"points_split": {"Firepower": gun_pts, "Armor": armor_pts, "Mobility": drive_pts, "Equipment": kit_pts},
		"class": weight_class(float(d["mass_t"])),
	}

## The numbers that matter for choosing this part, in one short line.
static func describe(slot: String, id: String) -> String:
	var p := part(slot, id)
	match slot:
		"hull":
			return "ring %d mm, bay %.1f m³, front %d-%d mm at %d°" % [p["ring_mm"], p["bay_m3"], p["front_mm"][0], p["front_mm"][2], p["front_deg"]]
		"turret":
			var s := "%d crew, guns up to size %.1f, front %d-%d mm" % [p["crew"], p["gun_max"], p["front_mm"][0], p["front_mm"][2]]
			return s + (", autoloader" if p.has("autoloader") else "")
		"gun":
			var best := 0.0
			for a in p["ammo"]:
				best = maxf(best, Ballistics.penetration_at(TankDB.ammo(a), 500.0))
			return "%d mm (best round %d mm) at 500 m, %.1f s, size %.1f" % [Ballistics.penetration_at(TankDB.ammo(p["ammo"][0]), 500.0), best, p["reload_s"], p["bulk"]]
		"engine":
			return "%d hp %s, %.1f t, %.1f m³" % [p["hp"], p["fuel"], p["mass_t"], p["vol_m3"]]
		"transmission":
			return "takes %d hp, %d km/h, turning x%.2f, %.1f m³, drive at the %s" % [p["max_hp"], p["top_speed_kmh"], p["turn"], p["vol_m3"], p["layout"]]
		"suspension":
			return "carries %d t, up to %d km/h, ride x%.2f" % [p["capacity_t"], p["top_speed_kmh"], p["ride"]]
		"tracks":
			return "%d mm wide, grip x%.2f" % [float(p["width_m"]) * 1000.0, p["grip"]]
		"traverse":
			return "%d°/s with a 7 t turret" % p["deg_s"]
		"sight":
			return "aim error x%.2f, spotting x%.2f" % [p["error"], p["spotting"]]
		"stabilizer":
			return "takes out %d%% of the shake on the move" % (float(p["hold"]) * 100.0)
		"loading":
			return "loading time x%.2f" % p["reload"]
		"stowage":
			return "ammo explosion risk x%.2f, loading x%.2f" % [p["det"], p["reload"]]
		"cupola":
			return "view x%.2f open, x%.2f closed" % [p["vision"], p["closed_vision"]]
		"fuel":
			return "fire risk x%.2f" % p["fire"]
		"radio":
			return "enemy reports within %d m" % p["report_m"]
		"firekit":
			return "fire fighting x%.1f" % p["fight"]
		"steel":
			return "strength x%.2f, splinters x%.2f, price x%.2f" % [p["quality"], p["spall"], p["cost"]]
		"hull_addon", "turret_addon":
			var bits: Array = []
			for z in p["add_mm"]:
				bits.append("%s +%d" % [z.trim_prefix("hull_").trim_prefix("turret_").replace("_", " "), p["add_mm"][z]])
			for z in p["heat_mm"]:
				if not p["add_mm"].has(z):
					bits.append("%s +%d vs HEAT" % [z.trim_prefix("hull_").trim_prefix("turret_").replace("_", " "), p["heat_mm"][z]])
			return ", ".join(bits) + (" mm" if not bits.is_empty() else "nothing added")
		"kit":
			return "%d kg" % (float(p["mass_t"]) * 1000.0)
	return ""

static func weight_class(mass: float) -> String:
	if mass < 20.0:
		return "Light"
	if mass < 38.0:
		return "Medium"
	return "Heavy" if mass < 75.0 else "Super-heavy"

## Registers the design as a playable tank and returns its tank id. The same design always
## gets the same id.
static func register(design: Dictionary) -> String:
	var id := "custom_%d" % hash(JSON.stringify(design, "", true))
	if not TankDB.has_tank(id):
		TankDB.add_custom(id, assemble(design))
	return id
