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


## What a blueprint is tinted with (its band on the lanes, its name tape and its shelf entry): the
## colours the maker already has, in turn; the sixth is plain paper.
const TINT_N := 6


static func tint(i: int) -> Color:
	match posmod(i, TINT_N):
		0:
			return ROLL
		1:
			return KA
		2:
			return BALLOON
		3:
			return DON
		4:
			return Palette.PRINT_GREY
	return Palette.PRINT_PAPER
