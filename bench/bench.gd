extends Node3D
## The test bench: one casualty, any weapon, any angle. Click on him to shoot from where you look.

## Instruments in surgery mode, by key: [step, what it is called].
const TOOLS: Dictionary = {KEY_Q: ["clamp", "clamp"], KEY_E: ["suture", "suture"], KEY_R: ["release", "release clamp"],
	KEY_Y: ["cut_open", "scalpel"], KEY_U: ["draw_out", "forceps"], KEY_I: ["stitch", "stitch"], KEY_O: ["pack_organ", "pack organ"],
	KEY_P: ["drain", "drain"], KEY_G: ["set_bone", "set bone"], KEY_H: ["cast", "plaster"], KEY_J: ["clean", "clean"]}
const STANCES: Dictionary = {KEY_1: 1.0, KEY_2: 0.5, KEY_3: 0.0}
const RANGES: Array[float] = [10.0, 50.0, 100.0, 300.0, 500.0]
const COLOURS: Dictionary = {"brain": Color(0.72, 0.55, 0.55), "heart": Color(0.55, 0.06, 0.07), "lung": Color(0.74, 0.45, 0.45),
	"liver": Color(0.36, 0.13, 0.09), "gut": Color(0.70, 0.52, 0.36), "artery": Color(0.80, 0.08, 0.06), "spine": Color(0.80, 0.76, 0.62), "bone": Color(0.80, 0.76, 0.62)}
const STRUCK := Color(1.0, 0.82, 0.1)
const TRACK := Color(0.95, 0.97, 1.0)

var man := Rifleman.new()
var casualty := MedCasualty.new()
var view: CasualtyView
var camera := Camera3D.new()
var inside_view: bool = false
var arm_index: int = 0
var range_index: int = 1
var turn: float = 0.6
var tilt: float = 0.45
var away: float = 2.8
var last: String = "Click on him to shoot."
var medic: bool = false
var paused: bool = false
var speed: float = 1.0
var surgery: bool = false

var _arms: Array = []
var _organs := Node3D.new()
var _marks := Node3D.new()
var _text := Label.new()
var _fallen: bool = false
var _since: float = 0.0

func _ready() -> void:
	_arms = SmallArms.book()["arms"].keys()
	_build_place()
	view = CasualtyView.new()
	add_child(view)
	view.setup_man(man)
	add_child(_organs)
	add_child(_marks)
	add_child(camera)
	camera.fov = 45.0
	camera.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	_text.position = Vector2(16, 12)
	_text.add_theme_font_size_override("font_size", 15)
	_text.add_theme_color_override("font_outline_color", Color.BLACK)
	_text.add_theme_constant_override("outline_size", 6)
	layer.add_child(_text)
	_refresh()

func _build_place() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.28, 0.31, 0.34)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.74)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 35.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	ground.mesh = plane
	var earth := StandardMaterial3D.new()
	earth.albedo_texture = load("res://assets/surfaces/withered_grass_d.jpg")
	earth.normal_enabled = true
	earth.normal_texture = load("res://assets/surfaces/withered_grass_n.jpg")
	earth.uv1_scale = Vector3(16, 16, 16)
	earth.roughness = 0.95
	earth.albedo_color = Color(0.42, 0.40, 0.36)
	ground.material_override = earth
	add_child(ground)

func _joints() -> PackedVector3Array:
	var at := HitBody.posture(man, false)
	return HitBody.joints(man, at.x, at.y, 0.0)

## Runs his body on by so many seconds.
func advance(seconds: float) -> void:
	var left := seconds
	var treating := not casualty.action.is_empty()
	while left > 0.0:
		casualty.step(minf(0.1, left))
		left -= 0.1
	if treating and casualty.action.is_empty() and not casualty.dead:
		last = "Done."
		_refresh()
	if casualty.condition() >= MedCasualty.DOWN and not _fallen:
		_fallen = true
		man.stance = 0.0
		for c in _marks.get_children(): # they were placed on him as he stood
			c.visible = false
		_refresh()

