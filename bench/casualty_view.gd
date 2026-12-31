class_name CasualtyView
extends SoldierView
## The game's soldier body, alive: he breathes, flinches from a hit, staggers, clutches the wound, doubles
## over, falls as a body falls, moves with his pain while he is awake and goes limp when he is not. What he
## does is decided here and in PainMotion from his record; it changes nothing in it. The game's own ragdoll
## (ragdoll.gd) carries the fall.

var man: Rifleman
var casualty: MedCasualty
var vitals: MedVitals
var limp: Ragdoll ## Set once he is off his feet.
var motion: PainMotion ## Set once he has landed and moves by himself.
var seed_value: int = 0 ## For the tests and the frame sheets; 0 is never the same twice.

var _root := Vector3.ZERO ## His hips, once he moves by himself,
var _heading := Vector3.FORWARD ## and which way his head lies from them.
var _hand: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _hand_speed: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _dragged: float = 0.0
var _dead_for: float = 0.0
var _lift: float = 0.0 ## How far the ground is holding him up.

var _ground := FightGround.new()
var _jerk := Vector3.ZERO ## How far a blow has thrown his trunk, a spring that settles,
var _jerk_speed := Vector3.ZERO ## and how fast it is moving.
var _clock: float = 0.0
var _agony: float = 0.0 ## A burst of pain that fades: a cut, a slip, a tourniquet.
var _bands: Array = [] ## [mesh, bone, where on the bone]
const UP_AFTER: float = 8.0 ## assumption: how long a man lies before he tries to get up.
var may_rise: bool = true
var rising: Array = [] ## The poses he goes through to get up: [{hips, turned}, seconds to reach it].
var _rise_at: int = 0
var _rise_time: float = 0.0
var _rise_slow: float = 1.0
var _rise_facing := Vector3.FORWARD
var _down_time: float = 0.0
var _up_time: float = -1.0 ## Since he got up; below 0 while it does not count.
var _blend: float = 0.0 ## From the last pose of getting up into standing,
var _blend_from: Array[Transform3D] = [] ## which was this, in the world.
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
	for name in _body:
		(_body[name] as Node3D).global_transform = frames[name]

## Back on his feet, unhurt.
func renew() -> void:
	_unarmed = false
	_gun.visible = true
	man.pos = _home[0]
	man.yaw = _home[1]
	_shown_pos = man.pos + Vector3(0.0, InfantrySim.BODY_CENTER_M, 0.0)
	_last_pos = _shown_pos
	rotation = Vector3(0.0, man.yaw, 0.0)
	limp = null
	motion = null
	_dragged = 0.0
	_lift = 0.0
	rising = []
	_down_time = 0.0
	_up_time = -1.0
	_blend = 0.0
	_unarmed = false
	_dead_for = 0.0
	_jerk = Vector3.ZERO
	_jerk_speed = Vector3.ZERO
	_agony = 0.0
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
	_jerk_speed += global_basis.inverse() * push * (1.2 + hard)
	if motion != null:
		motion.jolt(0.5 + hard)
		_dead_for = 0.0
	elif limp != null:
		limp.still = false
		limp.age = 0.0
		limp.strike(where, push * (0.6 + hard * 0.6))

## Pain without a blow: the knife, a clumsy hand.
func wince(how_much: float) -> void:
	_agony = minf(1.0, _agony + 0.3 * how_much)
	_jerk_speed += Vector3(randf_range(-0.5, 0.5), 0.6, randf_range(-0.5, 0.5)) * how_much
	if motion != null:
		motion.jolt(0.5 * how_much)

## A dressing (white) or a tourniquet (dark strap) round a limb or the trunk.
func band(where: Vector3, colour: Color, wide: float) -> void:
	var p := pin(where)
	var b: int = p[0]
	var from := joint(b)
	var to := joint(b + 1) if not b in [HIPS, HEAD] else from + Vector3(0, 0.1, 0)
	var on := Geometry3D.get_closest_point_to_segment(where, from, to)
	var ring := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	var thick: float = {CHEST: 0.185, SPINE: 0.155, HIPS: 0.172, HEAD: 0.112, NECK: 0.068, L_THIGH: 0.095, R_THIGH: 0.095, L_SHIN: 0.072, R_SHIN: 0.072}.get(b, 0.062)
	shape.top_radius = thick
	shape.bottom_radius = thick
	shape.height = wide
	ring.mesh = shape
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	paint.roughness = 0.9
	ring.material_override = paint
	ring.top_level = true
	add_child(ring)
	var up := (to - from).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var seat := Transform3D(Basis(side, up, side.cross(up)), on)
	_bands.append([ring, b, _bone(b).affine_inverse() * seat])

