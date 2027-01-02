class_name SurgeryField
extends Control
## The wound seen close, worked with the mouse. Pick an instrument, then use it on the field:
## slice along the incision curve, clamp the pulsing vessel, drag needle & thread across each
## stitch, draw the bullet out along its channel, align broken bone, pack gauze, or wrap plaster.
## Rough work causes local trauma/bleeding at the wound rather than broad blood deduction.

signal said(words: String)

const TOOLS: Array = [["clean", "Swab"], ["cut_open", "Scalpel"], ["clamp", "Clamp"], ["suture", "Suture"], ["release", "Unclamp"],
	["draw_out", "Forceps"], ["stitch", "Stitch"], ["pack_organ", "Gauze"], ["drain", "Drain"], ["set_bone", "Set bone"], ["cast", "Plaster"]]
const HELP: Dictionary = {"clean": "Scrub across the wound to clear debris.", "cut_open": "Slice along the dotted incision path.",
	"clamp": "Click the pulsing vessel end to clamp it.", "suture": "Press a stitch entry point and drag across the tear to tie.",
	"release": "Click the clamp to release and check the repair.", "draw_out": "Grasp the bullet and drag it steadily along the channel.",
	"stitch": "Press each entry lip and drag across the wound to close it.", "pack_organ": "Press and pack gauze onto each bleeding pocket.",
	"drain": "Press between the ribs and advance the tube into the chest.", "set_bone": "Drag the loose bone end back into line.",
	"cast": "Wrap plaster back and forth across the limb."}
const SKIN := Color(0.56, 0.37, 0.27)
const MUSCLE := Color(0.40, 0.10, 0.09)
const DEEP := Color(0.24, 0.05, 0.05)
const BLOOD := Color(0.45, 0.0, 0.02, 0.85)
const BONE := Color(0.82, 0.77, 0.63)
const STEEL := Color(0.75, 0.78, 0.80)

var casualty: MedCasualty
var wound: Dictionary = {}
var tool: String = ""

var _points: Array[Vector2] = [] ## Active targets for the current step.
var _stitch_pairs: Array[Array] = [] ## [[entry, exit], ...] for interactive drag-stitching.
var _done_stitches: Array[Array] = [] ## Completed [entry, exit] pairs.
var _done: Array[Vector2] = []
var _debris: Array[Vector2] = []
var _progress: float = 0.0
var _rough: float = 0.0
var _cut_idx: int = 0
var _down: bool = false
var _held := Vector2.ZERO ## The bullet, loose bone, or active needle end while dragged.
var _mouse := Vector2.ZERO
var _clock: float = 0.0
var _step: String = ""
var _slip_cooldown: float = 0.0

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
	_stitch_pairs.clear()
	_done_stitches.clear()
	_done.clear()
	_debris.clear()
	_progress = 0.0
	_rough = 0.0
	_cut_idx = 0
	_down = false
	_slip_cooldown = 0.0
	var m := middle()
	match _step:
		"cut_open":
			_points.assign([
				m + Vector2(-130, -10),
				m + Vector2(-65, -2),
				m + Vector2(0, 4),
				m + Vector2(65, 2),
				m + Vector2(130, 10),
			])
		"clamp", "release":
			_points.assign([m + Vector2(-20, 6)])
		"suture":
			_stitch_pairs = [
				[m + Vector2(-48, -16), m + Vector2(-42, 22)],
				[m + Vector2(-26, -16), m + Vector2(-22, 22)],
				[m + Vector2(-4, -16), m + Vector2(-2, 22)],
				[m + Vector2(18, -16), m + Vector2(20, 22)],
			]
			_points.assign([_stitch_pairs[0][0], _stitch_pairs[0][1]])
		"stitch":
			for i in range(5):
				var x := -100.0 + i * 50.0
				_stitch_pairs.append([m + Vector2(x, -28.0), m + Vector2(x + 6.0, 28.0)])
			_points.assign([_stitch_pairs[0][0], _stitch_pairs[0][1]])
		"pack_organ":
			_points.assign([m + Vector2(-70, -20), m + Vector2(30, 35), m + Vector2(85, -30)])
		"drain":
			_points.assign([m + Vector2(-90, 30), m + Vector2(10, 5)])
		"draw_out":
			_points.assign([m + Vector2(55, 45), m + Vector2(-105, -75)])
		"set_bone":
			_points.assign([m + Vector2(14, 0)])
		"clean":
			_points.assign([m])
			_debris.assign([
				m + Vector2(-45, -18), m + Vector2(10, -26), m + Vector2(50, -8),
				m + Vector2(-30, 22), m + Vector2(25, 24), m + Vector2(-5, 2),
			])
		"cast":
			_points.assign([m])
	_held = m + Vector2(55, 45) if _step == "draw_out" else m + Vector2(58, 44)
	queue_redraw()

