class_name LobbyWatch
extends RefCounted
## What a machine in the lobby can tell about the rest of the room from what it hears:
## whether the host has gone quiet, and whether a match is being played without it.
## It also paces the asking of a machine that should be in that match and isn't.

## A lobby host says something every two seconds. This long without a word from it and
## a guest is offered the room.
const HOST_QUIET_SECONDS := 10.0
## A host in a match sends the score every two seconds. This long without one and
## whatever match there was is taken to be over.
const MATCH_QUIET_SECONDS := 6.0
## One frame never counts for more than this, so a machine that was itself frozen
## doesn't wake up believing everybody else has been silent all that time.
const MAX_STEP := 0.25
## A machine left in the lobby while a match runs asks for the start again this often.
const ASK_SECONDS := 3.0

var _host_quiet: float = 0.0
var _match_quiet: float = 0.0
var _match_live: bool = false
var _asking: bool = false
var _since_ask: float = 0.0


## Anything at all arrived from the host.
func heard_host() -> void:
	_host_quiet = 0.0


## The host's score snapshot arrived. live is false once it shows the result.
func heard_match(live: bool) -> void:
	_match_live = live
	_match_quiet = 0.0


## A match began (or this machine just walked out of one) and nothing has said it ended.
func match_started() -> void:
	heard_match(true)


func match_over() -> void:
	_match_live = false


func host_is_quiet() -> bool:
	return _host_quiet >= HOST_QUIET_SECONDS


func match_is_running() -> bool:
	return _match_live


## This machine may have missed the start of the match that is running. soon makes the
## first asking happen on the next frame instead of after the usual wait.
func start_asking(soon: bool) -> void:
	if _asking:
		return
	_asking = true
	_since_ask = ASK_SECONDS if soon else 0.0


## The start arrived, or the answer was that this machine has no place in the match.
func stop_asking() -> void:
	_asking = false


## Call every frame. Returns true when it is time to ask the host for the start again.
func tick(delta: float) -> bool:
	var step: float = minf(delta, MAX_STEP)
	_host_quiet += step
	if not _match_live:
		return false
	_match_quiet += step
	if _match_quiet >= MATCH_QUIET_SECONDS:
		_match_live = false
		return false
	if not _asking:
		return false
	_since_ask += step
	if _since_ask < ASK_SECONDS:
		return false
	_since_ask = 0.0
	return true
