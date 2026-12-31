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

	var well := MedCasualty.new()
	var read := MedVitals.target(well)
	_check(read["heart"] == 75.0 and read["systolic"] == 120.0 and read["oxygen"] == 98.0, "a whole man reads 75, 120 and 98")
	well.blood = 0.7 # 0.3 lost: 75 + 57 = 132, 120 - 0.15 x 120 = 102
	read = MedVitals.target(well)
	_check(absf(read["heart"] - 132.0) < 0.1 and absf(read["systolic"] - 102.0) < 0.1, "three tenths lost: fast pulse, low pressure")

	# A whole operation by hand on the field: a torn thigh artery, with the pointer
	var table := _shot_in("thigh_l", true, [])
	var field := SurgeryField.new()
	field.casualty = table
	field.open(table.wounds[0])
	field.tool = "suture"
	field.press(field.targets()[0])
	_check(table.wounds[0]["done"].is_empty(), "the wrong instrument does not count")
	field.tool = "clamp"
	field.press(field._bleeder())
	field.tool = "suture"
	for p in field.targets().duplicate():
		field.press(p)
	field.tool = "release"
	field.press(field._bleeder())
	_check(MedCasualty.repaired(table.wounds[0]) and table.bleeding() == 0.0, "clamp, four stitches and unclamp repair the artery")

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
			"cut_open", "draw_out":
				field.press(t[0])
				for i in range(1, 11):
					field.drag(t[0].lerp(t[1], i / 10.0))
			"stitch":
				for p in t:
					field.press(p)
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

