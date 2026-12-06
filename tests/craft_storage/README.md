# Crafting from nearby containers

Offline source checks and a headless probe for `code/game/objects/items/stacks/craft_storage.dm`
(what crafting reaches inside containers), the parts cabinet
(`code/modules/storage_window/parts_cabinet.dm`), the benches' "Load from storage"
and the agents' view of storage (`code/modules/agent_control/agent_storage_fetch.dm`,
`tools/agent-control/fetch.py`).

```
python3 -m unittest tests/craft_storage/test_craft_storage.py
python3 tests/ecology_spawning/run_linux.py . tests/craft_storage/probe.dm
```
