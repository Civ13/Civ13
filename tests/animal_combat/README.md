# Animal combat regression

Run `run.py --byond-bin <516.1681-bin>` with a verified Python interpreter.
The complete production sources compile without maps or normal startup. Native
constructors, Life, item dispatch, damage, material wear, healing, feeding,
leashing, zero-force taps, sharp hostage fallback, Kenobi overrides and death run in temporary
storage. The runner closes its port during startup; the CI log records an initial
network port before closure, without a zero-listener census. A test material makes
ordinary wear deterministic;
actor animation and normal world startup are isolated adapters.

The compiled all-type health audit checks inherited defaults, allowing only the
explicit blindman NPC conflict (health 500, maxHealth 200). Its intended balance
needs a separate decision. Missing declarations are fixed explicitly, preserving
existing runtime construction and damage policies. The zombie constructor sets
health/maxHealth together dynamically.

`--negative-control health`, `chick`, `duplicate`, and `kenobi` mutate generated copies
only and must detect the old camel cap, chick cap, and repeated base/custom parent attacks.
Compilation warnings, runtime errors or missing completion invalidate a run.
Evidence is retained under ignored `data/animal-combat-tests/`.

This is offline native interaction evidence, not graphical or live-server proof.
No capture is needed for these deterministic contracts. No production restart,
save read or deployment occurs.

`test_retaliation.py` checks defensive-retaliation source contracts offline.
`run.py --prepare-only` runs those tests and stages sources without native
processes. The native runner also includes `retaliation.dm`. Its headless native
assertions and all four existing negative controls passed on
`88d013f63ff719d51f44f701ccd9251767000d0a` in
[CI run 39993427940](https://github.com/Civ13/Civ13/actions/runs/39993427940), with
BYOND 516.1681 compilation producing zero errors and zero warnings. The earlier
[run 39992944285](https://github.com/Civ13/Civ13/actions/runs/39992944285) on
`54a273d` failed because the feeding fixture used a full ram; that failed attempt
is preserved, and `88d013f` corrects the test setup. Connected-client timing and
appearance remain untested; local native execution stayed deferred. See
[`docs/animal-retaliation.md`](../../docs/animal-retaliation.md) for species scope,
triggers, cooldowns, timing limits and client reproduction steps.

`predator.dm` checks predator temperament and bite pacing on a real human:
fed predators ignore people beyond `predator_encroach_range` (3 tiles) unless
starving or hurt by them, give up an unprovoking person past
`predator_chase_range`, give up a chase after `chase_give_up_tiles` (30) tiles
without a bite or once the target is `chase_give_up_distance` (10) tiles away,
and leave that target alone for `chase_give_up_cooldown` (one
minute) unless it hurts them again from closer than that distance (hurt from
further away, it flees instead), reset the count on each bite, bite once per cooldown (move_to_delay seconds, clamped to
2-4 s) whichever caller reaches `AttackTarget`, keep biting when hungry instead
of foraging, bite a provoking adjacent attacker back at once (once per cooldown), roll
damage across the whole range, and break bone on a heavy bite only with
`bite_fracture_chance`. Thrown meat draws a starving, unhurt predator off the
person it is after until it eats the meat; a predator the thrower hurt, a fed
predator and plant food are not affected, and hurting a distracted predator ends
the distraction. Animal prey is hunted only below `predator_hunting_hunger`; a
predator that kills stops to eat until sated, hunts nothing meanwhile, leaves
the rest of the carcass for later, leaves bones when it is eaten out, never
removes a person's body, and stops eating when hurt. Reverting the prey gate
fails with "Fed predator hunted a grazing animal". Reverting the hunger gate makes it fail with
"Hungry predator foraged instead of biting".

`piranha.dm` drives the jungle river swarms on a real human: a 2 damage warning
nip first, a three second bite cooldown, bites that build (6, 8, ... capped at
14), no limb loss within five bites or beside a bank, a reset after a minute out
of reach, no bites mid-jump, and limb loss only after sustained exposure in
open water. Seeding places swarms only in open water.

`feeding.dm` covers wild feeding: grazed grass stays grass and grows back,
winter grass is pasture, seed eaters forage in grass and bushes, camels browse
cacti, berry bushes and dead plants are left alone, and the death tally counts
starvation, predator, person and other deaths and writes its hourly report.
The forage scan probe also covers the six-tile grazing and browsing boundary,
priority of ready pasture over hay, grazing depletion, and fresh targets
after a miss.

The pet pursuit regression drives a cat's production Life scan. The cat keeps
its original live target, switches to another mouse when the first dies in
view, and releases the pursuit when no live mice remain.

The Arctic fox fixture checks that an idle, hungry fox hunts a wild hare, eats
its kill, resumes a chase after resting, and roams when only a person and a
tame rabbit are nearby. Its food scan ignores a hare it just gave up chasing,
can pick a different hare, and can return to the first after the cooldown. It also verifies that hares can forage on the winter
grass where they spawn and that Antarctica does not receive the northern
fox or hare through a parent species.
