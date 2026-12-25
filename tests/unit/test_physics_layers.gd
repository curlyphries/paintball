extends GutTest
## PhysicsLayers: the bit values line up with the layer names in Project Settings.

const LAYERS: Array[int] = [
	PhysicsLayers.WORLD,
	PhysicsLayers.COMBATANT,
	PhysicsLayers.PAINTBALL,
	PhysicsLayers.OUT,
]


func test_each_layer_is_one_bit_in_slot_order() -> void:
	for index: int in LAYERS.size():
		assert_eq(LAYERS[index], 1 << index, "layer %d" % (index + 1))


func test_every_layer_has_a_name_in_project_settings() -> void:
	for index: int in LAYERS.size():
		var setting: String = "layer_names/3d_physics/layer_%d" % (index + 1)
		var layer_name: String = str(ProjectSettings.get_setting(setting, ""))
		assert_ne(layer_name, "", "%s has no name" % setting)


func test_out_layer_is_named_out() -> void:
	var layer_name: String = str(ProjectSettings.get_setting("layer_names/3d_physics/layer_4", ""))
	assert_eq(layer_name.to_lower(), "out")
