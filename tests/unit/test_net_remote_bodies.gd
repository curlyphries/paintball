extends GutTest
## RemoteBodies, ShotGate and OwnBodySync: what another machine says about a body is
## checked before it is shown here, and a stale or repeated word changes nothing.

const Fixture: GDScript = preload("res://tests/unit/net_fixture.gd")
const HOST := 1
const GUEST := 2
const OTHER := 3
const BOT := 100

## One paintball, straight ahead.
var _aim := PackedVector3Array([Vector3.FORWARD])
var _fixture: RefCounted
var _ctx: MatchContext
var _bodies: RemoteBodies
var _stats: NetStats
var _now_msec: int = 100000
var _tags_seen: Array[int] = []


func before_each() -> void:
	_start(&"tdm")


func after_each() -> void:
	_fixture.close()


func test_an_honest_shot_is_flown() -> void:
	_shoot(OTHER, &"smg", _eye(OTHER), _aim)
	assert_eq(_ctx.projectiles.active_count(), 1)
	assert_eq(_stats.shots_flown, 1)
	assert_eq(_stats.shots_refused, 0)


func test_a_shot_from_a_body_that_is_out_is_refused() -> void:
	_ctx.tags.apply_tag(OTHER, HOST, Vector3.ZERO)
	_shoot(OTHER, &"smg", _eye(OTHER), _aim)
	assert_eq(_ctx.projectiles.active_count(), 0)
	assert_eq(_stats.shots_refused, 1)
	assert_string_contains(_bodies.gate.last_refusal, "not in play")


func test_a_marker_the_body_does_not_carry_is_handed_to_it_once() -> void:
	var mount: WeaponMount = _fixture.body(OTHER).weapon_mount
	var smg: Array[WeaponDef] = [_ctx.catalog.weapon(&"smg")]
	mount.set_loadout(smg, &"smg")
	for times: int in 2:
		_state(OTHER, _fixture.body(OTHER).global_position, false, &"sniper")
		assert_eq(mount.current.key, &"sniper", "their pick shows here too")
		assert_eq(mount.loadout().size(), 2, "and the same word twice hands over nothing new")
	_shoot(OTHER, &"rifle", _eye(OTHER), _aim)
	assert_eq(_ctx.projectiles.active_count(), 1, "a shot brings its marker with it")
	assert_eq(mount.loadout().size(), 3)


func test_a_marker_nobody_has_is_ignored() -> void:
	var before: WeaponDef = _fixture.body(OTHER).weapon_mount.current
	_state(OTHER, _fixture.body(OTHER).global_position, false, &"no_such_marker")
	assert_same(_fixture.body(OTHER).weapon_mount.current, before)
	_shoot(OTHER, &"no_such_marker", _eye(OTHER), _aim)
	assert_eq(_ctx.projectiles.active_count(), 0)


func test_a_shot_from_somewhere_the_shooter_is_not_is_refused() -> void:
	_shoot(OTHER, &"smg", _eye(OTHER) + Vector3(10.0, 0.0, 0.0), _aim)
	assert_eq(_ctx.projectiles.active_count(), 0)
	assert_string_contains(_bodies.gate.last_refusal, "isn't")
	_shoot(OTHER, &"smg", _eye(OTHER) + Vector3(2.0, 0.0, 0.0), _aim)
	assert_eq(_ctx.projectiles.active_count(), 1, "a couple of metres of lag is fine")


func test_the_paintball_count_has_to_match_the_marker() -> void:
	var pellets: int = _ctx.catalog.weapon(&"shotgun").pellets
	var spray := PackedVector3Array()
	for index: int in pellets:
		spray.append(Vector3.FORWARD)
	_shoot(OTHER, &"smg", _eye(OTHER), spray)
	assert_eq(_ctx.projectiles.active_count(), 0, "a Hornet does not fire a spray at once")
	_shoot(OTHER, &"shotgun", _eye(OTHER), _aim)
	assert_eq(_ctx.projectiles.active_count(), 0, "and a Confetti does not fire just one")
	_shoot(OTHER, &"shotgun", _eye(OTHER), spray)
	assert_eq(_ctx.projectiles.active_count(), pellets)
	assert_eq(_stats.shots_refused, 2)


func test_a_marker_that_does_not_exist_is_refused() -> void:
	_shoot(OTHER, &"no_such_marker", _eye(OTHER), _aim)
	assert_eq(_stats.shots_refused, 1)


