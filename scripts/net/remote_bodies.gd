class_name RemoteBodies
extends RefCounted
## Puts what other machines say about their bodies onto this machine's copies: where
## they are, what they fired, who is out and who is back.

## A body that disagrees with its owner about being out for this long is put right.
## This only matters when a tagged or back_in message was lost, such as in a host change.
const MISMATCH_SECONDS := 1.0
## Don't measure how far off a bot is drawn just after it was placed somewhere new.
const SETTLE_MSEC := 600
## A return is believed once most of the mode's wait has passed since the tag, and
## never has to wait longer than this, however long that wait is.
const MIN_OUT_SECONDS := 2.4
## The share of the mode's wait that has to pass. Less than all of it, because a tag and
## the return after it do not take the same time to get here.
const WAIT_SHARE := 0.8
## Nothing heard from anybody for this long means this machine was asleep (a browser tab
## left in the background). Everything it missed then arrives in one lump: a tag and the
## return that followed it seconds later land together. For WOKE_GRACE_MSEC after waking,
## how soon a return came is not held against it.
const ASLEEP_MSEC := 1500
const WOKE_GRACE_MSEC := 1500

var gate := ShotGate.new()
## Why the last refused return was refused. For the tests.
var last_refusal: String = ""
## Milliseconds from a clock that only goes forward. The tests put their own clock here.
var clock: Callable = Time.get_ticks_msec

var _ctx: MatchContext
var _stats: NetStats
var _own := OwnBodySync.new()
var _mismatch_since: Dictionary[int, int] = {}
var _placed_at: Dictionary[int, int] = {}
var _tagged_at: Dictionary[int, int] = {}
## Bodies whose return was refused for landing somewhere their team is barred from. One
## stays out on this machine until its owner has it somewhere else.
var _barred_out: Dictionary[int, bool] = {}
var _heard_at: int = -1
var _woke_at: int = -1


func setup(ctx: MatchContext, stats: NetStats) -> void:
	_ctx = ctx
	_stats = stats
	_own.setup(ctx)
	_ctx.events.countdown_started.connect(_on_countdown_started)
	_ctx.events.combatant_tagged.connect(_on_tagged)


## One body's state. from_host is true for a row of the host's bots message and false
## for a player's own state message.
func apply_state(entry: Dictionary, from_host: bool) -> void:
	var id: int = entry["id"]
	var combatant: Combatant = _ctx.combatants.find(id)
	_note_heard()
	if combatant == null:
		return
	if from_host and id == _ctx.local_id:
		_own.follow_state(combatant, entry)
		return
	if combatant.is_locally_owned or _is_covered(id, from_host):
		return
	var net_brain := combatant.brain as NetBrain
	if net_brain == null:
		return
	var position: Vector3 = entry["position"]
	var out: bool = entry["out"]
	var now: int = clock.call()
	if from_host and _is_settled(combatant, out, now):
		_stats.note_bot_error(combatant.global_position.distance_to(position))
	net_brain.apply_state(position, entry["yaw"], entry["pitch"], entry["crouch"])
	_equip(combatant, entry.get("weapon", &""))
	_reconcile(combatant, out, position, entry["yaw"], now)


## A marker went off on another machine: fly the paintballs here too and let the bots hear it.
func apply_shot(entry: Dictionary, from_host: bool) -> void:
	var shooter: Combatant = _ctx.combatants.find(entry["id"])
	if shooter == null or shooter.is_locally_owned or not _ctx.is_playing():
		return
	if _is_covered(shooter.id, from_host):
		return
	var def: WeaponDef = _marker_of(shooter, entry["weapon"])
	var directions: PackedVector3Array = entry["directions"]
	var origin: Vector3 = entry["origin"]
	var now: float = float(clock.call()) / 1000.0
	if def == null or not gate.allows(shooter, def, origin, directions.size(), now):
		_stats.shots_refused += 1
		return
	_stats.shots_flown += 1
	_equip(shooter, def.key)
	# One trigger pull is one shot, the same as on the machine that fired it.
	_ctx.stats.record_shot_fired(shooter.id)
	_ctx.projectiles.fire(shooter.id, def, origin, directions)
	shooter.animator.play_fire()
	_ctx.events.shot_fired.emit(shooter.id, def.key, origin, directions)


