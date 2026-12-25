class_name HudBackInBanner
extends PanelContainer
## Tells a player they are back in play, where the OUT banner was a moment ago, and for how
## long nobody can tag them.

const SHOW_SECONDS := 1.5
const FADE_SECONDS := 0.4

var _ctx: MatchContext
var _protection: Label
var _since: float = 0.0
var _fade_left: float = 0.0


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	var box: StyleBoxFlat = HudStyle.backing(0.8, 10, 8)
	box.border_color = HudStyle.GOOD
	box.border_width_top = 4
	add_theme_stylebox_override(&"panel", box)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 0)
	add_child(lines)
	var headline: Label = HudStyle.label("BACK IN", 34, HudStyle.GOOD)
	headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(headline)
	_protection = HudStyle.label("", 18)
	_protection.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_protection.custom_minimum_size = Vector2(230.0, 0.0)
	lines.add_child(_protection)
	visible = false
	ctx.events.combatant_back_in.connect(_on_back_in)
	ctx.events.combatant_tagged.connect(_on_tagged)
	ctx.events.match_over.connect(_on_match_over)


func _process(delta: float) -> void:
	if not visible:
		return
	_since += delta
	var body: Combatant = _ctx.local_combatant()
	var protected: bool = body != null and body.is_protected()
	var protection_left: float = _ctx.return_rules().protection_seconds - _since
	if protected and protection_left > 0.0:
		_protection.text = "protected for %.1f s" % protection_left
	else:
		_protection.text = "protection over"
		_protection.add_theme_color_override(&"font_color", HudStyle.DIM)
	if _since < SHOW_SECONDS or (protected and protection_left > 0.0):
		_fade_left = FADE_SECONDS
		return
	_fade_left -= delta
	modulate.a = clampf(_fade_left / FADE_SECONDS, 0.0, 1.0)
	if _fade_left <= 0.0:
		visible = false


func _on_back_in(id: int, _position: Vector3) -> void:
	if id != _ctx.local_id or _ctx.local_id < 0:
		return
	_since = 0.0
	_fade_left = FADE_SECONDS
	_protection.add_theme_color_override(&"font_color", HudStyle.TEXT)
	modulate.a = 1.0
	visible = true


## Tagged again straight away: the OUT banner takes this spot back.
func _on_tagged(victim_id: int, _shooter_id: int, _position: Vector3) -> void:
	if victim_id == _ctx.local_id:
		visible = false


func _on_match_over(_result: int) -> void:
	visible = false
