extends GutTest
## BotAim with every marker's real arc: where a bot points is where the paintball has to
## leave for it to come down on a target standing still at 10, 30 and 50 metres.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const BOT := 1
const DISTANCES: Array[float] = [10.0, 30.0, 50.0]
## Targets stand this far apart, so no ball can reach the next one along.
const LANE := 14.0
const FLIGHT_FRAMES := 90

var _field: RefCounted
var _ctx: MatchContext
var _bot: Combatant
var _aim: BotAim


func before_each() -> void:
	_field = FieldKit.new(self)
	_ctx = _field.ctx
	_field.add_floor()
	_bot = _field.add_body(BOT, FieldKit.RED, Vector3.ZERO)
	_aim = BotAim.new()
	_aim.setup(_bot, _ctx, _ctx.catalog.bot_profile(&"normal"), 1.0)


func after_each() -> void:
	_field.close()


func test_a_bots_aim_point_lands_every_marker_on_a_still_target() -> void:
	var targets: Array[Combatant] = []
	var labels: PackedStringArray = []
	var next_id: int = 10
	for def: WeaponDef in _ctx.catalog.weapons:
		for metres: float in DISTANCES:
			if def.range_metres < metres + 1.0:
				continue
			var lane: float = LANE * float(targets.size())
			var target: Combatant = _field.add_body(
				next_id, FieldKit.BLUE, Vector3(lane, 0.0, -metres)
			)
			next_id += 1
			targets.append(target)
			labels.append("%s at %d m" % [def.key, metres])
			_shoot_at(def, target, lane)
	assert_gt(targets.size(), 7, "every marker reaches 10 m, some 30 and the longest 50")
	await wait_physics_frames(FLIGHT_FRAMES)
	for index: int in targets.size():
		assert_eq(targets[index].status, Combatant.Status.OUT, "tagged: %s" % labels[index])


func test_the_aim_point_is_higher_for_a_marker_that_lobs() -> void:
	var target: Combatant = _field.add_body(10, FieldKit.BLUE, Vector3(0.0, 0.0, -30.0))
	var chest: Vector3 = target.chest_position()
	var heights: Dictionary[StringName, float] = {}
	for key: StringName in [&"sniper", &"rifle", &"shotgun"]:
		_hold(_ctx.catalog.weapon(key))
		heights[key] = _aim.aim_point(target, BotPercept.Part.CHEST).y - chest.y
	assert_lt(heights[&"sniper"], 0.15, "the flat marker points almost straight at the chest")
	assert_gt(heights[&"rifle"], heights[&"sniper"] * 2.0)
	assert_gt(heights[&"shotgun"], 1.0, "the one that lobs points well above the chest")


func test_a_runner_is_led_by_the_real_flight_time_of_a_slowing_ball() -> void:
	var target: Combatant = _field.add_body(10, FieldKit.BLUE, Vector3(0.0, 0.0, -30.0))
	target.velocity = Vector3(5.0, 0.0, 0.0)
	var def: WeaponDef = _ctx.catalog.weapon(&"smg").duplicate() as WeaponDef
	def.range_metres = 60.0
	_hold(def)
	var lead: float = _ctx.catalog.bot_profile(&"normal").lead_factor
	var metres: float = _bot.eye_position().distance_to(target.chest_position())
	var point: Vector3 = _aim.aim_point(target, BotPercept.Part.CHEST)
	assert_almost_eq(point.x, 5.0 * Ballistics.flight_time(def, metres) * lead, 0.02)
	assert_gt(
		point.x, 5.0 * (metres / def.muzzle_speed) * lead, "more than a ball that never slowed"
	)


## Puts a marker in the bot's hands on its own, with no spread, so the test sees the aim.
func _hold(def: WeaponDef) -> WeaponDef:
	var steady: WeaponDef = def.duplicate() as WeaponDef
	steady.spread = 0.0
	_bot.weapon_mount.set_loadout([steady], steady.key)
	return steady


## Fires one ball of a marker from the bot's eye height in a lane of its own, at the point
## the bot would aim at that lane's target.
func _shoot_at(def: WeaponDef, target: Combatant, lane: float) -> void:
	_bot.global_position = Vector3(lane, 0.0, 0.0)
	var steady: WeaponDef = _hold(def)
	var eye: Vector3 = _bot.eye_position()
	var point: Vector3 = _aim.aim_point(target, BotPercept.Part.CHEST)
	_ctx.projectiles.fire(BOT, steady, eye, PackedVector3Array([(point - eye).normalized()]))
