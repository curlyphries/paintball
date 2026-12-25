class_name BotProfile
extends Resource
## One difficulty level. Ranges are rolled once per bot so a squad isn't clones.

@export var key: StringName = &"normal"
@export var display_name: String = "Normal"
## One line for the Play screen saying what this difficulty feels like.
@export_multiline var description: String = ""

@export_group("Aim")
@export var accuracy_min: float = 0.45
@export var accuracy_max: float = 0.65
## Fraction of the target's velocity the bot aims ahead by.
@export var lead_factor: float = 0.55
## Multiplies the marker's fire interval. Higher shoots slower.
@export var fire_interval_mult: float = 1.25
## Radians of aim error (one standard deviation) for a bot whose rolled accuracy is zero.
## A bot's own error is this times (1 - accuracy).
@export var aim_error: float = 0.35
## Radians a second the marker swings round at most. Scaled a little by accuracy.
@export var turn_rate: float = 6.5
## Fast markers are fired in bursts this many seconds long...
@export var burst_seconds_min: float = 0.4
@export var burst_seconds_max: float = 0.9
## ...with a breath this many seconds long between them.
@export var burst_pause_min: float = 2.2
@export var burst_pause_max: float = 4.0
## A ball that would pass more than this many metres wide of the body is not fired. The
## bot waits as long as if it had fired it, so this changes how much paint flies past
## you, not how often you get tagged. Small makes a tidy shot. A big number (1000) fires
## every ball, wide or not: more near misses to warn you somebody is shooting.
@export var wasted_ball_margin: float = 0.6

@export_group("Senses")
@export var reaction_min: float = 0.55
@export var reaction_max: float = 0.95
@export var sight_range: float = 40.0
@export var engage_range: float = 32.0
@export var vision_cone_deg: float = 160.0
@export var hearing_range: float = 18.0
## Seconds a bot remembers where it last saw someone.
@export var memory_seconds: float = 4.0
## Seconds before teammates learn about an enemy this bot spotted.
@export var callout_delay: float = 0.5

@export_group("Tactics")
## Seconds a bot shoots from the open before it looks for cover to pop in and out of.
@export var exposed_seconds_min: float = 0.9
@export var exposed_seconds_max: float = 2.0
## Seconds a bot stays tucked behind cover before it steps back out to look. Short
## makes a bot that pops out again and again. Long makes one you can wait out.
@export var hide_seconds_min: float = 1.5
@export var hide_seconds_max: float = 2.5
## Seconds a team goes with enemies in play and nobody to shoot at before it stops
## waiting for them and goes hunting.
@export var hunt_quiet_seconds: float = 12.0
## A bot leaves its job to close with an enemy it can see up to this many times its
## shooting range away. Further off it carries on and lets them come to it. Low makes
## bots that walk past you at a distance. High makes bots that come and find you.
@export var chase_notice_factor: float = 2.5
## How many bots at a time drop what they are doing to go and help a teammate who has
## found somebody. One keeps a single shot from pulling a crowd. Two finds fights sooner.
@export var helpers: int = 2
## A bot steps back out of cover and the enemy has gone to ground. This is the chance
## (0 to 1) that it goes after them. Otherwise it gets on with its job and the fight
## peters out. 0 makes bots that never come round your cover after you.
@export_range(0.0, 1.0) var push_chance: float = 0.6
## Whether every bot goes looking for you once a round is 40% through its clock, fight
## or no fight. On makes rounds end with a tag and not with the clock. Off leaves bots at
## their jobs until things have gone quiet (hunt_quiet_seconds), which is gentler.
@export var hunts_late_in_round: bool = true


func roll_accuracy(rng: RandomNumberGenerator) -> float:
	return rng.randf_range(accuracy_min, accuracy_max)


func roll_reaction(rng: RandomNumberGenerator) -> float:
	return rng.randf_range(reaction_min, reaction_max)
