extends Node
## The game's colours (autoload "Palette"). A theme is two colours, a dark background and an
## accent; every other shade (cards, borders, text, lane, panel) is worked out from them, so
## presets and custom picks look equally consistent. Note colours (don, ka, rolls), star and
## density colours and judgement colours stay fixed: they carry meaning.

signal changed

const PRESETS := {
	"Night purple": ["#120e26", "#ffcf3d"],
	"Ocean": ["#08182a", "#4fd1ff"],
	"Sakura": ["#22101c", "#ff8fc8"],
	"Forest": ["#0c1d15", "#9be36b"],
	"Ember": ["#1e0e0a", "#ff9a3c"],
	"Mono": ["#121212", "#f2f2f2"],
}

var theme_name := "Night purple"
var bg: Color  ## screen background
var plate: Color  ## cards, chips, the lane
var plate_on: Color  ## selected card / chip
var rim: Color  ## borders, barlines
var panel: Color  ## the lane's left panel, darker than the background's cards
var paper: Color  ## main text
var mist: Color  ## secondary text
var accent: Color  ## selection, highlights, gauge when clearing
var gogo: Color  ## the lane during go-go time

## The street-print screens' base (UI, last section). Fixed and monochrome, whatever the theme: colour on those
## screens comes only from the cover's palette and the course colour. These are the Mono preset's shades.
const PRINT_INK := Color("#121212")  ## the dark: text on paper, the wall, the band
const PRINT_PAPER := Color(0.98, 0.98, 0.98)  ## light: text and fills on ink
const PRINT_GREY := Color(0.8, 0.8, 0.8)  ## secondary text on ink
const PRINT_PLATE := Color(0.19058824, 0.19058824, 0.19058824)  ## a panel's back on the wall
const PRINT_STOCK := Color(0.931, 0.931, 0.931)  ## the poster's paper: a shade under PRINT_PAPER


func _ready() -> void:
	var t: String = Settings.args.get("theme", Settings.get_v("theme"))  # --theme NAME: this run only
	if t == "Custom":
		use_custom(Color(Settings.get_v("theme_bg")), Color(Settings.get_v("theme_accent")), false)
	else:
		use_preset(t if PRESETS.has(t) else "Night purple", false)


## a course colour pulled toward ink, for dots printed on that colour
func ink_tinted(course: Color) -> Color:
	return course.lerp(PRINT_INK, 0.3)


func use_preset(name: String, save := true) -> void:
	theme_name = name
	_derive(Color(PRESETS[name][0]), Color(PRESETS[name][1]))
	if save:
		Settings.set_v("theme", name)


func use_custom(background: Color, accent_color: Color, save := true) -> void:
	theme_name = "Custom"
	_derive(background, accent_color)
	if save:
		Settings.set_v("theme", "Custom")
		Settings.set_v("theme_bg", background.to_html(false))
		Settings.set_v("theme_accent", accent_color.to_html(false))


func _derive(background: Color, accent_color: Color) -> void:
	var h := background.h
	var s := background.s
	var v := clampf(background.v, 0.04, 0.3)  # stays a dark theme, so light text reads on it
	bg = Color.from_hsv(h, s, v)
	plate = Color.from_hsv(h, s * 0.9, v + 0.12)
	plate_on = Color.from_hsv(h, s * 0.85, v + 0.19)
	rim = Color.from_hsv(h, s * 0.6, v + 0.3)
	panel = Color.from_hsv(h, s, v * 0.75 + 0.02)
	paper = Color.from_hsv(h, minf(s, 0.06), 0.98)
	mist = Color.from_hsv(h, minf(s, 0.28), 0.8)
	accent = accent_color
	gogo = plate.lerp(Color("#ff3a8a"), 0.22)
	RenderingServer.set_default_clear_color(bg)
	changed.emit()
