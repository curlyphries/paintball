class_name HostRoles
extends RefCounted
## Changes who runs what during a match: a new host takes the bots over, an old host
## gives them up, and a player who leaves or goes quiet has their body handed to a bot.

const WENT_QUIET := "%s has gone quiet. A bot is covering for them."
const CAME_BACK := "%s is back."

var _ctx: MatchContext
var _match: Match
var _host_bots: HostBots


func _init(ctx: MatchContext, p_match: Match, host_bots: HostBots) -> void:
	_ctx = ctx
	_match = p_match
	_host_bots = host_bots


## True while the relay still lists this player in the room.
func is_in_room(player_id: int) -> bool:
	for entry: Variant in NetworkManager.players:
		if entry is Dictionary and int((entry as Dictionary).get("id", -1)) == player_id:
			return true
	return false


## This machine is the host now. A new host inherits where every body stands and who is
## out, the score, the clock, the phase and the round, all as this machine last saw them.
## What starts fresh: each bot's thinking (target, memory, post, rolled accuracy), the
## wait of any bot that is out, and whatever the old host's bots did in its last tick.
## start_if_waiting: the match scene has finished loading here, so if the old host went
## before the first round, this machine starts it. False while still loading, because
## Match starts the flow itself at the end of loading.
func promote(start_if_waiting: bool) -> void:
	_host_bots.clear()
	_take_the_clock()
	_match.promote_to_host()
	if start_if_waiting:
		_start_if_never_started()
	_ctx.events.toast.emit("The host dropped out. You are hosting now.")


## Another machine was made host while this one was away (a tab left in the background).
## Give the bots and the match flow back and follow like everyone else.
func demote() -> void:
	_host_bots.clear()
	_match.demote_to_client()
	_ctx.events.toast.emit("You lost the connection for a moment. Someone else is hosting now.")


## A player left the room, walked out of the match or went quiet. Their body stays and a
## bot takes it. Pass WENT_QUIET for somebody who may come back, so the others are told.
func hand_to_bot(player_id: int, why: String = "") -> void:
	if player_id == _ctx.local_id:
		return
	if not _ctx.roster.has_member(player_id) or _ctx.roster.is_bot(player_id):
		return
	_ctx.roster.set_bot(player_id, true)
	var combatant: Combatant = _ctx.combatants.find(player_id)
	if combatant == null or not _ctx.is_host:
		# Followers keep the body on its NetBrain. The host's bots message moves it now.
		return
	var slot: int = _team_slot(combatant)
	var role: BotRoleDef = _ctx.catalog.bot_role(_ctx.rules.role_for_slot(slot))
	combatant.is_locally_owned = true
	combatant.mover.speed_scale = Spawner.BOT_SPEED_SCALE
	combatant.mover.can_slide = false
	LoadoutSetup.offer(_ctx, player_id, slot)
	combatant.weapon_mount.set_loadout(_ctx.loadouts.defs_for(player_id), role.preferred_weapon)
	combatant.set_brain(BrainFactory.create(_ctx, combatant, slot))
	_match.comebacks.adopt(combatant)
	if why != "":
		_ctx.events.toast.emit(why % combatant.display_name)


## A bot was covering for a player who is back. They get their body again, where it stands.
func hand_back(player_id: int) -> void:
	if not _ctx.roster.is_bot(player_id) or not NetOwnership.is_person(_ctx.roster, player_id):
		return
	_ctx.roster.set_bot(player_id, false)
	var combatant: Combatant = _ctx.combatants.find(player_id)
	if combatant == null or not _ctx.is_host:
		return
	combatant.is_locally_owned = false
	combatant.mover.speed_scale = 1.0
	combatant.mover.can_slide = true
	_ctx.loadouts.forget(player_id)
	combatant.set_brain(BrainFactory.create(_ctx, combatant, _team_slot(combatant)))
	# Only this one body's wait stops being ours. Everyone else's carries on untouched.
	_match.comebacks.release(player_id)
	_ctx.events.toast.emit(CAME_BACK % combatant.display_name)


## A follower hears from the host whose bodies bots are running right now, and marks its
## own roster to match. That is how it learns of a player who went quiet or came back,
## and of one who left while this machine wasn't listening.
func follow_bot_run(ids: Array[int]) -> void:
	if _ctx.is_host:
		return
	for id: int in _ctx.roster.all_members():
		if id != _ctx.local_id and NetOwnership.is_person(_ctx.roster, id):
			# Somebody who is no longer in the room can't be playing, whatever a snapshot
			# sent a moment before they left says.
			_ctx.roster.set_bot(id, ids.has(id) or not is_in_room(id))


## The connection to the room is gone. Every other player's body goes to a bot and this
## machine runs the rest of the match by itself.
func play_on_alone(start_if_waiting: bool) -> void:
	if not _ctx.is_host:
		for id: int in _ctx.roster.all_members():
			if id != _ctx.local_id:
				_ctx.roster.set_bot(id, true)
		_host_bots.clear()
		_take_the_clock()
		_match.promote_to_host()
		if start_if_waiting:
			_start_if_never_started()
	else:
		for id: int in _ctx.roster.all_members():
			hand_to_bot(id)
	_ctx.events.toast.emit("Lost the connection to the room. Playing on with bots.")


## A follower's clock can run out while it waits to be told the result. The mode's rules
## only hear about the clock on the machine that decides, so a machine that starts
## deciding after its clock ran out has to tell them itself.
func _take_the_clock() -> void:
	if _ctx.is_playing() and _ctx.clock.limited and _ctx.clock.has_expired():
		_ctx.rules.on_clock_expired()


func _start_if_never_started() -> void:
	if _ctx.phase == MatchStage.Phase.WAITING and _match.flow.round_number == 0:
		_match.flow.start()


## The body's place in its team, counted the way the spawner counted it.
func _team_slot(combatant: Combatant) -> int:
	return maxi(_ctx.roster.members(combatant.team_id).find(combatant.id), 0)
