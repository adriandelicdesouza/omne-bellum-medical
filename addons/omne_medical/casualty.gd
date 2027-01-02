class_name MedCasualty
extends RefCounted
## One wounded man's record. The host feeds it what hit him, steps it, treats him and reads back his state.
## It knows nothing about the game around it. SPEC.md section 4; breath and drugs are step M2.
## Every number here is an assumption to be tuned by play, unless it says where it comes from.

enum { BASIC, STANDARD, ELABORATE } ## The game's `medical_realism_level`.
enum { FIT, HURT, DOWN, DEAD }
enum Kind { FLESH, LIMB_ARTERY, JUNCTION_ARTERY, TRUNK_ARTERY, INTERNAL }

## Shares of his blood by which the classes of blood loss are told (advanced trauma life support puts the
## worst, class IV, at over 40% lost). What actually happens to him comes from MedPhysiology.
const FAINT_BLOOD: float = 0.60
## Share of his blood a second that torn flesh loses at full pressure, and what a cut vessel adds. assumption:
## set so that an untreated cut thigh artery drops him in two to four minutes and kills in five to ten, and a
## torn aorta or heart in a minute or two. See docs/blood_loss.md.
const BLEED: Dictionary = {"head": 0.0006, "torso": 0.0009, "arm": 0.0004, "leg": 0.0006}
const ARTERY: Dictionary = {"neck": 0.0060, "groin": 0.0040, "upper_torso": 0.0110, "lower_torso": 0.0080,
	"thigh": 0.0028, "shin": 0.0010, "upper_arm": 0.0012, "forearm": 0.0006}
const TOURNIQUET_MMHG: float = 250.0 ## assumption: what a tied strap presses with.
const CLOTS_BELOW: float = 0.0012 ## A flow slower than this can clot by itself.
const CLOT_SEC: float = 300.0 ## assumption: how long a small wound takes to stop; half as long under a dressing.
const PART_BLEEDS: Dictionary = {"neck": 1.8, "lower_torso": 1.1, "groin": 1.3, "thigh_l": 1.2, "thigh_r": 1.2,
	"forearm_l": 0.8, "forearm_r": 0.8, "hand_l": 0.4, "hand_r": 0.4, "foot_l": 0.4, "foot_r": 0.4}
const SHOCK: Dictionary = {"head": 0.9, "torso": 0.55, "arm": 0.22, "leg": 0.32}
const CARE_SEC: Dictionary = {"bandage": 4.0, "tourniquet": 3.0, "pack": 10.0, "seal": 5.0, "morphine": 2.0, "plasma": 7.0, "decompress": 4.0, "compressions": 10.0}
const BREATH_LOSS: float = 0.008 ## A second, for each unsealed hole in a lung.
const BREATH_BACK: float = 0.02
const BREATH_DOWN: float = 0.3
const DOSE_APART_SEC: float = 180.0
const MEDIC_SHARE: float = 0.6

## Surgery (SPEC.md 6.3): what each kind of damage takes, in order. The spinal cord and dead brain are never repaired.
const REPAIRS: Dictionary = {
	"artery": ["clamp", "suture", "release"],
	"heart": ["suture", "stitch"],
	"bullet": ["cut_open", "draw_out", "stitch"],
	"liver_gut": ["cut_open", "pack_organ", "suture", "stitch"],
	"lung": ["drain", "suture", "stitch"],
	"bone": ["set_bone", "cast"],
	"flesh": ["clean", "stitch"],
}
## Organs inside the trunk that bleed where no dressing reaches.
const SOFT_ORGANS: Array[String] = ["liver", "gut", "spleen", "kidney", "stomach", "bladder"]
## assumption: how much faster than plain flesh each bleeds.
const ORGAN_BLEEDS: Dictionary = {"liver": 1.8, "spleen": 1.7, "kidney": 1.5, "lung": 1.4, "stomach": 1.1, "bladder": 1.0}
const STEP_SEC: Dictionary = {"clamp": 8.0, "suture": 40.0, "release": 5.0, "cut_open": 20.0, "draw_out": 25.0,
	"stitch": 20.0, "pack_organ": 30.0, "drain": 30.0, "set_bone": 25.0, "cast": 40.0, "clean": 10.0}
