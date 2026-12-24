## Change

Describe the problem and resulting behavior.

## Verification

Describe the checks actually run and any remaining limitations. Open the PR as
a draft and run `scripts/local_ci.py run --all` (or `scripts/offline_ci.py run`)
before marking it ready for review.

## Optional changelog

Fill in the single `Changelog:` line below with the exact player-facing text to
post as a bullet to Discord's #changelog when this PR is merged into master.
Keep it on one line. Leave it blank or remove it if no announcement is needed;
a missing or blank field posts nothing. If the PR is not player-facing, leave the
line empty: never write filler such as `none (Help text refresh only).`, `n/a`,
`Not player-facing`, `Internal only` or any explanation. The PR check rejects it.
Do not enter placeholders such as `required`, `TODO`, or `TBD`. Text on the next
line is not part of the entry; put the complete announcement on the field's line.
Replace the blank field directly; do not add a second `Player changelog:` label.

Describe the player-visible change without a heading, PR number, mentions, or
merge, deployment, server availability, or next-update status wording.

Example (replace the blank line below, do not add a second field):
```text
Changelog: Fixed crafting consuming ingredients when assembly is cancelled.
```

Changelog:
