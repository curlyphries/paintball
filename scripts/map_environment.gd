@tool
class_name MapEnvironment
extends Node3D
## The sky, sun, shade and haze of a map. Instance `_environment.tscn` at the top of a map
## and pick a MapTheme. The Graphics level from Settings decides shadows and glow.

const GROUND_FOLDER := "res://assets/materials/ground/"
const SURFACE_FOLDER := "res://assets/materials/surface/"
## The shared materials a theme tints. Maps use them by path, so the keys never change.
const GROUND_KEYS: PackedStringArray = [
	"grass", "dirt", "asphalt", "concrete", "pavement", "wood_planks", "carnival"
]
const SURFACE_KEYS: PackedStringArray = [
	"brick",
	"plaster",
	"wood",
	"metal",
	"painted_red",
	"painted_blue",
	"painted_yellow",
	"painted_white",
	"hay",
	"canvas_red",
	"canvas_blue",
]
const TINT_PARAMETER: StringName = &"tint"
const BLOB_SHADOWS_SCRIPT := "res://scripts/map_blob_shadows.gd"
## How much of the sun's colour shows in the haze when you look toward it.
const FOG_SUN_SCATTER := 0.12

@export var theme: MapTheme:
	set(value):
		theme = value
		_apply_theme()

## Used only when no theme is set, for a one-off map.
@export_group("Manual Overrides")
@export var override_sky_top: Color = Color(0.20, 0.30, 0.50)
@export var override_sky_horizon: Color = Color(0.55, 0.50, 0.40)
@export var override_ground_color: Color = Color(0.40, 0.35, 0.30)
@export var override_light_color: Color = Color(1.00, 0.95, 0.85)
@export var override_light_energy: float = 0.8
@export var override_fog_color: Color = Color(0.55, 0.50, 0.40)
@export var override_fog_density: float = 0.002

## 0 Low, 1 Medium, 2 High. Read from the saved Graphics setting when the map loads.
var graphics_level: int = MapGraphics.HIGH

var _blob_shadows: Node3D
## The shared materials, held so they stay loaded. Anything that asks for one later (a prop
## dropped into the map, say) then gets the copy that already has this map's tint.
var _tinted: Array[ShaderMaterial] = []

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun: DirectionalLight3D = $Sun


func _ready() -> void:
	if not Engine.is_editor_hint():
		graphics_level = int(GraphicsPrefs.level())
		add_to_group(GraphicsPrefs.LISTENER_GROUP)
		_blob_shadows = Node3D.new()
		_blob_shadows.name = "BlobShadows"
		_blob_shadows.set_script(load(BLOB_SHADOWS_SCRIPT))
		add_child(_blob_shadows)
	_apply_theme()


## Switches shadows, glow and edge smoothing to a Graphics level, now. The Settings screen
## calls this on every map on screen when the player picks a level.
func apply_graphics_level(level: int) -> void:
	graphics_level = MapGraphics.clamp_level(level)
	if not is_inside_tree() or world_env == null or sun == null:
		return
	var look: MapTheme = active_theme()
	MapGraphics.apply_to_sun(sun, graphics_level, look)
	if world_env.environment != null:
		MapGraphics.apply_to_environment(world_env.environment, graphics_level, look.glow_strength)
	MapGraphics.apply_to_viewport(get_viewport(), graphics_level)
	if _blob_shadows != null:
		# Soft round shadows stand in for real ones, never on top of them.
		_blob_shadows.call(&"set_active", not MapGraphics.has_shadows(graphics_level))


## The theme in use: the map's own, or one made from the manual overrides.
func active_theme() -> MapTheme:
	if theme != null:
		return theme
	var manual := MapTheme.new()
	manual.theme_name = "manual"
	manual.sky_top = override_sky_top
	manual.sky_horizon = override_sky_horizon
	manual.ground_horizon = override_ground_color
	manual.ground_bottom = override_ground_color.darkened(0.4)
	manual.light_color = override_light_color
	manual.light_energy = override_light_energy
	manual.fog_color = override_fog_color
	manual.fog_density = override_fog_density
	return manual


