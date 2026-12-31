class_name MeshKit
extends RefCounted
## Small mesh builder for every man-made thing in the sector. All shapes share one material, with
## colour and roughness per vertex, so a whole building or gun is a single draw call. BakedModel adds the
## downloaded shapes to the same kit.

const STONE := Color(0.37, 0.325, 0.255, 0.92)
const SLATE := Color(0.15, 0.16, 0.18, 0.72)
const PLASTER := Color(0.43, 0.385, 0.30, 0.94)
const TIMBER := Color(0.20, 0.145, 0.095, 0.90)
const PLANK := Color(0.29, 0.22, 0.145, 0.88)
const OLIVE := Color(0.155, 0.170, 0.095, 0.72)
const CANVAS := Color(0.29, 0.275, 0.175, 0.95)
const STEEL := Color(0.10, 0.105, 0.11, 0.42)
const BURLAP := Color(0.235, 0.198, 0.132, 0.97)
const EARTH := Color(0.150, 0.115, 0.078, 0.98)
const RUBBER := Color(0.045, 0.045, 0.047, 0.85)
const BRASS := Color(0.50, 0.37, 0.15, 0.36)
const PAPER := Color(0.66, 0.60, 0.46, 0.95)
const DARK := Color(0.022, 0.022, 0.025, 0.90)

enum Pattern { PLAIN, MASONRY, SLATES, GRASSY, BODY }

static var _props: ShaderMaterial
static var _outdoor_props: ShaderMaterial
static var _noise: NoiseTexture2D

var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _bones := PackedInt32Array() # only for bodies that bend; see bind()
var _weights := PackedFloat32Array()
## Surface pattern the shader draws on what is built next.
var pattern: Pattern = Pattern.PLAIN
var _stack: Array[Transform3D] = [Transform3D.IDENTITY]

static func noise() -> NoiseTexture2D:
	if _noise == null:
		var f := FastNoiseLite.new()
		f.seed = 7
		f.frequency = 0.012
		f.fractal_octaves = 5
		_noise = NoiseTexture2D.new()
		_noise.width = 512
		_noise.height = 512
		_noise.seamless = true
		_noise.generate_mipmaps = true
		_noise.noise = f
	return _noise

## The same paint for things that always stand outdoors, of which there may be thousands.
static func outdoor_material() -> ShaderMaterial:
	if _outdoor_props == null:
		_outdoor_props = ShaderMaterial.new()
		_outdoor_props.shader = load("res://shaders/outdoor_props.gdshader")
		_outdoor_props.set_shader_parameter("noise_tex", noise())
	return _outdoor_props

static func material() -> ShaderMaterial:
	if _props == null:
		_props = ShaderMaterial.new()
		_props.shader = load("res://shaders/props.gdshader")
		_props.set_shader_parameter("noise_tex", noise())
	return _props

## Darker or lighter paint with the same roughness.
static func shade(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, c.a)

# ------------------------------------------------------------------ placement

func push(t: Transform3D) -> void:
	_stack.append(_stack[-1] * t)

func push_at(pos: Vector3, yaw: float = 0.0, pitch: float = 0.0, roll: float = 0.0) -> void:
	push(Transform3D(Basis.from_euler(Vector3(pitch, yaw, roll)), pos))

func pop() -> void:
	_stack.pop_back()

# ------------------------------------------------------------------ shapes

func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, na := Vector3.ZERO, nb := Vector3.ZERO, nc := Vector3.ZERO) -> void:
	var t := _stack[-1]
	var flat := (c - a).cross(b - a).normalized()
	for pair in [[a, na], [b, nb], [c, nc]]:
		_verts.append(t * (pair[0] as Vector3))
		var n: Vector3 = pair[1]
		_normals.append((t.basis * (flat if n == Vector3.ZERO else n)).normalized())
		_colors.append(color)
		_uvs.append(Vector2(float(pattern), 0.0))

## One ready-made vertex, placed like everything else. Three of them make a triangle.
func vertex(at: Vector3, normal: Vector3, color: Color) -> void:
	var t := _stack[-1]
	_verts.append(t * at)
	_normals.append((t.basis * normal).normalized())
	_colors.append(color)
	_uvs.append(Vector2(float(pattern), 0.0))

