class_name SelfBlock
extends RefCounted
## His own body and the ground as obstacles: the parts of him as capsules, and how far any two that should
## not share a place have gone into each other. Positions are in the view's space, by SoldierView's joints.

## assumption: radii a little inside MedBody, so that skin may press on skin.
const TRUNK_R: float = 0.100
const TRUNK_WIDE: float = 0.060 ## The trunk is wider than it is deep: two capsules side by side.
const MARGIN: float = 0.008

## Name: [from, to, radius].
static func capsules(at: PackedVector3Array, turned: Array, rest: PackedVector3Array) -> Dictionary:
	var out := {}
	var side: Vector3 = (turned[SoldierView.CHEST] as Basis).x * TRUNK_WIDE
	var low: Vector3 = (turned[SoldierView.HIPS] as Basis).x * TRUNK_WIDE
	for s in [[-1.0, "l"], [1.0, "r"]]:
		out["belly_%s" % s[1]] = [at[SoldierView.HIPS] + low * s[0], at[SoldierView.CHEST] + side * s[0], TRUNK_R]
		out["chest_%s" % s[1]] = [at[SoldierView.CHEST] + side * s[0], at[SoldierView.CHEST].lerp(at[SoldierView.NECK], 0.65) + side * s[0], TRUNK_R]
	var up: Vector3 = (turned[SoldierView.HEAD] as Basis) * Vector3.UP
	out["head"] = [at[SoldierView.HEAD] + up * 0.035, at[SoldierView.HEAD] + up * 0.075, 0.078]
	for s in [["l", SoldierView.L_ARM, SoldierView.L_THIGH], ["r", SoldierView.R_ARM, SoldierView.R_THIGH]]:
		var arm: int = s[1]
		var leg: int = s[2]
		out["upper_arm_%s" % s[0]] = [at[arm].lerp(at[arm + 1], 0.45), at[arm + 1], 0.038]
		out["forearm_%s" % s[0]] = [at[arm + 1], at[arm + 2], 0.030]
		var along: Vector3 = (turned[arm + 2] as Basis) * (rest[arm + 2] - rest[arm + 1]).normalized()
		out["hand_%s" % s[0]] = [at[arm + 2], at[arm + 2] + along * 0.08, 0.022]
		out["thigh_%s" % s[0]] = [at[leg].lerp(at[leg + 1], 0.4), at[leg + 1], 0.062]
		out["shin_%s" % s[0]] = [at[leg + 1], at[leg + 2], 0.042]
		out["foot_%s" % s[0]] = [at[leg + 2], at[leg + 2] + (turned[leg + 2] as Basis) * Vector3(0.0, -0.035, -0.10), 0.035]
	return out

static func _trunk() -> Array:
	return ["belly_l", "belly_r", "chest_l", "chest_r"]

## What an arm of this side ("l" or "r") must not be in.
static func arm_pairs(side: String) -> Array:
	var other := "r" if side == "l" else "l"
	var out: Array = []
	for part in ["forearm_", "hand_"]:
		for thing in _trunk() + ["head", "thigh_l", "thigh_r", "shin_l", "shin_r", "forearm_" + other, "hand_" + other]:
			out.append([part + side, thing])
	for thing in _trunk() + ["head"]:
		if not thing.begins_with("chest"): # where the upper arm lies against him
			out.append(["upper_arm_" + side, thing])
	return out

## What a leg of this side must not be in.
static func leg_pairs(side: String) -> Array:
	var other := "r" if side == "l" else "l"
	var out: Array = [["thigh_" + side, "thigh_" + other]]
	for part in ["shin_", "foot_"]:
		for thing in _trunk() + ["head", "thigh_" + other, "shin_" + other, "foot_" + other]:
			out.append([part + side, thing])
	return out

## How deep one capsule is in another, and the way out for the first: [metres, direction].
static func depth(a: Array, b: Array) -> Array:
	var near := Geometry3D.get_closest_points_between_segments(a[0], a[1], b[0], b[1])
	var apart := near[0] - near[1]
	var gap := apart.length()
	return [float(a[2]) + float(b[2]) - gap, apart / gap if gap > 0.001 else Vector3.UP]

## How far a capsule is into the ground.
static func under(a: Array, floor_y: float) -> float:
	return floor_y - (minf(a[0].y, a[1].y) - float(a[2]))

## The worst of these pairs: [metres beyond touching, way out, "name in name"].
static func worst(caps: Dictionary, pairs: Array) -> Array:
	var out: Array = [0.0, Vector3.ZERO, ""]
	for p in pairs:
		var d := depth(caps[p[0]], caps[p[1]])
		if d[0] > out[0]:
			out = [d[0], d[1], "%s in %s" % p]
	return out

## Every part of him against every other it should not be in, and against the ground: [metres, which].
static func overlap(caps: Dictionary, floor_y: float) -> Array:
	var out := worst(caps, arm_pairs("l") + arm_pairs("r") + leg_pairs("l") + leg_pairs("r"))
	var deep: Array = [out[0], out[2]]
	for name in caps:
		var d := under(caps[name], floor_y)
		if d > deep[0]:
			deep = [d, "%s in the ground" % name]
	return deep
