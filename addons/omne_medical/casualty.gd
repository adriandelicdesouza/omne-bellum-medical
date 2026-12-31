class_name MedCasualty
extends RefCounted
## One wounded man's record. The host feeds it what hit him, steps it, treats him and reads back his state.
## It knows nothing about the game around it. SPEC.md section 4; breath and drugs are step M2.
## Every number here is an assumption to be tuned by play, unless it says where it comes from.

enum { BASIC, STANDARD, ELABORATE } ## The game's `medical_realism_level`.
enum { FIT, HURT, DOWN, DEAD }
enum Kind { FLESH, LIMB_ARTERY, JUNCTION_ARTERY, TRUNK_ARTERY, INTERNAL }

const FAINT_BLOOD: float = 0.62 ## Share of his blood, these two and BLEED, as the game has them today.
const DEAD_BLOOD: float = 0.45
const BLEED: Dictionary = {"head": 0.007, "torso": 0.011, "arm": 0.005, "leg": 0.008} ## Share of his blood a second.
const PART_BLEEDS: Dictionary = {"neck": 1.8, "lower_torso": 1.1, "groin": 1.3, "thigh_l": 1.2, "thigh_r": 1.2,
	"forearm_l": 0.8, "forearm_r": 0.8, "hand_l": 0.4, "hand_r": 0.4, "foot_l": 0.4, "foot_r": 0.4}
const SHOCK: Dictionary = {"head": 0.9, "torso": 0.55, "arm": 0.22, "leg": 0.32}
const CARE_SEC: Dictionary = {"bandage": 4.0, "tourniquet": 3.0, "pack": 10.0, "seal": 5.0, "morphine": 2.0, "plasma": 7.0}
const BREATH_LOSS: float = 0.008 ## A second, for each unsealed hole in a lung.
const BREATH_BACK: float = 0.02
const BREATH_DOWN: float = 0.3
const DOSE_APART_SEC: float = 180.0
const MEDIC_SHARE: float = 0.6

## Surgery (SPEC.md 6.3): what each kind of damage takes, in order. The spinal cord and dead brain are never repaired.
const REPAIRS: Dictionary = {
	"artery": ["clamp", "suture", "release"],
	"bullet": ["cut_open", "draw_out", "stitch"],
	"liver_gut": ["cut_open", "pack_organ", "suture", "stitch"],
	"lung": ["drain", "suture", "stitch"],
	"bone": ["set_bone", "cast"],
	"flesh": ["clean", "stitch"],
}
const STEP_SEC: Dictionary = {"clamp": 8.0, "suture": 40.0, "release": 5.0, "cut_open": 20.0, "draw_out": 25.0,
	"stitch": 20.0, "pack_organ": 30.0, "drain": 30.0, "set_bone": 25.0, "cast": 40.0, "clean": 10.0}
const WRONG_BLOOD: float = 0.02 ## What the wrong instrument costs him, in blood and in shock.
const WRONG_SHOCK: float = 0.1
const UNNUMBED_SHOCK: float = 0.15 ## Cutting a man who has had nothing for the pain.

var level: int = ELABORATE
var blood: float = 1.0
var shock: float = 0.0
var pain: float = 0.0
var dead: bool = false
var wounds: Array[Dictionary] = [] ## {part, deposit_j, depth, bone, cut, organs, exit, bleed, dressed, tied, packed, clamped, done}
var action: Dictionary = {} ## The treatment being given: {what, wound, left}.
var numbed: bool = false ## Anaesthetic for surgery.
var breath: float = 1.0
var morphine: float = 0.0 ## How much of a dose still works, 1 just after one.
var time: float = 0.0
var events: Array = [] ## What happened since the host last looked: ["hit", part], ["hurt", how_much], ["done", what].

var _doses: Array[float] = []

var _rng := RandomNumberGenerator.new()

func _init(seed_value: int = 1) -> void:
	_rng.seed = seed_value

static func zone(part: String) -> String:
	if part == "head":
		return "head"
	if part.begins_with("upper_arm") or part.begins_with("forearm") or part.begins_with("hand"):
		return "arm"
	if part.begins_with("thigh") or part.begins_with("shin") or part.begins_with("foot"):
		return "leg"
	return "torso"

