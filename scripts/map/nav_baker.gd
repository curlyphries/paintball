class_name NavBaker
extends RefCounted
## Bakes the walkable mesh for a map, with the settings the meshes in scenes/maps/nav/ were
## baked with. The game itself never bakes: every map comes with its mesh, which
## tools/bake_navmesh.sh makes with this. The map and prop checks use it too, to bake small
## places of their own.

## Fine cells so a 1.2 m gap stays open and the agent radius is exactly four cells.
## Godot warns if the navigation map's own cells are coarser (see match_map_cells).
const CELL_SIZE := 0.1
const CELL_HEIGHT := 0.1
const AGENT_RADIUS := 0.4
const AGENT_HEIGHT := 1.8
## Bodies use move_and_slide with no step-up, so the mesh only joins what a capsule rides over.
const AGENT_MAX_CLIMB := 0.1
const AGENT_MAX_SLOPE := 40.0
## Vertices closer than this count as the same corner when looking for islands.
const WELD_DISTANCE := 0.05


## Bakes region's mesh from the collision shapes under it. The region must be in the
## tree and its CSG must have had one frame to build. Returns false if nothing came out.
static func bake(region: NavigationRegion3D) -> bool:
	if not region.is_inside_tree():
		push_error("NavBaker: the region must be in the tree before it is baked")
		return false
	var mesh: NavigationMesh = region.navigation_mesh
	if mesh == null:
		mesh = NavigationMesh.new()
	configure(mesh)
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, region)
	if not source.has_data():
		push_warning("NavBaker: no collision geometry found under %s" % region.name)
		return false
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	prune_islands(mesh)
	match_map_cells(region.get_navigation_map())
	region.navigation_mesh = mesh
	return mesh.get_polygon_count() > 0


## Shrinks a navigation map's cells to the mesh's, so Godot doesn't warn about the mismatch.
static func match_map_cells(nav_map: RID) -> void:
	if NavigationServer3D.map_get_cell_size(nav_map) > CELL_SIZE:
		NavigationServer3D.map_set_cell_size(nav_map, CELL_SIZE)
	if NavigationServer3D.map_get_cell_height(nav_map) > CELL_HEIGHT:
		NavigationServer3D.map_set_cell_height(nav_map, CELL_HEIGHT)


## The one set of bake settings every map uses.
static func configure(mesh: NavigationMesh) -> void:
	mesh.cell_size = CELL_SIZE
	mesh.cell_height = CELL_HEIGHT
	mesh.agent_radius = AGENT_RADIUS
	mesh.agent_height = AGENT_HEIGHT
	mesh.agent_max_climb = AGENT_MAX_CLIMB
	mesh.agent_max_slope = AGENT_MAX_SLOPE
	# Colliders only: visual-only CSG (ceilings, trims, decals) must not become floor.
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = PhysicsLayers.WORLD
	mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	mesh.filter_low_hanging_obstacles = true
	mesh.filter_walkable_low_height_spans = true
	# Off on purpose: with a one-cell climb the ledge filter also deletes every ramp.
	mesh.filter_ledge_spans = false


## Drops every patch that isn't joined to the biggest one: crate tops, pillar caps and
## ledges nobody can walk to. A bot that targets one of those never gets there.
## Returns how many polygons were removed.
static func prune_islands(mesh: NavigationMesh) -> int:
	var vertices: PackedVector3Array = mesh.get_vertices()
	var count: int = mesh.get_polygon_count()
	if count == 0:
		return 0
	var parent: PackedInt32Array = _group_polygons(mesh, vertices)
	var area_by_root: Dictionary[int, float] = {}
	for index: int in count:
		var root: int = _find(parent, index)
		area_by_root[root] = area_by_root.get(root, 0.0) + _area(mesh.get_polygon(index), vertices)
	var keep_root: int = -1
	for root: int in area_by_root:
		if keep_root < 0 or area_by_root[root] > area_by_root[keep_root]:
			keep_root = root
	var kept: Array[PackedInt32Array] = []
	for index: int in count:
		if _find(parent, index) == keep_root:
			kept.append(mesh.get_polygon(index))
	_rebuild(mesh, vertices, kept)
	return count - kept.size()


## Union-find over polygons: two polygons that share a corner are one patch.
static func _group_polygons(mesh: NavigationMesh, vertices: PackedVector3Array) -> PackedInt32Array:
	var count: int = mesh.get_polygon_count()
	var parent := PackedInt32Array()
	parent.resize(count)
	for index: int in count:
		parent[index] = index
	var owner_by_corner: Dictionary[Vector3i, int] = {}
	for index: int in count:
		for vertex_index: int in mesh.get_polygon(index):
			var corner := Vector3i((vertices[vertex_index] / WELD_DISTANCE).round())
			if owner_by_corner.has(corner):
				parent[_find(parent, index)] = _find(parent, owner_by_corner[corner])
			else:
				owner_by_corner[corner] = index
	return parent


static func _find(parent: PackedInt32Array, index: int) -> int:
	var root: int = index
	while parent[root] != root:
		root = parent[root]
	while parent[index] != root:
		var next: int = parent[index]
		parent[index] = root
		index = next
	return root


static func _area(polygon: PackedInt32Array, vertices: PackedVector3Array) -> float:
	var total: float = 0.0
	for corner: int in range(1, polygon.size() - 1):
		var a: Vector3 = vertices[polygon[corner]] - vertices[polygon[0]]
		var b: Vector3 = vertices[polygon[corner + 1]] - vertices[polygon[0]]
		total += a.cross(b).length() * 0.5
	return total


static func _rebuild(
	mesh: NavigationMesh, vertices: PackedVector3Array, polygons: Array[PackedInt32Array]
) -> void:
	var new_index: Dictionary[int, int] = {}
	var new_vertices := PackedVector3Array()
	var new_polygons: Array[PackedInt32Array] = []
	for polygon: PackedInt32Array in polygons:
		var remapped := PackedInt32Array()
		for vertex_index: int in polygon:
			if not new_index.has(vertex_index):
				new_index[vertex_index] = new_vertices.size()
				new_vertices.append(vertices[vertex_index])
			remapped.append(new_index[vertex_index])
		new_polygons.append(remapped)
	mesh.clear_polygons()
	mesh.set_vertices(new_vertices)
	for polygon: PackedInt32Array in new_polygons:
		mesh.add_polygon(polygon)
