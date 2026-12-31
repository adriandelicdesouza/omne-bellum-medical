class_name PainMotion
extends RefCounted
## What a man lying wounded does with his own body, as joint angles. He goes through bouts of one
## behaviour after another, chosen by where he is hurt, with rests between that grow as he weakens. Every
## angle is pulled towards its target by a spring, so limbs start, overshoot and settle, and every angle is
## held inside what a joint can do. It decides nothing about his wounds: it is given what he feels.

enum { ROLL, PITCH, SPINE_F, SPINE_L, SPINE_T, NECK_F, NECK_L, NECK_T,
	L_FLEX, L_ABD, L_ROT, L_KNEE, L_POINT, R_FLEX, R_ABD, R_ROT, R_KNEE, R_POINT, COUNT }
const LEG: int = 5 ## From the left leg's angles to the right's.

## The range of each, in degrees. Hip, knee, spine and neck follow the adult ranges tabled at
## https://wikem.org/wiki/Range_of_motion_by_joint (from Luttgens & Hamilton 1997), with hip flexion taken
## to 120 as a bent knee allows. ROLL and PITCH turn the whole man. assumption: the rounding
const LOW: Array[float] = [-180, -10, -25, -25, -30, -65, -45, -75,
	-25, -20, -40, 0, -30, -25, -20, -40, 0, -30]
const HIGH: Array[float] = [180, 55, 50, 25, 30, 60, 45, 75,
	120, 40, 45, 145, 35, 120, 40, 45, 145, 35]
const ELBOW_MOST: float = 145.0
const SHOULDER_BACK: float = 50.0 ## How far behind the trunk an upper arm goes, degrees.
const SHOULDER_ACROSS: float = 45.0 ## And how far across the body.

## Where a hand wants to be: the body finds the place.
enum Hand { WOUND, BY_SIDE, CHEST, BELLY, HEAD, PLANT, DIG, REACH_UP, OTHER_ARM, PULL, CLAW }

var angle := PackedFloat32Array() ## Degrees, as shown now.
var speed := PackedFloat32Array()
var want := PackedFloat32Array()
var hands: Array[int] = [Hand.BY_SIDE, Hand.BY_SIDE]
var doing: String = "stunned"
var stiffness: float = 20.0
var effort: float = 0.0 ## 0 to 1, how hard he is working at it.
var tremor := PackedFloat32Array() ## Added to the angles when shown, degrees.
var breath_in: float = 0.0 ## 0 to 1.

var _rng := RandomNumberGenerator.new()
var _left: float = 1.0 ## Seconds left of this bout.
var _time: float = 0.0
var _breath_phase: float = 0.0
var _breath_rate: float = 1.0
var _spasm_in: float = 1.0
var _side: float = 1.0 ## Which side this bout favours, +1 his right.
var _last: String = ""

func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
	angle.resize(COUNT)
	speed.resize(COUNT)
	want.resize(COUNT)
	tremor.resize(COUNT)

## Takes up from how he lies.
func start(from: PackedFloat32Array) -> void:
	for i in range(COUNT):
		angle[i] = clampf(from[i], LOW[i], HIGH[i])
		want[i] = angle[i]
		speed[i] = 0.0

## A sudden jolt through him.
func jolt(how_much: float) -> void:
	for i in [SPINE_F, SPINE_T, NECK_F, NECK_T, L_KNEE, R_KNEE, L_FLEX, R_FLEX]:
		speed[i] += _rng.randf_range(-260.0, 260.0) * how_much
	_left = minf(_left, 0.4)

