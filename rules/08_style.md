# 08 Style (STYLE): my version of the 42 Norm

Keep what makes code primitive and predictable. Drop what only chops it
into pieces. These rules apply to all C in `core/` and `tools/`. The Godot
bridge follows them as closely as C++ allows.

- **STYLE-1** **Simple wins.** A reader should be able to predict what the
  code does. No clever tricks, no macro magic, no smart one-liners. If the
  simple version is a bit longer, write the simple version.

## Kept from 42

| Rule | Why keep it |
|---|---|
| **STYLE-2** tabs for indentation, `snake_case` names | familiar and consistent |
| **STYLE-3** `s_` struct tags, `t_` typedefs, `e_` enums, `u_` unions | you can tell what kind of name it is at a glance |
| **STYLE-5** one statement per line; no assignment inside `if`/`while` conditions | every line does one visible thing |
| **STYLE-6** at most 4 parameters (group the rest into a struct) | a long parameter list means a struct is missing |
| **STYLE-7** no nested ternaries, no VLAs, no `goto` | they hide control flow or memory |
| **STYLE-8** braces on their own line; at most 80 columns, a tab counting as 4 | readable side by side in a split terminal |
| **STYLE-9** `return (x);` with parentheses | habit; harmless |
| **STYLE-10** compile with `-Wall -Wextra -Werror -std=c17 -Wshadow -Wvla -ffp-contract=off -fPIC`; never `-ffast-math` | warnings are errors. `-ffp-contract=off` and no fast-math keep float results the same in every build (ENGINE-12). `-fPIC` is the standard flag for code linked into a shared library, like Godot's bridge. |

## Changed from 42

| 42 rule | Here | Why |
|---|---|---|
| declarations only at the top of the function | **STYLE-4** two kinds of local variable (below) | in a long function, a variable declared far from its only use is hard to follow |
| at most 25 lines per function | **STYLE-11** no hard limit; over ~60 lines is a review flag (SYS-4) | splitting by size fragments ideas |
| at most 5 functions per file | **STYLE-12** one idea per file, any number of functions | same reason |
| at most 5 variables | **STYLE-13** no hard limit; over ~8 function-wide variables is a review flag (maybe a struct is missing) | same reason |
| no `for` | **STYLE-14** `for` allowed for index loops. The runner is declared like any other variable (STYLE-4), not inside the `for`. | an index loop reads most clearly as `for` |
| no `switch` | **STYLE-15** `switch` allowed on enums, with **no** `default:`. List every value, including `_COUNT`. Handle impossible values after the switch with an `assert`. Every `case` ends in `break` or `return`. | Without `default:`, the compiler stops the build when a new enum value isn't handled (`-Wswitch`, in `-Wall`). `default:` turns that check off (tested). `-Wextra` catches a missing `break`. |
| no comments inside functions | **STYLE-16** comments allowed: they explain **why**, or name a step (SYS-5) | the code already says what |
| globals allowed with `g_` | **STYLE-17** no mutable globals (STATE-1). Read-only tables are `static const` and `UPPER_CASE`. A table of pointers needs `const` twice: `static const char *const NAMES[]`. | with only one `const`, the table itself can still be overwritten (tested) |

## STYLE-4: two kinds of local variable

This is how I already write code:

- **Function-wide**: the state the whole function works with (a result
  being built, a counter used by several steps). Declared at the top of the
  function, before the first statement.
- **Step-local**: used by one step only (a loop runner, a temporary).
  Declared at the start of that step, right under the step's comment (SYS-5),
  or at the top of a loop body if only the loop uses it.
- Both kinds: one declaration per line, no value in the declaration (assign
  it on its own line), and an empty line after the declarations.
- A step-local variable is never used after its step.
- A name is declared only once per function, so it has one meaning. The
  compiler enforces this: a second declaration of the same name is an error,
  and inside a nested block `-Wshadow` makes it one (tested).

```c
uint32_t	life_count_alive(const t_life *life)
{
	uint32_t	total;

	total = 0;
	/* 1. count the living slots */
	uint32_t	slot;

	for (slot = 0; slot < ENTITY_CAP; slot++)
	{
		if (life->alive[slot])
			total++;
	}
	/* 2. never report more than the HUD can show */
	uint32_t	limit;

	limit = LIFE_HUD_MAX;
	if (total > limit)
		total = limit;
	return (total);
}
```

`total` is used by both steps and the return, so it is function-wide.
`slot` belongs to step 1 and `limit` to step 2.

## Dropped

- The 42 ASCII header. Instead, **STYLE-18**: every file starts with a 1 to
  3 line comment saying what the file does and which doc explains it. Like
  every line, it fits in 80 columns.
- Per-project forbidden-function lists. The core has its own list of
  allowed headers instead (ENGINE-1).

## Added (not in 42)

- **STYLE-19** `const` on every pointer parameter the function doesn't
  write. Together with STATE-2, the signature shows who writes what.
- **STYLE-20** Fixed-width integers (`int32_t`, `uint32_t`) for data in the
  state. A loop runner has the same type as the count it runs up to.
- **STYLE-21** Every enum ends with a `_COUNT` value, used to size its name
  and data tables, so adding a value can't leave a table too short.
- **STYLE-22** Every `assert` has a message:
  `assert(n <= AI_WANT_CAP && "queue overflow")`. Nothing inside an
  `assert` may change anything, because release builds may remove it.
- **STYLE-23** One struct member per line. The check scripts read them, and
  each one matches one row in `game/FIELDS.md`.
