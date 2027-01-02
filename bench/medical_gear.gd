class_name MedicalGear
extends RefCounted
## Procedural PBR materials (woven gauze, ribbed tactical nylon, occlusive chest seal, packed hemostatic
## gauze) and multi-part 3D attachments for bandages, tourniquets, chest seals, and wound packing.

static var _mats: Dictionary = {}

static func _make_weave_textures(kind: String) -> Array:
	const N := 128
	var alb := Image.create_empty(N, N, true, Image.FORMAT_RGBA8)
	var nrm := Image.create_empty(N, N, true, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	for y in range(N):
		for x in range(N):
			var u := float(x) / float(N)
			var v := float(y) / float(N)
			var nx := 0.0
			var ny := 0.0
			var c := Color.WHITE
			match kind:
				"tourniquet":
					# Ribbed tactical nylon webbing with central red/grey stitching stripe
					var rib := sin(u * TAU * 24.0) * 0.5 + 0.5
					var weft := sin(v * TAU * 12.0) * 0.5 + 0.5
					var grain := rng.randf_range(-0.03, 0.03)
					var lum := 0.07 + 0.04 * rib + 0.02 * weft + grain
					c = Color(lum, lum * 1.02, lum * 1.05)
					if absf(v - 0.5) < 0.06:
						c = c.lerp(Color(0.32, 0.08, 0.07), 0.55)
					nx = cos(u * TAU * 24.0) * 0.25
					ny = cos(v * TAU * 12.0) * 0.12
				"bandage":
					# Criss-cross woven cotton gauze with central blood soak
					var wx := sin(u * TAU * 20.0)
					var wy := sin(v * TAU * 20.0)
					var weave := (wx * wy) * 0.5 + 0.5
					var grain := rng.randf_range(-0.025, 0.025)
					c = Color(0.84, 0.81, 0.74).lerp(Color(0.70, 0.67, 0.60), weave * 0.35 + grain)
					var soak := 1.0 - smoothstep(0.12, 0.42, Vector2(u - 0.5, v - 0.5).length())
					c = c.lerp(Color(0.34, 0.03, 0.03), soak * 0.78)
					nx = cos(u * TAU * 20.0) * 0.18
					ny = cos(v * TAU * 20.0) * 0.18
				"pack":
					# Crinkled hemostatic gauze with heavy blood saturation
					var crinkle := sin(u * TAU * 9.0 + sin(v * TAU * 5.0) * 1.6) * 0.5 + 0.5
					var grain := rng.randf_range(-0.04, 0.04)
					c = Color(0.86, 0.82, 0.72).lerp(Color(0.42, 0.04, 0.04), clampf(0.35 + crinkle * 0.45 + grain, 0.0, 1.0))
					nx = cos(u * TAU * 9.0) * 0.28
					ny = sin(v * TAU * 7.0) * 0.28
				"seal":
					# Occlusive chest seal: olive/slate adhesive rim + circular medical port
					var d := Vector2(u - 0.5, v - 0.5).length()
					if d > 0.36:
						c = Color(0.32, 0.36, 0.30, 0.92)
					elif d > 0.16:
						c = Color(0.68, 0.72, 0.66, 0.88)
					else:
						c = Color(0.55, 0.12, 0.10, 0.95)
					nx = (u - 0.5) * 0.25 if d < 0.2 else 0.0
					ny = (v - 0.5) * 0.25 if d < 0.2 else 0.0
			alb.set_pixel(x, y, c)
			var nvec := Vector3(nx, ny, 1.0).normalized() * 0.5 + Vector3(0.5, 0.5, 0.5)
			nrm.set_pixel(x, y, Color(nvec.x, nvec.y, nvec.z))
	alb.generate_mipmaps()
	nrm.generate_mipmaps()
	return [ImageTexture.create_from_image(alb), ImageTexture.create_from_image(nrm)]

static func material(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var tex := _make_weave_textures(kind)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex[0]
	m.normal_enabled = true
	m.normal_texture = tex[1]
	m.normal_scale = 0.85
	m.roughness = 0.35 if kind == "seal" else 0.88
	if kind == "seal":
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mats[kind] = m
	return m

static func _metal_mat(col: Color) -> StandardMaterial3D:
	var key := "metal_" + col.to_html()
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.75
	m.roughness = 0.35
	_mats[key] = m
	return m

## Builds a multi-part 3D medical attachment (bandage, tourniquet, seal, or pack) centered at origin.
static func build_attachment(kind: String, thick: float, wide: float, radial_out: Vector3) -> Node3D:
	var root := Node3D.new()
	var out_dir := radial_out.normalized() if radial_out.length() > 0.01 else Vector3.FORWARD

	if kind == "seal":
		var patch := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.056
		disc.bottom_radius = 0.058
		disc.height = 0.004
		disc.radial_segments = 24
		patch.mesh = disc
		patch.material_override = material("seal")
		root.add_child(patch)
		var valve := MeshInstance3D.new()
		var port := CylinderMesh.new()
		port.top_radius = 0.014
		port.bottom_radius = 0.018
		port.height = 0.009
		port.radial_segments = 16
		valve.mesh = port
		valve.position = Vector3(0.0, 0.005, 0.0)
		valve.material_override = _metal_mat(Color(0.22, 0.24, 0.22))
		root.add_child(valve)
		return root

	if kind == "pack":
		var wad := MeshInstance3D.new()
		var lump := SphereMesh.new()
		lump.radius = 0.026
		lump.height = 0.036
		lump.radial_segments = 16
		lump.rings = 10
		wad.mesh = lump
		wad.scale = Vector3(1.1, 0.65, 1.1)
		wad.material_override = material("pack")
		root.add_child(wad)
		return root

	# Bandage or Tourniquet wrapping around the limb/trunk
	var ring := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.top_radius = thick
	shape.bottom_radius = thick * 1.01
	shape.height = wide
	shape.radial_segments = 28
	ring.mesh = shape
	ring.material_override = material(kind)
	root.add_child(ring)

	if kind == "tourniquet":
		var side_basis := Basis.looking_at(out_dir, Vector3.UP) if absf(out_dir.y) < 0.9 else Basis.IDENTITY
		# Retention buckle
		var buckle := MeshInstance3D.new()
		var b_mesh := BoxMesh.new()
		b_mesh.size = Vector3(0.028, wide * 1.18, 0.012)
		buckle.mesh = b_mesh
		buckle.position = out_dir * (thick + 0.004)
		buckle.basis = side_basis
		buckle.material_override = _metal_mat(Color(0.14, 0.14, 0.15))
		root.add_child(buckle)
		# Windlass rod
		var rod := MeshInstance3D.new()
		var r_mesh := CylinderMesh.new()
		r_mesh.top_radius = 0.0055
		r_mesh.bottom_radius = 0.0055
		r_mesh.height = 0.105
		r_mesh.radial_segments = 12
		rod.mesh = r_mesh
		rod.position = out_dir * (thick + 0.013)
		rod.basis = side_basis * Basis(Vector3.FORWARD, PI * 0.42)
		rod.material_override = _metal_mat(Color(0.28, 0.30, 0.33))
		root.add_child(rod)
		# Time strap (pale Velcro tab)
		var tab := MeshInstance3D.new()
		var t_mesh := BoxMesh.new()
		t_mesh.size = Vector3(0.018, wide * 0.65, 0.006)
		tab.mesh = t_mesh
		tab.position = out_dir * (thick + 0.019)
		tab.basis = side_basis
		var t_mat := StandardMaterial3D.new()
		t_mat.albedo_color = Color(0.76, 0.74, 0.68)
		t_mat.roughness = 0.9
		tab.material_override = t_mat
		root.add_child(tab)
	elif kind == "bandage":
		# Overlapping wrap tail / knot on the outer side
		var tail := MeshInstance3D.new()
		var t_mesh := BoxMesh.new()
		t_mesh.size = Vector3(0.024, wide * 0.55, 0.010)
		tail.mesh = t_mesh
		tail.position = out_dir * (thick + 0.003)
		tail.basis = Basis.looking_at(out_dir, Vector3.UP) if absf(out_dir.y) < 0.9 else Basis.IDENTITY
		tail.material_override = material("bandage")
		root.add_child(tail)

	return root
