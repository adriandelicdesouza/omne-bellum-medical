class_name HitBody
extends RefCounted
## The shape bullets meet: every part of a man, where the picture draws it (D10).

## How far down a man is: x toward kneeling, y toward flat on the ground.
static func posture(m: Rifleman, treating: bool) -> Vector2:
	var down := minf(m.stance, 0.375) if treating else m.stance
	return Vector2(clampf((1.0 - down) * 2.0, 0.0, 1.0), clampf(1.0 - down * 2.0, 0.0, 1.0))

## Joints of the drawn soldier, measured from the picture: [head, neck, chest, hips, left arm, forearm, hand,
## right arm, forearm, hand, left thigh, shin, foot, right thigh, shin, foot] in metres right, up and forward
## of where he stands. The name is the height he is at, in hundredths, then 1 with his weapon up.
## tests/suites/suite_hits.gd holds these against the picture: measure again when a pose changes.
const POSES: Dictionary = {
	"100_0": [Vector3(0.03, 1.59, 0.10), Vector3(0.01, 1.40, 0.02), Vector3(0.01, 1.28, 0.02), Vector3(0.01, 1.01, 0.00), Vector3(-0.17, 1.36, 0.02), Vector3(-0.16, 1.13, 0.12), Vector3(-0.05, 0.98, 0.29), Vector3(0.18, 1.36, 0.02), Vector3(0.35, 1.20, -0.07), Vector3(0.23, 1.15, 0.15), Vector3(-0.06, 0.97, 0.01), Vector3(-0.10, 0.54, 0.08), Vector3(-0.11, 0.11, 0.00), Vector3(0.08, 0.97, 0.01), Vector3(0.10, 0.54, 0.09), Vector3(0.10, 0.11, -0.00)],
	"100_1": [Vector3(0.05, 1.59, 0.12), Vector3(0.01, 1.39, 0.05), Vector3(0.01, 1.28, 0.03), Vector3(0.01, 1.01, 0.00), Vector3(-0.15, 1.34, 0.11), Vector3(-0.07, 1.30, 0.34), Vector3(0.06, 1.39, 0.53), Vector3(0.17, 1.36, -0.03), Vector3(0.31, 1.22, 0.11), Vector3(0.14, 1.39, 0.19), Vector3(-0.06, 0.97, 0.01), Vector3(-0.11, 0.55, 0.11), Vector3(-0.15, 0.11, 0.13), Vector3(0.08, 0.97, 0.01), Vector3(0.11, 0.54, -0.03), Vector3(0.14, 0.11, -0.13)],
	"75_0": [Vector3(0.03, 1.29, 0.12), Vector3(0.01, 1.10, 0.04), Vector3(0.01, 0.98, 0.02), Vector3(0.01, 0.71, 0.00), Vector3(-0.17, 1.06, 0.04), Vector3(-0.16, 0.83, 0.12), Vector3(-0.05, 0.66, 0.27), Vector3(0.18, 1.06, 0.04), Vector3(0.35, 0.91, -0.07), Vector3(0.23, 0.84, 0.15), Vector3(-0.06, 0.67, 0.01), Vector3(-0.13, 0.49, 0.40), Vector3(-0.12, 0.11, 0.17), Vector3(0.08, 0.67, 0.01), Vector3(0.16, 0.29, 0.21), Vector3(0.11, 0.11, -0.20)],
	"75_1": [Vector3(0.05, 1.29, 0.14), Vector3(0.01, 1.09, 0.06), Vector3(0.01, 0.98, 0.03), Vector3(0.01, 0.71, 0.00), Vector3(-0.15, 1.04, 0.12), Vector3(-0.07, 1.01, 0.35), Vector3(0.06, 1.10, 0.55), Vector3(0.17, 1.07, -0.02), Vector3(0.31, 0.93, 0.12), Vector3(0.14, 1.10, 0.20), Vector3(-0.06, 0.67, 0.01), Vector3(-0.14, 0.51, 0.41), Vector3(-0.14, 0.11, 0.23), Vector3(0.08, 0.67, 0.01), Vector3(0.18, 0.27, 0.15), Vector3(0.13, 0.11, -0.26)],
	"50_0": [Vector3(0.03, 1.11, 0.14), Vector3(0.01, 0.91, 0.06), Vector3(0.01, 0.80, 0.03), Vector3(0.01, 0.53, 0.00), Vector3(-0.17, 0.87, 0.05), Vector3(-0.16, 0.64, 0.12), Vector3(-0.05, 0.46, 0.25), Vector3(0.18, 0.87, 0.05), Vector3(0.35, 0.74, -0.06), Vector3(0.23, 0.65, 0.14), Vector3(-0.06, 0.49, 0.01), Vector3(-0.13, 0.54, 0.44), Vector3(-0.13, 0.11, 0.33), Vector3(0.08, 0.49, 0.01), Vector3(0.22, 0.08, 0.04), Vector3(0.13, 0.12, -0.39)],
	"50_1": [Vector3(0.05, 1.10, 0.16), Vector3(0.01, 0.91, 0.08), Vector3(0.01, 0.80, 0.04), Vector3(0.01, 0.53, 0.00), Vector3(-0.15, 0.85, 0.13), Vector3(-0.07, 0.83, 0.36), Vector3(0.06, 0.92, 0.56), Vector3(0.17, 0.89, -0.00), Vector3(0.31, 0.75, 0.14), Vector3(0.14, 0.92, 0.22), Vector3(-0.06, 0.49, 0.01), Vector3(-0.13, 0.54, 0.44), Vector3(-0.13, 0.11, 0.33), Vector3(0.08, 0.49, 0.01), Vector3(0.22, 0.08, 0.04), Vector3(0.13, 0.12, -0.39)],
	"25_0": [Vector3(0.04, 0.75, 0.40), Vector3(0.01, 0.58, 0.30), Vector3(0.01, 0.50, 0.20), Vector3(0.01, 0.33, 0.00), Vector3(-0.17, 0.55, 0.26), Vector3(-0.17, 0.32, 0.19), Vector3(-0.05, 0.10, 0.16), Vector3(0.18, 0.55, 0.26), Vector3(0.38, 0.51, 0.13), Vector3(0.23, 0.32, 0.20), Vector3(-0.06, 0.29, -0.02), Vector3(-0.35, 0.11, 0.25), Vector3(-0.14, 0.10, -0.15), Vector3(0.08, 0.29, -0.02), Vector3(0.41, 0.04, -0.15), Vector3(0.15, 0.10, -0.51)],
	"25_1": [Vector3(0.05, 0.74, 0.41), Vector3(0.01, 0.57, 0.30), Vector3(0.01, 0.50, 0.21), Vector3(0.01, 0.33, 0.00), Vector3(-0.16, 0.50, 0.30), Vector3(-0.06, 0.53, 0.52), Vector3(0.04, 0.60, 0.74), Vector3(0.17, 0.59, 0.24), Vector3(0.35, 0.48, 0.38), Vector3(0.15, 0.62, 0.45), Vector3(-0.06, 0.29, -0.02), Vector3(-0.35, 0.11, 0.25), Vector3(-0.14, 0.10, -0.15), Vector3(0.08, 0.29, -0.02), Vector3(0.41, 0.04, -0.15), Vector3(0.15, 0.10, -0.51)],
	"0_0": [Vector3(0.03, 0.26, 0.51), Vector3(0.01, 0.11, 0.39), Vector3(0.01, 0.11, 0.27), Vector3(0.01, 0.12, 0.00), Vector3(-0.16, 0.09, 0.34), Vector3(0.06, 0.04, 0.27), Vector3(0.01, 0.04, 0.52), Vector3(0.18, 0.13, 0.34), Vector3(0.11, 0.04, 0.13), Vector3(0.22, 0.17, 0.32), Vector3(-0.06, 0.11, -0.04), Vector3(-0.26, 0.04, -0.42), Vector3(-0.16, 0.16, -0.84), Vector3(0.08, 0.11, -0.04), Vector3(0.27, 0.04, -0.42), Vector3(0.17, 0.16, -0.84)],
	"0_1": [Vector3(0.04, 0.26, 0.51), Vector3(0.01, 0.11, 0.39), Vector3(0.01, 0.11, 0.27), Vector3(0.01, 0.12, 0.00), Vector3(-0.16, 0.08, 0.35), Vector3(-0.07, 0.10, 0.57), Vector3(0.03, 0.15, 0.80), Vector3(0.18, 0.15, 0.34), Vector3(0.37, 0.09, 0.48), Vector3(0.15, 0.18, 0.56), Vector3(-0.06, 0.11, -0.04), Vector3(-0.26, 0.04, -0.42), Vector3(-0.16, 0.16, -0.84), Vector3(0.08, 0.11, -0.04), Vector3(0.27, 0.04, -0.42), Vector3(0.17, 0.16, -0.84)],
	"100_walk": [Vector3(0.03, 1.57, 0.12), Vector3(0.01, 1.38, 0.04), Vector3(0.01, 1.27, 0.03), Vector3(0.01, 1.00, 0.00), Vector3(-0.17, 1.34, 0.04), Vector3(-0.16, 1.11, 0.13), Vector3(-0.05, 0.95, 0.28), Vector3(0.18, 1.34, 0.04), Vector3(0.35, 1.19, -0.06), Vector3(0.23, 1.13, 0.15), Vector3(-0.06, 0.95, 0.01), Vector3(-0.10, 0.55, 0.09), Vector3(-0.11, 0.15, -0.02), Vector3(0.07, 0.95, 0.01), Vector3(0.10, 0.55, 0.12), Vector3(0.10, 0.14, 0.02)],
	"50_walk": [Vector3(0.04, 1.35, 0.23), Vector3(0.01, 1.16, 0.13), Vector3(0.01, 1.06, 0.08), Vector3(0.01, 0.80, 0.00), Vector3(-0.16, 1.12, 0.12), Vector3(-0.16, 0.88, 0.13), Vector3(-0.05, 0.67, 0.21), Vector3(0.18, 1.12, 0.12), Vector3(0.36, 1.02, -0.02), Vector3(0.23, 0.88, 0.15), Vector3(-0.06, 0.76, 0.01), Vector3(-0.13, 0.45, 0.28), Vector3(-0.11, 0.14, -0.00), Vector3(0.07, 0.76, 0.01), Vector3(0.14, 0.45, 0.29), Vector3(0.10, 0.14, 0.00)],
	"100_run": [Vector3(0.03, 1.46, 0.19), Vector3(0.01, 1.27, 0.11), Vector3(0.01, 1.16, 0.07), Vector3(0.01, 0.90, 0.00), Vector3(-0.17, 1.23, 0.10), Vector3(-0.23, 1.00, 0.13), Vector3(-0.08, 0.93, 0.33), Vector3(0.18, 1.23, 0.10), Vector3(0.34, 1.07, 0.00), Vector3(0.21, 0.90, 0.14), Vector3(-0.06, 0.86, 0.01), Vector3(-0.12, 0.53, 0.21), Vector3(-0.11, 0.18, -0.00), Vector3(0.07, 0.86, 0.01), Vector3(0.12, 0.53, 0.22), Vector3(0.10, 0.18, 0.01)]
}
enum { HEAD, NECK, CHEST, HIPS, L_ARM, L_FOREARM, L_HAND, R_ARM, R_FOREARM, R_HAND, L_THIGH, L_SHIN, L_FOOT, R_THIGH, R_SHIN, R_FOOT }
## Every part of him, as a capsule: [from, to, radius, what it is for a wound, what he is told]
const PARTS: Array = [
	[HEAD, HEAD, 0.135, "head", "head"],
	[HEAD, NECK, 0.065, "torso", "neck"],
	[NECK, CHEST, 0.165, "torso", "chest"],
	[L_ARM, R_ARM, 0.095, "torso", "shoulder"],
	[CHEST, HIPS, 0.145, "torso", "stomach"],
	[L_THIGH, R_THIGH, 0.11, "torso", "hips"],
	[L_ARM, L_FOREARM, 0.065, "arm", "upper arm"], [R_ARM, R_FOREARM, 0.065, "arm", "upper arm"],
	[L_FOREARM, L_HAND, 0.055, "arm", "forearm"], [R_FOREARM, R_HAND, 0.055, "arm", "forearm"],
	[L_HAND, L_HAND, 0.06, "arm", "hand"], [R_HAND, R_HAND, 0.06, "arm", "hand"],
	[L_THIGH, L_SHIN, 0.095, "leg", "thigh"], [R_THIGH, R_SHIN, 0.095, "leg", "thigh"],
	[L_SHIN, L_FOOT, 0.07, "leg", "shin"], [R_SHIN, R_FOOT, 0.07, "leg", "shin"],
	[L_FOOT, L_FOOT, 0.09, "leg", "foot"], [R_FOOT, R_FOOT, 0.09, "leg", "foot"]
]
const REACH_M: float = 2.2 ## No part of a man is further from the ground under him than this.

