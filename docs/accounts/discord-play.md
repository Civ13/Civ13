# Playing from Discord without a BYOND key

People play Civ13 from the page inside Discord or, after signing in with Discord, in a browser ([tools/discord_activity](../../tools/discord_activity/README.md)).
Someone whose Discord account is linked to a BYOND key plays their own characters there. Someone
without one can make a single character, saved under their account key `d:<Discord ID>`
([discord-accounts.md](discord-accounts.md)). It is off until staff turn it on with the bot's
`/civstaff discord-play`.

## Who gets in

`agent_discord_entry.dm` asks before a character is made or played, and again every minute while
it is played:

1. **Bans.** Discord hides a player's address and there is no computer ID, so the page keeps a random
   device ID in the browser (a cookie). It is recorded with the account like a computer ID. A ban on
   any of the player's accounts, or on another account used from the same device, keeps them out. Staff ban an
   account without a ckey by its Discord ID; the ban is on `d:<Discord ID>`.
2. **The bot's word**, for a character without a ckey only. `POST <webhook address>/<server>/discord_entry` sends
   `{"discord", "ask", "same_device"}` and gets `{"state", "message"}`: `yes`, `review` (staff must
   decide), `asked` (they were) or `no`. The bot's rules are in Civilizationbot's `docs/discord-play.md`.
   A `yes` is kept for ten minutes, or an hour while the bot can't be reached. Anything else, or
   no answer, keeps the player out.

## Making a character

`agent_discord_lobby.dm` opens the game's own Character Setup on the page (`discord_watch` with
`new: 1`) and joins through the same late Join as everyone else. The world directory names the land,
as for a player with a game client. A linked player with no living character in the slot they play can make one this
way too. The wait after a death is the same as in the game.

## Verifying a BYOND account on the page

The page reminds anyone without a linked key that they could lose their progress, and links it for
them: they type their BYOND name, save the code they get as the description of their BYOND profile,
and press Check. `agent_discord_link.dm` passes this on to the bot (`POST <webhook
address>/<server>/discord_link`), which looks at the profile and links the accounts; the rules are in
Civilizationbot's `docs/ingame-verification.md`. The game learns the link with the next verified list,
and a character being played then takes its slot within a minute.

## Linking a BYOND key

`code/modules/accounts/discord_adoption.dm`. One person has one set of characters, whichever came
first. Once the accounts are linked, the character made in Discord:

- takes the first open character slot that has no living character, or
- waits, unplayable, until the player picks in **OOC > Characters**: replace one of their
  characters with it, or give it up. The one given up is removed from its land for good, with what
  it carries.

It is settled when the player logs in to a persistent land or opens the page. A character that is
travelling, or a land that is saving, puts it off. Injury, restraint, custody and warrants stop a
character from being given up, as they stop a switch. Only the land they are in knows, so a character
can only be given up there. Replacing one is a single write of both records.

Nothing saved is renamed. An adopted character keeps `d:<Discord ID>` as its owner key, and
`owner_key_for`, `owner_key_slot` and `owner_key_account` read it as that slot of the ckey. Two
shared player records under the ckey say so:

| Kind | Body |
| --- | --- |
| `character_adopted` | `slot`, `owner` (the `d:` key), `name` |
| `character_retired` | `owner` (the owner key given up), `name` |

The coordinator publishes them to every land in `shared-records/index.json` (`adopted`, `retired`).
Each land removes a living body whose owner key is retired within a minute of seeing it. Someone who
unlinks afterwards can't start another character without a ckey: the first one is the ckey's now.

AI jobs from the Characters window (`inactive_dispatch.py`) can't be started between an adopted
character and the account's others.

## Hosts

Update the host scripts (transfer agents and coordinator) before the worlds: older agents
refuse `d:` keys in records, bans and home requests. Never go back to such a coordinator once
someone has played without a ckey: it acknowledges the `d:` records without storing them.
