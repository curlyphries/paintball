class_name HudHitFlash
extends Control
## A short red arc on the side of the screen the paintball that tagged you came from.

const SHOW_SECONDS := 1.0
const RADIUS := 140.0
const HALF_ARC := 0.5
const ARROW_LENGTH := 24.0
const ARROW_HALF_WIDTH := 16.0

var _ctx: MatchContext
var _source: Vector3 = Vector3.ZERO
var _left: float = 0.0


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ctx.events.combatant_tagged.connect(_on_tagged)


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	queue_redraw()


func _draw() -> void:
	if _left <= 0.0 or _ctx == null:
		return
	var body: Combatant = _ctx.local_combatant()
	if body == null:
		return
	var angle: float = _screen_angle(body)
	var strength: float = clampf(_left / (SHOW_SECONDS * 0.5), 0.0, 1.0)
	var centre: Vector2 = size * 0.5
	# draw_arc measures from the right, so straight ahead (up the screen) is a quarter turn back.
	var middle: float = angle - PI * 0.5
	var dark := Color(HudStyle.OUTLINE, strength * 0.9)
	var red := Color(1.0, 0.25, 0.25, strength)
	draw_arc(centre, RADIUS, middle - HALF_ARC, middle + HALF_ARC, 32, dark, 16.0, true)
	draw_arc(centre, RADIUS, middle - HALF_ARC, middle + HALF_ARC, 32, red, 9.0, true)
	var outward := Vector2(sin(angle), -cos(angle))
	var across := Vector2(-outward.y, outward.x)
	var base: Vector2 = centre + outward * (RADIUS + 12.0)
	var arrow := PackedVector2Array(
		[
			base + outward * ARROW_LENGTH,
			base + across * ARROW_HALF_WIDTH,
			base - across * ARROW_HALF_WIDTH,
		]
	)
	draw_colored_polygon(arrow, red)
	arrow.append(arrow[0])
	draw_polyline(arrow, dark, 3.0, true)


## Where the shot came from as a turn from straight ahead: 0 is in front, positive is to the right.
func _screen_angle(body: Combatant) -> float:
	var toward: Vector3 = _source - body.global_position
	var facing: Basis = body.global_transform.basis
	return atan2(toward.dot(facing.x), toward.dot(-facing.z))


func _on_tagged(victim_id: int, shooter_id: int, position: Vector3) -> void:
	if victim_id != _ctx.local_id or _ctx.local_id < 0:
		return
	var shooter: Combatant = _ctx.combatants.find(shooter_id)
	if shooter != null and shooter_id != victim_id:
		_source = shooter.global_position
	else:
		_source = position
	_left = SHOW_SECONDS
	queue_redraw()
