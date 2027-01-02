class_name CasualtyView
extends SoldierView
## The game's soldier body, alive: he breathes, flinches from a hit, staggers, clutches the wound, doubles
## over. Once he goes down he is a physics body (PhysBody) and everything he does there, from bracing as he
## falls to getting back up, is his muscles working on it. PainMotion says what he does with his pain, Will
## whether he tries to get up, MotorNet how; his strength says how hard, and the physics says what happens.
## Once up he goes on being that body, and stands by keeping his balance.

var man: Rifleman
var casualty: MedCasualty
var vitals: MedVitals
var phys: PhysBody ## Set once he is off his feet.
var motion: PainMotion ## What he means to do while he lies.
var seed_value: int = 0 ## For the tests and the frame sheets; 0 is never the same twice.

var _heading := Vector3.FORWARD ## Which way his head lies from his hips.
var _hand: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _hand_speed: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _stand_hand: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _stand_hand_init: bool = false
var _dead_for: float = 0.0
var _fallen_for: float = 0.0
var _feel: Dictionary = {}
var _sore_now: Dictionary = {}

var _ground := FightGround.new()
var _jerk := Vector3.ZERO ## How far a blow has thrown his trunk, a spring that settles,
var _jerk_speed := Vector3.ZERO ## and how fast it is moving.
var _clock: float = 0.0
var _agony: float = 0.0 ## A burst of pain that fades: a cut, a slip, a tourniquet.
var _bands: Array = [] ## [mesh, bone, where on the bone]
var may_rise: bool = true
var breath_fx: bool = true ## Visual/audio breathing toggle (debugger).
var debug_choking: bool = false ## Force choking FX in debugger.
var debug_wheezing: bool = false ## Force wheezing FX in debugger.
var euphoria := EuphoriaEngine.new() ## Active procedural balance, fall bracing, and hit-site reach.
var will: Will ## Whether he tries to get up, and how.
var net: MotorNet ## What he knows of moving his own weight.
var rising: String: ## What he is after while he tries to get up, "" when he is not trying.
	get: return will.goal if will != null and will.trying else ""
var on_feet: bool: ## Up by his own effort, and keeping himself there.
	get: return will != null and will.up
var _pulls := PackedFloat32Array()
var _after: String = "" ## The goal the net is working at now, "" while PainMotion has his muscles.
var _up_time: float = -1.0 ## Since he got up; below 0 while it does not count.
var _unarmed: bool = false ## He fell and left his rifle.
var _home: Array = [] ## [where he stood, which way], for the next man.
var _body: Dictionary = {} ## Frame: what is drawn there (BodySkin). The game's own skin is hidden.

func setup_man(p_man: Rifleman, p_casualty: MedCasualty, p_vitals: MedVitals) -> void:
	man = p_man
	casualty = p_casualty
	vitals = p_vitals
	_home = [man.pos, man.yaw]
	setup("casualty")
	scale = Vector3.ONE # bullets meet him at the size HitBody gives
	for m in _skeleton.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).visible = false
	_body = BodySkin.build(self)

## Puts the drawn body where the bones are.
func _draw_body() -> void:
	var frames := anatomy_frames()
	var br := 0.0
	if breath_fx and casualty != null and not casualty.dead and not casualty.body.arrested and vitals != null and vitals.breaths >= 1.0:
		if motion != null:
			br = motion.breath_in
		else:
			br = maxf(0.0, sin(_clock * TAU * vitals.breaths / 60.0))
	for name in _body:
		var t: Transform3D = frames[name]
		if name == "chest" and br > 0.0:
			t = t.scaled_local(Vector3(1.0 + br * 0.035, 1.0, 1.0 + br * 0.055))
		(_body[name] as Node3D).global_transform = t

## Back on his feet, unhurt.
func renew() -> void:
	_unarmed = false
	_gun.visible = true
	man.pos = _home[0]
	man.yaw = _home[1]
	_shown_pos = man.pos + Vector3(0.0, InfantrySim.BODY_CENTER_M, 0.0)
	_last_pos = _shown_pos
	rotation = Vector3(0.0, man.yaw, 0.0)
	_drop_body()
	motion = null
	will = null
	_after = ""
	_up_time = -1.0
	_unarmed = false
	_dead_for = 0.0
	_jerk = Vector3.ZERO
	_jerk_speed = Vector3.ZERO
	_agony = 0.0
	_stand_hand_init = false
	euphoria.reset()
	for b in _bands:
		(b[0] as Node).queue_free()
	_bands.clear()

func _record() -> Dictionary:
	return {
		"faction": "friendly", "role": "Rifleman", "weapon": "rifle_west",
		"pos": man.pos + Vector3(0.0, InfantrySim.BODY_CENTER_M, 0.0), "yaw_rad": man.yaw, "controller": "AI",
		"status": "ok", "stance": 0, "activity": {}, "digging": false, "moving": false, "order": "",
		"fire_target": "", "last_shot_sec": -100.0,
	}

func _posture(_stance: int, _ok: bool, _treating: bool) -> Vector2:
	return HitBody.posture(man, false)

## A joint of the body as it is drawn now, in the world.
func joint(b: int) -> Vector3:
	return global_transform * _at[b]

## The joints bullets and wounds go by, taken from the body as it is drawn (the order of HitBody).
func hit_joints() -> PackedVector3Array:
	var out := PackedVector3Array()
	out.append(joint(HEAD) + global_basis * _turned[HEAD] * Ragdoll.CROWN)
	for b in [NECK, CHEST, HIPS, L_ARM, L_FOREARM, L_HAND, R_ARM, R_FOREARM, R_HAND, L_THIGH, L_SHIN, L_FOOT, R_THIGH, R_SHIN, R_FOOT]:
		out.append(joint(b))
	return out

