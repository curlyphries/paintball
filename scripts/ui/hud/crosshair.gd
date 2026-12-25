class_name HudCrosshair
extends Control
## The aiming mark in the middle of the screen. It turns red and grows a ring on an enemy,
## names whoever it rests on in their team colour, ticks when your shot tags someone, and
## carries small marks underneath for how far above a distant target to aim.

const GAP := 6.0
const LENGTH := 9.0
const HIT_SECONDS := 0.3
const HIT_REACH := 16.0
const EXTENT := 56.0
const ENEMY_COLOR := Color(1.0, 0.22, 0.22)
const RING_RADIUS := GAP + LENGTH + 4.0
const NAME_DROP := 26.0
const NAME_WIDTH := 260.0
const HOLD_OVER_TINT := Color(1.0, 1.0, 1.0, 0.8)

var _ctx: MatchContext
var _name: Label
var _hit_left: float = 0.0
var _target_id: int = -1
var _on_enemy: bool = false
## The marker and view the hold-over marks were last drawn for.
var _marks_for: WeaponDef
var _marks_fov: float = 0.0


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(EXTENT, EXTENT)
	_name = HudStyle.label("", 17)
	_name.name = "TargetName"
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.size = Vector2(NAME_WIDTH, 0.0)
	_name.position = Vector2((EXTENT - NAME_WIDTH) * 0.5, EXTENT * 0.5 + NAME_DROP)
	_name.visible = false
	add_child(_name)
	ctx.events.combatant_tagged.connect(_on_tagged)


## The id of whoever the crosshair is resting on, or -1.
func target_id() -> int:
	return _target_id


## True while the crosshair is red because it rests on an enemy.
func is_on_enemy() -> bool:
	return _on_enemy


func _process(delta: float) -> void:
	if _ctx == null:
		return
	var body: Combatant = _ctx.local_combatant()
	# A scope draws its own cross lines.
	visible = (
		body != null and body.status != Combatant.Status.OUT and not HudScopeOverlay.is_scoped(_ctx)
	)
	if _hit_left > 0.0:
		_hit_left -= delta
		queue_redraw()
	_follow_marker(body)


## Redraws the hold-over marks when the marker in hand or the zoom changes. They are for
## the view through the body's own eyes, so third person and a body out of play get none.
func _follow_marker(body: Combatant) -> void:
	var held: WeaponDef = null
	var camera: Camera3D = get_viewport().get_camera_3d()
	var human: HumanBrain = body.brain as HumanBrain if body != null else null
	if human != null and human.is_first_person() and body.is_in_play() and camera != null:
		held = body.weapon_mount.current
	var fov: float = snappedf(camera.fov, 0.5) if camera != null else 0.0
	if held != _marks_for or not is_equal_approx(fov, _marks_fov):
		_marks_for = held
		_marks_fov = fov
		queue_redraw()


## One ray a physics frame, and only while there is somebody to aim with.
func _physics_process(_delta: float) -> void:
	if _ctx == null:
		return
	var body: Combatant = _ctx.local_combatant()
	var found: Combatant = null
	if body != null and body.is_in_play() and _ctx.is_playing():
		found = HudTargetFinder.under_crosshair(get_viewport().get_camera_3d(), body)
	_show_target(found)


func _show_target(found: Combatant) -> void:
	var id: int = found.id if found != null else -1
	if id == _target_id:
		return
	_target_id = id
	_on_enemy = found != null and _ctx.roster.are_enemies(_ctx.local_id, id)
	_name.visible = found != null
	if found != null:
		# The word as well as the colour: a red name is a friend when your own side is Red.
		var who: String = HudNames.display(_ctx, id)
		_name.text = who if _on_enemy else "%s · teammate" % who
		_name.add_theme_color_override(&"font_color", HudNames.color(_ctx, id))
	queue_redraw()


func _draw() -> void:
	var centre: Vector2 = size * 0.5
	var tint: Color = ENEMY_COLOR if _on_enemy else HudStyle.TEXT
	for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_tick(centre + direction * GAP, centre + direction * (GAP + LENGTH), tint)
	draw_circle(centre, 2.5, HudStyle.OUTLINE, true, -1.0, true)
	draw_circle(centre, 1.5, tint, true, -1.0, true)
	if _marks_for != null:
		var half: float = get_viewport_rect().size.y * 0.5 / get_global_transform().get_scale().y
		HudHoldOver.draw_marks(self, centre, _marks_for, _marks_fov, half, HOLD_OVER_TINT)
	if _on_enemy:
		# A shape as well as a colour, for anyone who cannot tell red from white.
		draw_arc(centre, RING_RADIUS, 0.0, TAU, 40, HudStyle.OUTLINE, 4.5, true)
		draw_arc(centre, RING_RADIUS, 0.0, TAU, 40, ENEMY_COLOR, 2.0, true)
	if _hit_left <= 0.0:
		return
	var strength: float = clampf(_hit_left / HIT_SECONDS, 0.0, 1.0)
	var flash := Color(HudStyle.FOCUS, strength)
	for diagonal: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		var along: Vector2 = diagonal.normalized()
		_tick(centre + along * (GAP + 4.0), centre + along * (GAP + 4.0 + HIT_REACH), flash)


## A line with a dark edge, so it shows on light and dark ground alike.
func _tick(from: Vector2, to: Vector2, color: Color) -> void:
	var along: Vector2 = (to - from).normalized()
	draw_line(from - along, to + along, Color(HudStyle.OUTLINE, color.a), 4.5, true)
	draw_line(from, to, color, 2.0, true)


func _on_tagged(victim_id: int, shooter_id: int, _position: Vector3) -> void:
	if shooter_id != _ctx.local_id or victim_id == shooter_id or _ctx.local_id < 0:
		return
	_hit_left = HIT_SECONDS
	queue_redraw()
