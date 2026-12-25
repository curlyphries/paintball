class_name OverwatchRole
extends DefenderRole
## A defender that wants high ground. With none free it defends from a low post like
## anyone else, and tries for the high ground again each time it moves post or comes
## back in.

var _any_post: bool = false
## True while the post it holds is a high-ground one.
var _on_high_ground: bool = false


func label() -> String:
	return "Overwatch"


func release(bb: BotBlackboard) -> void:
	super.release(bb)
	_on_high_ground = false


func _accepts(point: DefendPoint) -> bool:
	return _any_post or point.high_ground


func _claim_marked(bb: BotBlackboard) -> bool:
	_any_post = false
	if super._claim_marked(bb):
		_on_high_ground = true
		return true
	if _on_high_ground and _marked_index >= 0:
		# Already on high ground and no other high post to go to: stay put.
		return false
	# No high ground to be had. Hold a low post, and move between low posts the way a
	# defender does, so each move is another try for the high ground.
	_any_post = true
	if super._claim_marked(bb):
		_on_high_ground = false
		return true
	return false
