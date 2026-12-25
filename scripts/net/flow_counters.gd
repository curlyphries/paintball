class_name FlowCounters
extends RefCounted
## Two running numbers every machine in a match keeps, so a snapshot of the score can be
## told from an older one: how many snapshots there have been and how many tags.

## A new host starts this far past the last number it saw, so its snapshots are never
## mistaken for old ones by a machine that had heard more than it had.
const HOST_CHANGE_JUMP := 1000

## The number of the last snapshot this machine sent (host) or took (follower).
var sequence: int = 0
## Tags this machine has applied, set level with the host's count whenever a snapshot is taken.
var tag_count: int = 0


func next_sequence() -> int:
	sequence += 1
	return sequence


## This machine just became the host.
func take_over() -> void:
	sequence += HOST_CHANGE_JUMP
