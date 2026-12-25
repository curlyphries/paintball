class_name MenuFrame
extends Control
## The shell every menu screen shares: backdrop, centred panel, title, body, button bar.

const THEME: Theme = preload("res://data/ui/menu_theme.tres")
## The panel never grows past this, so a big window gets margins instead of stretched rows.
const MAX_PANEL := Vector2(1000.0, 684.0)
const EDGE := 18.0
const BACKDROP := Color(0.06, 0.07, 0.1, 1.0)

## Screens put their rows here.
var body: VBoxContainer
## Screens put their buttons here. A spacer keeps them to the right.
var footer: HBoxContainer

var _backdrop: ColorRect
var _margin: MarginContainer
var _title: Label
var _subtitle: Label
var _footer_note: Label
var _footer_detail: Label
var _glyphs: InputGlyphs


func _init() -> void:
	MenuPad.ensure_actions()
	theme = THEME
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop = ColorRect.new()
	_backdrop.color = BACKDROP
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)
	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_margin)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"MenuPanel"
	_margin.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 12)
	panel.add_child(column)
	_build_header(column)
	body = VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override(&"separation", 10)
	column.add_child(body)
	_build_footer(column)
	resized.connect(_fit_panel)


func _ready() -> void:
	_fit_panel()


func set_titles(title: String, subtitle: String) -> void:
	_title.text = title
	_subtitle.text = subtitle
	_subtitle.visible = not subtitle.is_empty()


## A line of text at the left of the button bar, such as what Play will start.
func set_footer_note(text: String) -> void:
	_footer_note.theme_type_variation = &"SummaryText"
	_footer_note.text = text


## A second, smaller line under the footer note. Empty hides it.
func set_footer_detail(text: String) -> void:
	_footer_detail.text = text
	_footer_detail.visible = not text.is_empty()


## The device prompts on this screen follow. Made on first use, when the frame is in the tree.
func glyphs() -> InputGlyphs:
	if _glyphs == null:
		_glyphs = InputGlyphs.new()
		add_child(_glyphs)
	return _glyphs


## The same line in smaller type, for a passing message such as "Jump is now on Space".
func set_status(text: String) -> void:
	_footer_note.theme_type_variation = &"StatusText"
	_footer_note.text = text
	set_footer_detail("")


## Lets the scene behind show through, for when a screen opens on top of a match.
func set_backdrop_alpha(alpha: float) -> void:
	_backdrop.color = Color(BACKDROP, alpha)


## Adds the Back button. It names what to press for it: Esc, or B on the pad in hand.
func add_back_button() -> Button:
	var button: Button = add_footer_button("Back")
	glyphs().device_changed.connect(_label_back.bind(button))
	_label_back(_glyphs.kind, button)
	return button


## Adds a button to the button bar and returns it.
func add_footer_button(text: String, primary: bool = false) -> Button:
	var button := Button.new()
	button.name = "%sButton" % text.to_pascal_case() if not text.is_empty() else "PageButton"
	button.text = text
	button.custom_minimum_size = Vector2(150.0, 48.0)
	if primary:
		button.theme_type_variation = &"PrimaryButton"
		button.custom_minimum_size.x = 210.0
	footer.add_child(button)
	return button


func _label_back(_kind: InputGlyphs.Device, button: Button) -> void:
	button.text = "Back  (%s)" % _glyphs.text_for(&"ui_cancel")


func _build_header(column: VBoxContainer) -> void:
	var header := VBoxContainer.new()
	header.add_theme_constant_override(&"separation", 0)
	column.add_child(header)
	_title = Label.new()
	_title.theme_type_variation = &"MenuTitle"
	header.add_child(_title)
	_subtitle = Label.new()
	_subtitle.theme_type_variation = &"MenuSubtitle"
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(_subtitle)


func _build_footer(column: VBoxContainer) -> void:
	footer = HBoxContainer.new()
	footer.add_theme_constant_override(&"separation", 14)
	column.add_child(footer)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", 0)
	footer.add_child(words)
	_footer_note = Label.new()
	_footer_note.name = "FooterNote"
	_footer_note.theme_type_variation = &"SummaryText"
	_footer_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(_footer_note)
	_footer_detail = Label.new()
	_footer_detail.name = "FooterDetail"
	_footer_detail.theme_type_variation = &"MenuSubtitle"
	_footer_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer_detail.visible = false
	words.add_child(_footer_detail)


## Centres the panel and caps its size, whatever the window is.
func _fit_panel() -> void:
	var left: float = maxf(EDGE, (size.x - MAX_PANEL.x) * 0.5)
	var top: float = maxf(EDGE, (size.y - MAX_PANEL.y) * 0.5)
	_margin.add_theme_constant_override(&"margin_left", int(left))
	_margin.add_theme_constant_override(&"margin_right", int(left))
	_margin.add_theme_constant_override(&"margin_top", int(top))
	_margin.add_theme_constant_override(&"margin_bottom", int(top))
