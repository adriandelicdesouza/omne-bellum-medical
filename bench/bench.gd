extends Node3D
## The test bench: one casualty. Pick what is in your hand from the bar below and click on him.

const RANGES: Array[float] = [10.0, 50.0, 100.0, 300.0, 500.0]
const COLOURS: Dictionary = {"brain": Color(0.72, 0.55, 0.55), "heart": Color(0.55, 0.06, 0.07), "lung": Color(0.74, 0.45, 0.45),
	"liver": Color(0.36, 0.13, 0.09), "gut": Color(0.70, 0.52, 0.36), "artery": Color(0.80, 0.08, 0.06), "spine": Color(0.80, 0.76, 0.62), "bone": Color(0.80, 0.76, 0.62)}
const STRUCK := Color(1.0, 0.82, 0.1)
const TRACK := Color(0.95, 0.97, 1.0)
## What can be in your hand: [id, button].
const HANDS: Array = [["shoot", "Rifle"], ["check", "Check"], ["bandage", "Bandage"], ["tourniquet", "Tourniquet"], ["pack", "Pack"],
	["seal", "Chest seal"], ["morphine", "Morphine"], ["plasma", "Plasma"], ["surgery", "Surgery"]]
const HINTS: Dictionary = {"shoot": "Click on him to shoot.", "check": "Click a wound to look at it.", "bandage": "Click the wound to bandage it.",
	"tourniquet": "Click the wound on an arm or leg.", "pack": "Click the wound to pack it (medic).", "seal": "Click the hole in his chest.",
	"morphine": "Click him to give morphine.", "plasma": "Click him to give plasma (medic).", "surgery": "Click the wound to operate on."}

var man := Rifleman.new()
var casualty := MedCasualty.new()
var vitals := MedVitals.new()
var view: CasualtyView
var camera := Camera3D.new()
var monitor := PatientMonitor.new()
var field := SurgeryField.new()
var inside_view: bool = false
var hand: String = "shoot"
var arm_index: int = 0
var range_index: int = 1
var turn: float = 0.6
var tilt: float = 0.45
var away: float = 3.0
var last: String = "Click on him to shoot."
var medic: bool = true
var paused: bool = false
var speed: float = 1.0

var _arms: Array = []
var _organs := Node3D.new()
var _marks := Node3D.new()
var _text := Label.new()
var _surgery := VBoxContainer.new()
var _hands: Dictionary = {}
var _tools: Dictionary = {}
var _since: float = 0.0

func _ready() -> void:
	_arms = SmallArms.book()["arms"].keys()
	_build_place()
	view = CasualtyView.new()
	add_child(view)
	view.setup_man(man, casualty, vitals)
	view.live(0.001)
	add_child(_organs)
	add_child(_marks)
	add_child(camera)
	camera.fov = 45.0
	camera.current = true
	_build_hud()
	pick("shoot")

func _button(parent: Control, words: String, does: Callable, toggle: bool = false) -> Button:
	var b := Button.new()
	b.text = words
	b.toggle_mode = toggle
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(does)
	parent.add_child(b)
	return b

func _choice(parent: Control, items: Array, at: int, does: Callable) -> OptionButton:
	var o := OptionButton.new()
	for i in items:
		o.add_item(i)
	o.selected = at
	o.focus_mode = Control.FOCUS_NONE
	o.item_selected.connect(does)
	parent.add_child(o)
	return o

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	_text.position = Vector2(14, 10)
	_text.add_theme_font_size_override("font_size", 15)
	_text.add_theme_color_override("font_outline_color", Color.BLACK)
	_text.add_theme_constant_override("outline_size", 6)
	root.add_child(_text)

	monitor.vitals = vitals
	root.add_child(monitor)
	monitor.anchor_left = 1.0
	monitor.anchor_right = 1.0
	monitor.offset_left = -342.0
	monitor.offset_right = -12.0
	monitor.offset_top = 12.0
	monitor.offset_bottom = 312.0

	var bar := VBoxContainer.new()
	root.add_child(bar)
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.anchor_right = 1.0
	bar.offset_left = 10.0
	bar.offset_right = -10.0
	bar.offset_top = -82.0
	var held := HBoxContainer.new()
	bar.add_child(held)
	for h in HANDS:
		_hands[h[0]] = _button(held, h[1], pick.bind(h[0]), true)
	var other := HBoxContainer.new()
	bar.add_child(other)
	_choice(other, _arms.map(func(a: String) -> String: return SmallArms.arm(a)["name"]), 0, func(i: int) -> void: arm_index = i)
	_choice(other, RANGES.map(func(r: float) -> String: return "from %d m" % roundi(r)), 1, func(i: int) -> void: range_index = i)
	_choice(other, ["Standing", "Kneeling", "Lying"], 0, func(i: int) -> void: set_stance([1.0, 0.5, 0.0][i]))
	_choice(other, ["Basic", "Standard", "Elaborate"], 2, func(i: int) -> void: casualty.level = i)
	var who := _button(other, "Medic", func() -> void: medic = not medic, true)
	who.button_pressed = medic
	_button(other, "Inside view", func() -> void: set_inside(not inside_view))
	_button(other, "Pause", func() -> void: paused = not paused, true)
	_choice(other, ["x1", "x4", "x8"], 0, func(i: int) -> void: speed = [1.0, 4.0, 8.0][i])
	var beep := _button(other, "Sound", func() -> void: monitor.sound = not monitor.sound, true)
	beep.button_pressed = true
	_button(other, "New casualty", clear)

	_surgery.visible = false
	root.add_child(_surgery)
	_surgery.position = Vector2(14, 150)
	field.casualty = casualty
	field.said.connect(func(words: String) -> void: last = words)
	_surgery.add_child(field)
	var tray := GridContainer.new()
	tray.columns = 6
	_surgery.add_child(tray)
	for t in SurgeryField.TOOLS:
		_tools[t[0]] = _button(tray, t[1], take.bind(t[0]), true)
	_button(tray, "Anaesthetic", func() -> void: casualty.numbed = true; last = "He is numbed.")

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

