class_name SoldierView
extends Node3D
## One soldier's body, posed from his SectorSim record (D10): stance, movement, firing, digging,
## being treated, wounded and dead. It never decides anything. The body is one skinned mesh in the
## era's uniform; feet are planted and hands held on the weapon by bending each limb to its target.

const FAR_M: float = 70.0 # beyond this a pose is worked out less often
const GROUND_M: float = 0.045 # how close a joint may come to the ground
const PALM: Vector3 = Vector3(0.085, -0.030, 0.0) # from the wrist to what the right hand holds
const SKIN: Array[Color] = [Color(0.46, 0.30, 0.215, 0.7), Color(0.36, 0.225, 0.155, 0.7)]
enum { HIPS, SPINE, CHEST, NECK, HEAD, L_SHOULDER, L_ARM, L_FOREARM, L_HAND, R_SHOULDER, R_ARM, R_FOREARM, R_HAND, L_THIGH, L_SHIN, L_FOOT, R_THIGH, R_SHIN, R_FOOT }

var entity_id: String = ""
var _skeleton: Skeleton3D
var _gun: MeshInstance3D
var _spade: MeshInstance3D
var _support: Vector3
var _phase: float = 0.0
var _last_pos: Vector3
var _shown_pos: Vector3
var _crouch: float = 0.0
var _prone: float = 0.0
var _raise: float = 0.0
var _work: float = 0.0 # digging or bandaging, weapon slung
var _laden: float = 0.0 # a crate in his arms, weapon slung
var _crate: MeshInstance3D
var _weapon_id: String = ""
var _dead_roll: float = 0.0
var _low_grip: float = 0.0 # keeps a big fist out of the player's sights
var _kick: float = 0.0
var _speed: float = 0.0
var _seed: int = 0
var _waited: float = 0.0
var _turned: Array[Basis] = [] # each joint in the body's own space
var _at: PackedVector3Array = []

static var _meshes: Dictionary = {}
static var _rest: PackedVector3Array = []
static var _parents: PackedInt32Array = []

func setup(id: String) -> void:
	entity_id = id
	name = "Soldier_" + id
	_seed = absi(id.hash())
	var ent := _record()
	var friendly: bool = ent["faction"] == "friendly"
	var medic: bool = ent["role"] == "Medic"
	var key := "%s %d %s %d" % [ent["faction"], EraLoader.look(ent["faction"]).hash(), medic, _seed % 2]
	if not _meshes.has(key):
		_meshes[key] = _make_body(friendly, medic, _seed % 2)
	_skeleton = _make_skeleton()
	add_child(_skeleton)
	var body := MeshInstance3D.new()
	body.mesh = _meshes[key]
	body.visibility_range_end = 900.0
	_skeleton.add_child(body)
	body.skin = _skeleton.create_skin_from_rest_transforms()
	body.skeleton = NodePath("..")
	_gun = MeshInstance3D.new()
	_arm(ent)
	_gun.visibility_range_end = 500.0
	add_child(_gun)
	scale = Vector3.ONE * lerpf(0.96, 1.03, (_seed / 7 % 100) / 100.0)
	_last_pos = ent["pos"]
	_shown_pos = ent["pos"]
	_dead_roll = 1.0 if ent["status"] != "ok" else 0.0
	_turned.resize(_rest.size())
	_at.resize(_rest.size())

## What the simulation says about him. FighterView reads another simulation.
func _record() -> Dictionary:
	return SectorSim.get_entity(entity_id)

## A man given another job in his squad takes over the weapon that goes with it.
func _arm(ent: Dictionary) -> void:
	_weapon_id = ent["weapon"]
	_support = WeaponMeshes.SUPPORT[String(CombatModel.weapon(_weapon_id, EraLoader.active_era)["model"])]
	_gun.mesh = _weapon_mesh(_weapon_id, ent["faction"] == "friendly")

func kick() -> void:
	_kick = 1.0

static func _make_skeleton() -> Skeleton3D:
	var model := BakedModel.of("soldier")
	_rest = model.joints
	_parents = model.parents
	var sk := Skeleton3D.new()
	for b in range(model.bones.size()):
		sk.add_bone(model.bones[b])
		var parent := model.parents[b]
		sk.set_bone_parent(b, parent)
		sk.set_bone_rest(b, Transform3D(Basis.IDENTITY, model.joints[b] - (model.joints[parent] if parent >= 0 else Vector3.ZERO)))
	sk.reset_bone_poses()
	return sk

static func _weapon_mesh(id: String, friendly: bool) -> ArrayMesh:
	var model := String(CombatModel.weapon(id, EraLoader.active_era)["model"])
	var key := "%s %s" % [model, friendly]
	if not _meshes.has(key):
		_meshes[key] = WeaponMeshes.of(model, friendly)
	return _meshes[key]

static func _spade_mesh() -> ArrayMesh:
	if not _meshes.has("spade"):
		var k := MeshKit.new()
		k.tube(Vector3(0, 0, 0.42), Vector3(0, 0, -0.42), 0.016, 0.018, MeshKit.PLANK, 9)
		k.tube(Vector3(-0.06, 0, 0.44), Vector3(0.06, 0, 0.44), 0.015, 0.015, MeshKit.PLANK, 8)
		k.block(Vector3(0, 0.0, -0.56), Vector3(0.19, 0.010, 0.27), MeshKit.shade(MeshKit.STEEL, 1.4), 0.003)
		_meshes["spade"] = k.commit()
	return _meshes["spade"]

