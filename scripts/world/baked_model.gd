class_name BakedModel
extends Resource
## A downloaded model after the standardisation pass in tools/bake_models.gd (D15): metres, -Z forward,
## muted paint, one shared material. It is plain vertex data, so it loads the same with or without a
## screen. Vertices painted with a named slot take their colour from the era pack when a mesh is made.

## Part name -> {verts, normals, colors, slots, pivot} and, for a body, {bones, weights}. Vertices are
## relative to the pivot. A slot of 0 keeps the baked colour; otherwise the colour is a shade of it.
@export var parts: Dictionary = {}
@export var slots: PackedStringArray = ["fixed"]
## For a body: names, parents and resting places of its joints, all turned like the world.
@export var bones: PackedStringArray = []
@export var parents: PackedInt32Array = []
@export var joints: PackedVector3Array = []

static var _loaded: Dictionary = {}

static func of(model: String) -> BakedModel:
	if not _loaded.has(model):
		_loaded[model] = load("res://assets/models/%s.res" % model)
	return _loaded[model]

func pivot(part: String) -> Vector3:
	return parts[part]["pivot"]

## Adds one part to a kit, painted. `paints` maps slot names to colours (alpha is roughness); a slot
## that maps to null is left out altogether. A colour for "fixed" tints the paint baked into the model.
func add_to(kit: MeshKit, part: String, paints: Dictionary = {}) -> void:
	var p: Dictionary = parts[part]
	var verts: PackedVector3Array = p["verts"]
	var normals: PackedVector3Array = p["normals"]
	var colors: PackedColorArray = p["colors"]
	var marks: PackedByteArray = p["slots"]
	var table: Array = []
	var skipped := false
	for name in slots:
		table.append(paints.get(name, Color.WHITE if name == "fixed" else Color(0.2, 0.2, 0.2, 0.8)))
		skipped = skipped or table.back() == null
	var skinned: bool = p.has("bones")
	for i in range(0, verts.size(), 3):
		if skipped and table[marks[i]] == null:
			continue
		for k in range(i, i + 3):
			var c := colors[k]
			if marks[k] > 0 or paints.has("fixed"):
				var paint: Color = table[marks[k]]
				c = Color(paint.r * c.r, paint.g * c.g, paint.b * c.b, paint.a if marks[k] > 0 else c.a)
			kit.vertex(verts[k], normals[k], c)
			if skinned:
				kit.bind(p["bones"].slice(k * 4, k * 4 + 4), p["weights"].slice(k * 4, k * 4 + 4))
