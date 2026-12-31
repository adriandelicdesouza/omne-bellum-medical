class_name MedVitals
extends RefCounted
## What a monitor on him would read, worked out from his record, and how awake he is. The curves are
## assumptions shaped on the usual course of blood loss: the heart speeds up first, the pressure holds and
## then drops after about three tenths of the blood is gone.

enum Mind { ALERT, CONFUSED, PAIN_ONLY, UNRESPONSIVE, DEAD }

var heart: float = 75.0 ## Beats a minute.
var systolic: float = 120.0 ## mmHg.
var diastolic: float = 80.0
var oxygen: float = 98.0 ## Per cent of saturation.
var breaths: float = 14.0 ## A minute.
var mind: Mind = Mind.ALERT

## Where the readings are heading. They ease there, as a body does.
static func target(c: MedCasualty) -> Dictionary:
	if c.dead:
		return {"heart": 0.0, "systolic": 0.0, "oxygen": 0.0, "breaths": 0.0}
	var lost := 1.0 - c.blood
	var heart_now := 75.0 + lost * 190.0 + c.pain * 30.0 + minf(c.shock, 1.5) * 10.0 - c.morphine * 8.0
	if c.blood < 0.55:
		heart_now = lerpf(35.0, heart_now, clampf((c.blood - MedCasualty.DEAD_BLOOD) / 0.1, 0.0, 1.0))
	var pressure := 120.0 - maxf(0.0, lost - 0.15) * 120.0 - maxf(0.0, lost - 0.30) * 220.0
	var oxygen_now := 98.0 - (1.0 - c.breath) * 40.0 - maxf(0.0, lost - 0.3) * 60.0
	var breaths_now := 14.0 + lost * 45.0 + (1.0 - c.breath) * 18.0 + c.pain * 8.0 - c.morphine * 5.0
	return {"heart": heart_now, "systolic": maxf(0.0, pressure), "oxygen": clampf(oxygen_now, 0.0, 100.0), "breaths": breaths_now}

func step(c: MedCasualty, dt: float) -> void:
	var to := target(c)
	var ease := 1.0 - exp(-dt / 2.0)
	if c.dead:
		ease = 1.0
	heart = lerpf(heart, to["heart"], ease)
	systolic = lerpf(systolic, to["systolic"], ease)
	diastolic = systolic * 0.66
	oxygen = lerpf(oxygen, to["oxygen"], ease)
	breaths = lerpf(breaths, to["breaths"], ease)
	mind = mind_of(c)

static func mind_of(c: MedCasualty) -> Mind:
	if c.dead:
		return Mind.DEAD
	if c.condition() == MedCasualty.DOWN:
		return Mind.UNRESPONSIVE
	if c.blood < c.faint_blood() + 0.05:
		return Mind.PAIN_ONLY
	if c.blood < c.faint_blood() + 0.12 or target(c)["oxygen"] < 88.0:
		return Mind.CONFUSED
	return Mind.ALERT

func reset() -> void:
	heart = 75.0
	systolic = 120.0
	diastolic = 80.0
	oxygen = 98.0
	breaths = 14.0
	mind = Mind.ALERT

## What he says or does, for the record beside him.
func words(c: MedCasualty) -> String:
	if mind == Mind.DEAD:
		return "No pulse."
	if mind == Mind.UNRESPONSIVE:
		return "Does not answer."
	if mind == Mind.PAIN_ONLY:
		return "Only groans when you press him."
	if mind == Mind.CONFUSED:
		return "\"Where... where is this?\""
	if c.wounds.is_empty():
		return "\"I'm all right.\""
	if c.morphine > 0.5:
		return "\"Oh... that's warm. I'm floating. Don't feel a thing.\""
	if c.pain > 0.5:
		return "\"God, it hurts! Do something!\""
	if open_leg(c):
		return "\"My leg! I can't stand on it.\""
	return "\"I'm hit. Still with you.\""

## Whether a man on the ground could get up by himself. assumption, all of it: awake and no more than
## confused, no unrepaired broken leg or hip and no hit to the spine, blood well short of fainting, pain
## he can bear (morphine helps) and breath enough.
static func can_stand(c: MedCasualty) -> bool:
	if c.dead or mind_of(c) > Mind.CONFUSED:
		return false
	for w in c.wounds:
		if not MedCasualty.repaired(w) and (w["bone"] and (MedCasualty.zone(w["part"]) == "leg" or w["part"] in ["lower_torso", "groin"]) or "spine" in w["organs"]):
			return false
	return c.blood >= c.faint_blood() + 0.07 and c.pain * (1.0 - c.morphine * 0.85) < 0.5 and c.breath > 0.6

static func open_leg(c: MedCasualty) -> bool:
	return c.wounds.any(func(w: Dictionary) -> bool: return w["bone"] and MedCasualty.zone(w["part"]) == "leg" and not MedCasualty.repaired(w))
