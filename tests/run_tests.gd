extends SceneTree
## godot --headless -s tests/run_tests.gd

var _failed: int = 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
	print(("ok   " if ok else "FAIL ") + what)

## A man with one wound of 1400 J. Seeds that kill by shock are skipped.
func _shot_in(part: String, cut: bool, organs: Array) -> MedCasualty:
	for seed_value in range(1, 50):
		var c := MedCasualty.new(seed_value)
		c.add_path([{"part": part, "deposit_j": 1400.0, "depth": 0.1, "bone": false, "cut": cut, "organs": organs, "exit": true}])
		if not c.dead:
			return c
	return MedCasualty.new()

func _run(c: MedCasualty, seconds: float) -> void:
	for i in range(ceili(seconds * 10.0)):
		c.step(0.1)

func _init() -> void:
	var man := Rifleman.new()
	var joints := HitBody.joints(man, 0.0, 0.0, 0.0)
	var chest := joints[HitBody.CHEST]
	var thigh := joints[HitBody.L_THIGH].lerp(joints[HitBody.L_SHIN], 0.4)
	var front := man.ahead() * 3.0

	var shot := BenchShot.fire(man, thigh + front, -man.ahead(), "rifle_west", 50.0)
	_check(shot["hit"] and shot["path"][0]["part"] == "thigh_l", "a shot at the left thigh lands in the left thigh")
	# M193/M855 muzzle speed is 948 m/s and drag only takes from it
	_check(shot["speed"] < 948.0 and shot["speed"] > 800.0, "at 50 m a 5.56 bullet is slower than at the muzzle")

	var miss := BenchShot.fire(man, chest + front + Vector3(2.0, 0.0, 0.0), -man.ahead(), "rifle_west", 50.0)
	_check(not miss["hit"], "two metres to the side is a miss")

	var casualty := MedCasualty.new()
	casualty.add_path([{"part": "thigh_l", "deposit_j": 400.0, "depth": 0.1, "bone": true, "cut": true, "organs": [], "exit": false}])
	_check(casualty.describe(BodyModel.WORDS)[0] == "Left Thigh: bone broken, artery cut, stayed in, bleeding hard", "a wound reads in plain words")
	_check(casualty.struck().has("artery:thigh_l") and casualty.struck().has("bone:thigh_l"), "what was struck is listed")
	casualty.clear()
	_check(casualty.wounds.is_empty(), "clearing empties the record")

	# A cut thigh artery with 1400 J loses 0.0028 to 0.0044 of his blood a second at first, and less as his
	# pressure falls: he stands a minute, is down within four and dead within ten (docs/blood_loss.md).
	var man_a := _shot_in("thigh_l", true, [])
	_run(man_a, 60.0)
	_check(man_a.condition() == MedCasualty.HURT, "a cut thigh artery leaves him conscious for a minute")
	_run(man_a, 210.0)
	_check(man_a.condition() == MedCasualty.DOWN and not man_a.dead, "he is down, not yet dead, at four and a half minutes")
	_run(man_a, 390.0)
	_check(man_a.dead, "and dead within eleven minutes if nobody helps")

	var man_b := _shot_in("thigh_l", true, [])
	_check(man_b.treat("bandage") == "", "a bandage can be tried on it")
	_run(man_b, 900.0)
	_check(man_b.dead, "a thigh artery kills despite a bandage")

	var small := _shot_in("forearm_l", false, [])
	_run(small, 600.0)
	_check(not small.dead and small.bleeding() == 0.0 and small.blood > 0.85, "a small flesh wound clots by itself")

	var man_c := _shot_in("thigh_l", true, [])
	man_c.treat("tourniquet")
	_run(man_c, 60.0)
	# 3 s untied takes under 0.074, then under 0.0015 a second for 57 s: more than 0.84 is left
	_check(not man_c.dead and man_c.blood > 0.83, "and a tourniquet stops it")

	var neck := _shot_in("neck", true, [])
	_check(neck.treat("bandage") != "", "a bandage does nothing for a neck artery")
	_check(neck.treat("pack") == "Only a medic can pack a wound.", "a rifleman cannot pack")
	neck.treat("pack", true)
	neck.step(5.9)
	neck.step(0.2) # 10 s x 0.6
	_check(neck.bleeding() == 0.0, "a medic packs a neck wound in 6 s")

	var flesh := _shot_in("forearm_l", false, [])
	flesh.treat("bandage")
	_run(flesh, 4.1)
	_check(flesh.bleeding() == 0.0, "a bandage stops a flesh wound")

	var gut := _shot_in("lower_torso", false, ["liver"])
	gut.treat("bandage")
	_run(gut, 4.1)
	_check(gut.dead or gut.bleeding() > 0.0, "a liver wound goes on bleeding under a bandage")

	for level in [MedCasualty.BASIC, MedCasualty.STANDARD]:
		var simple := _shot_in("neck", true, [])
		simple.level = level
		simple.treat("bandage")
		_run(simple, 4.1)
		_check(simple.bleeding() == 0.0, "below elaborate a bandage closes a neck wound (level %d)" % level)

	var torn := _shot_in("thigh_l", true, [])
	torn.treat("tourniquet")
	_run(torn, 3.1)
	_check(torn.operate("suture") != "", "suturing before clamping is the wrong step")
	for step in ["clamp", "suture", "release"]:
		_check(torn.operate(step) == "", "%s the thigh artery" % step)
		_run(torn, float(MedCasualty.STEP_SEC[step]) + 0.1)
	_check(torn.bleeding() == 0.0 and not torn.wounds[0]["tied"] and torn.to_repair().is_empty(), "the repaired artery holds with the tourniquet off")

	var stuck := MedCasualty.new(3)
	stuck.add_path([{"part": "shin_r", "deposit_j": 300.0, "depth": 0.1, "bone": true, "cut": false, "organs": [], "exit": false}])
	_check(MedCasualty.repair_steps(stuck.wounds[0]) == ["cut_open", "draw_out", "stitch", "set_bone", "cast"], "a bullet in a broken shin takes five steps")

	var lung := _shot_in("upper_torso", false, ["lung"])
	lung.treat("bandage") # or he bleeds out before his breath goes
	_run(lung, 50.0) # one hole: 1 - 50 x 0.008 = 0.6 of his breath left
	_check(not lung.dead and absf(lung.breath - 0.6) < 0.01, "a holed lung loses breath")
	lung.treat("seal")
	_run(lung, 5.1)
	var held := lung.breath
	_run(lung, 3.0)
	_check(lung.breath > held, "a chest seal gets his breath back")

	var sore := _shot_in("forearm_l", false, [])
	var before := MedVitals.target(sore)
	sore.treat("morphine")
	_run(sore, 2.1)
	_check(sore.pain < 0.05 and MedVitals.target(sore)["heart"] < before["heart"], "morphine takes the pain and slows the heart")
	sore.treat("morphine")
	_run(sore, 2.1)
	sore.treat("morphine")
	_run(sore, 2.1)
	_check(sore.dead, "a third quick dose kills")

	_circulation()
	_cardiac()

	# A whole operation by hand on the field: a torn thigh artery, with the pointer
	var table := _shot_in("thigh_l", true, [])
	var field := SurgeryField.new()
	field.casualty = table
	field.open(table.wounds[0])
	var vol_before := table.body.volume
	field.tool = "suture"
	field.press(field.targets()[0])
	_check(table.wounds[0]["done"].is_empty() and absf(table.body.volume - vol_before) < 0.0001, "the wrong instrument does not count and does not deduct blood broadly")
	field.tool = "clamp"
	field.press(field._bleeder())
	field.tool = "suture"
	while field.step_name() == "suture":
		var t := field.targets().duplicate()
		field.press(t[0])
		field.drag(t[0].lerp(t[1], 0.5))
		if field.step_name() == "suture":
			field.drag(t[1])
	field.tool = "release"
	field.press(field._bleeder())
	_check(MedCasualty.repaired(table.wounds[0]) and table.bleeding() == 0.0, "clamp, four drag-stitches and unclamp repair the artery")

	var shin := MedCasualty.new(3)
	shin.add_path([{"part": "shin_r", "deposit_j": 300.0, "depth": 0.1, "bone": true, "cut": false, "organs": [], "exit": false}])
	shin.numbed = true
	field.casualty = shin
	field.open(shin.wounds[0])
	for step in ["cut_open", "draw_out", "stitch", "set_bone", "cast"]:
		_check(field.step_name() == step, "next is %s" % step)
		field.tool = step
		var t := field.targets().duplicate()
		match step:
			"cut_open":
				field.press(t[0])
				for k in range(t.size() - 1):
					for i in range(1, 6):
						field.drag(t[k].lerp(t[k + 1], i / 5.0))
			"draw_out":
				field.press(t[0])
				for i in range(1, 11):
					field.drag(t[0].lerp(t[1], i / 10.0))
			"stitch":
				while field.step_name() == "stitch":
					var pair := field.targets().duplicate()
					field.press(pair[0])
					field.drag(pair[0].lerp(pair[1], 0.5))
					if field.step_name() == "stitch":
						field.drag(pair[1])
			"set_bone":
				field.press(field._held)
				field.drag(field._mouse + (t[0] - field._held))
				field.release(field._mouse)
			"cast":
				field.press(field.middle())
				for i in range(20):
					field.drag(field.middle() + Vector2(90.0 if i % 2 == 0 else -90.0, 0.0))
	_check(MedCasualty.repaired(shin.wounds[0]), "the bullet is out and the shin is set")
	field.free()

	_anatomy()
	_armour()
	_blunt()
	_inside_the_skin()
	_stays_as_he_fell()
	_finish.call_deferred()

