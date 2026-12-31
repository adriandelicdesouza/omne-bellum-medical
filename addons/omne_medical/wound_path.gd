class_name MedPath
extends RefCounted
## A bullet's way through a man, layer by layer: what he wears, then skin, muscle, bone, organ and vessel,
## losing speed in each. The organs are MedAnatomy's meshes and the armour MedArmor's shells, on the body
## as it is posed. The flesh he is made of and how it slows a bullet are the game's (HitBody, BodyModel).

## assumption: what skin takes from a bullet's speed going in and coming out.
const SKIN_IN_MPS: float = 10.0
const SKIN_OUT_MPS: float = 18.0
## assumption: the share of its speed a bullet keeps through each sort of bone; a long bone and the skull as
## the game has it (BodyModel.BONE_KEEPS), a rib or a shoulder blade far more.
const KEEPS_THIN: float = 0.90
const LUNG_DENSITY: float = 0.35 ## assumption: a lung is mostly air.
const GRAZE_M: float = 0.035 ## A path this short that meets nothing is a torn furrow.
const BEFORE_M: float = 0.20 ## How far before the skin armour is looked for.

## `bullet` is as BodyModel.through takes it, with bore_mm and, for a hard core, hardness. `worn` is from
## MedArmor.wear and is damaged by what it stops. Returns {wounds, speed, exit, armor, stopped_by}: armor
## holds one {name, stopped, glanced, behind_j, part, at, speed} for each face met.
static func through(at: PackedVector3Array, frames: Dictionary, entry: Vector3, dir: Vector3, bullet: Dictionary, worn: Array = []) -> Dictionary:
	var way := dir.normalized()
	var start := entry - way * BEFORE_M
	var reach := BodyModel.FURTHEST_M + BEFORE_M
	var v: float = bullet["speed"]
	var mass: float = bullet["mass_kg"]
	var turns: float = 0.0 if bullet.get("tumbling", false) else float(bullet["yaw_m"])
	var share := log(float(bullet["muzzle"]) / BodyModel.STOPS_MPS) / (float(bullet["yaw_m"]) + BodyModel.YAWED * maxf(0.01, float(bullet["gel_m"]) - float(bullet["yaw_m"])))

	# Where the line crosses each thing, in metres from the start
	var plates: Array = [] # [distance, item, slant]
	for item in worn:
		for s in MedArmor.shells(item["shape"]):
			var place: Transform3D = frames[s["frame"]]
			for d in MedAnatomy.crossings(s, place, start, way, reach):
				var p := place.affine_inverse() * (start + way * d)
				var outward := (place.basis * Vector3(p.x, 0.0, p.z)).normalized()
				plates.append([d, item, acos(clampf(absf(outward.dot(way)), 0.0, 1.0))])
	plates.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var met_things: Array = [] # [first, last, structure]
	for s in MedAnatomy.all():
		var hits := MedAnatomy.crossings(s, frames[s["frame"]], start, way, reach)
		if not hits.is_empty():
			met_things.append([hits[0], hits[-1], s])
	met_things.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])

	var wounds: Array = []
	var by_part: Dictionary = {}
	var armor: Array = []
	var seen: Dictionary = {}
	var stopped_by := ""
	var turned_m := 0.0
	var came_out := entry
	var next_plate := 0
	var inside_part := ""
	var last: Dictionary = {}
	var s := 0.0
	while s < reach and v >= BodyModel.STOPS_MPS:
		var from_s := s
		s += BodyModel.STEP_M
		# Armour on this stretch
		while next_plate < plates.size() and float(plates[next_plate][0]) <= s:
			var face: Array = plates[next_plate]
			next_plate += 1
			var item: Dictionary = face[1]
			var where := start + way * float(face[0])
			var was := v
			var met := MedArmor.meet(item, v, mass, float(bullet["bore_mm"]), float(bullet.get("hardness", 1.0)), face[2])
			v = met["speed"]
			armor.append({"name": item["name"], "stopped": met["stopped"], "glanced": met["glanced"], "behind_j": met["behind_j"], "part": _part_at(at, where), "at": where, "speed": was})
			if met["stopped"]:
				stopped_by = item["name"]
				break
			turns = 0.0 # it comes through yawing
		if v < BodyModel.STOPS_MPS:
			break
		var p := start + way * (from_s + BodyModel.STEP_M * 0.5)
		var capsule := _capsule_at(at, p)
		if capsule < 0:
			if not last.is_empty() and inside_part != "": # out through the skin
				v = maxf(0.0, v - SKIN_OUT_MPS)
				_layer(last, "skin", 0.5 * mass * (pow(v + SKIN_OUT_MPS, 2.0) - v * v))
				inside_part = ""
			continue
		var part := BodyModel.OF_CAPSULE[capsule]
		if not by_part.has(part):
			by_part[part] = {"part": part, "deposit_j": 0.0, "depth": 0.0, "bone": false, "cut": false, "vein": false, "organs": [], "struck": [], "layers": [], "exit": true}
			wounds.append(by_part[part])
		var w: Dictionary = by_part[part]
		last = w
		var before := v
		if inside_part == "": # in through the skin
			v = maxf(0.0, v - SKIN_IN_MPS)
			_layer(w, "skin", 0.5 * mass * (before * before - v * v))
		inside_part = part
		# What is here
		var layer := "muscle"
		var thick := 1.0
		for m in met_things:
			if float(m[0]) > s:
				break
			var thing: Dictionary = m[2]
			var within: bool = float(m[1]) >= from_s and not thing["shell"]
			if within:
				layer = thing["name"]
				if thing["kind"] == "lung":
					thick = LUNG_DENSITY
			if seen.has(thing):
				continue
			seen[thing] = true
			var owner: Dictionary = by_part.get(thing["part"], w)
			if not (thing["name"] in owner["struck"]):
				owner["struck"].append(thing["name"])
			match thing["kind"]:
				"bone", "spine":
					var was := v
					if thing["kind"] == "spine":
						_once(owner["organs"], "spine")
					if 0.5 * mass * v * v >= BodyModel.BREAKS_J:
						owner["bone"] = true
					var thin: bool = "rib" in thing["name"] or "blade" in thing["name"]
					v *= KEEPS_THIN if thin else BodyModel.BONE_KEEPS
					turns = 0.0
					_layer(owner, thing["name"], 0.5 * mass * (was * was - v * v))
				"artery": owner["cut"] = true
				"vein": owner["vein"] = true
				_: _once(owner["organs"], thing["kind"])
			if thing["kind"] in ["artery", "vein"]:
				_layer(owner, thing["name"], 0.0)
		var at_speed := v
		v *= exp(-share * thick * (BodyModel.YAWED if turned_m >= turns else 1.0) * BodyModel.STEP_M)
		turned_m += BodyModel.STEP_M * thick
		_layer(w, layer, 0.5 * mass * (at_speed * at_speed - v * v))
		w["deposit_j"] += 0.5 * mass * (before * before - v * v)
		w["depth"] += BodyModel.STEP_M
		came_out = start + way * s
	var out := v >= BodyModel.STOPS_MPS
	if not out and not wounds.is_empty() and stopped_by.is_empty():
		var end: Dictionary = wounds[-1]
		end["exit"] = false
		end["deposit_j"] += 0.5 * mass * v * v
	for w in wounds:
		var quiet: bool = not w["bone"] and not w["cut"] and not w["vein"] and (w["organs"] as Array).is_empty()
		w["type"] = "graze" if quiet and float(w["depth"]) <= GRAZE_M else ("through" if w["exit"] else "lodged")
	return {"wounds": wounds, "speed": v if out else 0.0, "exit": came_out, "armor": armor, "stopped_by": stopped_by}

