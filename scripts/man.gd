extends Node3D
# The angry man (made with Sabak Engine: measured body + motion capture).
# Runs on the host only; clients receive his position and the swatter.

signal thump(point: Vector3)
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
var arm := preload("res://scripts/arm_spread.gd").new()
var _hand := -1
var _handle: MeshInstance3D
var _mood: Label3D
var _last_pos := Vector3.ZERO
var _speed := 0.0
var _shown := "walk"
var searching := false
var weapon := "swat"          # swat, spray, vac
var missed := false
var cloud_pos := Vector3.ZERO
var cloud_age := -1.0         # < 0: no gas cloud
var used := {}
var _voice: AudioStreamPlayer3D
var _voice_wait := 0.0
var _search_wait := 5.0
var _spray_snd: AudioStreamPlayer3D
var _vac_snd: AudioStreamPlayer3D
var _swat_head: Node3D
var _can: Node3D
var _nozzle: Node3D
var _cloud: MeshInstance3D
var _lines := {}
var _shout: AudioStreamPlayer3D
var _whack: AudioStreamPlayer3D

const SIGHT_RANGE := 9.0
const SIGHT_ANGLE := 1.05      # about 60 degrees to each side: nothing behind him
const HEAR_RANGE := 5.0
const SPRAY_RADIUS := 1.6
const SPRAY_TIME := 5.0
const VAC_RADIUS := 3.6
const VAC_TIME := 3.0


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
		_skeleton.add_child(arm)
		for i in _skeleton.get_bone_count():
			var n := _skeleton.get_bone_name(i)
			if n.begins_with("wrist") and n.ends_with("R"):
				_hand = i

	swatter = Node3D.new()
	swatter.top_level = true
	add_child(swatter)
	swatter.scale = Vector3.ONE * 0.75
	var plastic := _material(Color(0.98, 0.75, 0.05))
	_swat_head = Node3D.new()
	swatter.add_child(_swat_head)
	for i in 7:
		_box(_swat_head, Vector3(-0.54 + i * 0.18, 0, 0), Vector3(0.035, 0.04, 1.1), plastic)
		_box(_swat_head, Vector3(0, 0, -0.54 + i * 0.18), Vector3(1.1, 0.04, 0.035), plastic)
	# bug spray can
	_can = Node3D.new()
	swatter.add_child(_can)
	var can_body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.16
	cm.bottom_radius = 0.16
	cm.height = 0.6
	can_body.mesh = cm
	can_body.material_override = _material(Color(0.2, 0.55, 0.75))
	_can.add_child(can_body)
	_box(_can, Vector3(0, 0.36, 0), Vector3(0.12, 0.12, 0.12), _material(Color(0.9, 0.9, 0.92)))
	_box(_can, Vector3(0, 0.36, -0.12), Vector3(0.05, 0.05, 0.14), _material(Color(0.9, 0.9, 0.92)))
	_can.visible = false
	# vacuum nozzle
	_nozzle = Node3D.new()
	swatter.add_child(_nozzle)
	var tube := MeshInstance3D.new()
	var nm := CylinderMesh.new()
	nm.top_radius = 0.22
	nm.bottom_radius = 0.6
	nm.height = 0.5
	tube.mesh = nm
	tube.material_override = _material(Color(0.25, 0.27, 0.3))
	tube.position.y = -0.1
	_nozzle.add_child(tube)
	_nozzle.visible = false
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
	_voice = _sound("res://assets/voice/spot_1.mp3", 8.0)
	_spray_snd = _sound("res://assets/sfx/spray.mp3", 2.0)
	_vac_snd = _sound("res://assets/sfx/vacuum.mp3", 4.0)
	if _vac_snd.stream is AudioStreamMP3:
		(_vac_snd.stream as AudioStreamMP3).loop = true
	for cat in ["spot", "search", "miss", "broke", "spray", "vac"]:
		var list: Array = []
		for i in range(1, 3):
			var path := "res://assets/voice/%s_%d.mp3" % [cat, i]
			if ResourceLoader.exists(path):
				list.append(load(path))
		_lines[cat] = list
	_cloud = MeshInstance3D.new()
	var gas := SphereMesh.new()
	gas.radius = 1.0
	gas.height = 2.0
	_cloud.mesh = gas
	var gas_mat := _material(Color(0.6, 0.85, 0.5, 0.35))
	gas_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gas_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cloud.material_override = gas_mat
	_cloud.top_level = true
	_cloud.visible = false
	add_child(_cloud)
	_shout = _sound("res://assets/sfx/shout.mp3", 6.0)
	_whack = _sound("res://assets/sfx/whack.mp3", 4.0)
	swatter.global_position = rest_point()
	_last_pos = position
	_play("z_calm")


