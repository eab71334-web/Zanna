extends Control
# Screen split in two. Left half: press and slide up to speed up, slide down to slow down.
# Right half: drag to turn and look. JUMP appears while walking.

const SLIDE := 230.0      # finger travel for full speed

var throttle := 0.0
var look_delta := Vector2.ZERO
var view_pressed := false
var jump_pressed := false
var dash_pressed := false
var dash_ready := true
var landed := false:
	set(value):
		if value != landed:
			landed = value
			queue_redraw()

var _speed_id := -1
var _look_id := -1
var _jump_id := -1
var _origin := Vector2.ZERO
var _finger := Vector2.ZERO


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _vs() -> Vector2:
	# the layer's own size can stay zero under a CanvasLayer, so ask the viewport
	return get_viewport_rect().size


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _view_center() -> Vector2:
	return Vector2(_vs().x - 110, 90)


func _jump_center() -> Vector2:
	return Vector2(_vs().x - 130, _vs().y - 130)


func reset() -> void:
	_speed_id = -1
	_look_id = -1
	_jump_id = -1
	throttle = 0.0
	jump_pressed = false
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		if event.pressed:
			if p.distance_to(_view_center()) < 65:
				view_pressed = true
			elif p.distance_to(_jump_center()) < 105:
				_jump_id = event.index
				if landed:
					jump_pressed = true
				elif dash_ready:
					dash_pressed = true
			elif p.x < _vs().x * 0.5:
				_speed_id = event.index
				_origin = p
				_finger = p
				throttle = 0.0
			else:
				_look_id = event.index
		else:
			if event.index == _speed_id:
				_speed_id = -1
				throttle = 0.0
			if event.index == _look_id:
				_look_id = -1
			if event.index == _jump_id:
				_jump_id = -1
		queue_redraw()
	elif event is InputEventScreenDrag:
		if event.index == _speed_id:
			_finger = event.position
			throttle = clampf((_origin.y - _finger.y) / SLIDE, 0.0, 1.0)
			queue_redraw()
		elif event.index == _look_id:
			look_delta += event.relative


func _label(font: Font, pos: Vector2, text: String, width: float, size_px: int, color: Color = Color.WHITE) -> void:
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size_px, 8, Color(0.1, 0.05, 0.06, 0.95))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size_px, color)


func _button(font: Font, at: Vector2, radius: float, text: String, color: Color, subtitle: String = "") -> void:
	draw_circle(at + Vector2(0, 6), radius, Color(0, 0, 0, 0.35))            # shadow
	draw_circle(at, radius, Color(color.r, color.g, color.b, 0.88))
	draw_circle(at - Vector2(0, radius * 0.28), radius * 0.62, Color(1, 1, 1, 0.16))   # gloss
	draw_arc(at, radius, 0.0, TAU, 56, Color(0.1, 0.05, 0.06), 7.0)
	draw_arc(at, radius - 8.0, 0.0, TAU, 56, Color(1, 1, 1, 0.55), 3.0)
	_label(font, at + Vector2(-radius, 12 if subtitle == "" else 2), text, radius * 2.0, 38 if radius > 70 else 28)
	if subtitle != "":
		_label(font, at + Vector2(-radius, 34), subtitle, radius * 2.0, 18, Color(1, 1, 1, 0.9))


func _draw() -> void:
	var font := get_theme_default_font()
	var hint := Color(1, 1, 1, 0.8)
	if _speed_id != -1:
		var top := _origin - Vector2(0, SLIDE)
		draw_line(_origin, top, Color(0, 0, 0, 0.45), 26)
		draw_line(_origin, _origin.lerp(top, throttle), Color(1.0, 0.75, 0.15, 0.95), 26)
		draw_circle(_origin.lerp(top, throttle), 38, Color(1, 1, 1, 0.8))
		draw_arc(_origin.lerp(top, throttle), 38, 0.0, TAU, 40, Color(0.1, 0.05, 0.06), 5.0)
		_label(font, top + Vector2(-80, -26), "%d%%" % int(throttle * 100), 160.0, 34)
	else:
		# a visible zone for the speed finger, so it is clear where to press
		var zone := Vector2(150, _vs().y - 170)
		draw_circle(zone, 80, Color(0, 0, 0, 0.3))
		draw_arc(zone, 80, 0.0, TAU, 48, Color(1.0, 0.75, 0.15, 0.9), 6.0)
		draw_colored_polygon(PackedVector2Array([zone + Vector2(0, -44), zone + Vector2(-30, -6), zone + Vector2(30, -6)]), Color(1.0, 0.75, 0.15, 0.95))
		draw_colored_polygon(PackedVector2Array([zone + Vector2(0, 44), zone + Vector2(-30, 6), zone + Vector2(30, 6)]), Color(1, 1, 1, 0.55))
		_label(font, zone + Vector2(-110, 118), "SLIDE UP = SPEED", 220.0, 24, hint)
	# turn zone on the right half
	var turn := Vector2(_vs().x * 0.5 + 170, _vs().y - 170)
	draw_circle(turn, 80, Color(0, 0, 0, 0.3))
	draw_arc(turn, 80, 0.0, TAU, 48, Color(0.3, 0.75, 1.0, 0.9), 6.0)
	draw_colored_polygon(PackedVector2Array([turn + Vector2(-48, 0), turn + Vector2(-12, -26), turn + Vector2(-12, 26)]), Color(0.3, 0.75, 1.0, 0.95))
	draw_colored_polygon(PackedVector2Array([turn + Vector2(48, 0), turn + Vector2(12, -26), turn + Vector2(12, 26)]), Color(0.3, 0.75, 1.0, 0.95))
	_label(font, turn + Vector2(-110, 118), "DRAG = TURN", 220.0, 24, hint)
	_button(font, _view_center(), 62.0, "VIEW", Color(0.2, 0.6, 1.0))
	if landed:
		_button(font, _jump_center(), 88.0, "JUMP", Color(0.25, 0.8, 0.35), "take off")
	elif dash_ready:
		_button(font, _jump_center(), 88.0, "DASH", Color(1.0, 0.65, 0.1), "speed burst")
	else:
		_button(font, _jump_center(), 88.0, "WAIT", Color(0.5, 0.5, 0.52))
