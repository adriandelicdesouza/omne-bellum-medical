class_name ArmMeshes
extends RefCounted
## Where things are on the weapons in schemas/small_arms: sights, muzzle, hands, moving parts. The shapes
## themselves are WeaponModels, built by tools/weapons. Muzzles point along -Z, metres.

## sight: height of the sights over the origin. eye: how far the origin is from an aiming eye. port: where
## cases fly out. travel: how far the bolt or slide runs back. low: how far the shooting hand sits below
## WeaponMeshes.GRIP. holds: whether the bolt stays back on an empty magazine.
const FORM: Dictionary = {
	"assault_rifle": {"low": 0.012, "sight": 0.084, "eye": 0.36, "muzzle": Vector3(0, 0.018, -0.531), "port": Vector3(0.02, 0.022, 0.074), "travel": 0.062, "holds": true},
	"curved_rifle": {"low": 0.022, "sight": 0.066, "eye": 0.40, "muzzle": Vector3(0, 0.018, -0.497), "port": Vector3(0.02, 0.024, 0.055), "travel": 0.085, "holds": false},
	"heavy_curved_rifle": {"low": 0.022, "sight": 0.066, "eye": 0.40, "muzzle": Vector3(0, 0.018, -0.643), "port": Vector3(0.02, 0.024, 0.055), "travel": 0.085, "holds": false},
	"belt_gun": {"low": 0.020, "sight": 0.090, "eye": 0.36, "muzzle": Vector3(0, 0.018, -0.591), "port": Vector3(0.03, 0.020, 0.012), "travel": 0.05, "holds": false},
	"scoped_wood": {"low": 0.0, "sight": 0.092, "eye": 0.235, "muzzle": Vector3(0, 0.018, -0.680), "scope": Vector3(0, 0.092, 0.155), "lens": 0.0175, "port": Vector3(0.02, 0.030, 0.043), "travel": 0.075, "holds": true},
	"scoped_curved": {"low": 0.022, "sight": 0.096, "eye": 0.225, "muzzle": Vector3(0, 0.018, -0.756), "scope": Vector3(0, 0.096, 0.145), "lens": 0.0165, "port": Vector3(0.02, 0.024, 0.030), "travel": 0.09, "holds": true},
	"pistol": {"low": -0.042, "sight": 0.1013, "eye": 0.56, "muzzle": Vector3(0, 0.078, -0.011), "port": Vector3(0.01, 0.092, 0.12), "travel": 0.040, "holds": true},
	"pistol_small": {"low": -0.046, "sight": 0.1009, "eye": 0.56, "muzzle": Vector3(0, 0.080, 0.037), "port": Vector3(0.01, 0.094, 0.10), "travel": 0.034, "holds": true}
}
const SUPPORT: Dictionary = {
	"heavy_curved_rifle": Vector3(0, -0.023, -0.145), "scoped_wood": Vector3(0, -0.018, -0.20), "scoped_curved": Vector3(0, -0.015, -0.20),
	"pistol": Vector3(-0.020, -0.028, 0.150), "pistol_small": Vector3(-0.020, -0.026, 0.145)
}
## What a bipod's legs swing about.
const HINGE: Dictionary = {"belt_gun": Vector3(0, -0.018, -0.363), "heavy_curved_rifle": Vector3(0, -0.002, -0.546)}
static var _made: Dictionary = {}

static func support(model: String) -> Vector3:
	return SUPPORT[model] if SUPPORT.has(model) else WeaponMeshes.SUPPORT[model]

static func of(model: String) -> ArrayMesh:
	return WeaponModel.of(model).mesh()

## The bipod's place: 0 hanging open, 1 folded forward under the barrel with its legs together.
static func bipod(model: String, folded: float) -> Transform3D:
	var hinge: Vector3 = HINGE[model]
	var turn := Basis(Vector3.RIGHT, folded * deg_to_rad(88.0)) * Basis.from_scale(Vector3(lerpf(1.0, 0.16, folded), 1.0, 1.0))
	return Transform3D(turn, hinge - turn * hinge)

## The weapon as it is carried, with a bipod folded away.
static func carried(model: String) -> ArrayMesh:
	if not HINGE.has(model):
		return of(model)
	if not _made.has(model):
		var parts := WeaponModel.of(model)
		var st := SurfaceTool.new()
		for part in parts.parts:
			st.append_from(parts.parts[part], 0, bipod(model, 1.0) if part == "bipod" else Transform3D.IDENTITY)
		_made[model] = st.commit()
		_made[model].surface_set_material(0, WeaponModel.paint())
	return _made[model]

static func brass() -> ArrayMesh:
	return of("brass")

static func grenade(kind: String) -> ArrayMesh:
	return of(kind)
