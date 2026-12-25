extends GutTest
## The markers as a set: each has a name, kind, colour, sound and model of its own, friendly
## words and sensible numbers. A marker you add yourself is checked here too.

## The quickest trigger the online test has tried. A faster one could send more messages
## than the relay lets through.
const FASTEST_PULL := 0.1
## Words a player must never read on a marker.
const BANNED: Array[String] = ["gun", "weapon", "kill", "dead", "rifle", "sniper", "pistol"]

var _catalog: GameCatalog


func before_all() -> void:
	_catalog = GameCatalog.load_default()


func test_every_marker_has_a_name_and_a_kind_of_its_own() -> void:
	var names: Dictionary[String, StringName] = {}
	var kinds: Dictionary[String, StringName] = {}
	for def: WeaponDef in _catalog.weapons:
		assert_ne(def.display_name, "", "%s has a name" % def.key)
		assert_ne(def.class_word, "", "%s says what kind of marker it is" % def.key)
		assert_lte(def.class_word.length(), 18, "%s: the kind is a word or three" % def.key)
		assert_false(names.has(def.display_name.to_lower()), "%s shares its name" % def.key)
		assert_false(kinds.has(def.class_word.to_lower()), "%s shares its kind" % def.key)
		names[def.display_name.to_lower()] = def.key
		kinds[def.class_word.to_lower()] = def.key


func test_every_marker_has_a_colour_a_sound_and_a_model_of_its_own() -> void:
	var colours: Array[Color] = []
	var sounds: Dictionary[String, StringName] = {}
	var models: Array[PackedScene] = []
	for def: WeaponDef in _catalog.weapons:
		for other: Color in colours:
			var apart := Vector3(
				other.r - def.paint_color.r,
				other.g - def.paint_color.g,
				other.b - def.paint_color.b
			)
			assert_gt(apart.length(), 0.2, "%s has a paint colour of its own" % def.key)
		colours.append(def.paint_color)
		assert_not_null(def.shot_sound, "%s has a sound" % def.key)
		var sound: String = "%s@%.2f" % [def.shot_sound.resource_path, def.shot_pitch]
		assert_false(sounds.has(sound), "%s sounds exactly like %s" % [def.key, sounds.get(sound)])
		sounds[sound] = def.key
		assert_not_null(def.model, "%s has a model" % def.key)
		assert_does_not_have(models, def.model, "%s has a model of its own" % def.key)
		models.append(def.model)


func test_the_words_on_every_marker_are_friendly() -> void:
	for def: WeaponDef in _catalog.weapons:
		var words: String = " %s %s %s " % [def.display_name, def.class_word, def.blurb]
		for bad: String in BANNED:
			var found: bool = RegEx.create_from_string("(?i)\\b%s" % bad).search(words) != null
			assert_false(found, "%s says '%s': %s" % [def.key, bad, words])


func test_every_markers_numbers_are_sane() -> void:
	for def: WeaponDef in _catalog.weapons:
		var who: String = String(def.key)
		assert_between(def.fire_interval, FASTEST_PULL, 2.0, who)
		assert_between(def.magazine, 1, 150, who)
		assert_between(def.reload_time, 0.5, 4.0, who)
		assert_between(def.muzzle_speed, 25.0, 200.0, who)
		assert_between(def.spread, 0.0, 0.1, who)
		assert_between(def.range_metres, 10.0, 120.0, who)
		assert_between(def.drop, 1.0, 15.0, who)
		assert_between(def.drag, 0.0, 1.0, who)
		assert_between(def.zoom_fov, 15.0, 70.0, who)
		assert_between(def.pellets, 1, NetProtocol.MAX_PELLETS, who)
		assert_lte(def.good_range_max, def.range_metres, who)
		assert_lt(def.good_range_min, def.good_range_max, who)


## A sprint much over the ordinary one makes a player too hard to hit.
func test_no_marker_runs_more_than_a_tenth_faster() -> void:
	for def: WeaponDef in _catalog.weapons:
		assert_between(def.move_scale, 0.8, 1.1, String(def.key))


func test_there_is_one_backup_and_the_rest_are_main_markers() -> void:
	assert_true(_catalog.sidearm().sidearm)
	assert_eq(_catalog.primaries().size(), _catalog.weapons.size() - 1)
	for def: WeaponDef in _catalog.primaries():
		assert_false(def.sidearm, "%s is a main marker" % def.key)
