class_name Will
extends RefCounted
## Whether he tries to get up, how, and when he lets it go. Nothing here moves him: it picks what he is after
## (a goal of MotorNet) and how much of his strength he puts into it, watches whether that is getting him
## anywhere, and changes his mind. He starts with a leaning toward each way of doing it, shaped by what
## hurts, and each failure makes him trust that way less and himself a little less.

const WAYS: Dictionary = { ## What he goes through on the way, as goals.
	"straight up": ["stand"],
	"hands and knees first": ["fours", "kneel", "stand"],
	"over onto his front first": ["front", "fours", "kneel", "stand"],
	"over onto his back first": ["back", "stand"],
	"sitting up, then hands and knees": ["sit", "fours", "kneel", "stand"],
	"sitting up, then one knee": ["sit", "kneel", "stand"],
}
const STIR: float = 3.5 ## assumption: seconds over which he puts his strength into a try. Others see it coming.
const PATIENCE: float = 4.0 ## assumption: how long he strains without getting any further.
const REST: float = 6.0 ## assumption: the shortest rest after giving up, seconds.
const NEEDS: float = 0.30 ## assumption: the least strength he will try with.

var trying: bool = false
var up: bool = false ## On his feet, and keeping himself there.
var way: String = ""
var goal: String = "" ## What he is after just now.
var lead: String = "l" ## The leg he puts forward when he comes up on one knee. It does most of the lifting.
var effort: float = 0.0 ## 0 to 1, the share of his strength he puts in.
var resolve: float = 1.0 ## 0 to 1, how much he still believes he can.
var urge: float = 0.0 ## Grows while he lies there able to try.
var tries: int = 0
var failures: int = 0
var last_words: String = ""
var trust: Dictionary = {}

var _rng := RandomNumberGenerator.new()
var _step: int = 0
var _time: float = 0.0 ## In this try.
var _best: float = 0.0
var _stuck: float = 0.0
var _there: float = 0.0
var _down: float = 0.0
var _rest: float = 0.0
var _weak_at: float = 0.0 ## The strength he last failed with.

func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
	resolve = _rng.randf_range(0.8, 1.0)
	for name in WAYS:
		trust[name] = _rng.randf_range(0.5, 0.8)

## `feel`: able (awake, no broken leg, not too far gone), strength 0-1, pain 0-1, lie (as PainMotion says),
## hips and head (metres above the ground), level (0 to 1, how upright his trunk is), arms (0-1, the worse one),
## hands (share of his weight on them, PhysBody.on_hands), legs (0-1, left and right),
## kneel (0-1, how well he is on one knee, MotorNet.on_one_knee).
func step(dt: float, feel: Dictionary) -> void:
	if not feel["able"] or feel["strength"] < NEEDS * 0.6:
		if trying or up:
			_fail("His strength went.", feel)
		urge = 0.0
		return
	if up:
		_stay_up(dt, feel)
	elif trying:
		_try(dt, feel)
	else:
		_rest -= dt
		resolve = minf(1.0, resolve + dt * 0.008) # lying there, it comes back
		# pain holds him down, strength and time get him going
		urge += dt * 0.16 * float(feel["strength"]) * resolve * (1.0 - 0.75 * float(feel["pain"]))
		if urge >= 1.0 and _rest <= 0.0 and feel["strength"] > maxf(NEEDS, _weak_at * 0.9 if failures > 2 else 0.0):
			_begin(feel)

func _begin(feel: Dictionary) -> void:
	trying = true
	tries += 1
	urge = 0.0
	_time = 0.0
	effort = 0.0
	_choose(feel)

