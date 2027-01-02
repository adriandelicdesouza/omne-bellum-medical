class_name BenchGore
extends Node3D
## What his blood does that can be seen, driven by his record and never changing it: the spray where a
## bullet goes in and comes out, cloth soaking at the wound, an artery pumping with his pulse and pressure,
## the pool under him and the trail when he drags himself. It all stops growing when the bleeding stops.
## Colours and pictures are the game's (scripts/world/fight_gore.gd, from which `picture` is copied, as
## that script cannot be loaded without the game's battle).

const FRESH := Color(0.17, 0.010, 0.007)
const LITRES: float = 5.0 ## All of a man's blood. assumption: a grown man's, rounded.
const POOL_DEEP_M: float = 0.003 ## assumption: how deep blood stands on packed earth.
const INSIDE_SHARE: float = 0.4 ## assumption: what of a wounded organ's bleeding gets out of him.
const DROPS: int = 260
const MARKS: int = 90

var on: bool = true
var view: CasualtyView
var casualty: MedCasualty
var vitals: MedVitals

var _wounds: Dictionary = {} ## wound index -> {soak, pool, from (lost when this pool began), at, beat}
var _marks: Array[Decal] = []
var _exits: Array[Array] = [] ## [pin, soak decal, wound index] where bullets came out.
var _kept: Array[Decal] = [] ## Pools he has moved on from.
var _next_mark: int = 0
var _drops: Array[Dictionary] = []
var _next_drop: int = 0
var _mm := MultiMesh.new()
var _rng := RandomNumberGenerator.new()
var _ground := FightGround.new()

static var _pictures: Dictionary = {}

func setup(p_view: CasualtyView, p_casualty: MedCasualty, p_vitals: MedVitals) -> void:
	view = p_view
	casualty = p_casualty
	vitals = p_vitals
	_rng.seed = 11
	var ball := SphereMesh.new()
	ball.radius = 0.008
	ball.height = 0.016
	ball.radial_segments = 6
	ball.rings = 3
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.36, 0.03, 0.025)
	paint.roughness = 0.3
	ball.material = paint
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = ball
	_mm.instance_count = DROPS
	_mm.visible_instance_count = 0
	var holder := MultiMeshInstance3D.new()
	holder.multimesh = _mm
	holder.custom_aabb = AABB(Vector3(-50, -5, -50), Vector3(100, 20, 100))
	add_child(holder)

func set_on(p_on: bool) -> void:
	on = p_on
	visible = on

func clear() -> void:
	for w in _wounds.values():
		for key in ["soak", "pool"]:
			if w[key] != null:
				(w[key] as Node).queue_free()
	_wounds.clear()
	for d in _marks:
		d.queue_free()
	_marks.clear()
	for d in _kept:
		d.queue_free()
	_kept.clear()
	for e in _exits:
		if e[1] != null:
			(e[1] as Node).queue_free()
	_exits.clear()
	_next_mark = 0
	_drops.clear()
	_next_drop = 0
	_mm.visible_instance_count = 0

## The ground all his pools cover, square metres.
func pooled() -> float:
	var out := 0.0
	for d in _kept:
		out += PI * 0.25 * d.size.x * d.size.z
	for w in _wounds.values():
		if w["pool"] != null:
			out += PI * 0.25 * (w["pool"] as Decal).size.x * (w["pool"] as Decal).size.z
	return out

## How far across the pools are, for the tests.
func pool_widths() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for w in _wounds.values():
		out.append(0.0 if w["pool"] == null else (w["pool"] as Decal).size.x)
	return out

func marks() -> int:
	return _marks.size()

func drops() -> int:
	return _drops.size()

## A bullet has gone in at `entry` travelling `dir`, and out at `exit` if it came out.
func burst(entry: Vector3, exit: Vector3, dir: Vector3, came_out: bool, hard: float) -> void:
	var way := dir.normalized()
	if came_out and not casualty.wounds.is_empty():
		_exits.append([view.pin(exit), null, casualty.wounds.size() - 1])
	for i in range(int(14 * hard) + 4):
		_drop(entry, -way * _rng.randf_range(0.4, 1.8) + _scatter(0.7))
	if came_out:
		for i in range(int(48 * hard) + 8):
			_drop(exit, way * _rng.randf_range(1.0, 4.5) + _scatter(0.9))

