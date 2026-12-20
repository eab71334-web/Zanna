extends Node3D
# Kitchen, round rules, menu and LAN co-op (the host decides food and swats).

const Kitchen := preload("res://scripts/kitchen.gd")
const Fly := preload("res://scripts/fly.gd")
const Man := preload("res://scripts/man.gd")
const TouchUI := preload("res://scripts/touch_ui.gd")
const Cosmetics := preload("res://scripts/cosmetics.gd")
const SAVE := "user://zanna.cfg"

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
var bar: Control
var food_bar: ProgressBar
var food_text: Label
var time_text: Label
var dmg_text: Label
var touch: Control
var breakables: Array[Node3D] = []
var eye: ColorRect
var hint: Label
var menu_camera: Camera3D
var kitchen: Node3D
var _was_broken: Array = []
var gas := 0.0
var coins := 0
var owned: Array = []
var hat := ""
var coins_label: Label
var hat_button: Button
var shop: Control
var shop_box: VBoxContainer
var hazard_hint := ""
var _crash: AudioStream = load("res://assets/sfx/crash.mp3")


func _ready() -> void:
	var quick := "--smoke" in OS.get_cmdline_user_args() or "--shots" in OS.get_cmdline_user_args()
	_build_loading()
	await _load_step(0.08, "Warming up the kitchen...", quick)
	_load_save()
	_build_world()
	await _load_step(0.55, "Hiding the cake...", quick)
	_build_ui()
	await _load_step(0.85, "Sharpening the swatter...", quick)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_joined)
	multiplayer.connection_failed.connect(func(): _back_to_menu("Connection failed"))
	multiplayer.server_disconnected.connect(func(): _back_to_menu("Host left"))
	await _load_step(1.0, "Ready!", quick)
	_finish_loading(quick)
	if "--smoke" in OS.get_cmdline_user_args():
		_smoke_test()
	elif "--shots" in OS.get_cmdline_user_args():
		_take_shots()


# ---------- loading screen ----------

var loading: Control
var load_bar: ProgressBar
var load_text: Label
var load_fly: TextureRect
var _load_shown := 0.0
var _load_goal := 0.0
const LOAD_TIPS := ["Flies taste with their feet.", "Dash through the air, but watch the dizziness.",
	"He hears buzzing nearby: stay quiet when he searches.", "A broken wing means a slower flight.",
	"Make him smash his own things for bonus coins."]


func _build_loading() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	loading = Control.new()
	loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading.theme = UIKit.make_theme()
	layer.add_child(loading)
	var art := TextureRect.new()
	art.texture = load("res://assets/ui/splash.png")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading.add_child(art)
	load_text = Label.new()
	load_text.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	load_text.grow_horizontal = Control.GROW_DIRECTION_BOTH
	load_text.grow_vertical = Control.GROW_DIRECTION_BEGIN
	load_text.position.y = -176
	load_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	load_text.add_theme_font_size_override("font_size", 30)
	loading.add_child(load_text)
	load_bar = ProgressBar.new()
	load_bar.show_percentage = false
	load_bar.max_value = 1.0
	load_bar.custom_minimum_size = Vector2(640, 30)
	load_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	load_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	load_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	load_bar.position.y = -70
	loading.add_child(load_bar)
	load_fly = TextureRect.new()
	load_fly.texture = load("res://assets/ui/emblem.png")
	load_fly.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	load_fly.custom_minimum_size = Vector2(72, 72)
	load_fly.size = Vector2(72, 72)
	load_fly.pivot_offset = Vector2(36, 36)
	loading.add_child(load_fly)


func _load_step(goal: float, text: String, quick: bool) -> void:
	_load_goal = goal
	load_text.text = text
	if quick:
		_load_shown = goal
	for i in (2 if quick else 14):
		await get_tree().process_frame
	_tick_loading(0.0)


func _tick_loading(delta: float) -> void:
	if loading == null or not is_instance_valid(loading):
		return
	_load_shown = move_toward(_load_shown, _load_goal, delta * 1.2)
	load_bar.value = _load_shown
	var width := load_bar.size.x
	var origin := load_bar.global_position
	load_fly.position = Vector2(origin.x + width * _load_shown - 36, origin.y - 58 + sin(Time.get_ticks_msec() * 0.012) * 6.0)
	load_fly.rotation = sin(Time.get_ticks_msec() * 0.008) * 0.25


