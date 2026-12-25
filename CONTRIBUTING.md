# Helping out

Thanks for having a look! Bug reports and small fixes are always welcome.

- **Found a bug?** Open an issue. Say what you did, what you saw and what you expected. The browser or system you play on helps a lot, and so does the text from the browser's console (F12).
- **Found a way to harm somebody's server or players?** Please don't open an issue, because everybody can read those. Use the "Report a vulnerability" button on the repository's "Security and quality" tab.
- **A small fix?** Send a pull request.
- **Something bigger** (a new mode, a new map, a change to how the game feels)? Open an issue first, so we can talk about it before you put your evenings into it. Some things won't fit, and it's nicer to hear that early.

What you send in is under the same [MIT licence](LICENSE) as the rest of the game, and it may also be used in the hosted version. Only send what you made yourself, or what is free for anybody to use (see "Pictures, models and sounds" below).

## Getting set up

You need [Godot 4.6](https://godotengine.org/download/archive/4.6.2-stable/) (not the newest one, which changes the project's files), Python 3, and [Node](https://nodejs.org/) 18 or newer for the relay server. The tools are bash scripts for Linux. On Windows, run them in WSL.

```bash
pipx install "gdtoolkit==4.8.0"  # gdlint and gdformat, for tools/lint.sh
tools/import.sh                  # once after cloning, and after adding or renaming a script
tools/godot.sh                   # play
tools/godot.sh --editor          # open the editor
```

`tools/godot.sh` uses `godot` if it is on your PATH. If not, it uses the Flatpak (`org.godotengine.Godot`). Is yours somewhere else? Say where: `export GODOT=/path/to/godot`.

## Checking your change

```bash
tools/run_tests.sh --quick       # everything but the slow part. Run this before you send something
tools/run_tests.sh               # everything
tools/run_tests.sh --keep-going  # don't stop at the first failure
```

GitHub runs everything on each pull request. It also exports the game and plays it in a real browser (`tests/web/play_check.js`).

While you work, one check at a time is quicker:

| Command | What it checks |
|---|---|
| `tools/unit.sh select=roster` | The unit tests whose file name contains "roster". `test=tie` picks by test name |
| `tools/lint.sh FILE...` | Style. `tools/lint.sh --fix FILE...` tidies those files for you |
| `python3 tools/check_lines.py` | No script over 400 lines, no function over 40 |
| `python3 tools/check_typed.py` | Everything has a type |
| `python3 tools/check_layers.py` | No folder uses one it shouldn't (the table in [docs/code.md](docs/code.md)) |
| `python3 tools/check_bbcode.py` | Other people's names are never read as formatting |
| `tools/validate_maps.sh` | Every map has what each mode needs, and a body can walk to all of it |
| `tools/soak.sh map=arena seconds=60` | Bots play a match by themselves and nothing breaks |
| `tools/net_test.sh basic` | Three copies of the game and a real relay play a match and agree on how it ended |
| `npm --prefix server test` | The relay server (`npm --prefix server ci` once before that) |

A change nobody can see in a test needs a look with your own eyes. Play a match with it.

## House rules

They are the reason this stays readable. [docs/code.md](docs/code.md) says where everything lives.

1. One job per file. Say what the script does in one sentence without "and".
2. 250 lines is the target for a file, 400 is the limit. A function has at most 40 lines of code.
3. Lower layers never call higher ones. They emit a signal on `MatchEvents` or return a value.
4. `scripts/core/` has no nodes, no scene tree and no autoloads. Everything in it has a unit test.
5. No absolute node paths, no `get_node("/root/...")`, no `static var` that changes. Ask the `MatchContext` for what you need.
6. Numbers a designer would tweak go in a Resource under `data/`, not in a script.
7. There is one `Combatant` scene. People, bots and remote players differ only by their `Brain`.
8. A brain writes the `CombatantIntent`. It never moves the body itself. `NetBrain` is the one exception: its `drives_transform()` returns true.
9. Teams are ids. Never write "player against bot" or assume an id is the local player. Use `ctx.local_id` and `ctx.roster`.
10. Only `ProjectileService` creates paintballs. Only `PaintService` creates splats. Only `TagAuthority` takes somebody out.
11. Only scripts in `scripts/net/` build or read what the games say to each other. The relay's own messages belong to `NetworkManager`.
12. Only `HumanBrain`, `LoadoutPick` and `scripts/input/` read the playing controls. Menus and the match screen read the `ui_*` actions, `pause` and `scoreboard`.
13. There are two autoloads, `GameSettings` and `NetworkManager`. A third needs a good reason, written down.
14. Everything is typed: every variable, parameter, return value and loop variable. `:=` is fine when the right-hand side makes the type obvious.
15. A script starts with `class_name` (unless it belongs to a scene or an autoload), then `extends`, then a `##` comment that says what it is for. A public method that isn't obvious gets a `##` line too.
16. Signals are named for what happened (`combatant_tagged`, `match_over`). Private members start with `_`. Constants are `UPPER_CASE`.
17. Don't hide problems. `push_error` means "this is a bug", `push_warning` means "this is odd but handled". The tests fail on script errors.
18. New behaviour comes with a test.
19. A change that needs edits in several layers is a hint that something sits in the wrong place. Look at that first.
20. Other people's names go on a plain `Label`, never on anything that reads formatting codes.
21. After adding a script with a `class_name`, run `tools/import.sh` before anything else mentions it. Until then Godot doesn't know the class.
22. This is paintball. Players get tagged, they are out, they carry markers and shoot paint. Keep it that way on the screen and in the comments.

## Pictures, models and sounds

Only things that are free for anybody to use (CC0 or just as open). Put the licence text in the folder beside them and add a line to [CREDITS.md](CREDITS.md). Don't copy code or art out of another game.
