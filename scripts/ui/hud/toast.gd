class_name HudToast
extends PanelContainer
## A small line at the bottom for passing notices, such as "Controller connected".

const SHOW_SECONDS := 3.0
const FADE_SECONDS := 0.4

var _label: Label
var _left: float = 0.0


func setup(ctx: MatchContext) -> void:
	add_theme_stylebox_override(&"panel", HudStyle.backing(0.78, 8, 4))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = HudStyle.label("", 17)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_label)
	visible = false
	ctx.events.toast.connect(_on_toast)


func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	modulate.a = clampf(_left / FADE_SECONDS, 0.0, 1.0)
	if _left <= 0.0:
		visible = false


func _on_toast(text: String) -> void:
	if text.strip_edges() == "":
		return
	_label.text = text
	_left = SHOW_SECONDS
	modulate.a = 1.0
	visible = true
