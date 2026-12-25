extends GutTest
## Shared by the tests of the room screen: the real scene, outside a room or in one of two
## players as the host or a guest, with nothing behind it. Every test starts with no room.

const LOBBY_SCENE: PackedScene = preload("res://scenes/lobby.tscn")
const HOST := 1
const GUEST := 2
const FOOTER := "Margin/Panel/Column/Footer/"
const ROOM := "Margin/Panel/Column/Room/"
const CONNECT := "Margin/Panel/Column/Connect/"

var _lobby: Control


func after_each() -> void:
	NetworkManager.ws = null
	NetworkManager._connected = false
	NetworkManager.set_process(true)
	NetworkManager._reset_state()


func _open() -> void:
	_lobby = LOBBY_SCENE.instantiate() as Control
	add_child_autofree(_lobby)


## Opens the lobby as if this machine were already in a two-player room.
func _open_in_room(local_id: int) -> void:
	NetworkManager.room_code = "TEST01"
	NetworkManager.local_player_id = local_id
	NetworkManager.local_player_name = "P%d" % local_id
	NetworkManager.host_id = HOST
	NetworkManager.is_host = local_id == HOST
	NetworkManager.players = [
		{"id": 1.0, "name": "P1", "isHost": true}, {"id": 2.0, "name": "P2", "isHost": false}
	]
	_look_connected()
	_open()


## Nothing polls the socket, so nobody finds out that there is no relay behind it.
func _look_connected() -> void:
	NetworkManager.set_process(false)
	NetworkManager.ws = WebSocketPeer.new()
	NetworkManager._connected = true


func _node(path: String) -> Control:
	return _lobby.get_node(path.trim_suffix("/")) as Control


func _focused() -> Control:
	return _lobby.get_viewport().gui_get_focus_owner()


func _status() -> String:
	return (_lobby.get_node("Margin/Panel/Column/Status") as Label).text


## The names of the controls met by pressing one direction `steps` times.
func _walk(from: Control, side: Side, steps: int) -> Array[String]:
	var seen: Array[String] = [String(from.name)]
	var here: Control = from
	for step: int in steps - 1:
		here = here.find_valid_focus_neighbor(side)
		if here == null:
			break
		seen.append(String(here.name))
	return seen


## No control on screen is a dead end: up and down always lead somewhere visible.
func _check_every_control_can_be_left() -> void:
	var checked: int = 0
	for control: Control in _focusable(_lobby):
		checked += 1
		for side: Side in [SIDE_TOP, SIDE_BOTTOM]:
			var next: Control = control.find_valid_focus_neighbor(side)
			assert_not_null(next, "%s has nowhere to go" % control.name)
			if next != null:
				assert_true(next.is_visible_in_tree(), "%s leads off screen" % control.name)
				assert_ne(next, control, "%s is a dead end" % control.name)
	assert_gt(checked, 2)


func _focusable(node: Node) -> Array[Control]:
	var found: Array[Control] = []
	var control := node as Control
	if control != null and control.is_visible_in_tree() and control.focus_mode == Control.FOCUS_ALL:
		if not (control is Button and (control as Button).disabled):
			found.append(control)
	for child: Node in node.get_children():
		found.append_array(_focusable(child))
	return found
