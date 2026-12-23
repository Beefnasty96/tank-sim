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

## The parts list a slot picks from. The three steel slots share one list.
static func table(slot: String) -> String:
	return "steel" if slot in ["steel_side", "steel_turret"] else slot

static func ids(slot: String) -> Array:
	return data()["parts"][table(slot)].keys()

static func part(slot: String, id: String) -> Dictionary:
	return data()["parts"][table(slot)].get(id, {})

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

# ---------------------------------------------------------------- side effects of parts

## Every part can carry "fx": what it does to the tank besides its own main numbers. Those in
## FX multiply (1 = no change), those in FX_ADD add up. [text, better when higher (+1) or lower (-1)]
const FX := {
	"hp": ["engine power", 1], "accel": ["acceleration", 1], "top": ["top speed", 1], "turn": ["hull turn", 1],
	"rev": ["reverse speed", 1], "cap": ["suspension load", 1], "ride": ["ride", 1], "sink": ["ground pressure", -1],
	"traverse": ["turret turn", 1], "elev": ["gun elevation speed", 1], "reload": ["loading time", -1],
	"aim": ["aiming error", -1], "disp": ["shot spread", -1], "shake": ["spread on the move", -1],
	"vel": ["shell speed", 1], "pen": ["penetration", 1], "spot": ["gunner's spotting", 1],
	"view": ["commander's view", 1], "closed": ["view with hatch shut", 1], "look": ["driver's and loader's view", 1],
	"seen": ["seen by enemies", -1], "hide": ["seen when still", -1], "noise": ["noise", -1], "flash": ["gives itself away firing", -1],
	"fire": ["fire risk", -1], "det": ["ammo explosion risk", -1], "spall": ["splinters inside", -1],
	"fight": ["fire fighting", 1], "report": ["error of enemy reports", -1],
}
const FX_ADD := {
	"protect": ["%+d%% crew protection", 100.0], "repair": ["%+d%% field repairs", 100.0], "dep": ["gun dips %+d°", 1.0],
	"up": ["gun rises %+d°", 1.0], "bay": ["%+.1f m³ engine bay", 1.0], "duck": ["%+d%% keeps enemy heads down", 100.0],
}

## All side effects of a design put together.
static func effects(design: Dictionary) -> Dictionary:
	var out := {}
	for k in FX:
		out[k] = 1.0
	for k in FX_ADD:
		out[k] = 0.0
	var parts: Dictionary = data()["parts"]
	for slot in parts:
		var fx: Dictionary = parts[slot].get(design.get(slot, ""), {}).get("fx", {})
		for k in fx:
			if FX.has(k):
				out[k] *= float(fx[k])
			else:
				out[k] += float(fx[k])
	return out

static func fx_text(p: Dictionary) -> String:
	var bits: Array = []
	var fx: Dictionary = p.get("fx", {})
	for k in fx:
		if FX.has(k):
			var pct := (float(fx[k]) - 1.0) * 100.0
			bits.append(("%s %+d%%" if absf(pct) >= 1.0 and is_equal_approx(pct, roundf(pct)) else "%s %+.1f%%") % [FX[k][0], pct])
		else:
			bits.append(FX_ADD[k][0] % (float(fx[k]) * FX_ADD[k][1]))
	return ", ".join(bits)

# ---------------------------------------------------------------- shapes

const SHAPE_SLOTS := ["glacis", "nose", "sides", "tail"]

