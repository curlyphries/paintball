extends Control
## The front door: one list of things to do. Everything on it is a scene of its own.

const LOBBY_SCENE := "res://scenes/lobby.tscn"
## Set on the scene tree's root once an invite link has been followed, so coming back
## from the room shows this menu instead of bouncing to the room again.
const INVITE_FOLLOWED := &"invite_link_followed"

## The room code the game was opened with. Empty means "ask the page address". Tests set
## this before the menu enters the tree, to stand in for a `?code=ABC234` link.
var invite_code: String = ""
## The list on the front page.
var entries: MainMenuEntries

@onready var _list: Control = $Center/Panel/Column/List


func _ready() -> void:
	# The saved loudness and the fixed movement stick, before anything is heard or shown.
	AudioPrefs.load_and_apply()
	MoveStick.restore()
	var code: String = invite_code if invite_code != "" else RoomLinks.code_from_page()
	if code != "" and not get_tree().root.has_meta(INVITE_FOLLOWED):
		# A friend's link (?code=ABC234) goes straight to the room. The lobby reads the
		# code itself, and nothing here stands between the player and joining.
		get_tree().root.set_meta(INVITE_FOLLOWED, true)
		get_tree().change_scene_to_file.call_deferred(LOBBY_SCENE)
		return
	entries = MainMenuEntries.install(_list)
