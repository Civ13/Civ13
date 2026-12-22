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
  whoever carries a seal of such an office) works cases (see Cases below) and can **Pardon**, which
  clears a warrant, outlawry, exile and fines.

Sentences:

- Fine: 1-500 silver, added to what the person owes, paid at the strongbox.
- Custody: 1-30 minutes of play time.
- Exile: 1-7 days.
- Outlawry.
- Warning.

## Cases (`code/game/mob/groups/faction_court_cases.dm`)

- **Open a case:** a summons against someone in sight or in the court's books, under a law in
  force. A judge who knows papermaking writes a summons paper to post; before writing it is cried
  aloud. The accused is told in chat if playing in this land, and online members are told.
- **Court Summons** (IC tab, anyone): read every case against you, its entries and evidence, send a
  written defence (up to 600 letters) and name an advocate, from anywhere, until the hearing.
- **Enter on a case:** append-only entries by magistrates. A plain note is marked "no evidence
  presented". Holding evidence papers enters their transcribed facts, marked "evidence presented".
  Evidence papers carry `court_evidence` written by the game (today: fingerprint register search
  reports); rewriting the paper does not change it.
- **Sign a warrant:** rests on every entry so far and prints a wanted poster; without evidence it
  is still valid but marked "issued without evidence".
- **Hear a case** at a gavel block, from 30 minutes after the summons, or at once when the accused
  is present and agrees. The accused pleads if present. The judge reads the record and may review
  the warrant (sound, insufficient, issued without evidence, or quash it). Sentences: warning, fine,
  confiscation (up to 5 items or 200 silver, banned goods destroyed, the rest to the strongbox),
  custody, pillory (custody served at a pillory), exile (1-7 days, recorded) and outlawry, never
  above the law's maximum. Confiscation, custody and the pillory need the accused present.
  Optional court costs (up to 50 silver) are added to what they owe.
- Recusal: the judge who opened the case, signed its warrant, brought the complaint, or the accused
  cannot hear it. Per account and court: one hearing per real hour, 1000 silver of fines and costs a
  day.
- Judicial immunity: opening a case against someone holding the justice power needs the opener to
  attest it is not about a ruling, warrant or finding made in office; the attestation is on the
  record. Immunity ends for acts outside the office and for corruption proven on appeal or by staff.

## Civil suits (`code/game/mob/groups/faction_civil.dm`)

- **Bring a Suit** (IC tab, anyone with a place on a roster): beside a court's gavel block, sue
  someone in sight or in the court's books under one of its civil laws in force. A suit can be
  brought over a criminal act whatever the criminal verdict; both rulings stand. The defendant is
  told and answers through Court Summons like any accused.
- **Set court fees** (lawmaker): a filing fee of 0-50 silver for suits, owed by the plaintiff to
  the treasury. Courts levy fees and costs, never taxes.
- A suit is heard like a case ("Hear a case"), found liable or not liable. Remedies, never above
  the law's maximum: damages (up to 500 silver, a judgment), return of goods (up to 5 items or 200
  silver, defendant present), a keep-off order for one of the court's plots (up to 14 days), and
  distraint.
- Judgments are paid by anyone at the court's strongbox ("Pay a fine from my hand"); the court
  holds the sum and the creditor collects it there ("Collect what the court holds for me").
- **Distraint:** the creditor (Court Summons > Judgments owed to me) takes goods from a chest or
  closet on a plot registered in the debtor's name where the court binds, up to the debt, item by
  item on the record. Coins and what the debtor carries are never taken.
- **Garnishment of stakes:** when ordering distraint the judge may garnish up to 49% of one
  company per order (never more than the debtor holds). It is listed on the stock market at the
  court's price; the price goes to the creditor up to what is still owed, and the debtor keeps the
  rest. Unsold after 7 days, as much of it as the debt still covers passes to the creditor's character
  at that price (settled when someone collects at the strongbox). If the judgment is paid first, the
  stake comes off the market.
- **Paying at the strongbox** takes only the coins a fine or judgment needs from the hand and gives
  change. Change for a fine comes from the coins in the box.

## Custody (`code/game/mob/groups/faction_custody.dm`)

The cell timer is gone, in civilization worlds and battle rounds alike. Factions build and guard
their own jails with ordinary doors, locks and restraints; the court says how long holding is lawful.