const WRONG_BLOOD: float = 0.02 ## What the wrong instrument costs him, in blood and in shock.
const WRONG_SHOCK: float = 0.1
const UNNUMBED_SHOCK: float = 0.15 ## Cutting a man who has had nothing for the pain.

var level: int = ELABORATE
var body: MedPhysiology ## His circulation and breathing.
## Share of his own red blood still in him, 1 for a whole man. Setting it sets his volume to match.
var blood: float:
	get:
		return body.red / body.full
	set(share):
		body.red = clampf(share, 0.0, 1.0) * body.full
		body.volume = body.red
var shock: float = 0.0
var pain: float = 0.0
var adrenaline: float = 0.0 ## Acute combat stress surge, 0 to 1: masks perceived pain under fire.
var suppressed: float = 0.0 ## External suppression / being shot at, 0 to 1.
var plegia: String = "" ## "", "para" (thoracic/lumbar cord severed), or "tetra" (cervical cord).
var alertness: float = 1.0 ## Continuous consciousness level (0..1) with asymmetric recovery lag.
var sedation: float = 0.0 ## Opioid/pharmacological CNS depression (0..1).
var airway_obstructed: bool = false ## Positional supine airway obstruction when obtunded/unresponsive.
var npa: bool = false ## Nasopharyngeal airway placed: relieves positional tongue obstruction.
var icp_bleed: float = 0.0 ## Progressive intracranial bleed rate raising ICP.
var drugs := MedPharmacology.new() ## Combat trauma pharmacology suite.
var dead: bool = false
var wounds: Array[Dictionary] = [] ## {part, deposit_j, depth, bone, cut, organs, exit, bleed, dressed, tied, packed, clamped, done}
var action: Dictionary = {} ## The treatment being given: {what, wound, left}.
var numbed: bool = false ## Anaesthetic for surgery.
var breath: float = 1.0
var morphine: float = 0.0 ## How much of a dose still works, 1 just after one.
var time: float = 0.0
var out_until: float = 0.0 ## Knocked senseless by a blow until this time.
var bruised_lung: float = 0.0 ## 0 to 1; takes his breath and heals slowly.
var events: Array = [] ## What happened since the host last looked: ["hit", part], ["hurt", how_much], ["done", what].

var _doses: Array[float] = []

var _rng := RandomNumberGenerator.new()

var tolerance: float = 0.0 ## This man against the usual one, -1 to 1: what blood loss he bears.

func _init(seed_value: int = 1) -> void:
	_rng.seed = seed_value
	tolerance = _rng.randf_range(-1.0, 1.0)
	body = MedPhysiology.new(5.0 + tolerance * 0.5) # about 70 mL a kilogram

func suppress(amount: float = 1.0) -> void:
	suppressed = maxf(suppressed, clampf(amount, 0.0, 1.0))
	adrenaline = maxf(adrenaline, clampf(0.35 + suppressed * 0.65, 0.0, 1.0))

func perceived_pain() -> float:
	return pain * (1.0 - maxf(morphine * 0.85, drugs.analgesia())) * (1.0 - adrenaline * 0.75)

func faint_blood() -> float:
	return FAINT_BLOOD - tolerance * 0.04

## The mean pressure in his arteries against a resting man's.
func pressure() -> float:
	return body.mean / MedPhysiology.MAP_REST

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
	if _soft(w):
		return Kind.INTERNAL
	return Kind.FLESH

