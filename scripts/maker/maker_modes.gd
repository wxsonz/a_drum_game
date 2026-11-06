class_name MakerModes
extends RefCounted
## The maker's four modes (the mockups of 2026-11-06): TIMING, NOTES, SECTIONS, BLUEPRINT.
## One table, so the frame, the side panel, the rows and the strip all agree on what a mode is:
## its name and F-key, its one-line hint, the strip's parts and its height (0: no rows at all),
## where the speed graph sits in the strip, the keys the side panel lists, and whether notes can
## be placed in it. Every mode keeps the transport, the preview (V), the whole-song strip,
## the middle-drag pan, save and one shared undo history.
##
## The strips, top to bottom: the sections as tapes, the go-go band, the flags (tempo, meter,
## barline), the speed graph. A mode takes the parts it is about:
##   TIMING    the tempo changes alone: the waveform is in the lanes and the head row, the offset is
##             bar 1's line and the BPM a beat line (the waveform card)
##   NOTES     the speed graph under each row, and nothing that is a bar thing
##   SECTIONS  the bar things: sections, go-go, meter, barline (the bar-block view is its own card)
##   BLUEPRINT no rows: a page (its card fills it)

const ORDER := ["timing", "notes", "sections", "blueprint"]

const NAME := {
	"timing": "TIMING", "notes": "NOTES", "sections": "SECTIONS", "blueprint": "BLUEPRINT",
}

const FKEY := {"timing": "F1", "notes": "F2", "sections": "F3", "blueprint": "F4"}

## One line each, and short enough to fit beside the transport at 1280 wide (measured: TIMING 501 px
## in a 554 px room, NOTES 436/574, SECTIONS 380/495, BLUEPRINT 369/459). The mode line never cuts a
## hint mid-word: maker_top.gd drops whole words and adds its ellipsis only if that fits too.
const HINT := {
	"timing": "DRAG BAR 1 · DRAG A BEAT FOR THE BPM · TAP THE TEMPO · WHEEL ZOOM",
	"notes": "BRUSH, RADIAL, SNAPS, SELECT · DRAG USES IN FROM THE SHELF",
	"sections": "DRAG BARS TO REORDER · RESIZE = METER · SHIFT+CLICK",
	"blueprint": "ONE PATTERN AT THE SONG'S TEMPO · USES TO NOTES",
}

## the timing strip's height per mode, px (blueprint has no rows)
const STRIP_H := {"timing": 50.0, "notes": 44.0, "sections": 46.0, "blueprint": 0.0}

## the speed graph's top and bottom in the strip, px from its top (none where there is no graph)
const GRAPH_Y := {"timing": Vector2(52.0, 84.0), "notes": Vector2(6.0, 38.0)}

## what each mode's strip holds
const PARTS := {
	"timing": {"sections": false, "gogo": false, "tempo": true, "meter": false, "barline": false, "graph": false},
	"notes": {"sections": false, "gogo": false, "tempo": false, "meter": false, "barline": false, "graph": true},
	"sections": {"sections": true, "gogo": true, "tempo": false, "meter": true, "barline": true, "graph": false},
	"blueprint": {"sections": false, "gogo": false, "tempo": false, "meter": false, "barline": false, "graph": false},
}

## the word a row's gutter shows beside the strip
const GUTTER := {"timing": "TIMING", "notes": "SPEED", "sections": "BARS", "blueprint": ""}

## The brush places notes in TIMING and NOTES; SECTIONS and BLUEPRINT are about bars and patterns.
const NOTES_OK := {"timing": true, "notes": true, "sections": false, "blueprint": false}

## The side panel lists only its mode's keys: [key, what it does].
const KEYS := {
	"timing": [
		["SPACE", "PLAY"], ["T", "TAP"], ["ENTER", "SET TEMPO"], ["M", "METRO"],
		["DRAG BAR 1", "OFFSET"], ["DRAG A BEAT", "BPM"], ["WHEEL", "ZOOM"],
		["SHIFT B", "BAR 1 HERE"], ["V", "PREVIEW"], ["P", "TEST PLAY"], ["G", "FILES"],
		["CTRL Z Y", "UNDO"], ["CTRL S", "SAVE"], ["TAB", "MODE"], ["MID-DRAG", "PAN"],
	],
	"notes": [
		["Q", "RADIAL"], ["F", "SWAP D/K"], ["/", "TYPE"], ["R", "ROLL"],
		["B", "BALLOON"], ["SHIFT", "BIG"], ["S-DRAG", "SELECT"], ["R-CLICK", "DELETE"],
		["CTRL C V", "COPY"], ["DEL", "REMOVE"], ["1-8", "SNAP"], ["ALT WHEEL", "ZOOM"],
		["MID-DRAG", "PAN"], ["TAB", "MODE"],
	],
	"sections": [
		["CLICK", "SELECT"], ["SHIFT CLICK", "RUN"], ["DRAG", "SWAP"], ["ALT DRAG", "COPY"],
		["ESC", "CANCEL"], ["METER", "CHIPS"], ["CTRL Z Y", "UNDO"], ["TAB", "MODE"],
	],
	"blueprint": [
		["CLICK", "PICK ONE"], ["SPACE", "PLAY IT"], ["R", "ROLL"], ["B", "BALLOON"],
		["S-DRAG", "SELECT"], ["CTRL C V", "COPY"], ["DEL", "REMOVE"], ["R-CLICK", "MENU"],
		["1-8", "SNAP"], ["F2", "NOTES"], ["TAB", "MODE"],
	],
}


static func index(m: String) -> int:
	return maxi(ORDER.find(m), 0)


## the mode `d` steps from `m`, in the order the tabs are in (Tab cycles, Shift+Tab back)
static func step(m: String, d: int) -> String:
	return ORDER[posmod(index(m) + d, ORDER.size())]


static func parts(m: String) -> Dictionary:
	return PARTS.get(m, PARTS["timing"])


static func strip_h(m: String) -> float:
	return float(STRIP_H.get(m, 90.0))


static func graph_y(m: String) -> Vector2:
	return GRAPH_Y.get(m, GRAPH_Y["timing"])


## whether the brush, the rolls and the selection do anything here
static func notes_ok(m: String) -> bool:
	return bool(NOTES_OK.get(m, true))
