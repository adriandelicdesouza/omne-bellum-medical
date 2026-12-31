class_name MedArmor
extends RefCounted
## What a man wears and what it does to a bullet. The kinds are data (data/armor.json). A piece covers
## what its shape covers: the shell that is drawn is the shell a bullet is tested against.
##
## A piece stops a bullet whose energy over its own cross-section is under the piece's limit, allowing for
## the bullet's build and the slant it strikes at. One that gets through loses that much of its energy. One
## that is stopped gives part of its energy to the body behind the piece.

const PATH: String = "res://addons/omne_medical/data/armor.json"
const RICOCHET_DEG: float = 72.0 ## assumption: flatter than this to a hard face and a bullet glances off.

static var _book: Dictionary = {}
static var _shapes: Dictionary = {}

static func book() -> Dictionary:
	if _book.is_empty():
		_book = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _book

## A man's kit by id, ready to be worn and damaged: [{id, name, piece, limit, ...}].
static func wear(kit_id: String) -> Array:
	var out: Array = []
	for id in book()["kits"][kit_id]["pieces"]:
		var item: Dictionary = (book()["pieces"][id] as Dictionary).duplicate(true)
		item["id"] = id
		item["left"] = 1.0 ## Share of its strength still whole.
		item["hits"] = 0
		out.append(item)
	return out

## The surfaces of a shape: [{frame, faces, box, mesh}].
static func shells(shape: String) -> Array:
	if not _shapes.has(shape):
		var out: Array = []
		for s in book()["shapes"][shape]:
			var faces := _shell(s)
			var mesh := MedAnatomy.mesh_of(faces)
			out.append({"frame": s["frame"], "faces": faces, "box": mesh.get_aabb().grow(0.001), "mesh": mesh})
		_shapes[shape] = out
	return _shapes[shape]

## Part of an elliptical barrel (or, with "dome", of an egg) round a bone. "turn" runs from the front (0)
## toward his right, "y" from the bottom to the top, in metres from the frame's joint.
static func _shell(s: Dictionary) -> PackedVector3Array:
	var turns: Array = s["turn"]
	var ys: Array = s["y"]
	var r: Array = s["radius"]
	var dome: bool = s.get("dome", false)
	var across := 20
	var up := 10
	var grid: Array = []
	for i in range(up + 1):
		var row := PackedVector3Array()
		for j in range(across + 1):
			var a := deg_to_rad(lerpf(turns[0], turns[1], j / float(across)))
			var y := lerpf(ys[0], ys[1], i / float(up))
			var k := 1.0
			if dome:
				k = sqrt(maxf(0.04, 1.0 - pow((y - float(ys[0])) / (float(ys[1]) - float(ys[0]) + 0.004), 2.0)))
			row.append(Vector3(sin(a) * float(r[0]) * k, y, -cos(a) * float(r[1]) * k + float(s.get("back", 0.0))))
		grid.append(row)
	var out := PackedVector3Array()
	for i in range(up):
		for j in range(across):
			out.append_array([grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i][j], grid[i + 1][j + 1], grid[i + 1][j]])
	return out

## The first piece a ray meets before `reach` metres: {item, at (metres along), slant (radians)}, or {}.
static func first(worn: Array, frames: Dictionary, from: Vector3, dir: Vector3, reach: float, after: Array = []) -> Dictionary:
	var best := {}
	for item in worn:
		if item in after:
			continue
		for s in shells(item["shape"]):
			var place: Transform3D = frames[s["frame"]]
			var hits := MedAnatomy.crossings(s, place, from, dir, reach)
			if not hits.is_empty() and (best.is_empty() or hits[0] < best["at"]):
				# The slant, from the barrel's own axis outward
				var p := place.affine_inverse() * (from + dir * hits[0])
				var out := (place.basis * Vector3(p.x, 0.0, p.z)).normalized()
				best = {"item": item, "at": hits[0], "slant": acos(clampf(absf(out.dot(dir)), 0.0, 1.0))}
	return best

## Meets a bullet with a piece and damages it. `bullet` has speed, mass_kg, bore_mm and hardness (1 for
## ball, more for a hard core). Returns {stopped, glanced, speed (after), behind_j, limit_j_mm2, load_j_mm2}.
static func meet(item: Dictionary, speed: float, mass_kg: float, bore_mm: float, hardness: float, slant: float) -> Dictionary:
	var energy := 0.5 * mass_kg * speed * speed
	var face := PI * 0.25 * bore_mm * bore_mm
	var load_now := energy / face * hardness
	var limit: float = float(item["limit_j_mm2"]) * float(item["left"]) / maxf(0.4, cos(slant))
	item["hits"] += 1
	item["left"] = maxf(0.2, float(item["left"]) - float(item["wear"]) * clampf(load_now / float(item["limit_j_mm2"]), 0.2, 1.5))
	if item["hard"] and slant > deg_to_rad(RICOCHET_DEG):
		return {"stopped": true, "glanced": true, "speed": 0.0, "behind_j": energy * float(item["behind"]) * 0.3, "limit": limit, "load": load_now}
	if load_now <= limit:
		return {"stopped": true, "glanced": false, "speed": 0.0, "behind_j": energy * float(item["behind"]), "limit": limit, "load": load_now}
	var spent := energy * limit / load_now
	return {"stopped": false, "glanced": false, "speed": sqrt(maxf(0.0, 2.0 * (energy - spent) / mass_kg)), "behind_j": 0.0, "limit": limit, "load": load_now}
