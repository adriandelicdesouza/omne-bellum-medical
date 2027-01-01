extends SceneTree
## A practice ground: a crowd of bodies that try, over and over, to do what they are told, for the trainer
## (main.rs) to learn from. One of several processes; each talks to the trainer over a local socket.
##   godot --headless --fixed-fps 30 --path . -s tools/train/practice.gd -- <port> <bodies> <seed>
## Nothing here shows him how: he starts lying as he happened to fall, or standing, or somewhere he got to
## before, and is only told how well he is doing (_worth).

const LONG: int = 330 ## Answers in one try: eleven seconds.

var men: Array[PhysBody] = []
var state: Array[Dictionary] = []
var lain: Array = [] ## Ways of lying: [[transform, velocity, spin] for each part]
var been: Array = [] ## Places he got to in earlier tries.
## Only here, never in the game: while he learns he is pulled up by the chest, as a learner is held, with up to
## this share of his weight. It fades as he manages, and a quarter of the tries have none.
var help: float = 0.8
var hands: float = 0.0 ## Of those who got up lately, how many leaned on their hands.
var chain: float = 0.0 ## And of those sent up by way of hands and knees, how many got there.
var dice := RandomNumberGenerator.new()

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var many := int(args[1])
	dice.seed = int(args[2]) * 7919 + 13
	if args.size() > 3:
		help = float(args[3])
	for i in many:
		var b := PhysBody.new()
		root.add_child(b)
		b.build(0.0)
		if i > 0:
			b.get_child(0).free() # one ground is enough
		men.append(b)
		state.append({})
	await _drop_them()
	var wire := StreamPeerTCP.new()
	wire.connect_to_host("127.0.0.1", int(args[0]))
	while wire.get_status() == StreamPeerTCP.STATUS_CONNECTING:
		wire.poll()
		OS.delay_msec(5)
	wire.set_no_delay(true)
	var hello := StreamPeerBuffer.new()
	hello.put_u32(MotorNet.SEES)
	hello.put_u32(MotorNet.STEERS.size())
	hello.put_u32(many)
	hello.put_data(MotorNet.mirror_senses()[0].to_byte_array())
	hello.put_data(MotorNet.mirror_senses()[1].to_byte_array())
	hello.put_data(MotorNet.mirror_answers()[0].to_byte_array())
	hello.put_data(MotorNet.mirror_answers()[1].to_byte_array())
	wire.put_data(hello.data_array)
	for i in many:
		_begin(i)
		state[i]["t"] = dice.randi_range(0, LONG - 30) # so that they do not all end together
	var worth := PackedFloat32Array()
	var over := PackedFloat32Array()
	var told := PackedFloat32Array()
	for list in [worth, over, told]:
		list.resize(many)
	told.fill(-1.0)
	var steers := MotorNet.STEERS.size()
	while true:
		var out := PackedFloat32Array()
		for i in many:
			var s := state[i]
			out.append_array(MotorNet.senses(men[i], 0.0, s["goal"], s["strength"] * s["effort"], s["limbs"], s["pulls"]))
		out.append_array(worth)
		out.append_array(over)
		out.append_array(told)
		if wire.put_data(out.to_byte_array()) != OK:
			break
		var got := wire.get_data(many * steers * 4)
		if got[0] != OK:
			break
		var answers: PackedFloat32Array = (got[1] as PackedByteArray).to_float32_array()
		for i in many:
			var s := state[i]
			var answer := answers.slice(i * steers, (i + 1) * steers)
			var change := 0.0
			for k in steers:
				change += pow(clampf(answer[k], -1.0, 1.0) - s["last"][k], 2.0) + 0.5 * pow(maxf(0.0, absf(answer[k]) - 1.0), 2.0)
				s["last"][k] = clampf(answer[k], -1.0, 1.0)
			s["change"] = change
			_hold(i)
			MotorNet.pull(men[i], answer, s["pulls"], s["strength"] * s["effort"], s["limbs"])
			if dice.randf() < 0.012 * clampf(1.3 - help * 1.5, 0.05, 1.0) and men[i].at("head").origin.y > 1.1: # somebody bumps into him
				(men[i].body["chest"] as RigidBody3D).apply_central_impulse(Vector3(dice.randfn(), 0.0, dice.randfn()) * 14.0)
		await physics_frame
		for k in MotorNet.EVERY - 1:
			if Engine.get_physics_frames() % MotorNet.EVERY != 0:
				await physics_frame
		for i in many:
			var s := state[i]
			s["t"] += 1
			s["effort"] = minf(1.0, s["effort"] + 1.0 / 30.0 / Will.STIR)
			worth[i] = _worth(i)
			over[i] = 0.0
			told[i] = -1.0
			if s["t"] > LONG - 30:
				s["good"] += 1.0 / 30.0 if s["done"] else 0.0
			if dice.randf() < 0.002:
				been.append(_snap(i))
				if been.size() > 300:
					been.remove_at(dice.randi() % been.size())
			if s["turn"] > 0 and s["t"] >= s["turn"] and s["done"]: # the way up by his hands: front, hands and knees,
				s["goal"] = 1 # feet. He goes on from his front only once he is on it
				s["turn"] = -1
				s["rise"] = s["t"] + dice.randi_range(75, 110)
			if s["t"] == s["rise"]:
				s["goal"] = 0
				s["start"] = 3
			if s["rise"] < 0 and s["t"] == LONG / 2 and dice.randf() < 0.2:
				s["goal"] = _some_goal()
				s["start"] = 3
			if s["start"] == 0 and s["t"] < LONG and men[i].at("chest").origin.y < 0.5: # fell: a little more, then again
				s["down"] += 1
				if s["down"] > 12:
					s["t"] = LONG
			if s["t"] >= LONG:
				over[i] = 1.0
				if s["goal"] == 0 and s["start"] == 1:
					help = clampf(help * (0.99 if s["good"] > 0.6 else 1.006), 0.0, 0.8)
				if s["rise"] > 0:
					chain = lerpf(chain, 1.0 if s["goal"] == 0 and s["good"] > 0.6 else 0.0, 0.03)
					help = clampf(help * (0.995 if s["goal"] == 0 and s["good"] > 0.6 else 1.003), 0.0, 0.8)
				if s["goal"] == 0 and s["start"] != 0 and s["good"] > 0.6:
					hands = lerpf(hands, 1.0 if s["pushed"] >= 0.5 else 0.0, 0.03)
				if dice.randf() < 0.02:
					print("help %.3f, by his hands %.2f, whole way %.2f" % [help, hands, chain])
				if s["held"] <= 0.0 and s["start"] == 1:
					s["start"] = 4
				told[i] = float(s["goal"]) * 100.0 + float(s["start"]) * 10.0 + s["good"]
				_begin(i)
	quit()