func _finish_loading(quick: bool) -> void:
	var done := loading
	loading = null
	if quick:
		done.get_parent().queue_free()
		return
	var tw := create_tween()
	tw.tween_property(done, "modulate:a", 0.0, 0.6)
	tw.tween_callback(done.get_parent().queue_free)


# ---------- world ----------

func _build_world() -> void:
	kitchen = Kitchen.new()
	add_child(kitchen)
	breakables = kitchen.breakables
	for spot in kitchen.food_spots:
		_add_food(spot[0], spot[1])
	man = Man.new()
	man.position = MAN_START
	add_child(man)
	man.swat_hit.connect(_on_swat)
	man.thump.connect(_on_thump)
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
			var crumb := _blob(node, Vector3(0, -0.035, 0), 0.11, Color(0.96, 0.76, 0.32), 0.5)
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
	# where a fly stands on it: height above the node and how wide it is
	var stand: Array = {"PIZZA": [0.0, 0.35], "CAKE": [0.3, 0.34], "JUICE": [-0.11, 0.5],
		"JAM": [0.28, 0.28], "TRASH": [-0.02, 0.3]}[title]
	foods.append({"node": node, "left": 40.0, "top": stand[0], "radius": stand[1]})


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
	_build_bar(layer)
	touch = TouchUI.new()
	touch.theme = UIKit.make_theme()
	touch.visible = false
	layer.add_child(touch)
	hud = Label.new()
	hud.position = Vector2(60, 120)
	hud.add_theme_font_size_override("font_size", 32)
	hud.add_theme_constant_override("outline_size", 8)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(hud)

	hint = Label.new()
	hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint.position.y = 90
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 34)
	hint.add_theme_constant_override("outline_size", 8)
	hint.add_theme_color_override("font_color", Color(0.8, 1.0, 0.6))
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(hint)

	menu = Control.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(menu)
	menu.theme = UIKit.make_theme()
	hud.theme = menu.theme
	hint.theme = menu.theme
	# a soft dark fade on the left so the buttons read over the 3D kitchen
	var fade_tex := GradientTexture2D.new()
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.02, 0.07, 0.08, 0.92), Color(0.02, 0.07, 0.08, 0.7), Color(0.02, 0.07, 0.08, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	fade_tex.gradient = grad
	fade_tex.fill_from = Vector2(0, 0.5)
	fade_tex.fill_to = Vector2(1, 0.5)
	var fade := TextureRect.new()
	fade.texture = fade_tex
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.anchor_right = 0.58
	fade.offset_right = 0
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(fade)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	margin.custom_minimum_size.x = 600
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	menu.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(box)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/ui/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(520, 232)
	box.add_child(logo)
	var play := Button.new()
	play.text = "PLAY"
	play.custom_minimum_size = Vector2(0, 112)
	UIKit.style_play(play)
	play.pressed.connect(_start_solo)
	box.add_child(play)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	box.add_child(grid)
	var shop_open := Button.new()
	shop_open.text = "SHOP"
	shop_open.custom_minimum_size.y = 64
	shop_open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.style_accent(shop_open, Color(0.9, 0.4, 0.2))
	shop_open.pressed.connect(func(): _build_shop(); shop.visible = true)
	grid.add_child(shop_open)
	hat_button = Button.new()
	hat_button.custom_minimum_size.y = 64
	hat_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hat_button.clip_text = true
	hat_button.pressed.connect(_cycle_hat)
	grid.add_child(hat_button)
	var host := Button.new()
	host.text = "HOST"
	host.custom_minimum_size.y = 64
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.pressed.connect(_host)
	grid.add_child(host)
	var join := Button.new()
	join.text = "JOIN"
	join.custom_minimum_size.y = 64
	join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join.pressed.connect(_join)
	grid.add_child(join)
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "Host IP (same Wi-Fi), e.g. 192.168.1.5"
	ip_edit.custom_minimum_size.y = 52
	ip_edit.add_theme_font_size_override("font_size", 22)
	box.add_child(ip_edit)
	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 22)
	box.add_child(status)
	# coin purse, top right
	var purse := PanelContainer.new()
	purse.add_theme_stylebox_override("panel", UIKit.pill(Color(0.1, 0.22, 0.25, 0.92)))
	purse.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	purse.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	purse.position = Vector2(-30, 24)
	menu.add_child(purse)
	var purse_row := HBoxContainer.new()
	purse_row.add_theme_constant_override("separation", 12)
	purse.add_child(purse_row)
	var coin := Panel.new()
	coin.custom_minimum_size = Vector2(38, 38)
	coin.add_theme_stylebox_override("panel", UIKit.box(UIKit.GOLD, 19, Color(0.62, 0.3, 0.02), 4))
	purse_row.add_child(coin)
	coins_label = Label.new()
	coins_label.add_theme_font_size_override("font_size", 34)
	purse_row.add_child(coins_label)
	var credit := Label.new()
	credit.text = "Fly model: Lukas Hahn Graphics (CC BY 4.0), modified. Sounds: ElevenLabs. Font: Lilita One (OFL)."
	credit.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	credit.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	credit.grow_vertical = Control.GROW_DIRECTION_BEGIN
	credit.position = Vector2(-24, -14)
	credit.modulate = Color(1, 1, 1, 0.55)
	credit.add_theme_font_size_override("font_size", 15)
	menu.add_child(credit)
	_build_showcase()
	# shop screen
	shop = ColorRect.new()
	(shop as ColorRect).color = Color(0.03, 0.08, 0.09, 0.94)
	shop.theme = menu.theme
	shop.set_anchors_preset(Control.PRESET_FULL_RECT)
	shop.visible = false
	menu.add_child(shop)
	var shop_center := CenterContainer.new()
	shop_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shop.add_child(shop_center)
	shop_box = VBoxContainer.new()
	shop_box.custom_minimum_size.x = 700
	shop_box.add_theme_constant_override("separation", 10)
	shop_center.add_child(shop_box)
	_refresh_menu()


