class_name SplatFit
extends RefCounted
## Trims a paint mark to the surface it landed on, so no part of it hangs in the air.
## Four short rays feel for the surface at the mark's rim. Where one finds nothing, one
## more finds the edge, and the paint that missed goes round it or on to what is behind.

## Rim rays start this far off the surface.
const LIFT := 0.06
## Further below the mark's own plane than this is a different surface.
const SAME_SURFACE := 0.05
## A surface tilted further than this from the mark (as a dot product) is a different one.
const ALIGNED := 0.7
## The ray that looks for an edge runs this far under the surface.
const UNDER := 0.03
## Where no edge can be found the mark keeps this share of its reach on that side.
const UNKNOWN_EDGE := 0.3
## An edge that runs at more than about ten degrees to the mark turns the mark to match.
const SKEW_MIN := 0.17
const SKEW_MAX := 0.985
## A mark that wraps round an edge starts this share of its own size below the edge.
const WRAP_DROP := 0.8


## What a mark found at its rim on one of its four sides.
class Rim:
	var direction: Vector3
	## Metres from the middle of the mark to where the surface stops on this side.
	var extent: float = 0.0
	var has_edge: bool = false
	var edge_at: Vector3
	var edge_normal: Vector3
	var has_spill: bool = false
	var spill_at: Vector3
	var spill_normal: Vector3


## The mark trimmed to fit, first, and after it any smaller marks its lost paint left:
## round an edge, or on whatever is behind. extras off gives just the one mark.
## With no space to feel around in, the mark comes back whole.
static func fit(
	space: PhysicsDirectSpaceState3D,
	position: Vector3,
	normal: Vector3,
	half: float,
	rules: PaintRules,
	extras: bool = true
) -> Array[PaintMark]:
	var mark := PaintMark.new(position, normal, half)
	var marks: Array[PaintMark] = [mark]
	if space == null:
		return marks
	var up: Vector3 = mark.normal
	var tangent: Vector3 = PaintMark.tangent_for(up)
	var sides: Array[Rim] = _feel(space, mark, tangent, rules)
	var turned: Vector3 = _skewed_edge(sides, up, tangent)
	if turned != Vector3.ZERO:
		tangent = turned
		sides = _feel(space, mark, tangent, rules)
	mark.tangent = tangent
	mark.shown = (
		Vector4(sides[0].extent, sides[1].extent, sides[2].extent, sides[3].extent) / half
	)
	if extras and not mark.is_whole():
		for side: Rim in sides:
			_add_wrap(space, marks, mark, side, rules)
			_add_spill(space, marks, mark, side, rules)
	return marks


## The four sides in the order a mark's shown shares are kept: -X, +X, -Z, +Z.
static func _feel(
	space: PhysicsDirectSpaceState3D, mark: PaintMark, tangent: Vector3, rules: PaintRules
) -> Array[Rim]:
	var across: Vector3 = tangent.cross(mark.normal)
	var sides: Array[Rim] = []
	for direction: Vector3 in [-tangent, tangent, -across, across]:
		sides.append(_feel_side(space, mark, direction, rules))
	return sides


static func _feel_side(
	space: PhysicsDirectSpaceState3D, mark: PaintMark, direction: Vector3, rules: PaintRules
) -> Rim:
	var side := Rim.new()
	side.direction = direction
	side.extent = mark.half
	var up: Vector3 = mark.normal
	var rim: Vector3 = mark.position + direction * mark.half
	var hit: Dictionary = _ray(space, rim + up * LIFT, rim - up * rules.carry_metres)
	if not hit.is_empty():
		var below: float = (rim - (hit["position"] as Vector3)).dot(up)
		if below <= SAME_SURFACE and (hit["normal"] as Vector3).dot(up) >= ALIGNED:
			return side
		side.has_spill = true
		side.spill_at = hit["position"]
		side.spill_normal = hit["normal"]
	# Nothing under the rim. A ray back toward the middle, just under the surface, runs
	# into the side of whatever the mark is on: that is exactly where the surface stops.
	var under: Vector3 = up * UNDER
	var edge: Dictionary = _ray(space, rim - under, mark.position - under)
	if edge.is_empty():
		side.extent = mark.half * UNKNOWN_EDGE
		return side
	side.has_edge = true
	side.edge_at = edge["position"]
	side.edge_normal = edge["normal"]
	side.extent = clampf((side.edge_at - mark.position).dot(direction), 0.0, mark.half)
	return side


## The direction to turn the mark's X axis to, if an edge it met runs at a slant to it.
## Zero if every edge is square to the mark already.
static func _skewed_edge(sides: Array[Rim], up: Vector3, tangent: Vector3) -> Vector3:
	for side: Rim in sides:
		if not side.has_edge:
			continue
		var flat: Vector3 = side.edge_normal - up * side.edge_normal.dot(up)
		if flat.length_squared() < 0.1:
			continue
		flat = flat.normalized()
		var lean: float = absf(flat.dot(tangent))
		if lean > SKEW_MIN and lean < SKEW_MAX:
			return flat
	return Vector3.ZERO


## Paint that reached an edge runs round it: a smaller mark on the face beyond.
static func _add_wrap(
	space: PhysicsDirectSpaceState3D,
	marks: Array[PaintMark],
	mark: PaintMark,
	side: Rim,
	rules: PaintRules
) -> void:
	var half: float = mark.half * rules.wrap_scale
	if not side.has_edge or half < rules.smallest_mark:
		return
	var out: Vector3 = side.edge_normal
	var from: Vector3 = side.edge_at - mark.normal * (half * WRAP_DROP) + out * LIFT
	var hit: Dictionary = _ray(space, from, from - out * (LIFT + SAME_SURFACE * 2.0))
	if hit.is_empty():
		return
	marks.append_array(fit(space, hit["position"], hit["normal"], half, rules, false))


## Paint that flew past the edge lands on whatever is behind: a smaller mark there.
static func _add_spill(
	space: PhysicsDirectSpaceState3D,
	marks: Array[PaintMark],
	mark: PaintMark,
	side: Rim,
	rules: PaintRules
) -> void:
	var half: float = mark.half * rules.spill_scale
	if not side.has_spill or half < rules.smallest_mark:
		return
	marks.append_array(fit(space, side.spill_at, side.spill_normal, half, rules, false))


static func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD)
	query.hit_back_faces = false
	return space.intersect_ray(query)