func step_name() -> String:
	return _step

func targets() -> Array[Vector2]:
	return _points

func _finish() -> void:
	var what := _step
	var why := casualty.perform(what, wound, clampf(_rough, 0.0, 1.5))
	said.emit(why if not why.is_empty() else ("Done, though rough." if _rough > 0.5 else "Done."))
	_layout()

## Whether the right instrument is in the hand; the wrong one adds shock/pain on touching him.
func _armed() -> bool:
	if _step.is_empty():
		return false
	if tool.is_empty():
		said.emit("Pick an instrument first.")
		return false
	if tool != _step:
		casualty.hurt(0.8)
		said.emit("Wrong instrument.")
		return false
	return true

func _step_progress() -> float:
	match _step:
		"cut_open": return float(_cut_idx) / maxf(1.0, float(_points.size() - 1))
		"suture", "stitch":
			var total := _done_stitches.size() + _stitch_pairs.size()
			return float(_done_stitches.size()) / maxf(1.0, float(total))
		"pack_organ":
			return float(_done.size()) / maxf(1.0, float(_done.size() + _points.size()))
		"clean", "cast":
			return clampf(_progress, 0.0, 1.0)
	return 0.0

func press(at: Vector2) -> void:
	_mouse = at
	if not _armed():
		return
	_down = true
	match _step:
		"clamp", "release":
			if at.distance_to(_bleeder()) < 24.0:
				_finish()
			else:
				_slip(0.4, "Missed the vessel.")
		"suture", "stitch":
			if not _stitch_pairs.is_empty() and at.distance_to(_stitch_pairs[0][0]) < 20.0:
				_held = at
			else:
				_down = false
				_slip(0.2, "Start at the entry mark.")
		"pack_organ":
			if not _points.is_empty() and at.distance_to(_points[0]) < 22.0:
				_done.append(_points.pop_front())
				if _points.is_empty():
					_finish()
			else:
				_slip(0.25, "Press onto the bleeding pocket.")
		"cut_open":
			if at.distance_to(_points[0]) > 28.0:
				_down = false
				said.emit("Start at the first incision mark.")
			else:
				_cut_idx = 0
				_done.assign([at])
		"draw_out":
			if at.distance_to(_held) > 26.0:
				_down = false
				said.emit("Grasp the bullet with the forceps.")
		"drain":
			if at.distance_to(_points[0]) > 26.0:
				_down = false
				_slip(0.25, "Enter at the rib mark.")
		"set_bone":
			if at.distance_to(_held) > 48.0:
				_down = false