## Poses of the body to test the organs in: standing, and lying twisted and bent on his side.
func _poses() -> Array:
	var man := Rifleman.new()
	var standing := HitBody.joints(man, 0.0, 0.0, 0.0)
	var tumble := Transform3D(Basis(Vector3(0.3, 0.5, 0.8).normalized(), 1.7), Vector3(3.0, 0.4, -2.0))
	var fallen := PackedVector3Array()
	for p in HitBody.joints(man, 1.0, 0.0, 0.0):
		fallen.append(tumble * p)
	return [standing, HitBody.joints(man, 0.0, 1.0, 0.0), fallen]

func _right(at: PackedVector3Array) -> Vector3:
	return (at[HitBody.R_ARM] - at[HitBody.L_ARM]).normalized()

func _anatomy() -> void:
	var tris := 0
	for s in MedAnatomy.all():
		tris += (s["faces"] as PackedVector3Array).size() / 3
	print("     %d structures, %d triangles" % [MedAnatomy.all().size(), tris])
	var n := 0
	for at in _poses():
		var frames := MedAnatomy.frames(at, _right(at))
		var missed: Array = []
		var false_hit: Array = []
		for s in MedAnatomy.all():
			var place: Transform3D = frames[s["frame"]]
			# Aim at the middle of one of its own triangles, along that triangle's normal, and beside it
			var f: PackedVector3Array = s["faces"]
			var i := (f.size() / 6) * 3
			var mid := place * ((f[i] + f[i + 1] + f[i + 2]) / 3.0)
			var normal := (place.basis * (f[i + 1] - f[i]).cross(f[i + 2] - f[i])).normalized()
			if MedAnatomy.crossings(s, place, mid + normal * 0.3, -normal, 0.6).is_empty():
				missed.append(s["name"])
			var away := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
			var clear: float = (s["box"] as AABB).size.length() + 0.02
			if not MedAnatomy.crossings(s, place, mid + away * clear + normal * 0.3, -normal, 0.6).is_empty():
				false_hit.append(s["name"])
		_check(missed.is_empty(), "pose %d: a ray at each structure hits it %s" % [n, missed])
		_check(false_hit.is_empty(), "pose %d: a ray past each structure misses it %s" % [n, false_hit])
		n += 1
	# A bullet through the heart, from the front, standing and fallen
	for at in _poses():
		var frames := MedAnatomy.frames(at, _right(at))
		var chest: Transform3D = frames["chest"]
		var from := chest * Vector3(-0.012, -0.03, -1.0)
		var way := chest.basis * Vector3(0, 0, 1)
		var shot := BenchShot.fire(Rifleman.new(), from, way, "rifle_west", 50.0, at, frames)
		var organs: Array = []
		var names: Array = []
		for w in shot.get("path", []):
			organs.append_array(w["organs"])
			for l in w["layers"]:
				names.append(l["name"])
		_check("heart" in organs, "a shot at the heart reaches the heart")
		_check(names.size() > 2 and names[0] == "skin" and "heart" in names, "through skin first, then on to the heart")

## The body is built over the skeleton: every organ and bone lies inside the skin, and the brain fills the skull.
func _inside_the_skin() -> void:
	var n := 0
	for at in _poses():
		var frames := MedAnatomy.frames(at, _right(at))
		var out: Array = []
		for s in MedAnatomy.all():
			var f: PackedVector3Array = s["faces"]
			for i in range(0, f.size(), 5):
				var w: Vector3 = frames[s["frame"]] * f[i]
				var least := INF
				for name in frames:
					least = minf(least, MedBody.out_in(name, (frames[name] as Transform3D).affine_inverse() * w))
				if least > 1.0:
					out.append(s["name"])
					break
		_check(out.is_empty(), "pose %d: every bone and organ lies inside the skin %s" % [n, out])
		n += 1
	var boxes := {}
	for s in MedAnatomy.all():
		boxes[s["name"]] = s["box"]
	var brain: Vector3 = (boxes["brain"] as AABB).size
	var skull: Vector3 = (boxes["skull"] as AABB).size
	print("     brain box %s, skull box %s" % [brain, skull])
	_check(brain.x * brain.y * brain.z > 0.65 * skull.x * skull.y * skull.z, "the brain fills most of the skull")
	var head := MedBody.section("head", 0.03)
	_check(float(head[0]) - skull.x * 0.5 < 0.014 and float(head[1]) - skull.z * 0.5 < 0.018, "and the skull fills most of the head")

