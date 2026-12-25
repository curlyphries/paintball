class_name PerfOverlay
extends CanvasLayer
## The nerd stats panel: frame rate, ping, your speed, shots a second, paintballs in the
## air, where you stand and the numbers of the marker in your hands, live in a corner.
## The Graphics tab's "Show nerd stats" switch turns it on, and F4 flips it in a match.
## Hidden, it does no work at all.

const REFRESH_SECONDS := 0.25
const FONT_SIZE := 14
## Under the rows of who is in and who is out, which end at about 156 with five a side.
const TOP := 164.0
## Somebody who only watches has one more box above those rows.
const TOP_WATCHING := 234.0
const LEFT := 12.0

## The file the "Show nerd stats" switch is kept in. Tests point it somewhere else.
var prefs_path: String = NerdPrefs.PATH

var _ctx: MatchContext
var _match: Match
var _label: Label
var _meter := NerdMeter.new()
var _since_refresh: float = 0.0
var _heard_before: int = 0
var _heard_per_second: int = 0
var _since_heard: float = 0.0


func setup(ctx: MatchContext, p_match: Match = null) -> void:
	_ctx = ctx
	_match = p_match
	layer = 90
	var panel := PanelContainer.new()
	panel.name = "NerdPanel"
	panel.position = Vector2(LEFT, TOP if ctx.roster.has_member(ctx.local_id) else TOP_WATCHING)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.04, 0.05, 0.07, 0.6)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(8.0)
	panel.add_theme_stylebox_override(&"panel", box)
	add_child(panel)
	_label = Label.new()
	_label.name = "NerdLines"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", 5)
	panel.add_child(_label)
	add_to_group(NerdPrefs.LISTENER_GROUP)
	# A match that shows no HUD is a test driving the player: it gets no panel either.
	set_nerd_stats(
		ctx.options.show_hud and not ctx.options.bots_only and NerdPrefs.shown(prefs_path)
	)


func is_shown() -> bool:
	return visible


## Shows or hides the panel. The Graphics tab calls this through NerdPrefs.announce().
func set_nerd_stats(shown: bool) -> void:
	visible = shown
	set_process(shown)
	if shown:
		_meter.reset()
		_since_refresh = 0.0
		_heard_before = _heard_total()
		_since_heard = 0.0
		# Filled in at once, so the panel never opens as an empty box.
		if _ctx != null and _ctx.projectiles != null:
			_label.text = "\n".join(lines())


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F4:
		set_nerd_stats(not visible)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _ctx == null or _ctx.projectiles == null:
		return
	_since_refresh += delta
	_since_heard += delta
	if _since_refresh < REFRESH_SECONDS:
		return
	_since_refresh = 0.0
	_label.text = "\n".join(lines())


## Every line the panel shows right now, top to bottom.
func lines() -> PackedStringArray:
	var out: PackedStringArray = [NerdLines.frames(Engine.get_frames_per_second())]
	if _ctx.options.networked:
		out.append(_network_line())
	var body: Combatant = _ctx.local_combatant()
	if body != null:
		out.append(NerdLines.speed(NerdMeter.ground_speed(body.velocity)))
		out.append(_shooting_line())
	out.append(NerdLines.paintballs(_ctx.projectiles.active_count()))
	if body != null:
		out.append(NerdLines.position(body.global_position))
		out.append(NerdLines.marker(body.weapon_mount.current))
	out.append(
		NerdLines.budget(
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		)
	)
	out.append(NerdLines.crowd(_ctx.paint.active_count(), _ctx.combatants.all().size()))
	return out


func _shooting_line() -> String:
	var fired: int = 0
	var hit: int = 0
	for row: Dictionary in _ctx.stats.scoreboard():
		if int(row["id"]) == _ctx.local_id:
			fired = int(row["shots_fired"])
			hit = int(row["shots_hit"])
	_meter.sample(float(Time.get_ticks_msec()) / 1000.0, fired, hit)
	return NerdLines.shooting(
		_meter.shots_per_second(), _meter.accuracy_percent(), NerdMeter.WINDOW_SECONDS
	)


func _network_line() -> String:
	var stats: NetStats = _net_stats()
	var sent: int = stats.sent_in_last_second(Time.get_ticks_msec()) if stats != null else 0
	if _since_heard >= 1.0:
		var heard: int = _heard_total()
		_heard_per_second = roundi(float(heard - _heard_before) / _since_heard)
		_heard_before = heard
		_since_heard = 0.0
	return NerdLines.network(NetworkManager.ping_msec, sent, _heard_per_second)


func _heard_total() -> int:
	var stats: NetStats = _net_stats()
	return stats.received_total if stats != null else 0


## The counters of the match's network link, or null in solo play.
func _net_stats() -> NetStats:
	if _match == null or _match.sync == null:
		return null
	return _match.sync.get(&"stats") as NetStats