## Cloth, webbing and helmet come from the era pack; without a `look` block both sides wear 1944.
static func _paint(look: Dictionary, key: String, fallback: Color) -> Color:
	if not look.has(key):
		return fallback
	var c: Array = look[key]
	return Color(c[0], c[1], c[2], fallback.a)

# ------------------------------------------------------------------ uniform and kit

static func _make_body(friendly: bool, medic: bool, tone: int) -> ArrayMesh:
	var look := EraLoader.look("friendly" if friendly else "enemy")
	var shape := String(look.get("helmet_shape", "brim" if friendly else "flared"))
	var cloth := _paint(look, "cloth", Color(0.165, 0.155, 0.092, 0.96) if friendly else Color(0.135, 0.150, 0.135, 0.96))
	var legs := _paint(look, "legs", Color(0.185, 0.165, 0.112, 0.96) if friendly else Color(0.125, 0.135, 0.128, 0.96))
	var webbing := _paint(look, "webbing", Color(0.215, 0.195, 0.125, 0.95) if friendly else Color(0.040, 0.034, 0.030, 0.6))
	var boot := _paint(look, "boot", Color(0.085, 0.050, 0.030, 0.6) if friendly else Color(0.028, 0.026, 0.025, 0.5))
	var helmet := _paint(look, "helmet", Color(0.105, 0.115, 0.062, 0.7) if friendly else Color(0.090, 0.100, 0.095, 0.62))
	var skin := SKIN[tone]
	var hair: Color = [Color(0.085, 0.055, 0.035, 0.9), Color(0.030, 0.024, 0.020, 0.9)][tone]
	var modern := shape == "modern"
	var k := MeshKit.new()
	k.pattern = MeshKit.Pattern.BODY
	BakedModel.of("soldier").add_to(k, "body", {
		"cloth": cloth, "shirt": MeshKit.shade(cloth, 0.75), "legs": legs, "belt": MeshKit.shade(webbing, 0.8), "boot": boot, "skin": skin,
		"mask": MeshKit.shade(cloth, 0.7) if modern and tone == 1 else skin, "collar": MeshKit.shade(cloth, 0.82), "hair": hair, "vest": webbing if modern else null})
	_dress_head(k, shape, helmet, webbing, medic)
	k.bind_rest_to(HEAD)
	_dress_chest(k, shape, friendly, cloth, webbing, helmet)
	k.bind_rest_to(CHEST)
	_dress_belt(k, shape, friendly, webbing, medic, helmet)
	k.bind_rest_to(HIPS)
	for side in [-1.0, 1.0]:
		var left: bool = side < 0.0
		if modern: # knee pads
			k.ball(Vector3(side * 0.095 - 0.006, 0.555, -0.050), Vector3(0.068, 0.085, 0.052), MeshKit.shade(webbing, 0.7), 5, 9)
		elif shape != "cap": # canvas leggings or high boots
			k.tube(Vector3(side * 0.103 - 0.006, 0.40, -0.004), Vector3(side * 0.105 - 0.006, 0.13, 0.006), 0.099, 0.078, boot if not friendly else webbing, 14, false)
		k.bind_rest_to(L_SHIN if left else R_SHIN)
	if medic: # armband
		k.tube(Vector3(-0.265, 1.392, 0.002), Vector3(-0.345, 1.380, 0.004), 0.067, 0.062, Color(0.55, 0.53, 0.48, 0.9), 14, false)
		_cross(k, Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, 0.0), Vector3(-0.305, 1.386, -0.066)), 0.045)
	k.bind_rest_to(L_ARM)
	return k.commit()

## A red cross 4 mm proud of a white patch, facing local X.
static func _cross(k: MeshKit, where: Transform3D, size: float) -> void:
	k.push(where)
	k.box(Vector3.ZERO, Vector3(0.006, size, size * 0.32), Color(0.42, 0.03, 0.02, 0.8))
	k.box(Vector3.ZERO, Vector3(0.006, size * 0.32, size), Color(0.42, 0.03, 0.02, 0.8))
	k.pop()

