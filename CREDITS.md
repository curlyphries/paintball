# Credits

The game's own code, maps and words are under the [MIT licence](LICENSE). The parts below were made by other people who share their work freely. Thank you!

## Models, pictures and sounds

| Where | What it is | Made by | Licence |
|---|---|---|---|
| `assets/models/character.glb` | The player | Kenney, [Starter Kit 3D Platformer](https://github.com/KenneyNL/Starter-Kit-3D-Platformer) | CC0 |
| `assets/models/blaster.glb`, `blaster_repeater.glb` and `Textures/colormap.png` | The bodies of the markers | Kenney, [Starter Kit FPS](https://github.com/KenneyNL/Starter-Kit-FPS) | CC0 |
| `assets/audio/` and `assets/textures/blob_shadow.png` | Every sound, and the soft shadow under a player | Kenney, [Starter Kit FPS](https://github.com/KenneyNL/Starter-Kit-FPS) | CC0 |
| `assets/kits/kenney_city/` | The garage | Kenney, [Starter Kit City Builder](https://github.com/KenneyNL/Starter-Kit-City-Builder) | MIT, the models CC0 |
| `assets/kits/kenney_racing/` | The green truck and the forest | Kenney, [Starter Kit Racing](https://github.com/KenneyNL/Starter-Kit-Racing) | MIT, the models CC0 |
| `assets/kits/kaykit_city/` | Cars, street lights, a bench, bins | Kay Lousberg, [KayKit City Builder Bits](https://github.com/KayKit-Game-Assets/KayKit-City-Builder-Bits-1.0) | CC0 |
| `assets/kits/kaykit_furniture/` | Tables, cabinets, a couch, a lamp | Kay Lousberg, [KayKit Furniture Bits](https://github.com/KayKit-Game-Assets/KayKit-Furniture-Bits-1.0) | CC0 |
| `assets/kits/kaykit_halloween/` | An arch, a pillar, lanterns, a bench | Kay Lousberg, [KayKit Halloween Bits](https://github.com/KayKit-Game-Assets/KayKit-Halloween-Bits-1.0) | CC0 |
| `assets/kits/kaykit_medieval/` | Houses, trees, clouds, crates, banners, the windmill | Kay Lousberg, [KayKit Medieval Hexagon Pack](https://github.com/KayKit-Game-Assets/KayKit-Medieval-Hexagon-Pack-1.0) | CC0 |
| `assets/kits/kaykit_prototype/` | Barrels, pallets, tables, targets, a door | Kay Lousberg, [KayKit Prototype Bits](https://github.com/KayKit-Game-Assets/KayKit-Prototype-Bits-1.0) | CC0 |
| `assets/kits/kaykit_restaurant/` | Crates of food, a fridge | Kay Lousberg, [KayKit Restaurant Bits](https://github.com/KayKit-Game-Assets/KayKit-Restaurant-Bits-1.0) | CC0 |
| `assets/kits/kaykit_space/` | Trucks, containers, floodlights, a wind turbine | Kay Lousberg, [KayKit Space Base Bits](https://github.com/KayKit-Game-Assets/KayKit-Space-Base-Bits-1.0) | CC0 |

The licence texts are in the folders of the models and the kits. The sounds and the shadow come from the same kit as the markers, so theirs is the one with the models. CC0 means you may use it for anything. Naming the maker is a kindness, not a must.

Made for this game, some of it with the models above as a starting point: the hoppers, tanks and scope on the markers (`scenes/markers/`), the `collision/` folders inside the kits, `assets/kits/built/`, `assets/materials/`, `assets/shaders/`, `assets/themes/`, `assets/ui/marker_icons/`, `icon.svg` and the pictures in `docs/pictures/`. All of that is under the MIT licence too. One small function in the shaders is somebody else's: it is the last one in the next table.

## Code

| What | What it does here | Made by | Licence |
|---|---|---|---|
| [Godot Engine](https://godotengine.org/) | Runs the game. It is part of every exported copy | Juan Linietsky, Ariel Manzur and the Godot Engine contributors | [MIT](https://godotengine.org/license) |
| [GUT](https://github.com/bitwes/Gut) (`addons/gut/`) | Runs the unit tests. It is not part of an exported copy | Tom "Butch" Wesley | MIT, its fonts OFL 1.1 |
| [ws](https://github.com/websockets/ws) | WebSockets for the relay server. `npm` fetches it | Einar Otto Stangvik, Arnout Kazemier, Luigi Pinca and contributors | MIT |
| [Godot's page for browser games](https://github.com/godotengine/godot/blob/4.6.2-stable/misc/dist/html/full-size.html), in `tools/web_shell.html` | The page the game runs in when you play in a browser. Ours began as this one | Juan Linietsky, Ariel Manzur and the Godot Engine contributors | MIT |
| [Hash without Sine](https://www.shadertoy.com/view/4djSRW), as `hash21` in `assets/shaders/surface_lib.gdshaderinc` and `assets/shaders/sky_clouds.gdshader` | Random numbers for the patterns on the ground, the walls and the sky | David Hoskins | MIT |

GUT and `ws` bring their own licence texts. For Godot, its page and Hash without Sine it is this one:

```text
Copyright (c) 2014-present Godot Engine contributors.
Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.
Copyright (c) 2014 David Hoskins.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
