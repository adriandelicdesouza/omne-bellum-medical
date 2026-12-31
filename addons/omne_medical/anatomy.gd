class_name MedAnatomy
extends RefCounted
## What is inside a man, as shapes: organs, bones and vessels, each a triangle mesh fixed to one bone of
## his body. The mesh that is drawn is the mesh a bullet is tested against, so what is seen is what is hit.
## Every size and place here is an assumption drawn from general anatomy, not a measured model.
##
## Each bone has a frame: x to his right, y up (on a limb, toward the body), z to his back. Points below are
## given as (right, up, front) in metres from the frame's joint.

## HitBody joint numbers: the frame's own joint, the joint that says which way is up, and whether up is
## away from that joint (a limb or the head) or toward it.
const FRAMES: Dictionary = {
	"head": [HitBody.HEAD, HitBody.NECK, true], "neck": [HitBody.NECK, HitBody.HEAD, false],
	"chest": [HitBody.CHEST, HitBody.NECK, false], "abdomen": [HitBody.HIPS, HitBody.CHEST, false],
	"upper_arm_l": [HitBody.L_ARM, HitBody.L_FOREARM, true], "upper_arm_r": [HitBody.R_ARM, HitBody.R_FOREARM, true],
	"forearm_l": [HitBody.L_FOREARM, HitBody.L_HAND, true], "forearm_r": [HitBody.R_FOREARM, HitBody.R_HAND, true],
	"hand_l": [HitBody.L_HAND, HitBody.L_FOREARM, false], "hand_r": [HitBody.R_HAND, HitBody.R_FOREARM, false],
	"thigh_l": [HitBody.L_THIGH, HitBody.L_SHIN, true], "thigh_r": [HitBody.R_THIGH, HitBody.R_SHIN, true],
	"shin_l": [HitBody.L_SHIN, HitBody.L_FOOT, true], "shin_r": [HitBody.R_SHIN, HitBody.R_FOOT, true],
	"foot_l": [HitBody.L_FOOT, HitBody.L_SHIN, false], "foot_r": [HitBody.R_FOOT, HitBody.R_SHIN, false],
}

static var _all: Array = []

## A frame's place in the world from the joints and which way its front faces.
static func frame(name: String, at: PackedVector3Array, front: Vector3) -> Transform3D:
	var f: Array = FRAMES[name]
	var up := (at[f[0]] - at[f[1]] if f[2] else at[f[1]] - at[f[0]]).normalized()
	var ahead := front - up * front.dot(up)
	if ahead.length_squared() < 0.0001:
		ahead = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD)
	ahead = ahead.normalized()
	return Transform3D(Basis(ahead.cross(up), up, -ahead), at[f[0]])

## Every frame, when all that is known is the joints and which way his right is.
static func frames(at: PackedVector3Array, right: Vector3) -> Dictionary:
	var up := (at[HitBody.NECK] - at[HitBody.HIPS]).normalized()
	var front := up.cross((right - up * right.dot(up)).normalized())
	var out := {}
	for name in FRAMES:
		out[name] = frame(name, at, front)
	return out

## [{name, kind, part, frame, mesh, faces, box, shell}]. Built once.
static func all() -> Array:
	if _all.is_empty():
		_head()
		_neck()
		_chest()
		_abdomen()
		for side in [-1.0, 1.0]:
			_arm(side)
			_leg(side)
	return _all

## The distances along a ray, from `from` going `dir`, at which it crosses a structure's surface.
static func crossings(s: Dictionary, place: Transform3D, from: Vector3, dir: Vector3, reach: float) -> Array[float]:
	var into := place.affine_inverse()
	return mesh_crossings(s["faces"], s["box"], into * from, (into.basis * dir).normalized(), reach)

static func mesh_crossings(faces: PackedVector3Array, box: AABB, a: Vector3, way: Vector3, reach: float) -> Array[float]:
	var out: Array[float] = []
	if box.intersects_segment(a, a + way * reach) == null and not box.has_point(a):
		return out
	for i in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(a, way, faces[i], faces[i + 1], faces[i + 2])
		if hit != null:
			var d := a.distance_to(hit)
			if d <= reach:
				out.append(d)
	out.sort()
	var once: Array[float] = [] # a ray through a shared edge meets two triangles at one place
	for d in out:
		if once.is_empty() or d - once[-1] > 0.0004:
			once.append(d)
	return once