## The hull with its angle parts applied. The slope a plate can really get is limited by the
## room the hull has: a long glacis must stop short of the turret, sides must leave a roof.
static func hull_of(design: Dictionary) -> Dictionary:
	var h := picked(design, "hull")
	var gl := picked(design, "glacis")
	var no := picked(design, "nose")
	var si := picked(design, "sides")
	var ta := picked(design, "tail")
	var ro := float(picked(design, "roof").get("roof", 1.0))
	var fl := float(picked(design, "floor").get("belly", 1.0))
	var reshaped := gl.has("deg") or no.has("low") or no.has("nfrac") or si.has("side") or ta.has("tail")
	if not reshaped and ro == 1.0 and fl == 1.0 and not no.has("lratio") and not si.has("sratio"):
		return h
	var was := h
	h = h.duplicate()
	h["roof_mm"] = float(h["roof_mm"]) * ro
	h["floor_mm"] = float(h["floor_mm"]) * fl
	if no.has("lratio"):
		h["lower_ratio"] = float(no["lratio"])
	if si.has("sratio"):
		h["side_lower_ratio"] = float(h.get("side_lower_ratio", 1.0)) * float(si["sratio"])
	if not reshaped:
		return h
	h.erase("detail")  # the photo-matched models only fit the real angles
	var L := float(h["length"])
	var H := float(h["height"])
	if no.has("nfrac"):
		h["nose_frac"] = float(no["nfrac"])
	if no.has("low"):
		h["lower_deg"] = _slope(float(no["low"]), H * float(h["nose_frac"]), L * 0.15)
	if gl.has("deg"):
		h.erase("pike_deg")
		h.erase("front_step")
		if gl.has("pike"):
			h["pike_deg"] = float(gl["pike"])
		if gl.has("step"):
			h["front_step"] = float(gl["step"])
	if gl.has("deg") or no.has("nfrac"):
		var room := L * 0.5 + float(h["turret_z"]) - float(h["ring_mm"]) / 2000.0 * 0.85 - float(h.get("front_step", 0.0))
		h["front_deg"] = _slope(float(gl.get("deg", h["front_deg"])), H * (1.0 - float(h["nose_frac"])), clampf(room, 0.25, L * 0.3))
	if si.has("side"):
		h["side_deg"] = _slope(float(si["side"]), H * (1.0 - float(h.get("sponson_frac", 0.45))), float(h["upper_width"]) * 0.15)
	if ta.has("tail"):
		h["rear_deg"] = _slope(float(ta["tail"]), H, L * 0.15)
	# Sloped plates take room away from the people and machines behind them.
	var dside := float(h["side_deg"]) - minf(float(was["side_deg"]), 35.0)
	h["bay_m3"] = float(h["bay_m3"]) * clampf(1.0 - 0.006 * dside - 0.004 * (float(h["rear_deg"]) - float(was["rear_deg"])), 0.6, 1.25)
	h["cramp"] = 0.0012 * (float(h["front_deg"]) - float(was["front_deg"])) + 0.002 * dside
	return h

## The turret with its angle, gun shield and roof parts applied.
static func turret_of(design: Dictionary) -> Dictionary:
	var t := picked(design, "turret")
	var tf := picked(design, "tfront")
	var ts := picked(design, "tside")
	var ma := picked(design, "mantlet")
	var ro := float(picked(design, "roof").get("roof", 1.0))
	if ro == 1.0 and not tf.has("deg") and not ts.has("deg") and not ma.has("style"):
		return t
	var was := t
	t = t.duplicate()
	t["roof_mm"] = float(t["roof_mm"]) * ro
	if ma.has("style"):
		t["mantlet_ratio"] = float(ma["mratio"])
		t["mantlet"] = ma["style"]
		t["new_mantlet"] = true
	if not tf.has("deg") and not ts.has("deg"):
		return t
	t.erase("detail")
	if t["style"] == "dome":
		t["style"] = "cast"
		t["was_dome"] = true
	var th := float(t["height"])
	if tf.has("deg"):
		# A steeper front makes the turret nose a little longer.
		var want := th * tan(deg_to_rad(float(tf["deg"])))
		t["len_front"] = clampf(want / 0.5, float(t["len_front"]), float(t["len_front"]) + 0.55)
		t["front_deg"] = _slope(float(tf["deg"]), th, float(t["len_front"]) * 0.5)
	if ts.has("deg"):
		t["side_deg"] = _slope(float(ts["deg"]), th, minf(float(t["front_width"]), float(t["rear_width"])) * 0.5 * 0.45)
	t["cramp"] = 0.0012 * (float(t["front_deg"]) - float(was["front_deg"])) + 0.0025 * (float(t["side_deg"]) - float(was["side_deg"]))
	return t

## The steepest slope up to `deg` that fits when a plate `rise` high may lean in by `room`.
static func _slope(deg: float, rise: float, room: float) -> float:
	return roundf(minf(deg, rad_to_deg(atan(room / maxf(rise, 0.05)))))

