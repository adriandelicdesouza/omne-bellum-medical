class_name PhysBody
extends Node3D
## His body as physics: thirteen rigid parts with real weight, held together at joints that stop where a
## man's do, lying on ground that stops them, and moved only by his muscles, which are torques towards the
## angle he wants. Nothing here sets a position, and no force acts on him but his muscles, his weight, what he
## touches and what strikes him. Godot's Jolt engine is used: its joints and contacts are
## solved together, so a limb that is stopped stays stopped from one step to the next.
##
## Rest ("neutral") is standing, arms hanging, facing -Z. A joint's angles are measured from there.

const HZ: int = 120

## name: [parent, joint it turns at, kilograms]. assumption: segment shares of a 70 kg man, rounded.
const PARTS: Dictionary = {
	"hips": ["", "", 11.0], "chest": ["hips", "spine", 22.0], "head": ["chest", "neck", 5.0],
	"uarm_l": ["chest", "shoulder_l", 2.1], "farm_l": ["uarm_l", "elbow_l", 1.7],
	"uarm_r": ["chest", "shoulder_r", 2.1], "farm_r": ["uarm_r", "elbow_r", 1.7],
	"thigh_l": ["hips", "hip_l", 9.5], "shin_l": ["thigh_l", "knee_l", 3.4], "foot_l": ["shin_l", "ankle_l", 1.1],
	"thigh_r": ["hips", "hip_r", 9.5], "shin_r": ["thigh_r", "knee_r", 3.4], "foot_r": ["shin_r", "ankle_r", 1.1],
}
## Where the joints are at rest: the soldier model's own, with its arms let down.
const NEUTRAL: Dictionary = {
	"root": Vector3(-0.006, 1.050, 0.014), "spine": Vector3(-0.006, 1.129, 0.012), "neck": Vector3(-0.006, 1.445, 0.001), "head": Vector3(-0.006, 1.541, -0.030),
	"shoulder_l": Vector3(-0.183, 1.402, 0.001), "elbow_l": Vector3(-0.207, 1.153, 0.004), "wrist_l": Vector3(-0.226, 0.895, 0.001),
	"shoulder_r": Vector3(0.171, 1.402, 0.001), "elbow_r": Vector3(0.195, 1.153, 0.004), "wrist_r": Vector3(0.214, 0.895, 0.000),
	"hip_l": Vector3(-0.075, 1.006, 0.001), "knee_l": Vector3(-0.097, 0.563, -0.007), "ankle_l": Vector3(-0.109, 0.108, 0.000),
	"hip_r": Vector3(0.063, 1.006, -0.001), "knee_r": Vector3(0.086, 0.563, -0.004), "ankle_r": Vector3(0.097, 0.108, 0.002),
}
## Each part's solid shapes, as capsules in the rest pose: [from, to, radius].
const SOLID: Dictionary = {
	"hips": [[Vector3(-0.07, 1.05, 0.005), Vector3(0.058, 1.05, 0.005), 0.115]],
	"chest": [[Vector3(-0.038, 1.21, 0.005), Vector3(-0.038, 1.33, 0.005), 0.118], [Vector3(0.026, 1.21, 0.005), Vector3(0.026, 1.33, 0.005), 0.118]],
	"head": [[Vector3(-0.006, 1.575, -0.02), Vector3(-0.006, 1.615, -0.02), 0.09], [Vector3(-0.006, 1.46, -0.005), Vector3(-0.006, 1.53, -0.015), 0.058]],
	"uarm_l": [[Vector3(-0.194, 1.31, 0.002), Vector3(-0.206, 1.17, 0.004), 0.042]],
	"farm_l": [[Vector3(-0.209, 1.135, 0.004), Vector3(-0.225, 0.91, 0.001), 0.04], [Vector3(-0.228, 0.87, 0.0), Vector3(-0.232, 0.81, 0.0), 0.028]],
	"uarm_r": [[Vector3(0.182, 1.31, 0.002), Vector3(0.194, 1.17, 0.004), 0.042]],
	"farm_r": [[Vector3(0.197, 1.135, 0.004), Vector3(0.213, 0.91, 0.001), 0.04], [Vector3(0.216, 0.87, 0.0), Vector3(0.220, 0.81, 0.0), 0.028]],
	"thigh_l": [[Vector3(-0.078, 0.93, 0.0), Vector3(-0.096, 0.59, -0.006), 0.075]],
	"shin_l": [[Vector3(-0.098, 0.53, -0.006), Vector3(-0.108, 0.15, 0.0), 0.053]],
	"foot_l": [[Vector3(-0.129, 0.034, 0.045), Vector3(-0.129, 0.034, -0.13), 0.032], [Vector3(-0.089, 0.034, 0.045), Vector3(-0.089, 0.034, -0.13), 0.032]],
	"thigh_r": [[Vector3(0.067, 0.93, -0.001), Vector3(0.084, 0.59, -0.004), 0.075]],
	"shin_r": [[Vector3(0.087, 0.53, -0.004), Vector3(0.096, 0.15, 0.001), 0.053]],
	"foot_r": [[Vector3(0.117, 0.034, 0.047), Vector3(0.117, 0.034, -0.128), 0.032], [Vector3(0.077, 0.034, 0.047), Vector3(0.077, 0.034, -0.128), 0.032]],
}
## Parts that lie against each other at rest without a joint between them.
const BESIDE: Array = [["thigh_l", "thigh_r"], ["uarm_l", "hips"], ["uarm_r", "hips"], ["head", "uarm_l"], ["head", "uarm_r"]]
## How far each joint goes from rest, degrees: [x low, x high, y low, y high, z low, z high]. x bends forward
## (+) or back, y twists, z leans or spreads toward his right (+). The sources are those of PainMotion.
const RANGE: Dictionary = {
	"chest": [-50.0, 25.0, -30.0, 30.0, -25.0, 25.0],
	"head": [-60.0, 70.0, -70.0, 70.0, -40.0, 40.0],
	"uarm_l": [-50.0, 170.0, -80.0, 80.0, -150.0, 30.0], "uarm_r": [-50.0, 170.0, -80.0, 80.0, -30.0, 150.0],
	"farm_l": [0.0, 145.0, -2.0, 2.0, -2.0, 2.0], "farm_r": [0.0, 145.0, -2.0, 2.0, -2.0, 2.0],
	"thigh_l": [-25.0, 120.0, -40.0, 40.0, -42.0, 20.0], "thigh_r": [-25.0, 120.0, -40.0, 40.0, -20.0, 42.0],
	"shin_l": [-145.0, 0.0, -3.0, 3.0, -3.0, 3.0], "shin_r": [-145.0, 0.0, -3.0, 3.0, -3.0, 3.0],
	"foot_l": [-35.0, 30.0, -15.0, 15.0, -15.0, 15.0], "foot_r": [-35.0, 30.0, -15.0, 15.0, -15.0, 15.0],
}
## The most a muscle group can turn its joint, newton metres. assumption: rounded from adult strength.
const STRONG: Dictionary = {"chest": 180.0, "head": 30.0, "uarm_l": 70.0, "uarm_r": 70.0, "farm_l": 50.0, "farm_r": 50.0,
	"thigh_l": 180.0, "thigh_r": 180.0, "shin_l": 150.0, "shin_r": 150.0, "foot_l": 80.0, "foot_r": 80.0}
