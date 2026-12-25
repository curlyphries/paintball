class_name SkinPalette
extends Node
## Hands out the materials and meshes that bodies and their markers share, so ten bodies on
## two teams cost two body materials, not ten. One palette lives under the match's world node.

const NODE_NAME := "SkinPalette"
const BODY_SHADER: Shader = preload("res://assets/shaders/team_body.gdshader")
const GLOW_SHADER: Shader = preload("res://assets/shaders/spawn_glow.gdshader")
const COLORMAP: Texture2D = preload("res://assets/models/Textures/colormap.png")
## Metres from the camera: a body and the marker it holds are gone inside the first and
## solid beyond the second, so a teammate standing against you never blocks the view.
const BODY_FADE_NEAR := 1.0
const BODY_FADE_FAR := 1.5
## A marker is held out in front of its body, so it starts to dissolve this much sooner.
## Otherwise a teammate with their back to you leaves a marker floating in mid-air.
const MARKER_FADE_EXTRA := 0.4
## How far a marker's own colours are pulled toward its holder's team colour.
const MARKER_TINT := 0.3
## The share of its colour a marker gives off as light. Seen across a dim hall it is a few
## pixels, so there it gives off more than in the player's own hands.
const MARKER_LIGHT := 0.42
const MARKER_LIGHT_ON_CAMERA := 0.2
const GLOW_RADIUS := 0.8
const GLOW_HEIGHT := 2.3
const CHEVRON_WIDTH := 20.0
const CHEVRON_HEIGHT := 13.0
const CHEVRON_BORDER := 2.5
const DISC_RADIUS := 1.4
const DISC_BORDER := 0.2

## Every name tag in the match, so tags can step out of each other's way.
var tags: Array[NameTag] = []

var _body: Dictionary[Color, ShaderMaterial] = {}
var _marker: Dictionary[Array, StandardMaterial3D] = {}
var _disc: Dictionary[Color, ArrayMesh] = {}
var _flat: StandardMaterial3D
var _glow: ShaderMaterial
var _glow_mesh: CapsuleMesh
var _chevron: ArrayMesh


## The palette under host, made on first use. host is the match's world node, or the asker
## itself when there is no match around it (a body on its own in a test).
static func under(host: Node) -> SkinPalette:
	var found: SkinPalette = host.get_node_or_null(NODE_NAME) as SkinPalette
	if found == null:
		found = SkinPalette.new()
		found.name = NODE_NAME
		host.add_child(found)
	return found


## The material that paints a body in a team's colour.
func body_material(color: Color) -> ShaderMaterial:
	if not _body.has(color):
		var material := ShaderMaterial.new()
		material.shader = BODY_SHADER
		material.set_shader_parameter(&"colormap", COLORMAP)
		material.set_shader_parameter(&"team_color", color)
		material.set_shader_parameter(&"fade_near", BODY_FADE_NEAR)
		material.set_shader_parameter(&"fade_far", BODY_FADE_FAR)
		_body[color] = material
	return _body[color]


## The material for one part of the marker a body on this team holds: the picture and colour
## the part has in the marker's own scene, pulled a little toward the team's colour. Parts
## that look the same share it, whichever marker they are on.
func marker_material(part: MeshInstance3D, team: Color, on_camera: bool) -> StandardMaterial3D:
	var look := part.mesh.surface_get_material(0) as StandardMaterial3D
	var color: Color = look.albedo_color * Color.WHITE.lerp(team, MARKER_TINT)
	var key: Array = [look.albedo_texture, color, on_camera]
	if not _marker.has(key):
		_marker[key] = _make_marker_material(look.albedo_texture, color, on_camera)
	return _marker[key]


## Unshaded, coloured by the mesh's own vertices. Draws tags, chevrons and discs.
func flat_material() -> StandardMaterial3D:
	if _flat == null:
		_flat = StandardMaterial3D.new()
		_flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flat.vertex_color_use_as_albedo = true
		_flat.vertex_color_is_srgb = true
		_flat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _flat


func glow_material() -> ShaderMaterial:
	if _glow == null:
		_glow = ShaderMaterial.new()
		_glow.shader = GLOW_SHADER
	return _glow


func glow_mesh() -> CapsuleMesh:
	if _glow_mesh == null:
		_glow_mesh = CapsuleMesh.new()
		_glow_mesh.radius = GLOW_RADIUS
		_glow_mesh.height = GLOW_HEIGHT
		_glow_mesh.radial_segments = 16
		_glow_mesh.rings = 4
	return _glow_mesh


## The white teammate marker, sized in screen pixels (see NameTag).
func chevron_mesh() -> ArrayMesh:
	if _chevron == null:
		_chevron = TagShapes.chevron(CHEVRON_WIDTH, CHEVRON_HEIGHT, CHEVRON_BORDER, Color.WHITE)
	return _chevron


## The team-coloured patch under a body, for watching from above.
func disc_mesh(color: Color) -> ArrayMesh:
	if not _disc.has(color):
		_disc[color] = TagShapes.disc(DISC_RADIUS, DISC_BORDER, color)
	return _disc[color]


## Out in the world a marker dissolves close to the camera, like the body holding it. The
## one on the player's own camera must not. picture is null for a part in one plain colour.
func _make_marker_material(picture: Texture2D, color: Color, on_camera: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = MARKER_LIGHT_ON_CAMERA if on_camera else MARKER_LIGHT
	if picture != null:
		material.albedo_texture = picture
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		material.emission_texture = picture
	if not on_camera:
		material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		material.distance_fade_min_distance = BODY_FADE_NEAR + MARKER_FADE_EXTRA
		material.distance_fade_max_distance = BODY_FADE_FAR + MARKER_FADE_EXTRA
	return material
