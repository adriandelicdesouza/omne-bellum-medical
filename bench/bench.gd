extends Node3D
## The test bench: one casualty. Pick what is in your hand from the bar below and click on him.

const RANGES: Array[float] = [10.0, 50.0, 100.0, 300.0, 500.0]
const COLOURS: Dictionary = {"vein": Color(0.20, 0.24, 0.62), "spleen": Color(0.45, 0.16, 0.28), "kidney": Color(0.52, 0.22, 0.14),
	"stomach": Color(0.80, 0.55, 0.50), "bladder": Color(0.85, 0.75, 0.35), "airway": Color(0.55, 0.75, 0.80), "brain": Color(0.72, 0.55, 0.55), "heart": Color(0.55, 0.06, 0.07), "lung": Color(0.74, 0.45, 0.45),
	"liver": Color(0.36, 0.13, 0.09), "gut": Color(0.70, 0.52, 0.36), "artery": Color(0.80, 0.08, 0.06), "spine": Color(0.80, 0.76, 0.62), "bone": Color(0.80, 0.76, 0.62)}
const STRUCK := Color(1.0, 0.82, 0.1)
const TRACK := Color(0.95, 0.97, 1.0)
## What can be in your hand: [id, button].
const HANDS: Array = [["shoot", "Rifle"], ["check", "Check"], ["bandage", "Bandage"], ["tourniquet", "Tourniquet"], ["pack", "Pack"],
	["seal", "Chest seal"], ["decompress", "Decompress"], ["compressions", "CPR"], ["morphine", "Morphine"], ["plasma", "Plasma"], ["surgery", "Surgery"], ["strike", "Blunt blow"]]
const BLOWS: Array = [["a punch, 60 J", 60.0], ["a rifle butt, 130 J", 130.0], ["a fall or debris, 300 J", 300.0], ["blast throw, 700 J", 700.0]] ## assumption
const HINTS: Dictionary = {"strike": "Click where the blow lands.", "shoot": "Click on him to shoot.", "check": "Click a wound to look at it.", "bandage": "Click the wound to bandage it.",
	"tourniquet": "Click the wound on an arm or leg.", "pack": "Click the wound to pack it (medic).", "seal": "Click the hole in his chest.",
	"decompress": "Click his chest to relieve pressure (medic).", "compressions": "Click his chest to give chest compressions.",
	"morphine": "Click him to give morphine.", "plasma": "Click him to give plasma (medic).", "surgery": "Click the wound to operate on."}

var man := Rifleman.new()
var casualty := MedCasualty.new()
var vitals := MedVitals.new()
var view: CasualtyView
var camera := Camera3D.new()
var monitor := PatientMonitor.new()
var debug_panel := DebugPanel.new()
var breath_audio := BreathAudio.new()
var field := SurgeryField.new()
var inside_view: bool = false
var hand: String = "shoot"
var arm_index: int = 0
var range_index: int = 1
var kit: String = "ww2"
var worn: Array = []
var blow_index: int = 1
var _shells: Array = [] ## [mesh, frame name]
var _struck_shown: int = -1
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
var gore := BenchGore.new() ## Blood, which can be switched off.
var _text := Label.new()
var _surgery := VBoxContainer.new()
var _hands: Dictionary = {}
var _tools: Dictionary = {}
var _since: float = 0.0
var _pause_btn: Button
var _dbg_btn: Button
var _speed_choice: OptionButton

