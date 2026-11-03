# R-011 Fixed-size arrays inside sections

- Date: 2026-11-04
- Status: accepted (the human asked Claude to choose; revisit later if a
  game needs something else)

## Decision
Everything that changes during play lives in fixed-size arrays inside the
sections, sized by capacity `#define`s. The only pointers in the state are
`const` pointers to data tables loaded at init.

## Why
`const` only protects what is inside a struct. Through a `const t_state *`,
a write into another section's array doesn't compile, but a write through a
pointer member does (tested). So "one writer per section" (R-005) is only
compiler-checked with arrays. Arrays also make the state one plain block:
its size is a `sizeof` and a snapshot is one `memcpy`.

What we gave up: memory is reserved at full capacity even when the game
uses less, and sizes are fixed at compile time. A game that needs
variable-size data records a G decision.

## Rules affected
STATE-6, MEM-1, MEM-2, MEM-3, CHECK-5 (`no_mut_ptr`).
