class_name WeaponMount
extends Node3D
## Holds a loadout of markers and handles ammo, cooldown, reload and firing.
## It never creates a paintball itself. It emits fired and the match does the rest.

signal fired(def: WeaponDef, origin: Vector3, directions: PackedVector3Array)
signal ammo_changed(current: int, magazine: int)
signal weapon_changed(def: WeaponDef)
signal reload_started(duration: float)
signal reload_finished

## Seconds before a freshly drawn marker can fire.
const SWAP_SECONDS := 0.25

## Multiplies the fire interval. Bots shoot a little slower than the marker allows.
var fire_interval_mult: float = 1.0
var current: WeaponDef
## The tip of the marker the body is seen holding. The model sets it. It is only for
## pictures: paintballs are drawn leaving from here, but they are worked out from the eye.
var muzzle: Node3D

var _loadout: Array[WeaponDef] = []
var _ammo: Dictionary[StringName, int] = {}
var _cooldown: float = 0.0
var _reload_left: float = 0.0


func set_loadout(defs: Array[WeaponDef], start_key: StringName) -> void:
	_loadout = defs.duplicate()
	_ammo.clear()
	for def: WeaponDef in _loadout:
		_ammo[def.key] = def.magazine
	current = null
	equip(start_key)
	if current == null and not _loadout.is_empty():
		equip(_loadout[0].key)


## The markers carried, in slot order: slot 0 is the main one.
func loadout() -> Array[WeaponDef]:
	return _loadout


## The key of the marker in a slot, or an empty name if the slot is empty.
func slot_key(slot: int) -> StringName:
	return _loadout[slot].key if slot >= 0 and slot < _loadout.size() else &""


## The carried marker with this key, or null.
func find(key: StringName) -> WeaponDef:
	for def: WeaponDef in _loadout:
		if def.key == key:
			return def
	return null


## True if these are exactly the markers already carried, in the same slots.
func holds(defs: Array[WeaponDef]) -> bool:
	if defs.size() != _loadout.size():
		return false
	for index: int in defs.size():
		if defs[index] != _loadout[index]:
			return false
	return true


## Takes one more marker into the loadout, with a full magazine, unless it is carried
## already. For bodies whose marker is decided on another machine.
func adopt(def: WeaponDef) -> void:
	if find(def.key) == null:
		_loadout.append(def)
		_ammo[def.key] = def.magazine


func equip(key: StringName) -> void:
	for def: WeaponDef in _loadout:
		if def.key == key:
			if def == current:
				return
			var swapping: bool = current != null
			current = def
			_reload_left = 0.0
			# Swapping takes a moment and never shortens the wait from the last shot.
			if swapping:
				_cooldown = maxf(_cooldown, SWAP_SECONDS)
			weapon_changed.emit(current)
			ammo_changed.emit(ammo(), current.magazine)
			return


func cycle(step_by: int) -> void:
	if _loadout.is_empty() or current == null:
		return
	var index: int = _loadout.find(current)
	equip(_loadout[posmod(index + step_by, _loadout.size())].key)


func tick(delta: float) -> void:
	# The wait may end part-way through a frame, which leaves it a little below zero. A
	# shot fired this frame keeps that leftover, so a marker held down fires at exactly
	# its rate, not rounded up to whole frames. A leftover nobody used is dropped.
	_cooldown = _cooldown - delta if _cooldown > 0.0 else 0.0
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_finish_reload()


## Where a shot should be seen to come from.
func muzzle_position() -> Vector3:
	if is_instance_valid(muzzle) and muzzle.is_inside_tree():
		return muzzle.global_position
	return global_position


func ammo() -> int:
	return 0 if current == null else _ammo.get(current.key, 0)


func is_reloading() -> bool:
	return _reload_left > 0.0


func can_fire() -> bool:
	return current != null and _cooldown <= 0.0 and not is_reloading() and ammo() > 0


## Fires if the marker is ready. Returns true if a shot went out.
func try_fire(origin: Vector3, direction: Vector3, rng: RandomNumberGenerator) -> bool:
	if current == null:
		return false
	if _cooldown <= 0.0 and not is_reloading() and ammo() <= 0:
		start_reload()
		return false
	if not can_fire():
		return false
	_cooldown += current.fire_interval * fire_interval_mult
	_ammo[current.key] = ammo() - 1
	ammo_changed.emit(ammo(), current.magazine)
	fired.emit(current, origin, _spread_directions(direction.normalized(), rng))
	if ammo() <= 0:
		start_reload()
	return true


func start_reload() -> void:
	if current == null or is_reloading() or ammo() == current.magazine:
		return
	_reload_left = current.reload_time
	reload_started.emit(current.reload_time)


func refill_all() -> void:
	for def: WeaponDef in _loadout:
		_ammo[def.key] = def.magazine
	_reload_left = 0.0
	_cooldown = 0.0
	if current != null:
		ammo_changed.emit(ammo(), current.magazine)


func _finish_reload() -> void:
	_reload_left = 0.0
	_ammo[current.key] = current.magazine
	ammo_changed.emit(ammo(), current.magazine)
	reload_finished.emit()


func _spread_directions(aim: Vector3, rng: RandomNumberGenerator) -> PackedVector3Array:
	var result := PackedVector3Array()
	# Rotate around the aim direction's own axes so the cone is even whichever way you face.
	var reference: Vector3 = Vector3.UP if absf(aim.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var aim_basis := Basis.looking_at(aim, reference)
	for i: int in current.pellets:
		var shot: Vector3 = aim
		if current.spread > 0.0:
			shot = shot.rotated(aim_basis.y, rng.randf_range(-current.spread, current.spread))
			shot = shot.rotated(aim_basis.x, rng.randf_range(-current.spread, current.spread))
		result.append(shot.normalized())
	return result
