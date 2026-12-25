extends GutTest
## What the score is called, and what the end screen says: who won and how, the best player,
## and how your own match went.

const RED := BotTestKit.RED
const BLUE := BotTestKit.BLUE
const ME := 1
const MATE := 2
const ENEMY := 3

var _catalog: GameCatalog


func before_all() -> void:
	_catalog = GameCatalog.load_default()


func test_what_a_mode_counts_and_what_wins_it() -> void:
	assert_eq(HudScoreWords.point_word(_catalog.mode(&"tdm")), "tag")
	assert_eq(HudScoreWords.point_word(_catalog.mode(&"ffa")), "tag")
	assert_eq(HudScoreWords.point_word(_catalog.mode(&"elimination")), "round")
	assert_eq(HudScoreWords.goal(_catalog.mode(&"tdm")), "First to 20 tags")
	assert_eq(HudScoreWords.goal(_catalog.mode(&"elimination")), "First to 3 rounds")
	assert_eq(HudScoreWords.goal(_catalog.mode(&"ffa")), "Most tags when time runs out")


func test_the_end_screen_names_the_score_for_what_the_mode_counts() -> void:
	var tags: MatchContext = _context(&"tdm")
	tags.scores.add_team_points(RED, 20)
	var summary := HudMatchSummary.new(tags)
	assert_eq(summary.score_title(), "Tags:")
	assert_eq(summary.reason(RED), "Red reached 20 tags")
	var one: MatchContext = _context(&"tdm")
	one.config.score_to_win = 1
	one.scores.add_team_points(BLUE, 1)
	assert_eq(HudMatchSummary.new(one).reason(BLUE), "Blue reached 1 tag")
	var rounds: MatchContext = _context(&"elimination")
	rounds.scores.add_team_points(RED, 3)
	assert_eq(HudMatchSummary.new(rounds).score_title(), "Rounds:")
	assert_eq(HudMatchSummary.new(rounds).reason(RED), "Red won 3 rounds")


func test_the_headline_is_told_from_the_players_side() -> void:
	var ctx: MatchContext = _context(&"tdm")
	var summary := HudMatchSummary.new(ctx)
	assert_eq(summary.headline(RED), "VICTORY")
	assert_eq(summary.headline(BLUE), "DEFEAT")
	assert_eq(summary.headline(ModeRules.TIE), "TIE")
	ctx.local_id = -1
	assert_eq(summary.headline(BLUE), "Blue wins", "somebody watching has no side")
	assert_eq(summary.own_match(), "", "and no match of their own")


func test_free_for_all_says_the_whole_result_in_one_line() -> void:
	var ctx: MatchContext = _context(&"ffa")
	ctx.scores.add_team_points(ME, 12)
	ctx.scores.add_team_points(ENEMY, 4)
	var summary := HudMatchSummary.new(ctx)
	assert_eq(summary.solo_line(ME), "You win with 12 tags")
	assert_eq(summary.solo_line(ENEMY), "Bot3 wins with 12 tags")
	assert_eq(summary.solo_line(ModeRules.TIE), "Level at 12 tags")
	assert_false(summary.reason_covers_score(ME))
	ctx.config.score_to_win = 12
	assert_eq(summary.reason(ME), "You reached 12 tags")
	assert_true(summary.reason_covers_score(ME), "the line under it would only say it again")


func test_the_best_player_and_your_own_match() -> void:
	var ctx: MatchContext = _context(&"tdm")
	var summary := HudMatchSummary.new(ctx)
	assert_eq(summary.top_player(), "", "nobody has tagged anybody")
	assert_eq(summary.own_match(), "You: 0 tags · 0 outs · 0% of shots on target")
	for shot: int in 4:
		ctx.stats.record_shot_fired(ME)
	ctx.stats.record_shot_hit(ME)
	ctx.stats.record_tag(ENEMY, ME)
	ctx.stats.record_tag(ME, ENEMY)
	ctx.stats.record_tag(MATE, ENEMY)
	assert_eq(summary.top_player(), "Top player: Bot3 · 2 tags · 0% of shots on target")
	assert_eq(summary.own_match(), "You: 1 tag · 1 out · 25% of shots on target")
	for tag: int in 2:
		ctx.stats.record_tag(ENEMY, ME)
	assert_eq(summary.top_player(), "", "that was you, and the next line says so")
	assert_string_starts_with(summary.own_match(), "You were the top player: 3 tags · 1 out · ")


func test_the_table_and_the_end_screen_rank_the_players_the_same() -> void:
	var ctx: MatchContext = _context(&"tdm")
	ctx.stats.record_tag(ENEMY, MATE)
	ctx.stats.record_tag(MATE, ENEMY)
	ctx.stats.record_tag(MATE, ENEMY)
	ctx.stats.record_tag(ENEMY, ME)
	var order: Array[int] = []
	for row: Dictionary in HudStandings.players(ctx):
		order.append(int(row["id"]))
	assert_eq(order, [ENEMY, ME, MATE] as Array[int], "most tags, then fewest times out")
	assert_eq(HudStandings.leader_id(ctx), ENEMY)
	assert_false(HudStandings.lead_is_shared(ctx))
	ctx.stats.record_tag(ENEMY, ME)
	assert_true(HudStandings.lead_is_shared(ctx))


func test_no_word_a_player_reads_breaks_the_house_style() -> void:
	var lines: PackedStringArray = []
	for config: ModeConfig in _catalog.modes:
		lines.append(HudScoreWords.goal(config))
		var ctx: MatchContext = _context(config.key)
		var summary := HudMatchSummary.new(ctx)
		for winner: int in [ctx.local_team(), ctx.roster.team_of(ENEMY), ModeRules.TIE]:
			lines.append_array([summary.headline(winner), summary.reason(winner)])
			lines.append(summary.solo_line(winner))
		ctx.stats.record_tag(ME, ENEMY)
		ctx.scores.add_team_points(ctx.roster.team_of(ENEMY), 20)
		lines.append_array([summary.score_title(), summary.top_player(), summary.own_match()])
		lines.append(summary.reason(ctx.roster.team_of(ENEMY)))
	for line: String in lines:
		var lowered: String = line.to_lower()
		for banned: String in ["kill", "dead", "die", "eliminated", "weapon", "gun", "point"]:
			assert_false(lowered.contains(banned), "'%s' has the word '%s'" % [line, banned])


## A match in a mode with the local player (id 1) and a bot (2) on Red and a bot (3) on Blue.
## In free-for-all everybody is their own team.
func _context(mode_key: StringName) -> MatchContext:
	var map: Node3D = BotTestKit.make_marked_map()
	add_child_autofree(map)
	var ctx: MatchContext = BotTestKit.make_context(map, mode_key)
	autofree(ctx.events)
	ctx.clock = MatchClock.new()
	ctx.local_id = ME
	var teams: Dictionary[int, int] = {ME: RED, MATE: RED, ENEMY: BLUE}
	for id: int in teams:
		if not ctx.config.is_team_mode():
			teams[id] = id
			ctx.roster.add_team(id, "Bot%d" % id, Color.WHITE)
		ctx.roster.add_member(id, teams[id], id != ME, "Bot%d" % id)
		ctx.stats.register(id, "Bot%d" % id, teams[id])
	return ctx