# ------------------------------------------------------------------ shapes

static func _p(v: Vector3) -> Vector3:
	return Vector3(v.x, v.y, -v.z)

static func _add(name: String, kind: String, part: String, on: String, tris: PackedVector3Array, shell: bool = false) -> void:
	var mesh := mesh_of(tris)
	_all.append({"name": name, "kind": kind, "part": part, "frame": on, "mesh": mesh, "faces": tris, "box": mesh.get_aabb().grow(0.001), "shell": shell})

## A mesh from triangles, smooth where they meet.
static func mesh_of(tris: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for v in tris:
		st.add_vertex(v)
	st.index()
	st.generate_normals()
	return st.commit()

static func _quad(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	out.append_array([a, b, c, a, c, d])

## A rounded body: an ellipsoid of half-sizes `r`, its surface shaped by `shape`, which takes a point on the
## unit sphere and returns it moved.
static func blob(centre: Vector3, r: Vector3, shape: Callable = Callable(), rings: int = 14, segs: int = 20) -> PackedVector3Array:
	var grid: Array = []
	for i in range(rings + 1):
		var lat := PI * i / rings - PI * 0.5
		var row := PackedVector3Array()
		for j in range(segs):
			var lon := TAU * j / segs
			var u := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
			if shape.is_valid():
				u = shape.call(u)
			row.append(_p(centre + u * r))
		grid.append(row)
	var out := PackedVector3Array()
	for i in range(rings):
		for j in range(segs):
			var k := (j + 1) % segs
			if i > 0:
				out.append_array([grid[i][j], grid[i][k], grid[i + 1][k]])
			if i < rings - 1:
				out.append_array([grid[i][j], grid[i + 1][k], grid[i + 1][j]])
	return out

## A closed pipe along `points`, as thick at each as `radii` says (the last radius serves the rest).
static func tube(points: Array, radii: Array, sides: int = 10) -> PackedVector3Array:
	var path: Array[Vector3] = []
	for p in points:
		path.append(_p(p))
	var rings: Array = []
	var side := Vector3.RIGHT
	for i in range(path.size()):
		var along := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		side = side - along * side.dot(along)
		if side.length_squared() < 0.0001:
			side = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.FORWARD)
		side = side.normalized()
		var other := along.cross(side)
		var r: float = radii[mini(i, radii.size() - 1)]
		var ring := PackedVector3Array()
		for j in range(sides):
			var a := TAU * j / sides
			ring.append(path[i] + (side * cos(a) + other * sin(a)) * r)
		rings.append(ring)
	var out := PackedVector3Array()
	for i in range(rings.size() - 1):
		for j in range(sides):
			var k := (j + 1) % sides
			_quad(out, rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j])
	for j in range(1, sides - 1):
		out.append_array([rings[0][0], rings[0][j + 1], rings[0][j]])
		out.append_array([rings[-1][0], rings[-1][j], rings[-1][j + 1]])
	return out

## A long bone: a shaft that swells to a knob at each end.
static func _long_bone(a: Vector3, b: Vector3, shaft: float, top: float, bottom: float) -> PackedVector3Array:
	var pts: Array = []
	for k in [0.0, 0.04, 0.11, 0.22, 0.5, 0.78, 0.89, 0.96, 1.0]:
		pts.append(a.lerp(b, k))
	return tube(pts, [top * 0.6, top, shaft * 1.25, shaft, shaft * 0.95, shaft, shaft * 1.3, bottom, bottom * 0.6], 12)

# ------------------------------------------------------------------ the parts

static func _head() -> void:
	var folds := func(u: Vector3) -> Vector3:
		var k := 1.0 + 0.045 * sin(u.x * 17.0) * sin(u.y * 15.0 + 1.0) * sin(u.z * 13.0 + 2.0)
		k -= 0.08 * exp(-u.x * u.x / 0.004) * maxf(0.0, u.y) # the cleft between the halves
		return u * k
	_add("brain", "brain", "head", "head", blob(Vector3(0, 0.030, -0.006), Vector3(0.068, 0.060, 0.085), folds, 22, 34))
	_add("brain stem", "brain", "head", "head", tube([Vector3(0, -0.015, -0.022), Vector3(0, -0.070, -0.028)], [0.016, 0.011]))
	_add("skull", "bone", "head", "head", blob(Vector3(0, 0.030, -0.005), Vector3(0.076, 0.069, 0.094), Callable(), 18, 28), true)
	var face := blob(Vector3(0, -0.030, 0.062), Vector3(0.050, 0.036, 0.022), Callable(), 8, 16)
	_add("face bones", "bone", "head", "head", face, true)
	_add("jaw", "bone", "head", "head", tube([Vector3(-0.05, -0.02, 0.0), Vector3(-0.042, -0.062, 0.03), Vector3(-0.02, -0.082, 0.068),
		Vector3(0, -0.085, 0.076), Vector3(0.02, -0.082, 0.068), Vector3(0.042, -0.062, 0.03), Vector3(0.05, -0.02, 0.0)], [0.008]))