static func _dress_head(k: MeshKit, shape: String, helmet: Color, webbing: Color, medic: bool) -> void:
	k.push_at(Vector3(-0.006, 1.668, -0.052))
	var dark := MeshKit.shade(helmet, 0.72)
	match shape:
		"cap":
			k.ball(Vector3(0, 0.020, 0.006), Vector3(0.136, 0.152, 0.160), helmet, 7, 18, 0.0, 90.0)
			k.tube(Vector3(0, 0.012, 0.004), Vector3(0, 0.050, 0.006), 0.150, 0.146, dark, 18, false)
			k.block(Vector3(0, 0.016, -0.190), Vector3(0.150, 0.010, 0.095), dark, 0.004)
		"modern":
			k.ball(Vector3(0, 0.030, 0.004), Vector3(0.143, 0.128, 0.166), helmet, 8, 20, 0.0, 90.0)
			_skirt(k, [[-180, 0.030, 1.0], [-120, -0.052, 1.0], [-62, -0.060, 1.0], [-45, 0.006, 1.0], [0, 0.018, 1.02], [45, 0.006, 1.0], [62, -0.060, 1.0], [120, -0.052, 1.0], [180, -0.045, 1.0]], Vector2(0.143, 0.166), 0.030, helmet)
			k.block(Vector3(0, 0.085, -0.150), Vector3(0.046, 0.046, 0.026), MeshKit.DARK, 0.006)
			for side in [-1.0, 1.0]:
				k.block(Vector3(side * 0.146, 0.022, 0.000), Vector3(0.012, 0.024, 0.115), MeshKit.DARK, 0.003)
				k.tube(Vector3(side * 0.128, -0.045, -0.01), Vector3(side * 0.030, -0.128, -0.085), 0.006, 0.006, dark, 6)
		_:
			k.ball(Vector3(0, 0.028, 0.002), Vector3(0.144, 0.134, 0.166), helmet, 8, 20, 0.0, 90.0)
			if shape == "flared":
				_skirt(k, [[-180, -0.066, 1.22], [-110, -0.058, 1.20], [-60, -0.028, 1.08], [0, -0.002, 1.16], [60, -0.028, 1.08], [110, -0.058, 1.20], [180, -0.066, 1.22]], Vector2(0.144, 0.166), 0.028, helmet)
			else:
				_skirt(k, [[-180, 0.004, 1.08], [-90, 0.000, 1.07], [0, 0.004, 1.20], [90, 0.000, 1.07], [180, 0.004, 1.08]], Vector2(0.144, 0.166), 0.028, helmet)
			for side in [-1.0, 1.0]: # chin strap
				k.tube(Vector3(side * 0.126, -0.010, -0.010), Vector3(side * 0.028, -0.130, -0.095), 0.005, 0.005, MeshKit.shade(webbing, 0.6), 6)
	if medic:
		for side in [-1.0, 1.0]:
			k.push(Transform3D(Basis(Vector3.BACK, side * 0.40), Vector3(side * 0.126, 0.088, 0)))
			k.tube(Vector3(side * -0.012, 0, 0), Vector3(side * 0.010, 0, 0), 0.036, 0.034, Color(0.55, 0.53, 0.48, 0.8), 14)
			_cross(k, Transform3D(Basis.IDENTITY, Vector3(side * 0.009, 0, 0)), 0.046)
			k.pop()
	k.pop()

## The lower edge of a helmet: how far down and out it reaches at each bearing from the front, in
## degrees, with everything between smoothed.
static func _skirt(k: MeshKit, edge: Array, radii: Vector2, top: float, color: Color) -> void:
	var steps := 28
	var ring: Array[Vector3] = []
	for i in range(steps + 1):
		var deg := -180.0 + 360.0 * i / steps
		var j := 0
		while j < edge.size() - 2 and float(edge[j + 1][0]) < deg:
			j += 1
		var t := smoothstep(float(edge[j][0]), float(edge[j + 1][0]), deg)
		var out := lerpf(edge[j][2], edge[j + 1][2], t)
		var a := deg_to_rad(deg)
		ring.append(Vector3(sin(a) * radii.x, top, -cos(a) * radii.y + 0.002))
		ring.append(Vector3(sin(a) * radii.x * out, minf(top - 0.001, lerpf(edge[j][1], edge[j + 1][1], t)), -cos(a) * radii.y * out + 0.002))
	var dark := MeshKit.shade(color, 0.45)
	for i in range(steps):
		var n0 := Vector3(ring[i * 2].x, 0.03, ring[i * 2].z).normalized()
		var n1 := Vector3(ring[i * 2 + 2].x, 0.03, ring[i * 2 + 2].z).normalized()
		k.tri(ring[i * 2], ring[i * 2 + 1], ring[i * 2 + 3], color, n0, n0, n1)
		k.tri(ring[i * 2], ring[i * 2 + 3], ring[i * 2 + 2], color, n0, n1, n1)
		k.tri(ring[i * 2], ring[i * 2 + 3], ring[i * 2 + 1], dark, -n0, -n1, -n0)
		k.tri(ring[i * 2], ring[i * 2 + 2], ring[i * 2 + 3], dark, -n0, -n1, -n1)

static func _dress_chest(k: MeshKit, shape: String, friendly: bool, cloth: Color, webbing: Color, helmet: Color) -> void:
	var dark := MeshKit.shade(webbing, 0.78)
	if shape == "modern": # magazine pouches on the carrier, a radio and a small pack
		for x in [-0.082, 0.0, 0.082]:
			k.block(Vector3(x - 0.006, 1.150, -0.205), Vector3(0.072, 0.135, 0.040), dark, 0.008)
			k.block(Vector3(x - 0.006, 1.205, -0.208), Vector3(0.074, 0.035, 0.044), MeshKit.shade(webbing, 0.9), 0.006)
		k.block(Vector3(-0.115, 1.335, -0.165), Vector3(0.050, 0.110, 0.035), MeshKit.DARK, 0.006)
		k.tube(Vector3(-0.128, 1.38, -0.160), Vector3(-0.140, 1.56, -0.130), 0.004, 0.003, MeshKit.DARK, 6)
		k.block(Vector3(-0.006, 1.255, 0.185), Vector3(0.250, 0.300, 0.110), dark, 0.030)
		k.block(Vector3(-0.006, 1.190, 0.250), Vector3(0.200, 0.150, 0.040), MeshKit.shade(webbing, 0.68), 0.012)
		return
	if shape == "cap": # chest rig
		for x in [-0.105, -0.035, 0.035, 0.105]:
			k.block(Vector3(x - 0.006, 1.145, -0.135 + absf(x) * 0.16), Vector3(0.064, 0.150, 0.045), webbing, 0.010)
			k.block(Vector3(x - 0.006, 1.200, -0.140 + absf(x) * 0.16), Vector3(0.066, 0.040, 0.048), dark, 0.006)
	for x in [-0.082, 0.082]: # braces over both shoulders
		_strap(k, [Vector3(x, 0.99, -0.122), Vector3(x, 1.20, -0.122), Vector3(x * 0.98, 1.36, -0.136), Vector3(x * 0.95, 1.450, -0.075), Vector3(x * 0.95, 1.475, 0.010), Vector3(x * 0.9, 1.40, 0.108), Vector3(x * 0.5, 1.15, 0.084), Vector3(x * 0.6, 0.99, 0.095)], 0.034, webbing)
	if shape == "cap":
		k.tube(Vector3(-0.17, 1.10, 0.150), Vector3(0.16, 1.10, 0.150), 0.066, 0.066, MeshKit.shade(cloth, 0.7), 12)
		for x in [-0.09, 0.08]:
			k.tube(Vector3(x, 1.10, 0.150), Vector3(x + 0.018, 1.10, 0.150), 0.069, 0.069, dark, 12, false)
	elif friendly: # pack with a rolled blanket over it
		k.block(Vector3(-0.006, 1.240, 0.165), Vector3(0.270, 0.300, 0.130), dark, 0.028)
		k.block(Vector3(-0.006, 1.310, 0.175), Vector3(0.278, 0.150, 0.136), webbing, 0.024)
		for x in [-0.075, 0.063]:
			k.block(Vector3(x, 1.215, 0.236), Vector3(0.022, 0.180, 0.008), MeshKit.shade(webbing, 0.55), 0.002)
		k.tube(Vector3(-0.150, 1.420, 0.175), Vector3(0.138, 1.420, 0.175), 0.056, 0.056, MeshKit.shade(cloth, 0.8), 12)
	else: # shelter quarter and mess tin
		k.tube(Vector3(-0.130, 1.180, 0.140), Vector3(0.118, 1.180, 0.140), 0.060, 0.060, MeshKit.shade(cloth, 0.72), 12)
		k.block(Vector3(-0.006, 1.300, 0.135), Vector3(0.140, 0.130, 0.080), MeshKit.shade(helmet, 0.8), 0.020)