## The bone each of MedAnatomy's frames is fixed to.
const FRAME_BONE: Dictionary = {"head": HEAD, "neck": NECK, "chest": CHEST, "abdomen": HIPS, "upper_arm_l": L_ARM, "upper_arm_r": R_ARM,
	"forearm_l": L_FOREARM, "forearm_r": R_FOREARM, "hand_l": L_HAND, "hand_r": R_HAND, "thigh_l": L_THIGH, "thigh_r": R_THIGH,
	"shin_l": L_SHIN, "shin_r": R_SHIN, "foot_l": L_FOOT, "foot_r": R_FOOT}

## Where his organs, bones and armour are now, as he is posed.
func anatomy_frames() -> Dictionary:
	var at := hit_joints()
	var out := {}
	for name in FRAME_BONE:
		out[name] = MedAnatomy.frame(name, at, global_basis * _turned[FRAME_BONE[name]] * Vector3.FORWARD)
	return out

## A place on him that moves with him: the bone nearest to `where`, and where on it.
func pin(where: Vector3) -> Array:
	var best := HIPS
	var near := INF
	for b in [HEAD, NECK, CHEST, SPINE, HIPS, L_ARM, L_FOREARM, R_ARM, R_FOREARM, L_THIGH, L_SHIN, R_THIGH, R_SHIN]:
		var end := joint(b + 1) if not b in [HIPS, HEAD] else joint(b) + Vector3(0, 0.08, 0)
		var d := where.distance_to(Geometry3D.get_closest_point_to_segment(where, joint(b), end))
		if d < near:
			near = d
			best = b
	return [best, _bone(best).affine_inverse() * where]

func pinned(p: Array) -> Vector3:
	return _bone(p[0]) * (p[1] as Vector3)

func _bone(b: int) -> Transform3D:
	return global_transform * Transform3D(_turned[b], _at[b])

## A blow: `push` in m/s at `where`.
func struck(where: Vector3, push: Vector3, hard: float) -> void:
	_agony = minf(1.0, _agony + 0.5 + hard * 0.3)
	_jerk_speed += global_basis.inverse() * push * (1.1 + hard * 0.8)
	euphoria.on_hit(global_basis.inverse() * (where - global_transform * _at[CHEST]), global_basis.inverse() * push, hard)
	if motion != null:
		motion.jolt(0.5 + hard)
		_dead_for = 0.0
	if phys != null: # the part nearest to where it struck takes the blow
		phys.disturb()
		var nearest := ""
		var near := INF
		for name in phys.body:
			var d: float = (phys.body[name] as RigidBody3D).global_position.distance_to(where)
			if d < near:
				near = d
				nearest = name
		var part: RigidBody3D = phys.body[nearest]
		part.apply_impulse(push.limit_length(7.0) * (0.65 + 0.55 * hard), where - part.global_position)

## Pain without a blow: the knife, a clumsy hand.
func wince(how_much: float) -> void:
	_agony = minf(1.0, _agony + 0.3 * how_much)
	_jerk_speed += Vector3(randf_range(-0.5, 0.5), 0.6, randf_range(-0.5, 0.5)) * how_much
	if motion != null:
		motion.jolt(0.5 * how_much)

## A textured dressing, windlass tourniquet, occlusive chest seal, or hemostatic packing on him.
func band(where: Vector3, _colour: Color, wide: float, kind: String = "bandage") -> void:
	var p := pin(where)
	var b: int = p[0]
	var from := joint(b)
	var to := joint(b + 1) if not b in [HIPS, HEAD] else from + Vector3(0, 0.1, 0)
	var on := Geometry3D.get_closest_point_to_segment(where, from, to)
	var thick: float = {CHEST: 0.185, SPINE: 0.155, HIPS: 0.172, HEAD: 0.112, NECK: 0.068, L_THIGH: 0.095, R_THIGH: 0.095, L_SHIN: 0.072, R_SHIN: 0.072}.get(b, 0.062)
	var up := (to - from).normalized()
	var radial_world := (where - on)
	radial_world = radial_world.normalized() if radial_world.length() > 0.01 else Vector3.FORWARD
	var bone_inv := _bone(b).basis.inverse()
	var radial_local := (bone_inv * radial_world).normalized()
	var gear := MedicalGear.build_attachment(kind, thick, wide, radial_local)
	gear.top_level = true
	add_child(gear)
	var seat: Transform3D
	if kind in ["seal", "pack"]:
		var n := radial_world
		var ref := up if absf(n.dot(up)) < 0.9 else Vector3.RIGHT
		var x_ax := ref.cross(n).normalized()
		var z_ax := n.cross(x_ax).normalized()
		seat = Transform3D(Basis(x_ax, n, z_ax), where + n * 0.004)
	else:
		var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
		seat = Transform3D(Basis(side, up, side.cross(up)), on)
	_bands.append([gear, b, _bone(b).affine_inverse() * seat])

func skin_meshes() -> Array:
	var out: Array = []
	for m in _body.values():
		out.append(m)
		out.append_array((m as Node).get_children())
	return out

func show_weapon(on: bool) -> void:
	_gun.visible = on and phys == null and not _unarmed

# ------------------------------------------------------------------ living

