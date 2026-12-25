extends GutTest
## HudMarkerIcons and the pictures it hands out: every marker has a side view of itself for
## its card (256 x 128, see-through behind it, in colour, cropped tight), no two have the
## same outline, and a marker's own icon wins.

const ICON_SIZE := Vector2i(256, 128)
## The marker reaches this close to two facing edges of its picture, in pixels.
const TIGHT := 6
## The most of their pixels two outlines may have in common, as a share of all they cover.
const ALIKE := 0.6

var _catalog: GameCatalog


func before_all() -> void:
	_catalog = GameCatalog.load_default()


func test_every_marker_gets_its_own_picture() -> void:
	for def: WeaponDef in _catalog.weapons:
		var picture: Texture2D = HudMarkerIcons.of(def)
		assert_not_null(picture, "%s has a picture" % def.key)
		if picture == null:
			continue
		assert_eq(picture.resource_path, HudMarkerIcons.PICTURE % def.key)
		assert_eq(Vector2i(picture.get_size()), ICON_SIZE)


func test_each_picture_is_see_through_in_colour_and_cropped_tight() -> void:
	for def: WeaponDef in _catalog.weapons:
		var path: String = ProjectSettings.globalize_path(HudMarkerIcons.PICTURE % def.key)
		var image: Image = Image.load_from_file(path)
		assert_not_null(image, "%s can be opened" % def.key)
		if image == null:
			continue
		assert_eq(image.get_size(), ICON_SIZE, "%s is the size the cards expect" % def.key)
		assert_eq(image.get_pixel(0, 0).a, 0.0, "nothing behind the %s" % def.key)
		assert_eq(image.get_pixel(ICON_SIZE.x - 1, ICON_SIZE.y - 1).a, 0.0)
		var used: Rect2i = image.get_used_rect()
		var across: bool = used.position.x <= TIGHT and used.end.x >= ICON_SIZE.x - TIGHT
		var down: bool = used.position.y <= TIGHT and used.end.y >= ICON_SIZE.y - TIGHT
		assert_true(across or down, "the %s fills its picture one way or the other" % def.key)
		assert_gt(used.position.x, 0, "with a little room left at the edge")
		assert_gt(used.position.y, 0)


func test_every_marker_can_be_told_by_its_outline_alone() -> void:
	var outlines: Dictionary[StringName, PackedByteArray] = {}
	for def: WeaponDef in _catalog.weapons:
		var outline: PackedByteArray = _outline(HudMarkerIcons.of(def).get_image())
		for other: StringName in outlines:
			var both: int = 0
			var either: int = 0
			for index: int in outline.size():
				both += outline[index] & outlines[other][index]
				either += outline[index] | outlines[other][index]
			assert_lt(float(both) / float(either), ALIKE, "%s and %s" % [def.key, other])
		outlines[def.key] = outline


func test_a_marker_that_names_its_own_icon_gets_that_one() -> void:
	var def: WeaponDef = _catalog.weapon(&"rifle").duplicate() as WeaponDef
	def.icon = PlaceholderTexture2D.new()
	assert_same(HudMarkerIcons.of(def), def.icon)


func test_a_marker_with_no_picture_anywhere_gets_none() -> void:
	var def: WeaponDef = _catalog.weapon(&"rifle").duplicate() as WeaponDef
	def.key = &"no_such_marker"
	def.icon = null
	assert_null(HudMarkerIcons.of(def), "and its card shows the name alone")
	assert_null(HudMarkerIcons.of(null))


## The picture as a black shape: 1 where the marker is and 0 around it.
func _outline(picture: Image) -> PackedByteArray:
	var outline := PackedByteArray()
	for y: int in picture.get_height():
		for x: int in picture.get_width():
			outline.append(int(picture.get_pixel(x, y).a > 0.5))
	return outline
