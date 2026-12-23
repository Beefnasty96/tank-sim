## Outside models for tanks built from parts. Hulls and turrets are shaped from the same
## dimensions that place their armor plates, so what you see is what a shell hits. Running
## gear, gun, cupola, add-on armor, outside gear, paint and markings each follow their part.
## The Sherman, T-34 and Panther hulls and turrets reuse the photo-matched models.
class_name CustomModels
extends RefCounted

const K := preload("res://scripts/mesh_kit.gd")
const CM := preload("res://scripts/crew_models.gd")

static func build(t) -> void:
	var d: Dictionary = t.data["design"]
	var h := TankBuilder.hull_of(d)
	var tu := TankBuilder.turret_of(d)
	var g := TankBuilder.gun_of(d)
	var paint: Array = TankBuilder.picked(d, "paint")["colors"]
	var base := Color(paint[0][0], paint[0][1], paint[0][2])
	var m := {
		"custom": true,
		"base": t._mat(base), "turret": t._mat(base),
		"dark": t._mat(base.darkened(0.35)), "track": t._mat(Color(0.16, 0.15, 0.14)),
		"rubber": t._mat(Color(0.1, 0.1, 0.1)), "metal": t._mat(Color(0.22, 0.22, 0.21)),
		"glass": t._mat(Color(0.15, 0.2, 0.22)), "wood": t._mat(Color(0.42, 0.31, 0.2)),
		"sand": t._mat(Color(0.55, 0.49, 0.36)), "stone": t._mat(Color(0.6, 0.59, 0.56)),
		"canvas": t._mat(Color(0.36, 0.34, 0.24)), "leaf": t._mat(Color(0.2, 0.33, 0.13)),
	}
	_camouflage([m["base"], m["turret"]], String(TankBuilder.picked(d, "camo")["pattern"]), paint)
	var hull := Node3D.new()
	hull.name = "HullVisual"
	t.add_child(hull)
	var tur := Node3D.new()
	tur.name = "TurretVisual"
	t.turret.add_child(tur)
	var gun := Node3D.new()
	gun.name = "GunVisual"
	t.gun_pivot.add_child(gun)
	t.visuals.append_array([hull, tur, gun])

	var s := _shape(t.model, t.data["armor"], h, tu)
	match h.get("detail", ""):
		"sherman": TankModels.sherman_hull(hull, m)
		"t34": TankModels.t34_hull(hull, m)
		"panther": TankModels.panther_hull(hull, m)
		_: _hull(hull, h, s, TankBuilder.picked(d, "engine"), d["exhaust"], m)
	_gear(hull, d, h, s, m)
	_hull_addon(hull, String(TankBuilder.picked(d, "hull_addon")["style"]), h, s, m)
	_skirts(hull, String(TankBuilder.picked(d, "skirts")["style"]), s, m)
	match tu.get("detail", ""):
		"sherman": TankModels.sherman_turret(tur, m)
		"t34": TankModels.t34_turret(tur, m)
		"panther": TankModels.panther_turret(tur, m)
		_: _turret(tur, tu, s, m)
	_cupola(tur, String(TankBuilder.picked(d, "cupola")["style"]), tu, s, m)
	if d["sight"] in ["rangefinder", "em1_6"]:
		_rangefinder(tur, tu, m)
	_turret_addon(tur, gun, String(TankBuilder.picked(d, "turret_addon")["style"]), tu, s, m)
	if g.has("changed") or tu.has("new_mantlet"):
		_mantlet(gun, String(tu["mantlet"]), tu, g, s, m)
		_barrel(gun, g, float(t.model["barrel_length"]), m)
	elif tu.get("detail", "") == "sherman" and d["gun"] == "m3_75":
		TankModels.sherman_gun(gun, m)
	elif tu.get("detail", "") == "t34" and d["gun"] == "zis_85":
		TankModels.t34_gun(gun, m)
	elif tu.get("detail", "") == "panther" and d["gun"] == "kwk42_75":
		TankModels.panther_gun(gun, m)
	else:
		_mantlet(gun, String(tu["mantlet"]), tu, g, s, m)
		_barrel(gun, g, float(t.model["barrel_length"]), m)
	_kit(hull, tur, String(TankBuilder.picked(d, "kit")["style"]), h, tu, s, m)
	_foliage(hull, tur, d["foliage"], tu, s, m)
	_lights(hull, tur, gun, d["lights"], h, tu, s, m)
	_markings(hull, tur, String(TankBuilder.picked(d, "marking")["style"]), h, tu, s, d)
	for n in [hull, tur, gun]:
		K.merge(n)

## The shape numbers every piece needs, worked out once. Same formulas as Tank._build.
static func _shape(md: Dictionary, armor: Dictionary, h: Dictionary, tu: Dictionary) -> Dictionary:
	var L := float(md["hull_length"])
	var H := float(md["hull_height"])
	var cl := float(md["clearance"])
	var hl := H * float(md["nose_frac"])
	var hu := H - hl
	var tl := float(md["turret_length"])
	var step := float(md.get("front_step", 0.0))
	var s := {
		"L": L, "H": H, "cl": cl, "top": cl + H, "W": float(md["hull_width"]), "WU": float(md["upper_width"]),
		"WL": float(md["lower_width"]), "yn": cl + hl, "fy": cl + H * float(md["sponson_frac"]),
		"du": minf(hu * tan(deg_to_rad(float(h["front_deg"]))), L * 0.3),
		"dl": minf(hl * tan(deg_to_rad(float(h["lower_deg"]))), L * 0.15),
		"dr": minf(H * tan(deg_to_rad(float(h["rear_deg"]))), L * 0.15),
		"side": tan(deg_to_rad(float(h["side_deg"]))), "front": -L * 0.5, "rear": L * 0.5, "step": step,
		"pike": tan(deg_to_rad(float(h.get("pike_deg", 0.0)))), "tz": float(md["turret_z"]), "th": float(md["turret_height"]),
		"cx": float(md["commander_eye"][0]), "cz": float(md["commander_eye"][2]), "ctop": float(md["commander_eye"][1]) - 0.42,
		"driver": md["driver_eye"], "loader": md["loader_eye"], "tl": tl, "gx": signf(float(md["gunner_eye"][0])),
		"layout": md["layout"], "firewall": md["firewall"], "ring": float(tu["ring_mm"]) / 2000.0,
	}
	# Side plates lean in at most 15% of the width, like the armor plates.
	s["side"] = minf(s["side"], s["WU"] * 0.15 / maxf(s["top"] - s["fy"], 0.1))
	s["foot_z"] = s["front"] + step  # where the upright front plate starts
	return s

# ---------------------------------------------------------------- hull

## One horizontal slice of the hull: z of the front and rear edge, half width, how far the
## front corners are cut off, and how far a pike nose sweeps back. Eight points.
static func _slice(y: float, zf: float, zr: float, hw: float, corner: float, pike: float) -> Array:
	var sweep := hw * pike
	var c := minf(corner, hw * 0.5)
	return [y, PackedVector2Array([Vector2(0, zf), Vector2(hw - c, zf + sweep * (hw - c) / hw), Vector2(hw, zf + sweep + c),
		Vector2(hw, zr - c * 0.4), Vector2(hw - c * 0.4, zr), Vector2(-hw + c * 0.4, zr), Vector2(-hw, zr - c * 0.4), Vector2(-hw, zf + sweep + c),
		Vector2(-hw + c, zf + sweep * (hw - c) / hw)])]

static func _hw_at(s: Dictionary, y: float) -> float:
	return s["WU"] * 0.5 - maxf(y - s["fy"], 0.0) * s["side"]

