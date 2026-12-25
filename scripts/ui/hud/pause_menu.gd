class_name HudPauseMenu
extends Control
## The pause menu: Resume, Settings or Leave match, with the controls listed beside them.
## Solo play stops while it is open. An online match keeps going.

const REASON := &"pause"
const ACTION := &"pause"
const SETTINGS_SCENE := "res://scenes/ui/menus/settings_menu.tscn"
## Keys that work the menu itself. Any other key carries on after a lost controller.
const MENU_KEYS: Array[StringName] = [
	&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_focus_next", &"ui_focus_prev", &"ui_accept"
]

var _ctx: MatchContext
var _match: Match
var _gate: HudModalGate
var _card: HudPauseCard
var _centre: CenterContainer
var _confirm: HudLeaveConfirm
var _settings: Control
var _glyphs: InputGlyphs
var _page := BrowserKeys.new()
var _paused_tree: bool = false
var _for_lost_pad: bool = false


func setup(ctx: MatchContext, p_match: Match, gate: HudModalGate) -> void:
	_ctx = ctx
	_match = p_match
	_gate = gate
	_glyphs = InputGlyphs.new()
	_glyphs.name = "Glyphs"
	add_child(_glyphs)
	_glyphs.device_changed.connect(_on_device_changed)
	_build()
	visible = false
	ctx.events.match_over.connect(_on_match_over)
	ctx.events.toast.connect(_on_toast)
	ctx.events.pause_requested.connect(_on_pause_requested)


func _unhandled_input(event: InputEvent) -> void:
	if _ctx == null or _settings_open():
		return
	if visible and _confirm.visible:
		# Back out of the question, not out of the whole menu.
		if _is_toggle(event):
			_on_stay()
			get_viewport().set_input_as_handled()
		return
	if visible and (_is_toggle(event) or (_for_lost_pad and _is_plain_key(event))):
		_close()
	elif not visible and _is_toggle(event) and _can_open():
		_open()
	else:
		return
	get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if _paused_tree:
		get_tree().paused = false


func _is_toggle(event: InputEvent) -> bool:
	if event.is_echo():
		return false
	if InputMap.has_action(ACTION) and event.is_action_pressed(ACTION):
		return true
	# Back (Esc, or B on a controller) also closes the menu once it is open.
	return visible and event.is_action_pressed(&"ui_cancel")


## A key press that is not steering the menu: "press any key to carry on".
func _is_plain_key(event: InputEvent) -> bool:
	if not event is InputEventKey or not event.is_pressed() or event.is_echo():
		return false
	for action: StringName in MENU_KEYS:
		if event.is_action(action):
			return false
	return true


func _can_open() -> bool:
	return _ctx.phase != MatchStage.Phase.MATCH_OVER and not _gate.any_open()


func _is_online() -> bool:
	return _ctx.options.networked


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(HudStyle.INK, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_centre = CenterContainer.new()
	_centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_centre)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override(&"separation", 16)
	_centre.add_child(cards)
	_card = HudPauseCard.new()
	_card.name = "PauseCard"
	cards.add_child(_card)
	_card.resume_pressed.connect(_close)
	_card.settings_pressed.connect(_open_settings)
	_card.leave_pressed.connect(_ask_to_leave)
	_add_controls_card(cards)
	_confirm = HudLeaveConfirm.new()
	_confirm.name = "LeaveConfirm"
	_confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_confirm)
	_confirm.stay_chosen.connect(_on_stay)
	_confirm.leave_chosen.connect(_on_leave)


## Somebody who is only watching has no controls to look up.
func _add_controls_card(cards: HBoxContainer) -> void:
	if not _ctx.roster.has_member(_ctx.local_id) or _ctx.roster.is_bot(_ctx.local_id):
		return
	var card: PanelContainer = HudStyle.panel(0.92, 20)
	card.name = "ControlsCard"
	cards.add_child(card)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 10)
	card.add_child(lines)
	lines.add_child(HudStyle.label("Controls", 24))
	var controls := HudControlsList.new()
	controls.name = "Controls"
	lines.add_child(controls)
	controls.setup(1)


## Shows the full Settings screen over the pause menu. It hides itself when the player backs out.
func _open_settings() -> void:
	if _settings == null:
		_settings = (load(SETTINGS_SCENE) as PackedScene).instantiate() as Control
		_settings.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_settings)
		_settings.connect(&"closed", _on_settings_closed)
	_centre.visible = false
	_settings.visible = true


func _on_settings_closed() -> void:
	_settings.visible = false
	_centre.visible = true
	# Remapping controls reloads the input map, so make sure A and B still work menus.
	MenuPad.ensure_actions()
	_card.settings.grab_focus()


func _settings_open() -> bool:
	return _settings != null and _settings.visible


func _open() -> void:
	# Remapping controls reloads the input map, so make sure A and B still work menus.
	MenuPad.ensure_actions()
	visible = true
	_centre.visible = true
	_confirm.visible = false
	_gate.open(REASON)
	_for_lost_pad = _ctx.is_blocked_by(MatchContext.BLOCK_PAD_LOST)
	if not _is_online():
		_paused_tree = true
		get_tree().paused = true
	_card.show_reason(_is_online(), _for_lost_pad)
	_show_hint()
	_card.resume.grab_focus()


func _close() -> void:
	if not visible:
		return
	if _settings_open():
		_settings.visible = false
	visible = false
	_unpause()
	# Resuming is the player saying they are ready, pad plugged back in or not.
	_ctx.block_input(MatchContext.BLOCK_PAD_LOST, false)
	_gate.close(REASON)


func _unpause() -> void:
	if _paused_tree:
		_paused_tree = false
		get_tree().paused = false


func _ask_to_leave() -> void:
	_centre.visible = false
	_confirm.ask(_is_online())


func _on_stay() -> void:
	_confirm.visible = false
	_centre.visible = true
	_card.leave.grab_focus()


func _on_leave() -> void:
	visible = false
	_unpause()
	_gate.release_all()
	_match.leave()


## The browser took the mouse back or the window lost focus. The player has stepped away.
func _on_pause_requested() -> void:
	if not visible and _can_open():
		_open()


func _on_match_over(_result: int) -> void:
	_close()


func _on_device_changed(_kind: InputGlyphs.Device) -> void:
	_show_hint()


func _show_hint() -> void:
	_card.show_hint(_glyphs.text_for(ACTION), HudPauseCard.needs_click(_glyphs.kind, _page))


## Solo play is put on hold when the controller in use drops out. Say so with the pause
## menu, not with a game that has silently stopped answering.
func _on_toast(_text: String) -> void:
	# The toast goes out just before play is held, so look once this frame's work is done.
	_open_if_play_is_held.call_deferred()


func _open_if_play_is_held() -> void:
	if not visible and _can_open() and _ctx.is_blocked_by(MatchContext.BLOCK_PAD_LOST):
		_open()
