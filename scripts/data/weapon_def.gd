class_name WeaponDef
extends Resource
## Tunable numbers for one paintball marker. One .tres per marker in data/weapons/.

@export var key: StringName = &"pistol"
## Its own name, such as "Hornet". Every marker has a different one.
@export var display_name: String = "Pistol"
## The kind of marker it is in a word or three, such as "Fast and light". Shown with the name.
@export var class_word: String = ""

@export_group("Firing")
## Seconds between trigger pulls.
@export var fire_interval: float = 0.4
@export var magazine: int = 12
@export var reload_time: float = 1.5
## Metres per second as the paintball leaves the barrel.
@export var muzzle_speed: float = 40.0
## Paintballs per trigger pull (a shotgun fires several).
@export var pellets: int = 1
## Half-angle of the random cone, in radians.
@export var spread: float = 0.01

@export_group("Flight")
## Metres per second squared the paintball falls by. A heavy ball lobs in an arc you have
## to aim above the target for. A light one flies nearly flat.
@export var drop: float = 3.0
## The share of its speed the paintball loses to the air each second. 0 never slows down.
@export var drag: float = 0.0

@export_group("Reach")
## Metres a paintball flies true. Past this it runs out of puff and dives at the ground.
@export var range_metres: float = 40.0

@export_group("Feel")
## Camera pitch kick per shot, in radians.
@export var recoil_kick: float = 0.014
## Field of view while aiming. 0 means this marker has no zoom.
@export var zoom_fov: float = 0.0
## Shows a scope ring over the screen while aiming.
@export var scope: bool = false
## Multiplies how fast the body moves with this marker in its hands. Light markers run faster.
@export var move_scale: float = 1.0
## How big this marker's paint marks are next to a normal one.
@export var splat_scale: float = 1.0
## How wide its paintball is drawn next to a normal one.
@export var ball_scale: float = 1.0
## Paint colour when the match uses weapon colours instead of team colours.
@export var paint_color: Color = Color.YELLOW

@export_group("Loadout")
## The backup marker everybody carries. Every other marker is picked as a main one.
@export var sidearm: bool = false
## One line for its card: what this marker is good at.
@export var blurb: String = ""
## Small picture for its card. Empty means the card shows the name alone.
@export var icon: Texture2D

@export_group("Bots")
## Bots try to fight from inside this distance band, in metres.
@export var good_range_min: float = 4.0
@export var good_range_max: float = 25.0

@export_group("Presentation")
@export var shot_sound: AudioStream
## Playback speed for the shot sound, so two markers can share a recording and still sound
## different.
@export var shot_pitch: float = 1.0
## The marker in the hand. Empty means the hand is drawn empty.
@export var model: PackedScene
## How far the model is stretched each way: across, up and along the barrel.
@export var model_scale: Vector3 = Vector3.ONE


func has_zoom() -> bool:
	return zoom_fov > 0.0
