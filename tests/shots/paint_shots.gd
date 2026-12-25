extends Node3D
## Fires real paintballs at a corner, a crate edge, a thin post, a railing and open ground,
## then takes a picture of each, for looking at how paint lands on things. Needs a real
## renderer, so it does not run with --headless.
##   tests/shots/paint_shots.sh out=.shots/paint
## Writes <out>_<view>.png for each view.

const ENVIRONMENT_SCENE := "res://scenes/maps/_environment.tscn"
const THEME_PATH := "res://assets/themes/sunlit.tres"
const RED_SHOOTER := 1
const BLUE_SHOOTER := 2
const GROUND := Color(0.56, 0.52, 0.44)
const WALL := Color(0.62, 0.64, 0.66)
const WOOD := Color(0.5, 0.36, 0.22)
const STEEL := Color(0.3, 0.32, 0.36)
## Frames for every ball to land, and frames for the picture to settle after the camera moves.
const FLIGHT_FRAMES := 90
const SETTLE_FRAMES := 12

var _out: String = "user://paint"
var _ctx: MatchContext
var _camera: Camera3D


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=", true, 1)
		if parts.size() == 2 and parts[0] == "out":
			_out = parts[1]
	_build_sky()
	_build_context()
	_build_stage()
	_run.call_deferred()


func _exit_tree() -> void:
	_ctx.dispose()


func _run() -> void:
	for frame: int in 4:
		await get_tree().physics_frame
	_time_it()
	_fire_red()
	_fire_blue()
	for frame: int in FLIGHT_FRAMES:
		await get_tree().physics_frame
	print("[paint] marks on the stage: %d" % _ctx.paint.active_count())
	await _picture("floor", Vector3(0.0, 3.2, 12.5), Vector3(0.0, 0.0, 8.0))
	await _picture("corner", Vector3(-7.0, 2.6, 1.5), Vector3(-9.6, 0.7, -3.4))
	await _picture("crate_edge", Vector3(2.6, 2.3, -0.2), Vector3(0.3, 0.7, -4.0))
	await _picture("crate_edge_side", Vector3(2.4, 1.9, -7.2), Vector3(0.3, 0.7, -4.0))
	await _picture("post", Vector3(7.4, 1.8, 0.6), Vector3(6.0, 1.3, -3.4))
	await _picture("post_from_behind_side", Vector3(9.4, 1.6, -3.2), Vector3(6.0, 1.3, -3.4))
	await _picture("rail", Vector3(13.2, 1.7, 0.4), Vector3(12.6, 1.2, -3.4))
	get_tree().quit(0)


## Prints what paint costs: a mark on a flat wall, and one on a thin post where it has
## edges to find. Then wipes the stage for the pictures.
func _time_it() -> void:
	var paint: PaintService = _ctx.paint
	var started: int = Time.get_ticks_usec()
	for index: int in 1000:
		paint.splat(Vector3(6.0 + 0.001 * index, 1.5, -4.0), Vector3.BACK, Color.WHITE)
	var flat: int = Time.get_ticks_usec() - started
	started = Time.get_ticks_usec()
	for index: int in 1000:
		paint.splat(Vector3(6.0, 0.5 + 0.001 * index, -2.925), Vector3.BACK, Color.WHITE)
	var post: int = Time.get_ticks_usec() - started
	print(
		(
			"[paint] cost: %.0f us a mark on a flat wall, %.0f us on a thin post"
			% [flat / 1000.0, post / 1000.0]
		)
	)
	paint.clear()


## Red: a line across open ground, into the corner where the floor and both walls meet, and
## onto the edges of a crate.
func _fire_red() -> void:
	var rifle: WeaponDef = _ctx.catalog.weapon(&"rifle")
	for x: float in [-1.6, -0.8, 0.0, 0.8, 1.6]:
		_shoot(RED_SHOOTER, rifle, Vector3(x, 2.0, 8.0), Vector3(x, 0.0, 8.0))
	_shoot(RED_SHOOTER, rifle, Vector3(-9.9, 2.0, -3.9), Vector3(-9.9, 0.0, -3.9))
	_shoot(RED_SHOOTER, rifle, Vector3(-8.2, 0.9, -1.5), Vector3(-10.2, 0.2, -3.9))
	_shoot(RED_SHOOTER, rifle, Vector3(-9.6, 1.3, -1.5), Vector3(-9.6, 1.3, -4.2))
	_shoot(RED_SHOOTER, rifle, Vector3(-8.0, 1.6, -3.0), Vector3(-10.2, 1.6, -3.0))
	_shoot(RED_SHOOTER, rifle, Vector3(0.5, 3.0, -4.0), Vector3(0.5, 1.2, -4.0))
	_shoot(RED_SHOOTER, rifle, Vector3(0.0, 3.0, -3.5), Vector3(0.0, 1.2, -3.5))
	_shoot(RED_SHOOTER, rifle, Vector3(-0.5, 0.9, -1.4), Vector3(-0.5, 0.9, -3.4))