func _some_goal() -> int:
	var d := dice.randf()
	return 0 if d < 0.62 else (1 if d < 0.84 else (2 if d < 0.92 else 3))

## Lets them all fall, limp or half limp, any way up, and remembers how they came to lie.
func _drop_them() -> void:
	for round in 6:
		for i in men.size():
			var turn := Basis.from_euler(Vector3(dice.randf_range(-PI, PI), dice.randf_range(-PI, PI), dice.randf_range(-PI, PI)))
			var pose := {}
			for name in PhysBody.PARTS:
				pose[name] = Transform3D(turn, turn * (PhysBody.rest_of(name) - PhysBody.NEUTRAL["root"]) + _place(i) + Vector3(0.0, 1.05, 0.0))
			men[i].take_over(pose, Vector3.ZERO)
			var pulls := PackedFloat32Array()
			var any := PackedFloat32Array()
			for k in MotorNet.STEERS.size():
				pulls.append(0.0)
				any.append(dice.randf_range(-0.7, 0.7))
			for k in 8:
				MotorNet.pull(men[i], any, pulls, 0.25, PackedFloat32Array([1.0, 1.0, 1.0, 1.0]))
		var until := Engine.get_physics_frames() + 260
		while Engine.get_physics_frames() < until:
			await physics_frame
		for i in men.size():
			lain.append(_snap(i))

func _place(i: int) -> Vector3:
	return Vector3((i % 5) * 6.0, 0.0, (i / 5) * 6.0)

func _snap(i: int) -> Array:
	var out: Array = []
	var from := men[i].at("hips").origin * Vector3(1, 0, 1)
	for name in PhysBody.PARTS:
		var part: RigidBody3D = men[i].body[name]
		out.append([Transform3D(part.global_basis.orthonormalized(), part.global_position - from), part.linear_velocity, part.angular_velocity])
	return out

