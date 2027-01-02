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
## The shoulder, after the AAOS figures as Physiopedia gives them: flexion 180, extension 40 to 60,
## abduction 160 to 180, adduction 30, internal rotation 70, external rotation 90.
## [which way the arm is raised (0 forward, 90 out to its side, 180 back, -90 across), how far from hanging]
const SHOULDER_REACH: Array = [[-180.0, 50.0], [-135.0, 12.0], [-90.0, 30.0], [0.0, 180.0], [90.0, 170.0], [135.0, 90.0], [180.0, 50.0]]
const TURN_IN: float = 70.0
const TURN_OUT: float = 90.0

## The furthest an upper arm goes from hanging when raised that way.
static func shoulder_most(azimuth: float) -> float:
	for i in range(1, SHOULDER_REACH.size()):
		if azimuth <= SHOULDER_REACH[i][0]:
			return lerpf(SHOULDER_REACH[i - 1][1], SHOULDER_REACH[i][1], inverse_lerp(SHOULDER_REACH[i - 1][0], SHOULDER_REACH[i][0], azimuth))
	return SHOULDER_REACH[-1][1]

## [raised from hanging, which way, turned outward] of an arm, in degrees. `upper` and `fore` are the
## directions of its two bones in the chest's space (x his right, y up, z back), `side` +1 for his right.
## The turn is NAN while the arm is too straight, or too near straight up, to tell it.
static func shoulder_angles(upper: Vector3, fore: Vector3, side: float) -> Array:
	var u := upper.normalized()
	var raised := rad_to_deg(u.angle_to(Vector3.DOWN))
	var way := rad_to_deg(atan2(u.x * side, -u.z)) if raised > 1.0 and raised < 179.0 else 0.0
	var turn := NAN
	var bend := fore - u * fore.dot(u)
	if bend.length() > 0.25 and raised < 155.0:
		# where the elbow would bend if the arm had only been raised: ahead, carried along with it
		var ahead := Vector3.FORWARD if raised < 0.5 else Quaternion(Vector3.DOWN, u) * Vector3.FORWARD
		turn = rad_to_deg(ahead.signed_angle_to(bend.normalized(), u)) * -side
	return [raised, way, turn]

## How a man lies, as the roll that goes with it. He stays as he fell unless he has a reason to turn.
const LIE_ROLL: Dictionary = {"back": 0.0, "front": 180.0, "left": 80.0, "right": -80.0}
const TURN_SEC: float = 3.2
const TURN_AFTER: float = 3.0 ## assumption: nobody turns himself the moment he lands.
const TURN_STRENGTH: float = 0.45 ## assumption: a weaker man stays where he is.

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
var lie: String = "back" ## back, front, left (on his left side) or right.
var turning_to: String = ""
var turned_for: Dictionary = {} ## Reasons he has already turned for.
var _down_for: float = 0.0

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
	var roll := angle[ROLL]
	lie = "back" if absf(roll) < 45.0 else ("front" if absf(roll) > 135.0 else ("left" if roll > 0.0 else "right"))
	turning_to = ""
	turned_for.clear()
	_down_for = 0.0

