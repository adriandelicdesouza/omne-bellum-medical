class_name MedPhysiology
extends RefCounted
## His circulation and breathing, simulated: blood as litres of red cells and plasma, a heart and vessels
## that answer a falling pressure, lungs that load the blood with oxygen, and tissues that use it. Heart
## rate, pressure, saturation and how awake he is all come out of this one state; none has a curve of its
## own. A small lumped model, tuned so blood loss runs roughly as trauma teaching describes it. Every
## constant is an assumption unless its comment gives a source; see docs/physiology.md.

const HB_WHOLE: float = 15.0 ## g of haemoglobin in 100 mL of a man's blood.
const O2_PER_G: float = 1.34 ## mL of oxygen a gram of haemoglobin carries (Huefner's figure).
const MAP_REST: float = 93.0 ## Mean arterial pressure at rest, mmHg (120 over 80).
const HEART_REST: float = 70.0
const STROKE_REST: float = 70.0 ## mL a beat, about 5 L a minute at rest.
const VO2_REST: float = 250.0 ## mL of oxygen a minute, lying still.
const VO2_HARD: float = 2500.0 ## The same at all-out effort.
const PLASMA_BACK: float = 10.0 ## mL a minute that moves into the vessels from his tissues while he is short.

var full: float = 5.0 ## His whole blood volume, litres.
var red: float = 5.0 ## Litres of blood that are still "red cells' worth": falls only with bleeding.
var volume: float = 5.0 ## Litres in his vessels, red cells and whatever plasma or fluid has been added.
var drive: float = 0.2 ## Sympathetic drive, 0 to 1: how hard his body is compensating.
var heart: float = HEART_REST
var stroke: float = STROKE_REST
var output: float = 4.9 ## Cardiac output, litres a minute.
var mean: float = MAP_REST
var systolic: float = 120.0
var diastolic: float = 80.0
var breaths: float = 14.0
var alveolar: float = 100.0 ## Oxygen pressure in the lungs, mmHg.
var saturation: float = 0.98 ## Arterial haemoglobin saturation, 0 to 1.
var venous: float = 0.73 ## The same in the blood coming back.
var delivery: float = 1000.0 ## Oxygen reaching the body, mL a minute.
var exertion: float = 0.0 ## 0 lying still to 1 all out. The host sets it.
var debt: float = 0.0 ## Litres of oxygen his muscles are owed. This is what stamina should read.
var brain: float = 1.0 ## Oxygen reaching his brain against what it needs.
var injury: float = 0.0 ## Damage from too little oxygen to the brain and heart; 1 kills.

func _init(litres: float = 5.0) -> void:
	full = litres
	reset()

func reset() -> void:
	red = full
	volume = full
	drive = 0.2
	heart = HEART_REST
	stroke = STROKE_REST
	output = HEART_REST * STROKE_REST / 1000.0
	mean = MAP_REST
	systolic = 120.0
	diastolic = 80.0
	breaths = 14.0
	alveolar = 100.0
	saturation = 0.98
	venous = 0.73
	delivery = 1000.0
	exertion = 0.0
	debt = 0.0
	brain = 1.0
	injury = 0.0

## Haemoglobin, g per 100 mL: bleeding takes red cells and plasma together, and what flows back or is
## run in is only water, so the blood thins.
func haemoglobin() -> float:
	return HB_WHOLE * red / maxf(0.5, volume)

## Saturation at an oxygen pressure. Severinghaus 1979's fit to the human dissociation curve.
static func saturation_at(po2: float) -> float:
	if po2 <= 0.0:
		return 0.0
	return 1.0 / (23400.0 / (po2 * po2 * po2 + 150.0 * po2) + 1.0)

## Takes `litres` of blood out of him.
func bleed(litres: float) -> void:
	var out := minf(litres, volume - 0.3)
	if out <= 0.0:
		return
	red = maxf(0.0, red - out * red / volume)
	volume -= out

## Fluid with no red cells in it: plasma.
func infuse(litres: float) -> void:
	volume = minf(full, volume + litres)