const QUICK: float = 9.0 ## How fast a muscle closes on its angle, radians a second for each radian short.
const FASTEST: float = 7.0 ## The fastest a joint is driven, radians a second.
const HARD: float = 9.0 ## QUICK for a ligament at the end of a range,
const TIGHTENS: float = 0.10 ## Radians past the range by which a ligament is fully tight.
const LIGAMENT: float = 2.5 ## and how many times the muscle's strength it resists with.
const SHOULDER_HOLD: float = 200.0 ## Newton metres for each radian past the range.
const HINGES: Array[String] = ["farm_l", "farm_r", "shin_l", "shin_r"]
## What flesh alone resists when the muscle is not working, newton metres.
const SLACK: Dictionary = {"chest": 8.0, "head": 1.5, "uarm_l": 1.0, "uarm_r": 1.0, "farm_l": 0.6, "farm_r": 0.6,
	"thigh_l": 4.0, "thigh_r": 4.0, "shin_l": 2.0, "shin_r": 2.0, "foot_l": 1.0, "foot_r": 1.0}

## A relaxed back bends easily at first and stiffens all the way to its end. Newton metres at the end of its range:
## about 1.3 a degree on average over some 35 degrees (McGill et al., in Watt et al. 2022, PMC9293810).
static var spine: float = 47.0
const STIFFENS: float = 2.7 ## How steeply: the last quarter of the range is some eight times as stiff as the first there.