## The gun with its barrel and muzzle parts applied.
static func gun_of(design: Dictionary) -> Dictionary:
	var g := picked(design, "gun")
	var len := float(picked(design, "barrel").get("len", 1.0))
	var brake: String = picked(design, "muzzle").get("brake", "")
	if len == 1.0 and brake == "":
		return g
	g = g.duplicate()
	g["barrel_cal"] = float(g["barrel_cal"]) * len
	if brake != "":
		g["brake"] = "none" if brake == "evac" else ("double" if brake == "combo" else brake)
		g["evac"] = brake in ["evac", "combo"]
		g["changed"] = true
	elif len != 1.0:
		g["changed"] = true
	return g

static func bay_of(design: Dictionary) -> float:
	var bay := float(hull_of(design)["bay_m3"])
	for s in ["cooling", "floor"]:
		bay += float(picked(design, s).get("fx", {}).get("bay", 0.0))
	return maxf(bay, 1.0)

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
			var bay := bay_of(design)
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
			# Tanks saved before a slot existed: plain standard part, or the steel the hull is made of.
			design[id] = design["steel"] if table(id) == "steel" and id != "steel" else ids(id)[0]
	if why_not(design, "turret", design["turret"]) != "":
		var ring := float(picked(design, "hull")["ring_mm"])
		_swap(design, "turret", "ring_mm", ring, notes)
	if why_not(design, "gun", design["gun"]) != "":
		_swap(design, "gun", "bulk", float(picked(design, "turret")["gun_max"]), notes)
	if why_not(design, "engine", design["engine"]) != "":
		var bay := bay_of(design)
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
			if why_not(design, "engine", design["engine"]) != "":
				design["engine"] = "saurer"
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

## Parts whose weight assemble() counts by name.
const WEIGHED := ["hull", "turret", "gun", "engine", "transmission", "suspension", "tracks", "traverse", "cupola", "stabilizer", "loading", "stowage", "fuel"]

## Which of the three steels a plate is made of.
static func steel_area(zone: String) -> String:
	if zone.begins_with("turret") or zone == "mantlet":
		return "turret"
	return "front" if zone.begins_with("hull_front") else "side"

const ZONES_HULL := ["hull_front_upper", "hull_front_lower", "hull_side_upper", "hull_side_lower", "hull_rear", "hull_roof"]

