class_name MedCasualty
extends RefCounted
## One wounded man's record. The host feeds it what hit him and reads back his wounds. It knows nothing
## about the game around it. Bleeding and treatment are later steps (SPEC.md, M1 and M2).

var wounds: Array[Dictionary] = [] ## {part, deposit_j, depth, bone, cut, organs, exit}

## Takes one bullet's path, as BodyModel.through returns it in "wounds": one entry for each part crossed.
func add_path(path: Array) -> void:
	for w in path:
		wounds.append((w as Dictionary).duplicate(true))

func clear() -> void:
	wounds.clear()

## Every organ, bone or vessel any wound reached, as "kind:part".
func struck() -> Dictionary:
	var out: Dictionary = {}
	for w in wounds:
		for o in w["organs"]:
			out["%s:%s" % [o, w["part"]]] = true
		if w["bone"]:
			out["bone:%s" % w["part"]] = true
		if w["cut"]:
			out["artery:%s" % w["part"]] = true
	return out

## The wounds in plain words, one line each. `names` turns a part id into what it is called.
func describe(names: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = []
	for w in wounds:
		var found: PackedStringArray = []
		if w["bone"]:
			found.append("bone broken")
		if w["cut"]:
			found.append("artery cut")
		for o in w["organs"]:
			if not ("%s hit" % o) in found:
				found.append("%s hit" % o)
		found.append("went through" if w["exit"] else "stayed in")
		var part: String = names.get(w["part"], w["part"])
		lines.append("%s: %s" % [part.capitalize(), ", ".join(found)])
	return lines