var body: Dictionary = {} ## name -> RigidBody3D, its origin at its joint.
var want: Dictionary = {} ## name -> Quaternion, the joint's wanted turn from rest.
var tone: Dictionary = {} ## name -> 0 to 1, how hard that muscle works.
var _rest: Dictionary = {} ## name -> Transform3D of the body at rest.
var _heart: Dictionary = {} ## name -> the middle of that part, from its joint.
var _joints: Dictionary = {} ## name -> the joint that hangs it from its parent.

static func rest_of(name: String) -> Vector3:
	return NEUTRAL["root"] if name == "hips" else NEUTRAL[PARTS[name][1]]

## The part `name` was joined to, and everything hung from it.
static func beyond(name: String) -> Array:
	var out: Array = [name]
	for other in PARTS:
		if PARTS[other][0] == name:
			out.append_array(beyond(other))
	return out

var floor_y: float = 0.0

func build(ground_y: float) -> void:
	floor_y = ground_y
	var ground := StaticBody3D.new()
	var plane := CollisionShape3D.new()
	var boundary := WorldBoundaryShape3D.new()
	boundary.plane = Plane(Vector3.UP, floor_y)
	plane.shape = boundary
	ground.add_child(plane)
	ground.collision_layer = 2
	ground.physics_material_override = _rough()
	add_child(ground)
	for name in PARTS:
		var part := RigidBody3D.new()
		part.can_sleep = false
		part.name = name
		part.mass = PARTS[name][2]
		part.collision_layer = 2
		part.collision_mask = 2
		part.linear_damp = 0.1
		part.angular_damp = 4.0 if name.begins_with("foot") else 0.8
		part.continuous_cd = true
		part.physics_material_override = _rough()
		mass += part.mass
		_rest[name] = Transform3D(Basis.IDENTITY, rest_of(name))
		part.transform = _rest[name]
		var heart := Vector3.ZERO
		for c in SOLID[name]:
			heart += (c[0] + c[1]) * 0.5 / SOLID[name].size()
			var from: Vector3 = c[0] - rest_of(name)
			var to: Vector3 = c[1] - rest_of(name)
			var shape := CollisionShape3D.new()
			var capsule := CapsuleShape3D.new()
			capsule.radius = c[2]
			capsule.height = from.distance_to(to) + 2.0 * float(c[2])
			shape.shape = capsule
			var up := (to - from).normalized()
			var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
			shape.transform = Transform3D(Basis(side, up, side.cross(up)), (from + to) * 0.5)
			part.add_child(shape)
		_heart[name] = heart - rest_of(name)
		add_child(part)
		body[name] = part
		want[name] = Quaternion.IDENTITY
		tone[name] = 0.0
	for pair in BESIDE:
		(body[pair[0]] as RigidBody3D).add_collision_exception_with(body[pair[1]])
	for name in PARTS:
		if PARTS[name][0] == "":
			continue
		var joint: Joint3D
		if name in HINGES: # knees and elbows: one axis, with hard stops
			var hinge := HingeJoint3D.new()
			hinge.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), rest_of(name)) # the hinge turns on its z
			var r: Array = RANGE[name]
			hinge.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
			hinge.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(-float(r[1]))) # measured the other way round
			hinge.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(-float(r[0])))
			hinge.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)
			joint = hinge
		else: # a ball, turned by a motor about each axis; drive() is its ligaments
			var ball := Generic6DOFJoint3D.new()
			ball.position = rest_of(name)
			for letter in ["x", "y", "z"]:
				ball.set("angular_limit_%s/enabled" % letter, false)
				ball.set("angular_motor_%s/enabled" % letter, true)
			joint = ball
		_joints[name] = joint
		add_child(joint)
		joint.node_a = joint.get_path_to(body[PARTS[name][0]])
		joint.node_b = joint.get_path_to(body[name])
		if name.begins_with("uarm"): # an upper arm does not pass through the chest it hangs from
			joint.exclude_nodes_from_collision = false

