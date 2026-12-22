## Small toolkit for building low-poly vehicle meshes in code:
## boxes, cylinders, extruded side profiles, lofted (cast) shapes, wheels and track runs.
class_name MeshKit
extends RefCounted

static func mat(c: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, rot_deg: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

static func box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(parent, b, pos, rot_deg, m)

## Many boxes as one mesh: list of [size, position, turn about X in degrees]. Much quicker
## than separate boxes for things like hundreds of track links.
static func boxes(parent: Node3D, list: Array, m: Material) -> void:
	if list.is_empty():
		return
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var tan := PackedFloat32Array()
	var idx := PackedInt32Array()
	for e in list:
		var half: Vector3 = e[0] * 0.5
		var turn := Basis(Vector3.RIGHT, deg_to_rad(e[2]))
		for axis in 3:
			for side in [-1.0, 1.0]:
				var out := Vector3.ZERO
				out[axis] = side
				var u := Vector3.ZERO
				u[(axis + 1) % 3] = 1.0
				var w := out.cross(u)
				var base := v.size()
				for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					v.append(e[1] + turn * ((out + u * c.x + w * c.y) * half))
					n.append(turn * out)
					uv.append((c + Vector2.ONE) * 0.5)
					var t := turn * u
					tan.append_array([t.x, t.y, t.z, 1.0])
				idx.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TANGENT] = tan
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_add(parent, mesh, Vector3.ZERO, Vector3.ZERO, m)

## Cylinder whose axis is Y by default; rot_deg turns it (Vector3(0,0,90) = axis along X).
static func cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, m: Material,
		rot_deg := Vector3.ZERO, segs := 16) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return _add(parent, c, pos, rot_deg, m)

static func sphere(parent: Node3D, r: float, h: float, pos: Vector3, m: Material, hemi := false) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.is_hemisphere = hemi
	s.radial_segments = 16
	s.rings = 6
	return _add(parent, s, pos, Vector3.ZERO, m)

## Extrudes a side profile (points as Vector2(z, y), any winding) across x0..x1. Flat shaded.
static func prism(parent: Node3D, profile: PackedVector2Array, x0: float, x1: float, m: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tris := Geometry2D.triangulate_polygon(profile)
	var area := 0.0
	for i in profile.size():
		var a := profile[i]
		var b := profile[(i + 1) % profile.size()]
		area += a.x * b.y - b.x * a.y
	var ccw := area > 0.0
	# Caps.
	for i in range(0, tris.size(), 3):
		var p := [profile[tris[i]], profile[tris[i + 1]], profile[tris[i + 2]]]
		# x1 cap faces +X, x0 cap faces -X.
		_tri(st, Vector3(x1, p[0].y, p[0].x), Vector3(x1, p[1].y, p[1].x), Vector3(x1, p[2].y, p[2].x), Vector3.RIGHT)
		_tri(st, Vector3(x0, p[0].y, p[0].x), Vector3(x0, p[1].y, p[1].x), Vector3(x0, p[2].y, p[2].x), Vector3.LEFT)
	# Sides.
	for i in profile.size():
		var a := profile[i]
		var b := profile[(i + 1) % profile.size()]
		var a0 := Vector3(x0, a.y, a.x)
		var a1 := Vector3(x1, a.y, a.x)
		var b0 := Vector3(x0, b.y, b.x)
		var b1 := Vector3(x1, b.y, b.x)
		var e := Vector3(0, b.y - a.y, b.x - a.x)
		var n := Vector3(0, -e.z, e.y) if ccw else Vector3(0, e.z, -e.y)
		_quad(st, a0, b0, b1, a1, n.normalized())
	st.generate_normals()
	return _add(parent, st.commit(), Vector3.ZERO, Vector3.ZERO, m)

## Lofts between horizontal rings. Each ring is [y, PackedVector2Array of (x, z)], all with the
## same point count. Smooth shaded: good for cast turrets. Caps the top and bottom.
static func loft(parent: Node3D, rings: Array, m: Material, smooth := true) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0 if smooth else -1)
	var n: int = rings[0][1].size()
	for r in range(rings.size() - 1):
		var ya: float = rings[r][0]
		var yb: float = rings[r + 1][0]
		var pa: PackedVector2Array = rings[r][1]
		var pb: PackedVector2Array = rings[r + 1][1]
		for i in n:
			var j := (i + 1) % n
			var a0 := Vector3(pa[i].x, ya, pa[i].y)
			var a1 := Vector3(pa[j].x, ya, pa[j].y)
			var b0 := Vector3(pb[i].x, yb, pb[i].y)
			var b1 := Vector3(pb[j].x, yb, pb[j].y)
			st.add_vertex(a0); st.add_vertex(b0); st.add_vertex(a1)
			st.add_vertex(a1); st.add_vertex(b0); st.add_vertex(b1)
	st.set_smooth_group(-1)
	for cap in [0, rings.size() - 1]:
		var y: float = rings[cap][0]
		var p: PackedVector2Array = rings[cap][1]
		var c := Vector3.ZERO
		for v in p:
			c += Vector3(v.x, y, v.y)
		c /= p.size()
		for i in n:
			var j := (i + 1) % n
			var a := Vector3(p[i].x, y, p[i].y)
			var b := Vector3(p[j].x, y, p[j].y)
			if cap == 0:
				st.add_vertex(c); st.add_vertex(a); st.add_vertex(b)
			else:
				st.add_vertex(c); st.add_vertex(b); st.add_vertex(a)
	st.generate_normals()
	var mesh := st.commit()
	# Winding may be inverted depending on ring direction; render both sides to be safe.
	if m is BaseMaterial3D:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _add(parent, mesh, Vector3.ZERO, Vector3.ZERO, m)

