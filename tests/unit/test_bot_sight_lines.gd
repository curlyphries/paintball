extends GutTest
## Bot eyes with a wall in the way: every enemy in view gets a ray in its turn, whoever
## is shooting at the bot gets one on every look, and a look never costs more than a
## few rays.

const TICK := 1.0 / 60.0
const BOT_ID := 100
const REACTION := 0.6
## A spot the bot at the origin can see past the end of the wall, thirteen metres off.
const IN_THE_OPEN := Vector3(-12, 0, -5)

var _ctx: MatchContext
var _profile: BotProfile
var _body: Combatant
var _percept: BotPercept
var _senses: BotPerception
var _next_enemy_id: int = 200


func before_each() -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	_ctx = BotTestKit.make_context(map)
	autofree(_ctx.events)
	_profile = _ctx.catalog.bot_profile(&"normal")
	_next_enemy_id = 200
	# The bot stands at the origin looking down -Z at a wall four metres away.
	_body = BotTestKit.make_body(_ctx, self, BOT_ID, BotTestKit.RED, Vector3.ZERO)
	autofree(_body)
	_add_wall(Vector3(0, 1.5, -4), Vector3(12, 3, 0.4))
	_percept = BotPercept.new()
	_senses = BotPerception.new()
	var captain: TeamCoordinator = TeamCoordinator.for_team(_ctx, BotTestKit.RED)
	_senses.setup(_body, _ctx, _profile, captain, REACTION, _percept)
	await wait_physics_frames(3)


func after_each() -> void:
	_senses.teardown()


func test_an_enemy_in_the_open_is_seen_past_two_nearer_ones_behind_a_wall() -> void:
	_enemy_at(Vector3(-1, 0, -6))
	_enemy_at(Vector3(1, 0, -6))
	var shooter: Combatant = _enemy_at(IN_THE_OPEN)
	_look_for(3.0)
	assert_true(_percept.sees_target(), "the two nearest are hidden, the third is in plain view")
	assert_eq(_percept.best_target, shooter)
	assert_eq(_percept.visible_enemies.size(), 1, "a wall still hides whoever is behind it")


func test_everyone_in_view_gets_a_ray_in_turn_however_many_are_nearer() -> void:
	for index: int in 6:
		_enemy_at(Vector3(-2.5 + float(index), 0, -6))
	var far: Combatant = _enemy_at(IN_THE_OPEN)
	_look_for(1.5)
	assert_false(
		_percept.sees_target(), "with seven to look over, each one takes longer to pick out"
	)
	_look_for(4.5)
	assert_eq(_percept.best_target, far, "but six nearer candidates must not starve the seventh")


func test_a_look_never_ray_tests_more_than_a_few_enemies() -> void:
	var enemies: Array[Combatant] = []
	# Eight in a fan on the bot's side of the wall, all in the cone, none hidden.
	for index: int in 8:
		var angle: float = -1.2 + 2.4 * float(index) / 7.0
		enemies.append(_enemy_at(Vector3(sin(angle), 0, -cos(angle)) * 3.0))
	for step: int in 900:
		_senses.tick(TICK)
		assert_lte(_senses.tested_last_look, BotPerception.MAX_RAY_TARGETS)
	assert_eq(_senses.tested_last_look, BotPerception.MAX_RAY_TARGETS, "and it uses what it has")
	for enemy: Combatant in enemies:
		assert_true(_percept.visible_enemies.has(enemy), "%s is seen in the end" % enemy.name)


func test_whoever_shot_at_the_bot_is_remembered_and_seen() -> void:
	for index: int in 6:
		_enemy_at(Vector3(-2.5 + float(index), 0, -6))
	var shooter: Combatant = _enemy_at(IN_THE_OPEN)
	var origin: Vector3 = shooter.eye_position()
	var past_me := PackedVector3Array([(_body.chest_position() - origin).normalized()])
	_ctx.events.shot_fired.emit(shooter.id, &"rifle", origin, past_me)
	assert_eq(_percept.threat_id, shooter.id)
	_look_for(1.5)
	assert_eq(_percept.best_target, shooter, "no waiting a turn for whoever is shooting at it")
	shooter.global_position = Vector3(0, 0, 40)
	_look_for(_profile.memory_seconds + 0.5)
	assert_eq(_percept.threat_id, BotPercept.NOBODY, "forgotten after the bot's memory time")