static func _hull(hull: Node3D, h: Dictionary, s: Dictionary, e: Dictionary, exhaust: String, m: Dictionary) -> void:
	var b: Material = m["base"]
	var front: float = s["front"]
	var rear: float = s["rear"]
	var fy: float = s["fy"]
	var yn: float = s["yn"]
	var top: float = s["top"]
	var cl: float = s["cl"]
	var corner := float(h.get("corner", 0.0))
	var wl: float = s["WL"] * 0.5
	var low := minf(fy, yn - 0.03)
	var rear_at := func(y: float) -> float: return rear - s["dr"] * (y - cl) / s["H"]
	var lower_z := func(y: float) -> float: return front + s["dl"] * clampf((yn - y) / (yn - cl), 0.0, 1.0)
	# Tub between the tracks, then the upper hull over them.
	K.loft(hull, [_slice(cl, lower_z.call(cl), rear, wl, corner, s["pike"]), _slice(low, lower_z.call(low), rear_at.call(low), wl, corner, s["pike"])], b, false)
	var rings := [_slice(low, lower_z.call(low), rear_at.call(low), s["WU"] * 0.5, corner, s["pike"]),
		_slice(yn, front, rear_at.call(yn), _hw_at(s, yn), corner, s["pike"])]
	if s["step"] > 0.0:
		rings.append(_slice(yn + 0.08, s["foot_z"], rear_at.call(yn + 0.08), _hw_at(s, yn + 0.08), corner, 0.0))
	rings.append(_slice(top, s["foot_z"] + s["du"], rear_at.call(top), _hw_at(s, top), corner, s["pike"]))
	K.loft(hull, rings, b, false)

	var dx: float = absf(s["driver"][0])
	var upright: bool = h["front_deg"] < 32
	var pz: float = s["foot_z"] + s["du"]
	var hw_top := _hw_at(s, top)
	var glacis := _glacis_frames(hull, s)
	var plate_len := Vector2(top - yn, s["du"]).length()
	var gx: float = dx / glacis[0]["stretch"]
	var on := func(x: float) -> Node3D: return glacis[0]["node"] if glacis.size() == 1 else (glacis[1]["node"] if x > 0.0 else glacis[0]["node"])
	var lx := func(x: float) -> float: return x if glacis.size() == 1 else x / glacis[0]["stretch"] - signf(x) * glacis[0]["mid"]
	# Bow machine gun ball on the right, driver's visor or vision slit on the left.
	var up := plate_len * 0.55
	K.sphere(on.call(gx), 0.13, 0.2, Vector3(lx.call(dx), 0.0, up), m["dark"])
	CM.limb(on.call(gx), Vector3(lx.call(dx), 0.05, up), Vector3(lx.call(dx), 0.05, up) + _forward_in(on.call(gx)) * 0.35, 0.016, m["metal"])
	if upright:
		K.box(on.call(-gx), Vector3(0.42, 0.07, 0.2), Vector3(lx.call(-dx), 0.03, up + 0.04), m["dark"])
		K.box(on.call(-gx), Vector3(0.28, 0.02, 0.04), Vector3(lx.call(-dx), 0.07, up + 0.05), m["glass"])
	else:
		K.box(on.call(-gx), Vector3(0.44, 0.04, minf(0.34, plate_len * 0.4)), Vector3(lx.call(-dx), 0.015, plate_len * 0.75), m["dark"])
		K.box(on.call(-gx), Vector3(0.16, 0.05, 0.05), Vector3(lx.call(-dx), 0.04, plate_len * 0.8), m["glass"])
	if h.get("riveted", false):
		for i in 9:
			var x := lerpf(-hw_top * 0.9, hw_top * 0.9, i / 8.0)
			for e2 in [0.06, plate_len - 0.06]:
				K.box(on.call(x), Vector3(0.035, 0.025, 0.035), Vector3(lx.call(x), 0.01, e2), b)
		for sd in [-1.0, 1.0]:
			for i in 14:
				for y in [fy + 0.06, top - 0.06]:
					K.box(hull, Vector3(0.025, 0.035, 0.035), Vector3(sd * (_hw_at(s, y) + 0.005), y, lerpf(pz, rear - s["dr"] - 0.2, i / 13.0)), b)
	# Hatches and periscopes on the roof, if there is room ahead of the turret.
	var room: float = s["tz"] - s["ring"] - pz
	if room > 0.3:
		for x in [-dx, dx]:
			K.cyl(hull, 0.24, 0.24, 0.04, Vector3(x, top + 0.015, pz + minf(room * 0.5, 0.45) + 0.05), m["dark"])
	for x in [-dx, dx]:
		TankModels._periscope(hull, Vector3(x, top + 0.04, pz + 0.12), m)
	# Fenders over the tracks, headlights and tow hooks.
	var w_out: float = s["W"] * 0.5
	var fw: float = w_out - wl
	for sd in [-1.0, 1.0]:
		if s["WU"] * 0.5 < w_out - 0.06:
			K.box(hull, Vector3(w_out - s["WU"] * 0.5 + 0.1, 0.03, s["L"] * 0.97), Vector3(sd * (w_out + s["WU"] * 0.5 - 0.1) * 0.5, fy + 0.02, 0), b)
		K.box(hull, Vector3(fw, 0.03, 0.45), Vector3(sd * (wl + fw * 0.5), fy - 0.03, front - 0.1), b, Vector3(-20, 0, 0))
		K.box(hull, Vector3(fw, 0.03, 0.3), Vector3(sd * (wl + fw * 0.5), fy - 0.03, rear + 0.04), b, Vector3(18, 0, 0))
		K.box(hull, Vector3(0.06, 0.12, 0.16), Vector3(sd * wl * 0.6, lerpf(cl, yn, 0.5), lower_z.call(lerpf(cl, yn, 0.5)) - 0.04 + s["pike"] * wl * 0.6), m["dark"])
		if h.get("skirt", false):
			# Armored bazooka plates that belong to this hull.
			var n := 4
			for i in n:
				K.box(hull, Vector3(0.025, 0.42, s["L"] * 0.84 / n - 0.03), Vector3(sd * (w_out + 0.01), fy - 0.2, (i - n * 0.5 + 0.5) * s["L"] * 0.84 / n), b)
	# Engine deck: grilles, fuel caps; exhausts on the rear plate.
	var z0: float = maxf(s["firewall"], s["tz"] + s["ring"] * 0.9) + 0.08
	var z1: float = rear_at.call(top) - 0.08
	if z1 - z0 > 0.3:
		var mid := (z0 + z1) * 0.5
		K.box(hull, Vector3(hw_top * 0.6, 0.05, (z1 - z0) * 0.9), Vector3(0, top + 0.02, mid), b)
		for sd in [-1.0, 1.0]:
			K.box(hull, Vector3(hw_top * 0.5, 0.03, (z1 - z0) * 0.85), Vector3(sd * hw_top * 0.64, top + 0.01, mid), m["dark"])
			for i in 6:
				K.box(hull, Vector3(hw_top * 0.48, 0.025, 0.03), Vector3(sd * hw_top * 0.64, top + 0.03, lerpf(z0, z1, 0.14 + i * 0.145)), b)
			K.cyl(hull, 0.06, 0.06, 0.03, Vector3(sd * hw_top * 0.3, top + 0.06, z0 + 0.15), m["dark"])
	var ey := lerpf(cl, top, 0.62)
	var ez: float = rear_at.call(ey)
	if exhaust in ["muffler", "twin_muffler"]:
		var drums := [0.0] if exhaust == "muffler" else [-wl * 0.45, wl * 0.45]
		for x in drums:
			K.cyl(hull, 0.2, 0.2, wl * (1.1 if exhaust == "muffler" else 0.7), Vector3(x, ey, ez + 0.22), m["metal"], Vector3(0, 0, 90), 16)
			K.cyl(hull, 0.05, 0.05, 0.25, Vector3(x + wl * 0.25, ey + 0.28, ez + 0.22), m["metal"])
	elif exhaust in ["high", "deflector"]:
		for x in [-0.45, 0.45]:
			K.cyl(hull, 0.07, 0.07, 0.75, Vector3(x, top + 0.1, rear_at.call(top) + 0.1), m["metal"])
			K.cyl(hull, 0.075, 0.07, 0.22, Vector3(x, top + 0.5, rear_at.call(top) + 0.18), m["metal"], Vector3(45, 0, 0))
		if exhaust == "deflector":
			K.box(hull, Vector3(wl * 1.5, 0.03, 0.5), Vector3(0, ey - 0.25, ez + 0.28), b, Vector3(-25, 0, 0))
	elif exhaust == "open":
		for x in [-0.6, -0.4, 0.4, 0.6]:
			K.cyl(hull, 0.055, 0.06, 0.5, Vector3(x, ey, ez + 0.2), m["metal"], Vector3(70, 0, 0))
	elif exhaust == "fishtail":
		for x in [-0.45, 0.45]:
			K.cyl(hull, 0.06, 0.06, 0.3, Vector3(x, ey, ez + 0.1), m["metal"], Vector3(80, 0, 0))
			K.box(hull, Vector3(0.34, 0.05, 0.22), Vector3(x, ey + 0.02, ez + 0.34), m["metal"], Vector3(-10, 0, 0))
	elif e["fuel"] == "diesel":
		for x in [-0.45, 0.45]:
			K.cyl(hull, 0.07, 0.08, 0.24, Vector3(x, ey, rear_at.call(ey) + 0.08), m["metal"], Vector3(75, 0, 0))
	else:
		K.cyl(hull, 0.13, 0.13, wl * 1.2, Vector3(0, ey - 0.1, rear_at.call(ey) + 0.15), m["metal"], Vector3(0, 0, 90))
		for x in [-wl * 0.72, wl * 0.72]:
			K.cyl(hull, 0.04, 0.04, 0.3, Vector3(x, ey + 0.02, rear_at.call(ey) + 0.15), m["metal"])
	K.box(hull, Vector3(0.28, 0.14, 0.14), Vector3(0, cl + 0.28, rear + 0.05), m["dark"])

## Frames lying on the front plate(s): origin at the foot of the plate, +Z runs up it and +Y
## points out of it. A pike nose has two, left and right.
static func _glacis_frames(hull: Node3D, s: Dictionary) -> Array:
	var y0: float = s["yn"] + (0.08 if s["step"] > 0.0 else 0.0)
	var lean := rad_to_deg(atan2(s["top"] - y0, maxf(s["du"], 0.001)))
	if s["pike"] <= 0.0:
		var n := Node3D.new()
		n.position = Vector3(0, y0, s["foot_z"])
		n.rotation_degrees = Vector3(-lean, 0, 0)
		hull.add_child(n)
		return [{"node": n, "mid": 0.0, "stretch": 1.0, "half": _hw_at(s, y0)}]
	var out := []
	var pk := atan(s["pike"])
	var hw := _hw_at(s, y0)
	for sd in [-1.0, 1.0]:
		var turn := Node3D.new()
		turn.position = Vector3(sd * hw * 0.5, y0, s["foot_z"] + hw * 0.5 * s["pike"])
		turn.rotation = Vector3(0, -sd * pk, 0)
		hull.add_child(turn)
		var n := Node3D.new()
		n.rotation_degrees = Vector3(-rad_to_deg(atan2(s["top"] - y0, maxf(s["du"] * cos(pk), 0.001))), 0, 0)
		turn.add_child(n)
		out.append({"node": n, "mid": hw * 0.5 / cos(pk), "stretch": cos(pk), "half": hw * 0.5 / cos(pk)})
	return out

## Straight ahead (-Z of the tank) seen from inside a glacis frame.
static func _forward_in(n: Node3D) -> Vector3:
	var b := n.transform.basis
	if n.get_parent() is Node3D and n.get_parent().name != "HullVisual":
		b = (n.get_parent() as Node3D).transform.basis * b
	return b.inverse() * Vector3.FORWARD

# ---------------------------------------------------------------- running gear

