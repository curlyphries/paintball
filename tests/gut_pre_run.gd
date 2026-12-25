extends GutHookScript
## Runs once before the unit tests: gives them a file of their own for the marker the player
## likes to bring, so no test ever reads or changes the player's real pick.

const TEST_PREFS := "user://unit_test_prefs.cfg"


func run() -> void:
	if FileAccess.file_exists(TEST_PREFS):
		DirAccess.remove_absolute(TEST_PREFS)
	GameSettings.prefs_path = TEST_PREFS
	GameSettings.marker_key = &""
