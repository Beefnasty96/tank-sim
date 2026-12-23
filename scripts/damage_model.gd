## Internal damage model. Each tank holds real parts placed where they sit in that tank:
## five crewmen, ammunition racks, fuel tanks, engine, transmission and gun breech. After a
## penetration nothing is decided by "zone": the shell's own path, a cone of armour spall
## and, for shells with explosive filler, a fused burst of fragments are traced as rays, and
## only the parts those rays actually hit are damaged.

extends RefCounted

var tank
var modules: Array = []  # {id, kind, role, node, center, size, hp, max_hp, state}

const HP := {"crew": 2, "ammo": 1, "fuel": 2, "engine": 3, "transmission": 3, "breech": 2}

func _init(t) -> void:
	tank = t
	_build()

func _add(id: String, kind: String, node: Node3D, center: Vector3, size: Vector3, role := "") -> void:
	modules.append({"id": id, "kind": kind, "role": role, "node": node, "center": center, "size": size,
		"hp": HP[kind], "max_hp": HP[kind], "state": "ok"})

func _build() -> void:
	var md: Dictionary = tank.model
	var lay: Dictionary = md.get("layout", {})
	var hl := float(md["hull_length"])
	var hw := float(md["hull_width"])
	var floor_y := float(md["clearance"]) + 0.12
	var roof := float(md["clearance"]) + float(md["hull_height"])
	var tz := float(md.get("turret_z", 0.0))
	var inner := float(md.get("upper_width", hw)) * 0.5 - 0.5  # inside face of the hull side, over the tracks
	# Crew: a seated man is about 0.4 x 0.85 x 0.45 m; head at his station's eye point.
	for r in ["driver", "radio"]:
		var e: Array = md.get("driver_eye", [-0.5, 1.8, -1.8])
		var x := float(e[0]) * (-1.0 if r == "radio" else 1.0)
		_add(r, "crew", tank, Vector3(x, float(e[1]) - 0.55, float(e[2]) + 0.2), Vector3(0.42, 0.85, 0.5), r)
	for r in ["commander", "gunner", "loader"]:
		var key: String = r + "_eye"
		var e2: Array = md.get(key, [0, 1, 0])
		var node: Node3D = tank.turret
		var c := Vector3(float(e2[0]), float(e2[1]) - 0.6, float(e2[2]) + 0.15)
		if r == "gunner":  # gunner's eye is given on the gun; he sits beside the breech
			var gp: Vector3 = tank.gun_pivot.position
			c = gp + Vector3(signf(float(e2[0])) * 0.45, float(e2[1]) - 0.5, 0.6)
		if r == "commander":
			c.y -= 0.15
		_add(r, "crew", node, c, Vector3(0.42, 0.85, 0.45), r)
	# Gun breech, behind the trunnions.
	_add("breech", "breech", tank.gun_pivot, Vector3(0, 0, 0.5), Vector3(0.3, 0.3, 0.8))
	# Engine and transmission.
	var front_trans: bool = lay.get("transmission", "rear") == "front"
	var eng_z := hl * 0.5 - (1.0 if front_trans else 1.45)
	var eng_len := 1.3
	if md.has("engine_box"):  # custom hulls: the engine fills the bay behind the firewall
		eng_z = float(md["engine_box"][0])
		eng_len = float(md["engine_box"][1])
	_add("engine", "engine", tank, Vector3(0, floor_y + 0.45, eng_z), Vector3(1.1, 0.85, eng_len))
	if front_trans:
		_add("transmission", "transmission", tank, Vector3(0, floor_y + 0.3, -hl * 0.5 + 0.85), Vector3(1.0, 0.55, 0.65))
	else:
		_add("transmission", "transmission", tank, Vector3(0, floor_y + 0.35, hl * 0.5 - 0.4), Vector3(1.4, 0.55, 0.45))
	# Fuel.
	if lay.get("fuel", "rear") == "side":
		for s in [-1.0, 1.0]:
			_add("fuel_side_%s" % ("r" if s > 0 else "l"), "fuel", tank, Vector3(s * inner, roof - 0.4, tz + 0.5), Vector3(0.32, 0.5, 1.3))
	else:
		for s in [-1.0, 1.0]:
			_add("fuel_rear_%s" % ("r" if s > 0 else "l"), "fuel", tank, Vector3(s * 0.8, floor_y + 0.4, eng_z), Vector3(0.35, 0.7, eng_len - 0.1))
	# Ammunition.
	var racks: Array = lay.get("ammo", ["floor"])
	if "floor" in racks:
		for s in [-1.0, 1.0]:
			_add("ammo_floor_%s" % ("r" if s > 0 else "l"), "ammo", tank, Vector3(s * 0.38, floor_y + 0.17, tz + 0.25), Vector3(0.6, 0.34, 1.0))
	if "sponson" in racks:
		for s in [-1.0, 1.0]:
			_add("ammo_sponson_%s" % ("r" if s > 0 else "l"), "ammo", tank, Vector3(s * inner, roof - 0.35, tz + 0.1), Vector3(0.34, 0.42, 1.5))
	if "turret_rear" in racks:
		_add("ammo_turret", "ammo", tank.turret, Vector3(0, minf(0.45, float(md["turret_height"]) * 0.5), float(md["turret_length"]) * 0.5 + float(md.get("turret_shift", 0.0)) - 0.35), Vector3(1.1, 0.3, 0.3))

