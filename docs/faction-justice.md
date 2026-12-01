# Laws, courts and warrants

Code: `code/game/mob/groups/faction_justice.dm`. Tests: `python3 tests/faction_justice/test_source.py`;
native probe `python3 tests/ecology_spawning/run_linux.py . tests/faction_justice/probe.dm`.

Step 7 of the bureaucracy and currency plan. Factions write laws, hold trials and keep a court record.
The binding law plan builds on it step by step (law books and jurisdiction:
`code/game/mob/groups/faction_law_books.dm`).

## Law books

Every law is in one of two books, chosen when it is written:

- **Criminal** (violence, theft, trespass, damage, contraband, public order): brought by the court.
  Remedies from lightest to heaviest: warning, fine, confiscation, custody, pillory, exile,
  outlawry, brand, death. Death is only for violence laws.
- **Civil** (debt, property damage, broken agreement, land and boundary, injury): brought by
  whoever was wronged. Remedies: damages, return of goods, keep-off order, distraint.

Each law names its class and the heaviest remedy a ruling under it may give. A law takes effect
12 real hours after it passes. A charge must name a law in force; free-text charges are gone, and
a sentence can be no heavier than the law allows.

Each court starts with an allowance of 20 laws per book. The leader can ask staff for more
("Ask staff for more laws"); staff answer from **Admin > Courts**, which lists every court, its
counts and allowances, and pending requests. There is no hard cap.

Laws written before the books become criminal public-order laws, in force, up to outlawry.

### Nation laws

A nation keeps its own books in each land (court key `nation:<id>`). Under a personal government
(theocracy, monarchy, dictatorship and the like) the ruler writes them directly. Otherwise a member
faction's leader proposes a law or a repeal ("Nation laws") and it passes when leaders of more
than half of the nation's member factions in this land agree; proposals lapse after 3 days. A
member faction's court can charge under its own laws and its nation's.

### Jurisdiction

`justice_courts_at(turf)` lists the courts that bind at a spot, strongest first: the holder of the
province, then the owner of a registered plot, then a faction whose hall is within 40 tiles, then
the faction holding the island's claim. A member faction's land is also bound by its nation's laws.
"Read the laws" says which courts bind where the reader stands. Elsewhere a court keeps records
only. Later plan steps use this for exile, custody and the other binding effects.

Until faction governments exist, `justice_can_enact()` is the leader and `justice_can_judge()` is
the justice power. For a nation court, the ruler under a personal government, otherwise anyone
holding the justice power of a member faction here.

### Regulated goods

The faction's regulated goods table (Faction Papers, `docs/faction-permits.md`) covers drug classes,
alcohol, firearms and explosives; a licensed class needs a goods licence.

## Faction Justice verb

The verb is on the Faction tab.

- Every member can read the laws, the warrants, outlaws and fines, and the court record (the last 40
  rulings).
- The leader writes laws (book, class, heaviest remedy and up to 160 letters) and repeals them.
  Every online member is told.
- Anyone with the **justice** power (`docs/faction-offices.md`: the leader, an appointed Judge, or
  whoever carries a seal of such an office) can:
  - **Hold a trial.** The judge must stand beside a gavel block. They pick the accused from people
    within 5 tiles, then choose the charge (a law in force), the verdict and the sentence. The
    trial ends any warrant for the accused and writes a judgment paper, which the judge can seal.
  - **Issue a warrant** for someone in sight or already in the court's books. It prints a wanted
    poster.
  - **Pardon**, which clears a warrant, outlawry and fines.

Sentences:

- Fine: 1-500 silver, added to what the person owes, paid at the strongbox.
- Custody: 1-30 minutes, written in the judgment.
- Exile.
- Outlawry.
- Warning.

The justice power can now set a door's Cell Timer, so jail is served by shutting the convict
behind a door.

Examining anyone shows whether some faction has a warrant out for them or has declared them an
outlaw. Anyone can pay a fine at the faction's strongbox ("Pay a fine from my hand"), including for
someone else.

The gavel block and gavel hammer are now craftable (1 wood each, paper & printing, Papermaking).

## Saved state

`map.faction_recruitment["justice"]`: court (faction, or `nation:<id>`) -> laws (rows), allowance,
proposals, allowance_request, warrants, outlaws, fines, record.
Renamed through `faction_roster_rename()` and cleaned by `faction_roster_normalize()`.
