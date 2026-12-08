extends Node3D
# The angry man (made with Sabak Engine: measured body + motion capture).
# Runs on the host only; clients receive his position and the swatter.

signal swat_hit(point: Vector3)

const RADIUS := 0.7
const HEIGHT := 4.3
const TABLE := Rect2(-3.0, -2.2, 6.0, 3.4)   # x, z area he walks around

var anger := 0.0
var state := "walk"   # walk, windup, strike
var timer := 2.0
var aim := Vector3.ZERO

var swatter: Node3D
var warning: MeshInstance3D
var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _hand := -1
var _handle: MeshInstance3D
var _mood: Label3D
var _last_pos := Vector3.ZERO
var _speed := 0.0
var _shown := "walk"


func _ready() -> void:
	var model := (load("res://assets/man.glb") as PackedScene).instantiate() as Node3D
	model.scale = Vector3.ONE * (HEIGHT / 1.78)
	model.rotation.y = PI      # the model faces +Z, the game uses -Z as forward
	add_child(model)
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if players.size() > 0:
		_anim = players[0]
		for n in _anim.get_animation_list():
			if not n.ends_with("swat"):
				_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.size() > 0:
		_skeleton = skeletons[0]
		for i in _skeleton.get_bone_count():
			var n := _skeleton.get_bone_name(i)
			if n.begins_with("wrist") and n.ends_with("R"):
				_hand = i

	swatter = Node3D.new()
	swatter.top_level = true
	add_child(swatter)
	swatter.scale = Vector3.ONE * 0.75
	var plastic := _material(Color(0.98, 0.75, 0.05))
	for i in 7:
		_box(swatter, Vector3(-0.54 + i * 0.18, 0, 0), Vector3(0.035, 0.04, 1.1), plastic)
		_box(swatter, Vector3(0, 0, -0.54 + i * 0.18), Vector3(1.1, 0.04, 0.035), plastic)
	_handle = MeshInstance3D.new()
	var stick := CylinderMesh.new()
	stick.top_radius = 0.035
	stick.bottom_radius = 0.05
	stick.height = 1.0
	_handle.mesh = stick
	_handle.material_override = _material(Color(0.75, 0.15, 0.1))
	_handle.top_level = true
	add_child(_handle)

	warning = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = RADIUS * 2.0
	warning.mesh = sphere
	var mat := _material(Color(1, 0.1, 0.05, 0.13))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	warning.material_override = mat
	warning.top_level = true
	warning.visible = false
	add_child(warning)

	_mood = Label3D.new()
	_mood.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mood.pixel_size = 0.008
	_mood.font_size = 80
	_mood.outline_size = 16
	_mood.position.y = HEIGHT + 0.5
	add_child(_mood)
	swatter.global_position = rest_point()
	_last_pos = position
	_play("z_calm")


func _material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.4
	return m


func _box(parent: Node, pos: Vector3, size: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = pos
	node.material_override = material
	parent.add_child(node)


func hand_point() -> Vector3:
	if _skeleton and _hand >= 0:
		return (_skeleton.global_transform * _skeleton.get_bone_global_pose(_hand)).origin
	return global_position + Vector3(0.8, 2.4, 0)


func rest_point() -> Vector3:
	return hand_point() + Vector3(0, 0.45, 0) - global_transform.basis.z * 0.5


func _play(clip: String, speed := 1.0, restart := false) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	if restart or _anim.current_animation != clip:
		_anim.play(clip, 0.2)
	_anim.speed_scale = speed


func _process(delta: float) -> void:
	var moved := (position - _last_pos).length() / maxf(delta, 0.001)
	_last_pos = position
	_speed = lerpf(_speed, moved, minf(delta * 8.0, 1.0))
	if _shown == "walk":
		if _speed > 2.0:
			_play("z_run", 0.9)
		elif _speed > 0.25:
			_play("z_walk", 1.2)
		else:
			_play("z_calm")
	# the swatter handle always reaches back to his hand
	var from := hand_point()
	var to := swatter.global_position
	var dir := to - from
	if dir.length() > 0.05:
		var y := dir.normalized()
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		_handle.global_transform = Transform3D(Basis(x, y * dir.length(), x.cross(y)), from + dir * 0.5)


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
		if flat.length() > 1.7:
			position += flat.normalized() * (1.2 + anger * 1.8) * delta
		_stay_in_room()
		swatter.global_position = swatter.global_position.lerp(rest_point(), delta * 8.0)
		if timer <= 0.0 and flat.length() < 3.6 and target.global_position.y < 5.8:
			state = "windup"
			timer = lerpf(1.1, 0.55, anger)
			aim = target.global_position
	elif state == "windup":
		swatter.global_position = swatter.global_position.lerp(aim + Vector3(0, 1.3, 0), delta * 8.0)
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


func _stay_in_room() -> void:
	position.x = clampf(position.x, -6.4, 5.6)
	position.z = clampf(position.z, -3.6, 4.6)
	var p := Vector2(position.x, position.z)
	if TABLE.has_point(p):
		var edges := [p.x - TABLE.position.x, TABLE.end.x - p.x, p.y - TABLE.position.y, TABLE.end.y - p.y]
		match edges.find(edges.min()):
			0: position.x = TABLE.position.x
			1: position.x = TABLE.end.x
			2: position.z = TABLE.position.y
			3: position.z = TABLE.end.y


func show_state(new_state: String, point: Vector3, new_anger: float) -> void:
	if new_state != _shown:
		if new_state == "windup":
			_play("z_swat", 0.75, true)
		_shown = new_state
	warning.visible = new_state != "walk"
	warning.global_position = point
	_mood.text = "" if new_anger < 0.15 else ("!" if new_anger < 0.45 else ("!!" if new_anger < 0.75 else "!!!"))
	_mood.modulate = Color(1.0, 0.8, 0.2).lerp(Color(1.0, 0.1, 0.05), new_anger)
