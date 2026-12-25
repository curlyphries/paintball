extends RefCounted
## Test helper: the in-play half of the HUD state walk. Checks the controls strip, the
## enemy-base arrow, the crosshair's target cue, the marker strip and the ammo panel.

const Probe: GDScript = preload("res://tests/ui/hud_probe.gd")
const SMALLEST_FONT := 14

var _probe: Probe
var _ctx: MatchContext
var _hud: MatchHud


func _init(probe: Probe, ctx: MatchContext, hud: MatchHud) -> void:
	_probe = probe
	_ctx = ctx
	_hud = hud


## Nothing the HUD is showing right now is too small to read at 720p.
func check_text_size(state: String) -> void:
	var smallest: int = _probe.smallest_font(_hud)
	_probe.check(smallest >= SMALLEST_FONT, "no text under 14 px (%s: %d)" % [state, smallest])


## A countdown panel made while the match is still getting ready must already be showing.
func first_frame_state() -> void:
	var phase: MatchStage.Phase = _ctx.phase
	_ctx.phase = MatchStage.Phase.WAITING
	var early := HudCountdown.new()
	_hud.add_child(early)
	early.setup(_ctx)
	_ctx.phase = phase
	var words: String = _probe.texts(early)
	var up: bool = early.visible and words.contains(_ctx.config.display_name)
	_probe.check(up, "the countdown card is up before the count starts")
	_hud.remove_child(early)
	early.free()


func countdown_card_state() -> void:
	var words: String = _probe.texts(_probe.node(_hud, "Countdown"))
	if _ctx.local_combatant() == null:
		_probe.check(not words.contains("Reload"), "no controls strip for somebody watching")
		return
	for needed: String in ["Move", "Look", "Shoot", "Aim", "Reload", "Switch marker", "Jump"]:
		_probe.check(words.contains(needed), "the countdown card names the %s control" % needed)
	_probe.check(words.contains("W A S D"), "the controls are named for the keyboard")
	await _probe.pad_tap(JOY_BUTTON_DPAD_LEFT)
	words = _probe.texts(_probe.node(_hud, "Countdown"))
	_probe.check(words.contains("Left stick"), "the controls change to the controller's names")
	await _probe.shot("1b_countdown_pad")
	await _probe.tap(KEY_F1)
	words = _probe.texts(_probe.node(_hud, "Countdown"))
	_probe.check(words.contains("W A S D"), "and back to the keyboard's: " + words)


## The first seconds of a round point at the enemy base. Free-for-all has none.
func enemy_arrow_state() -> void:
	var arrow: HudWaypoint = _probe.node(_hud, "Waypoint") as HudWaypoint
	var local: Combatant = _ctx.local_combatant()
	var wanted: bool = local != null and _ctx.config.is_team_mode()
	var pointing: bool = arrow.goal() == HudWaypoint.Goal.ENEMY_BASE
	_probe.check(pointing == wanted, "enemy-base arrow shows as the round opens (%s)" % wanted)
	if not wanted:
		return
	_probe.check(_probe.texts(arrow).contains("Enemy base"), "the arrow is labelled Enemy base")
	var expected: float = HudBearing.turn_to(local, _ctx.map.enemy_base_position(local.team_id))
	_probe.check(absf(angle_difference(arrow.turn(), expected)) < 0.05, "it points at the base")


func enemy_arrow_gone_state() -> void:
	var arrow: HudWaypoint = _probe.node(_hud, "Waypoint") as HudWaypoint
	var gone: bool = await _probe.until(
		func() -> bool: return arrow.goal() != HudWaypoint.Goal.ENEMY_BASE, 8.0
	)
	_probe.check(gone, "the enemy-base arrow goes away after the opening seconds")


## Stands an enemy, a wall and then a teammate in front of the crosshair.
func target_state() -> void:
	var local: Combatant = _ctx.local_combatant()
	var cross: HudCrosshair = _probe.node(_hud, "Crosshair") as HudCrosshair
	var enemy: Combatant = _ctx.combatants.enemies_of_team(local.team_id)[0]
	var home: Vector3 = enemy.global_position
	var metres: float = await _stand_where_seen(enemy, cross)
	var seen: bool = cross.target_id() == enemy.id and cross.is_on_enemy()
	_probe.check(seen, "the crosshair turns red on an enemy in plain sight")
	var named: String = _probe.texts(cross)
	_probe.check(named == _ctx.roster.name_of(enemy.id), "and shows that enemy's name")
	await _probe.shot("3d_enemy_target")
	var wall: StaticBody3D = _wall_in_view(metres * 0.5)
	await _probe.wait(0.15)
	_probe.check(cross.target_id() == -1, "an enemy behind a wall is not given away")
	wall.free()
	await _stand_in_view(enemy, 60.0)
	_probe.check(cross.target_id() != enemy.id, "an enemy past 45 m is not named")
	_release(enemy, home)
	var mates: Array[Combatant] = _ctx.combatants.on_team(local.team_id)
	mates.erase(local)
	if mates.is_empty() or not mates[0].is_in_play():
		return
	home = mates[0].global_position
	await _stand_where_seen(mates[0], cross)
	var friendly: bool = cross.target_id() == mates[0].id and not cross.is_on_enemy()
	_probe.check(friendly, "a teammate is named without the crosshair turning red")
	_probe.check(_probe.texts(cross).ends_with("teammate"), "and is called a teammate")
	await _probe.shot("3d_teammate_target")
	_release(mates[0], home)
	await _probe.wait(0.15)


