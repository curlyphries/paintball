class_name BotPercept
extends RefCounted
## What one bot knows about its enemies right now. BotPerception fills it in.
## States read it. States never cast rays themselves.

## Which point on the target had a clear line of sight.
enum Part { CHEST, HIGH, LOW }

const NOBODY := -1
## Sight points above the enemy's feet, in metres. How tall a body is, not a setting.
const HIGH_POINT := 1.5
const HIGH_POINT_CROUCHED := 0.9
const LOW_POINT := 0.3

## Enemies that have been in view for longer than the bot's reaction time.
var visible_enemies: Array[Combatant] = []
## The spotted enemy to deal with first, or null.
var best_target: Combatant
var target_part: Part = Part.CHEST
## Where the bot last saw an enemy. Kept for the profile's memory_seconds.
var has_last_known: bool = false
var last_known_position: Vector3 = Vector3.ZERO
var last_known_age: float = 0.0
## Where a shot or a teammate's callout came from.
var has_heard: bool = false
var heard_position: Vector3 = Vector3.ZERO
var heard_age: float = 0.0
## A paintball passed close by a moment ago.
var under_fire: bool = false
## Where that paintball was fired from.
var threat_position: Vector3 = Vector3.ZERO
## Who fired it, or NOBODY once the bot has forgotten about it. BotPerception checks
## its line of sight to this one before anybody else.
var threat_id: int = NOBODY


## Where on a body a sight point is. BotAim shoots at the same spot the eyes found.
static func part_position(enemy: Combatant, part: Part) -> Vector3:
	match part:
		Part.HIGH:
			var high: float = HIGH_POINT_CROUCHED if enemy.mover.is_crouching else HIGH_POINT
			return enemy.global_position + Vector3.UP * high
		Part.LOW:
			return enemy.global_position + Vector3.UP * LOW_POINT
	return enemy.chest_position()


func sees_target() -> bool:
	return is_instance_valid(best_target) and best_target.is_in_play()


## True if the bot has somewhere to go and look.
func has_lead() -> bool:
	return has_last_known or has_heard


## The freshest place worth checking. Seeing beats hearing.
func lead_position() -> Vector3:
	if has_last_known:
		return last_known_position
	return heard_position


func set_heard(position: Vector3) -> void:
	has_heard = true
	heard_position = position
	heard_age = 0.0


func set_last_known(position: Vector3) -> void:
	has_last_known = true
	last_known_position = position
	last_known_age = 0.0


## Drops the leads, for when the bot went to look and found nothing.
func forget() -> void:
	has_last_known = false
	has_heard = false
	last_known_age = 0.0
	heard_age = 0.0


func clear() -> void:
	visible_enemies.clear()
	best_target = null
	target_part = Part.CHEST
	under_fire = false
	threat_id = NOBODY
	forget()
