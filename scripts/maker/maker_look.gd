class_name MakerLook
extends RefCounted
## The maker's colours that carry meaning (the notes' colours are the game's own, skin.gd TINT)
## and the one colour a screen may add to ink and paper: the chart's level colour, the hero.

const DON := Color("#eb452c")
const KA := Color("#438ead")
const ROLL := Color("#fcb806")
const BALLOON := Color("#e05ab0")
const GOGO := Color("#ff3a8a")


## the colour of the chart's level (the song list's scale is the stars 1-10)
static func hero(level: int) -> Color:
	return Browser.level_color(float(mini(level, 10)))