func skin_meshes() -> Array:
	var out: Array = []
	for m in _body.values():
		out.append(m)
		out.append_array((m as Node).get_children())
	return out

func show_weapon(on: bool) -> void:
	_gun.visible = on and limp == null and not _unarmed

# ------------------------------------------------------------------ living

func live(delta: float) -> void:
	if delta <= 0.0:
		return
	_clock += delta
	_agony = maxf(0.0, _agony - delta * 0.45 * (1.0 + casualty.morphine * 2.0))
	_jerk_speed += (-_jerk * 140.0 - _jerk_speed * 14.0) * delta
	_jerk += _jerk_speed * delta
	_jerk = _jerk.limit_length(0.5)
	var awake := vitals.mind <= MedVitals.Mind.PAIN_ONLY
	if limp == null and (vitals.mind >= MedVitals.Mind.PAIN_ONLY or MedVitals.open_leg(casualty) or (not rising.is_empty() and not MedVitals.can_stand(casualty))):
		_fall()
	if not rising.is_empty():
		_rise_step(delta)
	elif limp == null:
		update_pose(delta, true)
		_react(awake)
		if _blend > 0.0:
			_settle(delta)
		if _up_time >= 0.0:
			_up_time += delta
			if _up_time > 4.0:
				_up_time = -1.0
				casualty.stood_up()
	else:
		_on_the_ground(delta, awake)
	_draw_body()
	for b in _bands:
		(b[0] as MeshInstance3D).global_transform = _bone(b[1]) * (b[2] as Transform3D)

## How much it hurts just now.
func _pain() -> float:
	return clampf(maxf(casualty.pain, _agony) * (1.0 - casualty.morphine * 0.85), 0.0, 1.0)

## The wound he would put his hand to: the newest that still bleeds or hurts.
func _sore() -> Dictionary:
	for i in range(casualty.wounds.size() - 1, -1, -1):
		if not MedCasualty.repaired(casualty.wounds[i]):
			return casualty.wounds[i]
	return {}

func _wound_spot(w: Dictionary) -> Vector3:
	return pinned(w["pin"]) if w.has("pin") else joint(CHEST)

## On his feet: what pain and blows add to the pose.
func _react(awake: bool) -> void:
	var pain := _pain()
	var sick := clampf((1.0 - casualty.blood) * 2.5, 0.0, 1.0)
	var sore := _sore()
	var bow := pain * 0.45 + sick * 0.25
	if not sore.is_empty() and MedCasualty.zone(sore["part"]) == "leg":
		bow += pain * 0.25 # down to his leg
	var sway := Vector3(sin(_clock * 1.3), 0.0, cos(_clock * 0.9)) * sick * 0.06
	var shake := Vector3(sin(_clock * 31.0), sin(_clock * 37.0), sin(_clock * 41.0)) * (pain * 0.006 + sick * 0.004)
	var pant := sin(_clock * TAU * vitals.breaths / 60.0) * (0.015 + (1.0 - casualty.breath) * 0.05)
	var turn := Basis.from_euler(Vector3(-bow + _jerk.z * 1.4 - pant, _jerk.x * 0.9, -_jerk.x * 1.1))
	var arms := {}
	for b in [L_HAND, R_HAND]:
		arms[b] = [_at[b], _turned[b]]
	_at[HIPS] += _jerk * 0.25 + sway - Vector3(0.0, bow * 0.08, 0.0) + shake
	var was := _turned[HIPS]
	_turned[SPINE] = was * Basis.IDENTITY.slerp(turn, 0.5)
	_joint(SPINE, _turned[SPINE])
	_joint(CHEST, was * turn)
	_joint(NECK, was * turn * Basis(Vector3.RIGHT, -bow * 0.3))
	_joint(HEAD, was * turn * Basis(Vector3.RIGHT, -bow * 0.6 + _jerk.z))
	for b in [L_SHOULDER, R_SHOULDER, L_ARM, R_ARM]:
		_joint(b, _turned[CHEST])
	var hurt_leg := 0.0
	for w in casualty.wounds:
		if MedCasualty.zone(w["part"]) == "leg" and not MedCasualty.repaired(w):
			hurt_leg = -1.0 if String(w["part"]).ends_with("_l") else 1.0
	if hurt_leg != 0.0: # down and over onto the good one, dipping at each breath
		_at[HIPS] += Vector3(-hurt_leg * 0.06, -0.07 - absf(sin(_clock * 2.2)) * 0.02, 0.0)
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
	for upper in [L_ARM, R_ARM]:
		var side := -1.0 if upper == L_ARM else 1.0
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
		var pole := _turned[CHEST] * Vector3(side * 0.7, -0.7, 0.2)
		if clutch or _unarmed:
			_clear_arm(upper, goal, pole)
		else:
			_reach(upper, goal, pole, arms[upper + 2][1])
			_limit_shoulder(upper)
	_show()
	_gun.visible = _gun.visible and not clutch and not _unarmed

