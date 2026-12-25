extends GutTest
## The Graphics setting: what Low, Medium and High turn on, that the choice is saved and
## read back, that a map on screen changes at once, and that round shadows under bodies
## only ever stand in for real ones.

const ENVIRONMENT_SCENE := "res://scenes/maps/_environment.tscn"
const THEME_PATH := "res://assets/themes/sunlit.tres"
const CLOSE := 0.001

var _path: String = ""


func before_each() -> void:
	_path = "user://test_look_graphics_%d_%d.cfg" % [Time.get_ticks_usec(), randi() % 100000]


func after_each() -> void:
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))


func _environment(level: int) -> MapEnvironment:
	var node: MapEnvironment = (load(ENVIRONMENT_SCENE) as PackedScene).instantiate()
	node.theme = load(THEME_PATH) as MapTheme
	add_child_autofree(node)
	node.apply_graphics_level(level)
	return node


func _blobs(node: MapEnvironment) -> MapBlobShadows:
	return node.get_node("BlobShadows") as MapBlobShadows


func _body() -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.add_to_group(MapBlobShadows.BODY_GROUP)
	add_child_autofree(body)
	return body


func test_nothing_saved_gives_the_default_for_this_kind_of_device() -> void:
	var expected: GraphicsPrefs.Level = (
		GraphicsPrefs.Level.MEDIUM if OS.has_feature("web") else GraphicsPrefs.Level.HIGH
	)
	assert_eq(GraphicsPrefs.default_level(), expected)
	assert_eq(GraphicsPrefs.level(_path), expected, "no file yet")


func test_a_saved_level_is_read_back() -> void:
	for picked: GraphicsPrefs.Level in [
		GraphicsPrefs.Level.LOW, GraphicsPrefs.Level.MEDIUM, GraphicsPrefs.Level.HIGH
	]:
		assert_eq(GraphicsPrefs.save_level(picked, _path), OK)
		assert_eq(GraphicsPrefs.level(_path), picked)


func test_a_file_with_nonsense_in_it_gives_the_default() -> void:
	var file := ConfigFile.new()
	file.set_value(GraphicsPrefs.SECTION, GraphicsPrefs.KEY, "ultra")
	file.save(_path)
	assert_eq(GraphicsPrefs.level(_path), GraphicsPrefs.default_level())
	file.set_value(GraphicsPrefs.SECTION, GraphicsPrefs.KEY, 7)
	file.save(_path)
	assert_eq(GraphicsPrefs.level(_path), GraphicsPrefs.default_level())


func test_low_turns_shadows_and_glow_off() -> void:
	var node: MapEnvironment = _environment(MapGraphics.LOW)
	assert_false(node.sun.shadow_enabled, "no sun shadows on Low")
	assert_false(node.world_env.environment.glow_enabled, "no glow on Low")
	assert_eq(get_viewport().msaa_3d, Viewport.MSAA_DISABLED, "no edge smoothing on Low")


func test_medium_has_shadows_and_glow() -> void:
	var node: MapEnvironment = _environment(MapGraphics.MEDIUM)
	assert_true(node.sun.shadow_enabled)
	assert_true(node.world_env.environment.glow_enabled)
	assert_eq(node.sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)


