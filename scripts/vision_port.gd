## First-person crew view overlays. Each crew station sees the world through its own
## optic: the driver's armoured-glass slit (with gauges), the gunner's sight with its range
## scale, the loader's periscope, the commander's binoculars. Head out, the commander sees
## everything with no overlay. Looking round inside the tank there is no overlay either.
extends Control

var mode := "driver"  # driver, gunner, loader, commander, binoculars
var fov_deg := 22.0
var ladder: Array = []  # [range m, angle rad] for the gun sight range scale
var high_power := false

var speed_kmh := 0.0
var throttle := 0.0
var heading_deg := 0.0
var look_deg := 0.0
var shake := Vector2.ZERO

const SLIT_W := 0.72  # fraction of screen width
const SLIT_H := 0.30  # fraction of screen height

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func slit_rect() -> Rect2:
	var s := size
	var w := s.x * SLIT_W
	var h := s.y * SLIT_H
	return Rect2(Vector2((s.x - w) * 0.5, s.y * 0.30) + shake, Vector2(w, h))

func _process(_d: float) -> void:
	if visible:
		queue_redraw()

func _draw() -> void:
	match mode:
		"driver":
			_draw_driver()
		"gunner":
			_draw_gunner()
		"loader":
			_draw_loader()
		"binoculars":
			_draw_binoculars()
		"cupola":
			_draw_cupola()
		"inside":
			var f := get_theme_default_font()
			draw_string(f, Vector2(size.x * 0.5 - 190, size.y - 24), "INSIDE THE TANK   right stick: look round   Select: back to your post", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 0.85))
		"commander":
			var font := get_theme_default_font()
			draw_string(font, Vector2(size.x * 0.5 - 150, size.y - 24), "HEAD OUT   X: close hatch   L2: binoculars", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 0.85))

