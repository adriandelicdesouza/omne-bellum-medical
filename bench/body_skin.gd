class_name BodySkin
extends RefCounted
## What is drawn over MedBody: the same rings, smoothed, in the game's 1944 uniform colours, one mesh for
## each bone's frame. Bare head, neck and hands. The helmet is armour and is drawn with the rest of the kit.

const CLOTH := Color(0.165, 0.155, 0.092)
const LEGS := Color(0.185, 0.165, 0.112)
const WEBBING := Color(0.215, 0.195, 0.125)
const BOOT := Color(0.085, 0.050, 0.030)
const SKIN := Color(0.46, 0.30, 0.215)
const HAIR := Color(0.085, 0.055, 0.035)
const AROUND: int = 28

static var _meshes: Dictionary = {}
static var _paint: StandardMaterial3D

static func material() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 0.85
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _paint

## The colour at a height and a turn (0 is his front) of one frame.
static func colour(key: String, y: float, a: float) -> Color:
	match key:
		"head": return HAIR if y > 0.072 or (cos(a) < -0.15 and y > -0.035) else SKIN
		"neck": return CLOTH if y < 0.008 else SKIN
		"abdomen": return WEBBING if y > 0.045 and y < 0.085 else (LEGS if y <= 0.045 else CLOTH)
		"forearm": return SKIN if y < -0.235 else CLOTH
		"hand": return SKIN
		"thigh": return LEGS
		"shin": return BOOT if y < -0.29 else LEGS
		"foot": return BOOT
	return CLOTH

static func mesh(frame: String) -> ArrayMesh:
	var key := frame.trim_suffix("_l").trim_suffix("_r")
	if _meshes.has(key):
		return _meshes[key]
	var stack: Array = MedBody.RINGS[key]
	var ys: Array[float] = []
	for i in range(stack.size() - 1):
		var n := maxi(1, ceili((float(stack[i + 1][0]) - float(stack[i][0])) / 0.012))
		for j in range(n):
			ys.append(lerpf(stack[i][0], stack[i + 1][0], j / float(n)))
	ys.append(stack[-1][0])
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var point := func(i: int, j: int) -> Array:
		var y: float = ys[i]
		var s := MedBody.section(key, y)
		var a := TAU * j / AROUND
		var below := MedBody.section(key, ys[maxi(0, i - 1)])
		var above := MedBody.section(key, ys[mini(ys.size() - 1, i + 1)])
		var rise := maxf(0.001, ys[mini(ys.size() - 1, i + 1)] - ys[maxi(0, i - 1)])
		var slope: float = ((float(above[0]) + float(above[1])) - (float(below[0]) + float(below[1]))) * 0.5 / rise
		var out := Vector3(sin(a) / maxf(0.01, s[0]), 0.0, -cos(a) / maxf(0.01, s[1])).normalized()
		return [Vector3(sin(a) * s[0], y, -(cos(a) * s[1] + s[2])), Vector3(out.x, -slope, out.z).normalized()]
	var corner := func(v: Array, paint: Color) -> void:
		tool.set_color(paint)
		tool.set_normal(v[1])
		tool.add_vertex(v[0])
	for i in range(ys.size() - 1):
		for j in range(AROUND):
			var paint := colour(key, (ys[i] + ys[i + 1]) * 0.5, TAU * (j + 0.5) / AROUND)
			for c in [[i, j], [i, j + 1], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i + 1, j]]:
				corner.call(point.call(c[0], c[1]), paint)
	for end in [0, ys.size() - 1]:
		var s := MedBody.section(key, ys[end])
		var way := Vector3.DOWN if end == 0 else Vector3.UP
		var paint := colour(key, ys[end], 0.0)
		for j in range(AROUND):
			corner.call([Vector3(0.0, ys[end], -s[2]), way], paint)
			corner.call([point.call(end, j)[0], way], paint)
			corner.call([point.call(end, j + 1)[0], way], paint)
	_meshes[key] = tool.commit()
	return _meshes[key]

## The body's parts for one man, keyed by frame, with a face so that front and back can be told apart.
static func build(parent: Node3D) -> Dictionary:
	var out := {}
	for frame in MedAnatomy.FRAMES:
		var m := MeshInstance3D.new()
		m.mesh = mesh(frame)
		m.material_override = material()
		m.layers = 2 # cloth and skin take the stains, the ground takes the pools
		m.top_level = true
		parent.add_child(m)
		out[frame] = m
	for spot in [[Vector3(-0.030, 0.006, -0.099), 0.0085, Color(0.05, 0.035, 0.03)], [Vector3(0.030, 0.006, -0.099), 0.0085, Color(0.05, 0.035, 0.03)],
			[Vector3(0.0, -0.022, -0.102), 0.015, SKIN], [Vector3(0.0, -0.052, -0.087), 0.010, Color(0.30, 0.14, 0.12)]]:
		var bit := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = spot[1]
		ball.height = float(spot[1]) * 2.0
		bit.mesh = ball
		var own := StandardMaterial3D.new()
		own.albedo_color = spot[2]
		bit.material_override = own
		bit.position = spot[0]
		bit.layers = 2
		(out["head"] as Node3D).add_child(bit)
	return out
