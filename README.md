# A Drum Game

A drum rhythm game for practice: play your own charts, slow songs down, loop the hard parts,
and see exactly where you miss.

<!-- screenshot: docs/screenshot.png -->

## Setup
Needs [Godot 4.7](https://godotengine.org) on Linux.
```sh
engine/godot/get_godot_cpp.sh
make bridge
./play.sh
```

## Songs
Bring your own. Point the game at a folder with one folder per song, each holding a `.tja`
chart and its audio. The game asks on first start, or add more in Settings (F4) > Songs.

## Play
`D F J K` are the drum keys, `F4` opens settings, `F1` lists every key.

Everything else: [docs/GUIDE.md](docs/GUIDE.md).
