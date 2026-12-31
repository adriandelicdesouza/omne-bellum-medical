class_name Ragdoll
extends RefCounted
## A body with nobody in it: fifteen weights joined by sticks, which fall, fold over walls and trench
## edges and come to rest. It only decides what a fallen man looks like. Where he lies for bullets and
## bandages stays Rifleman.pos (D10), so nothing here throws him far from there.

enum { PELVIS, NECK, HEAD, L_ARM, L_ELBOW, L_HAND, R_ARM, R_ELBOW, R_HAND, L_HIP, L_KNEE, L_FOOT, R_HIP, R_KNEE, R_FOOT, BUTT, MUZZLE }
const BONE: Array[int] = [SoldierView.HIPS, SoldierView.NECK, SoldierView.HEAD, SoldierView.L_ARM, SoldierView.L_FOREARM, SoldierView.L_HAND, SoldierView.R_ARM, SoldierView.R_FOREARM, SoldierView.R_HAND,
	SoldierView.L_THIGH, SoldierView.L_SHIN, SoldierView.L_FOOT, SoldierView.R_THIGH, SoldierView.R_SHIN, SoldierView.R_FOOT]
const CROWN := Vector3(0.0, 0.10, -0.02) ## From the head's joint to its middle.
const THICK: Array[float] = [0.12, 0.08, 0.115, 0.085, 0.05, 0.045, 0.085, 0.05, 0.045, 0.10, 0.065, 0.075, 0.10, 0.065, 0.075, 0.035, 0.035]
const LIGHT: Array[float] = [0.4, 0.5, 1.0, 0.7, 1.2, 1.6, 0.7, 1.2, 1.6, 0.6, 1.0, 1.4, 0.6, 1.0, 1.4, 1.0, 1.0] ## One over the weight.
## [one, other, stiffness]: kept as far apart as they were made
const STICKS: Array = [[0, 1, 1.0], [0, 9, 1.0], [0, 12, 1.0], [9, 12, 1.0], [1, 3, 1.0], [1, 6, 1.0], [3, 6, 1.0], [1, 2, 1.0], [3, 4, 1.0], [4, 5, 1.0], [6, 7, 1.0], [7, 8, 1.0],
	[9, 10, 1.0], [10, 11, 1.0], [12, 13, 1.0], [13, 14, 1.0], [3, 9, 0.35], [6, 12, 0.35], [3, 12, 0.35], [6, 9, 0.35], [1, 9, 0.35], [1, 12, 0.35], [15, 16, 1.0]]
## [one, other, metres]: never closer than this, so that no joint folds into the body
const APART: Array = [[2, 3, 0.20], [2, 6, 0.20], [2, 0, 0.52], [3, 5, 0.20], [6, 8, 0.20], [9, 11, 0.40], [12, 14, 0.40], [10, 13, 0.14], [11, 14, 0.16], [10, 1, 0.42], [13, 1, 0.42],
	[4, 0, 0.20], [7, 0, 0.20], [5, 0, 0.19], [8, 0, 0.19], [5, 1, 0.19], [8, 1, 0.19], [5, 2, 0.17], [8, 2, 0.17]]
## [one, other, metres, how firmly]: a limp body lies stretched out rather than curled up
const SPRAWL: Array = [[9, 11, 0.80, 0.035], [12, 14, 0.80, 0.035], [10, 1, 0.80, 0.05], [13, 1, 0.80, 0.05], [11, 1, 1.20, 0.02], [14, 1, 1.20, 0.02], [3, 5, 0.42, 0.03], [6, 8, 0.42, 0.03], [5, 0, 0.36, 0.03], [8, 0, 0.36, 0.03], [10, 13, 0.26, 0.04], [2, 0, 0.66, 0.10]]
const STEP: float = 1.0 / 60.0
const ROUNDS: int = 6
const FASTEST: float = 7.0 ## assumption: keeps a man thrown by a grenade within a step or two of where he stood
const LEASH_M: float = 1.4 ## Past this he slows down as if the ground were rougher.
const GRIP: float = 0.55 ## How much of its sliding a part loses in each step on the ground.
const LONGEST_SEC: float = 8.0

var at := PackedVector3Array()
var still: bool = false
var age: float = 0.0
var landed: float = 0.0 ## Seconds since his body first lay on something.
var _was := PackedVector3Array()
var _long := PackedFloat32Array()
var _ground: FightGround
var _left_over: float = 0.0
var _calm: int = 0
var _bend: Array[Vector3] = [Vector3.BACK, Vector3.BACK, Vector3.FORWARD, Vector3.FORWARD] ## Which way each elbow and knee points.
var _from := Vector3.ZERO
var _gun_turn := Basis.IDENTITY
var _gun_mid := Vector3.ZERO
var _gun_down: bool = false

