class_name SurgeryField
extends Control
## The wound seen close, worked with the mouse. Pick an instrument, then use it on the field: draw the
## scalpel along the marked line, clamp the spurting vessel, place each stitch, draw the bullet out along
## its channel, move the broken bone back into line. Rough work costs him blood.

signal said(words: String)

const TOOLS: Array = [["clean", "Swab"], ["cut_open", "Scalpel"], ["clamp", "Clamp"], ["suture", "Suture"], ["release", "Unclamp"],
	["draw_out", "Forceps"], ["stitch", "Stitch"], ["pack_organ", "Gauze"], ["drain", "Drain"], ["set_bone", "Set bone"], ["cast", "Plaster"]]
const HELP: Dictionary = {"clean": "Swab the wound: rub over it until it is clean.", "cut_open": "Cut along the dotted line, from one end to the other.",
	"clamp": "Click on the spurting vessel to clamp it.", "suture": "Sew the tear: click the four points in order.",
	"release": "Click the clamp to take it off.", "draw_out": "Take hold of the bullet and drag it out along the channel.",
	"stitch": "Close the skin: click each point in turn.", "pack_organ": "Press gauze on each bleeding place.",
	"drain": "Press on the mark between the ribs and drag the tube in.", "set_bone": "Drag the loose end of the bone back into line.",
	"cast": "Wrap the plaster: drag back and forth across the limb."}
const SKIN := Color(0.56, 0.37, 0.27)
const MUSCLE := Color(0.40, 0.10, 0.09)
const DEEP := Color(0.24, 0.05, 0.05)
const BLOOD := Color(0.45, 0.0, 0.02, 0.85)
const BONE := Color(0.82, 0.77, 0.63)
const STEEL := Color(0.75, 0.78, 0.80)

var casualty: MedCasualty
var wound: Dictionary = {}
var tool: String = ""

var _points: Array[Vector2] = [] ## What is still to be hit, in order.
var _done: Array[Vector2] = []
var _progress: float = 0.0
var _rough: float = 0.0
var _strayed: int = 0
var _down: bool = false
var _held := Vector2.ZERO ## The bullet or the loose bone while it is dragged.
var _mouse := Vector2.ZERO
var _clock: float = 0.0
var _step: String = ""

func _ready() -> void:
	custom_minimum_size = Vector2(520, 380)
	mouse_filter = Control.MOUSE_FILTER_STOP

func open(p_wound: Dictionary) -> void:
	wound = p_wound
	_step = ""
	_layout()

func middle() -> Vector2:
	return Vector2(260, 200)

## Sets out what the next step works on.
func _layout() -> void:
	_step = MedCasualty.next_step(wound) if not wound.is_empty() else ""
	_points.clear()
	_done.clear()
	_progress = 0.0
	_rough = 0.0
	_strayed = 0
	_down = false
	var m := middle()
	match _step:
		"cut_open": _points.assign([m + Vector2(-130, -8), m + Vector2(130, 8)])
		"clamp", "release": _points.assign([m + Vector2(-20, 6)])
		"suture": _points.assign([m + Vector2(-44, -10), m + Vector2(-26, 22), m + Vector2(-10, -12), m + Vector2(8, 20)])
		"stitch":
			for i in range(5):
				_points.append(m + Vector2(-100 + i * 50, -26 if i % 2 == 0 else 26))
		"pack_organ": _points.assign([m + Vector2(-70, -20), m + Vector2(30, 35), m + Vector2(85, -30)])
		"drain": _points.assign([m + Vector2(-90, 30), m + Vector2(10, 5)])
		"draw_out": _points.assign([m + Vector2(55, 45), m + Vector2(-105, -75)])
		"set_bone": _points.assign([m + Vector2(14, 0)])
		"clean", "cast": _points.assign([m])
	_held = m + Vector2(55, 45) if _step == "draw_out" else m + Vector2(52, 46)
	queue_redraw()

func step_name() -> String:
	return _step

func targets() -> Array[Vector2]:
	return _points

