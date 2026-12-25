class_name MapGraphics
extends RefCounted
## Turns a Graphics level (0 Low, 1 Medium, 2 High) into shadow, glow and edge-smoothing
## settings on a map's sun, environment and viewport.
##
## It also keeps a map the same brightness at every level. The browser renderer draws a
## sun that casts shadows in a second pass and adds it to the picture after the colours
## have been made screen-ready, which comes out a lot brighter than the same sun with
## shadows off. sun_light() turns the sun down by the right amount when shadows are on.

const LOW := 0
const MEDIUM := 1
const HIGH := 2

## Everything below has one value per level, in the order Low, Medium, High.
const SHADOWS: Array[bool] = [false, true, true]
const GLOW: Array[bool] = [false, true, true]
## How many slices the sun's shadow is cut into by distance. More slices keep near
## shadows sharp on a big map.
const SHADOW_SPLITS: Array[DirectionalLight3D.ShadowMode] = [
	DirectionalLight3D.SHADOW_ORTHOGONAL,
	DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
	DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
]
## Shadows stop this many metres from the camera.
const SHADOW_DISTANCE: Array[float] = [0.0, 70.0, 110.0]
## Pixels along one side of the picture the shadows are drawn into.
const SHADOW_MAP_SIZE: Array[int] = [1024, 2048, 4096]
const SHADOW_SOFTNESS: Array[RenderingServer.ShadowQuality] = [
	RenderingServer.SHADOW_QUALITY_HARD,
	RenderingServer.SHADOW_QUALITY_SOFT_LOW,
	RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
]
## Edge smoothing that redraws each edge several times. Only High has it: it is the one
## thing here that a weak graphics chip really feels. (The cheaper kind that smooths the
## finished picture does nothing in the browser renderer, so there is no in-between.)
const EDGE_SMOOTHING: Array[Viewport.MSAA] = [
	Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_4X
]

## Settings that stop shadows speckling a lit wall without floating away from what casts
## them. Found by looking at a sunlit wall and a standing body.
## Medium's shadow picture is coarser, so it needs more of both.
const SHADOW_BIAS: Array[float] = [0.1, 0.2, 0.1]
const SHADOW_NORMAL_BIAS: Array[float] = [2.0, 3.0, 2.0]
## Where the first slice ends, as a share of the shadow distance. Medium has only two
## slices, so its near one is made bigger to keep shadows crisp around the player.
const FIRST_SLICE: Array[float] = [0.1, 0.25, 0.1]
const SHADOW_FADE_START := 0.85
## The sun is drawn as a slightly wide light so shadow edges soften with distance.
const SHADOW_BLUR := 1.0
## Glow only picks up things brighter than plain white: lit signs, pads and the sun.
const GLOW_THRESHOLD := 1.0
const GLOW_BLOOM := 0.0
## A middling surface colour, used to work out how much brighter the second pass makes
## the sun. The answer changes little between dark and light surfaces.
const TYPICAL_SURFACE := 0.4


static func clamp_level(level: int) -> int:
	return clampi(level, LOW, HIGH)


static func has_shadows(level: int) -> bool:
	return SHADOWS[clamp_level(level)]


## The sun's light for a level, as a colour whose brightness is the energy: flat ground
## in full sun then comes out as bright, and as warm or cool, as the theme asks for.
## With shadows off that is the theme's own colour times its own energy.
static func sun_light(level: int, look: MapTheme) -> Color:
	var colour: Color = look.light_color.srgb_to_linear()
	var asked := Vector3(colour.r, colour.g, colour.b) * look.light_energy
	if not has_shadows(level):
		return Color(asked.x, asked.y, asked.z)
	var lift: float = maxf(sin(deg_to_rad(look.sun_height_degrees)), 0.05)
	var shade_colour: Color = look.ambient_color.srgb_to_linear()
	var shade := Vector3(shade_colour.r, shade_colour.g, shade_colour.b) * look.ambient_energy
	return Color(
		_second_pass(asked.x * lift, shade.x) / lift,
		_second_pass(asked.y * lift, shade.y) / lift,
		_second_pass(asked.z * lift, shade.z) / lift
	)


## Sets the sun's brightness and shadows for a level and a theme.
static func apply_to_sun(sun: DirectionalLight3D, level: int, look: MapTheme) -> void:
	var at: int = clamp_level(level)
	var light: Color = sun_light(at, look)
	var energy: float = maxf(maxf(light.r, light.g), maxf(light.b, 0.0001))
	sun.light_energy = energy
	sun.light_color = Color(light.r / energy, light.g / energy, light.b / energy).linear_to_srgb()
	sun.shadow_enabled = SHADOWS[at]
	sun.directional_shadow_mode = SHADOW_SPLITS[at]
	sun.directional_shadow_max_distance = maxf(SHADOW_DISTANCE[at], 1.0)
	sun.directional_shadow_fade_start = SHADOW_FADE_START
	sun.directional_shadow_blend_splits = at == HIGH
	sun.directional_shadow_split_1 = FIRST_SLICE[at]
	sun.shadow_bias = SHADOW_BIAS[at]
	sun.shadow_normal_bias = SHADOW_NORMAL_BIAS[at]
	sun.shadow_blur = SHADOW_BLUR
	sun.shadow_opacity = clampf(look.shadow_strength, 0.0, 1.0)
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_MAP_SIZE[at], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(SHADOW_SOFTNESS[at])


## Turns glow on or off for a level. `strength` is the theme's glow, 0 for none.
static func apply_to_environment(environment: Environment, level: int, strength: float) -> void:
	var at: int = clamp_level(level)
	environment.glow_enabled = GLOW[at] and strength > 0.0
	environment.glow_intensity = strength
	environment.glow_bloom = GLOW_BLOOM
	environment.glow_hdr_threshold = GLOW_THRESHOLD
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN


## Smooths jagged edges on the viewport the map is drawn in.
static func apply_to_viewport(viewport: Viewport, level: int) -> void:
	if viewport != null:
		viewport.msaa_3d = EDGE_SMOOTHING[clamp_level(level)]


## How much sun the second pass must add, for one colour channel, so that a surface lit
## by `sun` and `shade` together shows as bright as if the two had simply been added.
static func _second_pass(sun: float, shade: float) -> float:
	# What the screen should show for both, less what the shade alone already put there.
	var wanted: float = _screen_ready(TYPICAL_SURFACE * (shade + sun))
	var already: float = _screen_ready(TYPICAL_SURFACE * shade)
	return _from_screen(maxf(wanted - already, 0.0)) / TYPICAL_SURFACE


## The engine's own formula for making a brightness screen-ready (sRGB), and its reverse.
static func _screen_ready(light: float) -> float:
	return maxf(1.055 * pow(maxf(light, 0.0), 1.0 / 2.4) - 0.055, 0.0)


static func _from_screen(shown: float) -> float:
	return pow((maxf(shown, 0.0) + 0.055) / 1.055, 2.4)
