extends TagAuthority
## Test helper for the HUD walk: a tag authority that lets no paintball take the walk's own
## player out. In free-for-all everybody on the map is after them, and a walk whose player is
## tagged half way is checking some other state than the one it set up. The tags the walk
## makes itself (apply_tag) still land.

var safe_id: int = -1


func report_hit(
	victim: Combatant,
	shooter_id: int,
	position: Vector3,
	marker_key: StringName = &"",
	metres: float = UNKNOWN_METRES
) -> bool:
	if victim != null and victim.id == safe_id:
		return false
	return super.report_hit(victim, shooter_id, position, marker_key, metres)
