class_name HudOutBanner
extends PanelContainer
## Tells a tagged player they are out, who tagged them and how they get back in.

const WATCH_ACTION := &"next_weapon"
const RETURN_ACTION := &"jump"
const PICK_WORDS := "Pick your marker"
## Where the player will turn up, by the match's "when you're tagged" choice.
const WHERE_NEW := "back somewhere new"
const WHERE_BASE := "back at your base"

var _ctx: MatchContext
var _returns: ReturnService
var _glyphs: InputGlyphs
var _detail: Label
var _guide: HBoxContainer
var _guide_lead: Label
var _guide_cap: PanelContainer
var _guide_words: Label
var _progress: ProgressBar
var _by_row: HBoxContainer
var _by_name: Label


func setup(ctx: MatchContext, returns: ReturnService) -> void:
	_ctx = ctx
	_returns = returns
	_glyphs = InputGlyphs.new()
	_glyphs.name = "Glyphs"
	add_child(_glyphs)
	_build()
	visible = false


func _process(_delta: float) -> void:
	if _ctx == null:
		return
	var body: Combatant = _ctx.local_combatant()
	var is_out: bool = body != null and body.status == Combatant.Status.OUT
	if is_out != visible:
		visible = is_out
		if is_out:
			_show_shooter(body.last_shooter_id)
	if is_out:
		_refresh(body)


func _build() -> void:
	var box: StyleBoxFlat = HudStyle.backing(0.8, 10, 10)
	box.border_color = HudStyle.BAD
	box.border_width_top = 4
	add_theme_stylebox_override(&"panel", box)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 4)
	add_child(lines)
	var headline := HBoxContainer.new()
	headline.add_theme_constant_override(&"separation", 12)
	headline.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_child(headline)
	headline.add_child(HudStyle.label("OUT", 34, HudStyle.BAD))
	_detail = HudStyle.label("", 24)
	headline.add_child(_detail)
	_guide = HBoxContainer.new()
	_guide.add_theme_constant_override(&"separation", 8)
	_guide.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_child(_guide)
	_guide_lead = HudStyle.label("", 20)
	_guide.add_child(_guide_lead)
	_guide_cap = HudStyle.key_cap("", 17)
	_guide.add_child(_guide_cap)
	_guide_words = HudStyle.label("", 20)
	_guide.add_child(_guide_words)
	_progress = HudStyle.bar(HudStyle.GOOD, 8.0)
	_progress.custom_minimum_size = Vector2(360.0, 8.0)
	lines.add_child(_progress)
	_by_row = HBoxContainer.new()
	_by_row.add_theme_constant_override(&"separation", 6)
	_by_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_child(_by_row)
	_by_row.add_child(HudStyle.label("Tagged by", 17, HudStyle.DIM))
	_by_name = HudStyle.label("", 17)
	_by_row.add_child(_by_name)


func _show_shooter(shooter_id: int) -> void:
	_by_row.visible = shooter_id != _ctx.local_id and HudNames.is_known(_ctx, shooter_id)
	if _by_row.visible:
		_by_name.text = HudNames.display(_ctx, shooter_id)
		_by_name.add_theme_color_override(&"font_color", HudNames.color(_ctx, shooter_id))


func _refresh(body: Combatant) -> void:
	var id: int = body.id
	var seconds: float = _returns.seconds_left(id) if _returns != null else -1.0
	var held: float = _returns.hold_left(id) if _returns != null else -1.0
	var hold: float = _returns.hold_seconds(id) if _returns != null else 0.0
	_guide.visible = false
	_guide_lead.visible = false
	if held >= 0.0:
		_show_hold(id, held, hold)
	elif seconds >= 0.0:
		# Say where they will turn up as well as when.
		var where: String = WHERE_BASE if _ctx.comes_back_at_base(body.team_id) else WHERE_NEW
		var then: String = "ready" if hold > 0.0 else "back"
		_detail.text = "- %s · %s in %.1f s" % [where, then, seconds]
		_show_progress(1.0 - seconds / maxf(_ctx.config.respawn_seconds, 0.1))
		_show_what_is_coming(id, hold)
	else:
		_show_waiting()
		_progress.visible = false


## Free to go back in: say which button does it, and count down to going in anyway.
func _show_hold(id: int, held: float, hold: float) -> void:
	_detail.text = "- ready when you are"
	var button: String = _glyphs.text_for(RETURN_ACTION)
	var has_button: bool = button != InputNames.NONE
	var lead: String = "%s · press" % PICK_WORDS if _ctx.loadouts.has_choices(id) else "Press"
	_guide.visible = true
	_guide_lead.visible = has_button
	_guide_lead.text = lead
	_guide_cap.visible = has_button
	(_guide_cap.get_child(0) as Label).text = button
	var words: String = "to jump back in, or wait %d s" if has_button else "Back in play in %d s"
	_guide_words.text = words % ceili(held)
	_guide_words.add_theme_color_override(&"font_color", HudStyle.TEXT)
	# This bar runs down: it is the time left to choose.
	_show_progress(held / maxf(hold, 0.1))


## Still waiting: tell a player who will be held that the marker cards are theirs to use.
func _show_what_is_coming(id: int, hold: float) -> void:
	if hold <= 0.0 or not _ctx.loadouts.has_choices(id):
		return
	_guide.visible = true
	_guide_cap.visible = false
	_guide_words.text = "%s while you wait" % PICK_WORDS
	_guide_words.add_theme_color_override(&"font_color", HudStyle.FOCUS)


func _show_progress(done: float) -> void:
	_progress.visible = true
	_progress.value = clampf(done, 0.0, 1.0)


## Nobody comes back this round. Say who the camera is riding with, and how to change that.
func _show_waiting() -> void:
	var watched: int = _ctx.spectating_id
	if watched < 0 or not HudNames.is_known(_ctx, watched):
		_detail.text = "- %s" % _waiting_words()
		return
	_detail.text = "- watching %s" % HudNames.display(_ctx, watched)
	var button: String = _glyphs.text_for(WATCH_ACTION)
	_guide.visible = button != InputNames.NONE and _has_another_to_watch(watched)
	_guide_cap.visible = true
	(_guide_cap.get_child(0) as Label).text = button
	_guide_words.text = "next teammate"
	_guide_words.add_theme_color_override(&"font_color", HudStyle.TEXT)


## False with one teammate left: the button would only come back to the same one.
func _has_another_to_watch(watched: int) -> bool:
	for mate: Combatant in _ctx.combatants.on_team(_ctx.local_team()):
		if mate.id != watched and mate.is_in_play():
			return true
	return false


func _waiting_words() -> String:
	if _ctx.config.uses_rounds():
		return "watching until the next round"
	return "watching the rest of the match"
