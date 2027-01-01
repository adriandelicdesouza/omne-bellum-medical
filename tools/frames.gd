extends SceneTree
## Frame sheets of the casualty over time, to judge how he moves. Needs a window (not --headless):
##   godot --path . -s tools/frames.gd -- <out_dir> <case> [seed]
## Cases: thigh, gut, arm, shin, head, dying, face (on his face), rise (getting up). Writes <case>.png:
## twelve rows, three views in each.

const CASES: Dictionary = {
	"thigh": {"part": "thigh_l", "organs": [], "bone": true, "cut": false},
	"gut": {"part": "lower_torso", "organs": ["gut"], "bone": false, "cut": false},
	"arm": {"part": "forearm_r", "organs": [], "bone": true, "cut": false},
	"shin": {"part": "shin_r", "organs": [], "bone": true, "cut": false},
	"head": {"part": "head", "organs": [], "bone": false, "cut": false},
	"dying": {"part": "thigh_r", "organs": [], "bone": false, "cut": true, "every": 14.0},
	"face": {"part": "lower_torso", "organs": ["gut"], "bone": false, "cut": false, "every": 2.0, "lie": "front"},
	"rise": {"part": "forearm_r", "organs": [], "bone": false, "cut": false, "every": 0.6, "rises": true, "calm": true},
}
const VIEWS: Array = [[0.0, 0.35], [1.55, 0.12], [0.3, 1.45]] ## [turn, tilt]: front, side, above
const CELL := Vector2i(400, 300)

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0]
	var which: String = args[1]
	root.size = CELL
	var bench: Node3D = load("res://bench/bench.gd").new()
	root.add_child(bench)
	await process_frame
	bench.set_process(false)
	for c in bench.get_children():
		if c is CanvasLayer:
			c.visible = false
	var view: CasualtyView = bench.view
	view.seed_value = int(args[2]) if args.size() > 2 else 7
	var casualty: MedCasualty = bench.casualty
	var spec: Dictionary = CASES[which]
	var w := {"part": spec["part"], "deposit_j": 500.0, "depth": 0.1, "bone": spec["bone"], "cut": spec["cut"], "organs": spec["organs"], "exit": true}
	casualty.add_path([w])
	casualty.dead = false
	var joints := view.hit_joints()
	var at: int = {"thigh_l": HitBody.L_THIGH, "thigh_r": HitBody.R_THIGH, "shin_r": HitBody.R_SHIN, "forearm_r": HitBody.R_FOREARM, "head": HitBody.HEAD}.get(spec["part"], HitBody.HIPS)
	casualty.wounds[0]["pin"] = view.pin(joints[at].lerp(joints[at + 1], 0.45) if at != HitBody.HEAD and at != HitBody.HIPS else joints[at])
	var front: Vector3 = bench.man.ahead()
	var spot: Vector3 = view.pinned(casualty.wounds[0]["pin"])
	casualty.wounds[0]["pin"] = view.pin(spot + front * 0.07) # on his skin, not at the bone
	bench.gore.burst(spot + front * 0.07, spot - front * 0.07, -front, true, 1.0)
	view._fall() # takes his legs from under him
	casualty.pain = 0.9 if not spec.get("calm", false) else 0.2
	var every: float = spec.get("every", 1.0)
	var from: float = spec.get("from", 0.0)
	var rows := 12
	var sheet := Image.create(CELL.x * 3, CELL.y * rows, false, Image.FORMAT_RGB8)
	var clock := 0.0
	if spec.get("rises", false): # until he stirs
		from = 1000.0
	for row in range(rows):
		while clock < from + (row + 1) * every:
			var dt := 1.0 / 120.0
			casualty.shock = minf(casualty.shock, 0.6) # he stays awake
			if not spec.get("calm", false):
				casualty.pain = maxf(casualty.pain, 0.8)
			if spec.has("lie") and view.phys != null and clock < dt * 2.0: # throw him that way
				(view.phys.body["chest"] as RigidBody3D).apply_central_impulse(bench.man.ahead() * (60.0 if spec["lie"] == "front" else -60.0))
			if which != "dying":
				casualty.blood = maxf(casualty.blood, 0.8)
			await physics_frame
			bench.advance(dt)
			view.live(dt)
			bench._place_inside() # the helmet goes with his head
			clock += dt
			if from == 1000.0 and (view.will.trying or clock > 90.0):
				from = clock + 0.2
		for v in range(3):
			var middle := view.joint(SoldierView.CHEST).lerp(view.joint(SoldierView.HIPS), 0.6)
			front = bench.man.ahead().rotated(Vector3.UP, VIEWS[v][0])
			bench.camera.position = middle + (front * cos(VIEWS[v][1]) + Vector3.UP * sin(VIEWS[v][1])) * 2.6
			bench.camera.look_at(middle)
			await process_frame
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			shot.resize(CELL.x, CELL.y)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(v * CELL.x, row * CELL.y))
		var doing: String = view.motion.doing if view.will.words() == "" else view.will.words()
		if view.on_feet:
			doing = "on his feet"
		print("%5.1f s  %s  blood %.2f" % [clock, doing, casualty.blood])
	sheet.save_png("%s/%s.png" % [dir, which])
	quit()