static func _gear(hull: Node3D, d: Dictionary, h: Dictionary, s: Dictionary, m: Dictionary) -> void:
	var style := String(TankBuilder.picked(d, "suspension")["style"])
	var tk := TankBuilder.picked(d, "tracks")
	var w := float(tk["width_m"])
	var wheel_kind: String = d["wheels"]
	var fittings: String = d["trackgear"]
	var pattern := String(tk["pattern"])
	var original := wheel_kind == "std" and not (fittings in ["grousers", "ice", "duckbill", "snow", "pads"])
	match fittings:
		"duckbill", "snow":
			w *= 1.12 if fittings == "duckbill" else 1.2
		"grousers", "ice":
			pattern = "comb"
		"pads":
			pattern = "rubber"
	var tire: Material = m["metal"] if wheel_kind in ["steel", "internal"] else m["rubber"]
	# The photo-matched running gear, when it is all original.
	if original and h.get("detail", "") == "sherman" and style == "vvss" and absf(w - 0.42) < 0.05 and s["layout"]["transmission"] == "front":
		TankModels.sherman_gear(hull, m)
		return
	if original and h.get("detail", "") == "t34" and style == "christie" and absf(w - 0.5) < 0.05 and s["layout"]["transmission"] == "rear":
		TankModels.t34_gear(hull, m)
		return
	if original and h.get("detail", "") == "panther" and style == "interleaved" and absf(w - 0.66) < 0.05 and s["layout"]["transmission"] == "front":
		TankModels.panther_gear(hull, m)
		return
	var tx: float = s["WL"] * 0.5 + 0.04 + w * 0.5
	var yt: float = s["fy"] - 0.05  # top of the track
	var front: float = s["front"]
	var rear: float = s["rear"]
	var re := clampf((yt - 0.1) * 0.42, 0.2, 0.42)
	var ff := front + re + 0.12
	var rr := rear - re - 0.1
	var fy := yt - re - 0.04
	var ry := yt - re - 0.12
	var c0 := ff + re + 0.22  # first and last road wheel
	var c1 := rr - re - 0.12
	if h.get("wrap", false):
		c0 = ff + 0.35
		c1 = rr - 0.35
	var ww := clampf(w * 0.62, 0.16, 0.34)  # wheel width
	var yb := 0.06
	var mid_y := yt - 0.02
	var rollers := 0
	var wheels: Array = []  # [z, radius]
	match style:
		"christie", "torsion_big":
			var r := minf(0.42, (yt - yb) * 0.47)
			var n := clampi(int(round((c1 - c0) / (r * 2.3))) + 1, 4, 6)
			for i in n:
				# T-54 style: a gap behind the first wheel.
				var k := float(i) / (n - 1)
				wheels.append([lerpf(c0, c1, k if style == "christie" or i == 0 else lerpf(0.06, 1.0, k)), r])
			mid_y = minf(mid_y, yb + r * 2.0 + 0.04)
		"leaf_big":
			var r := minf(0.38, (yt - yb) * 0.42)
			for i in 4:
				wheels.append([lerpf(c0, c1, i / 3.0), r])
			rollers = 2
		"torsion":
			var n := clampi(int(round((c1 - c0) / 0.78)) + 1, 5, 7)
			for i in n:
				wheels.append([lerpf(c0, c1, float(i) / (n - 1)), minf(0.33, (yt - yb) * 0.4)])
			rollers = 3 if n < 7 else 5
		"horstmann":
			for i in 3:
				var bz := lerpf(c0 + 0.38, c1 - 0.38, i / 2.0)
				wheels.append([bz - 0.4, 0.37])
				wheels.append([bz + 0.4, 0.37])
				K.box(hull, Vector3(0.12, 0.16, 0.95), Vector3(tx - ww * 0.75, 0.5, bz), m["dark"])
				K.box(hull, Vector3(0.12, 0.16, 0.95), Vector3(-tx + ww * 0.75, 0.5, bz), m["dark"])
			rollers = 4
		"bellcrank":
			for i in 6:
				wheels.append([lerpf(c0, c1, i / 5.0), 0.26])
			rollers = 3
			for sd in [-1.0, 1.0]:
				K.cyl(hull, 0.06, 0.06, (c1 - c0) * 0.45, Vector3(sd * (tx + ww * 0.5), lerpf(0.55, yt, 0.35), (c0 + c1) * 0.5), m["base"], Vector3(90, 0, 0), 10)
				for z in [lerpf(c0, c1, 0.3), lerpf(c0, c1, 0.7)]:
					K.box(hull, Vector3(0.05, 0.07, 0.6), Vector3(sd * (tx + ww * 0.5), 0.42, z), m["base"], Vector3(18.0 if z < 0.0 else -18.0, 0, 0))
		"leaf":
			var n := 4
			for i in n:
				var bz := lerpf(c0 + 0.22, c1 - 0.22, i / 3.0)
				wheels.append([bz - 0.24, 0.225])
				wheels.append([bz + 0.24, 0.225])
				for sd in [-1.0, 1.0]:
					for k in 3:
						K.box(hull, Vector3(0.09, 0.025, 0.55 - k * 0.13), Vector3(sd * (tx + ww * 0.45), 0.4 + k * 0.028, bz), m["dark"])
					K.box(hull, Vector3(0.12, 0.16, 0.12), Vector3(sd * (tx + ww * 0.4), 0.52, bz), m["base"])
			rollers = 4
		"small":
			var n := clampi(int((c1 - c0) / 0.4) + 1, 8, 12)
			for i in n:
				wheels.append([lerpf(c0, c1, float(i) / (n - 1)), 0.17])
				for sd in [-1.0, 1.0]:
					K.cyl(hull, 0.045, 0.045, 0.22, Vector3(sd * tx, 0.46, lerpf(c0, c1, float(i) / (n - 1))), m["dark"], Vector3.ZERO, 8)
			for sd in [-1.0, 1.0]:  # armored side carrying the springs
				K.box(hull, Vector3(w * 0.75, maxf(yt - 0.75, 0.12), c1 - c0 + 0.3), Vector3(sd * (tx - 0.03), (yt + 0.52) * 0.5 - 0.03, (c0 + c1) * 0.5), m["base"])
		"vvss", "vvss2", "hvss":
			var n := 2 if style == "vvss2" else 3
			for i in n:
				var bz := lerpf(c0 + 0.32, c1 - 0.32, float(i) / (n - 1)) if n > 2 else lerpf(c0 + 0.32, c1 - 0.75, float(i))
				for sd in [-1.0, 1.0]:
					var bog := Node3D.new()
					bog.scale = Vector3(1, clampf((yt - 0.04) / 0.99, 0.75, 1.15), 1)
					hull.add_child(bog)
					if style == "hvss":
						_hvss(bog, sd * tx, sd, bz, w, m)
					else:
						TankModels._vvss_bogie(bog, sd * tx, sd, bz, m)
			if style == "vvss2":
				rr = c1 - 0.05
				ry = 0.36
				re = minf(re, 0.32)
		"interleaved":
			var n := clampi(int(round((c1 - c0) / 0.56)) + 1, 7, 9)
			for i in n:
				var z := lerpf(c0, c1, float(i) / (n - 1))
				var r := minf(0.43, (yt - yb) * 0.45)
				for sd in [-1.0, 1.0]:
					var outer := i % 2 == 0
					var xo := tx + (w * 0.24 if outer else -w * 0.06)
					K.wheel(hull, r, 0.09, Vector3(sd * xo, yb + r, z), tire, m["base"], sd)
					K.wheel(hull, r, 0.09, Vector3(sd * (xo - w * 0.33), yb + r, z), tire, m["base"], sd)
			mid_y = minf(mid_y, yb + 0.92)
	for sd in [-1.0, 1.0]:
		for wh in wheels:
			var r: float = wh[1]
			var p := Vector3(sd * tx, yb + r, wh[0])
			K.wheel(hull, r, ww, p, tire, m["base"], sd)
			if wheel_kind in ["solid", "pressed", "alloy"]:
				K.cyl(hull, r * 0.8, r * 0.72, 0.03, p + Vector3(sd * (ww * 0.5 + 0.01), 0, 0), m["metal"] if wheel_kind == "alloy" else m["base"], Vector3(0, 0, sd * -90.0), 14)
			elif r > 0.3 or wheel_kind in ["spoked", "starfish"]:  # spokes or ribs on the bigger wheels
				var five := style == "torsion_big" or wheel_kind == "starfish"
				var arms := 6 if wheel_kind == "spoked" else (5 if five else 3)
				for i in arms:
					K.box(hull, Vector3(0.02, 0.05 if arms < 6 else 0.035, r * 1.35), p + Vector3(sd * (ww * 0.5 + 0.012), 0, 0), m["dark"], Vector3(i * (30.0 if arms == 6 else (36.0 if five else 60.0)), 0, 0))
		for i in rollers:
			K.cyl(hull, 0.09, 0.09, ww, Vector3(sd * tx, mid_y - 0.13, lerpf(c0, c1, (i + 0.5) / rollers)), m["rubber"], Vector3(0, 0, 90), 10)
		# Drive sprocket at the gearbox end, idler at the other.
		var drive_front: bool = s["layout"]["transmission"] == "front"
		var fp := Vector3(sd * tx, fy, ff)
		var rp := Vector3(sd * tx, ry, rr)
		if drive_front:
			K.sprocket(hull, re, ww + 0.04, fp, m["base"], m["dark"])
			K.wheel(hull, re * 0.9, ww, rp, m["dark"], m["base"], sd)
		else:
			K.wheel(hull, re * 0.9, ww, fp, m["dark"], m["base"], sd)
			K.sprocket(hull, re, ww + 0.04, rp, m["base"], m["dark"])
		K.box(hull, Vector3(maxf(tx - s["WL"] * 0.5, 0.1), 0.14, 0.14), Vector3(sd * (tx + s["WL"] * 0.5) * 0.5, fy, ff), m["dark"])
		K.box(hull, Vector3(maxf(tx - s["WL"] * 0.5, 0.1), 0.14, 0.14), Vector3(sd * (tx + s["WL"] * 0.5) * 0.5, ry, rr), m["dark"])
	var top := PackedVector2Array()
	for i in 5:
		var k := (i + 0.5) / 5.0
		var sag := 0.0 if mid_y > yt - 0.05 else 1.0
		top.append(Vector2(lerpf(ff + re * 0.8, rr - re * 0.8, k), mid_y if sag > 0.0 or i in [1, 2, 3] else mid_y + 0.01))
	var path := TankModels._track_path(ff, fy, re + 0.03, rr, ry, re + 0.02, top, minf(c0, ff + re) - 0.02, maxf(c1, rr - re) + 0.02)
	for sd in [-1.0, 1.0]:
		K.track_loop(hull, path, sd * tx, w, 0.06, m["track"])
		_links(hull, path, sd * tx, w, pattern, m)

## HVSS bogie: twin wheels each side of a horizontal spring.
static func _hvss(n: Node3D, x: float, o: float, bz: float, w: float, m: Dictionary) -> void:
	for wz in [-0.33, 0.33]:
		for dx in [-w * 0.22, w * 0.22]:
			K.wheel(n, 0.26, w * 0.26, Vector3(x + dx, 0.32, bz + wz), m["rubber"], m["base"], o)
		K.box(n, Vector3(0.12, 0.42, 0.12), Vector3(x + o * w * 0.38, 0.5, bz + wz * 0.72), m["base"], Vector3(-signf(wz) * 24.0, 0, 0))
	K.cyl(n, 0.085, 0.085, 0.5, Vector3(x + o * w * 0.38, 0.69, bz), m["dark"], Vector3(90, 0, 0), 12)
	K.cyl(n, 0.05, 0.05, 0.56, Vector3(x + o * w * 0.38, 0.55, bz), m["metal"], Vector3(90, 0, 0), 10)
	K.box(n, Vector3(0.16, 0.4, 0.2), Vector3(x, 0.6, bz), m["base"])
	K.cyl(n, 0.09, 0.09, w * 0.6, Vector3(x, 0.9, bz), m["rubber"], Vector3(0, 0, 90), 10)

## Track link detail along the outside of the whole run.
static func _links(hull: Node3D, path: PackedVector2Array, x: float, w: float, pattern: String, m: Dictionary) -> void:
	var plain: Array = []  # boxes in the main link colour, and small extras in another
	var extra: Array = []
	var gap := 0.17
	var carry := 0.0
	var k := 0
	for i in path.size():
		var a := path[i]
		var b := path[(i + 1) % path.size()]
		var len := a.distance_to(b)
		var ang := -rad_to_deg(atan2(b.y - a.y, b.x - a.x))
		var dir := (b - a) / maxf(len, 0.001)
		var out := Vector2(-dir.y, dir.x)  # left of travel: outside of the loop
		var q := carry
		while q < len:
			var p := a + dir * q + out * 0.035
			match pattern:
				"rubber":
					plain.append([Vector3(w * 0.96, 0.03, 0.11), Vector3(x, p.y, p.x), ang])
				"comb":
					plain.append([Vector3(w, 0.03, 0.04), Vector3(x, p.y, p.x), ang])
					if k % 2 == 0:
						extra.append([Vector3(0.05, 0.045, 0.1), Vector3(x + w * 0.3, p.y, p.x), ang])
						extra.append([Vector3(0.05, 0.045, 0.1), Vector3(x - w * 0.3, p.y, p.x), ang])
				"waffle":
					plain.append([Vector3(w * 0.92, 0.025, 0.1), Vector3(x, p.y, p.x), ang])
				_:
					plain.append([Vector3(w, 0.035, 0.05), Vector3(x, p.y, p.x), ang])
			q += gap
			k += 1
		carry = q - len
	K.boxes(hull, plain, m[{"rubber": "rubber", "waffle": "metal"}.get(pattern, "track")])
	K.boxes(hull, extra, m["metal"])

# ---------------------------------------------------------------- turret

static func _outline(a: Array, grow := 0.0, n := 40) -> PackedVector2Array:
	return K.outline(a[0] + grow, a[1] + grow, a[2] + grow, a[3] + grow, a[4], n, 0.0, a[5])

## Half width of the turret at height y and position z.
static func _turret_x(tu: Dictionary, y: float, z: float) -> float:
	var rings := TankBuilder.turret_rings(tu)
	var a: Array = rings[0][1]
	for i in range(1, rings.size()):
		if y <= rings[i][0]:
			var k: float = (y - rings[i - 1][0]) / maxf(rings[i][0] - rings[i - 1][0], 0.001)
			a = []
			for j in 6:
				a.append(lerpf(rings[i - 1][1][j], rings[i][1][j], k))
			break
	var l: float = a[2] if z < 0.0 else a[3]
	var hw := lerpf(a[1], a[0], clampf(-z / l * 0.5 + 0.5, 0.0, 1.0))
	return hw * pow(maxf(1.0 - pow(minf(absf(z) / l, 1.0), a[4]), 0.0), 1.0 / a[4])

