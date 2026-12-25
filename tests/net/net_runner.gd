extends Node
## Entry scene for one machine of the online test. It starts itself again with a save folder
## of its own (WalkHome), hangs a driver on the scene tree's root, where it survives scene
## changes, and then opens the lobby like a player would.
##   godot --headless res://tests/net/net_runner.tscn -- role=host relay=ws://127.0.0.1:PORT ...
## See tests/net/net_driver.gd for the arguments and tools/net_test.sh for the whole test.

const DRIVER: GDScript = preload("res://tests/net/net_driver.gd")
const LOBBY_SCENE := "res://scenes/lobby.tscn"


func _ready() -> void:
	if not WalkHome.is_here():
		get_tree().quit(await WalkHome.run_again(get_tree()))
		return
	var driver: Node = DRIVER.new()
	driver.name = "NetTestDriver"
	get_tree().root.add_child.call_deferred(driver)
	get_tree().change_scene_to_file.call_deferred(LOBBY_SCENE)