## Rounded outline in the XZ plane (tank faces -Z). Half widths at front and rear,
## lengths forward and back of the centre, squareness p (2 = ellipse, higher = boxier).
static func outline(hw_front: float, hw_rear: float, l_front: float, l_rear: float, p := 2.5, n := 28,
		z_off := 0.0, p_front := -1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var t := TAU * float(i) / n
		var c := cos(t)
		var s := sin(t)
		var front := s < 0.0  # -Z half
		var pp := p_front if (front and p_front > 0.0) else p
		var e := 2.0 / pp
		var x := signf(c) * pow(absf(c), e)
		var z := signf(s) * pow(absf(s), e)
		var hw := lerpf(hw_rear, hw_front, clampf(-z * 0.5 + 0.5, 0.0, 1.0))
		out.append(Vector2(x * hw, z * (l_front if front else l_rear) + z_off))
	return out

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, want: Vector3) -> void:
	# Godot treats clockwise triangles as front-facing.
	var n := (b - a).cross(c - a)
	if n.dot(want) > 0.0:
		st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
	else:
		st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, want: Vector3) -> void:
	_tri(st, a, b, c, want)
	_tri(st, a, c, d, want)

## Road wheel: tyre, disc and hub, axis along X.
static func wheel(parent: Node3D, r: float, w: float, pos: Vector3, tyre: Material, disc: Material, outward := 1.0) -> void:
	cyl(parent, r, r, w, pos, tyre, Vector3(0, 0, 90), 18)
	cyl(parent, r * 0.82, r * 0.82, w + 0.01, pos, disc, Vector3(0, 0, 90), 18)
	cyl(parent, r * 0.22, r * 0.25, w * 0.5, pos + Vector3(outward * (w * 0.5 + w * 0.2), 0, 0), disc, Vector3(0, 0, 90), 10)

