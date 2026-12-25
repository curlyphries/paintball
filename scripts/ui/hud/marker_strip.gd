class_name HudMarkerStrip
extends PanelContainer
## A strip that lists every marker you carry for a moment after you switch, with the one in
## your hands picked out in its own paint colour.

const SHOW_SECONDS := 1.5
const FADE_SECONDS := 0.4
const FONT_SIZE := 18
const SLOT_ACTION := "weapon_%d"

var _ctx: MatchContext
var _mount: WeaponMount
var _glyphs: InputGlyphs
var _row: HBoxContainer
var _current: WeaponDef
var _left: float = 0.0


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	add_theme_stylebox_override(&"panel", HudStyle.backing(0.8, 8, 5))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row = HBoxContainer.new()
	_row.add_theme_constant_override(&"separation", 8)
	add_child(_row)
	_glyphs = InputGlyphs.new()
	_glyphs.name = "Glyphs"
	add_child(_glyphs)
	_glyphs.device_changed.connect(_on_device_changed)
	visible = false


func _process(delta: float) -> void:
	if _ctx == null:
		return
	var body: Combatant = _ctx.local_combatant()
	var mount: WeaponMount = body.weapon_mount if body != null else null
	if mount != _mount:
		_follow(mount)
	if not visible:
		return
	_left -= delta
	modulate.a = clampf(_left / FADE_SECONDS, 0.0, 1.0)
	if _left <= 0.0 or _mount == null:
		visible = false


## Switches to a new marker mount without announcing the marker it already holds.
func _follow(mount: WeaponMount) -> void:
	if is_instance_valid(_mount):
		_mount.weapon_changed.disconnect(_on_weapon_changed)
	_mount = mount
	visible = false
	if _mount == null:
		return
	_current = _mount.current
	_mount.weapon_changed.connect(_on_weapon_changed)


func _on_weapon_changed(def: WeaponDef) -> void:
	if def == _current:
		return
	_current = def
	# Out or waiting for the whistle, the bottom of the screen belongs to the OUT banner
	# and the marker cards.
	var body: Combatant = _ctx.local_combatant()
	if body == null or body.status != Combatant.Status.IN_PLAY:
		return
	_rebuild()
	_left = SHOW_SECONDS + FADE_SECONDS
	modulate.a = 1.0
	visible = true


func _on_device_changed(_kind: InputGlyphs.Device) -> void:
	if visible:
		_rebuild()


func _rebuild() -> void:
	for old: Node in _row.get_children():
		_row.remove_child(old)
		old.queue_free()
	var on_pad: bool = _glyphs.is_gamepad()
	if on_pad:
		_add_step_button(&"prev_weapon")
	var markers: Array[WeaponDef] = _mount.loadout()
	for index: int in markers.size():
		if index > 0:
			_row.add_child(HudStyle.label("·", FONT_SIZE, HudStyle.DIM))
		_row.add_child(_slot(markers[index], _slot_number(index, on_pad)))
	if on_pad:
		_add_step_button(&"next_weapon")
	HudStyle.ignore_mouse(_row)


## The key that picks this marker, or its place in the list when no key is bound.
func _slot_number(index: int, on_pad: bool) -> String:
	var button: String = _glyphs.text_for(StringName(SLOT_ACTION % (index + 1)))
	return str(index + 1) if on_pad or button == InputNames.NONE else button


## A controller steps through the list, so its two step buttons sit at the ends.
func _add_step_button(action: StringName) -> void:
	var button: String = _glyphs.text_for(action)
	if button != InputNames.NONE:
		_row.add_child(HudStyle.key_cap(button, FONT_SIZE - 3))


func _slot(def: WeaponDef, number: String) -> PanelContainer:
	var chosen: bool = def == _current
	var tint: Color = HudStyle.readable(def.paint_color)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(tint, 0.22) if chosen else Color(0.0, 0.0, 0.0, 0.0)
	box.border_color = tint if chosen else Color(0.0, 0.0, 0.0, 0.0)
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	box.content_margin_left = 8.0
	box.content_margin_right = 8.0
	box.content_margin_top = 1.0
	box.content_margin_bottom = 1.0
	var slot := PanelContainer.new()
	slot.name = "Chosen" if chosen else "Slot%s" % number
	slot.add_theme_stylebox_override(&"panel", box)
	var words := HBoxContainer.new()
	words.add_theme_constant_override(&"separation", 6)
	slot.add_child(words)
	words.add_child(HudStyle.label(number, FONT_SIZE, tint if chosen else HudStyle.DIM))
	var size: int = FONT_SIZE + 4 if chosen else FONT_SIZE
	# The marker in hand gets its full name. The others only have room for the short one.
	var shown: String = HudLoadoutWords.marker_name(def)
	if chosen:
		shown = HudLoadoutWords.full_name(def)
	words.add_child(HudStyle.label(shown, size, tint if chosen else HudStyle.DIM))
	return slot
