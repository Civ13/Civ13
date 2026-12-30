# Karma window probe

`window_probe.dm` checks the server side of the People you remember window on
the pinned BYOND: the name and portrait saved with a memory, who can be
remembered with a covered face, the list the window receives, the change, note
and forget buttons, and one account's characters staying apart in the list.

    python3 tests/ecology_spawning/run_linux.py . tests/karma/window_probe.dm 300

It writes `karma_window.json` (real portraits from the probe's bodies) and
`karma_window_empty.json` into the evidence folder for window previews. The
ledger, the giving rules and the coordinator's files are covered by
`tests/transfer_storage/test_karma.py`; the screen by
`tgui/src/interfaces/PeopleRemembered.test.tsx`.