func _scatter(by: float) -> Vector3:
	return Vector3(_rng.randfn(0.0, by), _rng.randfn(0.3, by), _rng.randfn(0.0, by)) * 0.6

func _drop(at: Vector3, v: Vector3) -> void:
	var d := {"at": at, "v": v, "moving": true, "size": _rng.randf_range(0.5, 1.4)}
	if _drops.size() < DROPS:
		_drops.append(d)
	else:
		_drops[_next_drop] = d
		_next_drop = (_next_drop + 1) % DROPS

func _decal(kind: String, take: int, cull: int) -> Decal:
	var d := Decal.new()
	var p := picture(kind, take)
	d.texture_albedo = p[0]
	d.texture_orm = p[1]
	d.cull_mask = cull
	d.modulate = Color(1.5, 1.0, 1.0) if cull == 2 else Color.WHITE # to show on dark cloth
	d.upper_fade = 0.5
	d.lower_fade = 0.5
	add_child(d)
	return d

static func _lay(d: Decal, at: Vector3, normal: Vector3, way: Vector3) -> void:
	var y := normal.normalized()
	var z := way - y * way.dot(y)
	if z.length_squared() < 0.0001:
		z = y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.FORWARD)
	z = z.normalized()
	d.global_transform = Transform3D(Basis(y.cross(z), y, z), at)

## A mark on the ground that stays.
func _mark(at: Vector3, wide: float, way: Vector3, stretch: float) -> void:
	var d: Decal
	if _marks.size() < MARKS:
		d = _decal("drip", _rng.randi() % 3, 1)
		_marks.append(d)
	else:
		d = _marks[_next_mark]
		_next_mark = (_next_mark + 1) % MARKS
	_lay(d, Vector3(at.x, _ground.height(at.x, at.z), at.z), Vector3.UP, way)
	d.size = Vector3(wide, 0.2, wide * stretch)

## Which way out of him a wound faces.
func _outward(w: Dictionary) -> Vector3:
	var at := view.pinned(w["pin"])
	var b: int = w["pin"][0]
	var from := view.joint(b)
	var to := view.joint(b + 1) if b != SoldierView.HEAD and b != SoldierView.HIPS else from + Vector3(0.0, 0.1, 0.0)
	var out := at - Geometry3D.get_closest_point_to_segment(at, from, to)
	return out.normalized() if out.length() > 0.01 else Vector3.UP

## What has come out of him through this wound, as a share of all his blood.
static func _outside(w: Dictionary) -> float:
	var share := 1.0 if (w["organs"] as Array).is_empty() or w.get("cut", false) else INSIDE_SHARE
	return float(w.get("lost", 0.0)) * share

