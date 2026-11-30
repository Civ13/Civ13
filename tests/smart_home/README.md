# Smart hub regression

Run `python3 tests/smart_home/run.py --byond-bin <pinned-bin>` on Linux or
Windows; it checks the compiler against `tools/byond/version.json`.
The runner compiles production sources without ordinary startup or maps,
rejects listening ports and uses unique temporary save storage. A test actor
supplies an identity in place of a connected client's ckey.

Checks cover the Smart Home research node and recipe gates, cable-network
pairing (another network is refused), owner/resident/guest rights and faction
sharing, the wake name, fixed commands for lights, plugs, smart locks, status,
device lists, time and timers, the reply rate limit, a satellite speaker, the
smart lock's resident hand unlock and power-loss behaviour, and a native save
and reload of hub settings, pairings, lock state and a running timer.

Phase 2 checks cover the motion sensor, doorbell camera, thermostat, smart
heater, fridge, hydroponics and factory monitor readings and their rights,
heating control with its one-minute hold, the alarm, time-of-day, sensor, door
and doorbell routines (including the refusal to unlock, toggle or disarm), and
that routines, the alarm and the heating setpoint survive a save while what a
sensor last saw and the last noticed time of day do not. They do
not cover graphical acceptance or live speech through a real client.

Phase 3 checks cover the offline reply (one line naming the fixed commands
that match the question), the context a hub sends (devices and actions for
residents only), and the one model action: a resident's light switch, timer
and heating run, while doors, life support, unknown actions and a guest's
question change nothing, and model text is escaped before it is spoken. The
bridge side (prompt, ACTION line parsing and refusals) is covered by
`tests/player_help/test_smart_hub_assistant.py`.

Phase 4 and 5 checks build two docked habitat modules on a second level and
cover the station steward: finding the modules joined through hatches, the
air, module, life support, battery and docking reports and their rights, a
life support machine paired like a plug (which the model still cannot switch),
warnings for low oxygen and a hull breach that are announced once and cleared,
sealing a module or the whole station by voice and opening hatches only from
the console, the refusals that keep docking, thrusters and hatch opening off
voice, and the steward surviving a save with its warnings forgotten.