static func _dress_belt(k: MeshKit, shape: String, friendly: bool, webbing: Color, medic: bool, helmet: Color) -> void:
	var dark := MeshKit.shade(webbing, 0.8)
	k.push_at(Vector3(-0.006, 0.985, -0.008))
	k.push(Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.80)), Vector3.ZERO))
	k.tube(Vector3(0, -0.024, 0), Vector3(0, 0.024, 0), 0.158, 0.154, webbing, 20, false)
	k.pop()
	k.block(Vector3(0, 0, -0.128), Vector3(0.046, 0.044, 0.010), MeshKit.BRASS if shape != "modern" else MeshKit.DARK, 0.002)
	if shape != "modern" and shape != "cap":
		for side in [-1.0, 1.0]: # ammunition pouches
			for i in range(3):
				k.push_at(Vector3(side * (0.055 + i * 0.044), 0.0, -0.133 + i * i * 0.014), side * -(0.10 + i * 0.28))
				k.block(Vector3.ZERO, Vector3(0.042, 0.078, 0.036), dark, 0.007)
				k.block(Vector3(0, 0.020, -0.004), Vector3(0.044, 0.034, 0.036), webbing, 0.005)
				k.pop()
	# Water bottle on the right hip, entrenching tool or gas mask tin behind the left
	k.ball(Vector3(0.150, -0.055, 0.055), Vector3(0.036, 0.080, 0.058), dark if friendly else MeshKit.shade(helmet, 0.8), 6, 12)
	k.tube(Vector3(0.150, 0.018, 0.055), Vector3(0.150, 0.038, 0.055), 0.016, 0.016, MeshKit.DARK, 9)
	if shape == "flared":
		k.tube(Vector3(-0.115, -0.060, 0.120), Vector3(-0.020, 0.050, 0.150), 0.052, 0.052, MeshKit.shade(helmet, 0.9), 14)
	elif shape == "modern":
		k.block(Vector3(-0.168, -0.050, 0.010), Vector3(0.050, 0.135, 0.105), dark, 0.012)
	else:
		k.block(Vector3(-0.115, -0.060, 0.105), Vector3(0.120, 0.150, 0.030), dark, 0.010)
	if medic: # aid bag
		k.block(Vector3(-0.205, -0.065, 0.020), Vector3(0.090, 0.200, 0.220), MeshKit.shade(webbing, 1.1), 0.016)
		k.block(Vector3(-0.252, -0.055, 0.020), Vector3(0.006, 0.120, 0.120), Color(0.55, 0.53, 0.48, 0.9), 0.002)
		_cross(k, Transform3D(Basis.IDENTITY, Vector3(-0.256, -0.055, 0.020)), 0.090)
	k.pop()

static func _strap(k: MeshKit, points: Array, width: float, color: Color) -> void:
	for i in range(points.size() - 1):
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var along := (b - a).normalized()
		var across := Vector3.RIGHT
		k.push(Transform3D(Basis(across, along, across.cross(along)), (a + b) * 0.5))
		k.box(Vector3.ZERO, Vector3(width, a.distance_to(b) + 0.006, 0.010), color)
		k.pop()

# ------------------------------------------------------------------ posing

