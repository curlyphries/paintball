extends Node3D
## Bakes the walkable mesh of a map, or of all of them, and saves it next to the map scene.
##   tools/bake_navmesh.sh <map_key|all>
## Writes res://scenes/maps/nav/<map_key>.tres. The map scene's NavigationRegion3D
## points at that file, so a re-bake needs no scene edit.

const MAP_SCENE := "res://scenes/maps/%s.tscn"
const NAV_FILE := "res://scenes/maps/nav/%s.tres"
## CSG shapes build their mesh on the first frame after they enter the tree.
const SETTLE_FRAMES := 3


func _ready() -> void:
	# Set before any map loads, so the first region doesn't sync against coarser cells.
	NavBaker.match_map_cells(get_world_3d().navigation_map)
	var failed: int = 0
	for key: String in _keys():
		if not await _bake(key):
			failed += 1
	print("[bake] %s" % ("ok" if failed == 0 else "FAILED (%d)" % failed))
	get_tree().quit(0 if failed == 0 else 1)


func _keys() -> Array[String]:
	var wanted: String = "all"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("map="):
			wanted = argument.trim_prefix("map=")
	var keys: Array[String] = []
	if wanted != "all":
		keys.append(wanted)
		return keys
	for info: MapInfo in GameCatalog.load_default().maps:
		keys.append(String(info.key))
	return keys


func _bake(key: String) -> bool:
	var scene: PackedScene = load(MAP_SCENE % key) as PackedScene
	if scene == null:
		print("[bake] %s: no scene at %s" % [key, MAP_SCENE % key])
		return false
	var map: Node = scene.instantiate()
	add_child(map)
	for frame: int in SETTLE_FRAMES:
		await get_tree().process_frame
	var region: NavigationRegion3D = MapValidator.find_region(map)
	var ok: bool = region != null
	if ok:
		var started: int = Time.get_ticks_msec()
		ok = NavBaker.bake(region)
		_report(key, region.navigation_mesh, Time.get_ticks_msec() - started)
	if ok:
		var error: Error = ResourceSaver.save(region.navigation_mesh, NAV_FILE % key)
		ok = error == OK
		if not ok:
			print("[bake] %s: could not save (%s)" % [key, error_string(error)])
	else:
		print("[bake] %s: nothing baked" % key)
	map.queue_free()
	await get_tree().process_frame
	return ok


func _report(key: String, mesh: NavigationMesh, milliseconds: int) -> void:
	var low := Vector3.INF
	var high := -Vector3.INF
	for vertex: Vector3 in mesh.get_vertices():
		low = low.min(vertex)
		high = high.max(vertex)
	print(
		(
			"[bake] %s: %d polygons, %d vertices, %d ms, from %s to %s"
			% [
				key,
				mesh.get_polygon_count(),
				mesh.get_vertices().size(),
				milliseconds,
				low.snapped(Vector3.ONE * 0.1),
				high.snapped(Vector3.ONE * 0.1),
			]
		)
	)