## A man lying wounded for half a minute, feeling this. Returns [his roll at the end, the furthest it ever
## strayed from where he fell, the motion].
func _lie_still(roll: float, feel: Dictionary) -> Array:
	var motion := PainMotion.new(5)
	var from := PackedFloat32Array()
	from.resize(PainMotion.COUNT)
	from[PainMotion.ROLL] = roll
	motion.start(from)
	var base := {"pain": 0.8, "strength": 0.9, "breaths": 20.0, "air": 1.0, "zone": "leg", "side": 1.0, "part": "thigh_r", "awake": true, "brain": false, "dead": false}
	base.merge(feel, true)
	var strayed := 0.0
	for i in range(1800):
		motion.step(1.0 / 60.0, base)
		strayed = maxf(strayed, absf(wrapf(motion.angle[PainMotion.ROLL] - roll, -180.0, 180.0)))
	return [motion.angle[PainMotion.ROLL], strayed, motion]

func _stays_as_he_fell() -> void:
	for case in [["on his face", 180.0, {}], ["on his back", 0.0, {}], ["on his left side", 80.0, {}], ["on his right side", -80.0, {"side": -1.0, "part": "thigh_l"}],
			["on his face and hit in the arm", 180.0, {"zone": "arm", "part": "forearm_r"}], ["on his face, too weak to turn", 180.0, {"zone": "torso", "part": "upper_torso", "air": 0.6, "strength": 0.3}]]:
		var result := _lie_still(case[1], case[2])
		_check(result[1] < 45.0, "%s he stays so (strayed %d degrees)" % [case[0], roundi(result[1])])
	var breath := _lie_still(180.0, {"zone": "torso", "part": "upper_torso", "air": 0.6})
	_check((breath[2] as PainMotion).lie == "right" and absf(wrapf(breath[0] + 80.0, -180.0, 180.0)) < 40.0, "a chest wound turns him off his face to breathe")
	var off := _lie_still(-80.0, {})
	_check((off[2] as PainMotion).lie == "back", "lying on his wound, he gets off it")

## A whole man left to himself for a minute with this share of his blood gone.
func _bled(lost: float, lungs: float = 1.0) -> MedPhysiology:
	var p := MedPhysiology.new()
	p.volume = p.full * (1.0 - lost)
	p.red = p.volume
	for i in range(600):
		p.step(0.1, lungs, 0.0, 0.0)
	return p

## Blood, pressure, flow and oxygen come out of one simulation.
func _circulation() -> void:
	var whole := _bled(0.0)
	_check(whole.heart < 75.0 and whole.systolic > 110.0 and whole.systolic < 135.0 and whole.saturation > 0.95 and whole.output > 4.5 and whole.output < 6.0, "a whole man: a slow pulse, normal pressure, full saturation, about 5 L a minute")
	var one := _bled(0.15)
	var two := _bled(0.30)
	var three := _bled(0.40)
	var four := _bled(0.50)
	for p in [whole, one, two, three, four]:
		print("     %.1f L left: pulse %d, %d/%d, output %.1f L, brain %.2f" % [p.volume, p.heart, p.systolic, p.diastolic, p.output, p.brain])
	# The classes of blood loss: the pulse rises early, the pressure holds until about a third is gone
	_check(one.heart > whole.heart + 10.0 and one.mean > 85.0, "with 15% gone the pulse is up and the pressure holds")
	_check(two.heart > 110.0 and two.mean > 80.0, "with 30% gone he races and still holds")
	_check(three.heart > 130.0 and three.mean < two.mean - 5.0, "with 40% gone the pressure gives")
	_check(four.mean < 50.0 and four.brain < 0.7, "with half gone his brain goes short")
	_check(_bled(0.0, 0.6).saturation < 0.93 and _bled(0.0, 0.3).saturation < 0.85 and _bled(0.0, 0.6).breaths > 18.0, "damaged lungs lower his saturation and quicken his breathing")
	var thin := _bled(0.3)
	var before := thin.haemoglobin()
	thin.infuse(1.0)
	_check(thin.volume > 4.0 and thin.haemoglobin() < before - 1.0, "plasma gives volume back and thins the blood")
	var runner := MedPhysiology.new()
	for i in range(900):
		runner.exertion = 0.8
		runner.step(0.1, 0.6, 0.0, 0.0)
	var spent := runner.capacity()
	var owed := runner.debt
	for i in range(1200):
		runner.exertion = 0.0
		runner.step(0.1, 0.6, 0.0, 0.0)
	_check(owed > 0.5 and runner.debt < owed and runner.capacity() > spent, "hard effort on a hurt lung leaves him owed oxygen, and rest pays it back (%.1f L owed)" % owed)

	# The same hole lets out less as the pressure behind it falls
	var c := _shot_in("thigh_l", true, [])
	var full := c.flow(c.wounds[0])
	c.body.volume = c.body.full * 0.54
	c.body.red = c.body.volume
	for i in range(300):
		c.body.step(0.1, 1.0, 0.0, 0.0)
	var low := c.flow(c.wounds[0])
	_check(low < full * 0.85 and low > 0.0, "the same wound bleeds more slowly when his pressure is down (%d then %d mL a minute)" % [full * 300000.0, low * 300000.0])

