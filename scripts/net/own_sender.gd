class_name OwnSender
extends RefCounted
## Sends what this machine owns as it happens: its own player's state, shots, tags and
## returns go straight out, and its bots' go into the next bots message.

var _ctx: MatchContext
var _outbox: NetOutbox
var _host_bots: HostBots


func setup(ctx: MatchContext, outbox: NetOutbox, host_bots: HostBots) -> void:
	_ctx = ctx
	_outbox = outbox
	_host_bots = host_bots
	ctx.events.shot_fired.connect(_on_shot_fired)
	ctx.events.combatant_tagged.connect(_on_tagged)
	ctx.events.combatant_back_in.connect(_on_back_in)


## Where this machine's own player is, ten times a second. It can be lost, so it is the
## first thing held back when this machine is close to the relay's cap.
func send_state() -> void:
	var body: Combatant = _ctx.local_combatant()
	if body == null or not body.is_locally_owned or _ctx.roster.is_bot(body.id):
		return
	var out: bool = body.status == Combatant.Status.OUT
	var bits: int = NetProtocol.flags(body.mover.is_crouching, body.mover.is_sprinting, out)
	var held: WeaponDef = body.weapon_mount.current
	_outbox.send(
		NetProtocol.state(
			body.id,
			body.global_position,
			body.rotation.y,
			body.intent.look_pitch,
			bits,
			held.key if held != null else &""
		),
		false
	)


## Host: every bot's state and what the bots did since the last one, in one message.
func flush_bots() -> void:
	var message: Dictionary = _host_bots.build()
	if not message.is_empty():
		_outbox.send(message)


func _on_shot_fired(
	shooter_id: int, weapon_key: StringName, origin: Vector3, directions: PackedVector3Array
) -> void:
	var shooter: Combatant = _ctx.combatants.find(shooter_id)
	# Only the owner sends. A shot applied from the network must not go back out.
	if shooter == null or not shooter.is_locally_owned:
		return
	if _ctx.roster.is_bot(shooter_id):
		_host_bots.note_shot(shooter_id, weapon_key, origin, directions)
	else:
		_outbox.send(NetProtocol.shoot(shooter_id, weapon_key, origin, directions), false)


func _on_tagged(victim_id: int, shooter_id: int, position: Vector3) -> void:
	var victim: Combatant = _ctx.combatants.find(victim_id)
	if victim == null or not victim.is_locally_owned:
		return
	# The marker the paintball came from goes too, so every machine is told the same of the tag.
	var marker_key: StringName = _ctx.tags.tag_marker
	if _ctx.roster.is_bot(victim_id):
		_host_bots.note_tag(victim_id, shooter_id, position, marker_key)
	else:
		_outbox.send(NetProtocol.tagged(victim_id, shooter_id, position, marker_key))


func _on_back_in(id: int, position: Vector3) -> void:
	var combatant: Combatant = _ctx.combatants.find(id)
	if combatant == null or not combatant.is_locally_owned:
		return
	if _ctx.roster.is_bot(id):
		_host_bots.note_back_in(id, position, combatant.rotation.y)
	else:
		_outbox.send(NetProtocol.back_in(id, position, combatant.rotation.y))
