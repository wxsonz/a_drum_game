# R-001 Own rules instead of 42 Norm or Unix as-is

- Date: 2026-11-04
- Status: proposed

## Decision
Write my own rulebook. Keep 42's "primitive, predictable code" and the
Unix ideas that carry over to games (data as the interface, mechanism vs
policy, text where a human looks). Drop 42's size limits on functions and
files.

## Why
42's limits make each piece easy to read on its own, but they cut one
idea into many files, so the whole design becomes hard to trace. A messy
design gets chopped up and hidden instead of fixed. Unix's "do one thing
well" never says what a "thing" is in a game. The limits move to the
boundaries instead (small public headers, one writer per section), where
they help global readability.

## Rules affected
SYS-4, STYLE-11 to STYLE-17.
