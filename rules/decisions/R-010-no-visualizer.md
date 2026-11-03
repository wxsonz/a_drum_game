# R-010 No visualizer in the pipeline

- Date: 2026-11-04
- Status: proposed

## Decision
The template doesn't depend on a code visualizer (such as blueprint42).
Understanding and checking come from text: docs, dumps, replays, check
scripts. gdb and visual tools stay optional, for the human.

## Why
The builder is an LLM, and it works best with text it can read and
scripts it can run. A visual tool in the loop would make it slower, not
better.

## Rules affected
CHECK-1 to CHECK-5.
