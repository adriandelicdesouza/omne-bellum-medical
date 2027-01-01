extends SceneTree
## A practice ground: a crowd of bodies that try, over and over, to do what they are told, for the trainer
## (main.rs) to learn from. One of several processes; each talks to the trainer over a local socket.
##   godot --headless --fixed-fps 30 --path . -s tools/train/practice.gd -- <port> <bodies> <seed>
## Nothing here shows him how: he starts lying as he happened to fall, or standing, or somewhere he got to
## before, and is only told how well he is doing (_worth).

const LONG: int = 420 ## Answers in one try: fourteen seconds.
## Ways up that people use, as goals of MotorNet, and how often each is practised. The ways are those told of in
## studies of adults rising from the floor (docs/getting_up.md); how to do each is left to him.
## 4 stands for either knee: s["lead"] says which.
const PATHS: Array = [["roll, kneel", [2, 1, 4, 0], 0.28], ["fours, kneel", [1, 4, 0], 0.22], ["press up", [2, 1, 0], 0.04],
	["sit, fours, kneel", [6, 1, 4, 0], 0.26], ["sit, kneel", [6, 4, 0], 0.10], ["sit, squat", [6, 0], 0.10]]

var men: Array[PhysBody] = []
var state: Array[Dictionary] = []
var lain: Array = [] ## Ways of lying: [[transform, velocity, spin] for each part]
var been: Array = [] ## Places he got to in earlier tries.
## Only here, never in the game: while he learns he is pulled up by the chest, as a learner is held, with up to
## this share of his weight. It fades as he manages, and a quarter of the tries have none.
var help: float = 0.8
## The strength the weak ones are tried at. It goes down only as they manage and up again when they do not (Tao et
## al. 2022, docs/research/getting_up.md): men made weak at random mostly learned to stay on their knees.
var weak: float = 0.72
const WEAKEST: float = 0.45
var hands: float = 0.0 ## Of those who got up lately, how many leaned on their hands.
var ways: Dictionary = {} ## The same for each of PATHS.
var drilled: Dictionary = {"kneel": 0.0, "lunge": 0.0, "fours": 0.0} ## And of the drills on one knee, by where they start.
var reach: float = 0.9 ## How far back toward hands and knees the lunges of the drill may start. It grows as he manages.
const DRILL: float = 0.12 ## The share of tries that are such drills. They end soon after he loses the place: in whole
## tries he was thrown out of a kneel in half a second and lay about for the rest, and learned nothing of it.
var moves: Dictionary = {} ## And for each part of them.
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
	if args.size() > 4:
		weak = float(args[4])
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
		state[i]["weak"] = false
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
			if s["way"] >= 0 and s["goal"] != 0: # on to the next part of his way once he is there, and not before
				s["there"] = s["there"] + 1 if s["done"] else 0
				if s["there"] >= s["breath"]:
					s["step"] += 1
					_count_move(s, 1.0)
					s["goal"] = _goal_of(s)
					s["there"] = 0
					s["breath"] = dice.randi_range(6, 24)
					s["start"] = 3
			if s["drill"] != "" and s["goal"] in [4, 5]:
				var tall: float = men[i].at("hips").origin.y
				s["lost"] = s["lost"] + 1 if tall < 0.30 or tall > 0.80 or men[i].at("chest").basis.y.y < -0.2 else 0
				if s["lost"] > 6 or s["t"] > 120:
					s["t"] = LONG
			if s["way"] < 0 and s["t"] == LONG / 2 and dice.randf() < 0.2:
				s["goal"] = _some_goal()
				s["start"] = 3
			if s["start"] == 0 and s["t"] < LONG and men[i].at("chest").origin.y < 0.5: # fell: a little more, then again
				s["down"] += 1
				if s["down"] > 12:
					s["t"] = LONG
			if s["drill"] != "" and (s["t"] >= LONG or not s["goal"] in [4, 5]):
				drilled[s["drill"]] = lerpf(drilled[s["drill"]], 0.0 if s["goal"] in [4, 5] else 1.0, 0.04)
				if s["drill"] == "lunge":
					reach = clampf(reach + (0.004 if not s["goal"] in [4, 5] else -0.004), 0.0, 1.0)
				s["drill"] = ""
				s["way"] = -1 if s["t"] >= LONG else s["way"]
			if s["t"] >= LONG:
				over[i] = 1.0
				if s["goal"] == 0 and s["start"] == 1:
					help = clampf(help * (0.99 if s["good"] > 0.6 else 1.006), 0.0, 0.8)
				if s["way"] >= 0:
					_count_move(s, 1.0 if s["goal"] == 0 and s["good"] > 0.6 else 0.0)
				if s["weak"] and s["lay"] and s["way"] >= 0 and s["held"] <= 0.0:
					weak = clampf(weak + (-0.004 if s["goal"] == 0 and s["good"] > 0.6 else 0.005), WEAKEST, 0.85)
				if s["way"] >= 0 and s["lay"]:
					var name: String = PATHS[s["way"]][0]
					ways[name] = lerpf(ways.get(name, 0.0), 1.0 if s["goal"] == 0 and s["good"] > 0.6 else 0.0, 0.05)
					chain = lerpf(chain, 1.0 if s["goal"] == 0 and s["good"] > 0.6 else 0.0, 0.03)
					help = clampf(help * (0.995 if s["goal"] == 0 and s["good"] > 0.6 else 1.003), 0.0, 0.8)
				if s["goal"] == 0 and s["start"] != 0 and s["good"] > 0.6:
					hands = lerpf(hands, 1.0 if s["pushed"] >= 0.5 else 0.0, 0.03)
				if dice.randf() < 0.02:
					print("weak %.3f, help %.3f, by his hands %.2f, whole way %.2f: %s | %s" % [weak, help, hands, chain, "drill %s reach %.2f, " % [str(drilled), reach] + ", ".join(moves.keys().map(func(k: String) -> String: return "%s %.2f" % [k, moves[k]])), ", ".join(ways.keys().map(func(k: String) -> String: return "%s %.2f" % [k, ways[k]]))])
				if s["held"] <= 0.0 and s["start"] == 1:
					s["start"] = 4
				told[i] = float(s["goal"]) * 100.0 + float(s["start"]) * 10.0 + s["good"]
				_begin(i)
	quit()