- **Holding:** any member may take a restrained person beside them into holding ("Take into
  custody") when the court has a live warrant for them and binds where they stand: up to 30
  minutes of their play time, to await a hearing.
- **Custody sentence:** up to 30 minutes of the prisoner's play time per ruling.
- **Daily cap:** at most 60 minutes per account per real day across every court.
- Only time the prisoner is playing counts (counted once a minute with the accolades tick), so
  logging off does not run it down and never adds to it. Custody ends with the body.
- Examining a prisoner shows the lawful term, and afterwards that it is over. A prisoner still
  restrained 10 minutes of play after the term, or who uses **Demand Release** (IC tab) that long
  after it, is reported to staff as possible unlawful detention.
- The character slot switch refuses a body that is lawfully held.

## Binding effects (`code/game/mob/groups/faction_binding.dm`)

Every effect holds only where the court binds (`justice_courts_at()`), never a whole land.

- **Exile** (1-7 days): the account cannot claim a bed there, a bed there gives no province stake,
  the exiling faction's doors refuse it whatever papers it carries, and it cannot build or set up a
  stall there. An exile who enters is told to leave within a minute; still there after a minute of
  play, they count as an outlaw there until they leave. No invisible walls.
- **Outlawry:** an outlaw cannot bring a suit before that court. Outlaws, and exiles who stayed,
  can be taken into custody on the court's land without a warrant. A judge may **Post a bounty**
  from coins in hand (players' own money only); whoever brings the outlaw in alive and restrained
  to the court's gavel block claims it (Court Summons > Claim a bounty) and the outlaw is put in
  holding. A pardon ends the outlawry and the bounty.
- **Brand:** a criminal law may allow it. The convict must be present and the judge must know iron
  smithing and hold a hot branding iron (iron, tools; heat it with a lit torch, flame or a lit open
  oven; it stays hot 3 minutes). The brand stays on that body; the account also carries the court's
  mark for 14 days, seen on examine by the court's members and citizens only.
- **Fines:** a fine needs the judge to know bronze working (metal coinage). A fine unpaid 3 days
  after it was set becomes a warrant ("an unpaid fine"), at most one per 3 days.

## Crime signals and testimony (`code/game/mob/groups/faction_witness.dm`)

- **Crime signals** (lawmaker, Faction Justice > Crime signals): a criminal law can signal one
  thing the game watches for where the court binds: harming a person (violence laws), picking a
  lock (theft or trespass), carrying banned or unlicensed regulated goods (contraband, checked
  once a minute) or standing on a plot under a keep-off order (trespass or public order, once a
  minute). Off by default, per law, and silent until the law is in force.
- A signal shows to the offender and to everyone with a line of sight to them, naming the law.
  Nobody out of sight is told. It is an alert, never a verdict. The court's officers are exempt,
  members and licence holders are exempt for goods, and harming the court's own outlaw on its land
  signals nothing. Caps: one per offender, court and kind a minute; 20 per court a minute.
- Each signal writes an incident: the name the witnesses saw (the account only if the face was
  seen), the law, place, time and witnesses. Incidents are kept 7 days, at most 100 per court.
- **Write Testimony** (IC tab): a witness holding a blank page testifies once per incident,
  within 3 days, on what they saw themselves. The game writes the facts; the witness adds up to
  600 characters of their own. The page is court evidence and the court keeps the testimony even
  if the page is lost.
- **Enter on a case** offers the court's witness records of the accused as evidence. The accused
  reads them in Court Summons like any entry.
- **Find testimony false** (judge): the finding goes on the record. Two in 30 days bar the witness
  from testifying to that court; the court may also charge them under a law.
- Forensic microscope and DNA reports (`forensics.dm`) carry court evidence like the fingerprint
  register's search reports, so they can be entered on a case.

## Death sentences, other lands and extradition (`code/game/mob/groups/faction_death.dm`)

- **Death sentence:** a court kills no one. It marks the character for death. The lawmaker
  turns it on ("Death sentences"); only a court whose holder holds a Town or City may pass it,
  only under a violence law that allows it, only on a case with evidence entered, at most 2 a
  day per court, and one live sentence per account in the land. It may be passed in absence.
- The judge gets a **death warrant**. The mark starts only when someone serves it on the
  character in person (attack them with it) inside the court's land, and lasts the staff-set window (7 real days unless
  changed in Admin > Courts, at most 14). An unserved sentence lapses after 14 days.
- If the marked character dies inside the court's land within the window, by any means, it is
  wiped (a death elsewhere is an ordinary death and the mark stands): nothing it knew is
  kept for a next character and it cannot be revived. Records on the account (warrants, fines,
  marks, the custody cap) still follow the player, who carries on with a new character. Staff
  are told of each sentence, service and death under one.
- The mark and a brand are on the character, so they travel with it between regions.
- **Estates:** when a debtor dies, distraint opens on their unpaid civil judgments.
- Members and citizens of a court see "known to the court" on any character of an account with
  fines, an exile or unpaid judgments there, and a pending death sentence.
- **Other lands:** every 10 minutes this land writes, per account, only "wanted / outlawed /
  exiled / owes a judgment" by which court into the account's shared file
  (`<group root>/shared-accounts/court-ledger/`). Anyone with justice power in another land sees
  those lines on examine. Lone servers write nothing.
- **Extradition:** a treaty may carry an extradition clause (asked when drafting). Its parties'
  courts honour each other's warrants (take into custody), exiles (on their land and at their
  doors) and civil judgments (distraint on their land).

