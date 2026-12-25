extends GutTest
## The marker a tag came from crosses the network with the tag, so every machine is told
## the same of it: packed, checked on arrival, and worth nothing if it is not a marker this
## game has.

const Fixture: GDScript = preload("res://tests/unit/net_fixture.gd")
const HOST := 1
const GUEST := 2
const OTHER := 3
const BOT := 100
const SPOT := Vector3(3.0, 1.0, 4.0)

var _fixture: RefCounted
var _ctx: MatchContext
var _sync: MatchSync


func after_each() -> void:
	_fixture.close()


func test_a_tag_says_which_marker_it_came_from() -> void:
	_open(GUEST, &"tdm")
	var read: Dictionary = _fixture.read(NetProtocol.tagged(GUEST, HOST, SPOT, &"smg"), GUEST, HOST)
	assert_eq(read["kind"], NetProtocol.TAGGED)
	assert_eq(read["marker"], &"smg")
	var plain: Dictionary = _fixture.read(NetProtocol.tagged(GUEST, HOST, SPOT), GUEST, HOST)
	assert_eq(plain["marker"], &"", "a tag that names no marker has none")


func test_a_bot_tag_says_it_too() -> void:
	_open(GUEST, &"tdm")
	var rows: Array = [NetRows.tag_row(BOT, GUEST, SPOT, &"shotgun")]
	var read: Dictionary = _fixture.read(NetProtocol.bots([], [], rows, []), HOST, HOST)
	assert_eq(read["tags"][0]["marker"], &"shotgun")
	assert_eq(read["tags"][0]["by"], GUEST)


func test_a_tag_with_a_marker_of_the_wrong_shape_is_dropped() -> void:
	_open(GUEST, &"tdm")
	var good: Dictionary = NetProtocol.tagged(GUEST, HOST, SPOT, &"smg")
	assert_false(_fixture.read(good, GUEST, HOST).is_empty())
	var long_name: String = "m".repeat(40)
	var bad: Dictionary[String, Variant] = {
		"a marker that is a number": 7,
		"a marker that is a list": ["smg"],
		"a marker name too long to be one": long_name,
	}
	for what: String in bad:
		var message: Dictionary = good.duplicate(true)
		message[NetKeys.WEAPON] = bad[what]
		assert_true(_fixture.read(message, GUEST, HOST).is_empty(), what)
	var missing: Dictionary = good.duplicate(true)
	missing.erase(NetKeys.WEAPON)
	assert_true(_fixture.read(missing, GUEST, HOST).is_empty(), "no marker field at all")
	var short_row: Array = [[BOT, GUEST, 3.0, 1.0, 4.0]]
	var bots: Dictionary = NetProtocol.bots([], [], short_row, [])
	assert_true(_fixture.read(bots, HOST, HOST).is_empty(), "a bot tag row with no marker in it")
	var number_row: Array = [[BOT, GUEST, 3.0, 1.0, 4.0, 9]]
	bots = NetProtocol.bots([], [], number_row, [])
	assert_true(_fixture.read(bots, HOST, HOST).is_empty(), "a bot tag whose marker is a number")


func test_this_machine_sends_the_marker_with_its_own_tag() -> void:
	_open(GUEST, &"tdm")
	_fixture.go_live()
	_ctx.tags.apply_tag(GUEST, HOST, SPOT, &"sniper")
	var sent: Array[Dictionary] = _fixture.sent_of(NetProtocol.TAGGED)
	assert_eq(sent.size(), 1)
	assert_eq(sent[0][NetKeys.WEAPON], "sniper")


func test_the_host_sends_the_marker_with_a_bots_tag() -> void:
	_open(HOST, &"tdm")
	_fixture.go_live()
	_ctx.tags.apply_tag(BOT, GUEST, SPOT, &"smg")
	_run(0.2)
	var tags: Array = []
	for message: Dictionary in _fixture.sent_of(NetProtocol.BOTS):
		tags.append_array(message.get(NetKeys.BOT_TAGS, []))
	assert_eq(tags.size(), 1)
	assert_eq(tags[0][5], "smg")


func test_the_marker_that_arrived_is_told_with_the_tag() -> void:
	_open(OTHER, &"tdm")
	_fixture.go_live()
	_fixture.receive(GUEST, NetProtocol.tagged(GUEST, HOST, SPOT, &"smg"))
	assert_eq(_ctx.tags.tag_marker, &"smg")
	_back_in(GUEST)
	_fixture.receive(GUEST, NetProtocol.tagged(GUEST, HOST, SPOT))
	assert_eq(_ctx.tags.tag_marker, &"", "a tag with no marker keeps nothing of the one before")
	_back_in(GUEST)
	_fixture.receive(GUEST, NetProtocol.tagged(GUEST, HOST, SPOT, &"no_such_marker"))
	assert_eq(_fixture.body(GUEST).status, Combatant.Status.OUT, "the tag itself still stands")
	assert_eq(_ctx.tags.tag_marker, &"", "but a marker this game does not have is worth nothing")


func _back_in(id: int) -> void:
	var body: Combatant = _fixture.body(id)
	body.put_in_play(body.global_position, 0.0)


func _open(local_id: int, mode_key: StringName) -> void:
	_fixture = Fixture.new(self, local_id, mode_key)
	_ctx = _fixture.ctx
	_sync = MatchSync.new()
	add_child_autofree(_sync)
	_sync.set_physics_process(false)
	_sync.setup(_ctx, _fixture.match_node)


func _run(seconds: float) -> void:
	for frame: int in int(seconds * 60.0):
		_sync._physics_process(1.0 / 60.0)