func update_pose(delta: float, show_player: bool) -> void:
	var ent := _record()
	if ent.is_empty():
		return
	var is_player: bool = ent["controller"] == "PLAYER"
	visible = show_player or not is_player
	var target: Vector3 = ent["pos"]
	if _shown_pos.distance_to(target) > 6.0 or is_player:
		_shown_pos = target
	_shown_pos = _shown_pos.lerp(target, 1.0 - exp(-14.0 * delta))
	var travelled := Vector2(_shown_pos.x - _last_pos.x, _shown_pos.z - _last_pos.z).length()
	_last_pos = _shown_pos
	_speed = lerpf(_speed, travelled / maxf(delta, 0.001), 1.0 - exp(-8.0 * delta))
	global_position = _shown_pos - Vector3(0.0, InfantrySim.BODY_CENTER_M, 0.0)
	rotation.y = lerp_angle(rotation.y, float(ent["yaw_rad"]), 1.0 - exp(-10.0 * delta))
	_phase = fmod(_phase + travelled / _cycle_m(), 1.0)
	_kick = maxf(0.0, _kick - delta * 7.0)
	var ok: bool = ent["status"] == "ok"
	if not visible or (ent["status"] == "dead" and _dead_roll > 0.999):
		return
	# Far bodies move every frame but bend their limbs every few
	_waited += delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		var far := cam.global_position.distance_to(global_position)
		var every := 1 if far < FAR_M else (3 if far < 220.0 else 8)
		if (Engine.get_process_frames() + _seed) % every != 0 and _waited < 0.25:
			return
	delta = _waited
	_waited = 0.0

	var stance := int(ent["stance"])
	var ease_k := 1.0 - exp(-7.0 * delta)
	var treating: bool = ok and not (ent["activity"] as Dictionary).is_empty()
	var digging: bool = bool(ent.get("digging", false)) or (ok and not ent["moving"] and String(ent["order"]) in ["HOLD", "EXCAVATE"] and ent["faction"] == "friendly" and String(ent["fire_target"]).is_empty() and not SectorSim.diggable_trench(ent).is_empty())
	var aiming := ok and (not String(ent["fire_target"]).is_empty() or SectorSim.sector_time - float(ent["last_shot_sec"]) < 3.0)
	var posture := _posture(stance, ok, treating)
	_crouch = lerpf(_crouch, posture.x, ease_k)
	_prone = lerpf(_prone, posture.y, ease_k)
	_dead_roll = move_toward(lerpf(_dead_roll, 0.0 if ok else 1.0, 1.0 - exp(-5.0 * delta)), 0.0 if ok else 1.0, delta * 0.05)
	_raise = lerpf(_raise, 1.0 if aiming else (0.55 if stance == 2 else 0.0), 1.0 - exp(-9.0 * delta))
	_work = lerpf(_work, 1.0 if ok and (treating or digging) else 0.0, ease_k)
	_laden = lerpf(_laden, 1.0 if ok and not String(ent.get("carrying", "")).is_empty() else 0.0, ease_k)
	if ent["weapon"] != _weapon_id:
		_arm(ent)
	_bend(ent, treating)

## How far down he is to be drawn: x toward kneeling, y toward flat on the ground.
func _posture(stance: int, ok: bool, treating: bool) -> Vector2:
	return Vector2(1.0 if ok and (stance == 1 or treating) else 0.0, 1.0 if ok and stance == 2 and not treating else 0.0)

## Ground covered by two steps: short at a walk, long at a run.
func _cycle_m() -> float:
	return lerpf(1.25, 2.5, clampf((_speed - 1.0) / 4.0, 0.0, 1.0)) * lerpf(1.0, 0.8, _crouch) * lerpf(1.0, 0.6, _prone)

func _joint(b: int, turned: Basis) -> void:
	var p := _parents[b]
	_at[b] = _at[p] + _turned[p] * (_rest[b] - _rest[p])
	_turned[b] = turned