func step(delta: float) -> void:
	for i in range(casualty.wounds.size()):
		var w: Dictionary = casualty.wounds[i]
		if w.get("blunt", false) or not w.has("pin") or delta <= 0.0:
			continue
		if not _wounds.has(i):
			_wounds[i] = {"soak": null, "pool": null, "from": 0.0, "at": Vector3.ZERO, "beat": 0.0}
		var seen: Dictionary = _wounds[i]
		var at := view.pinned(w["pin"])
		var out := _outward(w)
		var flow := casualty.flow(w)
		var lost := _outside(w)
		# The cloth round the wound, small at first and soaking outward & downward as more comes out
		if seen["soak"] == null:
			seen["soak"] = _decal("stain", i % 3, 2)
		var soak: Decal = seen["soak"]
		var soak_lost := float(w.get("lost", 0.0))
		var wide := clampf(0.045 + sqrt(soak_lost) * 1.10, 0.045, 0.50)
		var down_shift := Vector3.DOWN * minf(0.06, soak_lost * 1.4)
		_lay(soak, at + down_shift, out, Vector3.UP)
		soak.size = Vector3(wide, 0.14, wide * 1.38)
		soak.modulate = Color(1.45, 0.95, 0.95) if flow > 0.0 else Color(0.85, 0.72, 0.72)
		# The pool under the wound; when he has moved on, what it left stays and another begins
		var under := Vector3(at.x, _ground.height(at.x, at.z), at.z)
		var low := at.y - under.y < 0.55
		var moved: bool = seen["pool"] != null and Vector2(under.x - seen["at"].x, under.z - seen["at"].z).length() > 0.22
		if moved:
			if flow > 0.0:
				_mark(under, 0.16 + minf(0.14, flow * 30.0), under - seen["at"], 1.8)
			var size: float = (seen["pool"] as Decal).size.x
			if size > 0.20: # a pool worth keeping
				var kept: Decal = seen["pool"]
				_kept.append(kept)
				seen["pool"] = null
				seen["from"] = lost
			else:
				seen["at"] = under
				_lay(seen["pool"], under, Vector3.UP, Vector3.FORWARD)
		if (low or lost - float(seen["from"]) > 0.005) and seen["pool"] == null and lost - float(seen["from"]) > 0.002:
			seen["pool"] = _decal("pool", i % 3, 1)
			seen["at"] = under
			_lay(seen["pool"], under, Vector3.UP, Vector3(_rng.randf() - 0.5, 0.0, _rng.randf() - 0.5))
		if seen["pool"] != null:
			var area := (lost - float(seen["from"])) * LITRES * 0.001 / POOL_DEEP_M
			var across := maxf(0.08, 2.0 * sqrt(maxf(0.0, area) / PI))
			(seen["pool"] as Decal).size = Vector3(across, 0.2, across * 0.86)
		# Running and pumping
		if flow <= 0.0:
			continue
		seen["beat"] = float(seen["beat"]) + delta
		var target := MedVitals.target(casualty)
		if w["cut"] and flow > 0.0006 and not w["tied"]:
			if seen["beat"] >= 60.0 / maxf(30.0, target["heart"]):
				seen["beat"] = 0.0
				var force: float = clampf(target["systolic"] / 120.0, 0.0, 1.0)
				for n in range(int(4 + 14 * force)):
					_drop(at + out * 0.01, (out * 1.3 + Vector3.UP * 0.9) * force * _rng.randf_range(0.8, 1.5) + _scatter(0.12))
		elif flow > 0.0002 and seen["beat"] >= clampf(0.0005 / flow, 0.25, 4.0):
			seen["beat"] = 0.0
			_drop(at + out * 0.015, out * 0.15 + _scatter(0.08))
	# The cloth where it came out, soaked wider than where it went in
	for e in _exits:
		if int(e[2]) >= casualty.wounds.size():
			continue
		if e[1] == null:
			e[1] = _decal("stain", 1, 2)
		var back := view.pinned(e[0])
		var exit_lost := float(casualty.wounds[e[2]].get("lost", 0.0))
		var wet := clampf(0.065 + sqrt(exit_lost) * 1.15, 0.065, 0.54)
		_lay(e[1], back + Vector3.DOWN * minf(0.06, exit_lost * 1.4), _outward({"pin": e[0]}), Vector3.UP)
		(e[1] as Decal).size = Vector3(wet, 0.14, wet * 1.38)
	_fly(delta)

func _fly(delta: float) -> void:
	for i in range(_drops.size()):
		var d := _drops[i]
		if d["moving"]:
			var v: Vector3 = d["v"]
			v.y -= SmallArms.G * delta
			var to: Vector3 = d["at"] + v * delta
			var floor_y := _ground.height(to.x, to.z) + 0.006
			if to.y <= floor_y:
				to.y = floor_y
				d["moving"] = false
				if _rng.randf() < 0.3:
					_mark(to, _rng.randf_range(0.05, 0.13), v, 1.5)
				d["size"] = 0.0 # soaked in
			d["v"] = v
			d["at"] = to
		_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * maxf(0.001, float(d["size"]))), d["at"]))
	_mm.visible_instance_count = _drops.size()