## World-space centre of a module right now (turret parts follow the turret).
func module_world_xf(m: Dictionary) -> Transform3D:
	var n: Node3D = m["node"]
	return n.global_transform * Transform3D(Basis(), m["center"])

## Ray against a module's box. Returns the entry distance along the ray, or -1.
func _ray_box(m: Dictionary, a: Vector3, dir: Vector3, max_len: float) -> float:
	var xf: Transform3D = module_world_xf(m).affine_inverse()
	var la: Vector3 = xf * a
	var ld: Vector3 = xf.basis * dir
	var half: Vector3 = m["size"] * 0.5
	var tmin := 0.0
	var tmax := max_len
	for i in 3:
		if absf(ld[i]) < 1e-6:
			if la[i] < -half[i] or la[i] > half[i]:
				return -1.0
		else:
			var t1 := (-half[i] - la[i]) / ld[i]
			var t2 := (half[i] - la[i]) / ld[i]
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return -1.0
	return tmin

## First live module along a ray, as [module, distance], or [] if none.
func _first_hit(a: Vector3, dir: Vector3, max_len: float, skip: Array) -> Array:
	var best = null
	var best_t := INF
	for m in modules:
		if m in skip or m["state"] == "destroyed" and m["kind"] != "crew":
			continue
		if m["kind"] == "crew" and m["state"] == "destroyed":
			continue
		var t := _ray_box(m, a, dir, max_len)
		if t >= 0.0 and t < best_t:
			best_t = t
			best = m
	return [best, best_t] if best != null else []

## Everything that happens after the shell gets through. Returns what happened, plus the
## rays (in world space) for the x-ray camera.
func penetrate(hit_pos: Vector3, dir: Vector3, normal: Vector3, ammo: Dictionary, excess_mm: float,
		thickness_mm: float, obliquity_deg: float, rng: RandomNumberGenerator, spall := 1.0) -> Dictionary:
	var out := {"rays": [], "hits": [], "burst": null, "events": []}
	# The shell turns toward the plate normal as it bites (normalization), so its path
	# inside is a little steeper into the tank than its flight path.
	if String(ammo.get("type", "AP")) == "HESH":
		dir = -normal  # the scab flies straight off the inside of the plate
	var norm_deg := minf(float(ammo.get("normalization", 4.0)), obliquity_deg)
	var axis := dir.cross(-normal)
	var d := dir
	if axis.length() > 1e-4:
		d = dir.rotated(axis.normalized(), deg_to_rad(norm_deg))
	var start := hit_pos + d * 0.05
	var cal := float(ammo["caliber_mm"])
	var kind := String(ammo.get("type", "AP"))
	# A HEAT or squash-head round spends its explosive outside; a high-explosive shell that
	# breaks through thin plate goes off just inside it.
	var explosive := bool(ammo.get("has_explosive", false)) and not kind in ["HEAT", "HESH"]
	# How far the shell itself carries inside: a barely-through shell stops quickly.
	var carry := clampf(0.6 + excess_mm * 0.05, 0.6, 4.5)
	var fuse_ok := explosive and thickness_mm >= 15.0 and excess_mm > 4.0
	var burst_at := carry
	if kind == "HE":
		fuse_ok = true
		burst_at = 0.35
	elif kind == "HESH":
		carry = 0.0  # nothing comes through but the scab off the back of the plate
	elif fuse_ok:
		burst_at = minf(carry, float(ammo.get("fuse_delay_m", 1.2)) * rng.randf_range(0.8, 1.2))
	# 1. The shell body: hits whatever is in its path, hard.
	var skip := []
	var travelled := 0.0
	var shell_len := burst_at if explosive else carry
	while travelled < shell_len:
		var h := _first_hit(start + d * travelled, d, shell_len - travelled, skip)
		if h.is_empty():
			break
		var m: Dictionary = h[0]
		travelled += float(h[1])
		_damage(m, 2 if kind in ["APCR", "APDS"] else 3, "shell", rng, out)
		skip.append(m)
		if m["kind"] in ["engine", "transmission", "breech"]:
			shell_len = travelled  # stopped by heavy machinery
			break
		travelled += 0.05
	out["rays"].append([hit_pos, start + d * shell_len, "shell"])
	burst_at = minf(burst_at, shell_len)  # a shell stopped by the engine bursts where it stopped
	# 2. Spall: a cone of armour fragments driven off the back of the plate.
	var n_spall := int(clampf(3.0 + thickness_mm * 0.08 + excess_mm * 0.04 + cal * 0.03, 4.0, 22.0))
	if kind in ["APCR", "APDS", "HEAT"]:
		n_spall = int(n_spall * 0.6)  # small core or thin jet, narrow cone
	if kind == "HESH":
		n_spall = int(clampf(16.0 + cal * 0.12, 20.0, 34.0))
	n_spall = int(n_spall * float(tank.data.get("spall_factor", 1.0)) * spall)  # brittle steel throws more splinters, a liner catches them
	var cone := deg_to_rad(18.0 + minf(obliquity_deg, 50.0) * 0.25)
	if kind == "HESH":
		cone = deg_to_rad(42.0)
	var side := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
	for i in n_spall:
		var v := d.rotated(side, cone * sqrt(rng.randf())).rotated(d, rng.randf() * TAU)
		var length := rng.randf_range(1.0, 2.6)
		var h2 := _first_hit(start, v, length, [])
		var end := start + v * length
		if not h2.is_empty():
			end = start + v * float(h2[1])
			_damage(h2[0], 2 if kind == "HESH" and rng.randf() < 0.35 else 1, "spall", rng, out)
		out["rays"].append([start, end, "spall"])
	# 3. Fused burst: explosive filler goes off after the delay, fragments everywhere.
	if fuse_ok:
		var bp := start + d * burst_at
		out["burst"] = bp
		var filler := float(ammo.get("filler_tnt_g", 30.0))
		var n_frag := int(clampf(12.0 + filler * 0.35, 12.0, 40.0))
		var reach := 1.4 + pow(filler, 1.0 / 3.0) * 0.25
		var blast_r := 0.35 * pow(filler / 30.0, 1.0 / 3.0) + 0.3
		for m in modules:  # blast overpressure right next to the burst
			if m["kind"] == "crew" and m["state"] != "destroyed" and module_world_xf(m).origin.distance_to(bp) < blast_r + 0.25:
				_damage(m, 2, "blast", rng, out)
		for i in n_frag:
			var v2 := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			v2 = (v2 + d * 0.8).normalized()  # fragments keep some forward motion
			var length2 := rng.randf_range(0.8, reach)
			var h3 := _first_hit(bp, v2, length2, [])
			var end2 := bp + v2 * length2
			if not h3.is_empty():
				end2 = bp + v2 * float(h3[1])
				_damage(h3[0], 2 if float(h3[1]) < 0.6 else 1, "fragment", rng, out)
			out["rays"].append([bp, end2, "fragment"])
	return out