func _bend(ent: Dictionary, treating: bool) -> void:
	var t := Time.get_ticks_msec() * 0.001 + float(_seed % 100)
	var stride := clampf(_speed / 1.6, 0.0, 1.0)
	var run := clampf((_speed - 2.2) / 2.6, 0.0, 1.0)
	var swing := sin(_phase * TAU)
	var lying := maxf(_prone, _dead_roll)
	var kneel := _crouch * (1.0 - stride)
	var dig := (sin(t * 3.4) if not treating else 0.0) * _work
	var on_back := _seed % 3 != 0
	var breath := sin(t * 1.5) * 0.012

	# Trunk
	var hip_y := lerpf(lerpf(1.035 - 0.035 * stride - 0.095 * run, 0.80, _crouch), 0.545, kneel)
	hip_y = lerpf(hip_y - _work * (1.0 - kneel) * 0.13, 0.125, lying) + absf(cos(_phase * TAU)) * 0.03 * stride * (1.0 - lying)
	_at[HIPS] = Vector3(sin(t * 0.5) * 0.008, hip_y, 0.0)
	var lean := -(0.06 * stride + 0.22 * run + 0.20 * _crouch * stride + 0.55 * _work * (1.0 - kneel)) - 0.03
	var hips := Basis.from_euler(Vector3(lean * 0.5, swing * -0.08 * stride, 0.0))
	if _prone > 0.001:
		hips = hips.slerp(Basis(Vector3.RIGHT, -PI * 0.5), _prone)
	if _dead_roll > 0.001:
		hips = hips.slerp(Basis(Vector3.UP, 0.12) * Basis(Vector3.RIGHT, PI * (0.48 if on_back else -0.5)), _dead_roll)
	_turned[HIPS] = hips
	var alive := 1.0 - _dead_roll
	var bow := -(0.10 * _raise * (1.0 - lying) + 0.16 * _crouch + _work * (0.30 + 0.12 * dig)) + _prone * alive * 0.20
	var twist := (-0.42 * _raise * (1.0 - 0.5 * _prone) + swing * 0.16 * stride * (1.0 - _raise)) * alive
	_joint(SPINE, _turned[HIPS] * Basis(Vector3.RIGHT, lean * 0.3 + bow * 0.5 + breath * 0.4))
	_joint(CHEST, _turned[SPINE] * Basis.from_euler(Vector3(lean * 0.2 + bow * 0.5 + breath, 0.0, 0.0)) * Basis(Vector3.UP, twist))
	# The head stays level and looks about, or lies along the butt
	var glance := sin(t * 0.37) * 0.5 * (1.0 - _raise) * (1.0 - _work)
	var gaze := Basis.from_euler(Vector3(-0.10 - 0.38 * _work + 0.05 * sin(t * 0.7), glance, 0.0))
	gaze = gaze.slerp(Basis.from_euler(Vector3(-0.10, -0.05, -0.22)), _raise)
	gaze = gaze.slerp(_turned[CHEST] * Basis.from_euler(Vector3(0.15, 0.7 if _seed % 2 else -0.6, 0.0)), _dead_roll)
	_joint(NECK, _turned[CHEST].slerp(gaze, 0.5))
	_joint(HEAD, gaze)

	_step(L_THIGH, _phase, -1.0, stride, kneel, lying, on_back)
	_step(R_THIGH, fmod(_phase + 0.5, 1.0), 1.0, stride, kneel, lying, on_back)

	# Weapon: across the chest, at the shoulder, slung, or on the ground beside him
	_joint(L_SHOULDER, _turned[CHEST])
	_joint(R_SHOULDER, _turned[CHEST])
	_joint(L_ARM, _turned[CHEST])
	_joint(R_ARM, _turned[CHEST])
	var chest := Transform3D(_turned[CHEST], _at[CHEST])
	var carry := chest * Transform3D(Basis.from_euler(Vector3(lerpf(-0.42, 0.35, run), 0.85, 0.25)), Vector3(0.02, lerpf(-0.20, -0.12, run) + swing * 0.02 * stride, -0.27))
	var shoulder := _at[R_ARM] + Vector3(-0.055, 0.075, -0.045)
	var level := Transform3D(Basis(Vector3.RIGHT, 0.03 * _kick) * Basis(Vector3.BACK, -0.06), shoulder + Vector3(0.0, 0.0, -0.425 + _kick * 0.045))
	var gun := carry.interpolate_with(level, smoothstep(0.0, 1.0, _raise))
	if _work > 0.001:
		gun = gun.interpolate_with(chest * Transform3D(Basis(Vector3.BACK, 0.6) * Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.02, 0.02, 0.19)), smoothstep(0.0, 1.0, _work))
	elif _laden > 0.001:
		gun = gun.interpolate_with(chest * Transform3D(Basis(Vector3.BACK, 0.6) * Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.02, 0.02, 0.19)), smoothstep(0.0, 1.0, _laden))
	if _dead_roll > 0.001:
		gun = gun.interpolate_with(Transform3D(Basis(Vector3.UP, 0.6) * Basis(Vector3.BACK, PI * 0.5), Vector3(0.62, 0.05, -0.35)), _dead_roll)
	_gun.transform = gun

	var right := gun * (WeaponMeshes.GRIP - Vector3(0.0, _low_grip, 0.0))
	var left := gun * _support
	var right_turn := gun.basis * _facing(Vector3(0, -0.25, -1), Vector3(-1, 0, 0), 1.0)
	var left_turn := gun.basis * _facing(Vector3(0.55, 0.15, -0.8), Vector3(0.1, 1, 0.1), -1.0)
	if _work > 0.001:
		var hands := _busy_hands(treating, dig, t)
		right = right.lerp(hands[0], _work)
		left = left.lerp(hands[1], _work)
		var down := _facing(Vector3(0, -0.5, -1), Vector3(0, -1, 0.5), 1.0)
		right_turn = right_turn.slerp(down, _work)
		left_turn = left_turn.slerp(_facing(Vector3(0, -0.5, -1), Vector3(0, -1, 0.5), -1.0), _work)
	_carry_crate(chest)
	if _laden > 0.001: # one hand under each end
		right = right.lerp(chest * Vector3(0.36, -0.30, -0.36), _laden)
		left = left.lerp(chest * Vector3(-0.36, -0.30, -0.36), _laden)
		right_turn = right_turn.slerp(_turned[CHEST] * _facing(Vector3(-0.3, 0, -1), Vector3(-0.4, 1, 0), 1.0), _laden)
		left_turn = left_turn.slerp(_turned[CHEST] * _facing(Vector3(0.3, 0, -1), Vector3(0.4, 1, 0), -1.0), _laden)
	if _dead_roll > 0.001: # arms flung out; a wounded man holds his side
		var holds: bool = ent["status"] == "down"
		var up := 1.0 if on_back else -1.0
		right = right.lerp(chest * (Vector3(0.02, -0.22, -0.16) if holds and on_back else Vector3(0.52, -0.10 + 0.25 * (_seed % 2), 0.06 * up)), _dead_roll)
		left = left.lerp(chest * Vector3(-0.48, 0.28 - 0.4 * (_seed % 2), 0.06 * up), _dead_roll)
		right_turn = right_turn.slerp(_turned[CHEST] * (_facing(Vector3(-1, -0.2, 0), Vector3(0, 0, 1), 1.0) if holds and on_back else Basis.IDENTITY), _dead_roll)
		left_turn = left_turn.slerp(_turned[CHEST], _dead_roll)
	var out := _turned[CHEST].slerp(Basis.IDENTITY, 0.6)
	_reach(R_ARM, right - right_turn * PALM * (1.0 - _dead_roll), out * Vector3(0.75, -0.75, 0.35), right_turn)
	_reach(L_ARM, left - left_turn * Vector3(-PALM.x, PALM.y, 0.0) * (1.0 - _dead_roll), out * Vector3(-0.55, -0.90, 0.10), left_turn)
	_show()