func _goal_of(s: Dictionary) -> int:
	var g: int = PATHS[s["way"]][1][s["step"]]
	return 4 + int(s["lead"]) if g == 4 else g

## Keeps count of how often each part of a way is managed, by what came before it.
func _count_move(s: Dictionary, done: float) -> void:
	var before: int = s["step"] - 1 if done > 0.0 and s["goal"] != 0 else s["step"]
	var path: Array = PATHS[s["way"]][1]
	var name := "%s>%s" % ["lying" if before == 0 else MotorNet.GOALS[path[before - 1]].left(5), MotorNet.GOALS[path[before]].left(5)]
	moves[name] = lerpf(moves.get(name, 0.0), done, 0.04)

func _some_goal() -> int:
	var d := dice.randf()
	return 0 if d < 0.40 else (1 if d < 0.55 else (2 if d < 0.65 else (3 if d < 0.72 else (4 + dice.randi() % 2 if d < 0.88 else 6))))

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

## Somewhere on the way that he might get to, to practise from: a place to start, never one he is shown or has to
## match. kind: "kneel", "sit", "squat" or "fours"; a bit different every time, and either way round.
func _somewhere(kind: String, lead: String = "", short: float = 0.0) -> Array: # short: of the lunge, 1 is still on hands and knees
	if lead == "":
		lead = "l" if dice.randf() < 0.5 else "r"
	var near := func(deg: float, by: float) -> float: return deg + dice.randfn() * by
	var a := {"l": {}, "r": {}} # thigh, shin, foot, arm, elbow: degrees of bend
	var lean := 0.0 # his hips, forward
	var back := 0.0 # his trunk on them
	match kind:
		"kneel":
			for side in ["l", "r"]:
				a[side] = {"thigh": near.call(88.0, 6.0), "shin": near.call(-88.0, 6.0), "foot": 0.0, "arm": near.call(25.0, 15.0), "elbow": 30.0} if side == lead else \
					{"thigh": near.call(2.0, 4.0), "shin": near.call(-92.0, 4.0), "foot": -25.0, "arm": near.call(10.0, 15.0), "elbow": 20.0}
			back = near.call(-5.0, 5.0)
		"lunge": # a foot between his hands, the other knee down
			for side in ["l", "r"]:
				a[side] = {"thigh": near.call(112.0, 5.0), "shin": near.call(-95.0, 8.0), "foot": near.call(18.0, 5.0), "arm": near.call(80.0, 8.0), "elbow": near.call(10.0, 5.0)} if side == lead else \
					{"thigh": near.call(25.0, 6.0), "shin": near.call(-75.0, 8.0), "foot": -20.0, "arm": near.call(80.0, 8.0), "elbow": near.call(10.0, 5.0)}
			lean = near.call(38.0, 6.0)
			back = near.call(-25.0, 6.0)
			var all_fours := {"thigh": 90.0, "shin": -90.0, "foot": -25.0, "arm": 85.0, "elbow": 8.0}
			for side in ["l", "r"]:
				for joint in all_fours:
					a[side][joint] = lerpf(a[side][joint], all_fours[joint], short)
			lean = lerpf(lean, 85.0, short)
			back = lerpf(back, 0.0, short)
		"sit":
			for side in ["l", "r"]:
				a[side] = {"thigh": near.call(95.0, 8.0), "shin": near.call(-60.0, 15.0), "foot": -5.0, "arm": near.call(-25.0, 10.0), "elbow": 10.0}
			lean = near.call(-15.0, 5.0)
			back = near.call(-10.0, 5.0)
		"squat":
			for side in ["l", "r"]:
				a[side] = {"thigh": near.call(112.0, 4.0), "shin": near.call(-118.0, 5.0), "foot": 28.0, "arm": near.call(70.0, 10.0), "elbow": 15.0}
			lean = near.call(34.0, 3.0)
			back = near.call(-15.0, 5.0)
		_:
			for side in ["l", "r"]:
				a[side] = {"thigh": near.call(90.0, 6.0), "shin": near.call(-90.0, 6.0), "foot": -25.0, "arm": near.call(85.0, 6.0), "elbow": near.call(8.0, 4.0)}
			lean = near.call(85.0, 4.0)
	var at := {"hips": Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(lean)), Vector3.ZERO)}
	for name in PhysBody.PARTS:
		var from: String = PhysBody.PARTS[name][0]
		if from == "":
			continue
		var bend := 0.0
		if name == "chest":
			bend = back
		elif name != "head":
			bend = a[name.right(1)][{"thigh": "thigh", "shin": "shin", "foot": "foot", "uarm": "arm", "farm": "elbow"}[name.get_slice("_", 0)]]
		at[name] = (at[from] as Transform3D) * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(bend)), PhysBody.rest_of(name) - PhysBody.rest_of(from))
	var low := INF
	for name in PhysBody.SOLID:
		for c in PhysBody.SOLID[name]:
			for end in 2:
				low = minf(low, ((at[name] as Transform3D) * ((c[end] as Vector3) - PhysBody.rest_of(name))).y - float(c[2]))
	var out: Array = []
	var turn := Basis(Vector3.UP, dice.randf_range(-PI, PI))
	for name in PhysBody.PARTS:
		var t: Transform3D = at[name]
		out.append([Transform3D(turn * t.basis, turn * (t.origin + Vector3.UP * (0.004 - low))), Vector3.ZERO, Vector3.ZERO])
	return out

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
	s["start"] = 0 if d < 0.12 else (1 if d < 0.70 else 2)
	s["goal"] = _some_goal() if s["start"] != 0 else 0
	s["t"] = 0
	s["way"] = -1
	s["step"] = 0
	s["lead"] = dice.randi() % 2
	s["there"] = 0
	s["breath"] = dice.randi_range(6, 24)
	if s["start"] != 0 and dice.randf() < 0.8:
		var pick := dice.randf()
		for k in PATHS.size():
			pick -= PATHS[k][2]
			if pick <= 0.0 or k == PATHS.size() - 1:
				s["way"] = k
				break
		if s["start"] == 2: # from somewhere on the way
			s["step"] = dice.randi_range(1, PATHS[s["way"]][1].size() - 1)
		s["goal"] = _goal_of(s)
	s["drill"] = ""
	s["lost"] = 0
	if dice.randf() < DRILL:
		s["start"] = 2
		s["way"] = 1
		s["step"] = 1
		s["goal"] = _goal_of(s)
		# mostly where he has something left to learn and the place after it is already known
		var near := dice.randf()
		var first: float = lerpf(0.75, 0.2, clampf(drilled["kneel"] * 1.4, 0.0, 1.0))
		var second: float = (1.0 - first) * lerpf(0.8, 0.35, clampf(drilled["lunge"] * 1.4, 0.0, 1.0))
		s["drill"] = "kneel" if near < first else ("lunge" if near < first + second else "fours")
	s["good"] = 0.0
	s["pushed"] = 0.0 if s["start"] == 1 else 0.6
	s["done"] = false
	s["down"] = 0
	s["lay"] = s["start"] == 1
	s["held"] = 0.0 if dice.randf() < 0.6 or (s["goal"] in [2, 3] and s["way"] < 0) else help * (dice.randf_range(0.75, 1.0) if dice.randf() < 0.7 else dice.randf())
	s["change"] = 0.0
	var hard := clampf(1.3 - help * 1.5, 0.0, 1.0) # easy at first: strong, whole, and nobody bumps into him
	s["strength"] = dice.randf_range(lerpf(0.85, weak, hard), 1.0)
	s["weak"] = dice.randf() < 0.5 * hard # the weak have the most to learn
	if s["weak"]:
		s["strength"] = clampf(weak + dice.randfn() * 0.04, WEAKEST - 0.05, 1.0)
	s["effort"] = 0.0 if s["start"] == 1 and dice.randf() < 0.6 else 1.0 # he puts his strength in bit by bit
	var limbs := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
	if not s["weak"] and dice.randf() < 0.4 * hard:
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
		from = lain[dice.randi() % lain.size()]
		if s["drill"] != "":
			from = _somewhere(s["drill"], "r" if s["goal"] == 5 else "l", dice.randf() * reach if s["drill"] == "lunge" else 0.0)
		elif s["start"] == 2 and s["step"] > 0 and dice.randf() < 0.7:
			match int(PATHS[s["way"]][1][s["step"] - 1]):
				1: from = _somewhere("fours" if not s["goal"] in [4, 5] or dice.randf() < 0.35 else ("lunge" if dice.randf() < 0.5 else "kneel"), "r" if s["goal"] == 5 else "l")
				4: from = _somewhere("kneel")
				6: from = _somewhere("lunge" if s["goal"] in [4, 5] and dice.randf() < 0.4 else "squat" if s["goal"] == 0 and dice.randf() < 0.5 else "sit", "r" if s["goal"] == 5 else "l")
		elif s["start"] == 2 and been.size() > 50:
			from = been[dice.randi() % been.size()]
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
	if s["start"] == 2 and s["step"] > 0: # his muscles are holding him as he is, not pulling him straight
		for n in MotorNet.STEERS.size():
			var part: String = MotorNet.STEERS[n][0]
			var axis: int = MotorNet.STEERS[n][1]
			var ease: float = MotorNet.EASE.get(part, 0.0) if axis == 0 else 0.0
			var off := rad_to_deg(Basis(men[i].turn_of(part)).get_euler(EULER_ORDER_XYZ)[axis]) - ease
			var room: Array = PhysBody.RANGE[part]
			pulls[n] = clampf(off / maxf(1.0, float(room[axis * 2 + 1]) - ease if off >= 0.0 else ease - float(room[axis * 2])), -1.0, 1.0)
		s["pulls"] = pulls
		s["last"] = pulls.duplicate()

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
				out += 0.3 * minf(1.0, s["pushed"] / 0.6) # ... and standing is worth more if that is how he came up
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
		4, 5: # on one knee, trunk up, the other foot flat in front of him
			var level := exp(-pow((hips.origin.y - 0.50) * 4.0, 2.0))
			var best := 0.0
			var full := 0.0
			var ahead := Vector3(hips.basis.y.x - hips.basis.z.x, 0.0, hips.basis.y.z - hips.basis.z.z).normalized()
			for lead in ["l" if s["goal"] == 4 else "r"]:
				var other := "r" if lead == "l" else "l"
				var fore := b.point("shin_" + lead, MotorNet.POINTS[3 if lead == "l" else 4][1])
				var rest := b.point("shin_" + other, MotorNet.POINTS[4 if lead == "l" else 3][1])
				var sole := b.at("foot_" + lead)
				var flat := clampf(sole.basis.y.y, 0.0, 1.0) * exp(-maxf(0.0, sole.origin.y - 0.10) * 8.0)
				var is_up := clampf(fore.y / 0.42, 0.0, 1.0)
				var is_down := exp(-maxf(0.0, rest.y - 0.09) * 8.0)
				var stepped := clampf(((sole.origin - rest).dot(ahead) + 0.35) / 0.75, 0.0, 1.0) # his foot brought forward
				full = maxf(full, is_down * is_up * flat)
				best = maxf(best, 0.05 * is_down + 0.45 * is_down * stepped + 0.15 * is_up * flat + 0.35 * is_down * is_up * flat)
			# Resting anywhere else is worth little: when sitting came to nearly as much, he sat.
			out = 0.15 * maxf(0.0, chest_up) + 0.15 * level + 0.5 * best * (0.5 + 0.5 * maxf(0.0, chest_up)) + 0.7 * full * maxf(0.0, chest_up) * level
			s["done"] = full > 0.5 and chest_up > 0.7 and hips.origin.y > 0.33
			if s["done"]:
				out += 0.45 + 0.25 * still
		6: # sitting up
			out = 0.9 * maxf(0.0, chest_up) + 0.3 * exp(-maxf(0.0, hips.origin.y - 0.16) * 6.0)
			s["done"] = chest_up > 0.65 and hips.origin.y < 0.3
			if s["done"]:
				out += 0.3 + 0.2 * still
		_:
			var way := -front if s["goal"] == 2 else front
			out = 0.9 * (0.5 + 0.5 * way) + 0.2 * exp(-maxf(0.0, hips.origin.y - 0.14) * 6.0)
			s["done"] = way > 0.8 and hips.origin.y < 0.25
			if s["done"]:
				out += 0.3 + 0.3 * still + 0.3 * tidy
	if s["goal"] < 2 and hips.origin.y < 0.45 and front > -0.3: # (face down he may bend his knees)
		out -= 1.2 * clampf(feet - 0.3, 0.0, 0.5) # no throwing his legs up to swing himself over
	# Each place is worth about 1 at its best, and the next one on the way more than any before it. (When resting on
	# hands and knees was worth more than standing, he learned to stay there.)
	out = out / float([1.8, 3.3, 1.8, 1.8, 2.2, 2.2, 1.7][s["goal"]]) + float([3.0, 1.0, 0.0, 0.0, 2.0, 2.0, 0.0][s["goal"]])
	if s["goal"] in [4, 5] or (s["goal"] != 3 and hips.origin.y > 0.16): # his legs stay under him: people do not rise through the splits
		var right := Vector3(hips.basis.x.x, 0.0, hips.basis.x.z).normalized()
		var apart := absf((b.at("foot_l").origin - b.at("foot_r").origin).dot(right))
		out -= 5.0 * clampf(apart - 0.28, 0.0, 0.5) * clampf((hips.origin.y - 0.14) / 0.10, 0.3, 1.0)
		out -= 0.8 * clampf((rad_to_deg(b.at("thigh_l").basis.y.angle_to(b.at("thigh_r").basis.y)) - 100.0) / 30.0, 0.0, 1.0)
		for leg in ["thigh_l", "thigh_r"]:
			var along := Basis(b.turn_of(leg)) * Vector3.DOWN
			out -= 0.8 * clampf((rad_to_deg(asin(clampf(absf(along.x), 0.0, 1.0))) - 18.0) / 20.0, 0.0, 1.0)
	if s["goal"] != 3 and front < -0.3 and hips.origin.y < 0.75: # face down, his feet rest on the ground
		for foot in ["foot_l", "foot_r"]:
			out -= 0.5 * clampf((b.at(foot).origin.y - 0.17) / 0.25, 0.0, 1.0)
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
	var high: float = [1.10, 0.45, 0.0, 0.0, 0.85, 0.85, 0.55][state[i]["goal"]]
	var need := clampf((high - chest.global_position.y) * 5.0, 0.0, 1.0)
	chest.constant_force = Vector3.UP * men[i].mass * 9.8 * float(state[i]["held"]) * need
