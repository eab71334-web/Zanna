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


func _view_center() -> Vector2:
	return Vector2(size.x - 110, 90)


func _jump_center() -> Vector2:
	return Vector2(size.x - 130, size.y - 130)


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
			elif landed and p.distance_to(_jump_center()) < 100:
				_jump_id = event.index
				jump_pressed = true
			elif p.x < size.x * 0.5:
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


func _draw() -> void:
	var font := get_theme_default_font()
	var faint := Color(1, 1, 1, 0.35)
	draw_line(Vector2(size.x * 0.5, size.y - 60), Vector2(size.x * 0.5, size.y - 10), faint, 3)
	if _speed_id != -1:
		var top := _origin - Vector2(0, SLIDE)
		draw_line(_origin, top, Color(0, 0, 0, 0.35), 22)
		draw_line(_origin, _origin.lerp(top, throttle), Color(1.0, 0.75, 0.15, 0.9), 22)
		draw_circle(_origin.lerp(top, throttle), 34, Color(1, 1, 1, 0.6))
		draw_string(font, top + Vector2(-80, -24), "%d%%" % int(throttle * 100), HORIZONTAL_ALIGNMENT_CENTER, 160, 30)
	else:
		draw_string(font, Vector2(40, size.y - 30), "SLIDE UP = SPEED", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, faint)
	draw_string(font, Vector2(size.x * 0.5 + 40, size.y - 30), "DRAG = TURN", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, faint)
	var buttons := [[_view_center(), "VIEW", 62, Color(0.2, 0.6, 1.0)]]
	if landed:
		buttons.append([_jump_center(), "JUMP", 85, Color(0.3, 0.9, 0.4)])
	elif dash_ready:
		buttons.append([_jump_center(), "DASH", 85, Color(1.0, 0.7, 0.1)])
	else:
		buttons.append([_jump_center(), "WAIT", 85, Color(0.55, 0.55, 0.55)])
	for b in buttons:
		draw_circle(b[0], b[2], Color(0, 0, 0, 0.5))
		draw_arc(b[0], b[2], 0.0, TAU, 48, b[3], 7.0)
		draw_string(font, b[0] + Vector2(-b[2], 11), b[1], HORIZONTAL_ALIGNMENT_CENTER, b[2] * 2, 32, Color.WHITE)
