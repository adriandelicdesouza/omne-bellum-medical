class_name EuphoriaEngine
extends RefCounted
## Active procedural ragdoll & balance reactions (Euphoria-style):
## - Standing stumble recovery & counter-arm windmilling on impact
## - Dynamic fall prediction, anti-phase windmilling, and ground-catch bracing
## - Impact-site hand reach & torso curl away from bullet momentum while bracing with the off-hand

var enabled: bool = true
var hit_timer: float = 0.0
var hit_local: Vector3 = Vector3.ZERO
var hit_push: Vector3 = Vector3.ZERO
var windmill_phase: float = 0.0
var stumble: Vector3 = Vector3.ZERO
var stumble_vel: Vector3 = Vector3.ZERO

func reset() -> void:
	hit_timer = 0.0
	hit_local = Vector3.ZERO
	hit_push = Vector3.ZERO
	windmill_phase = 0.0
	stumble = Vector3.ZERO
	stumble_vel = Vector3.ZERO

func on_hit(local_pos: Vector3, local_push: Vector3, hard: float) -> void:
	hit_timer = 1.1 + 0.5 * hard
	hit_local = local_pos
	hit_push = local_push.limit_length(5.0)
	stumble_vel += Vector3(local_push.x, 0.0, local_push.z) * (0.45 + 0.35 * hard)

func step_standing(dt: float) -> Dictionary:
	hit_timer = maxf(0.0, hit_timer - dt)
	windmill_phase += dt * 7.5
	if not enabled:
		stumble = stumble.lerp(Vector3.ZERO, minf(1.0, dt * 10.0))
		stumble_vel = stumble_vel.lerp(Vector3.ZERO, minf(1.0, dt * 10.0))
		return {"hip_shift": Vector3.ZERO, "spine_lean": Vector3.ZERO, "windmill": 0.0}
	stumble_vel += (-stumble * 28.0 - stumble_vel * 6.5) * dt
	stumble = (stumble + stumble_vel * dt).limit_length(0.28)
	var mag := stumble.length()
	var windmill := clampf(mag * 4.5, 0.0, 1.0) * sin(windmill_phase)
	return {
		"hip_shift": Vector3(stumble.x * 0.45, -mag * 0.16, stumble.z * 0.45),
		"spine_lean": Vector3(-stumble.z * 1.1, 0.0, stumble.x * 1.1),
		"windmill": windmill,
	}

## Applies active procedural reactions to `phys`. Returns true if Euphoria drove the brace/reach.
func apply_ragdoll(
		dt: float,
		phys: PhysBody,
		at: PackedVector3Array,
		turned: Array[Basis],
		floor_y: float,
		force: float,
		awake: bool,
		fallen_for: float,
		plegia: String,
		arm_want_fn: Callable,
		leg_want_fn: Callable,
		chest_idx: int,
		hips_idx: int,
		ahead_local: Vector3
) -> bool:
	hit_timer = maxf(0.0, hit_timer - dt)
	windmill_phase += dt * 8.5
	if not enabled or not awake or force <= 0.05 or plegia == "tetra":
		return false

	var hips: RigidBody3D = phys.body["hips"]
	var chest: RigidBody3D = phys.body["chest"]
	var chest_vel: Vector3 = chest.linear_velocity
	var hips_h: float = at[hips_idx].y - floor_y
	var falling := chest_vel.y < -0.35 or (fallen_for < 1.4 and hips_h > 0.30)

	if falling:
		var flat_vel := Vector3(chest_vel.x, 0.0, chest_vel.z)
		var lead := flat_vel * 0.24
		var way := lead.normalized() if lead.length() > 0.15 else ahead_local
		var spin := hips.angular_velocity.length()
		var flail := clampf((spin - 1.0) * 0.35, 0.0, 0.25) if hips_h > 0.52 else 0.0
		for n in range(2):
			var side := -1.0 if n == 0 else 1.0
			var swing := Vector3(0.0, sin(windmill_phase + (0.0 if n == 0 else PI)) * flail, 0.0)
			var goal := at[chest_idx] + way * clampf(0.32 + lead.length() * 0.35, 0.28, 0.58) + turned[chest_idx] * Vector3(side * 0.22, 0.0, 0.0) + swing
			goal.y = maxf(floor_y + 0.05, at[chest_idx].y - 0.44)
			arm_want_fn.call(n, goal, turned[chest_idx] * Vector3(side * 0.85, 0.0, 0.45), dt, 165.0)
		var front := turned[chest_idx] * Vector3.FORWARD
		phys.want["head"] = Quaternion(Vector3.RIGHT, deg_to_rad(36.0 if front.dot(way) < 0.0 else -12.0))
		if plegia.is_empty():
			leg_want_fn.call("l", 38.0, 6.0, 0.0, 70.0, 0.0)
			leg_want_fn.call("r", 28.0, 6.0, 0.0, 55.0, 0.0)
		var held := force if hips.linear_velocity.y < -0.2 or fallen_for < 1.0 else force * 0.45
		for name in ["uarm_l", "uarm_r", "farm_l", "farm_r", "head"]:
			phys.tone[name] = maxf(float(phys.tone[name]), held)
		if plegia.is_empty():
			for name in ["thigh_l", "thigh_r", "shin_l", "shin_r"]:
				phys.tone[name] = maxf(float(phys.tone[name]), held * 0.28)
		return true

	if hit_timer > 0.0:
		var reach_side := 0 if hit_local.x < 0.0 else 1
		var brace_side := 1 - reach_side
		var target := at[chest_idx] + hit_local
		var side_r := -1.0 if reach_side == 0 else 1.0
		var side_b := -1.0 if brace_side == 0 else 1.0
		arm_want_fn.call(reach_side, target, turned[chest_idx] * Vector3(side_r * 0.5, -0.3, 0.5), dt, 120.0)
		var floor_brace := at[chest_idx] + turned[chest_idx] * Vector3(side_b * 0.34, -0.22, -0.18)
		floor_brace.y = maxf(floor_y + 0.05, floor_brace.y)
		arm_want_fn.call(brace_side, floor_brace, turned[chest_idx] * Vector3(side_b * 0.75, -0.4, 0.25), dt, 100.0)
		var curl := Vector3(clampf(-hit_push.z * 0.14, -0.35, 0.35), clampf(hit_push.x * 0.12, -0.3, 0.3), clampf(hit_push.x * 0.10, -0.25, 0.25))
		phys.want["chest"] = Quaternion.from_euler(curl)
		var react_tone := clampf(force * 0.85, 0.25, 1.0)
		var r_prefix := "l" if reach_side == 0 else "r"
		phys.tone["uarm_" + r_prefix] = maxf(float(phys.tone["uarm_" + r_prefix]), react_tone)
		phys.tone["farm_" + r_prefix] = maxf(float(phys.tone["farm_" + r_prefix]), react_tone)
		phys.tone["chest"] = maxf(float(phys.tone["chest"]), react_tone * 0.75)
		return true

	return false