## Blue: at a thin post and along a railing, both with a wall behind them.
func _fire_blue() -> void:
	var rifle: WeaponDef = _ctx.catalog.weapon(&"rifle")
	for height: float in [0.7, 1.3, 1.9]:
		_shoot(BLUE_SHOOTER, rifle, Vector3(6.0, height, -1.0), Vector3(6.0, height, -2.9))
	for x: float in [12.9, 13.6, 14.3]:
		_shoot(BLUE_SHOOTER, rifle, Vector3(x, 1.0, -1.0), Vector3(x, 1.0, -2.9))


func _shoot(shooter: int, def: WeaponDef, from: Vector3, at: Vector3) -> void:
	_ctx.projectiles.fire(shooter, def, from, PackedVector3Array([from.direction_to(at)]))


func _picture(view: String, from: Vector3, at: Vector3) -> void:
	_camera.global_position = from
	_camera.look_at(at)
	for frame: int in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path: String = "%s_%s.png" % [_out, view]
	get_viewport().get_texture().get_image().save_png(path)
	print("[paint] saved ", path)


func _build_sky() -> void:
	var environment: MapEnvironment = (
		(load(ENVIRONMENT_SCENE) as PackedScene).instantiate() as MapEnvironment
	)
	add_child(environment)
	environment.theme = load(THEME_PATH) as MapTheme
	_camera = Camera3D.new()
	_camera.fov = 60.0
	add_child(_camera)
	_camera.current = true


## Just enough of a match for real paintballs to fly: two shooters with team colours, the
## rules of a team match, and the two services that make balls and paint.
func _build_context() -> void:
	_ctx = MatchContext.new()
	_ctx.catalog = GameCatalog.load_default()
	_ctx.options = MatchOptions.new()
	_ctx.config = _ctx.catalog.mode(&"tdm").duplicate() as ModeConfig
	_ctx.world = self
	_ctx.events = MatchEvents.new()
	add_child(_ctx.events)
	_ctx.loadouts.setup(_ctx.events)
	_ctx.roster = TeamRoster.new()
	_ctx.roster.add_team(0, "Red", Color(0.9, 0.16, 0.14))
	_ctx.roster.add_team(1, "Blue", Color(0.16, 0.36, 0.95))
	_ctx.roster.add_member(RED_SHOOTER, 0, true, "Red")
	_ctx.roster.add_member(BLUE_SHOOTER, 1, true, "Blue")
	_ctx.scores = ScoreKeeper.new()
	_ctx.stats = MatchStats.new()
	_ctx.clock = MatchClock.new()
	_ctx.rules = ModeFactory.create(_ctx.config)
	_ctx.rules.setup(_ctx.config, _ctx.roster, _ctx.scores)
	_ctx.tags = TagAuthority.new(_ctx)
	_ctx.projectiles = ProjectileService.new()
	add_child(_ctx.projectiles)
	_ctx.projectiles.setup(_ctx)
	_ctx.paint = PaintService.new()
	add_child(_ctx.paint)
	_ctx.paint.setup(true)
	_ctx.paint.reseed(7)
	_ctx.phase = MatchStage.Phase.PLAYING


func _build_stage() -> void:
	_box(Vector3(60.0, 1.0, 40.0), Vector3(5.0, -0.5, 0.0), GROUND)
	# The corner: two walls meeting, with a crate standing in it.
	_box(Vector3(6.0, 3.0, 0.4), Vector3(-8.0, 1.5, -4.4), WALL)
	_box(Vector3(0.4, 3.0, 6.0), Vector3(-10.4, 1.5, -1.6), WALL)
	_box(Vector3(0.8, 0.8, 0.8), Vector3(-8.2, 0.4, -3.6), WOOD)
	# A crate with a low wall beside it.
	_box(Vector3(1.2, 1.2, 1.2), Vector3(0.0, 0.6, -4.0), WOOD)
	_box(Vector3(0.3, 0.9, 2.4), Vector3(1.9, 0.45, -4.0), WALL)
	# The thin post with a wall a metre behind it.
	_box(Vector3(0.15, 3.0, 0.15), Vector3(6.0, 1.5, -3.0), STEEL)
	_box(Vector3(4.0, 3.0, 0.4), Vector3(6.0, 1.5, -4.2), WALL)
	# The railing, with a wall behind it too.
	_box(Vector3(0.12, 1.0, 0.12), Vector3(12.4, 0.5, -3.0), STEEL)
	_box(Vector3(2.4, 0.08, 0.08), Vector3(13.6, 1.0, -3.0), STEEL)
	_box(Vector3(5.0, 3.0, 0.4), Vector3(13.0, 1.5, -4.2), WALL)


## A solid box you can see: one colour, on the world layer.
func _box(size: Vector3, centre: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = size
	shape.shape = form
	body.add_child(shape)
	var mesh := BoxMesh.new()
	mesh.size = size
	var look := StandardMaterial3D.new()
	look.albedo_color = color
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = look
	body.add_child(instance)
	body.position = centre
	add_child(body)