static func _turret(tur: Node3D, tu: Dictionary, s: Dictionary, m: Dictionary) -> void:
	var b: Material = m["turret"]
	var style: String = tu["style"]
	var h: float = s["th"]
	var lf := float(tu["len_front"])
	var lr := float(tu["len_rear"])
	var rings := []
	for r in TankBuilder.turret_rings(tu):
		rings.append([r[0], _outline(r[1])])
	if style == "osc":
		# Oscillating turret: a fixed collar with two trunnion cheeks, the gun half rides in it.
		K.cyl(tur, s["ring"] * 0.92, s["ring"] * 1.02, 0.2, Vector3(0, 0.1, 0), b, Vector3.ZERO, 28)
		for sd in [-1.0, 1.0]:
			var tx := _turret_x(tu, h * 0.3, 0.0) + 0.05
			K.cyl(tur, h * 0.42, h * 0.42, 0.12, Vector3(sd * tx, h * 0.45, 0), b, Vector3(0, 0, 90), 18)
			K.cyl(tur, h * 0.2, h * 0.2, 0.16, Vector3(sd * tx, h * 0.45, 0), m["dark"], Vector3(0, 0, 90), 14)
		for i in 4:  # rubber gaiter between the halves
			K.loft(tur, [[0.16 + i * 0.03, _outline(TankBuilder.turret_rings(tu)[0][1], -0.03 + (i % 2) * 0.03)],
				[0.19 + i * 0.03, _outline(TankBuilder.turret_rings(tu)[0][1], -0.03 + ((i + 1) % 2) * 0.03)]], m["rubber"], false)
		for r in rings:
			r[0] = maxf(r[0], 0.2)
	K.loft(tur, rings, b, style in ["cast", "dome", "needle", "osc", "horseshoe"])
	if s["ring"] > 0.3:
		K.cyl(tur, s["ring"], s["ring"] + 0.03, 0.06, Vector3(0, 0.0, 0), m["dark"], Vector3.ZERO, 28)
	# Loader's hatch and periscope opposite the commander, a roof ventilator, lifting eyes.
	var lx: float = s["loader"][0]
	var hz := 0.18 if tu["crew"] > 1 else 0.05
	var hy := TankBuilder.top_at(tu, lx, hz)
	if tu["crew"] > 1:
		K.cyl(tur, 0.25, 0.26, 0.05, Vector3(lx, hy + 0.01, hz), m["dark"], Vector3.ZERO, 14)
		K.box(tur, Vector3(0.06, 0.04, 0.14), Vector3(lx, hy + 0.05, hz + 0.2), b)
	TankModels._periscope(tur, Vector3(lx, TankBuilder.top_at(tu, lx, -0.3) + 0.03, -0.3), m)
	var vz := minf(lr * 0.55, 0.75)
	K.cyl(tur, 0.1, 0.12, 0.08, Vector3(0, TankBuilder.top_at(tu, 0, vz) + 0.02, vz), b, Vector3.ZERO, 12)
	for sd in [-1.0, 1.0]:
		for z in [-lf * 0.55, lr * 0.6]:
			var y := h * 0.72
			K.box(tur, Vector3(0.05, 0.07, 0.09), Vector3(sd * (_turret_x(tu, y, z) + 0.01), y, z), b)
		if style in ["box", "wedge", "horseshoe", "hex"]:
			K.cyl(tur, 0.07, 0.07, 0.05, Vector3(sd * (_turret_x(tu, h * 0.5, lr * 0.45) + 0.01), h * 0.5, lr * 0.45), m["dark"], Vector3(0, 0, 90), 12)  # pistol port
	if tu.get("bolts", false):
		for sd in [-1.0, 1.0]:
			for i in 6:
				for y in [h * 0.15, h * 0.85]:
					var z := lerpf(-lf * 0.8, lr * 0.8, i / 5.0)
					K.cyl(tur, 0.045, 0.05, 0.04, Vector3(sd * (_turret_x(tu, y, z) + 0.015), y, z), b, Vector3(0, 0, 90), 8)
		for i in 4:
			for y in [h * 0.15, h * 0.85]:
				K.cyl(tur, 0.045, 0.05, 0.04, Vector3(lerpf(-0.75, 0.75, i / 3.0) * tu["front_width"] * 0.55, y, -lf - 0.005), b, Vector3(90, 0, 0), 8)
	if tu.get("bin", false):
		K.box(tur, Vector3(tu["rear_width"] * 0.72, h * 0.55, 0.32), Vector3(0, h * 0.42, lr + 0.1), b)
		K.box(tur, Vector3(tu["rear_width"] * 0.74, 0.03, 0.34), Vector3(0, h * 0.7, lr + 0.1), m["dark"])
	if tu.get("bustle_box", false):
		K.box(tur, Vector3(0.95, 0.42, 0.4), Vector3(0, 0.46, lr + 0.1), b)
	# Radio aerial.
	var ax: float = -s["gx"] * tu["rear_width"] * 0.3
	K.cyl(tur, 0.04, 0.05, 0.06, Vector3(ax, TankBuilder.top_at(tu, ax, lr * 0.7) + 0.02, lr * 0.7), m["dark"], Vector3.ZERO, 8)
	K.cyl(tur, 0.006, 0.006, 2.2, Vector3(ax, TankBuilder.top_at(tu, ax, lr * 0.7) + 1.1, lr * 0.7), m["metal"], Vector3.ZERO, 4)

static func _cupola(tur: Node3D, style: String, tu: Dictionary, s: Dictionary, m: Dictionary) -> void:
	var b: Material = m["turret"]
	var x: float = s["cx"]
	var z: float = s["cz"]
	var y1: float = s["ctop"]
	var y0 := TankBuilder.top_at(tu, x, z) - 0.12
	var h := y1 - y0
	var c := Vector3(x, (y0 + y1) * 0.5, z)
	match style:
		"flat":
			K.cyl(tur, 0.3, 0.32, h, c, b, Vector3.ZERO, 18)
			K.cyl(tur, 0.26, 0.26, 0.03, Vector3(x, y1, z), m["dark"], Vector3.ZERO, 16)
			TankModels._periscope(tur, Vector3(x, y1 + 0.04, z - 0.1), m)
		"split":
			K.cyl(tur, 0.34, 0.36, h, c, b, Vector3.ZERO, 20)
			for sd in [-1.0, 1.0]:
				K.box(tur, Vector3(0.3, 0.04, 0.56), Vector3(x + sd * 0.16, y1 + 0.03, z), b, Vector3(0, 0, -sd * 16.0))
		"drum":
			K.cyl(tur, 0.31, 0.33, h, c, b, Vector3.ZERO, 20)
			K.cyl(tur, 0.28, 0.28, 0.04, Vector3(x, y1 + 0.01, z), m["dark"], Vector3.ZERO, 18)
			_ring_boxes(tur, Vector3(x, y1 - 0.08, z), 0.325, 5, Vector3(0.12, 0.05, 0.03), m["glass"])
		"cast":
			K.cyl(tur, 0.33, 0.4, h, c, b, Vector3.ZERO, 22)
			K.cyl(tur, 0.3, 0.3, 0.04, Vector3(x, y1 + 0.01, z), m["dark"], Vector3.ZERO, 18)
			_ring_boxes(tur, Vector3(x, y1 - 0.05, z), 0.35, 7, Vector3(0.1, 0.07, 0.05), m["glass"])
		"vision":
			K.cyl(tur, 0.36, 0.42, h, c, b, Vector3.ZERO, 22)
			K.sphere(tur, 0.28, 0.12, Vector3(x, y1, z), b, true)
			_ring_boxes(tur, Vector3(x, y1 - 0.06, z), 0.38, 6, Vector3(0.24, 0.07, 0.04), m["glass"])
		"mg":
			K.cyl(tur, 0.3, 0.42, h, c, b, Vector3.ZERO, 22)
			K.sphere(tur, 0.3, 0.2, Vector3(x, y1, z), b, true)
			_ring_boxes(tur, Vector3(x, y1 - 0.12, z), 0.35, 6, Vector3(0.16, 0.07, 0.04), m["glass"])
			K.box(tur, Vector3(0.14, 0.16, 0.24), Vector3(x, y1 - 0.2, z - 0.4), b)
			TankModels._mg(tur, Vector3(x, y1 - 0.2, z - 0.5), 0.85, m["metal"])

static func _ring_boxes(p: Node3D, c: Vector3, r: float, n: int, size: Vector3, mat: Material) -> void:
	for i in n:
		var a := TAU * i / n - PI * 0.5
		K.box(p, size, c + Vector3(cos(a) * r, 0, sin(a) * r), mat, Vector3(0, -rad_to_deg(a) + 90.0, 0))

## Armored ends of a rangefinder tube sticking out of both turret sides.
static func _rangefinder(tur: Node3D, tu: Dictionary, m: Dictionary) -> void:
	var y := float(tu["height"]) * 0.68
	var x := _turret_x(tu, y, -0.05)
	for sd in [-1.0, 1.0]:
		K.sphere(tur, 0.15, 0.3, Vector3(sd * x, y, -0.05), m["turret"])
		K.cyl(tur, 0.07, 0.09, 0.22, Vector3(sd * (x + 0.12), y, -0.05), m["turret"], Vector3(0, 0, -sd * 90.0), 12)
		K.box(tur, Vector3(0.1, 0.07, 0.02), Vector3(sd * (x + 0.14), y, -0.13), m["glass"])

# ---------------------------------------------------------------- gun

static func _mantlet(gun: Node3D, style: String, tu: Dictionary, g: Dictionary, s: Dictionary, m: Dictionary) -> void:
	var b: Material = m["turret"]
	var th: float = s["th"]
	var fw := float(tu["front_width"])
	var cal := float(g["caliber_mm"]) / 1000.0
	var w := clampf(cal * 6.0 + 0.2, 0.4, fw * 0.62)
	var h := clampf(cal * 4.0 + 0.2, 0.32, th * 0.72)
	# The gun mount behind the shield fills the opening when the gun is raised or lowered.
	K.box(gun, Vector3(w * 0.9, h * 0.85, 0.4), Vector3(0, 0, 0.12), b)
	var sleeve := cal * 0.95 + 0.03
	match style:
		"box":
			K.box(gun, Vector3(w, h, 0.18), Vector3(0, 0, -0.14), b)
			K.box(gun, Vector3(w * 0.72, h * 0.7, 0.1), Vector3(0, 0, -0.27), b)
		"rotor":
			_shield(gun, w * 0.5, h * 0.5, 0.26, 3.5, b)
		"wide":
			w = minf(fw * 0.74, w * 1.7)
			K.cyl(gun, h * 0.52, h * 0.52, w, Vector3(0, 0, 0.03), b, Vector3(0, 0, 90), 18)
			K.box(gun, Vector3(w, h * 0.96, 0.24), Vector3(0, 0, -0.14), b)
			sleeve *= 1.25
		"half":
			K.cyl(gun, h * 0.55, h * 0.55, w * 1.15, Vector3(0, 0, 0.04), b, Vector3(0, 0, 90), 18)
		"pig":
			# Saukopf: a cast cone that swallows the gun sleeve.
			K.cyl(gun, sleeve * 1.25, maxf(h, w * 0.8) * 0.56, 0.62, Vector3(0, 0, -0.36), b, Vector3(-90, 0, 0), 20)
			K.sphere(gun, maxf(h, w * 0.8) * 0.56, maxf(h, w * 0.8) * 0.9, Vector3(0, 0, -0.05), b)
		"slit":
			K.cyl(gun, sleeve * 1.2, sleeve * 1.9, 0.34, Vector3(0, 0, -0.22), b, Vector3(-90, 0, 0), 16)
		"canvas":
			_shield(gun, w * 0.52, h * 0.55, 0.3, 2.6, b)
			K.cyl(gun, sleeve * 1.3, h * 0.5, 0.2, Vector3(0, 0, -0.36), m["canvas"], Vector3(-90, 0, 0), 16)
		"inner":
			# Internal mantlet: only an opening with the mount moving inside it.
			K.box(gun, Vector3(w * 1.2, h * 1.05, 0.05), Vector3(0, 0, -0.03), m["dark"])
			K.cyl(gun, h * 0.42, h * 0.42, w * 0.95, Vector3(0, 0, 0.06), b, Vector3(0, 0, 90), 16)
		_:
			K.cyl(gun, sleeve * 1.3, h * 0.5, 0.4, Vector3(0, 0, -0.18), b, Vector3(-90, 0, 0), 16)
	K.cyl(gun, sleeve, sleeve * 1.15, 0.5, Vector3(0, 0, -0.42), b, Vector3(-90, 0, 0), 14)
	# Coaxial machine gun and the gunner's sight opening.
	var gx: float = s["gx"] * minf(w * 0.4, 0.24)
	TankModels._mg(gun, Vector3(-gx, 0.0, -0.2), 0.26, m["metal"])
	K.box(gun, Vector3(0.07, 0.07, 0.05), Vector3(gx, h * 0.18, -0.24), m["glass"])

static func _shield(gun: Node3D, hw: float, hh: float, depth: float, p: float, mat: Material) -> void:
	var rings := []
	for i in 6:
		var k := i / 5.0
		var f := 1.0 - 0.35 * k * k
		rings.append([0.02 + depth * k, K.outline(hw * f, hw * f, hh * f, hh * f, p, 24)])
	var n := Node3D.new()
	n.rotation_degrees = Vector3(-90, 0, 0)
	gun.add_child(n)
	K.loft(n, rings, mat)

