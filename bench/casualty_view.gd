class_name CasualtyView
extends SoldierView
## The game's soldier body, alive: he breathes, flinches from a hit, staggers, clutches the wound, doubles
## over, falls as a body falls, writhes while he is awake and goes limp when he is not. What he does is
## decided here from his record; it changes nothing in it. It follows the game's own ragdoll (ragdoll.gd)
## and lets muscles pull on it.

var man: Rifleman
var casualty: MedCasualty
var vitals: MedVitals
var limp: Ragdoll ## Set once he is off his feet.

var _ground := FightGround.new()
var _jerk := Vector3.ZERO ## How far a blow has thrown his trunk, a spring that settles,
var _jerk_speed := Vector3.ZERO ## and how fast it is moving.
var _clock: float = 0.0
var _agony: float = 0.0 ## A burst of pain that fades: a cut, a slip, a tourniquet.
var _bands: Array = [] ## [mesh, bone, where on the bone]
var _beat_time: float = 0.0

func setup_man(p_man: Rifleman, p_casualty: MedCasualty, p_vitals: MedVitals) -> void:
	man = p_man
	casualty = p_casualty
	vitals = p_vitals
	setup("casualty")
	scale = Vector3.ONE # bullets meet him at the size HitBody gives

## Back on his feet, unhurt.
func renew() -> void:
	limp = null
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
	if limp != null:
		limp.still = false
		limp.age = 0.0
		limp.strike(where, push * (0.6 + hard * 0.6))

## Pain without a blow: the knife, a clumsy hand.
func wince(how_much: float) -> void:
	_agony = minf(1.0, _agony + 0.3 * how_much)
	_jerk_speed += Vector3(randf_range(-0.5, 0.5), 0.6, randf_range(-0.5, 0.5)) * how_much

## A dressing (white) or a tourniquet (dark strap) round a limb or the trunk.
func band(where: Vector3, colour: Color, wide: float) -> void:
	var p := pin(where)
	var b: int = p[0]
	var from := joint(b)
	var to := joint(b + 1) if not b in [HIPS, HEAD] else from + Vector3(0, 0.1, 0)
	var on := Geometry3D.get_closest_point_to_segment(where, from, to)
	var ring := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	var thick: float = {CHEST: 0.17, SPINE: 0.155, HIPS: 0.16, HEAD: 0.12, NECK: 0.07, L_THIGH: 0.095, R_THIGH: 0.095, L_SHIN: 0.072, R_SHIN: 0.072}.get(b, 0.062)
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
	return _skeleton.find_children("*", "MeshInstance3D", true, false)

func show_weapon(on: bool) -> void:
	_gun.visible = on and limp == null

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
	if limp == null and (vitals.mind >= MedVitals.Mind.PAIN_ONLY or MedVitals.open_leg(casualty)):
		_fall()
	if limp == null:
		update_pose(delta, true)
		_react(awake)
	else:
		_on_the_ground(delta, awake)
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
	# Feet stay where they are
	for thigh in [L_THIGH, R_THIGH]:
		var side := -1.0 if thigh == L_THIGH else 1.0
		var foot := _at[thigh + 2]
		var foot_turn := _turned[thigh + 2]
		_joint(thigh, Basis.IDENTITY)
		_reach(thigh, foot, Vector3(side * 0.16, 0.1, -1.0), foot_turn)
	var clutch := awake and not sore.is_empty() and (pain > 0.12 or MedCasualty.kind(sore) != MedCasualty.Kind.FLESH)
	var into := global_transform.affine_inverse()
	for upper in [L_ARM, R_ARM]:
		var side := -1.0 if upper == L_ARM else 1.0
		var goal: Vector3 = arms[upper + 2][0] + _jerk * 0.3 + shake
		if clutch:
			var at_wound: Vector3 = into * _wound_spot(sore)
			var own_arm: bool = sore["part"].ends_with("_l" if upper == L_ARM else "_r") and MedCasualty.zone(sore["part"]) == "arm"
			if not own_arm:
				goal = at_wound + Vector3(side * 0.05, 0.0, -0.07)
		_reach(upper, goal, _turned[CHEST] * Vector3(side * 0.7, -0.7, 0.2), arms[upper + 2][1])
	_show()
	_gun.visible = _gun.visible and not clutch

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

## Down: the game's ragdoll carries the fall, and what he does with his own strength is laid over how it
## came to rest.
func _on_the_ground(delta: float, awake: bool) -> void:
	_beat_time += delta
	limp.run(delta)
	_lie()
	_struggle(awake, clampf((limp.landed - 0.4) * 1.5, 0.0, 1.0))
	_show()

