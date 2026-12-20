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
	return Vector2(_vs().x - 350, _vs().y - 105)


func _jump_center() -> Vector2:
	return Vector2(_vs().x - 170, _vs().y - 170)


func _rest_stick() -> Vector2:
	return Vector2(205, _vs().y - 180)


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
			if p.distance_to(_view_center()) < 72:
				_view_id = event.index
				view_pressed = true
				_buzz()
			elif p.distance_to(_jump_center()) < 120:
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

var _cap_box: StyleBoxFlat


func _label(font: Font, pos: Vector2, text: String, width: float, size_px: int, color: Color = Color.WHITE) -> void:
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size_px, 8, Color(INK, 0.95))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size_px, color)


# a small dark rounded tag under a button or in the middle of the screen
func _caption(font: Font, center: Vector2, text: String, size_px: int = 22, alpha: float = 1.0) -> void:
	if _cap_box == null:
		_cap_box = StyleBoxFlat.new()
		_cap_box.set_corner_radius_all(20)
		_cap_box.border_color = Color(1, 1, 1, 0.18)
		_cap_box.set_border_width_all(2)
	_cap_box.bg_color = Color(0.04, 0.09, 0.1, 0.72 * alpha)
	_cap_box.border_color = Color(1, 1, 1, 0.18 * alpha)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x + 34.0
	var h := float(size_px) + 18.0
	draw_style_box(_cap_box, Rect2(center - Vector2(w / 2.0, h / 2.0), Vector2(w, h)))
	draw_string(font, center + Vector2(-w / 2.0, size_px * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER, w, size_px, Color(1, 1, 1, alpha))


func _glass(at: Vector2, radius: float, accent: Color, down: bool) -> void:
	if down:
		radius *= 0.93
	draw_circle(at + Vector2(0, 8), radius + 2.0, Color(0, 0, 0, 0.3))                          # drop shadow
	draw_arc(at, radius + 5.0, 0.0, TAU, 64, Color(accent, 0.2), 16.0)                          # soft glow
	draw_circle(at, radius, Color(0.04, 0.08, 0.1, 0.78))                                       # body
	draw_circle(at, radius - 8.0, Color(accent.r * 0.45, accent.g * 0.45, accent.b * 0.45, 0.55 if down else 0.28))
	draw_circle(at - Vector2(0, radius * 0.32), radius * 0.6, Color(1, 1, 1, 0.07))             # sheen
	draw_arc(at, radius, 0.0, TAU, 64, accent.lightened(0.15) if down else accent, 7.0)
	draw_arc(at, radius - 11.0, 0.0, TAU, 64, Color(1, 1, 1, 0.16), 2.0)
	draw_arc(at, radius + 5.0, 0.0, TAU, 64, Color(INK, 0.75), 3.0)


func _chevron(c: Vector2, r: float, dir: float, col: Color, w: float) -> void:
	# dir: angle the chevron points to (-PI/2 = up)
	var tip := c + Vector2(cos(dir), sin(dir)) * r
	var a := dir + PI * 0.78
	var b := dir - PI * 0.78
	draw_polyline(PackedVector2Array([tip + Vector2(cos(a), sin(a)) * r * 1.2, tip, tip + Vector2(cos(b), sin(b)) * r * 1.2]), col, w, true)


func _icon_up(c: Vector2, r: float, col: Color) -> void:
	_chevron(c + Vector2(0, r * 0.45), r * 0.5, -PI / 2.0, col, r * 0.22)
	_chevron(c - Vector2(0, r * 0.25), r * 0.5, -PI / 2.0, col, r * 0.22)


func _icon_bolt(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array([Vector2(0.18, -1.0), Vector2(-0.52, 0.12), Vector2(-0.06, 0.12), Vector2(-0.22, 1.0), Vector2(0.54, -0.22), Vector2(0.08, -0.22)])
	for i in pts.size():
		pts[i] = c + pts[i] * r
	draw_colored_polygon(pts, col)
	pts.append(pts[0])
	draw_polyline(pts, Color(INK, 0.85), 3.5, true)


func _icon_eye(c: Vector2, r: float, col: Color) -> void:
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	for i in 17:
		var t := -1.0 + i * 0.125
		top.append(c + Vector2(t * r, -(1.0 - t * t) * r * 0.55))
		bottom.append(c + Vector2(t * r, (1.0 - t * t) * r * 0.55))
	draw_polyline(top, col, r * 0.17, true)
	draw_polyline(bottom, col, r * 0.17, true)
	draw_circle(c, r * 0.3, col)


func _draw_stick(at: Vector2, thumb: Vector2, active: bool) -> void:
	var r := SLIDE + 14.0
	draw_circle(at + Vector2(0, 6), r, Color(0, 0, 0, 0.22))
	draw_circle(at, r, Color(0.04, 0.08, 0.1, 0.55 if active else 0.4))
	draw_circle(at, r - 36.0, Color(1, 1, 1, 0.05))
	draw_arc(at, r, 0.0, TAU, 72, Color(1, 1, 1, 0.5 if active else 0.32), 4.0)
	draw_arc(at, r + 4.0, 0.0, TAU, 72, Color(INK, 0.6), 3.0)
	var lit := Color(ORANGE, 0.95) if (active and throttle > 0.05) else Color(1, 1, 1, 0.4)
	_chevron(at + Vector2(0, -r + 30.0), 11.0, -PI / 2.0, lit, 6.0)
	_chevron(at + Vector2(0, r - 30.0), 11.0, PI / 2.0, Color(1, 1, 1, 0.3), 5.0)
	_chevron(at + Vector2(-r + 30.0, 0), 11.0, PI, Color(1, 1, 1, 0.3), 5.0)
	_chevron(at + Vector2(r - 30.0, 0), 11.0, 0.0, Color(1, 1, 1, 0.3), 5.0)
	if active and throttle > 0.01:
		draw_arc(at, r + 2.0, -PI / 2.0, -PI / 2.0 + TAU * throttle, 72, ORANGE, 8.0)
	# thumb
	draw_circle(thumb + Vector2(0, 7), 50.0, Color(0, 0, 0, 0.35))
	draw_circle(thumb, 50.0, Color(1, 1, 1, 0.95))
	var core := ORANGE if (active and throttle > 0.02) else Color(0.78, 0.84, 0.88)
	draw_circle(thumb, 40.0, core.darkened(0.12))
	draw_circle(thumb - Vector2(0, 6), 30.0, core.lightened(0.2))
	draw_arc(thumb, 50.0, 0.0, TAU, 48, INK, 4.0)


func _draw() -> void:
	var font := get_theme_default_font()
	var vs := _vs()
	var fade := clampf((9.0 - _since_shown) / 1.5, 0.0, 1.0)      # first-seconds hint fades away

	# --- left: stick ---
	if _speed_id != -1:
		_draw_stick(_origin, _origin + (_finger - _origin).limit_length(SLIDE), true)
	else:
		_draw_stick(_rest_stick(), _rest_stick(), false)

	# --- right: look feedback while dragging ---
	if _look_id != -1:
		draw_arc(_look_origin, 54.0, 0.0, TAU, 40, Color(BLUE, 0.6), 5.0)
		draw_circle(_look_pos, 26.0, Color(BLUE, 0.5))
		draw_circle(_look_origin, 8.0, Color(BLUE, 0.6))

	# --- buttons ---
	var vc := _view_center()
	_glass(vc, 52.0, BLUE, _view_id != -1)
	_icon_eye(vc, 27.0, Color.WHITE)
	_caption(font, vc + Vector2(0, 86), "VIEW", 20)
	var jc := _jump_center()
	if landed:
		_glass(jc, 90.0, GREEN, _jump_id != -1)
		_icon_up(jc, 46.0, GREEN.lightened(0.55))
		_caption(font, jc + Vector2(0, 124), "TAKE OFF", 24)
	else:
		var armed := dash_ready
		_glass(jc, 90.0, ORANGE if armed else Color(0.55, 0.57, 0.6), _jump_id != -1 and armed)
		if not armed:
			draw_arc(jc, 90.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(dash_progress, 0.0, 1.0), 64, ORANGE, 9.0)
		_icon_bolt(jc, 44.0, Color(1.0, 0.86, 0.3) if armed else Color(0.7, 0.72, 0.75))
		_caption(font, jc + Vector2(0, 124), "DASH" if armed else "RECHARGING", 24)

	# --- one-time hint, a neat tag at the bottom centre ---
	if fade > 0.0:
		_caption(font, Vector2(vs.x * 0.5, vs.y - 44), "LEFT THUMB: FLY      RIGHT THUMB: LOOK", 22, fade)
