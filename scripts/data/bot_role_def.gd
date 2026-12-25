class_name BotRoleDef
extends Resource
## Settings for one bot job. The behaviour lives in scripts/brains/bot/roles/.

enum Kind { DEFENDER, ROAMER, FLANKER, OVERWATCH }

@export var key: StringName = &"roamer"
@export var display_name: String = "Roamer"
@export var kind: Kind = Kind.ROAMER
@export var preferred_weapon: StringName = &"rifle"
## Sprint between objectives instead of walking.
@export var sprint_to_objective: bool = false
## How far from its objective the bot will chase an enemy, in metres.
@export var chase_distance: float = 25.0
## Seconds to pause at each stop on a route or post.
@export var hold_seconds: float = 1.0
## Crouch when it reaches its post.
@export var crouch_at_post: bool = false
## A bot that holds a post moves to another one after this many seconds, so it isn't a statue.
@export var post_rotate_min_seconds: float = 20.0
@export var post_rotate_max_seconds: float = 30.0
