class_name MotorNet
extends RefCounted
## The part of him that knows how to move his weight: a small neural net, trained offline by practice on this
## same body (tools/train). Thirty times a second it is given what he feels (how his joints are turned and
## turning, which way is down, where his hands and feet are, how strong each limb is) and what he is after
## (GOALS), and it answers with the angle each joint should pull toward. It holds no poses and no order of
## steps, and it can only pull with the strength he has: PhysBody turns the answer into muscle torque.

const EVERY: int = 4 ## Physics steps between two answers.
const GOALS: Array[String] = ["stand", "fours", "front", "back", "kneel_l", "kneel_r", "sit"]
## kneel_l: his left foot flat in front of him, his right knee down. Which foot has to be said: from hands and knees
## both sides feel alike to him, and a net that treats left and right alike could not choose.
const QUICK: float = 16.0 ## PhysBody.quick while he moves with a purpose.
const FASTEST: float = 4.5 ## And PhysBody.fastest, radians a second: he does not flail.
const SMOOTH: float = 0.35 ## How much of a new answer his muscles take up at once.
## What it steers: [part, axis (0 bend, 1 twist, 2 spread)]
const STEERS: Array = [["chest", 0], ["chest", 1], ["chest", 2], ["uarm_l", 0], ["uarm_l", 1], ["uarm_l", 2], ["uarm_r", 0], ["uarm_r", 1], ["uarm_r", 2],
	["farm_l", 0], ["farm_r", 0], ["thigh_l", 0], ["thigh_l", 1], ["thigh_l", 2], ["thigh_r", 0], ["thigh_r", 1], ["thigh_r", 2],
	["shin_l", 0], ["shin_r", 0], ["foot_l", 0], ["foot_l", 2], ["foot_r", 0], ["foot_r", 2]]
## How each joint is bent, degrees, when he asks nothing of it: standing easy, knees a little bent.
const EASE: Dictionary = {"thigh_l": 9.0, "thigh_r": 9.0, "shin_l": -16.0, "shin_r": -16.0, "foot_l": 10.5, "foot_r": 10.5, "farm_l": 15.0, "farm_r": 15.0}
const BALLS: Array[String] = ["chest", "head", "uarm_l", "uarm_r", "thigh_l", "thigh_r", "foot_l", "foot_r"]
const LIMBS: Array[String] = ["arm_l", "arm_r", "leg_l", "leg_r"]
## Points he feels: [part, place in the rest pose]
const POINTS: Array = [["head", Vector3(-0.006, 1.60, -0.02)], ["farm_l", Vector3(-0.230, 0.84, 0.0)], ["farm_r", Vector3(0.218, 0.84, 0.0)],
	["shin_l", Vector3(-0.097, 0.563, -0.007)], ["shin_r", Vector3(0.086, 0.563, -0.004)], ["foot_l", Vector3(-0.109, 0.01, -0.042)], ["foot_r", Vector3(0.097, 0.01, -0.042)]]
const SEES: int = 1 + 3 + 3 + 3 + 3 + 3 + 24 + 4 + 24 + 4 + 21 + 7 + 23 + 5 + 7

var _sizes: PackedInt32Array
var _mean: PackedFloat32Array
var _scale: PackedFloat32Array
var _weights: Array[PackedFloat32Array] = [] ## Layer by layer, a row for each node: its inputs, then its bias.

static func load_from(path: String) -> MotorNet:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var net := MotorNet.new()
	net._sizes = PackedInt32Array(data["sizes"])
	net._mean = Marshalls.base64_to_raw(data["mean"]).to_float32_array()
	net._scale = Marshalls.base64_to_raw(data["scale"]).to_float32_array()
	for layer in data["layers"]:
		net._weights.append(Marshalls.base64_to_raw(layer).to_float32_array())
	return net

func run(seen: PackedFloat32Array) -> PackedFloat32Array:
	var x := PackedFloat32Array()
	x.resize(_mean.size()) # a net from before the last goals were added sees all but those
	for i in x.size():
		x[i] = clampf((seen[i] - _mean[i]) * _scale[i], -5.0, 5.0)
	for layer in _weights.size():
		var many := _sizes[layer]
		var w := _weights[layer]
		var out := PackedFloat32Array()
		out.resize(_sizes[layer + 1])
		var at := 0
		for j in out.size():
			var sum := 0.0
			for i in many:
				sum += w[at + i] * x[i]
			at += many
			sum += w[at]
			at += 1
			out[j] = tanh(sum) if layer < _weights.size() - 1 else sum
		x = out
	return x