func live(delta: float) -> void:
	if delta <= 0.0:
		return
	_clock += delta
	_agony = maxf(0.0, _agony - delta * 0.45 * (1.0 + casualty.morphine * 2.0))
	_jerk_speed += (-_jerk * 110.0 - _jerk_speed * 11.0) * delta
	_jerk += _jerk_speed * delta
	_jerk = _jerk.limit_length(0.85)
	var awake := vitals.mind <= MedVitals.Mind.CONFUSED
	if phys == null and (vitals.mind >= MedVitals.Mind.PAIN_ONLY or casualty.condition() == MedCasualty.DOWN or MedVitals.load_support(casualty) < 0.35):
		_fall()
	if phys == null:
		casualty.airway_obstructed = false
		update_pose(delta, true)
		_react(awake, delta)
	else:
		_on_the_ground(delta, awake)
	casualty.body.exertion = _effort()
	_draw_body()
	for b in _bands:
		(b[0] as Node3D).global_transform = _bone(b[1]) * (b[2] as Transform3D)

## How hard his muscles are working, 0 lying still to 1 all out.
func _effort() -> float:
	if casualty.dead or vitals.mind >= MedVitals.Mind.UNRESPONSIVE:
		return 0.0
	if phys == null:
		return 0.1 # standing
	if will.trying:
		return 0.5 * will.effort
	if will.up:
		return 0.15
	return 0.0 if motion == null else 0.25 * motion.effort

## How much it hurts just now.
func _pain() -> float:
	return clampf(maxf(casualty.perceived_pain(), _agony), 0.0, 1.0)

## The wound he would put his hand to: the newest that still bleeds or hurts.
func _sore() -> Dictionary:
	for i in range(casualty.wounds.size() - 1, -1, -1):
		if not MedCasualty.repaired(casualty.wounds[i]):
			return casualty.wounds[i]
	return {}

func _wound_spot(w: Dictionary) -> Vector3:
	return pinned(w["pin"]) if w.has("pin") else joint(CHEST)

func is_choking() -> bool:
	if casualty == null or casualty.dead or casualty.body.arrested:
		return false
	return debug_choking or casualty.airway_obstructed or casualty.wounds.any(func(w: Dictionary) -> bool: return "airway" in w["organs"] and not MedCasualty.repaired(w))

func is_wheezing() -> bool:
	if casualty == null or casualty.dead or casualty.body.arrested:
		return false
	return debug_wheezing or casualty.breath < 0.72 or casualty.body.tension > 0.25 or casualty.bruised_lung > 0.3

## On his feet: what pain and blows add to the pose.
func _react(awake: bool, delta: float = 1.0 / 60.0) -> void:
	var pain := _pain()
	var sick := clampf((1.0 - casualty.body.volume / casualty.body.full) * 2.5, 0.0, 1.0)
	var load_sup := MedVitals.load_support(casualty)
	var sore := _sore()
	var bow := pain * 0.45 + sick * 0.25 + (1.0 - load_sup) * 0.22
	if not sore.is_empty() and MedCasualty.zone(sore["part"]) == "leg":
		bow += pain * 0.25 # down to his leg
	var sway := Vector3(sin(_clock * 1.3), 0.0, cos(_clock * 0.9)) * (sick * 0.06 + (1.0 - load_sup) * 0.04)
	var shake := Vector3(sin(_clock * 31.0), sin(_clock * 37.0), sin(_clock * 41.0)) * (pain * 0.006 + sick * 0.004)
	var can_breathe := breath_fx and not casualty.dead and not casualty.body.arrested and vitals.breaths >= 1.0
	var pant := sin(_clock * TAU * vitals.breaths / 60.0) * (0.015 + (1.0 - casualty.breath) * 0.05) if can_breathe else 0.0
	var choke_bob := pow(maxf(0.0, sin(_clock * 7.5 + sin(_clock * 2.3) * 1.4)), 2.0) * 0.10 if is_choking() else 0.0
	var eu := euphoria.step_standing(delta)
	var eu_lean: Vector3 = eu["spine_lean"]
	var turn := Basis.from_euler(Vector3(-bow + _jerk.z * 1.4 - pant - choke_bob * 0.4 + eu_lean.x, _jerk.x * 0.9, -_jerk.x * 1.1 + eu_lean.z))
	var arms := {}
	for b in [L_HAND, R_HAND]:
		arms[b] = [_at[b], _turned[b]]
	_at[HIPS] += _jerk * 0.25 + sway + (eu["hip_shift"] as Vector3) - Vector3(0.0, bow * 0.08 + (1.0 - load_sup) * 0.12, 0.0) + shake
	var was := _turned[HIPS]
	_turned[SPINE] = was * Basis.IDENTITY.slerp(turn, 0.5)
	_joint(SPINE, _turned[SPINE])
	_joint(CHEST, was * turn)
	_joint(NECK, was * turn * Basis(Vector3.RIGHT, -bow * 0.3 - choke_bob))
	_joint(HEAD, was * turn * Basis(Vector3.RIGHT, -bow * 0.6 + _jerk.z + choke_bob * 0.8))
	for b in [L_SHOULDER, R_SHOULDER, L_ARM, R_ARM]:
		_joint(b, _turned[CHEST])
	var hurt_leg := 0.0
	for w in casualty.wounds:
		if MedCasualty.zone(w["part"]) == "leg" and not MedCasualty.repaired(w):
			hurt_leg = -1.0 if String(w["part"]).ends_with("_l") else 1.0
	if hurt_leg != 0.0 or load_sup < 0.95: # down and over onto the good side, dipping with reduced load support
		var shift := -hurt_leg * (0.06 + (1.0 - load_sup) * 0.05)
		_at[HIPS] += Vector3(shift, -0.07 - (1.0 - load_sup) * 0.06 - absf(sin(_clock * 2.2)) * 0.02, 0.0)
		for b in [SPINE, CHEST, NECK, HEAD, L_SHOULDER, R_SHOULDER, L_ARM, R_ARM]:
			_joint(b, _turned[b])
	# Feet stay where they are
	for thigh in [L_THIGH, R_THIGH]:
		var side := -1.0 if thigh == L_THIGH else 1.0
		var foot := _at[thigh + 2]
		var foot_turn := _turned[thigh + 2]
		if hurt_leg == side: # little weight on it
			foot += Vector3(side * 0.02, 0.025, -0.05)
		_joint(thigh, Basis.IDENTITY)
		_reach(thigh, foot, Vector3(side * 0.16, 0.1, -1.0), foot_turn)
	var clutch := awake and not sore.is_empty() and (pain > 0.12 or MedCasualty.kind(sore) != MedCasualty.Kind.FLESH)
	var into := global_transform.affine_inverse()
	var smooth := 1.0 - exp(-delta * 7.5)
	for n in range(2):
		var upper := L_ARM if n == 0 else R_ARM
		var side := -1.0 if n == 0 else 1.0
		var goal: Vector3 = arms[upper + 2][0] + _jerk * 0.3 + shake
		if _unarmed: # nothing to hold: the arms hang, or one goes to the bad leg
			goal = _at[upper] + Vector3(side * 0.06, -0.60, -0.04)
			if hurt_leg == side:
				goal = _at[HIPS] + Vector3(side * 0.14, -0.20, -0.10)
		if clutch:
			var at_wound: Vector3 = into * _wound_spot(sore)
			var own_arm: bool = sore["part"].ends_with("_l" if upper == L_ARM else "_r") and MedCasualty.zone(sore["part"]) == "arm"
			if not own_arm:
				goal = at_wound + Vector3(side * 0.05, 0.0, -0.07)
		if not _stand_hand_init:
			_stand_hand[n] = arms[upper + 2][0]
		if clutch or _unarmed:
			_stand_hand[n] = _stand_hand[n].lerp(goal, smooth)
		else:
			_stand_hand[n] = goal
		var pole := _turned[CHEST] * Vector3(side * 0.7, -0.7, 0.2)
		if clutch or _unarmed:
			_clear_arm(upper, _stand_hand[n], pole)
		else:
			_reach(upper, _stand_hand[n], pole, arms[upper + 2][1])
			_limit_shoulder(upper)
	_stand_hand_init = true
	_show()
	_gun.visible = _gun.visible and not clutch and not _unarmed

