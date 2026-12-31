class_name BodyModel
extends RefCounted
## What is inside a man, and what a bullet does on its way through him (D10). The parts are the 17 of
## Project Zomboid, as the plan for the player's own soldier uses them, so that a medical system and that
## self can share one body. Each wound says which part, what was broken or cut and whether the bullet came
## out. Every place and size in here is an assumption drawn from general anatomy, not a measured figure.

const PARTS: Array[String] = ["head", "neck", "upper_torso", "lower_torso", "groin",
	"upper_arm_l", "forearm_l", "hand_l", "upper_arm_r", "forearm_r", "hand_r",
	"thigh_l", "shin_l", "foot_l", "thigh_r", "shin_r", "foot_r"]
const WORDS: Dictionary = {"head": "head", "neck": "neck", "upper_torso": "chest", "lower_torso": "stomach", "groin": "groin",
	"upper_arm_l": "left upper arm", "forearm_l": "left forearm", "hand_l": "left hand",
	"upper_arm_r": "right upper arm", "forearm_r": "right forearm", "hand_r": "right hand",
	"thigh_l": "left thigh", "shin_l": "left shin", "foot_l": "left foot",
	"thigh_r": "right thigh", "shin_r": "right shin", "foot_r": "right foot"}
## How hard each part bleeds against the rest of its zone (head, torso, arm, leg).
const BLEEDS: Dictionary = {"neck": 1.8, "lower_torso": 1.1, "groin": 1.3, "thigh_l": 1.2, "thigh_r": 1.2,
	"forearm_l": 0.8, "forearm_r": 0.8, "hand_l": 0.4, "hand_r": 0.4, "foot_l": 0.4, "foot_r": 0.4}
## Which part each capsule of HitBody.PARTS belongs to, in the same order.
const OF_CAPSULE: Array[String] = ["head", "neck", "upper_torso", "upper_torso", "lower_torso", "groin",
	"upper_arm_l", "upper_arm_r", "forearm_l", "forearm_r", "hand_l", "hand_r",
	"thigh_l", "thigh_r", "shin_l", "shin_r", "foot_l", "foot_r"]

const STEP_M: float = 0.01
const FURTHEST_M: float = 1.6 ## No path through a man is longer.
const STOPS_MPS: float = 100.0 ## assumption: slower than this a bullet stays where it is.
const YAWED: float = 3.0 ## assumption: a bullet going sideways loses speed this much faster.
const BONE_KEEPS: float = 0.7 ## assumption: what is left of its speed after a bone.
const BREAKS_J: float = 100.0 ## assumption: a bone struck with less than this cracks but holds.
const HELMET_J: float = 650.0 ## assumption: a helmet stops a pistol bullet, not a rifle's.

