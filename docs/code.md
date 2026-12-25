# How the code is laid out

The game is made with Godot 4.6 and written in GDScript. It runs in the browser, so it uses nothing that needs threads or a desktop. The relay in `server/` is a small Node program that passes messages between players. It knows nothing about paintball.

The house rules are in [CONTRIBUTING.md](../CONTRIBUTING.md). This page is the map.

## What is where

| Folder | What's in it |
|---|---|
| `scenes/` | The screens, the match, the one body everybody plays with, the markers, the maps and their props |
| `scripts/` | All the code, in layers (next table) |
| `data/` | The numbers: markers, bots, modes, maps, teams. `data/catalog.tres` lists them |
| `assets/` | Models, sounds, materials and shaders. [CREDITS.md](../CREDITS.md) says who made what |
| `server/` | The relay for online play |
| `tests/` | The tests (last section) |
| `tools/` | Scripts to run, check and build the game |
| `addons/gut/` | GUT, which runs the unit tests |

## The layers

Each folder in `scripts/` is a layer, and it may only use the layers named beside it. `tools/check_layers.py` checks that. A lower layer that has news for a higher one emits a signal on `MatchEvents`.

| Folder | What's in it | May use |
|---|---|---|
| `data/` | The Resource classes the files in `data/` are made of. Numbers and names, no behaviour | nothing |
| `core/` | Rules and maths: teams, scores, the clock, how a paintball flies, who wins. No nodes, so all of it can be unit tested | `data` |
| `context/` | The hub of one match: `MatchContext`, `MatchEvents`, `TagAuthority` and the list of bodies | `data`, `core`, `map`, type names from `actors` and `match` |
| `actors/` | The body: moving, holding markers, finding the way, looks. `Brain` is the socket a driver plugs into | `data`, `core`, `context` |
| `brains/` | What decides a body's moves: a person, a bot or the network | `data`, `core`, `context`, `actors`, `input`, `map` |
| `input/` | Mouse, keys and controllers | `data` |
| `map/` | What a match reads from a map, and the map check | `data`, `core`, `actors` (only `Navigator`) |
| `match/` | Puts one match together and runs it | everything above |
| `net/` | Turns what happens in a match into messages and back | everything above |
| `audio/` | Plays every sound by listening to the match | everything above |
| `ui/` | The match screen, the menus and the debug views | everything above |

A few scripts sit directly in `scripts/`, outside the layers: the two autoloads (`game_settings.gd` and `network_manager.gd`), the main menu, the room screen and how a map looks (`map_*.gd`).

## How a match runs

1. **A screen picks the options.** The Play screen or the online room fills in a `MatchOptions` (mode, map, team size, bots, your marker), leaves it in `GameSettings.next_match` and opens `scenes/match.tscn`.
2. **`Match` sets the field.** It builds the `MatchContext`, loads the map and reads its markers into a `MapContract`. `RosterBuilder` puts the people on teams and fills the gaps with bots. `ModeFactory` makes the rules of the mode.
3. **The bodies arrive.** `Spawner` makes one `Combatant` for every name on the roster, and `BrainFactory` plugs in a brain. People, bots and remote players all have the same body.
4. **The rest hooks on.** The match screen, the sounds, the debug views and, online, the network link are loaded by path. That way `match/` never has to know the layers above it.
5. **`MatchFlow` runs the show:** countdown, playing, round over, match over. The mode's rules say when a round or the match is won.

Anything in a match that needs something asks the `MatchContext` it was handed. Anything that wants to know what happened listens to `MatchEvents`.

### One shot, from trigger to paint

- Every physics frame a body asks its brain to fill in a `CombatantIntent`: where to walk, where to look, whether to shoot. `Mover` does the walking. `WeaponMount` checks the paint left and the time since the last shot, then fires.
- `ProjectileService` flies the paintballs. They are plain data moved with ray casts and drawn in one batch, so a hundred cost about as much as ten. `Ballistics` works out the drop, and the bots aim with the same sums.
- A ball that hits a wall leaves a splat (`PaintService`). One that hits a player goes to `TagAuthority`, the only place that decides whether it counts.
- A tagged player goes up in a puff of paint. `ReturnService` brings them back a few seconds later, at their base or somewhere new that no opponent is near or can see (`ReturnChooser`). In Last Team Standing they wait for the next round.

