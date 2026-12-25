extends Node
## Walks one match through every HUD state (countdown, live, out, scoreboard held,
## paused, match over), checks each and, with a real renderer, screenshots it.
##   tools/godot.sh --headless --fixed-fps 60 res://tests/ui/hud_states.tscn -- [mode=tdm]
##       [map=courtyard] [bots_only=1] [lose=1] [from=right|left|behind|front] [finish=again|menu]
##       [tagged=new|base] [away_metres=14] [stop_after=out]
## tagged is the "When you're tagged" choice: new comes back somewhere new (the usual
## way) and base comes back at your own base.
##   tests/ui/hud_shots.sh out=.shots/hud [size=1920x1080] ...    (same, with screenshots)
## Exits 0 when every check passes. It runs in a save folder of its own.

const MATCH_SCENE: PackedScene = preload("res://scenes/match.tscn")
const Probe: GDScript = preload("res://tests/ui/hud_probe.gd")
const MenuChecks: GDScript = preload("res://tests/ui/hud_menu_checks.gd")
const PlayChecks: GDScript = preload("res://tests/ui/hud_play_checks.gd")
const OutChecks: GDScript = preload("res://tests/ui/hud_out_checks.gd")
const EndChecks: GDScript = preload("res://tests/ui/hud_end_checks.gd")
const LoadoutChecks: GDScript = preload("res://tests/ui/hud_loadout_checks.gd")
const RosterChecks: GDScript = preload("res://tests/ui/roster_checks.gd")
const WalkTags: GDScript = preload("res://tests/ui/walk_tags.gd")
const RELOAD_FLAG := &"hud_states_reloaded"
## The mode, the map and the marker just played, kept across the reload that Play again causes.
const PLAYED_FLAG := &"hud_states_played"
## How long the count before the whistle is when the walk runs on a real display.
const DISPLAY_COUNT_SECONDS := 10.0
const WHEN_TAGGED: Dictionary[String, MatchOptions.WhenTagged] = {
	"new": MatchOptions.WhenTagged.SOMEWHERE_NEW,
	"base": MatchOptions.WhenTagged.AT_BASE,
}

var _probe: Probe
var _match: Match
var _ctx: MatchContext
var _hud: MatchHud
var _play: PlayChecks
var _outs: OutChecks
var _loadout: LoadoutChecks
var _roster: RosterChecks
var _lose: bool = false
var _from: String = "right"
var _finish: String = "again"
var _away_metres: float = 14.0
var _stop_after: String = ""


func _ready() -> void:
	if not WalkHome.is_here():
		get_tree().quit(await WalkHome.run_again(get_tree()))
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_probe = Probe.new(get_tree())
	if GameSettings.has_meta(RELOAD_FLAG):
		_after_reload()
		return
	var options := MatchOptions.new()
	options.map_key = &"courtyard"
	options.seed_value = 7
	options.return_scene = "res://tests/ui/leave_stub.tscn"
	options.remember_marker = true
	_read_arguments(options)
	GameSettings.next_match = options
	_match = MATCH_SCENE.instantiate() as Match
	add_child(_match)
	_ctx = _match.ctx
	_give_the_count_time()
	_run()


## A key press costs the walk four frames, and on a real display Godot counts 0.13 s of
## game time for every frame, however long it took to draw (headless it is 0.017 s). The
## three-second count ran out half way through the checks made before the whistle, and the
## card they read was gone. So there the count is longer. The match has not started
## counting yet: it waits for the map first.
func _give_the_count_time() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_ctx.config.countdown_seconds = maxf(_ctx.config.countdown_seconds, DISPLAY_COUNT_SECONDS)


func _read_arguments(options: MatchOptions) -> void:
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=", true, 1)
		if parts.size() != 2:
			continue
		match parts[0]:
			"out":
				_probe.out_prefix = parts[1]
			"mode":
				options.mode_key = StringName(parts[1])
			"map":
				options.map_key = StringName(parts[1])
			"bots_only":
				options.bots_only = parts[1] == "1"
			"tagged":
				options.when_tagged = WHEN_TAGGED.get(parts[1], options.when_tagged)
			"lose":
				_lose = parts[1] == "1"
			"from":
				_from = parts[1]
			"finish":
				_finish = parts[1]
			"away_metres":
				_away_metres = float(parts[1])
			"stop_after":
				_stop_after = parts[1]


func _run() -> void:
	await _probe.until(func() -> bool: return _find_hud() != null, 5.0)
	_hud = _find_hud()
	_probe.check(_hud != null, "the HUD is in the match")
	if _hud == null:
		_end()
		return
	_keep_the_player_in_play()
	_play = PlayChecks.new(_probe, _ctx, _hud)
	_outs = OutChecks.new(_probe, _ctx, _hud)
	_loadout = LoadoutChecks.new(_probe, _ctx, _hud)
	_roster = RosterChecks.new(_probe, _ctx, _hud)
	_play.first_frame_state()
	await _loadout.countdown_state()
	await _countdown_state()
	await _live_state()
	_loadout.live_state()
	await _roster.run()
	await _nerd_state()
	if _ctx.local_combatant() != null:
		await _player_states()
	if _stop_after == "out":
		_end()
		return
	var menus: MenuChecks = MenuChecks.new(_probe, _ctx, _hud, get_tree())
	await menus.scoreboard_state()
	await menus.pause_state()
	await menus.pad_state()
	await menus.pad_lost_state()
	await menus.online_pause_state()
	var ending: EndChecks = EndChecks.new(_probe, _ctx, _hud)
	await ending.match_over_state(_lose)
	await _finish_state()