func test_high_uses_the_best_shadow_settings() -> void:
	var medium: MapEnvironment = _environment(MapGraphics.MEDIUM)
	var medium_reach: float = medium.sun.directional_shadow_max_distance
	var high: MapEnvironment = _environment(MapGraphics.HIGH)
	assert_true(high.sun.shadow_enabled)
	assert_eq(high.sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	assert_gt(high.sun.directional_shadow_max_distance, medium_reach, "shadows reach further")
	assert_true(high.sun.directional_shadow_blend_splits)
	assert_gt(
		MapGraphics.SHADOW_MAP_SIZE[MapGraphics.HIGH],
		MapGraphics.SHADOW_MAP_SIZE[MapGraphics.MEDIUM]
	)
	assert_eq(get_viewport().msaa_3d, Viewport.MSAA_4X)


func test_a_theme_with_no_glow_stays_dark_at_every_level() -> void:
	var theme := MapTheme.new()
	theme.glow_strength = 0.0
	var node: MapEnvironment = _environment(MapGraphics.HIGH)
	node.theme = theme
	assert_false(node.world_env.environment.glow_enabled)


## The browser renderer adds a shadow-casting sun in a way that comes out much brighter.
## The sun is turned down to match, so a map is as bright on High as on Low.
func test_the_sun_is_turned_down_when_it_casts_shadows() -> void:
	var theme: MapTheme = load(THEME_PATH) as MapTheme
	var plain: Color = MapGraphics.sun_light(MapGraphics.LOW, theme)
	var shadowed: Color = MapGraphics.sun_light(MapGraphics.HIGH, theme)
	assert_almost_eq(plain.r, theme.light_color.srgb_to_linear().r * theme.light_energy, CLOSE)
	assert_lt(shadowed.get_luminance(), plain.get_luminance() * 0.6, "much less energy is needed")
	assert_gt(shadowed.get_luminance(), 0.0)
	var low: MapEnvironment = _environment(MapGraphics.LOW)
	assert_almost_eq(low.sun.light_energy, theme.light_energy, 0.01, "Low uses the theme's number")
	var high: MapEnvironment = _environment(MapGraphics.HIGH)
	assert_lt(high.sun.light_energy, theme.light_energy * 0.6)


func test_an_out_of_range_level_is_pulled_back_in() -> void:
	assert_eq(MapGraphics.clamp_level(-3), MapGraphics.LOW)
	assert_eq(MapGraphics.clamp_level(9), MapGraphics.HIGH)


func test_a_map_on_screen_changes_when_a_level_is_announced() -> void:
	var node: MapEnvironment = _environment(MapGraphics.HIGH)
	assert_true(node.is_in_group(GraphicsPrefs.LISTENER_GROUP), "the map listens for the setting")
	GraphicsPrefs.announce(get_tree(), GraphicsPrefs.Level.LOW)
	assert_eq(node.graphics_level, MapGraphics.LOW)
	assert_false(node.sun.shadow_enabled, "shadows went off at once")
	GraphicsPrefs.announce(get_tree(), GraphicsPrefs.Level.HIGH)
	assert_true(node.sun.shadow_enabled, "and came back")


func test_the_graphics_tab_saves_the_pick_and_tells_the_map() -> void:
	var node: MapEnvironment = _environment(MapGraphics.HIGH)
	var page := SettingsGraphicsPage.new()
	page.prefs_path = _path
	add_child_autofree(page)
	page.refresh()
	assert_eq(page.tab_title(), "Graphics")
	var row: MenuOptionRow = page.first_stop() as MenuOptionRow
	assert_not_null(row, "the tab has one row to land on")
	assert_eq(row.choice_count(), 3, "Low, Medium and High")
	assert_true(
		row.value_text().ends_with("(default)"), "the default is marked: " + row.value_text()
	)
	row.select(int(GraphicsPrefs.Level.MEDIUM))
	row.step(-1)
	assert_eq(row.value_text().trim_suffix(" (default)"), "Low")
	assert_eq(page.level(), GraphicsPrefs.Level.LOW)
	assert_false(node.sun.shadow_enabled, "the map on screen switched to Low")
	page.save_now()
	assert_eq(GraphicsPrefs.level(_path), GraphicsPrefs.Level.LOW, "and it was written down")


func test_settings_has_a_graphics_tab() -> void:
	var menu: SettingsMenu = (
		(load("res://scenes/ui/menus/settings_menu.tscn") as PackedScene).instantiate()
	)
	add_child_autofree(menu)
	var found: bool = false
	for node: Node in menu.find_children("*", "VBoxContainer", true, false):
		found = found or node is SettingsGraphicsPage
	assert_true(found, "the Settings screen holds the Graphics tab")


func test_round_shadows_only_show_when_real_ones_are_off() -> void:
	var node: MapEnvironment = _environment(MapGraphics.HIGH)
	assert_false(_blobs(node).is_active(), "High has real shadows, so no round ones")
	node.apply_graphics_level(MapGraphics.MEDIUM)
	assert_false(_blobs(node).is_active(), "Medium too")
	node.apply_graphics_level(MapGraphics.LOW)
	assert_true(_blobs(node).is_active(), "Low has no real shadows, so bodies get round ones")
	assert_false(node.sun.shadow_enabled)
	node.apply_graphics_level(MapGraphics.HIGH)
	assert_false(_blobs(node).is_active(), "and they go away again: never both")


func test_every_body_gets_one_round_shadow_and_loses_it_when_it_leaves() -> void:
	var node: MapEnvironment = _environment(MapGraphics.LOW)
	var blobs: MapBlobShadows = _blobs(node)
	assert_eq(blobs.blob_count(), 0)
	var first: CharacterBody3D = _body()
	var second: CharacterBody3D = _body()
	assert_eq(blobs.blob_count(), 2, "one each")
	var bystander := Node3D.new()
	add_child_autofree(bystander)
	assert_eq(blobs.blob_count(), 2, "things that are not bodies get none")
	remove_child(first)
	assert_eq(blobs.blob_count(), 1, "a body that leaves takes its shadow with it")
	first.free()
	assert_true(is_instance_valid(second))


func test_a_round_shadow_lies_on_the_ground_under_its_body() -> void:
	var node: MapEnvironment = _environment(MapGraphics.LOW)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 1.0, 20.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	add_child_autofree(floor_body)
	var body: CharacterBody3D = _body()
	body.global_position = Vector3(2.0, 1.5, -3.0)
	await wait_physics_frames(3)
	var blob: MeshInstance3D = _blobs(node).get_child(0) as MeshInstance3D
	assert_true(blob.visible, "there is ground below, so the shadow shows")
	assert_almost_eq(blob.global_position.x, 2.0, 0.01)
	assert_almost_eq(blob.global_position.z, -3.0, 0.01)
	assert_almost_eq(blob.global_position.y, MapBlobShadows.LIFT, 0.01, "just above the ground")
	body.global_position = Vector3(200.0, 1.5, 0.0)
	await wait_physics_frames(3)
	assert_false(blob.visible, "no ground below, no shadow")
