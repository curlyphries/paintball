class_name HudModalGate
extends RefCounted
## Tracks which full-screen menus are open, so play input stays blocked and the
## mouse stays free until the last one closes.

var _ctx: MatchContext
var _open: Dictionary[StringName, bool] = {}


func _init(ctx: MatchContext) -> void:
	_ctx = ctx


func open(reason: StringName) -> void:
	_open[reason] = true
	_ctx.block_input(reason, true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Hands play back. The mouse is captured again only if somebody here is playing.
func close(reason: StringName) -> void:
	if not _open.has(reason):
		return
	_open.erase(reason)
	_ctx.block_input(reason, false)
	if _open.is_empty() and _local_human_is_playing():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func is_open(reason: StringName) -> bool:
	return _open.has(reason)


func any_open() -> bool:
	return not _open.is_empty()


## Unblocks everything without touching the mouse. For when the match is being left.
func release_all() -> void:
	for reason: StringName in _open.keys():
		_ctx.block_input(reason, false)
	_open.clear()


func _local_human_is_playing() -> bool:
	if _ctx.phase == MatchStage.Phase.MATCH_OVER:
		return false
	return _ctx.local_combatant() != null and not _ctx.roster.is_bot(_ctx.local_id)
