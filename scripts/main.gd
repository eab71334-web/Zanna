extends Node3D
# Kitchen, round rules, menu and LAN co-op (the host decides food and swats).

const Kitchen := preload("res://scripts/kitchen.gd")
const Fly := preload("res://scripts/fly.gd")
const Man := preload("res://scripts/man.gd")
const TouchUI := preload("res://scripts/touch_ui.gd")

const PORT := 24565
const ROUND_TIME := 150.0
const GOAL := 100
const MAX_PLAYERS := 4
const MAN_START := Vector3(4.2, 0, 2.8)
const COLORS := [Color(0.2, 0.7, 1.0), Color(1.0, 0.6, 0.1), Color(0.4, 0.9, 0.3), Color(0.9, 0.4, 0.9)]

var foods: Array = []        # {node, left}
var flies := {}              # peer id -> fly
var man: Node3D
var playing := false
var score := 0
var damage := 0
var time_left := ROUND_TIME
var score_float := 0.0

var menu: Control
var ip_edit: LineEdit
var status: Label
var hud: Label
var touch: Control
var breakables: Array[Node3D] = []
var eye: ColorRect
var menu_camera: Camera3D


func _ready() -> void:
	_build_world()
	_build_ui()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_joined)
	multiplayer.connection_failed.connect(func(): _back_to_menu("Connection failed"))
	multiplayer.server_disconnected.connect(func(): _back_to_menu("Host left"))
	if "--smoke" in OS.get_cmdline_user_args():
		_smoke_test()
	elif "--shots" in OS.get_cmdline_user_args():
		_take_shots()


# ---------- world ----------

func _build_world() -> void:
	var kitchen := Kitchen.new()
	add_child(kitchen)
	breakables = kitchen.breakables
	for spot in kitchen.food_spots:
		_add_food(spot[0], spot[1])
	man = Man.new()
	man.position = MAN_START
	add_child(man)
	man.swat_hit.connect(_on_swat)
	menu_camera = Camera3D.new()
	add_child(menu_camera)
	menu_camera.position = Vector3(-3.8, 3.9, 4.6)
	menu_camera.look_at(Vector3(1.2, 2.2, -2.0))
	menu_camera.fov = 72
	menu_camera.current = true


# Each food is a small model; it shrinks as the flies eat it.
func _add_food(pos: Vector3, title: String) -> void:
	var node := Node3D.new()
	node.position = pos
	add_child(node)
	match title:
		"PIZZA":
			var crumb := _blob(node, Vector3(0, -0.04, 0), 0.16, Color(0.96, 0.76, 0.32), 0.5)
			crumb.scale.y = 0.4
		"CAKE":
			_tube(node, Vector3(0, -0.07, 0), 0.34, 0.2, Color(0.45, 0.22, 0.1))
			_tube(node, Vector3(0, 0.06, 0), 0.34, 0.07, Color(0.98, 0.85, 0.82))
			_tube(node, Vector3(0, 0.17, 0), 0.34, 0.15, Color(0.45, 0.22, 0.1))
			_tube(node, Vector3(0, 0.27, 0), 0.355, 0.06, Color(0.97, 0.55, 0.65))
			_blob(node, Vector3(0.05, 0.37, 0), 0.08, Color(0.75, 0.04, 0.08), 0.1)
		"JUICE":
			_tube(node, Vector3(0, -0.12, 0), 0.5, 0.012, Color(0.98, 0.6, 0.05))
			_tube(node, Vector3(0.38, -0.12, 0.2), 0.22, 0.014, Color(0.98, 0.6, 0.05))
			var carton := _tube(node, Vector3(-0.45, 0.04, -0.15), 0.18, 0.7, Color(0.95, 0.5, 0.08))
			carton.rotation.z = PI / 2
		"JAM":
			_tube(node, Vector3(0, 0.02, 0), 0.26, 0.4, Color(0.62, 0.03, 0.1))
			_tube(node, Vector3(0, 0.25, 0), 0.28, 0.05, Color(0.85, 0.86, 0.88))
		_:
			_blob(node, Vector3(0, -0.08, 0), 0.17, Color(0.95, 0.82, 0.15), 0.5)
			var peel := _tube(node, Vector3(0.18, -0.1, 0.05), 0.05, 0.4, Color(0.95, 0.8, 0.1))
			peel.rotation.z = 1.3
	var label := Label3D.new()
	label.text = title
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 0.6
	label.pixel_size = 0.003
	label.outline_size = 10
	node.add_child(label)
	foods.append({"node": node, "left": 40.0})


