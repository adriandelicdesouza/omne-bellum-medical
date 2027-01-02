class_name MedVitals
extends RefCounted
## What a monitor on him would read, and how awake he is: both straight from his circulation and breathing
## (MedPhysiology), with only the short lag a monitor has.

enum Mind { ALERT, CONFUSED, PAIN_ONLY, UNRESPONSIVE, DEAD }

var heart: float = 75.0 ## Beats a minute.
var systolic: float = 120.0 ## mmHg.
var diastolic: float = 80.0
var oxygen: float = 98.0 ## Per cent of saturation.
var breaths: float = 14.0 ## A minute.
var mind: Mind = Mind.ALERT
var rhythm: MedPhysiology.Rhythm = MedPhysiology.Rhythm.SINUS
var arrested: bool = false
var compressing: bool = false
var perfusion: float = 1.0 ## Peripheral pulsatile perfusion index (0 to 1) for pulse oximetry.
var spo2_valid: bool = true ## True only when pulsatile flow is sufficient for SpO2 reading.

var _phase: float = 0.0
var _since_beat: float = 0.0

## What his body is doing this moment.
static func target(c: MedCasualty) -> Dictionary:
	if c.dead:
		return {"heart": 0.0, "systolic": 0.0, "diastolic": 0.0, "oxygen": 0.0, "breaths": 0.0,
			"rhythm": MedPhysiology.Rhythm.ASYSTOLE, "arrested": true, "compressing": false, "perfusion": 0.0}
	var b := c.body
	var rate := 100.0 if (b.arrested and b.compressing) else b.heart
	var has_pulse := not b.arrested or b.compressing
	var pp := clampf((b.systolic - b.diastolic) / 40.0, 0.0, 1.2)
	var sbp := clampf((b.systolic - 25.0) / 90.0, 0.0, 1.0)
	var tone := clampf(1.0 - b.drive * 0.55, 0.25, 1.0)
	var perf := clampf(pp * sbp * tone, 0.0, 1.0) if (has_pulse and rate > 1.0) else 0.0
	if b.arrested and b.compressing and b.systolic > 30.0:
		perf = maxf(perf, 0.15)
	return {"heart": rate, "systolic": b.systolic, "diastolic": b.diastolic, "oxygen": b.saturation * 100.0,
		"breaths": b.breaths, "rhythm": b.rhythm, "arrested": b.arrested, "compressing": b.compressing, "perfusion": perf}

func step(c: MedCasualty, dt: float) -> void:
	var to := target(c)
	var ease := 1.0 if c.dead else 1.0 - exp(-dt / 1.5)
	systolic = lerpf(systolic, to["systolic"], ease)
	diastolic = lerpf(diastolic, to["diastolic"], ease)
	breaths = lerpf(breaths, to["breaths"], ease)
	perfusion = lerpf(perfusion, to["perfusion"], ease)
	rhythm = to["rhythm"]
	arrested = to["arrested"]
	compressing = to["compressing"]
	mind = mind_of(c, mind)
	spo2_valid = not c.dead and perfusion >= 0.08
	if spo2_valid:
		var o2_ease := 1.0 - exp(-dt / 4.0) # finger-probe averaging lag
		oxygen = lerpf(oxygen, to["oxygen"], o2_ease)
	if c.dead:
		heart = 0.0
		perfusion = 0.0
		_phase = 0.0
		_since_beat = 0.0
		return
	var rate: float = to["heart"]
	var left := dt
	while left > 0.0:
		var piece := minf(0.05, left)
		left -= piece
		_since_beat += piece
		if rate > 1.0:
			_phase += rate / 60.0 * piece
			if _phase >= 1.0:
				_phase = fmod(_phase, 1.0)
				if _since_beat > 0.05:
					var inst_bpm := clampf(60.0 / _since_beat, 20.0, 240.0)
					heart = inst_bpm if heart <= 1.0 else lerpf(heart, inst_bpm, 0.45)
				_since_beat = 0.0
		if _since_beat > 2.5:
			heart = 0.0

