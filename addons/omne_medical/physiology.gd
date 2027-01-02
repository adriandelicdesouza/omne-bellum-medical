class_name MedPhysiology
extends RefCounted
## His circulation and breathing, simulated: blood as litres of red cells and plasma across arterial,
## venous and microvascular compartments, a heart and vessels that answer a falling pressure, lungs
## that load the blood with oxygen, and tissues that use it. Heart rate, rhythm, pressure, saturation
## and how awake he is all come out of this one state; none has a curve of its own. A small lumped
## model, tuned so blood loss runs roughly as trauma teaching describes it. Every constant is an
## assumption unless its comment gives a source; see docs/physiology.md.

enum Rhythm { SINUS, TACHY, BRADY, VT, VF, PEA, ASYSTOLE }

const HB_WHOLE: float = 15.0 ## g of haemoglobin in 100 mL of a man's blood.
const O2_PER_G: float = 1.34 ## mL of oxygen a gram of haemoglobin carries (Huefner's figure).
const MAP_REST: float = 93.0 ## Mean arterial pressure at rest, mmHg (120 over 80).
const HEART_REST: float = 70.0
const STROKE_REST: float = 70.0 ## mL a beat, about 5 L a minute at rest.
const VO2_REST: float = 250.0 ## mL of oxygen a minute, lying still.
const VO2_HARD: float = 2500.0 ## The same at all-out effort.
const PLASMA_BACK: float = 10.0 ## mL a minute that moves into the vessels from his tissues while he is short.
const ART_SHARE: float = 0.15 ## Resting share of blood volume in systemic arteries.
const VEN_SHARE: float = 0.70 ## Resting share in systemic veins.
const MICRO_SHARE: float = 0.15 ## Resting share in capillaries and organ beds.

var full: float = 5.0 ## His whole blood volume, litres.
var red: float = 5.0 ## Litres of blood that are still "red cells' worth": falls only with bleeding.
var arterial: float = 0.75 ## Litres in systemic arteries.
var venous: float = 3.50 ## Litres in systemic veins.
var micro: float = 0.75 ## Litres in capillaries and organ beds.
## Total litres in his vessels across all three compartments.
var volume: float:
	get:
		return arterial + venous + micro
	set(v):
		var clamped := maxf(0.0, v)
		var cur := arterial + venous + micro
		if cur > 0.001:
			var ratio := clamped / cur
			arterial *= ratio
			venous *= ratio
			micro *= ratio
		else:
			arterial = clamped * ART_SHARE
			venous = clamped * VEN_SHARE
			micro = clamped * MICRO_SHARE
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
var venous_o2: float = 0.73 ## Saturation in the blood coming back.
var delivery: float = 1000.0 ## Oxygen reaching the body, mL a minute.
var exertion: float = 0.0 ## 0 lying still to 1 all out. The host sets it.
var adrenaline: float = 0.0 ## Combat adrenaline surge, 0 to 1; raises heart rate and drive.
var debt: float = 0.0 ## Litres of oxygen his muscles are owed. This is what stamina should read.
var brain: float = 1.0 ## Oxygen reaching his brain against what it needs.
var injury: float = 0.0 ## Damage from too little oxygen to the brain and heart; 1 kills.
var heart_damage: float = 0.0 ## Direct or ischemic myocardial damage, 0 to 1; lowers contractility.
var tamponade: float = 0.0 ## Pericardial pressure/blood around the heart, 0 to 1; blocks filling.
var lung_l: float = 1.0 ## Left lung integrity, 0 to 1.
var lung_r: float = 1.0 ## Right lung integrity, 0 to 1.
var tension_l: float = 0.0 ## Left tension pneumothorax pressure, 0 to 1.
var tension_r: float = 0.0 ## Right tension pneumothorax pressure, 0 to 1.
## Peak intrathoracic tension pneumothorax pressure, 0 to 1; blocks venous return.
var tension: float:
	get: return maxf(tension_l, tension_r)
	set(v):
		var c := clampf(v, 0.0, 1.0)
		tension_l = c
		tension_r = c
