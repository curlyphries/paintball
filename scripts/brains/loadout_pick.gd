class_name LoadoutPick
extends RefCounted
## Reads the marker buttons while the local player is waiting to come in, and turns them
## into a pick of main marker for the next life.


## slot_actions are the number-key actions, first slot first. allow_step is false while the
## step buttons are busy with something else, such as moving between teammates.
static func read(
	ctx: MatchContext, id: int, slot_actions: Array[StringName], allow_step: bool
) -> void:
	if not ctx.loadouts.has_choices(id):
		return
	for slot: int in slot_actions.size():
		if Input.is_action_just_pressed(slot_actions[slot]):
			ctx.loadouts.choose(id, slot)
	if not allow_step:
		return
	if Input.is_action_just_pressed(&"next_weapon"):
		ctx.loadouts.step(id, 1)
	elif Input.is_action_just_pressed(&"prev_weapon"):
		ctx.loadouts.step(id, -1)
