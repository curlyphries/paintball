class_name MapTheme
extends Resource
## The mood of a map: its sky, sun, shade and haze, and a tint for its floors and walls. A
## map picks one of the files in assets/themes/ on its MapEnvironment node.
##
## Brightness rule: floors stay below about 0.55 so paint splats are easy to see.

@export var theme_name: String = "industrial"

@export_group("Shared materials")
## Multiplied into every ground material in assets/materials/ground/. White changes nothing.
@export var ground_tint: Color = Color(1.0, 1.0, 1.0)
## Multiplied into every wall material in assets/materials/surface/. White changes nothing.
@export var surface_tint: Color = Color(1.0, 1.0, 1.0)

@export_group("Sky")
@export var sky_top: Color = Color(0.20, 0.30, 0.50)
@export var sky_horizon: Color = Color(0.55, 0.50, 0.40)
@export var ground_horizon: Color = Color(0.40, 0.35, 0.30)
@export var ground_bottom: Color = Color(0.20, 0.18, 0.15)
## How much of the sky is cloud. 0 is a clear sky, 1 is a solid grey lid.
@export_range(0.0, 1.0, 0.01) var cloud_cover: float = 0.35
## The sunlit side of a cloud.
@export var cloud_color: Color = Color(1.0, 1.0, 1.0)
## The side of a cloud turned away from the sun.
@export var cloud_shade: Color = Color(0.62, 0.68, 0.80)
## How wide the soft glow around the sun is. 0 leaves only the disc.
@export_range(0.0, 2.0, 0.01) var sun_halo: float = 0.6
## Stars in the upper sky, for night themes. 0 is none.
@export_range(0.0, 1.0, 0.01) var star_amount: float = 0.0

@export_group("Sun")
@export var light_color: Color = Color(1.00, 0.95, 0.85)
## Sun plus shade should add up to about 1 on flat ground, so a colour in full sun comes
## out the way it was picked. A sun of 0.8 to 1.0 with shade of 0.4 to 0.6 does that.
@export var light_energy: float = 0.8
## How high the sun is: 90 is straight overhead, 10 is nearly setting.
@export_range(5.0, 90.0, 0.5) var sun_height_degrees: float = 45.0
## Which way the sun is turned around the map. It decides which way shadows fall.
@export_range(-180.0, 180.0, 0.5) var sun_turn_degrees: float = 30.0
## How dark shadows are. 1 is full, lower lets more of the lit colour through.
@export_range(0.0, 1.0, 0.01) var shadow_strength: float = 1.0

@export_group("Shade")
## The colour of light in the shade. A little blue reads as open sky, purple as night.
@export var ambient_color: Color = Color(0.62, 0.64, 0.70)
@export var ambient_energy: float = 0.4
## How much of the shade colour is taken from the sky itself, so faces that look up are
## lit by the sky and faces that look down by the ground. 0 is one flat colour.
@export_range(0.0, 1.0, 0.01) var ambient_sky_mix: float = 0.5

@export_group("Haze")
@export var fog_color: Color = Color(0.55, 0.50, 0.40)
## Haze starts this many metres from the camera, so things close by stay clean and bright.
@export var fog_begin_metres: float = 30.0
## Haze is at full strength this many metres away. Set it to 0 to use `fog_density`.
@export var fog_end_metres: float = 0.0
## How much of the haze colour covers things at `fog_end_metres` and beyond.
@export_range(0.0, 1.0, 0.01) var fog_strength: float = 0.7
## The older kind of haze, which starts at the camera and thickens all the way out. Only
## used when `fog_end_metres` is 0. 0.002 is light, 0.008 is thick, 0 is none.
@export var fog_density: float = 0.002
## How much the haze covers the sky near the horizon. 0 leaves the sky alone.
@export_range(0.0, 1.0, 0.01) var fog_sky: float = 0.25

@export_group("Picture")
## Overall brightness, sky included. 1 is neutral. To brighten only what the sun lights,
## raise the sun's energy and leave this alone.
@export_range(0.4, 2.5, 0.01) var exposure: float = 1.0
## Colour strength. 1 is neutral, above 1 is more vivid.
@export_range(0.5, 1.6, 0.01) var saturation: float = 1.1
## Difference between light and dark. 1 is neutral.
@export_range(0.7, 1.4, 0.01) var contrast: float = 1.05
## How strongly very bright things bleed light around them, at Medium and High graphics.
## 0 turns it off for this theme.
@export_range(0.0, 1.5, 0.01) var glow_strength: float = 0.35
