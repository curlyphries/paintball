extends GutTest
## The prop library: every scene under scenes/props/ is a well-formed prop, so a map can
## drop any of them in and know it stands on the ground and stops a body and a paintball.

const SCENES_DIR := "res://scenes/props"
## Props a body walks straight through: flat on the ground, or too high up to matter.
const WALK_THROUGH: Array[String] = [
	"built/shop_awning_green",
	"built/shop_awning_red",
	"kaykit_city/trash_a",
	"kaykit_city/trash_b",
	"kaykit_furniture/rug_striped",
	"kaykit_halloween/lantern_hanging",
	"kaykit_medieval/cloud_big",
	"kaykit_medieval/cloud_small",
]
const SMALLEST := 0.2
const BIGGEST := 40.0
## A prop either rests on the ground or is hung well over head height.
const GROUND_SLACK := 0.15
const OVERHEAD := 2.0
const DEEPEST := -1.0

## Prop key ("kit/name") to its scene path.
var _scenes: Dictionary[String, String] = {}


func before_all() -> void:
	_collect_scenes(SCENES_DIR)


func test_there_is_a_library_to_check() -> void:
	assert_gt(_scenes.size(), 100, "prop scenes found")
	for key: String in WALK_THROUGH:
		assert_true(_scenes.has(key), "%s is listed as walk through but has no scene" % key)


func test_every_prop_is_a_static_body_on_the_world_layer() -> void:
	for key: String in _scenes:
		var prop: Node = _make(key)
		var body: StaticBody3D = prop as StaticBody3D
		assert_not_null(body, "%s: the root is a StaticBody3D" % key)
		if body != null:
			assert_eq(body.collision_layer, PhysicsLayers.WORLD, "%s: collision layer" % key)
			assert_eq(body.collision_mask, 0, "%s: collision mask" % key)
		prop.free()


func test_every_prop_has_a_visible_mesh_of_a_sane_size() -> void:
	for key: String in _scenes:
		var prop: Node3D = _make(key) as Node3D
		var box: AABB = _visible_bounds(prop, Transform3D.IDENTITY)
		var biggest: float = maxf(box.size.x, maxf(box.size.y, box.size.z))
		assert_gt(_mesh_count(prop), 0, "%s: has a visible mesh" % key)
		assert_between(biggest, SMALLEST, BIGGEST, "%s: longest side in metres" % key)
		prop.free()


func test_every_prop_stands_on_the_ground_or_hangs_overhead() -> void:
	for key: String in _scenes:
		var prop: Node3D = _make(key) as Node3D
		var box: AABB = _visible_bounds(prop, Transform3D.IDENTITY)
		var bottom: float = box.position.y
		var grounded: bool = bottom > DEEPEST and bottom < GROUND_SLACK
		assert_true(grounded or bottom > OVERHEAD, "%s: lowest point is at %.2f m" % [key, bottom])
		var middle: Vector3 = box.get_center()
		var reach: float = maxf(box.size.x, box.size.z) * 0.5 + 0.1
		assert_lt(Vector2(middle.x, middle.z).length(), reach, "%s: origin is inside it" % key)
		prop.free()


func test_every_prop_is_solid_unless_it_is_listed_as_walk_through() -> void:
	for key: String in _scenes:
		var prop: Node = _make(key)
		var solids: int = 0
		for child: Node in prop.get_children():
			var collider: CollisionShape3D = child as CollisionShape3D
			if collider != null and collider.shape != null and not collider.disabled:
				solids += 1
		if key in WALK_THROUGH:
			assert_eq(solids, 0, "%s: it is walk through, so no colliders" % key)
		else:
			assert_gt(solids, 0, "%s: needs a collider" % key)
		prop.free()


func _make(key: String) -> Node:
	var scene: PackedScene = load(_scenes[key]) as PackedScene
	assert_not_null(scene, "%s: the scene loads" % key)
	return scene.instantiate() if scene != null else Node3D.new()


func _collect_scenes(folder: String) -> void:
	for sub: String in DirAccess.get_directories_at(folder):
		_collect_scenes("%s/%s" % [folder, sub])
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() == "tscn":
			var path: String = "%s/%s" % [folder, file]
			_scenes[path.trim_prefix(SCENES_DIR + "/").get_basename()] = path


func _mesh_count(node: Node) -> int:
	var count: int = 0
	var mesh_node: MeshInstance3D = node as MeshInstance3D
	if mesh_node != null and mesh_node.mesh != null and mesh_node.visible:
		count = 1
	for child: Node in node.get_children():
		count += _mesh_count(child)
	return count


## The box round every visible mesh under a node, in the prop's own space.
func _visible_bounds(node: Node, xform: Transform3D) -> AABB:
	var box := AABB()
	var first: bool = true
	var here: Transform3D = xform
	var spatial: Node3D = node as Node3D
	if spatial != null and node.get_parent() != null:
		here = xform * spatial.transform
	var mesh_node: MeshInstance3D = node as MeshInstance3D
	if mesh_node != null and mesh_node.mesh != null and mesh_node.visible:
		box = here * mesh_node.mesh.get_aabb()
		first = false
	for child: Node in node.get_children():
		var part: AABB = _visible_bounds(child, here)
		if part.size == Vector3.ZERO:
			continue
		box = part if first else box.merge(part)
		first = false
	return box
