class_name AudioDirector
extends Node
## Plays every sound in a match by listening to MatchEvents. No gameplay script plays a sound
## itself.

const HIT: AudioStream = preload("res://assets/audio/hit.ogg")
const TAGGED: AudioStream = preload("res://assets/audio/eliminate.ogg")
const TICK: AudioStream = preload("res://assets/audio/weapon_switch.ogg")
const FOOTSTEP: AudioStream = preload("res://assets/audio/footstep.ogg")
const JUMP: AudioStream = preload("res://assets/audio/jump.ogg")
const LAND: AudioStream = preload("res://assets/audio/land.ogg")
const SHOT_PITCH_WOBBLE := 0.06
const STEP_LENGTH := 2.2

var _ctx: MatchContext
var _pool: SoundPool
var _rng := RandomNumberGenerator.new()
var _countdown_left: float = -1.0
var _last_tick: int = -1
var _step_distance: float = 0.0
var _was_on_floor: bool = true


func setup(ctx: MatchContext, _match: Match) -> void:
	_ctx = ctx
	_pool = SoundPool.new()
	_pool.name = "SoundPool"
	add_child(_pool)
	_ctx.events.shot_fired.connect(_on_shot_fired)
	_ctx.events.combatant_tagged.connect(_on_tagged)
	_ctx.events.combatant_poofed.connect(_on_poofed)
	_ctx.events.combatant_back_in.connect(_on_back_in)
	_ctx.events.countdown_started.connect(_on_countdown_started)
	_ctx.events.announcement.connect(_on_announcement)
	_ctx.events.match_over.connect(_on_match_over)
	var me: Combatant = _ctx.local_combatant()
	if me != null:
		me.weapon_mount.weapon_changed.connect(_on_local_weapon_changed)
		me.weapon_mount.reload_started.connect(_on_local_reload)


func _process(delta: float) -> void:
	if _ctx == null:
		return
	_tick_countdown(delta)
	_tick_footsteps(delta)


func _on_shot_fired(
	_shooter: int, weapon_key: StringName, origin: Vector3, _dirs: PackedVector3Array
) -> void:
	var def: WeaponDef = _ctx.catalog.weapon(weapon_key)
	var pitch: float = def.shot_pitch + _rng.randf_range(-SHOT_PITCH_WOBBLE, SHOT_PITCH_WOBBLE)
	_pool.play_at(def.shot_sound, origin, pitch, -4.0)


func _on_tagged(victim_id: int, shooter_id: int, position: Vector3) -> void:
	_pool.play_at(HIT, position, _rng.randf_range(0.9, 1.1))
	if victim_id == _ctx.local_id:
		_pool.play_flat(TAGGED, 0.85)
	elif shooter_id == _ctx.local_id:
		_pool.play_flat(HIT, 1.6, -3.0)


## A tagged body vanishing: a soft thump with a breath of air over it. There are only
## eight recordings in the game, so it is two of them slowed down and sped up.
func _on_poofed(_id: int, position: Vector3, _color: Color) -> void:
	_pool.play_at(LAND, position, 0.55, -1.0)
	_pool.play_at(JUMP, position, 1.8, -5.0)


func _on_back_in(id: int, _position: Vector3) -> void:
	if id == _ctx.local_id:
		_pool.play_flat(TICK, 1.5)


func _on_countdown_started(seconds: float) -> void:
	_countdown_left = seconds
	_last_tick = -1


func _on_announcement(_key: StringName) -> void:
	_pool.play_flat(TICK, 0.7, -2.0)


func _on_match_over(result: int) -> void:
	var won: bool = result == _ctx.local_team() and _ctx.local_id >= 0
	_pool.play_flat(TAGGED, 1.3 if won else 0.6)


func _on_local_weapon_changed(_def: WeaponDef) -> void:
	_pool.play_flat(TICK, 1.0, -6.0)


func _on_local_reload(_duration: float) -> void:
	_pool.play_flat(TICK, 0.8, -8.0)


func _tick_countdown(delta: float) -> void:
	if _countdown_left < 0.0:
		return
	_countdown_left -= delta
	var whole: int = ceili(_countdown_left)
	if whole == _last_tick:
		return
	_last_tick = whole
	if whole > 0:
		_pool.play_flat(TICK, 1.2)
	else:
		_pool.play_flat(TICK, 1.8)
		_countdown_left = -1.0


func _tick_footsteps(delta: float) -> void:
	var me: Combatant = _ctx.local_combatant()
	if me == null or not me.is_in_play():
		return
	var on_floor: bool = me.is_on_floor()
	if on_floor and not _was_on_floor:
		_pool.play_flat(LAND, 1.0, -8.0)
	elif not on_floor and _was_on_floor and me.velocity.y > 1.0:
		_pool.play_flat(JUMP, 1.0, -10.0)
	_was_on_floor = on_floor
	if not on_floor:
		return
	_step_distance += me.mover.horizontal_speed() * delta
	if _step_distance >= STEP_LENGTH:
		_step_distance = 0.0
		_pool.play_flat(
			FOOTSTEP, _rng.randf_range(0.92, 1.08), -14.0 if me.mover.is_crouching else -9.0
		)
