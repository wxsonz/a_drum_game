# 00 Why: the philosophy

These rules borrow from 42 and from Unix, but they belong to neither. They
keep what helps a human trace a whole game and drop what doesn't.

## What 42 gets right, and where it fails

42 teaches **primitive, dumb code**. If the code is simple enough, you
can predict its output. Clever code is hard to maintain. We keep that.

But 42 limits the **inside** of code: 25 lines per function, 5 functions
per file. So one idea gets cut into five pieces across three files. Each
piece is easy to read, but the whole design is hard to trace. If the design
was messy to begin with, the cuts hide the mess instead of fixing it.

This is the difference between **local** and **global** readability.
We want both, and global matters more: a reviewer has to see the whole design,
not only the pieces.

## What Unix gets right, and where it is too general

"Do one thing well" never says what a *thing* is. For shell tools, a thing
is a program that reads and writes text. A game has no such natural unit,
because everything happens inside one frame. We keep three Unix ideas that do
carry over:

- **Data is the interface.** Parts talk through plain data they can both
  see, not by calling each other.
- **Mechanism vs policy.** The engine provides mechanism (draw, play sound,
  read keys). The game is policy (the rules).
- **Text where a human looks.** Dumps, replays and commands are text,
  so `diff`, `grep` and `awk` work as debuggers.

## Our principles

1. **Readable from the top down.** Context → layout → data → order →
   details. Each level has exactly one home (README → folders → `FIELDS.md` →
   `tick.c` → system code). A reader never has to guess where to look next.
2. **Data first.** Decide the data, and the code follows from it. Review the
   data change before the code change.
3. **Dumb code.** Predictable beats clever. Straight lines beat
   abstractions.
4. **Deep systems, small surface.** Limit what a system *shows* to the
   outside, not how long its inside is. A system can do a lot of work behind
   one or two functions.
5. **The engine is a plug-in.** The game rules never know which engine
   draws them. Godot today, my own engine later.
6. **The LLM builds, the human reviews.** Every rule must be easy to check,
   by a script or by a quick look. A rule nobody can check will drift.
7. **The team has the shape of the code.** The LLMs that build the game are
   organised like its folders: a manager over the top, one worker per
   folder, and QA checking each worker (`14_team.md`).

## Where the ideas come from (read these)

| Idea | Source |
|---|---|
| Deep vs shallow modules; small interfaces | John Ousterhout, *A Philosophy of Software Design* |
| Long, straight functions can be clearer than many small ones | John Carmack, [on inlined code](http://number-none.com/blow/john_carmack_on_inlined_code.html) |
| Write first, extract only when you see repetition | Casey Muratori, [Semantic Compression](https://caseymuratori.com/blog_0015) |
| Behaviour should be visible where it happens | Carson Gross, [Locality of Behaviour](https://htmx.org/essays/locality-of-behaviour/) |
| "Data dominates"; simple beats fancy | Rob Pike, [5 rules of programming](https://users.ece.utexas.edu/~adnan/pike.html) |
| Games as data → transform → data | Richard Fabian, [Data-Oriented Design](https://www.dataorienteddesign.com/dodbook/) |
| Pure core, thin engine shell | Gary Bernhardt, "Functional Core, Imperative Shell" |
| Game layer gets memory and input passed in | Casey Muratori, Handmade Hero (platform layer vs game layer) |
| Fixed timestep: catch up, cap, blend between ticks | Glenn Fiedler, [Fix Your Timestep!](https://gafferongames.com/post/fix_your_timestep/) |
| Same inputs → same game; replays and desync diffs | Factorio Friday Facts [#76](https://factorio.com/blog/post/fff-76), [#188](https://factorio.com/blog/post/fff-188) |
| Arenas and handles | see `06_memory.md` |
| A module hides its inside behind a small interface | David Parnas, *On the Criteria To Be Used in Decomposing Systems into Modules* (1972) |
| A system mirrors the team that builds it | Melvin Conway, Conway's law (1968) |
| What a part needs, guarantees and keeps true, written down | Bertrand Meyer, design by contract |
| A central LLM splits the work and hands it to workers | Anthropic, [Building effective agents](https://www.anthropic.com/engineering/building-effective-agents) (orchestrator-workers) |
| How LLM teams fail | Cognition, [Don't Build Multi-Agents](https://cognition.com/blog/dont-build-multi-agents); [MAST](https://arxiv.org/abs/2503.13657); Anthropic, [multi-agent research system](https://www.anthropic.com/engineering/multi-agent-research-system) |
| Recording why a rule exists | Michael Nygard, Architecture Decision Records (`decisions/`) |