## The posed body: after the view is in the tree.
func _finish() -> void:
	await process_frame
	var view_script: GDScript = load("res://bench/casualty_view.gd")
	var worst := {"knee": 0.0, "spread": 0.0, "flex_hi": 0.0, "flex_lo": 0.0, "elbow": 0.0, "trunk": 0.0, "under": 0.0}
	var seen: Dictionary = {}
	var deep: Dictionary = {} # which part in which: the deepest it ever went
	var frames_all := 0
	var frames_over := 0
	var raised_past := 0.0
	var turned_past := 0.0
	for case in [["thigh_l", true, 1], ["shin_r", true, 2], ["forearm_r", true, 3], ["lower_torso", false, 4], ["upper_torso", false, 5], ["head", false, 6], ["thigh_r", true, 7]]:
		var man := Rifleman.new()
		var casualty := MedCasualty.new(case[2])
		var vitals := MedVitals.new()
		var view: CasualtyView = view_script.new()
		view.seed_value = case[2]
		root.add_child(view)
		view.setup_man(man, casualty, vitals)
		view.may_rise = false # these are about how he lies; getting up is tested after
		view.live(0.001)
		casualty.add_path([{"part": case[0], "deposit_j": 300.0, "depth": 0.1, "bone": case[1], "cut": false, "organs": [], "exit": true}])
		casualty.dead = false
		view._fall()
		var clock := 0.0
		while clock < 60.0:
			casualty.shock = minf(casualty.shock, 0.6)
			casualty.blood = maxf(casualty.blood, 0.8)
			casualty.pain = maxf(casualty.pain, 0.7)
			vitals.step(casualty, 1.0 / 30.0)
			view.live(1.0 / 30.0)
			clock += 1.0 / 30.0
			if clock < 0.5:
				continue
			if view.motion != null:
				seen[view.motion.doing] = true
			var at := view._at
			var hips: Basis = view._turned[SoldierView.HIPS]
			for thigh in [SoldierView.L_THIGH, SoldierView.R_THIGH]:
				var side := -1.0 if thigh == SoldierView.L_THIGH else 1.0
				var down := hips.transposed() * (at[thigh + 1] - at[thigh]).normalized()
				worst["knee"] = maxf(worst["knee"], rad_to_deg((at[thigh + 1] - at[thigh]).angle_to(at[thigh + 2] - at[thigh + 1])))
				worst["spread"] = maxf(worst["spread"], rad_to_deg(asin(clampf(down.x * side, -1.0, 1.0))))
				var flex := rad_to_deg(atan2(-down.z, -down.y))
				if flex > -90.0:
					worst["flex_hi"] = maxf(worst["flex_hi"], flex)
					worst["flex_lo"] = minf(worst["flex_lo"], flex)
			var chest_into: Basis = (view._turned[SoldierView.CHEST] as Basis).transposed()
			for arm in [SoldierView.L_ARM, SoldierView.R_ARM]:
				var a := PainMotion.shoulder_angles(chest_into * (at[arm + 1] - at[arm]), chest_into * (at[arm + 2] - at[arm + 1]), -1.0 if arm == SoldierView.L_ARM else 1.0)
				raised_past = maxf(raised_past, a[0] - PainMotion.shoulder_most(a[1]))
				if not is_nan(a[2]):
					turned_past = maxf(turned_past, maxf(a[2] - PainMotion.TURN_OUT, -PainMotion.TURN_IN - a[2]))
			var through: Array = view.overlap()
			if view.motion != null:
				deep[through[1]] = maxf(deep.get(through[1], 0.0), through[0])
				frames_all += 1
				if through[0] > 0.03:
					frames_over += 1
			for arm in [SoldierView.L_ARM, SoldierView.R_ARM]:
				worst["elbow"] = maxf(worst["elbow"], rad_to_deg((at[arm + 1] - at[arm]).angle_to(at[arm + 2] - at[arm + 1])))
			worst["trunk"] = maxf(worst["trunk"], rad_to_deg((hips * Vector3.UP).angle_to(view._turned[SoldierView.CHEST] * Vector3.UP)))
			if view.motion != null:
				for b in [SoldierView.HIPS, SoldierView.HEAD, SoldierView.L_FOOT, SoldierView.R_FOOT, SoldierView.L_SHIN, SoldierView.R_SHIN, SoldierView.L_HAND, SoldierView.R_HAND]:
					worst["under"] = maxf(worst["under"], -at[b].y)
		view.queue_free()
	print("     worst angles %s" % worst)
	print("     behaviours seen %s" % [seen.keys()])
	_check(worst["knee"] <= 146.0, "no knee bends past 145 degrees")
	_check(worst["spread"] <= 41.0, "no leg spreads past 40 degrees")
	_check(worst["flex_hi"] <= 121.0 and worst["flex_lo"] >= -27.0, "no hip goes past its range")
	_check(worst["elbow"] <= 146.0, "no elbow bends past 145 degrees")
	_check(worst["trunk"] <= 62.0, "the trunk does not fold past its range")
	_check(worst["under"] < 0.03, "nothing goes into the ground")
	_check(seen.size() >= 7, "he does many different things")
	var listed: Array = deep.keys()
	listed.sort_custom(func(a: String, b: String) -> bool: return deep[a] > deep[b])
	for name in listed.slice(0, 8):
		print("     %.3f m  %s" % [deep[name], name])
	print("     %d of %d moments past 3 cm; shoulder past by %.1f, turned past by %.1f degrees" % [frames_over, frames_all, raised_past, turned_past])
	_check(raised_past < 1.5 and turned_past < 1.5, "no shoulder leaves its range")
	_check(not listed.is_empty() and deep[listed[0]] < 0.05 and frames_over < frames_all / 200, "no part of him goes into another or into the ground")
	_gets_up(view_script)
	_bleeds_to_see(view_script)
	_every_behaviour(view_script)
	print("%d failed" % _failed)
	quit(1 if _failed > 0 else 0)