func _apply_theme() -> void:
	if not is_inside_tree() or world_env == null or sun == null:
		# In the editor the child nodes may not be ready yet.
		return
	var look: MapTheme = active_theme()
	_apply_sun(look)
	var environment: Environment = world_env.environment
	if environment != null:
		_apply_sky(environment, look)
		_apply_shade(environment, look)
		_apply_haze(environment, look)
		_apply_picture(environment, look)
	_tinted.clear()
	_tint_materials(GROUND_FOLDER, GROUND_KEYS, look.ground_tint)
	_tint_materials(SURFACE_FOLDER, SURFACE_KEYS, look.surface_tint)
	apply_graphics_level(graphics_level)


func _apply_sun(look: MapTheme) -> void:
	# MapGraphics sets the colour and energy: the right numbers depend on the Graphics level.
	sun.rotation_degrees = Vector3(-look.sun_height_degrees, look.sun_turn_degrees, 0.0)


func _apply_sky(environment: Environment, look: MapTheme) -> void:
	if environment.sky == null:
		return
	var sky: ShaderMaterial = environment.sky.sky_material as ShaderMaterial
	if sky == null:
		return
	sky.set_shader_parameter(&"top_color", look.sky_top)
	sky.set_shader_parameter(&"horizon_color", look.sky_horizon)
	sky.set_shader_parameter(&"ground_horizon_color", look.ground_horizon)
	sky.set_shader_parameter(&"ground_bottom_color", look.ground_bottom)
	sky.set_shader_parameter(&"cloud_color", look.cloud_color)
	sky.set_shader_parameter(&"cloud_shade", look.cloud_shade)
	sky.set_shader_parameter(&"cloud_cover", look.cloud_cover)
	sky.set_shader_parameter(&"sun_halo", look.sun_halo)
	sky.set_shader_parameter(&"star_amount", look.star_amount)


func _apply_shade(environment: Environment, look: MapTheme) -> void:
	var from_sky: bool = look.ambient_sky_mix > 0.0 and environment.sky != null
	environment.ambient_light_source = (
		Environment.AMBIENT_SOURCE_SKY if from_sky else Environment.AMBIENT_SOURCE_COLOR
	)
	environment.ambient_light_color = look.ambient_color
	environment.ambient_light_energy = look.ambient_energy
	environment.ambient_light_sky_contribution = look.ambient_sky_mix


func _apply_haze(environment: Environment, look: MapTheme) -> void:
	var by_distance: bool = look.fog_end_metres > 0.0
	environment.fog_enabled = by_distance or look.fog_density > 0.0
	environment.fog_mode = (
		Environment.FOG_MODE_DEPTH if by_distance else Environment.FOG_MODE_EXPONENTIAL
	)
	environment.fog_light_color = look.fog_color
	# In the by-distance mode the engine reads density as the most haze there can be.
	environment.fog_density = look.fog_strength if by_distance else look.fog_density
	environment.fog_depth_begin = look.fog_begin_metres
	environment.fog_depth_end = maxf(look.fog_end_metres, look.fog_begin_metres + 1.0)
	environment.fog_depth_curve = 1.0
	environment.fog_sky_affect = look.fog_sky
	environment.fog_sun_scatter = FOG_SUN_SCATTER


func _apply_picture(environment: Environment, look: MapTheme) -> void:
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure = look.exposure
	# Always on, even with nothing to adjust. In the browser renderer the picture goes
	# through a different, darker path when neither this nor glow is on, so a map would
	# change colour between Low and Medium graphics.
	environment.adjustment_enabled = true
	environment.adjustment_saturation = look.saturation
	environment.adjustment_contrast = look.contrast


## The shared materials are one object each, used by every box that has them, so setting
## the tint here reaches the whole map.
func _tint_materials(folder: String, keys: PackedStringArray, tint: Color) -> void:
	for key: String in keys:
		var path: String = folder + key + ".tres"
		if not ResourceLoader.exists(path):
			continue
		var material: ShaderMaterial = load(path) as ShaderMaterial
		if material != null:
			material.set_shader_parameter(TINT_PARAMETER, tint)
			_tinted.append(material)
