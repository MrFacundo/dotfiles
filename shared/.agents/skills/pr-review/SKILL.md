---
name: pr-review
description: Review a set of commits or changes against the task they implement and return a list of findings per section (alignment, architecture, bugs, cleanup, code style, tests, performance). Use when the user asks to review a PR, a branch, commits or changes.
---

# PR review

Review the given changes and report findings as lists grouped by section.

## Inputs

Two inputs are required. If either is missing from the prompt, **ask** and wait
for the answer:

- the commits or changes to review;
- the task, issue or spec the PR is about.

Review only what the given changes introduce. Read the surrounding code as far
as needed to judge them.

## What to analyze

1. **Alignment with the task**: requirements of the task, issue or spec that
   are missing, partially done or done differently, and changes the task
   doesn't ask for.
2. **Architectural simplicity**: given the task, whether the implementation is
   the simplest approach that solves it. Report overengineering, overcomplicated
   designs, and code covering cases, options or extension points that don't
   exist.
3. **Bugs and issues**: wrong behavior, unhandled cases, regressions, broken
   contracts with callers.
4. **Cleanup**: dead code, leftovers, duplication, an existing helper that
   already does the job.
5. **Clarity and simplicity**: code that can be simpler, more readable or more
   concise with the same behavior; unclear names.
6. **Code style**: only when a file describing it exists in the repo
   (`CLAUDE.md`, `AGENTS.md`, a style guide, lint config) or one is given in
   the prompt. Report violations of that file.
7. **Tests**:
   - coverage: changed behavior with no test;
   - tautological tests: tests that can never fail, or that assert the mock or
     the implementation's own constants;
   - redundant tests: tests covering the same case as another.
8. **Performance**: only optimizations that improve performance in a
   meaningful way. Skip micro-optimizations.

## Output

One heading per section, with a numbered list of findings under it. Numbers are consecutive across sections. Omit a
section with no findings.

Each finding states what is wrong and where (`file:line`), plus a direction for
the fix when it isn't obvious from the problem.

Every finding is checked in the code before it is written.
