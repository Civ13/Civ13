# Hidden trapdoors

`python3 tests/hidden_trapdoors/run.py --byond-bin <BYOND bin>` compiles the
committed game sources with normal startup disabled and, on a 12x12 world of
two levels with real humans, checks `code/game/objects/structures/trapdoor_covers.dm`:

- a pelt rug over a shut trapdoor hides it (not drawn, not clickable), and it
  is still floor; walking across it doesn't reveal it;
- whoever sees it being covered knows it is there; someone out of sight doesn't;
- Look Around lists no way out through it while it is hidden;
- Search the Floor hears it hollow from beside it, not from further away, and finds it;
- from above the rug must come off first; pushed open from below, the rug
  slides off loose and the trapdoor shows again;
- a crate moved onto it hides it and holds it shut from both sides; moved off,
  it shows; a chair doesn't hide it;
- taking the rug up shows it again;
- a castle drop trapdoor under a rug drops the rug with it and shows again.

`python3 tests/hidden_trapdoors/test_sources.py` checks the hooks in the
trapdoor, castle trap, rug, mechanism, room description and agent code.

The probe needs the pinned compiler (`bash scripts/cloud_byond_setup.sh`).
