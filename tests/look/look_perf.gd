extends Node
## Times how long a frame takes in a bots-only match, so a change to the look can be
## compared before and after. Needs a real renderer, so it does not run with --headless.
##   tests/look/look_perf.sh [map=courtyard] [warm=4] [seconds=8] [graphics=low|medium|high]
##       [msaa=0|1|2] [fxaa=0|1] [shadows=0|1] [glow=0|1] [shot=path.png]
## The last four switch one thing off or on after the level is set, to see what it costs.
## `shot` saves the last frame as a picture. Prints "[perf] ..." with the average and the
## slowest-in-twenty frame time.

const MATCH_SCENE_PATH := "res://scenes/match.tscn"

var _warm: float = 4.0
var _seconds: float = 8.0
var _map: StringName = &"courtyard"
var _started_usec: int = 0
var _last_usec: int = 0
var _frames: PackedFloat32Array = PackedFloat32Array()
var _switches: Dictionary[String, int] = {}
var _shot: String = ""
var _done: bool = false


func _ready() -> void:
	set_process(false)
	if not WalkHome.is_here():
		# A copy of the game with a save folder of its own does the timing.
		get_tree().quit(await WalkHome.run_again(get_tree()))
		return
	var options := MatchOptions.new()
	options.seed_value = 7
	options.bots_only = true
	var level: int = -1
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=", true, 1)
		if parts.size() != 2:
			continue
		match parts[0]:
			"map":
				_map = StringName(parts[1])
			"warm":
				_warm = float(parts[1])
			"seconds":
				_seconds = float(parts[1])
			"graphics":
				level = GraphicsPrefs.LEVEL_KEYS.find(parts[1])
			"shot":
				_shot = parts[1]
			"msaa", "fxaa", "shadows", "glow":
				_switches[parts[0]] = int(parts[1])
	options.map_key = _map
	GameSettings.next_match = options
	var scene: PackedScene = load(MATCH_SCENE_PATH) as PackedScene
	add_child(scene.instantiate())
	# The map is in the tree now, so it hears this. Nothing is saved.
	if level >= 0:
		GraphicsPrefs.announce(get_tree(), level as GraphicsPrefs.Level)
	_flip_switches()
	_started_usec = Time.get_ticks_usec()
	_last_usec = _started_usec
	set_process(true)


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var since_start: float = float(now - _started_usec) / 1000000.0
	if since_start >= _warm:
		_frames.append(float(now - _last_usec) / 1000.0)
	_last_usec = now
	if since_start >= _warm + _seconds and not _done:
		_done = true
		_report()
		if not _shot.is_empty():
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_shot)
			print("[perf] saved ", _shot)
		get_tree().quit(0)


## Overrides single settings on the map that was just loaded.
func _flip_switches() -> void:
	if _switches.has("msaa"):
		get_viewport().msaa_3d = _switches["msaa"] as Viewport.MSAA
	if _switches.has("fxaa"):
		get_viewport().screen_space_aa = _switches["fxaa"] as Viewport.ScreenSpaceAA
	for node: Node in find_children("*", "MapEnvironment", true, false):
		var map_environment: MapEnvironment = node as MapEnvironment
		if _switches.has("shadows"):
			map_environment.sun.shadow_enabled = _switches["shadows"] == 1
		if _switches.has("glow"):
			map_environment.world_env.environment.glow_enabled = _switches["glow"] == 1


func _report() -> void:
	var total: float = 0.0
	for ms: float in _frames:
		total += ms
	var sorted: PackedFloat32Array = _frames.duplicate()
	sorted.sort()
	var count: int = maxi(sorted.size(), 1)
	var slow: float = sorted[mini(int(float(count) * 0.95), count - 1)] if count > 0 else 0.0
	print(
		(
			"[perf] map=%s frames=%d avg_ms=%.2f slow_ms=%.2f fps=%.1f draw_calls=%d renderer=%s"
			% [
				_map,
				_frames.size(),
				total / float(count),
				slow,
				1000.0 * float(count) / maxf(total, 0.001),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				RenderingServer.get_video_adapter_name(),
			]
		)
	)