## Everything that needs somebody at the controls: aiming, switching, going out, coming back.
func _player_states() -> void:
	await _play.target_state()
	await _play.marker_state()
	await _loadout.scope_state()
	await _play.ammo_state()
	await _play.enemy_arrow_gone_state()
	await _out_state()
	await _loadout.out_state()
	await _outs.back_in_state()
	_loadout.back_in_state()


## No paintball may take the player out: only this walk does that, when it means to.
func _keep_the_player_in_play() -> void:
	if _ctx.local_combatant() == null:
		return
	var tags: WalkTags = WalkTags.new(_ctx)
	tags.safe_id = _ctx.local_id
	_ctx.tags = tags


func _countdown_state() -> void:
	await _probe.wait(1.2)
	_probe.check(_ctx.phase == MatchStage.Phase.COUNTDOWN, "still counting down at 1.2 s")
	_probe.check(_probe.shown(_hud, "Countdown"), "countdown is showing")
	_probe.check(_probe.shown(_hud, "ScoreBar"), "score bar is showing during the countdown")
	_roster.stays_clear("before the whistle")
	_roster.nobody_is_out()
	_play.check_text_size("countdown")
	await _probe.shot("1_countdown")
	await _play.countdown_card_state()


func _live_state() -> void:
	# By the game's own clock the whistle comes when the countdown is over, and some of the
	# countdown is gone already. The 3 s on top is slack for a frame or two that ran long.
	var live: bool = await _probe.until(_ctx.is_playing, _ctx.config.countdown_seconds + 3.0)
	_probe.check(live, "match went live")
	await _probe.wait(0.3)
	if _ctx.local_combatant() != null:
		var hint: String = _probe.texts(_probe.node(_hud, "Toast"))
		_probe.check(
			hint.contains("to see the scoreboard"),
			"going live names the scoreboard button once: " + hint
		)
	await _probe.shot("2_go")
	# Waits on the card, not the clock: "GO" fades on the game's own time.
	var gone: bool = await _probe.until(
		func() -> bool: return not _probe.shown(_hud, "Countdown"), 2.0 * HudCountdown.GO_SECONDS
	)
	_probe.check(gone, "countdown has gone once play is live")
	_ctx.events.toast.emit("Controller connected")
	var local: Combatant = _ctx.local_combatant()
	var playing: bool = local != null
	_probe.check(
		_probe.shown(_hud, "AmmoPanel") == playing, "ammo panel only when there is a local player"
	)
	_probe.check(
		_probe.shown(_hud, "Crosshair") == playing, "crosshair only when there is a local player"
	)
	if playing:
		var cross: Control = _probe.node(_hud, "Crosshair") as Control
		var middle: Vector2 = cross.get_global_transform_with_canvas() * (cross.size * 0.5)
		var screen_middle: Vector2 = get_viewport().get_visible_rect().size * 0.5
		_probe.check(middle.distance_to(screen_middle) < 0.6, "crosshair is on the screen centre")
	var hints: String = _probe.texts(_probe.node(_hud, "KeyHints"))
	_probe.check(hints.contains("Scoreboard") and hints.contains("Pause"), "button hints show")
	_play.enemy_arrow_state()
	await _first_tag_state(local)


## One tag: the feed gets a line and the news says who leads, with the score.
func _first_tag_state(local: Combatant) -> void:
	var playing: bool = local != null
	var shooter: Combatant = local if local != null else _ctx.combatants.in_play()[0]
	var victim: Combatant = _ctx.combatants.enemies_of_team(shooter.team_id)[0]
	_ctx.tags.apply_tag(victim.id, shooter.id, victim.chest_position())
	_ctx.events.announcement.emit(&"lead_change")
	await _probe.wait(0.12)
	_probe.check(
		_probe.node(_hud, "KillFeed").get_child_count() == 1, "the feed has one line after one tag"
	)
	_probe.check(
		_probe.shown(_hud, "AnnouncerBanner") and _probe.shown(_hud, "Toast"),
		"announcement and toast are showing"
	)
	var news: String = _probe.texts(_probe.node(_hud, "AnnouncerBanner"))
	var side: String = "you're ahead 1" if playing else "1"
	if _ctx.config.is_team_mode() and not _ctx.config.uses_rounds():
		_probe.check(news.contains("the lead · " + side), "a lead change carries the score")
	_play.check_text_size("live")
	await _probe.shot("3_live")


