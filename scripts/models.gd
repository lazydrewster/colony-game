extends RefCounted
## Procedural model helpers: primitive meshes with shared toon materials, merged multi-part
## meshes (trees, rocks), and the painterly foliage, bark and grass materials.

static var _mats := {}
static var _meshes := {}
static var _noise: NoiseTexture2D
static var _foliage: ShaderMaterial
static var _vc_mat: StandardMaterial3D


static func mat(c: Color, toon := true) -> StandardMaterial3D:
	var key := c.to_html() + str(toon)
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	if toon:
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_mats[key] = m
	return m


static func part(mesh: Mesh, c: Color, pos := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat(c)
	mi.position = pos
	mi.visibility_range_end = 260.0
	if parent:
		parent.add_child(mi)
	return mi


static func _cached(key: String, make: Callable) -> Mesh:
	if not _meshes.has(key):
		_meshes[key] = make.call()
	return _meshes[key]


static func cyl(top: float, bottom: float, h: float, seg := 8) -> Mesh:
	return _cached("c%s_%s_%s_%d" % [top, bottom, h, seg], func():
		var m := CylinderMesh.new()
		m.top_radius = top
		m.bottom_radius = bottom
		m.height = h
		m.radial_segments = seg
		m.rings = 1
		return m)


static func sphere(r: float, seg := 10) -> Mesh:
	return _cached("s%s_%d" % [r, seg], func():
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = seg
		m.rings = maxi(3, seg / 2)
		return m)


static func box(s: Vector3) -> Mesh:
	return _cached("b%s" % s, func():
		var m := BoxMesh.new()
		m.size = s
		return m)


static func capsule(r: float, h: float) -> Mesh:
	return _cached("k%s_%s" % [r, h], func():
		var m := CapsuleMesh.new()
		m.radius = r
		m.height = h
		m.radial_segments = 10
		m.rings = 3
		return m)


static func prism(w: float, h: float, d: float) -> Mesh:
	return _cached("p%s_%s_%s" % [w, h, d], func():
		var m := PrismMesh.new()
		m.size = Vector3(w, h, d)
		return m)


# ------------------------------------------------------------------ shared textures and materials

static func noise_tex() -> NoiseTexture2D:
	if _noise == null:
		_noise = NoiseTexture2D.new()
		var n := FastNoiseLite.new()
		n.frequency = 0.03
		n.fractal_octaves = 3
		_noise.noise = n
		_noise.seamless = true
		_noise.width = 256
		_noise.height = 256
	return _noise


static func vertex_color_mat() -> StandardMaterial3D:
	if _vc_mat == null:
		_vc_mat = StandardMaterial3D.new()
		_vc_mat.vertex_color_use_as_albedo = true
		_vc_mat.vertex_color_is_srgb = true
		_vc_mat.roughness = 1.0
		_vc_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		_vc_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return _vc_mat


static func foliage_mat() -> ShaderMaterial:
	if _foliage == null:
		_foliage = ShaderMaterial.new()
		_foliage.shader = load("res://shaders/foliage.gdshader")
		_foliage.set_shader_parameter("noise", noise_tex())
	return _foliage


# ------------------------------------------------------------------ merged meshes

static func merge(parts: Array) -> ArrayMesh:
	## parts: [mesh, Transform3D, Color, slot] where slot 0 uses vertex colours and slot 1 the foliage shader.
	var by_slot := {}
	for p in parts:
		var slot: int = p[3]
		if not by_slot.has(slot):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			by_slot[slot] = st
		var stp: SurfaceTool = by_slot[slot]
		var src: Mesh = p[0]
		var arr := src.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var xf: Transform3D = p[1]
		var col: Color = p[2]
		var basis := xf.basis.inverse().transposed()
		var order := idx if idx.size() > 0 else PackedInt32Array(range(verts.size()))
		for i in order:
			stp.set_color(col)
			stp.set_normal((basis * norms[i]).normalized())
			stp.add_vertex(xf * verts[i])
	var mesh := ArrayMesh.new()
	for slot in [0, 1]:
		if by_slot.has(slot):
			var st: SurfaceTool = by_slot[slot]
			st.commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, vertex_color_mat() if slot == 0 else foliage_mat())
	return mesh


