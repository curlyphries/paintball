class_name NameTag
extends Node3D
## The marker floating over a body's head: a white chevron for a teammate, with the name on
## a team-coloured pill at middling range. It faces the camera, is the same size on screen
## at any distance and sits above the head, off the crosshair.
##
## Everything under this node is laid out in screen pixels (of a 720-high screen). Each
## frame the node is put over the head and scaled so one unit covers one such pixel.

enum Show { NOTHING, TEAMMATE, EVERYONE }

## Metres above the feet where the tag hangs, for a standing body.
const HEAD_HEIGHT := 2.0
## A teammate's name shows between these distances from the camera, in metres. Closer than
## that teammates stand shoulder to shoulder and the names pile up.
const NAME_NEAR := 3.0
const NAME_FAR := 45.0
## The chevron goes too when the teammate is this close.
const CHEVRON_NEAR := 1.2
const REFERENCE_SCREEN_HEIGHT := 720.0
const FONT_SIZE := 34
## The text is drawn at twice the size it is shown, so it stays sharp on big screens.
const TEXT_PIXEL_SIZE := 0.5
const TEXT_OUTLINE := 10
const PILL_HEIGHT := 22.0
const PILL_PADDING := 9.0
const PILL_BORDER := 2.0
const CHEVRON_LIFT := 7.0
const PILL_GAP := 4.0
const TEXT_LAYER := 0.7
## Names that would land on top of each other are stacked this far apart instead.
const ROW_HEIGHT := PILL_HEIGHT + PILL_BORDER * 2.0 + 2.0
const ROW_MARGIN := 3.0
const MAX_ROWS := 6

var _body: Node3D
var _model: Node3D
var _palette: SkinPalette
var _show: Show = Show.NOTHING
var _color: Color = Color.WHITE
var _label: Label3D
var _pill: MeshInstance3D
var _chevron: MeshInstance3D
## Where the tag is on screen this frame, in pixels from the middle, and how far away.
var _screen: Vector2 = Vector2.ZERO
var _depth: float = 0.0
var _names_on: bool = false
var _half_width: float = 0.0
var _base_middle: float = 0.0
var _row: int = 0


func _init() -> void:
	top_level = true
	# Placed by hand on every drawn frame, so the renderer must not smooth it as well.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	set_process(false)


## body is who the tag follows. model is the part that squashes when they crouch.
func bind(body: Node3D, model: Node3D, palette: SkinPalette) -> void:
	_body = body
	_model = model
	_palette = palette
	_palette.tags.append(self)
	_chevron = MeshInstance3D.new()
	_chevron.name = "Chevron"
	_chevron.mesh = palette.chevron_mesh()
	_chevron.material_override = palette.flat_material()
	_chevron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chevron.position = Vector3(0.0, CHEVRON_LIFT, 0.0)
	add_child(_chevron)
	_pill = MeshInstance3D.new()
	_pill.name = "Pill"
	_pill.material_override = palette.flat_material()
	_pill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pill)
	_label = Label3D.new()
	_label.name = "Name"
	_label.font = _font()
	_label.font_size = FONT_SIZE
	_label.pixel_size = TEXT_PIXEL_SIZE
	_label.outline_size = TEXT_OUTLINE
	_label.modulate = Color.WHITE
	_label.outline_modulate = TagShapes.OUTLINE
	add_child(_label)


func dress(display_name: String, color: Color, show: Show) -> void:
	_color = color
	write(display_name)
	set_show(show)


## Puts a name on the pill, which is as wide as that needs.
func write(display_name: String) -> void:
	_label.text = display_name
	var text_width: float = (
		_label.font.get_string_size(display_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x
		* TEXT_PIXEL_SIZE
	)
	_half_width = text_width * 0.5 + PILL_PADDING + PILL_BORDER
	_pill.mesh = TagShapes.pill(text_width + PILL_PADDING * 2.0, PILL_HEIGHT, PILL_BORDER, _color)


func set_show(show: Show) -> void:
	_show = show
	var chevron_room: float = 0.0
	if show == Show.TEAMMATE:
		chevron_room = CHEVRON_LIFT + SkinPalette.CHEVRON_HEIGHT + PILL_GAP
	_base_middle = chevron_room + PILL_BORDER + PILL_HEIGHT * 0.5
	_place_name(0)
	set_process(show != Show.NOTHING)
	if show == Show.NOTHING:
		visible = false
		_names_on = false


func _exit_tree() -> void:
	if _palette != null:
		_palette.tags.erase(self)


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		visible = false
		return
	var view: Transform3D = camera.global_transform
	var feet: Vector3 = _body.get_global_transform_interpolated().origin
	var anchor: Vector3 = feet + Vector3.UP * (HEAD_HEIGHT * _model.scale.y)
	var offset: Vector3 = anchor - view.origin
	_depth = offset.dot(-view.basis.z)
	var distance: float = offset.length()
	var chevron: bool = _show == Show.TEAMMATE and distance > CHEVRON_NEAR
	_names_on = (
		_depth > 0.1 and (_show == Show.EVERYONE or (distance > NAME_NEAR and distance < NAME_FAR))
	)
	visible = _depth > 0.1 and (_names_on or chevron)
	if not visible:
		return
	var pixel: float = _depth * 2.0 * tan(deg_to_rad(camera.fov) * 0.5) / REFERENCE_SCREEN_HEIGHT
	_screen = Vector2(offset.dot(view.basis.x), offset.dot(view.basis.y)) / pixel
	_label.visible = _names_on
	_pill.visible = _names_on
	_chevron.visible = chevron
	if _names_on:
		_place_name(_free_row())
	global_transform = Transform3D(view.basis.orthonormalized().scaled(Vector3.ONE * pixel), anchor)


## The lowest row where this name covers no other. Tags made earlier keep their row and
## later ones step up over them, so a stack never reshuffles while it is on screen.
func _free_row() -> int:
	for row: int in MAX_ROWS:
		if not _is_row_taken(row):
			return row
	return MAX_ROWS


func _is_row_taken(row: int) -> bool:
	var height: float = _screen.y + ROW_HEIGHT * float(row)
	for other: NameTag in _palette.tags:
		if other == self or not other._names_on:
			continue
		if other.get_instance_id() > get_instance_id():
			continue
		if absf(other._screen.x - _screen.x) > other._half_width + _half_width + ROW_MARGIN:
			continue
		if absf(other._screen.y + ROW_HEIGHT * float(other._row) - height) < ROW_HEIGHT:
			return true
	return false


func _place_name(row: int) -> void:
	_row = row
	var middle: float = _base_middle + ROW_HEIGHT * float(row)
	if not is_equal_approx(_pill.position.y, middle):
		_pill.position = Vector3(0.0, middle, 0.0)
		_label.position = Vector3(0.0, middle, TEXT_LAYER)


static func _font() -> Font:
	var theme: Theme = ThemeDB.get_project_theme()
	if theme != null and theme.default_font != null:
		return theme.default_font
	return ThemeDB.fallback_font