static func _barrel(gun: Node3D, g: Dictionary, length: float, m: Dictionary) -> void:
	var b: Material = m["turret"]
	var cal := float(g["caliber_mm"]) / 1000.0
	var r0 := cal * 0.86 + 0.008
	var r1 := cal * 0.62 + 0.008
	var brake: String = g["brake"]
	var tip := {"none": 0.0, "single": 0.22, "double": 0.34, "ball": 0.2, "tbar": 0.16, "weight": 0.24, "pepper": 0.36, "triple": 0.44, "hider": 0.3}.get(brake, 0.0) as float * (0.6 + cal * 5.0)
	var l := length - tip
	# Two-step tube: thicker jacket near the turret.
	K.cyl(gun, r1 * 1.12, r0, l * 0.5, Vector3(0, 0, -l * 0.25), b, Vector3(-90, 0, 0), 14)
	K.cyl(gun, r1, r1 * 1.05, l * 0.52, Vector3(0, 0, -l * 0.74), b, Vector3(-90, 0, 0), 14)
	if g.get("evac", false):
		K.cyl(gun, r1 * 1.6, r1 * 1.6, 0.42, Vector3(0, 0, -l * 0.74), b, Vector3(-90, 0, 0), 14)
	var z := -l
	match brake:
		"single":
			K.cyl(gun, r1 * 1.6, r1 * 1.35, tip, Vector3(0, 0, z - tip * 0.5), m["dark"], Vector3(-90, 0, 0), 12)
			K.box(gun, Vector3(r1 * 4.2, r1 * 2.0, tip * 0.3), Vector3(0, 0, z - tip * 0.55), m["dark"])
		"double":
			K.cyl(gun, r1 * 1.35, r1 * 1.35, tip, Vector3(0, 0, z - tip * 0.5), m["dark"], Vector3(-90, 0, 0), 12)
			for k in [0.3, 0.8]:
				K.box(gun, Vector3(r1 * 4.4, r1 * 2.2, tip * 0.18), Vector3(0, 0, z - tip * k), m["dark"])
		"ball":
			K.sphere(gun, r1 * 2.0, r1 * 4.0, Vector3(0, 0, z - tip * 0.4), m["dark"])
		"tbar":
			K.cyl(gun, r1 * 1.2, r1 * 1.2, tip, Vector3(0, 0, z - tip * 0.5), m["dark"], Vector3(-90, 0, 0), 12)
			K.cyl(gun, r1 * 1.25, r1 * 1.25, r1 * 6.4, Vector3(0, 0, z - tip * 0.6), m["dark"], Vector3(0, 0, 90), 12)
		"triple":
			K.cyl(gun, r1 * 1.35, r1 * 1.35, tip, Vector3(0, 0, z - tip * 0.5), m["dark"], Vector3(-90, 0, 0), 12)
			for k in [0.2, 0.52, 0.86]:
				K.box(gun, Vector3(r1 * 4.6, r1 * 2.4, tip * 0.14), Vector3(0, 0, z - tip * k), m["dark"])
		"pepper":
			K.cyl(gun, r1 * 1.55, r1 * 1.55, tip, Vector3(0, 0, z - tip * 0.5), b, Vector3(-90, 0, 0), 14)
			for k in 5:
				for i in 8:
					var a := TAU * (i + 0.5 * (k % 2)) / 8.0
					K.sphere(gun, r1 * 0.28, r1 * 0.5, Vector3(cos(a) * r1 * 1.5, sin(a) * r1 * 1.5, z - tip * (0.15 + 0.17 * k)), m["rubber"])
		"hider":
			K.cyl(gun, r1 * 2.3, r1 * 1.1, tip, Vector3(0, 0, z - tip * 0.5), m["dark"], Vector3(-90, 0, 0), 14)
		"weight":
			K.cyl(gun, r1 * 1.7, r1 * 1.7, tip, Vector3(0, 0, z - tip * 0.5), b, Vector3(-90, 0, 0), 14)
	# The bore.
	K.cyl(gun, cal * 0.5, cal * 0.5, 0.01, Vector3(0, 0, -length - 0.004), m["rubber"], Vector3(-90, 0, 0), 12)

# ---------------------------------------------------------------- add-on armor

static func _hull_addon(hull: Node3D, style: String, h: Dictionary, s: Dictionary, m: Dictionary) -> void:
	if style == "none":
		return
	var frames := _glacis_frames(hull, s)
	var len := Vector2(s["top"] - s["yn"], s["du"]).length()
	if frames.size() > 1:
		# The two halves of a pike nose lean toward each other: keep add-ons off the ridge.
		for i in 2:
			frames[i]["node"].translate_object_local(Vector3((-1.0 if i == 0 else 1.0) * frames[i]["half"] * 0.3, 0, 0))
			frames[i]["half"] *= 0.62
	var y_mid: float = (s["fy"] + s["top"]) * 0.5
	var su: float = s["top"] - s["fy"]
	var z0: float = s["foot_z"] + s["du"] * 0.6 + 0.1
	var z1: float = s["rear"] - s["dr"] * 0.6 - 0.15
	var lean := rad_to_deg(atan(s["side"]))
	var side_box := func(sd: float, size: Vector3, z: float, mat: Material, off := 0.03, y := NAN) -> void:
		var yy: float = y_mid if is_nan(y) else y
		K.box(hull, size, Vector3(sd * (_hw_at(s, yy) + off), yy, z), mat, Vector3(0, 0, sd * lean))
	match style:
		"tracks":
			for f in frames:
				var n := maxi(int(f["half"] * 2.0 / 0.3), 1)
				for i in n:
					K.box(f["node"], Vector3(0.27, 0.06, 0.16), Vector3((i - n * 0.5 + 0.5) * 0.3, 0.035, len * 0.24), m["track"])
					K.box(f["node"], Vector3(0.06, 0.12, 0.05), Vector3((i - n * 0.5 + 0.5) * 0.3, 0.07, len * 0.24), m["track"])
		"sandbags":
			for f in frames:
				var n := maxi(int(f["half"] * 2.0 / 0.42), 1)
				for row in maxi(int(len / 0.24), 2):
					for i in n:
						var bag := K.sphere(f["node"], 0.22, 0.2, Vector3((i - n * 0.5 + 0.5 + (row % 2) * 0.3) * 0.42, 0.09, 0.12 + row * 0.23), m["sand"])
						bag.scale = Vector3(1.05, 1.0, 0.62)
		"concrete":
			for f in frames:
				K.box(f["node"], Vector3(f["half"] * 1.8, 0.16, len * 0.9), Vector3(0, 0.07, len * 0.48), m["stone"])
		"plate_front", "plate_all":
			for f in frames:
				K.box(f["node"], Vector3(f["half"] * 1.7, 0.05, len * 0.82), Vector3(0, 0.025, len * 0.46), m["base"])
				for sx in [-1.0, 1.0]:
					for e in [0.1, 0.82]:
						K.cyl(f["node"], 0.035, 0.035, 0.03, Vector3(sx * f["half"] * 0.78, 0.06, len * e), m["dark"], Vector3.ZERO, 8)
		"wheels":
			for f in frames:
				for x in ([-0.45, 0.45] if frames.size() == 1 else [0.0]):
					K.cyl(f["node"], minf(0.3, len * 0.42), minf(0.3, len * 0.42), 0.12, Vector3(x, 0.07, len * 0.5), m["rubber"], Vector3.ZERO, 18)
					K.cyl(f["node"], minf(0.2, len * 0.3), minf(0.2, len * 0.3), 0.15, Vector3(x, 0.07, len * 0.5), m["base"], Vector3.ZERO, 16)
		"plate_nose":
			var hh: float = s["yn"] - s["cl"]
			K.box(hull, Vector3(s["WL"] * 0.92, Vector2(hh, s["dl"]).length() * 0.85, 0.05), Vector3(0, s["cl"] + hh * 0.5, s["front"] + s["dl"] * 0.5 - 0.03 + s["pike"] * s["WL"] * 0.2), m["base"], Vector3(-rad_to_deg(atan2(s["dl"], hh)), 0, 0))
		"plate_rear":
			K.box(hull, Vector3(s["WL"] * 0.95, s["H"] * 0.5, 0.04), Vector3(0, s["cl"] + s["H"] * 0.32, s["rear"] - s["dr"] * 0.32 + 0.03), m["base"], Vector3(-rad_to_deg(atan2(s["dr"], s["H"])), 0, 0))
	if style in ["plate_side", "plate_all"]:
		for sd in [-1.0, 1.0]:
			if style == "plate_all":
				side_box.call(sd, Vector3(0.05, su * 0.9, z1 - z0), (z0 + z1) * 0.5, m["base"])
			else:
				for z in [s["tz"] - 0.75, s["tz"] + 0.25]:
					side_box.call(sd, Vector3(0.05, su * 0.7, 0.8), z, m["base"])
	elif style == "logs":
		for sd in [-1.0, 1.0]:
			for i in 3:
				var y: float = s["fy"] + 0.12 + i * minf(0.19, su * 0.3)
				K.cyl(hull, 0.09, 0.1, z1 - z0, Vector3(sd * (_hw_at(s, y) + 0.1), y, (z0 + z1) * 0.5), m["wood"], Vector3(90, 0, 0), 8)
	elif style == "mesh_front":
		for f in frames:
			var n := Node3D.new()
			n.rotation_degrees = Vector3(0, 0, 90)
			n.position = Vector3(0, 0.12, len * 0.48)
			(f["node"] as Node3D).add_child(n)
			_lattice(n, Vector3.ZERO, len * 0.85, f["half"] * 1.7, m["metal"])

## What hangs outside the tracks.
static func _skirts(hull: Node3D, style: String, s: Dictionary, m: Dictionary) -> void:
	var x: float = maxf(s["W"] * 0.5, s["WU"] * 0.5) + 0.07
	var span: float = s["L"] * 0.86
	var fy: float = s["fy"]
	match style:
		"skirts", "sand", "flaps", "half", "casing":
			var n := {"skirts": 5, "sand": 3, "flaps": 9, "half": 6, "casing": 4}[style] as int
			var high: float = s["H"] * ({"skirts": 0.62, "sand": 0.42, "flaps": 0.36, "half": 0.3, "casing": 0.66}[style] as float)
			var y: float = fy + s["H"] * 0.29 - high * 0.5
			var thick := 0.05 if style == "casing" else 0.015
			for sd in [-1.0, 1.0]:
				for i in n:
					K.box(hull, Vector3(thick, high, span / n - 0.02), Vector3(sd * x, y, (i - n * 0.5 + 0.5) * span / n),
						m["canvas"] if style == "flaps" else m["base"], Vector3(0, 0, sd * 2.0))
					if style == "casing":  # mud chutes
						K.box(hull, Vector3(0.03, high * 0.3, span / n * 0.4), Vector3(sd * (x + 0.025), y - high * 0.05, (i - n * 0.5 + 0.5) * span / n), m["dark"])
				K.box(hull, Vector3(0.05, 0.03, span), Vector3(sd * (x - 0.04), fy + s["H"] * 0.29, 0), m["dark"])
		"logs":
			for sd in [-1.0, 1.0]:
				for i in 4:
					K.box(hull, Vector3(0.05, 0.15, span), Vector3(sd * x, fy + s["H"] * 0.2 - i * 0.17, 0), m["wood"])
		"mesh":
			for sd in [-1.0, 1.0]:
				_lattice(hull, Vector3(sd * (x + 0.09), fy + 0.12, 0), s["L"] * 0.8, s["H"] * 0.75, m["metal"])

## A wire mesh panel standing along Z.
static func _lattice(p: Node3D, c: Vector3, length: float, height: float, mat: Material) -> void:
	var nz := int(length / 0.14)
	var ny := maxi(int(height / 0.14), 2)
	for i in nz + 1:
		K.box(p, Vector3(0.012, height, 0.012), c + Vector3(0, 0, (float(i) / nz - 0.5) * length), mat)
	for i in ny + 1:
		K.box(p, Vector3(0.012, 0.012, length), c + Vector3(0, (float(i) / ny - 0.5) * height, 0), mat)

