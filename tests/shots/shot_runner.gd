extends Node
## Takes screenshots of a scene so a change can be looked at without playing it.
##   tools/shot.sh scene=res://scenes/match.tscn at=4,9 out=.shots/match [mode=tdm] [map=warehouse]
## [bots_only=1] [team=5]
## Writes <out>_<seconds>.png for each time in `at`. Needs a real renderer, so it does not run with
## --headless. It uses a save folder of its own, so every picture shows the settings a new
## player starts with.

var _scene_path: String = "res://scenes/match.tscn"
var _times: Array[float] = [4.0]
var _out: String = "user://shot"
var _elapsed: float = 0.0
var _next: int = 0


func _ready() -> void:
	set_process(false)
	if not WalkHome.is_here():
		get_tree().quit(await WalkHome.run_again(get_tree()))
		return
	var options := MatchOptions.new()
	options.seed_value = 7
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=", true, 1)
		if parts.size() != 2:
			continue
		match parts[0]:
			"scene":
				_scene_path = parts[1]
			"out":
				_out = parts[1]
			"at":
				_times.clear()
				for piece: String in parts[1].split(","):
					_times.append(float(piece))
			"mode":
				options.mode_key = StringName(parts[1])
			"map":
				options.map_key = StringName(parts[1])
			"bots_only":
				options.bots_only = parts[1] == "1"
			"team":
				options.team_size = int(parts[1])
	GameSettings.next_match = options
	var scene: PackedScene = load(_scene_path) as PackedScene
	if scene == null:
		push_error("shot_runner: cannot load %s" % _scene_path)
		get_tree().quit(1)
		return
	add_child(scene.instantiate())
	set_process(true)


func _process(delta: float) -> void:
	_elapsed += delta
	if _next >= _times.size():
		return
	if _elapsed < _times[_next]:
		return
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var path: String = "%s_%d.png" % [_out, int(_times[_next])]
	image.save_png(path)
	print("[shot] saved ", path)
	_next += 1
	if _next >= _times.size():
		get_tree().quit(0)
