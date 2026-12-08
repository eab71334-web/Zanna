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
var eating := false
var _body: Node3D          # what you see of yourself in first person
var _tongue: Node3D
var _legs: Array[Node3D] = []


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
		_build_first_person_body()
		set_first_person(true)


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


# Front legs, feelers and the feeding tube, seen from inside the fly's head.
func _build_first_person_body() -> void:
	_body = Node3D.new()
	camera.add_child(_body)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.42, 0.25, 0.1)
	skin.roughness = 0.4
	skin.rim_enabled = true
	skin.rim = 0.6
	var hair := StandardMaterial3D.new()
	hair.albedo_color = Color(0.08, 0.05, 0.02)
	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		_body.add_child(leg)
		# three thin joints from the lower corner toward the middle
		var points := [Vector3(side * 0.13, -0.125, -0.09), Vector3(side * 0.105, -0.072, -0.13),
			Vector3(side * 0.062, -0.088, -0.155), Vector3(side * 0.038, -0.08, -0.172)]
		var widths := [0.0048, 0.0032, 0.0019]
		for j in 3:
			var from: Vector3 = points[j]
			var to: Vector3 = points[j + 1]
			_limb(leg, from, to, widths[j], skin)
			for k in 5:
				var at := from.lerp(to, (k + 0.5) / 5.0)
				_limb(leg, at, at + Vector3(side * 0.004, 0.009 - (k % 2) * 0.003, -0.003), 0.0004, hair)
		_legs.append(leg)
		# short feelers peeking in from the top
		_limb(_body, Vector3(side * 0.016, 0.125, -0.11), Vector3(side * 0.03, 0.1, -0.13), 0.0022, skin)
		_limb(_body, Vector3(side * 0.03, 0.1, -0.13), Vector3(side * 0.046, 0.097, -0.14), 0.0007, hair)
	# the feeding tube stays out of sight until you eat
	_tongue = Node3D.new()
	_tongue.position = Vector3(0, -0.17, -0.11)
	_body.add_child(_tongue)
	_limb(_tongue, Vector3(0, -0.03, 0.01), Vector3(0, 0.028, -0.025), 0.006, skin)
	_limb(_tongue, Vector3(0, 0.028, -0.025), Vector3(0, 0.037, -0.04), 0.009, skin)


func _limb(parent: Node3D, from: Vector3, to: Vector3, radius: float, material: Material) -> void:
	var node := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = from.distance_to(to) + radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 3
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var y := (to - from).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	node.transform = Transform3D(Basis(x, y, x.cross(y)), (from + to) * 0.5)
	parent.add_child(node)


func look(delta_px: Vector2) -> void:
	yaw -= delta_px.x * 0.006
	pitch = clampf(pitch - delta_px.y * 0.004, -1.25, 1.1)


func set_first_person(on: bool) -> void:
	first_person = on
	visual.visible = not on
	if _body:
		_body.visible = on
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
	var wish := Vector3(move_input.x, 0, move_input.y)
	if first_person:
		# fly where you look
		wish = wish.rotated(Vector3.RIGHT, pitch)
	wish = wish.rotated(Vector3.UP, yaw)
	wish.y += lift_input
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
	if first_person:
		# feeding tube reaches out while eating, legs rub together; swats spin the view
		var height := -0.108 + sin(_time * 12.0) * 0.006 if eating else -0.2
		_tongue.position.y = lerpf(_tongue.position.y, height, minf(delta * 10.0, 1.0))
		for i in _legs.size():
			var side := -1.0 if i == 0 else 1.0
			_legs[i].position.x = -side * 0.012 * absf(sin(_time * 14.0)) if eating else 0.0
			_legs[i].position.y = sin(_time * 9.0 + i * PI) * 0.002 - velocity.length() * 0.002
		if stun > 0.0:
			arm.rotation.z = sin(_time * 11.0) * 0.9
