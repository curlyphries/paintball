class_name PhysicsLayers
extends RefCounted
## Collision layer bit values. The names match Project Settings > Layer Names > 3D Physics.

const WORLD := 1
const COMBATANT := 2
const PAINTBALL := 4
## Tagged combatants while they are out. Paintballs and live players pass through them.
const OUT := 8