func _begin(i: int) -> void:
	var s := state[i]
	var d := dice.randf()
	s["start"] = 0 if d < 0.25 else (1 if d < 0.80 or been.size() < 50 else 2)
	s["goal"] = _some_goal() if s["start"] != 0 else 0
	s["t"] = 0
	s["turn"] = -1
	s["rise"] = -1
	if s["start"] != 0 and dice.randf() < 0.75:
		s["goal"] = 2 if dice.randf() < 0.6 else 1
		s["turn"] = dice.randi_range(10, 60) if s["goal"] == 2 else -1
		s["rise"] = dice.randi_range(75, 110) if s["goal"] == 1 else 9999
	s["good"] = 0.0
	s["pushed"] = 0.0 if s["start"] == 1 else 0.6
	s["done"] = false
	s["down"] = 0
	s["held"] = 0.0 if dice.randf() < 0.12 or (s["goal"] > 1 and s["rise"] < 0) else help * (dice.randf_range(0.75, 1.0) if dice.randf() < 0.7 else dice.randf())
	s["change"] = 0.0
	var hard := clampf(1.3 - help * 1.5, 0.0, 1.0) # easy at first: strong, whole, and nobody bumps into him
	s["strength"] = dice.randf_range(lerpf(0.85, 0.5, hard), 1.0)
	s["effort"] = 0.0 if s["start"] == 1 and dice.randf() < 0.6 else 1.0 # he puts his strength in bit by bit
	var limbs := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
	if dice.randf() < 0.4 * hard:
		var bad := dice.randi() % 4
		limbs[bad] = dice.randf_range(0.2, 0.8) if bad < 2 else dice.randf_range(0.5, 0.9)
	s["limbs"] = limbs
	var pulls := PackedFloat32Array()
	pulls.resize(MotorNet.STEERS.size())
	s["pulls"] = pulls
	s["last"] = pulls.duplicate()
	var place := _place(i)
	var from: Array
	if s["start"] == 0:
		var turn := Basis.from_euler(Vector3(dice.randfn() * 0.06, 0.0, dice.randfn() * 0.06))
		for name in PhysBody.PARTS:
			from.append([Transform3D(turn, turn * PhysBody.rest_of(name) + Vector3(0.0, 0.03, 0.0)), Vector3(dice.randfn(), 0.0, dice.randfn()) * 0.1, Vector3.ZERO])
	else:
		from = lain[dice.randi() % lain.size()] if s["start"] == 1 else been[dice.randi() % been.size()]
	var pose := {}
	var k := 0
	for name in PhysBody.PARTS:
		pose[name] = (from[k][0] as Transform3D).translated(place)
		k += 1
	men[i].take_over(pose, Vector3.ZERO)
	k = 0
	for name in PhysBody.PARTS:
		(men[i].body[name] as RigidBody3D).linear_velocity = from[k][1]
		(men[i].body[name] as RigidBody3D).angular_velocity = from[k][2]
		k += 1