func _ready() -> void:
	_arms = SmallArms.book()["arms"].keys()
	_build_place()
	view = CasualtyView.new()
	add_child(view)
	view.setup_man(man, casualty, vitals)
	view.live(0.001)
	dress(kit)
	add_child(_organs)
	add_child(_marks)
	add_child(gore)
	gore.setup(view, casualty, vitals)
	add_child(breath_audio)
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

	debug_panel.casualty = casualty
	debug_panel.vitals = vitals
	debug_panel.view = view
	debug_panel.step_fn = advance
	debug_panel.visible = false
	debug_panel.action_taken.connect(func(msg: String) -> void:
		last = msg
		_write())
	root.add_child(debug_panel)
	debug_panel.anchor_left = 1.0
	debug_panel.anchor_right = 1.0
	debug_panel.offset_left = -342.0
	debug_panel.offset_right = -12.0
	debug_panel.offset_top = 320.0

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
	var kits: Array = MedArmor.book()["kits"].keys()
	_choice(other, kits.map(func(k: String) -> String: return MedArmor.book()["kits"][k]["name"]), kits.find(kit), func(i: int) -> void: dress(kits[i]))
	_choice(other, BLOWS.map(func(b: Array) -> String: return b[0]), blow_index, func(i: int) -> void: blow_index = i)
	_choice(other, ["Standing", "Kneeling", "Lying"], 0, func(i: int) -> void: set_stance([1.0, 0.5, 0.0][i]))
	_choice(other, ["Basic", "Standard", "Elaborate"], 2, func(i: int) -> void: casualty.level = i)
	_choice(other, ["Scenario...", "Tension Pneumo", "Airway Choke", "Severe Hypoxia", "Femoral Bleed", "Spinal (Para)"], 0, _apply_scenario)
	_choice(other, ["Pharm / Resus...", "Whole Blood (0.5L)", "Defib Shock", "NPA Airway", "Toggle O2 100%", "Sternal Rub", "TXA", "Epinephrine", "Ketamine", "Fentanyl", "Naloxone", "Atropine", "Amiodarone"], 0, _apply_pharm)
	var blood := _button(other, "Blood", func() -> void: show_blood(not gore.on), true)
	blood.button_pressed = gore.on
	var who := _button(other, "Medic", func() -> void: medic = not medic, true)
	who.button_pressed = medic
	_button(other, "Inside view", func() -> void: set_inside(not inside_view))
	_dbg_btn = _button(other, "Debug", func() -> void:
		debug_panel.visible = not debug_panel.visible
		if debug_panel.visible:
			debug_panel.refresh(), true)
	_dbg_btn.button_pressed = false
	_pause_btn = _button(other, "Pause", func() -> void: paused = not paused, true)
	_speed_choice = _choice(other, ["x1", "x4", "x8"], 0, func(i: int) -> void: speed = [1.0, 4.0, 8.0][i])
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
	gore.step(seconds)
	_place_marks()

## Shows on the body what has happened to the record.
func _happened() -> void:
	for e in casualty.events:
		match e[0]:
			"hurt": view.wince(float(e[1]))
			"done":
				last = "Pulse returned!" if e[1] == "rosc" else "Done."
				if e[1] == "morphine" or e[1] == "plasma":
					view.wince(0.3)
			"died":
				last = "He has died."
	casualty.events.clear()

func _process(delta: float) -> void:
	PhysicsServer3D.set_active(not paused)
	if not paused:
		advance(delta * speed)
		view.live(delta)
		monitor.advance(delta)
		breath_audio.advance(delta, view, casualty, vitals, monitor.sound)
	else:
		_happened()
	_place_marks()
	_place_inside()
	_since += delta
	if _since > 0.15:
		_since = 0.0
		_write()
	var middle := view.joint(SoldierView.CHEST).lerp(view.joint(SoldierView.HIPS), 0.5)
	var front := man.ahead().rotated(Vector3.UP, turn) # turn 0 looks at his front
	camera.position = middle + (front * cos(tilt) + Vector3.UP * sin(tilt)) * away
	camera.look_at(middle)
	# He stays clear of the operating field on the left
	camera.h_offset = -0.28 * away if _surgery.visible else 0.0

func shoot(from: Vector3, dir: Vector3) -> void:
	var shot := BenchShot.fire(man, from, dir, _arms[arm_index], RANGES[range_index], view.hit_joints(), view.anatomy_frames(), worn)
	if not shot["hit"]:
		var chest := view.joint(SoldierView.CHEST)
		var near := Geometry3D.get_closest_point_to_segment(chest, from, from + dir.normalized() * 10.0).distance_to(chest)
		if near < 2.2:
			casualty.suppress(clampf(1.0 - near / 2.2, 0.35, 1.0))
			last = "Near miss — suppressed (adrenaline %.0f%%)." % (casualty.adrenaline * 100.0)
		else:
			last = "Missed."
	else:
		var before := casualty.wounds.size()
		var told: PackedStringArray = []
		if not (shot["path"] as Array).is_empty():
			casualty.add_path(shot["path"])
			told.append("Hit at %d m/s." % roundi(shot["speed"]))
		var entry: Vector3 = shot["entry"]
		var exit: Vector3 = shot["exit"]
		var added := casualty.wounds.size() - before
		for i in range(before, casualty.wounds.size()):
			casualty.wounds[i]["pin"] = view.pin(entry.lerp(exit, float(i - before) / maxf(1.0, added)))
		if added > 0:
			gore.burst(entry, exit, dir, casualty.wounds[before + added - 1]["exit"] and shot["stopped_by"] == "", clampf(shot["speed"] / 900.0, 0.2, 1.0))
		for face in shot["armor"]:
			if not face["stopped"]:
				told.append("Through the %s." % face["name"])
				continue
			told.append("%s by the %s." % ["Turned" if face["glanced"] else "Stopped", face["name"]])
			var bruise := casualty.add_blunt(face["part"], face["behind_j"], "behind the " + String(face["name"]))
			if not bruise.is_empty():
				bruise["pin"] = view.pin(face["at"])
				told.append("%d J reaches him." % roundi(face["behind_j"]))
		last = " ".join(told) if not told.is_empty() else "It only broke the skin."
		var hard := clampf(SmallArms.energy(_arms[arm_index], shot["speed"]) / 2000.0, 0.2, 1.0)
		view.struck(entry, dir.normalized() * (1.6 + 3.4 * hard), hard)
		if added > 0 and shot["stopped_by"] == "":
			_mark(view.pin(entry), 0.014)
			if casualty.wounds[-1]["exit"]:
				_mark(view.pin(exit), 0.024)
	_happened()
	_write()