## Cardiac compartments, tamponade, tension, arrest, CPR, arrhythmias, and heart repair.
func _cardiac() -> void:
	# 1. Split compartments: arterial bleed drains arterial, plasma infuses into venous
	var comp := MedPhysiology.new()
	var art0 := comp.arterial
	var ven0 := comp.venous
	comp.bleed(0.3, "artery")
	_check(comp.arterial < art0 - 0.2 and absf(comp.venous - ven0) < 0.05, "arterial bleed draws from the arterial compartment")
	var ven1 := comp.venous
	comp.infuse(0.25)
	_check(comp.venous > ven1 + 0.2 and absf(comp.arterial + comp.venous + comp.micro - comp.volume) < 0.001, "plasma infuses into the venous compartment and compartments sum to volume")

	# 2. Heart contusion lowers contractility and triggers VT
	var bruise := MedCasualty.new(2)
	bruise.add_blunt("upper_torso", 700.0)
	if not bruise.dead:
		_run(bruise, 5.0)
		_check(bruise.body.heart_damage > 0.1 and bruise.body.stroke < MedPhysiology.STROKE_REST * 0.9, "blunt heart contusion reduces stroke volume")

	# 3. Tamponade narrows pulse pressure and drops output; decompression relieves it
	var tamp := MedCasualty.new(2)
	tamp.body.tamponade = 0.65
	_run(tamp, 20.0)
	var pulse_p := tamp.body.systolic - tamp.body.diastolic
	_check(pulse_p < 25.0 and tamp.body.output < 4.2, "tamponade narrows pulse pressure and drops cardiac output (%d/%d, %.1f L/min)" % [tamp.body.systolic, tamp.body.diastolic, tamp.body.output])
	_check(tamp.treat("decompress", false) != "", "a rifleman cannot decompress the chest")
	_check(tamp.treat("decompress", true) == "", "a medic can decompress the chest")
	_run(tamp, 2.5)
	_check(tamp.body.tamponade < 0.1 and tamp.body.output > 4.5, "needle decompression relieves tamponade and restores output")

	# 4. Tension pneumothorax builds from an unsealed lung hole and impedes venous return
	var tens := _shot_in("upper_torso", false, ["lung"])
	tens.treat("bandage")
	_run(tens, 60.0)
	_check(tens.body.tension > 0.3, "an unsealed chest hole builds tension pneumothorax")
	tens.treat("seal", true)
	_run(tens, 3.5)
	tens.treat("decompress", true)
	_run(tens, 2.5)
	_check(tens.body.tension == 0.0, "chest seal + decompression clears tension pneumothorax")

	# 5. Cardiac arrest, PEA/VF, CPR compressions, and ROSC
	var arrest := MedCasualty.new(2)
	arrest.body.tension = 0.92
	_run(arrest, 3.0)
	_check(arrest.body.arrested and not arrest.dead and arrest.condition() == MedCasualty.DOWN, "severe tension causes cardiac arrest without instant death")
	_check(arrest.body.rhythm == MedPhysiology.Rhythm.PEA, "obstructive arrest presents as PEA")
	var vit := MedVitals.new()
	vit.step(arrest, 1.0)
	_check(vit.arrested and vit.words(arrest) == "No pulse, not breathing.", "vitals report arrest")
	_check(PatientMonitor.ecg(0.25, MedPhysiology.Rhythm.ASYSTOLE) == 0.0, "asystole ECG is flat")
	_check(absf(PatientMonitor.ecg(0.25, MedPhysiology.Rhythm.VF, 0.3)) > 0.01, "VF ECG is non-flat chaotic activity")
	# Decompress first, then give CPR to achieve ROSC
	arrest.treat("decompress", true)
	_run(arrest, 2.5)
	_check(arrest.treat("compressions") == "", "compressions can be started on an arrested casualty")
	_run(arrest, 6.0)
	_check(not arrest.body.arrested and arrest.body.output > 2.0, "compressions after relieving tension restore spontaneous circulation (ROSC)")

	# 6. Heart wound surgical repair
	var hw := _shot_in("upper_torso", false, ["heart"])
	_check(not hw.dead and MedCasualty.repair_steps(hw.wounds[0]) == ["suture", "stitch"], "a penetrating heart wound takes suture and stitch")
	for step in ["suture", "stitch"]:
		_check(hw.operate(step) == "", "%s the heart" % step)
		_run(hw, float(MedCasualty.STEP_SEC[step]) + 0.1)
	_check(MedCasualty.repaired(hw.wounds[0]) and hw.bleeding() == 0.0, "suturing and stitching the heart stops bleeding")

	# 7. Debug inspector panel
	var dbg := DebugPanel.new()
	dbg.casualty = tamp
	dbg.vitals = vit
	dbg.refresh()
	_check(dbg._readout.text.contains("Art:") and dbg._readout.text.contains("Rhythm:") and dbg._readout.text.contains("Adren:"), "debug inspector formats compartment, rhythm, and adrenaline metrics")
	dbg.free()

	# 8. Adrenaline & suppression: stay standing under pain, then feel it when safe
	var sup := _shot_in("forearm_l", false, [])
	sup.pain = 0.85
	sup.suppress(1.0)
	vit.step(sup, 1.0)
	_check(sup.perceived_pain() < 0.35 and MedVitals.can_stand(sup), "suppression adrenaline masks pain so he can stay standing")
	_check(vit.words(sup) == "\"I'm hit — keep moving!\"", "suppressed casualty reports adrenaline-masked status")
	_run(sup, 35.0)
	_check(sup.adrenaline < 0.1 and sup.perceived_pain() > 0.5 and not MedVitals.can_stand(sup), "once safe and adrenaline fades, pain returns and drops him")
	var hole_tex := BenchGore.picture("hole", 0)
	_check(hole_tex.size() == 2 and hole_tex[0] is ImageTexture, "flush bullet hole decal texture generates cleanly")

	# 9. Pulse-linked heart rate: holds steady between beats, drops to 0 after no-pulse timeout
	var rr := MedCasualty.new(2)
	var rv := MedVitals.new()
	rv.step(rr, 0.2)
	var hr0 := rv.heart
	rr.body.arrested = true
	rr.body.rhythm = MedPhysiology.Rhythm.VF
	rr.body.heart = 0.0
	rv.step(rr, 0.5)
	_check(absf(rv.heart - hr0) < 0.01, "displayed HR does not glide down between pulses")
	rv.step(rr, 2.5)
	_check(rv.heart == 0.0, "displayed HR drops to 0 after no-pulse timeout")

	# 10. Heart gunshot does not stop the heart on impact; it keeps beating and gushing blood
	var gsw_heart := MedCasualty.new(7)
	gsw_heart.add_path([{"part": "upper_torso", "deposit_j": 900.0, "depth": 0.12, "bone": false, "cut": false, "organs": ["heart"], "exit": true}])
	_check(not gsw_heart.dead and not gsw_heart.body.arrested and gsw_heart.bleeding() > 0.0, "a heart gunshot does not instantly stop the heart; blood keeps gushing")
	_run(gsw_heart, 3.0)
	_check(not gsw_heart.dead and gsw_heart.body.output > 0.5 and gsw_heart.body.red < gsw_heart.body.full, "heart continues pumping and losing blood for seconds after impact")

	# 11. Pulse oximetry & perfusion index: flat pleth never shows a stale SpO2 reading
	var ox := MedCasualty.new(2)
	var ov := MedVitals.new()
	var mon := PatientMonitor.new()
	mon.vitals = ov
	mon.sound = false
	var spo2_report := []
	for stage in ["baseline", "shock_45pct", "arrest_no_cpr", "cpr_active"]:
		match stage:
			"baseline":
				_run(ox, 2.0)
			"shock_45pct":
				ox.body.volume = ox.body.full * 0.55
				ox.body.red = ox.body.volume
				_run(ox, 15.0)
			"arrest_no_cpr":
				ox.body.arrested = true
				ox.body.rhythm = MedPhysiology.Rhythm.PEA
				ox.body.heart = 38.0
				_run(ox, 5.0)
			"cpr_active":
				ox.treat("compressions")
				_run(ox, 3.0)
		for _i in range(50):
			ov.step(ox, 0.1)
			mon.advance(0.1)
		var peak_pleth := 0.0
		for k in range(40):
			var idx := (mon._head - 1 - k + PatientMonitor.POINTS) % PatientMonitor.POINTS
			peak_pleth = maxf(peak_pleth, mon._traces[1][idx])
		spo2_report.append({
			"stage": stage,
			"hr": roundi(ov.heart),
			"bp": "%d/%d" % [roundi(ov.systolic), roundi(ov.diastolic)],
			"pi": snappedf(ov.perfusion, 0.01),
			"spo2_valid": ov.spo2_valid,
			"spo2": roundi(ov.oxygen) if ov.spo2_valid else null,
			"pleth_peak": snappedf(peak_pleth, 0.01),
		})
		if stage == "baseline":
			_check(ov.spo2_valid and peak_pleth > 0.5, "baseline has strong pleth wave and valid SpO2")
		elif stage == "shock_45pct":
			_check(ov.perfusion < 0.5 and peak_pleth < 0.5, "hypovolemic shock reduces perfusion index and pleth amplitude")
		elif stage == "arrest_no_cpr":
			_check(not ov.spo2_valid and peak_pleth < 0.01, "pulseless arrest flattens pleth and invalidates SpO2 (no stale 93%%)")
		elif stage == "cpr_active":
			_check(ov.spo2_valid and peak_pleth > 0.05, "CPR restores pulsatile pleth waveform")
	print("STRUCTURED_SPO2_REPORT: " + JSON.stringify(spo2_report))
	mon.free()

	# 12. Orthopedic load support & spinal cord plegia
	var leg_c := _shot_in("thigh_l", false, [])
	_check(MedVitals.load_support(leg_c) < 0.8 and MedVitals.load_support(leg_c) > 0.35, "single leg flesh wound compromises load support without total collapse")
	var pelvis_c := MedCasualty.new(2)
	pelvis_c.add_path([{"part": "lower_torso", "deposit_j": 300.0, "depth": 0.1, "bone": true, "cut": false, "organs": [], "exit": true}])
	_check(MedVitals.load_support(pelvis_c) == 0.0 and not MedVitals.can_stand(pelvis_c), "pelvic fracture drops load support to 0 and prevents standing")
	var spine_c := MedCasualty.new(2)
	spine_c.add_path([{"part": "lower_torso", "deposit_j": 200.0, "depth": 0.1, "bone": true, "cut": false, "organs": ["spine"], "exit": true}])
	var sv := MedVitals.new()
	sv.step(spine_c, 0.5)
	_check(spine_c.plegia == "para" and not MedVitals.can_stand(spine_c) and sv.words(spine_c) == "\"I can't feel my legs!\"", "spinal cord hit causes paraplegia")

	# 13. Respiratory motion arrest fix, hypoxia LOC thresholds, and BreathAudio
	var pm := PainMotion.new()
	var feel := {"pain": 0.2, "strength": 0.8, "breaths": 16.0, "air": 0.9, "zone": "", "side": 1.0,
		"part": "", "awake": true, "dead": false, "arrested": false, "breath_fx": true, "choking": false, "brain": false}
	for _i in range(20):
		pm.step(0.05, feel)
	_check(pm.breath_in > 0.0, "living casualty has active breath_in motion")
	feel["arrested"] = true
	feel["awake"] = false
	for _i in range(30):
		pm.step(0.05, feel)
	_check(pm.breath_in == 0.0, "arrested casualty stops visual breath_in motion")
	var hyp_c := MedCasualty.new(2)
	hyp_c.body.brain = 0.78
	_check(MedVitals.mind_of(hyp_c) == MedVitals.Mind.CONFUSED, "brain < 0.85 (~79% SpO2) causes CONFUSED")
	hyp_c.body.brain = 0.60
	_check(MedVitals.mind_of(hyp_c) == MedVitals.Mind.PAIN_ONLY, "brain < 0.65 (~60% SpO2) causes PAIN_ONLY / collapse")
	hyp_c.body.brain = 0.40
	_check(MedVitals.mind_of(hyp_c) == MedVitals.Mind.UNRESPONSIVE, "brain < 0.45 (~42% SpO2) causes UNRESPONSIVE / LOC")
	var ba := BreathAudio.new()
	ba._ready()
	_check(ba._inhale_wav != null and ba._wheeze_wav != null and ba._choke_wav != null, "BreathAudio synthesizes all respiratory WAV streams")
	ba.free()

	# 14. AVPU overhaul: shock decoupling, hysteresis, morphine sedation, supine airway obstruction
	var shk_c := MedCasualty.new(2)
	shk_c.shock = 1.4
	_check(shk_c.condition() == MedCasualty.DOWN and MedVitals.mind_of(shk_c) == MedVitals.Mind.ALERT, "severe pain shock knocks casualty down without forcing UNRESPONSIVE coma")
	var hys_c := MedCasualty.new(2)
	hys_c.body.brain = 0.60
	_check(MedVitals.mind_of(hys_c, MedVitals.Mind.ALERT) == MedVitals.Mind.PAIN_ONLY, "brain 0.60 drops into PAIN_ONLY")
	hys_c.body.brain = 0.67
	_check(MedVitals.mind_of(hys_c, MedVitals.Mind.PAIN_ONLY) == MedVitals.Mind.PAIN_ONLY, "hysteresis holds PAIN_ONLY at 0.67 until >= 0.70")
	hys_c.body.brain = 0.72
	_check(MedVitals.mind_of(hys_c, MedVitals.Mind.PAIN_ONLY) == MedVitals.Mind.CONFUSED, "wakes from PAIN_ONLY to CONFUSED above 0.70")
	var mor_c := MedCasualty.new(2)
	mor_c._dose()
	mor_c._dose()
	_check(mor_c.sedation > 0.5 and mor_c.shock < 0.5, "second morphine dose adds CNS sedation rather than fake pain shock")
	var air_c := MedCasualty.new(2)
	air_c.airway_obstructed = true
	var breath_before := air_c.breath
	air_c.step(2.0)
	_check(air_c.breath < breath_before, "supine airway obstruction reduces breath capacity")

	# 15. EuphoriaEngine procedural stumble & hit reaction
	var eu := EuphoriaEngine.new()
	eu.on_hit(Vector3(0.15, 0.05, -0.10), Vector3(0.0, 0.0, 3.0), 0.8)
	var st := eu.step_standing(0.1)
	_check((st["hip_shift"] as Vector3).length() > 0.01 and (st["spine_lean"] as Vector3).length() > 0.01 and eu.hit_timer > 0.5, "EuphoriaEngine produces stumble shift and spine counter-lean on hit")
	eu.reset()
	_check(eu.hit_timer == 0.0 and eu.stumble == Vector3.ZERO, "EuphoriaEngine reset clears stumble and hit timer")

	# 16. Pharmacology suite & physiological gaps
	var pc := MedCasualty.new(2)
	pc.pain = 0.9
	pc.give_drug("ketamine", 1.0)
	_run(pc, 15.0)
	_check(pc.drugs.effect("ketamine") > 0.4 and pc.perceived_pain() < 0.45 and pc.drugs.resp_depression() == 0.0, "ketamine provides analgesia without opioid respiratory depression")
	pc.give_drug("fentanyl", 1.0)
	_run(pc, 15.0)
	var op_before := pc.drugs.opioid_load()
	pc.give_drug("naloxone", 1.0)
	_run(pc, 12.0)
	_check(op_before > 0.5 and pc.drugs.opioid_load() < op_before * 0.5, "naloxone reverses opioid load")
	pc.give_drug("txa", 1.0)
	_run(pc, 15.0)
	_check(pc.coag_factor() > 1.2, "TXA boosts coagulation factor")
	var cold_c := MedCasualty.new(2)
	cold_c.body.temp_c = 34.0
	cold_c.body.ph = 7.15
	_check(cold_c.coag_factor() < 0.5, "hypothermia + acidosis impairs coagulation (lethal triad)")
	var wb_c := MedCasualty.new(2)
	wb_c.body.bleed(1.5, "artery")
	wb_c.body.infuse(0.5)
	var hb_diluted := wb_c.body.haemoglobin()
	var red_before := wb_c.body.red
	wb_c.body.infuse_whole_blood(1.0)
	_check(wb_c.body.haemoglobin() > hb_diluted and wb_c.body.red > red_before, "whole blood restores red cells and raises Hb")
	var df_c := MedCasualty.new(2)
	df_c.body.arrested = true
	df_c.body.rhythm = MedPhysiology.Rhythm.VF
	df_c.give_drug("amiodarone", 1.0)
	_run(df_c, 15.0)
	var df_res := df_c.body.defib()
	_check(not df_c.body.arrested and "converted" in df_res, "defibrillation converts VF arrest")
	var icp_c := MedCasualty.new(2)
	icp_c.body.icp = 0.85
	_run(icp_c, 5.0)
	_check(icp_c.body.mean > 105.0 and icp_c.body.heart < 70.0, "high ICP triggers Cushing reflex (hypertension + bradycardia)")
	var lung_c := MedCasualty.new(2)
	lung_c.add_path([{"part": "upper_torso", "deposit_j": 200.0, "depth": 0.1, "bone": false, "cut": false, "organs": ["lung"], "side": "l", "exit": false}])
	_run(lung_c, 10.0)
	_check(lung_c.body.tension_l > 0.05 and lung_c.body.tension_r == 0.0, "unilateral left lung hole builds left tension without right tension")
	var tq_c := MedCasualty.new(2)
	var tq_w := {"part": "thigh_r", "deposit_j": 200.0, "depth": 0.1, "bone": false, "cut": true, "organs": [], "exit": false, "injuries": [], "bleed": 0.002, "dressed": false, "tied": true, "packed": false, "clamped": false, "sealed": false, "done": [], "clot": 0.0, "lost": 0.0, "tq_time": 200.0}
	tq_c.wounds.append(tq_w)
	var lac_before := tq_c.body.lactate
	var rel_msg := tq_c.release_tourniquet(tq_w)
	_check("reperfusion" in rel_msg and tq_c.body.lactate > lac_before, "prolonged tourniquet release causes reperfusion lactate washout")

	# 17. MedicalGear procedural PBR textures & multi-part attachments
	var tq_node := MedicalGear.build_attachment("tourniquet", 0.095, 0.038, Vector3.FORWARD)
	var bnd_node := MedicalGear.build_attachment("bandage", 0.095, 0.09, Vector3.FORWARD)
	var seal_node := MedicalGear.build_attachment("seal", 0.185, 0.09, Vector3.FORWARD)
	var pack_node := MedicalGear.build_attachment("pack", 0.095, 0.09, Vector3.FORWARD)
	_check(tq_node.get_child_count() == 4 and bnd_node.get_child_count() == 2 and seal_node.get_child_count() == 2 and pack_node.get_child_count() == 1, "MedicalGear builds multi-part 3D attachments for tq, bandage, seal, and pack")
	_check(MedicalGear.material("tourniquet").normal_enabled and MedicalGear.material("bandage").albedo_texture != null, "MedicalGear generates PBR albedo and normal textures")
	tq_node.free()
	bnd_node.free()
	seal_node.free()
	pack_node.free()