static func xf(pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> Transform3D:
	return Transform3D(Basis.from_euler(rot).scaled(scl), pos)


static func tree_mesh(pine: bool, variant: int) -> ArrayMesh:
	return _cached("tree%s_%d" % [pine, variant], func():
		var r := RandomNumberGenerator.new()
		r.seed = variant * 7919 + (1 if pine else 2)
		var parts := []
		var bark := Color(0.34, 0.24, 0.17).lerp(Color(0.42, 0.33, 0.25), r.randf())
		if pine:
			var h := r.randf_range(4.5, 6.5)
			parts.append([cyl(0.09, 0.2, h * 0.75, 7), xf(Vector3(0, h * 0.37, 0)), bark, 0])
			var green := Color.from_hsv(r.randf_range(0.3, 0.36), r.randf_range(0.45, 0.6), r.randf_range(0.28, 0.4))
			var tiers := r.randi_range(4, 6)
			for i in tiers:
				var f := float(i) / tiers
				var rad := lerpf(1.7, 0.35, f) * r.randf_range(0.9, 1.1)
				var y := 1.4 + f * (h - 1.2)
				# each tier is a few offset cones so the skirt looks ragged rather than turned
				for k in 3:
					var a := r.randf() * TAU
					var off := Vector3(cos(a), 0, sin(a)) * rad * 0.12
					var c := green.lightened(r.randf_range(-0.05, 0.12) + f * 0.08)
					parts.append([cyl(0.0, rad, rad * 1.3, 9), xf(Vector3(0, y + k * 0.12, 0) + off, Vector3(r.randf_range(-0.1, 0.1), a, r.randf_range(-0.1, 0.1))), c, 1])
		else:
			var h := r.randf_range(2.4, 3.2)
			parts.append([cyl(0.14, 0.27, h, 8), xf(Vector3(0, h * 0.5, 0)), bark, 0])
			for b in 3:
				var a := TAU * b / 3.0 + r.randf()
				parts.append([cyl(0.05, 0.1, 1.4, 6), xf(Vector3(cos(a) * 0.35, h + 0.3, sin(a) * 0.35), Vector3(cos(a) * 0.7, 0, -sin(a) * 0.7) * -1.0), bark, 0])
			var green := Color.from_hsv(r.randf_range(0.22, 0.3), r.randf_range(0.5, 0.7), r.randf_range(0.26, 0.38))
			var clumps := r.randi_range(15, 20)
			for i in clumps:
				var a := r.randf() * TAU
				var d := sqrt(r.randf()) * 1.6
				var y := h + 0.5 + r.randf_range(0.0, 2.0) - d * 0.35
				var s := r.randf_range(0.5, 0.8)
				var c := green.lightened(r.randf_range(-0.06, 0.1) + (y - h) * 0.03)
				parts.append([sphere(1.0, 7), xf(Vector3(cos(a) * d, y, sin(a) * d), Vector3(r.randf(), r.randf(), 0), Vector3(s, s * 0.75, s)), c, 1])
		return merge(parts))


static func birch_mesh(variant: int) -> ArrayMesh:
	## Birch: a slim white trunk with dark marks and a light, airy crown.
	return _cached("birch_%d" % variant, func():
		var r := RandomNumberGenerator.new()
		r.seed = variant * 104729 + 3
		var parts := []
		var h := r.randf_range(3.6, 4.6)
		parts.append([cyl(0.08, 0.15, h, 7), xf(Vector3(0, h * 0.5, 0)), Color(0.9, 0.88, 0.82), 0])
		for k in 6:
			var y := r.randf_range(0.4, h - 0.3)
			parts.append([box(Vector3(0.2, 0.05, 0.2)), xf(Vector3(0, y, 0), Vector3(0, r.randf() * TAU, 0)), Color(0.18, 0.16, 0.14), 0])
		var green := Color.from_hsv(r.randf_range(0.18, 0.24), r.randf_range(0.45, 0.6), r.randf_range(0.42, 0.55))
		for i in r.randi_range(10, 14):
			var a := r.randf() * TAU
			var d := sqrt(r.randf()) * 1.0
			var y := h - 0.4 + r.randf_range(0.0, 2.2) - d * 0.4
			var s := r.randf_range(0.4, 0.6)
			parts.append([sphere(1.0, 7), xf(Vector3(cos(a) * d, y, sin(a) * d), Vector3(r.randf(), r.randf(), 0), Vector3(s, s * 0.9, s)), green.lightened(r.randf_range(-0.05, 0.12)), 1])
		return merge(parts))


static func rock_mesh(variant: int) -> ArrayMesh:
	return _cached("rock%d" % variant, func():
		var r := RandomNumberGenerator.new()
		r.seed = variant * 104729
		var src: SphereMesh = SphereMesh.new()
		src.radial_segments = 9
		src.rings = 5
		var arr := src.get_mesh_arrays()
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n := FastNoiseLite.new()
		n.seed = variant
		n.frequency = 1.3
		# jitter by position, so seams on the sphere stay closed
		for i in verts.size():
			var v := verts[i]
			verts[i] = v * (1.0 + n.get_noise_3dv(v * 1.0) * 0.35)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var base := Color(0.52, 0.5, 0.47).lerp(Color(0.6, 0.56, 0.5), r.randf())
		for i in idx:
			var v := verts[i]
			st.set_color(base.darkened(clampf(-v.y * 0.25, 0.0, 0.3)).lerp(Color(0.38, 0.45, 0.3), clampf(v.y * 1.4 - 0.6, 0.0, 0.5)))
			st.add_vertex(v)
		st.generate_normals()
		var m := st.commit()
		m.surface_set_material(0, vertex_color_mat())
		return m)


static func grass_tuft() -> ArrayMesh:
	return _cached("grass", func():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var r := RandomNumberGenerator.new()
		r.seed = 5
		for b in 7:
			var a := r.randf() * TAU
			var lean := Vector3(cos(a), 0, sin(a)) * r.randf_range(0.05, 0.25)
			var root := Vector3(r.randf_range(-0.15, 0.15), 0, r.randf_range(-0.15, 0.15))
			var side := Vector3(-sin(a), 0, cos(a)) * 0.04
			var h := r.randf_range(0.22, 0.42)
			st.set_uv(Vector2(0, 0))
			st.add_vertex(root - side)
			st.set_uv(Vector2(1, 0))
			st.add_vertex(root + side)
			st.set_uv(Vector2(0.5, 1))
			st.add_vertex(root + lean + Vector3(0, h, 0))
		st.generate_normals()
		return st.commit())
