class_name RoomOptionRows
extends RefCounted
## The host's choices drawn as rows in the room screen's grid, two to a line.

var _choices: LobbyChoices
var _rows: Dictionary[StringName, MenuOptionRow] = {}


func _init(choices: LobbyChoices, grid: GridContainer) -> void:
	_choices = choices
	for key: StringName in LobbyChoices.KEYS:
		var row := MenuOptionRow.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if key == LobbyChoices.TAGGED:
			# Both of this row's choices are wider than the box a choice sits in.
			row.wrap_long_choices()
		row.selection_changed.connect(_on_picked.bind(key))
		grid.add_child(row)
		_rows[key] = row


## Redraws every row from the room, so one change can't leave another stale. A row that
## would do nothing in the chosen mode is left out.
func refresh() -> void:
	for key: StringName in LobbyChoices.KEYS:
		_rows[key].visible = _choices.offered(key)
		_rows[key].set_title(_choices.title(key))
		_rows[key].set_hint(_choices.hint(key))
		_rows[key].set_choices(_choices.labels(key), PackedStringArray(), _choices.picked(key))


## Adds the rows to the screen's two focus columns as the grid lays them out: two to a
## line, hidden ones skipped. A row left alone on the last line is in both columns. With
## `side_by_side` false there is nowhere above to step across to the second column, so
## the rows are walked as one list.
func add_to_columns(left: Array[Control], right: Array[Control], side_by_side: bool) -> void:
	var shown: Array[Control] = []
	for key: StringName in LobbyChoices.KEYS:
		if _rows[key].visible:
			shown.append(_rows[key])
	var step: int = 2 if side_by_side else 1
	for index: int in range(0, shown.size(), step):
		left.append(shown[index])
		right.append(shown[mini(index + step - 1, shown.size() - 1)])


func _on_picked(index: int, key: StringName) -> void:
	_choices.pick(key, index)