## Sprocket: toothed look from a ring of small boxes.
static func sprocket(parent: Node3D, r: float, w: float, pos: Vector3, m: Material, dark: Material) -> void:
	cyl(parent, r * 0.85, r * 0.85, w, pos, m, Vector3(0, 0, 90), 16)
	for i in 12:
		var a := TAU * i / 12.0
		box(parent, Vector3(w * 0.9, 0.05, 0.07), pos + Vector3(0, cos(a) * r * 0.92, sin(a) * r * 0.92), dark, Vector3(rad_to_deg(-a), 0, 0))
	cyl(parent, r * 0.3, r * 0.3, w + 0.08, pos, dark, Vector3(0, 0, 90), 10)

## Track run as a chain of flat segments through a list of points (z, y) along the outside.
static func track_loop(parent: Node3D, pts: PackedVector2Array, x: float, width: float, thick: float, m: Material) -> void:
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var mid := (a + b) * 0.5
		var len := a.distance_to(b)
		var ang := atan2(b.y - a.y, b.x - a.x)
		box(parent, Vector3(width, thick, len + thick * 0.6), Vector3(x, mid.y, mid.x), m, Vector3(-rad_to_deg(ang), 0, 0))
	# Track guide horns on the top: skipped for performance.

## Points around a circle (for track wrap at sprocket/idler), from angle a0 to a1 (radians, 0 = +Z).
static func arc(cz: float, cy: float, r: float, a0: float, a1: float, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps + 1:
		var a := lerpf(a0, a1, float(i) / steps)
		out.append(Vector2(cz + sin(a) * r, cy + cos(a) * r))
	return out

## Merges every MeshInstance3D under `node` (recursively) into one MeshInstance3D with one
## surface per material. Cuts draw calls a lot, which matters on a handheld.
static func merge(node: Node3D) -> void:
	var groups := {}  # material -> SurfaceTool
	var order: Array = []
	var to_free: Array = []
	_collect(node, node, Transform3D.IDENTITY, groups, order, to_free)
	if to_free.is_empty():
		return
	var mesh := ArrayMesh.new()
	var mats: Array = []
	for e in order:
		var st: SurfaceTool = groups[e[0]]
		mesh = st.commit(mesh)
		mats.append(e[1])
	for n in to_free:
		n.get_parent().remove_child(n)
		n.free()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	for i in mats.size():
		mi.set_surface_override_material(i, mats[i])
	node.add_child(mi)

static func _collect(root: Node3D, n: Node, xf: Transform3D, groups: Dictionary, order: Array, to_free: Array) -> void:
	for c in n.get_children():
		if not (c is Node3D):
			continue
		var cx: Transform3D = xf * (c as Node3D).transform
		if c is MeshInstance3D and c.mesh != null:
			var mt: Material = c.material_override
			for s in c.mesh.get_surface_count():
				# Meshes only merge cleanly with others of the same vertex format.
				var arrs: Array = c.mesh.surface_get_arrays(s)
				var fmt := 0
				for ai in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR]:
					if arrs[ai] != null:
						fmt |= 1 << ai
				var key := "%d:%d" % [mt.get_instance_id(), fmt]
				if not groups.has(key):
					var st := SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					groups[key] = st
					order.append([key, mt])
				groups[key].append_from(c.mesh, s, cx)
			to_free.append(c)
		else:
			_collect(root, c, cx, groups, order, to_free)

## Five-pointed star in the XY plane, facing +Z, as a thin prism. Rotate it into place.
static func star(parent: Node3D, r: float, pos: Vector3, rot_deg: Vector3, m: Material) -> MeshInstance3D:
	var pts := PackedVector2Array()
	for i in 10:
		var a := PI * 0.5 + TAU * i / 10.0
		var rr := r if i % 2 == 0 else r * 0.382
		pts.append(Vector2(cos(a) * rr, sin(a) * rr))
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees = rot_deg
	parent.add_child(holder)
	# prism() extrudes a (z, y) profile along X; turn it so the star faces +Z.
	var mi := prism(holder, pts, -0.004, 0.004, m)
	mi.rotation_degrees = Vector3(0, -90, 0)
	return mi
