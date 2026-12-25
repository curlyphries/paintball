extends GutTest
## The shared ground and wall materials: every key a map may ask for is there, is drawn by a
## shader, stays cheap, lets paint show, and takes the theme's tint.

const ENVIRONMENT_SCENE := "res://scenes/maps/_environment.tscn"
## Ground colours stay under this so paint stands out.
const GROUND_LIMIT := 0.6
const TINT: StringName = &"tint"


func _paths() -> PackedStringArray:
	var paths: PackedStringArray = PackedStringArray()
	for key: String in MapEnvironment.GROUND_KEYS:
		paths.append(MapEnvironment.GROUND_FOLDER + key + ".tres")
	for key: String in MapEnvironment.SURFACE_KEYS:
		paths.append(MapEnvironment.SURFACE_FOLDER + key + ".tres")
	return paths


func _material(path: String) -> ShaderMaterial:
	return load(path) as ShaderMaterial


## The names of a shader's colour settings, without the tint.
func _colour_names(material: ShaderMaterial) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for uniform: Dictionary in material.shader.get_shader_uniform_list():
		var uniform_name: String = str(uniform["name"])
		if uniform["hint"] == PROPERTY_HINT_COLOR_NO_ALPHA and uniform_name != String(TINT):
			names.append(uniform_name)
	return names


func test_the_promised_keys_are_all_named() -> void:
	assert_eq(
		Array(MapEnvironment.GROUND_KEYS),
		["grass", "dirt", "asphalt", "concrete", "pavement", "wood_planks", "carnival"]
	)
	assert_eq(MapEnvironment.SURFACE_KEYS.size(), 11)
	for key: String in ["brick", "plaster", "wood", "metal", "hay"]:
		assert_true(MapEnvironment.SURFACE_KEYS.has(key), "%s is a wall material" % key)
	for key: String in ["painted_red", "painted_blue", "painted_yellow", "painted_white"]:
		assert_true(MapEnvironment.SURFACE_KEYS.has(key), "%s is a wall material" % key)
	for key: String in ["canvas_red", "canvas_blue"]:
		assert_true(MapEnvironment.SURFACE_KEYS.has(key), "%s is a wall material" % key)


func test_every_material_is_a_shader_material_at_its_promised_path() -> void:
	for path: String in _paths():
		assert_true(ResourceLoader.exists(path), "%s exists" % path)
		var material: ShaderMaterial = _material(path)
		assert_not_null(material, "%s is drawn by a shader" % path)
		if material != null:
			assert_not_null(material.shader, "%s has its shader" % path)


func test_every_shader_takes_a_tint_and_uses_no_picture_files() -> void:
	for path: String in _paths():
		var material: ShaderMaterial = _material(path)
		var has_tint: bool = false
		for uniform: Dictionary in material.shader.get_shader_uniform_list():
			has_tint = has_tint or str(uniform["name"]) == String(TINT)
			assert_ne(
				int(uniform["type"]),
				TYPE_OBJECT,
				"%s reads no texture (%s)" % [path, uniform["name"]]
			)
		assert_true(has_tint, "%s has a tint" % path)


## Loops and a moving clock are what make a shader slow or shimmer in a browser.
func test_shaders_have_no_loops_and_do_not_move() -> void:
	var seen: Dictionary[String, bool] = {}
	for path: String in _paths():
		var shader: Shader = _material(path).shader
		if seen.has(shader.resource_path):
			continue
		seen[shader.resource_path] = true
		var code: String = shader.code
		assert_false(code.contains("for (") or code.contains("for("), "%s has no for loop" % path)
		assert_false(code.contains("while"), "%s has no while loop" % path)
		assert_false(code.contains("TIME"), "%s does not use the clock" % path)
		assert_true(code.contains("surface_uv("), "%s is laid out in world space" % path)


func test_ground_colours_let_paint_show() -> void:
	for key: String in MapEnvironment.GROUND_KEYS:
		var material: ShaderMaterial = _material(MapEnvironment.GROUND_FOLDER + key + ".tres")
		for uniform_name: String in _colour_names(material):
			var value: Variant = material.get_shader_parameter(uniform_name)
			assert_true(value is Color, "%s states its %s in its own file" % [key, uniform_name])
			if value is Color:
				assert_lt(
					(value as Color).v,
					GROUND_LIMIT,
					"%s %s is not too bright" % [key, uniform_name]
				)


func test_the_environment_tints_every_material_from_the_theme() -> void:
	var theme := MapTheme.new()
	theme.ground_tint = Color(0.9, 1.0, 0.8)
	theme.surface_tint = Color(1.0, 0.7, 0.6)
	var node: MapEnvironment = (load(ENVIRONMENT_SCENE) as PackedScene).instantiate()
	node.theme = theme
	add_child_autofree(node)
	for key: String in MapEnvironment.GROUND_KEYS:
		var ground: ShaderMaterial = _material(MapEnvironment.GROUND_FOLDER + key + ".tres")
		assert_eq(ground.get_shader_parameter(TINT), theme.ground_tint, "%s ground tint" % key)
	for key: String in MapEnvironment.SURFACE_KEYS:
		var wall: ShaderMaterial = _material(MapEnvironment.SURFACE_FOLDER + key + ".tres")
		assert_eq(wall.get_shader_parameter(TINT), theme.surface_tint, "%s wall tint" % key)
	# The next map may have a plain theme: the tint must not stick.
	node.theme = MapTheme.new()
	var grass: ShaderMaterial = _material(MapEnvironment.GROUND_FOLDER + "grass.tres")
	assert_eq(grass.get_shader_parameter(TINT), Color.WHITE, "a plain theme clears the tint")
