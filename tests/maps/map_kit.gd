extends RefCounted
## Shared steps for the map tools: read arguments, load a map, wait for navigation.

const NAV_TIMEOUT_FRAMES := 600
const SETTLE_FRAMES := 3
const INFO_FILE := "res://data/maps/%s.tres"


## Command-line `key=value` pairs after the `--`.
static func arguments() -> Dictionary[String, String]:
	var result: Dictionary[String, String] = {}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=", true, 1)
		if parts.size() == 2:
			result[parts[0]] = parts[1]
	return result


## The maps a run covers. With no `map=key` that is every map on the Play screen. With
## one, it is that map alone, which may also be a map that has its data/maps/<key>.tres
## but no line in the catalog yet.
static func infos(args: Dictionary[String, String]) -> Array[MapInfo]:
	var catalog: GameCatalog = GameCatalog.load_default()
	var result: Array[MapInfo] = []
	if not args.has("map"):
		result.assign(catalog.maps)
		return result
	for info: MapInfo in catalog.maps:
		if String(info.key) == args["map"]:
			result.append(info)
			return result
	var loose: MapInfo = info_file(args["map"])
	if loose != null:
		result.append(loose)
	return result


## The MapInfo in data/maps/<key>.tres, or null if there is no such file.
static func info_file(key: String) -> MapInfo:
	var path: String = INFO_FILE % key
	if key == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as MapInfo


## Makes navigation take a map in within a frame or two, as it does in the browser build.
## On a desktop, Godot prepares each region on a worker thread. These tools count frames,
## and headless frames go by in microseconds, so a big map could run out of frames first.
## The setting is changed for this run only. Nothing is saved.
static func sync_navigation() -> void:
	ProjectSettings.set_setting("navigation/world/region_use_async_iterations", false)


## Adds a map under host and waits until its collision and navigation answer queries.
## Returns null if the scene can't be loaded or navigation never comes up.
static func mount(host: Node, scene_path: String) -> Node:
	sync_navigation()
	var scene: PackedScene = load(scene_path) as PackedScene
	if scene == null:
		return null
	var map: Node = scene.instantiate()
	host.add_child(map)
	for frame: int in SETTLE_FRAMES:
		await host.get_tree().physics_frame
	var waited: int = 0
	while not MapValidator.is_nav_ready(map) and waited < NAV_TIMEOUT_FRAMES:
		await host.get_tree().physics_frame
		waited += 1
	if not MapValidator.is_nav_ready(map):
		map.queue_free()
		return null
	return map


## Removes a map and gives the servers a frame to forget it.
static func unmount(host: Node, map: Node) -> void:
	map.queue_free()
	await host.get_tree().physics_frame
	await host.get_tree().physics_frame
