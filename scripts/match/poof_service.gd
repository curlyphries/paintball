class_name PoofService
extends Node3D
## Makes a tagged body's exit and its return seen. Where it was tagged a puff of paint
## in the tagger's colour goes off and a splat is left on the floor. Where it comes back
## in, a puff in its own team's colour goes off around it, and it steps out of that.

## The puff is drawn this far above the tagged body's feet.
const CHEST_HEIGHT := 1.0
## The floor is looked for this far below the feet, for somebody tagged in the air.
const FLOOR_REACH := 4.0
## How much bigger than an ordinary mark the splat on the floor is.
const SPLAT_SCALE := 2.4

## How many bodies have gone out in a puff. For tests.
var count: int = 0
## How many have come back in with one. For tests.
var arrivals: int = 0

var _ctx: MatchContext
var _rng := RandomNumberGenerator.new()


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	_ctx.events.combatant_tagged.connect(_on_tagged)
	_ctx.events.combatant_back_in.connect(_on_back_in)


func _on_tagged(victim_id: int, shooter_id: int, _position: Vector3) -> void:
	var victim: Combatant = _ctx.combatants.find(victim_id)
	if victim == null:
		return
	var shooter: Combatant = _ctx.combatants.find(shooter_id)
	var marker: WeaponDef = shooter.weapon_mount.current if shooter != null else null
	var color: Color = _ctx.paint_color_for(shooter_id, marker)
	var feet: Vector3 = victim.global_position
	count += 1
	var middle: Vector3 = feet + Vector3.UP * CHEST_HEIGHT
	_puff(middle, color)
	_splat_under(feet, color)
	_ctx.events.combatant_poofed.emit(victim_id, middle, color)


## Somebody is back in play: they arrive in a puff of their own colour. No paint is left
## on the floor, so a splat still only ever marks where somebody was tagged.
func _on_back_in(id: int, position: Vector3) -> void:
	if not _ctx.roster.has_member(id):
		return
	arrivals += 1
	var color: Color = _ctx.roster.team_color(_ctx.roster.team_of(id))
	_puff(position + Vector3.UP * CHEST_HEIGHT, color)


func _puff(middle: Vector3, color: Color) -> void:
	var burst := PoofBurst.new()
	burst.name = "PoofBurst"
	burst.setup(color, _rng)
	add_child(burst)
	burst.global_position = middle


## Paint on the floor where they stood, so the spot is still marked once the puff is gone.
func _splat_under(feet: Vector3, color: Color) -> void:
	if _ctx.paint == null or not is_inside_tree():
		return
	var query := PhysicsRayQueryParameters3D.create(
		feet + Vector3.UP * 0.5, feet + Vector3.DOWN * FLOOR_REACH, PhysicsLayers.WORLD
	)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		_ctx.paint.splat(hit["position"], hit["normal"], color, SPLAT_SCALE)
