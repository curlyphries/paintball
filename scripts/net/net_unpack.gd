class_name NetUnpack
extends RefCounted
## Turns the raw table of one incoming message into typed values, field by field.
## NetProtocol decides who may send what. This only checks the shape.

const KINDS: Array[StringName] = [
	NetProtocol.HELLO,
	NetProtocol.PICK_TEAM,
	NetProtocol.LOBBY_STATE,
	NetProtocol.MATCH_START,
	NetProtocol.READY,
	NetProtocol.LEAVE_MATCH,
	NetProtocol.ROUND_START,
	NetProtocol.GO_LIVE,
	NetProtocol.STATE,
	NetProtocol.BOTS,
	NetProtocol.SHOOT,
	NetProtocol.TAGGED,
	NetProtocol.BACK_IN,
	NetProtocol.SCORE,
	NetProtocol.RESULT,
]
const MAX_ROUND := 1000
const MAX_PHASE := 4
const MAX_SCORE := 100000
const MAX_VERSION := 1000000
const MAX_COUNTDOWN := 60.0
const MAX_CLOCK := 86400.0
const MAX_NAME := 24
const MAX_SEQUENCE := 2147483647
const MAX_TAG_COUNT := 1000000
const PITCH_LIMIT := 1.6


## The typed fields of one message. Problems are left on the reader.
static func read(kind: StringName, reader: NetReader, raw: Dictionary) -> Dictionary:
	# ready and leave_match carry nothing.
	var message: Dictionary = {}
	match kind:
		NetProtocol.HELLO:
			message["proto"] = reader.whole(NetKeys.PROTO, 0, MAX_VERSION)
			message["name"] = reader.text(NetKeys.NAME, MAX_NAME)
		NetProtocol.PICK_TEAM:
			message["team"] = reader.whole(NetKeys.TEAM, TeamRoster.NO_TEAM, NetProtocol.MAX_TEAMS)
		NetProtocol.LOBBY_STATE:
			message = NetUnpackSetup.lobby_state(reader)
		NetProtocol.MATCH_START:
			message = NetUnpackSetup.match_start(reader)
		NetProtocol.ROUND_START:
			message = _round_start(reader)
		NetProtocol.GO_LIVE:
			message["number"] = reader.whole(NetKeys.NUMBER, 0, MAX_ROUND)
		NetProtocol.STATE:
			message = _state(reader)
		NetProtocol.BOTS:
			message = _bots(reader, raw)
		NetProtocol.SHOOT, NetProtocol.TAGGED, NetProtocol.BACK_IN:
			message = _own_event(kind, reader)
		NetProtocol.SCORE:
			message = _score(reader)
		NetProtocol.RESULT:
			message = _results(reader)
	return message


## The three things a player says about its own body apart from where it is.
static func _own_event(kind: StringName, reader: NetReader) -> Dictionary:
	var message: Dictionary = {"id": reader.id(NetKeys.ID)}
	match kind:
		NetProtocol.SHOOT:
			message["weapon"] = StringName(reader.text(NetKeys.WEAPON, 32))
			message["origin"] = reader.position(NetKeys.ORIGIN)
			message["directions"] = reader.directions(NetKeys.DIRECTIONS, NetProtocol.MAX_PELLETS)
		NetProtocol.TAGGED:
			message["by"] = reader.whole(NetKeys.BY, -1, NetReader.MAX_ID)
			message["position"] = reader.position(NetKeys.POSITION)
			message["marker"] = StringName(reader.text(NetKeys.WEAPON, 32))
		NetProtocol.BACK_IN:
			message["position"] = reader.position(NetKeys.POSITION)
			message["yaw"] = reader.angle(NetKeys.YAW)
	return message


static func flag_fields(bits: int) -> Dictionary:
	return {
		"crouch": bits & NetProtocol.FLAG_CROUCH != 0,
		"sprint": bits & NetProtocol.FLAG_SPRINT != 0,
		"out": bits & NetProtocol.FLAG_OUT != 0,
	}


static func _state(reader: NetReader) -> Dictionary:
	var message: Dictionary = flag_fields(reader.whole(NetKeys.FLAGS, 0, 15))
	message["id"] = reader.id(NetKeys.ID)
	message["position"] = reader.position(NetKeys.POSITION)
	message["yaw"] = reader.angle(NetKeys.YAW)
	message["pitch"] = reader.number(NetKeys.PITCH, -PITCH_LIMIT, PITCH_LIMIT)
	message["weapon"] = StringName(reader.text(NetKeys.WEAPON, 32))
	return message


static func _round_start(reader: NetReader) -> Dictionary:
	var spots: Dictionary[int, Transform3D] = {}
	var packed: Dictionary = reader.table(NetKeys.SPOTS, NetProtocol.MAX_BODIES)
	for key: Variant in packed:
		var row: Array = reader.row_from(packed[key], "spot", 4)
		var origin: Vector3 = reader.position_from(row[0], row[1], row[2], "spot")
		var yaw: float = reader.angle_from(row[3], "spot yaw")
		spots[key_id(reader, key)] = Transform3D(Basis(Vector3.UP, yaw), origin)
	return {
		"number": reader.whole(NetKeys.NUMBER, 1, MAX_ROUND),
		"countdown": reader.number(NetKeys.COUNTDOWN, 0.0, MAX_COUNTDOWN),
		"spots": spots,
	}