func _finish() -> void:
	var what := _step
	var why := casualty.perform(what, wound, clampf(_rough, 0.0, 1.5))
	said.emit(why if not why.is_empty() else ("Done, but roughly." if _rough > 0.5 else "Done."))
	_layout()

## Whether the right instrument is in the hand; the wrong one does harm once, on touching him.
func _armed() -> bool:
	if _step.is_empty():
		return false
	if tool.is_empty():
		said.emit("Pick an instrument first.")
		return false
	if tool != _step:
		casualty.hurt(1.0)
		said.emit("Wrong instrument. It costs him blood.")
		return false
	return true

func press(at: Vector2) -> void:
	_mouse = at
	if not _armed():
		return
	_down = true
	match _step:
		"clamp", "release":
			if at.distance_to(_bleeder()) < 22.0:
				_finish()
			else:
				_slip(0.5, "Missed the vessel.")
		"suture", "stitch", "pack_organ":
			if not _points.is_empty() and at.distance_to(_points[0]) < 18.0:
				_done.append(_points.pop_front())
				if _points.is_empty():
					_finish()
			else:
				_slip(0.25, "Not there.")
		"cut_open":
			if at.distance_to(_points[0]) > 28.0:
				_down = false
				said.emit("Start at the end of the line.")
			else:
				_done.assign([at])
		"draw_out":
			if at.distance_to(_held) > 24.0:
				_down = false
				said.emit("Take hold of the bullet.")
		"drain":
			if at.distance_to(_points[0]) > 24.0:
				_down = false
				_slip(0.25, "Not between those ribs.")
		"set_bone":
			if at.distance_to(_held) > 45.0:
				_down = false

func drag(to: Vector2) -> void:
	var by := to - _mouse
	_mouse = to
	if not _down or tool != _step:
		return
	match _step:
		"clean", "cast":
			if to.distance_to(middle()) < 120.0:
				_progress += by.length() / (900.0 if _step == "clean" else 1400.0)
				if _progress >= 1.0:
					_down = false
					_finish()
		"cut_open":
			var off := to.distance_to(Geometry2D.get_closest_point_to_segment(to, _points[0], _points[1]))
			if off > 20.0:
				_strayed += 1
				_rough += 0.04
			_done.append(to)
			if to.distance_to(_points[1]) < 22.0:
				_down = false
				_finish()
		"draw_out":
			var off := to.distance_to(Geometry2D.get_closest_point_to_segment(to, _points[0], _points[1]))
			if off > 26.0:
				_rough += 0.05
			_held = to
			if to.distance_to(_points[1]) < 20.0:
				_down = false
				_finish()
		"drain":
			if to.distance_to(_points[1]) < 18.0:
				_down = false
				_finish()
		"set_bone":
			_held += by

func release(at: Vector2) -> void:
	_mouse = at
	if not _down:
		return
	_down = false
	match _step:
		"cut_open":
			said.emit("The cut stopped short. Start again.")
			_done.clear()
		"draw_out":
			said.emit("Dropped it back.")
			_held = _points[0]
		"set_bone":
			if _held.distance_to(_points[0]) < 16.0:
				_rough += _held.distance_to(_points[0]) / 40.0
				_finish()
			else:
				said.emit("Still out of line.")

func _slip(how_much: float, words: String) -> void:
	casualty.hurt(how_much)
	said.emit(words)

## The torn vessel jumps with his pulse, so the clamp has to be placed with care.
func _bleeder() -> Vector2:
	return _points[0] + Vector2(sin(_clock * 3.1) * 7.0, sin(_clock * 4.7) * 4.0) if _step == "clamp" else middle() + Vector2(-20, 6)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			press(event.position)
		else:
			release(event.position)
	elif event is InputEventMouseMotion:
		drag(event.position)

func _process(delta: float) -> void:
	if not is_visible_in_tree() or casualty == null:
		return
	_clock += delta
	if not wound.is_empty() and MedCasualty.next_step(wound) != _step:
		_layout()
	queue_redraw()

