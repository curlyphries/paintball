extends Node
## Stages a tag in a real match and saves pictures of what a tagged body does: it vanishes
## in a puff of the tagger's paint, leaves a splat on the floor and poofs in again in its
## own team's colour, somewhere new or (tagged=base) at its own base. Needs a real renderer:
##   tests/match/poof_shots.sh out=.shots/poof [map=courtyard] [mode=tdm] [tagged=base]
## Headless it still runs every step, checks them and exits 1 if one fails.

const MATCH_SCENE: PackedScene = preload("res://scenes/match.tscn")

var _out: String = ""
var _match: Match
var _ctx: MatchContext
var _me: Combatant
var _foe: Combatant
var _mate: Combatant
var _failures: int = 0
## Where the teammate came back in, once it has.
var _came_back_at: Vector3 = Vector3.INF


func _ready() -> void:
	if not WalkHome.is_here():
		get_tree().quit(await WalkHome.run_again(get_tree()))
		return
	var options := MatchOptions.new()
	options.map_key = &"courtyard"
	options.seed_value = 11
	options.team_size = 2
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=", true, 1)
		if parts.size() == 2 and parts[0] == "out":
			_out = parts[1]
		elif parts.size() == 2 and parts[0] == "map":
			options.map_key = StringName(parts[1])
		elif parts.size() == 2 and parts[0] == "mode":
			options.mode_key = StringName(parts[1])
		elif argument == "tagged=base":
			options.when_tagged = MatchOptions.WhenTagged.AT_BASE
	GameSettings.next_match = options
	_match = MATCH_SCENE.instantiate() as Match
	add_child(_match)
	_run()


func _run() -> void:
	for frame: int in 900:
		await get_tree().physics_frame
		if _match.ctx != null and _match.ctx.is_playing():
			break
	_ctx = _match.ctx
	if _ctx == null or not _ctx.is_playing() or _ctx.local_combatant() == null:
		print("[poof] FAILED: the match never went live")
		get_tree().quit(1)
		return
	_cast()
	await _a_teammate_is_tagged()
	await _they_come_back()
	await _you_come_back()
	print("[poof] %s" % ("PASS" if _failures == 0 else "FAILED (%d)" % _failures))
	get_tree().quit(0 if _failures == 0 else 1)


## The player watches, a teammate stands in front of them and an enemy beside them. Nobody
## thinks for themselves.
func _cast() -> void:
	_me = _ctx.local_combatant()
	for body: Combatant in _ctx.combatants.all():
		if body == _me:
			continue
		body.set_brain(null)
		if _foe == null and _ctx.roster.are_enemies(_me.id, body.id):
			_foe = body
		elif _mate == null and not _ctx.roster.are_enemies(_me.id, body.id):
			_mate = body
	var ahead: Vector3 = -_me.global_transform.basis.z
	var side: Vector3 = _me.global_transform.basis.x
	_mate.put_in_play(_me.global_position + ahead * 5.0, _me.rotation.y + PI)
	_foe.put_in_play(_me.global_position + ahead * 4.0 + side * 4.0, _me.rotation.y)


func _a_teammate_is_tagged() -> void:
	await _wait(2.2)
	await _shot("0_before")
	var stood_at: Vector3 = _mate.global_position
	_ctx.tags.apply_tag(_mate.id, _foe.id, _mate.chest_position())
	_check(not _mate.is_visible_in_tree(), "the tagged body is gone at once")
	_check(_mate.status == Combatant.Status.OUT, "and it is out")
	var puffs: Array[Node] = _ctx.world.find_children("PoofBurst*", "", true, false)
	_check(puffs.size() == 1, "one puff of paint goes off where it stood")
	await _wait(0.1)
	await _shot("1_puff_starts")
	await _wait(0.15)
	await _shot("2_puff_at_its_biggest")
	await _wait(0.25)
	await _shot("3_puff_falling")
	await _wait(0.6)
	puffs = _ctx.world.find_children("PoofBurst*", "", true, false)
	_check(puffs.is_empty(), "the puff is gone inside a second")
	_check(_ctx.paint.active_count() > 0, "and paint is left on the floor")
	_check(_mate.global_position.distance_to(stood_at) < 0.01, "nothing moved it while out")
	await _shot("4_only_the_splat_is_left")


func _they_come_back() -> void:
	var stood_at: Vector3 = _mate.global_position
	_ctx.events.combatant_back_in.connect(_on_back_in)
	for frame: int in 600:
		await get_tree().physics_frame
		if _came_back_at != Vector3.INF:
			break
	_check(_mate.is_in_play(), "the tagged body comes back in after the mode's wait")
	_check(_mate.is_visible_in_tree(), "and can be seen again")
	var puffs: Array[Node] = _ctx.world.find_children("PoofBurst*", "", true, false)
	_check(puffs.size() == 1, "it poofs in: one puff of paint where it comes back")
	_watch_the_place(_came_back_at)
	await _wait(0.1)
	await _shot("5_poofs_in")
	await _wait(0.2)
	await _shot("6_poofing_in_later")
	await _wait(0.6)
	await _shot("7_back_in")
	_check(_ctx.world.find_children("PoofBurst*", "", true, false).is_empty(), "that puff goes too")
	var moved: float = _came_back_at.distance_to(stood_at)
	if _ctx.comes_back_at_base(_mate.team_id):
		var home: bool = _ctx.map.is_in_base(_mate.team_id, _came_back_at)
		_check(home, "at its own base (%.0f m from where it was tagged)" % moved)
	else:
		_check(moved > 6.0, "somewhere new (%.0f m from where it was tagged)" % moved)
		var nearest: float = _came_back_at.distance_to(_foe.global_position)
		_check(nearest >= 17.5, "and not on top of the enemy (%.0f m away)" % nearest)
	_check(_mate.is_protected(), "protected for a moment")


## The player's own return, through their own eyes: the puff must not blind them for long.
func _you_come_back() -> void:
	_ctx.tags.apply_tag(_me.id, _foe.id, _me.chest_position())
	for frame: int in 900:
		await get_tree().physics_frame
		if _match.comebacks.hold_left(_me.id) >= 0.0:
			break
	_check(_me.status == Combatant.Status.OUT, "you are held ready, still out")
	_ctx.events.return_requested.emit(_me.id)
	_check(_me.is_in_play(), "asking puts you back in")
	await _shot("8_you_poof_in")
	await _wait(0.2)
	await _shot("9_you_poofing_in_later")
	await _wait(0.6)
	await _shot("10_you_are_back")
	_check(_ctx.world.find_children("PoofBurst*", "", true, false).is_empty(), "your puff goes too")


func _on_back_in(id: int, position: Vector3) -> void:
	if id == _mate.id:
		_came_back_at = position


## Stands the player a few steps in front of a place, looking back at it, for the picture.
func _watch_the_place(place: Vector3) -> void:
	var ahead: Vector3 = -_mate.global_transform.basis.z
	var from: Vector3 = place + ahead * 5.0
	_me.teleport(from, Navigator.yaw_toward(from, place))


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
	print("[poof] %s: %s" % ["ok" if passed else "FAIL", what])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false, true).timeout


func _shot(label: String) -> void:
	if _out == "" or DisplayServer.get_name() == "headless":
		print("[poof] staged ", label)
		return
	await RenderingServer.frame_post_draw
	var path: String = "%s_%s.png" % [_out, label]
	get_viewport().get_texture().get_image().save_png(path)
	print("[poof] saved ", path)
