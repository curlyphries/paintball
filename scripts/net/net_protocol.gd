class_name NetProtocol
extends RefCounted
## Every message one copy of the game sends to another: its name, how it is packed for
## sending and who is allowed to send it. No other script may spell a message name.

## Bump this whenever a message changes shape. Two machines on different numbers
## refuse to start a match together. The count starts at 101.
const PROTOCOL_VERSION := 101

const HELLO := &"hello"
const PICK_TEAM := &"pick_team"
const LOBBY_STATE := &"lobby_state"
const MATCH_START := &"match_start"
const READY := &"ready"
const LEAVE_MATCH := &"leave_match"
const ROUND_START := &"round_start"
const GO_LIVE := &"go_live"
const STATE := &"state"
const BOTS := &"bots"
const SHOOT := &"shoot"
const TAGGED := &"tagged"
const BACK_IN := &"back_in"
const SCORE := &"score"
const RESULT := &"result"

## Only the room's host may send these.
const HOST_ONLY: Array[StringName] = [
	LOBBY_STATE,
	MATCH_START,
	ROUND_START,
	GO_LIVE,
	BOTS,
	SCORE,
	RESULT,
]
## These speak for one body, and it has to be the sender's own.
const OWN_BODY: Array[StringName] = [STATE, SHOOT, TAGGED, BACK_IN]

const FLAG_CROUCH := 1
const FLAG_SPRINT := 2
const FLAG_OUT := 4

## Head pitch is clamped to this on the way out, so a wild value can't get a state refused.
const MAX_PITCH := 1.5
const MAX_PELLETS := 16
const MAX_BOTS := 32
## Bot shots, tags and returns that fit in one bots message.
const MAX_BOT_EVENTS := 64
const MAX_BODIES := 48
const MAX_TEAMS := 16

## Set once the match has a roster, so "is this id a bot" can be answered. Null in the lobby.
var roster: TeamRoster
## This machine's own player, or -1 in the lobby. The host may speak for that body too,
## when it has put a bot in it because this machine went quiet.
var local_id: int = -1
## Messages refused so far, for the tests and the debug overlay.
var rejected: int = 0
## Rows left out of a bots message that was otherwise fine (see NetOwnership).
var rows_skipped: int = 0
## Warnings printed so far: one per kind per sender, however many messages were refused.
var warnings_issued: int = 0

var _warned: Dictionary[String, bool] = {}


## Checks a message that arrived from from_id and returns it with typed values:
## {"kind": StringName, "from": int, ...}. Returns {} for anything that is malformed,
## from the wrong sender or unknown. Never raises an error.
func unpack(from_id: int, host_id: int, data: Variant) -> Dictionary:
	if not data is Dictionary:
		return _reject(from_id, &"unknown", "not a table")
	var raw: Dictionary = data
	var kind: StringName = _kind_of(raw)
	if kind == &"":
		return _reject(from_id, &"unknown", "no known message name")
	if HOST_ONLY.has(kind) and from_id != host_id:
		return _reject(from_id, kind, "only the host may send it")
	var reader := NetReader.new(raw)
	var message: Dictionary = NetUnpack.read(kind, reader, raw)
	if reader.ok:
		if kind == BOTS:
			rows_skipped += NetOwnership.keep_bot_rows(message, roster, local_id)
		else:
			NetOwnership.check(kind, from_id, message, roster, reader)
	if not reader.ok:
		return _reject(from_id, kind, reader.problem)
	message["kind"] = kind
	message["from"] = from_id
	return message


static func hello(player_name: String) -> Dictionary:
	return {NetKeys.KIND: String(HELLO), NetKeys.PROTO: PROTOCOL_VERSION, NetKeys.NAME: player_name}


static func pick_team(team_id: int) -> Dictionary:
	return {NetKeys.KIND: String(PICK_TEAM), NetKeys.TEAM: team_id}


## options is a LobbyRoom.options(). teams maps a player id to its team. versions maps a
## player id to the protocol version it said hello with, as the host heard it.
static func lobby_state(
	options: Dictionary, teams: Dictionary[int, int], versions: Dictionary[int, int] = {}
) -> Dictionary:
	return {
		NetKeys.KIND: String(LOBBY_STATE),
		NetKeys.PROTO: PROTOCOL_VERSION,
		NetKeys.OPTIONS: options,
		NetKeys.TEAMS: _keyed(teams),
		NetKeys.VERSIONS: _keyed(versions),
	}


## roster_data is a TeamRoster.to_dict().
static func match_start(
	options: Dictionary, roster_data: Dictionary, seed_value: int
) -> Dictionary:
	return {
		NetKeys.KIND: String(MATCH_START),
		NetKeys.PROTO: PROTOCOL_VERSION,
		NetKeys.OPTIONS: options,
		NetKeys.ROSTER: roster_data,
		NetKeys.SEED: seed_value,
	}


static func ready() -> Dictionary:
	return {NetKeys.KIND: String(READY)}


static func leave_match() -> Dictionary:
	return {NetKeys.KIND: String(LEAVE_MATCH)}


