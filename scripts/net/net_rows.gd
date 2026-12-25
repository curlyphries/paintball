class_name NetRows
extends RefCounted
## Packs numbers for the wire: rounded positions and directions, and the rows of a bots
## message (one short list per bot, shot, tag or return). NetUnpack reads them back.


## Where one bot is: the same fields a player's state carries.
static func bot_row(id: int, position: Vector3, yaw: float, pitch: float, flag_bits: int) -> Array:
	var row: Array = [id]
	row.append_array(point(position))
	var head: float = snappedf(clampf(pitch, -NetProtocol.MAX_PITCH, NetProtocol.MAX_PITCH), 0.001)
	row.append_array([snappedf(yaw, 0.001), head, flag_bits])
	return row


static func shot_row(
	id: int, weapon_key: StringName, origin: Vector3, directions: PackedVector3Array
) -> Array:
	var row: Array = [id, String(weapon_key)]
	row.append_array(point(origin))
	row.append(flat_directions(directions))
	return row


## marker_key is the marker the tag came from, or an empty name for none.
static func tag_row(
	victim_id: int, shooter_id: int, position: Vector3, marker_key: StringName = &""
) -> Array:
	var row: Array = [victim_id, shooter_id]
	row.append_array(point(position))
	row.append(String(marker_key))
	return row


static func back_in_row(id: int, position: Vector3, yaw: float) -> Array:
	var row: Array = [id]
	row.append_array(point(position))
	row.append(snappedf(yaw, 0.001))
	return row


## A position as three numbers rounded to the millimetre.
static func point(position: Vector3) -> Array:
	return [snappedf(position.x, 0.001), snappedf(position.y, 0.001), snappedf(position.z, 0.001)]


## Unit vectors packed flat as x, y, z, x, y, z.
static func flat_directions(directions: PackedVector3Array) -> Array:
	var flat: Array = []
	for direction: Vector3 in directions:
		flat.append(snappedf(direction.x, 0.0001))
		flat.append(snappedf(direction.y, 0.0001))
		flat.append(snappedf(direction.z, 0.0001))
	return flat
