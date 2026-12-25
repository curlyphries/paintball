extends RefCounted
## Test helper: the way back in. Checks that a tagged body is gone at once, what the OUT
## banner says while out (where you will come back, and when), and the BACK IN banner.

const Probe: GDScript = preload("res://tests/ui/hud_probe.gd")

var _probe: Probe
var _ctx: MatchContext
var _hud: MatchHud


func _init(probe: Probe, ctx: MatchContext, hud: MatchHud) -> void:
	_probe = probe
	_ctx = ctx
	_hud = hud


## Out with nobody coming back: the banner names the teammate being watched. Out and
## coming back: it says where, and that the marker cards are open.
func out_words_state() -> void:
	var words: String = _probe.texts(_probe.node(_hud, "OutBanner"))
	var local: Combatant = _ctx.local_combatant()
	_gone_state(local)
	if _ctx.rules.respawn_policy() == ModeConfig.RespawnPolicy.NONE:
		var watched: int = _ctx.spectating_id
		var wanted: String = "watching until the next round"
		if watched >= 0:
			wanted = "watching %s" % _ctx.roster.name_of(watched)
			if _teammates_in_play(local.team_id) > 1:
				wanted += " | Wheel up | next teammate"
		_probe.check(words.contains(wanted), "out for the round says: " + wanted)
	elif _ctx.config.return_hold_seconds > 0.0:
		_probe.check(
			words.contains("Pick your marker while you wait"),
			"while you wait the banner says the marker cards are open: " + words
		)


func _teammates_in_play(team_id: int) -> int:
	var count: int = 0
	for mate: Combatant in _ctx.combatants.on_team(team_id):
		count += int(mate.is_in_play())
	return count


## The tagged body is gone, nothing points the way anywhere, and the banner says where
## it will turn up: somewhere new, or at your base in a match set to that.
func _gone_state(local: Combatant) -> void:
	_probe.check(not local.is_visible_in_tree(), "the tagged body is gone at once")
	var arrow: HudWaypoint = _probe.node(_hud, "Waypoint") as HudWaypoint
	_probe.check(arrow.goal() == HudWaypoint.Goal.NONE, "and no arrow sends you anywhere")
	if _ctx.rules.respawn_policy() == ModeConfig.RespawnPolicy.NONE:
		return
	var words: String = _probe.texts(_probe.node(_hud, "OutBanner"))
	var where: String = HudOutBanner.WHERE_NEW
	if _ctx.comes_back_at_base(local.team_id):
		where = HudOutBanner.WHERE_BASE
	var waiting: bool = words.contains(where) or words.contains("ready when you")
	_probe.check(waiting, "the banner says you come %s: %s" % [where, words])


## Free to go back in: the banner names the button and counts down, nothing happens while
## there is time left, and the button puts you in at once.
func ready_state() -> void:
	if _ctx.config.return_hold_seconds <= 0.0:
		return
	var local: Combatant = _ctx.local_combatant()
	var banner: Node = _probe.node(_hud, "OutBanner")
	var ready: bool = await _probe.until(
		func() -> bool: return _probe.texts(banner).contains("to jump back in"), 30.0
	)
	var words: String = _probe.texts(banner)
	_probe.check(ready, "once you could go back in, the banner says how: " + words)
	_probe.check(
		words.contains("Pick your marker") and words.contains("| Space |"),
		"it points at the marker cards and names the real button"
	)
	_probe.check(words.contains("or wait"), "and counts down to going in anyway")
	var bar: ProgressBar = banner.find_children("*", "ProgressBar", true, false)[0] as ProgressBar
	var before: float = bar.value
	_probe.check(_probe.shown(_hud, "LoadoutPicker"), "the marker cards are up while you choose")
	await _probe.shot("5a_out_ready")
	await _probe.wait(1.0)
	_probe.check(local.status == Combatant.Status.OUT, "nothing puts you in while there is time")
	_probe.check(bar.value < before - 0.05, "the bar runs down")
	await _probe.tap(KEY_SPACE)
	await _probe.wait(0.1)
	_probe.check(local.is_in_play(), "the jump button puts you in at once")


## Coming back in is announced where the OUT banner was, with the protection counting down.
func back_in_state() -> void:
	var local: Combatant = _ctx.local_combatant()
	if _ctx.rules.respawn_policy() == ModeConfig.RespawnPolicy.NONE:
		return
	await ready_state()
	var back: bool = await _probe.until(local.is_in_play, 30.0)
	_probe.check(back, "the local player came back in")
	await _probe.wait(0.1)
	var banner: Node = _probe.node(_hud, "BackInBanner")
	var words: String = _probe.texts(banner)
	var said: bool = _probe.shown(_hud, "BackInBanner") and words.contains("BACK IN")
	_probe.check(said, "a BACK IN banner shows when the local player returns")
	_probe.check(words.contains("protected for"), "it says the player is protected")
	_probe.check(not _probe.shown(_hud, "OutBanner"), "the OUT banner has gone")
	_probe.check(local.is_visible_in_tree(), "and the body can be seen again")
	if _ctx.comes_back_at_base(local.team_id):
		var off: float = _metres_from_a_base_spot(local)
		_probe.check(off < 2.5, "set to your base, you are on one of its spots: %.1f m" % off)
	await _probe.shot("5b_back_in")
	# Waits on the banner, not the clock: it stays while the player is protected, then fades.
	var stay: float = _ctx.return_rules().protection_seconds + HudBackInBanner.FADE_SECONDS
	var gone: bool = await _probe.until(
		func() -> bool: return not _probe.shown(_hud, "BackInBanner"), stay + 1.5
	)
	_probe.check(gone, "the BACK IN banner goes away")


## How far the player stands from the nearest spawn spot of their own base.
func _metres_from_a_base_spot(local: Combatant) -> float:
	var nearest: float = INF
	for spot: Transform3D in _ctx.map.base_spawns(local.team_id):
		nearest = minf(nearest, spot.origin.distance_to(local.global_position))
	return nearest
