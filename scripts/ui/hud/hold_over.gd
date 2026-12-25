class_name HudHoldOver
extends RefCounted
## The hold-over marks under a crosshair: for the marker in hand, where a target a given
## distance off has to sit for the ball to come down on it. A flat marker gets none.

const MAX_MARKS := 4
## A mark closer to the middle than this many pixels would only clutter the crosshair.
const MIN_PIXELS := 7.0
## And one closer than this to the mark above it would print its number over that one's.
const MIN_APART := 12.0
const MARK_HALF_WIDTH := 6.0
const FONT_SIZE := 14


## The distances a marker gets marks for, in metres: even steps out to its range.
static func distances(def: WeaponDef) -> PackedInt32Array:
	var marks := PackedInt32Array()
	if def == null or def.range_metres < 10.0:
		return marks
	var step: int = maxi(ceili(def.range_metres / float(MAX_MARKS) / 10.0) * 10, 10)
	var metres: int = step
	while float(metres) <= def.range_metres and marks.size() < MAX_MARKS:
		marks.append(metres)
		metres += step
	return marks


## How far under the middle of the screen a target metres away sits when the marker is
## tipped up enough to hit it. fov is the camera's, top to bottom, in degrees. half_height
## is half the screen's height in whatever units the answer should be in.
static func offset(def: WeaponDef, metres: float, fov: float, half_height: float) -> float:
	var pitch: float = Ballistics.launch_pitch(def, metres, 0.0)
	return tan(pitch) / tan(deg_to_rad(clampf(fov, 1.0, 170.0)) * 0.5) * half_height


## Draws the marks on a HUD piece, down from centre: a short line each with its distance.
static func draw_marks(
	canvas: Control, centre: Vector2, def: WeaponDef, fov: float, half_height: float, tint: Color
) -> void:
	var font: Font = canvas.get_theme_default_font()
	var clear_from: float = MIN_PIXELS
	for metres: int in distances(def):
		var down: float = offset(def, float(metres), fov, half_height)
		if down < clear_from or down > half_height * 0.9:
			continue
		clear_from = down + MIN_APART
		var at: Vector2 = centre + Vector2(0.0, down)
		var left: Vector2 = at - Vector2(MARK_HALF_WIDTH, 0.0)
		var right: Vector2 = at + Vector2(MARK_HALF_WIDTH, 0.0)
		canvas.draw_line(left - Vector2(1, 0), right + Vector2(1, 0), HudStyle.OUTLINE, 4.0, true)
		canvas.draw_line(left, right, tint, 1.6, true)
		var words := Vector2(right.x + 5.0, at.y + float(FONT_SIZE) * 0.36)
		var text: String = str(metres)
		canvas.draw_string_outline(
			font, words, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, 4, HudStyle.OUTLINE
		)
		canvas.draw_string(font, words, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, tint)
