class_name RoomChoiceRules
extends Resource
## The steps a host can pick from for match length and score to win, mode by mode. One
## file: data/room_choices.tres.

const PATH := "res://data/room_choices.tres"

## Mode key to the lengths on offer, in minutes. In a mode played in rounds this is how
## long one round may last. A mode that isn't listed gets no length row.
@export var length_minutes: Dictionary[StringName, PackedInt32Array] = {}
## Mode key to the scores on offer. In a mode played in rounds this is rounds to win. A
## mode that isn't listed gets no score row: the number would mean nothing there.
@export var score_steps: Dictionary[StringName, PackedInt32Array] = {}
## Mode key to what one point is called on the row: "tag", "round".
@export var score_words: Dictionary[StringName, String] = {}


## The rules from data/room_choices.tres, or empty ones (no rows) if the file is missing.
static func load_default() -> RoomChoiceRules:
	var rules: RoomChoiceRules = null
	if ResourceLoader.exists(PATH):
		rules = load(PATH) as RoomChoiceRules
	return rules if rules != null else RoomChoiceRules.new()


func lengths_for(mode_key: StringName) -> PackedInt32Array:
	return length_minutes.get(mode_key, PackedInt32Array())


func scores_for(mode_key: StringName) -> PackedInt32Array:
	return score_steps.get(mode_key, PackedInt32Array())


func score_word(mode_key: StringName) -> String:
	return score_words.get(mode_key, "point")
