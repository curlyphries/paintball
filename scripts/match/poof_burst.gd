class_name PoofBurst
extends Node3D
## The puff of paint a tagged body leaves when it vanishes: a ball of the tagger's colour
## that swells and is gone, and gobs of paint thrown out of it that fall to the floor.
## Every piece is solid, never see-through, so the browser draws it the same every frame.

const SECONDS := 0.7
## The ball in the middle is at its biggest this far through, then shrinks away.
const SWELL_SHARE := 0.25
const BALL_RADIUS := 0.75
const GOBS := 14
const GOB_RADIUS := 0.13
const GOB_SPEED_MIN := 2.5
const GOB_SPEED_MAX := 5.0
const GRAVITY := 11.0
const GOLDEN_ANGLE := 2.399963

var _age: float = 0.0
var _ball: MeshInstance3D
var _gobs: Array[MeshInstance3D] = []
var _velocities: Array[Vector3] = []


## Call once, before adding it to the scene. rng decides how far each gob is thrown.
func setup(color: Color, rng: RandomNumberGenerator) -> void:
	var look: StandardMaterial3D = _flat(color)
	_ball = _part(_sphere(1.0, 14), _flat(color.lightened(0.25)))
	_ball.scale = Vector3.ONE * 0.01
	add_child(_ball)
	var gob_mesh: SphereMesh = _sphere(GOB_RADIUS, 8)
	for index: int in GOBS:
		var gob: MeshInstance3D = _part(gob_mesh, look)
		add_child(gob)
		_gobs.append(gob)
		# Spread evenly round a ball, a golden-angle turn apart, thrown a little upward.
		var height: float = 1.0 - 2.0 * (float(index) + 0.5) / float(GOBS)
		var ring: float = sqrt(1.0 - height * height)
		var around: float = float(index) * GOLDEN_ANGLE
		var out := Vector3(cos(around) * ring, height * 0.6 + 0.5, sin(around) * ring)
		_velocities.append(out.normalized() * rng.randf_range(GOB_SPEED_MIN, GOB_SPEED_MAX))


## How far through its short life the puff is, from 0 to 1.
func progress() -> float:
	return clampf(_age / SECONDS, 0.0, 1.0)


func _process(delta: float) -> void:
	_age += delta
	var done: float = progress()
	if done >= 1.0:
		queue_free()
		return
	var swell: float = done / SWELL_SHARE
	if done > SWELL_SHARE:
		swell = 1.0 - (done - SWELL_SHARE) / (1.0 - SWELL_SHARE)
	_ball.scale = Vector3.ONE * maxf(BALL_RADIUS * swell, 0.01)
	for index: int in _gobs.size():
		_velocities[index].y -= GRAVITY * delta
		_gobs[index].position += _velocities[index] * delta
		_gobs[index].scale = Vector3.ONE * maxf(1.0 - done, 0.05)


## A finish with no shading that shows its colour as it is.
static func _flat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


## A mesh node with one material and no shadow.
static func _part(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _sphere(radius: float, segments: int) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = maxi(segments / 2, 3)
	return mesh
