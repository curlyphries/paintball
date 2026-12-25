class_name TeamSighting
extends RefCounted
## One enemy a bot has called out to its team.

var position: Vector3 = Vector3.ZERO
var reporter_id: int = -1
## The teammate going to help, so the whole team doesn't pile in.
var responder_id: int = -1
var seen_at: float = 0.0
## Team time at which teammates get to know about it.
var reveal_at: float = 0.0
