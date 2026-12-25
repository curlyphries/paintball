extends RefCounted
## Test helper: checks the roster strip in the corner of the HUD. Who is on it, in which
## order, with whose numbers, and that it stays clear of the panels beside it.

const Probe: GDScript = preload("res://tests/ui/hud_probe.gd")
const HOSTILE_NAME := "[b]Admin[/b]"
const SETTLE := 0.6
## A drawn run on a hidden display makes few frames a second, so a check waits for what
## it is looking for and never counts frames.
const CHECK_WAIT := 8.0
## Wider than this and it comes close to the score bar in the middle.
const MOST_WIDTH := 300.0
## What the strip must never cover.
const KEEP_CLEAR: Array[String] = [
	"ScoreBar",
	"AnnouncerBanner",
	"KillFeed",
	"Crosshair",
	"OutBanner",
	"BackInBanner",
	"MarkerStrip",
	"LoadoutPicker",
	"KeyHints",
	"AmmoPanel",
	"Toast",
	"WatchPill",
]

var _probe: Probe
var _ctx: MatchContext
var _hud: MatchHud
var _strip: HudRosterStrip


func _init(probe: Probe, ctx: MatchContext, hud: MatchHud) -> void:
	_probe = probe
	_ctx = ctx
	_hud = hud
	_strip = probe.node(hud, "RosterStrip") as HudRosterStrip


## Nobody but the player moves meanwhile, so every number is the one a check has set. The
## score and the names are put back as they were for the rest of the walk.
func run() -> void:
	_probe.check(_strip != null and _strip.is_visible_in_tree(), "the roster strip is on screen")
	if _strip == null:
		return
	_hold_the_others(true)
	await _probe.wait(1.0)
	var score: Dictionary = _ctx.scores.snapshot()
	if _ctx.config.is_team_mode():
		await _team_state()
	else:
		await _everyone_state()
	await _snapshot_state()
	_ctx.scores.apply_snapshot(score)
	# The strip is drawn again a moment after a number changes, and then with other players.
	await _probe.wait(SETTLE)
	stays_clear("while playing")
	await _out_state()
	await _hostile_name_state()
	_probe.check(_probe.smallest_font(_strip) >= 14, "no roster text under 14 px")
	_probe.check(
		_strip.find_children("*", "RichTextLabel", true, false).is_empty(),
		"the roster strip has no formatted label"
	)
	_hold_the_others(false)


## Before the whistle everybody waits. Nobody has been tagged, so nobody has the cross.
func nobody_is_out() -> void:
	var crossed: PackedStringArray = []
	for column: Dictionary in HudRosterStrip.columns(_ctx):
		for row: Dictionary in column["rows"]:
			if row["out"]:
				crossed.append(str(row["name"]))
	_probe.check(crossed.is_empty(), "nobody is marked out before the whistle %s" % [crossed])


## The strip is inside the screen and over none of the other pieces that show just now.
func stays_clear(when: String) -> void:
	var mine: Rect2 = _strip.get_global_rect()
	var screen := Rect2(Vector2.ZERO, _hud.get_viewport().get_visible_rect().size)
	_probe.check(screen.encloses(mine), "the roster strip is inside the screen " + when)
	var covered: PackedStringArray = []
	for other: String in KEEP_CLEAR:
		var piece: Control = _probe.node(_hud, other) as Control
		if piece == null or not piece.is_visible_in_tree() or piece.modulate.a <= 0.0:
			continue
		var box: Rect2 = piece.get_global_rect()
		if box.has_area() and box.grow(-1.0).intersects(mine):
			covered.append(other)
	_probe.check(covered.is_empty(), "and over nothing else %s %s" % [when, covered])


func _hold_the_others(held: bool) -> void:
	for body: Combatant in _ctx.combatants.all():
		if body.id != _ctx.local_id:
			body.set_physics_process(not held)


func _team_state() -> void:
	var columns: Array[Dictionary] = HudRosterStrip.columns(_ctx)
	var teams: Array[int] = _ctx.roster.team_ids()
	_probe.check(columns.size() == teams.size(), "one column a team (%d)" % columns.size())
	var mine: int = _ctx.roster.team_of(_ctx.local_id)
	if mine != TeamRoster.NO_TEAM:
		_probe.check(int(columns[0]["team"]) == mine, "your team's column is first")
		var title: String = (_strip.find_child("Title", true, false) as Label).text
		_probe.check(title.contains("your team"), "and says it is yours in words: " + title)
	var lines: int = 0
	for column: Dictionary in columns:
		lines += (column["rows"] as Array).size()
	_probe.check(lines == _ctx.roster.all_members().size(), "a line for every player (%d)" % lines)
	var words: String = _probe.texts(_strip)
	var bot_id: int = -1
	for id: int in _ctx.roster.all_members():
		if _ctx.roster.is_bot(id):
			bot_id = id
	var marked: bool = bot_id >= 0 and _line(bot_id) != null and _line(bot_id).mark.is_bot
	_probe.check(marked, "a bot's mark is its own shape")
	_probe.check(words.contains("bot") and words.contains("out"), "and a line says what marks mean")
	_probe.check(_strip.size.x <= MOST_WIDTH, "the strip is narrow: %d px" % int(_strip.size.x))
	if _ctx.local_combatant() != null:
		_probe.check(words.contains("You"), "your own line says You")