func _fall() -> void:
	var here := global_transform
	var joints := PackedVector3Array()
	for i in range(Ragdoll.BONE.size()):
		var b := Ragdoll.BONE[i]
		joints.append(here * (_at[b] + (_turned[b] * Ragdoll.CROWN if i == Ragdoll.HEAD else Vector3.ZERO)))
	limp = Ragdoll.new(_ground, joints, 1.0, here * _gun.transform, Vector3.ZERO)
	limp.buckle(man.ahead(), 0.3)
	limp.strike(joint(CHEST), global_basis * _jerk_speed * 0.5)
	_gun.visible = false
	motion = null
	rising = []
	_down_time = 0.0
	_up_time = -1.0
	_blend = 0.0
	_unarmed = true

## Down: the game's ragdoll carries the fall. Once he has landed, what he does with his own strength
## takes over from how it left him (PainMotion). However he is posed, no joint goes past its range.
func _on_the_ground(delta: float, awake: bool) -> void:
	if motion == null:
		limp.run(delta)
		_lie()
		_limit()
		_keep_up()
		_show()
		if limp.landed > 0.7 or limp.still:
			_take_up()
		return
	var sore := _sore()
	var zone := "" if sore.is_empty() else MedCasualty.zone(sore["part"])
	var side := 1.0
	if not sore.is_empty():
		side = -1.0 if String(sore["part"]).ends_with("_l") else 1.0
	var weak := (1.0 if vitals.mind == MedVitals.Mind.ALERT else 0.55) * clampf((casualty.blood - 0.45) * 2.4, 0.1, 1.0)
	var feel := {
		"pain": _pain(), "strength": weak * clampf(casualty.breath * 1.6, 0.2, 1.0), "breaths": vitals.breaths,
		"air": casualty.breath, "zone": zone, "side": side, "part": "" if sore.is_empty() else String(sore["part"]), "awake": awake and not casualty.dead, "dead": casualty.dead,
		"brain": not casualty.dead and casualty.wounds.any(func(w: Dictionary) -> bool: return "brain" in w["organs"]),
	}
	_down_time += delta
	if may_rise and awake and _down_time > UP_AFTER and motion.doing != "turn" and MedVitals.can_stand(casualty):
		_start_rising()
		return
	if casualty.dead:
		_dead_for += delta
		if _dead_for > 4.0:
			return # he lies as he lies
	var left := delta
	while left > 0.0: # small steps, or the springs run away at x8
		var dt := minf(1.0 / 60.0, left)
		motion.step(dt, feel)
		_compose(dt, sore)
		left -= dt
	_show()

## Reads off how the ragdoll left him, so that he moves on from there.
func _take_up() -> void:
	motion = PainMotion.new(seed_value)
	var hips := _turned[HIPS]
	var up := hips * Vector3.UP
	_heading = Vector3(up.x, 0.0, up.z)
	_heading = Vector3.FORWARD if _heading.length() < 0.1 else _heading.normalized()
	var front := hips * Vector3.FORWARD
	var from := PackedFloat32Array()
	from.resize(PainMotion.COUNT)
	from[PainMotion.ROLL] = rad_to_deg(atan2(front.dot(_heading.cross(Vector3.UP)), front.y))
	var trunk := (hips.transposed() * _turned[CHEST]).get_euler()
	from[PainMotion.SPINE_F] = rad_to_deg(-trunk.x)
	from[PainMotion.SPINE_T] = rad_to_deg(trunk.y)
	from[PainMotion.SPINE_L] = rad_to_deg(trunk.z)
	for n in range(2):
		var leg := _leg_angles(L_THIGH if n == 0 else R_THIGH)
		for i in range(4):
			from[PainMotion.L_FLEX + n * PainMotion.LEG + i] = leg[i]
	motion.start(from)
	_root = _at[HIPS]
	for n in range(2):
		_hand[n] = _at[L_HAND if n == 0 else R_HAND]
		_hand_speed[n] = Vector3.ZERO

