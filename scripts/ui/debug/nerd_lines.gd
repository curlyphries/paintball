class_name NerdLines
extends RefCounted
## Words the lines of the nerd stats panel: one short line for each group of numbers.

## Metres at which a marker's drop is quoted, so two markers can be compared.
const DROP_AT_METRES := 30.0


static func frames(frames_per_second: float) -> String:
	return (
		"%d fps · %.1f ms a frame"
		% [roundi(frames_per_second), NerdMeter.frame_ms(frames_per_second)]
	)


## ping_msec below 0 means the relay has not been timed yet.
static func network(ping_msec: int, sent_per_second: int, heard_per_second: int) -> String:
	var ping: String = "Ping %d ms" % ping_msec if ping_msec >= 0 else "Ping ..."
	return "%s · %d msgs/s out · %d in" % [ping, sent_per_second, heard_per_second]


static func speed(metres_per_second: float) -> String:
	return "Speed %.1f m/s" % metres_per_second


## accuracy below 0 means no shots were fired lately, so there is nothing to say about it.
static func shooting(shots_per_second: float, accuracy: float, seconds: float) -> String:
	var hits: String = "%d%% hit" % roundi(accuracy) if accuracy >= 0.0 else "no shots"
	return "Shots %.1f/s · %s (last %d s)" % [shots_per_second, hits, roundi(seconds)]


static func paintballs(in_the_air: int) -> String:
	return "Paintballs in the air %d" % in_the_air


static func position(at: Vector3) -> String:
	return "Position %.1f, %.1f, %.1f" % [at.x, at.y, at.z]


## The marker in hand: how fast its paintball leaves, how far it flies true and how far
## it has dropped by DROP_AT_METRES (or by the end of its reach, if that is nearer).
static func marker(def: WeaponDef) -> String:
	if def == null:
		return "No marker in hand"
	var metres: float = minf(DROP_AT_METRES, def.range_metres)
	var drop: float = Ballistics.drop_at(def, metres)
	return (
		"%s: %d m/s · reach %d m · drops %.1f m at %d m"
		% [
			def.display_name,
			roundi(def.muzzle_speed),
			roundi(def.range_metres),
			drop,
			roundi(metres),
		]
	)


## How long a frame's work took, and how many things it drew.
static func budget(logic_ms: float, physics_ms: float, draw_calls: int) -> String:
	return "Logic %.1f ms · physics %.1f ms · %d draws" % [logic_ms, physics_ms, draw_calls]


static func crowd(splats: int, bodies: int) -> String:
	return "Paint marks %d · players %d" % [splats, bodies]
