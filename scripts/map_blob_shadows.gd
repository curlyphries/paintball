class_name MapBlobShadows
extends Node3D
## Draws a soft round shadow on the ground under every body in the match, for the Low
## graphics level where the sun casts no real shadows. Off whenever real shadows are on,
## so nobody ever gets two shadows.

const TEXTURE_PATH := "res://assets/textures/blob_shadow.png"
## Bodies are found by this group, which the Combatant scene puts itself in.
const BODY_GROUP: StringName = &"combatant"
const WORLD_LAYER := 1
## Width of the shadow under a body standing on the ground, in metres.
const SIZE := 1.6
const DARKNESS := 0.65
## Just above paint splats, which sit up to 0.02 m off the ground.
const LIFT := 0.03
## How far below a body the ground is looked for. Past this there is no shadow.
const REACH := 8.0
const PROBE_START := 0.6

var _active: bool = false
var _mesh: QuadMesh
var _material: StandardMaterial3D
var _blobs: Dictionary[Node3D, MeshInstance3D] = {}


func _ready() -> void:
	_mesh = QuadMesh.new()
	_mesh.size = Vector2(SIZE, SIZE)
	_mesh.orientation = PlaneMesh.FACE_Y
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = Color(0.0, 0.0, 0.0, DARKNESS)
	if ResourceLoader.exists(TEXTURE_PATH):
		_material.albedo_texture = load(TEXTURE_PATH) as Texture2D
	_material.disable_fog = true
	_mesh.material = _material
	# Bodies join and leave during a match, so listen for them and never search.
	get_tree().node_added.connect(_on_node_added)
	get_tree().node_removed.connect(_on_node_removed)
	set_active(_active)


## Shows or hides every blob. MapEnvironment turns this on only when real shadows are off.
func set_active(on: bool) -> void:
	_active = on
	visible = on
	set_physics_process(on)


func is_active() -> bool:
	return _active


func blob_count() -> int:
	return _blobs.size()


func _physics_process(_delta: float) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for body: Node3D in _blobs:
		_place(_blobs[body], body, space)


func _place(blob: MeshInstance3D, body: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	if not body.is_visible_in_tree():
		blob.visible = false
		return
	var from: Vector3 = body.global_position + Vector3.UP * PROBE_START
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * REACH, WORLD_LAYER)
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		blob.visible = false
		return
	var ground: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	# A body in the air gets a smaller, fainter shadow, the way a real one spreads out.
	var height: float = maxf(body.global_position.y - ground.y, 0.0)
	var fade: float = clampf(1.0 - height / REACH, 0.0, 1.0)
	blob.visible = true
	blob.global_transform = Transform3D(
		_basis_on(normal) * (0.6 + 0.4 * fade), ground + normal * LIFT
	)
	blob.transparency = 1.0 - fade


## A basis whose up axis is the ground's normal, so the shadow lies flat on a slope.
func _basis_on(normal: Vector3) -> Basis:
	var side: Vector3 = normal.cross(Vector3.FORWARD)
	if side.length_squared() < 0.01:
		side = normal.cross(Vector3.RIGHT)
	side = side.normalized()
	return Basis(side, normal, side.cross(normal).normalized())


func _on_node_added(node: Node) -> void:
	if not (node is CharacterBody3D) or not node.is_in_group(BODY_GROUP):
		return
	var body: Node3D = node as Node3D
	if _blobs.has(body):
		return
	var blob := MeshInstance3D.new()
	blob.name = "Blob"
	blob.mesh = _mesh
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blob.top_level = true
	blob.visible = false
	add_child(blob)
	_blobs[body] = blob


func _on_node_removed(node: Node) -> void:
	var body: Node3D = node as Node3D
	if body == null or not _blobs.has(body):
		return
	_blobs[body].queue_free()
	_blobs.erase(body)
