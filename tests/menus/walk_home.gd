class_name WalkHome
extends RefCounted
## Gives a walk test a save folder of its own, by starting the game again with user://
## moved to a new, empty folder. The player's own save folder is never read or written.

## Set for the copy of the game that walks: the folder its saves are kept under.
const HOME_VARIABLE := "PAINTBALL_WALK_HOME"
const FOLDER_PREFIX := "paintball_walk_"
const POLL_MSEC := 50
const NOT_MOVED := (
	"[menus] FAILED: the walk could not get a save folder of its own, so it did not run. "
	+ "Nothing was touched. (%s)"
)


## True in the copy of the game whose user:// really is the walk's own folder.
static func is_here() -> bool:
	var home: String = OS.get_environment(HOME_VARIABLE)
	return not home.is_empty() and OS.get_user_data_dir().simplify_path().begins_with(home)


## Starts the game again with the same arguments and a new save folder, waits for it and
## returns its exit code. Whatever that copy prints shows up as this one's output.
static func run_again(tree: SceneTree) -> int:
	var arguments: PackedStringArray = own_arguments()
	var why: String = ""
	if not OS.get_environment(HOME_VARIABLE).is_empty():
		why = "this system does not let the save folder be moved"
	elif arguments.is_empty():
		why = "the game's own start command could not be read"
	if not why.is_empty():
		print(NOT_MOVED % why)
		return 1
	var home: String = (
		OS
		. get_temp_dir()
		. path_join("%s%d_%d" % [FOLDER_PREFIX, OS.get_process_id(), Time.get_ticks_usec()])
		. simplify_path()
	)
	if DirAccess.make_dir_recursive_absolute(home) != OK:
		print(NOT_MOVED % "no temporary folder could be made")
		return 1
	OS.set_environment(HOME_VARIABLE, home)
	# Godot keeps user:// under this folder on Linux, which is where the tests run.
	OS.set_environment("XDG_DATA_HOME", home)
	var pid: int = OS.create_process(OS.get_executable_path(), arguments)
	if pid <= 0:
		print(NOT_MOVED % "the second copy of the game did not start")
		remove_folder(home)
		return 1
	while OS.is_process_running(pid):
		OS.delay_msec(POLL_MSEC)
		await tree.process_frame
	remove_folder(home)
	return OS.get_process_exit_code(pid)


## Everything after the program name on this copy's command line, engine options included
## (Godot's own list leaves those out). Empty if it cannot be read.
static func own_arguments() -> PackedStringArray:
	var arguments: PackedStringArray = []
	var file: FileAccess = FileAccess.open("/proc/self/cmdline", FileAccess.READ)
	if file == null:
		return arguments
	var bytes: PackedByteArray = file.get_buffer(65536)
	var start: int = 0
	for index: int in bytes.size():
		if bytes[index] == 0:
			arguments.append(bytes.slice(start, index).get_string_from_utf8())
			start = index + 1
	if not arguments.is_empty():
		arguments.remove_at(0)
	return arguments


## Deletes a walk's folder and all that is in it. Refuses any folder this script did not
## name itself, so a wrong path can never reach a real save.
static func remove_folder(folder: String) -> void:
	if not folder.get_file().begins_with(FOLDER_PREFIX) and not _inside_a_walk_folder(folder):
		push_warning("WalkHome: left %s alone, it is not a walk folder" % folder)
		return
	var dir: DirAccess = DirAccess.open(folder)
	if dir == null:
		return
	dir.include_hidden = true
	for sub: String in dir.get_directories():
		remove_folder(folder.path_join(sub))
	for file_name: String in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(folder)


static func _inside_a_walk_folder(folder: String) -> bool:
	for part: String in folder.simplify_path().split("/"):
		if part.begins_with(FOLDER_PREFIX):
			return true
	return false