var show_fly: Fly
var _orbit := 0.0


# The menu background: a fly grooming itself on the pizza while the camera drifts around it.
func _build_showcase() -> void:
	var pizza: Vector3 = foods.filter(func(f): return f.radius == 0.35)[0].node.global_position
	show_fly = Fly.new()
	show_fly.is_local = false
	show_fly.color = Color(0.95, 0.75, 0.2)
	show_fly.hat_id = hat
	show_fly.position = pizza + Vector3(0, 0.15, 0.0)
	add_child(show_fly)
	show_fly.walking = true
	for c in show_fly.get_children():
		if c is Label3D:
			c.visible = false     # no player arrow in the menu
	menu_camera.fov = 38
	menu_camera.near = 0.02


func _orbit_menu(delta: float) -> void:
	if show_fly == null or not menu.visible:
		return
	_orbit += delta
	show_fly.walking = true
	show_fly.visible = true
	var a := 0.75 + sin(_orbit * 0.3) * 0.4
	var target := show_fly.global_position + Vector3(0, 0.03, 0)
	menu_camera.global_position = target + Vector3(sin(a) * 1.7, 0.42 + sin(_orbit * 0.2) * 0.05, -cos(a) * 1.7)
	menu_camera.look_at(target)
	# aim a little to the left of the fly so it sits in the right half, away from the buttons
	menu_camera.look_at(target - menu_camera.global_transform.basis.x * 0.55)


# Top bar: food progress, countdown clock and the damage bill, as tidy pills.
func _build_bar(layer: CanvasLayer) -> void:
	bar = Control.new()
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.theme = UIKit.make_theme()
	bar.visible = false
	layer.add_child(bar)
	var food := PanelContainer.new()
	food.add_theme_stylebox_override("panel", UIKit.pill(Color(0.09, 0.2, 0.23, 0.9)))
	food.position = Vector2(28, 20)
	bar.add_child(food)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	food.add_child(row)
	var icon := TextureRect.new()
	icon.texture = load("res://assets/ui/emblem.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(46, 46)
	row.add_child(icon)
	food_bar = ProgressBar.new()
	food_bar.show_percentage = false
	food_bar.max_value = GOAL
	food_bar.custom_minimum_size = Vector2(300, 34)
	food_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := UIKit.box(Color(0.5, 0.86, 0.3), 16)
	fill.shadow_size = 0
	fill.content_margin_top = 0
	fill.content_margin_bottom = 0
	food_bar.add_theme_stylebox_override("fill", fill)
	row.add_child(food_bar)
	food_text = Label.new()
	food_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	food_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	food_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	food_text.add_theme_font_size_override("font_size", 22)
	food_text.add_theme_color_override("font_color", Color.WHITE)
	food_text.add_theme_constant_override("outline_size", 6)
	food_text.add_theme_color_override("font_outline_color", Color(0.05, 0.1, 0.05))
	food_bar.add_child(food_text)
	var clock := PanelContainer.new()
	clock.add_theme_stylebox_override("panel", UIKit.pill(Color(0.07, 0.13, 0.15, 0.92)))
	clock.set_anchors_preset(Control.PRESET_CENTER_TOP)
	clock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	clock.position.y = 20
	bar.add_child(clock)
	time_text = Label.new()
	time_text.add_theme_font_size_override("font_size", 40)
	clock.add_child(time_text)
	var bill := PanelContainer.new()
	bill.add_theme_stylebox_override("panel", UIKit.pill(Color(0.36, 0.1, 0.1, 0.92)))
	bill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	bill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bill.position = Vector2(-28, 20)
	bar.add_child(bill)
	dmg_text = Label.new()
	dmg_text.add_theme_font_size_override("font_size", 34)
	bill.add_child(dmg_text)


func _load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE) == OK:
		coins = int(cfg.get_value("game", "coins", 0))
		owned = cfg.get_value("game", "owned", [])
		hat = str(cfg.get_value("game", "hat", ""))


