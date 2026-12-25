class_name LateSave
extends Node
## Holds a save back until the player has stopped changing a setting for a moment, so a
## dragged slider writes its file once and not on every step. In a browser each write is a
## sync to the browser's storage, which is slow enough to feel.

## How long nothing has to change before the save happens by itself.
const WAIT_SECONDS := 0.3
## The player may be about to leave: the window is closing or has lost focus.
const LEAVING: Array[int] = [
	NOTIFICATION_WM_CLOSE_REQUEST,
	NOTIFICATION_APPLICATION_FOCUS_OUT,
	NOTIFICATION_WM_WINDOW_FOCUS_OUT,
]

var _save: Callable
var _left: float = 0.0
var _owed: bool = false


## `save` is what writes the file. It takes nothing.
func _init(save: Callable) -> void:
	_save = save
	set_process(false)


## A setting changed. It is saved once nothing has changed for WAIT_SECONDS.
func touch() -> void:
	_owed = true
	_left = WAIT_SECONDS
	set_process(true)


## Saves now if a save is owed. Call when the player lets go, moves on or leaves.
func flush() -> void:
	if not _owed:
		return
	_owed = false
	set_process(false)
	_save.call()


func is_owed() -> bool:
	return _owed


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		flush()


func _exit_tree() -> void:
	flush()


func _notification(what: int) -> void:
	if LEAVING.has(what):
		flush()
