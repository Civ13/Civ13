---
name: civ13-fixture-compile
description: Fix a Civ13 native test fixture that no longer compiles - missing stubs after production code gained new calls, projection drift, harness macros and unused-variable warnings. Use when a fixture or probe build fails or warns; not for errors in the full game build.
---

# Fixing a fixture that does not compile

A fixture is a small projection of production code: some real procs or files
copied by its runner, plus stubs for everything around them. It is not
permission to replace the behavior under test with convenient stubs.

## 1. Find the cause before editing

- Run the fixture's runner on the pinned compiler (`tools/byond/version.json`,
  setup in `civ13-tests-and-probes`) and keep the full error list.
- Run it on master too. A fixture that fails there has drifted; it is not
  broken by your change, but it is still worth repairing.
- Sort each root error into one of: production defect, projection or generator
  defect, fixture stub missing, or unknown. Later errors are often cascades of
  the first.

## 2. Common causes

| Symptom | Repair |
| --- | --- |
| `undefined proc` or `undefined var` in a copied production file | Production gained a call into a neighbouring system. If the neighbour is outside what the fixture tests, add an empty stub in the fixture with the real signature and a one-line comment. If it affects the result, project the real proc from its production file instead. |
| A field such as `anchored` is undeclared | Trace where Civ13 declares it and on which type. Declare it on that type in the fixture; do not add it to every atom or assume it is a BYOND builtin. |
| Duplicate declarations, or globals missing after a macro | Check the fixture's own copy of the macro (for example `GLOBAL_DATUM_INIT`) against production. Fix the macro; do not add duplicate globals. |
| Assignment to constant `loc` in a fixture `forceMove` | The receiver is typed too broadly. Use a movable-typed reference and keep the real `Entered`/`Exited` calls. |
| Unqualified `OpenPort` or `port` in a global proc | Write `world.OpenPort(...)` and `world.port`; a global proc has no implicit world. |
| Unused variable warnings (`e`, `caught`, a scene local) | Use a bare `catch` when the exception is unused. Remove a local only if its initializer has no side effect or assertion; an unused binding can mean the projection lost the code that used it. |
| The projector cannot find a proc | Its declaration line changed in production. Update the projector's lookup; when output is generated, fix the generator, not the output. |

Never invent values for missing constants, blanket-stub whole systems, weaken
an assertion or suppress a warning to get a clean build.

## 3. Verify

1. Re-run the runner: report the exit status and the exact error and warning
   counts. Do not call a build with warnings clean.
2. Run the fixture's negative controls, if it has them, and confirm they still
   fail. A fixture that passes with its controls passing too tests nothing.
3. A clean compile says nothing about runtime behavior; report the run result
   separately. Do not shorten real timers to make a run fit.
4. A fixture compile covers that fixture only, never the full game build. For
   hosted CI that fails for infrastructure reasons, see the
   [local-build policy](../civ13-pr-preflight/SKILL.md#local-build-after-a-hosted-infrastructure-failure).

If you cannot run the compiler where you are, say so with the reason and
continue with offline checks; follow the blocker rules in `civ13-pr-completion`.