func test_a_flood_of_shots_cannot_churn_the_paintballs() -> void:
	# The ring holds 160 paintballs. Before the check, 160 shoot messages from one
	# machine pushed everybody else's paintballs out of it.
	_shoot(HOST, &"smg", _eye(HOST), _aim)
	for index: int in 400:
		_shoot(OTHER, &"smg", _eye(OTHER), _aim)
	assert_lt(_stats.shots_flown, 12, "only a short burst gets through")
	assert_gt(_stats.shots_refused, 380)
	assert_lt(_ctx.projectiles.active_count(), 12)
	# Their marker fires again at its own pace afterwards.
	_now_msec += 2000
	_shoot(OTHER, &"smg", _eye(OTHER), _aim)
	assert_string_contains(_bodies.gate.last_refusal, "faster", "the refusals were about speed")
	assert_eq(_ctx.projectiles.active_count(), _stats.shots_flown)


func test_firing_as_fast_as_the_marker_allows_is_never_refused() -> void:
	var interval: int = int(_ctx.catalog.weapon(&"smg").fire_interval * 1000.0)
	for index: int in 60:
		_shoot(OTHER, &"smg", _eye(OTHER), _aim)
		_now_msec += interval
	assert_eq(_stats.shots_refused, 0)
	assert_eq(_stats.shots_flown, 60)


func test_honest_shots_that_arrive_in_a_clump_are_all_flown() -> void:
	# Four shots fired 0.12 s apart can land in the same frame after a hiccup on the line.
	for index: int in 4:
		_shoot(OTHER, &"smg", _eye(OTHER), _aim)
	assert_eq(_stats.shots_refused, 0)


func test_a_remote_marker_is_shown_without_waiting_for_a_shot() -> void:
	assert_eq(_fixture.body(OTHER).weapon_mount.current.key, &"smg")
	_state(OTHER, _fixture.body(OTHER).global_position, false, &"sniper")
	assert_eq(_fixture.body(OTHER).weapon_mount.current.key, &"sniper")
	_state(OTHER, _fixture.body(OTHER).global_position, false, &"no_such_marker")
	assert_eq(
		_fixture.body(OTHER).weapon_mount.current.key, &"sniper", "an unknown one changes nothing"
	)
	_shoot(OTHER, &"pistol", _eye(OTHER), _aim)
	assert_eq(
		_fixture.body(OTHER).weapon_mount.current.key, &"pistol", "a shot shows its marker too"
	)


func test_a_return_straight_after_a_tag_is_not_believed() -> void:
	var spot: Vector3 = _fixture.body(OTHER).global_position
	_bodies.apply_tag({"id": OTHER, "by": HOST, "position": spot}, false)
	assert_eq(_fixture.body(OTHER).status, Combatant.Status.OUT)
	_now_msec += 1000
	_bodies.apply_back_in({"id": OTHER, "position": spot, "yaw": 0.0}, false)
	assert_eq(_fixture.body(OTHER).status, Combatant.Status.OUT, "one second out is not the wait")
	assert_eq(_stats.returns_refused, 1)
	_now_msec += 3500
	_bodies.apply_back_in({"id": OTHER, "position": spot, "yaw": 0.0}, false)
	assert_true(_fixture.body(OTHER).is_in_play(), "four and a half seconds is")


func test_saying_in_play_straight_after_a_tag_does_not_bring_a_body_back_either() -> void:
	var spot: Vector3 = _fixture.body(OTHER).global_position
	_bodies.apply_tag({"id": OTHER, "by": HOST, "position": spot}, false)
	# A tagged body waits out the mode's timer, and the least time out is most of that
	# timer: 2.4 s here.
	for step: int in 10:
		_now_msec += 200
		_state(OTHER, spot, false)
	assert_eq(_fixture.body(OTHER).status, Combatant.Status.OUT, "two seconds of saying so")
	for step: int in 12:
		_now_msec += 200
		_state(OTHER, spot, false)
	assert_true(_fixture.body(OTHER).is_in_play(), "past four seconds the owner is believed")


func test_in_elimination_the_owner_is_believed_at_once() -> void:
	_fixture.close()
	_start(&"elimination")
	var spot: Vector3 = _fixture.body(OTHER).global_position
	_bodies.apply_tag({"id": OTHER, "by": HOST, "position": spot}, false)
	_now_msec += 500
	_bodies.apply_back_in({"id": OTHER, "position": spot, "yaw": 0.0}, false)
	assert_eq(_stats.returns_refused, 0, "nobody comes back in this mode, so no least time out")


