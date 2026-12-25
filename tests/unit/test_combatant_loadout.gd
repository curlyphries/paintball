extends GutTest
## Combatant and LoadoutSetup: who may bring which markers, and when a pick lands in the hands.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const ME := 1
const BOT := 100
const STRANGER := 2

var _field: RefCounted
var _ctx: MatchContext
var _body: Combatant


func before_each() -> void:
	_field = FieldKit.new(self)
	_ctx = _field.ctx
	_ctx.local_id = ME
	_body = _field.add_body(ME, FieldKit.RED, Vector3.ZERO, false)


func after_each() -> void:
	_field.close()


func test_every_main_marker_is_on_offer_plus_the_backup() -> void:
	LoadoutSetup.offer(_ctx, ME, 0)
	var options: Array[WeaponDef] = _ctx.loadouts.options_for(ME)
	assert_eq(options, _ctx.catalog.primaries())
	assert_eq(_ctx.loadouts.defs_for(ME), [options[0], _ctx.catalog.sidearm()])


func test_the_player_starts_on_the_marker_the_match_was_set_up_with() -> void:
	_ctx.options.marker_key = &"smg"
	LoadoutSetup.offer(_ctx, ME, 0)
	assert_eq(_ctx.loadouts.picked(ME).key, &"smg")
	assert_eq(_ctx.loadouts.options_for(ME), _ctx.catalog.primaries(), "the others stay on offer")
	_ctx.options.marker_key = &"no_such_marker"
	LoadoutSetup.offer(_ctx, ME, 0)
	assert_eq(_ctx.loadouts.picked(ME), _ctx.catalog.primaries()[0], "an unknown one is the first")


func test_a_bot_brings_the_marker_its_job_likes() -> void:
	_ctx.roster.add_member(BOT, FieldKit.BLUE, true, "Bot")
	LoadoutSetup.offer(_ctx, BOT, 0)
	var role: BotRoleDef = _ctx.catalog.bot_role(_ctx.rules.role_for_slot(0))
	assert_eq(_ctx.loadouts.picked(BOT).key, role.preferred_weapon)
	assert_eq(_ctx.loadouts.options_for(BOT).size(), 1)


func test_somebody_on_another_machine_gets_no_choices_here() -> void:
	_ctx.roster.add_member(STRANGER, FieldKit.BLUE, false, "P2")
	LoadoutSetup.offer(_ctx, STRANGER, 0)
	assert_false(_ctx.loadouts.has_choices(STRANGER))


func test_the_default_kit_is_a_main_marker_and_the_backup() -> void:
	var kit: Array[WeaponDef] = LoadoutSetup.default_kit(_ctx.catalog)
	assert_eq(kit.size(), 2)
	assert_false(kit[0].sidearm)
	assert_true(kit[1].sidearm)


func test_a_pick_made_while_waiting_shows_in_the_hands_straight_away() -> void:
	LoadoutSetup.offer(_ctx, ME, 0)
	_body.hold_at(Vector3.ZERO, 0.0)
	assert_eq(_body.weapon_mount.current.key, &"rifle")
	_ctx.loadouts.choose(ME, 1)
	await wait_physics_frames(2)
	var wanted: WeaponDef = _ctx.loadouts.picked(ME)
	assert_eq(_body.weapon_mount.current, wanted)
	assert_eq(_body.weapon_mount.loadout(), _ctx.loadouts.defs_for(ME))
	assert_eq(_body.weapon_mount.ammo(), wanted.magazine)


func test_a_pick_made_in_play_waits_for_the_next_life() -> void:
	LoadoutSetup.offer(_ctx, ME, 0)
	_body.put_in_play(Vector3.ZERO, 0.0)
	var held: WeaponDef = _body.weapon_mount.current
	_ctx.loadouts.choose(ME, 1)
	await wait_physics_frames(2)
	assert_eq(_body.weapon_mount.current, held, "not swapped under you mid-fight")
	_body.put_in_play(Vector3.ZERO, 0.0)
	assert_eq(_body.weapon_mount.current, _ctx.loadouts.picked(ME))


func test_coming_back_with_the_same_markers_keeps_the_one_in_hand() -> void:
	LoadoutSetup.offer(_ctx, ME, 0)
	_body.put_in_play(Vector3.ZERO, 0.0)
	_body.weapon_mount.equip(_ctx.catalog.sidearm().key)
	_body.put_in_play(Vector3.ZERO, 0.0)
	assert_eq(_body.weapon_mount.current, _ctx.catalog.sidearm())


func test_a_body_nobody_offered_anything_keeps_what_it_holds() -> void:
	var before: Array[WeaponDef] = _body.weapon_mount.loadout().duplicate()
	_body.hold_at(Vector3.ZERO, 0.0)
	_body.put_in_play(Vector3.ZERO, 0.0)
	assert_eq(_body.weapon_mount.loadout(), before)
