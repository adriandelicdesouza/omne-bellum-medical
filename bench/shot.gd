class_name BenchShot
extends RefCounted
## One bullet fired at the casualty, with the game's own ballistics and body.

## Returns {hit, entry, exit, path, helmet, speed}. `from` is where it is looked from and `dir` where to;
## `range_m` is how far the gun is supposed to be, which sets the bullet's speed.
static func fire(man: Rifleman, from: Vector3, dir: Vector3, arm_id: String, range_m: float) -> Dictionary:
	var joints := HitBody.joints(man, HitBody.posture(man, false).x, HitBody.posture(man, false).y, 0.0)
	var way := dir.normalized()
	var found := HitBody.strike(joints, from, from + way * 100.0)
	if found.is_empty():
		return {"hit": false}
	var entry: Vector3 = from + way * (float(found[0]) * 100.0)
	var load := SmallArms.cartridge(arm_id)
	var speed: float = SmallArms.at_range(arm_id, range_m)["speed"]
	var bullet := {"speed": speed, "muzzle": SmallArms.arm(arm_id)["speed"], "mass_kg": float(load["mass_g"]) * 0.001, "gel_m": load["gel_m"], "yaw_m": load["yaw_m"], "tumbling": false}
	var through := BodyModel.through(joints, man.right(), entry, way, bullet)
	return {"hit": true, "entry": entry, "exit": through["exit"], "path": through["wounds"], "helmet": through["helmet"], "speed": speed}