static func _vertebra(part: String, on: String, y: float, f: float, size: float, i: int) -> void:
	var t := blob(Vector3(0, y, f), Vector3(size, size * 0.55, size * 0.85), Callable(), 8, 14)
	t.append_array(tube([Vector3(0, y, f - size * 0.7), Vector3(0, y - size * 0.4, f - size * 1.5)], [size * 0.28, size * 0.16], 8))
	t.append_array(tube([Vector3(-size * 1.7, y, f - size * 0.6), Vector3(size * 1.7, y, f - size * 0.6)], [size * 0.2], 8))
	_add("vertebra %s %d" % [on, i], "spine", part, on, t)

static func _neck() -> void:
	for i in range(5):
		_vertebra("neck", "neck", 0.015 + i * 0.026, -0.028, 0.014, i)
	for side in [-1.0, 1.0]:
		var hand := "right" if side > 0.0 else "left"
		_add("%s carotid artery" % hand, "artery", "neck", "neck", tube([Vector3(side * 0.022, -0.01, 0.02), Vector3(side * 0.030, 0.07, 0.016), Vector3(side * 0.036, 0.15, 0.006)], [0.0065, 0.006, 0.005]))
		_add("%s jugular vein" % hand, "vein", "neck", "neck", tube([Vector3(side * 0.038, -0.01, 0.022), Vector3(side * 0.043, 0.07, 0.014), Vector3(side * 0.047, 0.14, 0.0)], [0.008, 0.007, 0.006]))
	var rings := tube([Vector3(0, 0.0, 0.028), Vector3(0, 0.06, 0.032), Vector3(0, 0.11, 0.036)], [0.012, 0.012, 0.016])
	_add("windpipe", "airway", "neck", "neck", rings)

