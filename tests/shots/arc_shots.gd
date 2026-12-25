extends Node3D
## A firing range for looking at how each marker's paint flies. Several markers shoot a
## steady stream at one target 20 m off, each aimed the way a bot aims it, so the picture
## shows every arc at once. A marker that can't reach the target is left out.
##   tools/shot.sh scene=res://tests/shots/arc_shots.tscn at=3 out=.shots/arc [view=side|eye]
##       [markers=sniper,rifle,smg,pistol] [metres=20]
## `view=eye` looks from a step behind the shooter, down the range.

const EYE := Vector3(0.0, 1.6, 0.0)
const SHOOTER := 1
const GROUND := Color(0.36, 0.52, 0.34)
const SKY := Color(0.62, 0.78, 0.95)
const POST := Color(0.95, 0.95, 0.9)
## Physics frames between one ball and the next from the same marker.
const EVERY := 3
const LANE := 0.6

var _ctx: MatchContext
var _defs: Array[WeaponDef] = []
var _metres: float = 20.0
var _view: String = "side"
var _frame: int = 0


func _ready() -> void:
	var keys: PackedStringArray = ["sniper", "rifle", "smg", "pistol"]
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=", true, 1)
		if parts.size() != 2:
			continue
		match parts[0]:
			"markers":
				keys = parts[1].split(",", false)
			"metres":
				_metres = float(parts[1])
			"view":
				_view = parts[1]
	_build_context()
	for key: String in keys:
		var def: WeaponDef = _ctx.catalog.find_weapon(StringName(key))
		if def != null and def.range_metres >= _metres:
			var steady: WeaponDef = def.duplicate() as WeaponDef
			steady.spread = 0.0
			_defs.append(steady)
	_build_range()
	_place_camera()


func _physics_process(_delta: float) -> void:
	_frame += 1
	if _frame % EVERY != 0:
		return
	for index: int in _defs.size():
		var def: WeaponDef = _defs[index]
		var from: Vector3 = EYE + Vector3(_lane(index), 0.0, 0.0)
		var target := Vector3(_lane(index), 1.0, -_metres)
		var point: Vector3 = Ballistics.aim_point(def, from, target)
		_ctx.projectiles.fire(SHOOTER, def, from, PackedVector3Array([(point - from).normalized()]))


func _exit_tree() -> void:
	_ctx.dispose()


func _lane(index: int) -> float:
	return (float(index) - float(_defs.size() - 1) * 0.5) * LANE


## Just enough of a match for paintballs to fly and leave paint: no bodies and no rules.
func _build_context() -> void:
	_ctx = MatchContext.new()
	_ctx.catalog = GameCatalog.load_default()
	_ctx.options = MatchOptions.new()
	_ctx.options.team_paint = false
	_ctx.world = self
	_ctx.events = MatchEvents.new()
	add_child(_ctx.events)
	_ctx.roster = TeamRoster.new()
	_ctx.stats = MatchStats.new()
	_ctx.tags = TagAuthority.new(_ctx)
	_ctx.projectiles = ProjectileService.new()
	add_child(_ctx.projectiles)
	_ctx.projectiles.setup(_ctx)
	_ctx.paint = PaintService.new()
	add_child(_ctx.paint)
	_ctx.paint.setup(true)
	_ctx.phase = MatchStage.Phase.PLAYING


func _build_range() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.8
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	add_child(sun)
	_add_box(Vector3(0.0, -0.5, -40.0), Vector3(60.0, 1.0, 140.0), GROUND, true)
	_add_box(Vector3(0.0, 1.0, -_metres - 0.3), Vector3(4.0, 2.0, 0.3), POST, true)
	for metres: int in range(10, int(_metres) + 1, 10):
		_add_box(Vector3(-2.2, 0.6, -float(metres)), Vector3(0.12, 1.2, 0.12), POST, false)
		var board := Label3D.new()
		board.text = "%d m" % metres
		board.font_size = 96
		board.pixel_size = 0.008
		board.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		board.outline_size = 24
		board.position = Vector3(-2.2, 1.7, -float(metres))
		add_child(board)


func _add_box(centre: Vector3, size: Vector3, color: Color, solid: bool) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.WORLD if solid else 0
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = size
	shape.shape = form
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	box.material = paint
	mesh.mesh = box
	body.add_child(mesh)
	add_child(body)
	body.global_position = centre


func _place_camera() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.current = true
	if _view == "eye":
		# A step behind the shooter and a little above, with the game's own field of view,
		# so the streams are seen the way the player sees their own shots go.
		camera.fov = 75.0
		camera.look_at_from_position(EYE + Vector3(0.0, 0.7, 3.5), Vector3(0.0, 1.4, -_metres))
		return
	# Side on and a long way back, so the whole range fits and nothing is foreshortened.
	camera.fov = 12.0
	var middle := Vector3(0.0, 3.6, -_metres * 0.5)
	camera.look_at_from_position(middle + Vector3(_metres * 3.2, 1.5, 0.0), middle)
