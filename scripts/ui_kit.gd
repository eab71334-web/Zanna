class_name UIKit
extends RefCounted
# Shared look for every screen: chunky rounded font, warm cream text, teal panels, orange accents.

const CREAM := Color(1.0, 0.95, 0.8)
const INK := Color(0.1, 0.05, 0.06)
const TEAL := Color(0.09, 0.2, 0.23)
const ORANGE := Color(1.0, 0.62, 0.1)
const GOLD := Color(1.0, 0.8, 0.15)

static var _font: Font


static func font() -> Font:
	if _font == null:
		_font = load("res://assets/fonts/LilitaOne-Regular.ttf")
	return _font


static func box(color: Color, radius: int = 20, border: Color = Color(0, 0, 0, 0), border_w: int = 0, lift: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(border_w)
	if lift > 0:
		# thick darker bottom edge = a pressable 3D key
		s.border_width_bottom = border_w + lift
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 10
	s.content_margin_bottom = 10 + lift
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 10
	s.shadow_offset = Vector2(0, 6)
	return s


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 28
	t.set_color("font_color", "Label", CREAM)
	t.set_constant("outline_size", "Label", 0)
	# buttons
	var face := Color(0.17, 0.36, 0.4)
	var edge := Color(0.07, 0.17, 0.2)
	t.set_stylebox("normal", "Button", box(face, 18, edge, 2, 6))
	t.set_stylebox("hover", "Button", box(face.lightened(0.12), 18, edge, 2, 6))
	t.set_stylebox("pressed", "Button", box(face.darkened(0.12), 18, edge, 2, 2))
	t.set_stylebox("disabled", "Button", box(Color(0.22, 0.26, 0.27), 18, Color(0.12, 0.14, 0.15), 2, 6))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "Button", CREAM)
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.35))
	# panels
	t.set_stylebox("panel", "PanelContainer", box(Color(0.05, 0.12, 0.14, 0.82), 28, Color(1, 1, 1, 0.14), 2))
	# text field
	var field := box(Color(0.04, 0.09, 0.1, 0.9), 14, Color(1, 1, 1, 0.2), 2)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", box(Color(0.04, 0.09, 0.1, 0.95), 14, ORANGE, 3))
	t.set_color("font_color", "LineEdit", CREAM)
	t.set_color("font_placeholder_color", "LineEdit", Color(1, 1, 1, 0.35))
	# progress bar
	var back := box(Color(0.03, 0.07, 0.08, 0.9), 16, Color(1, 1, 1, 0.18), 2)
	back.shadow_size = 0
	var fill := box(ORANGE, 16)
	fill.shadow_size = 0
	fill.content_margin_top = 0
	fill.content_margin_bottom = 0
	t.set_stylebox("background", "ProgressBar", back)
	t.set_stylebox("fill", "ProgressBar", fill)
	return t


# The big yellow call-to-action button.
static func style_play(b: Button) -> void:
	var gold := box(GOLD, 26, Color(0.62, 0.3, 0.02), 3, 10)
	b.add_theme_stylebox_override("normal", gold)
	b.add_theme_stylebox_override("hover", box(GOLD.lightened(0.15), 26, Color(0.62, 0.3, 0.02), 3, 10))
	b.add_theme_stylebox_override("pressed", box(GOLD.darkened(0.1), 26, Color(0.62, 0.3, 0.02), 3, 3))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, INK)
	b.add_theme_font_size_override("font_size", 64)


static func style_accent(b: Button, color: Color) -> void:
	var edge := color.darkened(0.45)
	b.add_theme_stylebox_override("normal", box(color, 18, edge, 2, 6))
	b.add_theme_stylebox_override("hover", box(color.lightened(0.12), 18, edge, 2, 6))
	b.add_theme_stylebox_override("pressed", box(color.darkened(0.12), 18, edge, 2, 2))


static func pill(color: Color) -> StyleBoxFlat:
	var s := box(color, 40, color.darkened(0.45), 3)
	s.content_margin_left = 20
	s.content_margin_right = 24
	return s