func _write_save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "coins", coins)
	cfg.set_value("game", "owned", owned)
	cfg.set_value("game", "hat", hat)
	cfg.save(SAVE)


func _refresh_menu() -> void:
	coins_label.text = str(coins)
	hat_button.text = "HAT: %s" % Cosmetics.title(hat)
	if show_fly != null:
		show_fly.hat_id = hat


func _cycle_hat() -> void:
	var choices: Array = [""] + owned
	hat = choices[(choices.find(hat) + 1) % choices.size()]
	_write_save()
	_refresh_menu()


func _build_shop() -> void:
	for c in shop_box.get_children():
		c.queue_free()
	var title := Label.new()
	title.text = "SHOP     COINS: %d" % coins
	title.add_theme_font_size_override("font_size", 52)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shop_box.add_child(title)
	for item in Cosmetics.ITEMS:
		var b := Button.new()
		b.custom_minimum_size.y = 66
		b.add_theme_font_size_override("font_size", 28)
		if item.id in owned:
			b.text = "%s   (owned - tap to wear)" % item.name
			b.pressed.connect(func(): hat = item.id; _write_save(); _refresh_menu(); _build_shop())
		else:
			b.text = "%s   -   %d coins" % [item.name, item.price]
			b.disabled = coins < item.price
			b.pressed.connect(func():
				coins -= item.price
				owned.append(item.id)
				hat = item.id
				_write_save()
				_refresh_menu()
				_build_shop())
		shop_box.add_child(b)
	var close := Button.new()
	close.text = "BACK"
	close.custom_minimum_size.y = 72
	close.add_theme_font_size_override("font_size", 30)
	close.pressed.connect(func(): shop.visible = false)
	shop_box.add_child(close)
	var note := Label.new()
	note.text = "Earn coins by eating and by making him break his house."
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shop_box.add_child(note)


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
	_was_broken = []
	menu.visible = false
	if show_fly != null:
		show_fly.visible = false
	touch.visible = true


func _back_to_menu(message: String) -> void:
	playing = false
	for f in flies.values():
		f.queue_free()
	flies.clear()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	touch.reset()
	touch.visible = false
	bar.visible = false
	eye.visible = false
	hint.text = ""
	menu.visible = true
	_refresh_menu()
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
	if fly.is_local:
		fly.hat_id = hat
	fly.position = Vector3(-1.5 + index, 3.5, 3.5)
	add_child(fly)
	flies[id] = fly
	if fly.is_local:
		eye.visible = fly.first_person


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
		var keys := float(Input.is_physical_key_pressed(KEY_W))
		var turn := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		fly.throttle = clampf(touch.throttle + keys, 0.0, 1.0)
		if touch.jump_pressed or Input.is_physical_key_pressed(KEY_SPACE):
			fly.jump = true
			touch.jump_pressed = false
		fly.look(touch.look_delta + Vector2((turn + touch.steer) * 7.0, 0))
		touch.look_delta = Vector2.ZERO
		touch.landed = fly.walking
		touch.dash_ready = fly.dash_cool <= 0.0
		touch.dash_progress = 1.0 - fly.dash_cool / 6.0
		if touch.dash_pressed or Input.is_physical_key_pressed(KEY_SHIFT):
			touch.dash_pressed = false
			fly.start_dash()
		if touch.view_pressed or Input.is_action_just_pressed("ui_focus_next"):
			touch.view_pressed = false
			fly.set_first_person(not fly.first_person)
			eye.visible = fly.first_person
		if multiplayer.get_peers().size() > 0:
			_receive_fly.rpc(fly.position, fly.yaw, fly.walking, {"sq": fly.squashed, "hat": fly.hat_id, "wl": fly.wing_lost})
	if multiplayer.is_server():
		_run_rules(delta)