func treat(what: String) -> void:
	var why := casualty.treat(what, medic)
	last = why if not why.is_empty() else "%s..." % {"bandage": "Bandaging", "tourniquet": "Tying a tourniquet", "pack": "Packing the wound"}[what]
	_refresh()

func operate(what: String) -> void:
	var why := casualty.operate(what)
	last = why if not why.is_empty() else "Working..."
	_refresh()

## The line that tells the surgeon what is in front of him.
func _surgery_lines() -> PackedStringArray:
	var tools: PackedStringArray = []
	for key in TOOLS:
		tools.append("%s %s" % [OS.get_keycode_string(key), TOOLS[key][1]])
	var w := casualty.to_repair()
	var next := "Nothing left to repair."
	if not w.is_empty():
		var step: String = MedCasualty.repair_steps(w)[(w["done"] as Array).size()]
		for key in TOOLS:
			if TOOLS[key][0] == step:
				next = "%s: next, %s" % [String(BodyModel.WORDS[w["part"]]).capitalize(), TOOLS[key][1]]
	return PackedStringArray(["", "SURGERY    %s    anaesthetic (N): %s" % [next, "given" if casualty.numbed else "none"], ", ".join(tools)])

func _process(delta: float) -> void:
	if not paused:
		advance(delta * speed)
	_since += delta
	if _since > 0.2:
		_since = 0.0
		_write()
	view.update_pose(delta, true)
	var joints := _joints()
	var middle := joints[HitBody.CHEST].lerp(joints[HitBody.HIPS], 0.5)
	# turn 0 looks at his front
	var front := man.ahead().rotated(Vector3.UP, turn)
	camera.position = middle + (front * cos(tilt) + Vector3.UP * sin(tilt)) * away
	camera.look_at(middle)

func shoot(from: Vector3, dir: Vector3) -> void:
	var arm_id: String = _arms[arm_index]
	var shot := BenchShot.fire(man, from, dir, arm_id, RANGES[range_index])
	if not shot["hit"]:
		last = "Missed."
	elif shot["helmet"]:
		last = "The helmet stopped it."
	elif (shot["path"] as Array).is_empty():
		last = "It only broke the skin."
	else:
		casualty.add_path(shot["path"])
		last = "Hit at %d m/s." % roundi(shot["speed"])
		_mark(shot["entry"], 0.012)
		var went_through: bool = shot["path"][-1]["exit"]
		if went_through:
			_mark(shot["exit"], 0.022)
		_track(shot["entry"], shot["exit"])
	_refresh()

func clear() -> void:
	casualty.clear()
	_fallen = false
	for c in _marks.get_children():
		c.queue_free()
	last = "Cleared."
	_refresh()

func set_stance(stance: float) -> void:
	man.stance = stance
	clear() # marks belong to the pose he was shot in

func set_inside(on: bool) -> void:
	inside_view = on
	_refresh()