## A shot square to the chest at his front, with this kit on.
func _chest_shot(arm_id: String, range_m: float, kit: String, worn: Array = []) -> Dictionary:
	var at: PackedVector3Array = _poses()[0]
	var frames := MedAnatomy.frames(at, _right(at))
	var chest: Transform3D = frames["chest"]
	var on: Array = worn if not worn.is_empty() else MedArmor.wear(kit)
	return BenchShot.fire(Rifleman.new(), chest * Vector3(0.02, -0.03, -1.0), chest.basis * Vector3(0, 0, 1), arm_id, range_m, at, frames, on)

func _armour() -> void:
	for id in MedArmor.book()["kits"]:
		MedArmor.wear(id)
	_check(_chest_shot("rifle_west", 50.0, "none")["armor"].is_empty(), "with no armour nothing is met")
	_check(_chest_shot("rifle_west", 50.0, "modern_ceramic")["stopped_by"] == "Ceramic front plate (IV)", "a ceramic plate stops 5.56")
	_check(not _chest_shot("rifle_west", 50.0, "vietnam")["armor"][0]["stopped"], "a flak vest does not stop a rifle")
	var pistol := ""
	for id in SmallArms.book()["arms"]:
		if SmallArms.arm(id)["cartridge"] == "9x19":
			pistol = id
	_check(not pistol.is_empty() and _chest_shot(pistol, 10.0, "modern_soft")["stopped_by"] == "IIIA soft vest", "a soft vest stops 9 mm")
	var through := _chest_shot("rifle_west", 50.0, "cold_war")
	_check(not through["armor"][0]["stopped"] and not (through["path"] as Array).is_empty(), "a rifle bullet goes through an aramid vest and wounds")
	var plates := MedArmor.wear("modern_ceramic")
	var first: float = plates[1]["left"]
	_chest_shot("rifle_west", 50.0, "modern_ceramic", plates)
	_check(plates[1]["left"] < first, "a hit plate is weaker")
	var stopped := _chest_shot("rifle_west", 50.0, "modern_ceramic")
	_check(stopped["armor"][0]["behind_j"] > 60.0, "force still reaches him behind the plate")