## What a skeleton bone is turned by when the body's part for it is not turned at all.
func _set_straight(b: int, part: String) -> Basis:
	if part.begins_with("uarm") or part.begins_with("farm") or part.begins_with("thigh") or part.begins_with("shin"):
		var child := b + 1
		var end: String = {"uarm": "elbow", "farm": "wrist", "thigh": "knee", "shin": "ankle"}[part.get_slice("_", 0)] + "_" + part.get_slice("_", 1)
		return Basis(Quaternion((_rest[child] - _rest[b]).normalized(), (PhysBody.NEUTRAL[end] - PhysBody.rest_of(part)).normalized()))
	return Basis.IDENTITY

## [part of the body, the bone that shows where and how it is]
const PART_BONE: Array = [["hips", HIPS], ["chest", SPINE], ["head", NECK], ["uarm_l", L_ARM], ["farm_l", L_FOREARM], ["uarm_r", R_ARM], ["farm_r", R_FOREARM],
	["thigh_l", L_THIGH], ["shin_l", L_SHIN], ["foot_l", L_FOOT], ["thigh_r", R_THIGH], ["shin_r", R_SHIN], ["foot_r", R_FOOT]]

## His legs go from under him: from here he is a body with weight, and what muscle he has.
func _fall() -> void:
	if phys != null:
		return
	var here := global_transform
	var pose := {}
	for pair in PART_BONE:
		var part: String = pair[0]
		var b: int = pair[1]
		var turned: Basis = _turned[CHEST if part == "chest" else (HEAD if part == "head" else b)]
		pose[part] = Transform3D((here.basis * turned * _set_straight(b, part).inverse()).orthonormalized(), here * _at[b])
	phys = PhysBody.new()
	phys.top_level = true
	add_child(phys)
	phys.global_transform = Transform3D.IDENTITY
	phys.build(_ground.height(global_position.x, global_position.z))
	phys.take_over(pose, Vector3.ZERO)
	var push := man.ahead() * 0.5 + global_basis * _jerk_speed * 0.4
	(phys.body["chest"] as RigidBody3D).apply_central_impulse(push * 14.0)
	_gun.visible = false
	motion = PainMotion.new(seed_value)
	var from := PackedFloat32Array()
	from.resize(PainMotion.COUNT)
	motion.start(from)
	will = Will.new(seed_value)
	net = _learned()
	_after = ""
	_fallen_for = 0.0
	_up_time = -1.0
	_unarmed = true
	for n in range(2):
		_hand[n] = _at[L_HAND if n == 0 else R_HAND]
		_hand_speed[n] = Vector3.ZERO

static var _net: MotorNet
static func _learned() -> MotorNet:
	if _net == null:
		_net = MotorNet.load_from("res://addons/omne_medical/data/motor_net.json")
	return _net

func _drop_body() -> void:
	if phys != null:
		phys.free()
		phys = null

## Draws the skeleton, and so everything bullets and hands go by, where the body's parts are.
func _read_body() -> void:
	var into := global_transform.affine_inverse()
	var turn := global_basis.orthonormalized().inverse()
	var basis := {}
	for pair in PART_BONE:
		basis[pair[1]] = (turn * phys.at(pair[0]).basis.orthonormalized() * _set_straight(pair[1], pair[0])).orthonormalized()
	_at[HIPS] = into * phys.at("hips").origin
	_turned[HIPS] = basis[HIPS]
	_joint(SPINE, basis[SPINE])
	_joint(CHEST, basis[SPINE])
	_joint(NECK, basis[NECK])
	_joint(HEAD, basis[NECK])
	for b in [L_SHOULDER, R_SHOULDER, L_ARM, R_ARM]:
		_joint(b, basis[SPINE])
	for top in [L_ARM, R_ARM, L_THIGH, R_THIGH]:
		_joint(top, basis[top])
		_joint(top + 1, basis[top + 1])
		_joint(top + 2, basis[top + 1] if top < L_THIGH else basis[top + 2])
	var up := _at[CHEST] - _at[HIPS]
	up.y = 0.0
	if up.length() > 0.12:
		_heading = (global_basis * up).normalized()
		_heading = turn * _heading