## Why he would turn from how he lies now: [what for, to which lie], or [].
func reason_to_turn(feel: Dictionary) -> Array:
	var part: String = feel.get("part", "")
	var wound_side := "left" if float(feel["side"]) < 0.0 else "right"
	var other := "right" if wound_side == "left" else "left"
	if lie == "front" and part == "upper_torso" and float(feel["air"]) < 0.9:
		return ["to breathe", wound_side] # the good lung uppermost
	if lie == wound_side and part not in ["", "head", "neck", "upper_torso"] and float(feel["pain"]) > 0.3:
		return ["off the wound", "back"]
	if lie == "back" and part in ["lower_torso", "groin"] and float(feel["pain"]) > 0.5:
		return ["to guard his belly", other]
	return []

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
		if doing == "turn" and turning_to != "":
			lie = turning_to
		turning_to = ""
		_choose(feel)
	if doing != "turn":
		turning_to = "" # a turn broken off leaves him as he lay
	_down_for += dt
	if doing not in ["limp", "stiff", "turn"] and _down_for > TURN_AFTER and strength > TURN_STRENGTH:
		var why := reason_to_turn(feel)
		if not why.is_empty() and not turned_for.has(why[0]):
			turned_for[why[0]] = true
			turning_to = why[1]
			doing = "turn"
			_left = TURN_SEC
			stiffness = 12.0 # slowly
	effort = 0.0 if doing in ["limp", "stiff"] else clampf(pain * 1.4, 0.0, 1.0) * strength
	_pose(feel)
	# Breathing: uneven, caught short by pain; stops when dead, arrested, or breath FX disabled
	var can_breathe: bool = not feel["dead"] and not bool(feel.get("arrested", false)) and float(feel["breaths"]) >= 1.0 and bool(feel.get("breath_fx", true))
	var choking: bool = bool(feel.get("choking", false)) and not feel["dead"] and not bool(feel.get("arrested", false))
	if not can_breathe and not choking:
		breath_in = move_toward(breath_in, 0.0, dt * 3.0)
	else:
		var rate: float = maxf(5.0, float(feel["breaths"])) / 60.0
		_breath_phase += dt * rate * _breath_rate
		if _breath_phase >= 1.0:
			_breath_phase = fmod(_breath_phase, 1.0)
			_breath_rate = _rng.randf_range(0.75, 1.3) if pain < 0.3 else _rng.randf_range(0.45, 1.7)
		var base_in := pow(maxf(0.0, sin(_breath_phase * TAU)), 0.6) if can_breathe else 0.0
		if choking:
			var gag := pow(maxf(0.0, sin(_time * 7.5 + sin(_time * 2.3) * 1.4)), 2.0)
			breath_in = clampf(maxf(base_in * 0.6, gag * 0.95), 0.0, 1.2)
		else:
			breath_in = base_in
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
	if lie == "front":
		for other in ["arch", "rock", "hug_leg"]:
			pick.erase(other)
		pick["drag"] = 1.0
		pick["prop"] = 2.0
	else:
		pick.erase("drag")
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
		"turn": # pushing himself over with an arm and the far leg
			var over := 1.0 if wrapf(LIE_ROLL[turning_to] - LIE_ROLL[lie], -180.0, 180.0) >= 0.0 else -1.0
			var done := clampf(1.0 - _left / TURN_SEC, 0.0, 1.0)
			_trunk(LIE_ROLL[lie] + wrapf(LIE_ROLL[turning_to] - LIE_ROLL[lie], -180.0, 180.0) * smoothstep(0.15, 0.9, done), 0.0, 14.0, 0.0, -over * 16.0, 14.0, -over * 20.0)
			_leg(over, 75.0, 10.0, 100.0)
			_leg(-over, 15.0, 6.0, 25.0)
			_by_side(over, Hand.PLANT, Hand.WOUND)
		"drag": # on his front, clawing along
			_trunk(180.0 + wave * 10.0, 14.0 + 8.0 * push, -15.0, wave * 14.0, wave * 16.0, -40.0 + 25.0 * slow, wave * 30.0)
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
	if doing != "turn":
		_hold_lie(wave)

## Keeps a behaviour on the side he lies on, and makes it fit a man on his face.
func _hold_lie(wave: float) -> void:
	var sway := 0.0
	match doing:
		"curl", "arch", "hold_head": sway = wave * 9.0 * effort
		"cradle", "rock": sway = sin(_time * 2.4) * 20.0 * effort
		"prop", "reach": sway = _side * 8.0
		"drag": sway = wave * 8.0 * effort
	want[ROLL] = wrapf(float(LIE_ROLL[lie]) + sway, -180.0, 180.0)
	if lie != "front":
		return
	# Face down the ground is where his knees and chest would go: hips and back bend the other way, the
	# knees go out to the side and the face turns to one side
	want[PITCH] = 0.0
	want[SPINE_F] = clampf(-absf(want[SPINE_F]) * 0.3, -16.0, 0.0)
	want[NECK_F] = -20.0
	want[NECK_T] = _side * 55.0 + wave * 10.0
	if doing in ["limp", "stiff"]:
		return
	for at in [0, LEG]:
		var flex := want[L_FLEX + at]
		want[L_FLEX + at] = minf(flex * 0.15, 10.0)
		want[L_ABD + at] = clampf(want[L_ABD + at] + flex * 0.2, -5.0, 32.0)
		# his shins lie down: a foot held up in the air is work, and comes only with a jolt or as he claws along
		want[L_KNEE + at] = minf(want[L_KNEE + at], 105.0) if doing == "drag" else minf(want[L_KNEE + at] * 0.25, 20.0)
	if doing == "prop": # up on his forearms
		want[SPINE_F] = -22.0
		want[NECK_F] = -32.0
		want[NECK_T] = wave * 30.0
		_both(Hand.PLANT, Hand.PLANT)
