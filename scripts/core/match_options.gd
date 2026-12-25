class_name MatchOptions
extends RefCounted
## What the player picked for this match. Built by the menu or the lobby, read by Match.

## Where a tagged body comes back, in a mode that lets it. Either way it vanishes in a
## puff of paint where it was tagged. SOMEWHERE_NEW: it comes back at a fresh place on
## the map, away from the other side. AT_BASE: it comes back at its own base.
enum WhenTagged { SOMEWHERE_NEW, AT_BASE }

var mode_key: StringName = &"tdm"
var map_key: StringName = &"warehouse"
var bot_profile_key: StringName = &"normal"
## 0 keeps the mode's own team size.
var team_size: int = 0
## 0 keeps the mode's own target score.
var score_to_win: int = 0
## Negative keeps the mode's own clock. 0 means no clock.
var time_limit_seconds: int = -1
var fill_bots: bool = true
## The same for everybody in the match, people and bots. Online it is the host's choice.
var when_tagged: WhenTagged = WhenTagged.SOMEWHERE_NEW
## Negative keeps the mode's own hold before the player comes back in. 0 means no hold.
var return_hold_seconds: float = -1.0
## Paint takes the shooter's team colour. Off uses each marker's own colour.
var team_paint: bool = true
var seed_value: int = 0
## Off for tests that drive the player directly and don't want menus opening over them.
var show_hud: bool = true
## Nobody is driven by a human. Used by the bot soak test.
var bots_only: bool = false
## The main marker the player starts with. Empty means the first one in the catalog.
var marker_key: StringName = &""
## Keep the main marker the player picks in this match for the next one. The menu and the
## room screen switch this on. Off by default, so a test never writes to the player's files.
var remember_marker: bool = false

## --- Online play. The lobby fills these in from what the host sent. ---
var networked: bool = false
## A TeamRoster.to_dict() from the host, so every machine builds the same teams.
var roster_data: Dictionary = {}
## The id the relay gave this machine's player.
var local_id: int = 1
var is_host: bool = true

## Scene to load when the match is left.
var return_scene: String = "res://scenes/main_menu.tscn"
