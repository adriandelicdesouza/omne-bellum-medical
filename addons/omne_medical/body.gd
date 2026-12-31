class_name MedBody
extends RefCounted
## The outside of a man, fitted over MedAnatomy: each bone's frame carries a stack of elliptical rings,
## and the surface through them is both what is drawn and what a bullet goes into. Sizes are those of an
## adult man of about 1.72 m, rounded. assumption: drawn from general anatomy, not measured.

## Frame: [[y, half width, half depth, how far forward its middle is], ...], y ascending, in metres.
const RINGS: Dictionary = {
	"head": [[-0.099, 0.030, 0.052, 0.036], [-0.085, 0.046, 0.062, 0.022], [-0.060, 0.064, 0.086, 0.012], [-0.020, 0.080, 0.101, 0.000],
		[0.035, 0.085, 0.107, -0.002], [0.080, 0.075, 0.095, -0.002], [0.108, 0.052, 0.068, -0.002], [0.122, 0.012, 0.016, -0.002]],
	"neck": [[-0.035, 0.085, 0.070, -0.004], [0.020, 0.068, 0.066, 0.000], [0.090, 0.061, 0.062, 0.004], [0.150, 0.058, 0.062, 0.002]],
	"chest": [[-0.166, 0.170, 0.126, 0.000], [-0.075, 0.172, 0.128, 0.000], [0.000, 0.178, 0.136, 0.000], [0.070, 0.194, 0.134, 0.000], [0.112, 0.190, 0.118, 0.002], [0.150, 0.128, 0.088, 0.000], [0.175, 0.066, 0.064, 0.000]],
	"abdomen": [[-0.112, 0.070, 0.070, 0.000], [-0.075, 0.130, 0.098, 0.000], [-0.030, 0.166, 0.112, 0.000], [0.050, 0.150, 0.108, 0.002], [0.120, 0.158, 0.116, 0.002], [0.200, 0.178, 0.128, 0.000], [0.260, 0.178, 0.130, 0.000]],
	"upper_arm": [[-0.275, 0.036, 0.038, 0.000], [-0.180, 0.042, 0.045, 0.002], [-0.070, 0.050, 0.052, 0.000], [0.000, 0.058, 0.058, 0.000], [0.040, 0.040, 0.042, 0.000]],
	"forearm": [[-0.255, 0.030, 0.026, 0.004], [-0.160, 0.037, 0.034, 0.006], [-0.060, 0.047, 0.043, 0.006], [0.025, 0.038, 0.037, 0.000]],
	"hand": [[-0.118, 0.026, 0.012, 0.006], [-0.085, 0.042, 0.017, 0.004], [-0.040, 0.043, 0.022, 0.000], [0.012, 0.031, 0.022, 0.000]],
	"thigh": [[-0.455, 0.050, 0.055, 0.004], [-0.400, 0.055, 0.062, 0.010], [-0.270, 0.066, 0.068, 0.002], [-0.130, 0.080, 0.082, 0.004], [-0.010, 0.090, 0.090, 0.002], [0.055, 0.062, 0.066, 0.000]],
	"shin": [[-0.440, 0.040, 0.042, 0.000], [-0.400, 0.038, 0.038, 0.000], [-0.270, 0.048, 0.050, -0.006], [-0.130, 0.060, 0.062, -0.006], [-0.040, 0.056, 0.058, 0.000], [0.030, 0.052, 0.056, 0.006]],
	"foot": [[-0.086, 0.044, 0.110, 0.045], [-0.070, 0.056, 0.135, 0.045], [-0.045, 0.054, 0.122, 0.040], [-0.020, 0.050, 0.085, 0.016], [0.035, 0.046, 0.052, 0.000]],
}
const PART_OF: Dictionary = {"head": "head", "neck": "neck", "chest": "upper_torso", "abdomen": "lower_torso"}
const SEGMENTS: int = 20

static var _shells: Dictionary = {}

static func rings(frame: String) -> Array:
	return RINGS[frame.trim_suffix("_l").trim_suffix("_r")]

