class_name HudAnnouncerBanner
extends PanelContainer
## Short match news under the score: a minute left, who took the lead, whose match point it is.

const SHOW_SECONDS := 3.0
## A line that is up stays at least this long before the next one in the queue replaces it.
const QUEUED_SECONDS := 2.5
const FADE_SECONDS := 0.4

var _ctx: MatchContext
var _label: Label
var _texts: Array[String] = []
var _tints: Array[Color] = []
var _left: float = 0.0
var _match_point_said: Dictionary[int, bool] = {}


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	add_theme_stylebox_override(&"panel", HudStyle.backing(0.78, 8, 4))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = HudStyle.label("", 24)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_label)
	visible = false
	ctx.events.announcement.connect(_on_announcement)
	ctx.events.round_started.connect(_on_round_started)


func _process(delta: float) -> void:
	if not visible and _texts.is_empty():
		return
	_left -= delta
	if not _texts.is_empty() and (not visible or _left <= SHOW_SECONDS - QUEUED_SECONDS):
		_show_next()
	modulate.a = clampf(_left / FADE_SECONDS, 0.0, 1.0)
	if _left <= 0.0:
		visible = false


func _say(text: String, tint: Color = HudStyle.TEXT) -> void:
	if text == "":
		return
	_texts.append(text)
	_tints.append(tint)


func _show_next() -> void:
	var text: String = _texts.pop_front()
	var tint: Color = _tints.pop_front()
	_label.text = text
	_label.add_theme_color_override(&"font_color", tint)
	_left = SHOW_SECONDS
	visible = true


func _on_announcement(key: StringName) -> void:
	match key:
		&"one_minute_left":
			_say("One minute left", HudStyle.WARN)
		&"lead_change":
			_say_lead_change()
		&"match_point":
			_say_match_point()
		_:
			# A key this panel has no words for yet still gets shown, in plain form.
			_say(String(key).capitalize())


## "Blue takes the lead · you're behind 1–2": who leads, then the score from your side.
func _say_lead_change() -> void:
	var leader: int = _ctx.scores.leader()
	if leader == ScoreKeeper.TIE or not _ctx.roster.team_ids().has(leader):
		_say("All level")
		return
	var who: String = HudNames.team(_ctx, leader)
	var words: String = "%s %s the lead" % [who, "take" if who == "You" else "takes"]
	_say("%s · %s" % [words, _score_words(leader)], HudNames.team_color(_ctx, leader))


## The score as the local side sees it, own points first. Watchers get the leader's first.
func _score_words(leader: int) -> String:
	var best_other: int = 0
	for team_id: int in _ctx.roster.team_ids():
		if team_id != leader:
			best_other = maxi(best_other, _ctx.scores.team_points(team_id))
	var top: int = _ctx.scores.team_points(leader)
	if not _ctx.roster.has_member(_ctx.local_id):
		return "%d–%d" % [top, best_other]
	if leader == _ctx.local_team():
		return "you're ahead %d–%d" % [top, best_other]
	return "you're behind %d–%d" % [_ctx.scores.team_points(_ctx.local_team()), top]


## The match only says "match point" once per side, so work out which side it means.
func _say_match_point() -> void:
	var target: int = _ctx.config.score_to_win
	var unit: String = HudScoreWords.point_word(_ctx.config)
	if _ctx.config.uses_rounds():
		target = _ctx.config.rounds_to_win
	for team_id: int in _ctx.roster.team_ids():
		if _match_point_said.has(team_id) or _ctx.scores.team_points(team_id) != target - 1:
			continue
		_match_point_said[team_id] = true
		var words: String = "Match point for %s · one more %s wins it"
		_say(words % [HudNames.team(_ctx, team_id), unit], HudNames.team_color(_ctx, team_id))
		return
	_say("Match point · one more %s wins it" % unit, HudStyle.WARN)


## A new round wipes old news. The round number itself lives in the score bar.
func _on_round_started(_round_number: int) -> void:
	if _ctx.config.uses_rounds():
		_texts.clear()
		_tints.clear()
		visible = false
