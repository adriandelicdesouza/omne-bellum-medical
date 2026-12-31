extends SceneTree
## Pictures of what is inside him and of the armour, standing and fallen. Needs a window:
##   godot --path . -s tools/inside.gd -- <out_dir>

const CELL := Vector2i(500, 620)

func _initialize() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	root.size = CELL
	var bench: Node3D = load("res://bench/bench.gd").new()
	root.add_child(bench)
	await process_frame
	bench.set_process(false)
	for c in bench.get_children():
		if c is CanvasLayer:
			c.visible = false
	var view: CasualtyView = bench.view
	view.seed_value = 7
	var sheet := Image.create(CELL.x * 4, CELL.y * 2, false, Image.FORMAT_RGB8)
	# Top row: inside, from the front, the side and close on the chest, then armour. Bottom: the same, fallen.
	for row in range(2):
		if row == 1:
			bench.clear()
			view.may_rise = false
			view._fall()
			bench.casualty.pain = 0.9
			bench.casualty.add_path([{"part": "shin_l", "deposit_j": 300.0, "depth": 0.1, "bone": true, "cut": false, "organs": [], "exit": true}])
			for i in range(420):
				bench.casualty.pain = 0.8
				bench.advance(1.0 / 60.0)
				view.live(1.0 / 60.0)
		for col in range(4):
			bench.dress("modern_ceramic" if col == 3 else "none")
			bench.set_inside(col < 3)
			for i in range(3):
				await process_frame
			var middle := view.joint(SoldierView.CHEST).lerp(view.joint(SoldierView.HIPS), 0.55)
			if row == 0 and col != 2 and col != 3:
				middle = view.joint(SoldierView.HIPS)
			var far: float = [2.4, 2.4, 1.0, 1.7][col] if row == 0 else [2.3, 2.3, 1.3, 1.8][col]
			var turn: float = [0.0, 1.5, 0.15, 0.5][col]
			var tilt: float = 0.08 if row == 0 else (1.35 if col != 1 else 0.3)
			var front: Vector3 = bench.man.ahead().rotated(Vector3.UP, turn)
			bench.camera.position = middle + (front * cos(tilt) + Vector3.UP * sin(tilt)) * far
			bench.camera.look_at(middle)
			await process_frame
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			shot.resize(CELL.x, CELL.y)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(col * CELL.x, row * CELL.y))
	sheet.save_png("%s/inside.png" % dir)
	quit()