## What sort of bleed it is, read from what the bullet cut and hit.
static func kind(w: Dictionary) -> Kind:
	if w["cut"]:
		if zone(w["part"]) in ["arm", "leg"]:
			return Kind.LIMB_ARTERY
		return Kind.JUNCTION_ARTERY if w["part"] in ["neck", "groin"] else Kind.TRUNK_ARTERY
	if "liver" in w["organs"] or "gut" in w["organs"]:
		return Kind.INTERNAL
	return Kind.FLESH

## Takes one bullet's path, as BodyModel.through returns it in "wounds": one entry for each part crossed.
func add_path(path: Array) -> void:
	for p in path:
		if dead:
			return
		var w: Dictionary = (p as Dictionary).duplicate(true)
		var area := zone(w["part"])
		# 1400 J left in one part is as bad as a wound gets for a rifle at close range
		var hard := clampf(sqrt(float(w["deposit_j"]) / 1400.0), 0.12, 1.6)
		var organs: Array = w["organs"]
		var bleed := float(BLEED[area]) * float(PART_BLEEDS.get(w["part"], 1.0)) * hard * _rng.randf_range(0.7, 1.3)
		if w["cut"]:
			bleed += 0.012
		if "heart" in organs:
			bleed += 0.02
		if "liver" in organs:
			bleed *= 1.8
		if "lung" in organs:
			bleed *= 1.4
		w.merge({"bleed": bleed, "dressed": false, "tied": false, "packed": false, "clamped": false, "sealed": false, "done": []})
		wounds.append(w)
		events.append(["hit", w["part"], hard])
		shock += float(SHOCK[area]) * hard + (0.2 if w["bone"] else 0.0)
		pain = minf(1.0, pain + 0.4 * hard + (0.25 if w["bone"] else 0.0))
		# The brain and the spine in the neck kill, the heart nearly always, and any wound of the head
		# or trunk may kill by shock alone
		var luck := _rng.randf()
		if ("brain" in organs and float(w["deposit_j"]) > 40.0) or ("spine" in organs and w["part"] == "neck") \
				or ("heart" in organs and luck < 0.85) or (area == "head" and luck < 0.35 * hard) or (area == "torso" and luck < 0.08 * hard):
			_die()

## What a wound loses now, after what has been done for it.
func flow(w: Dictionary) -> float:
	var rate: float = w["bleed"]
	var k := kind(w)
	if w["clamped"] or repaired(w):
		return 0.0
	if w["tied"]:
		rate *= 0.06
	if w["packed"]:
		rate *= 0.25 if k == Kind.TRUNK_ARTERY else 0.0
	if w["dressed"]:
		if level == BASIC:
			return 0.0
		match k:
			Kind.FLESH: return 0.0
			Kind.LIMB_ARTERY: rate *= 0.5
			Kind.INTERNAL: rate = maxf(rate * 0.5, minf(rate, 0.001))
			_:
				if level == STANDARD: # no packing at this level
					return 0.0
	return rate

func bleeding() -> float:
	var sum := 0.0
	for w in wounds:
		sum += flow(w)
	return sum

func condition() -> int:
	if dead:
		return DEAD
	if blood < FAINT_BLOOD or shock > 1.0 or breath < BREATH_DOWN:
		return DOWN
	return FIT if wounds.is_empty() else HURT

func step(dt: float) -> void:
	if dead:
		return
	var lost := bleeding()
	blood -= lost * dt
	if lost <= 0.0:
		blood = minf(1.0, blood + dt * 0.0006)
	shock = maxf(0.0, shock - dt * 0.035)
	pain = maxf(0.12 * minf(3.0, wounds.size()) * (1.0 - morphine) if lost > 0.0 else 0.0, pain - dt * 0.008)
	time += dt
	morphine = maxf(0.0, morphine - dt / 600.0)
	var holes := open_holes()
	if holes > 0:
		breath = maxf(0.0, breath - BREATH_LOSS * holes * dt)
	else:
		breath = minf(1.0, breath + BREATH_BACK * dt)
	if blood < DEAD_BLOOD or breath <= 0.0:
		_die()
		return
	if not action.is_empty():
		action["left"] = float(action["left"]) - dt
		if float(action["left"]) <= 0.0:
			_finish()