## `joints` are where his joints are now, in the world; `gun` is his weapon there.
func _init(ground: FightGround, joints: PackedVector3Array, size: float, gun: Transform3D, vel: Vector3) -> void:
	_ground = ground
	at = joints.duplicate()
	_from = joints[PELVIS]
	at.append(gun * Vector3(0.0, -0.01, 0.26))
	at.append(gun * Vector3(0.0, 0.01, -0.42))
	_gun_turn = gun.basis.orthonormalized()
	_gun_mid = _gun_turn.inverse() * (gun.origin - (at[BUTT] + at[MUZZLE]) * 0.5)
	_was.resize(at.size())
	for i in range(at.size()):
		_was[i] = at[i] - vel * STEP
	for s in STICKS:
		_long.append(at[BUTT].distance_to(at[MUZZLE]) if s[0] == BUTT else _apart_at_rest(s[0], s[1]) * size)

static func _apart_at_rest(a: int, b: int) -> float:
	return _made(a).distance_to(_made(b))

static func _made(i: int) -> Vector3:
	return SoldierView._rest[BONE[i]] + (CROWN if i == HEAD else Vector3.ZERO)

## Pushes one place on him, and through it the rest, by `speed` in m/s.
func strike(where: Vector3, speed: Vector3, wide: float = 0.22) -> void:
	for i in range(BUTT):
		var k := exp(-pow(at[i].distance_to(where) / wide, 2.0))
		_was[i] -= speed * k * STEP

func throw(speed: Vector3) -> void:
	for i in range(at.size()):
		_was[i] -= speed * STEP * (1.0 if i < BUTT else 1.3)

## His legs give way: the knees go forward and sideways, and the rest follows them down.
func buckle(ahead: Vector3, luck: float) -> void:
	var side := ahead.cross(Vector3.UP)
	for i in [L_KNEE, R_KNEE]:
		_was[i] -= (ahead * (1.5 if (luck > 0.5) == (i == L_KNEE) else 0.7) + side * (luck - 0.5) * 1.6) * STEP
	for i in [NECK, HEAD, L_ARM, R_ARM]:
		_was[i] -= (side * (luck - 0.5) * 0.9 - ahead * (luck * 1.4 - 0.7)) * STEP

func run(dt: float) -> void:
	if still:
		return
	_left_over = minf(_left_over + dt, 0.1)
	while _left_over >= STEP and not still:
		_left_over -= STEP
		_step()

func _step() -> void:
	age += STEP
	var moved := 0.0
	var gone := Vector2(at[PELVIS].x - _from.x, at[PELVIS].z - _from.z).length()
	var drag := 0.995 if gone < LEASH_M else 0.86
	for i in range(at.size()):
		var v := (at[i] - _was[i]) * Vector3(drag, 0.995, drag)
		v = v.limit_length(FASTEST * STEP)
		moved = maxf(moved, v.length())
		_was[i] = at[i]
		at[i] += v + Vector3(0.0, -SmallArms.G * STEP * STEP, 0.0)
	for _r in range(ROUNDS):
		for n in range(STICKS.size()):
			var s: Array = STICKS[n]
			_hold(s[0], s[1], _long[n], s[2])
		for s in APART:
			if at[s[0]].distance_squared_to(at[s[1]]) < s[2] * s[2]:
				_hold(s[0], s[1], s[2], 0.6)
		for s in SPRAWL:
			if at[s[0]].distance_squared_to(at[s[1]]) < s[2] * s[2]:
				_hold(s[0], s[1], s[2], s[3])
		_joints()
	var down := false
	for i in range(at.size()):
		if _keep_out(i):
			down = down or i <= NECK or i == L_HIP or i == R_HIP
			_gun_down = _gun_down or i >= BUTT
	if down or landed > 0.0:
		landed += STEP
	if _gun_down: # it falls over onto its side
		var x := _gun_turn.x
		var flat := Vector3.UP if x.y >= 0.0 else Vector3.DOWN
		_gun_turn = _gun_turn.orthonormalized().slerp(_frame_of(at[MUZZLE] - at[BUTT], flat).orthonormalized(), 0.14)
	_calm = _calm + 1 if moved < 0.0022 else 0
	still = _calm > 25 or age > LONGEST_SEC