## Works out the whole tank. Never fails: an overweight tank just comes out slow, and
## stats.problems says why it can't be fielded.
static func assemble(design: Dictionary) -> Dictionary:
	var fx := effects(design)
	var h := hull_of(design)
	var t := turret_of(design)
	var g := gun_of(design)
	var e := picked(design, "engine")
	var tr := picked(design, "transmission")
	var su := picked(design, "suspension")
	var tk := picked(design, "tracks")
	var cup := picked(design, "cupola")
	var sight := picked(design, "sight")
	var stow := picked(design, "stowage")
	var fuel := picked(design, "fuel")
	var stab := picked(design, "stabilizer")
	var load := picked(design, "loading")
	var drive := picked(design, "traverse")
	var steels := {"front": picked(design, "steel"), "side": picked(design, "steel_side"), "turret": picked(design, "steel_turret")}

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
	# Millimetres added by plates, skirts and gear hung on the outside.
	var add := {}
	var heat := {}
	for slot in ["hull_addon", "turret_addon"]:
		var p := picked(design, slot)
		for z in p["add_mm"]:
			add[z] = float(add.get(z, 0.0)) + float(p["add_mm"][z])
		for z in p["heat_mm"]:
			heat[z] = float(heat.get(z, 0.0)) + float(p["heat_mm"][z])
	for slot in ["skirts", "kit", "paint"]:
		var p := picked(design, slot)
		for z in ["hull_side_upper", "hull_side_lower"]:
			if not (z == "hull_side_upper" and p.get("style", "") == "half"):
				add[z] = float(add.get(z, 0.0)) + float(p.get("add_s", 0.0))
			heat[z] = float(heat.get(z, 0.0)) + float(p.get("heat_s", 0.0))
		add["hull_front_lower"] = float(add.get("hull_front_lower", 0.0)) + float(p.get("add_l", 0.0))
	var armor := {}
	for z in bare:
		var st: Dictionary = steels[steel_area(z)]
		armor[z] = {"thickness_mm": snappedf(float(bare[z][0]) * float(st["quality"]) + float(add.get(z, 0.0)), 0.5), "angle_deg": bare[z][1],
			"plate_mm": float(bare[z][0]), "spall": float(st["spall"])}
		if float(heat.get(z, 0.0)) > 0.0:
			armor[z]["heat_mm"] = heat[z]
		if st.has("vs"):
			armor[z]["vs"] = st["vs"]
		for k in ["under", "over"]:
			if st.has(k):
				armor[z][k] = st[k]

	# ---- model dimensions (what tank.gd builds its plates from)
	var model := _model(design, h, t, g, cup, stow, fuel, tr, tk)

	# ---- weight, from plate areas
	var ar := plate_areas(model, armor)
	var hull_armor := 0.0
	var price := 0.0  # tonnes of armor, counting what each steel costs and what its slope is worth
	var was_h := picked(design, "hull")
	var was_t := picked(design, "turret")
	var drawn := {"hull_front_upper": was_h["front_deg"], "hull_front_lower": was_h["lower_deg"], "hull_side_upper": was_h["side_deg"],
		"hull_rear": was_h["rear_deg"], "turret_front": was_t["front_deg"], "turret_side": was_t["side_deg"]}
	var turret_armor := 0.0
	var curved := 0.8 if t["style"] == "dome" or t.has("was_dome") else 1.0  # curved plates cover the same space with less steel
	for z in bare:
		var st: Dictionary = steels[steel_area(z)]
		var tonnes: float = ar[z] * float(bare[z][0]) * STEEL_T_M3 / 1000.0 * float(st.get("dens", 1.0))
		if z in ZONES_HULL:
			hull_armor += tonnes
		else:
			tonnes *= curved
			turret_armor += tonnes
		var worth := 1.0
		if drawn.has(z):
			worth = cos(deg_to_rad(minf(drawn[z], 75.0))) / cos(deg_to_rad(minf(float(bare[z][1]), 75.0)))
		price += tonnes / float(st.get("dens", 1.0)) * float(st["cost"]) * worth
	var belly: float = (ar["floor"] * float(h["floor_mm"]) + ar["sponson_floor"] * 10.0) * STEEL_T_M3 / 1000.0
	hull_armor += belly
	price += belly
	var track_t := 2.0 * 2.3 * float(h["length"]) * float(tk["width_m"]) * float(tk["kg_m2"]) / 1000.0
	var ammo_t := 0.25 + 0.011 * float(g["caliber_mm"])
	# Small parts: whatever has a weight of its own and is not counted by name below.
	var small := {"Gun": 0.0, "Engine": 0.0, "Drive": 0.0, "Armor": 0.0, "": 0.0}
	var on_turret := 0.0
	for s in slots():
		if s["kind"] == "part" and not (s["id"] in WEIGHED):
			var kg := float(picked(design, s["id"]).get("mass_t", 0.0))
			small[s["tab"] if small.has(s["tab"]) else ""] += kg
			if s.get("rides", "") == "turret":
				on_turret += kg
	var parts_t := {
		"Hull armor": hull_armor,
		"Turret armor": turret_armor,
		"Gun and ammunition": float(g["mass_t"]) + ammo_t + float(stow["mass_t"]) + float(load["mass_t"]) + float(stab["mass_t"]) + small["Gun"],
		"Engine and drive": float(e["mass_t"]) * 1.35 + float(tr["mass_t"]) + float(fuel["mass_t"]) + (0.25 if tr["layout"] == "front" else 0.0) + small["Engine"],
		"Suspension and tracks": float(su["mass_t"]) + track_t + small["Drive"],
		"Add-on armor": small["Armor"],
	}
	# Hull framing, final drives, hatches, seats, crew, tools: grows with the hull.
	parts_t["Structure, crew and gear"] = 0.4 + float(h.get("frame", 1.0)) * 0.0105 * pow(float(h["length"]) * float(h["width"]), 2.0) + 0.035 * (hull_armor + turret_armor) \
		+ float(cup["mass_t"]) + float(drive["mass_t"]) + small[""]
	var mass := 0.0
	for k in parts_t:
		mass += parts_t[k]

	# ---- mobility
	var hp := roundf(minf(float(e["hp"]) * fx["hp"], float(tr["max_hp"])))
	var hpt := hp / mass
	var capacity: float = float(su["capacity_t"]) * fx["cap"]
	var load_ratio := mass / capacity
	var over := clampf((load_ratio - 1.0) / (OVERLOAD_LIMIT - 1.0), 0.0, 1.0)
	var contact := 0.62 * float(h["length"])
	var pressure: float = mass / (2.0 * float(tk["width_m"]) * contact) / 10.0 * fx["sink"]  # kg/cm2
	var soft := clampf(1.0 - 0.16 * maxf(0.0, pressure - 0.95), 0.7, 1.0)
	var slow := (1.0 - 0.5 * over) * soft
	var top := minf(3.25 * hpt, minf(float(tr["top_speed_kmh"]), float(su["top_speed_kmh"]))) * slow * float(fx["top"])
	var hull_turn := 28.0 * float(tr["turn"]) * float(su["turn"]) * float(tk["grip"]) * float(fx["turn"]) \
		* pow(clampf(hpt / 14.0, 0.4, 1.7), 0.4) * pow(35.0 / maxf(mass, 12.0), 0.25) * slow
	var turret_t: float = maxf(turret_armor + float(g["mass_t"]) + on_turret + float(cup["mass_t"]) + 0.6, 0.8)
	var traverse: float = minf(float(drive["deg_s"]) * pow(7.0 / turret_t, 0.55), float(drive["max_deg_s"])) * fx["traverse"]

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
	reload *= float(stow["reload"]) * float(fx["reload"]) * clampf(1.0 + float(h.get("cramp", 0.0)) + float(t.get("cramp", 0.0)), 0.88, 1.2)
	reload = snappedf(maxf(reload, 2.0), 0.1)
	var elev: Array = t["elevation_deg"].duplicate()
	elev[0] = float(elev[0]) * (1.0 - 0.3 * cramped)  # a big breech hits the roof sooner
	elev[0] = maxf(float(elev[0]) - fx["dep"], -20.0)
	elev[1] = maxf(float(elev[1]) + fx["up"], 8.0)
	var shells: Array = []
	for a in g["ammo"]:
		shells.append(TankDB.tuned(a, fx["vel"], fx["pen"]))
	var kit := picked(design, "crewkit")

	var out := {
		"name": String(design.get("name", "Custom tank")),
		"nation": kit["nation"],
		"crew_look": {"look": {"us": "USA", "su": "USSR", "de": "Germany"}[kit["look"]], "tint": kit.get("tint", "")},
		"year": _newest_year(design),
		"mass_t": snappedf(mass, 0.1),
		"engine_hp": hp,
		"top_speed_kmh": snappedf(maxf(top, 4.0), 0.1),
		"turret_traverse_deg_s": snappedf(traverse, 0.1),
		"hull_traverse_deg_s": snappedf(hull_turn, 0.1),
		"crew": 5,
		"armor": armor,
		"gun": {"name": g["name"], "caliber_mm": g["caliber_mm"], "reload_s": reload, "elevation_deg": elev, "ammo": shells},
		"model": model,
		"ammo_fire_chance": 0.1,
		"design": design.duplicate(),
		# Equipment effects read by tank.gd, ai_driver.gd, damage_model.gd and main.gd.
		"sight": {"low_fov": sight["low_fov"], "high_fov": sight["high_fov"], "error": float(sight["error"]) * (1.25 if crew_n == 1 else 1.0) * fx["aim"],
			"spotting": float(sight["spotting"]) * fx["spot"]},
		"vision": {"open": float(cup["vision"]) * {1: 0.6, 2: 0.8}.get(crew_n, 1.0) * fx["view"],
			"closed": float(cup["closed_vision"]) * {1: 0.6, 2: 0.8}.get(crew_n, 1.0) * fx["closed"], "others": fx["look"]},
		"spread_mrad": snappedf(0.2 * fx["disp"], 0.01),
		"move_spread_mrad": snappedf(10.0 * (1.0 - float(stab["hold"])) / (float(su["ride"]) * fx["ride"]) * fx["shake"], 0.1),
		"fire_speed_ms": 8.0 if float(stab["hold"]) >= 0.7 else (5.0 if float(stab["hold"]) >= 0.5 else 1.0),
		"accel": fx["accel"],
		"elevation_speed": 5.0 * fx["elev"],
		"reverse": minf(float(tr["reverse"]) * fx["rev"], 1.0),
		"report_error_m": float(picked(design, "radio")["report_m"]) * fx["report"],
		"fire_fighting": float(picked(design, "firekit")["fight"]) * fx["fight"],
		"fire_factor": float(fuel["fire"]) * (0.55 if e["fuel"] == "diesel" else 1.0) * fx["fire"],
		"detonation_factor": float(stow["det"]) * fx["det"],
		"spall_factor": fx["spall"],
		"crew_protection": clampf(fx["protect"], -0.1, 0.6),
		"field_repair": maxf(fx["repair"], 0.0),
		# How easily this tank is picked out: always, standing still, moving, and just after firing.
		"signature": {"seen": fx["seen"], "still": fx["hide"], "noise": fx["noise"], "flash": fx["flash"], "duck": clampf(fx["duck"], 0.0, 0.4)},
	}
	out["interior"] = _interior(h, t, g, cup, tr, stow, out)
	out["stats"] = _stats(design, out, parts_t, load_ratio, pressure, capacity, price)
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
		"turret_front": float(m["turret_front_width"]) * th * 0.8 / maxf(cos(deg_to_rad(float(armor["turret_front"]["angle_deg"]))), 0.5),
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
		out.append([y, [maxf(hf - ix, 0.2), maxf(hr - ix, 0.2), maxf(lf - minf(y * tf, lf * 0.5) - ex, 0.25),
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
		"turret_lean": [lf * 0.5, minf(float(t["front_width"]), float(t["rear_width"])) * 0.3],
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
	if float(d["engine_hp"]) >= float(picked(design, "transmission")["max_hp"]) and float(picked(design, "engine")["hp"]) > float(d["engine_hp"]):
		warnings.append("Gearbox only takes %d hp" % picked(design, "transmission")["max_hp"])
	if pressure > 1.25:
		warnings.append("Narrow tracks: sinks in soft ground")
	if d["engine_hp"] / d["mass_t"] < 7.0:
		warnings.append("Underpowered")
	# Points: what the tank is worth. The enemy designs to the same number.
	var gun_pts := pow(maxf(pen * 0.75 + best * 0.25, 20.0) / 10.0, 1.6) * pow(8.0 / float(d["gun"]["reload_s"]), 0.6)
	gun_pts *= 1.0 + 0.2 * (1.0 - float(d["sight"]["error"])) + 0.1 * float(picked(design, "stabilizer")["hold"]) + 0.05 * (1.0 - float(d["spread_mrad"]) / 0.2) \
		+ 0.08 * (1.0 - float(d["move_spread_mrad"]) / 10.0)
	var armor_pts := armor_t * 6.0 + float(parts_t["Add-on armor"]) * 5.0 + 0.04 * (float(a["hull_side_upper"].get("heat_mm", 0.0)) + float(a["hull_front_upper"].get("heat_mm", 0.0)))
	var drive_pts := float(d["engine_hp"]) * 0.08 + float(d["top_speed_kmh"]) * 0.6 + float(d["turret_traverse_deg_s"]) * 0.6 \
		+ 14.0 * (float(d["accel"]) - 1.0) + 0.25 * (float(d["hull_traverse_deg_s"]) - 28.0) + 8.0 * (float(d["reverse"]) - 0.22)
	var sg: Dictionary = d["signature"]
	var hidden := 40.0 * (1.0 - float(sg["seen"])) + 22.0 * (1.0 - float(sg["still"])) + 8.0 * (1.0 - float(sg["noise"])) + 8.0 * (1.0 - float(sg["flash"])) + 25.0 * float(sg["duck"])
	var kit_pts := 10.0 * float(d["vision"]["open"]) + 8.0 * float(d["vision"]["closed"]) + 5.0 * (float(d["vision"]["others"]) - 1.0) + 10.0 * (float(d["sight"]["spotting"]) - 1.0) \
		+ 4.0 * float(d["fire_fighting"]) + 12.0 * (1.1 - float(d["detonation_factor"])) + 8.0 * (1.0 - float(d["fire_factor"])) + (430.0 - float(d["report_error_m"])) * 0.03 \
		+ hidden + 45.0 * float(d["crew_protection"]) + 14.0 * (1.0 - float(d["spall_factor"])) + 7.0 * minf(float(d["field_repair"]), 2.0)
	kit_pts = maxf(kit_pts, 2.0)
	return {
		"weights": parts_t, "load_ratio": load_ratio, "capacity_t": capacity, "pressure": pressure,
		"hp_per_t": float(d["engine_hp"]) / float(d["mass_t"]), "pen_500": pen, "pen_best": best,
		"front_mm": front, "side_mm": minf(los_mm(a["hull_side_upper"]), los_mm(a["turret_side"])),
		"problems": problems, "warnings": warnings,
		"points": int(round(gun_pts + armor_pts + drive_pts + kit_pts)),
		"points_split": {"Firepower": gun_pts, "Armor": armor_pts, "Mobility": drive_pts, "Equipment": kit_pts},
		"class": weight_class(float(d["mass_t"])),
	}

## The numbers that matter for choosing this part, in one short text. `design` shows what an
## angle really comes to on that tank.
static func describe(slot: String, id: String, design := {}) -> String:
	var p := part(slot, id)
	var bits: Array = []
	var main := _describe_main(slot, p, design)
	if main != "":
		bits.append(main)
	var fx := fx_text(p)
	if fx != "":
		bits.append(fx)
	if float(p.get("add_s", 0.0)) > 0.0 or float(p.get("heat_s", 0.0)) > 0.0:
		bits.append("sides +%d mm, +%d vs HEAT" % [p.get("add_s", 0), float(p.get("heat_s", 0)) + float(p.get("add_s", 0))])
	if p.has("add_l"):
		bits.append("lower front +%d mm" % p["add_l"])
	var kg := float(p.get("mass_t", 0.0)) * 1000.0
	if absf(kg) >= 1.0 and not (slot in ["gun", "engine", "transmission"]):
		bits.append(("%+d kg" % roundi(kg)) if absf(kg) < 1000.0 else "%.1f t" % (kg / 1000.0))
	return ", ".join(bits) if not bits.is_empty() else "standard"

static func _angle_text(design: Dictionary, wanted: float, real: float) -> String:
	return "%d°" % wanted if design.is_empty() or absf(wanted - real) < 1.0 else "%d° wanted, %d° is all that fits" % [wanted, real]

static func _describe_main(slot: String, p: Dictionary, design: Dictionary) -> String:
	var d := design.duplicate()
	if not d.is_empty() and p.has("name") and slot in ["glacis", "nose", "sides", "tail", "tfront", "tside"]:
		d[slot] = data()["parts"][slot].find_key(p)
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
			var kinds: Array = []
			for a in p["ammo"]:
				var kind: String = SHELL_KINDS.get(TankDB.ammo(a)["type"], TankDB.ammo(a)["type"])
				if not kind in kinds:
					kinds.append(kind)
			return "%d mm (best round %d mm) at 500 m, %.1f s, size %.1f. %d rounds: %s" % [Ballistics.penetration_at(TankDB.ammo(p["ammo"][0]), 500.0), best, p["reload_s"], p["bulk"], p["ammo"].size(), ", ".join(kinds)]
		"engine":
			return "%d hp %s, %.1f t, %.1f m³" % [p["hp"], p["fuel"], p["mass_t"], p["vol_m3"]]
		"transmission":
			return "takes %d hp, %d km/h, turning x%.2f, %.1f t, %.1f m³, drive at the %s" % [p["max_hp"], p["top_speed_kmh"], p["turn"], p["mass_t"], p["vol_m3"], p["layout"]]
		"suspension":
			return "carries %d t, up to %d km/h, ride x%.2f" % [p["capacity_t"], p["top_speed_kmh"], p["ride"]]
		"tracks":
			return "%d mm wide, grip x%.2f, %d kg per m²" % [float(p["width_m"]) * 1000.0, p["grip"], p["kg_m2"]]
		"traverse":
			return "%d°/s with a 7 t turret, %d°/s at most" % [p["deg_s"], p["max_deg_s"]]
		"sight":
			return "aim error x%.2f, spotting x%.2f, zoom to %.1f°" % [p["error"], p["spotting"], p["high_fov"]]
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
		"steel", "steel_side", "steel_turret":
			return steel_text(p)
		"hull_addon", "turret_addon":
			var bits: Array = []
			for z in p["add_mm"]:
				bits.append("%s +%d" % [z.trim_prefix("hull_").trim_prefix("turret_").replace("_", " "), p["add_mm"][z]])
			for z in p["heat_mm"]:
				if not p["add_mm"].has(z):
					bits.append("%s +%d vs HEAT" % [z.trim_prefix("hull_").trim_prefix("turret_").replace("_", " "), p["heat_mm"][z]])
			return ", ".join(bits) + (" mm" if not bits.is_empty() else "nothing added")
		"glacis":
			if not p.has("deg"):
				return "" if d.is_empty() else "%d°" % picked(d, "hull")["front_deg"]
			return _angle_text(d, p["deg"], 0.0 if d.is_empty() else float(hull_of(d)["front_deg"])) + (" swept back %d°" % p["pike"] if p.has("pike") else "")
		"nose":
			var bits: Array = []
			if p.has("low"):
				bits.append(_angle_text(d, p["low"], 0.0 if d.is_empty() else float(hull_of(d)["lower_deg"])))
			if p.has("nfrac"):
				bits.append("%d%% of the front is lower plate" % (float(p["nfrac"]) * 100.0))
			if p.has("lratio"):
				bits.append("%d%% as thick as the front plate" % (float(p["lratio"]) * 100.0))
			return ", ".join(bits)
		"sides":
			if p.has("sratio"):
				return "lower sides %+d%% thickness" % ((float(p["sratio"]) - 1.0) * 100.0)
			if p.has("side"):
				return _angle_text(d, p["side"], 0.0 if d.is_empty() else float(hull_of(d)["side_deg"])) + ("" if d.is_empty() else ", engine bay %.1f m³" % bay_of(d))
		"tail":
			if p.has("tail"):
				return _angle_text(d, p["tail"], 0.0 if d.is_empty() else float(hull_of(d)["rear_deg"])) + ("" if d.is_empty() else ", engine bay %.1f m³" % bay_of(d))
		"tfront", "tside":
			if p.has("deg"):
				return _angle_text(d, p["deg"], 0.0 if d.is_empty() else float(turret_of(d)["front_deg" if slot == "tfront" else "side_deg"]))
		"mantlet":
			if p.has("mratio"):
				return "%d%% as thick as the turret front" % (float(p["mratio"]) * 100.0)
		"roof":
			if float(p["roof"]) != 1.0:
				return "roof plates %+d%%" % ((float(p["roof"]) - 1.0) * 100.0)
		"floor":
			if float(p["belly"]) != 1.0:
				return "belly plate %+d%%" % ((float(p["belly"]) - 1.0) * 100.0)
		"barrel":
			if float(p.get("len", 1.0)) != 1.0:
				return "%+d%% length" % ((float(p["len"]) - 1.0) * 100.0)
	return ""

const SHELL_KINDS := {"SMOKE": "smoke"}
const SHELL_NAMES := {"HE": "high explosive", "HESH": "squash head", "AP": "plain shot", "APHE": "uncapped shells", "APCBC": "capped shells", "APCR": "tungsten", "APDS": "sabot", "HEAT": "HEAT"}

static func steel_text(p: Dictionary) -> String:
	var bits: Array = ["strength x%.2f" % p["quality"], "splinters x%.2f" % p["spall"], "price x%.2f" % p["cost"]]
	if p.has("dens"):
		bits.append("weight x%.2f" % p["dens"])
	for k in p.get("vs", {}):
		bits.append("%s %+d%%" % [SHELL_NAMES[k], roundi((float(p["vs"][k]) - 1.0) * 100.0)])
	if p.has("under"):
		bits.append("small shells %+d%%" % roundi((float(p["under"]) - 1.0) * 100.0))
	if p.has("over"):
		bits.append("big shells %+d%%" % roundi((float(p["over"]) - 1.0) * 100.0))
	return ", ".join(bits)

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