### The bots

A `BotBrain` is always in one state: waiting for the whistle, doing its job, closing in, shooting, ducking away, checking something it saw or heard, or out (`scripts/brains/bot/states/`). What it sees and hears comes from `BotPerception` and `BotHearing`, and it only knows what those tell it. When there is nobody to shoot at, its role says where to be (`roles/`). Each team has one `TeamCoordinator`, which hands out posts and routes so two bots don't take the same one.

How good they are is in `data/bots/`: one file each for Easy, Normal and Hard, and one for every role.

## How online play works

Every player's game runs the whole match. The relay only carries messages from one to the others.

**Who decides what.** Each game decides about its own player: where they are, what they shoot, and whether they were tagged. The **host** is the player who made the room. Their game also runs the bots, the rounds and the score.

**What the games tell each other.** `scripts/net/net_protocol.gd` has every message: its name, its shape and who may send it. Whatever arrives is checked first (`NetReader`, `NetUnpack`, `NetOwnership`), and anything that is broken, or that its sender has no say in, is dropped. If you change a message, raise `PROTOCOL_VERSION`. Games with different numbers won't start a match together.

**When somebody goes quiet.** A browser tab in the background stops sending. If that is the host, another game asks the relay for the job and takes over the bots and the score. If it is anybody else, the host puts a bot in their body until they are back.

**What the relay understands:**

| From the game | What it does |
|---|---|
| `create_room {name}` | Makes a room and answers with its code |
| `join_room {code, name}` | Joins it. A wrong code, a full room and a match that is already on all get the same answer |
| `leave_room` | Leaves |
| `start_game` | Host only. Starts the match for everybody in the room |
| `game_data {data}` | Goes to everybody else in the room as it is |
| `claim_host` | Asks to be the host because the host has gone quiet. The relay decides |
| `resign_host` | Host only. Hands the room to somebody else |
| `reopen_room` | Host only. Lets people join again after a match |
| `room_info` | Asks who is here and who the host is |

It answers with `room_created`, `room_joined`, `player_joined`, `player_left`, `game_started`, `game_data`, `you_are_host`, `host_changed`, `host_claim_denied`, `room_info`, `room_closed` and `error`. On the game's side, `NetworkManager` is the only script that speaks these.

The relay treats everything it is sent as possibly wrong. It limits the size and number of messages, rooms, connections and code guesses, and closes rooms nobody uses. The limits are at the top of `server/index.js`, each with a line about why.

## Adding something

- **A marker:** copy a file in `data/weapons/` and a scene in `scenes/markers/`, change both, and list the marker in `data/catalog.tres`. `scripts/data/weapon_def.gd` says what each number means. Its scene is life size, with the top of the grip at the middle, the barrel toward -Z, a `Marker3D` called `Muzzle` at the tip and a material on every mesh; set it as `model` in the marker's file. Then run `scenes/markers/icon_shots.sh`, which saves its picture as `assets/ui/marker_icons/<key>.png`.
- **A mode:** a file in `data/modes/`, listed in the catalog. If it is won in a new way, it also needs a rules script in `scripts/core/modes/` and a line in `mode_factory.gd`. Then add it to the maps that support it.
- **A map:** see [maps.md](maps.md).

## The tests

`tools/run_tests.sh` runs them all, and [CONTRIBUTING.md](../CONTRIBUTING.md) shows how to run one kind at a time.

| Folder | What it does |
|---|---|
| `tests/unit/` | Unit tests, run by GUT |
| `tests/menus/` | More unit tests, and walks through the menus with a pretend keyboard and controller |
| `tests/ui/` | The match screen, walked through everything it can show |
| `tests/input/` | Plays a match with a pretend controller, then with a mouse and keyboard |
| `tests/maps/` | The map check |
| `tests/bots/` | How bots behave: do they go and find a team that hides, do they leave people alone who just came back |
| `tests/soak/` | Bots-only matches that look for anything stuck or broken |
| `tests/net/` | Several copies of the game and a real relay |
| `tests/shots/`, `tests/match/` | Take pictures, for checking with your own eyes |
| `tests/look/` | Measures how long a frame takes to draw |
| `tests/web/` | Opens the exported game in a headless Chrome |
