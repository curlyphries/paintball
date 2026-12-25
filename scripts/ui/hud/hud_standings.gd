class_name HudStandings
extends RefCounted
## Puts the players in the one order every HUD table and score chip uses: most tags first,
## then fewer outs, then name.


## Everybody's row from the match stats, best first. In free-for-all the tags are the ones
## the match is decided on, so the table can never disagree with the score bar.
static func players(ctx: MatchContext) -> Array[Dictionary]:
	var board: Array[Dictionary] = ctx.stats.scoreboard()
	if ctx.config.kind == ModeConfig.Kind.FREE_FOR_ALL:
		for row: Dictionary in board:
			row["tags"] = ctx.scores.team_points(int(row["team"]))
	board.sort_custom(_is_ahead)
	return board


## The id of whoever is in front, or -1 until somebody has tagged somebody.
static func leader_id(ctx: MatchContext) -> int:
	var board: Array[Dictionary] = players(ctx)
	if board.is_empty() or int(board[0]["tags"]) <= 0:
		return -1
	return int(board[0]["id"])


## True when the player in front has company on the same number of tags.
static func lead_is_shared(ctx: MatchContext) -> bool:
	var board: Array[Dictionary] = players(ctx)
	return board.size() >= 2 and int(board[0]["tags"]) == int(board[1]["tags"])


## One player's row, or an empty one if the match keeps no numbers for them.
static func row_of(ctx: MatchContext, id: int) -> Dictionary:
	for row: Dictionary in players(ctx):
		if int(row["id"]) == id:
			return row
	return {}


static func tags_of(ctx: MatchContext, id: int) -> int:
	return int(row_of(ctx, id).get("tags", 0))


static func _is_ahead(a: Dictionary, b: Dictionary) -> bool:
	if int(a["tags"]) != int(b["tags"]):
		return int(a["tags"]) > int(b["tags"])
	if int(a["outs"]) != int(b["outs"]):
		return int(a["outs"]) < int(b["outs"])
	var a_name: String = str(a["name"]).to_lower()
	var b_name: String = str(b["name"]).to_lower()
	if a_name != b_name:
		return a_name < b_name
	return int(a["id"]) < int(b["id"])