## `feel`: pain 0-1, strength 0-1, breaths a minute, air 0-1, zone ("leg", "arm", "torso", "head" or ""),
## side (+1 right, -1 left), awake, brain, dead.
func step(dt: float, feel: Dictionary) -> void:
	_time += dt
	_left -= dt
	var pain: float = feel["pain"]
	var strength: float = feel["strength"]
	if feel["dead"]:
		_become("limp", 30.0)
	elif feel["brain"]:
		_become("stiff", 30.0)
	elif not feel["awake"]:
		_become("limp", 30.0)
	elif _left <= 0.0 or doing in ["limp", "stiff"]:
		_choose(feel)
	effort = 0.0 if doing in ["limp", "stiff"] else clampf(pain * 1.4, 0.0, 1.0) * strength
	_pose(feel)
	# Breathing: uneven, caught short by pain
	var rate: float = maxf(5.0, feel["breaths"]) / 60.0
	_breath_phase += dt * rate * _breath_rate
	if _breath_phase >= 1.0:
		_breath_phase = fmod(_breath_phase, 1.0)
		_breath_rate = _rng.randf_range(0.75, 1.3) if pain < 0.3 else _rng.randf_range(0.45, 1.7)
	breath_in = 0.0 if feel["dead"] else pow(maxf(0.0, sin(_breath_phase * TAU)), 0.6)
	# Spasms: the worse the pain, the more often
	_spasm_in -= dt
	if _spasm_in <= 0.0:
		_spasm_in = _rng.randf_range(0.6, 3.5) / maxf(0.25, pain)
		if effort > 0.3 and doing != "rest":
			jolt(effort * 0.45)
			_left += 0.4
	# Springs: a little under critically damped, so a limb overshoots and comes back
	var k := stiffness
	var damp := 2.0 * sqrt(k) * (1.0 if doing in ["limp", "stiff"] else 0.62)
	var shake := (effort * 1.3 + (1.0 - strength) * 1.8) if not feel["dead"] and feel["awake"] else 0.0
	for i in range(COUNT):
		var gap := want[i] - angle[i]
		if i == ROLL:
			gap = wrapf(gap, -180.0, 180.0)
		speed[i] += (gap * k - speed[i] * damp) * dt
		speed[i] = clampf(speed[i], -420.0, 420.0)
		angle[i] += speed[i] * dt
		if i == ROLL:
			angle[i] = wrapf(angle[i], -180.0, 180.0)
		elif angle[i] < LOW[i] or angle[i] > HIGH[i]: # the joint stops it
			angle[i] = clampf(angle[i], LOW[i], HIGH[i])
			speed[i] = 0.0
		tremor[i] = 0.0 if i in [ROLL, PITCH] else (sin(_time * 47.0 + i * 1.7) + sin(_time * 29.0 + i * 4.1)) * 0.5 * shake

## The angle shown: with the tremble, still inside the joint's range.
func shown(i: int) -> float:
	return angle[i] if i == ROLL else clampf(angle[i] + tremor[i], LOW[i], HIGH[i])

func _become(what: String, seconds: float) -> void:
	if doing != what:
		doing = what
		_left = seconds

func _choose(feel: Dictionary) -> void:
	var pain: float = feel["pain"]
	var strength: float = feel["strength"]
	var pick: Dictionary
	match String(feel["zone"]):
		"leg": pick = {"hug_leg": 4.0, "prop": 2.0, "arch": 2.0, "rock": 2.0, "reach": 1.0, "drag": 1.0, "curl": 1.0}
		"arm": pick = {"cradle": 5.0, "rock": 2.0, "curl": 2.0, "reach": 0.6, "prop": 1.0, "arch": 1.0}
		"head": pick = {"hold_head": 5.0, "curl": 2.0, "rock": 1.0, "arch": 1.0}
		_: pick = {"curl": 4.0, "arch": 2.5, "rock": 1.5, "prop": 1.5, "reach": 1.5, "drag": 0.7}
	pick.erase(_last) # never the same twice running
	# Rests between bouts: longer the weaker he is, and most of the time once morphine has him
	var resting := doing != "rest" and doing != "stunned" and (_rng.randf() < 0.25 + (1.0 - strength) * 0.6 or pain < 0.25)
	if resting or strength < 0.2:
		doing = "rest"
		_left = _rng.randf_range(1.2, 2.5) + (1.0 - strength) * 3.0 + maxf(0.0, 0.3 - pain) * 10.0
		stiffness = 14.0 + 20.0 * strength
		return
	var total := 0.0
	for w in pick.values():
		total += w
	var at := _rng.randf() * total
	for k in pick:
		at -= pick[k]
		if at <= 0.0:
			doing = k
			break
	_last = doing
	_left = _rng.randf_range(2.2, 5.5) * lerpf(1.3, 1.0, strength)
	stiffness = lerpf(14.0, 75.0, strength * clampf(pain + 0.2, 0.0, 1.0)) * _rng.randf_range(0.7, 1.25)
	var hurt_side: float = feel["side"]
	_side = hurt_side if _rng.randf() < 0.8 else -hurt_side

func _leg(side: float, flex: float, abd: float, knee: float, rot: float = 0.0, point: float = 10.0) -> void:
	var at := 0 if side < 0.0 else LEG
	want[L_FLEX + at] = flex
	want[L_ABD + at] = abd
	want[L_ROT + at] = rot
	want[L_KNEE + at] = knee
	want[L_POINT + at] = point

