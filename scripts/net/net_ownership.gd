class_name NetOwnership
extends RefCounted
## Checks that a message only speaks for bodies its sender may speak for.
## A player speaks for its own body. The host also speaks for the bots, inside a bots message.

const ROW_LISTS: Array[String] = ["bots", "shots", "tags", "back_ins"]


## Leaves a problem on the reader if the sender of this message doesn't own what it talks about.
static func check(
	kind: StringName, from_id: int, message: Dictionary, roster: TeamRoster, reader: NetReader
) -> void:
	if not NetProtocol.OWN_BODY.has(kind):
		return
	var id: int = message.get("id", -1)
	if id != from_id:
		reader.fail("sender %d spoke for id %d" % [from_id, id])
	elif roster != null and not is_person(roster, id):
		reader.fail("id %d is not a player in this match" % id)
	elif kind == NetProtocol.TAGGED and not is_shooter(roster, message.get("by", -1)):
		reader.fail("tagged by id %d, who is not in this match" % int(message.get("by", -1)))


## True for a roster member a person plays (or played: a bot may be covering for them now,
## and they may still come back). Bot ids start at TeamRoster.FIRST_BOT_ID and never do.
static func is_person(roster: TeamRoster, id: int) -> bool:
	return roster.has_member(id) and id < TeamRoster.FIRST_BOT_ID


## Whoever a tag names as the shooter has to be in the match, or -1 for nobody.
static func is_shooter(roster: TeamRoster, id: int) -> bool:
	return id == -1 or roster == null or roster.has_member(id)


## Takes out of an unpacked bots message every row about a body the host is not running,
## and every tag by a shooter who isn't in the match. Returns how many rows went. The rest
## of the message stands: one stray row must not cost a machine every bot for the match.
static func keep_bot_rows(message: Dictionary, roster: TeamRoster, local_id: int) -> int:
	var dropped: int = 0
	for key: String in ROW_LISTS:
		var rows: Array = message[key]
		var kept: Array = []
		for row: Dictionary in rows:
			var fine: bool = _host_runs(roster, local_id, row["id"])
			if fine and key == "tags":
				fine = is_shooter(roster, row["by"])
			if fine:
				kept.append(row)
		dropped += rows.size() - kept.size()
		message[key] = kept
	return dropped


## The host runs every bot. If this machine went quiet for a while the host may also be
## running this machine's own body, and that is the one other body it may speak for here.
static func _host_runs(roster: TeamRoster, local_id: int, id: int) -> bool:
	if roster == null:
		return id >= TeamRoster.FIRST_BOT_ID
	return roster.is_bot(id) or (id == local_id and roster.has_member(id))
