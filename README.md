# Paintball Arena

A team paintball game for your computer or your browser. Play alone against bots, or online with friends. It's free, open source and made with [Godot](https://godotengine.org/).

![Bots playing five against five in the Courtyard, seen from above](docs/pictures/courtyard.jpg)

- **Three ways to play.** Team Deathmatch: first to 20 tags, or the most after 5 minutes. Last Team Standing: get tagged and you're out until the next round, and the first team to win 3 rounds takes it. Free-for-All: everyone for themselves, for 5 minutes.
- **Three maps.** A big warehouse, a walled garden and a round neon arena at night.
- **Five markers.** That's the paintball word for what you shoot the paint with. The Trailblazer does everything well, the Hornet is fast, the Confetti is for close up, the Stargazer has a scope, and the Sidekick is everybody's backup.
- **Bots** that fill the empty places, on Easy, Normal or Hard.
- Keyboard and mouse, or a controller.

| | |
|---|---|
| ![The Arena at night, through a player's eyes](docs/pictures/arena.jpg) | ![The Warehouse, over a player's shoulder](docs/pictures/warehouse.jpg) |

## Play on your own computer

**The quick way.** Get the zip for Windows or Linux from the [releases](https://github.com/curlyphries/paintball/releases), unpack it and start `paintball-arena`. Windows may say it doesn't know the program, because it isn't signed. Choose "More info", then "Run anyway". There is no zip for a Mac.

**With Godot.** Get [Godot 4.6](https://godotengine.org/download/archive/4.6.2-stable/) (a newer one would want to convert the game first), then:

```bash
git clone https://github.com/curlyphries/paintball.git
```

Import the folder in Godot and press F5. The first time takes a little longer, because Godot prepares all the pictures and models.

Then choose **Play**, pick a mode and a map, and go.

## Play with friends

One of you runs a small server, and everybody else just opens a web address. With Docker and Godot on that computer it is one command:

```bash
./deploy.sh
```

[docs/hosting.md](docs/hosting.md) has the rest: the https address your friends need, doing it without Docker or Godot, and playing at home without https.

Once it runs, choose **Play Online** and **Create a room**, and send your friends the link. Up to ten people fit in a room. The downloaded game can join in too, after you [tell it where your server is](docs/hosting.md#at-home-without-https).

## Controls

| | Keyboard and mouse | Controller |
|---|---|---|
| Move | W A S D | Left stick |
| Look | Mouse | Right stick |
| Shoot | Left click | Right trigger |
| Aim | Right click | Left trigger |
| Reload | R | X |
| Jump, or come back in sooner when you're out | Space | A |
| Sprint | Shift | Click the left stick |
| Crouch, or slide while you sprint | Ctrl or C | B |
| Change marker | 1, 2 or the wheel | LB, RB |
| Look over the shoulder | V | Click the right stick |
| Scoreboard | Tab | Back |
| Pause | Esc | Start |

You can change them all in Settings.

## Look inside, change it, help out

| Where | What |
|---|---|
| [docs/code.md](docs/code.md) | How the code is laid out, how a match runs, how online play works |
| [docs/maps.md](docs/maps.md) | How to make a map |
| [CONTRIBUTING.md](CONTRIBUTING.md) | The house rules, and how to report a bug or send a fix |
| `scripts/`, `scenes/`, `data/`, `assets/` | The game |
| `server/` | The relay, a small Node program that passes messages between players |
| `tests/`, `tools/` | The checks and the scripts that run them |

To run the tests:

```bash
tools/run_tests.sh --quick
```

[CONTRIBUTING.md](CONTRIBUTING.md#getting-set-up) says what that needs. Leave `--quick` out for the matches bots play by themselves and an online match with a real relay.

## Licence

The code is under the [MIT licence](LICENSE): use it, change it, build your own game from it. The models and sounds are by [Kenney](https://kenney.nl/) and [Kay Lousberg](https://kaylousberg.com/), who give their work away for free. [CREDITS.md](CREDITS.md) lists every part.

## The fuller version

A fuller version of this game is hosted at <https://curlyphries.net/paintball-game/>, with more maps, modes and markers, accounts, chat and friends.