func _blunt() -> void:
	var c := MedCasualty.new(2)
	c.add_blunt("upper_torso", 150.0)
	_check(c.wounds[0]["bone"] and "lung bruised" in c.wounds[0]["injuries"] and c.bleeding() == 0.0, "a heavy blow to the chest cracks ribs and bruises a lung, with no blood outside")
	_run(c, 30.0)
	_check(c.breath < 1.0 and not c.dead, "a bruised lung takes some breath")
	_check(c.treat("bandage") != "", "a bandage does nothing for a bruise")
	var knocked := MedCasualty.new(2)
	knocked.add_blunt("head", 60.0)
	_check(knocked.condition() == MedCasualty.DOWN, "a blow to the head knocks him out")
	_run(knocked, 30.0)
	_check(knocked.condition() == MedCasualty.HURT, "and he comes round")
	var thigh := MedCasualty.new(2)
	thigh.add_blunt("thigh_l", 300.0)
	_run(thigh, 200.0)
	_check(not thigh.dead and thigh.blood < 0.82 and thigh.bleeding() == 0.0, "a broken thigh bleeds inside until the limb is full")
	_check(MedCasualty.repair_steps(thigh.wounds[0]) == ["set_bone", "cast"], "and needs setting and a cast")

const TICK: float = 1.0 / 120.0

## The body: after the view is in the tree. Needs --fixed-fps 120.
func _finish() -> void:
	await process_frame
	var view_script: GDScript = load("res://bench/casualty_view.gd")
	await _no_jitter_and_in_range(view_script)
	_will()
	await _no_hidden_force()
	await _gets_up(view_script)
	await _fails_partway(view_script)
	await _bleeds_to_see(view_script)
	print("%d failed" % _failed)
	quit(1 if _failed > 0 else 0)

## A tick: the physics steps and then the view reads it.
func _tick(view: CasualtyView) -> void:
	if view.phys != null:
		await physics_frame
	view.live(TICK)

