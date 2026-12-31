class_name SectorSim
extends RefCounted
## Stand-in: the bench gives SoldierView its record itself.

static var sector_time: float = 0.0

static func get_entity(_id: String) -> Dictionary:
	return {}

static func diggable_trench(_ent: Dictionary) -> Dictionary:
	return {}
