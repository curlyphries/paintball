class_name TypingGuard
extends Node
## Keeps somebody who is typing from pressing a button they have not seen yet. A text box
## can go in the middle of a word, and the next space would press whatever has the focus
## by then. Whoever brings up such a button leaves it switched off while this holds: for a
## second, and each letter that is typed starts that second again.

## The second is over: the button can be switched on.
signal let_go

const SECONDS := 1.0
## The first frame of a new screen can take a long time. It counts as this much.
const LONGEST_FRAME := 0.1

var _left: float = 0.0


func _init() -> void:
	name = "TypingGuard"


func _ready() -> void:
	_listen(is_holding())


func _process(delta: float) -> void:
	_left -= minf(delta, LONGEST_FRAME)
	if _left <= 0.0:
		_listen(false)
		let_go.emit()


## A letter: they have not looked up yet. A space or Enter does not count. Somebody who
## waits for the button to work presses those, and that must not keep it shut. Nor does a
## key that is held down, such as W by somebody who still ran when the match ended.
func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.unicode > KEY_SPACE:
		_left = SECONDS


## Starts the second, or starts it again.
func hold() -> void:
	_left = SECONDS
	_listen(true)


func is_holding() -> bool:
	return _left > 0.0


func _listen(on: bool) -> void:
	set_process(on)
	set_process_input(on)
