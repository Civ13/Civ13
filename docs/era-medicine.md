# Era medicine

Design and phase plan for medicine that progresses by epoch (Val, 2026-11-28).
It builds on the existing wound, disease, surgery and resuscitation systems
rather than replacing them. These are game balance rules, not medical advice.

## Goal

Diagnosis, treatment and research should follow one progression. Each epoch
can recognise and stabilise every everyday ailment with what it can supply;
later epochs add certainty, speed and convenience, never a reason the older
care stops working. An early response may stabilise or manage an ailment
without curing every injury.

Rules every phase follows:

- Research gates use scarcity of knowledge and materials, never faction gates.
- No NPC economy: supplies come from players, crops, the wild and crafting.
- New globals are lazy (`civ13-global-init-limit`).
- New sprites and UI go through Fable 5.2 (`civ13-art-and-ui`).
- Player-facing PRs fill `Changelog:`; the wiki Medical guide follows merges.

## The treatment matrix

`code/modules/medicine/treatment_matrix.json` is the single source. For each
ailment it lists what players can recognise (`signs`), what anyone can do at
once (`first_aid`), the remedies that treat it and their limits. Each remedy
names the research node that lets a society supply it (`node`, null for
anything available from 5000 B.C.) and a `kind`: `care` (rest, warmth,
pressure), `renewable` (made from crops, the wild or crafting) or `found`
(event or trade stock that cannot be made).

- The doctor's handbook reads it through `treatment_care_lines()`
  (`treatment_matrix.dm`). It lists only remedies the reader can supply:
  their research on civilization maps, the map's epoch elsewhere
  (`medicine_can_supply()`). Found-only remedies are listed apart, and a
  line says when later epochs bring more.
- `python3 scripts/medicine_matrix.py` renders the same table as Markdown for
  the wiki; `--check` validates remedy references and research nodes.
- The matrix lists only care that exists in the game. Planned care below
  joins it when its phase is built.

Groups covered: wounds and burns; fractures and limb loss; blood loss and
shock; breathing and oxygen loss; poisoning and radiation; dental and organ
damage; temperature, hunger and dehydration; every named infection and
parasite; event-only illnesses (zombie infection) separately.

## What master had (2026-11-28)

- Flu: rest, bed rest, fever remedies. Penicillin also sped flu, which the
  handbook then recommended.
- Plague, typhus, cholera, malaria: herbs (slow course) from the start;
  penicillin and quinine later. No timer death: resistance clears them.
- Worms: wormwood tea, herbs, absinthe; penicillin does nothing.
- The 1903 immunization clinic prevents cholera only, and region-group
  dosing waits on `SHARD_IMMUNIZATION_RECORDS` (default off).
- Injury: dressings, tourniquets, splints, surgery, prosthetics, transfusion,
  CPR, defibrillation, wound infection rules, slow organ recovery.
- The handbook (Surgical Theory, 1713) named exact poisons and doses in blood
  and stomach and recommended medicines without checking the epoch.
- `docs/disease-survival.md` still said severe illness kills at twenty
  minutes.

## Phase 1 - one matrix, honest handbook (built)

- Treatment matrix and loader; the handbook's disease and poison advice comes
  from it, filtered by supply.
- The handbook shows poisoning as signs (something in the stomach, poison in
  the blood) and plain-language breath and poison severity, not reagent names
  or units. Mercury shows as its signs.
- Lab confirmation: a laboratory centrifuge (Pharmacology) spinning blood
  prints a blood test report naming bloodstream poisons with doses and
  confirming plague, typhus, cholera or malaria germs in the sample. Drawn
  blood already records the donor's bloodstream (`trace_chem`).
- Antibiotics are separate from fever relief: penicillin no longer treats
  flu. Fever relief (tea, elderflower tea, willow bark, herbs, aspirin) does.
- Cholera supportive care: cholera at the worsening stage drains extra water,
  and saline glucose (salt, sugar and water; drunk or by drip) counts as a
  slow course of about twenty minutes (about 60 units by mouth; the mix is
  eight water to one each of salt and sugar), which also lets the body fight
  at the treated pace. Salt comes from boiled sea water; sugar from sugarcane,
  parsnips or maple syrup.
- The disease doc's timer-death claim is corrected.
- Verified by `tests/era_medicine/` (offline) and its native probe, which
  checks the matrix loads from the compiled resource and that the first-epoch
  routes can be supplied with no research.

## Phase 2 - 5000 B.C. and 313 B.C.: a reliable first line (built)