# ------------------------------------------------------------------ pictures, from the game

## Blood seen from above. "splat" is thrown on, "pool" has spread, "stain" has soaked into cloth, "drip" fell, "hole" is a flush wound/bullet hole.
static func picture(kind: String, take: int) -> Array:
	var key := "%s%d" % [kind, take]
	if _pictures.has(key):
		return _pictures[key]
	const N: int = 128
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi() & 0xffff
	noise.frequency = 0.045
	var thick := PackedFloat32Array()
	thick.resize(N * N)
	var core: float = {"splat": 0.26, "pool": 0.74, "stain": 0.46, "drip": 0.34, "hole": 0.34}[kind]
	var rough: float = {"splat": 0.22, "pool": 0.26, "stain": 0.44, "drip": 0.10, "hole": 0.18}[kind]
	for y in range(N):
		for x in range(N):
			var p := Vector2(x + 0.5, y + 0.5) / N * 2.0 - Vector2.ONE
			var edge := core + noise.get_noise_2d(x, y) * rough
			var soft := 0.36 if kind == "stain" else (0.07 if kind == "hole" else 0.05)
			thick[y * N + x] = 1.0 - smoothstep(edge - soft, edge + soft, p.length())
	if kind == "splat" or kind == "drip": # drops thrown clear of the middle, long ones pointing away from it
		for _i in range(70 if kind == "splat" else 7):
			var a := rng.randf() * TAU
			var far := lerpf(core, 0.94, pow(rng.randf(), 1.4))
			var c := Vector2.from_angle(a) * far
			var r := rng.randf_range(0.010, 0.050) * (1.3 - far)
			var long := rng.randf_range(1.0, 3.4)
			var reach := int((r * long + 0.02) * N * 0.5) + 1
			var mid := Vector2i((c + Vector2.ONE) * 0.5 * N)
			for y in range(maxi(0, mid.y - reach), mini(N, mid.y + reach + 1)):
				for x in range(maxi(0, mid.x - reach), mini(N, mid.x + reach + 1)):
					var o := (Vector2(x + 0.5, y + 0.5) / N * 2.0 - Vector2.ONE - c).rotated(-a)
					var d := Vector2(o.x / long, o.y).length()
					thick[y * N + x] = maxf(thick[y * N + x], 1.0 - smoothstep(r * 0.7, r + 0.012, d))
	var paint := Image.create_empty(N, N, true, Image.FORMAT_RGBA8)
	var gloss := Image.create_empty(N, N, true, Image.FORMAT_RGBA8)
	for y in range(N):
		for x in range(N):
			var t := thick[y * N + x]
			var thin := noise.get_noise_2d(x * 2.3 + 300.0, y * 2.3) * 0.5 + 0.5
			var p := Vector2(x + 0.5, y + 0.5) / N * 2.0 - Vector2.ONE
			var c := FRESH.lerp(FRESH * 0.45, clampf(t * 0.7 + thin * 0.3, 0.0, 1.0))
			if kind == "hole":
				var center := 1.0 - smoothstep(0.10, 0.28, p.length())
				c = c.lerp(Color(0.015, 0.002, 0.002), center)
			c = c.linear_to_srgb()
			paint.set_pixel(x, y, Color(c.r, c.g, c.b, t * (0.98 if kind == "hole" else (0.96 if kind != "stain" else lerpf(0.50, 0.94, thin)))))
			var rgh := lerpf(0.42, 0.14, t) if kind == "pool" else (0.78 if kind == "stain" else (0.28 if kind == "hole" else 0.55))
			gloss.set_pixel(x, y, Color(1.0, rgh, 0.0, 1.0))
	paint.generate_mipmaps()
	gloss.generate_mipmaps()
	_pictures[key] = [ImageTexture.create_from_image(paint), ImageTexture.create_from_image(gloss)]
	return _pictures[key]