func _carry_crate(chest: Transform3D) -> void:
	if _crate == null:
		if _laden < 0.05:
			return
		_crate = MeshInstance3D.new()
		_crate.mesh = StructuresView.crate_mesh()
		_crate.visibility_range_end = 300.0
		add_child(_crate)
	_crate.visible = _laden > 0.5
	_crate.transform = chest * Transform3D(Basis.from_scale(Vector3.ONE * 0.85), Vector3(0.0, -0.34, -0.42))

## The two arms a player sees holding his own weapon, in the weapon's space.
static func view_arms(model: String, look: Dictionary) -> ArrayMesh:
	var man := SoldierView.new()
	var body := BakedModel.of("soldier")
	_rest = body.joints
	_parents = body.parents
	man._at.resize(_rest.size())
	man._turned.resize(_rest.size())
	man._at[R_ARM] = Vector3(0.21, -0.23, 0.50)
	man._at[L_ARM] = Vector3(-0.22, -0.25, 0.24)
	if model.begins_with("pistol"): # both arms held out in front
		man._at[R_ARM] = Vector3(0.19, -0.30, 0.62)
		man._at[L_ARM] = Vector3(-0.19, -0.30, 0.60)
	man._low_grip = ArmMeshes.FORM[model]["low"] if ArmMeshes.FORM.has(model) and ArmMeshes.FORM[model].has("low") else 0.0
	const UP := Vector3(0.0, 2.0, 0.0) # worked out well above the ground, which would push the hands up
	man._at[R_ARM] += UP
	man._at[L_ARM] += UP
	man._hold(Transform3D(Basis.IDENTITY, UP), ArmMeshes.support(model), Vector3(0.6, -0.8, 0.2), Vector3(-0.5, -0.8, 0.2))
	var cloth := _paint(look, "cloth", Color(0.165, 0.155, 0.092, 0.96))
	var k := MeshKit.new()
	var part: Dictionary = body.parts["body"]
	var verts: PackedVector3Array = part["verts"]
	var normals: PackedVector3Array = part["normals"]
	var colors: PackedColorArray = part["colors"]
	var bones: PackedInt32Array = part["bones"]
	var weights: PackedFloat32Array = part["weights"]
	for i in range(0, verts.size(), 3):
		var b := bones[i * 4]
		if not ((b >= L_ARM and b <= L_HAND) or (b >= R_ARM and b <= R_HAND)):
			continue
		var paint: Color = SKIN[0] if body.slots[part["slots"][i]] == "skin" else cloth
		for v in range(i, i + 3):
			var at := Vector3.ZERO
			var facing := Vector3.ZERO
			for j in range(v * 4, v * 4 + 4):
				var bone := bones[j]
				if weights[j] > 0.0 and ((bone >= L_ARM and bone <= L_HAND) or (bone >= R_ARM and bone <= R_HAND)):
					at += (man._at[bone] + man._turned[bone] * (verts[v] - _rest[bone])) * weights[j]
					facing += man._turned[bone] * normals[v] * weights[j]
				elif weights[j] > 0.0:
					var near := L_ARM if verts[v].x < 0.0 else R_ARM
					at += (man._at[near] + man._turned[near] * (verts[v] - _rest[near])) * weights[j]
					facing += man._turned[near] * normals[v] * weights[j]
			k.vertex(at - UP, facing, Color(paint.r * colors[v].r, paint.g * colors[v].g, paint.b * colors[v].b, paint.a))
	man.free()
	return k.commit()

## Both hands on a weapon: the right on its grip, the left under the fore-end.
func _hold(gun: Transform3D, support: Vector3, right_pole: Vector3, left_pole: Vector3) -> void:
	var right_turn := gun.basis * _facing(Vector3(0, -0.25, -1), Vector3(-1, 0, 0), 1.0)
	var left_turn := gun.basis * _facing(Vector3(0.55, 0.15, -0.8), Vector3(0.1, 1, 0.1), -1.0)
	_reach(R_ARM, gun * (WeaponMeshes.GRIP - Vector3(-0.012, _low_grip, 0.0)) - right_turn * PALM, right_pole, right_turn)
	_reach(L_ARM, gun * support - left_turn * Vector3(-PALM.x, PALM.y, 0.0), left_pole, left_turn)

## Where the hands work: over a wounded man, or on a spade that goes in and lifts.
func _busy_hands(treating: bool, dig: float, t: float) -> Array[Vector3]:
	if treating:
		if _spade != null:
			_spade.visible = false
		return [Vector3(0.10 + sin(t * 2.3) * 0.05, 0.36 + sin(t * 3.1) * 0.03, -0.52), Vector3(-0.10 + sin(t * 1.9) * 0.04, 0.34, -0.55 + cos(t * 2.7) * 0.04)]
	if _spade == null:
		_spade = MeshInstance3D.new()
		_spade.mesh = _spade_mesh()
		_spade.visibility_range_end = 300.0
		add_child(_spade)
	_spade.visible = _work > 0.5
	var tool := Transform3D(Basis(Vector3.RIGHT, -0.95 + dig * 0.30) * Basis(Vector3.UP, 0.12), Vector3(0.02, 0.62 + dig * 0.10, -0.52))
	_spade.transform = tool
	return [tool * Vector3(0.0, 0.0, 0.36), tool * Vector3(0.0, 0.0, -0.10)]