static func _rough() -> PhysicsMaterial:
	var m := PhysicsMaterial.new()
	m.friction = 0.9
	m.bounce = 0.0
	return m

## Puts every part where the posed body has it: `at` name -> Transform3D. Only for the moment he stops
## being drawn by the standing body and becomes this one; `moving` is how fast that was.
func take_over(at: Dictionary, moving: Vector3) -> void:
	for name in body:
		var part: RigidBody3D = body[name]
		part.global_transform = at[name]
		PhysicsServer3D.body_set_state(part.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, at[name])
		part.linear_velocity = moving
		part.angular_velocity = Vector3.ZERO

func at(name: String) -> Transform3D:
	return (body[name] as RigidBody3D).global_transform

## A rest-pose point as it is now, on part `name`.
func point(name: String, rest_point: Vector3) -> Vector3:
	return at(name) * (rest_point - rest_of(name))

## The joint's turn from rest, in its parent's frame.
func turn_of(name: String) -> Quaternion:
	if _turns.has(name):
		return _turns[name]
	var parent: RigidBody3D = body[PARTS[name][0]]
	var child: RigidBody3D = body[name]
	return (parent.global_basis.inverse() * child.global_basis).orthonormalized().get_rotation_quaternion()

## How fast the joint is turning, in its parent's frame, radians a second.
func spin_of(name: String) -> Vector3:
	var parent: RigidBody3D = body[PARTS[name][0]]
	return parent.global_basis.orthonormalized().transposed() * ((body[name] as RigidBody3D).angular_velocity - parent.angular_velocity)

## The middle of his weight, in the world.
func middle() -> Vector3:
	var sum := Vector3.ZERO
	for name in body:
		sum += (body[name] as RigidBody3D).global_transform * (_heart[name] as Vector3) * float(PARTS[name][2])
	return sum / mass

## How fast the middle of his weight is moving.
func drift() -> Vector3:
	var sum := Vector3.ZERO
	for name in body:
		var part: RigidBody3D = body[name]
		sum += part.linear_velocity * float(PARTS[name][2]) # the engine gives it at the middle of the part already
	return sum / mass

func _physics_process(dt: float) -> void:
	var slack: bool = tone.values().all(func(t: float) -> bool: return t <= 0.0)
	# Folded up on his knees with nothing holding him he is not at rest, only slow to topple.
	_perched = slack and maxf(at("hips").origin.y, at("chest").origin.y) - floor_y > PERCHED
	_quiet = _quiet + dt if slack and not _perched and speed() < STICKS_BELOW else 0.0
	if _quiet > STICKS_AFTER:
		if not settled:
			_settle()
		return
	if settled:
		disturb()
	if mover.is_valid():
		if _ticks % MotorNet.EVERY == 0:
			mover.call()
		_ticks += 1
	drive()

