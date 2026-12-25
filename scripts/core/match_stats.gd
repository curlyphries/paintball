class_name MatchStats
extends RefCounted
## Per-combatant stats for the scoreboard. Pure data. There is no made-up "score": the
## scoreboard is ordered by tags, the same number the match is decided on.

var _rows: Dictionary[int, Dictionary] = {}


func register(id: int, display_name: String, team_id: int) -> void:
	_ensure(id)
	_rows[id]["name"] = display_name
	_rows[id]["team"] = team_id


func record_shot_fired(id: int) -> void:
	_ensure(id)
	_rows[id]["shots_fired"] += 1


func record_shot_hit(id: int) -> void:
	_ensure(id)
	_rows[id]["shots_hit"] += 1


## metres is how far the paintball flew to make the tag, for the "longest tag" column.
func record_tag(victim_id: int, shooter_id: int, metres: float = 0.0) -> void:
	_ensure(victim_id)
	_rows[victim_id]["outs"] += 1
	_rows[victim_id]["streak"] = 0
	if shooter_id == victim_id or not _rows.has(shooter_id):
		return
	if (
		_rows[shooter_id]["team"] != TeamRoster.NO_TEAM
		and _rows[shooter_id]["team"] == _rows[victim_id]["team"]
	):
		return
	var shooter: Dictionary = _rows[shooter_id]
	shooter["tags"] += 1
	shooter["streak"] += 1
	shooter["best_streak"] = maxi(shooter["best_streak"], shooter["streak"])
	shooter["longest_tag"] = maxf(shooter["longest_tag"], metres)


func record_round_survived(id: int) -> void:
	_ensure(id)
	_rows[id]["rounds_survived"] += 1


func accuracy_percent(id: int) -> float:
	_ensure(id)
	var fired: int = _rows[id]["shots_fired"]
	if fired == 0:
		return 0.0
	return minf(float(_rows[id]["shots_hit"]) / float(fired) * 100.0, 100.0)


func tag_out_ratio(id: int) -> float:
	_ensure(id)
	var outs: int = _rows[id]["outs"]
	var tags: int = _rows[id]["tags"]
	return float(tags) if outs == 0 else float(tags) / float(outs)


## Rows in the one order the game uses everywhere: most tags first, then fewer outs, then
## name. Each row is a copy with "id", "accuracy" and "ratio" added.
func scoreboard() -> Array[Dictionary]:
	var board: Array[Dictionary] = []
	for id: int in _rows:
		var row: Dictionary = _rows[id].duplicate()
		row["id"] = id
		row["accuracy"] = accuracy_percent(id)
		row["ratio"] = tag_out_ratio(id)
		board.append(row)
	board.sort_custom(_is_ahead)
	return board


## The row at the top of the scoreboard, or an empty one if nobody is registered.
func top_player() -> Dictionary:
	var board: Array[Dictionary] = scoreboard()
	return {} if board.is_empty() else board[0]


static func _is_ahead(a: Dictionary, b: Dictionary) -> bool:
	if a["tags"] != b["tags"]:
		return a["tags"] > b["tags"]
	if a["outs"] != b["outs"]:
		return a["outs"] < b["outs"]
	if a["name"] != b["name"]:
		return str(a["name"]) < str(b["name"])
	return a["id"] < b["id"]


func _ensure(id: int) -> void:
	if _rows.has(id):
		return
	_rows[id] = {
		"name": "",
		"team": TeamRoster.NO_TEAM,
		"tags": 0,
		"outs": 0,
		"shots_fired": 0,
		"shots_hit": 0,
		"streak": 0,
		"best_streak": 0,
		"rounds_survived": 0,
		"longest_tag": 0.0,
	}