## The owner of a body says it was tagged.
func apply_tag(entry: Dictionary, from_host: bool) -> void:
	var victim: Combatant = _ctx.combatants.find(entry["id"])
	_note_heard()
	# Once the round is decided nobody else goes out, whatever was still in the air.
	if victim == null or not _ctx.is_playing():
		return
	var own_covered: bool = from_host and victim.id == _ctx.local_id
	if not own_covered and (victim.is_locally_owned or _is_covered(victim.id, from_host)):
		return
	# A marker this game does not have is no marker at all: the tag stands, nothing rides on it.
	var marker_key: StringName = entry.get("marker", &"")
	if marker_key != &"" and _ctx.catalog.find_weapon(marker_key) == null:
		marker_key = &""
	_ctx.tags.apply_tag(victim.id, entry["by"], entry["position"], marker_key)


## The owner of a body says it is back in play.
func apply_back_in(entry: Dictionary, from_host: bool) -> void:
	var combatant: Combatant = _ctx.combatants.find(entry["id"])
	_note_heard()
	if combatant == null or not _ctx.is_playing():
		return
	if from_host and combatant.id == _ctx.local_id:
		_own.follow_back_in(combatant, entry)
		return
	if combatant.is_locally_owned or _is_covered(combatant.id, from_host):
		return
	if combatant.status != Combatant.Status.OUT:
		return
	var problem: String = _problem_with_return(combatant, entry["position"])
	if problem != "":
		_stats.returns_refused += 1
		last_refusal = problem
		return
	_stats.returns_believed += 1
	_place(combatant, entry["position"], entry["yaw"])


## Everything in one bots message, in the order it happened on the host.
func apply_bots(message: Dictionary) -> void:
	for entry: Dictionary in message["back_ins"]:
		apply_back_in(entry, true)
	for entry: Dictionary in message["shots"]:
		apply_shot(entry, true)
	for entry: Dictionary in message["tags"]:
		apply_tag(entry, true)
	for entry: Dictionary in message["bots"]:
		apply_state(entry, true)


## True when a player speaks for a body that a bot is covering for them. Until the host
## hands it back, only the host's word moves that body.
func _is_covered(id: int, from_host: bool) -> bool:
	return not from_host and _ctx.roster.is_bot(id)


func _place(combatant: Combatant, position: Vector3, yaw: float) -> void:
	_placed_at[combatant.id] = clock.call()
	combatant.put_in_play(position, yaw)
	# Tell the HUD and the sounds. MatchSync only sends this on for bodies this machine
	# owns, so a remote return is never echoed back out.
	_ctx.events.combatant_back_in.emit(combatant.id, position)


## Remote players change markers without firing. Show the one they are holding.
func _equip(combatant: Combatant, key: StringName) -> void:
	if key == &"":
		return
	var def: WeaponDef = _marker_of(combatant, key)
	if def != null and combatant.weapon_mount.current != def:
		combatant.weapon_mount.equip(key)


func _is_settled(combatant: Combatant, out: bool, now: int) -> bool:
	if out or not combatant.is_in_play() or not _ctx.is_playing():
		return false
	return now - _placed_at.get(combatant.id, 0) > SETTLE_MSEC


## How long a tagged body has to stay out in this match before a return is believed.
func _least_time_out() -> float:
	if _ctx.rules.respawn_policy() == ModeConfig.RespawnPolicy.NONE:
		return 0.0
	return minf(MIN_OUT_SECONDS, _ctx.config.respawn_seconds * WAIT_SHARE)