## Puts a kit of armour on him, new.
func dress(id: String) -> void:
	kit = id
	worn = MedArmor.wear(id)
	for s in _shells:
		(s[0] as Node).queue_free()
	_shells.clear()
	var paint := StandardMaterial3D.new()
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.8
	for item in worn:
		var own := paint.duplicate()
		own.albedo_color = Color(0.20, 0.21, 0.22) if item["hard"] else Color(0.20, 0.23, 0.13)
		if item["shape"] == "helmet":
			own.albedo_color = Color(0.105, 0.115, 0.062)
		for s in MedArmor.shells(item["shape"]):
			var mesh := MeshInstance3D.new()
			mesh.mesh = s["mesh"]
			mesh.material_override = own
			add_child(mesh)
			_shells.append([mesh, s["frame"]])
	_place_inside()

## The armour and, in the inside view, the organs go where his bones are, every frame.
func _place_inside() -> void:
	if view == null or (_shells.is_empty() and not inside_view):
		return
	var frames := view.anatomy_frames()
	for s in _shells:
		(s[0] as MeshInstance3D).global_transform = frames[s[1]]
		(s[0] as MeshInstance3D).transparency = 0.8 if inside_view else 0.0
	if inside_view:
		for c in _organs.get_children():
			(c as MeshInstance3D).global_transform = frames[c.get_meta("frame")]

## A blow where the pointer is, through whatever he wears there.
func strike(from: Vector3, dir: Vector3) -> void:
	var frames := view.anatomy_frames()
	var found := MedBody.strike(frames, from, dir)
	if found.is_empty():
		return
	var where: Vector3 = found["point"]
	var energy: float = BLOWS[blow_index][1]
	var plate := MedArmor.first(worn, view.anatomy_frames(), where - dir * 0.2, dir, 0.25)
	if not plate.is_empty():
		energy *= 0.35 if plate["item"]["hard"] else 0.7 # assumption: armour spreads a blow
	var w := casualty.add_blunt(found["part"], energy, "a blow")
	if not w.is_empty():
		w["pin"] = view.pin(where)
		last = casualty.describe(BodyModel.WORDS)[casualty.wounds.find(w)]
	view.struck(where, dir * 2.0, clampf(energy / 500.0, 0.1, 1.0))
	_happened()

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
	var on_him := not w.is_empty() or not MedBody.strike(view.anatomy_frames(), from, dir).is_empty()
	if not on_him:
		return
	match hand:
		"morphine", "plasma", "decompress", "compressions": give(hand, {})
		"strike": strike(from, dir)
		"check":
			last = casualty.check_avpu(vitals) if w.is_empty() else casualty.describe(BodyModel.WORDS)[casualty.wounds.find(w)]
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
	last = "%s..." % {"bandage": "Bandaging", "tourniquet": "Tying a tourniquet", "pack": "Packing the wound", "seal": "Sealing the chest", "decompress": "Decompressing the chest", "compressions": "Giving compressions", "morphine": "Giving morphine", "plasma": "Running plasma"}[what]
	var w: Dictionary = casualty.action["wound"]
	if w.has("pin") and not what in ["morphine", "plasma", "decompress", "compressions"]:
		var colour: Color = {"tourniquet": Color(0.06, 0.06, 0.05), "seal": Color(0.75, 0.78, 0.70)}.get(what, Color(0.80, 0.77, 0.68))
		view.band(view.pinned(w["pin"]), colour, 0.038 if what == "tourniquet" else 0.09, what)
		if what == "tourniquet":
			view.wince(1.0)