func _choose(feel: Dictionary) -> void:
	var best := -INF
	for name in WAYS:
		if (name.contains("front") and feel["lie"] == "front") or (name.contains("back") and feel["lie"] == "back"):
			continue # he already is
		var liking: float = trust[name] + _rng.randf_range(0.0, 0.25)
		if name.contains("sitting") and feel["lie"] == "front":
			continue # he cannot sit up from his face
		if name.contains("hands") or name.contains("front"):
			liking -= 0.9 * (1.0 - float(feel["arms"])) # a bad arm will not carry him
		elif name.contains("sitting"):
			liking -= 0.15 * float(feel["arms"]) # assumption: surer over his hands, if they are good
		else:
			liking -= 0.5 * float(feel["arms"]) # with good arms a man pushes himself up. assumption
		if liking > best:
			best = liking
			way = name
	var legs: Array = feel.get("legs", [1.0, 1.0])
	lead = ("l" if legs[0] > legs[1] else "r") if absf(legs[0] - legs[1]) > 0.1 else ("l" if _rng.randf() < 0.5 else "r")
	_step = 0
	_aim()
	_stuck = 0.0
	_there = 0.0
	_best = _height(feel)

func _aim() -> void:
	goal = WAYS[way][_step]
	if goal == "kneel":
		goal += "_" + lead

static func _height(feel: Dictionary) -> float:
	return float(feel["head"]) + float(feel["hips"])

func _try(dt: float, feel: Dictionary) -> void:
	_time += dt
	effort = minf(1.0, effort + dt / STIR)
	_stuck += dt * effort
	var high := _height(feel)
	if high > _best + 0.04:
		_best = high
		_stuck = 0.0
	elif high < _best - 0.7: # he had come up, and has gone down
		_best = high
		_stuck += PATIENCE * 0.6
	_there = _there + dt if _reached(feel) else 0.0
	if goal == "stand":
		if _there > 1.0:
			trying = false
			up = true
			_down = 0.0
			trust[way] = minf(1.0, trust[way] + 0.2)
			resolve = 1.0
			last_words = ""
			return
	elif _there > (0.35 if goal.begins_with("kneel") else 0.6) + (1.0 - float(feel["strength"])) * 2.0: # a breath there, longer the weaker he is
		_step += 1
		_aim()
		_stuck = 0.0
		_there = 0.0
	if _stuck > PATIENCE * (0.6 + 0.6 * resolve):
		trust[way] *= 0.45
		resolve *= 0.8
		if resolve * float(feel["strength"]) > 0.40 + 0.4 * float(feel["pain"]): # not done yet: another way, from here
			last_words = "That did not work. He tries another way."
			_choose(feel)
		else:
			_fail("He could not, and lies back.", feel)

func _reached(feel: Dictionary) -> bool:
	match goal:
		"stand": return feel["head"] > 1.32 and feel["hips"] > 0.82
		"fours": return feel["hips"] > 0.36 and feel["hips"] < 0.66 and feel["level"] < 0.6 and feel["hands"] > 0.12
		"sit": return feel["level"] > 0.65 and feel["hips"] < 0.3
		"kneel_l", "kneel_r": return feel.get("kneel", 0.0) > 0.5 and feel["level"] > 0.7 and feel["hips"] > 0.33
		_: return feel["lie"] == goal

func _stay_up(dt: float, feel: Dictionary) -> void:
	effort = 1.0
	goal = "stand"
	_down = _down + dt if feel["head"] < 1.0 else 0.0
	if _down > 0.4: # he has gone over: from there he tries at once, or lets it go
		up = false
		failures += 1
		resolve *= 0.8
		if resolve * float(feel["strength"]) > 0.40 + 0.4 * float(feel["pain"]):
			last_words = "He went down, and tries again."
			_begin(feel)
			effort = 0.6
		else:
			failures -= 1 # counted in _fail
			_fail("He went down again.", feel)

func _fail(words: String, feel: Dictionary) -> void:
	trying = false
	up = false
	goal = ""
	effort = 0.0
	failures += 1
	urge = 0.0
	_weak_at = feel["strength"]
	_rest = REST * (1.0 + failures) * _rng.randf_range(0.8, 1.3)
	last_words = words

## What someone watching would say of it.
func words() -> String:
	if trying:
		if effort < 0.8:
			return "He is stirring, gathering himself: he means to get up."
		return "He is trying to get up: %s." % ("straight up" if goal == "stand" and way == "straight up" else {"stand": "onto his feet", "fours": "onto hands and knees", "sit": "sitting up", "kneel_l": "up on one knee, left foot forward", "kneel_r": "up on one knee, right foot forward", "front": "over onto his front", "back": "over onto his back"}[goal])
	return "" if up else last_words
