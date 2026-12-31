class_name CasualtyView
extends SoldierView
## The game's soldier body, standing, kneeling or lying as the bench says.

var man: Rifleman

func setup_man(p_man: Rifleman) -> void:
	man = p_man
	setup("casualty")
	scale = Vector3.ONE # bullets meet him at the size HitBody gives

func _record() -> Dictionary:
	return {
		"faction": "friendly", "role": "Rifleman", "weapon": "rifle_west",
		"pos": man.pos + Vector3(0.0, InfantrySim.BODY_CENTER_M, 0.0), "yaw_rad": man.yaw, "controller": "AI",
		"status": "ok", "stance": 0, "activity": {}, "digging": false, "moving": false, "order": "",
		"fire_target": "", "last_shot_sec": -100.0,
	}

func _posture(_stance: int, _ok: bool, _treating: bool) -> Vector2:
	return HitBody.posture(man, false)

func show_weapon(on: bool) -> void:
	_gun.visible = on

## The meshes of his body, for the inside view.
func skin_meshes() -> Array:
	return _skeleton.find_children("*", "MeshInstance3D", true, false)
