# Player Houses

In a persistent Nomads or Civilizations region that supports houses, use
**Faction → House → Player Houses** to register one house for your BYOND
account. Every character owned by your account belongs to that house in the
region. Switching characters, dying, or being revived does not change the
house. An action still needs your current, authenticated character. A shared
surname, adoption, faction or invitation cannot add another player's character.

## Companies

In a house-enabled region, confirm your account's house when founding a
company. The founding character receives the initial stock. A character who
holds all the stock of an existing unchartered company can use **Charter
Existing Company**. Existing split-share companies remain shareholder-run
until voluntarily chartered under the existing rules.

All eligible characters of the owning account can operate the company's stalls
and manage its fuel pumps. This remains true even after a founder dies or sells
their shares. Trading shares, taking dividends, company fire teams and estates
still run on the existing character-level stock records. Creating or changing
a house charter does not transfer stock, pay dividends, or restore estates.

## Legacy charters and recovery

The durable v8 house registry keeps the original IDs, names, old roster
evidence, and company links. Ownerless or conflicting links are not assigned
by roster order, surname, or share ownership. Their company-management actions
are unavailable while shares, balances, and ordinary trading remain unchanged.
If affected, record the region, named house and linked companies and contact
staff. Staff need independent records that establish one verified account as
the rightful owner, plus a validated copy of the affected save before any
separately authorized reconciliation. There is no in-game reassignment command.

The writer still reads and writes the same durable map field schema (v8, with
v1–v7 readers). Keep a tested pre-update backup; do not downgrade to an older
invitation-based writer to recover access.

## Staff tools

**Admin > Houses** (`code/modules/admin/house_staff.dm`) lists every house the
land knows: houses on a faction roster, under a rejoin cooldown, or with a
living character here. Each row shows the house's characters (online or not),
its faction, when it joined and last played, the leader's seat, the offices it
holds and its rejoin cooldowns. Staff can then pick a house and:

- clear its rejoin cooldown for one faction, on the house and its characters;
- remove it from its faction, with no rejoin cooldown;
- put it into a faction, ignoring the member limit and any cooldown.

A move goes through `faction_house_move()`, so every character of the house
changes faction together and the roster place follows. Every act needs a
reason, which goes to the admin log and the faction's recruitment audit.
Native probe: `python3 tests/ecology_spawning/run_linux.py . tests/house_staff/probe.dm`.
