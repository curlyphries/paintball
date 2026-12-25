class_name HudTabGuardCard
extends Control
## The card a browser player meets once when a match starts: "Play in fullscreen?", or
## the notice that Ctrl + W closes the tab. Solo play waits while it is up.

const REASON := &"tab_guard"
const BODY_WIDTH := 560.0

var _ctx: MatchContext
var _gate: HudModalGate
var _keys: BrowserKeys
var _prefs_path: String = BrowserPrefs.PATH
var _showing: TabGuardPlan.Card = TabGuardPlan.Card.NONE
var _glyphs: InputGlyphs
var _title: Label
var _body: Label
var _footer: Label
var _hint: Label
var _yes: Button
var _no: Button
var _paused_tree: bool = false


func setup(ctx: MatchContext, gate: HudModalGate, keys: BrowserKeys, prefs_path: String) -> void:
	_ctx = ctx
	_gate = gate
	_keys = keys
	_prefs_path = prefs_path
	_glyphs = InputGlyphs.new()
	_glyphs.name = "Glyphs"
	add_child(_glyphs)
	_glyphs.device_changed.connect(_on_device_changed)
	_build()
	visible = false
	ctx.events.match_over.connect(_on_match_over)


## Call once the match is on screen. Goes fullscreen if that is the saved choice, then
## opens the card this player is owed, if any.
func begin() -> void:
	var choice: BrowserPrefs.Fullscreen = BrowserPrefs.fullscreen(_prefs_path)
	if TabGuardPlan.goes_fullscreen(_keys.available(), choice):
		_keys.ask_fullscreen()
	var ctrl_in_hand: bool = not _glyphs.is_gamepad() and not TabGuardPlan.on_ctrl().is_empty()
	var read: bool = BrowserPrefs.notice_read(_prefs_path)
	_show(TabGuardPlan.card(_keys.available(), _keys.can_lock(), choice, read, ctrl_in_hand))


## The card on screen right now. NONE when there is none.
func showing() -> TabGuardPlan.Card:
	return _showing if visible else TabGuardPlan.Card.NONE


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_no()


func _exit_tree() -> void:
	if _paused_tree:
		get_tree().paused = false


## A browser hands the mouse over a moment after it is asked. Asked as the match loads,
## it can arrive once this card is already up, and a card can't be clicked with a mouse
## the game is holding.
func _process(_delta: float) -> void:
	if visible and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(HudStyle.INK, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var frame: PanelContainer = HudStyle.panel(0.98, 22)
	frame.name = "Card"
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	centre.add_child(frame)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 14)
	frame.add_child(lines)
	_title = _line(lines, 34, HudStyle.TEXT)
	_body = _line(lines, 18, HudStyle.TEXT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 20)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_child(row)
	_yes = HudStyle.button(TabGuardWords.YES)
	_yes.name = "Yes"
	_no = HudStyle.button(TabGuardWords.NO)
	_no.name = "No"
	row.add_child(_yes)
	row.add_child(_no)
	_yes.pressed.connect(_on_yes)
	_no.pressed.connect(_on_no)
	_hint = _line(lines, 15, HudStyle.DIM)
	_footer = _line(lines, 15, HudStyle.DIM)


func _line(lines: VBoxContainer, font_size: int, color: Color) -> Label:
	var label: Label = HudStyle.label("", font_size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(BODY_WIDTH, 0.0)
	lines.add_child(label)
	return label


func _show(card: TabGuardPlan.Card) -> void:
	if card == TabGuardPlan.Card.NONE or _ctx.phase == MatchStage.Phase.MATCH_OVER:
		_close()
		return
	_showing = card
	var asking: bool = card == TabGuardPlan.Card.ASK
	var on_ctrl: Array[StringName] = TabGuardPlan.on_ctrl()
	var what: String = "Crouch" if on_ctrl.is_empty() else ControlsWords.action_name(on_ctrl[0])
	_title.text = TabGuardWords.ASK_TITLE if asking else TabGuardWords.NOTICE_TITLE
	_body.text = (
		TabGuardWords.ask_body(what) if asking else TabGuardWords.notice_body(what, _spare())
	)
	_footer.text = TabGuardWords.ASK_FOOTER if asking else TabGuardWords.SETTINGS_FOOTER
	_yes.text = TabGuardWords.YES if asking else TabGuardWords.GOT_IT
	_no.visible = asking
	_link_buttons()
	_word_keys()
	if not visible:
		visible = true
		_gate.open(REASON)
		if not _ctx.options.networked:
			_paused_tree = true
			get_tree().paused = true
	_yes.grab_focus()


## A crouch key that is not Ctrl, for the notice to offer. "" if there is none.
func _spare() -> String:
	for action: StringName in CrouchKeys.ACTIONS:
		var key: InputEventKey = InputRemap.binding(action, false) as InputEventKey
		if key != null and key.physical_keycode != KEY_CTRL and key.keycode != KEY_CTRL:
			return InputNames.event_text(key)
	return ""


## Left and right move between the answers and stop at the ends. Up and down stay put.
func _link_buttons() -> void:
	var left: Button = _yes
	var right: Button = _no if _no.visible else _yes
	for button: Button in [_yes, _no]:
		var here: NodePath = button.get_path_to(button)
		button.focus_neighbor_left = button.get_path_to(left)
		button.focus_neighbor_right = button.get_path_to(right)
		button.focus_previous = button.get_path_to(left)
		button.focus_next = button.get_path_to(right)
		button.focus_neighbor_top = here
		button.focus_neighbor_bottom = here


func _word_keys() -> void:
	var accept: String = _glyphs.text_for(&"ui_accept")
	var cancel: String = _glyphs.text_for(&"ui_cancel")
	if _showing == TabGuardPlan.Card.ASK:
		_hint.text = TabGuardWords.ask_keys(accept, cancel)
	else:
		_hint.text = TabGuardWords.notice_keys(accept, cancel)


func _on_yes() -> void:
	if _showing == TabGuardPlan.Card.NOTICE:
		BrowserPrefs.mark_notice_read(_prefs_path)
		_close()
		return
	BrowserPrefs.save_fullscreen(BrowserPrefs.Fullscreen.ALWAYS, _prefs_path)
	# Play takes the mouse back first. Both are asked for off the back of this one press,
	# which is the only moment a browser says yes to either.
	_close()
	_keys.ask_fullscreen()


## No thanks to fullscreen, which leads to the notice. On the notice it is the same as
## Got it: one press and it is gone for good.
func _on_no() -> void:
	if _showing != TabGuardPlan.Card.ASK:
		_on_yes()
		return
	BrowserPrefs.save_fullscreen(BrowserPrefs.Fullscreen.NEVER, _prefs_path)
	_show(TabGuardPlan.card_after_answer(false, BrowserPrefs.notice_read(_prefs_path)))


func _close() -> void:
	_showing = TabGuardPlan.Card.NONE
	if not visible:
		return
	visible = false
	if _paused_tree:
		_paused_tree = false
		get_tree().paused = false
	_gate.close(REASON)


func _on_match_over(_result: int) -> void:
	_close()


func _on_device_changed(_kind: InputGlyphs.Device) -> void:
	if visible:
		_word_keys()