## Builds the body from the angles.
func _compose(dt: float, sore: Dictionary) -> void:
	var m := motion
	var flat := Basis((_heading.cross(Vector3.DOWN)).normalized(), _heading, Vector3.DOWN)
	var hips := Basis(Vector3.UP.cross(_heading).normalized(), -deg_to_rad(m.shown(PainMotion.PITCH))) \
		* Basis(_heading, deg_to_rad(m.shown(PainMotion.ROLL))) * flat
	var trunk := Vector3(-m.shown(PainMotion.SPINE_F) - m.breath_in * 3.5, m.shown(PainMotion.SPINE_T), m.shown(PainMotion.SPINE_L)) * (PI / 180.0)
	trunk.x = clampf(trunk.x, deg_to_rad(-PainMotion.HIGH[PainMotion.SPINE_F]), deg_to_rad(-PainMotion.LOW[PainMotion.SPINE_F]))
	var neck := Vector3(-m.shown(PainMotion.NECK_F), m.shown(PainMotion.NECK_T), m.shown(PainMotion.NECK_L)) * (PI / 180.0)
	_at[HIPS] = Vector3.ZERO
	_turned[HIPS] = hips
	_joint(SPINE, hips * Basis.from_euler(trunk * 0.5))
	_joint(CHEST, hips * Basis.from_euler(trunk))
	_joint(NECK, _turned[CHEST] * Basis.from_euler(neck * 0.5))
	_joint(HEAD, _turned[CHEST] * Basis.from_euler(neck))
	for b in [L_SHOULDER, R_SHOULDER, L_ARM, R_ARM]:
		_joint(b, _turned[CHEST])
	# His weight rests on whatever of his trunk is lowest
	var into := global_transform.affine_inverse()
	var floor_y := (into * Vector3(global_position.x, _ground.height(global_position.x, global_position.z), global_position.z)).y
	var height := 0.0
	for pair in [[HIPS, 0.125], [CHEST, 0.135], [HEAD, 0.11], [L_ARM, 0.08], [R_ARM, 0.08]]:
		height = maxf(height, float(pair[1]) - _at[pair[0]].y)
	_root.y = move_toward(_root.y, floor_y + height, dt * 1.6)
	if m.doing == "drag": # he gets a little way, never far from where he fell
		var step := _heading * 0.10 * m.effort * absf(sin(_clock * 2.6)) * dt
		if _dragged < 0.45:
			_root += step
			_dragged += step.length()
	var shift := _root + _jerk * 0.15
	for b in [HIPS, SPINE, CHEST, NECK, HEAD, L_SHOULDER, R_SHOULDER, L_ARM, R_ARM]:
		_at[b] += shift
	for thigh in [L_THIGH, R_THIGH]:
		var at := PainMotion.L_FLEX if thigh == L_THIGH else PainMotion.R_FLEX
		_set_leg(thigh, m.shown(at), m.shown(at + 1), m.shown(at + 2), m.shown(at + 3), m.shown(at + 4))
	for thigh in [L_THIGH, R_THIGH, L_THIGH]:
		_leg_off_ground(thigh, floor_y)
	for n in range(2):
		var upper := L_ARM if n == 0 else R_ARM
		var goal := _hand_goal(n, m.hands[n], sore, floor_y)
		var pull := 25.0 + 90.0 * m.effort
		if m.doing in ["limp", "stiff"]:
			pull = 18.0
		_hand_speed[n] += ((goal - _hand[n]) * pull - _hand_speed[n] * 1.35 * sqrt(pull)) * dt
		_hand_speed[n] = _hand_speed[n].limit_length(2.6)
		_hand[n] += _hand_speed[n] * dt
		var out := _turned[CHEST] * Vector3(-0.8 if n == 0 else 0.8, -0.5, 0.25)
		var shaking := Vector3(m.tremor[2 + n], m.tremor[5 + n], m.tremor[9 + n]) * 0.004
		var reached := _clear_arm(upper, _hand[n] + shaking, out)
		if reached.distance_to(_hand[n] + shaking) > 0.03: # blocked: it goes on from where it was stopped
			_hand_speed[n] *= 0.6
			_hand[n] = reached - shaking
	# Whatever is still in the earth lifts him
	var caps := capsules()
	var sunk := 0.0
	for name in caps:
		if not name.begins_with("hand") and not name.begins_with("forearm"):
			sunk = maxf(sunk, SelfBlock.under(caps[name], floor_y) - SelfBlock.MARGIN)
	_lift = move_toward(_lift, maxf(0.0, _lift * 0.98 + sunk), dt * 0.7)
	for i in range(_at.size()):
		_at[i].y += _lift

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