## [kind, part, joint a, how far to b, joint b, how far, right, front, radius]: a capsule inside him, placed on
## the joints of HitBody, so it moves with him. Right and front are metres across and out of his body.
const INSIDE: Array = [
	["brain", "head", HitBody.HEAD, 0.0, HitBody.HEAD, 0.0, 0.0, 0.0, 0.11],
	["spine", "neck", HitBody.NECK, 0.0, HitBody.HEAD, 0.5, 0.0, -0.025, 0.022],
	["artery", "neck", HitBody.NECK, 0.0, HitBody.HEAD, 0.6, -0.035, 0.015, 0.014],
	["artery", "neck", HitBody.NECK, 0.0, HitBody.HEAD, 0.6, 0.035, 0.015, 0.014],
	["spine", "upper_torso", HitBody.CHEST, 0.0, HitBody.NECK, 1.0, 0.0, -0.085, 0.025],
	["spine", "lower_torso", HitBody.HIPS, 0.0, HitBody.CHEST, 1.0, 0.0, -0.085, 0.025],
	["heart", "upper_torso", HitBody.CHEST, 0.0, HitBody.CHEST, 0.45, -0.025, 0.03, 0.055],
	["artery", "upper_torso", HitBody.CHEST, 0.3, HitBody.NECK, 0.7, 0.0, -0.035, 0.018],
	["artery", "lower_torso", HitBody.HIPS, 0.0, HitBody.CHEST, 1.0, 0.0, -0.045, 0.016],
	["lung", "upper_torso", HitBody.CHEST, 0.0, HitBody.NECK, 0.7, -0.085, -0.01, 0.06],
	["lung", "upper_torso", HitBody.CHEST, 0.0, HitBody.NECK, 0.7, 0.085, -0.01, 0.06],
	["liver", "lower_torso", HitBody.HIPS, 0.65, HitBody.HIPS, 0.95, 0.065, 0.02, 0.065],
	["gut", "lower_torso", HitBody.HIPS, 0.1, HitBody.HIPS, 0.55, 0.0, 0.02, 0.095],
	["bone", "upper_torso", HitBody.CHEST, 0.1, HitBody.NECK, 0.8, 0.0, 0.11, 0.022],
	["bone", "groin", HitBody.L_THIGH, 0.0, HitBody.HIPS, 0.0, 0.0, 0.0, 0.04],
	["bone", "groin", HitBody.R_THIGH, 0.0, HitBody.HIPS, 0.0, 0.0, 0.0, 0.04],
	["bone", "upper_arm_l", HitBody.L_ARM, 0.1, HitBody.L_FOREARM, 0.9, 0.0, 0.0, 0.016],
	["bone", "upper_arm_r", HitBody.R_ARM, 0.1, HitBody.R_FOREARM, 0.9, 0.0, 0.0, 0.016],
	["artery", "upper_arm_l", HitBody.L_ARM, 0.0, HitBody.L_FOREARM, 1.0, 0.03, 0.0, 0.012],
	["artery", "upper_arm_r", HitBody.R_ARM, 0.0, HitBody.R_FOREARM, 1.0, -0.03, 0.0, 0.012],
	["bone", "forearm_l", HitBody.L_FOREARM, 0.1, HitBody.L_HAND, 0.9, 0.0, 0.0, 0.018],
	["bone", "forearm_r", HitBody.R_FOREARM, 0.1, HitBody.R_HAND, 0.9, 0.0, 0.0, 0.018],
	["bone", "hand_l", HitBody.L_HAND, 0.0, HitBody.L_HAND, 0.0, 0.0, 0.0, 0.028],
	["bone", "hand_r", HitBody.R_HAND, 0.0, HitBody.R_HAND, 0.0, 0.0, 0.0, 0.028],
	["bone", "thigh_l", HitBody.L_THIGH, 0.1, HitBody.L_SHIN, 0.95, 0.0, 0.0, 0.02],
	["bone", "thigh_r", HitBody.R_THIGH, 0.1, HitBody.R_SHIN, 0.95, 0.0, 0.0, 0.02],
	["artery", "thigh_l", HitBody.L_THIGH, 0.0, HitBody.L_SHIN, 0.7, 0.04, 0.0, 0.014],
	["artery", "thigh_r", HitBody.R_THIGH, 0.0, HitBody.R_SHIN, 0.7, -0.04, 0.0, 0.014],
	["bone", "shin_l", HitBody.L_SHIN, 0.05, HitBody.L_FOOT, 0.95, 0.0, 0.015, 0.022],
	["bone", "shin_r", HitBody.R_SHIN, 0.05, HitBody.R_FOOT, 0.95, 0.0, 0.015, 0.022],
	["bone", "foot_l", HitBody.L_FOOT, 0.0, HitBody.L_FOOT, 0.0, 0.0, 0.0, 0.035],
	["bone", "foot_r", HitBody.R_FOOT, 0.0, HitBody.R_FOOT, 0.0, 0.0, 0.0, 0.035]
]

static func zone(part: String) -> String:
	if part == "head":
		return "head"
	if part.begins_with("upper_arm") or part.begins_with("forearm") or part.begins_with("hand"):
		return "arm"
	if part.begins_with("thigh") or part.begins_with("shin") or part.begins_with("foot"):
		return "leg"
	return "torso"

## The part a wound lands in when all that is known is its zone: a fall, a fragment, the dev console.
static func somewhere(zone_name: String, rng: RandomNumberGenerator) -> String:
	var among := PARTS.filter(func(p: String) -> bool: return zone(p) == zone_name)
	return among[rng.randi() % among.size()]

