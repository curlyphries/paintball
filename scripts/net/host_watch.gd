class_name HostWatch
extends RefCounted
## Notices when the host has gone quiet and asks the relay for a new one. A browser tab
## in the background keeps its connection but stops sending, and every bot would freeze.

## Seconds without a bots or score message before asking. The score alone comes every two.
const QUIET_SECONDS := 5.0
## Before the first round the host may still be loading the map, so give it longer.
const QUIET_SECONDS_WAITING := 15.0
const ASK_AGAIN_SECONDS := 2.0

## How many times this machine has asked. For the tests.
var claims_sent: int = 0

var _quiet: float = 0.0
var _since_ask: float = ASK_AGAIN_SECONDS


## A host-only message just arrived.
func heard() -> void:
	_quiet = 0.0
	_since_ask = ASK_AGAIN_SECONDS


## Call every physics frame on machines that are not the host.
func tick(delta: float, phase: MatchStage.Phase) -> void:
	if phase == MatchStage.Phase.MATCH_OVER:
		return
	_quiet += delta
	var limit: float = QUIET_SECONDS
	if phase == MatchStage.Phase.WAITING:
		limit = QUIET_SECONDS_WAITING
	if _quiet < limit:
		return
	_since_ask += delta
	if _since_ask < ASK_AGAIN_SECONDS:
		return
	_since_ask = 0.0
	claims_sent += 1
	# The relay decides, by its own clock. If it agrees, this machine becomes the host.
	NetworkManager.claim_host()
