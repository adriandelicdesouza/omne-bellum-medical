class_name Rifleman
extends RefCounted
## Stand-in for the game's soldier: only what HitBody reads to place a man's joints.

const LEAN_M: float = 0.42
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw: float = 0.0
var stance: float = 1.0
var lean: float = 0.0

func right() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))

func ahead() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))