var paco2: float = 40.0 ## Arterial CO2, mmHg.
var lactate: float = 1.0 ## Serum lactate, mmol/L.
var ph: float = 7.40 ## Arterial pH.
var temp_c: float = 37.0 ## Core body temperature, C.
var fio2: float = 0.21 ## Inspired oxygen fraction (0.21 room air .. 1.0).
var icp: float = 0.0 ## Intracranial pressure surge above baseline, 0 to 1.
var epi: float = 0.0 ## Active epinephrine effect (0..1.5), set by MedCasualty.
var atropine: float = 0.0 ## Active atropine effect (0..1.5), set by MedCasualty.
var amiodarone: float = 0.0 ## Active amiodarone effect (0..1.5), set by MedCasualty.
var ketamine: float = 0.0 ## Active ketamine effect (0..1.5), set by MedCasualty.
var arrested: bool = false ## True when spontaneous circulation has stopped (may be bridged by CPR).
var compressing: bool = false ## True while chest compressions are actively being given.
var cpr_time: float = 0.0 ## Seconds of continuous effective compressions.
var rhythm: Rhythm = Rhythm.SINUS

func _init(litres: float = 5.0) -> void:
	full = litres
	reset()

func reset() -> void:
	red = full
	arterial = full * ART_SHARE
	venous = full * VEN_SHARE
	micro = full * MICRO_SHARE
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
	venous_o2 = 0.73
	delivery = 1000.0
	exertion = 0.0
	adrenaline = 0.0
	debt = 0.0
	brain = 1.0
	injury = 0.0
	heart_damage = 0.0
	tamponade = 0.0
	lung_l = 1.0
	lung_r = 1.0
	tension_l = 0.0
	tension_r = 0.0
	paco2 = 40.0
	lactate = 1.0
	ph = 7.40
	temp_c = 37.0
	fio2 = 0.21
	icp = 0.0
	epi = 0.0
	atropine = 0.0
	amiodarone = 0.0
	ketamine = 0.0
	arrested = false
	compressing = false
	cpr_time = 0.0
	rhythm = Rhythm.SINUS

## Haemoglobin, g per 100 mL: bleeding takes red cells and plasma together, and what flows back or is
## run in is only water, so the blood thins.
func haemoglobin() -> float:
	return HB_WHOLE * red / maxf(0.5, volume)

## Saturation at an oxygen pressure. Severinghaus 1979's fit to the human dissociation curve.
static func saturation_at(po2: float) -> float:
	if po2 <= 0.0:
		return 0.0
	return 1.0 / (23400.0 / (po2 * po2 * po2 + 150.0 * po2) + 1.0)

## Takes `litres` of blood out of him, from the vascular compartment of `kind`.
func bleed(litres: float, kind: String = "artery") -> void:
	var total := volume
	var out := minf(litres, total - 0.3)
	if out <= 0.0:
		return
	red = maxf(0.0, red - out * red / total)
	var left := out
	match kind:
		"artery":
			var take := minf(left, maxf(0.0, arterial - 0.05))
			arterial -= take
			left -= take
		"organ":
			var take := minf(left, maxf(0.0, micro - 0.05))
			micro -= take
			left -= take
		_:
			var take := minf(left, maxf(0.0, venous - 0.1))
			venous -= take
			left -= take
	if left > 0.0:
		var take_v := minf(left, maxf(0.0, venous - 0.1))
		venous -= take_v
		left -= take_v
	if left > 0.0:
		var take_m := minf(left, maxf(0.0, micro - 0.02))
		micro -= take_m
		left -= take_m
	if left > 0.0:
		arterial = maxf(0.02, arterial - left)

## Fluid with no red cells in it: plasma, infused into the venous compartment.
func infuse(litres: float) -> void:
	var room := maxf(0.0, full - volume)
	venous += minf(room, litres)

## Whole blood / packed RBCs: restores both venous volume and oxygen-carrying red cells.
func infuse_whole_blood(litres: float) -> void:
	var room := maxf(0.0, full - volume)
	var add := minf(room, litres)
	venous += add
	red = minf(full, red + add)

## Delivers a defibrillation shock. Effective for shockable rhythms (VF / VT).
func defib() -> String:
	if rhythm != Rhythm.VF and rhythm != Rhythm.VT:
		return "Shock not advised (non-shockable rhythm)."
	var total := volume
	if total / full < 0.38 or tamponade >= 0.72 or tension >= 0.72 or heart_damage >= 0.88:
		return "Shock delivered — refractory (fix volume/pressure first)."
	var amio_bonus := amiodarone * 0.25
	var epi_bonus := epi * 0.15
	var acid_pen := clampf((7.25 - ph) * 0.5, 0.0, 0.3)
	var chance := clampf(0.75 + amio_bonus + epi_bonus - acid_pen - heart_damage * 0.35, 0.25, 0.98)
	if randf() <= chance or amiodarone > 0.3 or not arrested:
		arrested = false
		cpr_time = 0.0
		rhythm = Rhythm.TACHY
		heart = 115.0
		stroke = STROKE_REST * 0.65 * clampf(1.0 - heart_damage * 0.65, 0.2, 1.0)
		output = heart * stroke / 1000.0
		brain = maxf(brain, 0.35)
		return "Shock delivered — converted to sinus/tachy!"
	return "Shock delivered — remained in VF/VT."

