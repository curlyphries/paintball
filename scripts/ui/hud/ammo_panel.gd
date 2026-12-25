class_name HudAmmoPanel
extends PanelContainer
## The local player's marker: its name, paintballs left and a bar while reloading.

const LOW_FRACTION := 0.25
const OUT_ALPHA := 0.45

var _ctx: MatchContext
var _mount: WeaponMount
var _name: Label
var _kind: Label
var _count: Label
var _reload_bar: ProgressBar
var _reload_label: Label
var _glyphs: InputGlyphs
var _ammo: int = 0
var _magazine: int = 0
var _reload_total: float = 0.0
var _reload_done: float = 0.0


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	_glyphs = InputGlyphs.new()
	_glyphs.name = "Glyphs"
	add_child(_glyphs)
	_glyphs.device_changed.connect(_on_device_changed)
	_build()
	visible = false


func _process(delta: float) -> void:
	if _ctx == null:
		return
	var body: Combatant = _ctx.local_combatant()
	var mount: WeaponMount = body.weapon_mount if body != null else null
	if mount != _mount:
		_follow(mount)
	visible = _mount != null and _mount.current != null
	if not visible:
		return
	modulate.a = OUT_ALPHA if body.status == Combatant.Status.OUT else 1.0
	_advance_reload(delta)


func _build() -> void:
	add_theme_stylebox_override(&"panel", HudStyle.backing(0.72))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(190.0, 0.0)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 0)
	add_child(lines)
	_name = HudStyle.label("", 22)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lines.add_child(_name)
	_kind = HudStyle.label("", 14, HudStyle.DIM)
	_kind.name = "Kind"
	_kind.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lines.add_child(_kind)
	_count = HudStyle.label("", 36)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lines.add_child(_count)
	_reload_label = HudStyle.label("Reloading", 15, HudStyle.WARN)
	_reload_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lines.add_child(_reload_label)
	_reload_bar = HudStyle.bar(HudStyle.WARN)
	lines.add_child(_reload_bar)
	_show_reload(false)


## Switches to a new marker mount, or to none when the local player has no body.
func _follow(mount: WeaponMount) -> void:
	if is_instance_valid(_mount):
		_mount.ammo_changed.disconnect(_on_ammo_changed)
		_mount.weapon_changed.disconnect(_on_weapon_changed)
		_mount.reload_started.disconnect(_on_reload_started)
		_mount.reload_finished.disconnect(_on_reload_finished)
	_mount = mount
	_reload_total = 0.0
	_show_reload(false)
	if _mount == null:
		return
	_mount.ammo_changed.connect(_on_ammo_changed)
	_mount.weapon_changed.connect(_on_weapon_changed)
	_mount.reload_started.connect(_on_reload_started)
	_mount.reload_finished.connect(_on_reload_finished)
	if _mount.current != null:
		_on_weapon_changed(_mount.current)
		_on_ammo_changed(_mount.ammo(), _mount.current.magazine)


func _advance_reload(delta: float) -> void:
	if _reload_total <= 0.0:
		return
	# Switching markers drops a reload without a signal, so ask the mount as well.
	if not _mount.is_reloading():
		_on_reload_finished()
		return
	_reload_done = minf(_reload_done + delta, _reload_total)
	_reload_bar.value = _reload_done / _reload_total


## The status line says "Reloading", or which button reloads once the magazine runs low.
## The line and the bar keep their room when idle so the panel does not jump.
func _show_reload(reloading: bool) -> void:
	_reload_bar.modulate.a = 1.0 if reloading else 0.0
	var button: String = _glyphs.text_for(&"reload")
	var wants_prompt: bool = _is_low() and button != InputNames.NONE
	_reload_label.modulate.a = 1.0 if reloading or wants_prompt else 0.0
	if reloading:
		_reload_label.text = "Reloading"
		_reload_label.add_theme_color_override(&"font_color", HudStyle.WARN)
	elif wants_prompt:
		_reload_label.text = "Press %s to reload" % button
		var tint: Color = HudStyle.BAD if _ammo <= 0 else HudStyle.WARN
		_reload_label.add_theme_color_override(&"font_color", tint)


func _is_low() -> bool:
	return _magazine > 0 and _ammo <= maxi(ceili(_magazine * LOW_FRACTION), 1)


func _on_device_changed(_kind: InputGlyphs.Device) -> void:
	_show_reload(_reload_total > 0.0)


## The name wears the marker's own paint colour, the same one the switch strip picks it out in.
func _on_weapon_changed(def: WeaponDef) -> void:
	_name.text = def.display_name.to_upper()
	# Under the name: the kind of marker it is.
	_kind.text = def.class_word
	_kind.visible = not _kind.text.is_empty()
	_name.add_theme_color_override(&"font_color", HudStyle.readable(def.paint_color))


func _on_ammo_changed(current: int, magazine: int) -> void:
	_ammo = current
	_magazine = magazine
	_count.text = "%d / %d" % [current, magazine]
	var tint: Color = HudStyle.TEXT
	if current <= 0:
		tint = HudStyle.BAD
	elif _is_low():
		tint = HudStyle.WARN
	_count.add_theme_color_override(&"font_color", tint)
	_show_reload(_reload_total > 0.0)


func _on_reload_started(duration: float) -> void:
	_reload_total = maxf(duration, 0.01)
	_reload_done = 0.0
	_reload_bar.value = 0.0
	_show_reload(true)


func _on_reload_finished() -> void:
	_reload_total = 0.0
	_show_reload(false)