static func round_start(
	number: int, spots: Dictionary[int, Transform3D], countdown: float
) -> Dictionary:
	var packed: Dictionary = {}
	for id: int in spots:
		var spot: Transform3D = spots[id]
		var row: Array = NetRows.point(spot.origin)
		row.append(snappedf(spot.basis.get_euler().y, 0.001))
		packed[str(id)] = row
	return {
		NetKeys.KIND: String(ROUND_START),
		NetKeys.NUMBER: number,
		NetKeys.COUNTDOWN: snappedf(countdown, 0.01),
		NetKeys.SPOTS: packed,
	}


static func go_live(number: int) -> Dictionary:
	return {NetKeys.KIND: String(GO_LIVE), NetKeys.NUMBER: number}


static func flags(crouch: bool, sprint: bool, out: bool) -> int:
	return (
		(FLAG_CROUCH if crouch else 0) | (FLAG_SPRINT if sprint else 0) | (FLAG_OUT if out else 0)
	)


## weapon_key is the marker in the body's hands, so the others draw the right one.
static func state(
	id: int, position: Vector3, yaw: float, pitch: float, flag_bits: int, weapon_key: StringName
) -> Dictionary:
	return {
		NetKeys.KIND: String(STATE),
		NetKeys.ID: id,
		NetKeys.POSITION: NetRows.point(position),
		NetKeys.YAW: snappedf(yaw, 0.001),
		NetKeys.PITCH: snappedf(clampf(pitch, -MAX_PITCH, MAX_PITCH), 0.001),
		NetKeys.FLAGS: flag_bits,
		NetKeys.WEAPON: String(weapon_key),
	}


## Every bot's state plus what the bots did since the last one, all in one message.
## Each list holds rows built by NetRows.
static func bots(rows: Array, shots: Array, tags: Array, back_ins: Array) -> Dictionary:
	var message: Dictionary = {NetKeys.KIND: String(BOTS), NetKeys.BOT_ROWS: rows}
	if not shots.is_empty():
		message[NetKeys.BOT_SHOTS] = shots
	if not tags.is_empty():
		message[NetKeys.BOT_TAGS] = tags
	if not back_ins.is_empty():
		message[NetKeys.BOT_RETURNS] = back_ins
	return message


static func shoot(
	id: int, weapon_key: StringName, origin: Vector3, directions: PackedVector3Array
) -> Dictionary:
	return {
		NetKeys.KIND: String(SHOOT),
		NetKeys.ID: id,
		NetKeys.WEAPON: String(weapon_key),
		NetKeys.ORIGIN: NetRows.point(origin),
		NetKeys.DIRECTIONS: NetRows.flat_directions(directions),
	}


static func tagged(
	victim_id: int, shooter_id: int, position: Vector3, marker_key: StringName = &""
) -> Dictionary:
	return {
		NetKeys.KIND: String(TAGGED),
		NetKeys.ID: victim_id,
		NetKeys.BY: shooter_id,
		NetKeys.POSITION: NetRows.point(position),
		NetKeys.WEAPON: String(marker_key),
	}


static func back_in(id: int, position: Vector3, yaw: float) -> Dictionary:
	return {
		NetKeys.KIND: String(BACK_IN),
		NetKeys.ID: id,
		NetKeys.POSITION: NetRows.point(position),
		NetKeys.YAW: snappedf(yaw, 0.001),
	}


## The host's snapshot. scores is a ScoreKeeper.snapshot(). flow is what HostFlow.stamp()
## returns: the phase, round and results, plus a running number and the host's tag count
## (so an old snapshot can be told from a new one) and the people whose bodies bots run.
static func score(scores: Dictionary, clock_seconds: float, flow: Dictionary) -> Dictionary:
	return {
		NetKeys.KIND: String(SCORE),
		NetKeys.SCORES:
		{
			NetKeys.TEAMS: _keyed(scores.get("teams", {})),
			NetKeys.PERSONAL: _keyed(scores.get("personal", {})),
		},
		NetKeys.CLOCK: snappedf(clock_seconds, 0.01),
		NetKeys.PHASE: flow.get("phase", 0),
		NetKeys.NUMBER: flow.get("number", 0),
		NetKeys.ROUND_RESULT: flow.get("round_result", -1),
		NetKeys.MATCH_RESULT: flow.get("match_result", -1),
		NetKeys.SEQUENCE: flow.get("sequence", 0),
		NetKeys.TAG_COUNT: flow.get("tag_count", 0),
		NetKeys.BOT_RUN: flow.get("bot_run", []),
	}


static func result(round_result: int, match_result: int) -> Dictionary:
	return {
		NetKeys.KIND: String(RESULT),
		NetKeys.ROUND_RESULT: round_result,
		NetKeys.MATCH_RESULT: match_result,
	}


func _kind_of(raw: Dictionary) -> StringName:
	var named: Variant = raw.get(NetKeys.KIND)
	if named is String and NetUnpack.KINDS.has(StringName(named)):
		return StringName(named)
	return &""


## Drops a message, with one warning per kind per sender so a broken client can't flood the log.
func _reject(from_id: int, kind: StringName, why: String) -> Dictionary:
	rejected += 1
	var key: String = "%d/%s" % [from_id, kind]
	if not _warned.has(key):
		_warned[key] = true
		warnings_issued += 1
		push_warning(
			(
				"Net: dropped '%s' from player %d: %s (further ones are dropped quietly)"
				% [kind, from_id, why]
			)
		)
	return {}


## JSON only has text keys, so ids go out as text.
static func _keyed(table: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in table:
		out[str(key)] = table[key]
	return out
