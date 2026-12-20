extends Control
# Mobile controls, modelled on modern action games:
#  - left half: a floating stick that appears under the thumb (up = speed, sideways = steer)
#  - right half: drag anywhere to look around
#  - round glass buttons with icons: JUMP / DASH (bottom right) and VIEW (top right)

const SLIDE := 120.0          # stick travel (px) for full throttle / full steer
const DEAD := 0.12
const ORANGE := Color(1.0, 0.66, 0.12)
const GREEN := Color(0.32, 0.86, 0.4)
const BLUE := Color(0.3, 0.7, 1.0)
const INK := Color(0.08, 0.04, 0.05)

var throttle := 0.0
var steer := 0.0
var look_delta := Vector2.ZERO
var view_pressed := false
var jump_pressed := false
var dash_pressed := false
var dash_ready := true
var dash_progress := 1.0
var landed := false

var _speed_id := -1
var _look_id := -1
var _jump_id := -1
var _view_id := -1
var _origin := Vector2.ZERO
var _finger := Vector2.ZERO
var _look_origin := Vector2.ZERO
var _look_pos := Vector2.ZERO
var _since_shown := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visibility_changed.connect(func(): _since_shown = 0.0)


func _vs() -> Vector2:
	# the layer's own size can stay zero under a CanvasLayer, so ask the viewport
	return get_viewport_rect().size


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_since_shown += delta
		queue_redraw()


func _view_center() -> Vector2:
	return Vector2(_vs().x - 100, 84)


func _jump_center() -> Vector2:
	return Vector2(_vs().x - 150, _vs().y - 150)


func _rest_stick() -> Vector2:
	return Vector2(190, _vs().y - 170)


func reset() -> void:
	_speed_id = -1
	_look_id = -1
	_jump_id = -1
	_view_id = -1
	throttle = 0.0
	steer = 0.0
	jump_pressed = false
	queue_redraw()


func _buzz() -> void:
	Input.vibrate_handheld(18)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		if event.pressed:
			if p.distance_to(_view_center()) < 75:
				_view_id = event.index
				view_pressed = true
				_buzz()
			elif p.distance_to(_jump_center()) < 112:
				_jump_id = event.index
				if landed:
					jump_pressed = true
					_buzz()
				elif dash_ready:
					dash_pressed = true
					_buzz()
			elif p.x < _vs().x * 0.5:
				_speed_id = event.index
				# the stick stays fully on screen even if the thumb lands near an edge
				_origin = Vector2(clampf(p.x, SLIDE + 24.0, _vs().x * 0.5 - 40.0), clampf(p.y, SLIDE + 60.0, _vs().y - SLIDE - 24.0))
				_finger = p
				throttle = 0.0
				steer = 0.0
			else:
				_look_id = event.index
				_look_origin = p
				_look_pos = p
		else:
			if event.index == _speed_id:
				_speed_id = -1
				throttle = 0.0
				steer = 0.0
			if event.index == _look_id:
				_look_id = -1
			if event.index == _jump_id:
				_jump_id = -1
			if event.index == _view_id:
				_view_id = -1
	elif event is InputEventScreenDrag:
		if event.index == _speed_id:
			_finger = event.position
			var d := (_finger - _origin) / SLIDE
			throttle = clampf(-d.y, 0.0, 1.0)
			var side := clampf(d.x, -1.0, 1.0)
			steer = 0.0 if absf(side) < DEAD else (side - signf(side) * DEAD) / (1.0 - DEAD)
		elif event.index == _look_id:
			_look_pos = event.position
			look_delta += event.relative


# ---------- drawing ----------

func _label(font: Font, pos: Vector2, text: String, width: float, size_px: int, color: Color = Color.WHITE) -> void:
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size_px, 8, Color(INK, 0.95))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size_px, color)


func _glass(at: Vector2, radius: float, accent: Color, down: bool) -> void:
	draw_circle(at + Vector2(0, 7), radius, Color(0, 0, 0, 0.28))
	draw_circle(at, radius, Color(0.05, 0.1, 0.12, 0.62) if not down else Color(accent.r * 0.5, accent.g * 0.5, accent.b * 0.5, 0.85))
	draw_arc(at, radius - 6.0, PI * 1.12, PI * 1.88, 28, Color(1, 1, 1, 0.22), 6.0)       # top gloss
	draw_arc(at, radius, 0.0, TAU, 64, accent, 6.0)
	draw_arc(at, radius + 4.0, 0.0, TAU, 64, Color(INK, 0.7), 3.0)


func _icon_up(c: Vector2, r: float, col: Color) -> void:
	# two stacked chevrons = "go up"
	for k in 2:
		var y := c.y + r * (0.32 - 0.62 * k)
		draw_polyline(PackedVector2Array([Vector2(c.x - r * 0.6, y + r * 0.38), Vector2(c.x, y - r * 0.12), Vector2(c.x + r * 0.6, y + r * 0.38)]), col, r * 0.2, true)


