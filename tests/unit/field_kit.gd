extends RefCounted
## A small field for tests that need real bodies, real paintballs and something to stand
## on or hide behind: a context with two teams, the services, a floor and walls on request.
##   const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
##   var field = FieldKit.new(self)

const COMBATANT_SCENE: PackedScene = preload("res://scenes/combatant.tscn")
const RED := 0
const BLUE := 1

var ctx: MatchContext
var world: Node3D


func _init(test: GutTest) -> void:
	world = Node3D.new()
	test.add_child_autofree(world)
	ctx = MatchContext.new()
	ctx.catalog = GameCatalog.load_default()
	ctx.options = MatchOptions.new()
	ctx.config = ctx.catalog.mode(&"tdm").duplicate() as ModeConfig
	ctx.world = world
	ctx.events = MatchEvents.new()
	world.add_child(ctx.events)
	ctx.loadouts.setup(ctx.events)
	ctx.roster = TeamRoster.new()
	ctx.roster.add_team(RED, "Red", Color.RED)
	ctx.roster.add_team(BLUE, "Blue", Color.BLUE)
	ctx.scores = ScoreKeeper.new()
	ctx.stats = MatchStats.new()
	ctx.clock = MatchClock.new()
	ctx.rules = ModeFactory.create(ctx.config)
	ctx.rules.setup(ctx.config, ctx.roster, ctx.scores)
	ctx.tags = TagAuthority.new(ctx)
	ctx.projectiles = ProjectileService.new()
	world.add_child(ctx.projectiles)
	ctx.projectiles.setup(ctx)
	ctx.paint = PaintService.new()
	world.add_child(ctx.paint)
	ctx.paint.setup(true)
	ctx.rng.seed = 20261223
	ctx.phase = MatchStage.Phase.PLAYING


## Lets go of everything. Call from after_each.
func close() -> void:
	ctx.dispose()


## A body in play at a spot with its spawn protection already gone. A bot unless told otherwise.
func add_body(id: int, team_id: int, at: Vector3, is_bot: bool = true) -> Combatant:
	ctx.roster.add_member(id, team_id, is_bot, "Body %d" % id)
	ctx.stats.register(id, "Body %d" % id, team_id)
	ctx.rules.setup(ctx.config, ctx.roster, ctx.scores)
	var body: Combatant = COMBATANT_SCENE.instantiate() as Combatant
	body.setup(ctx, id, "Body %d" % id, team_id, true)
	world.add_child(body)
	ctx.combatants.add(body)
	body.weapon_mount.set_loadout(LoadoutSetup.default_kit(ctx.catalog), &"rifle")
	body.put_in_play(at, 0.0)
	body._protected_left = 0.0
	return body


## A flat floor with its top at height 0, big enough for anything a test does.
func add_floor() -> StaticBody3D:
	return add_box(Vector3(0.0, -0.5, 0.0), Vector3(400.0, 1.0, 400.0))


## A solid box on the world layer.
func add_box(centre: Vector3, size: Vector3) -> StaticBody3D:
	var box := StaticBody3D.new()
	box.collision_layer = PhysicsLayers.WORLD
	box.collision_mask = 0
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = size
	shape.shape = form
	box.add_child(shape)
	world.add_child(box)
	box.global_position = centre
	return box


## A copy of a catalog marker that a test may change.
func marker(key: StringName) -> WeaponDef:
	return ctx.catalog.weapon(key).duplicate() as WeaponDef