static func _soft(w: Dictionary) -> bool:
	return (w["organs"] as Array).any(func(o: String) -> bool: return o in SOFT_ORGANS)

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
		var worst := 1.0
		for o in organs:
			worst = maxf(worst, float(ORGAN_BLEEDS.get(o, 1.0)))
		bleed *= worst
		if w.get("type", "") == "graze":
			bleed *= 0.3
		if w["cut"]:
			var limb: String = String(w["part"]).trim_suffix("_l").trim_suffix("_r")
			bleed += float(ARTERY.get(limb, 0.0008)) * _rng.randf_range(0.8, 1.2)
		if "heart" in organs:
			bleed += 0.010
		if w.get("vein", false):
			bleed += 0.0007
		w.merge({"bleed": bleed, "dressed": false, "tied": false, "packed": false, "clamped": false, "sealed": false, "done": [], "clot": 0.0, "lost": 0.0})
		wounds.append(w)
		events.append(["hit", w["part"], hard])
		shock += float(SHOCK[area]) * hard + (0.2 if w["bone"] else 0.0)
		pain = minf(1.0, pain + 0.4 * hard + (0.25 if w["bone"] else 0.0))
		adrenaline = minf(1.0, adrenaline + 0.55 * hard)
		# Only catastrophic brain destruction (> 40 J) or high-energy cervical spine kills instantly;
		# spinal cord hits cause plegia; heart, chest, and torso wounds keep beating and gushing blood.
		if ("brain" in organs and float(w["deposit_j"]) > 40.0) or ("spine" in organs and w["part"] == "neck" and float(w["deposit_j"]) > 120.0):
			_die()
		elif "spine" in organs and float(w["deposit_j"]) > 35.0:
			plegia = "tetra" if w["part"] == "neck" else ("para" if plegia.is_empty() else plegia)
		if not dead and "lung" in organs and not w.has("lung_side"):
			w["lung_side"] = String(w.get("side", "l" if wounds.size() % 2 == 0 else "r"))
		if not dead and ("brain" in organs or (area == "head" and float(w["deposit_j"]) > 80.0)):
			icp_bleed = minf(0.02, icp_bleed + 0.006)
		if not dead and "heart" in organs:
			body.heart_damage = minf(1.0, body.heart_damage + 0.30 * hard)
			body.tamponade = minf(1.0, body.tamponade + 0.15 * hard)

## A blow that does not break the skin: a fall, a club, blast debris, or a bullet that armour held.
## `energy_j` is what reaches the body. assumption: every threshold here, tuned by play.
func add_blunt(part: String, energy_j: float, from: String = "a blow") -> Dictionary:
	if dead or energy_j < 8.0:
		return {}
	var area := zone(part)
	var w := {"part": part, "blunt": true, "from": from, "deposit_j": energy_j, "depth": 0.0, "bone": false, "cut": false, "organs": [], "exit": true,
		"injuries": ["bruised"], "bleed": 0.0, "dressed": false, "tied": false, "packed": false, "clamped": false, "sealed": false, "done": [], "clot": 0.0, "lost": 0.0}
	var injuries: Array = w["injuries"]
	shock += minf(1.2, energy_j / 500.0) * (1.4 if area == "head" else 1.0)
	pain = minf(1.0, pain + energy_j / 300.0)
	adrenaline = minf(1.0, adrenaline + clampf(energy_j / 300.0, 0.15, 0.65))
	match area:
		"head":
			if energy_j >= 25.0:
				injuries.append("concussed")
				out_until = maxf(out_until, time + minf(90.0, energy_j * 0.3))
			if energy_j >= 90.0:
				injuries.append("skull cracked")
				w["bone"] = true
			if energy_j >= 180.0:
				injuries.append("bleeding inside the skull")
				w["bleed"] = 0.0015
				w["organs"].append("brain")
				icp_bleed = minf(0.02, icp_bleed + 0.008)
				out_until = time + 3600.0
		"torso":
			if energy_j >= 60.0:
				injuries.append("ribs cracked" if part == "upper_torso" else "muscle torn")
				w["bone"] = part == "upper_torso"
			if energy_j >= 110.0 and part == "upper_torso":
				injuries.append("lung bruised")
				bruised_lung = minf(1.0, bruised_lung + (energy_j - 80.0) / 400.0)
			if energy_j >= 180.0 and part != "upper_torso":
				var organ: String = ["liver", "spleen", "kidney"][_rng.randi() % 3]
				injuries.append("%s torn inside" % organ)
				w["organs"].append(organ)
				w["bleed"] = 0.002 + (energy_j - 180.0) / 60000.0
			if energy_j >= 450.0 and part == "upper_torso":
				injuries.append("heart bruised")
				shock += 0.4
				body.heart_damage = minf(1.0, body.heart_damage + clampf((energy_j - 400.0) / 1200.0, 0.15, 0.55))
				body.tamponade = minf(1.0, body.tamponade + clampf((energy_j - 500.0) / 2000.0, 0.0, 0.25))
				if _rng.randf() < (energy_j - 450.0) / 2500.0:
					# Commotio cordis: VF arrest rather than instant death
					body.arrested = true
					body.rhythm = MedPhysiology.Rhythm.VF
					body.heart = 0.0
					body.output = 0.0
		_:
			if energy_j >= 110.0:
				injuries.append("bone broken")
				w["bone"] = true
				# A closed fracture bleeds into the limb until it is full: a thigh can take a fifth of
				# his blood (ATLS teaching puts a broken femur at 1 to 1.5 litres of about 5)
				w["bleed"] = 0.0012 if part.begins_with("thigh") else 0.0004
				w["pool"] = 0.22 if part.begins_with("thigh") else 0.08
	wounds.append(w)
	events.append(["hit", part, clampf(energy_j / 300.0, 0.1, 1.0)])
	return w

