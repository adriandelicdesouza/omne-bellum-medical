class_name WeaponMeshes
extends RefCounted
## Small arms by the shape an era pack names (D8). The muzzle points along -Z and the bore runs near
## y = 0.018. All but the machine guns of 1944, which are put together here, are WeaponModels. SIGHT_M is the height of the line through both sights, where
## the player's eye goes.

const SIGHT_M: Dictionary = {"bolt_rifle": 0.056, "machine_gun": 0.074, "assault_rifle": 0.084, "curved_rifle": 0.066, "belt_gun": 0.090}
## Where the hands go: the wrist of the grip, and the underside of the fore-end.
const GRIP: Vector3 = Vector3(0.0, -0.050, 0.165)
const SUPPORT: Dictionary = {
	"bolt_rifle": Vector3(0, -0.010, -0.185), "machine_gun": Vector3(0, -0.035, -0.17), "assault_rifle": Vector3(0, -0.009, -0.17),
	"curved_rifle": Vector3(0, -0.021, -0.135), "belt_gun": Vector3(0, -0.032, -0.185)
}
const WOOD := Color(0.130, 0.070, 0.034, 0.58)

static func of(model: String, friendly: bool) -> ArrayMesh:
	if model != "machine_gun":
		return WeaponModel.of(model).mesh()
	var k := MeshKit.new()
	if friendly:
		_magazine_gun(k)
	else:
		_jacketed_gun(k)
	return k.commit()

static func _blued() -> Color:
	return MeshKit.shade(MeshKit.STEEL, 0.55)

## Post between two ears at the front, ring at the back.
static func _sights(k: MeshKit, height: float, front_z: float, rear_z: float, foot: float) -> void:
	k.box(Vector3(0, height - foot * 0.5, front_z), Vector3(0.0035, foot, 0.008), MeshKit.DARK)
	for side in [-1.0, 1.0]:
		k.box(Vector3(side * 0.010, height - foot * 0.5 + 0.004, front_z), Vector3(0.002, foot + 0.004, 0.012), MeshKit.DARK)
	k.box(Vector3(0, height - 0.018, rear_z), Vector3(0.012, 0.016, 0.010), MeshKit.DARK)
	for i in range(14):
		var a := Vector2.from_angle(TAU * i / 14.0) * 0.0095
		var b := Vector2.from_angle(TAU * (i + 1) / 14.0) * 0.0095
		k.tube(Vector3(a.x, height + a.y, rear_z), Vector3(b.x, height + b.y, rear_z), 0.0018, 0.0018, MeshKit.DARK, 5)

## Post in a hood at the front, open notch at the back.
static func _notch(k: MeshKit, height: float, front_z: float, rear_z: float) -> void:
	k.box(Vector3(0, height - 0.012, front_z), Vector3(0.0035, 0.024, 0.006), MeshKit.DARK)
	for side in [-1.0, 1.0]:
		k.box(Vector3(side * 0.010, height - 0.008, front_z), Vector3(0.002, 0.026, 0.010), MeshKit.DARK)
		k.box(Vector3(side * 0.0065, height - 0.007, rear_z), Vector3(0.0080, 0.014, 0.005), MeshKit.DARK)
	k.box(Vector3(0, height - 0.018, rear_z), Vector3(0.021, 0.012, 0.006), MeshKit.DARK)

static func _bipod(k: MeshKit, z: float, y: float) -> void:
	k.tube(Vector3(0, y, z - 0.015), Vector3(0, y, z + 0.015), 0.019, 0.019, _blued(), 12)
	for side in [-1.0, 1.0]:
		k.tube(Vector3(side * 0.010, y - 0.012, z), Vector3(side * 0.115, -0.250, z - 0.035), 0.0065, 0.0055, _blued(), 8)
		k.block(Vector3(side * 0.118, -0.258, z - 0.036), Vector3(0.030, 0.010, 0.045), _blued(), 0.003)

static func _pistol_grip(k: MeshKit, z: float, color: Color) -> void:
	k.plate([Vector2(z - 0.022, -0.035), Vector2(z + 0.026, -0.035), Vector2(z + 0.052, -0.135), Vector2(z + 0.008, -0.140)], 0.030, color, 0.007)
	# Trigger guard and trigger
	k.tube(Vector3(0, -0.040, z - 0.090), Vector3(0, -0.072, z - 0.078), 0.003, 0.003, _blued(), 6)
	k.tube(Vector3(0, -0.072, z - 0.078), Vector3(0, -0.074, z - 0.016), 0.003, 0.003, _blued(), 6)
	k.tube(Vector3(0, -0.038, z - 0.048), Vector3(0, -0.062, z - 0.054), 0.003, 0.002, MeshKit.STEEL, 6)

