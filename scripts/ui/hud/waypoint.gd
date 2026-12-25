class_name HudWaypoint
extends Control
## An arrow that points the way to go as a round opens: at the enemy base.

enum Goal { NONE, ENEMY_BASE }

## How long the enemy base is pointed out once a round goes live.
const ENEMY_SECONDS := 6.0
const FADE_SECONDS := 0.8
## The enemy-base arrow rides this far in from the screen's sides, top and bottom.
const EDGE_INSET := Vector2(130.0, 215.0)
## On a small screen the arrow still keeps this far from the middle, clear of the crosshair.
const LEAST_REACH := 110.0
const ARROW_LENGTH := 34.0
const ARROW_HALF_WIDTH := 20.0
const LABEL_GAP := 10.0

var _ctx: MatchContext
var _label: Label
var _goal: Goal = Goal.NONE
var _turn: float = 0.0
var _tint: Color = HudStyle.TEXT
var _strength: float = 0.0
var _live_for: float = ENEMY_SECONDS


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = HudStyle.label("", 17)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_label)
	_label.visible = false
	ctx.events.phase_changed.connect(_on_phase_changed)


## Which place the arrow is pointing at right now. Tests read this.
func goal() -> Goal:
	return _goal


## The turn from straight ahead the arrow shows: 0 is in front, positive is to the right.
func turn() -> float:
	return _turn


func _process(delta: float) -> void:
	if _ctx == null:
		return
	if _ctx.is_playing():
		_live_for += delta
	var body: Combatant = _ctx.local_combatant()
	_goal = _pick_goal(body)
	_label.visible = _goal != Goal.NONE
	if _goal == Goal.NONE:
		if _strength > 0.0:
			_strength = 0.0
			queue_redraw()
		return
	var fade: float = clampf((ENEMY_SECONDS - _live_for) / FADE_SECONDS, 0.0, 1.0)
	_point_at(body, _ctx.map.enemy_base_position(body.team_id), HudStyle.WARN, fade)
	_label.text = "Enemy base"
	_place_label()
	queue_redraw()


func _pick_goal(body: Combatant) -> Goal:
	if body == null or not _ctx.map.has_base(body.team_id):
		return Goal.NONE
	if body.status == Combatant.Status.OUT:
		return Goal.NONE
	if not _ctx.is_playing() or _live_for >= ENEMY_SECONDS:
		return Goal.NONE
	# Free-for-all has no sides, so there is no base to push on.
	if not _ctx.config.is_team_mode():
		return Goal.NONE
	var own: Vector3 = _ctx.map.base_position(body.team_id)
	if _ctx.map.enemy_base_position(body.team_id).is_equal_approx(own):
		return Goal.NONE
	return Goal.ENEMY_BASE


func _point_at(body: Combatant, place: Vector3, tint: Color, strength: float) -> void:
	_turn = HudBearing.turn_to(body, place)
	_tint = tint
	_strength = strength
	_label.add_theme_color_override(&"font_color", tint)
	_label.modulate.a = strength


## Where the arrow's middle sits: out near the screen edge, on the side the base is.
func _arrow_centre() -> Vector2:
	var outward: Vector2 = HudBearing.on_screen(_turn)
	var reach: Vector2 = (size * 0.5 - EDGE_INSET).max(Vector2(LEAST_REACH, LEAST_REACH))
	return size * 0.5 + Vector2(outward.x * reach.x, outward.y * reach.y)


## The words sit on the inner side of the arrow, so they never run off the screen.
func _place_label() -> void:
	var outward: Vector2 = HudBearing.on_screen(_turn)
	var extent: Vector2 = _label.get_combined_minimum_size()
	var back: float = (
		ARROW_LENGTH * 0.5
		+ LABEL_GAP
		+ absf(outward.x) * extent.x * 0.5
		+ absf(outward.y) * extent.y * 0.5
	)
	_label.size = extent
	_label.position = _arrow_centre() - outward * back - extent * 0.5


func _draw() -> void:
	if _goal == Goal.NONE or _strength <= 0.0:
		return
	var outward: Vector2 = HudBearing.on_screen(_turn)
	var across := Vector2(-outward.y, outward.x)
	var centre: Vector2 = _arrow_centre()
	var tip: Vector2 = centre + outward * ARROW_LENGTH * 0.5
	var base: Vector2 = centre - outward * ARROW_LENGTH * 0.5
	var notch: Vector2 = centre - outward * ARROW_LENGTH * 0.2
	var shape := PackedVector2Array(
		[tip, base + across * ARROW_HALF_WIDTH, notch, base - across * ARROW_HALF_WIDTH]
	)
	draw_colored_polygon(shape, Color(_tint, _strength))
	shape.append(shape[0])
	draw_polyline(shape, Color(HudStyle.OUTLINE, _strength * 0.95), 3.0, true)


func _on_phase_changed(phase: MatchStage.Phase) -> void:
	if phase == MatchStage.Phase.PLAYING:
		_live_for = 0.0