func test_a_lost_tag_is_put_right_and_the_late_tag_then_changes_nothing() -> void:
	var spot: Vector3 = _fixture.body(OTHER).global_position
	_state(OTHER, spot, true)
	assert_true(_fixture.body(OTHER).is_in_play(), "one state is not enough to take a body out")
	_now_msec += 1100
	_state(OTHER, spot, true)
	assert_eq(_fixture.body(OTHER).status, Combatant.Status.OUT, "a second of disagreeing is")
	assert_eq(_tags_seen, [OTHER])
	assert_eq(_ctx.scores.team_points(Fixture.RED), 0, "nobody is named, so nobody scores")
	# The tag that was held up arrives after all.
	_bodies.apply_tag({"id": OTHER, "by": HOST, "position": spot}, false)
	assert_eq(_tags_seen, [OTHER], "the body is already out: not tagged twice")
	assert_eq(_ctx.scores.team_points(Fixture.RED), 0)


func test_a_repeated_tag_counts_once() -> void:
	var spot: Vector3 = _fixture.body(OTHER).global_position
	_bodies.apply_tag({"id": OTHER, "by": HOST, "position": spot}, false)
	_bodies.apply_tag({"id": OTHER, "by": HOST, "position": spot}, false)
	assert_eq(_tags_seen, [OTHER])
	assert_eq(_ctx.scores.team_points(Fixture.RED), 1)


func test_a_player_a_bot_covers_for_is_moved_by_the_host_only() -> void:
	_ctx.roster.set_bot(OTHER, true)
	var before: Vector3 = _fixture.body(OTHER).global_position
	_state(OTHER, before + Vector3(30.0, 0.0, 0.0), false)
	assert_eq(_fixture.body(OTHER).global_position, before, "their own word is not taken yet")
	_shoot(OTHER, &"smg", _eye(OTHER), _aim)
	assert_eq(_ctx.projectiles.active_count(), 0)
	_bodies.apply_bots(_bots_message(OTHER, before + Vector3(30.0, 0.0, 0.0), false))
	assert_almost_eq(_fixture.body(OTHER).global_position.x, before.x + 30.0, 0.01)


func test_this_machines_own_body_follows_the_host_while_the_host_runs_it() -> void:
	var own: Combatant = _fixture.body(GUEST)
	var there: Vector3 = own.global_position + Vector3(25.0, 0.0, 0.0)
	_bodies.apply_bots(_bots_message(GUEST, there, false))
	assert_almost_eq(own.global_position.x, there.x, 0.01, "moved to where the bot left it")
	assert_true(own.is_in_play())
	_bodies.apply_bots(_bots_message(GUEST, there, true))
	assert_eq(own.status, Combatant.Status.OUT, "the bot was tagged, so this body is out")
	var back: Dictionary = {"id": GUEST, "position": there, "yaw": 0.0}
	_bodies.apply_bots({"bots": [], "shots": [], "tags": [], "back_ins": [back]})
	assert_true(own.is_in_play())
	# Close enough is left alone, so the player isn't tugged about while they walk.
	_bodies.apply_bots(_bots_message(GUEST, there + Vector3(0.5, 0.0, 0.0), false))
	assert_almost_eq(own.global_position.x, there.x, 0.01)


func _start(mode_key: StringName) -> void:
	_fixture = Fixture.new(self, GUEST, mode_key)
	_ctx = _fixture.ctx
	_stats = NetStats.new()
	_bodies = RemoteBodies.new()
	_bodies.setup(_ctx, _stats)
	_bodies.clock = func() -> int: return _now_msec
	_tags_seen.clear()
	_ctx.events.combatant_tagged.connect(
		func(victim: int, _by: int, _at: Vector3) -> void: _tags_seen.append(victim)
	)
	_fixture.go_live()


func _eye(id: int) -> Vector3:
	return _fixture.body(id).eye_position()


func _shoot(id: int, weapon: StringName, origin: Vector3, directions: PackedVector3Array) -> void:
	var entry: Dictionary = {"id": id, "weapon": weapon, "origin": origin, "directions": directions}
	_bodies.apply_shot(entry, false)


func _state(id: int, position: Vector3, out: bool, weapon: StringName = &"") -> void:
	_bodies.apply_state(_entry(id, position, out, weapon), false)


func _entry(id: int, position: Vector3, out: bool, weapon: StringName = &"") -> Dictionary:
	return {
		"id": id,
		"position": position,
		"yaw": 0.0,
		"pitch": 0.0,
		"crouch": false,
		"sprint": false,
		"out": out,
		"weapon": weapon,
	}


func _bots_message(id: int, position: Vector3, out: bool) -> Dictionary:
	return {"bots": [_entry(id, position, out)], "shots": [], "tags": [], "back_ins": []}