## Takes something in hand.
func pick(what: String) -> void:
	hand = what
	for h in _hands:
		(_hands[h] as Button).button_pressed = h == what
	_surgery.visible = what == "surgery"
	if what == "surgery" and field.wound.is_empty():
		var w := casualty.to_repair()
		if not w.is_empty():
			field.open(w)
	last = HINTS[what]
	_write()

## Takes up a surgical instrument.
func take(what: String) -> void:
	field.tool = what
	for t in _tools:
		(_tools[t] as Button).button_pressed = t == what

## Runs his body on by so many seconds.
func advance(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		var dt := minf(0.1, left)
		casualty.step(dt)
		vitals.step(casualty, dt)
		left -= 0.1
	_happened()

## Shows on the body what has happened to the record.
func _happened() -> void:
	for e in casualty.events:
		match e[0]:
			"hurt": view.wince(float(e[1]))
			"done":
				last = "Done."
				if e[1] == "morphine" or e[1] == "plasma":
					view.wince(0.3)
				if inside_view:
					_refresh()
			"died":
				last = "He has died."
	casualty.events.clear()

func _process(delta: float) -> void:
	if not paused:
		advance(delta * speed)
		view.live(delta)
		monitor.advance(delta)
	else:
		_happened()
	_place_marks()
	_since += delta
	if _since > 0.15:
		_since = 0.0
		_write()
		if inside_view:
			_refresh()
	var middle := view.joint(SoldierView.CHEST).lerp(view.joint(SoldierView.HIPS), 0.5)
	var front := man.ahead().rotated(Vector3.UP, turn) # turn 0 looks at his front
	camera.position = middle + (front * cos(tilt) + Vector3.UP * sin(tilt)) * away
	camera.look_at(middle)
	# He stays clear of the operating field on the left
	camera.h_offset = -0.28 * away if _surgery.visible else 0.0

func shoot(from: Vector3, dir: Vector3) -> void:
	var shot := BenchShot.fire(man, from, dir, _arms[arm_index], RANGES[range_index], view.hit_joints())
	if not shot["hit"]:
		last = "Missed."
	elif shot["helmet"]:
		last = "The helmet stopped it."
		view.struck(shot["entry"], dir * 1.5, 0.4)
	elif (shot["path"] as Array).is_empty():
		last = "It only broke the skin."
	else:
		var before := casualty.wounds.size()
		casualty.add_path(shot["path"])
		last = "Hit at %d m/s." % roundi(shot["speed"])
		var entry: Vector3 = shot["entry"]
		var exit: Vector3 = shot["exit"]
		for i in range(before, casualty.wounds.size()):
			var k := float(i - before) / maxf(1.0, casualty.wounds.size() - before)
			casualty.wounds[i]["pin"] = view.pin(entry.lerp(exit, k))
		var hard := clampf(SmallArms.energy(_arms[arm_index], shot["speed"]) / 2000.0, 0.2, 1.0)
		view.struck(entry, dir.normalized() * 2.4 * hard, hard)
		_mark(view.pin(entry), 0.014)
		if casualty.wounds.size() > before and casualty.wounds[-1]["exit"]:
			_mark(view.pin(exit), 0.024)
	_happened()
	_write()

## The wound whose place on him is nearest the pointer, within a hand's breadth on the screen.
func wound_at(screen: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var near := 70.0
	for w in casualty.wounds:
		if w.has("pin"):
			var d := camera.unproject_position(view.pinned(w["pin"])).distance_to(screen)
			if d < near:
				near = d
				best = w
	return best

## Uses what is in hand on him, at a place on the screen.
func use(screen: Vector2) -> void:
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if hand == "shoot":
		shoot(from, dir)
		return
	var w := wound_at(screen)
	var on_him := not w.is_empty() or not HitBody.strike(view.hit_joints(), from, from + dir * 50.0).is_empty()
	if not on_him:
		return
	match hand:
		"morphine", "plasma": give(hand, {})
		"check":
			last = vitals.words(casualty) if w.is_empty() else casualty.describe(BodyModel.WORDS)[casualty.wounds.find(w)]
		"surgery":
			if w.is_empty():
				last = "No wound there."
			else:
				field.open(w)
		_:
			if w.is_empty():
				last = "No wound there."
			elif not casualty.helps(hand, w):
				last = "That would do nothing for this wound."
			else:
				give(hand, w)
	_write()

func give(what: String, on: Dictionary) -> void:
	var why := casualty.treat(what, medic, on)
	if not why.is_empty():
		last = why
		return
	last = "%s..." % {"bandage": "Bandaging", "tourniquet": "Tying a tourniquet", "pack": "Packing the wound", "seal": "Sealing the chest", "morphine": "Giving morphine", "plasma": "Running plasma"}[what]
	var w: Dictionary = casualty.action["wound"]
	if w.has("pin") and what != "morphine":
		var colour: Color = {"tourniquet": Color(0.06, 0.06, 0.05), "seal": Color(0.75, 0.78, 0.70)}.get(what, Color(0.80, 0.77, 0.68))
		view.band(view.pinned(w["pin"]), colour, 0.035 if what == "tourniquet" else 0.09)
		if what == "tourniquet":
			view.wince(1.0)

func clear() -> void:
	casualty.clear()
	vitals.reset()
	view.renew()
	field.wound = {}
	for c in _marks.get_children():
		c.queue_free()
	last = "A new casualty."
	_write()

func set_stance(stance: float) -> void:
	man.stance = stance
	clear()

func set_inside(on: bool) -> void:
	inside_view = on
	_refresh()

func _unshaded(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.no_depth_test = inside_view
	m.roughness = 0.6
	return m

## A wound on his skin, held to the bone so that it goes where he goes.
func _mark(pin: Array, radius: float) -> void:
	var spot := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	spot.mesh = ball
	spot.material_override = _unshaded(Color(0.22, 0.0, 0.0))
	spot.set_meta("pin", pin)
	_marks.add_child(spot)
	spot.position = view.pinned(pin)

func _place_marks() -> void:
	for c in _marks.get_children():
		c.position = view.pinned(c.get_meta("pin"))
		(c as MeshInstance3D).material_override.no_depth_test = inside_view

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
	for c in _organs.get_children():
		c.queue_free()
	if inside_view:
		var struck := casualty.struck()
		var joints := view.hit_joints()
		for o in BodyModel.inside(joints, (joints[HitBody.R_ARM] - joints[HitBody.L_ARM]).normalized()):
			var hit: bool = struck.has("%s:%s" % [o[0], o[1]])
			_organs.add_child(_capsule(o[2], o[3], float(o[4]), STRUCK if hit else COLOURS[o[0]]))
	view.show_weapon(not inside_view)

func _write() -> void:
	var lines: PackedStringArray = [last, vitals.words(casualty),
		"Blood %d%%   losing %.1f%% a second%s" % [roundi(casualty.blood * 100.0), casualty.bleeding() * 100.0, "" if casualty.action.is_empty() else "   treating: %.0f s" % ceilf(float(casualty.action.get("left", 0.0)))]]
	if not _surgery.visible:
		lines.append("")
		lines.append_array(casualty.describe(BodyModel.WORDS))
		lines.append_array(["", "Right drag: walk round him.  Wheel: nearer, further."])
	_text.text = "\n".join(lines)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT: use(event.position)
			MOUSE_BUTTON_WHEEL_UP: away = maxf(1.0, away * 0.9)
			MOUSE_BUTTON_WHEEL_DOWN: away = minf(9.0, away * 1.1)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		turn -= event.relative.x * 0.008
		tilt = clampf(tilt + event.relative.y * 0.006, -0.05, 1.45)
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
		paused = not paused
