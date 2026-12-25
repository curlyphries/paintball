extends GutTest
## The strip for picking a marker: a card for each main marker, the buttons that pick on
## the device in hand, when it is on screen, and that it keeps to its place there. Then the
## words about a marker.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const ME := 1
const OTHER := 100
## Before the whistle the strip is on the bottom edge, in the middle, with the button hints
## beside it in the left corner. This is the room they leave it on a screen 1280 wide, on
## keys and on a controller, where they are longer.
const ROOM_ON_KEYS := 764.0
const ROOM_ON_PAD := 722.0
## While you are out it is higher up, on the banner, and only the marker panel in the right
## corner is near.
const ROOM_WHILE_OUT := 850.0

var _field: RefCounted
var _ctx: MatchContext
var _body: Combatant
var _picker: HudLoadoutPicker


func before_each() -> void:
	_field = FieldKit.new(self)
	_ctx = _field.ctx
	_ctx.local_id = ME
	_body = _field.add_body(ME, FieldKit.RED, Vector3.ZERO, false)
	_ctx.loadouts.offer(ME, _ctx.catalog.primaries(), [_ctx.catalog.sidearm()])
	_body.hold_at(Vector3.ZERO, 0.0)
	_picker = HudLoadoutPicker.new()
	# The strip is measured as it is drawn: in the look the whole HUD shares.
	_picker.theme = HudStyle.build_theme()
	add_child_autofree(_picker)
	_picker.setup(_ctx)
	_hold(false)


func after_each() -> void:
	_field.close()
	GameSettings.last_input_device = InputGlyphs.Device.KEYBOARD_MOUSE
	GameSettings.last_pad_device = -1


## Tells the strip which device is in the player's hands.
func _hold(on_pad: bool) -> void:
	var glyphs: InputGlyphs = _picker.get_node("Glyphs") as InputGlyphs
	if on_pad:
		var button := InputEventJoypadButton.new()
		button.button_index = JOY_BUTTON_A
		button.pressed = true
		glyphs.note_event(button)
	else:
		var key := InputEventKey.new()
		key.keycode = KEY_A
		key.pressed = true
		glyphs.note_event(key)
	assert_eq(glyphs.is_gamepad(), on_pad)


## Puts the player in play and tags them straight away.
func _tag_the_player() -> void:
	_body.put_in_play(Vector3.ZERO, 0.0)
	_body.tag_out(OTHER, Vector3.ZERO)
	assert_eq(_body.status, Combatant.Status.OUT)


## Every line of text under a node, in order, with a space between.
func _words(root: Node) -> String:
	var found: PackedStringArray = []
	for label: Node in root.find_children("*", "Label", true, false):
		if (label as Label).visible:
			found.append((label as Label).text)
	return " ".join(found)


func _cards() -> Node:
	return _picker.find_child("Cards", true, false)


func test_every_main_marker_has_a_card_with_its_number_key() -> void:
	_picker.refresh_now()
	assert_eq(_words(_cards()), "1 TRAILBLAZER 2 HORNET 3 CONFETTI 4 STARGAZER")
	assert_string_contains(_words(_picker), HudLoadoutPicker.TITLE_START)
	assert_string_contains(_words(_picker), "All-rounder", "it says what the pick is good at")


func test_the_pick_stands_out_and_the_strip_follows_it() -> void:
	_ctx.loadouts.choose(ME, 1)
	await wait_process_frames(2)
	assert_true(_picker.visible)
	assert_eq(_words(_cards().get_node("Chosen")), "2 HORNET")
	assert_string_contains(_words(_picker), "Fast and light")
	var icon: Texture2D = HudMarkerIcons.of(_ctx.loadouts.picked(ME))
	var pictures: Array[Node] = _cards().find_children("*", "TextureRect", true, false)
	assert_eq(pictures.size(), 0 if icon == null else 1, "only the pick has its picture")


func test_a_controller_gets_its_step_buttons_instead_of_the_number_keys() -> void:
	_hold(true)
	_picker.refresh_now()
	assert_eq(_words(_cards()), "LB TRAILBLAZER HORNET CONFETTI STARGAZER RB")


func test_the_cards_follow_a_changed_key() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_X
	InputRemap.rebind(&"weapon_3", key)
	_picker.refresh_now()
	assert_string_contains(_words(_cards()), "X CONFETTI")
	InputRemap.reset_to_defaults()


func test_the_strip_is_only_for_somebody_waiting_to_come_in() -> void:
	assert_true(_picker.wanted(), "before the whistle")
	_body.put_in_play(Vector3.ZERO, 0.0)
	assert_false(_picker.wanted(), "in play")
	_tag_the_player()
	assert_true(_picker.wanted(), "tagged")
	_ctx.phase = MatchStage.Phase.MATCH_OVER
	assert_false(_picker.wanted(), "the match is over")
	_ctx.phase = MatchStage.Phase.PLAYING
	_ctx.loadouts.forget(ME)
	assert_false(_picker.wanted(), "nothing to pick from")
	_ctx.local_id = -1
	assert_false(_picker.wanted(), "only watching")


func test_out_until_the_next_round_a_controller_has_no_way_to_pick() -> void:
	_ctx.config = _ctx.catalog.mode(&"elimination")
	_ctx.rules = ModeFactory.create(_ctx.config)
	_ctx.rules.setup(_ctx.config, _ctx.roster, _ctx.scores)
	_hold(true)
	assert_true(_picker.wanted(), "before the whistle its step buttons pick")
	_tag_the_player()
	assert_false(_picker.wanted(), "now they move between teammates")
	_hold(false)
	assert_true(_picker.wanted(), "the number keys still pick")
	_picker.refresh_now()
	assert_string_contains(_words(_picker), HudLoadoutPicker.TITLE_OUT)


func test_the_strip_never_grows_wider_than_its_place_on_the_screen() -> void:
	for out: bool in [false, true]:
		if out:
			_tag_the_player()
		for on_pad: bool in [false, true]:
			_hold(on_pad)
			var room: float = ROOM_ON_PAD if on_pad else ROOM_ON_KEYS
			if out:
				room = ROOM_WHILE_OUT
			for pick: int in _ctx.loadouts.options_for(ME).size():
				_ctx.loadouts.choose(ME, pick)
				_picker.refresh_now()
				assert_lte(
					_picker.get_combined_minimum_size().x,
					room,
					"out %s, controller %s, pick %d" % [out, on_pad, pick]
				)


func test_the_words_about_a_marker() -> void:
	var smg: WeaponDef = _ctx.catalog.weapon(&"smg").duplicate() as WeaponDef
	assert_eq(HudLoadoutWords.full_name(smg), "Hornet · Fast and light")
	smg.class_word = ""
	assert_eq(HudLoadoutWords.full_name(smg), "Hornet")
	assert_eq(HudLoadoutWords.kind_and_use(smg), smg.blurb)


func test_the_numbers_of_a_marker_in_one_line() -> void:
	var def := WeaponDef.new()
	def.fire_interval = 0.13
	def.magazine = 30
	def.range_metres = 50.0
	assert_eq(
		HudLoadoutWords.short_numbers(def), "7.7 shots a second · 30 in the hopper · reaches 50 m"
	)
	def.fire_interval = 1.0
	def.pellets = 8
	def.zoom_fov = 50.0
	assert_eq(
		HudLoadoutWords.short_numbers(def),
		"1 shot a second · 30 in the hopper · reaches 50 m · 8 balls a pull · 1.5x zoom"
	)
	def.scope = true
	assert_string_ends_with(HudLoadoutWords.short_numbers(def), "1.5x scope")