## A leg from its angles in degrees: hip flexion, abduction, outward turn, knee, and the toes.
func _set_leg(thigh: int, flex: float, abd: float, rot: float, knee: float, point: float) -> void:
	var side := -1.0 if thigh == L_THIGH else 1.0
	var turned := _turned[HIPS] * Basis(Vector3.RIGHT, deg_to_rad(flex)) * Basis(Vector3.BACK, side * deg_to_rad(abd)) * Basis(Vector3.UP, -side * deg_to_rad(rot))
	# The model's leg does not rest quite straight, so each bone is set straight first
	var shin := turned * Basis(Vector3.RIGHT, -deg_to_rad(knee))
	_joint(thigh, turned * Basis(Quaternion((_rest[thigh + 1] - _rest[thigh]).normalized(), Vector3.DOWN)))
	_joint(thigh + 1, shin * Basis(Quaternion((_rest[thigh + 2] - _rest[thigh + 1]).normalized(), Vector3.DOWN)))
	_joint(thigh + 2, shin * Basis(Vector3.RIGHT, -deg_to_rad(point)))

## [flexion, abduction, outward turn, knee] of a leg as it is posed, in degrees, not yet held to range.
func _leg_angles(thigh: int) -> PackedFloat32Array:
	var side := -1.0 if thigh == L_THIGH else 1.0
	var into := _turned[HIPS].transposed()
	var down := into * (_at[thigh + 1] - _at[thigh]).normalized()
	var flex := atan2(-down.z, -down.y)
	if flex < deg_to_rad(-90.0): # past upright behind is the same as far forward
		flex += TAU
	var abd := asin(clampf(down.x * side, -1.0, 1.0))
	var swung := Basis(Vector3.RIGHT, flex) * Basis(Vector3.BACK, side * abd)
	var shin := swung.transposed() * (into * (_at[thigh + 2] - _at[thigh + 1]).normalized())
	var knee := acos(clampf(shin.dot(Vector3.DOWN), -1.0, 1.0))
	var facing := swung.transposed() * (into * _turned[thigh].z)
	var turn := atan2(facing.x, facing.z)
	if knee > 0.25:
		turn = atan2(shin.x, shin.z)
		if absf(turn) > PI * 0.5: # it bends the wrong way: that is no bend at all
			turn = wrapf(turn - PI, -PI, PI)
			knee = -knee
	return PackedFloat32Array([rad_to_deg(flex), rad_to_deg(abd), rad_to_deg(-turn * side), rad_to_deg(knee)])

## Moves a knee or foot out of the ground, the other leg or his trunk, by whichever joint gets it out.
func _leg_off_ground(thigh: int, floor_y: float) -> void:
	if _sunk(thigh, floor_y) <= 0.0:
		return
	var at := PainMotion.L_FLEX if thigh == L_THIGH else PainMotion.R_FLEX
	var now: Array[float] = []
	for i in range(5):
		now.append(motion.shown(at + i) if motion != null else 15.0)
	if motion == null:
		var read := _leg_angles(thigh)
		for i in range(4):
			now[i] = clampf(read[i], PainMotion.LOW[at + i], PainMotion.HIGH[at + i])
	for _round in range(14):
		_set_leg(thigh, now[0], now[1], now[2], now[3], now[4])
		var least := _sunk(thigh, floor_y)
		if least <= 0.0:
			return
		var best: Array[float] = []
		for change in [[0, 8.0], [0, -8.0], [1, 7.0], [1, -7.0], [3, 11.0], [3, -11.0], [2, 10.0], [2, -10.0]]:
			var trial := now.duplicate()
			var i: int = change[0]
			trial[i] = clampf(trial[i] + float(change[1]), PainMotion.LOW[PainMotion.L_FLEX + i], PainMotion.HIGH[PainMotion.L_FLEX + i])
			_set_leg(thigh, trial[0], trial[1], trial[2], trial[3], trial[4])
			var after := _sunk(thigh, floor_y)
			if after < least - 0.001:
				least = after
				best = trial
		if not best.is_empty():
			now = best
		_set_leg(thigh, now[0], now[1], now[2], now[3], now[4])
		if best.is_empty():
			return