## A light machine gun fed by a box magazine from below, wooden butt and fore-end.
static func _magazine_gun(k: MeshKit) -> void:
	var height: float = SIGHT_M["machine_gun"]
	var steel := _blued()
	k.plate([Vector2(0.175, 0.026), Vector2(0.235, 0.020), Vector2(0.455, 0.004), Vector2(0.462, -0.128), Vector2(0.290, -0.062), Vector2(0.205, -0.044), Vector2(0.175, -0.036)], 0.042, WOOD, 0.010)
	k.block(Vector3(0, -0.062, 0.465), Vector3(0.040, 0.128, 0.010), MeshKit.STEEL, 0.003)
	k.plate([Vector2(0.185, 0.046), Vector2(0.185, -0.036), Vector2(-0.120, -0.036), Vector2(-0.120, 0.030), Vector2(-0.080, 0.046)], 0.046, steel, 0.006)
	for z in [-0.09, 0.045, 0.165]: # rivets and pins
		k.tube(Vector3(-0.0245, -0.014, z), Vector3(0.0245, -0.014, z), 0.0045, 0.0045, MeshKit.STEEL, 8)
	k.plate([Vector2(-0.030, -0.034), Vector2(0.045, -0.034), Vector2(0.040, -0.175), Vector2(-0.035, -0.170)], 0.026, MeshKit.shade(MeshKit.STEEL, 0.8), 0.003)
	for y in [-0.075, -0.115, -0.150]:
		k.block(Vector3(0, y, 0.004), Vector3(0.029, 0.006, 0.066), steel, 0.001)
	_pistol_grip(k, 0.145, WOOD)
	k.plate([Vector2(-0.120, 0.004), Vector2(-0.120, -0.040), Vector2(-0.345, -0.032), Vector2(-0.355, 0.004)], 0.050, WOOD, 0.012)
	k.tube(Vector3(0, 0.012, -0.115), Vector3(0, 0.012, -0.420), 0.0150, 0.0120, steel, 14)
	k.tube(Vector3(0, 0.012, -0.420), Vector3(0, 0.012, -0.690), 0.0115, 0.0100, steel, 14)
	k.tube(Vector3(0, 0.012, -0.690), Vector3(0, 0.012, -0.755), 0.0140, 0.0140, MeshKit.DARK, 12)
	k.tube(Vector3(0, -0.012, -0.345), Vector3(0, -0.012, -0.560), 0.0085, 0.0085, steel, 10)
	k.block(Vector3(0, 0.000, -0.560), Vector3(0.022, 0.046, 0.026), steel, 0.004)
	k.tube(Vector3(-0.022, 0.016, 0.02), Vector3(-0.046, 0.016, 0.02), 0.005, 0.006, MeshKit.STEEL, 9) # cocking handle
	_bipod(k, -0.610, 0.006)
	k.block(Vector3(0, 0.030, -0.665), Vector3(0.014, 0.028, 0.022), steel, 0.003)
	k.block(Vector3(0, 0.050, 0.110), Vector3(0.024, 0.014, 0.050), steel, 0.003)
	_sights(k, height, -0.665, 0.115, 0.034)

## A belt-fed gun in a slotted steel jacket, with a drum on its left side.
static func _jacketed_gun(k: MeshKit) -> void:
	var height: float = SIGHT_M["machine_gun"]
	var steel := MeshKit.shade(MeshKit.STEEL, 0.75)
	k.plate([Vector2(0.205, 0.024), Vector2(0.420, 0.036), Vector2(0.455, 0.030), Vector2(0.450, -0.110), Vector2(0.405, -0.095), Vector2(0.330, -0.030), Vector2(0.205, -0.030)], 0.040, Color(0.120, 0.052, 0.030, 0.45), 0.010)
	k.plate([Vector2(0.215, 0.040), Vector2(0.215, -0.034), Vector2(-0.120, -0.034), Vector2(-0.120, 0.034)], 0.052, steel, 0.007)
	k.plate([Vector2(0.115, 0.058), Vector2(0.125, 0.036), Vector2(-0.110, 0.036), Vector2(-0.100, 0.058)], 0.062, MeshKit.shade(steel, 1.15), 0.006) # feed cover
	_pistol_grip(k, 0.145, Color(0.060, 0.030, 0.022, 0.5))
	k.tube(Vector3(0.026, 0.0, 0.055), Vector3(0.056, 0.0, 0.055), 0.006, 0.006, MeshKit.STEEL, 9)
	# Jacket: a square tube with a row of cooling slots showing the barrel
	var from := -0.120
	var to := -0.610
	for side in [-1.0, 1.0]:
		k.block(Vector3(side * 0.018, 0.036, (from + to) * 0.5), Vector3(0.012, 0.010, from - to), steel, 0.003)
		k.block(Vector3(side * 0.018, -0.012, (from + to) * 0.5), Vector3(0.012, 0.010, from - to), steel, 0.003)
		for i in range(8):
			k.block(Vector3(side * 0.0225, 0.012, from - 0.006 - i * 0.0683), Vector3(0.004, 0.042, 0.022), steel, 0.001)
	k.block(Vector3(0, 0.0405, (from + to) * 0.5), Vector3(0.030, 0.003, from - to), steel, 0.001)
	k.block(Vector3(0, -0.0165, (from + to) * 0.5), Vector3(0.030, 0.003, from - to), steel, 0.001)
	k.tube(Vector3(0, 0.012, from), Vector3(0, 0.012, to), 0.0125, 0.0110, MeshKit.DARK, 12)
	k.tube(Vector3(0, 0.012, to), Vector3(0, 0.012, to - 0.045), 0.0210, 0.0210, steel, 14)
	k.tube(Vector3(0, 0.012, to - 0.045), Vector3(0, 0.012, to - 0.125), 0.0125, 0.0215, steel, 14)
	# Drum and the belt coming out of it
	k.tube(Vector3(-0.034, -0.040, 0.010), Vector3(-0.125, -0.040, 0.010), 0.066, 0.066, MeshKit.shade(MeshKit.STEEL, 1.3), 20)
	k.tube(Vector3(-0.125, -0.040, 0.010), Vector3(-0.129, -0.040, 0.010), 0.050, 0.046, steel, 18)
	k.block(Vector3(-0.080, 0.030, 0.010), Vector3(0.050, 0.010, 0.026), MeshKit.STEEL, 0.002)
	for i in range(5):
		k.tube(Vector3(-0.036 - i * 0.013, 0.034 - i * 0.004, 0.034), Vector3(-0.036 - i * 0.013, 0.034 - i * 0.004, -0.030), 0.0050, 0.0030, MeshKit.BRASS, 7)
	_bipod(k, -0.560, 0.004)
	_notch(k, height, -0.585, -0.095)
