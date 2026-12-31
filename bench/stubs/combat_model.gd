class_name CombatModel
extends RefCounted
## Stand-in: the only thing SoldierView asks is which mesh a weapon has.

static func weapon(_id: String, _era: Dictionary) -> Dictionary:
	return {"model": "assault_rifle"}