func test_a_target_that_steps_behind_the_wall_is_dropped_at_once() -> void:
	for index: int in 6:
		_enemy_at(Vector3(-2.5 + float(index), 0, -6))
	var target: Combatant = _enemy_at(IN_THE_OPEN)
	_look_for(6.0)
	assert_eq(_percept.best_target, target, "test setup: it should be on the one it can see")
	target.global_position = Vector3(0, 0, -7)
	_look_for(BotPerception.TICK_SECONDS * 2.0)
	assert_false(_percept.sees_target(), "the current target is re-checked on every look")
	assert_true(_percept.has_last_known)


func test_the_queue_puts_the_named_ones_first_and_takes_the_rest_in_turn() -> void:
	var enemies: Array[Combatant] = []
	for index: int in 8:
		enemies.append(_enemy_at(Vector3(float(index), 0, -20)))
	var queue := BotLookQueue.new()
	var shooter_id: int = enemies[6].id
	var target_id: int = enemies[3].id
	var seen_at: Dictionary[int, int] = {}
	for look: int in 6:
		var picked: Array[Combatant] = queue.pick(enemies, [shooter_id, target_id], 3)
		assert_eq(picked.size(), 3)
		assert_eq(picked[0].id, shooter_id, "whoever is shooting at the bot, before anybody")
		assert_eq(picked[1].id, target_id, "then the enemy it is fighting")
		assert_false(seen_at.has(picked[2].id), "nobody gets a second turn before the rest")
		seen_at[picked[2].id] = look
	assert_eq(seen_at.size(), 6, "all six others, one a look")
	assert_eq(seen_at[enemies[0].id], 0, "nearest first when nobody has waited longer")


func test_one_place_always_takes_turns_so_naming_two_starves_nobody() -> void:
	var enemies: Array[Combatant] = []
	for index: int in 5:
		enemies.append(_enemy_at(Vector3(float(index), 0, -20)))
	var queue := BotLookQueue.new()
	var shooter_id: int = enemies[4].id
	var target_id: int = enemies[2].id
	var turns: Dictionary[int, int] = {}
	for look: int in 8:
		var picked: Array[Combatant] = queue.pick(enemies, [shooter_id, target_id], 2)
		assert_eq(picked.size(), 2)
		assert_eq(picked[0].id, shooter_id, "the shooter gets its ray on every look")
		turns[picked[1].id] = turns.get(picked[1].id, 0) + 1
	assert_eq(turns.size(), 4, "the other four, the bot's own target among them, share the rest")
	for id: int in turns:
		# Four looks is about half a second at seven looks a second.
		assert_eq(turns[id], 2, "one turn each every four looks")
	assert_eq(
		queue.pick(enemies, [999, target_id], 2)[0].id, target_id, "nobody shooting: the target"
	)


func test_with_nobody_named_every_slot_takes_turns() -> void:
	var enemies: Array[Combatant] = []
	for index: int in 8:
		enemies.append(_enemy_at(Vector3(float(index), 0, -20)))
	var queue := BotLookQueue.new()
	var last_picked: Dictionary[int, int] = {}
	for look: int in 12:
		for enemy: Combatant in queue.pick(enemies, [], 3):
			# Three looks is under half a second at seven looks a second.
			assert_lte(look - last_picked.get(enemy.id, look - 1), 3, "no wait longer than 3 looks")
			last_picked[enemy.id] = look
	assert_eq(last_picked.size(), 8)
	assert_eq(queue.pick([enemies[0]], [enemies[5].id], 3).size(), 1, "never more than there are")


func _enemy_at(position: Vector3) -> Combatant:
	var enemy: Combatant = BotTestKit.make_body(
		_ctx, self, _next_enemy_id, BotTestKit.BLUE, position
	)
	autofree(enemy)
	_next_enemy_id += 1
	return enemy


func _look_for(seconds: float) -> void:
	for step: int in ceili(seconds / TICK):
		_senses.tick(TICK)


func _add_wall(position: Vector3, size: Vector3) -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	add_child_autofree(wall)
	wall.global_position = position
