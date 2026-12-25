extends Node
## Photographs each marker's model side on, tinted with its paint colour, on a see-through
## background, and saves the small pictures the marker cards show:
## assets/ui/marker_icons/<key>.png, 256 x 128, cropped tight.
##   scenes/markers/icon_shots.sh
## Run it again whenever a marker's model changes. Needs a real renderer, so it does not run
## with --headless. Opened in the editor it just takes the pictures and closes.

const ICON_SIZE := Vector2i(256, 128)
## Each marker is drawn this many times bigger than its picture and then shrunk, which
## smooths every edge.
const OVERSAMPLE := 4
## Pixels left clear on every side of the finished picture.
const MARGIN := 3
## How much wider than the marker the first, uncropped photograph is.
const SLACK := 1.3
## Cards sit on dark panels, where dark parts would vanish. The darkest colours are lifted
## this far toward a pale grey so the whole outline shows. Bright paint is left as it is.
const LIFT := 0.4
const LIFT_TO := Color(0.74, 0.78, 0.84)

var _palette: SkinPalette
var _studio: SubViewport
var _camera: Camera3D


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("icon_shots: needs a real renderer. Run scenes/markers/icon_shots.sh")
		get_tree().quit(1)
		return
	_palette = SkinPalette.under(self)
	_build_studio()
	var folder: String = HudMarkerIcons.PICTURE.get_base_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var failed: int = 0
	for def: WeaponDef in GameCatalog.load_default().weapons:
		if not await _photograph(def):
			failed += 1
	print("[markers] icons done")
	get_tree().quit(1 if failed > 0 else 0)


## A small room of its own with nothing behind the marker.
func _build_studio() -> void:
	_studio = SubViewport.new()
	_studio.size = ICON_SIZE * OVERSAMPLE
	_studio.own_world_3d = true
	_studio.transparent_bg = true
	_studio.msaa_3d = Viewport.MSAA_4X
	_studio.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_studio)
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.9, 0.92, 1.0)
	environment.ambient_light_energy = 0.7
	world.environment = environment
	_studio.add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42.0, 58.0, 0.0)
	key.light_energy = 1.25
	_studio.add_child(key)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_studio.add_child(_camera)
	_camera.current = true


## Takes one marker's picture and saves it. False if it could not be saved.
func _photograph(def: WeaponDef) -> bool:
	var shape: Node3D = def.model.instantiate() as Node3D
	shape.scale = def.model_scale
	_studio.add_child(shape)
	var box := AABB()
	for node: Node in shape.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		part.material_override = _palette.marker_material(part, def.paint_color, true)
		box = box.merge(part.global_transform * part.get_aabb())
	_frame(box)
	# Two frames: one for the new model to reach the renderer, one to draw it.
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var photo: Image = _studio.get_texture().get_image()
	shape.free()
	photo.convert(Image.FORMAT_RGBAF)
	var picture: Image = _fit(photo.get_region(photo.get_used_rect()))
	var path: String = HudMarkerIcons.PICTURE % def.key
	var problem: Error = picture.save_png(ProjectSettings.globalize_path(path))
	if problem != OK:
		push_error("icon_shots: could not save %s (%s)" % [path, error_string(problem)])
		return false
	print("[markers] saved ", path)
	return true


## Looks at the marker from its right-hand side, so the muzzle points to the right, with
## room to spare all round.
func _frame(box: AABB) -> void:
	var middle: Vector3 = box.get_center()
	var wide: float = float(ICON_SIZE.x) / float(ICON_SIZE.y)
	_camera.size = maxf(box.size.y, box.size.z / wide) * SLACK
	_camera.look_at_from_position(middle + Vector3(6.0, 0.0, 0.0), middle)


## Shrinks a trimmed photograph to fill the picture, puts it in the middle and lifts its
## dark colours for the dark cards.
func _fit(marker: Image) -> Image:
	var room: Vector2 = Vector2(ICON_SIZE - Vector2i.ONE * MARGIN * 2)
	var shrink: float = minf(room.x / marker.get_width(), room.y / marker.get_height())
	var fitted := Vector2i(
		maxi(roundi(marker.get_width() * shrink), 1), maxi(roundi(marker.get_height() * shrink), 1)
	)
	# The renderer hands back colours already multiplied by how solid each pixel is, which
	# is the right form to shrink in. They are divided out again below.
	marker.resize(fitted.x, fitted.y, Image.INTERPOLATE_LANCZOS)
	var picture: Image = Image.create_empty(ICON_SIZE.x, ICON_SIZE.y, false, Image.FORMAT_RGBA8)
	var corner: Vector2i = (ICON_SIZE - fitted) / 2
	for y: int in fitted.y:
		for x: int in fitted.x:
			var seen: Color = marker.get_pixel(x, y)
			var solid: float = clampf(seen.a, 0.0, 1.0)
			if solid <= 0.0:
				continue
			var colour := Color(seen.r / solid, seen.g / solid, seen.b / solid).clamp()
			colour = colour.lerp(LIFT_TO, LIFT * (1.0 - maxf(colour.r, maxf(colour.g, colour.b))))
			picture.set_pixel(corner.x + x, corner.y + y, Color(colour, solid))
	return picture
