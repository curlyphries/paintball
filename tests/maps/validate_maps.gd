extends Node3D
## Loads every map in the catalog and runs the validator for each mode it claims.
##   tools/validate_maps.sh [map=key] [all_modes=1]
## `map=key` also finds a map with a data/maps/<key>.tres and no catalog line.
## Exits 1 if any map has an ERROR. `all_modes=1` also tries modes a map doesn't claim.

const Kit := preload("res://tests/maps/map_kit.gd")

var _errors: int = 0
var _warnings: int = 0


func _ready() -> void:
	var args: Dictionary[String, String] = Kit.arguments()
	var catalog: GameCatalog = GameCatalog.load_default()
	for info: MapInfo in Kit.infos(args):
		await _validate_map(catalog, info, args.get("all_modes", "0") == "1")
	print(
		(
			"[maps] %s: %d errors, %d warnings"
			% ["PASS" if _errors == 0 else "FAILED", _errors, _warnings]
		)
	)
	get_tree().quit(0 if _errors == 0 else 1)


func _validate_map(catalog: GameCatalog, info: MapInfo, all_modes: bool) -> void:
	var map: Node = await Kit.mount(self, info.scene_path)
	if map == null:
		_errors += 1
		print("[maps] %s: ERROR could not load %s or its navigation" % [info.key, info.scene_path])
		return
	_print_counts(info, map)
	if info.supported_modes.is_empty():
		_warnings += 1
		print("[maps] %s: WARNING supports no modes" % info.key)
	for mode: ModeConfig in catalog.modes:
		if not all_modes and not info.supports(mode.key):
			continue
		var issues: Array[MapIssue] = MapValidator.validate(map, mode)
		var errors: int = 0
		for issue: MapIssue in issues:
			print("[maps] %s/%s: %s" % [info.key, mode.key, issue.describe()])
			if issue.is_error():
				errors += 1
		_errors += errors
		_warnings += issues.size() - errors
		print("[maps] %s/%s: %s" % [info.key, mode.key, "ok" if errors == 0 else "FAILED"])
	for mode_key: StringName in info.supported_modes:
		if catalog.mode(mode_key).key != mode_key:
			_errors += 1
			print("[maps] %s: ERROR claims unknown mode '%s'" % [info.key, mode_key])
	await Kit.unmount(self, map)


func _print_counts(info: MapInfo, map: Node) -> void:
	var contract: MapContract = MapContract.from_map(map, 2)
	var mesh: NavigationMesh = MapValidator.find_region(map).navigation_mesh
	var parts: PackedStringArray = ["%d nav polygons" % mesh.get_polygon_count()]
	for team_id: int in 2:
		if contract.is_derived():
			break
		var high: int = 0
		for point: DefendPoint in contract.defend_points(team_id):
			if point.high_ground:
				high += 1
		parts.append(
			(
				"team %d: %d spawns, %d defend points (%d high), %d routes"
				% [
					team_id,
					contract.base_spawns(team_id).size(),
					contract.defend_points(team_id).size(),
					high,
					contract.patrol_routes(team_id).size()
				]
			)
		)
	parts.append("%d free spawns" % contract.free_spawns().size())
	print("[maps] %s: %s" % [info.key, ", ".join(parts)])