static func _chest() -> void:
	for i in range(9):
		_vertebra("upper_torso", "chest", -0.13 + i * 0.030, -0.072 - 0.012 * sin(PI * i / 8.0), 0.019, i)
	for side in [-1.0, 1.0]:
		var hand := "right" if side > 0.0 else "left"
		var lung := func(u: Vector3) -> Vector3:
			var out := u
			var narrow := 1.0 - 0.45 * maxf(0.0, u.y) # narrower at the top
			out.x *= narrow
			out.z *= narrow
			if u.x * side < 0.0: # flat against the middle
				out.x *= 0.55 if side > 0.0 else 0.40
			if u.y < -0.6: # hollowed over the diaphragm
				out.y = -0.6 - (-u.y - 0.6) * 0.35
			return out
		_add("%s lung" % hand, "lung", "upper_torso", "chest", blob(Vector3(side * 0.068, -0.005, -0.004), Vector3(0.052, 0.118, 0.066), lung, 20, 28))
		for i in range(8):
			var y := 0.082 - i * 0.029
			var wide: float = 0.085 + 0.048 * sin(minf(1.0, i / 5.0 + 0.25) * PI * 0.5)
			var rib: Array = []
			for j in range(13): # from the spine round to near the breastbone, dropping as it goes
				var a := PI * j / 12.0 * 0.93
				rib.append(Vector3(side * (0.016 + sin(a) * wide), y - 0.040 * j / 12.0, -cos(a) * (0.078 + i * 0.002) + 0.004))
			_add("%s rib %d" % [hand, i + 1], "bone", "upper_torso", "chest", tube(rib, [0.0058], 8))
		_add("%s collarbone" % hand, "bone", "upper_torso", "chest", tube([Vector3(side * 0.018, 0.092, 0.072), Vector3(side * 0.07, 0.108, 0.070), Vector3(side * 0.12, 0.105, 0.035), Vector3(side * 0.16, 0.10, 0.012)], [0.009, 0.007, 0.007, 0.009]))
		var blade := func(u: Vector3) -> Vector3:
			return Vector3(u.x * (0.45 + 0.55 * maxf(0.0, (u.y + 1.0) * 0.5)), u.y, u.z)
		_add("%s shoulder blade" % hand, "bone", "upper_torso", "chest", blob(Vector3(side * 0.095, 0.035, -0.092), Vector3(0.052, 0.070, 0.008), blade, 10, 18))
		_add("%s subclavian artery" % hand, "artery", "upper_torso", "chest", tube([Vector3(side * 0.008, 0.072, -0.004), Vector3(side * 0.05, 0.095, 0.02), Vector3(side * 0.11, 0.085, 0.015), Vector3(side * 0.165, 0.07, 0.008)], [0.007, 0.006, 0.0055, 0.005]))
	_add("breastbone", "bone", "upper_torso", "chest", tube([Vector3(0, 0.085, 0.072), Vector3(0, 0.03, 0.090), Vector3(0, -0.055, 0.094)], [0.017, 0.012, 0.009]))
	var heart := func(u: Vector3) -> Vector3:
		var down := maxf(0.0, -u.y)
		return Vector3(u.x * (1.0 - 0.55 * down) - 0.45 * down, u.y, u.z * (1.0 - 0.4 * down) + 0.25 * down)
	_add("heart", "heart", "upper_torso", "chest", blob(Vector3(-0.008, -0.030, 0.030), Vector3(0.046, 0.056, 0.040), heart, 18, 26))
	_add("aorta", "artery", "upper_torso", "chest", tube([Vector3(0.0, 0.01, 0.028), Vector3(0.004, 0.050, 0.022), Vector3(-0.004, 0.072, -0.006), Vector3(-0.016, 0.055, -0.038), Vector3(-0.016, 0.0, -0.046), Vector3(-0.012, -0.08, -0.046), Vector3(-0.008, -0.150, -0.040)], [0.015, 0.014, 0.0125, 0.012, 0.0115, 0.011, 0.0105], 14))
	_add("vena cava", "vein", "upper_torso", "chest", tube([Vector3(0.022, 0.08, 0.004), Vector3(0.028, 0.02, 0.008), Vector3(0.022, -0.07, -0.010), Vector3(0.018, -0.14, -0.030)], [0.011, 0.012, 0.013, 0.013], 12))
	_add("windpipe", "airway", "upper_torso", "chest", tube([Vector3(0, 0.125, 0.020), Vector3(0, 0.060, -0.004)], [0.011]))