## Which way up he lies.
func _lying() -> String:
	var front: Vector3 = _turned[HIPS] * Vector3.FORWARD
	if front.y > 0.55:
		return "back"
	if front.y < -0.55:
		return "front"
	return "left" if (_turned[HIPS] * Vector3.RIGHT).y > 0.0 else "right"

## What his muscles can do just now, 0 to 1: awake, and supplied with oxygen (MedPhysiology).
func strength() -> float:
	if casualty.dead or vitals.mind >= MedVitals.Mind.PAIN_ONLY:
		return 0.0
	var awake: float = [1.0, 0.6][vitals.mind]
	return awake * casualty.body.capacity()

func _on_the_ground(delta: float, awake: bool) -> void:
	_read_body()
	var lie := _lying()
	casualty.airway_obstructed = not casualty.dead and not casualty.body.arrested and not casualty.npa and vitals.mind >= MedVitals.Mind.PAIN_ONLY and lie == "back"
	var sore := _sore()
	_sore_now = sore
	var zone := "" if sore.is_empty() else MedCasualty.zone(sore["part"])
	var side := 1.0
	if not sore.is_empty():
		side = -1.0 if String(sore["part"]).ends_with("_l") else 1.0
	_feel = {
		"pain": _pain(), "strength": strength(), "breaths": vitals.breaths,
		"air": casualty.breath, "zone": zone, "side": side, "part": "" if sore.is_empty() else String(sore["part"]),
		"awake": awake and not casualty.dead, "dead": casualty.dead, "arrested": casualty.body.arrested,
		"breath_fx": breath_fx, "choking": is_choking(),
		"brain": not casualty.dead and casualty.wounds.any(func(w: Dictionary) -> bool: return "brain" in w["organs"]),
	}
	_fallen_for += delta
	_dead_for = _dead_for + delta if casualty.dead else 0.0
	var floor_y := _floor_y()
	if may_rise and _fallen_for > 2.0:
		var arms := _limbs()
		will.step(delta, {"able": awake and MedVitals.can_stand(casualty), "strength": strength(), "pain": _pain(), "lie": lie,
			"hips": _at[HIPS].y - floor_y, "head": _at[HEAD].y - floor_y, "level": (_turned[CHEST] * Vector3.UP).y, "arms": minf(arms[0], arms[1]),
			"hands": phys.on_hands() if phys != null and will.goal == "fours" else 0.0, "legs": [arms[2], arms[3]],
			"kneel": MotorNet.on_one_knee(phys, will.goal.right(1), floor_y) if phys != null and will.goal.begins_with("kneel") else 0.0})
	_up_time = _up_time + delta if will.up else 0.0
	if _up_time > 4.0:
		casualty.stood_up()
	_after = will.goal if will.trying or will.up else ""
	var left := delta
	while left > 0.0: # small steps, or the springs run away
		var dt := minf(1.0 / 60.0, left)
		left -= dt
		if motion.doing != "turn":
			motion.lie = lie
		motion.step(dt, _feel)
		if _after == "" and motion.doing == "turn" and motion.turning_to != "": # he rolls himself over
			if lie == motion.turning_to:
				motion._left = 0.0
			else:
				_after = "back" if motion.turning_to == "back" or lie == "front" else "front"
		if _after == "":
			_muscles(dt, sore)
	if _after == "":
		phys.mover = Callable()
		phys.quick = PhysBody.QUICK
		phys.fastest = PhysBody.FASTEST
	elif not phys.mover.is_valid():
		_pulls.resize(MotorNet.STEERS.size())
		_pulls.fill(0.0)
		phys.mover = _move
	_show()

## What the net does with his muscles, thirty times a second while he is after something.
func _move() -> void:
	var force := strength() * (will.effort if will.trying else 1.0)
	var limbs := _limbs()
	var answer := net.run(MotorNet.senses(phys, phys.floor_y, MotorNet.GOALS.find(_after), force, limbs, _pulls))
	MotorNet.pull(phys, answer, _pulls, force, limbs)

## How good each of MotorNet.LIMBS is, 0 to 1: a broken bone gives a muscle nothing to pull on, and a hole
## in the flesh hurts to use.
func _limbs() -> PackedFloat32Array:
	var out := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
	if casualty.plegia == "tetra":
		return PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	if casualty.plegia == "para":
		out[2] = 0.0
		out[3] = 0.0
	for w in casualty.wounds:
		if MedCasualty.repaired(w):
			continue
		if w["bone"] and w["part"] in ["lower_torso", "groin"]:
			out[2] = minf(out[2], 0.20)
			out[3] = minf(out[3], 0.20)
			continue
		var zone := MedCasualty.zone(w["part"])
		if zone not in ["arm", "leg"]:
			continue
		var i := (0 if zone == "arm" else 2) + (0 if String(w["part"]).ends_with("_l") else 1)
		out[i] = minf(out[i], 0.25 if w["bone"] else 1.0 - 0.35 * _pain())
	return out