## The surface of one frame: {faces, box, mesh}.
static func shell(frame: String) -> Dictionary:
	var key := frame.trim_suffix("_l").trim_suffix("_r")
	if not _shells.has(key):
		var stack: Array = RINGS[key]
		var grid: Array = []
		for r in stack:
			var row := PackedVector3Array()
			for j in range(SEGMENTS):
				var a := TAU * j / SEGMENTS
				row.append(Vector3(sin(a) * r[1], r[0], -(cos(a) * r[2] + r[3])))
			grid.append(row)
		var out := PackedVector3Array()
		for i in range(grid.size() - 1):
			for j in range(SEGMENTS):
				var k := (j + 1) % SEGMENTS
				out.append_array([grid[i][j], grid[i + 1][k], grid[i][k], grid[i][j], grid[i + 1][j], grid[i + 1][k]])
		for j in range(1, SEGMENTS - 1):
			out.append_array([grid[0][0], grid[0][j], grid[0][j + 1]])
			out.append_array([grid[-1][0], grid[-1][j + 1], grid[-1][j]])
		var mesh := MedAnatomy.mesh_of(out)
		_shells[key] = {"faces": out, "box": mesh.get_aabb().grow(0.001), "mesh": mesh}
	return _shells[key]

## [half width, half depth, forward] at height `y` in a frame, or [] beyond its ends.
static func section(frame: String, y: float) -> Array:
	var stack := rings(frame)
	if y < stack[0][0] or y > stack[-1][0]:
		return []
	for i in range(1, stack.size()):
		if y <= stack[i][0]:
			var k := inverse_lerp(stack[i - 1][0], stack[i][0], y)
			return [lerpf(stack[i - 1][1], stack[i][1], k), lerpf(stack[i - 1][2], stack[i][2], k), lerpf(stack[i - 1][3], stack[i][3], k)]
	return []

## How far out a point is in a frame: under 1 is inside, INF beyond its ends. `local` is in the frame.
static func out_in(frame: String, local: Vector3) -> float:
	var s := section(frame, local.y)
	if s.is_empty():
		return INF
	return Vector2(local.x / s[0], (-local.z - s[2]) / s[1]).length()

## The frame a place is deepest inside, or "" when it is outside him.
static func frame_at(frames: Dictionary, p: Vector3) -> String:
	var best := ""
	var least := 1.0
	for name in frames:
		var k := out_in(name, (frames[name] as Transform3D).affine_inverse() * p)
		if k <= least:
			least = k
			best = name
	return best

## The part a place in a frame belongs to.
static func part(frames: Dictionary, frame: String, p: Vector3) -> String:
	if frame == "abdomen" and ((frames[frame] as Transform3D).affine_inverse() * p).y < -0.02:
		return "groin"
	return PART_OF.get(frame, frame)

## The part nearest a place, for a blow that reaches him through armour.
static func part_near(frames: Dictionary, p: Vector3) -> String:
	var best := ""
	var least := INF
	for name in frames:
		var local: Vector3 = (frames[name] as Transform3D).affine_inverse() * p
		var stack := rings(name)
		var y := clampf(local.y, stack[0][0], stack[-1][0])
		var on := Vector3(0.0, y, 0.0)
		var s := section(name, y)
		var gap := local.distance_to(on) - (float(s[0]) + float(s[1])) * 0.5
		if gap < least:
			least = gap
			best = name
	return part(frames, best, p)

## Where a ray first goes into him: {at (metres along), frame, part, point}, or {}.
static func strike(frames: Dictionary, from: Vector3, dir: Vector3, reach: float = 100.0) -> Dictionary:
	var way := dir.normalized()
	var best := {}
	for name in frames:
		var hits := MedAnatomy.crossings(shell(name), frames[name], from, way, reach)
		if not hits.is_empty() and (best.is_empty() or hits[0] < best["at"]):
			var point := from + way * hits[0]
			best = {"at": hits[0], "frame": name, "part": part(frames, name, point), "point": point}
	return best