func _damage(m: Dictionary, dmg: int, source: String, rng: RandomNumberGenerator, out: Dictionary) -> void:
	if m["state"] == "destroyed":
		return
	if m["kind"] == "crew" and dmg == 1 and rng.randf() < float(tank.data.get("crew_protection", 0.0)):
		return  # the vest, the seat back or a quick exit saved him
	out["hits"].append(m["id"])
	match m["kind"]:
		"ammo":
			# Each hit on a rack can set off the propellant. Wet stowage helped a little.
			var p: float = {"shell": 0.55, "blast": 0.5, "fragment": 0.22}.get(source, 0.1)
			if tank.model.get("wet_stowage", false):
				p *= 0.6
			p *= float(tank.data.get("detonation_factor", 1.0))
			m["state"] = "damaged"
			if rng.randf() < p:
				m["state"] = "destroyed"
				out["events"].append("ammo_detonation")
			return
		"fuel":
			m["hp"] -= dmg
			m["state"] = "destroyed" if m["hp"] <= 0 else "damaged"
			if rng.randf() < ({"shell": 0.35, "fragment": 0.18}.get(source, 0.08) as float) * float(tank.data.get("fire_factor", 1.0)):
				out["events"].append("fire")
			return
	m["hp"] -= dmg
	if m["hp"] <= 0:
		m["state"] = "destroyed"
		out["events"].append(m["kind"] + "_destroyed" if m["kind"] != "crew" else "crew_killed:" + String(m["role"]))
	else:
		m["state"] = "damaged"
		if m["kind"] == "crew":
			out["events"].append("crew_wounded:" + String(m["role"]))

func module(id: String) -> Dictionary:
	for m in modules:
		if m["id"] == id:
			return m
	return {}

func is_ok(id: String) -> bool:
	var m := module(id)
	return m.is_empty() or m["state"] != "destroyed"

## Snapshot for the x-ray camera: each module's box in the tank's own frame and its state.
func snapshot(hits: Array) -> Array:
	var inv: Transform3D = tank.global_transform.affine_inverse()
	var out := []
	for m in modules:
		out.append({"id": m["id"], "kind": m["kind"], "xf": inv * module_world_xf(m), "size": m["size"],
			"state": m["state"], "hit": m["id"] in hits})
	return out
