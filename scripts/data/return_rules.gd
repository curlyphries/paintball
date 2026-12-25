class_name ReturnRules
extends Resource
## The numbers for coming back in after a tag: how long nobody can tag you, and what makes
## a place on the map a fair one to come back at. One file: data/returns.tres.

@export_group("Coming back in")
## Seconds nobody can tag you after you come back in, unless you shoot first.
@export var protection_seconds: float = 2.0

@export_group("Somewhere new")
## Nobody comes back in closer to an enemy than this, in metres.
@export var enemy_distance: float = 18.0
## An enemy further off than this cannot spoil a place by having a clear line to it.
@export var sight_distance: float = 70.0
## A line of sight is looked for from an enemy's eyes to this high above the place.
@export var sight_height: float = 1.2
## The other team's base is its ring and this much more around it, in metres.
@export var base_margin: float = 2.0
## Nobody comes back in this close to where they were just tagged, in metres.
@export var tag_spot_distance: float = 8.0
## A place with anybody standing this close to it is taken, in metres.
@export var crowd_distance: float = 2.5
## A place handed out stays taken for this long, so two players coming back in the same
## moment never get the same one.
@export var claim_seconds: float = 2.0

@export_group("Places")
## Two marked spots closer together than this count as one place, in metres. A base's
## five spawn spots become one or two, so "somewhere new" is not "your base" most of the
## time.
@export var place_spacing: float = 4.0

@export_group("Online")
## Another machine believes a return that lands this close to one of the map's places,
## in metres. Wider than a step to the side, which is how far a crowded place moves you.
@export var claim_slack: float = 2.5