static func _abdomen() -> void:
	for i in range(6):
		_vertebra("lower_torso", "abdomen", 0.010 + i * 0.033, -0.062 + 0.010 * sin(PI * i / 5.0), 0.023, i)
	var liver := func(u: Vector3) -> Vector3:
		var left := maxf(0.0, -u.x)
		return Vector3(u.x, u.y * (1.0 - 0.6 * left) + 0.3 * left, u.z * (1.0 - 0.45 * left) + 0.05 * u.y)
	_add("liver", "liver", "lower_torso", "abdomen", blob(Vector3(0.038, 0.155, 0.016), Vector3(0.090, 0.050, 0.066), liver, 18, 28))
	var bag := func(u: Vector3) -> Vector3:
		return Vector3(u.x + 0.35 * u.y * u.y, u.y, u.z) * (1.0 + 0.2 * u.y)
	_add("stomach", "stomach", "lower_torso", "abdomen", blob(Vector3(-0.058, 0.150, 0.030), Vector3(0.042, 0.043, 0.034), bag))
	_add("spleen", "spleen", "lower_torso", "abdomen", blob(Vector3(-0.092, 0.160, -0.030), Vector3(0.022, 0.044, 0.030)))
	for side in [-1.0, 1.0]:
		var bean := func(u: Vector3) -> Vector3:
			return Vector3(u.x + side * 0.35 * u.y * u.y, u.y, u.z)
		_add("%s kidney" % ("right" if side > 0.0 else "left"), "kidney", "lower_torso", "abdomen", blob(Vector3(side * 0.062, 0.118, -0.042), Vector3(0.026, 0.048, 0.020), bean))
	# The small bowel, coiled to and fro, and the large bowel round it
	var coil: Array = []
	for i in range(64):
		var t := i / 63.0
		coil.append(Vector3(sin(t * TAU * 4.5) * (0.055 - 0.012 * absf(t - 0.5)), 0.020 + t * 0.085 + 0.006 * sin(t * 71.0), 0.030 + 0.028 * sin(t * TAU * 9.0 + 1.0)))
	_add("small bowel", "gut", "lower_torso", "abdomen", tube(coil, [0.012], 8))
	_add("large bowel", "gut", "lower_torso", "abdomen", tube([Vector3(0.075, 0.015, 0.030), Vector3(0.085, 0.07, 0.020), Vector3(0.075, 0.108, 0.035), Vector3(0.0, 0.105, 0.070), Vector3(-0.075, 0.115, 0.035), Vector3(-0.085, 0.06, 0.010), Vector3(-0.065, 0.01, 0.020), Vector3(-0.01, -0.015, -0.020)], [0.019], 12))
	_add("bladder", "bladder", "groin", "abdomen", blob(Vector3(0, -0.040, 0.036), Vector3(0.034, 0.028, 0.030)))
	_add("aorta", "artery", "lower_torso", "abdomen", tube([Vector3(-0.008, 0.21, -0.026), Vector3(-0.008, 0.10, -0.022), Vector3(-0.004, 0.030, -0.018)], [0.0105, 0.010, 0.009], 14))
	_add("vena cava", "vein", "lower_torso", "abdomen", tube([Vector3(0.020, 0.21, -0.028), Vector3(0.018, 0.10, -0.026), Vector3(0.012, 0.025, -0.022)], [0.012], 12))
	for side in [-1.0, 1.0]:
		var hand := "right" if side > 0.0 else "left"
		_add("%s iliac artery" % hand, "artery", "groin", "abdomen", tube([Vector3(-0.004, 0.035, -0.018), Vector3(side * 0.040, -0.005, -0.010), Vector3(side * 0.066, -0.040, 0.020)], [0.0085, 0.0075, 0.007]))
		var wing := func(u: Vector3) -> Vector3:
			return Vector3(u.x + side * 0.9 * maxf(0.0, u.y), u.y, u.z * (0.6 + 0.4 * maxf(0.0, u.y)))
		var hip := blob(Vector3(side * 0.068, 0.010, -0.022), Vector3(0.026, 0.062, 0.058), wing, 12, 18)
		hip.append_array(tube([Vector3(side * 0.085, -0.035, -0.015), Vector3(side * 0.05, -0.070, 0.015), Vector3(0.0, -0.062, 0.045)], [0.017, 0.012, 0.010]))
		_add("%s hip bone" % hand, "bone", "groin", "abdomen", hip)
	var sacrum := func(u: Vector3) -> Vector3:
		return Vector3(u.x * (0.4 + 0.6 * maxf(0.0, (u.y + 1.0) * 0.5)), u.y, u.z)
	_add("sacrum", "spine", "lower_torso", "abdomen", blob(Vector3(0, -0.02, -0.060), Vector3(0.048, 0.050, 0.018), sacrum, 10, 16))

static func _arm(side: float) -> void:
	var l := "l" if side < 0.0 else "r"
	var hand := "right" if side > 0.0 else "left"
	var upper := "upper_arm_" + l
	var fore := "forearm_" + l
	var palm := "hand_" + l
	# Lengths: the drawn skeleton's, about 0.26 m and 0.24 m
	_add("%s upper arm bone" % hand, "bone", upper, upper, _long_bone(Vector3(side * 0.004, -0.008, 0), Vector3(0, -0.250, 0), 0.0115, 0.022, 0.020))
	_add("%s brachial artery" % hand, "artery", upper, upper, tube([Vector3(-side * 0.022, -0.02, 0.0), Vector3(-side * 0.024, -0.13, 0.006), Vector3(-side * 0.010, -0.25, 0.022)], [0.0055, 0.005, 0.0045]))
	_add("%s radius" % hand, "bone", fore, fore, _long_bone(Vector3(side * 0.012, -0.012, 0.004), Vector3(side * 0.017, -0.232, 0.004), 0.007, 0.010, 0.014))
	_add("%s ulna" % hand, "bone", fore, fore, _long_bone(Vector3(-side * 0.012, 0.006, -0.004), Vector3(-side * 0.015, -0.228, -0.004), 0.0068, 0.015, 0.009))
	_add("%s radial artery" % hand, "artery", fore, fore, tube([Vector3(-side * 0.002, -0.01, 0.020), Vector3(side * 0.016, -0.12, 0.020), Vector3(side * 0.020, -0.23, 0.018)], [0.004, 0.0035, 0.003]))
	_add("%s ulnar artery" % hand, "artery", fore, fore, tube([Vector3(-side * 0.002, -0.01, 0.020), Vector3(-side * 0.017, -0.10, 0.015), Vector3(-side * 0.018, -0.23, 0.014)], [0.004, 0.0035, 0.003]))
	var bones := blob(Vector3(0, -0.022, 0), Vector3(0.026, 0.016, 0.011), Callable(), 8, 14)
	for i in range(5):
		var x := (i - 2) * 0.012
		bones.append_array(tube([Vector3(x * 0.7, -0.030, 0), Vector3(x, -0.072, 0.002), Vector3(x * 1.2, -0.105 + 0.012 * absf(i - 2), 0.008)], [0.0048, 0.004, 0.0032], 8))
	_add("%s hand bones" % hand, "bone", palm, palm, bones)

