# Faction HUD verification

Run the native fixture with the pinned Linux BYOND and `strace`.

    python3 -B tests/faction_hud/run.py --byond-bin "$BYOND_BIN" --output /new/evidence/directory

The fixture runs the production selector and publisher with native BYOND
images and visibility. A counted list replaces the client transport. It
checks the first refresh, faction changes, invisibility, alternate viewpoints,
level changes, and the loss or restoration of viewer eligibility. It then
counts attempted image-list writes across 100 unchanged refreshes for a viewer
among 30 nearby characters. An unrelated image from the same sprite sheet
stays in the list.

Pass `--source-root` to compare a baseline source snapshot. The counts cover
attempted server-side image-list writes. The fixture has no connected client
and does not measure network traffic, server tick cost, or FPS.
