class_name RoomEntry
extends RefCounted
## Asks the relay for a room, a new one or the one with a code, and not twice while it has
## not answered. What the relay says to it arrives through NetworkManager.

## The relay said nothing at all. It can be asked again now.
signal gave_up

const ANSWER_MSEC := 6000

var _busy: bool = false
var _asked_msec: int = 0


func _init() -> void:
	NetworkManager.room_created.connect(_on_answered.unbind(2))
	NetworkManager.room_joined.connect(_on_answered.unbind(2))
	NetworkManager.error_received.connect(_on_answered.unbind(1))
	NetworkManager.disconnected_from_server.connect(_on_answered)


## Makes a room with this machine as its host.
func create(player_name: String) -> void:
	if _begin():
		NetworkManager.create_room(player_name)


## Joins the room with this code.
func join(code: String, player_name: String) -> void:
	if _begin():
		NetworkManager.join_room(code, player_name)


## True from create() or join() until the relay has answered or the wait is over.
func is_busy() -> bool:
	return _busy


## Call every frame with Time.get_ticks_msec(). Gives up on a relay that never answers.
func tick(now_msec: int) -> void:
	if _busy and now_msec - _asked_msec >= ANSWER_MSEC:
		_busy = false
		gave_up.emit()


func _begin() -> bool:
	if _busy:
		return false
	_busy = true
	_asked_msec = Time.get_ticks_msec()
	return true


func _on_answered() -> void:
	_busy = false
