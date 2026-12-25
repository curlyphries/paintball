class_name HudRosterStrip
extends VBoxContainer
## Who is on which team, always on screen: one short column a team, your team first, with
## each player's tags and whether they are in play. In free-for-all it is the top four
## and you. A line under it says what the three marks mean.

const FONT_SIZE := 14
const REFRESH_SECONDS := 0.4
## How many lines free-for-all shows before the player's own.
const FFA_TOP := 4
const YOUR_TEAM := "%s · your team"
const EVERYONE := "TOP PLAYERS"
const EARLIER := "earlier: %d"
const IN_PLAY := "in play"
const BOT := "bot"
const OUT := "out"

var _ctx: MatchContext
var _since: float = REFRESH_SECONDS
var _drawn: String = ""


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 2)
	refresh()


func _process(delta: float) -> void:
	_since += delta
	if _since >= REFRESH_SECONDS:
		_since = 0.0
		refresh()


## Each column to draw, your team's first: {team, title, color, rows, earlier}. A row is
## {id, name, tags, out, bot, you}, most tags first. In free-for-all there is one column.
static func columns(ctx: MatchContext) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not ctx.config.is_team_mode():
		var everyone: Array[Dictionary] = _rows(ctx, ctx.roster.all_members())
		var column: Dictionary = {"team": TeamRoster.NO_TEAM, "title": EVERYONE}
		column["color"] = HudStyle.TEXT
		column["rows"] = _top_and_you(everyone)
		column["earlier"] = 0
		result.append(column)
		return result
	var mine: int = ctx.roster.team_of(ctx.local_id)
	var teams: Array[int] = ctx.roster.team_ids()
	if teams.has(mine):
		teams.erase(mine)
		teams.push_front(mine)
	for team_id: int in teams:
		var title: String = ctx.roster.team_name(team_id).to_upper()
		var column: Dictionary = {"team": team_id}
		column["title"] = YOUR_TEAM % title if team_id == mine else title
		column["color"] = HudNames.team_color(ctx, team_id)
		column["rows"] = _rows(ctx, ctx.roster.members(team_id))
		column["earlier"] = _earlier(ctx, team_id, column["rows"])
		result.append(column)
	return result


## A player's tags. They come from the score the host sends in every snapshot, so a
## machine that joined late, or only watches, shows the same numbers as everybody else.
static func tags_of(ctx: MatchContext, id: int) -> int:
	return ctx.scores.personal(id)


## Draws the strip again if anything on it has changed.
func refresh() -> void:
	var wanted: Array[Dictionary] = columns(_ctx)
	var stamp: String = str(wanted)
	if stamp == _drawn:
		return
	_drawn = stamp
	for old: Node in get_children():
		remove_child(old)
		old.queue_free()
	var teams := HBoxContainer.new()
	teams.name = "Teams"
	teams.add_theme_constant_override(&"separation", 6)
	add_child(teams)
	var any_bot: bool = false
	for column: Dictionary in wanted:
		teams.add_child(_column(column))
		for entry: Dictionary in column["rows"]:
			any_bot = any_bot or bool(entry["bot"])
	add_child(_key(any_bot))
	HudStyle.ignore_mouse(self)


static func _rows(ctx: MatchContext, ids: Array[int]) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for id: int in ids:
		var body: Combatant = ctx.combatants.find(id)
		var row: Dictionary = {"id": id, "name": HudNames.display(ctx, id)}
		row["tags"] = tags_of(ctx, id)
		row["out"] = body == null or body.status == Combatant.Status.OUT
		row["bot"] = ctx.roster.is_bot(id)
		row["you"] = id == ctx.local_id
		rows.append(row)
	rows.sort_custom(_is_ahead)
	return rows


static func _is_ahead(a: Dictionary, b: Dictionary) -> bool:
	if int(a["tags"]) != int(b["tags"]):
		return int(a["tags"]) > int(b["tags"])
	return int(a["id"]) < int(b["id"])


## The first few, and the player's own line if it is further down.
static func _top_and_you(rows: Array[Dictionary]) -> Array[Dictionary]:
	var kept: Array[Dictionary] = []
	for index: int in rows.size():
		if index < FFA_TOP or rows[index]["you"]:
			kept.append(rows[index])
	return kept


## Tags a team's score holds that none of its lines do: somebody scored them and then
## left their seat. Only where a team's score is its tags.
static func _earlier(ctx: MatchContext, team_id: int, rows: Array[Dictionary]) -> int:
	if ctx.config.kind != ModeConfig.Kind.TEAM_DEATHMATCH:
		return 0
	var counted: int = 0
	for row: Dictionary in rows:
		counted += int(row["tags"])
	return maxi(ctx.scores.team_points(team_id) - counted, 0)


func _column(column: Dictionary) -> PanelContainer:
	var color: Color = column["color"]
	var panel := PanelContainer.new()
	panel.name = "Team%d" % int(column["team"])
	var box: StyleBoxFlat = HudStyle.backing(0.55, 6, 3)
	box.border_color = color
	box.border_width_top = 3
	panel.add_theme_stylebox_override(&"panel", box)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", -2)
	panel.add_child(lines)
	var title: Label = HudStyle.label(str(column["title"]), FONT_SIZE, color)
	title.name = "Title"
	lines.add_child(title)
	for entry: Dictionary in column["rows"]:
		var line := HudRosterLine.new()
		line.name = "Player%d" % int(entry["id"])
		lines.add_child(line)
		line.setup(entry, color)
	if int(column["earlier"]) > 0:
		var earlier: Label = HudStyle.label(
			EARLIER % int(column["earlier"]), FONT_SIZE, HudStyle.DIM
		)
		earlier.name = "Earlier"
		lines.add_child(earlier)
	return panel


## What the marks mean, in words: a dot is in play, a square is a bot, a cross is out.
func _key(any_bot: bool) -> PanelContainer:
	var panel: PanelContainer = HudStyle.panel(0.55, 1)
	panel.name = "Key"
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 5)
	panel.add_child(row)
	_key_entry(row, false, false, IN_PLAY)
	if any_bot:
		_key_entry(row, false, true, BOT)
	_key_entry(row, true, false, OUT)
	return panel


func _key_entry(row: HBoxContainer, out: bool, bot: bool, words: String) -> void:
	var mark := HudRosterMark.new()
	mark.custom_minimum_size = Vector2(HudRosterLine.MARK_SIZE, HudRosterLine.MARK_SIZE)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.show_state(out, bot, HudStyle.TEXT)
	row.add_child(mark)
	row.add_child(HudStyle.label(words, FONT_SIZE, HudStyle.DIM))
