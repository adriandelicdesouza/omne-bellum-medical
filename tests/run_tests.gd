extends SceneTree
## godot --headless -s tests/run_tests.gd

var _failed: int = 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
	print(("ok   " if ok else "FAIL ") + what)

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
	_check(casualty.describe(BodyModel.WORDS)[0] == "Left Thigh: bone broken, artery cut, stayed in", "a wound reads in plain words")
	_check(casualty.struck().has("artery:thigh_l") and casualty.struck().has("bone:thigh_l"), "what was struck is listed")
	casualty.clear()
	_check(casualty.wounds.is_empty(), "clearing empties the record")

	print("%d failed" % _failed)
	quit(1 if _failed > 0 else 0)
