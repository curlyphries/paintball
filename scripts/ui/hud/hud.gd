class_name MatchHud
extends Control
## The in-match HUD shell. It builds the panels, hands each one the match context
## and gives each its own patch of screen. What a panel shows is the panel's business.

const DESIGN_SIZE := Vector2(1280.0, 720.0)
const MIN_SCALE := 0.75
const MAX_SCALE := 3.0
const EDGE := 16.0
## The scoreboard lives in this band so it clears the score bar above and the banners below.
const BOARD_TOP := 0.185
const BOARD_BOTTOM := 0.76
## The round card sits a little above the middle, clear of the OUT banner below it.
const CARD_TOP := 0.16
const CARD_BOTTOM := 0.68

var _ctx: MatchContext
var _gate: HudModalGate
var _base: Control
var _centre: Control
var _feed: HudKillFeed
var _roster: HudRosterStrip
var _scoreboard: HudScoreboard


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Menus have to keep working while a solo match is paused. The play layer pauses with it.
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = HudStyle.build_theme()
	get_viewport().size_changed.connect(_fit_to_viewport)
	_fit_to_viewport()


func setup(ctx: MatchContext, p_match: Match) -> void:
	_ctx = ctx
	_gate = HudModalGate.new(ctx)
	_build_base(p_match)
	_build_scoreboard()
	_build_menus(p_match)
	ctx.events.match_over.connect(_on_match_over)


func _exit_tree() -> void:
	if _gate != null:
		_gate.release_all()


## Everything is laid out for 1280x720 and scaled to fit, unless the project already scales the UI.
func _fit_to_viewport() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var factor: float = 1.0
	if str(ProjectSettings.get_setting("display/window/stretch/mode", "disabled")) == "disabled":
		factor = clampf(minf(view.x / DESIGN_SIZE.x, view.y / DESIGN_SIZE.y), MIN_SCALE, MAX_SCALE)
	scale = Vector2(factor, factor)
	position = Vector2.ZERO
	size = view / factor


func _build_base(p_match: Match) -> void:
	_base = _layer("Play", self)
	_base.process_mode = Node.PROCESS_MODE_PAUSABLE
	_centre = _layer("Centre", _base)
	_add_centre_panels()
	_add_match_panels()
	_add_bottom_panels(p_match)
	# After the row at the bottom, so a wide box there never covers a button's name.
	_add_corner_panels()
	HudStyle.ignore_mouse(_base)


## Everything that follows the match itself: the score, the news, the feed of tags, who is
## on which team, and a label for somebody who is only watching.
func _add_match_panels() -> void:
	var top: VBoxContainer = _stack("Top", Control.PRESET_CENTER_TOP, 10.0)
	var score_bar := HudScoreBar.new()
	_add(top, score_bar, "ScoreBar", Control.SIZE_SHRINK_CENTER)
	score_bar.setup(_ctx)
	var announcer := HudAnnouncerBanner.new()
	_add(top, announcer, "AnnouncerBanner", Control.SIZE_SHRINK_CENTER)
	announcer.setup(_ctx)
	var top_right: VBoxContainer = _stack("TopRight", Control.PRESET_TOP_RIGHT, EDGE)
	_feed = HudKillFeed.new()
	_add(top_right, _feed, "KillFeed", Control.SIZE_SHRINK_END)
	_feed.setup(_ctx)
	var top_left: VBoxContainer = _stack("TopLeft", Control.PRESET_TOP_LEFT, EDGE)
	if not _ctx.roster.has_member(_ctx.local_id):
		var pill := HudWatchPill.new()
		_add(top_left, pill, "WatchPill", Control.SIZE_SHRINK_BEGIN)
		pill.setup(_ctx)
	_roster = HudRosterStrip.new()
	_add(top_left, _roster, "RosterStrip", Control.SIZE_SHRINK_BEGIN)
	_roster.setup(_ctx)


func _add_corner_panels() -> void:
	var bottom_right: VBoxContainer = _stack("BottomRight", Control.PRESET_BOTTOM_RIGHT, EDGE)
	var ammo := HudAmmoPanel.new()
	_add(bottom_right, ammo, "AmmoPanel", Control.SIZE_SHRINK_END)
	ammo.setup(_ctx)
	var bottom_left: VBoxContainer = _stack("BottomLeft", Control.PRESET_BOTTOM_LEFT, EDGE)
	var hints := HudKeyHints.new()
	_add(bottom_left, hints, "KeyHints", Control.SIZE_SHRINK_BEGIN)
	hints.setup(_ctx)


func _add_bottom_panels(p_match: Match) -> void:
	var bottom: VBoxContainer = _stack("Bottom", Control.PRESET_CENTER_BOTTOM, EDGE + 8.0)
	var picker := HudLoadoutPicker.new()
	_add(bottom, picker, "LoadoutPicker", Control.SIZE_SHRINK_CENTER)
	picker.setup(_ctx)
	var out_banner := HudOutBanner.new()
	_add(bottom, out_banner, "OutBanner", Control.SIZE_SHRINK_CENTER)
	out_banner.setup(_ctx, p_match.comebacks if p_match != null else null)
	var back_in := HudBackInBanner.new()
	_add(bottom, back_in, "BackInBanner", Control.SIZE_SHRINK_CENTER)
	back_in.setup(_ctx)
	var strip := HudMarkerStrip.new()
	_add(bottom, strip, "MarkerStrip", Control.SIZE_SHRINK_CENTER)
	strip.setup(_ctx)
	var toast := HudToast.new()
	_add(bottom, toast, "Toast", Control.SIZE_SHRINK_CENTER)
	toast.setup(_ctx)


