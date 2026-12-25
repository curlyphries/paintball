class_name HudMarkerIcons
extends RefCounted
## Finds the little picture for a marker's card. A marker can name its own. Otherwise it is
## the side view of its model, and it is fine for there to be none.

## Where the side views are. `%s` is the marker's key.
const PICTURE := "res://assets/ui/marker_icons/%s.png"


## The marker's picture, or null when it has none. Cards show the name alone then.
static func of(def: WeaponDef) -> Texture2D:
	if def == null:
		return null
	if def.icon != null:
		return def.icon
	var path: String = PICTURE % def.key
	return load(path) as Texture2D if ResourceLoader.exists(path) else null