## A man shot, down, and left alone for up to ninety seconds. Returns what happened: whether he ended on his feet,
## his head's height then, what he tried, and the furthest any joint moved in one tick on the way up.
func _left_alone(view_script: GDScript, part: String, bone: bool, blood: float, on_face: bool) -> Dictionary:
	var man := Rifleman.new()
	man.stance = 1.0
	var casualty := MedCasualty.new(2)
	var vitals := MedVitals.new()
	var view: CasualtyView = view_script.new()
	view.seed_value = 3
	root.add_child(view)
	view.setup_man(man, casualty, vitals)
	view.live(0.001)
	casualty.add_path([{"part": part, "deposit_j": 150.0, "depth": 0.1, "bone": bone, "cut": false, "organs": [], "exit": true}])
	casualty.blood = blood
	for i in range(600):
		casualty.body.step(0.1, 1.0, 0.0, 0.0)
	vitals.step(casualty, 10.0)
	view._fall()
	if on_face:
		(view.phys.body["chest"] as RigidBody3D).apply_central_impulse(man.ahead() * 80.0)
	var out := {"step": 0.0, "rose": false, "warned": 0.0, "fell_again": false, "failed": 0, "apart": 0.0}
	var before := PackedVector3Array()
	var stood := false
	var held := 0.0
	for i in range(int(90.0 / TICK)):
		casualty.shock = minf(casualty.shock, 0.6)
		casualty.blood = blood
		casualty.step(TICK)
		casualty.blood = blood
		vitals.step(casualty, TICK)
		await _tick(view)
		if view.rising != "":
			out["rose"] = true
		if view.will.trying and view.phys.at("hips").origin.y - view.phys.floor_y > 0.28:
			var right: Vector3 = view.phys.at("hips").basis.x
			var feet: Vector3 = view.phys.at("foot_l").origin - view.phys.at("foot_r").origin
			out["apart"] = maxf(out["apart"], absf(feet.dot(Vector3(right.x, 0.0, right.z).normalized())))
		if view.will.trying and view.will.tries == 1 and view.will.effort < 0.8:
			out["warned"] += TICK
		if stood and not view.on_feet:
			out["fell_again"] = true
		stood = stood or view.on_feet
		var now := PackedVector3Array()
		for b in [SoldierView.HIPS, SoldierView.HEAD, SoldierView.L_HAND, SoldierView.R_HAND, SoldierView.L_FOOT, SoldierView.R_FOOT]:
			now.append(view.joint(b))
		if not before.is_empty() and (view.rising != "" or view.on_feet):
			for j in range(now.size()):
				out["step"] = maxf(out["step"], now[j].distance_to(before[j]))
		before = now
		held = held + TICK if view.on_feet else 0.0
		if held > 12.0:
			break
	out["up"] = view.on_feet
	out["head"] = view.joint(SoldierView.HEAD).y
	out["failed"] = view.will.failures
	view.free()
	return out

func _gets_up(view_script: GDScript) -> void:
	for case in [["a flesh wound in the arm, on his back", "forearm_r", false, 0.95, false], ["a flesh wound in the leg", "thigh_l", false, 0.9, false], ["a wound in the arm, on his face", "upper_arm_l", false, 0.92, true]]:
		var got: Dictionary = await _left_alone(view_script, case[1], case[2], case[3], case[4])
		print("     %s: head %.2f m, warned %.1f s, %d failed tries, moved %.2f m in a tick at most, feet %.2f m apart sideways at most" % [case[0], got["head"], got["warned"], got["failed"], got["step"], got["apart"]])
		_check(got["up"] and got["head"] > 1.3, "with %s he gets up on his feet" % case[0])
		_check(got["warned"] > 2.5, "and it shows first that he means to")
		_check(got["step"] < 0.1, "and nothing jumps")
		_check(got["apart"] < 0.85, "and his legs do not split as he rises") # 1.0 to 1.3 in 0.6.1
	var broken: Dictionary = await _left_alone(view_script, "shin_l", true, 0.95, false)
	_check(not broken["rose"] and not broken["up"] and broken["head"] < 0.8, "with a broken leg he stays down")
	var pale: Dictionary = await _left_alone(view_script, "forearm_r", false, 0.62, false)
	_check(not pale["rose"] and not pale["up"], "bled nearly to fainting he does not try")
	var light: Dictionary = await _left_alone(view_script, "forearm_r", false, 0.73, false)
	print("     with much blood gone: tried %s, up %s, went down again %s, %d failed tries" % [light["rose"], light["up"], light["fell_again"], light["failed"]])
	_check(light["rose"] and (light["fell_again"] or light["failed"] > 0), "with much blood gone he tries, and fails or goes down again")

## Down and doing each thing in turn: how fast limbs move and how often they reverse while touching the
## ground, and how far past its range any joint goes.
func _no_jitter_and_in_range(view_script: GDScript) -> void:
	var worst_past: Array = [0.0, ""]
	var looked := 0
	var forced := 0
	var worst_rate := 0.0
	var worst_named := ""
	var still_speed := 0.0
	var lowest := INF
	var names := ["farm_l", "farm_r", "shin_l", "shin_r", "head"]
	for doing in ["stunned", "curl", "arch", "hug_leg", "cradle", "hold_head", "rock", "prop", "reach", "drag", "rest", "stiff", "limp"]:
		var man := Rifleman.new()
		man.stance = 1.0
		var casualty := MedCasualty.new(4)
		var vitals := MedVitals.new()
		var view: CasualtyView = view_script.new()
		view.seed_value = 9
		root.add_child(view)
		view.setup_man(man, casualty, vitals)
		view.may_rise = false
		view.live(0.001)
		casualty.add_path([{"part": "thigh_r", "deposit_j": 200.0, "depth": 0.1, "bone": true, "cut": false, "organs": [], "exit": true}])
		casualty.dead = false
		casualty.shock = 0.0
		view._fall()
		var moved := {}
		var reversals := 0
		var moments := 0
		for i in range(int(23.0 / TICK)):
			casualty.pain = 0.9
			casualty.shock = 0.0
			casualty.blood = 0.9
			vitals.step(casualty, TICK)
			if doing == "limp" and i * TICK > 3.0: # no muscle at all
				casualty.dead = true
				vitals.step(casualty, TICK)
			elif i * TICK > 3.0:
				view.motion.doing = doing
				view.motion._left = 5.0
				if doing in ["stiff", "limp"]:
					view.motion._pose({"breaths": 20.0, "side": 1.0, "zone": "leg", "air": 1.0})
			await _tick(view)
			if i * TICK < 3.0:
				continue
			var past: Array = view.phys.past_limits()
			looked += 1
			if past[0] > 20.0:
				forced += 1
			if past[0] > worst_past[0]:
				worst_past = past
			for name in names:
				var part: RigidBody3D = view.phys.body[name]
				var at: Vector3 = part.global_transform * part.center_of_mass
				lowest = minf(lowest, at.y)
				if at.y > 0.25: # only what is near the ground
					moved.erase(name)
					continue
				var v: Vector3 = part.linear_velocity
				if moved.has(name):
					moments += 1
					if v.length() > 0.15 and (moved[name] as Vector3).length() > 0.15 and v.dot(moved[name]) < 0.0:
						reversals += 1
				moved[name] = v
			if doing in ["limp"] and i * TICK > 15.0:
				still_speed = maxf(still_speed, view.phys.speed())
		var rate := float(reversals) / maxf(1.0, moments)
		if rate > worst_rate:
			worst_rate = rate
			worst_named = doing
		view.free()
	print("     most reversals near the ground %.4f of ticks (%s); past a joint's range %.1f degrees (%s); lowest %.3f m; limp speed %.3f" % [worst_rate, worst_named, worst_past[0], worst_past[1], lowest, still_speed])
	_check(worst_rate < 0.01, "no limb shakes against the ground in any behaviour")
	print("     past 20 degrees in %.2f%% of ticks" % (100.0 * forced / looked))
	_check(forced < looked / 100, "joints stay within 20 degrees of their range in all but 1 in 100 moments")
	_check(lowest > 0.0, "nothing goes through the ground")
	_check(still_speed < 0.1, "a limp body comes to rest")