## How well he is doing at what he is after, and what it costs him. About 0 to 2 for each answer.
func _worth(i: int) -> float:
	var b := men[i]
	var s := state[i]
	var hips := b.at("hips")
	var head := b.point("head", MotorNet.POINTS[0][1]).y
	var chest_up := b.at("chest").basis.y.y
	var front := -hips.basis.z.y
	var middle := b.middle()
	var going := (b.body["hips"] as RigidBody3D).linear_velocity
	var out := 0.0
	var tidy := 0.0
	for k in MotorNet.STEERS.size():
		tidy += s["pulls"][k] * s["pulls"][k]
	tidy = exp(-tidy / 23.0 * 5.0)
	var still := exp(-going.length_squared() * 3.0)
	var feet := maxf(b.point("foot_l", MotorNet.POINTS[5][1]).y, b.point("foot_r", MotorNet.POINTS[6][1]).y)
	match int(s["goal"]):
		0:
			var high := clampf(head / 1.55, 0.0, 1.0)
			var hip := clampf(hips.origin.y / 1.0, 0.0, 1.0)
			var l := b.point("foot_l", MotorNet.POINTS[5][1])
			var r := b.point("foot_r", MotorNet.POINTS[6][1])
			var off := Vector2(middle.x - (l.x + r.x) * 0.5, middle.z - (l.z + r.z) * 0.5).length()
			var soles := clampf(b.at("foot_l").basis.y.y, 0.0, 1.0) * clampf(b.at("foot_r").basis.y.y, 0.0, 1.0)
			out = 0.3 * high + 0.3 * hip + 0.1 * maxf(0.0, chest_up) + 0.25 * exp(-off * off * 8.0) * hip * soles
			s["done"] = high > 0.9 and hip > 0.87
			if not s["done"] and hips.origin.y < 0.7: # he pushes himself up with his hands ...
				var share := b.on_hands()
				var lift := clampf((b.at("chest").origin.y - 0.15) / 0.4, 0.0, 1.0)
				out += 0.6 * minf(1.0, share / 0.3) * (0.3 + 0.7 * lift)
				s["pushed"] += 1.0 / 30.0 if share > 0.15 else 0.0
			if s["done"]:
				out += 0.8 * minf(1.0, s["pushed"] / 0.6) # ... and standing is worth more if that is how he came up
				out += 0.4 + 0.35 * tidy + 0.35 * still
				out -= 0.9 * clampf(Vector2(l.x - r.x, l.z - r.z).length() - 0.28, 0.0, 0.8) # feet under him, not planted wide
		1:
			var knees := maxf(b.point("shin_l", MotorNet.POINTS[3][1]).y, b.point("shin_r", MotorNet.POINTS[4][1]).y)
			var hands := maxf(b.point("farm_l", MotorNet.POINTS[1][1]).y, b.point("farm_r", MotorNet.POINTS[2][1]).y)
			var bears := b.on_hands()
			var level := exp(-pow((hips.origin.y - 0.50) * 5.0, 2.0))
			out = 0.4 * (0.5 - 0.5 * front) + 0.5 * level + 0.25 * level * exp(-maxf(0.0, knees - 0.1) * 6.0 - maxf(0.0, hands - 0.1) * 6.0) + 0.2 * exp(-pow((head - 0.65) * 4.0, 2.0))
			s["done"] = front < -0.7 and absf(hips.origin.y - 0.5) < 0.14 and knees < 0.2 and hands < 0.2 and bears > 0.12
			s["pushed"] += 1.0 / 30.0 if bears > 0.15 else 0.0
			var down := clampf(-front * 2.0, 0.0, 1.0) # face to the ground: each bit of the way counts
			out += 0.35 * down * clampf((b.at("chest").origin.y - 0.14) / 0.40, 0.0, 1.0) + 0.45 * down * clampf((hips.origin.y - 0.12) / 0.34, 0.0, 1.0)
			var tuck := 0.0 # knees drawn up under his hips
			for knee in [b.point("shin_l", MotorNet.POINTS[3][1]), b.point("shin_r", MotorNet.POINTS[4][1])]:
				tuck += 0.5 * clampf(1.0 - (Vector2(knee.x - hips.origin.x, knee.z - hips.origin.z).length() - 0.08) / 0.36, 0.0, 1.0)
			out += 0.3 * down * tuck
			out += 0.5 * level * minf(1.0, bears / 0.25) # on his hands, not sitting back on his heels
			if s["done"]:
				out += 0.3 + 0.3 * still
		_:
			var way := -front if s["goal"] == 2 else front
			out = 0.9 * (0.5 + 0.5 * way) + 0.2 * exp(-maxf(0.0, hips.origin.y - 0.14) * 6.0)
			s["done"] = way > 0.8 and hips.origin.y < 0.25
			if s["done"]:
				out += 0.3 + 0.3 * still + 0.3 * tidy
	if s["goal"] < 2 and hips.origin.y < 0.45 and front > -0.3: # (face down he may bend his knees)
		out -= 1.2 * clampf(feet - 0.3, 0.0, 0.5) # no throwing his legs up to swing himself over
	var fast := 0.0
	for name in MotorNet.BALLS:
		fast += b.spin_of(name).length_squared()
	for name in PhysBody.HINGES:
		fast += b.spin_of(name).length_squared()
	out -= minf(0.5, 0.003 * fast) + minf(0.4, 0.012 * float(s["change"]))
	for hand in ["farm_l", "farm_r"]: # no flinging an arm about for its weight
		out -= 0.06 * minf(6.0, maxf(0.0, (b.body[hand] as RigidBody3D).linear_velocity.length() - 2.0))
	out -= minf(1.0, 0.4 * maxf(0.0, going.length() - 0.9)) # nobody springs up off the ground
	for name in ["uarm_l", "uarm_r"]:
		out -= 1.5 * minf(0.5, b._ligament(name).length())
	return out if is_finite(out) else 0.0

func _hold(i: int) -> void:
	var chest: RigidBody3D = men[i].body["chest"]
	var high := 1.10 if state[i]["goal"] == 0 else (0.45 if state[i]["goal"] == 1 else 0.0)
	var need := clampf((high - chest.global_position.y) * 5.0, 0.0, 1.0)
	chest.constant_force = Vector3.UP * men[i].mass * 9.8 * float(state[i]["held"]) * need