## What sort of vessels a wound bleeds from, which sets how its flow goes with pressure.
static func vessel(w: Dictionary) -> String:
	if w["cut"] or "heart" in w["organs"]:
		return "artery"
	if _soft(w) or "lung" in w["organs"]:
		return "organ"
	return "capillary"

## What a wound loses now, as a share of his blood a second. `bleed` is what its opening lets through at a
## resting man's pressure; what is pressing on it and the pressure behind it set what comes out.
func flow(w: Dictionary) -> float:
	var k := kind(w)
	if w["clamped"] or repaired(w):
		return 0.0
	var rate: float = float(w["bleed"]) * (1.0 - float(w.get("clot", 0.0)))
	var outside := 0.0 # mmHg pressing on the opening
	if w["tied"] and zone(w["part"]) in ["arm", "leg"]: # a strap pulled far above his pressure shuts everything under it
		return rate * body.push(vessel(w), TOURNIQUET_MMHG)
	if w["packed"]:
		if k != Kind.TRUNK_ARTERY:
			return 0.0
		rate *= 0.25
	if w["dressed"]:
		if level == BASIC:
			return 0.0
		match k:
			Kind.FLESH: outside = 40.0 # more than the pressure in small vessels
			Kind.LIMB_ARTERY: # it slows it; it cannot shut an artery
				outside = 20.0
				rate *= 0.7
			Kind.INTERNAL: rate *= 0.6 # a dressing hardly reaches inside
			_:
				if level == STANDARD: # no packing at this level
					return 0.0
	if w.get("blunt", false): # into a closed space: what is torn inside
		return rate * body.push("organ")
	return rate * body.push(vessel(w), outside)

## The wound's opening as an area, mm2: from Bernoulli's orifice flow at a resting man's pressure.
func opening_mm2(w: Dictionary) -> float:
	var speed := sqrt(2.0 * MedPhysiology.MAP_REST * 133.3 / 1060.0) # m/s; 1060 kg/m3 is blood
	return float(w["bleed"]) * body.full / 1000.0 / (0.7 * speed) * 1.0e6

func bleeding() -> float:
	var sum := 0.0
	for w in wounds:
		sum += flow(w)
	return sum

## Coming upright after losing blood can drop him again. Returns whether it did. assumption: with more than
## this lost, his heart cannot keep his head supplied for a while.
func stood_up() -> bool:
	if body.volume >= body.full * 0.77:
		return false
	out_until = maxf(out_until, time + 15.0)
	return true

func condition() -> int:
	if dead:
		return DEAD
	if body.arrested or body.brain < 0.45 or shock > 1.0 or time < out_until:
		return DOWN
	return FIT if wounds.is_empty() else HURT