## Ties the latest vertex to up to four joints.
func bind(bones: PackedInt32Array, weights: PackedFloat32Array) -> void:
	_bones.append_array(bones)
	_weights.append_array(weights)

## Ties everything built since the last bind to one joint: helmets, pouches and packs on a body.
func bind_rest_to(bone: int) -> void:
	while _bones.size() < _verts.size() * 4:
		_bones.append_array([bone, 0, 0, 0])
		_weights.append_array([1.0, 0.0, 0.0, 0.0])

## Corners in clockwise order as seen from the front.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	tri(a, b, c, color)
	tri(a, c, d, color)

## Box centred on pos. `taper` narrows the top, for berms and tapered beams.
func box(pos: Vector3, size: Vector3, color: Color, yaw: float = 0.0, taper: float = 0.0) -> void:
	push_at(pos, yaw)
	var h := size * 0.5
	var k := 1.0 - taper
	var p: Array[Vector3] = [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z),
		Vector3(-h.x * k, h.y, -h.z * k), Vector3(h.x * k, h.y, -h.z * k), Vector3(h.x * k, h.y, h.z * k), Vector3(-h.x * k, h.y, h.z * k)
	]
	quad(p[4], p[5], p[6], p[7], color)
	quad(p[3], p[2], p[1], p[0], color)
	quad(p[0], p[1], p[5], p[4], color)
	quad(p[1], p[2], p[6], p[5], color)
	quad(p[2], p[3], p[7], p[6], color)
	quad(p[3], p[0], p[4], p[7], color)
	pop()

## A triangle turned so that it faces `want`, whichever way round its corners were given.
func _facing(a: Vector3, b: Vector3, c: Vector3, want: Vector3, color: Color) -> void:
	if (c - a).cross(b - a).dot(want) < 0.0:
		tri(a, c, b, color)
	else:
		tri(a, b, c, color)

## A side view cut out of a plate `width` thick across x, with its edges taken off by `bevel`. Points
## are (z, y), in either direction. Stocks, receivers, shields and hulls are made this way.
func plate(outline: Array, width: float, color: Color, bevel: float = 0.0, x: float = 0.0) -> void:
	var pts := PackedVector2Array(outline)
	if Geometry2D.is_polygon_clockwise(pts):
		pts.reverse()
	var n := pts.size()
	var inner := PackedVector2Array()
	for i in range(n):
		var before := (pts[i] - pts[(i + n - 1) % n]).normalized()
		var after := (pts[(i + 1) % n] - pts[i]).normalized()
		var inward := -(before.orthogonal() + after.orthogonal())
		if Geometry2D.is_point_in_polygon(pts[i] - inward.normalized() * 0.0005, pts):
			inward = -inward
		inner.append(pts[i] + inward.normalized() * bevel / maxf(0.35, inward.length() * 0.5))
	var half := width * 0.5
	for side in [-1.0, 1.0]:
		var face := x + float(side) * half
		var rim := x + float(side) * (half - bevel)
		var flat := Geometry2D.triangulate_polygon(inner)
		for i in range(0, flat.size(), 3):
			var c: Array[Vector3] = []
			for k in range(3):
				c.append(Vector3(face, inner[flat[i + k]].y, inner[flat[i + k]].x))
			_facing(c[0], c[1], c[2], Vector3(side, 0, 0), color)
		if bevel > 0.0:
			for i in range(n):
				var j := (i + 1) % n
				var out := _edge_out(pts, i) + Vector3(side, 0, 0)
				var a := Vector3(face, inner[i].y, inner[i].x)
				var b := Vector3(face, inner[j].y, inner[j].x)
				var c := Vector3(rim, pts[j].y, pts[j].x)
				var d := Vector3(rim, pts[i].y, pts[i].x)
				_facing(a, b, c, out, color)
				_facing(a, c, d, out, color)
	for i in range(n):
		var j := (i + 1) % n
		var out := _edge_out(pts, i)
		var l := x - half + bevel
		var r := x + half - bevel
		_facing(Vector3(l, pts[i].y, pts[i].x), Vector3(r, pts[i].y, pts[i].x), Vector3(r, pts[j].y, pts[j].x), out, color)
		_facing(Vector3(l, pts[i].y, pts[i].x), Vector3(r, pts[j].y, pts[j].x), Vector3(l, pts[j].y, pts[j].x), out, color)

