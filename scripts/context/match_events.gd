class_name MatchEvents
extends Node
## Every signal about what happens in one match. HUD, audio, stats and net listen
## here so they never need to know about each other. Signals only: no state, no logic.

signal phase_changed(phase: MatchStage.Phase)
signal countdown_started(seconds: float)
signal round_started(round_number: int)
## result is a team id or ModeRules.TIE.
signal round_ended(result: int)
signal combatant_spawned(combatant: Combatant)
## One trigger pull. directions has one entry per paintball.
signal shot_fired(
	shooter_id: int, weapon_key: StringName, origin: Vector3, directions: PackedVector3Array
)
signal combatant_tagged(victim_id: int, shooter_id: int, position: Vector3)
## A tagged body vanished in a puff of paint, which every tagged body does.
## position is the middle of the puff and color is the tagger's paint.
signal combatant_poofed(id: int, position: Vector3, color: Color)
signal combatant_back_in(id: int, position: Vector3)
## The player driving this body pressed the button that says "put me back in now".
signal return_requested(id: int)
## A combatant picked a different main marker for its next life.
signal loadout_chosen(id: int)
signal score_changed
signal clock_tick(seconds_left: int)
## Short keys such as &"one_minute_left", &"lead_change", &"match_point".
signal announcement(key: StringName)
## result is a team id or ModeRules.TIE.
signal match_over(result: int)
## The player needs the pause menu without having pressed its button: the browser took
## the mouse back, or the window lost focus.
signal pause_requested
## A one-line message for the player, such as "Controller connected".
signal toast(text: String)