## Appeals and staff oversight (`code/game/mob/groups/faction_appeals.dm`, `code/modules/admin/courts_admin.dm`)

- **Appeal a ruling** (Court Summons): either side of a guilty or liable ruling, once, within 24
  real hours, from anywhere. The nation's court hears it when the faction is in a nation (Faction
  Justice > Hear appeals; not the judge who ruled); otherwise staff do. An appeal nobody decides
  in 3 days stands upheld.
- While an appeal is pending, the ruling's exile, outlawry and bounty, court mark, keep-off
  order, distraint and death warrant wait. Fines and damages stay owed.
- **Overturn** undoes the ruling: owed silver is struck and silver already paid is held for the
  convict at the strongbox; exile, outlawry, mark, keep-off order, judgment and death sentence
  end; custody under it is released. A brand stays on the body. Confiscated goods wait in the
  evidence locker for the court to return. **Reduce** lowers a fine, damages or exile days.
- **Admin > Courts:** rulings of the last 7 days with their appeals, decide an appeal, void or
  reduce any ruling (with a reason on the court record), freeze a court for up to 30 days (it
  keeps its records but holds no hearings, signs no warrants, writes no laws, sends no signals,
  and its binding effects wait), lift a player's judicial immunity for proven corruption (every
  character of that player), set law allowances and the death mark window.
- Staff are pinged on death sentences and their service, custody held past its term, appeals,
  and a court ruling against more than 5 accounts from outside it in a real day.

Examining anyone shows whether some faction has a warrant out for them or has declared them an
outlaw. Anyone can pay a fine at the faction's strongbox ("Pay a fine from my hand"), including for
someone else.

The gavel block and gavel hammer are now craftable (1 wood each, paper & printing, Papermaking).

## Court offices (`code/game/mob/groups/faction_court_offices.dm`)

Optional offices beside the judges; a court with none keeps working through its judges.

- **Office powers** (Faction Offices > Change an office's powers): "serve the court's warrants and
  take people into custody" (a bailiff or marshal), "keep the court's records and enter evidence on
  cases" (a clerk) and "speak for the accused as public advocate".
- **Bailiffs:** only a court's judges and bailiffs may serve its death warrant.
- **Clerks** enter evidence in their hands and the court's witness records on cases, and read
  cases. They file no plain notes, sign no warrants and hear nothing.
- **Public advocates** speak for an accused with no advocate (Faction Justice > Speak for an
  accused) and may send their written defence if they have sent none.
- **Special master:** a judge appoints a member of the faction they can see to one open case
  (complex or technical matters). The master files one finding: a recommended verdict, reasons
  and any evidence in hand. The hearing judge accepts or rejects it on the record; accepted, the
  verdict follows it.
- **Jury:** the lawmaker of a Town or City court may require juries in criminal cases ("Jury
  trials"). A judge calls the jury; for 10 real minutes members who are playing sit and vote
  (Faction Justice > Sit on a jury), one vote per house, never a party, the master or the judge
  who called it. With at least 3 votes the majority decides and a tie acquits; with fewer the
  judge decides alone and the record says so. The jury's verdict stands over a master's finding.
- A master or public advocate cannot hear the case. Court officers and masters share judicial
  immunity for acts in office.

## Saved state

`map.faction_recruitment["justice"]`: court (faction, or `nation:<id>`) -> laws (rows), allowance,
proposals, allowance_request, warrants, outlaws, fines, record, exiles, marks (account -> name,
charge, until), bounties (account -> name, silver, posted by), fine_due (account -> realtime), incidents (id -> account, name,
law, place, at, witnesses, testimony), perjury (account -> times), signals (minute, count), death (account -> name,
charge, state, until, judge), death_day (day, count), death_allowed, jury_trials; cases also carry
master, master_finding, advocate_account, jury (closes, called_by, votes) and jury_result.
`recruitment_state()`:
`justice_death_days`, `justice_ledger_accounts`.
Renamed through `faction_roster_rename()` and cleaned by `faction_roster_normalize()`.