## Holes in his lungs that let air in: neither sealed nor repaired.
func open_holes() -> int:
	return wounds.filter(func(w: Dictionary) -> bool: return "lung" in w["organs"] and not w["sealed"] and not repaired(w)).size()

func _finish() -> void:
	var w: Dictionary = action["wound"]
	var what: String = action["what"]
	action = {}
	events.append(["done", what])
	match what:
		"seal": w["sealed"] = true
		"plasma": blood = minf(1.0, blood + 0.30)
		"morphine": _dose()
		"bandage": w["dressed"] = true
		"tourniquet": w["tied"] = true
		"pack": w["packed"] = true
		_:
			(w["done"] as Array).append(what)
			if what == "clamp":
				w["clamped"] = true
			elif what == "release":
				w["clamped"] = false
			if repaired(w): # whatever held it in the field comes off
				w["tied"] = false

## A second dose too soon stops his breathing for a while, and a third kills.
func _dose() -> void:
	_doses = _doses.filter(func(t: float) -> bool: return time - t < DOSE_APART_SEC)
	_doses.append(time)
	morphine = 1.0
	pain = 0.0
	shock *= 0.35
	if _doses.size() == 2:
		breath = maxf(0.05, breath - 0.3)
		shock += 0.5
	elif _doses.size() >= 3:
		_die()

## The repairs a wound needs, one after another: the artery first, then what else was struck.
static func repair_steps(w: Dictionary) -> Array:
	var names: Array = []
	if w["cut"]:
		names.append("artery")
	if "liver" in w["organs"] or "gut" in w["organs"]:
		names.append("liver_gut")
	if "lung" in w["organs"]:
		names.append("lung")
	if not w["exit"]:
		names.append("bullet")
	if w["bone"]:
		names.append("bone")
	if names.is_empty():
		names.append("flesh")
	var steps: Array = []
	for n in names:
		steps.append_array(REPAIRS[n])
	return steps

static func repaired(w: Dictionary) -> bool:
	return (w["done"] as Array).size() >= repair_steps(w).size()

## The wound to operate on next: the one losing most, else the first unfinished. {} when all is done.
func to_repair() -> Dictionary:
	var best: Dictionary = {}
	for w in wounds:
		if repaired(w):
			continue
		# one already open is finished first
		if not (w["done"] as Array).is_empty():
			return w
		if best.is_empty() or flow(w) > flow(best):
			best = w
	return best

## One step of surgery with one instrument, taking its time. Returns why it could not be done, or "".
func operate(what: String) -> String:
	var why := _ready_for(what, to_repair())
	if why.is_empty():
		action = {"what": what, "wound": to_repair(), "left": float(STEP_SEC[what])}
	return why

## The same step done by the host's own hands on `w`: it is done at once. `botched` is 0 for clean work
## and up to 1 for the worst, and costs him blood.
func perform(what: String, w: Dictionary, botched: float = 0.0) -> String:
	var why := _ready_for(what, w)
	if why.is_empty():
		action = {"what": what, "wound": w}
		hurt(botched)
		_finish()
	return why

## Rough handling: a slip of the knife, a clamp on the wrong thing.
func hurt(how_much: float) -> void:
	if how_much <= 0.0:
		return
	blood -= WRONG_BLOOD * how_much
	shock += WRONG_SHOCK * how_much
	events.append(["hurt", how_much])

## The step the wound wants next, or "" when it is repaired.
static func next_step(w: Dictionary) -> String:
	return "" if repaired(w) else repair_steps(w)[(w["done"] as Array).size()]

