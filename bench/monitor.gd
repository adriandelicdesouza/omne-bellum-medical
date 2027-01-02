class_name PatientMonitor
extends Control
## A field monitor beside him: heart trace, pulse wave, breathing, and the numbers. It beeps with each
## beat, lower as the oxygen falls, and sounds a steady tone when the heart stops.

const GREEN := Color(0.35, 0.95, 0.45)
const CYAN := Color(0.35, 0.85, 0.95)
const YELLOW := Color(0.95, 0.85, 0.35)
const RED := Color(1.0, 0.35, 0.3)
const POINTS: int = 240

var vitals: MedVitals
var sound: bool = true

var _traces: Array[PackedFloat32Array] = []
var _head: int = 0
var _beat: float = 0.0
var _breath: float = 0.0
var _since: float = 0.0
var _clock: float = 0.0
var _player := AudioStreamPlayer.new()

func _init() -> void:
	for i in range(3):
		var t := PackedFloat32Array()
		t.resize(POINTS)
		_traces.append(t)

func _ready() -> void:
	custom_minimum_size = Vector2(330, 300)
	add_child(_player)
	_player.volume_db = -18.0

static func _tone(hz: float, seconds: float) -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(int(rate * seconds) * 2)
	for i in range(data.size() / 2):
		var fade := minf(1.0, minf(i, data.size() / 2 - i) / 200.0)
		data.encode_s16(i * 2, int(sin(TAU * hz * i / rate) * 12000.0 * fade))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav

const RHYTHM_NAMES: Array[String] = ["SINUS", "TACHY", "BRADY", "VT", "VF", "PEA", "ASYSTOLE"]

## One heart beat, `at` from 0 to 1: the little P wave, the sharp QRS and the T wave, or arrhythmia.
static func ecg(at: float, rhythm: int = MedPhysiology.Rhythm.SINUS, clock: float = 0.0) -> float:
	match rhythm:
		MedPhysiology.Rhythm.VT:
			return 0.65 * sin(at * TAU) + 0.25 * sin(at * TAU * 2.0) - 0.15 * cos(at * TAU * 3.0)
		MedPhysiology.Rhythm.VF:
			return 0.28 * sin(clock * 31.0) + 0.22 * sin(clock * 47.0) + 0.14 * sin(clock * 73.0)
		MedPhysiology.Rhythm.PEA:
			var wide := func(middle: float, wide_w: float, high: float) -> float: return high * exp(-pow((at - middle) / wide_w, 2.0))
			return wide.call(0.26, 0.032, 0.55) + wide.call(0.32, 0.035, -0.25)
		MedPhysiology.Rhythm.ASYSTOLE:
			return 0.0
	var bump := func(middle: float, wide: float, high: float) -> float: return high * exp(-pow((at - middle) / wide, 2.0))
	return bump.call(0.12, 0.035, 0.13) + bump.call(0.235, 0.012, -0.18) + bump.call(0.26, 0.012, 1.0) + bump.call(0.29, 0.014, -0.28) + bump.call(0.52, 0.06, 0.26)

func advance(delta: float) -> void:
	_since += delta
	_clock += delta
	while _since >= 0.02:
		_since -= 0.02
		var before := _beat
		var rate := vitals.heart if not (vitals.arrested and vitals.compressing) else maxf(vitals.heart, 100.0)
		_beat += rate / 60.0 * 0.02
		if _beat >= 1.0:
			_beat = fmod(_beat, 1.0)
		var has_pulse := not vitals.arrested or vitals.compressing
		if before < 0.26 and _beat >= 0.26 and sound and vitals.heart > 1.0 and has_pulse and is_visible_in_tree():
			_player.stream = _tone(440.0 + maxf(0.0, vitals.oxygen - 70.0) * 16.0, 0.07)
			_player.play()
		_breath = fmod(_breath + vitals.breaths / 60.0 * 0.02, 1.0)
		var e := ecg(_beat, vitals.rhythm, _clock)
		if vitals.arrested and vitals.compressing:
			e += 0.22 * sin(_beat * TAU) # CPR motion artifact on ECG
		_traces[0][_head] = e
		var pleth := 0.0
		if vitals.spo2_valid and has_pulse and rate > 1.0:
			if vitals.perfusion >= 0.35:
				pleth = (exp(-pow((_beat - 0.45) / 0.12, 2.0)) + 0.32 * exp(-pow((_beat - 0.72) / 0.09, 2.0))) * vitals.perfusion
			else:
				# Low-perfusion blunted sinusoidal wave (no dicrotic notch)
				pleth = (0.5 - 0.5 * cos(_beat * TAU)) * vitals.perfusion
		_traces[1][_head] = pleth
		_traces[2][_head] = sin(_breath * TAU) * 0.5 + 0.5 if vitals.breaths > 1.0 else 0.0
		_head = (_head + 1) % POINTS
	if (vitals.mind == MedVitals.Mind.DEAD or (vitals.arrested and not vitals.compressing)) and sound and not _player.playing and is_visible_in_tree():
		_player.stream = _tone(520.0, 1.0)
		_player.play()
	queue_redraw()

func _draw() -> void:
	if vitals == null:
		return
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.05, 0.05, 0.94))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.35, 0.37, 0.30), false, 3.0)
	var r_name: String = "CPR" if (vitals.arrested and vitals.compressing) else RHYTHM_NAMES[clampi(vitals.rhythm, 0, RHYTHM_NAMES.size() - 1)]
	var spo2_val := "%d%%" % roundi(vitals.oxygen) if vitals.spo2_valid else "---"
	var spo2_sub := "PI %.0f%%" % (vitals.perfusion * 100.0) if vitals.spo2_valid else "no signal"
	var rows := [["ECG  %s" % r_name, GREEN, "%d" % roundi(vitals.heart), "pulse /min", vitals.arrested or vitals.heart < 50.0 or vitals.heart > 125.0],
		["SpO2", CYAN, spo2_val, spo2_sub, (not vitals.spo2_valid and vitals.mind != MedVitals.Mind.DEAD) or vitals.oxygen < 90.0],
		["RESP", YELLOW, "%d" % roundi(vitals.breaths), "breaths /min", vitals.breaths < 8.0 or vitals.breaths > 28.0]]
	for r in range(rows.size()):
		var top := 8.0 + r * 72.0
		var wide := size.x - 112.0
		var line := PackedVector2Array()
		for i in range(POINTS):
			var v := _traces[r][(_head + i) % POINTS]
			line.append(Vector2(8.0 + wide * i / POINTS, top + 56.0 - v * 44.0))
		draw_polyline(line, rows[r][1], 1.6, true)
		var alarm: bool = rows[r][4] and fmod(_clock, 0.8) < 0.5
		var colour: Color = RED if alarm else rows[r][1]
		draw_string(font, Vector2(8, top + 12), rows[r][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, rows[r][1])
		draw_string(font, Vector2(size.x - 98, top + 40), rows[r][2], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, colour)
		draw_string(font, Vector2(size.x - 98, top + 56), rows[r][3], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, colour)
	var low: bool = vitals.systolic < 90.0
	draw_string(font, Vector2(8, 248), "BLOOD PRESSURE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	draw_string(font, Vector2(8, 284), "%d / %d" % [roundi(vitals.systolic), roundi(vitals.diastolic)], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, RED if low else Color.WHITE)
	var mind: String = ["ALERT", "CONFUSED", "PAIN ONLY", "UNRESPONSIVE", "DEAD"][vitals.mind]
	draw_string(font, Vector2(size.x - 130, 278), mind, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GREEN if vitals.mind == 0 else (RED if vitals.mind >= 2 else YELLOW))