## Stands a body 6 m out, or right up close when something on the map is in the way.
func _stand_where_seen(body: Combatant, cross: HudCrosshair) -> float:
	for metres: float in [6.0, 1.2]:
		await _stand_in_view(body, metres)
		if cross.target_id() == body.id:
			return metres
	return 1.2


## Freezes a body on the camera's centre line, that many metres out.
func _stand_in_view(body: Combatant, metres: float) -> void:
	var camera: Camera3D = _hud.get_viewport().get_camera_3d()
	var forward: Vector3 = -camera.global_transform.basis.z
	body.set_physics_process(false)
	body.global_position = camera.global_position + forward * metres - Vector3.UP * 0.9
	body.reset_physics_interpolation()
	await _probe.wait(0.15)


func _release(body: Combatant, home: Vector3) -> void:
	body.global_position = home
	body.reset_physics_interpolation()
	body.set_physics_process(true)


func _wall_in_view(metres: float) -> StaticBody3D:
	var camera: Camera3D = _hud.get_viewport().get_camera_3d()
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 3.0, 0.3)
	shape.shape = box
	wall.add_child(shape)
	_ctx.world.add_child(wall)
	wall.global_transform = camera.global_transform.translated_local(Vector3.FORWARD * metres)
	return wall


## Switching markers lists all of them, picks out the new one and then steps aside.
func marker_state() -> void:
	var local: Combatant = _ctx.local_combatant()
	var strip: Control = _probe.node(_hud, "MarkerStrip") as Control
	_probe.check(not strip.visible, "the marker strip stays away until a switch")
	local.weapon_mount.cycle(1)
	await _probe.wait(0.2)
	var words: String = _probe.texts(strip)
	var all_named: bool = strip.visible
	var carried: Array[WeaponDef] = local.weapon_mount.loadout()
	all_named = all_named and carried.size() > 1
	for def: WeaponDef in carried:
		all_named = all_named and words.contains(def.display_name)
	_probe.check(all_named, "switching lists every marker you carry")
	var chosen: Node = strip.find_child("Chosen", true, false)
	var current: String = local.weapon_mount.current.display_name
	var picked: bool = chosen != null and _probe.texts(chosen).contains(current)
	_probe.check(picked, "the marker in hand is the one picked out")
	var ammo_words: String = _probe.texts(_probe.node(_hud, "AmmoPanel"))
	_probe.check(ammo_words.contains(current.to_upper()), "the ammo panel names the new marker")
	check_text_size("marker strip")
	await _probe.shot("3e_marker_strip")
	# Waits on the strip, not the clock: it counts its own seconds of game time.
	var stay: float = HudMarkerStrip.SHOW_SECONDS + HudMarkerStrip.FADE_SECONDS
	var aside: bool = await _probe.until(func() -> bool: return not strip.visible, stay + 1.0)
	_probe.check(aside, "the marker strip steps aside again")
	local.weapon_mount.cycle(-1)
	await _probe.wait(0.1)
	await _probe.pad_tap(JOY_BUTTON_DPAD_LEFT)
	_probe.check(_probe.texts(strip).contains("RB"), "on a controller it names the step buttons")
	await _probe.shot("3e_marker_strip_pad")
	await _probe.tap(KEY_F1)
	await _probe.wait(2.2)


## Empties most of a magazine, then all of it, to see the low tint and the reload bar.
func ammo_state() -> void:
	var local: Combatant = _ctx.local_combatant()
	var mount: WeaponMount = local.weapon_mount
	await _probe.until(func() -> bool: return local.is_in_play(), 5.0)
	var low: int = maxi(ceili(mount.current.magazine * 0.25), 1)
	var fire: Callable = func() -> bool:
		mount.try_fire(local.eye_position(), local.aim_direction(), _ctx.rng)
		return mount.ammo() <= low or mount.is_reloading()
	await _probe.until(fire, 12.0)
	await _probe.wait(0.1)
	_probe.check(mount.ammo() <= low, "fired the marker down to low ammo")
	var prompt: String = _probe.texts(_probe.node(_hud, "AmmoPanel"))
	_probe.check(prompt.contains("to reload"), "low ammo shows which button reloads")
	await _probe.shot("3b_low_ammo")
	fire = func() -> bool:
		mount.try_fire(local.eye_position(), local.aim_direction(), _ctx.rng)
		return mount.is_reloading()
	await _probe.until(fire, 8.0)
	await _probe.wait(0.6)
	_probe.check(mount.is_reloading(), "the marker is reloading")
	await _probe.shot("3c_reloading")
	await _probe.until(func() -> bool: return not mount.is_reloading(), 5.0)
