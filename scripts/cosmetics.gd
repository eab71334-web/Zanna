extends RefCounted
# Funny things a fly can wear. Built from simple shapes, sized for the fly's head.

const ITEMS := [
	{"id": "chef", "name": "Chef hat", "price": 50},
	{"id": "shades", "name": "Sunglasses", "price": 80},
	{"id": "mustache", "name": "Mustache", "price": 60},
	{"id": "cowboy", "name": "Cowboy hat", "price": 100},
	{"id": "crown", "name": "Crown", "price": 150},
	{"id": "cape", "name": "Hero cape", "price": 200},
]

# where the head is, in the fly's own space (it faces -Z)
const HEAD := Vector3(0, 0.015, -0.13)


static func title(id: String) -> String:
	for it in ITEMS:
		if it.id == id:
			return it.name
	return "None"


static func _mat(c: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _cyl(parent: Node3D, pos: Vector3, top: float, bottom: float, h: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = 20
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _ball(parent: Node3D, pos: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


static func make(id: String) -> Node3D:
	var root := Node3D.new()
	root.position = HEAD
	match id:
		"chef":
			var white := _mat(Color(0.97, 0.97, 0.95))
			_cyl(root, Vector3(0, 0.03, 0), 0.04, 0.04, 0.05, white)
			_ball(root, Vector3(0, 0.07, 0), 0.05, white)
			_ball(root, Vector3(0.03, 0.065, 0), 0.032, white)
			_ball(root, Vector3(-0.03, 0.065, 0), 0.032, white)
		"crown":
			var gold := _mat(Color(1.0, 0.8, 0.1), 0.25, 0.9)
			_cyl(root, Vector3(0, 0.035, 0), 0.042, 0.042, 0.03, gold)
			for i in 5:
				var a := TAU * i / 5.0
				_cyl(root, Vector3(cos(a) * 0.038, 0.06, sin(a) * 0.038), 0.0, 0.012, 0.035, gold)
		"cowboy":
			var brown := _mat(Color(0.5, 0.3, 0.12))
			_cyl(root, Vector3(0, 0.03, 0), 0.085, 0.085, 0.008, brown)
			_cyl(root, Vector3(0, 0.055, 0), 0.032, 0.04, 0.05, brown)
		"shades":
			var black := _mat(Color(0.02, 0.02, 0.03), 0.1, 0.3)
			for s in [-1.0, 1.0]:
				var lens := _cyl(root, Vector3(s * 0.03, 0.005, -0.045), 0.026, 0.026, 0.008, black)
				lens.rotation.x = PI / 2
			_box(root, Vector3(0, 0.012, -0.05), Vector3(0.05, 0.008, 0.008), black)
		"mustache":
			var dark := _mat(Color(0.08, 0.05, 0.03), 0.9)
			for s in [-1.0, 1.0]:
				var half := _ball(root, Vector3(s * 0.022, -0.035, -0.07), 0.024, dark)
				half.scale = Vector3(1.5, 0.45, 0.6)
				half.rotation.z = -s * 0.35
		"cape":
			var red := _mat(Color(0.85, 0.08, 0.1), 0.5)
			red.cull_mode = BaseMaterial3D.CULL_DISABLED
			var cape := _box(root, Vector3(0, -0.07, 0.17), Vector3(0.14, 0.004, 0.22), red)
			cape.rotation.x = 0.25
	return root