func _sound(path: String, db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = load(path)
	p.volume_db = db
	p.unit_size = 6.0
	p.max_distance = 40.0
	add_child(p)
	return p


func say(category: String) -> void:
	if _voice_wait > 0.0 or not _lines.has(category) or (_lines[category] as Array).is_empty():
		return
	_voice.stream = (_lines[category] as Array).pick_random()
	_voice.pitch_scale = randf_range(0.95, 1.05)
	_voice.play()
	_voice_wait = 3.0


func effect_radius() -> float:
	return {"swat": RADIUS, "spray": SPRAY_RADIUS, "vac": VAC_RADIUS}[weapon]


func cloud_radius() -> float:
	return SPRAY_RADIUS * clampf(0.3 + cloud_age * 1.2, 0.0, 1.0)


func shown_state() -> String:
	return _shown


func _pick_weapon() -> String:
	var r := randf()
	if anger > 0.55 and r < 0.25:
		return "vac"
	if anger > 0.3 and r < 0.5:
		return "spray"
	return "swat"


func _set_weapon(w: String) -> void:
	weapon = w
	_swat_head.visible = w == "swat"
	_can.visible = w == "spray"
	_nozzle.visible = w == "vac"
	var colour := {"swat": Color(0.75, 0.15, 0.1), "spray": Color(0.2, 0.45, 0.65), "vac": Color(0.2, 0.2, 0.22)}[w] as Color
	(_handle.material_override as StandardMaterial3D).albedo_color = colour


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
	_voice_wait = maxf(_voice_wait - delta, 0.0)
	if searching and _shown == "walk":
		_search_wait -= delta
		if _search_wait <= 0.0:
			say("search")
			_search_wait = randf_range(7.0, 11.0)
	_cloud.visible = cloud_age >= 0.0
	if _cloud.visible:
		_cloud.global_position = cloud_pos
		_cloud.scale = Vector3.ONE * maxf(cloud_radius(), 0.05)
		(_cloud.material_override as StandardMaterial3D).albedo_color.a = 0.35 * clampf((SPRAY_TIME - cloud_age) / 1.5, 0.0, 1.0)
	if _shown == "vac" and not _vac_snd.playing:
		_vac_snd.global_position = swatter.global_position
		_vac_snd.play()
	elif _shown != "vac" and _vac_snd.playing:
		_vac_snd.stop()
	var moved := (position - _last_pos).length() / maxf(delta, 0.001)
	_last_pos = position
	_speed = lerpf(_speed, moved, minf(delta * 8.0, 1.0))
	if _shown == "walk":
		if _speed > 0.25:
			# the captured walk covers about 3 units per second at normal speed:
			# play it in step with how fast he really moves so his feet do not skate
			_play("z_wstride", clampf(_speed / 3.6, 0.45, 1.2))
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


func _turn_to(point: Vector3, speed: float, delta: float) -> void:
	var flat := point - global_position
	flat.y = 0
	if flat.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-flat.x, -flat.z), minf(delta * speed, 1.0))