## On his way up when his strength goes: he comes down, by his own weight. Now and then a limp man ends slumped on
## his heels, so six are tried.
func _fails_partway(view_script: GDScript) -> void:
	var down := 0
	var gave_up := 0
	for n in 6:
		var end: Array = await _fails_one(view_script, 3 + n)
		down += int(end[0] < 0.5)
		gave_up += int(end[1])
	_check(gave_up == 6 and down >= 4, "he can fail partway up and collapse (%d of 6 gave up, %d right down)" % [gave_up, down])

func _fails_one(view_script: GDScript, seed_value: int) -> Array:
	var man := Rifleman.new()
	man.stance = 1.0
	var casualty := MedCasualty.new(2)
	var vitals := MedVitals.new()
	var view: CasualtyView = view_script.new()
	view.seed_value = seed_value
	root.add_child(view)
	view.setup_man(man, casualty, vitals)
	view.live(0.001)
	view._fall()
	var high := 0.0
	var since := -1.0
	for i in range(int(90.0 / TICK)):
		if since < 0.0 and view.rising != "" and view.joint(SoldierView.HEAD).y > 0.75:
			since = 0.0
			high = view.joint(SoldierView.HEAD).y
		if since >= 0.0:
			since += TICK
			casualty.blood = 0.52
		casualty.step(TICK)
		vitals.step(casualty, TICK)
		await _tick(view)
		if since > 8.0:
			break
	var low := view.joint(SoldierView.HEAD).y
	print("     strength gone halfway up: head from %.2f to %.2f m, %d failed tries" % [high, low, view.will.failures])
	var out := [low, since > 0.0 and not view.on_feet and not view.will.trying and view.will.failures > 0]
	view.free()
	return out

## In the air there is nothing to push on, so whatever his muscles do, the middle of his weight must fall
## like a stone. Any hidden hand would show here.
func _no_hidden_force() -> void:
	var phys := PhysBody.new()
	root.add_child(phys)
	phys.build(0.0)
	var pose := {}
	for name in PhysBody.PARTS:
		pose[name] = Transform3D(Basis.IDENTITY, PhysBody.rest_of(name) + Vector3(0.0, 30.0, 0.0))
	phys.take_over(pose, Vector3.ZERO)
	for part in phys.body.values():
		(part as RigidBody3D).linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE # no drag from the air
		(part as RigidBody3D).linear_damp = 0.0
	var net := CasualtyView._learned()
	var pulls := PackedFloat32Array()
	pulls.resize(MotorNet.STEERS.size())
	var limbs := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
	phys.mover = func() -> void:
		MotorNet.pull(phys, net.run(MotorNet.senses(phys, 29.0, 0, 1.0, limbs, pulls)), pulls, 1.0, limbs)
	await physics_frame
	await physics_frame
	var from := phys.drift()
	for i in 120:
		await physics_frame
	var gained := phys.drift() - from
	print("     a second in the air, muscles working: %.3f m/s downward, %.3f sideways" % [-gained.y, Vector2(gained.x, gained.z).length()])
	_check(absf(gained.y + 9.8) < 0.1 and Vector2(gained.x, gained.z).length() < 0.1, "nothing but his weight moves him when he touches nothing")
	phys.free()

## His will, given made-up feelings: it tries, changes its way, gives up, and does not try when he cannot.
func _will() -> void:
	var feel := {"able": true, "strength": 1.0, "pain": 0.1, "lie": "back", "hips": 0.14, "head": 0.15, "level": 0.0, "arms": 1.0, "hands": 0.3}
	var ways := {}
	var will := Will.new(5)
	var first := 0.0
	for i in range(6000):
		will.step(0.02, feel)
		if will.trying:
			ways[will.way] = true
			if first == 0.0:
				first = i * 0.02
	_check(first > 3.0 and first < 20.0, "he lies a while and then wants to get up (%.0f s)" % first)
	_check(ways.size() >= 2 and will.failures >= 2, "getting nowhere he tries other ways, and gives up (%d ways, %d tries, %d given up)" % [ways.size(), will.tries, will.failures])
	var sore := Will.new(5)
	var hurting := feel.duplicate()
	hurting["pain"] = 0.9
	var later := 0.0
	for i in range(6000):
		sore.step(0.02, hurting)
		if sore.trying:
			later = i * 0.02
			break
	_check(later > first * 1.5 or later == 0.0, "pain holds him down longer")
	var weak := Will.new(5)
	feel["strength"] = 0.2
	for i in range(6000):
		weak.step(0.02, feel)
	_check(weak.tries == 0, "without the strength he does not try")
	feel["strength"] = 1.0
	feel["able"] = false
	var out := Will.new(5)
	for i in range(6000):
		out.step(0.02, feel)
	_check(out.tries == 0, "nor when he is not able")

## The blood that is drawn follows the record: it comes, grows while he bleeds, stops when that stops.
func _bleeds_to_see(view_script: GDScript) -> void:
	var man := Rifleman.new()
	var casualty := MedCasualty.new(2)
	var vitals := MedVitals.new()
	var view: CasualtyView = view_script.new()
	view.seed_value = 3
	root.add_child(view)
	view.setup_man(man, casualty, vitals)
	view.may_rise = false
	var gore := BenchGore.new()
	root.add_child(gore)
	gore.setup(view, casualty, vitals)
	view.live(0.001)
	var thigh := view.joint(SoldierView.L_THIGH).lerp(view.joint(SoldierView.L_SHIN), 0.4)
	var front := man.ahead()
	casualty.add_path([{"part": "thigh_l", "deposit_j": 900.0, "depth": 0.1, "bone": true, "cut": true, "organs": [], "exit": true}])
	casualty.dead = false
	casualty.wounds[0]["pin"] = view.pin(thigh + front * 0.07)
	var told := var_to_str(casualty.wounds[0]["bleed"])
	view._fall()
	gore.burst(thigh + front * 0.07, thigh - front * 0.07, -front, true, 1.0)
	_check(gore.drops() > 20, "a hit throws blood out")
	var seen := func(seconds: float) -> void:
		for i in range(int(seconds / TICK)):
			casualty.shock = minf(casualty.shock, 0.6)
			casualty.step(TICK)
			vitals.step(casualty, TICK)
			await _tick(view)
			gore.step(TICK)
	await seen.call(20.0)
	var early: float = gore.pooled()
	await seen.call(30.0)
	var later: float = gore.pooled()
	_check(early > 0.01 and later > early, "pools grow under him while he bleeds (%.2f then %.2f m2)" % [early, later])
	casualty.treat("tourniquet", false, casualty.wounds[0])
	await seen.call(8.0)
	var tied: float = gore.pooled()
	await seen.call(20.0)
	_check(gore.pooled() - tied < 0.02, "and all but stop under a tourniquet (%.2f then %.2f m2)" % [tied, gore.pooled()])
	_check(told == var_to_str(casualty.wounds[0]["bleed"]), "drawing it changes nothing in his record")
	gore.set_on(false)
	_check(not gore.visible, "and it can be switched off")
	gore.clear()
	_check(gore.drops() == 0 and gore.marks() == 0 and gore.pool_widths().is_empty(), "a new man starts clean")
	view.queue_free()
	gore.queue_free()