## One step. `lungs` is how much of his lungs works (1 whole, 0 none), `pain` and `morphine` 0 to 1.
func step(dt: float, lungs: float, pain: float, morphine: float) -> void:
	var total := volume
	# The pressure sensors and the sense of an emptying circulation drive the answer; pain and epi add to it
	var short := clampf(1.0 - total / full, 0.0, 1.0)
	var call_for := clampf(0.2 + (MAP_REST - mean) / 40.0 + short * 1.6 + pain * 0.2 + adrenaline * 0.35 + epi * 0.45 + ketamine * 0.15 + (tamponade + tension) * 0.35 - morphine * 0.15, 0.0, 1.0)
	drive += (call_for - drive) * minf(1.0, dt / 8.0)

	# Venous return & filling: tightening the veins buys some filling, tamponade and tension block it
	var ven_share := venous / maxf(0.1, full * VEN_SHARE)
	var empty_at := 0.40 - 0.10 * drive
	var filled := clampf((ven_share - empty_at) / (1.0 - 0.42), 0.0, 1.15)
	var chest_block := clampf(1.0 - tamponade * 0.72 - tension * 0.45 - (tension_l + tension_r) * 0.23, 0.05, 1.0)
	filled *= chest_block

	var acid_dep := clampf((7.30 - ph) * 1.4, 0.0, 0.45)
	var contractility := clampf(1.0 - heart_damage * 0.65 - acid_dep + epi * 0.20, 0.2, 1.15)
	var mech_output := 0.0
	if not arrested:
		stroke = STROKE_REST * minf(1.15, pow(filled, 1.7)) * contractility
		heart = HEART_REST + 85.0 * maxf(0.0, drive - 0.2) / 0.8 + exertion * 80.0 - morphine * 6.0 + (tamponade + tension) * 18.0 + epi * 28.0 + atropine * 32.0
		# A nearly empty heart slows before it stops; Cushing reflex slows HR on high ICP
		heart = lerpf(35.0, heart, clampf((total / full - 0.42) / 0.12, 0.0, 1.0))
		heart *= clampf(brain * 2.5, 0.2, 1.0)
		if icp > 0.45:
			heart *= clampf(1.0 - (icp - 0.45) * 0.85, 0.45, 1.0)
		var vt_thresh := 0.45 + amiodarone * 0.22
		if heart_damage >= vt_thresh or (heart_damage >= 0.25 + amiodarone * 0.15 and brain < 0.55):
			rhythm = Rhythm.VT
			heart = maxf(heart, 165.0)
			stroke *= 0.65
		elif heart > 100.0:
			rhythm = Rhythm.TACHY
		elif heart < 50.0:
			rhythm = Rhythm.BRADY
		else:
			rhythm = Rhythm.SINUS
		output = heart * stroke / 1000.0
		mech_output = output
		# Arrest triggers: severe hypoxia, exsanguination, obstructive shock, or extreme myocardial damage
		if brain < 0.20 or total / full < 0.40 or mean < 24.0 or tamponade >= 0.88 or tension >= 0.88 or heart_damage >= 0.92:
			arrested = true
			cpr_time = 0.0
			if tamponade >= 0.72 or tension >= 0.72 or total / full < 0.40:
				rhythm = Rhythm.PEA
				heart = 38.0
			elif heart_damage >= 0.45 or brain < 0.25:
				rhythm = Rhythm.VF
				heart = 0.0
			else:
				rhythm = Rhythm.ASYSTOLE
				heart = 0.0
			output = 0.0
			stroke = 0.0
			mech_output = 0.0
	else:
		if compressing:
			cpr_time += dt
			# Compressions generate ~28% of resting cardiac output, scaled by available volume, tamponade, and epi
			mech_output = (1.40 + epi * 0.35) * clampf(total / full, 0.35, 1.0) * clampf(1.0 - tamponade * 0.55, 0.2, 1.0)
			output = mech_output
			stroke = 20.0
			if rhythm == Rhythm.ASYSTOLE:
				heart = 100.0
			# ROSC if reversible causes are controlled and brain is perfused
			if cpr_time >= 5.0 and total / full >= 0.48 and tamponade < 0.65 and tension < 0.65 and heart_damage < 0.85 and injury < 0.85 and lungs > 0.35:
				arrested = false
				cpr_time = 0.0
				rhythm = Rhythm.TACHY
				heart = 115.0
				stroke = STROKE_REST * 0.65 * contractility
				output = heart * stroke / 1000.0
				mech_output = output
				brain = maxf(brain, 0.35)
		else:
			cpr_time = 0.0
			output = 0.0
			stroke = 0.0
			mech_output = 0.0
			if injury > 0.70 and rhythm != Rhythm.ASYSTOLE:
				rhythm = Rhythm.ASYSTOLE
			heart = 38.0 if rhythm == Rhythm.PEA else 0.0

	# Compartment flow: heart pumps venous -> arterial; arterial runs off through micro -> venous
	var vessels := (0.94 + 0.31 * drive + epi * 0.35) * (1.0 - exertion * 0.25)
	var rest_out := HEART_REST * STROKE_REST / 1000.0
	var p_art := MAP_REST * clampf(arterial / maxf(0.05, full * ART_SHARE), 0.0, 2.2)
	var p_ven := 8.0 * clampf(venous / maxf(0.1, full * VEN_SHARE), 0.0, 2.0) + (tamponade + tension) * 14.0
	var q_pump := minf(mech_output / 60.0, maxf(0.0, venous - 0.1) * 0.5 / maxf(0.001, dt))
	var q_sys := clampf((p_art - p_ven) / maxf(0.25, vessels) * (rest_out / (MAP_REST - 8.0)) / 60.0, 0.0, maxf(0.0, arterial - 0.02) * 0.5 / maxf(0.001, dt))
	var q_cap := clampf((micro / maxf(0.05, full * MICRO_SHARE)) * (rest_out / 60.0), 0.0, maxf(0.0, micro - 0.02) * 0.5 / maxf(0.001, dt))
	arterial += (q_pump - q_sys) * dt
	micro += (q_sys - q_cap) * dt
	venous += (q_cap - q_pump) * dt

	var target_mean := MAP_REST * clampf(arterial / maxf(0.05, full * ART_SHARE), 0.0, 2.2) + epi * 14.0
	if icp > 0.45 and not arrested:
		target_mean += (icp - 0.45) * 65.0 # Cushing reflex hypertension
	if arrested and not compressing:
		target_mean = maxf(8.0, p_art * 0.65)
	mean += (target_mean - mean) * minf(1.0, dt / 1.5)
	var swing := 40.0 * stroke / STROKE_REST
	if arrested and not compressing:
		swing = 0.0
	elif arrested and compressing:
		swing = 32.0
	elif tamponade > 0.2:
		swing *= clampf(1.0 - tamponade * 0.6, 0.25, 1.0) # narrow pulse pressure in tamponade
	systolic = maxf(0.0, mean + swing * 2.0 / 3.0 + 0.3 * (MAP_REST / 93.0 - 1.0))
	diastolic = maxf(0.0, mean - swing / 3.0)

	# Breathing: bilateral lung integrity + tension; faster for want of oxygen, air, or blood, and for pain; morphine slows it
	var eff_l := clampf(minf(lungs, lung_l) * (1.0 - tension_l * 0.75), 0.0, 1.0)
	var eff_r := clampf(minf(lungs, lung_r) * (1.0 - tension_r * 0.75), 0.0, 1.0)
	var eff_lungs := 0.5 * (eff_l + eff_r)
	var want := 14.0 + (1.0 - eff_lungs) * 18.0 + short * 30.0 + pain * 8.0 + exertion * 22.0 + minf(12.0, debt * 6.0) + clampf((paco2 - 42.0) * 0.25, 0.0, 14.0) - morphine * 6.0
	want *= 0.0 if arrested else clampf(brain * 2.5, 0.0, 1.0)
	breaths += (want - breaths) * minf(1.0, dt / 5.0)

	# Gas exchange. Damaged or collapsed lung still has blood flowing past it that picks up nothing (shunt)
	var demand := VO2_REST + exertion * (VO2_HARD - VO2_REST)
	var reach := clampf(breaths / 14.0, 0.0, 2.6) * clampf(eff_lungs * 1.25, 0.0, 1.0) * (1.0 - morphine * 0.2)
	if arrested and compressing:
		reach = maxf(reach, 0.35) # passive ventilation during compressions
	var co2 := 40.0 * (demand / VO2_REST) / maxf(0.15, reach * (1.0 + exertion * 3.0))
	paco2 += (clampf(co2, 18.0, 110.0) - paco2) * minf(1.0, dt / 10.0)
	var pio2 := maxf(0.0, fio2 * 713.0)
	var po2 := clampf(pio2 - co2 / 0.8, 0.0, 650.0)
	alveolar += (po2 - alveolar) * minf(1.0, dt / 12.0) # the lungs hold a store
	var shunt := clampf((1.0 - eff_lungs) * 0.55 + 0.02, 0.0, 1.0)
	var carried := O2_PER_G * haemoglobin() * 10.0 # mL per litre of blood at full saturation
	var end := saturation_at(alveolar)
	var flow := maxf(0.3, mech_output)
	var taken := minf(demand, delivery * 0.75)
	var back := clampf(saturation - taken / maxf(1.0, carried * flow), 0.05, 1.0)
	venous_o2 += (back - venous_o2) * minf(1.0, dt / 10.0)
	var mixed := (1.0 - shunt) * end + shunt * venous_o2
	saturation += (mixed - saturation) * minf(1.0, dt / 10.0)
	delivery = carried * saturation * mech_output

	# What the muscles could not be given is owed, and paid back when there is some to spare
	var spare := delivery * 0.7 - demand
	if spare < 0.0:
		debt = minf(6.0, debt - spare * dt / 60000.0)
		lactate = minf(18.0, lactate + (-spare / 250.0) * dt * 0.045)
	else:
		debt = maxf(0.0, debt - minf(spare, 500.0) * dt / 60000.0)
		lactate = maxf(1.0, lactate - dt * 0.012)
	ph = clampf(7.40 - 0.008 * (paco2 - 40.0) - 0.035 * maxf(0.0, lactate - 1.5), 6.80, 7.60)
	# Core temperature cools during shock/hypoperfusion and rewarms when perfused
	var target_temp := 37.0 - clampf(short * 3.5 + maxf(0.0, 65.0 - mean) / 25.0, 0.0, 4.0)
	temp_c += (target_temp - temp_c) * minf(1.0, dt / (240.0 if target_temp < temp_c else 360.0))

	# The brain keeps its own blood flow while CPP (MAP - ICP) is above ~60 mmHg (autoregulation)
	var cpp := maxf(0.0, mean - icp * 55.0)
	var perfused := clampf(cpp / 62.0, 0.0, 1.0)
	var oxygen := clampf(saturation * sqrt(haemoglobin() / HB_WHOLE) / 0.93, 0.0, 1.05)
	brain += (perfused * oxygen - brain) * minf(1.0, dt / 4.0)
	if brain < 0.32:
		injury += (0.32 - brain) * dt / 45.0
	elif mean < 40.0:
		injury += (40.0 - mean) * dt / 16000.0
	else:
		injury = maxf(0.0, injury - dt / 600.0)
	# Myocardial ischemia worsens heart damage if severely hypotensive or hypoxic
	if mean < 45.0 or saturation < 0.65:
		heart_damage = minf(1.0, heart_damage + dt / 240.0)

	# Water moves back from the tissues into the venous compartment while they are short
	if short > 0.0 and volume < full:
		var back_l := minf(full - volume, PLASMA_BACK / 1000.0 * clampf(short * 4.0, 0.0, 1.0) * dt / 60.0)
		venous += back_l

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
	if arrested:
		return 0.0
	return clampf((delivery - 250.0) / 550.0, 0.0, 1.0) * clampf(1.0 - debt / 4.0, 0.2, 1.0) * clampf(brain * 1.6 - 0.45, 0.0, 1.0)

## What another system (stamina, say) may read.
func state() -> Dictionary:
	return {"saturation": saturation, "haemoglobin": haemoglobin(), "blood_litres": volume,
		"arterial_litres": arterial, "venous_litres": venous, "micro_litres": micro,
		"cardiac_output": output, "oxygen_delivery": delivery, "oxygen_debt": debt,
		"exertion": exertion, "adrenaline": adrenaline, "capacity": capacity(), "brain_oxygen": brain,
		"heart_damage": heart_damage, "tamponade": tamponade, "tension": tension,
		"tension_l": tension_l, "tension_r": tension_r, "lung_l": lung_l, "lung_r": lung_r,
		"paco2": paco2, "lactate": lactate, "ph": ph, "temp_c": temp_c, "fio2": fio2, "icp": icp,
		"arrested": arrested, "rhythm": rhythm}
