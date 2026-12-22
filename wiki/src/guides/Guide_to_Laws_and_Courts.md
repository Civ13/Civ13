# Laws and Courts

Factions write laws, hold trials and carry out their rulings. A court's rulings bind only on its own land: the provinces its faction holds, its registered plots, the area around its hall and its claimed island. Everywhere else the court only keeps records. Nations keep their own law books too, and those bind on every member faction's land.

Everything here is under **Faction Justice** on the **Faction tab**. If you are accused, sued or owed something, use **Court Summons** on the **IC tab**.

## Who does what

  - The **leader** writes and repeals laws and sets the court's rules.
  - A **judge** is anyone with the "hold court" power: the leader, a member appointed to an office with that power (see [Offices and elections](../gamemodes/Civilizations_and_Nomads.md#offices-and-elections)), or whoever carries that office's seal. Judges open cases, sign warrants, hear cases and pardon.
  - The leader can also create optional court offices by giving an office one of these powers:
      - **Bailiff or marshal**: serves the court's death warrants, which only judges and bailiffs can do, and takes people into custody.
      - **Clerk**: enters evidence and the court's witness records on cases, and reads cases. A clerk can't write plain notes, sign warrants or hear cases.
      - **Public advocate**: speaks for an accused who has no advocate, and can send a written defence for them if they haven't sent one.
  - Every member can read the laws, the warrants, outlaws and fines, and the court record.

## Laws

Each law goes in one of two books:

| Book | Classes | Remedies, lightest to heaviest |
| --- | --- | --- |
| Criminal | violence, theft, trespass, damage, contraband, public order | warning, fine, confiscation, custody, pillory, exile, outlawry, brand, death |
| Civil | debt, property damage, broken agreement, land and boundary, injury | damages, return of goods, keep-off order, distraint |

  - Each law names its class and the heaviest remedy a ruling under it can give. Death is only for violence laws.
  - A new law takes effect 12 real hours after it is written. Every member online hears about each change.
  - A court starts with room for 20 laws in each book. The leader can ask staff for more with **Ask staff for more laws**.
  - **Read the laws** also tells you which courts' laws bind where you are standing.

### Crime signals

The leader can make a criminal law **mechanical** under **Crime signals**. The game then watches for one act where the court rules:

  - harming a person (violence laws)
  - picking a lock (theft or trespass laws)
  - carrying banned goods, or regulated goods without a licence (contraband laws)
  - standing on a plot you are under a keep-off order for (trespass or public order laws)

When it happens, the offender and everyone who can see them get a signal naming the law. Nobody out of sight is told. A signal is an alert, not a verdict. The court's own officers don't trigger signals, and neither does fighting back against the court's outlaw on its land.

## Cases

  1. **Open a case**: a judge summons someone they can see, or someone already in the court's books, under a law in force. A judge who knows papermaking writes a summons to post. Without it, the summons is cried aloud. The accused is told if they are playing in this land.
  2. The accused uses **Court Summons** from anywhere to read the case and every entry on it, send a written defence and name an advocate.
  3. **Enter on a case**: judges add notes and evidence to the case. Entries can't be changed afterwards. Evidence papers count as evidence, such as fingerprint register searches, microscope or DNA reports (see [Criminal Investigation](Guide_to_Criminal_Investigation.md)) and blood or stomach test reports that name a poison (see [Poisons](Guide_to_Poisons.md)), and so do the court's witness records of the accused. A plain note is marked "no evidence presented".
  4. **Sign a warrant**: prints a wanted poster. A warrant with no evidence behind it is still valid, but it is marked that way, and the judge at the hearing can review or quash it.
  5. **Hear a case**: stand beside a **gavel block** (1 wood, paper & printing). The hearing can be held 30 minutes after the summons, or straight away if the accused is there and agrees. The accused pleads if present. The judge gives a verdict and a sentence, then gets a written judgment to seal.

  - A case can be heard without the accused. Confiscation, custody, the pillory and a brand still need them there in person.
  - A judge can't hear a case they opened, signed the warrant for, complained in or are accused in. Nor can the case's special master or public advocate.
  - Each court can hear one case against the same person per real hour, and can charge them at most 1000 silver in fines and costs a day.
  - The judge can add court costs of up to 50 silver. Courts can charge fees and costs, but never taxes.

### Special masters

For a complicated case, such as a company dispute or a pile of forensic reports, a judge can **Appoint a special master**: a member of the faction they can see. The master reads the case and uses **File a master's finding** once to recommend a verdict, give reasons and attach any evidence in their hands. At the hearing the judge accepts or rejects the finding on the record. If it is accepted, the verdict follows it.

### Juries

The leader of a court whose faction holds a Town or City can turn on **Jury trials** for criminal cases. Then:

  - A judge must **Call a jury** before the hearing. Members playing at the time have 10 real minutes to **Sit on a jury**, read the case and vote guilty or not guilty.
  - Each player gets one vote however many characters they have. The accused, the complainant, whoever opened the case, the special master and the judge who called the jury can't sit.
  - With 3 or more votes, the majority decides the verdict and a tie acquits. With fewer, the judge decides alone and the record says so.
  - The jury's verdict stands over a special master's finding.

### Witnesses and testimony

  - Every crime signal is kept as a witness record: who did it (by name only if their face was seen), the law, the place, the time and who saw it.
  - **Write Testimony** (IC tab): a witness holding a blank page can testify once about something they saw, within 3 days. The game writes the facts and the witness adds their own account. The page is court evidence, and the court keeps a copy even if the page is lost.
  - A judge can **Find testimony false**. Two findings against the same witness in 30 days bar them from testifying to that court.

### Judicial immunity

Judges and court officers can't be charged over rulings, warrants or findings they made in office. To charge someone who holds court office, whoever opens the case must declare it is about something else, and that goes on the record. Immunity doesn't cover acts outside the office, or corruption proven on appeal or by staff.

## Sentences

| Sentence | What happens |
| --- | --- |
| Warning | Goes on the record. |
| Fine | Up to 500 silver, paid at the faction's [strongbox](Guide_to_Money.md#faction-treasury) with **Pay a fine from my hand**. Anyone can pay it. The judge must know bronze working. A fine unpaid after 3 days becomes a warrant. |
| Confiscation | Up to 5 items or 200 silver of goods the convict carries. Banned goods are destroyed and the rest go to the strongbox. |
| Custody | Up to 30 minutes of the prisoner's own play time. |
| Pillory | Custody served at a pillory. |
| Exile | 1 to 7 days. On the court's land the exile can't claim a bed, build or trade, and the faction's doors refuse them. An exile who enters is told to leave, and after a minute counts as an outlaw there. |
| Outlawry | The outlaw can't sue before that court and can be taken into custody on its land. Judges can post a bounty on them. |
| Brand | A burned mark that stays on the body, and the court's mark on the player for 14 days, which the court's members and citizens see. |
| Death | A mark for death. See below. |

### Custody

There are no cell timers. Factions build and guard their own jails with doors, locks and restraints. The court decides how long holding someone is lawful.

  - **Take into custody**: restrain someone the court has a warrant for, or its outlaw on its land, stand beside them and take them into holding for up to 30 minutes of their play time to await a hearing.
  - A player can be held for at most 60 minutes of their play a real day, across every court. Only time they are playing counts.
  - Examining a prisoner shows how long they can lawfully be held. Anyone still restrained 10 minutes of play after their term can use **Demand Release** (IC tab), and staff are told.

### Bounties

A judge can **Post a bounty** on an outlaw from coins in hand. Whoever brings the outlaw alive and restrained to the court's gavel block claims it with **Court Summons > Claim a bounty**, and the outlaw is taken into holding.

### Brands

The convict must be there, and the judge must know iron smithing and hold a hot **branding iron** (2 iron, tools). Heat it with a lit torch, a flame or a lit open oven. It stays hot for 3 minutes.

### Death sentences

A court kills no one. A death sentence marks the character for death.

  - The leader must turn death sentences on. Only a court whose faction holds a Town or City can pass one, only under a violence law that allows it, and only on a case with evidence entered. Each court can pass at most 2 a day, and a player can be under only one at a time.
  - The judge gets a **death warrant**. The mark starts only when a judge or bailiff of that court serves the warrant on the character in person (attack them with it) inside the court's land. An unserved warrant lapses after 14 days.
  - The mark lasts 7 real days unless staff change it. If the marked character dies inside that court's land during that time, the character is gone for good: nothing it knew carries over and it can't be revived. A death anywhere else is an ordinary death and the mark stays.
  - The player carries on with a new character. Warrants, fines and marks on the player still follow them.
  - The mark goes with the character when they travel to another region.

## Civil suits

  - **Bring a Suit** (IC tab): stand beside a court's gavel block and sue someone you can see, or someone in the court's books, under one of its civil laws. You can sue over a crime whatever the criminal verdict.
  - The leader can **Set court fees**: a filing fee of up to 50 silver for each suit, paid to the treasury.
  - A suit is heard like a case. Remedies are damages (up to 500 silver), return of goods (up to 5 items or 200 silver, defendant present), a keep-off order for one of the court's plots (up to 14 days) and distraint.
  - Damages are paid at the court's strongbox. The court holds the money and the creditor collects it there.
  - **Distraint**: the creditor (**Court Summons > Judgments owed to me**) takes goods from chests or closets on plots registered to the debtor where the court rules, up to the debt. Coins and anything the debtor carries are never taken. A judge can also garnish up to 49% of one company the debtor holds shares in. The shares are offered on the stock market. The creditor gets the price up to what is still owed and the debtor keeps the rest. After 7 days, enough unsold shares to cover the debt pass to the creditor.
  - When a debtor dies, their unpaid judgments open to distraint.

## Appeals

  - Either side of a guilty or liable ruling can appeal once, within 24 real hours, from anywhere: **Court Summons > Appeal a ruling**.
  - If the court's faction is in a nation, the nation's judges hear the appeal with **Hear appeals**. Otherwise staff do. An appeal nobody decides within 3 days stands as upheld.
  - While an appeal waits, the ruling's exile, outlawry, bounty, mark, keep-off order, distraint and death warrant are on hold. Fines and damages are still owed.
  - Overturning a ruling undoes it, except a brand, which stays on the body. Paid fines are returned through the strongbox. A ruling can also be reduced.
  - Staff can also void or reduce any ruling, freeze a court and lift a judge's immunity for corruption.

## Other lands

  - Judges in other lands can see, by examining someone, whether they are wanted, outlawed, exiled or owe a judgment elsewhere. Nothing else carries over.
  - A [treaty](Guide_to_Factions.md#treaties-and-diplomacy) can include **extradition**. The factions that sign it honour each other's warrants, exiles and civil judgments on their own land.
