class_name HudLoadoutWords
extends RefCounted
## The words about a marker that the picker, the marker strip and the Play screen share.

## The view when not aiming, in degrees. Zoom is said as how many times closer than that.
const BASE_FOV := 75.0
## What sits between two parts of a line.
const SEPARATOR := " · "


## The marker's own name, such as "Hornet".
static func marker_name(def: WeaponDef) -> String:
	return def.display_name


## "Hornet · Fast and light": the marker's own name and the kind it is.
static func full_name(def: WeaponDef) -> String:
	if def.class_word.is_empty():
		return marker_name(def)
	return marker_name(def) + SEPARATOR + def.class_word


## The name in capitals, for a card.
static func card_name(def: WeaponDef) -> String:
	return marker_name(def).to_upper()


## "Fast and light · The fastest trigger there is." The kind of marker, then what it is for.
static func kind_and_use(def: WeaponDef) -> String:
	var parts: PackedStringArray = []
	if not def.class_word.is_empty():
		parts.append(def.class_word)
	if not def.blurb.is_empty():
		parts.append(def.blurb)
	return SEPARATOR.join(parts)


## "7.7 shots a second · 30 in the hopper · reaches 50 m", plus what makes it special. Short
## enough for one line of a menu row.
static func short_numbers(def: WeaponDef) -> String:
	var pulls: String = _short(1.0 / maxf(def.fire_interval, 0.01))
	var parts: PackedStringArray = [
		"%s %s a second" % [pulls, "shot" if pulls == "1" else "shots"],
		"%d in the hopper" % def.magazine,
		"reaches %d m" % roundi(def.range_metres),
	]
	if def.pellets > 1:
		parts.append("%d balls a pull" % def.pellets)
	if def.has_zoom():
		var zoom: String = _short(BASE_FOV / def.zoom_fov)
		parts.append("%sx scope" % zoom if def.scope else "%sx zoom" % zoom)
	return SEPARATOR.join(parts)


static func _short(value: float) -> String:
	var rounded: float = snappedf(value, 0.1)
	return str(int(rounded)) if is_equal_approx(rounded, roundf(rounded)) else "%.1f" % rounded