static func _edge_out(pts: PackedVector2Array, i: int) -> Vector3:
	var a := pts[i]
	var b := pts[(i + 1) % pts.size()]
	var side := (b - a).orthogonal().normalized()
	if Geometry2D.is_point_in_polygon((a + b) * 0.5 + side * 0.0005, pts):
		side = -side
	return Vector3(0, side.y, side.x)

## A box with its edges taken off.
func block(pos: Vector3, size: Vector3, color: Color, bevel: float) -> void:
	push_at(pos)
	var h := size * 0.5
	plate([Vector2(-h.z, -h.y), Vector2(h.z, -h.y), Vector2(h.z, h.y), Vector2(-h.z, h.y)], size.x, color, bevel)
	pop()

## Smooth tube from a to b with optional different end radii.
func tube(a: Vector3, b: Vector3, ra: float, rb: float, color: Color, sides: int = 10, caps: bool = true) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	for i in range(sides):
		var n0 := u * cos(TAU * i / sides) + v * sin(TAU * i / sides)
		var n1 := u * cos(TAU * (i + 1) / sides) + v * sin(TAU * (i + 1) / sides)
		tri(a + n0 * ra, b + n0 * rb, b + n1 * rb, color, n0, n0, n1)
		tri(a + n0 * ra, b + n1 * rb, a + n1 * ra, color, n0, n1, n1)
		if caps:
			tri(b, b + n1 * rb, b + n0 * rb, color)
			tri(a, a + n0 * ra, a + n1 * ra, color)

## Squashed ball: heads, helmets, sandbags, bushes.
func ball(pos: Vector3, radii: Vector3, color: Color, rings: int = 5, sides: int = 9, from_deg: float = 0.0, to_deg: float = 180.0, yaw: float = 0.0) -> void:
	push_at(pos, yaw)
	for r in range(rings):
		var t0 := deg_to_rad(lerpf(from_deg, to_deg, float(r) / rings))
		var t1 := deg_to_rad(lerpf(from_deg, to_deg, float(r + 1) / rings))
		for s in range(sides):
			var p0 := TAU * s / sides
			var p1 := TAU * (s + 1) / sides
			var a := Vector3(sin(t0) * cos(p0), cos(t0), sin(t0) * sin(p0))
			var b := Vector3(sin(t0) * cos(p1), cos(t0), sin(t0) * sin(p1))
			var c := Vector3(sin(t1) * cos(p1), cos(t1), sin(t1) * sin(p1))
			var d := Vector3(sin(t1) * cos(p0), cos(t1), sin(t1) * sin(p0))
			if r > 0 or from_deg > 0.0:
				tri(a * radii, c * radii, b * radii, color, a / radii, c / radii, b / radii)
			tri(a * radii, d * radii, c * radii, color, a / radii, d / radii, c / radii)
	pop()

## Gable roof along z: two slopes with thickness, sitting on wall tops at y = 0.
func gable(size: Vector3, overhang: float, color: Color) -> void:
	var x := size.x * 0.5 + overhang
	var z := size.z * 0.5 + overhang
	var drop := -overhang * size.y / (size.x * 0.5)
	var t := 0.16
	for side in [-1.0, 1.0]:
		var eave := Vector3(side * x, drop, 0.0)
		var ridge := Vector3(0.0, size.y, 0.0)
		var up := Vector3(0.0, t, 0.0)
		var zz := Vector3(0.0, 0.0, z)
		if side > 0.0:
			quad(ridge + up - zz, eave + up - zz, eave + up + zz, ridge + up + zz, color)
			quad(ridge + zz, eave + zz, eave - zz, ridge - zz, shade(color, 0.7))
			quad(eave - zz, eave + zz, eave + zz + up, eave - zz + up, shade(color, 0.8))
		else:
			quad(ridge + up + zz, eave + up + zz, eave + up - zz, ridge + up - zz, color)
			quad(ridge - zz, eave - zz, eave + zz, ridge + zz, shade(color, 0.7))
			quad(eave + zz, eave - zz, eave - zz + up, eave + zz + up, shade(color, 0.8))