func _hold(a: int, b: int, far: float, firm: float) -> void:
	var gap := at[b] - at[a]
	var now := gap.length()
	if now < 0.0001:
		return
	var share := LIGHT[a] / (LIGHT[a] + LIGHT[b])
	var fix := gap * ((now - far) / now * firm)
	at[a] += fix * share
	at[b] -= fix * (1.0 - share)

## Knees bend one way only, and elbows the other.
func _joints() -> void:
	var ahead := hips().z * -1.0
	var back := chest().z
	for n in range(4):
		var top: int = [L_ARM, R_ARM, L_HIP, R_HIP][n]
		var wrong := -(at[top + 1] - (at[top] + at[top + 2]) * 0.5).dot(back if n < 2 else ahead)
		if wrong > 0.0:
			var fix := (back if n < 2 else ahead) * wrong * 0.5
			at[top + 1] += fix
			at[top] -= fix * 0.3
			at[top + 2] -= fix * 0.5
		if n >= 2: # a thigh does not go far behind him
			var behind := -(at[top + 1] - at[top]).dot(ahead) - 0.12
			if behind > 0.0:
				at[top + 1] += ahead * behind * 0.5

## Out of the earth, walls and boxes. True when it touches something.
func _keep_out(i: int) -> bool:
	var p := at[i]
	var r := THICK[i]
	var touched := false
	var deep := _ground.height(p.x, p.z) + r - p.y
	if deep > 0.0:
		var n := _ground.normal(p.x, p.z)
		p += n * deep * n.y
		touched = true
	for b in _ground._near.get(Vector2i(floori(p.x / FightGround.CELL), floori(p.z / FightGround.CELL)), []):
		var box: Dictionary = _ground.boxes[b]
		if box["mat"] == "leaf":
			continue
		var o: Vector3 = p - box["c"]
		var h: Vector3 = box["half"]
		var c: float = box["cos"]
		var s: float = box["sin"]
		o = Vector3(o.x * c - o.z * s, o.y, o.x * s + o.z * c)
		var q := o.clamp(-h, h)
		var out := o - q
		var far := out.length()
		if far >= r:
			continue
		if far > 0.0001:
			o = q + out / far * r
		else: # right inside: out by the nearest way, but never down
			var left := Vector3(h.x - absf(o.x), h.y - o.y, h.z - absf(o.z))
			var axis: int = left.min_axis_index()
			o[axis] = (h[axis] + r) * (1.0 if axis == 1 or o[axis] >= 0.0 else -1.0)
		p = box["c"] + Vector3(o.x * c + o.z * s, o.y, -o.x * s + o.z * c)
		touched = true
	at[i] = p
	if touched:
		_was[i] = _was[i].lerp(p, GRIP)
	return touched

# ------------------------------------------------------------------ how it turns

static func _frame_of(ahead: Vector3, x_near: Vector3) -> Basis:
	var z := -ahead.normalized()
	var x := x_near - z * x_near.dot(z)
	if x.length_squared() < 0.0001:
		x = z.cross(Vector3.UP if absf(z.y) < 0.9 else Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, z.cross(x), z)

static func _upright(x: Vector3, up: Vector3) -> Basis:
	x = x.normalized()
	var z := x.cross(up)
	if z.length_squared() < 0.000001:
		return Basis.IDENTITY
	z = z.normalized()
	return Basis(x, z.cross(x), z)

func hips() -> Basis:
	return _upright(at[R_HIP] - at[L_HIP], at[NECK] - at[PELVIS])

func chest() -> Basis:
	return _upright(at[R_ARM] - at[L_ARM], at[NECK] - at[PELVIS])

func head() -> Basis:
	return _upright(at[R_ARM] - at[L_ARM], at[HEAD] - at[NECK])

func gun() -> Transform3D:
	var turn := _frame_of(at[MUZZLE] - at[BUTT], _gun_turn.x)
	_gun_turn = turn
	return Transform3D(turn, (at[BUTT] + at[MUZZLE]) * 0.5 + turn * _gun_mid)

## Which way elbow or knee `n` (left arm, right arm, left leg, right leg) points.
func bend(n: int) -> Vector3:
	var top: int = [L_ARM, R_ARM, L_HIP, R_HIP][n]
	var along := (at[top + 2] - at[top]).normalized()
	var out := at[top + 1] - at[top]
	out -= along * out.dot(along)
	var usual := chest().z if n < 2 else -hips().z
	_bend[n] = (out + (usual * 0.7 + _bend[n] * 0.3) * 0.02).normalized()
	return _bend[n]