# He only sees what is in front of him. Behind him he can only hear a fly that is
# buzzing close by, so he has to turn his head round before he can swat it.
func think(delta: float, flies: Array) -> void:
	timer -= delta
	var fwd := -global_transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var seen: Node3D = null
	var heard: Node3D = null
	for f in flies:
		var d: Vector3 = f.global_position - global_position
		d.y = 0
		var dist := d.length()
		if dist < 0.05:
			continue
		if dist < SIGHT_RANGE and fwd.angle_to(d / dist) < SIGHT_ANGLE:
			if seen == null or dist < (seen.global_position - global_position).length():
				seen = f
		elif dist < HEAR_RANGE and not f.walking:
			if heard == null or dist < (heard.global_position - global_position).length():
				heard = f
	if state == "walk":
		searching = seen == null
		if seen != null:
			_turn_to(seen.global_position, 4.0, delta)
			var flat: Vector3 = seen.global_position - global_position
			flat.y = 0
			if flat.length() > 1.7:
				position += flat.normalized() * (2.0 + anger * 1.2) * delta
			_stay_in_room()
			if timer <= 0.0 and flat.length() < 3.6 and seen.global_position.y < 5.8:
				state = "windup"
				timer = lerpf(1.1, 0.55, anger)
				aim = seen.global_position
				_set_weapon(_pick_weapon())
				used[weapon] = true
		elif heard != null:
			_turn_to(heard.global_position, 1.8, delta)      # turns his face towards the buzzing
		else:
			rotation.y += delta * 0.45                         # looks around the room
		swatter.global_position = swatter.global_position.lerp(rest_point(), delta * 8.0)
	elif state == "windup":
		searching = false
		_turn_to(aim, 4.0, delta)
		swatter.global_position = swatter.global_position.lerp(aim + Vector3(0, 1.3, 0), delta * 8.0)
		if timer <= 0.0:
			state = "strike"
			timer = 0.25
	elif state == "vac":
		searching = false
		swatter.global_position = swatter.global_position.lerp(aim, minf(delta * 10.0, 1.0))
		if timer <= 0.0:
			state = "walk"
			timer = lerpf(2.4, 0.9, anger)
			anger = minf(anger + 0.03, 1.0)
	else:
		swatter.global_position = swatter.global_position.lerp(aim, minf(delta * 25.0, 1.0))
		if timer <= 0.0:
			if weapon == "swat":
				swat_hit.emit(aim)
				anger = minf(anger + 0.04, 1.0)
				state = "walk"
				timer = lerpf(2.4, 0.9, anger)
			elif weapon == "spray":
				cloud_pos = aim
				cloud_age = 0.0
				anger = minf(anger + 0.03, 1.0)
				state = "walk"
				timer = lerpf(2.8, 1.2, anger)
			else:
				state = "vac"
				timer = VAC_TIME
	if cloud_age >= 0.0:
		cloud_age += delta
		if cloud_age > SPRAY_TIME:
			cloud_age = -1.0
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
			_set_weapon(weapon)
			_play("z_swat", 0.75, true)
			if weapon == "spray":
				say("spray")
			elif weapon == "vac":
				say("vac")
			elif randf() < 0.5:
				say("spot")
			else:
				_shout.pitch_scale = randf_range(0.9, 1.1) - anger * 0.1
				_shout.play()
		elif new_state == "walk" and _shown == "strike":
			if weapon == "swat":
				_whack.global_position = swatter.global_position
				_whack.play()
				thump.emit(point)
				if missed and randf() < 0.7:
					say("miss")
			elif weapon == "spray":
				_spray_snd.global_position = point
				_spray_snd.play()
		_shown = new_state
	warning.visible = new_state != "walk"
	warning.global_position = point
	warning.scale = Vector3.ONE * (effect_radius() / RADIUS)
	if searching and new_state == "walk":
		_mood.text = "?"
		_mood.modulate = Color(0.9, 0.9, 1.0)
		return
	_mood.text = "" if new_anger < 0.15 else ("!" if new_anger < 0.45 else ("!!" if new_anger < 0.75 else "!!!"))
	_mood.modulate = Color(1.0, 0.8, 0.2).lerp(Color(1.0, 0.1, 0.05), new_anger)
