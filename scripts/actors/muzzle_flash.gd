class_name MuzzleFlash
extends Node3D
## The pop at a marker's muzzle when it fires: a blink of light, then a puff of drops in
## the colour of the paint that fan out ahead of the barrel and shrink away.

const FLASH_SECONDS := 0.06
const PUFF_SECONDS := 0.22
## How far toward white the blink is pushed.
const WHITEN := 0.6
## The blink is longer than it is wide, along the barrel.
const LENGTH := 1.7
const DROPS := 7
## How far the drops fly and how big they start, in flash widths.
const DROP_REACH := 2.4
const DROP_SIZE := 0.34
## How wide the drops fan out for each unit they fly forward.
const DROP_FAN := 0.5
## Each puff is turned this far round the barrel from the one before, so no two in a row
## look the same.
const TURN_PER_POP := 2.4

var _left: float = 0.0
var _width: float = 1.0
var _pops: int = 0
var _blink: MeshInstance3D
var _drops: Array[MeshInstance3D] = []
var _blink_material: StandardMaterial3D
var _drop_material: StandardMaterial3D


func _init() -> void:
	name = "MuzzleFlash"
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 8
	ball.rings = 4
	_blink_material = _unshaded()
	_drop_material = _unshaded()
	_blink = _blob(ball, _blink_material)
	for index: int in DROPS:
		_drops.append(_blob(ball, _drop_material))
	visible = false
	set_physics_process(false)


## Shows the pop for a moment. width is in this node's parent's units.
func pop(color: Color, width: float) -> void:
	_blink_material.albedo_color = color.lerp(Color.WHITE, WHITEN)
	_drop_material.albedo_color = color
	_width = width
	_pops += 1
	_left = PUFF_SECONDS
	visible = true
	set_physics_process(true)
	_draw(0.0)


## True while a pop is still showing.
func is_popping() -> bool:
	return _left > 0.0


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		visible = false
		set_physics_process(false)
		return
	_draw(PUFF_SECONDS - _left)


func _draw(elapsed: float) -> void:
	_blink.visible = elapsed < FLASH_SECONDS
	_blink.scale = Vector3(_width, _width, _width * LENGTH)
	var done: float = clampf(elapsed / PUFF_SECONDS, 0.0, 1.0)
	# Fast out of the barrel, then hanging: the way a spray of paint slows in the air.
	var flown: float = 1.0 - pow(1.0 - done, 3.0)
	for index: int in DROPS:
		var angle: float = TAU * float(index) / float(DROPS) + float(_pops) * TURN_PER_POP
		var fan: float = DROP_FAN * (0.55 + 0.45 * float(index % 3) / 2.0)
		var heading := Vector3(cos(angle) * fan, sin(angle) * fan, -1.0)
		var reach: float = _width * DROP_REACH * (0.6 + 0.4 * float(index % 2))
		_drops[index].position = heading * reach * flown
		_drops[index].scale = Vector3.ONE * _width * DROP_SIZE * (1.0 - done * done)


func _blob(mesh: Mesh, material: Material) -> MeshInstance3D:
	var blob := MeshInstance3D.new()
	blob.mesh = mesh
	blob.material_override = material
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blob)
	return blob


func _unshaded() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material