## Sets what every muscle is trying to do, from what he means to do.
func _muscles(dt: float, sore: Dictionary) -> void:
	var m := motion
	var force: float = _feel["strength"]
	var awake: bool = _feel["awake"]
	var trunk := Vector3(-m.shown(PainMotion.SPINE_F) - m.breath_in * 3.5, m.shown(PainMotion.SPINE_T), m.shown(PainMotion.SPINE_L)) * (PI / 180.0)
	var neck := Vector3(-m.shown(PainMotion.NECK_F), m.shown(PainMotion.NECK_T), m.shown(PainMotion.NECK_L)) * (PI / 180.0)
	phys.want["chest"] = Quaternion.from_euler(trunk)
	phys.want["head"] = Quaternion.from_euler(neck)
	if casualty.plegia.is_empty():
		for side in ["l", "r"]:
			var at := PainMotion.L_FLEX if side == "l" else PainMotion.R_FLEX
			_leg_want(side, m.shown(at), m.shown(at + 1), m.shown(at + 2), m.shown(at + 3), m.shown(at + 4))
	if casualty.plegia != "tetra":
		for n in range(2):
			var goal := _hand_goal(n, m.hands[n], sore, _floor_y())
			var out := _turned[CHEST] * Vector3(-0.8 if n == 0 else 0.8, -0.5, 0.25)
			_arm_want(n, goal, out, dt, 25.0 + 90.0 * m.effort)

	var limbs := 0.0
	var core := 0.0
	if m.doing == "stiff":
		limbs = 0.9
		core = 0.9
	elif awake and m.doing != "limp":
		limbs = force * (0.22 if m.doing == "rest" else 0.30 + 0.55 * m.effort) # resting, he lets go
		core = force * 0.6
	_tone(limbs, core)
	if not casualty.plegia.is_empty():
		for leg_part in ["thigh_l", "shin_l", "foot_l", "thigh_r", "shin_r", "foot_r"]:
			phys.stiff[leg_part] = 0.0
		if casualty.plegia == "tetra":
			for arm_part in ["uarm_l", "farm_l", "uarm_r", "farm_r"]:
				phys.stiff[arm_part] = 0.0
	if euphoria.enabled:
		euphoria.apply_ragdoll(dt, phys, _at, _turned, _floor_y(), force, awake, _fallen_for, casualty.plegia, _arm_want, _leg_want, CHEST, HIPS, global_basis.inverse() * man.ahead())
	elif awake and _fallen_for < 1.4:
		_brace(force)

## Going down with his wits about him: hands out to meet the ground, chin away from it, knees giving.
func _brace(force: float) -> void:
	var hips: RigidBody3D = phys.body["hips"]
	var falling: Vector3 = (phys.body["chest"] as RigidBody3D).linear_velocity
	falling.y = 0.0
	var way := global_basis.inverse() * (falling.normalized() if falling.length() > 0.3 else man.ahead())
	for n in range(2):
		var goal := _at[CHEST] + way * 0.42 + _turned[CHEST] * Vector3(-0.2 if n == 0 else 0.2, 0.0, 0.0)
		goal.y = maxf(_floor_y() + 0.05, _at[CHEST].y - 0.45)
		_arm_want(n, goal, _turned[CHEST] * Vector3(-0.8 if n == 0 else 0.8, 0.0, 0.5), 1.0 / 60.0, 160.0)
	var front := _turned[CHEST] * Vector3.FORWARD
	phys.want["head"] = Quaternion(Vector3.RIGHT, deg_to_rad(35.0 if front.dot(way) < 0.0 else -10.0))
	_leg_want("l", 35.0, 6.0, 0.0, 65.0, 0.0)
	_leg_want("r", 25.0, 6.0, 0.0, 50.0, 0.0)
	var held := force if hips.linear_velocity.y < -0.2 or _fallen_for < 1.0 else force * 0.4
	for name in ["uarm_l", "uarm_r", "farm_l", "farm_r", "head"]:
		phys.tone[name] = held
	for name in ["thigh_l", "thigh_r", "shin_l", "shin_r"]:
		phys.tone[name] = held * 0.25

func _tone(limbs: float, core: float) -> void:
	for name in phys.tone:
		var work := core if name in ["chest", "head"] else limbs
		var side: String = "_l" if name.ends_with("_l") else "_r"
		for w in casualty.wounds:
			if MedCasualty.repaired(w) or not w["bone"]:
				continue
			var part: String = w["part"]
			if (MedCasualty.zone(part) == "leg" and name in ["thigh" + side, "shin" + side, "foot" + side] and part.ends_with(side)) or (MedCasualty.zone(part) == "arm" and name in ["uarm" + side, "farm" + side] and part.ends_with(side)):
				work *= 0.25 # a broken bone gives the muscle nothing to pull on
		phys.tone[name] = work

## The turn a leg is to take from hanging straight, from its angles in degrees: hip flexion, abduction,
## outward turn, knee and the toes.
func _leg_want(side: String, flex: float, abd: float, rot: float, knee: float, point: float) -> void:
	var s := -1.0 if side == "l" else 1.0
	phys.want["thigh_" + side] = (Basis(Vector3.RIGHT, deg_to_rad(flex)) * Basis(Vector3.BACK, s * deg_to_rad(abd)) * Basis(Vector3.UP, -s * deg_to_rad(rot))).get_rotation_quaternion()
	phys.want["shin_" + side] = Quaternion(Vector3.RIGHT, -deg_to_rad(knee))
	phys.want["foot_" + side] = Quaternion(Vector3.RIGHT, -deg_to_rad(point))