func _ready_for(what: String, w: Dictionary) -> String:
	if dead:
		return "He is dead."
	if not action.is_empty():
		return "Already treating him."
	if w.is_empty() or repaired(w):
		return "Nothing left to repair."
	if what != next_step(w):
		hurt(1.0)
		return "Wrong step. It costs him blood."
	if what == "cut_open" and not numbed and morphine < 0.3:
		shock += UNNUMBED_SHOCK
		events.append(["hurt", 2.0])
	return ""

## Whether `what` would do anything for this wound.
func helps(what: String, w: Dictionary) -> bool:
	if repaired(w):
		return false
	var k := kind(w)
	match what:
		"bandage": return not w["dressed"] and flow(w) > 0.0 and (level != ELABORATE or not k in [Kind.JUNCTION_ARTERY, Kind.TRUNK_ARTERY])
		"tourniquet": return level != BASIC and not w["tied"] and flow(w) > 0.0 and zone(w["part"]) in ["arm", "leg"]
		"pack": return level == ELABORATE and not w["packed"] and flow(w) > 0.0 and k in [Kind.JUNCTION_ARTERY, Kind.TRUNK_ARTERY]
		"seal": return "lung" in w["organs"] and not w["sealed"]
	return false

## The worst wound `what` would help, or {} when there is none.
func wound_for(what: String) -> Dictionary:
	var best: Dictionary = {}
	var most := -1.0
	for w in wounds:
		if helps(what, w) and flow(w) > most:
			most = flow(w)
			best = w
	return best

## Starts a treatment. Returns why not, or "" when it has begun. Only a medic can pack a wound.
func treat(what: String, medic: bool = false, on: Dictionary = {}) -> String:
	if dead:
		return "He is dead."
	if not action.is_empty():
		return "Already treating him."
	if what in ["pack", "plasma"] and not medic:
		return "Only a medic can pack a wound." if what == "pack" else "Only a medic can give plasma."
	if what in ["morphine", "plasma"]:
		action = {"what": what, "wound": {}, "left": float(CARE_SEC[what]) * (MEDIC_SHARE if medic else 1.0)}
		return ""
	var w := on if not on.is_empty() and helps(what, on) else wound_for(what)
	if w.is_empty():
		return {"bandage": "No bleeding a bandage would help.", "tourniquet": "No bleeding arm or leg.", "pack": "Nothing to pack.", "seal": "No open hole in a lung."}[what]
	action = {"what": what, "wound": w, "left": float(CARE_SEC[what]) * (MEDIC_SHARE if medic else 1.0)}
	return ""

func stop_treating() -> void:
	action = {}

func clear() -> void:
	wounds.clear()
	action = {}
	numbed = false
	breath = 1.0
	morphine = 0.0
	time = 0.0
	_doses.clear()
	events.clear()
	blood = 1.0
	shock = 0.0
	pain = 0.0
	dead = false

## Every organ, bone or vessel any wound reached, as "kind:part".
func struck() -> Dictionary:
	var out: Dictionary = {}
	for w in wounds:
		for o in w["organs"]:
			out["%s:%s" % [o, w["part"]]] = true
		if w["bone"]:
			out["bone:%s" % w["part"]] = true
		if w["cut"]:
			out["artery:%s" % w["part"]] = true
	return out

## The wounds in plain words, one line each. `names` turns a part id into what it is called.
func describe(names: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = []
	for w in wounds:
		var found: PackedStringArray = []
		if w["bone"]:
			found.append("bone broken")
		if w["cut"]:
			found.append("artery cut")
		for o in w["organs"]:
			if not ("%s hit" % o) in found:
				found.append("%s hit" % o)
		found.append("went through" if w["exit"] else "stayed in")
		for done in ["dressed", "tied", "packed", "sealed"]:
			if w[done]:
				found.append(done)
		if repaired(w):
			found.append("repaired")
		var rate := flow(w)
		found.append("not bleeding" if rate <= 0.0 else ("seeping" if rate < 0.002 else ("bleeding" if rate < 0.01 else "bleeding hard")))
		var part: String = names.get(w["part"], w["part"])
		lines.append("%s: %s" % [part.capitalize(), ", ".join(found)])
	return lines

func _die() -> void:
	events.append(["died"])
	dead = true
	action = {}