static func _leg(side: float) -> void:
	var l := "l" if side < 0.0 else "r"
	var hand := "right" if side > 0.0 else "left"
	var thigh := "thigh_" + l
	var shin := "shin_" + l
	var foot := "foot_" + l
	# About 0.43 m each
	var femur := tube([Vector3(-side * 0.030, 0.018, 0), Vector3(-side * 0.012, 0.012, 0), Vector3(side * 0.016, -0.022, 0)], [0.022, 0.013, 0.017], 12)
	femur.append_array(_long_bone(Vector3(side * 0.018, -0.012, 0), Vector3(0, -0.420, 0), 0.0150, 0.024, 0.031))
	_add("%s thigh bone" % hand, "bone", thigh, thigh, femur)
	_add("%s femoral artery" % hand, "artery", thigh, thigh, tube([Vector3(0.0, -0.005, 0.048), Vector3(-side * 0.028, -0.13, 0.034), Vector3(-side * 0.036, -0.27, 0.004), Vector3(-side * 0.010, -0.38, -0.030), Vector3(0, -0.44, -0.030)], [0.0075, 0.007, 0.0062, 0.006, 0.0055]))
	_add("%s femoral vein" % hand, "vein", thigh, thigh, tube([Vector3(-side * 0.020, -0.005, 0.044), Vector3(-side * 0.046, -0.14, 0.024), Vector3(-side * 0.050, -0.27, -0.008), Vector3(-side * 0.022, -0.39, -0.038)], [0.0082, 0.0075, 0.007, 0.0065]))
	_add("%s kneecap" % hand, "bone", thigh, thigh, blob(Vector3(0, -0.420, 0.045), Vector3(0.022, 0.024, 0.011), Callable(), 8, 14))
	_add("%s shin bone" % hand, "bone", shin, shin, _long_bone(Vector3(-side * 0.004, -0.018, 0.008), Vector3(0, -0.415, 0.010), 0.0138, 0.031, 0.020))
	_add("%s calf bone" % hand, "bone", shin, shin, _long_bone(Vector3(side * 0.030, -0.045, -0.006), Vector3(side * 0.024, -0.425, -0.004), 0.0058, 0.011, 0.012))
	_add("%s tibial artery" % hand, "artery", shin, shin, tube([Vector3(0, -0.01, -0.030), Vector3(-side * 0.006, -0.12, -0.028), Vector3(-side * 0.016, -0.28, -0.016), Vector3(-side * 0.020, -0.41, -0.006)], [0.0055, 0.0045, 0.0038, 0.0032]))
	var tarsus := blob(Vector3(0, -0.035, 0.0), Vector3(0.028, 0.026, 0.040), Callable(), 8, 14)
	tarsus.append_array(tube([Vector3(0, -0.045, -0.02), Vector3(0, -0.058, -0.055)], [0.022, 0.020]))
	for i in range(5):
		var x := (i - 2) * 0.014
		tarsus.append_array(tube([Vector3(x * 0.6, -0.040, 0.025), Vector3(x, -0.066, 0.090), Vector3(x * 1.15, -0.072, 0.145 - 0.010 * absf(i - 2))], [0.007, 0.0055, 0.004], 8))
	_add("%s foot bones" % hand, "bone", foot, foot, tarsus)
