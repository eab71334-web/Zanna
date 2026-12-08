extends CharacterBody3D
# The player's fly. Only its owner moves it; others receive its position.

const SPEED := 5.0
const ACCEL := 7.0

var is_local := false
var color := Color(0.2, 0.7, 1.0)
var move_input := Vector2.ZERO
var lift_input := 0.0
var yaw := 0.0
var pitch := -0.25
var stun := 0.0
var target_pos := Vector3.ZERO
var target_yaw := 0.0

var visual: Node3D
var camera: Camera3D
var wings: Array[Node3D] = []
var _time := 0.0
var first_person := false


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.13
	shape.shape = sphere
	add_child(shape)
	visual = Node3D.new()
	add_child(visual)
	if not _load_model():
		_build_simple_fly()
		visual.scale = Vector3.ONE * 0.7
	var marker := Label3D.new()
	marker.text = "▼"
	marker.modulate = color
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.pixel_size = 0.0022
	marker.position.y = 0.3
	add_child(marker)
	marker.visible = not is_local
	target_pos = position
	if is_local:
		var arm := SpringArm3D.new()
		arm.name = "Arm"
		arm.spring_length = 1.05
		arm.margin = 0.08
		arm.collision_mask = 1
		arm.position.y = 0.18
		arm.top_level = true
		add_child(arm)
		camera = Camera3D.new()
		camera.fov = 76
		camera.near = 0.015
		arm.add_child(camera)
		camera.current = true


# Uses the Sketchfab model when the build downloaded it from Releases.
func _load_model() -> bool:
	var path := "res://assets/fly.glb"
	if not ResourceLoader.exists(path):
		return false
	var scene := load(path) as PackedScene
	if scene == null:
		return false
	var model := scene.instantiate() as Node3D
	var turn := Node3D.new()
	turn.rotation.y = PI   # this model faces +Z, the game flies toward -Z
	visual.add_child(turn)
	turn.add_child(model)
	var box := AABB()
	var first := true
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var xform: Transform3D = mesh.transform
		var parent: Node = mesh.get_parent()
		while parent != model and parent is Node3D:
			xform = (parent as Node3D).transform * xform
			parent = parent.get_parent()
		var b: AABB = xform * (mesh as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	if not first:
		var s := 0.36 / maxf(box.get_longest_axis_size(), 0.001)
		model.scale = Vector3.ONE * s
		model.position = -box.get_center() * s
	# soften the downloaded model's shine and add a hint of the player's colour
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var instance := mesh as MeshInstance3D
		for i in instance.mesh.get_surface_count():
			var source := instance.get_active_material(i) as BaseMaterial3D
			if source == null:
				continue
			var lifted := source.duplicate() as BaseMaterial3D
			lifted.metallic = 0.0
			lifted.rim_enabled = true
			lifted.rim = 0.35
			lifted.emission_enabled = true
			lifted.emission = color * 0.05
			lifted.albedo_color = Color(0.85, 0.85, 0.85, source.albedo_color.a)
			instance.set_surface_override_material(i, lifted)
	for player in model.find_children("*", "AnimationPlayer", true, false):
		var list: PackedStringArray = (player as AnimationPlayer).get_animation_list()
		if list.size() > 0:
			player.get_animation(list[0]).loop_mode = Animation.LOOP_LINEAR
			player.play(list[0])
	return true


func _build_simple_fly() -> void:
	_ball(Vector3(0, 0, 0.05), 0.15, color.darkened(0.4))
	_ball(Vector3(0, 0.04, -0.13), 0.1, color)
	for side in [-1.0, 1.0]:
		_ball(Vector3(side * 0.075, 0.09, -0.19), 0.065, Color(0.9, 0.08, 0.08))
		var pivot := Node3D.new()
		pivot.position = Vector3(side * 0.06, 0.12, 0.02)
		visual.add_child(pivot)
		var wing := MeshInstance3D.new()
		var quad := BoxMesh.new()
		quad.size = Vector3(0.26, 0.006, 0.13)
		wing.mesh = quad
		wing.position = Vector3(side * 0.13, 0, 0.05)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.9, 0.95, 1.0, 0.55)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wing.material_override = mat
		pivot.add_child(wing)
		wings.append(pivot)


func _ball(pos: Vector3, radius: float, c: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	node.mesh = mesh
	node.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	node.material_override = mat
	visual.add_child(node)


func look(delta_px: Vector2) -> void:
	yaw -= delta_px.x * 0.006
	pitch = clampf(pitch - delta_px.y * 0.004, -1.2, 0.7)


func set_first_person(on: bool) -> void:
	first_person = on
	visual.visible = not on
	var arm := get_node("Arm") as SpringArm3D
	arm.spring_length = 0.0 if on else 1.05


func swatted() -> void:
	stun = 2.0


func _physics_process(delta: float) -> void:
	_time += delta
	for i in wings.size():
		wings[i].rotation.z = sin(_time * 70.0) * 0.7 * (-1.0 if i == 0 else 1.0)
	if not is_local:
		position = position.lerp(target_pos, minf(delta * 12.0, 1.0))
		visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, minf(delta * 12.0, 1.0))
		return
	var wish := Vector3(move_input.x, 0, move_input.y).rotated(Vector3.UP, yaw)
	wish.y = lift_input
	if stun > 0.0:
		stun -= delta
		wish = Vector3(0, -1.0, 0)
		visual.rotation.z += delta * 14.0
	else:
		visual.rotation.z = lerpf(visual.rotation.z, -move_input.x * 0.5, minf(delta * 8.0, 1.0))
	velocity = velocity.lerp(wish.limit_length(1.0) * SPEED, minf(delta * ACCEL, 1.0))
	move_and_slide()
	visual.rotation.y = lerp_angle(visual.rotation.y, yaw, minf(delta * 12.0, 1.0))
	visual.position.y = sin(_time * 9.0) * 0.015
	var arm := get_node("Arm") as SpringArm3D
	arm.global_position = global_position + Vector3(0, 0.0 if first_person else 0.18, 0)
	var bank := -move_input.x * (0.12 if first_person else 0.04)
	arm.rotation = Vector3(pitch, yaw, lerpf(arm.rotation.z, bank, minf(delta * 6.0, 1.0)))
	# speed widens the view a little
	var fov := (92.0 if first_person else 74.0) + velocity.length() * 1.6
	camera.fov = lerpf(camera.fov, fov, minf(delta * 4.0, 1.0))
