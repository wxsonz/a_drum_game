# R-009 Plain names, no metaphors

- Date: 2026-11-04
- Status: proposed

## Decision
Use plain, standard terms: state, section, system, update function, tick
order, queue, arena, data table, command, event, view, handle. No
Factorio-style metaphors (bus, belt, chest, assembly line).

## Why
Plain terms are what LLMs and other developers already know. Metaphors
have to be translated first and add nothing to the design.

## Rules affected
`01_terms.md`, all names in LAYOUT-6.