## A man shot, down, and left alone for forty seconds. Returns {view, casualty, up (whether he ended on his
## feet), head (its height then), deep, raised, turned, step (the furthest any joint moved in one tick)}.
func _left_alone(view_script: GDScript, part: String, bone: bool, blood: float, on_face: bool) -> Dictionary:
	var man := Rifleman.new()
	var casualty := MedCasualty.new(2)
	var vitals := MedVitals.new()
	var view: CasualtyView = view_script.new()
	view.seed_value = 3
	root.add_child(view)
	view.setup_man(man, casualty, vitals)
	view.live(0.001)
	casualty.add_path([{"part": part, "deposit_j": 150.0, "depth": 0.1, "bone": bone, "cut": false, "organs": [], "exit": true}])
	casualty.blood = blood
	view._fall()
	var out := {"deep": 0.0, "raised": 0.0, "turned": 0.0, "step": 0.0, "where": "", "rose": false, "fell_again": false}
	var before := PackedVector3Array()
	var stood := false
	for i in range(40 * 30):
		casualty.shock = minf(casualty.shock, 0.6)
		casualty.blood = blood
		casualty.step(1.0 / 30.0)
		casualty.blood = blood
		vitals.step(casualty, 1.0 / 30.0)
		view.live(1.0 / 30.0)
		if on_face and view.motion != null and i < 60:
			view.motion.lie = "front"
		if not view.rising.is_empty():
			out["rose"] = true
		if stood and view.limp != null:
			out["fell_again"] = true
		stood = stood or (bool(out["rose"]) and view.limp == null and view.rising.is_empty())
		if view.limp == null:
			var into: Basis = (view._turned[SoldierView.CHEST] as Basis).transposed()
			for arm in [SoldierView.L_ARM, SoldierView.R_ARM]:
				var a := PainMotion.shoulder_angles(into * (view._at[arm + 1] - view._at[arm]), into * (view._at[arm + 2] - view._at[arm + 1]), -1.0 if arm == SoldierView.L_ARM else 1.0)
				out["raised"] = maxf(out["raised"], a[0] - PainMotion.shoulder_most(a[1]))
			var through: Array = view.overlap()
			if through[0] > out["deep"]:
				out["deep"] = through[0]
				out["where"] = through[1]
		var now := PackedVector3Array()
		for b in [SoldierView.HIPS, SoldierView.HEAD, SoldierView.L_HAND, SoldierView.R_HAND, SoldierView.L_FOOT, SoldierView.R_FOOT]:
			now.append(view.joint(b))
		if not before.is_empty() and (not view.rising.is_empty() or (stood and view.limp == null)):
			for j in range(now.size()):
				if now[j].distance_to(before[j]) > 0.2:
					print("       jump %.2f joint %d at %.2f s rise %d blend %.2f" % [now[j].distance_to(before[j]), j, i / 30.0, view._rise_at if not view.rising.is_empty() else -1, view._blend])
				out["step"] = maxf(out["step"], now[j].distance_to(before[j]))
		before = now
	out["up"] = view.limp == null and view.rising.is_empty()
	out["head"] = view.joint(SoldierView.HEAD).y
	view.queue_free()
	return out

func _gets_up(view_script: GDScript) -> void:
	for case in [["a flesh wound in the arm, on his back", "forearm_r", false, 0.95, false], ["a flesh wound in the leg", "thigh_l", false, 0.9, false], ["a wound in the arm, on his face", "upper_arm_l", false, 0.92, true]]:
		var got := _left_alone(view_script, case[1], case[2], case[3], case[4])
		print("     %s: head %.2f m, %.3f m %s, moved %.2f m in a tick at most" % [case[0], got["head"], got["deep"], got["where"], got["step"]])
		_check(got["up"] and got["head"] > 1.3, "with %s he gets up on his feet" % case[0])
		_check(got["deep"] < 0.07 and got["raised"] < 1.5, "and nothing goes through him on the way")
		_check(got["step"] < 0.25, "and nothing jumps")
	var broken := _left_alone(view_script, "shin_l", true, 0.95, false)
	_check(not broken["rose"] and not broken["up"] and broken["head"] < 0.8, "with a broken leg he stays down")
	var pale := _left_alone(view_script, "forearm_r", false, 0.62, false)
	_check(not pale["rose"], "bled nearly to fainting he does not try")
	var light := _left_alone(view_script, "forearm_r", false, 0.73, false)
	_check(light["rose"] and light["fell_again"], "with much blood gone he gets up and goes down again")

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
		for i in range(int(seconds * 30.0)):
			casualty.shock = minf(casualty.shock, 0.6)
			casualty.step(1.0 / 30.0)
			vitals.step(casualty, 1.0 / 30.0)
			view.live(1.0 / 30.0)
			gore.step(1.0 / 30.0)
	seen.call(20.0)
	var early: float = gore.pooled()
	seen.call(30.0)
	var later: float = gore.pooled()
	_check(early > 0.01 and later > early, "pools grow under him while he bleeds (%.2f then %.2f m2)" % [early, later])
	casualty.treat("tourniquet", false, casualty.wounds[0])
	seen.call(8.0)
	var tied: float = gore.pooled()
	seen.call(20.0)
	_check(gore.pooled() - tied < 0.02, "and all but stop under a tourniquet (%.2f then %.2f m2)" % [tied, gore.pooled()])
	_check(told == var_to_str(casualty.wounds[0]["bleed"]), "drawing it changes nothing in his record")
	gore.set_on(false)
	_check(not gore.visible, "and it can be switched off")
	gore.clear()
	_check(gore.drops() == 0 and gore.marks() == 0 and gore.pool_widths().is_empty(), "a new man starts clean")
	view.queue_free()
	gore.queue_free()