const STICKS_BELOW: float = 0.12 ## assumption: metres a second under which a slack body sticks where it lies,
const STICKS_AFTER: float = 0.7 ## once it has been that slow for this long.
var settled: bool = false ## Nobody is moving him and he has come to rest.
var _quiet: float = 0.0
const PERCHED: float = 0.32 ## Hips or chest higher than this, metres, is not lying down.
const LOOSE: float = 0.2 ## assumption: how much of SLACK is left in the joints then, so they do not prop him up.
var _perched: bool = false

## Joints and cloth grip once nothing moves: the joints hold as they are and the engine lets him sleep.
func _settle() -> void:
	settled = true
	for name in _joints:
		_motor(name, Vector3.ZERO, float(STRONG[name]) * 0.5)
	for part in body.values():
		(part as RigidBody3D).can_sleep = true

## Something has touched him: his joints are loose again.
func disturb() -> void:
	settled = false
	_quiet = 0.0
	for part in body.values():
		(part as RigidBody3D).can_sleep = false
		(part as RigidBody3D).sleeping = false

var mass: float = 0.0
var mover: Callable ## Asked every MotorNet.EVERY steps what the muscles should do, while one is set.
var _ticks: int = 0

const PAD: float = 0.03 ## Half the width of what a part rests on.
const PLANTED: float = 0.02 ## How near the ground a part must be to count as resting on it.

## The least share of his weight that must be on his hands, 0 to 1, if he is moving slowly. A lever: what rests on
## the ground besides his hands can only hold him up if his middle is over it, and where it is not, his hands
## bear the rest. (The engine does not tell the true forces at his hands.)
func on_hands() -> float:
	var hands := PackedVector2Array()
	var others := PackedVector2Array()
	for name in SOLID:
		var frame := at(name)
		var caps: Array = SOLID[name]
		for k in caps.size():
			for end in 2:
				var p: Vector3 = frame * ((caps[k][end] as Vector3) - rest_of(name))
				if p.y - float(caps[k][2]) - floor_y > PLANTED:
					continue
				if k == 1 and name.begins_with("farm"):
					hands.append(Vector2(p.x, p.z))
				else:
					for c in [Vector2(PAD, PAD), Vector2(-PAD, PAD), Vector2(PAD, -PAD), Vector2(-PAD, -PAD)]:
						others.append(Vector2(p.x, p.z) + c)
	if hands.is_empty() or others.is_empty():
		return 0.0
	var middle := Vector2(middle().x, middle().z)
	var hull := Geometry2D.convex_hull(others)
	if Geometry2D.is_point_in_polygon(middle, hull):
		return 0.0
	var least := 1.0
	var centre := Vector2.ZERO
	for h in hands:
		centre += h / hands.size()
	hands.append(centre)
	for h in hands: # from the hand through his middle to where the rest of him is held
		var far := h + (middle - h) * 20.0
		for k in hull.size() - 1:
			var met: Variant = Geometry2D.segment_intersects_segment(h, far, hull[k], hull[k + 1])
			if met != null:
				least = minf(least, 1.0 - h.distance_to(middle) / maxf(0.001, h.distance_to(met)))
	return clampf(least, 0.0, 1.0) if least < 1.0 else 0.0