func drag(to: Vector2) -> void:
	var by := to - _mouse
	_mouse = to
	if not _down or tool != _step:
		return
	match _step:
		"clean":
			if to.distance_to(middle()) < 130.0:
				for i in range(_debris.size() - 1, -1, -1):
					if to.distance_to(_debris[i]) < 28.0:
						_debris.remove_at(i)
				_progress = maxf(_progress + by.length() / 950.0, 1.0 - float(_debris.size()) / 6.0)
				if _progress >= 1.0 and _debris.is_empty():
					_down = false
					_finish()
				elif _debris.is_empty():
					_down = false
					_finish()
		"cast":
			if to.distance_to(middle()) < 135.0:
				_progress += by.length() / 1350.0
				if _progress >= 1.0:
					_down = false
					_finish()
		"cut_open":
			var seg_a := _points[_cut_idx]
			var seg_b := _points[mini(_cut_idx + 1, _points.size() - 1)]
			var off := to.distance_to(Geometry2D.get_closest_point_to_segment(to, seg_a, seg_b))
			if off > 22.0 and _slip_cooldown <= 0.0:
				_rough += 0.15
				_slip_cooldown = 0.25
				casualty.hurt(0.2, wound)
			_done.append(to)
			if to.distance_to(seg_b) < 22.0:
				_cut_idx += 1
				if _cut_idx >= _points.size() - 1:
					_down = false
					_finish()
		"suture", "stitch":
			_held = to
			if not _stitch_pairs.is_empty() and to.distance_to(_stitch_pairs[0][1]) < 20.0:
				_done_stitches.append(_stitch_pairs.pop_front())
				_down = false
				if _stitch_pairs.is_empty():
					_finish()
				else:
					_points.assign([_stitch_pairs[0][0], _stitch_pairs[0][1]])
		"draw_out":
			var off := to.distance_to(Geometry2D.get_closest_point_to_segment(to, _points[0], _points[1]))
			if off > 26.0 and _slip_cooldown <= 0.0:
				_rough += 0.18
				_slip_cooldown = 0.25
				casualty.hurt(0.2, wound)
			_held = to
			if to.distance_to(_points[1]) < 22.0:
				_down = false
				_finish()
		"drain":
			if to.distance_to(_points[1]) < 20.0:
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
			said.emit("Incision stopped short. Start again.")
			_cut_idx = 0
			_done.clear()
		"suture", "stitch":
			if not _stitch_pairs.is_empty():
				if at.distance_to(_stitch_pairs[0][1]) < 22.0:
					_done_stitches.append(_stitch_pairs.pop_front())
					if _stitch_pairs.is_empty():
						_finish()
					else:
						_points.assign([_stitch_pairs[0][0], _stitch_pairs[0][1]])
				else:
					said.emit("Pull the thread across to the opposite lip.")
		"draw_out":
			said.emit("Forceps slipped — bullet fell back.")
			_held = _points[0]
		"set_bone":
			if _held.distance_to(_points[0]) < 16.0:
				_rough += _held.distance_to(_points[0]) / 40.0
				_finish()
			else:
				said.emit("Bone fragments still out of line.")

func _slip(how_much: float, words: String) -> void:
	var vascular := _step in ["clamp", "release", "suture", "cut_open", "draw_out", "pack_organ", "drain"]
	casualty.hurt(how_much, wound if vascular else {})
	said.emit(words)

