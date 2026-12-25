extends Node
## Stands in for the main menu when a HUD test leaves a match, so the test can end cleanly.


func _ready() -> void:
	var ok: bool = not get_tree().paused
	print("[hud] ok: left the match for the return scene" if ok else "[hud] FAIL: tree left paused")
	print("[hud] PASS" if ok else "[hud] FAILED (1)")
	get_tree().quit(0 if ok else 1)
