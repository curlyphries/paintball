class_name NetStats
extends RefCounted
## Counts what one machine sends and how far its copies of the bots are from the host's.
## The tests and the debug overlay read these.

const WINDOW_MSEC := 1000

var sent_total: int = 0
var received_total: int = 0
## The most messages sent inside any one second. The relay drops everything past 60.
var sent_peak_per_second: int = 0
## Messages this machine chose not to send to stay under the relay's cap.
var held_back: int = 0
## Metres between where a bot was drawn here and where the host said it was, at the
## moment the host's message arrived. The worst case and the running average.
var bot_error_max: float = 0.0
## Shots from other machines that were flown here, and ones ShotGate turned away.
var shots_flown: int = 0
var shots_refused: int = 0
## Returns to play that were not believed: too soon after the tag, or at a place a body
## could not have come back at. And the ones that were.
var returns_refused: int = 0
var returns_believed: int = 0
## How many of the refused ones were refused for where they landed, not for when.
var returns_misplaced: int = 0
var bot_error_samples: int = 0

var _bot_error_sum: float = 0.0
var _sent_at: Array[int] = []


## "returns_refused=0 returns_misplaced=0 returns_believed=14", for the online test's
## summary line.
func returns_summary() -> String:
	return (
		"returns_refused=%d returns_misplaced=%d returns_believed=%d"
		% [returns_refused, returns_misplaced, returns_believed]
	)


## How many messages went out in the second ending at now_msec.
func sent_in_last_second(now_msec: int) -> int:
	while not _sent_at.is_empty() and now_msec - _sent_at[0] >= WINDOW_MSEC:
		_sent_at.pop_front()
	return _sent_at.size()


func note_sent(now_msec: int) -> void:
	sent_total += 1
	_sent_at.append(now_msec)
	sent_peak_per_second = maxi(sent_peak_per_second, sent_in_last_second(now_msec))


func note_bot_error(metres: float) -> void:
	bot_error_max = maxf(bot_error_max, metres)
	_bot_error_sum += metres
	bot_error_samples += 1


func bot_error_average() -> float:
	return 0.0 if bot_error_samples == 0 else _bot_error_sum / float(bot_error_samples)
