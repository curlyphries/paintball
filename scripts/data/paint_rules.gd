class_name PaintRules
extends Resource
## How big paint marks are and how many are kept.
## One file: data/paint.tres. Sizes are in metres and are half the width of the square a
## mark is drawn in: the paint itself fills about the middle half of that square.

@export_group("How many marks")
## Marks kept where paint stays for the whole match. The oldest is painted over first.
@export var capacity_persistent: int = 900
## Marks kept where the field is wiped between rounds.
@export var capacity_short: int = 240

@export_group("An ordinary mark")
@export var splat_radius_min: float = 0.27
@export var splat_radius_max: float = 0.4
## Small drops thrown out beside every mark, so it reads as a splash.
@export var drops: int = 2
@export var drop_radius_min: float = 0.07
@export var drop_radius_max: float = 0.13
## How far from the middle of the mark a drop lands.
@export var drop_reach_min: float = 0.25
@export var drop_reach_max: float = 0.5

@export_group("Edges")
## Paint that flies past the edge of what it hit carries on this far, looking for
## something behind to land on.
@export var carry_metres: float = 1.5
## The mark it leaves there, against the mark it came from.
@export var spill_scale: float = 0.5
## Paint also runs round the edge onto the next face. That mark, against the first one.
@export var wrap_scale: float = 0.4
## Marks smaller than this are not worth a place in the batch.
@export var smallest_mark: float = 0.04
