# Synthetic rubber

Natural rubber comes only from the jungle trees of the Jungle, Africa and Asia
(`code/modules/1713/rubber_tapping.dm`). From 1943 (ordinal age 6) the
bakelizer has a **synthetic rubber** setting (`code/modules/1713/synthetic_rubber.dm`)
that makes the same `/obj/item/stack/material/rubber` sheets, so the era bills,
cable, gas cells and rubber boots take it as they take tapped rubber.

| Route | Feed per sheet | Notes |
| --- | --- | --- |
| Buna from oil | 5 crude petroleum | Like every other bakelizer setting. |
| Lebedev (alcohol) | 10 ethanol | Pour ethanol in while the setting is chosen; alcohol is used before petroleum. |

A batch takes a minute on cable power, as for plastic. The sheets come out with
the Remove verb. Alcohol in the machine is saved with it, like its petroleum.

Test: `tests/resin_laminate/probe.dm` (synthetic rubber checks).