func _run_rules(delta: float) -> void:
	time_left -= delta
	var active := flies.values().filter(func(f): return f.stun <= 0.0)
	man.think(delta, active)
	for fly in active:
		var f = _food_at(fly)
		if f != null and fly.feeding == "suck":
			var bite := minf(delta * 10.0, f.left)
			f.left -= bite
			score_float += bite
	score = int(score_float)
	var left: Array = foods.map(func(f): return f.left)
	var broken: Array = breakables.map(func(b): return not b.visible)
	_receive_world.rpc(man.position, man.rotation.y, man.swatter.global_position,
		man.state, man.aim, man.anger, left, broken, score, damage, time_left,
		{"w": man.weapon, "cp": man.cloud_pos, "ca": man.cloud_age, "ms": man.missed, "s": man.searching})
	if score >= GOAL:
		_finish.rpc("YOU WIN!\n" + _damage_report())
	elif time_left <= 0.0:
		_finish.rpc("TIME UP! Food %d/%d\n%s" % [score, GOAL, _damage_report()])


func _on_swat(point: Vector3) -> void:
	man.missed = true
	for id in flies:
		var fly = flies[id]
		var pos: Vector3 = fly.global_position
		var reach: float = pos.distance_to(point)
		if reach < man.RADIUS and fly.stun <= 0.0:
			man.missed = false
			if reach > man.RADIUS * 0.55 and fly.wing_lost == "" and randf() < 0.6:
				# only the edge of the swatter caught it: a wing is torn off
				var local: Vector3 = fly.global_transform.basis.inverse() * (point - pos)
				var side := "R" if local.x > 0.0 else "L"
				if id == 1:
					fly.lose_wing(side)
				else:
					fly.stun = 0.6
					_wing_hit.rpc_id(id, side)
				continue
			if id == 1:
				fly.swatted()
			else:
				fly.stun = 2.0
				_swatted.rpc_id(id)
	for b in breakables:
		if b.visible and b.global_position.distance_to(point) < 1.3:
			b.visible = false
			damage += int(b.get_meta("price", 100))


func _process(delta: float) -> void:
	_tick_loading(delta)
	if not playing:
		_orbit_menu(delta)
		return
	_update_senses(delta)
	for f in foods:
		f.node.scale = Vector3.ONE * maxf(f.left / 40.0, 0.001)
		f.node.visible = f.left > 0.0
	_heat(delta)
	_crash_sounds()
	bar.visible = true
	food_bar.value = score
	food_text.text = "FOOD %d / %d" % [score, GOAL]
	var secs := int(ceil(time_left))
	time_text.text = "%d:%02d" % [secs / 60, secs % 60]
	time_text.add_theme_color_override("font_color", Color(1, 0.45, 0.35) if secs <= 20 else UIKit.CREAM)
	dmg_text.text = "DAMAGE $%d" % damage
	hud.text = ""
	if multiplayer.is_server() and multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		hud.text = "Your IP: " + _local_ip()


# Bug spray cloud and vacuum cleaner affect your own fly (every phone decides for itself).
func _hazards(fly, delta: float) -> void:
	hazard_hint = ""
	var in_gas: bool = man.cloud_age >= 0.0 and fly.global_position.distance_to(man.cloud_pos) < man.cloud_radius()
	if in_gas:
		gas += delta
		fly.dizzy = maxf(fly.dizzy, 0.4)
		hazard_hint = "POISON GAS! FLY OUT OF THE CLOUD!"
		if gas > 1.6 and fly.stun <= 0.0:
			fly.swatted()
			gas = 0.0
	else:
		gas = maxf(gas - delta * 0.5, 0.0)
	if man.shown_state() == "vac" and fly.stun <= 0.0:
		var to: Vector3 = man.aim - fly.global_position
		var d := to.length()
		var reach: float = man.VAC_RADIUS
		if d < reach:
			hazard_hint = "VACUUM! LAND ON A SURFACE OR FLY AWAY!"
			if d < 0.5:
				fly.swatted()
				fly.velocity = -to.normalized() * 3.0
			elif not fly.walking:
				var k: float = 1.0 - d / reach
				fly.pull = to.normalized() * (0.05 + 0.5 * k)