## Muscles and ligaments, once a physics step. Each joint's motor is told how fast to turn toward the wanted
## angle and how hard it may push to do it: its muscle's strength times how hard that muscle is working. The
## engine solves this with the contacts, so a limb that meets something presses on it and stays. Past the end
## of a range the ligament takes over, far stronger than any muscle.
func drive() -> void:
	var bases := {}
	for name in body:
		bases[name] = (body[name] as RigidBody3D).global_basis.orthonormalized()
	_turns.clear()
	for name in _joints:
		_turns[name] = ((bases[PARTS[name][0]] as Basis).transposed() * (bases[name] as Basis)).get_rotation_quaternion()
	for name: String in _joints:
		var work: float = tone[name]
		var error := (want[name] as Quaternion) * (_turns[name] as Quaternion).inverse()
		if error.w < 0.0:
			error = -error
		var axis := Vector3(error.x, error.y, error.z)
		var size := axis.length()
		var turn := axis * (2.0 * atan2(size, error.w) / size) if size > 0.0001 else Vector3.ZERO
		var rate := (turn * quick).limit_length(fastest) * minf(1.0, work * 4.0)
		var force := maxf(float(SLACK[name]) * (LOOSE if _perched else 1.0), float(STRONG[name]) * work)
		var stop := _ligament(name)
		if stop != Vector3.ZERO:
			rate = (stop * HARD).limit_length(FASTEST)
			var arm := name.begins_with("uarm")
			if arm: # the shoulder has muscle and bone behind it as well
				var spring := (bases["chest"] as Basis) * stop * SHOULDER_HOLD
				(body[name] as RigidBody3D).apply_torque(spring)
				(body["chest"] as RigidBody3D).apply_torque(-spring)
			# it tightens over the first few degrees: a stop that came on all at once would chatter
			force = lerpf(force, float(STRONG[name]) * LIGAMENT * (2.0 if arm or name == "head" else 1.0), clampf(stop.length() / TIGHTENS, 0.0, 1.0))
		elif name == "chest" and work <= 0.0:
			var give := spine * (exp(STIFFENS * _bent(name)) - 1.0) / (exp(STIFFENS) - 1.0)
			if give > force:
				force = give
				rate = _turn_back(name) * SPRINGS
		_motor(name, rate, force)
	_turns.clear()

const SPRINGS: float = 2.0 ## assumption: how fast a bent back straightens by itself, radians a second for each radian.

## How far through its range a joint is, 0 at rest and 1 where the nearest end is.
func _bent(name: String) -> float:
	var e := Basis(turn_of(name)).get_euler(EULER_ORDER_XYZ)
	var out := 0.0
	for axis in 3:
		out = maxf(out, rad_to_deg(e[axis]) / float(RANGE[name][axis * 2 + (1 if e[axis] >= 0.0 else 0)]))
	return minf(out, 1.0)

## The turn that would bring a joint back to rest, in the parent's frame, radians.
func _turn_back(name: String) -> Vector3:
	var back := turn_of(name).inverse()
	if back.w < 0.0:
		back = -back
	var along := Vector3(back.x, back.y, back.z)
	return along.normalized() * 2.0 * atan2(along.length(), back.w) if along.length() > 0.00001 else Vector3.ZERO

var fastest: float = FASTEST
var quick: float = QUICK ## Faster while he moves with a purpose (MotorNet).
var _turns: Dictionary = {} ## turn_of() for every joint, while drive() works.
const SPEED_OF: Array[StringName] = [&"angular_motor_x/target_velocity", &"angular_motor_y/target_velocity", &"angular_motor_z/target_velocity"]
const LIMIT_OF: Array[StringName] = [&"angular_drive_x/torque_limit", &"angular_drive_y/torque_limit", &"angular_drive_z/torque_limit"]

## Tells a joint's motor how fast to turn (radians a second, in the parent's frame) and how hard it may push.
func _motor(name: String, rate: Vector3, force: float) -> void:
	if name in HINGES:
		var hinge: HingeJoint3D = _joints[name]
		hinge.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, -rate.x)
		hinge.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, force / HZ)
		return
	var ball: Generic6DOFJoint3D = _joints[name]
	rate = turn_of(name).inverse() * rate # the engine takes a motor's speed in the turned part's own frame
	var same: bool = _pushing.get(name, -1.0) == force
	_pushing[name] = force
	for i in 3:
		ball.set(SPEED_OF[i], -rate[i])
		if not same:
			ball.set(LIMIT_OF[i], force)

var _pushing: Dictionary = {} ## The force each ball joint was last given.

