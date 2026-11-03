# R-002 One folder per system

- Date: 2026-11-04
- Status: proposed

## Decision
`core/<system>/` per system, files prefixed with the folder name. All
data types in `core/state/`.

## Why
A flat folder with prefixes worked for push_swap (about 30 files, and
the project explains itself). A game grows to hundreds of files. A folder
can be governed as a unit: reviewed, checked, and have its includes
restricted. The prefixes still keep `grep` and compiler errors readable.

## Rules affected
LAYOUT-1 to LAYOUT-5.
