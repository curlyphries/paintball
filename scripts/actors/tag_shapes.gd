class_name TagShapes
extends RefCounted
## Builds the flat outlined shapes that float over a body: the name pill, the teammate
## chevron and the disc on the ground. Colours are baked into the vertices, so one
## unshaded material draws them all.

const OUTLINE := Color(0.05, 0.05, 0.08)
## How far the coloured face sits in front of its dark outline, in the shape's own units.
const LAYER_GAP := 0.3
const CAP_STEPS := 6
const DISC_STEPS := 20


## A rounded bar centred on the origin in the XY plane, facing +Z.
static func pill(width: float, height: float, border: float, fill: Color) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_fan(tool, _pill_outline(width + border * 2.0, height + border * 2.0), 0.0, OUTLINE)
	_add_fan(tool, _pill_outline(width, height), LAYER_GAP, fill)
	return tool.commit()


## A triangle pointing down, its tip at the origin, in the XY plane facing +Z.
static func chevron(width: float, height: float, border: float, fill: Color) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outer := PackedVector2Array(
		[
			Vector2(0.0, -border * 1.6),
			Vector2(width * 0.5 + border * 1.5, height + border),
			Vector2(-width * 0.5 - border * 1.5, height + border),
		]
	)
	var inner := PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(width * 0.5, height), Vector2(-width * 0.5, height)]
	)
	_add_fan(tool, outer, 0.0, OUTLINE)
	_add_fan(tool, inner, LAYER_GAP, fill)
	return tool.commit()


## A round patch lying flat in the XZ plane, facing up, with a dark rim.
static func disc(radius: float, border: float, fill: Color) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_flat_circle(tool, radius + border, 0.0, OUTLINE)
	_add_flat_circle(tool, radius, 0.01, fill)
	return tool.commit()


static func _pill_outline(width: float, height: float) -> PackedVector2Array:
	var radius: float = height * 0.5
	var half_straight: float = maxf(width * 0.5 - radius, 0.0)
	var points := PackedVector2Array()
	for side: int in 2:
		var centre: float = half_straight if side == 0 else -half_straight
		var start: float = -PI * 0.5 if side == 0 else PI * 0.5
		for step: int in CAP_STEPS + 1:
			var angle: float = start + PI * float(step) / float(CAP_STEPS)
			points.append(Vector2(centre + cos(angle) * radius, sin(angle) * radius))
	return points


static func _add_fan(
	tool: SurfaceTool, points: PackedVector2Array, depth: float, color: Color
) -> void:
	tool.set_color(color)
	for i: int in range(1, points.size() - 1):
		tool.add_vertex(Vector3(points[0].x, points[0].y, depth))
		tool.add_vertex(Vector3(points[i].x, points[i].y, depth))
		tool.add_vertex(Vector3(points[i + 1].x, points[i + 1].y, depth))


static func _add_flat_circle(tool: SurfaceTool, radius: float, lift: float, color: Color) -> void:
	tool.set_color(color)
	for step: int in DISC_STEPS:
		var from: float = TAU * float(step) / float(DISC_STEPS)
		var to: float = TAU * float(step + 1) / float(DISC_STEPS)
		tool.add_vertex(Vector3(0.0, lift, 0.0))
		tool.add_vertex(Vector3(cos(to) * radius, lift, sin(to) * radius))
		tool.add_vertex(Vector3(cos(from) * radius, lift, sin(from) * radius))
