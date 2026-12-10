# Winter survival regression

Run with the BYOND version pinned in `tools/byond/version.json` and a verified Python interpreter:

```
python tests/weather/run.py --byond-bin <BYOND-bin>
python tests/weather/run.py --byond-bin <BYOND-bin> --baseline
python tests/weather/run.py --byond-bin <BYOND-bin> --negative-control
```

On Windows use an absolute Python executable, never the Store alias. The runner
compiles complete production sources, retains global initialization and actual
human/clothing constructors, disables normal world startup, copies configuration
into isolated storage, closes the fixture's port and replaces organ damage with
an accumulated damage adapter. The fixture invokes production `handle_environment`,
`stabilize_body_temperature`, `get_temp`, insulation and species discomfort procs.
No production save, restart, player connection or external action is involved.

Results are in an ignored unique `data/weather-*` directory: compiler/runtime
logs, metadata, tested patch and CSV. Generated DME/DM/DMB/RSC files are unique
and removed even after failures. The daemon has a 300-second wall limit (override with `WEATHER_TIMEOUT`). Any
runtime error or missing completion invalidates a passing result. An OS sandbox
can terminate native DreamDaemon before world startup; do not count that as a
successful run. On Windows these tests were run outside that process sandbox.

Each iteration is one nominal one-second Life step, matching
`code/processes/mob.dm`. These are accelerated calls, not measured elapsed player
survival or full scheduler acceptance. Damage numbers accumulate actual damage
requests without health, organ healing, metabolism, movement or death side effects.

The comparable uniform is a fixture-rated torso/arm/leg layer (200 K minimum),
the coat is the real fur-coat template, and full coverage adds head/hand/foot
coverage at 160 K. The fixture also checks an unmodified ordinary uniform, its
240 K limit and the existing protection-disabled state. Actual Mayan loincloth
and Celtic shorts templates retain lower-torso-only insulation. Underclothing
insulation intersects physical coverage and any declared thermal mask.
This separates coverage
math from catalog ratings without granting equipment to live players.

The `--baseline` mode extracts the complete frozen game at
`e4967a4e0d5c430cf7b54095b67205ecca7a4f05` from Git into temporary storage.
The current probe and pinned compiler run against that revision. The result
records the fixture checkout and game source revisions in `metadata.txt`.
With the historical climate and clothing model, naked first damage was 27 nominal calls, coat/uniform
42, overlapping layers also 42, and full coverage had zero damage over 3,600.
The current probe uses the production 6.5 °C/km lapse rate at 4,300 m to
expose the dry temperate subjects to the original −29 °C challenge under
today's climate normals. It checks the ambient temperature before measuring
insulation. It compares each layer's temperature at 60 calls, before shivering
can hold clothed bodies near 260 K, and cumulative harm at 600 calls.
Clear tundra, blizzard, and sheltered blizzard use the same clothing and
2,400 calls each.

One pinned BYOND 516.1689 run gave these observations:

| Case | Calls | First cold harm | Accumulated damage |
| --- | ---: | ---: | ---: |
| Naked, temperate winter | 600 | 212 | 447.37 |
| One rated uniform | 600 | 408 | 80.85 |
| Fur coat | 600 | 459 | 78.10 |
| Overlapping layers | 600 | 560 | 22.55 |
| Full dry coverage | 3,600 | 2,240 | 68.05 |
| Full coverage in rain | 1,200 | 306 | 44.75 |
| Full coverage, tundra | 2,400 | 1,449 | 11.85 |
| Full coverage, blizzard | 2,400 | 1,275 | 282.20 |
| Full coverage, sheltered blizzard | 2,400 | 1,439 | 12.10 |

Shelter improves the same outdoor exposure. A lit brazier prevents new cold
harm, dries wet insulation and recovers a 250 K patient to normal temperature.
Immersion saturates wetness at one. Wetness is a durable bounded mob scalar,
not a timer or retained reference. No timestamp needs custom-save exclusion.

The negative control restores the old divisor only in a generated copy while
retaining the new maximum cooling rate. It must fail the ten-minute cold-damage
response-window assertion. The main CI workflow runs both modes during extensive
testing or when its newly introduced suite list includes `tests/weather`. The
weekly native runner sweep exercises the default mode.

No sprites or rendering assets change. Source review and runtime checks cover
this arithmetic change; graphical capture is unnecessary unless new interaction
or rendering uncertainty emerges. Full-world long-duration memory, live gameplay,
lag-dependent scheduler behavior and production survival are not established.