func _came_back_too_soon(combatant: Combatant, now: int) -> bool:
	if not _tagged_at.has(combatant.id):
		return false
	if _woke_at >= 0 and now - _woke_at < WOKE_GRACE_MSEC:
		# This machine has just woken and is reading what it missed all at once. The
		# times things arrive at say nothing about how far apart they happened.
		return false
	return now - _tagged_at[combatant.id] < int(_least_time_out() * 1000.0)


## Every word from another machine passes through here. A long silence before one means
## this machine was asleep, and has just woken.
func _note_heard() -> void:
	var now: int = clock.call()
	if _heard_at >= 0 and now - _heard_at > ASLEEP_MSEC:
		_woke_at = now
	_heard_at = now


## Why this machine does not believe a body is back in at a place, or "" if it does. Too
## soon after its tag is one reason. A place it could not have come back at is the other:
## one that is not on its own base in a match set to that, and otherwise one that is not
## among the map's places, or that its team is barred from.
func _problem_with_return(combatant: Combatant, position: Vector3) -> String:
	if _came_back_too_soon(combatant, clock.call()):
		return "sooner than anybody comes back"
	if _ctx.returns == null or not _bodies_come_back():
		return ""
	var problem: String = ""
	if _ctx.comes_back_at_base(combatant.team_id):
		problem = _ctx.returns.base_problem(combatant, position)
	else:
		problem = _ctx.returns.problem_with(combatant, position)
	if problem != "":
		_stats.returns_misplaced += 1
		if _ctx.returns.barred_problem(combatant, position) != "":
			_barred_out[combatant.id] = true
	return problem


func _bodies_come_back() -> bool:
	return _ctx.options != null and _ctx.rules.respawn_policy() != ModeConfig.RespawnPolicy.NONE


## True while a body whose return was refused for being somewhere barred is still there.
## Once it is anywhere else it is believed again, like any body a message was lost for.
func _is_still_barred(combatant: Combatant, position: Vector3) -> bool:
	if not _barred_out.has(combatant.id):
		return false
	if _ctx.returns != null and _ctx.returns.barred_problem(combatant, position) != "":
		return true
	_barred_out.erase(combatant.id)
	return false


## Owner and copy should agree about who is out. If they keep disagreeing, a message
## went missing, so follow the owner.
func _reconcile(combatant: Combatant, out: bool, position: Vector3, yaw: float, now: int) -> void:
	var here_out: bool = combatant.status == Combatant.Status.OUT
	var comparable: bool = _ctx.is_playing() and combatant.status != Combatant.Status.HOLD
	if not comparable or here_out == out:
		_mismatch_since.erase(combatant.id)
		return
	if not _mismatch_since.has(combatant.id):
		_mismatch_since[combatant.id] = now
		return
	if now - _mismatch_since[combatant.id] < int(MISMATCH_SECONDS * 1000.0):
		return
	if not out and (_came_back_too_soon(combatant, now) or _is_still_barred(combatant, position)):
		return
	_mismatch_since.erase(combatant.id)
	if out:
		# Nobody is named as the shooter, so no team scores twice for it.
		_ctx.tags.apply_tag(combatant.id, -1, combatant.chest_position())
	else:
		_place(combatant, position, yaw)


## The marker another machine says a body holds. If the body isn't carrying it, it is
## handed one. Null for a marker nobody has.
func _marker_of(combatant: Combatant, key: StringName) -> WeaponDef:
	var carried: WeaponDef = combatant.weapon_mount.find(key)
	if carried != null:
		return carried
	var def: WeaponDef = _ctx.catalog.find_weapon(key)
	if def != null:
		combatant.weapon_mount.adopt(def)
	return def


func _on_countdown_started(_seconds: float) -> void:
	var now: int = clock.call()
	_tagged_at.clear()
	_barred_out.clear()
	for combatant: Combatant in _ctx.combatants.all():
		_placed_at[combatant.id] = now


func _on_tagged(victim_id: int, _shooter_id: int, _position: Vector3) -> void:
	_tagged_at[victim_id] = clock.call()
	_barred_out.erase(victim_id)
