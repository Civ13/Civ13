# Per-map weather policy (draft)

Two optional author fields configure the existing randomized weather process.
Both default to null, preserving the existing timings, probability rolls and
seasonal choice lists. This is independent of season duration, season order,
game-year progression and decay counters. Weather is **not** made deterministic
or assigned the 60-minute season duration.

A wet or extreme result of the random pick now sends one storm system across
the map instead of changing every zone at once; see
[weather-systems.md](weather-systems.md). The timing and transition fields below
still shape the rolls.

## Timing

`map.weather_timing` is an associative ordinary list with any of these numeric
keys, in **deciseconds**:

| Key | Existing process default | Meaning |
| --- | --- | --- |
| `mod_interval` | 3500 | Denominator of the existing intensity-modification probability |
| `change_interval` | 3500 | Denominator of the existing weather-change probability |
| `minimum_mod_delay` | 1000 | Cooldown after an admitted intensity modification |
| `minimum_change_delay` | 1000 | Cooldown after an admitted weather change |

Every supplied value must be between 10 and 864000 (1 second to 24 hours).
Unspecified keys inherit the current process values, including restored process
values. For example, `list("change_interval" = 7000)` halves the existing change
probability. This is not a fixed 700-second interval: the process retains its
10-second sampling, modification-first branch, 25-based formula and triple change
probability during wet/extreme weather. Existing minimum-deadline checks and
special-event code stay unchanged. Applying policy does not rewrite an already
pending deadline; its delay is used when the existing branch next assigns one.

## Allowed transitions

`map.weather_transitions` maps a current identifier (`NONE`, `WET`, `EXTREME`,
`SMOG`) or fallback `ANY` to a plain ordered list of allowed target identifiers.
Example: `list("ANY" = list("NONE", "WET"), "WET" = list("NONE"))` excludes
random extremes and makes the next random selection from wet weather clear.
The current state's row takes precedence over `ANY`. If neither is supplied,
the existing seasonal selection remains unchanged. A null policy is wholly inert.

A configured row filters the existing seasonal choice list and the map's existing
`valid_weather_types` (clear weather remains universally allowed). Selection still
uses the existing random pick; there are no new weights or RNG calls. The policy
cannot introduce summer extremes or weather not in that season's pool. Desert wet
season keeps its existing restricted pool. The existing area/climate application
still decides whether precipitation appears as rain, snow or another effect.
An empty row or empty intersection explicitly **holds the current weather**;
it never substitutes clear weather or an otherwise disallowed target. `SMOG` has
an existing renderer but is absent from ordinary seasonal pools, so merely listing
it does not add smog to those pools. Unknown future event identifiers are rejected
until an implemented/reviewed source profile adds them. No executable callbacks,
arbitrary identifiers, event content or saved policy cursor are introduced.

This policy affects random selection, including the existing admin random-weather
helper. Direct `change_weather(...)` calls and special blizzard/heatwave/sandstorm
start/end logic retain their explicit behavior. It is not a replacement for those
event state machines or a way to bypass their climate rules.

## Gaia frequency

Gaia overrides `weather_policy_choices` after the base policy has validated and
filtered the seasonal pool. When the current weather is clear and clear is an
allowed choice, it copies the pool and adds one clear slot for every original
slot. This halves each non-clear outcome's probability per random selection:
spring/winter wet or extreme starts are each 1/6 instead of 1/3, and summer/fall
wet starts are 1/4 instead of 1/2. The relative mix of wet and extreme weather is
unchanged. This is not a claim of 50% less total time in rain or 50% fewer storms
per hour: the current weather, cooldowns and independent events still matter.

Once weather is non-clear, the original pool is returned unchanged, so this does
not lengthen existing rain spells or alter their intensity. Other maps, direct
weather/event calls and the process timings are unchanged. Invalid, empty and
clear-excluding policy results retain their original behavior. Gaia's random
admin-weather command uses the same weighting. Because Gaia's climates share one
global weather roll, natural snow and other extreme-weather starts are reduced
alongside rain; area-specific rain/snow rules are unchanged. No saved field or
timer is introduced. `tests/gaia_weather` verifies the production override and
seasonal pools offline; it does not establish native list behavior or live balance.

## Invalid policy, reload and evidence

Unknown keys/identifiers, wrong types, out-of-range timing values, duplicate targets,
associated targets or malformed rows reject the whole policy. The automatic
weather process skips its random RNG/intensity/deadline block; random selection
and intensity helpers also refuse invalid policy. The existing durable/legacy
event-service tail still runs. Independent end callbacks remain owned by their
timer queues/sleepers and retain the save hold; invalid random policy cannot cancel
them. No partial timing override is applied. Repair the installed policy to resume
random scheduling. Direct weather/event behavior is unchanged.

Fields are author policy, excluded from historical imports and absent from the
durable metadata schema. On reload, installed policy is evaluated against the
restored current weather and existing process/deadline state. Repeated policy
lookups have no side effects. No live config, map, save or server is changed here.

Offline tests project production policy validation/filtering and the weather
process's whole tick. Default rolls and cooldowns are compared with the values in
this page; climate application, direct changes, special events and season counters
are checked to never ask the policy, and every climate's weather table is walked.
These are source/algorithm checks with Python adapters for native lists,
RNG outcomes and world time. They do not prove native timer/list behavior, rendering,
fresh-process recovery or connected-client acceptance. Native tests remain held
because the movement launch outcome is uncertain and process inventory was denied.
The current testing window is tracked by the parent coordinator; this document
does not grant or extend testing. A time-window extension does not release the
native hold or change ownership/admission/resource limits. Review balancing and run
native regressions only after the parent resolves the hold and reviews containment.
Existing sealed packets are not changed by this documentation.

Event-service controls project the production fire prefix/durable dispatch and
event end bodies. An explicit independent timer adapter checks active blizzard,
heatwave and sandstorm cleanup with invalid policy and the unchanged save hold.
The published early-return control loses tail service; independent expiry still
works, so it is not mislabeled as a timer-cancellation defect. Native callback
ownership/expiry remains unrun. Existing event-specific RNG behavior is unchanged.
