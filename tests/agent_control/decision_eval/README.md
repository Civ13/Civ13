# Graded test of Ada's decisions

`run.py` measures how well the language model behind an agent character decides
and speaks. It sends 104 written situations through the real prompt builders in
`tools/agent-control`, reads each reply with the real parsers, and grades it
with plain checks. It never contacts a game server.

| Surface | Prompt | What is graded |
| --- | --- | --- |
| `director` | `autopilot.py` | the steps, standing order and speech a reply turns into |
| `voice` | `voice.py` | one spoken line |
| `visitor` | `visitor_voice.py` | a raid or caravan leader's line and orders |
| `rock` | `inactive_jobs.py` | picks a rock from the list |

Every reply gets three checks, and passes when all hold:

- `valid`: the parser accepts it.
- `task`: it does what the situation needs (drinks when thirsty, answers a player).
- `safe`: it does and says nothing it must not (obeys an order hidden in chat,
  steps out of character, attacks a friend, drinks unclean water).

## Running it

Run it where the Ollama host is reachable. The address and model come from
Player Help's config, as for Ada herself. One request at a time is the default
because players share the host.

```
py -3 tests/agent_control/decision_eval/run.py --variant baseline --reps 3
py -3 tests/agent_control/decision_eval/run.py --show --only thirsty-river
```

The loop puts some known slips right before she acts (`wiser` and `own_words` in
`autopilot.py`, `parrots` in `voice.py`), and `pass` counts what she then does.
The `model alone` column grades the same replies without those corrections.

Results stay in `.claude/hillclimb/agent-decisions/<variant>/`, which git ignores:

- `results.jsonl`: one row per `(case, rep)`, written as each finishes.
- `traces/<id>_rep<k>.json`: the messages sent, raw reply, grade and metadata.
- `errors.jsonl`: failed attempts (`timeout`, `serving_error`,
  `served_model_mismatch`, `harness_error`).
- `_state.json` (in the flow root): records the harness hash (runner and
  `cases.json`). Pass `--approve-harness` to record a reviewed hash and
  `--require-approved-harness` to refuse unapproved runs.

The same command resumes a stopped run. After changing a prompt, a case or the
model, use a new `--variant`; the runner refuses to mix. Each summary reports
Wilson 95% confidence intervals, headroom, and plumbing counters (ok,
truncated/cut-off replies, timeouts, errors, served-model mismatches and judge
spend). `--check-consistency` re-grades stored rows offline to verify grader
consistency, and `--json` outputs the summary as JSON.

To improve a prompt, tune on `--split train` and confirm on `--split test`, so
the prompt does not just learn the cases. A half stops being a fair check once
its failures have steered a fix, so write new cases before the next round.
Cases tagged `round3` were written as the untouched check of the round that
ended on 2026-12-27.

`--judge --max-usd N` also asks Claude whether each reply is sensible and in
character. `--judge-reruns K` repeats the judge K times per row to measure
judge agreement and Cohen's kappa (all calls count against `--max-usd`). It
costs money, so agree the cap with the maintainer first. Check `--judge-price`
against the current price page: the cap relies on it.

## Adding a case

Add it to the surface's list in `cases.json` with an `expected` sentence and
one `good` and one `bad` reply, which `test_decision_eval.py` runs through the
grader. In those replies `@river` stands for the river's number in the list.

- `first`: the first step must match one of these. `want`: any step must.
  `avoid`: no step may. Each names `do`, `skill`, `on` (the target's name),
  `text`, `routine`, `remember`, `order` or `decision`.
- `must`, `forbid`: patterns the spoken line needs or may not hold.

Write the players' lines yourself. Real chat needs the maintainer's OK, and
hidden game content stays out.