static func _turret_addon(tur: Node3D, gun: Node3D, style: String, tu: Dictionary, s: Dictionary, m: Dictionary) -> void:
	var h: float = s["th"]
	var lf := float(tu["len_front"])
	var lr := float(tu["len_rear"])
	var mid: Array = TankBuilder.turret_rings(tu)[1][1]
	match style:
		"tracks":
			for sd in [-1.0, 1.0]:
				for i in 5:
					var z := lerpf(-lf * 0.5, lr * 0.65, i / 4.0)
					K.box(tur, Vector3(0.06, h * 0.5, 0.17), Vector3(sd * (_turret_x(tu, h * 0.45, z) + 0.04), h * 0.45, z), m["track"], Vector3(0, 0, sd * float(tu["side_deg"]) * 0.8))
		"wheels":
			K.cyl(tur, h * 0.36, h * 0.36, 0.14, Vector3(0, h * 0.45, lr + 0.1), m["rubber"], Vector3(90, 0, 0), 18)
			K.cyl(tur, h * 0.24, h * 0.24, 0.17, Vector3(0, h * 0.45, lr + 0.1), m["base"], Vector3(90, 0, 0), 16)
		"roof":
			for z in [-lf * 0.3, lr * 0.5]:
				var y := minf(TankBuilder.top_at(tu, 0.0, z - 0.2), TankBuilder.top_at(tu, 0.0, z + 0.2))
				K.box(tur, Vector3(minf(float(tu["front_width"]), float(tu["rear_width"])) * 0.42, 0.05, 0.42), Vector3(0, y + 0.02, z), m["turret"])
		"rear":
			K.box(tur, Vector3(float(tu["rear_width"]) * 0.72, h * 0.62, 0.09), Vector3(0, h * 0.42, lr + 0.02), m["turret"])
		"logs":
			for sd in [-1.0, 1.0]:
				for i in 2:
					var y := h * (0.28 + i * 0.27)
					K.cyl(tur, 0.09, 0.1, (lf + lr) * 0.5, Vector3(sd * (_turret_x(tu, y, 0.1) + 0.09), y, (lr - lf) * 0.4), m["wood"], Vector3(90, 0, 0), 8)
		"cheeks":
			var fw := float(tu["front_width"])
			for sd in [-1.0, 1.0]:
				K.box(tur, Vector3(fw * 0.2, h * 0.7, 0.06), Vector3(sd * fw * 0.37, h * 0.42, -lf * 0.93 + tan(deg_to_rad(float(tu["front_deg"]))) * h * 0.35), m["turret"], Vector3(float(tu["front_deg"]) * 0.9, -sd * 22.0, 0))
		"mantlet":
			K.box(gun, Vector3(float(tu["front_width"]) * 0.6, h * 0.66, 0.06), Vector3(0, 0, -0.4), m["turret"])
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					K.cyl(gun, 0.035, 0.035, 0.05, Vector3(sx * float(tu["front_width"]) * 0.25, sy * h * 0.26, -0.43), m["dark"], Vector3(90, 0, 0), 8)
		"sandbags":
			for sd in [-1.0, 1.0]:
				var n := maxi(int((lf * 0.5 + lr * 0.75) / 0.36), 3)
				for row in 3:
					for i in n:
						var z := lerpf(-lf * 0.5, lr * 0.75, (i + (row % 2) * 0.5) / n)
						var y := h * (0.17 + row * 0.22)
						var bag := K.sphere(tur, 0.2, 0.2, Vector3(sd * (_turret_x(tu, y, z) + 0.06), y, z), m["sand"])
						bag.scale = Vector3(0.6, 0.85, 1.05)
		"skirts", "ring":
			var grow := 0.24 if style == "skirts" else 0.05
			var rr := []
			for y in [h * 0.08, h * (0.86 if style == "skirts" else 0.72)]:
				var a := mid.duplicate()
				for j in 4:
					a[j] = a[j] + grow
				a[4] = 3.2
				a[5] = 3.2
				rr.append([y, a])
			# Open at the front for the gun: only the sides and back.
			var n := 26
			for i in n:
				var a0 := lerpf(-0.18, PI + 0.18, float(i) / n)
				var a1 := lerpf(-0.18, PI + 0.18, float(i + 1) / n)
				if style == "ring":
					a0 = lerpf(-1.15, PI + 1.15, float(i) / n)
					a1 = lerpf(-1.15, PI + 1.15, float(i + 1) / n)
				var p0 := _on_outline(rr[0][1], a0)
				var p1 := _on_outline(rr[0][1], a1)
				var d := p1 - p0
				K.box(tur, Vector3(d.length() + 0.01, rr[1][0] - rr[0][0], 0.015 if style == "skirts" else 0.07),
					Vector3((p0.x + p1.x) * 0.5, (rr[0][0] + rr[1][0]) * 0.5, (p0.y + p1.y) * 0.5), m["turret"], Vector3(0, -rad_to_deg(atan2(d.y, d.x)), 0))
		"mesh":
			for sd in [-1.0, 1.0]:
				_lattice(tur, Vector3(sd * (maxf(mid[0], mid[1]) + 0.22), h * 0.5, (lr - lf) * 0.5 + 0.1), (lf + lr) * 0.8, h * 0.85, m["metal"])

static func _on_outline(a: Array, t: float) -> Vector2:
	var c := cos(t)
	var sn := sin(t)
	var front := sn < 0.0
	var e: float = 2.0 / (a[5] if front else a[4])
	var x := signf(c) * pow(absf(c), e)
	var z := signf(sn) * pow(absf(sn), e)
	return Vector2(x * lerpf(a[1], a[0], clampf(-z * 0.5 + 0.5, 0.0, 1.0)), z * (a[2] if front else a[3]))

# ---------------------------------------------------------------- outside gear

static func _kit(hull: Node3D, tur: Node3D, style: String, h: Dictionary, tu: Dictionary, s: Dictionary, m: Dictionary) -> void:
	var w_out: float = s["W"] * 0.5
	var fy: float = s["fy"]
	var side := func(sd: float, y: float) -> float: return sd * (_hw_at(s, y) + 0.04)
	# On narrow hulls gear sits on the fender, on wide ones it hangs on the side plate.
	var shelf: float = w_out - s["WU"] * 0.5
	var gy := fy + 0.18
	match style:
		"tools":
			for sd in [-1.0, 1.0]:
				K.cyl(hull, 0.02, 0.02, 1.3, Vector3(side.call(sd, gy + 0.12), gy + 0.12, s["tz"] + 0.6), m["wood"], Vector3(90, 0, 0), 6)
				K.box(hull, Vector3(0.03, 0.2, 0.24), Vector3(side.call(sd, gy + 0.12), gy + 0.12, s["tz"] + 1.35), m["metal"])
				K.cyl(hull, 0.022, 0.022, s["L"] * 0.5, Vector3(side.call(sd, gy), gy, 0), m["metal"], Vector3(90, 0, 0), 6)
		"bins":
			for sd in [-1.0, 1.0]:
				for z in [s["tz"] - 0.7, s["tz"] + 0.5]:
					var bw := maxf(shelf, 0.16)
					K.box(hull, Vector3(bw, 0.3, 0.85), Vector3(sd * (_hw_at(s, gy) + bw * 0.5), fy + 0.2, z), m["base"])
					K.box(hull, Vector3(bw + 0.02, 0.02, 0.87), Vector3(sd * (_hw_at(s, gy) + bw * 0.5), fy + 0.36, z), m["dark"])
		"drums":
			for x in [-0.5, 0.5]:
				K.cyl(hull, 0.24, 0.24, 0.85, Vector3(x * s["WU"] * 0.5, s["top"] + 0.2, s["rear"] - 0.05), m["dark"], Vector3(0, 0, 90), 14)
			K.box(hull, Vector3(s["WU"] * 0.8, 0.05, 0.08), Vector3(0, s["top"] - 0.02, s["rear"] - 0.08), m["metal"])
		"log":
			K.cyl(hull, 0.13, 0.15, s["W"] * 0.9, Vector3(0, s["top"] - 0.15, s["rear"] + 0.1), m["wood"], Vector3(0, 0, 90), 10)
		"cans":
			for i in 4:
				K.box(hull, Vector3(0.17, 0.42, 0.34), Vector3(s["WU"] * (-0.28 + i * 0.1), s["top"] + 0.21, s["rear"] - s["dr"] - 0.25), m["canvas"])
			K.box(hull, Vector3(0.55, 0.32, 0.36), Vector3(s["WU"] * 0.22, s["top"] + 0.16, s["rear"] - s["dr"] - 0.27), m["wood"])
			K.cyl(hull, 0.12, 0.12, s["WU"] * 0.5, Vector3(0, s["top"] + 0.48, s["rear"] - s["dr"] - 0.25), m["canvas"], Vector3(0, 0, 90), 10)
		"bushes":
			var rng := RandomNumberGenerator.new()
			rng.seed = 11
			for i in 26:
				var sd := -1.0 if i % 2 == 0 else 1.0
				if i < 14:
					var y := rng.randf_range(fy + 0.1, s["top"])
					var z := rng.randf_range(s["foot_z"] + s["du"] + 0.2, s["rear"] - s["dr"] - 0.2)
					K.sphere(hull, rng.randf_range(0.12, 0.24), rng.randf_range(0.2, 0.34), Vector3(side.call(sd, y), y, z), m["leaf"])
				else:
					var z := rng.randf_range(-float(tu["len_front"]) * 0.6, float(tu["len_rear"]) * 0.8)
					var y := rng.randf_range(0.2, s["th"] * 0.8)
					K.sphere(tur, rng.randf_range(0.1, 0.2), rng.randf_range(0.16, 0.28), Vector3(sd * _turret_x(tu, y, z), y, z), m["leaf"])
		"rack":
			for y in [0.25, 0.42]:
				K.box(tur, Vector3(tu["rear_width"] * 0.85, 0.025, 0.025), Vector3(0, s["th"] * y * 1.3, float(tu["len_rear"]) + 0.42), m["metal"])
				for sd in [-1.0, 1.0]:
					K.box(tur, Vector3(0.025, 0.025, 0.5), Vector3(sd * tu["rear_width"] * 0.42, s["th"] * y * 1.3, float(tu["len_rear"]) + 0.18), m["metal"])
			for i in 3:
				K.sphere(tur, 0.18, 0.34, Vector3((i - 1) * tu["rear_width"] * 0.26, s["th"] * 0.45, float(tu["len_rear"]) + 0.2), m["canvas"])
		"tarp":
			K.cyl(hull, 0.13, 0.13, s["WU"] * 0.72, Vector3(0, s["top"] + 0.13, s["rear"] - s["dr"] - 0.2), m["canvas"], Vector3(0, 0, 90), 12)
			for x in [-0.25, 0.25]:
				K.cyl(hull, 0.137, 0.137, 0.04, Vector3(x * s["WU"], s["top"] + 0.13, s["rear"] - s["dr"] - 0.2), m["dark"], Vector3(0, 0, 90), 12)
		"pots":
			for sd in [-1.0, 1.0]:
				K.cyl(hull, 0.13, 0.13, 0.5, Vector3(sd * s["WU"] * 0.3, s["top"] - 0.2, s["rear"] + 0.1), m["dark"], Vector3(0, 0, 90), 14)
		"jib":
			var jx: float = s["WU"] * 0.36
			K.cyl(hull, 0.05, 0.06, 1.1, Vector3(jx, s["top"] + 0.5, s["rear"] - s["dr"] - 0.25), m["base"], Vector3.ZERO, 10)
			K.box(hull, Vector3(1.5, 0.08, 0.08), Vector3(jx - 0.65, s["top"] + 1.05, s["rear"] - s["dr"] - 0.25), m["base"], Vector3(0, 0, -8))
			K.cyl(hull, 0.012, 0.012, 0.6, Vector3(jx - 1.3, s["top"] + 0.85, s["rear"] - s["dr"] - 0.25), m["metal"], Vector3.ZERO, 6)
		"sledge":
			var zz: float = s["rear"] + 1.7
			for sd in [-1.0, 1.0]:
				K.box(hull, Vector3(0.12, 0.08, 1.7), Vector3(sd * 0.6, 0.06, zz), m["wood"])
				K.cyl(hull, 0.015, 0.015, 1.0, Vector3(sd * 0.4, 0.32, s["rear"] + 0.45), m["metal"], Vector3(72, 0, 0), 6)
			K.box(hull, Vector3(1.4, 0.05, 1.5), Vector3(0, 0.13, zz), m["wood"])
			for i in 3:
				K.box(hull, Vector3(0.36, 0.3, 1.0), Vector3((i - 1) * 0.42, 0.3, zz), m["canvas"])
		"launcher":
			var x2: float = s["loader"][0] * 0.4
			K.cyl(tur, 0.07, 0.08, 0.14, Vector3(x2, TankBuilder.top_at(tu, x2, 0.45) + 0.05, 0.45), m["dark"], Vector3(-25, 0, 0), 12)
		"dischargers":
			for sd in [-1.0, 1.0]:
				var zf := -float(tu["len_front"]) * 0.35
				for i in 3:
					K.cyl(tur, 0.045, 0.045, 0.26, Vector3(sd * (_turret_x(tu, s["th"] * 0.6, zf) + 0.09), s["th"] * 0.6 + (i % 2) * 0.05, zf + i * 0.11), m["dark"], Vector3(-50, sd * -20.0, 0), 10)
		"aerial":
			var z3 := float(tu["len_rear"]) * 0.55
			var x3: float = s["gx"] * tu["rear_width"] * 0.24
			var y3 := TankBuilder.top_at(tu, x3, z3)
			K.cyl(tur, 0.012, 0.018, 2.0, Vector3(x3, y3 + 1.0, z3), m["metal"], Vector3.ZERO, 6)
			for i in 6:
				K.cyl(tur, 0.006, 0.006, 0.7, Vector3(x3 + cos(i * TAU / 6) * 0.25, y3 + 2.2, z3 + sin(i * TAU / 6) * 0.25), m["metal"], Vector3(sin(i * TAU / 6) * 45, 0, -cos(i * TAU / 6) * 45), 4)
		"plow":
			var ny: float = lerpf(s["cl"], s["yn"], 0.55)
			K.box(hull, Vector3(s["W"] * 0.8, 0.12, 0.12), Vector3(0, ny, s["front"] - 0.12), m["metal"])
			for i in 5:
				K.box(hull, Vector3(0.09, 0.4, 0.5), Vector3((i - 2) * s["W"] * 0.18, ny - 0.02, s["front"] - 0.36), m["metal"], Vector3(38, 0, 0))
		"guards":
			for sd in [-1.0, 1.0]:
				for e in [[s["front"] - 0.05, -24.0], [s["rear"] + 0.05, 24.0]]:
					K.box(hull, Vector3((s["W"] - s["WL"]) * 0.5 + 0.06, 0.04, 0.55), Vector3(sd * (s["W"] + s["WL"]) * 0.25, fy + 0.02, e[0]), m["base"], Vector3(e[1], 0, 0))
					K.box(hull, Vector3((s["W"] - s["WL"]) * 0.5 + 0.02, 0.3, 0.02), Vector3(sd * (s["W"] + s["WL"]) * 0.25, fy - 0.24, e[0] + signf(e[1]) * 0.22), m["rubber"])
		"spares":
			for sd in [-1.0, 1.0]:
				K.wheel(hull, 0.27, 0.14, Vector3(side.call(sd, gy + 0.15) + sd * 0.05, fy + 0.33, s["tz"] + s["L"] * 0.2), m["rubber"], m["base"], sd)
		"mg50", "dshk":
			var x: float = s["loader"][0]
			var y := TankBuilder.top_at(tu, x, 0.3)
			var heavy := style == "dshk"
			K.cyl(tur, 0.025, 0.035, 0.4, Vector3(x, y + 0.2, 0.3), m["metal"], Vector3.ZERO, 8)
			K.box(tur, Vector3(0.1, 0.13, 0.55), Vector3(x, y + 0.45, 0.28), m["metal"])
			TankModels._mg(tur, Vector3(x, y + 0.46, 0.02), 1.05 if heavy else 0.9, m["metal"])
			K.box(tur, Vector3(0.14, 0.16, 0.22), Vector3(x + 0.14, y + 0.42, 0.3), m["base"])
			if heavy:
				K.cyl(tur, 0.045, 0.03, 0.12, Vector3(x, y + 0.46, -1.05), m["metal"], Vector3(-90, 0, 0), 8)
				K.cyl(tur, 0.1, 0.1, 0.02, Vector3(x, y + 0.6, -0.05), m["metal"], Vector3(90, 0, 0), 12)

