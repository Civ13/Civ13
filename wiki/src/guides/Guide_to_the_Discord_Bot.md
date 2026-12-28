# Guide to the Discord Bot

Our Discord bot lets you look in on your characters, your land and your faction's
work board while you are away from the game, and write letters to the people you
play with. This guide is for anyone playing a persistent world such as
[Gaia](../maps/Gaia.md).

```admonish info
These commands read the persistent worlds. They do nothing on
[Team Combat](../gamemodes/Team_Combat.md) and the other round-based modes.
```

## Getting started

Link your Discord account to your in-game account first. Type
**`/civ verify`** in the Civ13 Discord, then pick one of two ways:

- Click **Get in-game code**, then use the **Verify Discord** verb in the game's
  OOC tab and type the code.
- Give your BYOND username as the `ckey` instead, and follow the steps to prove
  it on your BYOND profile.

Once you are linked, type **`/civ`** in Discord. Everything the bot shows you is a
private card that only you can see, with buttons for whatever comes next.
**`/civ menu`** lists every command you may use, including the older `!` ones.

## What you can do

| Command | What it shows |
| --- | --- |
| `/civ character view` | Your characters: skills, birth sign, gear, land and faction, with a portrait you can turn to all four sides |
| `/civ world overview` | Every land and ocean: who is online, the epoch and the season |
| `/civ world region` | One land close up: its status, epoch, local time, season and settlement |
| `/civ orders view` | Your faction's work board, with a **Wake** button if the land is asleep |
| `/civ orders requests` | Plans and orders waiting for your approval, for leaders and officers |
| `/civ mail view` | Letters waiting for your characters at their faction's board |
| `/civ mail send` | Write a letter to a fellow member of your faction |
| `/civ notify settings` | Choose which notices reach you while you are away |
| `/civ ask` | Answers a question about playing, like Ask for help in the game |
| `/civ design` | Designs a building, vehicle, ship or anything else a design sheet can draw, from your own words |

## Work orders

`/civ orders view` shows the open orders on your faction's work board, the same
ones you would read standing in front of it. See
[Factions, Provinces & Nations](Guide_to_Factions.md) for who counts as an officer.

Officers can also run the board from Discord:

- **`/civ orders post`** puts up a funded order: what it asks for (logs, sawmill
  planks or unworked flint), how many, the pay for each one, and whether it is
  paid in copper, silver or gold coins from the strongbox or on credit. Urgent
  orders are listed first.
- **`/civ orders cancel`** takes an open order down and returns its coins to the
  strongbox. You need the order number shown on the board.

If the land is only sleeping, press **Wake** and it will come back. A land that has
been shut down starts again only when a player travels there.

## Requests waiting for approval

A plan or order that a member proposes on the work board waits for the leader, or an
officer whose office keeps the plans. If that is you, `/civ orders requests` lists
what is waiting, with **Approve** and **Decline** for each one. Your character can be
asleep or away from the board, but the land has to be awake. Declining takes the
request off the board.

To hear about a new request while you are logged out, turn on **A request needs my
approval** in `/civ notify settings`. That notice has the same two buttons.

## Designs

`/civ design` takes a plain request, such as "a small stone smithy with a bedroom
upstairs", "a diesel truck for 100 crates" or "a steam train for coal", and answers
with a picture and a design code. It tells you what you asked for that is not in the
design.

It can design a house or room, car, truck or bus, tank, plane, airship, ship or boat,
submarine, train, railway, rocket, spacecraft, space station, underwater base,
aqueduct or sewer, harbor, or contraption. Your words decide which. To choose it
yourself, use the **designer** option.

- **Another layout** or **Another design** shows a different one for the same request.
- **Change it** adds to your request, such as "make it bigger".
- **Share in this channel** posts the design for everyone.

To build it, hold a design sheet and a pen in game, choose **Import a design code**
and paste the code. Build the stairs facing the way the picture shows, so that you
step onto them from clear floor. See
[Planning a house on paper](Guide_to_Construction.md#planning-a-house-on-paper).

## Letters

`/civ mail send` writes to another member of your own faction, by character name,
and the name fills itself in as you type. A letter never leaves your faction and
never reaches a stranger, and it carries nothing but words.

A letter travels for a while before it arrives, depending on how advanced your land
is:

| Epoch | Carried by | Time on the road |
| --- | --- | --- |
| Up to the Bronze Age | a runner | 1 hour |
| Iron Age and Medieval | a rider | 30 minutes |
| Gunpowder age | the post | 10 minutes |
| Industrial age and later | the telegraph | 2 minutes |

When it arrives it waits at your faction's notice board. Stand at the board and use
**Collect letters** to take yours as a sealed envelope, or read it in Discord with
`/civ mail view`. Each character may send five letters a day, and a letter waits at
the board for thirty days.

## Notices

`/civ notify settings` turns on alerts for things that happen while you are logged
out. They all start switched off, and you choose each one:

- your character died,
- your character was hurt,
- your land is about to restart,
- one of your work orders was filled,
- a letter arrived for you,
- a plan or order on your faction's board needs your approval.

Notices arrive in your own private thread in the mail channel on our Discord.
Nobody else can see that thread. Only your own characters are reported, and the bot
sends at most six notices an hour.

## Tips

- Link your account before you need it. Everything above needs a verified account.
- `/civ world overview` is the quickest way to see whether anyone is around before
  you sit down to play.
- Letters are slow on purpose in an early epoch. If you need an answer soon, agree
  on a time to meet in game instead.
- Posting an order from Discord takes the coins out of the strongbox straight away,
  the same as posting it at the board.

## See also

- [Playing in a browser or Discord](../New_Player_Guide.md#playing-in-a-browser-or-discord)
- [Factions, Provinces & Nations](Guide_to_Factions.md)
- [Travel Between Lands](Guide_to_Travel.md)
- [Accolades & Characters](Guide_to_Accolades_and_Characters.md)