static func _bots(reader: NetReader, raw: Dictionary) -> Dictionary:
	var message: Dictionary = {"bots": [], "shots": [], "tags": [], "back_ins": []}
	for item: Variant in reader.list(NetKeys.BOT_ROWS, NetProtocol.MAX_BOTS):
		var row: Array = reader.row_from(item, "bot", 7)
		var bot: Dictionary = flag_fields(reader.whole_from(row[6], "bot flags", 0, 15))
		bot["id"] = reader.id_from(row[0], "bot id")
		bot["position"] = reader.position_from(row[1], row[2], row[3], "bot")
		bot["yaw"] = reader.angle_from(row[4], "bot yaw")
		bot["pitch"] = reader.number_from(row[5], "bot pitch", -PITCH_LIMIT, PITCH_LIMIT)
		message["bots"].append(bot)
	for item: Variant in _optional_list(reader, raw, NetKeys.BOT_SHOTS):
		var row: Array = reader.row_from(item, "bot shot", 6)
		var shot: Dictionary = {
			"id": reader.id_from(row[0], "bot shot id"),
			"weapon": StringName(reader.text_from(row[1], "bot shot marker", 32)),
			"origin": reader.position_from(row[2], row[3], row[4], "bot shot"),
			"directions": reader.directions_from(row[5], "bot shot", NetProtocol.MAX_PELLETS),
		}
		message["shots"].append(shot)
	for item: Variant in _optional_list(reader, raw, NetKeys.BOT_TAGS):
		var row: Array = reader.row_from(item, "bot tag", 6)
		var tag: Dictionary = {
			"id": reader.id_from(row[0], "bot tag victim"),
			"by": reader.whole_from(row[1], "bot tag shooter", -1, NetReader.MAX_ID),
			"position": reader.position_from(row[2], row[3], row[4], "bot tag"),
			"marker": StringName(reader.text_from(row[5], "bot tag marker", 32)),
		}
		message["tags"].append(tag)
	for item: Variant in _optional_list(reader, raw, NetKeys.BOT_RETURNS):
		var row: Array = reader.row_from(item, "bot return", 5)
		var back: Dictionary = {
			"id": reader.id_from(row[0], "bot return id"),
			"position": reader.position_from(row[1], row[2], row[3], "bot return"),
			"yaw": reader.angle_from(row[4], "bot return yaw"),
		}
		message["back_ins"].append(back)
	return message


static func _optional_list(reader: NetReader, raw: Dictionary, key: String) -> Array:
	return reader.list(key, NetProtocol.MAX_BOT_EVENTS) if raw.has(key) else []


static func _score(reader: NetReader) -> Dictionary:
	var inner := NetReader.new(reader.table(NetKeys.SCORES, 2))
	var scores: Dictionary = {
		"teams": _points(reader, inner.table(NetKeys.TEAMS, NetProtocol.MAX_BODIES)),
		"personal": _points(reader, inner.table(NetKeys.PERSONAL, NetProtocol.MAX_BODIES)),
	}
	if not inner.ok:
		reader.fail(inner.problem)
	var message: Dictionary = _results(reader)
	message["scores"] = scores
	message["clock"] = reader.number(NetKeys.CLOCK, 0.0, MAX_CLOCK)
	message["phase"] = reader.whole(NetKeys.PHASE, 0, MAX_PHASE)
	message["number"] = reader.whole(NetKeys.NUMBER, 0, MAX_ROUND)
	message["sequence"] = reader.whole(NetKeys.SEQUENCE, 0, MAX_SEQUENCE)
	message["tag_count"] = reader.whole(NetKeys.TAG_COUNT, 0, MAX_TAG_COUNT)
	var bot_run: Array[int] = []
	for item: Variant in reader.list(NetKeys.BOT_RUN, NetProtocol.MAX_BODIES):
		bot_run.append(reader.id_from(item, "bot-run id"))
	message["bot_run"] = bot_run
	return message


static func _results(reader: NetReader) -> Dictionary:
	return {
		"round_result": reader.whole(NetKeys.ROUND_RESULT, ScoreKeeper.TIE, NetReader.MAX_ID),
		"match_result": reader.whole(NetKeys.MATCH_RESULT, ScoreKeeper.TIE, NetReader.MAX_ID),
	}


static func _points(reader: NetReader, packed: Dictionary) -> Dictionary[int, int]:
	var points: Dictionary[int, int] = {}
	for key: Variant in packed:
		points[key_id(reader, key)] = reader.whole_from(packed[key], "points", 0, MAX_SCORE)
	return points


## A table key that has to be an id written as text, the way JSON carries it.
static func key_id(reader: NetReader, key: Variant) -> int:
	var as_text: String = str(key)
	if not as_text.is_valid_int():
		reader.fail("'%s' is not an id" % as_text.left(16))
		return -1
	return reader.whole_from(as_text.to_int(), "id", 0, NetReader.MAX_ID)