## Nets, branches and disguises.
static func _foliage(hull: Node3D, tur: Node3D, kind: String, tu: Dictionary, s: Dictionary, m: Dictionary) -> void:
	if kind == "none":
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var straw := K.mat(Color(0.66, 0.56, 0.28))
	var cloth := K.mat(Color(0.42, 0.36, 0.22))
	var white := K.mat(Color(0.7, 0.71, 0.68))
	var z0: float = s["foot_z"] + s["du"] + 0.15
	var z1: float = s["rear"] - s["dr"] - 0.15
	var lf := float(tu["len_front"])
	var lr := float(tu["len_rear"])
	var on_hull := func(y: float, z: float, sd: float) -> Vector3: return Vector3(sd * _hw_at(s, y), y, z)
	var on_turret := func(y: float, z: float, sd: float) -> Vector3: return Vector3(sd * _turret_x(tu, y, z), y, z)
	match kind:
		"branches", "grass":
			for i in 54:
				var sd := -1.0 if i % 2 == 0 else 1.0
				var low := i < 30
				var y := rng.randf_range(s["fy"] + 0.1, s["top"]) if low else rng.randf_range(0.12, s["th"] * 0.8)
				var z := rng.randf_range(z0, z1) if low else rng.randf_range(-lf * 0.6, lr * 0.8)
				var p: Vector3 = on_hull.call(y, z, sd) if low else on_turret.call(y, z, sd)
				var tilt := Vector3(rng.randf_range(-35, 35), rng.randf_range(-40, 40), -sd * rng.randf_range(5, 35))
				if kind == "branches":
					K.cyl(hull if low else tur, 0.012, 0.02, 0.6, p + Vector3(sd * 0.05, 0.1, 0), m["wood"], tilt, 5)
					for k in 3:
						K.sphere(hull if low else tur, rng.randf_range(0.07, 0.12), rng.randf_range(0.12, 0.2), p + Vector3(sd * (0.06 + k * 0.03), -0.05 + k * 0.17, rng.randf_range(-0.16, 0.16)), m["leaf"])
				else:
					K.cyl(hull if low else tur, 0.0, 0.09, 0.45, p + Vector3(sd * 0.05, 0.1, 0), straw, tilt, 6)
		"sheet":
			for sd in [-1.0, 1.0]:
				var lean := rad_to_deg(atan(s["side"]))
				var hh: float = s["top"] - s["fy"]
				for i in 3:
					var z := lerpf(z0, z1, (i + 0.5) / 3.0)
					var y: float = s["fy"] + hh * (0.6 - 0.05 * (i % 2))
					K.box(hull, Vector3(0.02, hh * 0.8, (z1 - z0) / 3.0 - 0.12), Vector3(sd * (_hw_at(s, y) + 0.04), y, z), white, Vector3(2.0 - i * 2.0, 0, sd * lean))
				for z in [-lf * 0.15, lr * 0.45]:
					var y: float = s["th"] * 0.5
					K.box(tur, Vector3(0.02, s["th"] * 0.7, 0.55), Vector3(sd * (_turret_x(tu, y, z) + 0.05), y, z), white, Vector3(3, 0, sd * float(tu["side_deg"])))
		"net", "wire", "scrim", "burlap":
			var mat: Material = {"net": m["leaf"], "wire": m["metal"], "scrim": cloth, "burlap": cloth}[kind]
			var pieces := {"net": 150, "wire": 0, "scrim": 80, "burlap": 34}[kind] as int
			var big := {"net": 0.13, "scrim": 0.16, "burlap": 0.42}.get(kind, 0.1) as float
			if kind in ["net", "wire"]:
				for sd in [-1.0, 1.0]:
					_lattice(tur, Vector3(sd * (_turret_x(tu, s["th"] * 0.4, 0.0) + 0.07), s["th"] * 0.42, (lr - lf) * 0.3), (lf + lr) * 0.62, s["th"] * 0.7, m["dark"])
					_lattice(hull, Vector3(sd * (_hw_at(s, s["fy"]) + 0.05), (s["fy"] + s["top"]) * 0.5, (z0 + z1) * 0.5), (z1 - z0) * 0.9, (s["top"] - s["fy"]) * 0.8, m["dark"])
			for i in pieces:
				var sd := -1.0 if i % 2 == 0 else 1.0
				var low := i % 5 < 3
				var y := rng.randf_range(s["fy"] + 0.08, s["top"] - 0.05) if low else rng.randf_range(0.1, s["th"] * 0.75)
				var z := rng.randf_range(z0, z1) if low else rng.randf_range(-lf * 0.6, lr * 0.75)
				var p: Vector3 = on_hull.call(y, z, sd) if low else on_turret.call(y, z, sd)
				K.box(hull if low else tur, Vector3(0.025, big * (1.4 if kind == "scrim" else 0.8), big), p + Vector3(sd * 0.05, 0, 0), mat if kind != "net" or i % 3 > 0 else cloth,
					Vector3(rng.randf_range(-30, 30), 0, sd * rng.randf_range(0, 14)))
		"hay":
			for i in 90:
				var a := rng.randf() * TAU
				var y := rng.randf_range(0.0, 1.0)
				var r := 1.0 - 0.45 * y
				K.cyl(tur, 0.05, 0.3, 0.6, Vector3(cos(a) * maxf(tu["rear_width"], 1.4) * 0.72 * r, s["th"] * (0.1 + y * 0.95), sin(a) * lr * 0.95 * r), straw, Vector3(rng.randf_range(-20, 20), 0, rng.randf_range(-20, 20)), 6)
			for i in 60:
				var sd := -1.0 if i % 2 == 0 else 1.0
				K.cyl(hull, 0.05, 0.24, 0.7, Vector3(sd * (_hw_at(s, s["fy"]) + 0.06), rng.randf_range(s["fy"] + 0.1, s["top"]), rng.randf_range(z0, z1)), straw, Vector3(rng.randf_range(-20, 20), 0, 0), 6)
		"dummy":
			var y: float = s["top"] + s["th"] + 0.45
			var w: float = s["W"] * 0.5
			for z in [s["front"] * 0.55, 0.0, s["rear"] * 0.55, s["rear"] * 0.95]:
				for sd in [-1.0, 1.0]:
					K.box(hull, Vector3(0.05, y - s["fy"], 0.05), Vector3(sd * w, (y + s["fy"]) * 0.5, z), m["wood"])
				K.box(hull, Vector3(w * 2.0, 0.05, 0.05), Vector3(0, y, z), m["wood"])
			var zl: float = s["rear"] * 1.5
			K.box(hull, Vector3(w * 2.0, 0.03, zl), Vector3(0, y + 0.03, s["rear"] * 0.95 - zl * 0.5), m["canvas"])
			for sd in [-1.0, 1.0]:
				K.box(hull, Vector3(0.03, (y - s["fy"]) * 0.45, zl), Vector3(sd * w, y - (y - s["fy"]) * 0.225, s["rear"] * 0.95 - zl * 0.5), m["canvas"])

static func _lights(hull: Node3D, tur: Node3D, gun: Node3D, kind: String, h: Dictionary, tu: Dictionary, s: Dictionary, m: Dictionary) -> void:
	var x: float = s["W"] * 0.36
	var y: float = s["fy"] + 0.13
	# On the fender, just ahead of the front plate at that height.
	var z: float = s["front"] + s["pike"] * x - 0.05
	if y > s["yn"]:
		z = s["foot_z"] + s["pike"] * x + (y - s["yn"]) / maxf(s["top"] - s["yn"], 0.1) * s["du"] - 0.05
	if not h.has("detail") and kind != "none":
		for sd in ([-1.0] if kind in ["one", "notek"] else [-1.0, 1.0]):
			K.cyl(hull, 0.08, 0.08, 0.1, Vector3(sd * x, y, z), m["glass"], Vector3(-90, 0, 0), 12)
			K.cyl(hull, 0.09, 0.06, 0.12, Vector3(sd * x, y, z + 0.07), m["dark"], Vector3(-90, 0, 0), 12)
			if kind == "notek":
				K.box(hull, Vector3(0.24, 0.04, 0.2), Vector3(sd * x, y + 0.08, z), m["base"], Vector3(10, 0, 0))
			if kind == "guards":
				for k in 3:
					K.cyl(hull, 0.015, 0.015, 0.34, Vector3(sd * x + (k - 1) * 0.11, y + 0.02, z - 0.1), m["metal"], Vector3(-18, 0, 0), 6)
	var cx: float = s["cx"]
	match kind:
		"spot", "fg":
			var big := 0.11 if kind == "spot" else 0.15
			K.cyl(tur, big, big * 0.8, 0.14, Vector3(cx, s["ctop"] + 0.18, s["cz"] - 0.36), m["glass"], Vector3(-90, 0, 0), 14)
			K.cyl(tur, big * 1.08, big * 0.7, 0.16, Vector3(cx, s["ctop"] + 0.18, s["cz"] - 0.28), m["dark"], Vector3(-90, 0, 0), 14)
			K.cyl(tur, 0.02, 0.02, 0.2, Vector3(cx, s["ctop"] + 0.05, s["cz"] - 0.28), m["metal"], Vector3.ZERO, 6)
		"ctl", "ir":
			var r := 0.24 if kind == "ctl" else 0.15
			var lx: float = -s["gx"] * minf(float(tu["front_width"]) * 0.36, 0.62)
			K.cyl(gun, r, r, 0.05, Vector3(lx, s["th"] * 0.42, -0.38), m["glass"], Vector3(-90, 0, 0), 18)
			K.cyl(gun, r * 1.08, r * 0.85, 0.24, Vector3(lx, s["th"] * 0.42, -0.25), m["dark"], Vector3(-90, 0, 0), 18)

