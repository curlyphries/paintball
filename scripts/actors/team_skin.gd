class_name TeamSkin
extends Node
## Dresses a body so its side can be read at a glance: the whole model in the team colour, a
## marker over teammates and a glow while it cannot be tagged.
##
## Everything it adds hangs under the body's model, so it squashes with a crouch and goes
## away when the model is hidden for the first-person view. The one exception is the disc
## for the overview camera: it lies on the ground, so it stays level when the model leans.

const GLOW_CENTRE := 1.0
const DISC_LIFT := 0.06

var _body: Node3D
var _model: Node3D
var _palette: SkinPalette
var _tag: NameTag
var _glow: MeshInstance3D
var _disc: MeshInstance3D


func bind(body: Node3D) -> void:
	_body = body
	var combatant: Combatant = body as Combatant
	_model = combatant.model if combatant != null else body
	var ctx: MatchContext = combatant.ctx if combatant != null else null
	# One palette per match. A body on its own (in a test) keeps a private one.
	_palette = SkinPalette.under(ctx.world if ctx != null and ctx.world != null else self)
	_tag = NameTag.new()
	_tag.name = "NameTag"
	_model.add_child(_tag)
	_tag.bind(_body, _model, _palette)
	_glow = _make_glow()
	_model.add_child(_glow)


## show_name is true for the local player's teammates: they get the chevron and the name.
func apply(display_name: String, color: Color, show_name: bool) -> void:
	var material: ShaderMaterial = _palette.body_material(color)
	for part: Node in _model.find_children("*", "MeshInstance3D", true, false):
		if part != _glow and not _tag.is_ancestor_of(part):
			(part as MeshInstance3D).material_override = material
	var show: NameTag.Show = NameTag.Show.TEAMMATE if show_name else NameTag.Show.NOTHING
	if _is_watched_from_above():
		show = NameTag.Show.EVERYONE
		_add_disc(color)
	_tag.dress(display_name, color, show)


func _process(_delta: float) -> void:
	var combatant: Combatant = _body as Combatant
	if combatant == null:
		return
	var protected: bool = combatant.is_protected() and combatant.is_in_play()
	if _glow.visible != protected:
		_glow.visible = protected
	if _disc != null and _disc.visible != _model.visible:
		_disc.visible = _model.visible


## True when nobody on this machine is playing, so the match is seen from the overview camera.
func _is_watched_from_above() -> bool:
	var combatant: Combatant = _body as Combatant
	if combatant == null or combatant.ctx == null or combatant.ctx.roster == null:
		return false
	return not combatant.ctx.roster.has_member(combatant.ctx.local_id)


func _add_disc(color: Color) -> void:
	if _disc == null:
		_disc = MeshInstance3D.new()
		_disc.name = "TeamDisc"
		_disc.material_override = _palette.flat_material()
		_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_disc.position = Vector3(0.0, DISC_LIFT, 0.0)
		_body.add_child(_disc)
	_disc.mesh = _palette.disc_mesh(color)


func _make_glow() -> MeshInstance3D:
	var glow := MeshInstance3D.new()
	glow.name = "Glow"
	glow.mesh = _palette.glow_mesh()
	glow.material_override = _palette.glow_material()
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.position = Vector3(0.0, GLOW_CENTRE, 0.0)
	glow.visible = false
	return glow
