extends "res://tools/train/practice.gd"
## Judges a trained net without the trainer's noise: how many of a crowd get up and stay up, and how.
##   godot --headless --fixed-fps 30 --path . -s tools/train/judge.gd -- <net.json> <bodies> <seed> [start 0-1] [goal] [strength]
## Goal 9 is the whole way up by his hands: onto his front, onto hands and knees, onto his feet.

func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var net := MotorNet.load_from(args[0])
	var many := int(args[1])
	dice.seed = int(args[2])
	var start := int(args[3]) if args.size() > 3 else 1
	var goal := int(args[4]) if args.size() > 4 else 0
	var chain := goal == 9
	goal = 2 if chain else goal
	for i in many:
		var b := PhysBody.new()
		root.add_child(b)
		b.build(0.0)
		if i > 0:
			b.get_child(0).free()
		men.append(b)
		state.append({})
	await _drop_them()
	var up_at := PackedFloat32Array()
	var stay := PackedFloat32Array()
	for i in many:
		_begin(i)
		while state[i]["start"] != start:
			_begin(i)
		state[i]["goal"] = goal
		men[i].body["chest"].constant_force = Vector3.ZERO # nobody helps him here
		if args.size() > 5:
			state[i]["strength"] = float(args[5])
			state[i]["limbs"] = PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
		up_at.append(-1.0)
		stay.append(0.0)
	var worst_push := 0.0
	var leaned := PackedFloat32Array() # seconds with a seventh of his weight or more on his hands before he is up
	var most := PackedFloat32Array()
	var kicked := PackedFloat32Array() # how high a foot went while his hips were down
	for list in [leaned, most, kicked]:
		list.resize(many)
	var worth := 0.0
	var past := 0.0
	var held := PackedFloat32Array()
	held.resize(many)
	var fours := [0, 0.0, 0]
	for t in 360:
		for i in many:
			var s := state[i]
			var answer := net.run(MotorNet.senses(men[i], 0.0, s["goal"], s["strength"] * s["effort"], s["limbs"], s["pulls"]))
			MotorNet.pull(men[i], answer, s["pulls"], s["strength"] * s["effort"], s["limbs"])
		for k in MotorNet.EVERY:
			await physics_frame
			if Engine.get_physics_frames() % MotorNet.EVERY == 0:
				break
		while Engine.get_physics_frames() % MotorNet.EVERY != 0:
			await physics_frame
		for i in many:
			state[i]["effort"] = minf(1.0, state[i]["effort"] + 1.0 / 30.0 / Will.STIR)
			worth += _worth(i) / (360.0 * many)
			worst_push = maxf(worst_push, men[i].speed())
			past = maxf(past, men[i].past_limits()[0])
			if state[i]["goal"] == 1 and state[i]["done"]:
				fours[0] += 1
				fours[1] += men[i].on_hands()
			if chain and state[i]["goal"] != 0:
				held[i] = held[i] + 1.0 if state[i]["done"] else 0.0
				if held[i] > 9.0:
					fours[2] += int(state[i]["goal"] == 1)
					state[i]["goal"] = 1 if state[i]["goal"] == 2 else 0
					held[i] = 0.0
				state[i]["done"] = false
			if up_at[i] < 0.0:
				var share := men[i].on_hands()
				leaned[i] += 1.0 / 30.0 if share > 0.15 else 0.0
				most[i] = maxf(most[i], share)
				if men[i].at("hips").origin.y < 0.45:
					kicked[i] = maxf(kicked[i], maxf(men[i].point("foot_l", MotorNet.POINTS[5][1]).y, men[i].point("foot_r", MotorNet.POINTS[6][1]).y))
			if state[i]["done"]:
				if up_at[i] < 0.0:
					up_at[i] = t / 30.0
				if t >= 300:
					stay[i] += 1.0 / 60.0
		if t % 45 == 0:
			var line := "%4.1f s " % (t / 30.0)
			for i in mini(many, 10):
				line += " %.2f/%.2f" % [men[i].at("hips").origin.y, men[i].at("head").origin.y]
			print(line)
	var up := 0
	var times := 0.0
	for i in many:
		if stay[i] > 0.8:
			up += 1
			times += up_at[i]
	var used := 0
	var on := 0.0
	var top := 0.0
	var kick := 0.0
	for i in many:
		if stay[i] > 0.8:
			used += int(leaned[i] >= 0.5)
			on += leaned[i] / maxi(1, up)
			top += most[i] / maxi(1, up)
			kick += kicked[i] / maxi(1, up)
	if fours[0] > 0:
		print("on hands and knees: %.0f%% of his weight on his hands%s" % [100.0 * fours[1] / fours[0], ", %d of %d got that far" % [fours[2], many] if chain else ""])
	print("hands: %d of the %d who got up leaned on them for half a second or more; %.1f s on average, at most %.0f%% of his weight; feet kicked up to %.2f m" % [used, up, on, top * 100.0, kick])
	print("start %d goal %s: %d of %d there at the end, first there after %.1f s on average; worth %.2f, fastest part %.1f m/s, worst joint %.0f degrees past" % [start, "up by his hands" if chain else MotorNet.GOALS[goal], up, many, times / maxf(1.0, up), worth, worst_push, past])
	quit()
