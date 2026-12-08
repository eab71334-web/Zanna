extends Node3D
# Kitchen, round rules, menu and LAN co-op (the host decides food and swats).

const Fly := preload("res://scripts/fly.gd")
const Man := preload("res://scripts/man.gd")
const TouchUI := preload("res://scripts/touch_ui.gd")

const PORT := 24565
const ROUND_TIME := 150.0
const GOAL := 100
const MAX_PLAYERS := 4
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


func _ready() -> void:
	_build_kitchen()
	_build_ui()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_joined)
	multiplayer.connection_failed.connect(func(): _back_to_menu("Connection failed"))
	multiplayer.server_disconnected.connect(func(): _back_to_menu("Host left"))
	if "--smoke" in OS.get_cmdline_user_args():
		_smoke_test()


# ---------- world ----------

func _solid(pos: Vector3, size: Vector3, c: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mesh.material_override = mat
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	shape.shape = b
	body.add_child(shape)
	add_child(body)
	return body


func _build_kitchen() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.75, 0.9)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1, 0.95, 0.88)
	e.ambient_light_energy = 0.55
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	add_child(sun)

	# floor tiles, walls, ceiling
	_solid(Vector3(0, -0.5, 0), Vector3(16, 1, 12), Color(0.85, 0.8, 0.7))
	for x in range(-7, 8, 2):
		for z in range(-5, 6, 2):
			_solid(Vector3(x, 0.005, z), Vector3(1, 0.01, 1), Color(0.7, 0.35, 0.3))
	_solid(Vector3(0, 4, -6.25), Vector3(16, 8, 0.5), Color(0.95, 0.85, 0.55))
	_solid(Vector3(0, 4, 6.25), Vector3(16, 8, 0.5), Color(0.95, 0.85, 0.55))
	_solid(Vector3(-8.25, 4, 0), Vector3(0.5, 8, 12), Color(0.65, 0.85, 0.75))
	_solid(Vector3(8.25, 4, 0), Vector3(0.5, 8, 12), Color(0.65, 0.85, 0.75))
	_solid(Vector3(0, 8.25, 0), Vector3(16, 0.5, 12), Color(0.97, 0.97, 0.95))

	# table with legs
	_solid(Vector3(0, 1.9, -1), Vector3(5, 0.2, 2.8), Color(0.65, 0.4, 0.2))
	for x in [-2.3, 2.3]:
		for z in [-2.2, 0.2]:
			_solid(Vector3(x, 0.9, z), Vector3(0.2, 1.8, 0.2), Color(0.5, 0.3, 0.15))
	# counter, fridge, bin, shelf
	_solid(Vector3(-4.5, 1.0, -5.2), Vector3(5, 2.0, 1.6), Color(0.3, 0.55, 0.7))
	_solid(Vector3(6.8, 2.6, -4.8), Vector3(2.0, 5.2, 2.0), Color(0.9, 0.93, 0.95))
	_solid(Vector3(6.8, 0.7, 4.5), Vector3(1.4, 1.4, 1.4), Color(0.3, 0.35, 0.3))
	_solid(Vector3(-7.4, 3.6, 1.0), Vector3(1.2, 0.2, 4.0), Color(0.65, 0.4, 0.2))

	# things the man can break
	for p in [Vector3(-1.9, 2.3, -1.9), Vector3(1.9, 2.3, 0.0), Vector3(-5.5, 2.3, -5.0),
			Vector3(-3.0, 2.3, -5.0), Vector3(-7.4, 4.0, -0.3), Vector3(-7.4, 4.0, 2.3)]:
		breakables.append(_solid(p, Vector3(0.4, 0.6, 0.4), Color(0.2, 0.6, 0.85)))

	_add_food(Vector3(-0.9, 2.1, -1.2), Color(1.0, 0.75, 0.2), "PIZZA")
	_add_food(Vector3(1.0, 2.1, -0.7), Color(1.0, 0.5, 0.65), "CAKE")
	_add_food(Vector3(-4.3, 2.1, -5.0), Color(1.0, 0.5, 0.0), "JUICE")
	_add_food(Vector3(6.8, 1.5, 4.5), Color(0.5, 0.75, 0.2), "TRASH")
	_add_food(Vector3(-7.4, 3.8, 1.0), Color(0.9, 0.2, 0.2), "JAM")

	man = Man.new()
	man.position = Vector3(3.5, 0, 2.5)
	add_child(man)
	man.swat_hit.connect(_on_swat)


func _add_food(pos: Vector3, c: Color, title: String) -> void:
	var node := Node3D.new()
	node.position = pos
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.4
	cyl.bottom_radius = 0.45
	cyl.height = 0.2
	mesh.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mesh.material_override = mat
	node.add_child(mesh)
	var label := Label3D.new()
	label.text = title
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 0.55
	label.pixel_size = 0.005
	label.outline_size = 8
	node.add_child(label)
	add_child(node)
	foods.append({"node": node, "left": 40.0})


# ---------- menu ----------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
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
	man.position = Vector3(3.5, 0, 2.5)
	man.anger = 0.0
	man.state = "walk"
	man.timer = 4.0
	for f in foods:
		f.left = 40.0
		f.node.scale = Vector3.ONE
	for b in breakables:
		b.visible = true
		b.process_mode = Node.PROCESS_MODE_INHERIT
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
	menu.visible = true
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
			if fly.global_position.distance_to(f.node.global_position) < 0.65:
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
			b.process_mode = Node.PROCESS_MODE_DISABLED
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
		breakables[i].process_mode = Node.PROCESS_MODE_DISABLED if broken[i] else Node.PROCESS_MODE_INHERIT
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