func _dust(at: Vector3) -> void:
	var puff := CPUParticles3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.09
	ball.height = 0.18
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.78, 0.74, 0.68, 0.7)
	grey.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	grey.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ball.material = grey
	puff.mesh = ball
	puff.amount = 36
	puff.lifetime = 1.1
	puff.one_shot = true
	puff.explosiveness = 1.0
	puff.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	puff.emission_sphere_radius = 0.3
	puff.direction = Vector3(0, 1, 0)
	puff.spread = 180.0
	puff.initial_velocity_min = 1.0
	puff.initial_velocity_max = 3.0
	puff.gravity = Vector3(0, -3.0, 0)
	puff.scale_amount_min = 0.5
	puff.scale_amount_max = 1.8
	add_child(puff)
	puff.global_position = at
	puff.emitting = true
	puff.finished.connect(puff.queue_free)


func _damage_report() -> String:
	var parts: Array = []
	for b in breakables:
		if not b.visible:
			parts.append("%s $%d" % [b.get_meta("title"), b.get_meta("price")])
	if parts.is_empty():
		return "He broke nothing. Total damage: $0"
	return "HE BROKE HIS OWN HOUSE: " + ", ".join(parts) + "\nTotal damage: $%d" % damage


# The angrier he is, the hotter and redder the room gets.
func _heat(delta: float) -> void:
	var k: float = man.anger
	kitchen.sun.light_color = Color(1.0, 0.93, 0.8).lerp(Color(1.0, 0.55, 0.4), k)
	kitchen.env.ambient_light_color = Color(0.85, 0.86, 0.95).lerp(Color(1.0, 0.6, 0.5), k * 0.8)
	for lamp in kitchen.lamps:
		if not lamp.has_meta("base"):
			lamp.set_meta("base", lamp.light_color)
		lamp.light_color = (lamp.get_meta("base") as Color).lerp(Color(1.0, 0.5, 0.35), k)


func _crash_sounds() -> void:
	if _was_broken.size() != breakables.size():
		_was_broken = breakables.map(func(b): return not b.visible)
	for i in breakables.size():
		var gone: bool = not breakables[i].visible
		if gone and not _was_broken[i]:
			var p := AudioStreamPlayer3D.new()
			p.stream = _crash
			p.unit_size = 6.0
			p.max_distance = 40.0
			add_child(p)
			p.global_position = breakables[i].global_position
			p.finished.connect(p.queue_free)
			p.play()
			man.say("broke")
			_dust(breakables[i].global_position)
			var tag := Label3D.new()
			tag.text = "-$%d" % int(breakables[i].get_meta("price", 100))
			tag.font_size = 120
			tag.outline_size = 24
			tag.modulate = Color(1.0, 0.25, 0.2)
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.no_depth_test = true
			tag.pixel_size = 0.006
			add_child(tag)
			tag.global_position = breakables[i].global_position + Vector3(0, 0.6, 0)
			var tw := create_tween()
			tw.tween_property(tag, "global_position:y", tag.global_position.y + 2.0, 1.6)
			tw.parallel().tween_property(tag, "modulate:a", 0.0, 1.6)
			tw.tween_callback(tag.queue_free)
		_was_broken[i] = gone


# The food within reach of a fly's mouth, or null.
func _food_at(fly):
	for f in foods:
		if f.left <= 0.0:
			continue
		var offset: Vector3 = fly.global_position - f.node.global_position
		var height: float = fly.global_position.y - (f.node.global_position.y + f.top)
		if Vector2(offset.x, offset.z).length() < f.radius + 0.15 and height > -0.15 and height < 0.45:
			return f
	return null