## Works out the shoulder and elbow that would put hand `n` (0 left) at `goal` (in the body's space), within
## what they can do. The hand he means to hold moves there at a hand's pace.
func _arm_want(n: int, goal: Vector3, pole: Vector3, dt: float, pull: float) -> void:
	_hand_speed[n] += ((goal - _hand[n]) * pull - _hand_speed[n] * 1.6 * sqrt(pull)) * dt
	_hand_speed[n] = _hand_speed[n].limit_length(2.6)
	_hand[n] += _hand_speed[n] * dt
	var side := "l" if n == 0 else "r"
	var upper := L_ARM if n == 0 else R_ARM
	var into := _turned[CHEST].transposed()
	var a := (PhysBody.NEUTRAL["elbow_" + side] - PhysBody.NEUTRAL["shoulder_" + side] as Vector3).length()
	var b := (PhysBody.NEUTRAL["wrist_" + side] - PhysBody.NEUTRAL["elbow_" + side] as Vector3).length()
	var to := into * (_hand[n] - _at[upper])
	var far := clampf(to.length(), 0.2, a + b - 0.005)
	var bend := clampf(acos(clampf((far * far - a * a - b * b) / (2.0 * a * b), -1.0, 1.0)), 0.05, deg_to_rad(PainMotion.ELBOW_MOST - 3.0))
	var hand := Vector3(0.0, -a - b * cos(bend), -b * sin(bend))
	var dir := to.normalized() if to.length() > 0.001 else Vector3.DOWN
	var turn := _frame(dir, into * pole) * _frame(hand, Vector3(0.0, 0.0, 1.0)).transposed()
	phys.want["farm_" + side] = Quaternion(Vector3.RIGHT, bend)
	phys.want["uarm_" + side] = PhysBody.shoulder_within(turn.get_rotation_quaternion(), phys.want["farm_" + side], -1.0 if n == 0 else 1.0)

## Where hand `n` (0 left) is trying to get to, in the body's space.
func _hand_goal(n: int, what: int, sore: Dictionary, floor_y: float) -> Vector3:
	var side := -1.0 if n == 0 else 1.0
	var chest := Transform3D(_turned[CHEST], _at[CHEST])
	var out := _turned[HIPS] * Vector3(side, 0.0, 0.0)
	out = Vector3(out.x, 0.0, out.z).normalized()
	var t := motion._time + n * 2.1
	var goal: Vector3
	match what:
		PainMotion.Hand.WOUND:
			if sore.is_empty() or (sore["part"].ends_with("_l" if n == 0 else "_r") and MedCasualty.zone(sore["part"]) == "arm"):
				return _hand_goal(n, PainMotion.Hand.BELLY, sore, floor_y)
			# from the outer side of it, a little apart from the other hand, gripping and regripping
			goal = global_transform.affine_inverse() * _wound_spot(sore) + Vector3(0.0, 0.05, 0.0) + out * 0.05
			goal += _heading * side * 0.035 + Vector3.UP * sin(t * 5.0) * 0.015 * motion.effort
		PainMotion.Hand.BY_SIDE:
			goal = _at[HIPS] + out * 0.36 + _heading * 0.08
			goal.y = floor_y + 0.06
		PainMotion.Hand.CHEST:
			goal = chest * Vector3(side * 0.05, 0.03, -0.19)
		PainMotion.Hand.BELLY:
			goal = chest * Vector3(side * 0.07, -0.24, -0.17)
		PainMotion.Hand.HEAD:
			goal = _at[HEAD] + _turned[HEAD] * Vector3(side * 0.11, 0.09, -0.07)
		PainMotion.Hand.PLANT:
			goal = _at[HIPS] + out * 0.40 + _heading * 0.18
			goal.y = floor_y + 0.05
		PainMotion.Hand.DIG:
			goal = _at[HIPS] + out * (0.42 + 0.08 * sin(t * 3.1)) + _heading * (0.20 + 0.22 * sin(t * 2.3))
			goal.y = floor_y + 0.05 + maxf(0.0, sin(t * 4.7)) * 0.04
		PainMotion.Hand.REACH_UP:
			goal = _at[CHEST] + out * (0.28 + 0.06 * sin(t * 1.7)) + Vector3.UP * (0.45 + 0.08 * sin(t * 3.3)) + _heading * 0.05
		PainMotion.Hand.OTHER_ARM:
			goal = _at[L_FOREARM if n == 1 else R_FOREARM].lerp(_at[L_HAND if n == 1 else R_HAND], 0.3) + Vector3.UP * 0.05
		PainMotion.Hand.PULL:
			goal = _at[CHEST] + out * 0.24 + _heading * 0.02
			goal.y = floor_y + 0.05
		_: # CLAW: out ahead of him
			goal = _at[CHEST] + out * 0.20 + _heading * 0.46
			goal.y = floor_y + 0.07 + maxf(0.0, sin(t * 6.0)) * 0.08
	goal.y = maxf(goal.y, floor_y + 0.04)
	return goal

## An arm to a place, with the elbow no more bent than an elbow bends and the upper arm where a shoulder
## lets it go.
func _arm_to(upper: int, goal: Vector3, pole: Vector3) -> void:
	var a := (_rest[upper + 1] - _rest[upper]).length()
	var b := (_rest[upper + 2] - _rest[upper + 1]).length()
	var nearest := sqrt(a * a + b * b - 2.0 * a * b * cos(deg_to_rad(180.0 - PainMotion.ELBOW_MOST + 1.0)))
	var from := _at[upper]
	goal.y = maxf(goal.y, GROUND_M)
	var to := goal - from
	if to.length() < nearest:
		goal = from + (to.normalized() if to.length() > 0.001 else _turned[CHEST] * Vector3.FORWARD) * nearest
		if goal.y < GROUND_M: # out along the ground instead
			var flat := Vector3(goal.x - from.x, 0.0, goal.z - from.z)
			flat = flat.normalized() if flat.length() > 0.001 else Vector3.RIGHT
			var drop := from.y - GROUND_M
			goal = Vector3(from.x, GROUND_M, from.z) + flat * sqrt(maxf(0.0, nearest * nearest - drop * drop))
	_reach(upper, goal, pole, _turned[upper])
	_limit_shoulder(upper)
	_turned[upper + 2] = _turned[upper + 1]

