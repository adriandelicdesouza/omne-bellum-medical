class_name BenchShot
extends RefCounted
## One bullet fired at the casualty, with the game's own ballistics and body.

## Returns {hit, entry, exit, path, armor, stopped_by, speed}. `frames` places his organs and `worn` is his
## armour (MedArmor.wear). `from` is where it is looked from and `dir` where to;
## `range_m` is how far the gun is supposed to be, which sets the bullet's speed. `joints` is the body as
## it is drawn now; without it he stands as `man` says.
static func fire(man: Rifleman, from: Vector3, dir: Vector3, arm_id: String, range_m: float, joints: PackedVector3Array = [], frames: Dictionary = {}, worn: Array = []) -> Dictionary:
	if joints.is_empty():
		var at := HitBody.posture(man, false)
		joints = HitBody.joints(man, at.x, at.y, 0.0)
	var way := dir.normalized()
	var found := HitBody.strike(joints, from, from + way * 100.0)
	if found.is_empty():
		return {"hit": false}
	var entry: Vector3 = from + way * (float(found[0]) * 100.0)
	var load := SmallArms.cartridge(arm_id)
	var speed: float = SmallArms.at_range(arm_id, range_m)["speed"]
	var bullet := {"bore_mm": load["bore_mm"], "speed": speed, "muzzle": SmallArms.arm(arm_id)["speed"], "mass_kg": float(load["mass_g"]) * 0.001, "gel_m": load["gel_m"], "yaw_m": load["yaw_m"], "tumbling": false}
	if frames.is_empty():
		frames = MedAnatomy.frames(joints, (joints[HitBody.R_ARM] - joints[HitBody.L_ARM]).normalized())
	var through := MedPath.through(joints, frames, entry, way, bullet, worn)
	return {"hit": true, "entry": entry, "exit": through["exit"], "path": through["wounds"], "armor": through["armor"], "stopped_by": through["stopped_by"], "speed": speed}
