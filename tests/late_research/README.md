# Late research on book-research worlds

Offline: `python3 -m unittest discover -s tests/late_research -v` checks the
source wiring: every standing node effect names a registered node, needs book
research and personal knowledge, is called from its system and is shown in
both research windows; every field work experiment names a late node and a
counted activity, a book takes each experiment once and the bench credits it
before looking for a scholar; big science slows a lone scholar without stopping
them, and rushing is off by default, late only and wired to its button; ciphers bind only
on book-research worlds and every way of taking research out of a book asks
them first.

Native: `python3 tests/late_research/run.py --byond-bin <pinned BYOND bin> --trusted`
only with authorization for the isolated native runtime (`--compile-only` does
not launch DreamDaemon). The fixture compiles the complete production source in
a temporary world with no listening port, maps or saves, replaces only client
presence, light and action waits, and runs the production procs.

None of this is in-game, client or graphical acceptance.

The extended lines (`book_only_research_nodes` in `research_node.dm`): Emergency Medicine,
Soil Science, Crop Breeding, Infantry Support Weapons and Guided Missiles exist only on
book-research worlds. The fixture checks that each follows from earlier subjects, unlocks
recipes or a standing effect, has field work, gates its recipes on personal knowledge, and
is never done, listed or assignable where book research is off.

Era bills (`docs/era-bills.md`, `code/modules/research_tree/era_bills.dm`): the fixture checks each
bill names real stacks from earlier subjects, only book-research worlds bill, a damaged saved record is
cleaned, a bill takes only what it still owes, anyone at the bench may deliver, the World War II capstones
refuse their old part, and a paid bill plus the recorded trial finishes the chapter.

Industrial bridge trials (`docs/1903-to-1943-industrial-bridge.md`): a fueled plane in the air
demonstrates Powered Flight and finishes only on an intact landing; a fueled motor vehicle with a
loaded crate counts its tiles toward the convoy trial and stops when it runs dry; experimental plane
parts make the assembled plane experimental; half a Powered Flight chapter allows the plane kit only.

Trials on the move: a solo pilot or driver at the controls may record their own flight or convoy trial as a log, with the pen anywhere on them (`demonstration_driven_by()`, `carried_writing_pen()`); anyone else needs the pen in hand.
