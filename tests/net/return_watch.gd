extends RefCounted
## Counts, for the online test, where each tagged body came back as this machine saw it:
## on one of its own base's spawn spots, or somewhere else on the map. The host picks
## which on the room screen, and every machine has to see the same thing. It also counts
## any body that covered ground while it was out, which nobody should: a tagged body is
## gone where it was tagged and turns up at its new place.

## A return this close to one of its team's base spawn spots came back at its base. A
## crowded spot moves a body a step to the side, so this is a little more than a step.
const SPOT_METRES := 2.5
## A body that came this far on foot while it was out was moving when it should be gone.
const MOVED_METRES := 3.0
## Further than this in one frame is a body being put somewhere, not a step.
const STEP_METRES := 1.5

## Returns that landed on the returner's own base, and everywhere else.
var at_base: int = 0
var elsewhere: int = 0
## The same two counts for this machine's own player.
var own_at_base: int = 0
var own_elsewhere: int = 0
## Bodies that covered ground while they were out. Should stay at zero.
var moved: int = 0
## The shortest hop from where this machine's own player was tagged to where it came
## back, in metres. -1 until it has come back once.
var own_shortest_hop: float = -1.0

var _ctx: MatchContext
## Bodies that are out right now: where each was tagged, where it was last seen, and how
## far it has come on foot.
var _tagged_at: Dictionary[int, Vector3] = {}
var _last: Dictionary[int, Vector3] = {}
var _metres: Dictionary[int, float] = {}


## Host: picks "Come back at your base" on the room screen's own row, the way a player
## would. False when the row is not there to pick.
static func pick_base_on_room_screen(lobby: Node) -> bool:
	var wanted: String = LobbyChoices.TAGGED_WORDS[MatchOptions.WhenTagged.AT_BASE]
	for child: Node in lobby.get_node("Margin/Panel/Column/Room/HostOptions").get_children():
		var row: MenuOptionRow = child as MenuOptionRow
		if row.title() != LobbyChoices.TITLES[LobbyChoices.TAGGED]:
			continue
		if not row.is_visible_in_tree():
			return false
		if row.value_text() != wanted:
			row.step(1)
		print("[net] host picked '%s' on the room screen" % row.value_text())
		return row.value_text() == wanted
	return false


## Start counting for a new match.
func watch(ctx: MatchContext) -> void:
	_ctx = ctx
	at_base = 0
	elsewhere = 0
	own_at_base = 0
	own_elsewhere = 0
	moved = 0
	own_shortest_hop = -1.0
	_tagged_at.clear()
	_last.clear()
	_metres.clear()
	ctx.events.combatant_tagged.connect(_on_tagged)
	ctx.events.combatant_back_in.connect(_on_back_in)


## Call every frame of the match.
func note() -> void:
	for id: int in _last:
		var body: Combatant = _ctx.combatants.find(id)
		if body == null:
			continue
		var step: float = _last[id].distance_to(body.global_position)
		if step <= STEP_METRES:
			_metres[id] += step
		_last[id] = body.global_position


## Where this match brings tagged bodies back (0 somewhere new, 1 at their base), and
## how many came back where.
func summary() -> String:
	var choice: int = LobbyRoom.tagged_number(_ctx.options.when_tagged)
	return (
		(
			"back_choice=%d back_base=%d back_elsewhere=%d own_base=%d own_elsewhere=%d"
			% [choice, at_base, elsewhere, own_at_base, own_elsewhere]
		)
		+ " own_hop=%.1f moved_while_out=%d" % [own_shortest_hop, moved]
	)


func _on_tagged(victim_id: int, _shooter_id: int, _position: Vector3) -> void:
	var body: Combatant = _ctx.combatants.find(victim_id)
	if body != null:
		_tagged_at[victim_id] = body.global_position
		_last[victim_id] = body.global_position
		_metres[victim_id] = 0.0


func _on_back_in(id: int, position: Vector3) -> void:
	if not _last.has(id):
		return
	if _metres[id] >= MOVED_METRES:
		moved += 1
	var home: bool = _is_on_own_base(id, position)
	if home:
		at_base += 1
	else:
		elsewhere += 1
	if id == _ctx.local_id:
		own_at_base += int(home)
		own_elsewhere += int(not home)
		var hop: float = _tagged_at[id].distance_to(position)
		own_shortest_hop = hop if own_shortest_hop < 0.0 else minf(own_shortest_hop, hop)
	_tagged_at.erase(id)
	_last.erase(id)
	_metres.erase(id)


func _is_on_own_base(id: int, position: Vector3) -> bool:
	var team_id: int = _ctx.roster.team_of(id)
	if not _ctx.map.has_base(team_id):
		return false
	for spot: Transform3D in _ctx.map.base_spawns(team_id):
		if spot.origin.distance_to(position) <= SPOT_METRES:
			return true
	return false
