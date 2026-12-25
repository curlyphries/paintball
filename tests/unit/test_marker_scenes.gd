extends GutTest
## The markers' models in scenes/markers/: each wears the colour of its paint, has its muzzle
## at the tip of the barrel and a grip where the hand closes, and is cheap to draw.

## How far a part's colour may be from the marker's paint, as a share of the colour wheel.
const SAME_COLOUR := 0.05
## A colour this strong counts as paint. Steel and dark parts are well under it.
const COLOURFUL := 0.5
## Every part is drawn on its own, and ten bodies carry a marker each.
const MOST_PARTS := 8

var _catalog: GameCatalog


func before_all() -> void:
	_catalog = GameCatalog.load_default()


func test_every_marker_wears_the_colour_of_its_paint() -> void:
	for def: WeaponDef in _catalog.weapons:
		var nearest: float = INF
		for part: MeshInstance3D in _parts_of(_model_of(def)):
			var look := part.mesh.surface_get_material(0) as StandardMaterial3D
			assert_not_null(look, "%s: %s says what it looks like" % [def.key, part.name])
			if look != null and look.albedo_texture == null and look.albedo_color.s > COLOURFUL:
				nearest = minf(nearest, _apart(look.albedo_color, def.paint_color))
		assert_lt(nearest, SAME_COLOUR, "%s has a part in its own paint colour" % def.key)


func test_every_marker_has_its_muzzle_at_the_tip_of_its_model() -> void:
	for def: WeaponDef in _catalog.weapons:
		var shape: Node3D = _model_of(def)
		var box := AABB()
		for part: MeshInstance3D in _parts_of(shape):
			box = box.merge(part.global_transform * part.get_aabb())
		var muzzle: Vector3 = (shape.get_node(^"Muzzle") as Node3D).global_position
		assert_almost_eq(muzzle.z, box.position.z, 0.01, "%s: where the barrel ends" % def.key)
		assert_lt(muzzle.z, -0.1, "%s: ahead of the grip" % def.key)
		assert_true(box.grow(0.02).has_point(muzzle), "%s: on the barrel" % def.key)


func test_every_marker_has_a_grip_where_the_hand_closes() -> void:
	var palm: Vector3 = CharacterAnimator.GRIP_MIDDLE / MarkerModel.HAND_SIZE
	for def: WeaponDef in _catalog.weapons:
		var held: bool = false
		for part: MeshInstance3D in _parts_of(_model_of(def)):
			held = held or part.get_aabb().has_point(part.global_transform.affine_inverse() * palm)
		assert_true(held, "the %s can be held" % def.key)


func test_every_marker_is_made_of_few_parts() -> void:
	for def: WeaponDef in _catalog.weapons:
		assert_lte(_parts_of(_model_of(def)).size(), MOST_PARTS, String(def.key))


func _model_of(def: WeaponDef) -> Node3D:
	var shape: Node3D = def.model.instantiate() as Node3D
	add_child_autofree(shape)
	return shape


func _parts_of(shape: Node3D) -> Array[MeshInstance3D]:
	var parts: Array[MeshInstance3D] = []
	parts.assign(shape.find_children("*", "MeshInstance3D", true, false))
	return parts


## How far apart two colours are round the colour wheel, 0 to 0.5.
func _apart(one: Color, other: Color) -> float:
	return absf(angle_difference(one.h * TAU, other.h * TAU)) / TAU
