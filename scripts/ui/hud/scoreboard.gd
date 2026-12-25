class_name HudScoreboard
extends CenterContainer
## The full scoreboard, shown for as long as the scoreboard button is held. Once a match
## it says which button that is, the first time play goes live.

const ACTION := &"scoreboard"
const REFRESH_SECONDS := 0.5
const HINT := "Hold %s to see the scoreboard"

var _ctx: MatchContext
var _table: HudScoreTable
var _glyphs: InputGlyphs
var _since_refresh: float = 0.0
var _hint_given: bool = false


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	# Keeps running while the game is paused, so it can hide itself when the pause menu opens.
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Nearly solid: held while out, the marker cards beneath must not read through.
	var frame: PanelContainer = HudStyle.panel(0.97, 12)
	add_child(frame)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 2)
	frame.add_child(lines)
	var title: Label = HudStyle.label("Scoreboard", 22)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(title)
	var map_name: String = ctx.catalog.map(ctx.options.map_key).display_name
	var where: String = "%s · %s · most tags first" % [ctx.config.display_name, map_name]
	var subtitle: Label = HudStyle.label(where, 15, HudStyle.DIM)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(subtitle)
	_table = HudScoreTable.new()
	lines.add_child(_table)
	_glyphs = InputGlyphs.new()
	_glyphs.name = "Glyphs"
	add_child(_glyphs)
	ctx.events.phase_changed.connect(_on_phase_changed)
	visible = false


func _process(delta: float) -> void:
	if _ctx == null:
		return
	var held: bool = _is_held()
	if held and not visible:
		_table.show_board(_ctx)
		_since_refresh = 0.0
	visible = held
	if not held:
		return
	_since_refresh += delta
	if _since_refresh >= REFRESH_SECONDS:
		_since_refresh = 0.0
		_table.show_board(_ctx)


## Not while a menu is open, and not once the end screen is up.
func _is_held() -> bool:
	if _ctx.is_input_blocked() or _ctx.phase == MatchStage.Phase.MATCH_OVER:
		return false
	return InputMap.has_action(ACTION) and Input.is_action_pressed(ACTION)


## Tells a new player the button, named for the device in their hands, once per match.
func _on_phase_changed(phase: MatchStage.Phase) -> void:
	if _hint_given or phase != MatchStage.Phase.PLAYING:
		return
	_hint_given = true
	var button: String = _glyphs.text_for(ACTION)
	if button != InputNames.NONE and _ctx.local_combatant() != null:
		_ctx.events.toast.emit(HINT % button)
