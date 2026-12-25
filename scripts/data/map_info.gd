class_name MapInfo
extends Resource
## Menu entry for one map and what it supports.

@export var key: StringName = &"warehouse"
@export var display_name: String = "Warehouse"
@export_multiline var description: String = ""
@export_file("*.tscn") var scene_path: String = ""
## ModeConfig keys this map has the markers for.
@export var supported_modes: Array[StringName] = []
@export var max_team_size: int = 5


func supports(mode_key: StringName) -> bool:
	return supported_modes.has(mode_key)
