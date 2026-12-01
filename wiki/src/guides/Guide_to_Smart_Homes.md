# Guide to Smart Homes

A **smart hub** is a cabled speaker box from the 2026 age that listens for its name and runs the lights, plugs, locks and sensors paired to it. On a space station the **station steward** does the same job and also watches the air in every module. This guide is for anyone setting up a modern house, base or station.

```admonish info
Smart homes belong to the 2026 age in [Civilizations & Nomads](../gamemodes/Civilizations_and_Nomads.md) worlds. Earlier ages keep plain lamps and locks.
```

## Getting started

1. Research **Smart Home** on your faction's [tech tree](Guide_to_Research.md). It comes after Consumer Electronics.
2. Craft a **smart hub** from electronics (electronics section of the crafting menu) and set it down.
3. Lay power cable next to it and drag the cable onto the hub to connect it. It needs power like any other machine; see [Power & Batteries](Guide_to_Power.md).
4. Click the hub and choose **Claim this hub**. You are now its owner.
5. Choose **Pair device** and pick a light, lock or machine on the same cable network within 12 tiles. Give it a short name such as "kitchen light" or "front door".
6. Stand within a few tiles and say the hub's name, then a command: `Hub, kitchen light off`.

| Device | Electronics | What it does |
| --- | --- | --- |
| smart hub | 6 | Hears its name and runs up to 24 paired devices |
| smart speaker | 2 | Carries the hub's hearing to another room on the same cable |
| smart lock | 2 | Fit it to a plain door; residents open it by hand, others cannot |
| motion sensor | 2 | Notices anyone moving within 3 tiles, even in the dark |
| doorbell camera | 2 | A bell push; the hub says who is at the door |
| smart thermostat | 2 | Reads the temperature for the heating |
| smart heater | 3 | Warms anyone within 2 tiles while it has power |
| station steward | 8 | A station console version of the hub |

Every device is cabled the same way: drag an adjacent laid cable onto it. Paired lights, plugs and heaters switched off by the hub draw no power. If the power goes, the hub falls silent, smart locks stay as they were and everything works by hand again.

## Who can use it

- **Owner**: whoever claimed the hub. Pairs and names devices, renames the hub and adds residents.
- **Residents**: people the owner added (they must be in sight of the hub), or the owner's whole faction if **Share with my faction** is on. They can switch, lock, read and set routines.
- **Guests**: everyone else. They can ask questions and hear the time and a short status, nothing more.

Smart locks are as strong as a keypad lock. Raiders can still break the door, or cut the cable or the power.

## Commands

Say the hub's name first (`Hub,` or `Hey hub,`). The owner can rename it with **Rename hub**.

| Say | What happens |
| --- | --- |
| `status`, `devices`, `help` | A short report, the device list, or the command list |
| `lights on`, `kitchen light off`, `toggle radio` | Switch lights and plugs |
| `lock front door`, `unlock front door`, `lock up` | Smart locks (residents only) |
| `timer 5 minutes`, `timers`, `cancel timers` | Up to 4 timers of up to an hour |
| `arm alarm`, `disarm alarm` | Alarm on or off |
| `heating 20`, `heating off`, `warm the bedroom`, `temperature` | Heating and readings |
| `what's in the fridge`, `do the plants need water`, `who's at the door`, `factory status` | Readings from a paired fridge, hydroponics trays, doorbell camera or factory monitor |
| `routines`, `forget routine 2` | List or remove routines |

A **smartphone** can run the same hub through its Smart Home app and its **Smart Hub App** action, and answers on the screen instead of out loud. See [Computers](Guide_to_Computers.md).

## Sensors and the alarm

Pair a motion sensor or doorbell camera like any other device. When the alarm is armed and someone who is not a resident moves past a sensor or opens a smart door, the hub sounds a siren and buzzes the smartphones of the owner and residents who are carrying one nearby.

Ringing a doorbell camera makes the hub say who is standing there (or "Someone" if their face is hidden) and buzzes the residents' phones.

## Heating

Pair at least one **smart thermostat** and one heater (a **smart heater**, or a habitat heater on a station). Then say `heating 20`. The hub switches the heaters on below 20 C and off again at 22 C, and waits a minute between switches. `heating off` stops it. A smart heater also works on its own: click it to switch it on or off.

## Routines

Routines run by themselves. A hub keeps up to 8.

- **Time of day**: `at dusk porch light on`, `at dawn lights off`, `at night lock up`. The times are dawn, morning, noon, afternoon, dusk and night.
- **Sensors**: `when hall sensor sees someone at night call me`, `when hall sensor sees someone lights on`.
- **Doors**: `when front door opens kitchen light on` (a paired smart lock door).
- **Doorbell**: `when porch camera rings radio on`.

"call me" (or "alert me") buzzes the residents' phones. A routine can switch things on or off, lock doors, arm the alarm or set the heating. It can never unlock a door, toggle a device or disarm the alarm.

## Asking questions

Anything the hub does not recognise goes to the same helper as **Ask for help**, so `Hub, how do I make bronze?` works. The hub says "Let me think." and answers out loud. For a resident it can also do one simple thing when asked in plain words, such as switching a light, setting a timer or setting the heating. It never opens or unlocks doors, hatches or airlocks, and never touches life support, docking or thrusters. When the helper is unavailable the hub says so and suggests the commands that match your words.

## Station steward

On a space station, build a **station steward** inside a habitat module and cable it like a hub. It watches every module joined to its own through hatches, including the decks above and below through node deck hatches. Devices, speakers and battery banks on another deck reach it when a cable riser joins their grid to its own.

- It announces low oxygen, high CO2, low pressure, hull breaches, flooding and batteries running low, through the console and every smart speaker on its cable, and buzzes the crew's phones. It says so again when every module is safe.
- Say `steward, air status`, `modules`, `life support`, `how long on batteries`, `docking status` or `altitude`.
- `seal module 2` or `seal all` closes open hatches. The steward never opens a hatch by voice.
- Life support machines pair like plugs, so `steward, scrubber off` works for the crew.
- At the console, the crew can **open a module's hatches**, **bar or unbar a docking port from inside**, choose **who may dock**, **fire a reboost thruster** and **steer a module pod** within 12 tiles on its RCS thrusters. Each needs a button press at the console; voice and routines cannot do these.

See [Space Stations](Guide_to_Space_Stations.md) for building the modules themselves.

## Tips

- One hub covers a house: put smart speakers in the far rooms instead of more hubs.
- Name devices by room ("bedroom heater"), so `warm the bedroom` and `bedroom lights off` find them.
- A factory monitor pairs by being within 12 tiles of the hub; it needs no cable.
- Keep a battery bank on the hub's cable so the alarm and locks keep working through an outage.

## See also

- [Computers](Guide_to_Computers.md)
- [Power & Batteries](Guide_to_Power.md)
- [Research](Guide_to_Research.md)
