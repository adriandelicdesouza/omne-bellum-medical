class_name FightGround
extends RefCounted
## Stand-in: the bench's flat ground, with nothing on it, for the game's ragdoll.

const CELL: float = 6.0
var boxes: Array = []
var _near: Dictionary = {}

func height(_x: float, _z: float) -> float:
	return 0.0

func normal(_x: float, _z: float) -> Vector3:
	return Vector3.UP