## F4 shows the nerd stats panel over the match and F4 again puts it away.
func _nerd_state() -> void:
	var panel: PerfOverlay = null
	for child: Node in _match.get_children():
		if child is PerfOverlay:
			panel = child as PerfOverlay
	_probe.check(panel != null, "the match has a nerd stats panel")
	if panel == null:
		return
	panel.set_nerd_stats(false)
	await _probe.tap(KEY_F4)
	await _probe.wait(0.6)
	var words: String = _probe.texts(panel)
	_probe.check(panel.is_shown(), "F4 shows the nerd stats")
	_probe.check(words.contains("fps") and words.contains("ms a frame"), "they give the frames")
	_probe.check(words.contains("Paintballs in the air"), "and the paintballs in the air")
	if _ctx.local_combatant() != null:
		_probe.check(words.contains("Speed") and words.contains("m/s"), "and your speed")
		_probe.check(words.contains("Shots") and words.contains("reach"), "shots and the marker")
	_probe.check(_probe.smallest_font(panel) >= 14, "nerd stats text is at least 14 px")
	var numbers: Rect2 = (_probe.node(panel, "NerdPanel") as Control).get_global_rect()
	var strip: Rect2 = (_probe.node(_hud, "RosterStrip") as Control).get_global_rect()
	_probe.check(not numbers.intersects(strip), "and the numbers cover none of the roster")
	await _probe.shot("3b_nerd_stats")
	await _probe.tap(KEY_F4)
	_probe.check(not panel.is_shown(), "F4 again hides them")
	_probe.check(not panel.is_processing(), "and hidden, the panel does no work")


func _out_state() -> void:
	var local: Combatant = _ctx.local_combatant()
	await _probe.until(func() -> bool: return local.is_in_play(), 5.0)
	var shooter: Combatant = _ctx.combatants.enemies_of_team(local.team_id)[0]
	# Step out of the base first, so coming back is plainly a move to somewhere else.
	local.global_position += -local.global_transform.basis.z * _away_metres
	await _probe.wait(0.3)
	var facing: Basis = local.global_transform.basis
	var offsets: Dictionary[String, Vector3] = {
		"right": facing.x,
		"left": -facing.x,
		"behind": facing.z,
		"front": -facing.z,
	}
	shooter.global_position = local.global_position + offsets.get(_from, facing.x) * 6.0
	_ctx.tags.apply_tag(local.id, shooter.id, local.chest_position())
	await _probe.wait(0.25)
	_probe.check(
		_probe.shown(_hud, "OutBanner"), "OUT banner shows when the local player is tagged"
	)
	_probe.check(not _probe.shown(_hud, "Crosshair"), "crosshair hides while OUT")
	_roster.stays_clear("while you are out")
	_play.check_text_size("out")
	await _probe.shot("4_out")
	await _probe.wait(1.4)
	await _probe.shot("5_out_later")
	await _outs.out_words_state()


func _finish_state() -> void:
	# Said before the last step, which starts the scene (and this walk's clocks) afresh.
	print("[hud] clocks: ", _probe.clocks())
	if _finish == "again":
		GameSettings.set_meta(RELOAD_FLAG, _probe.failures.duplicate())
		GameSettings.set_meta(PLAYED_FLAG, _what_was_played())
		await _probe.pad_tap(JOY_BUTTON_A)
		await _probe.wait(2.0)
		_probe.check(false, "Play again reloaded the scene")
	elif _finish == "menu":
		await _probe.tap(KEY_RIGHT)
		await _probe.tap(KEY_ENTER)
		await _probe.wait(2.0)
		_probe.check(false, "Main menu left the match")
	_end()


func _what_was_played() -> Array[StringName]:
	var picked: WeaponDef = _ctx.loadouts.picked(_ctx.local_id)
	var marker: StringName = picked.key if picked != null else &""
	return [_ctx.options.mode_key, _ctx.options.map_key, marker]


func _after_reload() -> void:
	# This is a fresh copy of the walk. What failed before the reload still counts.
	_probe.failures.append_array(GameSettings.get_meta(RELOAD_FLAG))
	GameSettings.remove_meta(RELOAD_FLAG)
	var played: Array[StringName] = GameSettings.get_meta(PLAYED_FLAG)
	GameSettings.remove_meta(PLAYED_FLAG)
	var next: MatchOptions = GameSettings.next_match
	_probe.check(
		next != null and [next.mode_key, next.map_key, next.marker_key] == played,
		"Play again plays the same mode, map and marker once more: %s" % [played]
	)
	_probe.check(not get_tree().paused, "the tree is running after Play again")
	_end()


func _find_hud() -> MatchHud:
	for child: Node in _match.get_node("UI").get_children():
		if child is MatchHud:
			return child as MatchHud
	return null


func _end() -> void:
	for failure: String in _probe.failures:
		print("[hud] FAIL: ", failure)
	var count: int = _probe.failures.size()
	print("[hud] %s" % ("PASS" if count == 0 else "FAILED (%d)" % count))
	get_tree().quit(0 if count == 0 else 1)
