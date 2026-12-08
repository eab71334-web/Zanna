extends Control
# Left half: joystick. Right half: drag to look. Two buttons: up and down.

var move := Vector2.ZERO
var look_delta := Vector2.ZERO
var view_pressed := false

var _stick_id := -1
var _look_id := -1
var _origin := Vector2.ZERO
var _knob := Vector2.ZERO
var _held := {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _up_center() -> Vector2:
	return Vector2(size.x - 120, size.y - 260)


func _down_center() -> Vector2:
	return Vector2(size.x - 120, size.y - 110)


func _view_center() -> Vector2:
	return Vector2(size.x - 110, 90)


func lift() -> float:
	var value := 0.0
	for v in _held.values():
		value += v
	return clampf(value, -1.0, 1.0)


func reset() -> void:
	_stick_id = -1
	_look_id = -1
	move = Vector2.ZERO
	_held.clear()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		if event.pressed:
			if p.distance_to(_view_center()) < 65:
				view_pressed = true
			elif p.distance_to(_up_center()) < 75:
				_held[event.index] = 1.0
			elif p.distance_to(_down_center()) < 75:
				_held[event.index] = -1.0
			elif p.x < size.x * 0.45:
				_stick_id = event.index
				_origin = p
				_knob = p
			else:
				_look_id = event.index
		else:
			_held.erase(event.index)
			if event.index == _stick_id:
				_stick_id = -1
				move = Vector2.ZERO
			if event.index == _look_id:
				_look_id = -1
		queue_redraw()
	elif event is InputEventScreenDrag:
		if event.index == _stick_id:
			move = ((event.position - _origin) / 90.0).limit_length(1.0)
			_knob = _origin + move * 90.0
			queue_redraw()
		elif event.index == _look_id:
			look_delta += event.relative


func _draw() -> void:
	if _stick_id != -1:
		draw_circle(_origin, 90, Color(1, 1, 1, 0.15))
		draw_circle(_knob, 38, Color(1, 1, 1, 0.5))
	var font := get_theme_default_font()
	for pair in [[_up_center(), "UP"], [_down_center(), "DOWN"], [_view_center(), "VIEW"]]:
		draw_circle(pair[0], 65, Color(0, 0, 0, 0.35))
		draw_string(font, pair[0] + Vector2(-65, 10), pair[1], HORIZONTAL_ALIGNMENT_CENTER, 130, 28)
