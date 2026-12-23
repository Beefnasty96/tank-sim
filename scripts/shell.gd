## A flying shell: gravity, simple drag, and a ray test each physics step against
## the world and armor plates. Hits are resolved with Ballistics.
extends Node3D

const GRAVITY := 9.81
const MAX_LIFE := 8.0
const WORLD_LAYER := 1
const ARMOR_LAYER := 2

var shooter: Node
var world: Node  # the battlefield it was fired on
var ammo: Dictionary
var velocity := Vector3.ZERO
var travelled := 0.0
var life := 0.0
var ricocheted := false
var exclude: Array[RID] = []
var rng := RandomNumberGenerator.new()
var _tracer: MeshInstance3D

func launch(from: Node, ammo_: Dictionary, pos: Vector3, dir: Vector3) -> void:
	shooter = from
	world = from.get_parent()
	ammo = ammo_
	global_position = pos
	velocity = dir.normalized() * float(ammo["muzzle_velocity_ms"])
	rng.randomize()
	for p in from.plates:
		exclude.append(p.get_rid())
	exclude.append(from.get_rid())
	_tracer = MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(0.12, 0.12, 2.5)
	_tracer.mesh = m
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.75, 0.3)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.6, 0.2)
	_tracer.material_override = mat
	add_child(_tracer)
	_orient()

func _orient() -> void:
	if velocity.length() > 1.0:
		look_at(global_position + velocity, Vector3.UP if absf(velocity.normalized().y) < 0.99 else Vector3.RIGHT)

func _physics_process(delta: float) -> void:
	life += delta
	if life > MAX_LIFE:
		queue_free()
		return
	var spd := velocity.length()
	var drag := float(ammo["drag_per_km"]) / 1000.0
	velocity *= exp(-drag * spd * delta)
	velocity.y -= GRAVITY * delta
	var from := global_position
	var to := from + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, WORLD_LAYER | ARMOR_LAYER, exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		travelled += from.distance_to(to)
		global_position = to
		_orient()
		return
	travelled += from.distance_to(hit.position)
	var col: Object = hit.collider
	if col.has_meta("zone"):
		_hit_armor(col, hit)
	else:
		_impact_fx(hit.position, Color(0.6, 0.5, 0.35))
		_go_off(hit.position, null, "")
		if "--autoplay" in OS.get_cmdline_user_args():
			print("  miss: shell stopped by ", col.name, " at ", hit.position.round(), " after ", int(travelled), " m")
		queue_free()

func _hit_armor(plate: Object, hit: Dictionary) -> void:
	var tank: Node = plate.get_meta("tank")
	var zone: String = plate.get_meta("zone")
	var armor: Dictionary = tank.data["armor"][zone]
	var thick := Ballistics.plate_mm(ammo, armor)
	if ammo["type"] == "SMOKE":
		_go_off(hit.position, tank, zone)
		queue_free()
		return
	# Plates are thin boxes: always judge the angle against the plate's face, or a shell that
	# catches the front edge of a roof plate would count as a square hit on 20 mm.
	var face: Vector3 = plate.global_transform.basis.z.normalized()
	if face.dot(velocity) > 0.0:
		face = -face
	var obl := Ballistics.obliquity(velocity, face)
	var res := Ballistics.resolve_hit(ammo, travelled, thick, obl, rng.randf(), rng.randf())
	var info := {
		"shooter": shooter, "target": tank, "zone": zone, "range_m": travelled,
		"thickness_mm": thick, "ammo": ammo["name"], "damage": "",
	}
	info.merge(res)
	# For the x-ray hit camera: where and how it struck, in the target's own frame.
	var inv: Basis = tank.global_transform.basis.inverse()
	info["hit_local"] = tank.to_local(hit.position)
	info["dir_local"] = (inv * velocity).normalized()
	info["normal_local"] = (inv * face).normalized()
	info["turret_yaw"] = tank.turret.rotation.y
	info["gun_pitch"] = tank.gun_pivot.rotation.x
	var crew_before := {}
	for r in tank.crew:
		crew_before[r] = tank.crew[r]["ok"]
	info["crew_before"] = crew_before
	if ricocheted and res["result"] == Ballistics.Result.PENETRATION:
		info["result"] = Ballistics.Result.NO_PENETRATION  # a deflected shell has lost its punch
	match info["result"]:
		Ballistics.Result.PENETRATION:
			var pr: Dictionary = tank.penetrate(hit.position, velocity.normalized(), face, ammo,
				float(res["excess_mm"]), thick, float(res["obliquity_deg"]), rng, float(armor.get("spall", 1.0)))
			info["damage"] = pr["note"]
			info["hurt_roles"] = pr.get("killed", []) + pr.get("wounded", [])
			var rays := []
			for ray in pr["rays"]:
				rays.append([tank.to_local(ray[0]), tank.to_local(ray[1]), ray[2]])
			info["rays_local"] = rays
			info["burst_local"] = tank.to_local(pr["burst"]) if pr["burst"] != null else null
			info["modules"] = pr["modules"]
			_impact_fx(hit.position, Color(1.0, 0.4, 0.1))
			_report(info)
			queue_free()
		Ballistics.Result.RICOCHET:
			_impact_fx(hit.position, Color(1.0, 1.0, 0.8))
			info["bounce_local"] = (inv * velocity.bounce(face)).normalized()
			_report(info)
			velocity = velocity.bounce(face) * 0.5
			global_position = hit.position + face * 0.05
			ricocheted = true
			exclude.append(plate.get_rid())
		_:
			_impact_fx(hit.position, Color(0.9, 0.9, 0.9))
			info["damage"] = _go_off(hit.position, tank, zone)
			_report(info)
			queue_free()

## High explosive, squash head and smoke do something wherever they land. Returns what an
## explosion outside the armor did to the tank it struck.
func _go_off(pos: Vector3, struck: Node, zone: String) -> String:
	if ricocheted and ammo["type"] == "HESH":
		return ""
	if not is_instance_valid(world):
		return ""  # the battle was left while this shell was still flying
	match ammo["type"]:
		"SMOKE":
			var cloud := SmokeCloud.new()
			world.add_child(cloud)  # goes when the battlefield does
			cloud.start(pos, float(ammo["smoke_radius_m"]))
		"HE", "HESH":
			var kg := float(ammo.get("filler_tnt_g", 0.0)) / 1000.0
			var note := ""
			for t in get_tree().get_nodes_in_group("tanks"):
				if t != shooter:
					var n: String = t.blast(pos, kg, zone if t == struck else "", rng)
					if t == struck:
						note = n
			return note
	return ""

func _report(info: Dictionary) -> void:
	var scene := get_tree().current_scene
	if scene and scene.has_method("report_hit"):
		scene.report_hit(info)

func _impact_fx(pos: Vector3, color: Color) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = 4.0
	l.omni_range = 4.0
	get_tree().current_scene.add_child(l)
	l.global_position = pos
	get_tree().create_timer(0.15).timeout.connect(l.queue_free)
