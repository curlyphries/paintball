extends RefCounted
## Test helper: the HUD checks for picking a marker, before the whistle and while you are
## out, and for looking down a scope.

const Probe: GDScript = preload("res://tests/ui/hud_probe.gd")

var _probe: Probe
var _ctx: MatchContext
var _hud: MatchHud


func _init(probe: Probe, ctx: MatchContext, hud: MatchHud) -> void:
	_probe = probe
	_ctx = ctx
	_hud = hud


## Before the whistle: the cards are up, a number key picks and the marker changes hands.
func countdown_state() -> void:
	var local: Combatant = _ctx.local_combatant()
	if local == null:
		_probe.check(not _probe.shown(_hud, "LoadoutPicker"), "no marker cards for a watcher")
		return
	await _probe.until(func() -> bool: return _probe.shown(_hud, "LoadoutPicker"), 0.5)
	_probe.check(_probe.shown(_hud, "LoadoutPicker"), "marker cards show before the whistle")
	var picker: Node = _probe.node(_hud, "LoadoutPicker")
	var words: String = _probe.texts(picker)
	_probe.check(words.contains("PICK A MARKER"), "the cards say what they are for")
	for def: WeaponDef in _ctx.catalog.primaries():
		var called: String = def.display_name.to_upper()
		_probe.check(words.contains(called), "%s has a card" % called)
	var backup: String = _ctx.catalog.sidearm().display_name.to_upper()
	_probe.check(not words.contains(backup), "the backup comes along anyway, so it has none")
	_probe.check(words.contains("All-rounder"), "the picked marker says what kind it is")
	_probe.check(local.weapon_mount.current.key == &"rifle", "the match starts on the rifle")
	await _pick_state(local, picker)
	await _probe.shot("1a_loadout")
	await _pad_room_state(picker as Control)


## A number key picks, the marker changes hands at once and the strip keeps clear of the
## mode card above it.
func _pick_state(local: Combatant, picker: Node) -> void:
	await _probe.tap(KEY_2)
	await _probe.wait(0.1)
	_probe.check(
		local.weapon_mount.current.key == &"smg", "pressing 2 puts the Hornet in your hands"
	)
	var chosen: Node = picker.find_child("Chosen", true, false)
	_probe.check(
		chosen != null and _probe.texts(chosen).contains("HORNET"),
		"the Hornet's card is picked out"
	)
	_probe.check(_probe.texts(picker).contains("Short reach"), "the strip says what it is for")
	_probe.check(not _probe.shown(_hud, "MarkerStrip"), "no second marker list under the cards")
	var intro: Control = _hud.find_child("Controls", true, false) as Control
	if intro != null and intro.is_visible_in_tree():
		var card: Control = intro.get_parent().get_parent() as Control
		var clear: bool = not card.get_global_rect().intersects(
			(picker as Control).get_global_rect()
		)
		_probe.check(clear, "the cards sit clear of the mode card and its controls")
	_probe.check(not _overlaps(picker as Control, "KeyHints"), "and clear of the button hints")


## Button names are longer on a controller, in the strip and in the hints beside it. Ends
## where it began: on the keyboard, with the Hornet.
func _pad_room_state(picker: Control) -> void:
	await _probe.pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _probe.wait(0.1)
	_probe.check(_probe.texts(picker).contains("RB"), "on a controller the strip names RB")
	_probe.check(not _overlaps(picker, "KeyHints"), "and still sits clear of the button hints")
	await _probe.tap(KEY_2)
	await _probe.wait(0.1)


func live_state() -> void:
	_probe.check(not _probe.shown(_hud, "LoadoutPicker"), "the cards go away once play is live")
	var local: Combatant = _ctx.local_combatant()
	if local != null:
		_probe.check(local.weapon_mount.loadout().size() == 2, "you carry your pick and the pistol")
		_probe.check(local.weapon_mount.slot_key(1) == &"pistol", "the pistol is the backup")


## Aiming the Stargazer puts the scope ring up and takes the crosshair away.
func scope_state() -> void:
	var local: Combatant = _ctx.local_combatant()
	local.weapon_mount.adopt(_ctx.catalog.weapon(&"sniper"))
	local.weapon_mount.equip(&"sniper")
	Input.action_press(&"aim")
	await _probe.wait(0.5)
	_probe.check(_probe.shown(_hud, "ScopeOverlay"), "aiming the Stargazer shows the scope ring")
	_probe.check(not _probe.shown(_hud, "Crosshair"), "the scope has its own cross lines")
	await _probe.shot("3f_scope")
	Input.action_release(&"aim")
	await _probe.wait(0.3)
	_probe.check(not _probe.shown(_hud, "ScopeOverlay"), "letting go takes the scope away")
	_probe.check(_probe.shown(_hud, "Crosshair"), "and the crosshair is back")
	var carried: Array[WeaponDef] = _ctx.loadouts.defs_for(local.id)
	local.weapon_mount.set_loadout(carried, carried[0].key)
	await _probe.wait(2.0)


## While out: the cards come back for the next run, and a pick lands when you return.
func out_state() -> void:
	var local: Combatant = _ctx.local_combatant()
	_probe.check(_probe.shown(_hud, "LoadoutPicker"), "marker cards come back while you are out")
	var picker: Node = _probe.node(_hud, "LoadoutPicker")
	_probe.check(_probe.texts(picker).contains("NEXT RUN"), "they say the pick is for the next run")
	var clear: bool = not _overlaps(picker as Control, "OutBanner")
	_probe.check(clear, "the cards sit clear of the OUT banner")
	await _probe.tap(KEY_1)
	await _probe.wait(0.1)
	_probe.check(_ctx.loadouts.picked(local.id).key == &"rifle", "pressing 1 picks the rifle")
	await _probe.shot("4a_out_loadout")
	await _out_pad_state(local, picker)
	await _probe.tap(KEY_1)


## The same with a controller: its two step buttons move along the cards. Out until the
## next round they move between teammates instead, and the cards step aside.
func _out_pad_state(local: Combatant, picker: Node) -> void:
	await _probe.pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _probe.wait(0.1)
	if _ctx.rules.respawn_policy() == ModeConfig.RespawnPolicy.NONE:
		_probe.check(
			not _probe.shown(_hud, "LoadoutPicker"), "no cards where a controller can't pick one"
		)
		_probe.check(_ctx.loadouts.picked(local.id).key == &"rifle", "and the pick stays")
		return
	_probe.check(_ctx.loadouts.picked(local.id).key == &"smg", "on a controller RB steps along")
	var words: String = _probe.texts(picker)
	_probe.check(words.contains("LB") and words.contains("RB"), "and the strip names both buttons")
	await _probe.shot("4b_out_loadout_pad")
	await _probe.pad_tap(JOY_BUTTON_LEFT_SHOULDER)
	_probe.check(_ctx.loadouts.picked(local.id).key == &"rifle", "LB steps back")


func back_in_state() -> void:
	var local: Combatant = _ctx.local_combatant()
	if _ctx.rules.respawn_policy() == ModeConfig.RespawnPolicy.NONE:
		return
	_probe.check(local.weapon_mount.slot_key(0) == &"rifle", "you come back with the marker picked")
	_probe.check(not _probe.shown(_hud, "LoadoutPicker"), "and the cards are gone again")


func _overlaps(piece: Control, other_name: String) -> bool:
	var other: Control = _probe.node(_hud, other_name) as Control
	if other == null or not other.is_visible_in_tree():
		return false
	return piece.get_global_rect().intersects(other.get_global_rect())