- The handbook ends with a first-aid line for every injury it finds
  (bleeding, infected wounds, fractures, burns, lost limbs, blood loss,
  breathing, organ damage, hunger and thirst), read from the matrix with the
  remedies the reader can supply (`treatment_first_aid_lines()`,
  `first_line_care.dm`).
- Wound washing was already in the game (`body_washing.dm`): clean water
  halves the germs in a part's open wounds, and soap disinfects them, before
  an infection sets in. The matrix now lists both.
- Classical wound cleaning (Field Surgery): on help intent, an open
  container holding 5 units of wine, beer or spirits used on a wounded part
  rinses its open wounds clean, as soap does. Without Field Surgery the click
  drinks or washes as before.
- Bone setting (Field Surgery): using another splint on someone's splinted
  break sets the bone once per break, halving the mending time left. Nobody
  sets their own bone.
- Moved to phase 3, since they change healing and immunity numbers pinned by
  existing tests: warmth and feeding speeding surface healing and blood, boiled
  water easing illness pain, and the laid-out sickroom.

## Phase 3 - 1013 and 1713: infirmaries and apothecaries

Built first (proposed numbers, open to Val's tuning):

- Bed rest and warmth: a fed and watered patient rebuilds blood at 0.2 a tick
  (already in the game); kept warm in a bed (body no more than 5 degrees
  below normal) it is 0.3 (`heart.dm`, `BED_REST_BLOOD_REGEN`).
- Drinking eases illness: a severely ill patient whose water is 150 or more
  aches 10 less (pain ceiling 20 instead of 30, 50 instead of 60 when
  critical; `severe_disease.dm`).
- Sickroom (Field Surgery): a patient with plague, typhus, cholera or malaria
  resting in a bed under a roof, with another bed within two tiles, gets a
  slow course of care at 0.1 a tick (a full course in about 30 minutes,
  against 10 for herbs and 20 for cholera fluids). It counts as treatment, so
  the body also fights at the treated pace (`sickroom_care.dm`).
- Isolation already works: flu and plague spread needs line of sight or
  adjacency, so walls and closed doors stop it. No change needed.
- Surface wound healing in bed is unchanged: its numbers are pinned by the
  bed-healing tests and need Val's call before they move.

Then (phase 3b):

- Pain and shock join the matrix: the handbook gives a first-aid line when a
  patient is in heavy pain or shock (pain or shock stage 40 or more), listing
  willow bark, spirits, aspirin and morphine as the reader can supply them.
  Pain relief with overdose limits already existed (laudanum, opium,
  morphine, willow), as did burn kits and wormwood tea for worms.
- Safer amputation (Surgical Theory): a surgeon who knows it ties off the
  stump of a surgical amputation, so it does not bleed (`tie_off_amputation()`).
- Diagnosis by symptoms already works: the handbook names the illness and its
  stage from what it sees and lists only what the reader can supply.

Phase 6b (targeted antidotes, `code/modules/medicine/antidotes.dm`): once a
blood or stomach test names the poison, the doctor can treat that poison.
Dimercaprol also binds arsenic in the blood (2 units per unit), and the lab
tests now count arsenic as a poison. Sodium thiosulfate (sodium sulfide,
sulfur and water, from the 1969 epoch) binds cyanide (3 units per unit) and
eases the choking. Naloxone (morphine, acetone and sulphuric acid, from the
2013 epoch) pushes opioids out of the blood (3 units per unit) and brings
back breathing, and a dependent patient feels withdrawal.

Phase 6c (hooks and arms, `code/modules/medicine/arm_prostheses.dm`, Val
chose this on 2026-11-29): a surgeon with medical 1.5 or more fits these on
help intent, like a peg leg. A wooden hook (Herbalism, 2 wood) or an iron
hook (Field Surgery, 2 iron) replaces a lost hand. A wooden arm (Field
Surgery, 6 wood) replaces a lost arm and ends in a hook. A jointed arm
(Modern Medicine, 6 plastic) replaces a lost arm, or just a lost hand, with
an articulated hand. A hook holds tools and weapons but cannot hold a gun,
surgical tools, a pen or a syringe; a jointed hand holds anything. A limb
that came off cleanly gets a stump made when the prosthesis is fitted.

Phase 6d (paper records, `code/modules/medicine/medical_records.dm`, Val
chose paper records on 2026-11-29): a doctor who consults the handbook on a
living patient while holding a blank sheet of paper in the other hand writes
the patient's record on it: blood type, current illness, resistances, lost
limbs and fitted prostheses, and the doctor's name. The patient carries the
sheet like any paper, so it travels between regions with them.

Phase 3c (open fractures, `code/modules/medicine/open_fractures.dm`): a
break under a deep cut or puncture (20 damage or more) on the same part is an
open fracture. Splinted, it still mends, but at half pace until the bone is
set. Only a surgeon whose society knows Surgical Theory can set it, by using
another splint as for a closed break, and only once the wound over it is
clean (soap or a spirits rinse). Once set, or once the wound closes, it
mends at the usual pace. The handbook names an open fracture and gives its
first aid.

Phase 3d (sanitation, `sickroom_care.dm`): once the patient's society knows
Sanitation, a clean sickroom gives its course of care at 0.15 a tick instead
of 0.1 (a full course in about 20 minutes instead of 30). Clean means a sheet
on the patient's bed that is not bloodied or soiled, and no blood, vomit,
mucus, urine, dirt or dung within two tiles. A patient bleeding from an open,
unbandaged wound bloodies the sheet on their bed; wash it at a sink or in a
washing machine. The doctor's handbook says whether the sickroom is clean
and, if not, what to clean.

## Phase 4 - 1873 and 1903: clean operating rooms and the lab

Built first (phase 4a, proposed numbers open to Val's tuning):

- Clean operating rooms (Germ Theory): a surgeon who knows it, operating
  indoors on a patient lying on an operating table, bed or table with no blood
  on or next to it, passes on a quarter of the germs on their hands or gloves
  (`clean_surgery.dm`, `surgery_germ_scale()`). Operating tables are not
  craftable, so a clean bed or table counts too. Washing hands still matters.
- Bedside thermometer: a filled thermometer used on a person on help intent
  reads their body temperature and names a fever or chill. The matrix gives
  the readings for fever in infected wounds and flu.

Then (phase 4b):

- Pulse check: the doctor's handbook feels a living patient's pulse and says
  what a slow, fast, racing, thready or absent pulse points to
  (`handbook_pulse_line()`). Feeling a pulse is ancient, so it is not gated.
- IV saline rehydrates: saline glucose in the blood gives 10 water a unit, so
  a drip keeps up a patient who cannot drink. Drinking it still gives 15 a
  unit in all (10 from the stomach and 5 from the half dose that reaches the
  blood).
- Anaesthesia already works: an unconscious or sleeping patient feels no
  surgery pain (`custom_pain()` skips them), soporific and chloral hydrate
  put a patient under, strong painkillers block it, and Anesthetic Surgery
  makes each surgery step 15% more likely to succeed. No change needed.

Then (phase 4c):

- Stomach samples: vomit records the swallowed poisons it brought up and
  whether the person carries intestinal worms. An empty open beaker or vial
  used on the vomit scoops up a stomach sample, and a powered laboratory
  centrifuge (Pharmacology) spinning it prints a stomach test report naming
  the poisons and confirming worms (`stomach_samples.dm`). There is no stool
  in the game, so vomit stands in for it.

Still to build:

- Practical immunization clinics, and enabling region-group dosing once every
  receiving build reads the record (an operator switch; needs Val's go-ahead).

## Phase 5 - 1943 and 1969: triage, blood banks, resuscitation

Built first (phase 5a, proposed numbers open to Val's tuning):

- Triage advice: a reader who can triage (a medic, or medical skill 50) gets
  the tag the doctor's handbook would give: black for the dead; red when
  unconscious, below 70% blood, below 40% health or in shock; yellow for a
  broken bone or below 80% health; green for lesser hurts
  (`emergency_care.dm`, `triage_suggestion()`). Triage tags already existed.
- Blood banks: a filled blood pack is named for the blood type it holds, so
  stored packs can be sorted and matched. Blood in packs already keeps.
- Trained resuscitation (Modern Medicine): a rescuer whose society knows it
  adds 15 to the CPR chance (still capped at 80).
- Already in the game: bag valve masks, defibrillators, IV drips.

Then (phase 5b):

- Antibiotics at volume: penicillin is also a laboratory recipe, so a powered
  reaction vessel brews it in whole batches (up to 1000 units in an
  industrial vessel). Prontosil (sulfa) gets a recipe: one benzene, one
  sulphuric acid and one ammonia, heated on a laboratory reaction bench or
  run in a powered reaction vessel (`antibiotic_production.dm`). It fights
  infection at three quarters of penicillin's strength.

Then (phase 5c):

- Patient monitor (Modern Medicine, 4 electronics): switched on beside a
  patient lying in a bed, medical bed or on an operating table, it shows their
  heartbeat and breathing; examine it for pulse, breathing and blood. Its
  screen goes to a flat red alarm when the heart stops (`patient_monitor.dm`;
  art by Fable from `tests/sprites/create_patient_monitor.py`). It only
  processes while switched on, and a saved monitor loads switched off.

## Phase 6 - 2013 and 2026: certainty and coordination

Built first (phase 6a):

- Medical analyzer (Emergency Medicine): a handheld scanner (3 electronics)
  that, used on a person on help intent, reads blood type and volume, pulse,
  temperature, the poisons in the blood and stomach with their doses, and the
  illness by name: what the lab reads, at the bedside (`diagnostics.dm`). It
  reuses the unused "analyzer" sprite in `icons/obj/chemical.dmi`.

Phase 6e (supply manifests, `code/modules/medicine/supply_manifests.dm`,
Val chose these on 2026-11-30 for coordinated supply between regions): a
doctor holding the doctor's handbook, with a blank sheet of paper in the
other hand, uses the handbook on a bag, box or open crate and writes a
manifest of the medical stock inside: dressings and splints by count, and
each container's chemicals with their doses, looking into bags and boxes
packed inside. Players carry the shipment and its manifest between regions
like any goods; whoever receives it can check the stock against the sheet.
Nothing is stored anywhere else and no NPC buys or sells medicine.

Phase 6f (late hospital machines, `code/modules/medicine/late_machines.dm`,
Modern Medicine; art by Fable from `tests/sprites/create_late_medicine.py`):
four machines made from electronics that run from a powered cable (cable
them with a cable coil). Proposed numbers, open to Val's tuning:

- X-ray machine (8 electronics, 40 power during an exposure): with a patient
  lying in a bed, on an operating table or on a table beside it, an exposure
  prints an X-ray film listing broken bones (open or splinted), shrapnel and
  other foreign objects, lost limbs and damaged organs with where they are.
  Only a reader with medical skill 120 or more can read it. Each exposure is
  a dose of 2 radiation.
- Ventilator (6 electronics, 20 power): connected to a patient buckled in a
  bed beside it (use it, or drag it onto the patient), it clears held breath
  and 10 oxygen loss every two seconds, even when the patient is unconscious
  or their lungs are damaged.
- Dialysis machine (6 electronics, 25 power): clears 2 toxin damage and 0.5
  units of every chemical in the blood every two seconds, including what
  damaged kidneys let build up.
- Chemo pump (4 electronics, 5 power): there is no cancer in the game, so it
  treats radiation sickness. Loaded with a bag or beaker, it drips the
  contents into the patient at a set rate (0.5 to 4 units every two seconds).
  Each unit of charcoal, potassium iodide or pentetic acid it gives draws out
  5 extra radiation on top of what the medicine does.

A bedside machine disconnects when the patient leaves the bed or its side,
and switches off when its power fails. Nothing is saved running: a loaded
machine comes back switched off. Verified by `tests/late_medicine/`.

## Artificial organs

Devices made to replace failed organs, by era (`code/modules/medicine/artificial_organs.dm`).
Each is crafted, then placed with the ordinary transplant surgery: open the
body, take out the failed organ, and place the device in the empty place. A
pacemaker and a cochlear implant go in beside the natural organs.

| Device | Research | Made from | Effect |
| --- | --- | --- | --- |
| Glass eyes | Surgical Theory | 1 glass | Fill empty sockets; no sight. |
| Pacemaker | Modern Medicine | 2 electronics | A damaged heart pumps one step better (broken 70% to 80%, bruised 80% to full) and never runs slow. Needs a natural heart. |
| Cochlear implant | Emergency Medicine | 2 electronics | Lifts lasting deafness from blasts and loud noise; the Deaf trait stays. |
| Retinal implant | Emergency Medicine | 3 electronics | Sight back after the eyes are lost, always a little blurry. |
| Artificial heart | Emergency Medicine | 8 plastic | Pumps at a steady 90%; drugs do not change its rate. |
| Artificial kidneys | Emergency Medicine | 6 plastic | Replace failed kidneys; sturdier than natural ones. |

Devices are never rejected, never spoil and are not cleared away when left on
the ground, but they do not heal on their own. Fitted devices and prostheses
travel with the character between regions (`region_travel_fitted.dm`, payload
field `fitted`); a destination drops any it does not know. Verified by
`tests/artificial_organs/` (offline wiring and a native probe).

## Open questions for Val

- Phase 3 isolation and Phase 4 operating rooms change disease spread and
  surgery risk; the numbers will be proposed in their PRs.
- Region-group immunization dosing stays off until Val enables it.