static func _pose(height: int, raise: float) -> PackedVector3Array:
	var down: Array = POSES["%d_0" % height]
	var up: Array = POSES["%d_1" % height]
	var out := PackedVector3Array()
	for i in range(down.size()):
		out.append((down[i] as Vector3).lerp(up[i], raise))
	return out

static func _mix(a: PackedVector3Array, b: PackedVector3Array, k: float) -> PackedVector3Array:
	for i in range(a.size()):
		a[i] = a[i].lerp(b[i], k)
	return a

## His joints in the world. `crouch` and `prone` as from `posture`, `raise` how far the weapon is up.
static func joints(m: Rifleman, crouch: float, prone: float, raise: float) -> PackedVector3Array:
	# The height he is at, between the measured ones
	var height := 1.0 - 0.5 * crouch if prone <= 0.0 else 0.5 * (1.0 - prone)
	var step := clampi(int(height * 4.0), 0, 3)
	var at := _mix(_pose(step * 25, raise), _pose(step * 25 + 25, raise), clampf(height * 4.0 - step, 0.0, 1.0))
	var speed := Vector2(m.vel.x, m.vel.z).length()
	var stride := clampf(speed / 1.6, 0.0, 1.0) * (1.0 - prone) * (1.0 - raise)
	if stride > 0.0:
		var standing := PackedVector3Array(POSES["100_walk"])
		_mix(standing, PackedVector3Array(POSES["100_run"]), clampf((speed - 2.2) / 2.6, 0.0, 1.0))
		at = _mix(at, _mix(standing, PackedVector3Array(POSES["50_walk"]), crouch), stride)
	var right := m.right()
	var ahead := m.ahead()
	var side := right * m.lean * Rifleman.LEAN_M * smoothstep(0.1, 0.5, m.stance)
	for i in range(at.size()):
		var p := at[i]
		var share := 0.0 if i >= L_THIGH else (0.2 if i == HIPS else (0.85 if i != HEAD else 1.0))
		at[i] = m.pos + right * p.x + Vector3.UP * p.y + ahead * p.z + side * share
	return at

## Which part of a man a segment meets first: [share of its length, what for a wound, what he is told, which of PARTS], or [].
static func strike(at: PackedVector3Array, from: Vector3, to: Vector3) -> Array:
	var best: Array = []
	var length := maxf(0.001, from.distance_to(to))
	for i in range(PARTS.size()):
		var part: Array = PARTS[i]
		var a := at[part[0]]
		var b := at[part[1]] + Vector3(0.0, 0.001, 0.0)
		var pts := Geometry3D.get_closest_points_between_segments(from, to, a, b)
		var miss := pts[0].distance_to(pts[1])
		var r: float = part[2]
		if miss > r:
			continue
		var t := maxf(0.0, from.distance_to(pts[0]) - sqrt(r * r - miss * miss)) / length # where it goes in
		if best.is_empty() or t < best[0]:
			best = [t, part[3], part[4], i]
	return best