func _everyone_state() -> void:
	var columns: Array[Dictionary] = HudRosterStrip.columns(_ctx)
	_probe.check(columns.size() == 1, "free-for-all is one column")
	var rows: Array = columns[0]["rows"]
	var most: int = HudRosterStrip.FFA_TOP + 1
	_probe.check(rows.size() <= most, "it shows the top four and you (%d lines)" % rows.size())
	# Put the player last and they must still be on the strip.
	for id: int in _ctx.roster.all_members():
		if id != _ctx.local_id:
			_ctx.scores.add_personal(id, 3)
	await _probe.wait(SETTLE)
	await _probe.wait(SETTLE)
	rows = HudRosterStrip.columns(_ctx)[0]["rows"]
	var has_me: bool = false
	for row: Dictionary in rows:
		has_me = has_me or bool(row["you"])
	_probe.check(has_me or _ctx.local_combatant() == null, "you stay on it when you are last")
	_probe.check(rows.size() == most or _ctx.local_combatant() == null, "five lines then")


## A machine that saw no tags still shows the numbers the host sent.
func _snapshot_state() -> void:
	var ids: Array[int] = _ctx.roster.all_members()
	var personal: Dictionary = {}
	for index: int in ids.size():
		personal[ids[index]] = index + 2
	var teams: Dictionary = {}
	for team_id: int in _ctx.roster.team_ids():
		teams[team_id] = _ctx.scores.team_points(team_id)
	var seen_here: int = HudStandings.tags_of(_ctx, ids[0])
	_ctx.scores.apply_snapshot({"teams": teams, "personal": personal})
	await _probe.wait(SETTLE)
	var uses_snapshot: bool = HudRosterStrip.tags_of(_ctx, ids[0]) == 2
	_probe.check(uses_snapshot and seen_here != 2, "tags come from the host's snapshot")
	var drawn: bool = await _probe.until(
		func() -> bool: return _tags_drawn(ids[0]) == "2" or not _on_strip(ids[0]), CHECK_WAIT
	)
	_probe.check(drawn, "and the strip draws that number")
	if _ctx.config.kind != ModeConfig.Kind.TEAM_DEATHMATCH:
		return
	# A team's score that its lines don't add up to gets an "earlier" line for the rest.
	var team_id: int = _ctx.roster.team_ids()[0]
	var counted: int = 0
	for id: int in _ctx.roster.members(team_id):
		counted += _ctx.scores.personal(id)
	_ctx.scores.add_team_points(team_id, counted + 6 - _ctx.scores.team_points(team_id))
	await _probe.until(func() -> bool: return _probe.texts(_strip).contains("earlier"), CHECK_WAIT)
	var words: String = _probe.texts(_strip)
	_probe.check(words.contains("earlier: 6"), "the earlier line makes a column add up: " + words)
	await _probe.shot("3a_roster")


## The last one on the strip goes out: the walk needs the first of each team later on.
func _out_state() -> void:
	var victim: Combatant = null
	for body: Combatant in _ctx.combatants.in_play():
		if body.id != _ctx.local_id and _on_strip(body.id):
			victim = body
	if victim == null:
		_probe.check(false, "somebody is in play to tag for the out mark")
		return
	var line: HudRosterLine = _line(victim.id)
	_probe.check(line != null and not line.mark.is_out, "somebody in play has a dot")
	var shooter: Combatant = _ctx.combatants.enemies_of_team(victim.team_id)[0]
	_ctx.tags.apply_tag(victim.id, shooter.id, victim.chest_position())
	var crossed: bool = await _probe.until(
		func() -> bool:
			var now: HudRosterLine = _line(victim.id)
			return now != null and now.mark.is_out and now.modulate.a < 1.0,
		CHECK_WAIT
	)
	_probe.check(crossed, "tagged out, their mark is a cross and the line dims")


## A name is somebody else's text: it must read back exactly as it was typed.
func _hostile_name_state() -> void:
	var id: int = -1
	for member: int in _ctx.roster.all_members():
		if member != _ctx.local_id and _on_strip(member):
			id = member
	var was_called: String = _ctx.roster.name_of(id)
	_ctx.roster.add_member(id, _ctx.roster.team_of(id), _ctx.roster.is_bot(id), HOSTILE_NAME)
	await _probe.until(
		func() -> bool: return _line(id) != null and _line(id).name_label.text == HOSTILE_NAME,
		CHECK_WAIT
	)
	var line: HudRosterLine = _line(id)
	var shown: String = line.name_label.text if line != null else "(no line)"
	_probe.check(shown == HOSTILE_NAME, "a hostile name reads back as typed: " + shown)
	_ctx.roster.add_member(id, _ctx.roster.team_of(id), _ctx.roster.is_bot(id), was_called)


func _line(id: int) -> HudRosterLine:
	return _strip.find_child("Player%d" % id, true, false) as HudRosterLine


func _tags_drawn(id: int) -> String:
	var line: HudRosterLine = _line(id)
	return line.tags_label.text if line != null else ""


func _on_strip(id: int) -> bool:
	for column: Dictionary in HudRosterStrip.columns(_ctx):
		for row: Dictionary in column["rows"]:
			if int(row["id"]) == id:
				return true
	return false