## One step. `lungs` is how much of his lungs works (1 whole, 0 none), `pain` and `morphine` 0 to 1.
func step(dt: float, lungs: float, pain: float, morphine: float) -> void:
	# The pressure sensors and the sense of an emptying circulation drive the answer; pain adds to it
	var short := clampf(1.0 - volume / full, 0.0, 1.0)
	var call_for := clampf(0.2 + (MAP_REST - mean) / 40.0 + short * 1.6 + pain * 0.2 - morphine * 0.15, 0.0, 1.0)
	drive += (call_for - drive) * minf(1.0, dt / 8.0)
	# The heart: it pumps what comes back to it. Tightening the veins buys some filling, not for ever
	var empty_at := 0.40 - 0.10 * drive
	var filled := clampf((volume / full - empty_at) / (1.0 - 0.42), 0.0, 1.15)
	stroke = STROKE_REST * minf(1.15, pow(filled, 1.7))
	heart = HEART_REST + 85.0 * maxf(0.0, drive - 0.2) / 0.8 + exertion * 80.0 - morphine * 6.0
	# A nearly empty heart slows before it stops
	heart = lerpf(35.0, heart, clampf((volume / full - 0.42) / 0.12, 0.0, 1.0))
	heart *= clampf(brain * 2.5, 0.2, 1.0)
	output = heart * stroke / 1000.0
	var vessels := (0.94 + 0.31 * drive) * (1.0 - exertion * 0.25)
	var to := MAP_REST * output / (HEART_REST * STROKE_REST / 1000.0) * vessels
	mean += (to - mean) * minf(1.0, dt / 2.0)
	var swing := 40.0 * stroke / STROKE_REST
	systolic = maxf(0.0, mean + swing * 2.0 / 3.0 + 0.3 * (MAP_REST / 93.0 - 1.0))
	diastolic = maxf(0.0, mean - swing / 3.0)

	# Breathing: faster for want of oxygen, air, or blood, and for pain; morphine slows it
	var want := 14.0 + (1.0 - lungs) * 18.0 + short * 30.0 + pain * 8.0 + exertion * 22.0 + minf(12.0, debt * 6.0) - morphine * 6.0
	want *= clampf(brain * 2.5, 0.0, 1.0)
	breaths += (want - breaths) * minf(1.0, dt / 5.0)

	# Gas exchange. Damaged lung still has blood flowing past it that picks up nothing (shunt); what is
	# left is ventilated by the breathing that reaches it
	var demand := VO2_REST + exertion * (VO2_HARD - VO2_REST)
	var reach := clampf(breaths / 14.0, 0.0, 2.6) * clampf(lungs * 1.25, 0.0, 1.0) * (1.0 - morphine * 0.2)
	var co2 := 40.0 * (demand / VO2_REST) / maxf(0.15, reach * (1.0 + exertion * 3.0))
	var po2 := clampf(149.0 - co2 / 0.8, 0.0, 130.0)
	alveolar += (po2 - alveolar) * minf(1.0, dt / 12.0) # the lungs hold a store
	var shunt := clampf((1.0 - lungs) * 0.55 + 0.02, 0.0, 1.0)
	var carried := O2_PER_G * haemoglobin() * 10.0 # mL per litre of blood at full saturation
	var end := saturation_at(alveolar)
	var flow := maxf(0.3, output)
	var taken := minf(demand, delivery * 0.75)
	var back := clampf(saturation - taken / maxf(1.0, carried * flow), 0.05, 1.0)
	venous += (back - venous) * minf(1.0, dt / 10.0)
	var mixed := (1.0 - shunt) * end + shunt * venous
	saturation += (mixed - saturation) * minf(1.0, dt / 10.0)
	delivery = carried * saturation * output

	# What the muscles could not be given is owed, and paid back when there is some to spare
	var spare := delivery * 0.7 - demand
	if spare < 0.0:
		debt = minf(6.0, debt - spare * dt / 60000.0)
	else:
		debt = maxf(0.0, debt - minf(spare, 500.0) * dt / 60000.0)

	# The brain keeps its own blood flow while the mean pressure is above about 60 mmHg (autoregulation,
	# textbook figure) and loses it in proportion below
	var perfused := clampf(mean / 62.0, 0.0, 1.0)
	var oxygen := clampf(saturation * sqrt(haemoglobin() / HB_WHOLE) / 0.93, 0.0, 1.05)
	brain += (perfused * oxygen - brain) * minf(1.0, dt / 4.0)
	if brain < 0.32:
		injury += (0.32 - brain) * dt / 45.0
	elif mean < 40.0:
		injury += (40.0 - mean) * dt / 16000.0
	else:
		injury = maxf(0.0, injury - dt / 600.0)

	# Water moves back from the tissues into the vessels while they are short
	if short > 0.0 and volume < full:
		volume = minf(full, volume + PLASMA_BACK / 1000.0 * clampf(short * 4.0, 0.0, 1.0) * dt / 60.0)

## The mean pressure in the vessel a wound is in, against a resting artery: what drives blood out of it.
## `outside` is the pressure pressing on it from a dressing or packing, mmHg.
func push(kind: String, outside: float = 0.0) -> float:
	match kind:
		"artery": # an opening in a high-pressure vessel: flow goes with the root of the pressure across it
			return sqrt(maxf(0.0, mean - outside) / MAP_REST)
		"organ": # many small vessels: flow goes with the pressure itself
			return maxf(0.0, mean - outside) / MAP_REST
		_: # capillaries and small veins, about 30 mmHg in a whole man
			return maxf(0.0, 30.0 * mean / MAP_REST - outside) / 30.0

## How much of a whole man's strength his muscles can give now, 0 to 1: oxygen arriving, and what they
## are already owed.
func capacity() -> float:
	return clampf((delivery - 250.0) / 550.0, 0.0, 1.0) * clampf(1.0 - debt / 4.0, 0.2, 1.0) * clampf(brain * 1.6 - 0.45, 0.0, 1.0)

## What another system (stamina, say) may read.
func state() -> Dictionary:
	return {"saturation": saturation, "haemoglobin": haemoglobin(), "blood_litres": volume, "cardiac_output": output,
		"oxygen_delivery": delivery, "oxygen_debt": debt, "exertion": exertion, "capacity": capacity(), "brain_oxygen": brain}