func _food_material(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _tube(parent: Node, pos: Vector3, radius: float, height: float, c: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	node.mesh = mesh
	node.position = pos
	node.material_override = _food_material(c, 0.25)
	parent.add_child(node)
	return node


func _blob(parent: Node, pos: Vector3, radius: float, c: Color, rough: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	node.mesh = mesh
	node.position = pos
	node.material_override = _food_material(c, rough)
	parent.add_child(node)
	return node


# ---------- menu ----------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	eye = ColorRect.new()
	eye.set_anchors_preset(Control.PRESET_FULL_RECT)
	eye.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lens := ShaderMaterial.new()
	lens.shader = load("res://scripts/fly_eye.gdshader")
	eye.material = lens
	eye.visible = false
	layer.add_child(eye)
	touch = TouchUI.new()
	touch.visible = false
	layer.add_child(touch)
	hud = Label.new()
	hud.position = Vector2(60, 24)
	hud.add_theme_font_size_override("font_size", 32)
	hud.add_theme_constant_override("outline_size", 8)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(hud)

	menu = CenterContainer.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(menu)
	var panel := PanelContainer.new()
	menu.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(520, 0)
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	var title := Label.new()
	title.text = "ZANNA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 80)
	box.add_child(title)
	_button(box, "PLAY SOLO", _start_solo)
	_button(box, "HOST (same Wi-Fi)", _host)
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "Host IP, e.g. 192.168.1.5"
	ip_edit.custom_minimum_size.y = 60
	box.add_child(ip_edit)
	_button(box, "JOIN", _join)
	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(status)


func _button(parent: Node, text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 72
	b.add_theme_font_size_override("font_size", 30)
	b.pressed.connect(action)
	parent.add_child(b)


func _local_ip() -> String:
	for ip in IP.get_local_addresses():
		if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172."):
			return ip
	return "?"


# ---------- start / stop ----------

func _start_solo() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_begin()
	_spawn(1)


func _host() -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(PORT, MAX_PLAYERS - 1) != OK:
		status.text = "Could not host"
		return
	multiplayer.multiplayer_peer = peer
	_begin()
	_spawn(1)


func _join() -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(ip_edit.text.strip_edges(), PORT) != OK:
		status.text = "Wrong IP"
		return
	multiplayer.multiplayer_peer = peer
	status.text = "Connecting..."


func _on_joined() -> void:
	_begin()
	_spawn(multiplayer.get_unique_id())


func _begin() -> void:
	playing = true
	score = 0
	score_float = 0.0
	damage = 0
	time_left = ROUND_TIME
	man.position = MAN_START
	man.anger = 0.0
	man.state = "walk"
	man.timer = 4.0
	for f in foods:
		f.left = 40.0
		f.node.scale = Vector3.ONE
	for b in breakables:
		b.visible = true
	menu.visible = false
	touch.visible = true


func _back_to_menu(message: String) -> void:
	playing = false
	for f in flies.values():
		f.queue_free()
	flies.clear()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	touch.reset()
	touch.visible = false
	eye.visible = false
	menu.visible = true
	menu_camera.current = true
	status.text = message
	hud.text = ""


func _spawn(id: int) -> void:
	if flies.has(id):
		return
	var fly := Fly.new()
	var index := flies.size() % COLORS.size()
	fly.color = COLORS[index]
	fly.is_local = id == multiplayer.get_unique_id()
	fly.position = Vector3(-1.5 + index, 3.5, 3.5)
	add_child(fly)
	flies[id] = fly


func _on_peer_connected(id: int) -> void:
	_spawn(id)


func _on_peer_disconnected(id: int) -> void:
	if flies.has(id):
		flies[id].queue_free()
		flies.erase(id)


# ---------- game loop ----------

func _physics_process(delta: float) -> void:
	if not playing:
		return
	var me := multiplayer.get_unique_id()
	if flies.has(me):
		var fly = flies[me]
		var keys := Vector2(
			float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
		var key_lift := float(Input.is_physical_key_pressed(KEY_SPACE)) - float(Input.is_physical_key_pressed(KEY_SHIFT))
		fly.move_input = (touch.move + keys).limit_length(1.0)
		fly.lift_input = clampf(touch.lift() + key_lift, -1.0, 1.0)
		fly.look(touch.look_delta)
		touch.look_delta = Vector2.ZERO
		if touch.view_pressed or Input.is_action_just_pressed("ui_focus_next"):
			touch.view_pressed = false
			fly.set_first_person(not fly.first_person)
			eye.visible = fly.first_person
		if multiplayer.get_peers().size() > 0:
			_receive_fly.rpc(fly.position, fly.yaw)
	if multiplayer.is_server():
		_run_rules(delta)


func _run_rules(delta: float) -> void:
	time_left -= delta
	var active := flies.values().filter(func(f): return f.stun <= 0.0)
	man.think(delta, active)
	for f in foods:
		if f.left <= 0.0:
			continue
		for fly in active:
			if fly.global_position.distance_to(f.node.global_position) < 0.6:
				var bite := minf(delta * 8.0, f.left)
				f.left -= bite
				score_float += bite
	score = int(score_float)
	var left: Array = foods.map(func(f): return f.left)
	var broken: Array = breakables.map(func(b): return not b.visible)
	_receive_world.rpc(man.position, man.rotation.y, man.swatter.global_position,
		man.state, man.aim, man.anger, left, broken, score, damage, time_left)
	if score >= GOAL:
		_finish.rpc("YOU WIN! Damage to his house: $%d" % damage)
	elif time_left <= 0.0:
		_finish.rpc("TIME UP! Food %d/%d" % [score, GOAL])


func _on_swat(point: Vector3) -> void:
	for id in flies:
		var fly = flies[id]
		var pos: Vector3 = fly.global_position
		if pos.distance_to(point) < man.RADIUS and fly.stun <= 0.0:
			if id == 1:
				fly.swatted()
			else:
				fly.stun = 2.0
				_swatted.rpc_id(id)
	for b in breakables:
		if b.visible and b.global_position.distance_to(point) < 1.3:
			b.visible = false
			damage += 150


func _process(delta: float) -> void:
	if not playing:
		return
	for f in foods:
		f.node.scale = Vector3.ONE * maxf(f.left / 40.0, 0.001)
		f.node.visible = f.left > 0.0
	hud.text = "FOOD %d/%d    TIME %d    DAMAGE $%d" % [score, GOAL, int(ceil(time_left)), damage]
	if multiplayer.is_server() and multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		hud.text += "\nYour IP: " + _local_ip()


# ---------- network ----------

@rpc("any_peer", "unreliable_ordered")
func _receive_fly(pos: Vector3, yaw: float) -> void:
	if not playing:
		return
	var id := multiplayer.get_remote_sender_id()
	_spawn(id)
	flies[id].target_pos = pos
	flies[id].target_yaw = yaw
	if multiplayer.is_server():
		flies[id].position = pos


@rpc("authority", "unreliable_ordered")
func _receive_world(man_pos: Vector3, man_yaw: float, swatter: Vector3, state: String,
		aim: Vector3, anger: float, left: Array, broken: Array, new_score: int,
		new_damage: int, new_time: float) -> void:
	if not playing:
		return
	man.position = man_pos
	man.rotation.y = man_yaw
	man.swatter.global_position = swatter
	man.show_state(state, aim, anger)
	for i in foods.size():
		foods[i].left = left[i]
	for i in breakables.size():
		breakables[i].visible = not broken[i]
	score = new_score
	damage = new_damage
	time_left = new_time


@rpc("authority", "reliable")
func _swatted() -> void:
	var me := multiplayer.get_unique_id()
	if flies.has(me):
		flies[me].swatted()


@rpc("authority", "call_local", "reliable")
func _finish(message: String) -> void:
	playing = false
	hud.text = message
	await get_tree().create_timer(4.0).timeout
	_back_to_menu(message)


# ---------- CI check ----------

func _smoke_test() -> void:
	_start_solo()
	for i in 30:
		await get_tree().physics_frame
	var fly = flies[1]
	fly.global_position = foods[0].node.global_position
	for i in 30:
		await get_tree().physics_frame
	var ate := score > 0
	fly.global_position = Vector3(0, 3, 2)
	for i in 600:
		await get_tree().physics_frame
	print("SMOKE ate=%s score=%d anger=%.2f" % [ate, score, man.anger])
	get_tree().quit(0 if ate and man.anger > 0.0 else 1)


# ---------- CI screenshots ----------

func _take_shots() -> void:
	await _snap("0_menu")
	_start_solo()
	var fly = flies[1]
	set_physics_process(false)
	await _snap("1_start")
	fly.global_position = Vector3(-1.9, 2.5, 0.8)
	fly.yaw = -0.45
	fly.pitch = -0.3
	await _snap("2_table")
	fly.set_first_person(true)
	eye.visible = true
	await _snap("3_fly_eye")
	fly.set_first_person(false)
	eye.visible = false
	fly.global_position = Vector3(3.5, 3.6, 4.8)
	fly.yaw = 0.55
	fly.pitch = -0.28
	await _snap("4_room")
	man.position = Vector3(3.6, 0, 1.2)
	man.rotation.y = atan2(0.6, -2.4)
	fly.global_position = Vector3(3.2, 3.3, 4.2)
	fly.yaw = 0.0
	fly.pitch = -0.05
	for i in 30:
		await get_tree().process_frame
	man.swatter.global_position = man.rest_point()
	await _snap("5_man")
	man.state = "walk"
	man.timer = 0.0
	for i in 40:
		man.think(1.0 / 60.0, [fly])
		await get_tree().process_frame
	await _snap("6_swat")
	man.state = "walk"
	man.show_state("walk", Vector3.ZERO, 0.5)
	man.swatter.visible = false
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 40
	cam.near = 0.02
	cam.current = true
	fly.global_position = Vector3(-4.5, 3.2, 2.5)
	fly.visual.rotation = Vector3.ZERO
	var angles := {"7a_fly_from_front": Vector3(0, 0.15, -0.8), "7b_fly_from_side": Vector3(0.8, 0.15, 0)}
	for label in angles:
		cam.position = fly.global_position + angles[label]
		cam.look_at(fly.global_position)
		await _snap(label)
	cam.position = man.position + Vector3(-1.2, 3.2, 3.6).rotated(Vector3.UP, man.rotation.y + PI)
	cam.look_at(man.position + Vector3(0, 2.4, 0))
	cam.fov = 55
	await _snap("7c_man_close")
	man.swatter.visible = true
	cam.position = Vector3(-7.2, 5.4, 5.4)
	cam.look_at(Vector3(1.0, 1.8, -2.5))
	cam.fov = 75
	await _snap("8_kitchen")
	get_tree().quit()


func _snap(name_: String) -> void:
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://shots")
	get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % name_)
	print("shot ", name_)