func _ellipse(at: Vector2, radii: Vector2, colour: Color) -> void:
	var line := PackedVector2Array()
	for i in range(48):
		line.append(at + Vector2(cos(TAU * i / 48.0), sin(TAU * i / 48.0)) * radii)
	draw_colored_polygon(line, colour)

func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.13, 0.15, 0.11))
	if wound.is_empty():
		draw_string(font, Vector2(20, 200), "Click a wound on him to operate on it.", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		return
	var m := middle()
	var done: Array = wound["done"]
	var opened: bool = "cut_open" in done or wound["cut"] or "lung" in wound["organs"] or "heart" in wound["organs"]
	var closed := _step.is_empty()
	_ellipse(m, Vector2(215, 135), SKIN)
	if opened and not closed:
		_ellipse(m, Vector2(150, 78), MUSCLE)
		for i in range(9):
			draw_line(m + Vector2(-140 + i * 34, -52), m + Vector2(-124 + i * 34, 54), MUSCLE.lightened(0.12), 3.0)
		_ellipse(m, Vector2(95, 48), DEEP)
	# The vessel, the bone, the organ
	if opened and wound["cut"] and not closed:
		draw_polyline(PackedVector2Array([m + Vector2(-145, -4), m + Vector2(-60, 8), m + Vector2(-20, 6), m + Vector2(60, -2), m + Vector2(145, 6)]), Color(0.66, 0.10, 0.09), 13.0, true)
	if "heart" in wound["organs"] and not closed:
		_ellipse(m + Vector2(-16, 4), Vector2(46, 36), Color(0.55, 0.06, 0.07))
	if "lung" in wound["organs"] and not closed:
		for i in range(3):
			draw_line(m + Vector2(-150, -70 + i * 65), m + Vector2(150, -50 + i * 65), BONE, 14.0, true)
		_ellipse(m + Vector2(10, 5), Vector2(70, 32), Color(0.62, 0.38, 0.40))
	if ("liver" in wound["organs"] or "gut" in wound["organs"]) and opened and not closed:
		_ellipse(m, Vector2(100, 55), Color(0.33, 0.12, 0.08))
	if wound["bone"] and (_step in ["set_bone", "cast"]):
		draw_line(m + Vector2(-150, 0), m + Vector2(-6, 0), BONE, 24.0, true)
		var loose := _held if _step == "set_bone" else m + Vector2(14, 0)
		draw_line(loose, loose + Vector2(140, 0), BONE, 24.0, true)
	# The hole itself and the blood welling from it
	var flow := casualty.flow(wound)
	if not closed and flow > 0.0:
		_ellipse(m + Vector2(-20, 6), Vector2.ONE * (14.0 + minf(60.0, flow * 2500.0) + sin(_clock * 6.0) * 3.0), BLOOD)
	if not closed and wound["cut"] and not wound["clamped"] and flow > 0.0:
		for i in range(5):
			var t := fmod(_clock * 2.0 + i * 0.2, 1.0)
			draw_circle(_bleeder() + Vector2(t * 40.0 - 8.0, -t * 70.0 + t * t * 60.0), 4.0 * (1.0 - t) + 1.0, BLOOD)
	if "clamp" in done and not "release" in done:
		var c := _bleeder()
		draw_line(c, c + Vector2(70, -110), STEEL, 5.0, true)
		draw_line(c + Vector2(6, 8), c + Vector2(95, -100), STEEL, 5.0, true)
		draw_arc(c + Vector2(83, -117), 13.0, 0.0, TAU, 20, STEEL, 4.0)
	for p in _done:
		if _step in ["suture", "stitch"]:
			draw_line(p + Vector2(-7, -7), p + Vector2(7, 7), Color(0.05, 0.05, 0.05), 3.0)
			draw_line(p + Vector2(7, -7), p + Vector2(-7, 7), Color(0.05, 0.05, 0.05), 3.0)
		elif _step == "pack_organ":
			_ellipse(p, Vector2(30, 22), Color(0.85, 0.82, 0.76))
	match _step:
		"cut_open":
			for i in range(27):
				draw_circle(_points[0].lerp(_points[1], i / 26.0), 2.5, Color.WHITE)
			if _done.size() > 1:
				draw_polyline(PackedVector2Array(_done), Color(0.35, 0.0, 0.0), 4.0, true)
			draw_circle(_points[0], 9.0, Color(1, 1, 1, 0.5))
		"suture", "stitch", "pack_organ":
			for i in range(_points.size()):
				draw_arc(_points[i], 10.0, 0.0, TAU, 20, Color(1, 1, 1, 0.9 if i == 0 else 0.4), 2.0)
		"draw_out":
			draw_line(_points[0], _points[1], Color(0, 0, 0, 0.55), 46.0, true)
			draw_circle(_held, 11.0, Color(0.72, 0.55, 0.28))
			draw_arc(_points[1], 20.0, 0.0, TAU, 24, Color.WHITE, 2.0)
		"drain":
			draw_arc(_points[0], 14.0, 0.0, TAU, 24, Color.WHITE, 2.0)
			draw_line(_points[0], _mouse if _down else _points[0], Color(0.85, 0.85, 0.7, 0.9), 10.0, true)
			draw_arc(_points[1], 18.0, 0.0, TAU, 24, Color(1, 1, 1, 0.4), 2.0)
		"set_bone":
			draw_arc(_points[0], 14.0, 0.0, TAU, 24, Color.WHITE, 2.0)
		"clean":
			_ellipse(m, Vector2(80, 50) * (1.0 - _progress), Color(0.20, 0.13, 0.07, 0.6))
		"cast":
			for i in range(int(_progress * 12.0)):
				draw_line(m + Vector2(-140 + i * 24, -130), m + Vector2(-110 + i * 24, 130), Color(0.90, 0.88, 0.83, 0.92), 30.0)
	if closed:
		draw_line(m + Vector2(-110, 0), m + Vector2(110, 0), Color(0.3, 0.1, 0.08), 3.0)
		for i in range(7):
			draw_line(m + Vector2(-90 + i * 30, -9), m + Vector2(-90 + i * 30, 9), Color(0.05, 0.05, 0.05), 2.0)
	var part: String = BodyModel.WORDS[wound["part"]]
	draw_string(font, Vector2(14, 24), part.capitalize(), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	draw_string(font, Vector2(14, 44), "Repaired." if closed else HELP[_step], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.95, 0.9, 0.7))
	if not tool.is_empty() and Rect2(Vector2.ZERO, size).has_point(_mouse):
		_draw_tool()

## The instrument in the hand, at the pointer.
func _draw_tool() -> void:
	var p := _mouse
	var back := Vector2(46, -54)
	match tool:
		"clean", "pack_organ": _ellipse(p, Vector2(15, 11), Color(0.88, 0.86, 0.80))
		"cut_open":
			draw_colored_polygon(PackedVector2Array([p, p + Vector2(18, -13), p + Vector2(14, -20)]), STEEL)
			draw_line(p + Vector2(16, -17), p + back, STEEL.darkened(0.35), 6.0, true)
		"cast": draw_rect(Rect2(p - Vector2(16, 12), Vector2(32, 24)), Color(0.9, 0.88, 0.83))
		"drain": draw_line(p, p + back, Color(0.85, 0.85, 0.7), 8.0, true)
		"set_bone": draw_arc(p, 14.0, 0.0, TAU, 20, SKIN.lightened(0.3), 5.0)
		"suture", "stitch":
			draw_arc(p + Vector2(8, -6), 10.0, 0.6, 3.9, 16, STEEL, 2.5)
			draw_line(p + Vector2(16, -10), p + back, Color(0.1, 0.1, 0.1), 1.5)
		_:
			draw_line(p, p + back, STEEL, 4.0, true)
			draw_line(p, p + back.rotated(0.22), STEEL, 4.0, true)
