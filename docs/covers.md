# Song covers

One folder per song, named exactly like the song's folder in `taiko_library/`:

```
covers/<song folder>/
  cover.jpg      shown in the song browser (.png / .webp also work)
  source.md      where the image came from
  candidates/    preview thumbnails while the song waits for review (removed once decided)
```

`tools/covers.py` fills these in (see its `--help`); `VERIFY.md` has the rules for whoever
reviews the candidates. `review.json` (review state), `taiko_soundtracks.json` (pre-indexed
Taiko soundtracks), and `artist_names.json` (artist name cache) are the script's bookkeeping.
A cover added by hand only needs the folder and `cover.jpg`. `.gdignore` keeps Godot from
importing the images (the game reads them from disk).