## How badly a leg is where it cannot be.
func _sunk(thigh: int, floor_y: float) -> float:
	var side := "l" if thigh == L_THIGH else "r"
	var caps := capsules()
	var deep := maxf(0.0, float(SelfBlock.worst(caps, SelfBlock.leg_pairs(side))[0]) - SelfBlock.MARGIN)
	for part in ["thigh_", "shin_", "foot_"]:
		deep += maxf(0.0, SelfBlock.under(caps[part + side], floor_y) - SelfBlock.MARGIN)
	return deep

## Holds a body posed from the ragdoll inside its joints.
func _limit() -> void:
	var hips := _turned[HIPS]
	var trunk := (hips.transposed() * _turned[CHEST]).get_euler()
	var head := (_turned[CHEST].transposed() * _turned[HEAD]).get_euler()
	var held := func(v: float, axis: int, sign_of: float) -> float:
		var lo := deg_to_rad(PainMotion.LOW[axis])
		var hi := deg_to_rad(PainMotion.HIGH[axis])
		return sign_of * clampf(v * sign_of, lo, hi)
	trunk = Vector3(held.call(trunk.x, PainMotion.SPINE_F, -1.0), held.call(trunk.y, PainMotion.SPINE_T, 1.0), held.call(trunk.z, PainMotion.SPINE_L, 1.0))
	head = Vector3(held.call(head.x, PainMotion.NECK_F, -1.0), held.call(head.y, PainMotion.NECK_T, 1.0), held.call(head.z, PainMotion.NECK_L, 1.0))
	var hands := [_at[L_HAND], _at[R_HAND]]
	var elbows := [_at[L_FOREARM] - _at[L_ARM], _at[R_FOREARM] - _at[R_ARM]]
	var legs := [_leg_angles(L_THIGH), _leg_angles(R_THIGH)]
	_joint(SPINE, hips * Basis.from_euler(trunk * 0.5))
	_joint(CHEST, hips * Basis.from_euler(trunk))
	_joint(NECK, _turned[CHEST] * Basis.from_euler(head * 0.5))
	_joint(HEAD, _turned[CHEST] * Basis.from_euler(head))
	for b in [L_SHOULDER, R_SHOULDER, L_ARM, R_ARM]:
		_joint(b, _turned[CHEST])
	for n in range(2):
		var thigh := L_THIGH if n == 0 else R_THIGH
		var a: PackedFloat32Array = legs[n]
		var f := PainMotion.L_FLEX
		_set_leg(thigh, clampf(a[0], PainMotion.LOW[f], PainMotion.HIGH[f]), clampf(a[1], PainMotion.LOW[f + 1], PainMotion.HIGH[f + 1]),
			clampf(a[2], PainMotion.LOW[f + 2], PainMotion.HIGH[f + 2]), clampf(a[3], PainMotion.LOW[f + 3], PainMotion.HIGH[f + 3]), 15.0)
		_clear_arm(L_ARM if n == 0 else R_ARM, hands[n], elbows[n])

## While he falls, legs straightened by the limits are kept out of the earth.
func _keep_up() -> void:
	var into := global_transform.affine_inverse()
	var floor_y := (into * Vector3(global_position.x, _ground.height(global_position.x, global_position.z), global_position.z)).y
	for thigh in [L_THIGH, R_THIGH]:
		_leg_off_ground(thigh, floor_y)

## Poses the body the way it lies (as the game's FighterView does).
func _lie() -> void:
	var into := global_transform.affine_inverse()
	var turn := global_basis.orthonormalized().inverse()
	var hips := turn * limp.hips()
	var chest := turn * limp.chest()
	_at[HIPS] = into * limp.at[Ragdoll.PELVIS]
	_turned[HIPS] = hips
	_joint(SPINE, hips.slerp(chest, 0.4))
	_joint(CHEST, chest)
	var head := turn * limp.head()
	_joint(NECK, chest.slerp(head, 0.5))
	_joint(HEAD, head)
	for b in [L_SHOULDER, R_SHOULDER, L_ARM, R_ARM]:
		_joint(b, chest)
	_joint(L_THIGH, hips)
	_joint(R_THIGH, hips)
	for n in range(4):
		var top: int = [L_ARM, R_ARM, L_THIGH, R_THIGH][n]
		var p: int = [Ragdoll.L_ARM, Ragdoll.R_ARM, Ragdoll.L_HIP, Ragdoll.R_HIP][n]
		var side := turn * limp.bend(n)
		var usual := Vector3(0, 0, 1) if n < 2 else Vector3(0, 0, -1)
		_turned[top] = _frame(turn * (limp.at[p + 1] - limp.at[p]), side) * _frame(_rest[top + 1] - _rest[top], usual).transposed()
		_joint(top + 1, _frame(turn * (limp.at[p + 2] - limp.at[p + 1]), side) * _frame(_rest[top + 2] - _rest[top + 1], usual).transposed())
		_joint(top + 2, _turned[top + 1])

