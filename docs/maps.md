# Making a map

A map is an ordinary Godot scene. This page says what has to be in it so a match can be played there, and how to check that it is. The three maps in `scenes/maps/` are good to copy from.

In the code "marker" means two things. Players carry paintball markers. A map has map markers: the bases, posts, routes and spawn points a match reads.

## What a map scene needs

The root is a `Node3D`. Under it:

1. **The sky and the light.** An instance of `scenes/maps/_environment.tscn` with one of the themes in `assets/themes/` picked on it: `industrial`, `sunlit` or `neon`. A new theme is a copy of one of these with other colours.
2. **A `NavigationRegion3D`** with everything solid under it: floors, walls, cover. Each piece is a `StaticBody3D` on collision layer 1 ("World"). The region carries the walkable mesh, which is how the bots find their way.
3. **A way to keep people in.** Walls all round, and unseen ones above low fences. Put an unseen wall in the group `unseen`, so paint doesn't stick to it in mid-air.
4. **The map markers**, all standing on the floor:

| Node | Script | What it is | How many |
|---|---|---|---|
| `Node3D` with `Marker3D` children | `scripts/map/markers/team_base.gd` | A team's base. The children are where the team starts, and where tagged players come back if the match is set to that. `team_id` is 0 or 1, `radius` is how far the base reaches | One for each team, with 5 or more children at least 1.2 m apart, all inside the radius |
| `Marker3D` | `scripts/map/markers/defend_point.gd` | A post a bot can hold. The bot looks along the marker's -Z, which is away from its blue arrow. Switch `high_ground` on for a roof or a tower | 4 or more for each team. Some high ones help if the map has any height |
| `Node3D` with `Marker3D` children | `scripts/map/markers/patrol_route.gd` | A round a bot walks. The children are the stops, in order | 3 or more for each team, 3 or more stops each |
| `Marker3D` in the group `spawn_point` | none | Where people start in Free-for-All | 8 or more, spread out |

`MapContract` collects all of these when the map loads. If a map has no bases yet, it makes two up from the spawn points, so you can walk around in it while you are still building.

Tagged players mostly come back "somewhere new", and every one of those spots is a place they can come back at. So put each one where a person can stand and walk away, and spread them over the whole map. Two within 4 m of each other count as one.

### Things that catch people out

- **Nobody can step up**, not even a kerb. Every change of height needs a ramp. Give it at least 1.75 m of length for every metre it climbs. For stairs, put a smooth slope under the steps.
- **Bots need room.** They can't use a door or a path narrower than about a metre. Wider is nicer.
- **A base must not see the other base.** No spawn spot of one team may have a clear line to one of the other's.
- **Keep floors a bit dark**, or the paint won't show.

## The walkable mesh

```bash
tools/bake_navmesh.sh harbor
```

This works out where a body can walk on `scenes/maps/harbor.tscn` and saves it as `scenes/maps/nav/harbor.tres`. Put that file on the map's `NavigationRegion3D`, once. Run the script again whenever you move something solid.

The editor's **Bake NavigationMesh** button is fine for a quick look. But it also covers the tops of crates and other spots nobody can walk to, and the bots would try to get there. The script leaves those out.

## Putting it in the game

Make a `data/maps/<key>.tres`, copied from one that is there:

| Field | What it is |
|---|---|
| `key` | A short name in small letters, such as `harbor` |
| `display_name`, `description` | What the Play screen shows |
| `scene_path` | The scene |
| `supported_modes` | `tdm`, `elimination` and `ffa`, or fewer |
| `max_team_size` | The biggest team that still has room |

Then add it to `maps` in `data/catalog.tres`, and it shows up on the Play screen and in online rooms.

## Checking it

```bash
tools/validate_maps.sh map=harbor
```

This looks for everything above: enough map markers, all of them on the walkable mesh, everywhere reachable, no line of sight from base to base. Then a real body walks from each base to every marker. It works before the map is in the catalog too, as long as `data/maps/harbor.tres` is there. An ERROR has to be fixed. A WARNING is worth a look.

The next two need the map in the catalog:

```bash
tools/soak.sh map=harbor mode=tdm seconds=120
tools/shot.sh scene=res://scenes/match.tscn map=harbor bots_only=1 at=4,12 out=.shots/harbor
```

The first lets bots play a match on it by themselves and says if one gets stuck. The second takes pictures of a match, 4 and 12 seconds in, and needs `xvfb-run`. Then play it yourself, on both sides.

## How a map looks

Floors and walls use the shared materials in `assets/materials/`. They are drawn by small shaders, not pictures, and laid out in world space, so a brick is the same size on a small box and on a long wall. The theme tints all of them.

Props are in `scenes/props/`, one scene each with its collision already in it.

The player picks how much the game draws, on the Graphics page in Settings. The numbers are in `scripts/map_graphics.gd`:

| | Low | Medium | High |
|---|---|---|---|
| Sun shadows | Off, with a round shadow under each player | Up to 70 m | Up to 110 m |
| Shadow picture | none | 2048 | 4096 |
| Glow on bright things | Off | On | On |
| Smooth edges | Off | Off | 4x |

Somebody who never chose gets Medium in a browser and High on a computer. The game uses Godot's Compatibility renderer, because that is the one browsers can run. Things like volumetric fog or screen-space reflections don't exist there.