static func _once(list: Array, what: String) -> void:
	if not (what in list):
		list.append(what)

## Adds to the energy left in a layer, joining a run of the same one.
static func _layer(w: Dictionary, name: String, joules: float) -> void:
	var layers: Array = w["layers"]
	if not layers.is_empty() and layers[-1]["name"] == name:
		layers[-1]["j"] += joules
	else:
		layers.append({"name": name, "j": joules})

static func _capsule_at(at: PackedVector3Array, p: Vector3) -> int:
	var best := -1
	var within := 0.0
	for i in range(HitBody.PARTS.size()):
		var c: Array = HitBody.PARTS[i]
		var spare := float(c[2]) - p.distance_to(Geometry3D.get_closest_point_to_segment(p, at[c[0]], at[c[1]] + Vector3(0.0, 0.001, 0.0)))
		if spare >= 0.0 and (best < 0 or spare / float(c[2]) > within):
			best = i
			within = spare / float(c[2])
	return best

## The part nearest a place, for a blow that reaches him through armour.
static func _part_at(at: PackedVector3Array, p: Vector3) -> String:
	var best := 0
	var near := INF
	for i in range(HitBody.PARTS.size()):
		var c: Array = HitBody.PARTS[i]
		var gap := p.distance_to(Geometry3D.get_closest_point_to_segment(p, at[c[0]], at[c[1]] + Vector3(0.0, 0.001, 0.0))) - float(c[2])
		if gap < near:
			near = gap
			best = i
	return BodyModel.OF_CAPSULE[best]