func _icon_bolt(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array([Vector2(0.18, -1.0), Vector2(-0.52, 0.12), Vector2(-0.06, 0.12), Vector2(-0.22, 1.0), Vector2(0.54, -0.22), Vector2(0.08, -0.22)])
	for i in pts.size():
		pts[i] = c + pts[i] * r * 0.9
	draw_colored_polygon(pts, col)
	pts.append(pts[0])
	draw_polyline(pts, Color(INK, 0.8), 3.0, true)


func _icon_eye(c: Vector2, r: float, col: Color) -> void:
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	for i in 17:
		var t := -1.0 + i * 0.125
		top.append(c + Vector2(t * r, -(1.0 - t * t) * r * 0.55))
		bottom.append(c + Vector2(t * r, (1.0 - t * t) * r * 0.55))
	draw_polyline(top, col, r * 0.16, true)
	draw_polyline(bottom, col, r * 0.16, true)
	draw_circle(c, r * 0.3, col)


func _draw() -> void:
	var font := get_theme_default_font()
	var vs := _vs()
	var fade := clampf((9.0 - _since_shown) / 1.5, 0.0, 1.0)      # first-seconds hints fade away

	# --- left: stick ---
	if _speed_id != -1:
		var offset := (_finger - _origin).limit_length(SLIDE)
		draw_circle(_origin, SLIDE + 14.0, Color(0, 0, 0, 0.3))
		draw_arc(_origin, SLIDE + 14.0, 0.0, TAU, 64, Color(1, 1, 1, 0.4), 4.0)
		if throttle > 0.01:
			draw_arc(_origin, SLIDE + 14.0, -PI / 2.0, -PI / 2.0 + TAU * throttle, 64, ORANGE, 8.0)
		draw_circle(_origin + offset + Vector2(0, 6), 56, Color(0, 0, 0, 0.3))
		draw_circle(_origin + offset, 56, Color(1, 1, 1, 0.92))
		draw_circle(_origin + offset, 44, ORANGE if throttle > 0.02 else Color(0.82, 0.86, 0.9))
		draw_arc(_origin + offset, 56, 0.0, TAU, 40, INK, 4.0)
	else:
		var rest := _rest_stick()
		draw_circle(rest, SLIDE + 14.0, Color(0, 0, 0, 0.22))
		draw_arc(rest, SLIDE + 14.0, 0.0, TAU, 64, Color(1, 1, 1, 0.3), 4.0)
		draw_circle(rest, 46, Color(1, 1, 1, 0.5))
		_icon_up(rest, 30.0, Color(INK, 0.85))
		_label(font, rest + Vector2(-140, -SLIDE - 34), "SLIDE UP TO FLY", 280.0, 26, Color(1, 1, 1, 0.55 + 0.4 * fade))

	# --- right: look ---
	if _look_id != -1:
		draw_arc(_look_origin, 52.0, 0.0, TAU, 40, Color(BLUE, 0.55), 5.0)
		draw_circle(_look_pos, 26.0, Color(BLUE, 0.55))
	elif fade > 0.0:
		var m := Vector2(vs.x * 0.75, vs.y * 0.55)
		draw_circle(m, 54.0, Color(0, 0, 0, 0.22 * fade))
		draw_arc(m, 54.0, 0.0, TAU, 48, Color(BLUE, 0.7 * fade), 5.0)
		draw_polyline(PackedVector2Array([m + Vector2(-26, 0), m + Vector2(26, 0)]), Color(1, 1, 1, 0.8 * fade), 5.0)
		draw_colored_polygon(PackedVector2Array([m + Vector2(-34, 0), m + Vector2(-16, -14), m + Vector2(-16, 14)]), Color(1, 1, 1, 0.8 * fade))
		draw_colored_polygon(PackedVector2Array([m + Vector2(34, 0), m + Vector2(16, -14), m + Vector2(16, 14)]), Color(1, 1, 1, 0.8 * fade))
		_label(font, m + Vector2(-110, 96), "DRAG TO LOOK", 220.0, 26, Color(1, 1, 1, fade))

	# --- buttons ---
	_glass(_view_center(), 56.0, BLUE, _view_id != -1)
	_icon_eye(_view_center(), 28.0, Color.WHITE)
	_label(font, _view_center() + Vector2(-60, 94), "VIEW", 120.0, 22, Color(1, 1, 1, 0.9))
	var jc := _jump_center()
	if landed:
		_glass(jc, 82.0, GREEN, _jump_id != -1)
		_icon_up(jc, 42.0, GREEN.lightened(0.5))
		_label(font, jc + Vector2(-80, 122), "TAKE OFF", 160.0, 24)
	else:
		var armed := dash_ready
		_glass(jc, 82.0, ORANGE if armed else Color(0.55, 0.57, 0.6), _jump_id != -1 and armed)
		if not armed:
			draw_arc(jc, 82.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(dash_progress, 0.0, 1.0), 64, ORANGE, 8.0)
		_icon_bolt(jc, 42.0, Color(1.0, 0.86, 0.3) if armed else Color(0.7, 0.72, 0.75))
		_label(font, jc + Vector2(-80, 122), "DASH" if armed else "RECHARGING", 160.0, 24, Color.WHITE if armed else Color(1, 1, 1, 0.7))