func clear() -> void:
	casualty.clear()
	dress(kit)
	vitals.reset()
	view.renew()
	view.debug_choking = false
	view.debug_wheezing = false
	gore.clear()
	field.wound = {}
	for c in _marks.get_children():
		c.queue_free()
	last = "A new casualty."
	_write()

func _apply_scenario(idx: int) -> void:
	if idx <= 0:
		return
	clear()
	match idx:
		1: # Tension Pneumo
			casualty.add_path([{"part": "upper_torso", "deposit_j": 240.0, "depth": 0.1, "bone": false, "cut": false, "organs": ["lung"], "exit": false}])
			if not casualty.wounds.is_empty():
				casualty.wounds[-1]["pin"] = view.pin(view.joint(SoldierView.CHEST) + Vector3(0.08, 0.04, -0.09))
			casualty.body.tension = 0.55
			casualty.breath = 0.55
			last = "Scenario: Tension pneumothorax (wheezing + rising pressure)."
		2: # Airway Choke
			casualty.add_path([{"part": "neck", "deposit_j": 95.0, "depth": 0.05, "bone": false, "cut": false, "organs": ["airway"], "exit": false}])
			if not casualty.wounds.is_empty():
				casualty.wounds[-1]["pin"] = view.pin(view.joint(SoldierView.NECK) + Vector3(0.0, 0.02, -0.05))
			last = "Scenario: Airway trauma (choking + gasping)."
		3: # Severe Hypoxia
			casualty.body.saturation = 0.55
			casualty.breath = 0.45
			advance(3.0)
			last = "Scenario: Severe hypoxia (SpO2 55% -> LOC)."
		4: # Femoral Bleed
			casualty.add_path([{"part": "thigh_r", "deposit_j": 260.0, "depth": 0.08, "bone": false, "cut": true, "organs": [], "exit": false}])
			if not casualty.wounds.is_empty():
				casualty.wounds[-1]["pin"] = view.pin(view.joint(SoldierView.R_THIGH) + Vector3(0.0, -0.15, -0.06))
			last = "Scenario: Right femoral arterial bleed."
		5: # Spinal (Para)
			casualty.add_path([{"part": "upper_torso", "deposit_j": 190.0, "depth": 0.12, "bone": true, "cut": false, "organs": ["spine"], "exit": false}])
			if not casualty.wounds.is_empty():
				casualty.wounds[-1]["pin"] = view.pin(view.joint(SoldierView.CHEST) + Vector3(0.0, 0.0, 0.09))
			last = "Scenario: Thoracic spinal cord hit (paraplegia)."
	_write()

func _apply_pharm(idx: int) -> void:
	if idx <= 0:
		return
	match idx:
		1:
			casualty.body.infuse_whole_blood(0.5)
			last = "Infused 0.5 L whole blood."
		2: last = casualty.body.defib()
		3:
			casualty.npa = not casualty.npa
			last = "NPA airway %s." % ("placed" if casualty.npa else "removed")
		4:
			casualty.body.fio2 = 1.0 if casualty.body.fio2 < 0.5 else 0.21
			last = "Supplemental O2: FiO2 %.0f%%." % (casualty.body.fio2 * 100.0)
		5: last = casualty.check_avpu(vitals)
		6: last = casualty.give_drug("txa")
		7: last = casualty.give_drug("epinephrine")
		8: last = casualty.give_drug("ketamine")
		9: last = casualty.give_drug("fentanyl")
		10: last = casualty.give_drug("naloxone")
		11: last = casualty.give_drug("atropine")
		12: last = casualty.give_drug("amiodarone")
	_happened()
	_write()

func set_stance(stance: float) -> void:
	man.stance = stance
	clear()

func set_inside(on: bool) -> void:
	inside_view = on
	_refresh()

## Blood on or off: spray, stains, pools and the wounds themselves.
func show_blood(on: bool) -> void:
	gore.set_on(on)
	gore.visible = on and not inside_view
	_marks.visible = on

