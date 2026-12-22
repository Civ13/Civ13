# Traitors (`code/modules/station_traitor/`)

Station Crew's first antagonist, built on the antagonist framework
(`code/modules/antagonists`, see `docs/framework/antagonists.md` if present).

- `/datum/antagonist/traitor`: on gain makes an uplink, forges objectives
  (two from `station_pool_objective()`, the pool the wizard also draws from,
  then escape) and writes the uplink code and this round's code phrases into the
  notes.
- Picking: `traitor_count_for(crew)` (one per six, none below four),
  `traitor_candidate(mind)` (crew, alive, not security, not the Captain),
  `traitor_pick(count)`. A round mode calls these; admins can also add the
  role from the antagonists panel.
- Steal targets: `traitor_steal_targets()` rows of path, name and an access
  word a badge must carry (the Captain's and Head of Security's badges).
- Code phrases: `traitor_codewords()`, three phrases and three answers per
  round.
- Uplink (`uplink.dm`): `/datum/uplink` (code, 20 crystals, purchases).
  `crew_message_send()` calls `traitor_uplink_try_unlock()`, so sending the code
  as a Messenger message opens the uplink on that computer (`computer.uplink`).
  The computer hooks `uplink_computer_programs/actions/data/action` add the
  Uplink program (tgui `Computer.tsx`). Items are `/datum/uplink_item`
  subtypes (id, name, desc, category, cost, paths); add one by subtyping.
- `/obj/item/weapon/id_badge/agent`: any name and job, and copies another
  badge's access when touched to it.
