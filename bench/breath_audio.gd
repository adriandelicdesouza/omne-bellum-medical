class_name BreathAudio
extends Node
## Procedural respiratory audio for the lab/debugger: breathing airflow, expiratory wheezing,
## and airway choking/stridor, synthesized as AudioStreamWAV without external assets.

const RATE := 22050

var _primary := AudioStreamPlayer.new()
var _secondary := AudioStreamPlayer.new()
var _inhale_wav: AudioStreamWAV
var _exhale_wav: AudioStreamWAV
var _wheeze_wav: AudioStreamWAV
var _choke_wav: AudioStreamWAV

var _phase: float = 0.0
var _choke_cd: float = 0.0

func _ready() -> void:
	_primary.bus = &"Master"
	_secondary.bus = &"Master"
	add_child(_primary)
	add_child(_secondary)
	_inhale_wav = _make_breath(0.75, 0.14, 0.18, false)
	_exhale_wav = _make_breath(0.95, 0.10, 0.12, true)
	_wheeze_wav = _make_wheeze(0.90)
	_choke_wav = _make_choke(0.65)

static func _make_wav(samples: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = samples
	return wav

static func _make_breath(seconds: float, lp: float, amp: float, exhale: bool) -> AudioStreamWAV:
	var count := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4101 if not exhale else 4102
	var filt := 0.0
	var prev := 0.0
	for i in range(count):
		var u := float(i) / float(maxi(1, count))
		var env := sin(PI * u) * (1.0 - 0.35 * u if exhale else pow(u, 0.35))
		var white := rng.randf_range(-1.0, 1.0)
		filt = lerpf(filt, white, lp)
		var hp := filt - prev * 0.72
		prev = filt
		var s := int(clampf(hp * env * amp, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, s)
	return _make_wav(data)

static func _make_wheeze(seconds: float) -> AudioStreamWAV:
	var count := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4103
	var filt := 0.0
	for i in range(count):
		var t := float(i) / float(RATE)
		var u := float(i) / float(maxi(1, count))
		var env := sin(PI * u) * (0.7 + 0.3 * sin(t * 14.0))
		var f0 := 540.0 + 55.0 * sin(t * 5.0)
		var whistle := sin(TAU * f0 * t) * 0.55 + sin(TAU * (f0 * 1.48) * t) * 0.30
		filt = lerpf(filt, rng.randf_range(-1.0, 1.0), 0.14)
		var sample := (whistle * 0.18 + filt * 0.09) * env
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	return _make_wav(data)

static func _make_choke(seconds: float) -> AudioStreamWAV:
	var count := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4104
	var filt := 0.0
	for i in range(count):
		var t := float(i) / float(RATE)
		var u := float(i) / float(maxi(1, count))
		var pulse := pow(maxf(0.0, sin(PI * fmod(u * 2.4, 1.0))), 1.4)
		var stridor := sin(TAU * (260.0 + 40.0 * sin(t * 18.0)) * t) * 0.35 + sin(TAU * 690.0 * t) * 0.22
		filt = lerpf(filt, rng.randf_range(-1.0, 1.0), 0.28)
		var sample := (stridor * 0.22 + filt * 0.24) * pulse * (1.0 - u * 0.2)
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	return _make_wav(data)

func advance(delta: float, view: CasualtyView, casualty: MedCasualty, vitals: MedVitals, sound_on: bool) -> void:
	if delta <= 0.0 or view == null or casualty == null or vitals == null:
		return
	var choking := view.is_choking()
	var wheezing := view.is_wheezing()
	var breathing := view.breath_fx and not casualty.dead and not casualty.body.arrested and vitals.breaths >= 1.0
	if not sound_on or casualty.dead or casualty.body.arrested or (not breathing and not choking and not wheezing):
		if _primary.playing:
			_primary.stop()
		if _secondary.playing:
			_secondary.stop()
		return
	_choke_cd = maxf(0.0, _choke_cd - delta)
	if choking and _choke_cd <= 0.0:
		_primary.stream = _choke_wav
		_primary.volume_db = -6.0
		_primary.pitch_scale = randf_range(0.92, 1.08)
		_primary.play()
		_choke_cd = randf_range(0.75, 1.25)
	var before := _phase
	var rate := maxf(6.0, vitals.breaths) / 60.0
	_phase = fmod(_phase + rate * delta, 1.0)
	if _phase < before:
		if breathing and not choking:
			var distress := clampf(1.0 - casualty.breath, 0.0, 1.0)
			_primary.stream = _inhale_wav
			_primary.volume_db = lerpf(-16.0, -7.0, distress)
			_primary.pitch_scale = clampf(0.95 + distress * 0.25, 0.85, 1.35)
			_primary.play()
	elif before < 0.45 and _phase >= 0.45:
		if wheezing:
			_secondary.stream = _wheeze_wav
			_secondary.volume_db = -8.0
			_secondary.pitch_scale = randf_range(0.95, 1.06)
			_secondary.play()
		elif breathing and not choking:
			var distress := clampf(1.0 - casualty.breath, 0.0, 1.0)
			_secondary.stream = _exhale_wav
			_secondary.volume_db = lerpf(-18.0, -9.0, distress)
			_secondary.pitch_scale = clampf(0.92 + distress * 0.2, 0.85, 1.25)
			_secondary.play()