## Hatch shut: the commander looks out through one small armoured-glass block in the cupola
## ring. A dial shows which way he is looking relative to the hull.
func _draw_cupola() -> void:
	var w := size.x * 0.5
	var h := size.y * 0.16
	var r := Rect2(Vector2((size.x - w) * 0.5, (size.y - h) * 0.5), Vector2(w, h))
	var black := Color(0.03, 0.03, 0.03)
	draw_rect(Rect2(0, 0, size.x, r.position.y), black)
	draw_rect(Rect2(0, r.end.y, size.x, size.y - r.end.y), black)
	draw_rect(Rect2(0, r.position.y, r.position.x, r.size.y), black)
	draw_rect(Rect2(r.end.x, r.position.y, size.x - r.end.x, r.size.y), black)
	draw_rect(r, Color(0.35, 0.5, 0.4, 0.22))
	draw_rect(r.grow(5), Color(0.3, 0.3, 0.28), false, 10.0)
	var font := get_theme_default_font()
	var dim := Color(0.85, 0.8, 0.6)
	draw_string(font, Vector2(r.position.x, r.position.y - 18), "CUPOLA VISION BLOCK   X: open hatch   right stick: look round", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, dim)
	# Turn dial: hull outline with a pointer for the direction of view.
	var c := Vector2(size.x * 0.5, r.end.y + 90)
	draw_arc(c, 60, 0, TAU, 40, Color(0.5, 0.5, 0.45), 3.0)
	draw_rect(Rect2(c - Vector2(14, 26), Vector2(28, 52)), Color(0.4, 0.4, 0.36), false, 2.0)
	var a := deg_to_rad(look_deg) - PI * 0.5
	draw_line(c, c + Vector2(cos(a), sin(a)) * 54, Color(1.0, 0.85, 0.3), 3.0)
	draw_string(font, c + Vector2(-20, 84), "%d°" % int(fposmod(look_deg, 360.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, dim)

func _hole_circle(c: Vector2, r: float) -> void:
	var big := size.length()
	draw_arc(c, r + big * 0.5, 0, TAU, 72, Color(0.02, 0.02, 0.02), big, true)

func _draw_gunner() -> void:
	var c := size * 0.5
	var r := size.y * 0.46
	_hole_circle(c, r)
	draw_arc(c, r, 0, TAU, 72, Color(0.15, 0.15, 0.14), 6.0, true)
	var ink := Color(0.05, 0.05, 0.05, 0.9)
	var px_per_rad := (size.y * 0.5) / tan(deg_to_rad(fov_deg) * 0.5)
	# Aiming triangles: the centre point is where the gun points; side marks for leading.
	var tri := 14.0
	draw_colored_polygon(PackedVector2Array([c, c + Vector2(-tri * 0.6, tri), c + Vector2(tri * 0.6, tri)]), ink)
	for k in [-2, -1, 1, 2]:
		var x: float = c.x + k * deg_to_rad(1.0) * px_per_rad * (1.0 if high_power else 2.0)
		var h: float = tri * (0.8 if absf(k) == 1 else 0.55)
		draw_colored_polygon(PackedVector2Array([Vector2(x, c.y), Vector2(x - h * 0.5, c.y + h), Vector2(x + h * 0.5, c.y + h)]), ink)
	draw_line(Vector2(c.x - r, c.y + tri), Vector2(c.x - r * 0.12, c.y + tri), ink, 2.0)
	draw_line(Vector2(c.x + r * 0.12, c.y + tri), Vector2(c.x + r, c.y + tri), ink, 2.0)
	# Range scale: put the mark for the target's range on the target.
	var font := get_theme_default_font()
	var last_label := -1000.0
	for e in ladder:
		var y: float = c.y + tan(float(e[1])) * px_per_rad
		if y > c.y + r * 0.95:
			continue
		draw_line(Vector2(c.x - 18, y), Vector2(c.x + 18, y), ink, 2.0)
		if y - last_label >= 15.0:
			draw_string(font, Vector2(c.x + 24, y + 6), str(int(e[0]) / 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
			last_label = y
	draw_string(font, Vector2(c.x - r * 0.7, c.y + r * 0.8), "x%s   range marks in 100 m   L2: power" % ("5" if high_power else "2.5"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.1, 0.1, 0.1))

func _draw_loader() -> void:
	var w := size.x * 0.42
	var h := size.y * 0.24
	var r := Rect2(Vector2((size.x - w) * 0.5, size.y * 0.32), Vector2(w, h))
	var black := Color(0.03, 0.03, 0.03)
	draw_rect(Rect2(0, 0, size.x, r.position.y), black)
	draw_rect(Rect2(0, r.end.y, size.x, size.y - r.end.y), black)
	draw_rect(Rect2(0, r.position.y, r.position.x, r.size.y), black)
	draw_rect(Rect2(r.end.x, r.position.y, size.x - r.end.x, r.size.y), black)
	draw_rect(r, Color(0.3, 0.45, 0.4, 0.15))
	draw_rect(r.grow(4), Color(0.28, 0.28, 0.26), false, 8.0)
	var font := get_theme_default_font()
	draw_string(font, Vector2(r.position.x, r.position.y - 16), "LOADER'S PERISCOPE   right stick: turn   %+d°" % int(look_deg), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.85, 0.8, 0.6))

func _draw_binoculars() -> void:
	var black := Color(0.02, 0.02, 0.02)
	var r := size.y * 0.42
	var c1 := Vector2(size.x * 0.5 - r * 0.62, size.y * 0.5)
	var c2 := Vector2(size.x * 0.5 + r * 0.62, size.y * 0.5)
	var step := 3
	for yi in range(0, int(size.y) + step, step):
		var y := float(yi)
		var spans := []
		for c in [c1, c2]:
			var dy: float = absf(y - c.y)
			if dy < r:
				var dx := sqrt(r * r - dy * dy)
				spans.append([c.x - dx, c.x + dx])
		if spans.is_empty():
			draw_rect(Rect2(0, y, size.x, step), black)
			continue
		var x0: float = spans[0][0]
		var x1: float = spans[spans.size() - 1][1]
		draw_rect(Rect2(0, y, x0, step), black)
		draw_rect(Rect2(x1, y, size.x - x1, step), black)
	# Mil scale for estimating range.
	var ink := Color(0.05, 0.05, 0.05, 0.85)
	var c := size * 0.5
	draw_line(Vector2(c.x - r * 0.6, c.y), Vector2(c.x + r * 0.6, c.y), ink, 2.0)
	for k in range(-5, 6):
		var x: float = c.x + k * r * 0.11
		draw_line(Vector2(x, c.y - (12 if k % 5 == 0 else 6)), Vector2(x, c.y), ink, 2.0)

func _draw_driver() -> void:
	var s := size
	var r := slit_rect()
	var black := Color(0.03, 0.03, 0.03)
	# Mask: four bands around the slit.
	draw_rect(Rect2(0, 0, s.x, r.position.y), black)
	draw_rect(Rect2(0, r.end.y, s.x, s.y - r.end.y), black)
	draw_rect(Rect2(0, r.position.y, r.position.x, r.size.y), black)
	draw_rect(Rect2(r.end.x, r.position.y, s.x - r.end.x, r.size.y), black)
	# Thick laminated glass: green-grey tint, a darker edge and a steel frame.
	draw_rect(r, Color(0.35, 0.5, 0.4, 0.18))
	draw_rect(r.grow(-6), Color(0.0, 0.0, 0.0, 0.0), false, 10.0)
	draw_rect(r.grow(-3), Color(0.05, 0.08, 0.06, 0.55), false, 6.0)
	draw_rect(r.grow(4), Color(0.28, 0.28, 0.26), false, 8.0)
	for i in 4:  # bolts on the frame
		var bx := r.position.x + r.size.x * (0.15 + i * 0.233)
		draw_circle(Vector2(bx, r.position.y - 14), 4.0, Color(0.32, 0.32, 0.3))
		draw_circle(Vector2(bx, r.end.y + 14), 4.0, Color(0.32, 0.32, 0.3))
	# Instruments under the port.
	var font := get_theme_default_font()
	var dim := Color(0.85, 0.8, 0.6)
	var gy := r.end.y + 110.0
	# Speedometer dial (0-60 km/h).
	var c := Vector2(s.x * 0.33, gy)
	draw_arc(c, 62, PI * 0.75, PI * 2.25, 32, Color(0.5, 0.5, 0.45), 3.0)
	for k in 7:
		var a := PI * 0.75 + PI * 1.5 * k / 6.0
		draw_line(c + Vector2(cos(a), sin(a)) * 52, c + Vector2(cos(a), sin(a)) * 62, dim, 2.0)
		draw_string(font, c + Vector2(cos(a), sin(a)) * 40 - Vector2(9, -6), str(k * 10), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, dim)
	var na := PI * 0.75 + PI * 1.5 * clampf(absf(speed_kmh) / 60.0, 0.0, 1.0)
	draw_line(c, c + Vector2(cos(na), sin(na)) * 56, Color(1.0, 0.45, 0.2), 3.0)
	draw_circle(c, 5, dim)
	draw_string(font, c + Vector2(-30, 82), "%d km/h" % int(absf(speed_kmh)), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, dim)
	# Throttle bar: forward up, reverse down.
	var bx0 := s.x * 0.5
	draw_rect(Rect2(bx0 - 10, gy - 60, 20, 120), Color(0.15, 0.15, 0.14))
	var th := clampf(throttle, -1.0, 1.0)
	if th >= 0.0:
		draw_rect(Rect2(bx0 - 8, gy - 60 * th, 16, 60 * th), Color(0.4, 0.8, 0.35))
	else:
		draw_rect(Rect2(bx0 - 8, gy, 16, -60 * th), Color(0.85, 0.45, 0.25))
	draw_line(Vector2(bx0 - 16, gy), Vector2(bx0 + 16, gy), dim, 2.0)
	draw_string(font, Vector2(bx0 - 26, gy + 82), "THROTTLE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, dim)
	# Compass.
	var cc := Vector2(s.x * 0.67, gy)
	draw_arc(cc, 55, 0, TAU, 40, Color(0.5, 0.5, 0.45), 3.0)
	for k in 4:
		var a := deg_to_rad(-heading_deg + k * 90.0) - PI * 0.5
		draw_string(font, cc + Vector2(cos(a), sin(a)) * 40 - Vector2(6, -6), ["N", "E", "S", "W"][k], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.4, 0.3) if k == 0 else dim)
	draw_line(cc, cc + Vector2(0, -50), Color(1, 1, 1, 0.8), 2.0)
	if absf(look_deg) > 1.0:  # periscope turned off the hull axis
		var la := deg_to_rad(look_deg) - PI * 0.5
		draw_line(cc, cc + Vector2(cos(la), sin(la)) * 30, Color(1.0, 0.85, 0.3), 2.0)
	draw_string(font, Vector2(s.x * 0.5 - 150, r.position.y - 34), "DRIVER'S VISION PORT   right stick: periscope", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, dim)
