extends "res://tools/train/practice.gd"
## Judges a trained net without the trainer's noise: how many of a crowd get up and stay up, and how.
##   godot --headless --fixed-fps 30 --path . -s tools/train/judge.gd -- <net.json> <bodies> <seed> [start 0-1] [goal] [strength]
## Goals 9 and up are whole ways, practice.gd's PATHS in turn.

func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var net := MotorNet.load_from(args[0])
	var many := int(args[1])
	dice.seed = int(args[2])
	var start := int(args[3]) if args.size() > 3 else 1
	var goal := int(args[4]) if args.size() > 4 else 0
	var chain := goal >= 9
	var path: Array = PATHS[goal - 9][1] if chain else [goal]
	var called: String = PATHS[goal - 9][0] if chain else MotorNet.GOALS[goal]
	goal = path[0]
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
		state[i]["way"] = -1
		state[i]["step"] = 0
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
	var split := PackedFloat32Array() # the widest his thighs were apart while he rose, degrees
	var wide := PackedFloat32Array() # and his feet, metres
	var stance := PackedFloat32Array() # his feet at the end
	for list in [leaned, most, kicked, split, wide, stance]:
		list.resize(many)
	var side := PackedFloat32Array() # the widest his feet were apart sideways, across his hips, while he rose
	var out_by := PackedFloat32Array() # and the furthest a thigh went out to the side, degrees
	side.resize(many)
	out_by.resize(many)
	var air := [0, 0] # moments on hands and knees, and those with a foot held up off the ground
	var worth := 0.0
	var past := 0.0
	var held := PackedFloat32Array()
	held.resize(many)
	var fours := [0, 0.0, 0]
	for t in 420:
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
			worth += _worth(i) / (420.0 * many)
			worst_push = maxf(worst_push, men[i].speed())
			past = maxf(past, men[i].past_limits()[0])
			if state[i]["goal"] == 1 and state[i]["done"]:
				fours[0] += 1
				fours[1] += men[i].on_hands()
			if chain and state[i]["goal"] != 0:
				held[i] = held[i] + 1.0 if state[i]["done"] else 0.0
				if held[i] > 9.0:
					fours[2] += int(state[i]["goal"] == 1)
					state[i]["step"] += 1
					state[i]["goal"] = path[state[i]["step"]] + (i % 2 if path[state[i]["step"]] == 4 else 0)
					held[i] = 0.0
				state[i]["done"] = false
			var feet: Vector3 = men[i].at("foot_l").origin - men[i].at("foot_r").origin
			stance[i] = Vector2(feet.x, feet.z).length()
			if up_at[i] < 0.0 and men[i].at("hips").origin.y > 0.28:
				split[i] = maxf(split[i], rad_to_deg(men[i].at("thigh_l").basis.y.angle_to(men[i].at("thigh_r").basis.y)))
				wide[i] = maxf(wide[i], stance[i])
				var right := men[i].at("hips").basis.x
				side[i] = maxf(side[i], absf(feet.dot(Vector3(right.x, 0.0, right.z).normalized())))
				for leg in ["thigh_l", "thigh_r"]:
					out_by[i] = maxf(out_by[i], rad_to_deg(asin(clampf(absf((Basis(men[i].turn_of(leg)) * Vector3.DOWN).x), 0.0, 1.0))))
			if up_at[i] < 0.0 and -men[i].at("hips").basis.z.y < -0.5 and men[i].at("hips").origin.y > 0.35 and men[i].at("hips").origin.y < 0.7:
				air[0] += 1
				air[1] += int(maxf(men[i].at("foot_l").origin.y, men[i].at("foot_r").origin.y) > 0.25)
			if up_at[i] < 0.0:
				var share := men[i].on_hands()
				leaned[i] += 1.0 / 30.0 if share > 0.15 else 0.0
				most[i] = maxf(most[i], share)
				if men[i].at("hips").origin.y < 0.45:
					kicked[i] = maxf(kicked[i], maxf(men[i].point("foot_l", MotorNet.POINTS[5][1]).y, men[i].point("foot_r", MotorNet.POINTS[6][1]).y))
			if state[i]["done"]:
				if up_at[i] < 0.0:
					up_at[i] = t / 30.0
				if t >= 360:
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
	var sums := [0.0, 0.0, 0.0]
	for i in many:
		if stay[i] > 0.8:
			for k in 3:
				sums[k] += [split, wide, stance][k][i] / maxi(1, up)
	print("legs: thighs up to %.0f degrees apart while rising, feet up to %.2f m apart; %.2f m apart at the end" % sums)
	var spread := [[], []]
	for i in many:
		if stay[i] > 0.8:
			spread[0].append(side[i])
			spread[1].append(out_by[i])
	var stuck := {}
	for i in many:
		if stay[i] <= 0.8:
			var at := MotorNet.GOALS[state[i]["goal"]] + (" after being up" if up_at[i] >= 0.0 else "")
			stuck[at] = int(stuck.get(at, 0)) + 1
	if not stuck.is_empty():
		print("those who did not were at: ", stuck)
	if up > 0:
		spread[0].sort()
		spread[1].sort()
		print("sideways while rising: feet %.2f m apart for the middle man, %.2f for the worst; thigh out %.0f degrees, %.0f for the worst; %d of %d kept their feet within 0.5 m" % [spread[0][up / 2], spread[0][-1], spread[1][up / 2], spread[1][-1], spread[0].filter(func(x: float) -> bool: return x < 0.5).size(), up])
	print("on hands and knees a foot was up off the ground %.0f%% of the time" % (100.0 * air[1] / maxi(1, air[0])))
	print("hands: %d of the %d who got up leaned on them for half a second or more; %.1f s on average, at most %.0f%% of his weight; feet kicked up to %.2f m" % [used, up, on, top * 100.0, kick])
	print("start %d goal %s: %d of %d there at the end, first there after %.1f s on average; worth %.2f, fastest part %.1f m/s, worst joint %.0f degrees past" % [start, called, up, many, times / maxf(1.0, up), worth, worst_push, past])
	quit()
