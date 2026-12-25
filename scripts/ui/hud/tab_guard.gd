class_name HudTabGuard
extends Node
## Tells the game's page while a match is on, so the browser asks before the tab closes,
## and says in a line on screen when the browser's shortcut keys change hands.

## How often the page is asked what is true. It changes when the player does something
## in the browser (leaves fullscreen), which the game hears about no other way.
const CHECK_SECONDS := 0.5

var _ctx: MatchContext
var _keys: BrowserKeys
var _on: bool = false
var _was_locked: bool = false
var _was_waiting: bool = false
var _since_check: float = 0.0


## Adds the guard and the card that goes with it to a match's HUD. `keys` and
## `prefs_path` are for tests: left out, they are the real page and the player's own file.
static func install(
	hud: Control,
	ctx: MatchContext,
	gate: HudModalGate,
	keys: BrowserKeys = null,
	prefs_path: String = BrowserPrefs.PATH
) -> HudTabGuard:
	var page: BrowserKeys = keys if keys != null else BrowserKeys.new()
	var guard := HudTabGuard.new()
	guard.name = "TabGuard"
	hud.add_child(guard)
	guard.setup(ctx, page)
	var card := HudTabGuardCard.new()
	card.name = "TabGuardCard"
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.add_child(card)
	card.setup(ctx, gate, page, prefs_path)
	card.begin.call_deferred()
	return guard


func setup(ctx: MatchContext, keys: BrowserKeys) -> void:
	_ctx = ctx
	_keys = keys
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(keys.available())
	_set_on(true)
	ctx.events.match_over.connect(_on_match_over)


func _exit_tree() -> void:
	_set_on(false)


func _process(delta: float) -> void:
	_since_check += delta
	if _since_check < CHECK_SECONDS or not _on:
		return
	_since_check = 0.0
	var words: PackedStringArray = _keys.words()
	var locked: bool = words.has(BrowserKeys.LOCKED)
	var waiting: bool = words.has(BrowserKeys.WAITING)
	if locked != _was_locked:
		_ctx.events.toast.emit(TabGuardWords.LOCKED if locked else TabGuardWords.UNLOCKED)
	elif waiting and not _was_waiting:
		_ctx.events.toast.emit(TabGuardWords.WAITING)
	_was_locked = locked
	_was_waiting = waiting


func _set_on(on: bool) -> void:
	if on == _on or _keys == null:
		return
	_on = on
	_keys.set_match(on)


## The result screen is a menu: leaving from there loses nothing.
func _on_match_over(_result: int) -> void:
	_set_on(false)
