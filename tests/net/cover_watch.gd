extends RefCounted
## Counts, for the online test, each time a bot takes a player's body (they left or went
## quiet) and each time the player gets it back, and how much those bodies did while a bot
## had them. It is how the test tells a covered body from a statue.

var covers: int = 0
var returns: int = 0
var metres: float = 0.0
## Shots by a covered body, and tags it made or took.
var events: int = 0

## Players whose bodies a bot is running right now, and where each stood when last looked at.
var _covered: Dictionary[int, Vector3] = {}


func reset() -> void:
	_covered.clear()
	covers = 0
	returns = 0
	metres = 0.0
	events = 0


## Call every frame. who and seconds only label the lines it prints.
func note(ctx: MatchContext, who: String, seconds: int) -> void:
	# Once the match is over the machines leave one by one. That is not what this counts.
	if ctx.phase == MatchStage.Phase.MATCH_OVER:
		return
	for id: int in ctx.roster.all_members():
		if id >= TeamRoster.FIRST_BOT_ID or id == ctx.local_id:
			continue
		var body: Combatant = ctx.combatants.find(id)
		if not ctx.roster.is_bot(id):
			if _covered.erase(id):
				returns += 1
				print("[net] %s sees player %d back, t=%d" % [who, id, seconds])
		elif body != null:
			if not _covered.has(id):
				covers += 1
				print("[net] %s sees a bot cover for %d, t=%d" % [who, id, seconds])
			else:
				metres += _covered[id].distance_to(body.global_position)
			_covered[id] = body.global_position


func on_tagged(victim_id: int, shooter_id: int) -> void:
	if _covered.has(victim_id) or _covered.has(shooter_id):
		events += 1


func on_shot(shooter_id: int) -> void:
	if _covered.has(shooter_id):
		events += 1


## The four counts, as they go into a machine's summary line.
func summary() -> String:
	return (
		"covers=%d returns=%d covered_m=%d covered_events=%d"
		% [covers, returns, int(metres), events]
	)
