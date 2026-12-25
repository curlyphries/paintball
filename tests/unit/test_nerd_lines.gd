extends GutTest
## The nerd stats panel: what each line says, that the panel shows a player's own live
## numbers, and that it does nothing while hidden.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const ME := 1

var _field: RefCounted
var _ctx: MatchContext
var _panel: PerfOverlay


func before_each() -> void:
	_field = FieldKit.new(self)
	_ctx = _field.ctx
	_ctx.local_id = ME
	_field.add_body(ME, FieldKit.RED, Vector3(12.3, 0.0, -4.5), false)
	_field.add_body(100, FieldKit.BLUE, Vector3(5.0, 0.0, 0.0))
	_panel = PerfOverlay.new()
	# Never the player's own switch: this file does not exist, so the panel starts hidden.
	_panel.prefs_path = "user://test_nerd_lines_no_such_file.cfg"
	_field.world.add_child(_panel)
	_panel.setup(_ctx)


func after_each() -> void:
	_field.close()


func test_each_line_says_its_numbers_plainly() -> void:
	assert_eq(NerdLines.frames(60.0), "60 fps · 16.7 ms a frame")
	assert_eq(NerdLines.network(42, 18, 55), "Ping 42 ms · 18 msgs/s out · 55 in")
	assert_eq(NerdLines.network(-1, 0, 0), "Ping ... · 0 msgs/s out · 0 in")
	assert_eq(NerdLines.speed(6.04), "Speed 6.0 m/s")
	assert_eq(NerdLines.shooting(7.71, 31.4, 5.0), "Shots 7.7/s · 31% hit (last 5 s)")
	assert_eq(NerdLines.shooting(0.0, -1.0, 5.0), "Shots 0.0/s · no shots (last 5 s)")
	assert_eq(NerdLines.paintballs(12), "Paintballs in the air 12")
	assert_eq(NerdLines.position(Vector3(12.3, 0.0, -4.5)), "Position 12.3, 0.0, -4.5")


func test_the_marker_line_gives_speed_reach_and_drop() -> void:
	var def: WeaponDef = GameCatalog.load_default().weapon(&"rifle").duplicate() as WeaponDef
	def.display_name = "Rifle"
	def.muzzle_speed = 60.0
	def.range_metres = 50.0
	var drop: String = "%.1f" % Ballistics.drop_at(def, 30.0)
	assert_eq(NerdLines.marker(def), "Rifle: 60 m/s · reach 50 m · drops %s m at 30 m" % drop)
	def.range_metres = 15.0
	assert_string_contains(NerdLines.marker(def), "at 15 m", "a short marker stops sooner")
	assert_eq(NerdLines.marker(null), "No marker in hand")


func test_the_panel_is_hidden_and_idle_until_asked_for() -> void:
	assert_false(_panel.is_shown())
	assert_false(_panel.is_processing(), "hidden, it does no work")
	_panel.set_nerd_stats(true)
	assert_true(_panel.is_shown())
	assert_true(_panel.is_processing())
	_panel.set_nerd_stats(false)
	assert_false(_panel.is_processing())


func test_the_settings_switch_reaches_a_panel_that_is_on_screen() -> void:
	NerdPrefs.announce(get_tree(), true)
	assert_true(_panel.is_shown())
	NerdPrefs.announce(get_tree(), false)
	assert_false(_panel.is_shown())


func test_the_panel_shows_the_players_own_numbers() -> void:
	_panel.set_nerd_stats(true)
	var body: Combatant = _ctx.local_combatant()
	body.velocity = Vector3(3.0, -9.0, 4.0)
	var lines: String = "\n".join(_panel.lines())
	assert_string_contains(lines, "fps")
	assert_string_contains(lines, "Speed 5.0 m/s", "falling is left out of the speed")
	assert_string_contains(lines, "Position 12.3, 0.0, -4.5")
	assert_string_contains(lines, "Paintballs in the air 0")
	assert_string_contains(lines, "%s:" % body.weapon_mount.current.display_name)
	assert_string_contains(lines, "reach %d m" % roundi(body.weapon_mount.current.range_metres))
	assert_false(lines.contains("Ping"), "no network line in a solo match")


func test_an_online_match_adds_the_network_line() -> void:
	_ctx.options.networked = true
	_panel.set_nerd_stats(true)
	assert_string_contains("\n".join(_panel.lines()), "Ping")


func test_paintballs_in_the_air_are_counted() -> void:
	_panel.set_nerd_stats(true)
	var aims: PackedVector3Array = [Vector3.UP, Vector3.UP]
	_ctx.projectiles.fire(ME, _ctx.catalog.weapon(&"rifle"), Vector3(0.0, 2.0, 0.0), aims)
	assert_string_contains("\n".join(_panel.lines()), "Paintballs in the air 2")


func test_a_watcher_with_no_body_still_gets_a_panel() -> void:
	_ctx.local_id = -1
	_panel.set_nerd_stats(true)
	var lines: String = "\n".join(_panel.lines())
	assert_string_contains(lines, "fps")
	assert_false(lines.contains("Speed"))