# ------------------------------------------------------------------ getting up

## One pose of getting up: the hips, how far he leans forward, the bend of back and neck, [flexion, abduction,
## knee] of each leg and where the hands go.
func _key(hips_at: Vector3, lean: float, spine: float, neck: float, left: Array, right: Array, hands: Array) -> Dictionary:
	var facing := Basis.looking_at(_rise_facing, Vector3.UP)
	_at[HIPS] = hips_at
	_turned[HIPS] = facing * Basis(Vector3.RIGHT, -deg_to_rad(lean))
	_joint(SPINE, _turned[HIPS] * Basis(Vector3.RIGHT, -deg_to_rad(spine * 0.5)))
	_joint(CHEST, _turned[HIPS] * Basis(Vector3.RIGHT, -deg_to_rad(spine)))
	_joint(NECK, _turned[CHEST] * Basis(Vector3.RIGHT, -deg_to_rad(neck * 0.5)))
	_joint(HEAD, _turned[CHEST] * Basis(Vector3.RIGHT, -deg_to_rad(neck)))
	for b in [L_SHOULDER, R_SHOULDER, L_ARM, R_ARM]:
		_joint(b, _turned[CHEST])
	_set_leg(L_THIGH, left[0], left[1], 0.0, left[2], 10.0)
	_set_leg(R_THIGH, right[0], right[1], 0.0, right[2], 10.0)
	for thigh in [L_THIGH, R_THIGH, L_THIGH]:
		_leg_off_ground(thigh, _floor_y())
	for n in range(2):
		var side := -1.0 if n == 0 else 1.0
		_clear_arm(L_ARM if n == 0 else R_ARM, hands[n], facing * Vector3(side * 0.8, -0.3, 0.6))
	return _snapshot()

func _snapshot() -> Dictionary:
	return {"hips": _at[HIPS], "turned": _turned.duplicate()}

## From lying: on his face he comes to hands and knees, otherwise he sits up; then one knee, then up. The
## good leg is the one he puts his foot down with.
func _start_rising() -> void:
	var from := _snapshot()
	var on_face := motion.lie == "front"
	_rise_facing = _heading if on_face else -_heading
	_rise_slow = 1.0 / clampf((casualty.blood - 0.55) * 3.0, 0.4, 1.0)
	var bad := 0.0
	for w in casualty.wounds:
		if MedCasualty.zone(w["part"]) == "leg" and not MedCasualty.repaired(w):
			bad = -1.0 if String(w["part"]).ends_with("_l") else 1.0
	var good := 1.0 if bad <= 0.0 else -1.0
	var floor_y := _floor_y()
	var at := Vector3(_at[HIPS].x, floor_y, _at[HIPS].z)
	var f := _rise_facing
	var r: Vector3 = Basis.looking_at(f, Vector3.UP).x
	motion = null
	var first: Dictionary
	if on_face:
		first = _key(at + Vector3.UP * 0.47, 78.0, -6.0, -35.0, [78.0, 6.0, 90.0], [78.0, 6.0, 90.0],
			[at + f * 0.45 - r * 0.20 + Vector3.UP * 0.04, at + f * 0.45 + r * 0.20 + Vector3.UP * 0.04])
	else:
		first = _key(at + Vector3.UP * 0.14, -12.0, 30.0, 12.0, [88.0, 8.0, 25.0], [88.0, 8.0, 25.0],
			[at - f * 0.18 - r * 0.28 + Vector3.UP * 0.04, at - f * 0.18 + r * 0.28 + Vector3.UP * 0.04])
	var step: Array = [105.0, 8.0, 100.0]
	var kneel: Array = [8.0, 6.0, 95.0]
	var knee := _key(at + Vector3.UP * 0.45 + f * 0.05, 15.0, 14.0, -5.0, step if good < 0.0 else kneel, step if good > 0.0 else kneel,
		[at + f * 0.34 - r * 0.20 + Vector3.UP * (0.45 if good < 0.0 else 0.04), at + f * 0.34 + r * 0.20 + Vector3.UP * (0.45 if good > 0.0 else 0.04)])
	var strong: Array = [72.0, 8.0, 65.0]
	var weak: Array = [55.0, 8.0, 62.0]
	var crouch := _key(at + Vector3.UP * 0.72 + f * 0.10, 32.0, 12.0, -10.0, strong if good < 0.0 else weak, strong if good > 0.0 else weak,
		[at + f * 0.32 - r * 0.20 + Vector3.UP * 0.55, at + f * 0.32 + r * 0.20 + Vector3.UP * 0.55])
	rising = [[from, 0.0], [first, 1.7], [knee, 1.5], [crouch, 1.3]]
	_rise_at = 1
	_rise_time = 0.0
	limp = null
	_pose_between(from, from, 0.0)