func step(dt: float) -> void:
	if dead:
		return
	var lost_art := 0.0
	var lost_org := 0.0
	var lost_ven := 0.0
	var heart_open := false
	for w in wounds:
		var out := flow(w)
		var v := vessel(w)
		match v:
			"artery": lost_art += out
			"organ": lost_org += out
			_: lost_ven += out
		if "heart" in w["organs"] and not repaired(w):
			heart_open = true
		w["lost"] = float(w.get("lost", 0.0)) + out * dt
		if w["tied"]:
			w["tq_time"] = float(w.get("tq_time", 0.0)) + dt
			if float(w["tq_time"]) > 300.0:
				pain = minf(1.0, pain + 0.004 * dt)
				body.lactate = minf(18.0, body.lactate + 0.004 * dt)
		# Small bleeds clot; lethal triad (hypothermia, acidosis, dilution) slows it; TXA speeds it
		if out > 0.0 and out < CLOTS_BELOW and not w["cut"]: # a cut artery does not stop by itself
			var slow := 3.0 if kind(w) == Kind.INTERNAL else 1.0 # nothing presses on an organ
			w["clot"] = minf(1.0, float(w.get("clot", 0.0)) + dt / (CLOT_SEC * slow) * (2.0 if w["dressed"] else 1.0) * coag_factor())
	var lost := lost_art + lost_org + lost_ven
	body.bleed(lost_art * body.full * dt, "artery")
	body.bleed(lost_org * body.full * dt, "organ")
	body.bleed(lost_ven * body.full * dt, "capillary")
	if heart_open:
		body.tamponade = minf(1.0, body.tamponade + 0.012 * body.push("artery") * dt)
	for w in wounds:
		if w.has("pool") and w["bleed"] > 0.0:
			w["pool"] = float(w["pool"]) - flow(w) * dt
			if w["pool"] <= 0.0:
				w["bleed"] = 0.0
	shock = maxf(0.0, shock - dt * 0.035)
	pain = maxf(0.12 * minf(3.0, wounds.size()) * (1.0 - maxf(morphine, drugs.analgesia())) if lost > 0.0 else 0.0, pain - dt * 0.008)
	if suppressed > 0.0:
		adrenaline = move_toward(adrenaline, minf(1.0, 0.35 + suppressed * 0.65), dt * 0.6)
		suppressed = maxf(0.0, suppressed - dt * 0.15)
	else:
		adrenaline = maxf(0.0, adrenaline - dt / 25.0)
	time += dt
	morphine = maxf(0.0, morphine - dt / 600.0)
	sedation = maxf(0.0, sedation - dt / 180.0)
	drugs.step(dt)
	if drugs.effect("naloxone") > 0.15:
		morphine = maxf(0.0, morphine - drugs.effect("naloxone") * dt * 0.25)
		sedation = maxf(0.0, sedation - drugs.effect("naloxone") * dt * 0.25)
		_doses.clear()
	body.epi = drugs.effect("epinephrine")
	body.atropine = drugs.effect("atropine")
	body.amiodarone = drugs.effect("amiodarone")
	body.ketamine = drugs.effect("ketamine")
	if icp_bleed > 0.0:
		body.icp = minf(1.0, body.icp + icp_bleed * dt)
	var holes_l := open_holes_side("l")
	var holes_r := open_holes_side("r")
	var holes := open_holes()
	if holes_l > 0:
		body.lung_l = maxf(0.1, body.lung_l - BREATH_LOSS * holes_l * dt)
		body.tension_l = minf(1.0, body.tension_l + 0.008 * holes_l * dt)
	if holes_r > 0:
		body.lung_r = maxf(0.1, body.lung_r - BREATH_LOSS * holes_r * dt)
		body.tension_r = minf(1.0, body.tension_r + 0.008 * holes_r * dt)
	if holes > 0:
		breath = maxf(0.0, breath - BREATH_LOSS * holes * dt)
	elif airway_obstructed and not npa:
		breath = maxf(0.15, breath - 0.035 * dt)
	else:
		breath = minf(1.0, breath + BREATH_BACK * dt)
	bruised_lung = maxf(0.0, bruised_lung - dt / 900.0)
	breath = minf(breath, 1.0 - bruised_lung * 0.55)
	body.adrenaline = adrenaline
	body.compressing = not action.is_empty() and action.get("what", "") == "compressions"
	var eff_opioid := clampf(maxf(morphine, drugs.opioid_load()), 0.0, 1.0)
	var left := dt
	while left > 0.0: # short steps, so that a long one does not overshoot
		var piece := minf(0.25, left)
		body.step(piece, breath, pain, eff_opioid)
		left -= piece
	var target_alert := clampf(body.brain - sedation * 0.45 - drugs.resp_depression() * 0.35 - drugs.effect("ketamine") * 0.15, 0.0, 1.0)
	if body.arrested or time < out_until:
		target_alert = minf(target_alert, 0.25)
	var alert_tau := 2.5 if target_alert < alertness else 8.0
	alertness += (target_alert - alertness) * minf(1.0, dt / alert_tau)
	if body.injury >= 1.0:
		_die()
		return
	if not action.is_empty():
		if action.get("what", "") == "compressions" and not body.arrested:
			action = {}
			events.append(["done", "rosc"])
			return
		action["left"] = float(action["left"]) - dt
		if float(action["left"]) <= 0.0:
			_finish()

