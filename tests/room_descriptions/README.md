# Room descriptions verification

`python3 -B tests/room_descriptions/test_sources.py` checks the source contracts
(walk-in lookup, Flavor chat type, lazy globals, exits from real doors, who may
describe, region texts).

`python3 -B tests/room_descriptions/run.py --byond-bin "$BYOND_BIN"` uses the
pinned Linux compiler and two socket-confined DreamDaemons (needs `strace`).
The first builds a walled, roofed saloon with a door, describes it (name,
description, details, renamed exit), checks rooms, refusals, the Look Around
panel, the walk-in chat line and region texts, and saves the description with
the production serializer. The second rebuilds the same walls, loads the save
and checks every field, the walk-in index, authorship and clearing.

The first launch also runs the renovation case: a described storeroom shares the
saloon's north wall; knocking the wall down joins the rooms, walk-in text and Look
Around both read the two descriptions, editing waits until one is kept, an edit
from a window opened before the change is cancelled, a stranger cannot pick, the
builder keeps one, and building the wall back separates the rooms again.

The chat side is covered by `tests/chat/chat-filter.browser.test.js` (Flavor tab).
No live client was used.
