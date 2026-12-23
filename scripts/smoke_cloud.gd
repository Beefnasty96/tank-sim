## A cloud from a smoke shell. It grows for a few seconds, hangs, then thins out. Nobody can
## see through it, neither you nor the AI crews; shells fly through.
class_name SmokeCloud
extends Node3D

const SMOKE_LAYER := 8
const GROW := 4.0
const HOLD := 24.0
const FADE := 6.0
const PUFFS := 14

var radius := 9.0
var age := 0.0
var _body: StaticBody3D
var _puffs: Array = []
var _material: StandardMaterial3D
var _shape: SphereShape3D
static var _texture: ImageTexture

func start(pos: Vector3, r: float) -> void:
	radius = r
	global_position = Vector3(pos.x, maxf(pos.y, 0.0), pos.z)
	_body = StaticBody3D.new()
	_body.collision_layer = SMOKE_LAYER
	_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	_shape = SphereShape3D.new()
	_shape.radius = 1.0
	cs.shape = _shape
	cs.position.y = r * 0.25
	_body.add_child(cs)
	add_child(_body)
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_material.billboard_keep_scale = true
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.albedo_texture = _puff_texture()
	_material.albedo_color = Color(0.88, 0.89, 0.9)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	for i in PUFFS:
		var m := MeshInstance3D.new()
		m.mesh = quad
		m.material_override = _material
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := i * 2.4
		var out := sqrt(float(i) / PUFFS) * 0.75
		_puffs.append([m, Vector3(cos(a) * out, 0.1 + 0.55 * fposmod(i * 0.37, 1.0), sin(a) * out), 0.5 + 0.2 * fposmod(i * 0.61, 1.0)])
		add_child(m)
	_grow()

func _physics_process(delta: float) -> void:
	age += delta
	if age > GROW + HOLD + FADE:
		queue_free()
		return
	_grow()

func _grow() -> void:
	var size := radius * clampf(0.25 + 0.75 * age / GROW, 0.25, 1.0)
	var thin := clampf((age - GROW - HOLD) / FADE, 0.0, 1.0)
	_shape.radius = size * 0.85
	if thin > 0.4:
		_body.collision_layer = 0
	_material.albedo_color.a = 1.0 - thin
	for p in _puffs:
		p[0].position = p[1] * size
		p[0].scale = Vector3.ONE * size * float(p[2]) * (1.0 + 0.3 * thin)

## A soft round puff, made once.
static func _puff_texture() -> ImageTexture:
	if _texture == null:
		var n := 64
		var noise := FastNoiseLite.new()
		noise.seed = 7
		noise.frequency = 0.06
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var d := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5).length() / (n * 0.5)
				var k := noise.get_noise_2d(x, y)
				var shade := 0.9 + 0.1 * k - 0.12 * float(y) / n
				img.set_pixel(x, y, Color(shade, shade, shade, clampf((1.0 - d + 0.25 * k) * 2.2, 0.0, 1.0) if d < 1.0 else 0.0))
		_texture = ImageTexture.create_from_image(img)
	return _texture
