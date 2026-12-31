class_name WeaponModel
extends Resource
## A weapon built by tools/weapons (measured shapes, no downloads), in metres with the muzzle along -Z.
## Parts that move have a mesh of their own: "bolt" (or a pistol's slide), "mag", "trigger", "belt" and
## "bipod". All parts sit where they belong, so an untouched part needs no transform.

@export var parts: Dictionary = {} ## name -> ArrayMesh
@export var whole: ArrayMesh ## Everything in one, for weapons in other men's hands.

static var _loaded: Dictionary = {}
static var _paint: ShaderMaterial

static func of(model: String) -> WeaponModel:
	if not _loaded.has(model):
		_loaded[model] = load("res://assets/weapons/%s.res" % model)
	return _loaded[model]

static func paint() -> ShaderMaterial:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = load("res://shaders/weapon.gdshader")
		_paint.set_shader_parameter("noise_tex", MeshKit.noise())
	return _paint

## A mesh to draw, painted. Returns null for a part this weapon does not have.
func mesh(part: String = "") -> ArrayMesh:
	var m: ArrayMesh = whole if part.is_empty() else parts.get(part)
	if m != null and m.surface_get_material(0) == null:
		m.surface_set_material(0, paint())
	return m

## The player's own hands on a weapon, in sleeves of his side's cloth: "right" and "left".
static func sleeve_paint(cloth: Color) -> ShaderMaterial:
	var m: ShaderMaterial = paint().duplicate()
	m.set_shader_parameter("cloth", Vector3(cloth.r, cloth.g, cloth.b))
	return m
