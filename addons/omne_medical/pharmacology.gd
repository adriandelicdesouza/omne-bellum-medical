class_name MedPharmacology
extends RefCounted
## Combat trauma pharmacology & resuscitation suite (1-compartment onset + decay, 0..1 active effect):
## - Analgesics / Sedatives: morphine, fentanyl, ketamine
## - Antagonist: naloxone (reverses opioids)
## - Hemostatic: txa (tranexamic acid)
## - Vasopressor / ACLS: epinephrine, atropine, amiodarone

const SPECS: Dictionary = {
	"morphine": {"name": "Morphine", "onset": 18.0, "half_life": 360.0},
	"fentanyl": {"name": "Fentanyl", "onset": 6.0, "half_life": 150.0},
	"ketamine": {"name": "Ketamine", "onset": 8.0, "half_life": 240.0},
	"naloxone": {"name": "Naloxone", "onset": 5.0, "half_life": 180.0},
	"txa": {"name": "TXA", "onset": 12.0, "half_life": 600.0},
	"epinephrine": {"name": "Epinephrine", "onset": 4.0, "half_life": 90.0},
	"atropine": {"name": "Atropine", "onset": 6.0, "half_life": 240.0},
	"amiodarone": {"name": "Amiodarone", "onset": 12.0, "half_life": 480.0},
}

var pending: Dictionary = {} ## Drug id -> unabsorbed dose (0..1+)
var level: Dictionary = {} ## Drug id -> active plasma/effect concentration (0..1.5)

func _init() -> void:
	reset()

func reset() -> void:
	pending.clear()
	level.clear()
	for id in SPECS:
		pending[id] = 0.0
		level[id] = 0.0

func effect(id: String) -> float:
	return clampf(float(level.get(id, 0.0)), 0.0, 1.5)

func give(id: String, dose: float = 1.0) -> void:
	if not SPECS.has(id):
		return
	pending[id] = minf(2.0, float(pending.get(id, 0.0)) + dose)

func step(dt: float) -> void:
	for id in SPECS:
		var spec: Dictionary = SPECS[id]
		var pend: float = float(pending.get(id, 0.0))
		var cur: float = float(level.get(id, 0.0))
		if pend > 0.0001:
			var absorb := pend * minf(1.0, dt / float(spec["onset"]))
			pending[id] = pend - absorb
			cur += absorb
		var hl: float = float(spec["half_life"])
		cur *= exp(-dt * 0.693147 / maxf(1.0, hl))
		level[id] = clampf(cur, 0.0, 1.5)
	# Naloxone competitively reverses opioid receptor occupancy (morphine & fentanyl)
	var nal := effect("naloxone")
	if nal > 0.05:
		var rev := minf(1.0, nal * dt * 0.35)
		level["morphine"] = float(level["morphine"]) * (1.0 - rev)
		pending["morphine"] = float(pending["morphine"]) * (1.0 - rev)
		level["fentanyl"] = float(level["fentanyl"]) * (1.0 - rev)
		pending["fentanyl"] = float(pending["fentanyl"]) * (1.0 - rev)

func opioid_load() -> float:
	return clampf(effect("morphine") + effect("fentanyl") * 1.15, 0.0, 1.5)

func analgesia() -> float:
	var op := opioid_load()
	var ket := effect("ketamine")
	return clampf(maxf(op * 0.85, ket * 0.88), 0.0, 0.95)

func resp_depression() -> float:
	# Ketamine preserves respiratory drive; opioids depress it
	return clampf(opioid_load() * 0.45, 0.0, 0.85)

func summary() -> String:
	var active: PackedStringArray = []
	for id in SPECS:
		var v := effect(id)
		if v >= 0.08:
			active.append("%s:%.0f%%" % [SPECS[id]["name"].substr(0, 4), v * 100.0])
	return ", ".join(active) if not active.is_empty() else "none"
