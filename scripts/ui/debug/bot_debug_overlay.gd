class_name BotDebugOverlay
extends CanvasLayer
## Debug view of the bots. F3 shows each bot's role, state and target above its head
## and a line to where it is walking. Off by default, and it does no work while off.

const LABEL_HEIGHT := 2.2
const FONT_SIZE := 13
const GOAL_RADIUS := 4.0
const SHADOW := Color(0.0, 0.0, 0.0, 0.75)

var _ctx: MatchContext
var _canvas: Control


func _ready() -> void:
	layer = 60
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_canvas)
	_canvas.draw.connect(_draw_bots)
	set_shown(false)


## Match hands every optional layer the context and itself. This one needs the context only.
func setup(ctx: MatchContext, _match: Match = null) -> void:
	_ctx = ctx


func is_shown() -> bool:
	return visible


func set_shown(shown: bool) -> void:
	visible = shown
	set_process(shown)
	_canvas.queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_F3:
		return
	if not OS.is_debug_build():
		return
	set_shown(not visible)
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	_canvas.queue_redraw()


func _draw_bots() -> void:
	if _ctx == null or not visible:
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	for combatant: Combatant in _ctx.combatants.all():
		var bot: BotBrain = combatant.brain as BotBrain
		if bot == null or not combatant.visible:
			continue
		var color: Color = _ctx.roster.team_color(combatant.team_id).lightened(0.35)
		_draw_goal(camera, combatant, color)
		_draw_label(camera, combatant, bot, color)


func _draw_label(camera: Camera3D, combatant: Combatant, bot: BotBrain, color: Color) -> void:
	var above: Vector3 = combatant.global_position + Vector3.UP * LABEL_HEIGHT
	if camera.is_position_behind(above):
		return
	var text: String = "%s  %s" % [bot.debug_role(), bot.debug_state()]
	var target: String = bot.debug_target_name()
	if target != "":
		text += "  > %s" % target
	var font: Font = ThemeDB.fallback_font
	var size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE)
	var at: Vector2 = camera.unproject_position(above) - Vector2(size.x * 0.5, 0.0)
	_canvas.draw_string(
		font, at + Vector2.ONE, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, SHADOW
	)
	_canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, color)


## A line from the bot's feet to where its Navigator is taking it.
func _draw_goal(camera: Camera3D, combatant: Combatant, color: Color) -> void:
	if not combatant.navigator.is_active():
		return
	var from: Vector3 = combatant.global_position + Vector3.UP * 0.1
	var to: Vector3 = combatant.navigator.goal() + Vector3.UP * 0.1
	if camera.is_position_behind(from) or camera.is_position_behind(to):
		return
	var from_2d: Vector2 = camera.unproject_position(from)
	var to_2d: Vector2 = camera.unproject_position(to)
	_canvas.draw_line(from_2d, to_2d, color, 1.5, true)
	_canvas.draw_circle(to_2d, GOAL_RADIUS, color)
