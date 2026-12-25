class_name TeamNoise
extends RefCounted
## One burst of enemy shots a team heard. One bot at most goes to look.

var position: Vector3 = Vector3.ZERO
## Where the newest shot of the burst came from.
var latest_origin: Vector3 = Vector3.ZERO
var heard_at: float = 0.0
## The nearest bot that heard it so far.
var best_bot_id: int = -1
var best_distance: float = INF
## The bot that took the job, or -1 while it is still open.
var investigator_id: int = -1
