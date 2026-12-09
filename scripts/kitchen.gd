extends Node3D
# The kitchen. World scale is about 2.4 units per real metre, so a fly feels tiny.

var breakables: Array[Node3D] = []
var food_spots: Array = []      # [position, name]
var _mats := {}
var env: Environment
var sun: DirectionalLight3D
var lamps: Array[OmniLight3D] = []


func _ready() -> void:
	_lights()
	_room()
	_counter_run()
	_fridge()
	_table_and_chairs()
	_shelf_and_bin()
	_decor()


# ---------- materials and shapes ----------

func mat(c: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var key := "%s/%.2f/%.2f" % [c.to_html(), rough, metal]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic = metal
		if c.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mats[key] = m
	return _mats[key]


func tex(name_: String, tiles_per_unit: float, rough := 0.6) -> StandardMaterial3D:
	var key := "%s/%.2f" % [name_, tiles_per_unit]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://textures/%s.png" % name_)
		m.roughness = rough
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * tiles_per_unit
		_mats[key] = m
	return _mats[key]


func _dim(material: StandardMaterial3D, level: float) -> StandardMaterial3D:
	material.albedo_color = Color(level, level, level)
	return material


# A box with chamfered edges: edges catch light, which reads far more real than a plain cube.
func rounded_mesh(size: Vector3, r: float) -> ArrayMesh:
	var h := size * 0.5
	r = clampf(r, 0.002, minf(h.x, minf(h.y, h.z)) * 0.9)
	var inner := h - Vector3.ONE * r
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 7
	for axis in 3:
		for side in [-1.0, 1.0]:
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			var coords := func(half: float, core: float) -> Array:
				return [-half, -core - (half - core) * 0.6, -core, 0.0, core, core + (half - core) * 0.6, half]
			var us: Array = coords.call(h[u], inner[u])
			var vs: Array = coords.call(h[v], inner[v])
			for i in n - 1:
				for j in n - 1:
					var quad := []
					for pair in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
						var p := Vector3.ZERO
						p[axis] = side * h[axis]
						p[u] = us[pair[0]]
						p[v] = vs[pair[1]]
						var core := p.clamp(-inner, inner)
						var normal := (p - core).normalized()
						quad.append([core + normal * r, normal])
					var order := [0, 1, 2, 0, 2, 3] if side < 0 else [0, 2, 1, 0, 3, 2]
					for k in order:
						st.set_normal(quad[k][1])
						st.add_vertex(quad[k][0])
	return st.commit()


func part(mesh: Mesh, pos: Vector3, material: Material, parent: Node = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.material_override = material
	(parent if parent else self).add_child(node)
	return node


func rbox(pos: Vector3, size: Vector3, material: Material, r := 0.04, parent: Node = null) -> MeshInstance3D:
	return part(rounded_mesh(size, r), pos, material, parent)


func solid(pos: Vector3, size: Vector3, material: Material, r := 0.04) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	add_child(body)
	if material:
		rbox(Vector3.ZERO, size, material, r, body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	return body


func cyl(pos: Vector3, radius: float, height: float, material: Material, parent: Node = null, top := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0 else top
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 1
	return part(mesh, pos, material, parent)


func ball(pos: Vector3, radius: float, material: Material, parent: Node = null) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 20
	mesh.rings = 10
	return part(mesh, pos, material, parent)


func ring(pos: Vector3, inner: float, outer: float, material: Material, parent: Node = null) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	return part(mesh, pos, material, parent)


# ---------- room ----------

func _lights() -> void:
	var world_env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.72, 0.92)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.85, 0.86, 0.95)
	e.ambient_light_energy = 0.34
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 0.9
	env = e
	world_env.environment = e
	add_child(world_env)
	# afternoon sun through the room (ceiling casts no shadow so it can get in)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 28, 0)
	sun.light_color = Color(1.0, 0.93, 0.8)
	sun.light_energy = 0.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)
	for spec in [[Vector3(0, 5.6, -0.5), Color(1.0, 0.85, 0.6), 0.6, 8.0], [Vector3(-4, 6.8, -3.5), Color(1.0, 0.95, 0.85), 0.25, 8.0]]:
		var lamp := OmniLight3D.new()
		lamp.position = spec[0]
		lamp.light_color = spec[1]
		lamp.light_energy = spec[2]
		lamp.omni_range = spec[3]
		add_child(lamp)
		lamps.append(lamp)


func _room() -> void:
	solid(Vector3(0, -0.5, 0), Vector3(16, 1, 12), tex("floor", 0.28, 0.35), 0.0)
	var wall := tex("wall", 0.25, 0.9)
	solid(Vector3(0, 4, -6.25), Vector3(16, 8, 0.5), wall, 0.0)
	solid(Vector3(0, 4, 6.25), Vector3(16, 8, 0.5), wall, 0.0)
	solid(Vector3(-8.25, 4, 0), Vector3(0.5, 8, 12), wall, 0.0)
	solid(Vector3(8.25, 4, 0), Vector3(0.5, 8, 12), wall, 0.0)
	var ceiling := solid(Vector3(0, 8.25, 0), Vector3(16, 0.5, 12), mat(Color(0.95, 0.94, 0.9), 0.9), 0.0)
	(ceiling.get_child(0) as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var skirt := mat(Color(0.93, 0.9, 0.84), 0.5)
	for z in [-5.97, 5.97]:
		rbox(Vector3(0, 0.14, z), Vector3(16, 0.28, 0.08), skirt)
	for x in [-7.97, 7.97]:
		rbox(Vector3(x, 0.14, 0), Vector3(0.08, 0.28, 12), skirt)


func _counter_run() -> void:
	var cabinet := mat(Color(0.2, 0.36, 0.44), 0.4)
	var door := mat(Color(0.24, 0.43, 0.52), 0.35)
	var steel := mat(Color(0.78, 0.8, 0.82), 0.25, 0.85)
	var black := mat(Color(0.05, 0.05, 0.06), 0.15, 0.3)
	rbox(Vector3(0.9, 3.0, -5.97), Vector3(8.2, 1.7, 0.08), tex("tiles", 0.7, 0.15), 0.01)
	rbox(Vector3(-5.5, 3.0, -5.97), Vector3(4.6, 1.7, 0.08), tex("tiles", 0.7, 0.15), 0.01)
	solid(Vector3(-2.5, 1.0, -5.25), Vector3(11.0, 2.0, 1.5), cabinet)
	solid(Vector3(-2.5, 2.08, -5.2), Vector3(11.1, 0.16, 1.62), _dim(tex("marble", 0.45, 0.15), 0.78))
	for i in 8:
		var x := -7.3 + i * 1.375
		if absf(x - 0.35) < 0.8:
			continue
		rbox(Vector3(x, 0.85, -4.48), Vector3(1.28, 1.35, 0.07), door)
		rbox(Vector3(x, 1.72, -4.48), Vector3(1.28, 0.3, 0.07), door)
		rbox(Vector3(x, 1.72, -4.41), Vector3(0.4, 0.05, 0.07), steel, 0.02)
		rbox(Vector3(x + 0.45, 1.2, -4.41), Vector3(0.05, 0.4, 0.07), steel, 0.02)
	# oven
	rbox(Vector3(0.35, 1.0, -4.47), Vector3(1.8, 1.75, 0.08), steel)
	rbox(Vector3(0.35, 0.82, -4.42), Vector3(1.45, 0.95, 0.04), black)
	rbox(Vector3(0.35, 1.42, -4.34), Vector3(1.4, 0.07, 0.07), steel, 0.03)
	for i in 5:
		var knob := cyl(Vector3(-0.35 + i * 0.35, 1.72, -4.4), 0.08, 0.08, black)
		knob.rotation.x = PI / 2
	# hob
	rbox(Vector3(0.35, 2.18, -5.15), Vector3(1.8, 0.05, 1.25), black, 0.02)
	for x in [-0.1, 0.8]:
		for z in [-5.45, -4.85]:
			ring(Vector3(x, 2.22, z), 0.18, 0.26, mat(Color(0.16, 0.16, 0.17), 0.5, 0.6))
	# pot with lid
	cyl(Vector3(-0.1, 2.45, -5.45), 0.36, 0.45, mat(Color(0.9, 0.7, 0.2), 0.2, 0.3))
	cyl(Vector3(-0.1, 2.71, -5.45), 0.38, 0.06, steel)
	ball(Vector3(-0.1, 2.8, -5.45), 0.07, black)
	for x in [-0.52, 0.32]:
		rbox(Vector3(x, 2.55, -5.45), Vector3(0.18, 0.07, 0.2), black, 0.03)
	# hood
	rbox(Vector3(0.35, 4.15, -5.4), Vector3(2.0, 0.35, 1.2), steel)
	rbox(Vector3(0.35, 6.1, -5.75), Vector3(0.75, 3.7, 0.5), steel)
	# sink and tap
	rbox(Vector3(-2.9, 2.17, -5.15), Vector3(1.7, 0.05, 1.1), steel, 0.02)
	rbox(Vector3(-2.9, 2.195, -5.1), Vector3(1.4, 0.02, 0.8), mat(Color(0.35, 0.37, 0.4), 0.2, 0.8), 0.01)
	cyl(Vector3(-2.9, 2.55, -5.65), 0.07, 0.75, steel)
	rbox(Vector3(-2.9, 2.92, -5.35), Vector3(0.11, 0.1, 0.65), steel, 0.05)
	cyl(Vector3(-2.9, 2.83, -5.07), 0.06, 0.1, steel)
	# upper cabinets
	for x in [-6.9, -5.5, 2.4]:
		solid(Vector3(x, 5.0, -5.55), Vector3(1.35, 2.2, 0.9), cabinet)
		rbox(Vector3(x, 5.0, -5.07), Vector3(1.25, 2.08, 0.06), door)
		rbox(Vector3(x + 0.45, 4.3, -5.0), Vector3(0.05, 0.4, 0.06), steel, 0.02)
	_window(Vector3(-2.9, 4.9, -5.96))
	# microwave, toaster, kettle, knife block, board
	solid(Vector3(-6.7, 2.65, -5.35), Vector3(1.5, 0.95, 1.0), mat(Color(0.86, 0.87, 0.89), 0.3, 0.4))
	rbox(Vector3(-6.92, 2.65, -4.83), Vector3(0.95, 0.7, 0.04), black)
	rbox(Vector3(-6.18, 2.65, -4.83), Vector3(0.28, 0.7, 0.04), mat(Color(0.12, 0.13, 0.15), 0.4))
	rbox(Vector3(2.0, 2.52, -5.4), Vector3(0.85, 0.65, 0.5), mat(Color(0.92, 0.55, 0.2), 0.2, 0.3), 0.18)
	for x in [1.82, 2.18]:
		rbox(Vector3(x, 2.85, -5.4), Vector3(0.12, 0.03, 0.32), black, 0.01)
	cyl(Vector3(-4.4, 2.55, -5.5), 0.34, 0.75, steel, null, 0.24)
	ball(Vector3(-4.4, 2.97, -5.5), 0.1, black)
	rbox(Vector3(-4.02, 2.62, -5.5), Vector3(0.1, 0.5, 0.12), black, 0.04)
	rbox(Vector3(2.8, 2.2, -4.9), Vector3(1.0, 0.08, 0.65), tex("wood", 0.9))
	food_spots.append([Vector3(-4.4, 2.3, -4.8), "JUICE"])


func _window(pos: Vector3) -> void:
	var view := StandardMaterial3D.new()
	view.albedo_texture = load("res://textures/outside.png")
	view.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var quad := QuadMesh.new()
	quad.size = Vector2(2.9, 2.2)
	part(quad, pos + Vector3(0, 0, 0.06), view)
	var frame := mat(Color(0.97, 0.96, 0.93), 0.4)
	for y in [-1.15, 1.15]:
		rbox(pos + Vector3(0, y, 0.12), Vector3(3.15, 0.14, 0.18), frame)
	for x in [-1.5, 0.0, 1.5]:
		rbox(pos + Vector3(x, 0, 0.12), Vector3(0.12, 2.3, 0.14), frame)
	var curtain := mat(Color(0.86, 0.64, 0.2), 0.95)
	for side in [-1.0, 1.0]:
		for k in 4:
			cyl(pos + Vector3(side * (1.58 + k * 0.13), 0.05, 0.24 + (k % 2) * 0.07), 0.1, 2.5, curtain)
	var rod := cyl(pos + Vector3(0, 1.35, 0.3), 0.04, 4.3, mat(Color(0.5, 0.38, 0.2), 0.3, 0.7))
	rod.rotation.z = PI / 2


func _fridge() -> void:
	var white := mat(Color(0.9, 0.92, 0.94), 0.18, 0.35)
	var steel := mat(Color(0.7, 0.72, 0.75), 0.25, 0.9)
	solid(Vector3(6.4, 2.5, -5.1), Vector3(2.4, 5.0, 1.8), white, 0.14)
	rbox(Vector3(6.4, 3.35, -4.17), Vector3(2.38, 0.05, 0.05), mat(Color(0.35, 0.37, 0.4), 0.5), 0.01)
	rbox(Vector3(5.45, 4.0, -4.1), Vector3(0.1, 0.9, 0.12), steel, 0.05)
	rbox(Vector3(5.45, 2.5, -4.1), Vector3(0.1, 1.3, 0.12), steel, 0.05)
	var colors := [Color(0.9, 0.2, 0.2), Color(0.2, 0.6, 0.9), Color(0.95, 0.8, 0.1), Color(0.3, 0.75, 0.35)]
	for i in 4:
		rbox(Vector3(6.2 + (i % 2) * 0.7, 4.3 - (i / 2) * 0.5, -4.18), Vector3(0.22, 0.22, 0.05), mat(colors[i], 0.3), 0.08)
	var paper := rbox(Vector3(6.55, 2.6, -4.18), Vector3(0.7, 0.9, 0.02), mat(Color(0.98, 0.97, 0.92), 0.9), 0.01)
	paper.rotation.z = 0.08


func _table_and_chairs() -> void:
	var wood := tex("wood", 0.45, 0.32)
	solid(Vector3(0, 1.7, -0.5), Vector3(4.6, 0.18, 2.5), wood, 0.07)
	for x in [-2.05, 2.05]:
		for z in [-1.5, 0.5]:
			solid(Vector3(x, 0.8, z), Vector3(0.2, 1.62, 0.2), wood)
	for spec in [[Vector3(-1.2, 0, 1.45), 0.0], [Vector3(1.4, 0, 1.55), -0.25], [Vector3(-3.1, 0, -0.5), -PI / 2]]:
		_chair(spec[0], spec[1], wood)
	# runner, plates, cutlery, glasses
	rbox(Vector3(0, 1.8, -0.5), Vector3(1.0, 0.015, 2.52), mat(Color(0.14, 0.34, 0.34), 0.95), 0.005)
	var china := mat(Color(0.96, 0.96, 0.94), 0.12)
	var steel := mat(Color(0.8, 0.82, 0.84), 0.2, 0.9)
	for x in [-1.25, 1.2]:
		cyl(Vector3(x, 1.82, -0.15), 0.46, 0.04, china)
		ring(Vector3(x, 1.845, -0.15), 0.36, 0.44, china)
		rbox(Vector3(x - 0.62, 1.805, -0.15), Vector3(0.06, 0.025, 0.7), steel, 0.01)
		rbox(Vector3(x + 0.62, 1.805, -0.15), Vector3(0.09, 0.025, 0.65), steel, 0.01)
	var pizza := StandardMaterial3D.new()
	pizza.albedo_texture = load("res://textures/pizza.png")
	pizza.uv1_triplanar = true
	pizza.uv1_scale = Vector3.ONE / 0.8
	pizza.uv1_offset = Vector3(0.5, 0.5, 0.5)
	cyl(Vector3(-1.25, 1.87, -0.15), 0.4, 0.07, pizza)
	solid(Vector3(-1.25, 1.855, -0.15), Vector3(0.66, 0.1, 0.66), null)      # you can stand on the pizza
	food_spots.append([Vector3(-1.25, 1.93, -0.15), "PIZZA"])
	food_spots.append([Vector3(1.2, 2.0, -0.15), "CAKE"])
	for p in [Vector3(-1.9, 1.79, -1.3), Vector3(1.9, 1.79, 0.35), Vector3(0.1, 1.81, -1.35)]:
		_breakable(p, "glass" if p.z > -1.34 else "vase")
	_breakable(Vector3(-5.6, 2.16, -4.9), "mug")
	_breakable(Vector3(-3.9, 2.16, -4.75), "mug")


func _chair(pos: Vector3, yaw: float, wood: Material) -> void:
	var chair := StaticBody3D.new()
	chair.position = pos
	chair.rotation.y = yaw
	add_child(chair)
	rbox(Vector3(0, 1.1, 0), Vector3(1.05, 0.12, 1.0), wood, 0.05, chair)
	rbox(Vector3(0, 1.19, 0), Vector3(0.9, 0.1, 0.85), mat(Color(0.2, 0.42, 0.36), 0.95), 0.05, chair)
	for x in [-0.42, 0.42]:
		rbox(Vector3(x, 0.55, -0.4), Vector3(0.11, 1.05, 0.11), wood, 0.04, chair)
		rbox(Vector3(x, 1.15, 0.43), Vector3(0.12, 2.3, 0.12), wood, 0.04, chair)
	for y in [1.7, 2.15]:
		rbox(Vector3(0, y, 0.43), Vector3(0.85, 0.22, 0.07), wood, 0.03, chair)


func _breakable(pos: Vector3, kind: String) -> void:
	var node := Node3D.new()
	node.position = pos
	add_child(node)
	match kind:
		"glass":
			cyl(Vector3(0, 0.24, 0), 0.13, 0.48, mat(Color(0.75, 0.9, 1.0, 0.35), 0.05, 0.2), node, 0.17)
			cyl(Vector3(0, 0.13, 0), 0.12, 0.22, mat(Color(0.95, 0.6, 0.1, 0.8), 0.1), node, 0.135)
		"tv":
			rbox(Vector3(0, 0, 0), Vector3(0.12, 1.7, 2.9), mat(Color(0.04, 0.04, 0.05), 0.3, 0.4), 0.03, node)
			rbox(Vector3(0.07, 0, 0), Vector3(0.02, 1.52, 2.72), mat(Color(0.08, 0.13, 0.2), 0.05, 0.6), 0.01, node)
		"vase":
			var blue := mat(Color(0.16, 0.3, 0.62), 0.12, 0.2)
			ball(Vector3(0, 0.26, 0), 0.26, blue, node)
			cyl(Vector3(0, 0.55, 0), 0.1, 0.24, blue, node, 0.14)
			for i in 5:
				var a := i * TAU / 5.0
				var tip := Vector3(cos(a) * 0.2, 1.05 + (i % 2) * 0.12, sin(a) * 0.2)
				cyl(Vector3(tip.x * 0.5, 0.82, tip.z * 0.5), 0.015, 0.45, mat(Color(0.2, 0.5, 0.2)), node)
				ball(tip, 0.09, mat(Color(0.95, 0.35, 0.45) if i % 2 == 0 else Color(0.98, 0.8, 0.2), 0.7), node)
		_:
			var enamel := mat(Color(0.93, 0.9, 0.82), 0.15)
			cyl(Vector3(0, 0.22, 0), 0.19, 0.42, enamel, node)
			cyl(Vector3(0, 0.435, 0), 0.16, 0.012, mat(Color(0.22, 0.12, 0.06), 0.1), node)
			var handle := ring(Vector3(0.22, 0.22, 0), 0.07, 0.11, enamel, node)
			handle.rotation.x = PI / 2
	var info: Array = {"glass": ["Glass", 25], "vase": ["Vase", 150], "mug": ["Mug", 15], "tv": ["TV", 900]}[kind]
	node.set_meta("title", info[0])
	node.set_meta("price", info[1])
	breakables.append(node)


func _shelf_and_bin() -> void:
	var wood := tex("wood", 0.45, 0.4)
	solid(Vector3(-7.45, 3.5, 1.0), Vector3(1.1, 0.14, 4.0), wood)
	for z in [-0.6, 2.6]:
		rbox(Vector3(-7.75, 3.2, z), Vector3(0.5, 0.45, 0.08), mat(Color(0.12, 0.12, 0.13), 0.3, 0.7))
	_breakable(Vector3(-7.45, 3.57, -0.4), "vase")
	_breakable(Vector3(-7.45, 3.57, 2.4), "mug")
	_breakable(Vector3(-7.9, 6.0, 1.0), "tv")
	for i in 3:
		var z := 0.2 + i * 0.4
		var book: Color = [Color(0.6, 0.15, 0.15), Color(0.15, 0.35, 0.25), Color(0.85, 0.65, 0.2)][i]
		rbox(Vector3(-7.55, 4.0 - i * 0.05, z - 0.1), Vector3(0.65, 0.86 - i * 0.1, 0.24), mat(book, 0.7), 0.02)
	food_spots.append([Vector3(-7.35, 3.75, 1.45), "JAM"])
	# open bin
	var shell := mat(Color(0.35, 0.38, 0.4), 0.3, 0.75)
	cyl(Vector3(6.8, 0.65, 4.4), 0.62, 1.3, shell, null, 0.75)
	cyl(Vector3(6.8, 1.31, 4.4), 0.7, 0.03, mat(Color(0.06, 0.06, 0.05), 0.9))
	ring(Vector3(6.8, 1.32, 4.4), 0.7, 0.8, shell)
	var lid := cyl(Vector3(7.55, 0.8, 4.9), 0.78, 0.08, shell)
	lid.rotation = Vector3(0.2, 0, 1.25)
	var scraps := [Color(0.85, 0.75, 0.2), Color(0.5, 0.65, 0.2), Color(0.8, 0.8, 0.75), Color(0.55, 0.3, 0.15)]
	for i in 12:
		var a := i * 2.4
		var r := 0.12 + (i % 4) * 0.14
		var bit := rbox(Vector3(6.8 + cos(a) * r, 1.36, 4.4 + sin(a) * r), Vector3(0.24, 0.09, 0.16), mat(scraps[i % 4], 0.8), 0.04)
		bit.rotation = Vector3(i * 0.3, a, i * 0.2)
	var body := solid(Vector3(6.8, 0.65, 4.4), Vector3(1.25, 1.3, 1.25), null)
	body.name = "BinBody"
	food_spots.append([Vector3(6.8, 1.55, 4.4), "TRASH"])


func _decor() -> void:
	# hanging lamp over the table
	var black := mat(Color(0.08, 0.08, 0.09), 0.3, 0.6)
	cyl(Vector3(0, 7.0, -0.5), 0.025, 2.1, black)
	cyl(Vector3(0, 5.85, -0.5), 0.75, 0.45, mat(Color(0.85, 0.45, 0.12), 0.25, 0.4), null, 0.18)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.95, 0.75)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ball(Vector3(0, 5.65, -0.5), 0.2, glow)
	# clock and pictures
	var clock := cyl(Vector3(2.7, 6.4, -5.93), 0.55, 0.1, mat(Color(0.95, 0.94, 0.9), 0.2))
	clock.rotation.x = PI / 2
	ring(Vector3(2.7, 6.4, -5.88), 0.5, 0.58, black).rotation.x = PI / 2
	rbox(Vector3(2.7, 6.55, -5.85), Vector3(0.05, 0.34, 0.03), black, 0.01)
	rbox(Vector3(2.82, 6.4, -5.85), Vector3(0.26, 0.05, 0.03), black, 0.01)
	for z in [-3.0, 0.0, 3.0]:
		rbox(Vector3(7.95, 4.3, z), Vector3(0.08, 1.5, 1.2), tex("wood", 1.0), 0.03)
		rbox(Vector3(7.9, 4.3, z), Vector3(0.04, 1.26, 0.96), mat(Color.from_hsv(fposmod(z * 0.13 + 0.55, 1.0), 0.45, 0.8), 0.8), 0.01)
	# door on the back-front wall, rug, broom, fruit bowl
	rbox(Vector3(-4.5, 2.6, 5.95), Vector3(2.4, 5.2, 0.1), tex("wood", 0.35), 0.03)
	ball(Vector3(-3.6, 2.5, 5.8), 0.11, mat(Color(0.85, 0.68, 0.3), 0.2, 0.9))
	rbox(Vector3(0, 0.02, -0.2), Vector3(7.0, 0.025, 4.8), mat(Color(0.16, 0.26, 0.42), 1.0), 0.01)
	rbox(Vector3(0, 0.035, -0.2), Vector3(6.4, 0.012, 4.2), mat(Color(0.78, 0.66, 0.46), 1.0), 0.005)
	var broom := cyl(Vector3(-7.6, 1.8, 5.0), 0.06, 3.4, tex("wood", 0.6))
	broom.rotation.x = 0.12
	rbox(Vector3(-7.6, 0.25, 4.78), Vector3(0.25, 0.5, 0.8), mat(Color(0.82, 0.66, 0.25), 1.0), 0.05)
	cyl(Vector3(1.5, 2.28, -5.1), 0.22, 0.14, mat(Color(0.92, 0.92, 0.9), 0.15), null, 0.36)
	for i in 5:
		var a := i * TAU / 5.0
		ball(Vector3(1.5 + cos(a) * 0.17, 2.42 + (i % 2) * 0.08, -5.1 + sin(a) * 0.17), 0.13,
			mat([Color(0.85, 0.12, 0.1), Color(0.98, 0.6, 0.08), Color(0.55, 0.75, 0.15)][i % 3], 0.25))
