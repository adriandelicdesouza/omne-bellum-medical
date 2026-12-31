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

	# Thigh artery with 1400 J: 0.008 x 1.2 x (0.7 to 1.3) + 0.012 = 0.0187 to 0.0245 of his blood a second.
	# He is down once 0.38 is gone (15 to 21 s) and dead once 0.55 is gone (22 to 30 s).
	var man_a := _shot_in("thigh_l", true, [])
	man_a.step(14.0)
	_check(man_a.condition() == MedCasualty.HURT, "a cut thigh artery leaves him up for 14 s")
	man_a.step(8.0)
	_check(man_a.condition() == MedCasualty.DOWN, "and down by 22 s")
	_run(man_a, 10.0)
	_check(man_a.dead, "and dead by 32 s if nobody helps")

	var man_b := _shot_in("thigh_l", true, [])
	_check(man_b.treat("bandage") == "", "a bandage can be tried on it")
	_run(man_b, 120.0)
	_check(man_b.dead, "a thigh artery kills despite a bandage")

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

	print("%d failed" % _failed)
	quit(1 if _failed > 0 else 0)