## Coagulation multiplier from temperature, pH, hemodilution, and TXA (lethal triad).
func coag_factor() -> float:
	var hypotherm := 1.0 - maxf(0.0, 36.5 - body.temp_c) * 0.18
	var acidosis := 1.0 - maxf(0.0, 7.30 - body.ph) * 1.8
	var dilution := clampf(body.volume / body.full, 0.4, 1.0)
	var txa_boost := 1.8 if drugs.effect("txa") > 0.15 else 1.0
	return clampf(hypotherm * acidosis * dilution * txa_boost, 0.15, 2.0)

## Holes in his lungs that let air in: neither sealed nor repaired.
func open_holes() -> int:
	return wounds.filter(func(w: Dictionary) -> bool: return ("lung" in w["organs"] or "airway" in w["organs"]) and not w["sealed"] and not repaired(w)).size()

func open_holes_side(side: String) -> int:
	return wounds.filter(func(w: Dictionary) -> bool:
		return "lung" in w["organs"] and not w["sealed"] and not repaired(w) and String(w.get("lung_side", "l")) == side).size()

func give_drug(id: String, dose: float = 1.0) -> String:
	if dead:
		return "Casualty is dead."
	if id == "morphine":
		_dose()
		return "Gave Morphine."
	drugs.give(id, dose)
	if id in ["ketamine", "fentanyl"]:
		pain *= 0.25
	if id == "fentanyl" and drugs.opioid_load() > 1.05:
		sedation = minf(1.0, sedation + 0.45)
	return "Gave %s." % String(MedPharmacology.SPECS.get(id, {}).get("name", id))

func release_tourniquet(w: Dictionary) -> String:
	if not w.get("tied", false):
		return "No tourniquet on this wound."
	var dur := float(w.get("tq_time", 0.0))
	w["tied"] = false
	w["tq_time"] = 0.0
	if dur > 120.0:
		# Reperfusion washout: transient lactate & hypotension dip
		var wash := clampf((dur - 120.0) / 300.0, 0.1, 1.0)
		body.lactate = minf(18.0, body.lactate + wash * 2.5)
		body.mean = maxf(25.0, body.mean - wash * 14.0)
		return "Tourniquet released (reperfusion washout)."
	return "Tourniquet released."

func check_avpu(vitals: MedVitals) -> String:
	var m := MedVitals.mind_of(self, vitals.mind)
	match m:
		MedVitals.Mind.DEAD:
			return "AVPU: Dead — no pulse, no response."
		MedVitals.Mind.UNRESPONSIVE:
			return "AVPU: U (Unresponsive) — no reaction to sternal rub."
		MedVitals.Mind.PAIN_ONLY:
			events.append(["hurt", 0.7])
			return "AVPU: P (Pain) — groans and winces on sternal rub."
		MedVitals.Mind.CONFUSED:
			return "AVPU: V (Confused) — \"%s\"" % vitals.words(self)
		_:
			return "AVPU: A (Alert) — responds clearly."

func _finish() -> void:
	var w: Dictionary = action["wound"]
	var what: String = action["what"]
	action = {}
	events.append(["done", what])
	match what:
		"seal": w["sealed"] = true
		"plasma": body.infuse(1.0) # a litre: volume back, but it carries no oxygen
		"morphine": _dose()
		"bandage": w["dressed"] = true
		"tourniquet": w["tied"] = true
		"pack": w["packed"] = true
		"decompress":
			body.tamponade = maxf(0.0, body.tamponade - 0.85)
			body.tension_l = 0.0
			body.tension_r = 0.0
		"compressions":
			body.compressing = false
		_:
			(w["done"] as Array).append(what)
			if what == "clamp":
				w["clamped"] = true
			elif what == "release":
				w["clamped"] = false
			if repaired(w): # whatever held it in the field comes off
				w["tied"] = false

