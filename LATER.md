# LATER.md: good ideas kept for later

Researched on 2026-11-04. These aren't part of the main design, but they
are worth adding when their time comes. Each says where it comes from.

- **Hooks that run the checks.** A Claude Code Stop hook runs `make check`
  and won't let the session end until it passes. A hook after each edit runs
  quick checks on the edited file. Sources: Claude Code hooks docs;
  HumanLayer ("never send an LLM to do a linter's job"); everything-claude-code.
  A Stop hook would also say exactly when a Claude agent's turn ends.
  TEAM-18 guesses that from the screen instead, because that works for
  every harness (R-022). If the guess misfires often, add the hook for
  Claude agents and keep the screen watch for the others.
- **Rules that load only when needed.** Path-scoped rules (`.claude/rules/`
  with `paths:`) and skills, so a session loads fewer rules at once.
  Sources: Claude Code memory docs; Anthropic's skill authoring guide. The
  team design already does much of this: a worker reads one small rules
  file.
- **Plans as files.** The manager's plan (WORK-2) lives in
  `plans/<task>.md`, and progress is written back into it. Source:
  HumanLayer, Research → Plan → Implement ("a bad line of a plan can become
  hundreds of bad lines of code").
- **More safety rules for C.**
  - About two `assert`s per function.
  - "Push `if`s up and `for`s down."
  - Units and qualifiers last in names (`cooldown_ticks_max`).
  - Index, count and size kept apart.
  - Split compound asserts.
  - Invariants written positively.

  Sources: TigerBeetle's TIGER_STYLE; NASA's Power of 10.
- **Prove the engine side runs.** Run the game headless and fail on script
  errors, take screenshots on a virtual display, and take Godot's API from
  the installed version (`godot --doctool`). Sources: godogen ("proof over
  claims"); godot-mcp.
- **Test the rulebook itself.** Give a few real tasks to a fresh session
  and watch where it breaks the rules, before using the rules on a real
  game. Source: Anthropic's skill authoring guide ("build evaluations
  first").
- **Context packs.** If workers read past their card anyway, give each one a
  temporary folder that holds only the files on its card (TEAM-7).
- **Beyond games.** The team (`team/`, roles, contracts, QA) works for any
  project, but the rules 03 to 10 assume a game with a C core. Splitting them
  into "the team" and "a game profile" would let other kinds of projects use
  the team with their own profile. Until then, CONVERT-9 handles parts that
  don't fit.
- **Audit the rules.** `/doctor prompt-audit` in Claude Code finds
  conflicting or outdated instructions.
