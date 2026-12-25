extends RefCounted
## For tests that press a button as soon as it is there. A screen that has just opened, or a
## button that has just asked "sure?", takes no press for a moment (ClickGuard.hold_screen).
## This waits that moment out, like a player who looks before they press. With nothing held it
## doesn't wait.


static func until_ready(tree: SceneTree) -> void:
	while _is_one_holding(tree):
		await tree.process_frame


static func _is_one_holding(tree: SceneTree) -> bool:
	for guard: Node in tree.root.find_children("ClickGuard", "", true, false):
		if guard.is_processing_input():
			return true
	return false