## The organs, bones and arteries as capsules in the world: [kind, part, a, b, radius].
static func inside(at: PackedVector3Array, right: Vector3) -> Array:
	var up := (at[HitBody.NECK] - at[HitBody.HIPS]).normalized()
	var side := (right - up * right.dot(up)).normalized()
	var front := up.cross(side)
	var out: Array = []
	for s in INSIDE:
		var off := side * float(s[6]) + front * float(s[7])
		# The two ends lie between two joints: [a, how far from a to b] and [b, how far from a to b]
		var a: Vector3 = at[s[2]].lerp(at[s[4]], s[3]) + off
		var b: Vector3 = at[s[2]].lerp(at[s[4]], s[5]) + off + Vector3(0.0, 0.001, 0.0)
		out.append([s[0], s[1], a, b, s[8]])
	return out

static func _near(p: Vector3, a: Vector3, b: Vector3) -> float:
	return p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b))

## Takes a bullet in at `entry` going `dir` and follows it through him. `bullet` has speed (now), muzzle,
## mass_kg, gel_m (how deep it goes in 10% gelatin from the muzzle), yaw_m (how deep before it turns
## sideways) and tumbling (it already flies sideways). Returns {wounds, speed, exit, helmet}: one wound for
## each part it went through, in order, with {part, deposit_j, depth, bone, cut, organs, exit}.
static func through(at: PackedVector3Array, right: Vector3, entry: Vector3, dir: Vector3, bullet: Dictionary) -> Dictionary:
	var v: float = bullet["speed"]
	var mass: float = bullet["mass_kg"]
	var turns: float = 0.0 if bullet.get("tumbling", false) else float(bullet["yaw_m"])
	# Speed falls by a share for each metre of flesh. The share is set so that from the muzzle it stops at gel_m.
	var share := log(float(bullet["muzzle"]) / STOPS_MPS) / (float(bullet["yaw_m"]) + YAWED * maxf(0.01, float(bullet["gel_m"]) - float(bullet["yaw_m"])))
	var organs := inside(at, right)
	var wounds: Array = []
	var by_part: Dictionary = {}
	var met: Dictionary = {}
	var deep := 0.0
	var s := 0.0
	var came_out := entry
	var helmet := false
	var past := dir.normalized()
	if entry.y > at[HitBody.HEAD].y + 0.02 and entry.distance_to(at[HitBody.HEAD]) < 0.16 and 0.5 * mass * v * v < HELMET_J:
		return {"wounds": [], "speed": 0.0, "exit": entry, "helmet": true}
	while s < FURTHEST_M and v >= STOPS_MPS:
		var p := entry + past * (s + STEP_M * 0.5)
		s += STEP_M
		var capsule := -1
		var within := 0.0
		for i in range(HitBody.PARTS.size()):
			var c: Array = HitBody.PARTS[i]
			var spare := float(c[2]) - _near(p, at[c[0]], at[c[1]] + Vector3(0.0, 0.001, 0.0))
			if spare >= 0.0 and (capsule < 0 or spare / float(c[2]) > within):
				capsule = i
				within = spare / float(c[2])
		if capsule < 0:
			continue
		var part := OF_CAPSULE[capsule]
		if not by_part.has(part):
			by_part[part] = {"part": part, "deposit_j": 0.0, "depth": 0.0, "bone": false, "cut": false, "organs": [], "exit": true}
			wounds.append(by_part[part])
		var w: Dictionary = by_part[part]
		var was := v
		v *= exp(-share * (YAWED if deep >= turns else 1.0) * STEP_M)
		deep += STEP_M
		for i in range(organs.size()):
			var o: Array = organs[i]
			if met.has(i) or _near(p, o[2], o[3]) > float(o[4]):
				continue
			met[i] = true
			var owner: Dictionary = by_part.get(o[1], w)
			match o[0]:
				"bone", "spine":
					if o[0] == "spine":
						owner["organs"].append("spine")
					if 0.5 * mass * v * v >= BREAKS_J:
						owner["bone"] = true
					v *= BONE_KEEPS
					turns = 0.0
				"artery": owner["cut"] = true
				_:
					if not (o[0] in owner["organs"]):
						owner["organs"].append(o[0])
		w["deposit_j"] += 0.5 * mass * (was * was - v * v)
		w["depth"] += STEP_M
		came_out = entry + past * s
	var out := v >= STOPS_MPS
	if not out and not wounds.is_empty():
		var last: Dictionary = wounds[-1]
		last["exit"] = false
		last["deposit_j"] += 0.5 * mass * v * v
	return {"wounds": wounds, "speed": v if out else 0.0, "exit": came_out, "helmet": helmet}