# ---------------------------------------------------------------- paint

static var _tex_cache := {}

static func _tri(x: float) -> float:
	return absf(fposmod(x, 1.0) * 2.0 - 1.0) * 2.0 - 1.0

## Camouflage as a small repeating picture projected onto the tank from three sides. Only
## whole-number waves are used, so the picture tiles without seams.
static func _camouflage(mats: Array, pattern: String, colors: Array) -> void:
	if pattern == "solid":
		return
	var key := "%s%s" % [pattern, str(colors)]
	if not _tex_cache.has(key):
		var c1 := Color(colors[0][0], colors[0][1], colors[0][2])
		var c2 := Color(colors[1][0], colors[1][1], colors[1][2])
		var c3 := Color(colors[2][0], colors[2][1], colors[2][2])
		var white := Color(0.86, 0.87, 0.86)
		var n := 128
		var img := Image.create(n, n, false, Image.FORMAT_RGB8)
		for j in n:
			for i in n:
				var x := float(i) / n
				var y := float(j) / n
				var a := sin(TAU * (x + 2.0 * y) + 0.6) + sin(TAU * (2.0 * x - y) + 2.1) + 0.6 * sin(TAU * (3.0 * x + 2.0 * y) + 4.0)
				var b := sin(TAU * (2.0 * x + y) + 3.3) + sin(TAU * (x - 2.0 * y) + 5.0) + 0.6 * sin(TAU * (2.0 * x - 3.0 * y) + 1.0)
				var fine := sin(TAU * (7.0 * x + 5.0 * y) + 2.2 * a) * sin(TAU * (6.0 * x - 8.0 * y) + 1.0 + 2.2 * b)
				var c := c1
				match pattern:
					"two":
						if a > 0.55: c = c2
					"three":
						if a > 0.6: c = c2
						elif b > 0.85: c = c3
					"stripes":
						if sin(TAU * (3.0 * x + 2.0 * y) + 1.4 * sin(TAU * y) + 0.5 * a) > 0.55: c = c2
						elif sin(TAU * (3.0 * x + 2.0 * y) + 2.6 + 1.2 * sin(TAU * x)) > 0.86: c = c3
					"tiger":
						if sin(TAU * 6.0 * y + 2.2 * sin(TAU * x) + 1.1 * sin(TAU * 3.0 * x)) > 0.35 + 0.35 * sin(TAU * 2.0 * x + 1.0): c = c2
					"ambush":
						if a > 0.6: c = c2
						elif b > 0.85: c = c3
						var u := fposmod(x * 10.0 + 0.5 * float(int(y * 10.0) % 2), 1.0) - 0.5
						var v := fposmod(y * 10.0, 1.0) - 0.5
						if u * u + v * v < 0.03: c = c1.lightened(0.15) if c != c1 else c2
					"splinter":
						var p := _tri(x + 2.0 * y) + _tri(2.0 * x - y + 0.3) + 0.7 * _tri(3.0 * x + y + 0.6)
						var q := _tri(2.0 * x + y + 0.5) + _tri(x - 2.0 * y + 0.1) + 0.7 * _tri(x + 3.0 * y)
						if p > 0.55: c = c2
						elif q > 0.7: c = c3
					"wash":
						if a * 0.6 + fine * 0.9 > -0.45: c = white.darkened(0.06 * (fine + 1.0))
					"dazzle":
						var q := _tri(2.0 * x + y + (0.3 if _tri(x - y) > 0.0 else 0.0))
						if q > 0.35: c = c2
						elif q < -0.6: c = c3
					"dots":
						if fine > 0.35: c = c2
						elif fine < -0.62: c = c3
					"counter":
						c = c1.lerp(c2, clampf(0.5 + 0.7 * sin(TAU * y), 0.0, 1.0))
					"leaf":
						var lu := fposmod(x * 7.0 + 0.5 * float(int(y * 7.0) % 2) + 0.12 * a, 1.0) - 0.5
						var lv := fposmod(y * 7.0 + 0.12 * b, 1.0) - 0.5
						if absf(lu) + 0.7 * absf(lv) + 0.1 * absf(sin(TAU * 4.0 * lv)) < 0.34: c = c2 if b > 0.0 else c3
					"lattice":
						if maxf(cos(TAU * 6.0 * (x + y)), cos(TAU * 6.0 * (x - y))) > 0.8: c = c2 if a > -0.3 else c3
					"mud":
						if b + fine * 1.3 > 1.0: c = Color(0.33, 0.25, 0.16)
				img.set_pixel(i, j, c)
		img.generate_mipmaps()
		_tex_cache[key] = ImageTexture.create_from_image(img)
	for mt in mats:
		mt.albedo_color = Color.WHITE
		mt.albedo_texture = _tex_cache[key]
		mt.uv1_triplanar = true
		mt.uv1_triplanar_sharpness = 4.0
		mt.uv1_scale = Vector3.ONE * (0.42 if pattern != "splinter" else 0.34)

static func _markings(hull: Node3D, tur: Node3D, style: String, h: Dictionary, tu: Dictionary, s: Dictionary, d: Dictionary) -> void:
	if style == "none":
		return
	var white := K.mat(Color(0.9, 0.9, 0.87))
	var red := K.mat(Color(0.7, 0.08, 0.07))
	var black := K.mat(Color(0.05, 0.05, 0.05))
	var blue := K.mat(Color(0.1, 0.18, 0.45))
	var th: float = s["th"]
	if style == "band":
		var rings := TankBuilder.turret_rings(tu)
		var a: Array = rings[mini(1, rings.size() - 1)][1]
		for sd in [-1.0, 1.0]:
			for i in 10:
				var z := lerpf(-float(tu["len_front"]) * 0.6, float(tu["len_rear"]) * 0.8, i / 9.0)
				var y := th * 0.42
				K.box(tur, Vector3(0.012, 0.09, (float(tu["len_front"]) * 0.6 + float(tu["len_rear"]) * 0.8) / 9.0 + 0.02), Vector3(sd * (_turret_x(tu, y, z) + 0.006), y, z), white, Vector3(0, 0, sd * float(tu["side_deg"])))
		return
	# Once on each turret side and once on each hull side.
	var tz := float(tu["len_rear"]) * 0.18
	var ty := th * 0.42
	var hy := lerpf(s["fy"], s["top"], 0.52)
	var hz: float = lerpf(s["foot_z"] + s["du"], s["rear"] - s["dr"], 0.3)
	var hr: float = minf((s["top"] - s["fy"]) * 0.34, 0.26)
	var spots := []
	for sd in [-1.0, 1.0]:
		spots.append([tur, sd, func(y: float, z: float) -> float: return _turret_x(tu, y, z), ty, tz, minf(th * 0.3, 0.26)])
		spots.append([hull, sd, func(y: float, _z: float) -> float: return _hw_at(s, y), hy, hz, hr])
	for sp in spots:
		var r: float = sp[5]
		var x_at: Callable = sp[2]
		var y: float = sp[3]
		var z: float = sp[4]
		# Lie flat on the surface: +Z of this frame points out of the side. Curved turrets
		# bulge past a flat marking, so lift it until every edge is clear.
		var e := r * 0.6
		var slope_y: float = (x_at.call(y + e, z) - x_at.call(y - e, z)) / (2.0 * e)
		var slope_z: float = (x_at.call(y, z + e) - x_at.call(y, z - e)) / (2.0 * e)
		var out := Vector3(1, -slope_y, -slope_z).normalized()
		var x0: float = x_at.call(y, z)
		var lift := 0.0
		for dy in [-e, 0.0, e]:
			for dz in [-e, 0.0, e]:
				lift = maxf(lift, (Vector3(x_at.call(y + dy, z + dz), dy, dz) - Vector3(x0, 0, 0)).dot(out))
		out.x *= sp[1]
		var n := Node3D.new()
		(sp[0] as Node3D).add_child(n)
		n.transform = Transform3D(Basis.looking_at(-out, Vector3.UP), Vector3(sp[1] * x0, y, z) + out * (lift + 0.008))
		match style:
			"star_white":
				K.star(n, r, Vector3.ZERO, Vector3.ZERO, white)
			"star_red":
				K.star(n, r * 1.12, Vector3(0, 0, -0.003), Vector3.ZERO, white)
				K.star(n, r, Vector3(0, 0, 0.003), Vector3.ZERO, red)
			"cross":
				for rot in [0.0, 90.0]:
					K.box(n, Vector3(r * 1.7, r * 0.62, 0.006), Vector3.ZERO, white, Vector3(0, 0, rot))
				for rot in [0.0, 90.0]:
					K.box(n, Vector3(r * 1.7, r * 0.36, 0.01), Vector3.ZERO, black, Vector3(0, 0, rot))
			"roundel":
				for c in [[1.0, blue], [0.66, white], [0.34, red]]:
					K.cyl(n, r * c[0], r * c[0], 0.012 - c[0] * 0.006, Vector3.ZERO, c[1], Vector3(90, 0, 0), 20)
			"square":
				K.box(n, Vector3(r * 1.5, r * 1.5, 0.008), Vector3.ZERO, white, Vector3(0, 0, 0))
				K.box(n, Vector3(r * 1.25, r * 1.25, 0.012), Vector3.ZERO, red)
			"chevron":
				for sx in [-1.0, 1.0]:
					K.box(n, Vector3(r * 1.5, r * 0.32, 0.008), Vector3(sx * r * 0.5, 0, 0), white, Vector3(0, 0, sx * -50.0))
			"bigstar":
				K.star(n, r * 1.15, Vector3.ZERO, Vector3.ZERO, white)
				for i in 18:
					K.box(n, Vector3(r * 0.42, r * 0.12, 0.007), Vector3(cos(i * TAU / 18) * r * 1.3, sin(i * TAU / 18) * r * 1.3, 0), white, Vector3(0, 0, i * 20.0 + 90.0))
			"tally":
				for i in 7:
					K.box(n, Vector3(r * 0.09, r * 0.8, 0.008), Vector3((i - 3) * r * 0.24, 0, 0), white)
				K.box(n, Vector3(r * 1.3, r * 0.09, 0.009), Vector3(-r * 0.24, 0, 0), white, Vector3(0, 0, 28))
			"slogan", "name":
				var words := String(d.get("name", "")).split(" ")
				var text: String = SLOGANS[absi(hash(String(d.get("name", "")))) % SLOGANS.size()] if style == "slogan" else words[words.size() - 1].to_upper()
				var tm := TextMesh.new()
				tm.text = text
				tm.depth = 0.008
				tm.font_size = 48
				tm.pixel_size = r * 0.012 * minf(1.0, 9.0 / maxf(text.length(), 1.0)) * (1.5 if style == "name" else 1.8)
				var mi := MeshInstance3D.new()
				mi.mesh = tm
				mi.material_override = white
				n.add_child(mi)
			"lowvis":
				var dull := K.mat(Color(0.28, 0.29, 0.27))
				K.star(n, r * 0.7, Vector3.ZERO, Vector3.ZERO, dull)
			"number":
				_number(n, str(100 + absi(hash(String(d.get("name", "")))) % 900), r * 1.2, white)

const SLOGANS := ["FORWARD!", "FOR VICTORY!", "NO WAY BACK", "KNOCK KNOCK", "HOME BY EASTER", "MIND THE PAINT"]

const SEGMENTS := {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgedc", "7": "abc", "8": "abcdefg", "9": "gfabcd"}

## Stencilled tactical number from plain bars.
static func _number(n: Node3D, text: String, h: float, mat: Material) -> void:
	var w := h * 0.5
	var t := h * 0.14
	for i in text.length():
		var x := (i - (text.length() - 1) * 0.5) * w * 1.45
		for sg in SEGMENTS[text[i]]:
			match sg:
				"a", "g", "d":
					K.box(n, Vector3(w, t, 0.008), Vector3(x, {"a": h * 0.5, "g": 0.0, "d": -h * 0.5}[sg], 0), mat)
				_:
					K.box(n, Vector3(t, h * 0.5, 0.008), Vector3(x + (w * 0.5 if sg in ["b", "c"] else -w * 0.5), h * (0.25 if sg in ["b", "f"] else -0.25), 0), mat)