## What he feels. Everything is measured from his own hips, so it does not matter which way he faces.
## `pulls` is what his muscles were last told, `limbs` how good each of LIMBS is, 0 to 1.
static func senses(phys: PhysBody, floor_y: float, goal: int, strength: float, limbs: PackedFloat32Array, pulls: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var hips: RigidBody3D = phys.body["hips"]
	var frame := hips.global_transform
	var into := frame.basis.orthonormalized().transposed()
	out.append(frame.origin.y - floor_y)
	_put(out, into * Vector3.UP)
	_put(out, into * (phys.body["chest"] as RigidBody3D).global_basis.y)
	_put(out, into * hips.linear_velocity)
	_put(out, into * hips.angular_velocity * 0.3)
	_put(out, into * (phys.middle() - frame.origin) * 3.0)
	var spin := PackedFloat32Array()
	for name in BALLS:
		var q := phys.turn_of(name)
		_put(out, Vector3(q.x, q.y, q.z) * (2.0 if q.w >= 0.0 else -2.0))
		_put(spin, phys.spin_of(name) * 0.2)
	for name in PhysBody.HINGES:
		var q := phys.turn_of(name)
		out.append(q.x * (2.0 if q.w >= 0.0 else -2.0))
		spin.append(phys.spin_of(name).x * 0.2)
	out.append_array(spin)
	var heights := PackedFloat32Array()
	for p in POINTS:
		var at := phys.point(p[0], p[1])
		_put(out, into * (at - frame.origin))
		heights.append(minf(at.y - floor_y, 0.6) * 3.0)
	out.append_array(heights)
	out.append_array(pulls)
	out.append(strength)
	out.append_array(limbs)
	for i in GOALS.size():
		out.append(1.0 if i == goal else 0.0)
	return out

static func _put(out: PackedFloat32Array, v: Vector3) -> void:
	out.append(v.x)
	out.append(v.y)
	out.append(v.z)

## 0 to 1, how well he is on one knee: the foot of `lead` ("l" or "r") flat with its knee up, the other knee down.
static func on_one_knee(phys: PhysBody, lead: String, floor_y: float) -> float:
	var l := lead == "l"
	var fore := phys.point("shin_" + lead, POINTS[3 if l else 4][1]).y - floor_y
	var rest := phys.point("shin_" + ("r" if l else "l"), POINTS[4 if l else 3][1]).y - floor_y
	var sole := phys.at("foot_" + lead)
	var flat := clampf(sole.basis.y.y, 0.0, 1.0) * exp(-maxf(0.0, sole.origin.y - floor_y - 0.10) * 8.0)
	return clampf(fore / 0.42, 0.0, 1.0) * flat * exp(-maxf(0.0, rest - 0.09) * 8.0)

## Takes an answer up into `pulls` and tells the muscles. 0 is standing easy; 1 and -1 are the ends of a
## joint's range. The head is kept level by itself, as a man's is.
static func pull(phys: PhysBody, answer: PackedFloat32Array, pulls: PackedFloat32Array, strength: float, limbs: PackedFloat32Array) -> void:
	phys.quick = QUICK
	phys.fastest = FASTEST
	var turn := {}
	for i in STEERS.size():
		pulls[i] += (clampf(answer[i], -1.0, 1.0) - pulls[i]) * SMOOTH
		var part: String = STEERS[i][0]
		var axis: int = STEERS[i][1]
		var r: Array = PhysBody.RANGE[part]
		var e: Vector3 = turn.get(part, Vector3.ZERO)
		var ease: float = EASE.get(part, 0.0) if axis == 0 else 0.0
		e[axis] = deg_to_rad(ease + pulls[i] * (float(r[axis * 2 + 1]) - ease if pulls[i] >= 0.0 else ease - float(r[axis * 2])))
		turn[part] = e
	_keep_balance(phys, turn)
	for part in turn:
		phys.want[part] = Basis.from_euler(turn[part], EULER_ORDER_XYZ).get_rotation_quaternion()
	for side in ["l", "r"]:
		phys.want["uarm_" + side] = PhysBody.shoulder_within(phys.want["uarm_" + side], phys.want["farm_" + side], -1.0 if side == "l" else 1.0)
	var chest := (phys.body["chest"] as RigidBody3D).global_basis.orthonormalized()
	var up := chest.transposed() * Vector3.UP
	var tilt := Vector3.UP.cross(up)
	var angle := minf(Vector3.UP.angle_to(up), deg_to_rad(45.0))
	phys.want["head"] = Quaternion(tilt.normalized(), angle) if tilt.length() > 0.01 else Quaternion.IDENTITY
	for name in phys.tone:
		var limb := -1
		if name.begins_with("uarm") or name.begins_with("farm"):
			limb = 0 if name.ends_with("_l") else 1
		elif name.begins_with("thigh") or name.begins_with("shin") or name.begins_with("foot"):
			limb = 2 if name.ends_with("_l") else 3
		phys.tone[name] = strength * (limbs[limb] if limb >= 0 else 1.0)

## The reflex under the net: on his feet, when his weight moves off them his ankles press against the lean and
## his hips swing under it. It is muscle like the rest, and fades out as he gets down.
## assumption: the gains, found by trying them on this body under shoves.
static func _keep_balance(phys: PhysBody, turn: Dictionary) -> void:
	var hips := phys.at("hips")
	var on := smoothstep(0.65, 0.90, hips.origin.y - phys.floor_y)
	if on <= 0.0:
		return
	var ahead := Vector3(-hips.basis.z.x, 0.0, -hips.basis.z.z).normalized()
	var right := Vector3(-ahead.z, 0.0, ahead.x)
	var off := phys.middle() - (phys.point("foot_l", POINTS[5][1]) + phys.point("foot_r", POINTS[6][1])) * 0.5
	var drift := phys.drift()
	var lean := 6.0 * (off.dot(ahead) - 0.015) + 1.5 * drift.dot(ahead)
	var side := 6.0 * off.dot(right) + 1.5 * drift.dot(right)
	var swing := clampf(60.0 * (off.dot(right) + 0.35 * drift.dot(right)), -18.0, 18.0)
	for s in ["_l", "_r"]:
		turn["foot" + s] += Vector3(deg_to_rad(clampf(-60.0 * lean, -25.0, 25.0)), 0.0, deg_to_rad(clampf(-30.0 * side, -12.0, 12.0))) * on
		turn["thigh" + s] += Vector3(0.0, 0.0, deg_to_rad(swing)) * on

## For the trainer: where each sense, or each answer, of a man goes in his mirror image, and its sign.
static func mirror_senses() -> Array:
	var names: Array = ["h"]
	for v in ["up", "chest", "vel"]:
		names.append_array([v + ".x-", v + ".y", v + ".z"])
	names.append_array(["spin.x", "spin.y-", "spin.z-", "mid.x-", "mid.y", "mid.z"])
	for what in ["turn", "rate"]:
		for b in BALLS:
			names.append_array([what + b + ".x", what + b + ".y-", what + b + ".z-"])
		for b in PhysBody.HINGES:
			names.append(what + b + ".x")
	for p in POINTS:
		names.append_array(["p" + p[0] + ".x-", "p" + p[0] + ".y", "p" + p[0] + ".z"])
	for p in POINTS:
		names.append("high" + p[0])
	names.append_array(_steer_names())
	names.append("strength")
	names.append_array(LIMBS)
	names.append_array(GOALS)
	return _mirror(names)

static func mirror_answers() -> Array:
	return _mirror(_steer_names())

static func _steer_names() -> Array:
	return STEERS.map(func(s: Array) -> String: return "steer%s.%d%s" % [s[0], s[1], "" if s[1] == 0 else "-"])

## A name ending in "-" changes sign in the mirror; "_l" and "_r" change places.
static func _mirror(names: Array) -> Array:
	var where := PackedInt32Array()
	var sign := PackedFloat32Array()
	for name: String in names:
		var other := name.replace("_l", "_#").replace("_r", "_l").replace("_#", "_r")
		where.append(names.find(other))
		sign.append(-1.0 if name.ends_with("-") else 1.0)
	return [where, sign]