func _unshaded(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = 0.6
	return m

## A flush bullet hole decal on his skin/cloth, held to the bone so that it goes where he goes.
func _mark(pin: Array, radius: float) -> void:
	var d := Decal.new()
	var tex := BenchGore.picture("hole", _marks.get_child_count() % 3)
	d.texture_albedo = tex[0]
	d.texture_orm = tex[1]
	d.cull_mask = 2
	d.upper_fade = 0.4
	d.lower_fade = 0.4
	var wide := radius * 2.4
	d.size = Vector3(wide, 0.08, wide)
	d.set_meta("pin", pin)
	_marks.add_child(d)
	_lay_mark(d)

func _lay_mark(d: Decal) -> void:
	var pin: Array = d.get_meta("pin")
	var at := view.pinned(pin)
	var b: int = pin[0]
	var from := view.joint(b)
	var to := view.joint(b + 1) if b != SoldierView.HEAD and b != SoldierView.HIPS else from + Vector3(0.0, 0.1, 0.0)
	var out := at - Geometry3D.get_closest_point_to_segment(at, from, to)
	var n := out.normalized() if out.length() > 0.01 else Vector3.UP
	BenchGore._lay(d, at, n, Vector3.UP)

func _place_marks() -> void:
	for c in _marks.get_children():
		if c is Decal:
			_lay_mark(c as Decal)
			(c as Decal).visible = not inside_view and gore.on

## Shows or hides what is inside him, the struck parts lit.
func _refresh() -> void:
	for mesh in view.skin_meshes():
		(mesh as MeshInstance3D).transparency = 0.82 if inside_view else 0.0
	_organs.visible = inside_view
	if inside_view and _organs.get_child_count() == 0:
		for o in MedAnatomy.all():
			var mesh := MeshInstance3D.new()
			mesh.mesh = o["mesh"]
			mesh.set_meta("frame", o["frame"])
			mesh.set_meta("of", o)
			_organs.add_child(mesh)
		_struck_shown = -1
	if inside_view:
		_colour_inside()
	view.show_weapon(not inside_view)
	gore.visible = gore.on and not inside_view
	_place_inside()

func _colour_inside() -> void:
	var struck := {}
	for w in casualty.wounds:
		for name in w.get("struck", []):
			struck[name] = true
	for mesh in _organs.get_children():
		var o: Dictionary = mesh.get_meta("of")
		var hit: bool = struck.has(o["name"])
		var paint := _unshaded(STRUCK if hit else COLOURS.get(o["kind"], Color.WHITE))
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		if o["name"] == "skull": # seen into
			paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			paint.albedo_color.a = 0.22
		(mesh as MeshInstance3D).material_override = paint
	_struck_shown = struck.size()

func _write() -> void:
	var lines: PackedStringArray = [last, vitals.words(casualty),
		"Blood %.1f L, lost %.1f L, losing %d mL a minute   Hb %.1f%s" % [casualty.body.volume, casualty.body.full - casualty.body.red, roundi(casualty.bleeding() * casualty.body.full * 60000.0), casualty.body.haemoglobin(), "" if casualty.action.is_empty() else "   treating: %.0f s" % ceilf(float(casualty.action.get("left", 0.0)))]]
	if view.will != null and view.will.words() != "":
		lines.append(view.will.words())
	if not _surgery.visible:
		lines.append("")
		lines.append_array(casualty.describe(BodyModel.WORDS))
		if inside_view:
			for w in casualty.wounds:
				if w.has("layers"):
					var run: PackedStringArray = []
					for l in w["layers"]:
						run.append("%s %d J" % [l["name"], roundi(l["j"])])
					lines.append("  " + " > ".join(run))
		lines.append_array(["", "Right drag: orbit.  Wheel: zoom.  F3: debug.  Space: pause.  I: inside.  R: new.  F: reset cam.  1/2/3: speed."])
	_text.text = "\n".join(lines)
	if debug_panel.visible:
		debug_panel.refresh()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT: use(event.position)
			MOUSE_BUTTON_WHEEL_UP: away = maxf(1.0, away * 0.9)
			MOUSE_BUTTON_WHEEL_DOWN: away = minf(9.0, away * 1.1)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		turn -= event.relative.x * 0.008
		tilt = clampf(tilt + event.relative.y * 0.006, -0.05, 1.45)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE:
				paused = not paused
				if _pause_btn != null:
					_pause_btn.set_pressed_no_signal(paused)
			KEY_F3:
				debug_panel.visible = not debug_panel.visible
				if _dbg_btn != null:
					_dbg_btn.set_pressed_no_signal(debug_panel.visible)
				if debug_panel.visible:
					debug_panel.refresh()
			KEY_I:
				set_inside(not inside_view)
			KEY_R:
				clear()
			KEY_F:
				turn = 0.6
				tilt = 0.45
				away = 3.0
			KEY_1:
				speed = 1.0
				if _speed_choice != null:
					_speed_choice.selected = 0
			KEY_2:
				speed = 4.0
				if _speed_choice != null:
					_speed_choice.selected = 1
			KEY_3:
				speed = 8.0
				if _speed_choice != null:
					_speed_choice.selected = 2
