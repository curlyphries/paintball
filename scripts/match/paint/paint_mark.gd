class_name PaintMark
extends RefCounted
## One paint mark worked out and waiting to be drawn: where it is, which way it faces, how
## big it is and how much of it has something under it.

## Every part of the mark shows.
const WHOLE := Vector4(1.0, 1.0, 1.0, 1.0)

var position: Vector3
var normal: Vector3 = Vector3.UP
## Half the width of the mark's square, in metres.
var half: float = 0.3
## The way the square's X axis points, along the surface. Zero until somebody has felt
## for the surface, and then tangent_for() says.
var tangent: Vector3 = Vector3.ZERO
## How far the mark reaches from its middle before it runs out of surface, as shares of
## half: x and y along -X and +X, z and w along -Z and +Z.
var shown: Vector4 = WHOLE


func _init(p_position: Vector3, p_normal: Vector3, p_half: float) -> void:
	position = p_position
	normal = p_normal.normalized()
	half = p_half


func is_whole() -> bool:
	return shown.is_equal_approx(WHOLE)


## The mark's X axis along the surface, whether or not anybody has set one.
func side() -> Vector3:
	return tangent if tangent != Vector3.ZERO else tangent_for(normal)


## A smaller mark on the same surface, along metres from this one's middle (x along its
## X axis, y along its Z), kept to the part of the surface this mark found: it is moved in
## from the edge and trimmed there. Null if none of it would show.
func drop(along: Vector2, drop_half: float) -> PaintMark:
	var low := Vector2(-shown.x, -shown.z) * half
	var high := Vector2(shown.y, shown.w) * half
	var at: Vector2 = along.clamp(low, high)
	var x_axis: Vector3 = side()
	var made := PaintMark.new(
		position + x_axis * at.x + x_axis.cross(normal) * at.y, normal, drop_half
	)
	made.tangent = x_axis
	made.shown = Vector4(at.x - low.x, high.x - at.x, at.y - low.y, high.y - at.y) / drop_half
	made.shown = made.shown.clamp(Vector4.ZERO, WHOLE)
	if made.shown.x + made.shown.y <= 0.0 or made.shown.z + made.shown.w <= 0.0:
		return null
	return made


## A direction along a surface that faces up, to hang a mark's axes on.
static func tangent_for(up: Vector3) -> Vector3:
	var side: Vector3 = up.cross(Vector3.FORWARD)
	if side.length_squared() < 0.01:
		side = up.cross(Vector3.RIGHT)
	return side.normalized()
