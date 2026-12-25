extends GutTest
## HostBots, NetStats and NetOutbox: bot events ride in the one bots message, and what a
## machine sends is counted and capped.

const BOT := 100
const OTHER_BOT := 101
const PLAYER := 2
const SPOT := Vector3(3.0, 1.0, -4.0)

var _bots: HostBots
var _protocol: NetProtocol


func before_each() -> void:
	var ctx := MatchContext.new()
	ctx.roster = TeamRoster.new()
	ctx.roster.add_team(0, "Red", Color.RED)
	ctx.roster.add_team(1, "Blue", Color.BLUE)
	ctx.roster.add_member(PLAYER, 0, false, "Player")
	ctx.roster.add_member(BOT, 1, true, "Splat")
	ctx.roster.add_member(OTHER_BOT, 0, true, "Dodge")
	_bots = HostBots.new()
	_bots.setup(ctx)
	_protocol = NetProtocol.new()
	_protocol.roster = ctx.roster


func test_nothing_to_say_builds_nothing() -> void:
	assert_false(_bots.has_news())
	assert_true(_bots.build().is_empty())


func test_shots_tags_and_returns_all_ride_in_one_message() -> void:
	_bots.note_shot(BOT, &"smg", SPOT, PackedVector3Array([Vector3.FORWARD]))
	_bots.note_shot(OTHER_BOT, &"shotgun", SPOT, PackedVector3Array([Vector3.LEFT, Vector3.BACK]))
	_bots.note_tag(BOT, PLAYER, SPOT)
	_bots.note_back_in(OTHER_BOT, SPOT, 1.0)
	assert_true(_bots.has_news())
	var message: Dictionary = _unpack(_bots.build())
	assert_eq(message["kind"], NetProtocol.BOTS)
	assert_eq(message["shots"].size(), 2)
	assert_eq(message["shots"][1]["weapon"], &"shotgun")
	assert_eq(message["shots"][1]["directions"].size(), 2)
	assert_eq(message["tags"].size(), 1)
	assert_eq(message["tags"][0]["id"], BOT)
	assert_eq(message["tags"][0]["by"], PLAYER)
	assert_eq(message["back_ins"].size(), 1)
	assert_eq(message["back_ins"][0]["id"], OTHER_BOT)


func test_events_go_out_once() -> void:
	_bots.note_tag(BOT, PLAYER, SPOT)
	_bots.build()
	assert_false(_bots.has_news())
	assert_true(_bots.build().is_empty(), "the same tag is not sent twice")


func test_too_many_shots_lose_the_oldest_but_never_a_tag() -> void:
	for index: int in NetProtocol.MAX_BOT_EVENTS + 10:
		_bots.note_shot(BOT, &"smg", SPOT, PackedVector3Array([Vector3.FORWARD]))
		_bots.note_tag(BOT, PLAYER, SPOT)
	var first: Dictionary = _unpack(_bots.build())
	assert_eq(first["shots"].size(), NetProtocol.MAX_BOT_EVENTS)
	assert_eq(first["tags"].size(), NetProtocol.MAX_BOT_EVENTS)
	assert_true(_bots.has_news(), "the tags that didn't fit wait for the next tick")
	var second: Dictionary = _unpack(_bots.build())
	assert_eq(second["tags"].size(), 10)
	assert_eq(second["shots"].size(), 0)


func test_clear_forgets_everything() -> void:
	_bots.note_tag(BOT, PLAYER, SPOT)
	_bots.clear()
	assert_true(_bots.build().is_empty())


func test_the_peak_is_the_busiest_single_second() -> void:
	var stats := NetStats.new()
	for index: int in 30:
		stats.note_sent(1000 + index * 10)
	assert_eq(stats.sent_peak_per_second, 30)
	for index: int in 5:
		stats.note_sent(5000 + index)
	assert_eq(stats.sent_peak_per_second, 30, "a quieter second later doesn't lower the peak")
	assert_eq(stats.sent_in_last_second(5004), 5)
	assert_eq(stats.sent_in_last_second(6100), 0)
	assert_eq(stats.sent_total, 35)


func test_a_window_that_straddles_two_bursts_counts_both() -> void:
	var stats := NetStats.new()
	for index: int in 20:
		stats.note_sent(1900 + index)
	for index: int in 20:
		stats.note_sent(2400 + index)
	assert_eq(stats.sent_peak_per_second, 40, "0.5 s apart is the same second to the relay")


func test_bot_error_keeps_the_worst_and_the_average() -> void:
	var stats := NetStats.new()
	assert_eq(stats.bot_error_average(), 0.0)
	stats.note_bot_error(0.2)
	stats.note_bot_error(1.0)
	assert_eq(stats.bot_error_max, 1.0)
	assert_almost_eq(stats.bot_error_average(), 0.6, 0.0001)


func test_the_outbox_holds_back_only_what_can_be_lost() -> void:
	var stats := NetStats.new()
	var outbox := NetOutbox.new(stats)
	var sent: int = 0
	for index: int in NetOutbox.SOFT_CAP + 20:
		sent += 1 if outbox.send(NetProtocol.ready(), false) else 0
	assert_eq(sent, NetOutbox.SOFT_CAP)
	assert_eq(stats.held_back, 20)
	assert_true(outbox.send(NetProtocol.result(-1, 0), true), "a result always goes")
	assert_eq(stats.sent_total, NetOutbox.SOFT_CAP + 1)


func _unpack(message: Dictionary) -> Dictionary:
	var wire: Variant = JSON.parse_string(JSON.stringify(message))
	var checked: Dictionary = _protocol.unpack(1, 1, wire)
	assert_false(checked.is_empty(), "the host's own bots message should pass the checks")
	return checked
