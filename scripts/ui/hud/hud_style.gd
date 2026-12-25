class_name HudStyle
extends RefCounted
## The shared look of the HUD: text that reads over any map, dark backings and
## buttons with a clear focus ring.

const TEXT := Color(1.0, 1.0, 1.0)
const DIM := Color(0.8, 0.84, 0.9)
const WARN := Color(1.0, 0.77, 0.24)
const BAD := Color(1.0, 0.45, 0.45)
const GOOD := Color(0.45, 0.9, 0.6)
const FOCUS := Color(1.0, 0.84, 0.04)
const INK := Color(0.04, 0.05, 0.07)
const OUTLINE := Color(0.0, 0.0, 0.0, 0.95)
const BUTTON_SIZE := Vector2(220.0, 50.0)


## The theme the HUD shell puts on its root so every panel shares one look.
static func build_theme() -> Theme:
	var theme := Theme.new()
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.5
	theme.default_font = font
	theme.default_font_size = 18
	theme.set_color(&"font_outline_color", &"Label", OUTLINE)
	theme.set_constant(&"outline_size", &"Label", 5)
	theme.set_stylebox(&"panel", &"PanelContainer", backing(0.72))
	_style_buttons(theme)
	theme.set_stylebox(&"background", &"ProgressBar", _flat(Color(INK, 0.85), 4))
	theme.set_stylebox(&"fill", &"ProgressBar", _flat(TEXT, 4))
	return theme


## A line of text with a dark outline so it reads over bright and dark ground.
static func label(text: String, font_size: int, color: Color = TEXT) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override(&"font_size", font_size)
	result.add_theme_color_override(&"font_color", color)
	result.add_theme_constant_override(&"outline_size", clampi(int(font_size * 0.25), 4, 14))
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


## A dark rounded box to sit text on.
static func backing(alpha: float, radius: int = 8, pad: int = 10) -> StyleBoxFlat:
	var box: StyleBoxFlat = _flat(Color(INK, alpha), radius)
	box.content_margin_left = pad + 4.0
	box.content_margin_right = pad + 4.0
	box.content_margin_top = pad
	box.content_margin_bottom = pad
	return box


static func panel(alpha: float = 0.72, pad: int = 10) -> PanelContainer:
	var result := PanelContainer.new()
	result.add_theme_stylebox_override(&"panel", backing(alpha, 8, pad))
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func button(text: String) -> Button:
	var result := Button.new()
	result.text = text
	result.custom_minimum_size = BUTTON_SIZE
	result.focus_mode = Control.FOCUS_ALL
	return result


## A button's name in a little outlined box, so it reads as a button and not as a word.
static func key_cap(text: String, font_size: int = 15) -> PanelContainer:
	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var box: StyleBoxFlat = _flat(Color(1.0, 1.0, 1.0, 0.14), 4)
	box.border_color = Color(TEXT, 0.7)
	box.set_border_width_all(1)
	box.content_margin_left = 6.0
	box.content_margin_right = 6.0
	cap.add_theme_stylebox_override(&"panel", box)
	cap.add_child(label(text, font_size))
	return cap


## A thin bar that fills from 0 to 1.
static func bar(fill: Color, height: float = 8.0) -> ProgressBar:
	var result := ProgressBar.new()
	result.min_value = 0.0
	result.max_value = 1.0
	result.step = 0.0
	result.show_percentage = false
	result.custom_minimum_size = Vector2(0.0, height)
	result.add_theme_stylebox_override(&"fill", _flat(fill, 4))
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


## A team colour pushed bright enough to read as text on a dark backing.
static func readable(color: Color) -> Color:
	return Color.from_hsv(color.h, minf(color.s, 0.6), maxf(color.v, 1.0))


## Play goes on behind the HUD, so nothing in it may swallow a click.
static func ignore_mouse(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		ignore_mouse(child)


static func _style_buttons(theme: Theme) -> void:
	theme.set_font_size(&"font_size", &"Button", 22)
	theme.set_color(&"font_color", &"Button", TEXT)
	theme.set_color(&"font_hover_color", &"Button", TEXT)
	theme.set_color(&"font_focus_color", &"Button", TEXT)
	theme.set_color(&"font_pressed_color", &"Button", FOCUS)
	theme.set_color(&"font_disabled_color", &"Button", Color(TEXT, 0.45))
	theme.set_color(&"font_outline_color", &"Button", OUTLINE)
	theme.set_constant(&"outline_size", &"Button", 4)
	var idle: StyleBoxFlat = _button_box(Color(0.17, 0.19, 0.25), Color(1.0, 1.0, 1.0, 0.3))
	theme.set_stylebox(&"normal", &"Button", idle)
	theme.set_stylebox(&"disabled", &"Button", idle)
	theme.set_stylebox(&"hover", &"Button", _button_box(Color(0.26, 0.29, 0.38), TEXT))
	theme.set_stylebox(&"pressed", &"Button", _button_box(Color(0.1, 0.11, 0.14), FOCUS))
	var ring: StyleBoxFlat = _button_box(Color(FOCUS, 0.22), FOCUS)
	ring.set_border_width_all(4)
	ring.set_expand_margin_all(3.0)
	theme.set_stylebox(&"focus", &"Button", ring)


static func _button_box(fill: Color, border: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = _flat(fill, 8)
	box.border_color = border
	box.set_border_width_all(2)
	box.set_content_margin_all(10.0)
	return box


static func _flat(fill: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	return box
