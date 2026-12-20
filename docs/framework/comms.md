# Crew comms

Round maps with a crew roster (`code/modules/crew_round/crew_roster.dm`) get
radio channels and two computer programs.

## Radio channels (`code/modules/crew_round/crew_comms.dm`)

- Joining the roster issues a crew headset (`/obj/item/weapon/radio/walkietalkie/headset/crew`)
  on the common channel `Crew`. It also hears its department's channel; heads
  also hear the command channel (the department with `top_authority`), and the
  top department's head hears every channel.
- `;message` talks on the common channel. `:<key> message` talks on a
  department's channel through a worn crew headset that carries it. A
  department opts in with `radio_key` (Station Crew: `c` Command, `v` Service,
  `s` Security, `e` Engineering, `m` Medical, `n` Science, `u` Supply).
- Channels are named frequencies, so the band rules in `radio_bands.dm` do not
  cut them short; jammers still apply. Receiving goes through
  `radio_crew_channel_matches()` in both `check_freq` procs.
- Join, assign, unassign and transfer call `crew_issue_headset()` /
  `crew_comms_refresh()`, which rewrite every headset the member owns wherever
  it lies (`world_crew_headsets()`).

## Computer programs (`code/modules/crew_round/crew_programs.dm`)

While a roster runs, every modular computer adds `manifest` (Crew Manifest)
and `messenger` (Messenger). The roster keeps the last 200 messages; the
messenger shows the user's latest 20 and beeps at the recipient. Hooks live in
`computer_ui.dm` (`installed_programs`, `ui_data`, `ui_actions`,
`ui_action_fields`, `computer_action`); the screens are in
`tgui/src/interfaces/Computer.tsx`.

Probe: `tests/crew_comms` (controls `deaf`, `no-refresh`, `no-delivery`).
