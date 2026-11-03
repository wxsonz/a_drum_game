# R-012 Function-wide and step-local variables

- Date: 2026-11-04
- Status: accepted (the human's own style)

## Decision
Variables that hold state for the whole function are declared at the top.
Variables used by one step only are declared at the start of that step,
under its numbered comment. A name is declared once per function.

## Why
42 puts every declaration at the top. That works for 25-line functions, but
our functions can be longer (SYS-4), and a variable declared far from its
only use is hard to follow. This keeps 42's "see the state first" for
function-wide state, and the compiler enforces one name per meaning
(redeclaration error, `-Wshadow`).

## Rules affected
STYLE-4, STYLE-13, STYLE-14, SYS-5.