## Upright with his rifle and flinching, then every behaviour on every side he can lie on: nothing passes through
## him or the ground, and no shoulder leaves its range.
func _every_behaviour(view_script: GDScript) -> void:
	var out := {"deep": 0.0, "where": "", "past": 0.0, "over": 0, "all": 0}
	var measure := func(view: CasualtyView, count_overlap: bool) -> void:
		var into: Basis = (view._turned[SoldierView.CHEST] as Basis).transposed()
		for arm in [SoldierView.L_ARM, SoldierView.R_ARM]:
			var a := PainMotion.shoulder_angles(into * (view._at[arm + 1] - view._at[arm]), into * (view._at[arm + 2] - view._at[arm + 1]), -1.0 if arm == SoldierView.L_ARM else 1.0)
			out["past"] = maxf(out["past"], a[0] - PainMotion.shoulder_most(a[1]))
			if not is_nan(a[2]):
				out["past"] = maxf(out["past"], maxf(a[2] - PainMotion.TURN_OUT, -PainMotion.TURN_IN - a[2]))
		if not count_overlap:
			return
		var through: Array = view.overlap()
		out["all"] += 1
		if through[0] > 0.03:
			out["over"] += 1
		if through[0] > out["deep"]:
			out["deep"] = through[0]
			out["where"] = through[1]
	for roll in [0.0, 180.0, 80.0, -80.0]:
		var man := Rifleman.new()
		var casualty := MedCasualty.new(4)
		var vitals := MedVitals.new()
		var view: CasualtyView = view_script.new()
		view.seed_value = 9
		root.add_child(view)
		view.setup_man(man, casualty, vitals)
		view.may_rise = false
		view.live(0.001)
		view.wince(1.0)
		for i in range(30):
			view.live(1.0 / 30.0)
			measure.call(view, false)
		casualty.add_path([{"part": "thigh_r", "deposit_j": 200.0, "depth": 0.1, "bone": true, "cut": false, "organs": [], "exit": true}])
		casualty.dead = false
		casualty.shock = 0.0
		view._fall()
		for i in range(150):
			view.live(1.0 / 30.0)
		if view.motion == null:
			view._take_up()
		for doing in ["stunned", "curl", "arch", "hug_leg", "cradle", "hold_head", "rock", "prop", "reach", "drag", "rest", "stiff", "limp"]:
			var from := view.motion.angle.duplicate()
			from[PainMotion.ROLL] = roll
			view.motion.start(from)
			view.motion.doing = doing
			view.motion.stiffness = 40.0
			for i in range(90):
				view.motion._left = 5.0
				casualty.pain = 0.9
				casualty.shock = 0.0
				casualty.blood = 0.9
				if doing == "stiff" or doing == "limp":
					view.motion.doing = doing
					view.motion._pose({"breaths": 20.0, "side": 1.0, "zone": "leg", "air": 1.0})
				view.live(1.0 / 30.0)
				if i > 20:
					measure.call(view, true)
		view.queue_free()
	print("     every behaviour: %.3f m %s at most, %d of %d past 3 cm, shoulders past by %.1f degrees" % [out["deep"], out["where"], out["over"], out["all"], out["past"]])
	_check(out["past"] < 1.5, "standing or lying, in every behaviour, no shoulder leaves its range")
	_check(out["deep"] < 0.06 and out["over"] < out["all"] / 100, "and in none of them does he pass through himself or the ground")
