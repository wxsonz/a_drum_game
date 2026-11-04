# Verifying song covers

You review cover candidates for songs in a rhythm game, one song at a time. A wrong cover is
worse than no cover: **when unsure, reject.**

## Loop

Run from `taiko_game/`:

1. `python3 tools/covers.py next --thumbs` prints the next song and its candidates (exit
   code 1 = nothing left). With `--thumbs`, each candidate has a `preview:` image file; look
   at it if you can see images.
2. Decide, then run exactly one of:
   - `python3 tools/covers.py accept '<song folder>' N --note "short reason"`
   - `python3 tools/covers.py reject '<song folder>' --reason "short reason"`
3. Repeat.

The song folder must be passed exactly as printed (it is already quoted in the DECIDE lines).

## Prefer anime art

The cover should show **which anime (or game) the song is from at a glance**. Candidates are
listed anime art first:

1. **Anime-edition jackets** (`edition: … (ANIME EDITION)`, e.g. 期間生産限定盤 / アニメ盤): the
   song's own release, drawn in the anime's style. Best choice when it passes the rules below.
2. **`ANIME POSTER`** candidates (from AniList): the anime's poster. Accept one only if it is
   the **same series and season** as the subtitle names (`Sword Art Online Alicization` →
   "Sword Art Online: Alicization", not the first season, a movie or a spin-off; for a song
   from a movie, the movie). Prefer the TV series over specials and recaps. The artist rules
   below don't apply to posters.
3. Regular covers: if you can see the previews, prefer one showing the anime's characters
   or art over an artist photo or a logo; otherwise fall back to the rules below.

## NAMCO Original songs

These were made for the game; their release is the **Taiko no Tatsujin soundtrack**. Their
candidates are `TAIKO SOUNDTRACK` entries (earliest first, usually the game the song debuted
in) and releases by the song's own credited artist. Accept the first `TAIKO SOUNDTRACK` whose
"found as" title is this song; the artist rule doesn't apply to soundtracks (they are
various-artists by nature). With no candidates, reject: a different Taiko soundtrack's cover
is not this song's.

## Other categories

For Pop and the rest there are usually no anime candidates; judge the regular covers as below.

## Accept a release cover (not a poster) only if all of these hold

1. **It is a release of this song by its artist.** Prefer, in order:
   - a single whose title is the song (`title (ja)` or `title`), or names it alongside a
     B-side (e.g. "一度だけの恋なら / ルンがピカッと光ったら");
   - otherwise another single, EP or studio album **by the same artist** that has the song
     ("found as: song … on this release"); prefer the original album over best-ofs, and
     studio releases over live ones.
   The `ALSO FOUND …` list shows matching releases that have no cover. If the song's own
   single is there, that's fine: fall back to the next best rule above.
2. **The artist matches.** Each candidate has a line `same artist as the song's own
   recordings:` worked out from Kana/Romaji normalization and English artist names (Walküre = ワルキューレ):
   - `yes`: fine;
   - `NO`: **never accept**, even when the title matches (remixes, covers, collabs);
   - `unknown`: the script couldn't tell; accept only if the credited artist is clearly the
     `artist?` from the subtitle in another script or spelling, otherwise reject.
3. **It is not** (except a `TAIKO SOUNDTRACK` for a NAMCO Original song) a compilation, "best of" by various artists, karaoke/instrumental-only
   release, cover version by someone else, music box/piano arrangement, or a release for a
   different song with a similar name.
4. **If you can see the preview**, it looks like real release artwork (not blank, not a
   placeholder, not a photo of a CD on a table).

When several candidates qualify, take the earliest single for the song over albums, and an
original release over a reissue.

## Reject when

- no candidate meets every rule above;
- the only matches are compilations, covers, karaoke, or other artists;
- the title only resembles the song (common Japanese words, short titles) and nothing
  confirms it is the same song;
- you cannot tell. Say what was missing, e.g. `--reason "only various-artists compilations"`.

Category hints: for **Anime**, **Game Music** and **VOCALOID™ Music** the subtitle often
names the series or producer; the anime's own opening/ending single is the best cover. For
**NAMCO Original** songs (made for the game) there is usually no release: reject unless a
candidate is clearly that exact song by that exact composer.

Notes and reasons are short (under 15 words) and say *why*, e.g.
`--note "single titled after the song, artist ワルキューレ = Walküre"`.