## A hand's turn when its fingers point along `fingers` and its palm faces `palm`. In the resting pose
## the arms are held out sideways with the palms down.
static func _facing(fingers: Vector3, palm: Vector3, side: float) -> Basis:
	var x := fingers.normalized() * side
	var y := -(palm - fingers.normalized() * palm.dot(fingers.normalized())).normalized()
	return Basis(x, y, x.cross(y))

## One leg: planted for half the cycle, carried forward for the rest; kneeling, prone or limp.
func _step(thigh: int, phase: float, side: float, stride: float, kneel: float, lying: float, on_back: bool) -> void:
	_joint(thigh, Basis.IDENTITY)
	var reach := minf(_cycle_m() * 0.25, 0.42) * stride # running men leave the ground between steps
	var lift := 0.0
	var ahead: float
	if phase < 0.5:
		ahead = lerpf(-reach, reach, phase * 2.0)
	else:
		var s := (phase - 0.5) * 2.0
		ahead = lerpf(reach, -reach, smoothstep(0.0, 1.0, s))
		lift = sin(s * PI) * lerpf(0.10, 0.24, clampf((_speed - 2.0) / 3.0, 0.0, 1.0)) * stride
	var spread := 0.105 + 0.045 * _raise + 0.07 * _work
	var foot := Vector3(side * spread - 0.006, _rest[L_FOOT].y + lift, ahead + (side * 0.13 * _raise + side * 0.10 * _work) * (1.0 - stride))
	var pitch := (0.5 * sin((phase - 0.5) * TAU) if phase >= 0.5 else 0.0) * -stride
	var foot_turn := Basis.from_euler(Vector3(pitch, side * -0.14, 0.0))
	var pole := Vector3(side * 0.16, 0.10, -1.0)
	if kneel > 0.001: # right knee down, left foot forward
		foot = foot.lerp(Vector3(side * 0.13, 0.12 if side > 0.0 else _rest[L_FOOT].y, 0.40 if side > 0.0 else -0.34), kneel)
		foot_turn = foot_turn.slerp(Basis(Vector3.RIGHT, -0.95 if side > 0.0 else 0.0), kneel)
	if lying > 0.001:
		var body := Transform3D(_turned[HIPS], _at[HIPS])
		var crawl := sin(phase * TAU) * 0.18 * stride * _prone
		var bent := 0.16 * float((_seed / 3 + int(side > 0.0)) % 2) * _dead_roll
		var limp := body * Vector3(side * (0.17 + bent), -0.86 + absf(crawl) + bent * 1.6, 0.04 if not on_back or _prone > 0.5 else -bent)
		limp.y = maxf(limp.y, 0.09)
		foot = foot.lerp(limp, lying)
		pole = pole.lerp(_turned[HIPS] * Vector3(side * 0.9, 0.0, -0.6), lying)
		foot_turn = foot_turn.slerp(_turned[HIPS] * Basis(Vector3.UP, side * -0.7) * Basis(Vector3.RIGHT, -0.75), lying)
	_reach(thigh, foot, pole, foot_turn)

## Bends a two-part limb so that its end meets `goal`, with the elbow or knee towards `pole`.
func _reach(upper: int, goal: Vector3, pole: Vector3, end_turn: Basis) -> void:
	var from := _at[upper]
	var first := _rest[upper + 1] - _rest[upper]
	var second := _rest[upper + 2] - _rest[upper + 1]
	var a := first.length()
	var b := second.length()
	var to := Vector3(goal.x, maxf(goal.y, GROUND_M), goal.z) - from
	var far := clampf(to.length(), absf(a - b) + 0.02, (a + b) * 0.998)
	var along := to.normalized()
	var side := (pole - along * pole.dot(along)).normalized()
	var bend := acos(clampf((a * a + far * far - b * b) / (2.0 * a * far), -1.0, 1.0))
	var hub := from + along * (cos(bend) * a)
	var out := sin(bend) * a
	if hub.y + side.y * out < GROUND_M: # swing the elbow or knee sideways until it rests on the ground
		var across := along.cross(side)
		var steep := Vector2(side.y, across.y)
		if out * steep.length() > 0.001:
			var straight := steep.angle()
			var swing := acos(clampf((GROUND_M - hub.y) / (out * steep.length()), -1.0, 1.0))
			var one := wrapf(straight + swing, -PI, PI)
			var two := wrapf(straight - swing, -PI, PI)
			side = side.rotated(along, one if absf(one) < absf(two) else two)
	var middle := hub + side * out
	var end := from + along * far
	var rest_pole := Vector3(0, 0, 1) if upper < L_THIGH else Vector3(0, 0, -1)
	_turned[upper] = _frame(middle - from, side) * _frame(first, rest_pole).transposed()
	_at[upper + 1] = middle
	_turned[upper + 1] = _frame(end - middle, side) * _frame(second, rest_pole).transposed()
	_at[upper + 2] = end
	_turned[upper + 2] = end_turn

static func _frame(along: Vector3, pole: Vector3) -> Basis:
	var x := along.normalized()
	var z := x.cross(pole).normalized()
	return Basis(x, z.cross(x), z)

func _show() -> void:
	_skeleton.set_bone_pose_position(HIPS, _at[HIPS])
	for b in range(_turned.size()):
		var p := _parents[b]
		_skeleton.set_bone_pose_rotation(b, (_turned[b] if p < 0 else _turned[p].transposed() * _turned[b]).get_rotation_quaternion())
