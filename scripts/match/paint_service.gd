class_name PaintService
extends Node3D
## The only thing that creates paint splats. One MultiMesh holds them all and the
## oldest splat is recycled when the batch is full.

const RULES: PaintRules = preload("res://data/paint.tres")
const SURFACE_OFFSET := 0.012
## Each splat sits a hair further off the wall than the last, so two that overlap never
## flicker through each other.
const LAYER_STEP := 0.0006
const LAYERS := 12
const SPLAT_SHADER: Shader = preload("res://assets/shaders/splat.gdshader")

## The sizes and counts in use. A test may put its own here before setup.
var rules: PaintRules = RULES

var _mesh: MultiMesh
## What is in each slot of the batch. The batch itself cannot be read back without a
## renderer, and the tests run without one.
var _kept: Array[PaintMark] = []
var _capacity: int = 0
var _next: int = 0
var _used: int = 0
var _rng := RandomNumberGenerator.new()


func setup(persistent: bool) -> void:
	_capacity = rules.capacity_persistent if persistent else rules.capacity_short
	_mesh = MultiMesh.new()
	_mesh.transform_format = MultiMesh.TRANSFORM_3D
	_mesh.use_colors = true
	# Four numbers a splat: how much of its square has surface under it. See the shader.
	_mesh.use_custom_data = true
	# A flat square. The shader cuts the splat's shape out of it.
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE
	var material := ShaderMaterial.new()
	material.shader = SPLAT_SHADER
	disc.material = material
	_mesh.mesh = disc
	_mesh.instance_count = _capacity
	_mesh.visible_instance_count = 0
	_kept.resize(_capacity)
	var instance := MultiMeshInstance3D.new()
	instance.name = "Splats"
	# Slots get reused for different splats, so never blend a slot between frames.
	instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	instance.multimesh = _mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-500, -50, -500), Vector3(1000, 200, 1000))
	add_child(instance)


## Leaves a splat on a surface, trimmed to what is really there: on something narrower
## than itself the splat is cut at the edges, and the paint that missed lands round the
## edge or on whatever is behind. scale makes it bigger or smaller than a normal one.
func splat(position: Vector3, normal: Vector3, color: Color, scale: float = 1.0) -> void:
	var marks: Array[PaintMark] = SplatFit.fit(
		_space(), position, normal, _splat_half() * scale, rules
	)
	for mark: PaintMark in marks:
		_place(mark, color)
	_add_drops(marks[0], color, scale)


func active_count() -> int:
	return _used


## Makes paint fall the same way every time from here on. For tests and for pictures.
func reseed(value: int) -> void:
	_rng.seed = value


func clear() -> void:
	_next = 0
	_used = 0
	_mesh.visible_instance_count = 0


## The corners of the part of one splat that shows, for tests and debug drawing. index is
## a slot in the batch, below active_count().
func mark_corners(index: int) -> PackedVector3Array:
	var mark: PaintMark = _kept[index]
	var along: Vector3 = mark.side() * mark.half
	var across: Vector3 = mark.side().cross(mark.normal) * mark.half
	var shown: Vector4 = mark.shown
	return PackedVector3Array(
		[
			mark.position - along * shown.x - across * shown.z,
			mark.position + along * shown.y - across * shown.z,
			mark.position + along * shown.y + across * shown.w,
			mark.position - along * shown.x + across * shown.w,
		]
	)


## The way one splat faces.
func mark_normal(index: int) -> Vector3:
	return _kept[index].normal


## The world's physics, to feel for surfaces with. Null where there is none to ask.
func _space() -> PhysicsDirectSpaceState3D:
	if not is_inside_tree() or get_world_3d() == null:
		return null
	return get_world_3d().direct_space_state


func _splat_half() -> float:
	return _rng.randf_range(rules.splat_radius_min, rules.splat_radius_max)


## A couple of smaller drops beside a mark so it reads as a splash, not a sticker. They
## keep to the surface the mark found, so none of them hangs in the air either.
func _add_drops(mark: PaintMark, color: Color, scale: float) -> void:
	for index: int in rules.drops:
		var angle: float = _rng.randf_range(0.0, TAU)
		var reach: float = _rng.randf_range(rules.drop_reach_min, rules.drop_reach_max) * scale
		var half: float = _rng.randf_range(rules.drop_radius_min, rules.drop_radius_max) * scale
		var drop: PaintMark = mark.drop(Vector2(cos(angle), sin(angle)) * reach, half)
		if drop != null:
			_place(drop, color)


func _place(mark: PaintMark, color: Color) -> void:
	# A splat is never turned to a random angle: its square stays lined up with the rays
	# that felt for the surface under it. The shader flips its shape about for variety.
	var up: Vector3 = mark.normal
	var side: Vector3 = mark.side()
	var width: float = mark.half * 2.0
	var basis: Basis = (
		Basis(side, up, side.cross(up).normalized()) * Basis.from_scale(Vector3(width, 1.0, width))
	)
	var lift: float = SURFACE_OFFSET + LAYER_STEP * float(_next % LAYERS)
	_mesh.set_instance_transform(_next, Transform3D(basis, mark.position + up * lift))
	# The alpha is not used as see-through: the shader reads it as the splat's shape seed.
	_mesh.set_instance_color(_next, Color(color, _rng.randf()))
	var shown: Vector4 = mark.shown
	_mesh.set_instance_custom_data(_next, Color(shown.x, shown.y, shown.z, shown.w))
	_kept[_next] = mark
	_next = (_next + 1) % _capacity
	_used = mini(_used + 1, _capacity)
	_mesh.visible_instance_count = _used