## The torn vessel jumps with his pulse (unless arrested), so the clamp has to be placed with care.
func _bleeder() -> Vector2:
	var pulse_scale := 0.0 if (casualty != null and casualty.body.arrested) else 1.0
	return _points[0] + Vector2(sin(_clock * 3.1) * 7.0, sin(_clock * 4.7) * 4.0) * pulse_scale if _step == "clamp" else middle() + Vector2(-20, 6)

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
	_slip_cooldown = maxf(0.0, _slip_cooldown - delta)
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
	var cut_open_amt := _step_progress() if _step == "cut_open" and _down else (1.0 if "cut_open" in done else 0.0)
	var stitch_close := _step_progress() if _step == "stitch" else 0.0
	var opened: bool = cut_open_amt > 0.05 or wound["cut"] or "lung" in wound["organs"] or "heart" in wound["organs"]
	var closed := _step.is_empty()
	_ellipse(m, Vector2(215, 135), SKIN)
	if opened and not closed:
		var open_scale := lerpf(1.0, 0.35, stitch_close) * (cut_open_amt if _step == "cut_open" else 1.0)
		_ellipse(m, Vector2(150, 78 * maxf(0.2, open_scale)), MUSCLE)
		for i in range(9):
			draw_line(m + Vector2(-140 + i * 34, -52 * maxf(0.2, open_scale)), m + Vector2(-124 + i * 34, 54 * maxf(0.2, open_scale)), MUSCLE.lightened(0.12), 3.0)
		_ellipse(m, Vector2(95, 48 * maxf(0.2, open_scale)), DEEP)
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
	# Debris spots when cleaning
	for d in _debris:
		_ellipse(d, Vector2(14, 9), Color(0.20, 0.13, 0.07, 0.78))
	# The hole itself and the blood welling from it
	var flow := casualty.flow(wound)
	if not closed and flow > 0.0:
		_ellipse(m + Vector2(-20, 6), Vector2.ONE * (14.0 + minf(60.0, flow * 2500.0) + sin(_clock * 6.0) * 3.0), BLOOD)
	if not closed and wound["cut"] and not wound["clamped"] and not casualty.body.arrested and flow > 0.0:
		var pulse_hz := maxf(0.8, casualty.body.heart / 40.0)
		var force := clampf(casualty.body.systolic / 120.0, 0.25, 1.0)
		for i in range(5):
			var t := fmod(_clock * pulse_hz + i * 0.2, 1.0)
			draw_circle(_bleeder() + Vector2(t * 40.0 * force - 8.0, -t * 70.0 * force + t * t * 60.0), 4.0 * (1.0 - t) + 1.0, BLOOD)
	if "clamp" in done and not "release" in done:
		var c := _bleeder()
		draw_line(c, c + Vector2(70, -110), STEEL, 5.0, true)
		draw_line(c + Vector2(6, 8), c + Vector2(95, -100), STEEL, 5.0, true)
		draw_arc(c + Vector2(83, -117), 13.0, 0.0, TAU, 20, STEEL, 4.0)
	for pair in _done_stitches:
		draw_line(pair[0], pair[1], Color(0.08, 0.08, 0.10), 2.2, true)
		draw_circle(pair[1], 3.0, Color(0.05, 0.05, 0.05))
	for p in _done:
		if _step == "pack_organ":
			_ellipse(p, Vector2(30, 22), Color(0.85, 0.82, 0.76))
	match _step:
		"cut_open":
			for i in range(_points.size() - 1):
				for j in range(7):
					draw_circle(_points[i].lerp(_points[i + 1], j / 6.0), 2.3, Color.WHITE)
			if _done.size() > 1:
				draw_polyline(PackedVector2Array(_done), Color(0.35, 0.0, 0.0), 4.5, true)
			draw_circle(_points[0], 9.0, Color(1, 1, 1, 0.55))
		"suture", "stitch":
			if not _stitch_pairs.is_empty():
				var e: Vector2 = _stitch_pairs[0][0]
				var x: Vector2 = _stitch_pairs[0][1]
				draw_arc(e, 10.0, 0.0, TAU, 20, Color(1, 1, 1, 0.9), 2.0)
				draw_arc(x, 10.0, 0.0, TAU, 20, Color(0.4, 0.95, 0.6, 0.85 if _down else 0.45), 2.0)
				if _down:
					draw_line(e, _held, Color(0.12, 0.12, 0.15), 2.0, true)
			for i in range(1, _stitch_pairs.size()):
				draw_arc(_stitch_pairs[i][0], 7.0, 0.0, TAU, 16, Color(1, 1, 1, 0.3), 1.5)
		"pack_organ":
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
			var aligned := _held.distance_to(_points[0]) < 16.0
			draw_arc(_points[0], 14.0, 0.0, TAU, 24, Color(0.35, 0.95, 0.45) if aligned else Color.WHITE, 2.0)
		"cast":
			for i in range(int(_progress * 12.0)):
				draw_line(m + Vector2(-140 + i * 24, -130), m + Vector2(-110 + i * 24, 130), Color(0.90, 0.88, 0.83, 0.92), 30.0)
	if closed:
		draw_line(m + Vector2(-110, 0), m + Vector2(110, 0), Color(0.3, 0.1, 0.08), 3.0)
		for i in range(7):
			draw_line(m + Vector2(-90 + i * 30, -9), m + Vector2(-90 + i * 30, 9), Color(0.05, 0.05, 0.05), 2.0)
	var part: String = BodyModel.WORDS[wound["part"]]
	var steps := MedCasualty.repair_steps(wound)
	var step_idx := mini(done.size() + 1, steps.size())
	var header := "%s  (%d/%d)" % [part.capitalize(), step_idx, steps.size()] if not closed else part.capitalize()
	draw_string(font, Vector2(14, 24), header, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	draw_string(font, Vector2(14, 44), "Repaired." if closed else HELP[_step], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.95, 0.9, 0.7))
	if not closed:
		draw_rect(Rect2(14, 52, 200, 5), Color(0.2, 0.22, 0.18))
		draw_rect(Rect2(14, 52, 200.0 * _step_progress(), 5), Color(0.45, 0.88, 0.45))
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
