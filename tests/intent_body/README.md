# What intent does with the body

`python3 tests/intent_body/run.py --byond-bin <BYOND bin>` compiles the committed
game sources with normal startup disabled and, with two real humans, checks
`code/game/mob/living/carbon/human/intent_body.dm`:

- walking into someone: grab holds its ground for stamina, harm shoulders
  through, disarm slips past without a push, and held ground halves a
  sprinter's knockdown odds;
- resisting a grab: help keeps the old odds, disarm has better ones, harm
  strikes and can loosen the hold, grab takes hold in return;
- a weapon in the hand: help never strikes a person, disarm hits only limbs
  (weapon arm first, then legs) without cutting arteries or limbs off, and can
  knock the weapon away or take the legs out; a gun is not fired on either.

Odds are checked over a few hundred tries within wide bounds. It needs the
pinned compiler (`bash scripts/cloud_byond_setup.sh`).