## The nearest turn to `q` that a shoulder can take, a few degrees inside its range, with the elbow bent by
## `elbow`: nobody means to put his arm where it does not go.
static func shoulder_within(q: Quaternion, elbow: Quaternion, side: float) -> Quaternion:
	var a := PainMotion.shoulder_angles(q * Vector3.DOWN, q * (elbow * Vector3.DOWN), side)
	var most := PainMotion.shoulder_most(a[1]) - 4.0
	if a[0] > most:
		q = Quaternion.IDENTITY.slerp(q, most / a[0])
		a = PainMotion.shoulder_angles(q * Vector3.DOWN, q * (elbow * Vector3.DOWN), side)
	if not is_nan(a[2]):
		var past: float = a[2] - clampf(a[2], -PainMotion.TURN_IN + 6.0, PainMotion.TURN_OUT - 6.0)
		if past != 0.0:
			q = Quaternion((q * Vector3.DOWN).normalized(), deg_to_rad(past) * side) * q
	return q.normalized()

## Which way, in the parent's frame and by how much (radians), the joint is past its range.
func _ligament(name: String) -> Vector3:
	if name in HINGES:
		return Vector3.ZERO # the hinge stops itself
	var r: Array = RANGE[name]
	if name.begins_with("uarm"):
		var side := -1.0 if name.ends_with("_l") else 1.0
		var turn := Basis(turn_of(name))
		var u := turn * Vector3.DOWN
		var fore := turn * (Basis(turn_of("farm_" + name.right(1))) * Vector3.DOWN)
		var a := PainMotion.shoulder_angles(u, fore, side)
		var out := Vector3.ZERO
		var over: float = a[0] - PainMotion.shoulder_most(a[1])
		if over > 0.0:
			var back := u.cross(Vector3.DOWN)
			out += (back.normalized() if back.length() > 0.01 else Vector3.RIGHT) * deg_to_rad(over)
		if not is_nan(a[2]):
			var past: float = a[2] - clampf(a[2], -PainMotion.TURN_IN, PainMotion.TURN_OUT)
			out += u * deg_to_rad(past) * side
		return out.limit_length(0.6)
	var q := turn_of(name)
	var e := Basis(q).get_euler(EULER_ORDER_XYZ)
	var held := e
	for axis in 3:
		held[axis] = clampf(e[axis], deg_to_rad(r[axis * 2]), deg_to_rad(r[axis * 2 + 1]))
	if held == e:
		return Vector3.ZERO
	# The way back as one turn in the parent's frame. The three angles are not about three fixed axes, so far from
	# rest their differences point the wrong way, and a neck with his weight on it was pushed further over.
	var back := (Basis.from_euler(held, EULER_ORDER_XYZ).get_rotation_quaternion() * q.inverse()).normalized()
	if back.w < 0.0:
		back = -back
	var along := Vector3(back.x, back.y, back.z)
	return (along.normalized() * 2.0 * atan2(along.length(), back.w)).limit_length(0.6) if along.length() > 0.00001 else Vector3.ZERO

## The fastest any part is moving, metres and radians a second.
func speed() -> float:
	var out := 0.0
	for part in body.values():
		out = maxf(out, (part as RigidBody3D).linear_velocity.length())
	return out

## Degrees past its range the worst joint is, and which.
func past_limits() -> Array:
	var worst: Array = [0.0, ""]
	for name in _joints:
		if name.begins_with("uarm"):
			var stop := rad_to_deg(_ligament(name).length())
			if stop > worst[0]:
				worst = [stop, name]
			continue
		var e := Basis(turn_of(name)).get_euler(EULER_ORDER_XYZ)
		var r: Array = RANGE[name]
		for axis in 3:
			var deg := rad_to_deg(e[axis])
			var over := maxf(float(r[axis * 2]) - deg, deg - float(r[axis * 2 + 1]))
			if over > worst[0]:
				worst = [over, "%s %s %d" % [name, "xyz"[axis], roundi(deg)]]
	return worst
