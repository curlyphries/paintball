extends GutTest
## Props you can walk into or under: the baked walkable mesh really gets there, so there is
## room for a 0.4 m wide walker. And it stays off the top of plain cover.

const GROUND_SIZE := 44.0
## Props a body should only get onto by jumping: the mesh must not climb them.
const NO_WAY_UP: Array[String] = [
	"built/crate_large", "built/container_red", "kaykit_city/car_taxi"
]
## Prop key, then a spot inside or under it that a walker must be able to reach.
const WAYS_IN: Dictionary[String, Vector3] = {
	"built/container_open": Vector3(0.0, 0.0, 1.5),
	"built/stall_red": Vector3(0.0, 0.0, 0.1),
	"kaykit_halloween/arch": Vector3(0.0, 0.0, 0.0),
	"kaykit_medieval/canopy": Vector3(0.0, 0.0, 0.0),
}


func test_the_walkable_mesh_stays_off_plain_cover() -> void:
	for key: String in NO_WAY_UP:
		var top: float = _highest(await _bake_with(key))
		assert_lt(top, 0.3, "%s: nothing walkable on top of it" % key)


func test_the_walkable_mesh_goes_inside_what_you_can_enter() -> void:
	for key: String in WAYS_IN:
		var mesh: NavigationMesh = await _bake_with(key)
		assert_true(_covers(mesh, WAYS_IN[key]), "%s: a walker can reach %s" % [key, WAYS_IN[key]])


## Bakes flat ground with one prop on it. NavBaker keeps only the patch joined to the
## ground, so a room is in the result only if a walker can get to it.
func _bake_with(key: String) -> NavigationMesh:
	var region := NavigationRegion3D.new()
	add_child(region)
	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.WORLD
	var slab := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(GROUND_SIZE, 1.0, GROUND_SIZE)
	slab.shape = box
	slab.position.y = -0.5
	ground.add_child(slab)
	region.add_child(ground)
	var scene: PackedScene = load("res://scenes/props/%s.tscn" % key) as PackedScene
	assert_not_null(scene, "%s: the scene loads" % key)
	if scene != null:
		region.add_child(scene.instantiate())
	await wait_physics_frames(2)
	assert_true(NavBaker.bake(region), "%s: the bake gives a mesh" % key)
	var mesh: NavigationMesh = region.navigation_mesh
	# Gone before the next bake: two meshes on the same spot of one navigation map clash.
	region.free()
	await wait_physics_frames(1)
	return mesh


func _highest(mesh: NavigationMesh) -> float:
	var highest: float = 0.0
	for vertex: Vector3 in mesh.get_vertices():
		highest = maxf(highest, vertex.y)
	return highest


## True when a walkable polygon lies over or under the spot, near ground height.
func _covers(mesh: NavigationMesh, spot: Vector3) -> bool:
	var vertices: PackedVector3Array = mesh.get_vertices()
	for index: int in mesh.get_polygon_count():
		var outline := PackedVector2Array()
		var height: float = 0.0
		for corner: int in mesh.get_polygon(index):
			outline.append(Vector2(vertices[corner].x, vertices[corner].z))
			height = vertices[corner].y
		if absf(height - spot.y) > 0.4:
			continue
		if Geometry2D.is_point_in_polygon(Vector2(spot.x, spot.z), outline):
			return true
	return false
