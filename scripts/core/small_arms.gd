class_name SmallArms
extends RefCounted
## Small arms, kits and grenades of the soldier level, read from schemas/small_arms/arms.json (D8), and
## the flight of their bullets. Pure functions, so tests can check them against published figures.

const PATH: String = "res://schemas/small_arms/arms.json"
const G: float = 9.81
const SOUND_MPS: float = 343.0
const AIR_KG_M3: float = 1.225
const LB_IN2: float = 703.07 ## kg/m2 in one lb/in2, the unit of a ballistic coefficient
const SIGHT_OVER_BORE_M: float = 0.06
## Drag of the G7 standard bullet against Mach number: [Mach, Cd]. Rounded from the standard G7 table.
const G7: Array = [[0.0, 0.120], [0.8, 0.124], [0.9, 0.146], [0.95, 0.205], [1.0, 0.380], [1.05, 0.404], [1.2, 0.388], [1.5, 0.344], [2.0, 0.298], [2.5, 0.270], [3.0, 0.242], [4.0, 0.200]]

static var _book: Dictionary = {}
static var _angles: Dictionary = {}

static func book() -> Dictionary:
	if _book.is_empty():
		_book = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _book

static func arm(id: String) -> Dictionary:
	return book()["arms"][id]

static func kit(id: String) -> Dictionary:
	return book()["kits"][id]

static func grenade(id: String) -> Dictionary:
	return book()["grenades"][id]

static func cartridge(arm_id: String) -> Dictionary:
	return book()["cartridges"][arm(arm_id)["cartridge"]]

static func drag_coefficient(mach: float) -> float:
	for i in range(1, G7.size()):
		if mach < float(G7[i][0]):
			return remap(mach, G7[i - 1][0], G7[i][0], G7[i - 1][1], G7[i][1])
	return G7[-1][1]

## Deceleration of a bullet by the air: a = rho v^2 Cd pi / (8 BC), with BC in kg/m2.
static func drag(speed: float, g7: float) -> float:
	return AIR_KG_M3 * speed * speed * drag_coefficient(speed / SOUND_MPS) * PI / (8.0 * g7 * LB_IN2)

## Moves a bullet on by dt through air that moves with `wind`. Returns [position, velocity]. The air only
## holds back what moves against it, so a side wind carries a bullet off by the time it loses to the air.
static func fly(at: Vector3, v: Vector3, g7: float, dt: float, wind: Vector3 = Vector3.ZERO) -> Array:
	var past := v - wind
	var speed := past.length()
	var a := Vector3(0.0, -G, 0.0) - past * (drag(speed, g7) / maxf(speed, 1.0))
	return [at + v * dt + a * (0.5 * dt * dt), v + a * dt]

## How far a bullet has dropped below its bore line, how long it took and how fast it still is.
static func at_range(arm_id: String, range_m: float) -> Dictionary:
	var g7 := float(cartridge(arm_id)["g7"])
	var p := Vector3.ZERO
	var v := Vector3(0.0, 0.0, -float(arm(arm_id)["speed"]))
	var t := 0.0
	const DT: float = 0.004
	while -p.z < range_m and t < 6.0:
		var next := fly(p, v, g7, DT)
		var gone: float = -(next[0] as Vector3).z
		if gone >= range_m:
			var k := (range_m + p.z) / maxf(0.0001, gone + p.z)
			return {"drop": -lerpf(p.y, next[0].y, k), "time": t + DT * k, "speed": (next[1] as Vector3).length()}
		p = next[0]
		v = next[1]
		t += DT
	return {"drop": -p.y, "time": t, "speed": v.length()}

## Angle between the line of sight and the bore that brings the bullet back to the sight line at this range.
static func zero_angle(arm_id: String, range_m: float) -> float:
	var key := "%s %d" % [arm_id, roundi(range_m)]
	if not _angles.has(key):
		_angles[key] = (float(at_range(arm_id, range_m)["drop"]) + SIGHT_OVER_BORE_M) / maxf(1.0, range_m)
	return _angles[key]

## Seconds to a range, to the nearest 10 m.
static func flight_sec(arm_id: String, range_m: float) -> float:
	var near := maxi(1, roundi(range_m / 10.0)) * 10
	var key := "%s takes %d" % [arm_id, near]
	if not _angles.has(key):
		_angles[key] = at_range(arm_id, near)["time"]
	return _angles[key]

## Metres a side wind of 1 m/s carries a bullet off: the time it takes longer than it would in empty space
## (the lag rule). US Army FM 3-22.9, chapter 5, gives 15 inches at 300 m in a wind of 10 mph.
static func off_by_wind(arm_id: String, range_m: float) -> float:
	return maxf(0.0, flight_sec(arm_id, range_m) - maxf(10.0, snappedf(range_m, 10.0)) / float(arm(arm_id)["speed"]))

static func energy(arm_id: String, speed: float) -> float:
	return 0.5 * float(cartridge(arm_id)["mass_g"]) * 0.001 * speed * speed

## Metres of a material that stop this bullet at this speed. assumption: penetration falls off faster than the
## speed does, and a bullet that is already going sideways gets only six tenths as far.
static func stops_at(arm_id: String, speed: float, material: String, tumbling: bool = false) -> float:
	var share := pow(speed / float(arm(arm_id)["speed"]), 1.5)
	return float(cartridge(arm_id)["wood_m"]) * float(book()["materials"][material]) * share * (0.6 if tumbling else 1.0)

## Speed left after `thick` metres of a material, or 0 when the bullet stays in it.
static func after(arm_id: String, speed: float, material: String, thick: float, tumbling: bool = false) -> float:
	var most := stops_at(arm_id, speed, material, tumbling)
	return 0.0 if thick >= most else speed * sqrt(1.0 - thick / most)