func _pose_between(a: Dictionary, b: Dictionary, k: float) -> void:
	_at[HIPS] = (a["hips"] as Vector3).lerp(b["hips"], k)
	_turned[HIPS] = (a["turned"][HIPS] as Basis).orthonormalized().slerp((b["turned"][HIPS] as Basis).orthonormalized(), k)
	for i in range(1, _turned.size()):
		_joint(i, (a["turned"][i] as Basis).orthonormalized().slerp((b["turned"][i] as Basis).orthonormalized(), k))

func _rise_step(delta: float) -> void:
	_rise_time += delta / _rise_slow
	while _rise_time >= float(rising[_rise_at][1]) and _rise_at < rising.size() - 1:
		_rise_time -= float(rising[_rise_at][1])
		_rise_at += 1
	var k := minf(1.0, _rise_time / float(rising[_rise_at][1]))
	_pose_between(rising[_rise_at - 1][0], rising[_rise_at][0], smoothstep(0.0, 1.0, k))
	var floor_y := _floor_y()
	for upper in [L_ARM, R_ARM]:
		_clear_arm(upper, _at[upper + 2], _at[upper + 1] - _at[upper].lerp(_at[upper + 2], 0.5))
	var caps := capsules()
	var sunk := 0.0
	for name in caps:
		sunk = maxf(sunk, SelfBlock.under(caps[name], floor_y) - SelfBlock.MARGIN)
	for i in range(_at.size()):
		_at[i].y += sunk
	_show()
	if _rise_at == rising.size() - 1 and k >= 1.0:
		_stand()

## Up: from here the game's standing body carries on, where he is and facing the way he rose.
func _stand() -> void:
	_blend_from.clear()
	for b in range(_at.size()):
		_blend_from.append(_bone(b))
	var under := joint(HIPS)
	var facing := global_basis * _rise_facing
	man.pos = Vector3(under.x, _ground.height(under.x, under.z), under.z)
	man.yaw = atan2(-facing.x, -facing.z)
	man.stance = 1.0 # on his feet
	_shown_pos = man.pos + Vector3(0.0, InfantrySim.BODY_CENTER_M, 0.0)
	_last_pos = _shown_pos
	_speed = 0.0
	_prone = 0.0
	_crouch = 0.0
	_waited = 0.0
	global_position = man.pos
	rotation = Vector3(0.0, man.yaw, 0.0)
	rising = []
	_jerk = Vector3.ZERO
	_jerk_speed = Vector3.ZERO
	_blend = 1.0
	_up_time = 0.0
	update_pose(1.0 / 60.0, true)
	_react(true)
	_settle(0.0)

## Eases from the last pose of getting up into the standing one.
func _settle(delta: float) -> void:
	_blend = maxf(0.0, _blend - delta / 1.1)
	var k := smoothstep(0.0, 1.0, _blend)
	var into := global_transform.affine_inverse()
	_at[HIPS] = _at[HIPS].lerp(into * _blend_from[HIPS].origin, k)
	_turned[HIPS] = _turned[HIPS].orthonormalized().slerp((into.basis * _blend_from[HIPS].basis).orthonormalized(), k)
	for i in range(1, _turned.size()):
		_joint(i, _turned[i].orthonormalized().slerp((into.basis * _blend_from[i].basis).orthonormalized(), k))
	for upper in [L_ARM, R_ARM]:
		_limit_shoulder(upper)
	_show()
