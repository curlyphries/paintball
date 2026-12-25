class_name NetKeys
extends RefCounted
## The name of every field a game message carries on the wire. Packing and unpacking both
## read the names from here, so each one is spelled in exactly one place.

const KIND := "t"

const ID := "id"
const POSITION := "p"
const YAW := "y"
const PITCH := "h"
const FLAGS := "f"
const WEAPON := "w"
const ORIGIN := "o"
const DIRECTIONS := "d"
const BY := "by"
const PROTO := "proto"
const NAME := "name"
const TEAM := "team"
const OPTIONS := "opts"
const TEAMS := "teams"
const VERSIONS := "v"
const ROSTER := "roster"
const SEED := "seed"
const NUMBER := "n"
const COUNTDOWN := "cd"
const SPOTS := "spots"
const BOT_ROWS := "b"
const BOT_SHOTS := "s"
const BOT_TAGS := "g"
const BOT_RETURNS := "r"
const SCORES := "s"
const PERSONAL := "personal"
const CLOCK := "c"
const PHASE := "ph"
const ROUND_RESULT := "rr"
const MATCH_RESULT := "mr"
const SEQUENCE := "q"
const TAG_COUNT := "tc"
const BOT_RUN := "br"

## The host's choices, inside OPTIONS.
const OPT_MODE := "mode"
const OPT_MAP := "map"
const OPT_BOTS := "bots"
const OPT_SIZE := "size"
const OPT_SCORE := "score"
const OPT_TIME := "time"
## Where a tagged body comes back: 0 somewhere new, 1 at its own base.
const OPT_TAGGED := "tagged"

## Inside ROSTER. These have to match what TeamRoster.to_dict() writes, which a unit test checks.
const MEMBERS := "members"
const COLOR := "color"
const BOT := "bot"