## Heap of earth with a lumpy surface and turf on its flatter parts. `size` is the footprint and height.
## `clear` is the half size of a room around the origin that the heap must stay out of.
func mound(pos: Vector3, size: Vector3, seed_value: int, flat_top: float = 0.45, clear: Vector2 = Vector2.ZERO) -> void:
	var f := FastNoiseLite.new()
	f.seed = seed_value
	f.frequency = 0.22
	var nx := maxi(6, int(size.x / 0.7))
	var nz := maxi(6, int(size.z / 0.7))
	var pts: Array[Vector3] = []
	for iz in range(nz + 1):
		for ix in range(nx + 1):
			var u := ix / float(nx) * 2.0 - 1.0
			var v := iz / float(nz) * 2.0 - 1.0
			var edge := maxf(absf(u), absf(v)) * 0.6 + Vector2(u, v).length() * 0.4
			var h := size.y * (1.0 - smoothstep(flat_top, 1.08, edge))
			var x := u * size.x * 0.5
			var z := v * size.z * 0.5
			var lump := f.get_noise_2d(x + pos.x, z + pos.z)
			var p := pos + Vector3(x + lump * 0.35, h * (1.0 + lump * 0.22) - 0.15, z + f.get_noise_2d(z, x) * 0.35)
			if absf(p.x) < clear.x and absf(p.z) < clear.y:
				if absf(pos.z) > absf(pos.x):
					p.z = signf(pos.z) * clear.y
				else:
					p.x = signf(pos.x) * clear.x
			pts.append(p)
	var before := pattern
	pattern = Pattern.GRASSY
	for iz in range(nz):
		for ix in range(nx):
			var i := iz * (nx + 1) + ix
			quad(pts[i], pts[i + 1], pts[i + nx + 2], pts[i + nx + 1], EARTH)
	pattern = before

## Row of filled sandbags between two points, laid in staggered courses.
func sandbags(a: Vector3, b: Vector3, courses: int, rng: RandomNumberGenerator) -> void:
	var along := b - a
	var yaw := atan2(-along.z, along.x)
	var step := 0.52
	for c in range(courses):
		var n := int(along.length() / step)
		for i in range(n + 1):
			var p := a + along.normalized() * (i * step + (0.26 if c % 2 == 1 else 0.0))
			ball(p + Vector3(0.0, 0.11 + c * 0.19, rng.randf_range(-0.03, 0.03)), Vector3(0.30, 0.125, 0.19), shade(BURLAP, rng.randf_range(0.8, 1.08)), 4, 7, 0.0, 180.0, yaw + rng.randf_range(-0.1, 0.1))

func crate(pos: Vector3, size: Vector3, yaw: float = 0.0, color: Color = PLANK) -> void:
	push_at(pos, yaw)
	box(Vector3(0.0, size.y * 0.5, 0.0), size, color)
	for y in [0.12, 0.88]:
		box(Vector3(0.0, size.y * y, 0.0), Vector3(size.x + 0.03, size.y * 0.12, size.z + 0.03), shade(color, 0.72))
	pop()

# ------------------------------------------------------------------ output

func is_empty() -> bool:
	return _verts.is_empty()

func commit(outdoors: bool = false) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	var format := 0
	if not _bones.is_empty(): # the paint's grain is laid on the resting body, so it moves with the cloth
		arrays[Mesh.ARRAY_BONES] = _bones
		arrays[Mesh.ARRAY_WEIGHTS] = _weights
		var rest := PackedFloat32Array()
		rest.resize(_verts.size() * 3)
		for i in range(_verts.size()):
			rest[i * 3] = _verts[i].x
			rest[i * 3 + 1] = _verts[i].y
			rest[i * 3 + 2] = _verts[i].z
		arrays[Mesh.ARRAY_CUSTOM0] = rest
		format = Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	var mesh := ArrayMesh.new()
	if not _verts.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
		mesh.surface_set_material(0, outdoor_material() if outdoors else material())
	return mesh

func instance(parent: Node, node_name: String, pos: Vector3 = Vector3.ZERO, yaw: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = commit()
	mi.position = pos
	mi.rotation.y = yaw
	parent.add_child(mi)
	return mi