## The crosshair, the arrows, the countdown and the round card share the middle. The
## scoreboard covers it.
func _add_centre_panels() -> void:
	var scope := HudScopeOverlay.new()
	scope.name = "ScopeOverlay"
	scope.set_anchors_preset(Control.PRESET_FULL_RECT)
	_centre.add_child(scope)
	scope.setup(_ctx)
	var flash := HudHitFlash.new()
	flash.name = "HitFlash"
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_centre.add_child(flash)
	flash.setup(_ctx)
	var waypoint := HudWaypoint.new()
	waypoint.name = "Waypoint"
	waypoint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_centre.add_child(waypoint)
	waypoint.setup(_ctx)
	var crosshair := HudCrosshair.new()
	crosshair.name = "Crosshair"
	_centre.add_child(crosshair)
	crosshair.setup(_ctx)
	_centre_on_screen(crosshair, HudCrosshair.EXTENT)
	var countdown := HudCountdown.new()
	countdown.name = "Countdown"
	countdown.set_anchors_preset(Control.PRESET_FULL_RECT)
	_centre.add_child(countdown)
	countdown.setup(_ctx)
	var card := HudRoundCard.new()
	card.name = "RoundCard"
	card.anchor_right = 1.0
	card.anchor_top = CARD_TOP
	card.anchor_bottom = CARD_BOTTOM
	_centre.add_child(card)
	card.setup(_ctx)


## Pins a square piece so its own middle is the exact middle of the screen, where shots go.
func _centre_on_screen(piece: Control, extent: float) -> void:
	piece.anchor_left = 0.5
	piece.anchor_right = 0.5
	piece.anchor_top = 0.5
	piece.anchor_bottom = 0.5
	piece.offset_left = -extent * 0.5
	piece.offset_right = extent * 0.5
	piece.offset_top = -extent * 0.5
	piece.offset_bottom = extent * 0.5


func _build_scoreboard() -> void:
	_scoreboard = HudScoreboard.new()
	_scoreboard.name = "Scoreboard"
	_scoreboard.process_mode = Node.PROCESS_MODE_PAUSABLE
	_scoreboard.anchor_right = 1.0
	_scoreboard.anchor_top = BOARD_TOP
	_scoreboard.anchor_bottom = BOARD_BOTTOM
	add_child(_scoreboard)
	_scoreboard.setup(_ctx)
	_scoreboard.visibility_changed.connect(_on_scoreboard_toggled)


func _build_menus(p_match: Match) -> void:
	var pause := HudPauseMenu.new()
	pause.name = "PauseMenu"
	pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(pause)
	pause.setup(_ctx, p_match, _gate)
	var over := HudMatchOverPanel.new()
	over.name = "MatchOverPanel"
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(over)
	over.setup(_ctx, p_match, _gate)
	HudTabGuard.install(self, _ctx, _gate)


func _layer(layer_name: String, parent: Control) -> Control:
	var layer := Control.new()
	layer.name = layer_name
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(layer)
	return layer


## A column pinned to one edge or corner that grows away from it as panels appear.
func _stack(stack_name: String, preset: Control.LayoutPreset, margin: float) -> VBoxContainer:
	var stack := VBoxContainer.new()
	stack.name = stack_name
	stack.add_theme_constant_override(&"separation", 6)
	_base.add_child(stack)
	stack.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, int(margin))
	var at_top: bool = preset == Control.PRESET_CENTER_TOP or preset == Control.PRESET_TOP_RIGHT
	var at_bottom: bool = not at_top and preset != Control.PRESET_TOP_LEFT
	stack.grow_vertical = Control.GROW_DIRECTION_BEGIN if at_bottom else Control.GROW_DIRECTION_END
	stack.alignment = BoxContainer.ALIGNMENT_END if at_bottom else BoxContainer.ALIGNMENT_BEGIN
	# Grow away from the edge the column is pinned to, or both ways from the middle.
	stack.grow_horizontal = Control.GROW_DIRECTION_BOTH
	if preset == Control.PRESET_TOP_RIGHT or preset == Control.PRESET_BOTTOM_RIGHT:
		stack.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	elif preset == Control.PRESET_BOTTOM_LEFT or preset == Control.PRESET_TOP_LEFT:
		stack.grow_horizontal = Control.GROW_DIRECTION_END
	return stack


func _add(stack: VBoxContainer, panel: Control, panel_name: String, across: int) -> void:
	panel.name = panel_name
	panel.size_flags_horizontal = across
	stack.add_child(panel)


## The scoreboard is wide enough to reach the feed of tags and the roster strip, so both of
## them and the middle of the screen step aside for as long as it is held.
func _on_scoreboard_toggled() -> void:
	for piece: Control in [_centre, _feed, _roster] as Array[Control]:
		piece.visible = not _scoreboard.visible


## The end screen carries the result itself, so the play layer steps aside for it.
func _on_match_over(_result: int) -> void:
	_base.visible = false