# Feeding for every fly, and a red rim when the swatter is aimed at you.
func _update_senses(delta: float) -> void:
	for other in flies.values():
		var food = _food_at(other)
		other.food_top = food.node.global_position.y + food.top if food != null else -INF
		other.feed(delta, food != null)
	var me := multiplayer.get_unique_id()
	if not flies.has(me):
		return
	var fly = flies[me]
	hint.text = hazard_hint if hazard_hint != "" else {"spit": "SPITTING SALIVA...", "suck": "SLURP! SUCKING UP FOOD", "": ""}[fly.feeding]
	var danger := 0.0
	if man.warning.visible and fly.global_position.distance_to(man.warning.global_position) < man.effect_radius() * 1.8:
		danger = 1.0
	(eye.material as ShaderMaterial).set_shader_parameter("danger", danger)
	# the red ball would fill your whole view from inside
	man.warning.transparency = 0.7 if fly.first_person and danger > 0.0 else 0.0


func _on_thump(point: Vector3) -> void:
	var me := multiplayer.get_unique_id()
	if flies.has(me):
		var d: float = flies[me].global_position.distance_to(point)
		flies[me].shake = maxf(flies[me].shake, clampf(1.6 - d / 5.0, 0.0, 1.5))


# ---------- network ----------

@rpc("any_peer", "unreliable_ordered")
func _receive_fly(pos: Vector3, yaw: float, walking: bool, extra: Dictionary) -> void:
	if not playing:
		return
	var id := multiplayer.get_remote_sender_id()
	_spawn(id)
	flies[id].target_pos = pos
	flies[id].target_yaw = yaw
	flies[id].walking = walking
	flies[id].squashed = extra["sq"]
	if extra.has("wl") and flies[id].wing_lost != extra["wl"]:
		flies[id].wing_lost = extra["wl"]
	if flies[id].hat_id != extra["hat"]:
		flies[id].hat_id = extra["hat"]
	if multiplayer.is_server():
		flies[id].position = pos


@rpc("authority", "unreliable_ordered")
func _receive_world(man_pos: Vector3, man_yaw: float, swatter: Vector3, state: String,
		aim: Vector3, anger: float, left: Array, broken: Array, new_score: int,
		new_damage: int, new_time: float, extra: Dictionary) -> void:
	if not playing:
		return
	man.weapon = extra["w"]
	man.cloud_pos = extra["cp"]
	man.cloud_age = extra["ca"]
	man.missed = extra["ms"]
	man.searching = extra["s"]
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
func _wing_hit(side: String) -> void:
	var me := multiplayer.get_unique_id()
	if flies.has(me):
		flies[me].lose_wing(side)


@rpc("authority", "reliable")
func _swatted() -> void:
	var me := multiplayer.get_unique_id()
	if flies.has(me):
		flies[me].swatted()


@rpc("authority", "call_local", "reliable")
func _finish(message: String) -> void:
	playing = false
	bar.visible = false
	var earned := int(score / 2.0) + int(damage / 100.0)
	coins += earned
	_write_save()
	_refresh_menu()
	message += "\n+%d coins" % earned
	hud.text = message
	await get_tree().create_timer(4.0).timeout
	_back_to_menu(message)


# ---------- CI check ----------

func _smoke_test() -> void:
	_start_solo()
	man.timer = 1000.0
	var fly = flies[1]
	# released above the table: it should settle down and walk
	fly.global_position = Vector3(0.3, 2.3, -0.6)
	await _frames(120)
	var landed: bool = fly.walking
	var from: Vector3 = fly.global_position
	touch.throttle = 1.0
	await _frames(20)
	var walked: float = fly.global_position.distance_to(from)
	touch.throttle = 0.0
	touch.jump_pressed = true
	await _frames(15)
	var jumped: bool = not fly.walking
	# on the pizza: spit, then suck
	fly.walking = false
	fly.global_position = foods[0].node.global_position + Vector3(0, 0.25, 0.1)
	await _frames(200)
	var ate := score > 0
	fly.global_position = Vector3(0, 3, 2)
	fly.walking = false
	man.timer = 0.0
	man.anger = 1.0
	for i in 1500:
		man.timer = minf(man.timer, 0.2)
		fly.stun = 0.0
		await get_tree().physics_frame
	print("SMOKE weapons=", man.used.keys(), " broke=", breakables.filter(func(b): return not b.visible).size())
	await _frames(100)
	print("SMOKE ate=%s landed=%s walked=%.2f jumped=%s score=%d anger=%.2f" % [ate, landed, walked, jumped, score, man.anger])
	get_tree().quit(0 if ate and landed and walked > 0.15 and jumped and man.anger > 0.0 else 1)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


# ---------- CI screenshots ----------

