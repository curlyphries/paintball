extends GutTest
## WalkHome: a menu walk only ever runs in a save folder of its own, and the helper that
## clears such a folder away cannot be pointed at anything else.

const KEEP := "user://test_walk_home_keep"
const WALK := "user://paintball_walk_test_folder"


func after_each() -> void:
	for folder: String in [KEEP, WALK, WALK + "/godot"]:
		var path: String = ProjectSettings.globalize_path(folder)
		for file_name: String in DirAccess.get_files_at(path):
			DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(WALK + "/godot"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(WALK))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(KEEP))


func test_the_unit_tests_are_not_in_a_walk_folder() -> void:
	assert_false(WalkHome.is_here(), "only the second copy a walk starts is")


func test_the_games_own_start_command_can_be_read_back_with_its_engine_options() -> void:
	var arguments: PackedStringArray = WalkHome.own_arguments()
	assert_true(arguments.has("--headless"), "the option Godot's own list leaves out")
	assert_false(arguments[0].ends_with(OS.get_executable_path().get_file()), "no program name")


func test_a_folder_that_is_not_a_walks_is_never_deleted() -> void:
	var folder: String = ProjectSettings.globalize_path(KEEP)
	DirAccess.make_dir_recursive_absolute(folder)
	FileAccess.open(folder.path_join("prefs.cfg"), FileAccess.WRITE).store_string("mine")
	WalkHome.remove_folder(folder)
	assert_push_warning("it is not a walk folder")
	assert_true(FileAccess.file_exists(folder.path_join("prefs.cfg")))


func test_a_walks_own_folder_is_cleared_away_with_all_that_is_in_it() -> void:
	var folder: String = ProjectSettings.globalize_path(WALK)
	DirAccess.make_dir_recursive_absolute(folder.path_join("godot"))
	FileAccess.open(folder.path_join("godot/prefs.cfg"), FileAccess.WRITE).store_string("x")
	FileAccess.open(folder.path_join("top.cfg"), FileAccess.WRITE).store_string("x")
	WalkHome.remove_folder(folder)
	assert_false(DirAccess.dir_exists_absolute(folder))
