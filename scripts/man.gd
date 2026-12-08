extends Node3D
# The angry man. Runs on the host only; clients receive position and swatter.

signal swat_hit(point: Vector3)

const RADIUS := 0.75

var anger := 0.0
var state := "walk"   # walk, windup, strike
var timer := 2.0
var aim := Vector3.ZERO

var swatter: Node3D
var warning: MeshInstance3D
var head_mat: StandardMaterial3D


func _ready() -> void:
	_box(self, Vector3(0, 1.0, 0), Vector3(0.5, 2.0, 0.5), Color(0.25, 0.3, 0.45))
	_box(self, Vector3(0, 2.8, 0), Vector3(1.3, 1.7, 0.8), Color(0.55, 0.2, 0.3))
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.55
	sphere.height = 1.1
	head.mesh = sphere
	head.position = Vector3(0, 4.2, 0)
	head_mat = StandardMaterial3D.new()
	head_mat.albedo_color = Color(0.95, 0.75, 0.6)
	head.material_override = head_mat
	add_child(head)
	for side in [-1.0, 1.0]:
		_box(head, Vector3(side * 0.2, 0.1, -0.52), Vector3(0.14, 0.14, 0.06), Color.BLACK)
	swatter = Node3D.new()
	swatter.top_level = true
	add_child(swatter)
	_box(swatter, Vector3.ZERO, Vector3(1.2, 0.08, 1.2), Color(0.95, 0.8, 0.1))
	_box(swatter, Vector3(0, 0, 1.4), Vector3(0.1, 0.1, 1.6), Color(0.3, 0.2, 0.1))
	warning = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = RADIUS
	ball.height = RADIUS * 2.0
	warning.mesh = ball
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 0.1, 0.1, 0.25)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	warning.material_override = mat
	warning.top_level = true
	warning.visible = false
	add_child(warning)
	swatter.global_position = rest_point()


func _box(parent: Node, pos: Vector3, size: Vector3, c: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	node.material_override = mat
	parent.add_child(node)


func rest_point() -> Vector3:
	return global_position + Vector3(0.9, 3.0, -0.4)


func think(delta: float, flies: Array) -> void:
	if flies.is_empty():
		return
	var target: Node3D = flies[0]
	for f in flies:
		if f.global_position.distance_to(global_position) < target.global_position.distance_to(global_position):
			target = f
	var flat := target.global_position - global_position
	flat.y = 0
	if flat.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-flat.x, -flat.z), delta * 4.0)
	timer -= delta
	if state == "walk":
		if flat.length() > 1.8:
			position += flat.normalized() * (1.0 + anger * 1.5) * delta
		position.x = clampf(position.x, -6.0, 6.0)
		position.z = clampf(position.z, -3.5, 4.0)
		swatter.global_position = swatter.global_position.lerp(rest_point(), delta * 5.0)
		if timer <= 0.0 and flat.length() < 3.5:
			state = "windup"
			timer = lerpf(1.1, 0.55, anger)
			aim = target.global_position
	elif state == "windup":
		swatter.global_position = swatter.global_position.lerp(aim + Vector3(0, 1.4, 0), delta * 8.0)
		if timer <= 0.0:
			state = "strike"
			timer = 0.25
	else:
		swatter.global_position = swatter.global_position.lerp(aim, minf(delta * 25.0, 1.0))
		if timer <= 0.0:
			swat_hit.emit(aim)
			anger = minf(anger + 0.04, 1.0)
			state = "walk"
			timer = lerpf(2.4, 0.9, anger)
	show_state(state, aim, anger)


func show_state(new_state: String, point: Vector3, new_anger: float) -> void:
	warning.visible = new_state != "walk"
	warning.global_position = point
	head_mat.albedo_color = Color(0.95, 0.75, 0.6).lerp(Color(0.95, 0.15, 0.1), new_anger)