func _limit_shoulder(upper: int) -> void:
	var side := -1.0 if upper == L_ARM else 1.0
	var into := _turned[CHEST].transposed()
	var u := into * (_at[upper + 1] - _at[upper]).normalized()
	var angles := PainMotion.shoulder_angles(u, into * (_at[upper + 2] - _at[upper + 1]).normalized(), side)
	var most := PainMotion.shoulder_most(angles[1])
	if angles[0] > most:
		var a := deg_to_rad(angles[1])
		var e := deg_to_rad(most - 0.5)
		var held := Vector3(sin(a) * sin(e) * side, -cos(e), -cos(a) * sin(e))
		var turn := Basis(Quaternion(_turned[CHEST] * u, _turned[CHEST] * held))
		for i in [upper, upper + 1]:
			_turned[i] = turn * _turned[i]
		_at[upper + 1] = _at[upper] + turn * (_at[upper + 1] - _at[upper])
		_at[upper + 2] = _at[upper] + turn * (_at[upper + 2] - _at[upper])
		u = held
		angles = PainMotion.shoulder_angles(u, into * (_at[upper + 2] - _at[upper + 1]).normalized(), side)
	if is_nan(angles[2]):
		return
	var over: float = angles[2] - clampf(angles[2], -PainMotion.TURN_IN, PainMotion.TURN_OUT)
	if absf(over) > 0.1: # the forearm goes back round the upper arm
		var back := Basis((_turned[CHEST] * u).normalized(), deg_to_rad(over) * side)
		_turned[upper] = back * _turned[upper]
		_turned[upper + 1] = back * _turned[upper + 1]
		_at[upper + 1] = _at[upper] + back * (_at[upper + 1] - _at[upper])
		_at[upper + 2] = _at[upper] + back * (_at[upper + 2] - _at[upper])

## The parts of him as they are posed, in his own space.
func capsules() -> Dictionary:
	return SelfBlock.capsules(_at, _turned, _rest)

## [metres, which] of the worst of him going through himself or the ground.
func overlap() -> Array:
	return SelfBlock.overlap(capsules(), _floor_y())

func _floor_y() -> float:
	return (global_transform.affine_inverse() * Vector3(global_position.x, _ground.height(global_position.x, global_position.z), global_position.z)).y

## An arm that would pass into him or the ground stops there and slides along: the hand, then the elbow, is
## moved out the way it came. Where the shoulder will not let it go that way, the nearest free place is
## taken instead. Returns where the hand ends up.
func _clear_arm(upper: int, goal: Vector3, pole: Vector3) -> Vector3:
	var side := "l" if upper == L_ARM else "r"
	var floor_y := _floor_y()
	var wanted := goal
	_arm_to(upper, goal, pole)
	var hit := _arm_hit(side, floor_y)
	for _round in range(8):
		if hit[0] <= 0.0:
			return _at[upper + 2]
		goal += (hit[1] as Vector3) * (float(hit[0]) + 0.012)
		if hit[2]:
			pole = (pole.normalized() + (hit[1] as Vector3) * 0.8).normalized()
		_arm_to(upper, goal, pole)
		hit = _arm_hit(side, floor_y)
	if hit[0] <= 0.0:
		return _at[upper + 2]
	var out := -1.0 if upper == L_ARM else 1.0
	var chest := Transform3D(_turned[CHEST], _at[CHEST])
	var places: Array = [goal, wanted + Vector3(0.0, 0.12, 0.0), wanted + _turned[CHEST] * Vector3(out * 0.18, 0.0, -0.08),
		chest * Vector3(out * 0.30, -0.05, -0.28), chest * Vector3(out * 0.48, 0.0, -0.02), chest * Vector3(out * 0.12, 0.10, -0.36),
		chest * Vector3(out * 0.34, -0.38, -0.10), chest * Vector3(out * 0.30, 0.34, -0.12), _at[upper] + Vector3(0.0, 0.34, 0.0) + _turned[CHEST] * Vector3(out * 0.22, 0.0, -0.12)]
	var poles: Array = [pole, _turned[CHEST] * Vector3(out, -0.2, 0.2), _turned[CHEST] * Vector3(out * 0.4, -0.3, -1.0), Vector3.UP]
	var best: Array = [INF, goal, pole]
	for place in places:
		for p in poles:
			_arm_to(upper, place, p)
			var score := maxf(0.0, _arm_hit(side, floor_y)[0]) * 20.0 + _at[upper + 2].distance_to(wanted)
			if score < best[0]:
				best = [score, place, p]
	_arm_to(upper, best[1], best[2])
	return _at[upper + 2]

## [how far an arm is where it cannot be, the way out, whether that takes the elbow].
func _arm_hit(side: String, floor_y: float) -> Array:
	var caps := capsules()
	var hit := SelfBlock.worst(caps, SelfBlock.arm_pairs(side))
	var deep: float = float(hit[0]) - SelfBlock.MARGIN
	var out: Vector3 = hit[1]
	var named: String = hit[2]
	var elbow := not named.begins_with("hand")
	for part in ["forearm_", "hand_", "upper_arm_"]:
		var d := SelfBlock.under(caps[part + side], floor_y) - SelfBlock.MARGIN
		if d > deep:
			deep = d
			out = Vector3.UP
			elbow = part != "hand_"
	return [deep, out, elbow]
