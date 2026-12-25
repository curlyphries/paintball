class_name HudScopeOverlay
extends Control
## The view down a scope: everything outside a ring goes black, fine cross lines mark the
## middle, and small marks down the upright line show how far above a distant target to aim.

## The ring's width across, as a share of the shorter side of the screen.
const RING_SHARE := 0.86
const LINE := Color(0.0, 0.0, 0.0, 0.85)
const DARK := Color(0.0, 0.0, 0.0, 1.0)
const TINT := Color(0.1, 0.5, 0.3, 0.08)
## The hold-over marks are light with a dark edge, so they read over bright sky and dark ground.
const MARK_TINT := Color(1.0, 1.0, 1.0, 0.92)

var _ctx: MatchContext
## The camera's view the hold-over marks were last drawn for, in degrees.
var _fov: float = 0.0


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## True while the local player is looking down a scope.
static func is_scoped(ctx: MatchContext) -> bool:
	var body: Combatant = ctx.local_combatant()
	if body == null or not body.is_in_play():
		return false
	var human := body.brain as HumanBrain
	return human != null and human.is_scoped()


func _process(_delta: float) -> void:
	if _ctx == null:
		return
	var scoped: bool = is_scoped(_ctx)
	var camera: Camera3D = get_viewport().get_camera_3d()
	var fov: float = snappedf(camera.fov, 0.5) if camera != null and scoped else 0.0
	if scoped != visible or not is_equal_approx(fov, _fov):
		visible = scoped
		_fov = fov
		queue_redraw()


func _draw() -> void:
	var centre: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * RING_SHARE * 0.5
	# Black to the sides of the ring's square, then a fat ring to fill the square's corners.
	draw_rect(Rect2(0.0, 0.0, centre.x - radius, size.y), DARK)
	draw_rect(Rect2(centre.x + radius, 0.0, size.x - centre.x - radius, size.y), DARK)
	draw_rect(Rect2(0.0, 0.0, size.x, centre.y - radius), DARK)
	draw_rect(Rect2(0.0, centre.y + radius, size.x, size.y - centre.y - radius), DARK)
	var fill: float = radius * 0.5
	draw_arc(centre, radius + fill * 0.5, 0.0, TAU, 96, DARK, fill + 2.0, true)
	draw_circle(centre, radius, TINT)
	draw_arc(centre, radius, 0.0, TAU, 96, LINE, 4.0, true)
	draw_line(centre - Vector2(radius, 0.0), centre + Vector2(radius, 0.0), LINE, 1.5, true)
	draw_line(centre - Vector2(0.0, radius), centre + Vector2(0.0, radius), LINE, 1.5, true)
	draw_circle(centre, 2.5, Color(1.0, 0.2, 0.2, 0.9))
	var body: Combatant = _ctx.local_combatant() if _ctx != null else null
	if body != null and _fov > 0.0:
		var def: WeaponDef = body.weapon_mount.current
		HudHoldOver.draw_marks(self, centre, def, _fov, size.y * 0.5, MARK_TINT)