func _unshaded(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.no_depth_test = inside_view
	m.roughness = 0.6
	return m

func _mark(where: Vector3, radius: float) -> void:
	var spot := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	spot.mesh = ball
	spot.material_override = _unshaded(Color(0.22, 0.0, 0.0))
	spot.position = where
	_marks.add_child(spot)

## The bullet's way through him, drawn only in the inside view.
func _track(from: Vector3, to: Vector3) -> void:
	if from.distance_to(to) < 0.005:
		return
	var line := _capsule(from, to, 0.008, TRACK)
	line.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.material_override.render_priority = 1
	line.set_meta("track", true)
	_marks.add_child(line)

func _capsule(a: Vector3, b: Vector3, radius: float, colour: Color) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	var shape := CapsuleMesh.new()
	shape.radius = radius
	shape.height = a.distance_to(b) + radius * 2.0
	out.mesh = shape
	out.material_override = _unshaded(colour)
	var up := (b - a).normalized() if a.distance_to(b) > 0.002 else Vector3.UP
	var side := up.cross(Vector3.RIGHT if absf(up.y) > 0.9 else Vector3.UP).normalized()
	out.transform = Transform3D(Basis(side, up, side.cross(up)), (a + b) * 0.5)
	return out

func _refresh() -> void:
	for mesh in view.skin_meshes():
		(mesh as MeshInstance3D).transparency = 0.75 if inside_view else 0.0
	view.show_weapon(not inside_view)
	for c in _organs.get_children():
		c.queue_free()
	if inside_view:
		var struck := casualty.struck()
		for o in BodyModel.inside(_joints(), man.right()):
			var hit: bool = struck.has("%s:%s" % [o[0], o[1]])
			_organs.add_child(_capsule(o[2], o[3], float(o[4]), STRUCK if hit else COLOURS[o[0]]))
	for c in _marks.get_children():
		if c.has_meta("track"):
			c.visible = inside_view
		(c as MeshInstance3D).material_override.no_depth_test = inside_view
	_write()

func _write() -> void:
	var arm: String = SmallArms.arm(_arms[arm_index])["name"]
	var condition: String = ["Fit", "Hurt", "Down", "Dead"][casualty.condition()]
	var lines: PackedStringArray = [
		"%s at %d m" % [arm, roundi(RANGES[range_index])], last, "",
		"%s    blood %d%%    losing %.1f%% a second    pain %d    shock %.1f" % [condition, roundi(casualty.blood * 100.0), casualty.bleeding() * 100.0, roundi(casualty.pain * 100.0), casualty.shock],
		"Realism: %s    Treating as: %s    Time: %s" % [["basic", "standard", "elaborate"][casualty.level], "medic" if medic else "rifleman", "stopped" if paused else "x%d" % roundi(speed)]]
	if not casualty.action.is_empty():
		lines.append("Treatment: %.0f s to go" % ceilf(float(casualty.action["left"])))
	lines.append("")
	lines.append_array(casualty.describe(BodyModel.WORDS))
	if surgery:
		lines.append_array(_surgery_lines())
	lines.append_array(["", "Left click: shoot   Right drag: walk round him   Wheel: nearer, further",
		"B: bandage   T: tourniquet   K: pack   M: medic   L: realism   Space: stop time   F: faster",
		"W: weapon   D: distance   X: inside view   1 2 3: standing, kneeling, lying   C: clear   S: surgery"])
	_text.text = "\n".join(lines)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT: shoot(camera.project_ray_origin(event.position), camera.project_ray_normal(event.position))
			MOUSE_BUTTON_WHEEL_UP: away = maxf(1.0, away * 0.9)
			MOUSE_BUTTON_WHEEL_DOWN: away = minf(9.0, away * 1.1)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		turn -= event.relative.x * 0.008
		tilt = clampf(tilt + event.relative.y * 0.006, -0.05, 1.45)
	elif event is InputEventKey and event.pressed and not event.echo:
		if STANCES.has(event.physical_keycode):
			set_stance(STANCES[event.physical_keycode])
			return
		if surgery and TOOLS.has(event.physical_keycode):
			operate(TOOLS[event.physical_keycode][0])
			return
		match event.physical_keycode:
			KEY_S:
				surgery = not surgery
				inside_view = surgery
			KEY_N: casualty.numbed = surgery
			KEY_W: arm_index = (arm_index + 1) % _arms.size()
			KEY_D: range_index = (range_index + 1) % RANGES.size()
			KEY_X: inside_view = not inside_view
			KEY_C: clear()
			KEY_B: treat("bandage")
			KEY_T: treat("tourniquet")
			KEY_K: treat("pack")
			KEY_M: medic = not medic
			KEY_L: casualty.level = (casualty.level + 1) % 3
			KEY_SPACE: paused = not paused
			KEY_F: speed = 1.0 if speed >= 8.0 else speed * 2.0
		_refresh()
