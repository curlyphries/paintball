class_name HudLoadoutPicker
extends PanelContainer
## The strip shown while you wait to come in, before the whistle and after every tag: a
## card for each main marker with its number key, the one you have picked standing out,
## and what that one is good at.

const SLOT_ACTION := "weapon_%d"
const TITLE_START := "PICK A MARKER"
const TITLE_OUT := "FOR YOUR NEXT RUN"
const ICON_SIZE := Vector2(44.0, 22.0)
## Number keys reach this many markers.
const NUMBER_KEYS := 4

var _ctx: MatchContext
var _glyphs: InputGlyphs
var _title: Label
var _cards: HBoxContainer
var _about: Label
var _stale: bool = true


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	add_theme_stylebox_override(&"panel", HudStyle.backing(0.82, 10, 5))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glyphs = InputGlyphs.new()
	_glyphs.name = "Glyphs"
	add_child(_glyphs)
	_glyphs.device_changed.connect(_on_device_changed)
	_build()
	visible = false
	ctx.events.loadout_chosen.connect(_on_loadout_chosen)


## True while the strip belongs on screen: a person is waiting to come in and has a say.
func wanted() -> bool:
	var body: Combatant = _ctx.local_combatant()
	if body == null or _ctx.roster.is_bot(_ctx.local_id):
		return false
	if _ctx.phase == MatchStage.Phase.MATCH_OVER or not _ctx.loadouts.has_choices(body.id):
		return false
	# A controller picks with the two step buttons, and they are busy with the teammates.
	if _glyphs.is_gamepad() and _is_riding(body):
		return false
	return body.status != Combatant.Status.IN_PLAY


func _process(_delta: float) -> void:
	if _ctx == null:
		return
	var show: bool = wanted()
	var fresh: bool = show and not visible
	visible = show
	if show and (fresh or _stale):
		_refresh()


## Lays the strip out afresh now, for the tests. In play it happens on the next frame.
func refresh_now() -> void:
	_refresh()


func _build() -> void:
	# The strip is two lines tall and no more: the mode card sits just above it.
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 3)
	add_child(lines)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 12)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_child(head)
	_title = HudStyle.label(TITLE_START, 18, HudStyle.FOCUS)
	head.add_child(_title)
	_cards = HBoxContainer.new()
	_cards.name = "Cards"
	_cards.add_theme_constant_override(&"separation", 6)
	head.add_child(_cards)
	_about = HudStyle.label("", 15)
	_about.name = "About"
	_about.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(_about)


func _refresh() -> void:
	_stale = false
	var id: int = _ctx.local_id
	var body: Combatant = _ctx.local_combatant()
	var out: bool = body != null and body.status == Combatant.Status.OUT
	var options: Array[WeaponDef] = _ctx.loadouts.options_for(id)
	var picked: int = _ctx.loadouts.picked_index(id)
	_title.text = TITLE_OUT if out else TITLE_START
	for old: Node in _cards.get_children():
		_cards.remove_child(old)
		old.queue_free()
	# A controller steps along the cards, so its two step buttons sit at the ends.
	var steps: bool = _glyphs.is_gamepad() and options.size() > 1
	if steps:
		_add_step_button(&"prev_weapon")
	for index: int in options.size():
		_cards.add_child(_card(options[index], index, index == picked))
	if steps:
		_add_step_button(&"next_weapon")
	var chosen: WeaponDef = _ctx.loadouts.picked(id)
	_about.text = HudLoadoutWords.kind_and_use(chosen) if chosen != null else ""
	_about.visible = _about.text != ""
	HudStyle.ignore_mouse(self)


## Out until the next round: there the step buttons move between teammates.
func _is_riding(body: Combatant) -> bool:
	var stays_out: bool = _ctx.rules.respawn_policy() == ModeConfig.RespawnPolicy.NONE
	return stays_out and body.status == Combatant.Status.OUT


func _add_step_button(action: StringName) -> void:
	var button: String = _glyphs.text_for(action)
	if button != InputNames.NONE:
		_cards.add_child(HudStyle.key_cap(button, 15))


func _slot_button(index: int) -> String:
	var button: String = _glyphs.text_for(StringName(SLOT_ACTION % (index + 1)))
	return str(index + 1) if button == InputNames.NONE else button


## One marker on the strip, with its number key in front for a keyboard. Only the picked
## one has its picture.
func _card(def: WeaponDef, index: int, chosen: bool) -> PanelContainer:
	var tint: Color = HudStyle.FOCUS if chosen else HudStyle.DIM
	var box := StyleBoxFlat.new()
	box.bg_color = Color(HudStyle.FOCUS, 0.2) if chosen else Color(1.0, 1.0, 1.0, 0.06)
	box.border_color = tint if chosen else Color(1.0, 1.0, 1.0, 0.25)
	box.set_border_width_all(3 if chosen else 1)
	box.set_corner_radius_all(8)
	box.content_margin_left = 8.0
	box.content_margin_right = 8.0
	box.content_margin_top = 3.0
	box.content_margin_bottom = 3.0
	var card := PanelContainer.new()
	card.name = "Chosen" if chosen else "Card%d" % (index + 1)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.add_theme_stylebox_override(&"panel", box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(row)
	if not _glyphs.is_gamepad() and index < NUMBER_KEYS:
		row.add_child(HudStyle.key_cap(_slot_button(index), 14))
	var picture: Texture2D = HudMarkerIcons.of(def) if chosen else null
	if picture != null:
		var icon := TextureRect.new()
		icon.texture = picture
		icon.custom_minimum_size = ICON_SIZE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
	row.add_child(HudStyle.label(HudLoadoutWords.card_name(def), 18 if chosen else 15, tint))
	return card


func _on_loadout_chosen(id: int) -> void:
	if id == _ctx.local_id:
		_stale = true


func _on_device_changed(_kind: InputGlyphs.Device) -> void:
	_stale = true
