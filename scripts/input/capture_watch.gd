class_name CaptureWatch
extends RefCounted
## Notices when the mouse stops being captured without the game asking for it. In a browser
## the Esc that frees the mouse never reaches the game, so this is the only way to know the
## player has stepped out and the pause menu should open.

## Says whether the game has the mouse right now. A test with no display puts its own here.
var is_captured: Callable = func() -> bool: return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

var _was_captured: bool = false


## True on the frame the capture was lost. blocked is true while a menu is open, which
## frees the mouse on purpose.
func lost(blocked: bool) -> bool:
	var captured: bool = is_captured.call()
	var dropped: bool = _was_captured and not captured and not blocked
	_was_captured = captured
	return dropped