static func mind_of(c: MedCasualty, prev_mind: Mind = Mind.ALERT) -> Mind:
	if c.dead:
		return Mind.DEAD
	if c.body.arrested or c.time < c.out_until:
		return Mind.UNRESPONSIVE
	var a := minf(c.body.brain, c.alertness)
	var u_thresh := 0.50 if prev_mind == Mind.UNRESPONSIVE else 0.45
	var p_thresh := 0.70 if prev_mind >= Mind.PAIN_ONLY else 0.65
	var c_thresh := 0.90 if prev_mind >= Mind.CONFUSED else 0.85
	if a < u_thresh:
		return Mind.UNRESPONSIVE
	if a < p_thresh:
		return Mind.PAIN_ONLY
	if a < c_thresh or c.body.volume < c.body.full * 0.68:
		return Mind.CONFUSED
	return Mind.ALERT

func reset() -> void:
	heart = 75.0
	systolic = 120.0
	diastolic = 80.0
	oxygen = 98.0
	breaths = 14.0
	mind = Mind.ALERT
	rhythm = MedPhysiology.Rhythm.SINUS
	arrested = false
	compressing = false
	perfusion = 1.0
	spo2_valid = true
	_phase = 0.0
	_since_beat = 0.0

## What he says or does, for the record beside him.
func words(c: MedCasualty) -> String:
	if mind == Mind.DEAD:
		return "No pulse."
	if c.body.arrested:
		return "No pulse, not breathing."
	if mind == Mind.UNRESPONSIVE:
		return "Does not answer (airway obstructed)." if c.airway_obstructed else "Does not answer."
	if mind == Mind.PAIN_ONLY:
		return "Only groans when you press him (airway at risk)." if c.airway_obstructed else "Only groans when you press him."
	if mind == Mind.CONFUSED:
		return "\"Wait... what happened?\"" if c.sedation > 0.35 else "\"Where... where is this?\""
	if c.wounds.is_empty():
		return "\"I'm all right.\""
	if c.morphine > 0.5:
		return "\"Oh... that's warm. I'm floating. Don't feel a thing.\""
	if c.plegia == "tetra":
		return "\"I can't move anything!\""
	if c.plegia == "para":
		return "\"I can't feel my legs!\""
	if c.adrenaline > 0.6 and c.pain > 0.4 and c.perceived_pain() < 0.4:
		return "\"I'm hit — keep moving!\""
	if c.perceived_pain() > 0.5:
		return "\"God, it hurts! Do something!\""
	if open_leg(c) or load_support(c) < 0.35:
		return "\"My leg! I can't stand on it.\""
	return "\"I'm hit. Still with you.\""

## How much weight his legs and pelvis can still bear (1.0 healthy, 0.0 collapsed).
static func load_support(c: MedCasualty) -> float:
	if c.dead or c.plegia != "":
		return 0.0
	var support := 1.0
	for w in c.wounds:
		if MedCasualty.repaired(w):
			continue
		var z := MedCasualty.zone(w["part"])
		var pelvic: bool = w["part"] in ["lower_torso", "groin"]
		if w["bone"] and (z == "leg" or pelvic):
			return 0.0
		if z == "leg" or pelvic:
			support -= 0.45 if w["cut"] else 0.35
	return clampf(support * clampf(1.0 - c.perceived_pain() * 0.35, 0.4, 1.0), 0.0, 1.0)

## Whether a man on the ground could get up by himself. assumption, all of it: awake and no more than
## confused, no unrepaired broken leg or hip and no hit to the spine, blood well short of fainting, pain
## he can bear (morphine and adrenaline help) and breath enough.
static func can_stand(c: MedCasualty) -> bool:
	if c.dead or c.plegia != "" or mind_of(c) > Mind.CONFUSED:
		return false
	if load_support(c) < 0.35:
		return false
	for w in c.wounds:
		if not MedCasualty.repaired(w) and "spine" in w["organs"]:
			return false
	return c.body.volume >= c.body.full * 0.68 and c.perceived_pain() < 0.5 and c.body.saturation > 0.82

static func open_leg(c: MedCasualty) -> bool:
	return c.wounds.any(func(w: Dictionary) -> bool: return w["bone"] and MedCasualty.zone(w["part"]) == "leg" and not MedCasualty.repaired(w))