func _trunk(roll: float, pitch: float, spine: float, lean: float, twist: float, nod: float, turn: float) -> void:
	var w := [roll, pitch, spine, lean, twist, nod, 0.0, turn]
	for i in range(w.size()):
		want[i] = w[i]

func _both(a: int, b: int) -> void:
	hands[0] = a
	hands[1] = b

## Hand `near` is the one on side `s`, `far` the other.
func _by_side(s: float, near: int, far: int) -> void:
	hands[1 if s > 0.0 else 0] = near
	hands[0 if s > 0.0 else 1] = far

## The targets of this moment. A positive roll lays him on his left side.
func _pose(feel: Dictionary) -> void:
	var t := _time
	var e := effort
	var s := _side
	var hurt: float = feel["side"]
	var wave := sin(t * 2.3) * 0.6 + sin(t * 3.7 + 1.3) * 0.4 # never quite repeats
	var slow := sin(t * 1.1 + 0.8)
	var push := maxf(0.0, sin(t * 2.9))
	var push_other := maxf(0.0, sin(t * 2.2 + 2.0))
	var gasp := breath_in
	match doing:
		"stunned":
			_trunk(want[ROLL], 0.0, 8.0, 0.0, 0.0, 5.0, 0.0)
			_leg(-1.0, 18.0, 8.0, 30.0)
			_leg(1.0, 30.0, 10.0, 55.0)
			_both(Hand.WOUND, Hand.WOUND)
		"curl": # on his side, folded round the wound
			_trunk(hurt * 78.0 + wave * 14.0 * e, 8.0 + 6.0 * slow, 40.0 + 10.0 * push * e - 8.0 * gasp, 0.0, wave * 12.0 * e, 32.0 + 15.0 * slow, hurt * 10.0)
			_leg(-1.0, 85.0 + 20.0 * push * e, 2.0, 112.0 + 20.0 * wave * e)
			_leg(1.0, 62.0 + 25.0 * push_other * e, 4.0, 88.0 + 25.0 * slow * e)
			_both(Hand.WOUND, Hand.WOUND)
		"arch": # on his back, spine bowed, heels shoving at the ground
			_trunk(wave * 16.0 * e, 0.0, -20.0 * e - 5.0 * gasp, wave * 14.0 * e, slow * 18.0 * e, -55.0 * e, wave * 55.0 * e)
			_leg(-1.0, 25.0 + 40.0 * push * e, 12.0 + 8.0 * wave, 35.0 + 75.0 * push * e, 15.0, 25.0 * push)
			_leg(1.0, 25.0 + 40.0 * push_other * e, 12.0 - 8.0 * slow, 35.0 + 75.0 * push_other * e, 15.0, 25.0 * push_other)
			_by_side(s, Hand.WOUND, Hand.DIG)
		"hug_leg": # knee up to the chest and held there
			_trunk(hurt * 20.0 + wave * 22.0 * e, 22.0 + 16.0 * e * push, 36.0, hurt * 8.0, -hurt * 10.0, 30.0 - 60.0 * push_other * e, wave * 30.0 * e)
			_leg(hurt, 100.0 + 12.0 * wave * e, 6.0, 108.0 + 14.0 * slow * e, 10.0, 25.0)
			_leg(-hurt, 30.0 + 35.0 * push * e, 8.0, 45.0 + 70.0 * push * e)
			_both(Hand.WOUND, Hand.WOUND)
		"cradle": # the hurt arm held to the chest, rocking
			_trunk(hurt * 30.0 + sin(t * 2.6) * 30.0 * e, 10.0, 25.0 + 10.0 * slow, 0.0, wave * 10.0, 25.0, hurt * 30.0 + 10.0 * wave)
			_leg(-1.0, 45.0 + 20.0 * push * e, 8.0, 80.0 + 20.0 * wave * e)
			_leg(1.0, 60.0 + 20.0 * push_other * e, 8.0, 100.0 + 20.0 * slow * e)
			_by_side(hurt, Hand.CHEST, Hand.OTHER_ARM)
		"hold_head":
			_trunk(s * 60.0 + wave * 20.0 * e, 6.0, 30.0, 0.0, wave * 10.0, 30.0, wave * 35.0 * e)
			_leg(-1.0, 60.0 + 25.0 * push * e, 5.0, 90.0 + 25.0 * wave * e)
			_leg(1.0, 45.0 + 25.0 * push_other * e, 5.0, 70.0 + 25.0 * slow * e)
			_both(Hand.HEAD, Hand.HEAD)
		"rock": # on his back, knees up, rolling to and fro
			var sway := sin(t * 2.4) * 45.0 * e + wave * 10.0
			_trunk(sway, 6.0 + 8.0 * push * e, 25.0 + 12.0 * push, -sway * 0.2, -sway * 0.3, -15.0 * e + 20.0 * slow, -sway)
			_leg(-1.0, 75.0 + 15.0 * slow, 6.0, 115.0 + 15.0 * wave * e)
			_leg(1.0, 85.0 - 15.0 * slow, 6.0, 120.0 - 15.0 * wave * e)
			_both(Hand.WOUND, Hand.BELLY if feel["zone"] != "leg" else Hand.WOUND)
		"prop": # up on one hand to see what has happened to him
			var up := clampf(sin(minf(_left, 2.6) / 2.6 * PI) * 1.4, 0.0, 1.0) # and falls back
			_trunk(-s * 28.0, 52.0 * up, 30.0 * up, -s * 10.0, -s * 22.0, 42.0, s * 15.0 + 12.0 * slow)
			_leg(-1.0, 20.0 + 45.0 * float(s < 0.0), 10.0, 25.0 + 70.0 * float(s < 0.0))
			_leg(1.0, 20.0 + 45.0 * float(s > 0.0), 10.0, 25.0 + 70.0 * float(s > 0.0))
			_by_side(s, Hand.PLANT, Hand.WOUND)
		"reach": # calling for help
			_trunk(s * -22.0, 14.0 + 10.0 * slow, -8.0, s * 8.0, s * -24.0, 10.0, s * 45.0 + 8.0 * wave)
			_leg(-1.0, 40.0 + 15.0 * wave * e, 10.0, 70.0 + 25.0 * slow * e)
			_leg(1.0, 15.0 + 10.0 * slow, 8.0, 20.0 + 20.0 * push * e)
			_by_side(s, Hand.REACH_UP, Hand.WOUND)
		"drag": # over onto his front, clawing along
			_trunk(180.0 - s * 22.0 + wave * 10.0, 14.0 + 8.0 * push, -15.0, wave * 14.0, wave * 16.0, -40.0 + 25.0 * slow, wave * 30.0)
			_leg(-1.0, 8.0 + 30.0 * push, 8.0 + 25.0 * push, 15.0 + 80.0 * push, 30.0)
			_leg(1.0, 8.0 + 30.0 * push_other, 8.0 + 25.0 * push_other, 15.0 + 80.0 * push_other, 30.0)
			_both(Hand.PULL if push > 0.3 else Hand.CLAW, Hand.PULL if push_other > 0.3 else Hand.CLAW)
		"rest": # spent: breathing hard, still holding it
			_trunk(want[ROLL] if absf(want[ROLL]) < 100.0 else hurt * 70.0, 0.0, 10.0 - 7.0 * gasp, 0.0, 0.0, 8.0 - 12.0 * gasp, want[NECK_T] * 0.99)
			_leg(-1.0, 22.0 if hurt < 0.0 else 45.0, 8.0, 35.0 if hurt < 0.0 else 82.0, 15.0)
			_leg(1.0, 22.0 if hurt > 0.0 else 45.0, 8.0, 35.0 if hurt > 0.0 else 82.0, 15.0)
			_by_side(hurt, Hand.BY_SIDE if feel["zone"] == "arm" else Hand.WOUND, Hand.WOUND)
		"stiff": # a hurt brain: arms bent hard to the chest, legs straight, toes down
			_trunk(want[ROLL], 0.0, -12.0, 0.0, 0.0, -30.0, 0.0)
			_leg(-1.0, 0.0, -6.0, 0.0, -20.0, 35.0)
			_leg(1.0, 0.0, -6.0, 0.0, -20.0, 35.0)
			_both(Hand.CHEST, Hand.CHEST)
		"limp":
			var flat := 0.0 if absf(want[ROLL]) < 45.0 else (180.0 if absf(want[ROLL]) > 135.0 else signf(want[ROLL]) * 80.0)
			_trunk(flat, 0.0, 2.0 - 4.0 * gasp, 0.0, 0.0, -8.0, 40.0)
			_leg(-1.0, 4.0, 12.0, 8.0, 30.0)
			_leg(1.0, 14.0, 14.0, 24.0, 35.0)
			_both(Hand.BY_SIDE, Hand.BY_SIDE)
