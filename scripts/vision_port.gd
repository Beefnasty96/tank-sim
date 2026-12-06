## Driver's vision port overlay: blacks out the screen except a narrow armoured-glass slit,
## with a speed gauge, throttle bar and compass drawn on the dark frame around it.
extends Control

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
	draw_string(font, Vector2(s.x * 0.5 - 150, r.position.y - 34), "DRIVER'S VISION PORT   L2: outside view", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, dim)