func _take_shots() -> void:
	_build_loading()
	load_text.text = "Hiding the cake..."
	_load_shown = 0.6
	_load_goal = 0.6
	await _snap("0_loading")
	loading.get_parent().queue_free()
	loading = null
	await _snap("0_menu")
	menu.visible = false
	touch.visible = true
	touch.landed = true
	bar.visible = true
	food_bar.value = 64
	food_text.text = "FOOD 64 / 100"
	time_text.text = "1:42"
	dmg_text.text = "DAMAGE $175"
	await _snap("0_touch_walk")
	touch.landed = false
	touch.dash_ready = true
	touch._speed_id = 0
	touch._origin = Vector2(200, 540)
	touch._finger = Vector2(236, 468)
	touch.throttle = 0.6
	await _snap("0_touch_fly")
	touch._speed_id = -1
	touch.throttle = 0.0
	touch.visible = false
	bar.visible = false
	menu.visible = true
	_start_solo()
	var fly = flies[1]
	man.timer = 1000.0
	await _pose(fly, Vector3(-0.4, 2.9, 3.6), 0.1, -0.25)
	await _snap("1_flying")
	var pizza: Vector3 = foods.filter(func(f): return f.radius == 0.35)[0].node.global_position
	await _pose(fly, pizza + Vector3(0, 0.2, 0.2), 0.0, -0.55)
	await _snap("2_spitting")
	for f in foods:
		f.left = 40.0
	await _frames(30)
	await _snap("3_sucking")
	for f in foods:
		f.left = 40.0
	fly.set_first_person(false)
	eye.visible = false
	fly.pitch = -0.45
	await _frames(30)
	await _snap("4_feeding_third_person")
	set_physics_process(false)
	var cam := Camera3D.new()
	add_child(cam)
	cam.near = 0.02
	cam.fov = 40
	cam.position = fly.global_position + Vector3(0.5, 0.03, -0.22)
	cam.look_at(fly.global_position)
	cam.current = true
	await _snap("5_feeding_side")
	for item in Cosmetics.ITEMS:
		fly.hat_id = item.id
		await _snap("9_hat_" + item.id)
	fly.hat_id = ""
	fly.walking = true
	fly.swatted()
	fly.stun = 1000.0
	cam.position = fly.global_position + Vector3(0.35, 0.3, -0.2)
	cam.look_at(fly.global_position)
	await _snap("9_squash")
	fly.squashed = false
	fly.stun = 0.0
	fly.walking = true
	fly._moving = 0.0
	cam.position = fly.global_position + Vector3(0.35, 0.2, -0.25)
	cam.look_at(fly.global_position)
	await _frames(40)
	await _snap("9_idle_groom")
	fly.lose_wing("L")
	fly.stun = 1000.0
	await _frames(20)
	await _snap("9_wing_lost")
	fly.stun = 0.0
	fly.wing_lost = ""
	fly.walking = true
	fly.set_process(false)
	fly.set_physics_process(false)
	fly.visual.rotation.z = 0.0
	fly.visual.rotation.y = 0.0
	fly.yaw = 0.0
	cam.position = fly.global_position + Vector3(0.4, 0.12, 0.0)
	cam.look_at(fly.global_position)
	for k in 4:
		fly._moving = 0.6
		fly._step = k * PI / 2.0
		fly._animate(0.2)
		await _snap("9_walk_%d" % k)
	# the man walking: three frames of his stride, filmed from the side
	man.position = Vector3(-3.0, 0, 2.6)
	man.rotation.y = -PI / 2
	var film := Camera3D.new()
	add_child(film)
	film.fov = 80
	film.position = Vector3(0.0, 2.6, 5.7)
	film.look_at(Vector3(0.0, 2.2, 2.6))
	film.current = true
	var shot := 0
	for i in 90:
		man.position.x += 3.0 * get_process_delta_time()
		if man.position.x > 3.0:
			man.position.x = -3.0
		await get_tree().process_frame
		if i in [50, 60, 70]:
			shot += 1
			await _snap("6_man_walk_%d" % shot)
	get_tree().quit()


func _pose(fly, pos: Vector3, yaw: float, pitch: float) -> void:
	fly.global_position = pos
	fly.velocity = Vector3.ZERO
	fly.walking = false
	fly.yaw = yaw
	fly.pitch = pitch
	await _frames(40)


func _snap(name_: String) -> void:
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://shots")
	get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % name_)
	print("shot ", name_)
