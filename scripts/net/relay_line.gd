class_name RelayLine
extends RefCounted
## Makes words the server sent fit to show: one short line, with nothing in it that can't
## be seen. A server's line is somebody else's text, and on a plain ws:// connection
## anybody on the network can write it.

## The longest line shown. The relay's own lines are all shorter than this.
const MAX_LENGTH := 100
## What a line that was cut ends with.
const CUT_MARK := "..."
const SPACE := 32
## Three or more accent marks in a row on one letter. Two are kept, more than real words
## need. A hundred of them draw a tower over every line above it.
const PILE := "([\\p{Mn}\\p{Me}]{2})[\\p{Mn}\\p{Me}]+"
## Ranges of characters that draw nothing, or that turn the text around them the other
## way (which can make a row read as something it is not). First and last of each range.
const HIDDEN: PackedInt32Array = [
	0x7F,
	0x9F,
	0xAD,
	0xAD,
	0x61C,
	0x61C,
	0x180E,
	0x180E,
	0x200B,
	0x200F,
	0x2028,
	0x202E,
	0x2060,
	0x206F,
	0xFEFF,
	0xFEFF,
	0xFFF9,
	0xFFFB,
	0xE0000,
	0xE007F
]


## The text as one line of MAX_LENGTH characters at most. Line breaks and tabs become one
## space, hidden characters are dropped, a pile of accent marks on one letter is cut to
## two, and a line that was too long ends in "...".
static func clean(text: String) -> String:
	var kept: String = ""
	var thinned: String = RegEx.create_from_string(PILE).sub(text, "$1", true)
	for index: int in thinned.length():
		var point: int = thinned.unicode_at(index)
		if is_hidden(point):
			continue
		if point <= SPACE:
			# Runs of spaces, tabs and line breaks count as one space.
			if kept != "" and not kept.ends_with(" "):
				kept += " "
			continue
		kept += String.chr(point)
		if kept.length() > MAX_LENGTH:
			return kept.left(MAX_LENGTH - CUT_MARK.length()).strip_edges() + CUT_MARK
	return kept.strip_edges()


## True for a character that draws nothing or changes the direction of the text.
static func is_hidden(point: int) -> bool:
	for index: int in range(0, HIDDEN.size(), 2):
		if point >= HIDDEN[index] and point <= HIDDEN[index + 1]:
			return true
	return false