## A waking man rolls with the pain, lifts and tosses his head, draws up his knees, kicks out, and holds his
## wound. A man with brain injury stiffens. An unconscious man only gasps. `settled` eases it in.
func _struggle(awake: bool, settled: float) -> void:
	if casualty.dead or settled <= 0.0:
		return
	var t := _beat_time
	var brain := casualty.wounds.any(func(w: Dictionary) -> bool: return "brain" in w["organs"])
	var weak := (1.0 if vitals.mind == MedVitals.Mind.ALERT else 0.45) * clampf((casualty.blood - 0.5) * 3.0, 0.15, 1.0)
	var effort := weak * clampf(_pain() * 1.5, 0.0, 1.0) * settled if awake else 0.0
	var spine := _at[NECK] - _at[HIPS]
	var along := Vector3(spine.x, 0.0, spine.z).normalized()
	if along.length() < 0.5:
		return # not flat yet
	var across := along.cross(Vector3.UP)
	# Rolls from side to side, the whole of him
	var roll := Basis(along, sin(t * 2.2) * 0.65 * effort)
	var pivot := _at[HIPS]
	var lift := Vector3.UP * absf(sin(t * 2.2)) * 0.09 * effort
	for i in range(_at.size()):
		_at[i] = pivot + roll * (_at[i] - pivot) + lift
		_at[i].y = maxf(_at[i].y, 0.05)
		_turned[i] = roll * _turned[i]
	# The chest rises and falls, in gasps when air is short; in pain he half sits up
	var gasp := maxf(0.0, sin(t * TAU * maxf(6.0, vitals.breaths) / 60.0)) * (0.04 + (1.0 - casualty.breath) * 0.12) * settled
	var crunch := maxf(0.0, sin(t * 1.3)) * 0.55 * effort
	var up_turn := Basis(across, gasp + crunch) # about the line across him, lifting the shoulders
	var was: Array[Basis] = [_turned[CHEST], _turned[NECK], _turned[HEAD]]
	_joint(SPINE, Basis(across, (gasp + crunch) * 0.5) * _turned[SPINE])
	_joint(CHEST, up_turn * was[0])
	var toss := Basis(Vector3.UP, sin(t * 3.3) * 0.7 * effort) * Basis(across, 0.5 * effort)
	_joint(NECK, toss * up_turn * was[1])
	_joint(HEAD, toss * up_turn * was[2])
	for i in [L_SHOULDER, R_SHOULDER, L_ARM, R_ARM]:
		var turned := _turned[i]
		_joint(i, up_turn * turned)
	# Knees come up and legs kick out again, the hurt one less
	var sore := _sore()
	for thigh in [L_THIGH, R_THIGH]:
		var side := "_l" if thigh == L_THIGH else "_r"
		var hurt: bool = not sore.is_empty() and MedCasualty.zone(sore["part"]) == "leg" and sore["part"].ends_with(side)
		var draw := maxf(0.0, sin(t * 1.7 + (0.0 if thigh == L_THIGH else 2.2))) * (0.2 if hurt else 1.0) * effort
		var foot := _at[thigh + 2]
		var foot_turn := _turned[thigh + 2]
		var goal := foot.lerp(_at[thigh] - along * 0.35, draw * 0.85)
		goal.y = maxf(0.08, goal.y * (1.0 - draw) + 0.08 * draw)
		var knee_way := (_at[thigh + 1] - (_at[thigh] + foot) * 0.5).lerp(Vector3.UP, draw)
		if draw > 0.01:
			_reach(thigh, goal, knee_way if knee_way.length() > 0.01 else Vector3.UP, foot_turn)
		if brain: # legs straight and stiff
			_reach(thigh, _at[thigh] - along * 0.9, Vector3.UP, foot_turn)
	# His hands: to the wound, or drawn in to the chest and stiff
	var into := global_transform.affine_inverse()
	for upper in [L_ARM, R_ARM]:
		var side := "_l" if upper == L_ARM else "_r"
		var out := across * (-1.0 if upper == L_ARM else 1.0)
		var hand := _at[upper + 2]
		var turn := _turned[upper + 2]
		if brain:
			_reach(upper, _at[CHEST] + Vector3.UP * 0.18 + out * 0.08, out, turn)
		elif awake and not sore.is_empty() and not (sore["part"].ends_with(side) and MedCasualty.zone(sore["part"]) == "arm"):
			var spot: Vector3 = into * _wound_spot(sore) + Vector3.UP * 0.07
			var goal := hand.lerp(spot, settled * clampf(weak * 1.5, 0.0, 1.0))
			_reach(upper, goal, out + Vector3.UP * 0.4, turn)
		elif effort > 0.05: # the free arm claws at the air and the ground
			var goal := hand + (out * sin(t * 2.7) + Vector3.UP * maxf(0.0, sin(t * 1.9))) * 0.35 * effort
			_reach(upper, goal, out, turn)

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
