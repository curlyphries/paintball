class_name NetOutbox
extends RefCounted
## The one door every match message leaves through, so they can be counted and capped.

## The relay drops everything past 60 a second without telling the sender. Stop well
## short of that, and give up the messages that can be lost (a shot's picture) first.
const SOFT_CAP := 45

var stats: NetStats


func _init(p_stats: NetStats) -> void:
	stats = p_stats


## Sends a message to everyone else in the room. A message that is not vital is held
## back when this machine is close to the relay's cap. Returns false if it was held back.
func send(message: Dictionary, vital: bool = true) -> bool:
	var now: int = Time.get_ticks_msec()
	if not vital and stats.sent_in_last_second(now) >= SOFT_CAP:
		stats.held_back += 1
		return false
	stats.note_sent(now)
	NetworkManager.send_game_data(message)
	return true