## A second dose too soon depresses breathing and consciousness, and a third kills.
func _dose() -> void:
	_doses = _doses.filter(func(t: float) -> bool: return time - t < DOSE_APART_SEC)
	_doses.append(time)
	drugs.give("morphine", 1.0)
	morphine = 1.0
	pain = 0.0
	shock *= 0.35
	if _doses.size() == 2:
		breath = maxf(0.05, breath - 0.3)
		sedation = minf(1.0, sedation + 0.75)
	elif _doses.size() >= 3:
		_die()

## The repairs a wound needs, one after another: the artery first, then what else was struck.
static func repair_steps(w: Dictionary) -> Array:
	var names: Array = []
	if w["cut"]:
		names.append("artery")
	if "heart" in w["organs"]:
		names.append("heart")
	if _soft(w):
		names.append("liver_gut")
	if "lung" in w["organs"]:
		names.append("lung")
	if not w["exit"]:
		names.append("bullet")
	if w["bone"] and not (w.get("blunt", false) and w["part"] == "upper_torso"): # ribs are left to knit
		names.append("bone")
	if names.is_empty() and not w.get("blunt", false):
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
## and up to 1 for the worst, adding shock/pain without deducting blood broadly.
func perform(what: String, w: Dictionary, botched: float = 0.0) -> String:
	var why := _ready_for(what, w)
	if why.is_empty():
		action = {"what": what, "wound": w}
		if botched > 0.0:
			hurt(botched)
		_finish()
	return why

## Rough handling: a slip of the knife, a clamp on the wrong thing. Causes shock/pain, and only
## increases bleeding locally on `on` if a vascular/open wound is nicked.
func hurt(how_much: float, on: Dictionary = {}) -> void:
	if how_much <= 0.0:
		return
	shock += WRONG_SHOCK * how_much
	if not numbed:
		pain = minf(1.0, pain + 0.08 * how_much)
	if not on.is_empty() and not on.get("clamped", false) and not repaired(on):
		on["bleed"] = float(on.get("bleed", 0.0)) + 0.0003 * how_much
		on["clot"] = maxf(0.0, float(on.get("clot", 0.0)) - 0.25 * how_much)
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
	if repaired(w) or w.get("blunt", false):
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

## Starts a treatment. Returns why not, or "" when it has begun. Only a medic can pack, give plasma, or decompress.
func treat(what: String, medic: bool = false, on: Dictionary = {}) -> String:
	if dead:
		return "He is dead."
	if not action.is_empty():
		return "Already treating him."
	if what in ["pack", "plasma", "decompress"] and not medic:
		if what == "pack":
			return "Only a medic can pack a wound."
		return "Only a medic can give plasma." if what == "plasma" else "Only a medic can decompress the chest."
	if what == "decompress":
		if body.tamponade <= 0.1 and body.tension <= 0.1 and open_holes() == 0:
			return "No chest pressure to relieve."
		action = {"what": what, "wound": {}, "left": float(CARE_SEC[what]) * MEDIC_SHARE}
		return ""
	if what == "compressions":
		if not body.arrested:
			return "His heart is still beating."
		action = {"what": what, "wound": {}, "left": float(CARE_SEC[what])}
		return ""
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
	out_until = 0.0
	bruised_lung = 0.0
	_doses.clear()
	events.clear()
	body.reset()
	shock = 0.0
	pain = 0.0
	adrenaline = 0.0
	suppressed = 0.0
	plegia = ""
	alertness = 1.0
	sedation = 0.0
	airway_obstructed = false
	npa = false
	icp_bleed = 0.0
	drugs.reset()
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
		if w.get("blunt", false):
			var part_name: String = names.get(w["part"], w["part"])
			found.append_array(PackedStringArray(w["injuries"]))
			if repaired(w) and not repair_steps(w).is_empty():
				found.append("repaired")
			lines.append("%s: %s (blunt, %d J, %s)" % [part_name.capitalize(), ", ".join(found), roundi(w["deposit_j"]), w["from"]])
			continue
		if w.get("type", "") == "graze":
			found.append("torn furrow")
		if w.get("vein", false):
			found.append("vein cut")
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
		found.append("not bleeding" if rate <= 0.0 else ("seeping" if rate < 0.0008 else ("bleeding" if rate < 0.0025 else "bleeding hard")))
		var part: String = names.get(w["part"], w["part"])
		lines.append("%s: %s" % [part.capitalize(), ", ".join(found)])
	return lines

func _die() -> void:
	events.append(["died"])
	dead = true
	action = {}
