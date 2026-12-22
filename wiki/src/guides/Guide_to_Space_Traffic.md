# Space Traffic

Once a station has more than one ship calling, somebody has to know who is out there and who docks where. This guide covers transponders, radar and traffic control in orbit, docking beacons, and the autopilot that flies a [spacecraft](Guide_to_Space_Stations.md#spacecraft) in and out of a port by itself.

```admonish info
All of this is for [space stations](Guide_to_Space_Stations.md) in orbit, in [Civilizations & Nomads](../gamemodes/Civilizations_and_Nomads.md). The radar station, the transponder and the control tower console are the same ones that serve [aircraft](Guide_to_Aircraft.md#radar) on land.
```

## What you need

| Item | Cost | Research |
| --- | --- | --- |
| Radar station | 25 steel | Powered Flight |
| Aircraft transponder | 3 electronics | Aviation & Rocketry |
| Control tower console | 12 electronics | Aviation & Rocketry |
| Docking port (from 2013) | 30 steel | Orbital Flight |
| Docking beacon (from 2013) | 8 electronics, 2 copper, 1 glass and a wrench | Orbital Flight |

The radar station (40 power), the console (20 power) and the docking beacon each stand on a powered cable.

## Transponders

Use an **aircraft transponder** on an orbital helm or a module pod to fit it. It switches on at once. A screwdriver takes it out again.

- **On:** radar, traffic control and other craft with a transponder see your name, what you fly, your range and how fast you close. The console also sees which port you are bound for.
- **Off, or none fitted:** you are a bare blip. Radar still shows where you are and how fast you close, but not who you are, and traffic control cannot call you.

Switch it on the [TRAFFIC page](#the-traffic-page), or with **Transponder on** and **Transponder off** at the helm.

## Radar

A **radar station** on your station sees **160 tiles** each way, which takes in the space around it and the ships crossing between stations. It sweeps every five seconds and pings when something new comes into range. The scope lists each craft with its range in metres, its bearing and its closing speed, and draws drifting rocks and satellites too. A tile is a metre.

## Docking beacons

A **docking beacon** guides ships to one docking port. Set it up within **four tiles** of the port, on the same deck, and wire it to a powered cable. Examine it to see which port it serves. Its lamp is lit while it has power.

The beacon marks a corridor **24 tiles** long, straight out from the port. In the [docking view](Guide_to_Space_Stations.md#spacecraft) you then see:

- **the corridor**, drawn out from the port;
- **the needle** at the bottom: how far the centre line lies to your left or right. Fly toward the needle until it stands in the middle;
- **the closing gauge**: your closing speed, with a mark at the most that is safe where you are;
- **OFF CORRIDOR** or **TOO FAST** when you are outside the corridor or over the mark.

| Distance from the port | Safe closing speed |
| --- | --- |
| More than 10 m | 2 m/s |
| 3 to 10 m | 1 m/s |
| 3 m or less | 0.5 m/s |

Press **F** or the pace button to change your thrusters between **full** (2 m/s), **slow** (1 m/s) and **creep** (0.5 m/s).

![The docking view: a ship on the centre line of a docking corridor, with the needle in the middle and the closing gauge at its safe speed](../images/civ13-space-docking-view.png)

## Letting the autopilot dock her

With a lit docking beacon at the port, a ship can dock by herself. Press **AUTODOCK** in the docking view (**P**), on the DOCK or TRAFFIC page (**A**), or choose **Fly and dock** at the helm.

1. She finds her way round to the corridor and lines up on it.
2. She comes in along the centre line and slows down as she gets near.
3. She hard docks.

Used while she is docked, the same button undocks her and flies her out along the corridor. Shut both hatches of the collar first. **Fly and dock** at the helm can also send her to another station on the chart: she undocks, crosses, and docks there if a port with a lit beacon will take her.

She breaks off and backs out when:

- the port is taken, does not welcome your party, or its beacon goes dark;
- something is in the corridor ahead of her;
- she closes faster than the corridor allows;
- traffic control waves her off.

Any order you give at the helm or in the docking view, other than the thrusters' pace, takes her back at once, and so does **Take control**. She burns a unit of propellant a tile, the same as by hand. Module pods have no autopilot.

## Traffic control

A **control tower console** on your station becomes its traffic control. It shows what your station's running radar stations see, your docking ports with their short names (**E1** is the first port facing east), the corridors of the lit beacons, and rocks and satellites. A port is green when it is free, amber when it is taken or given to a craft, and grey without a lit beacon; the line **Docking ports** under the picture says the same in words.

Click a craft that has a transponder, pick a port where the call needs one, and press a call:

| Call | What it does |
| --- | --- |
| **Use this port** | Gives the craft that port. No other craft can be given it. |
| **Cleared to dock** | Clears her in to the port you gave her, or the one you picked. |
| **Hold** | Asks her to stop where she is. |
| **Wave off** | Tells her to break off, and frees her port. |
| **Slow down** | Asks her to come in slower. |
| **Cleared to depart** | Clears her to undock and leave, and frees her port. |
| **Say intentions** | Asks what she wants. |
| **Keep clear** | Tells her to stay away from the station. |

Everyone aboard hears the call. A ship on her autopilot at your station, or bound for it, obeys: she holds for up to five minutes, breaks off, or goes in to the port you gave her. A pilot flying by hand decides for themselves. Their answer shows beside the craft on your picture. Giving a port to one craft does not lock it: who may dock is set at the [docking port](Guide_to_Space_Stations.md#visiting-other-stations-from-2013) itself.

![The traffic console: a station with its docking port and corridor, a freighter coming in and a ship holding](../images/civ13-space-traffic-console.png)

## The TRAFFIC page

At a helm you have worked, or clamped to a pod, open the [context display](Guide_to_HUD.md#the-context-display) and pick **TRAFFIC**. North is up and you are in the middle, with 60 metres in view, or 160 while a ship crosses between stations.

- **Diamonds** are craft whose transponder answers yours. **Rings** are craft without one, within 30 metres or seen by a radar station that has you in range too. Without a transponder of your own, every craft is a ring.
- **Rocks, satellites, modules and corridors** are drawn as well. During a crossing you also see asteroid fields and storms.
- **CONVERGING** means something is on a path that meets yours within 30 seconds, and **COLLISION** within 10. The line on each craft shows where it will be in five seconds.
- **The last call** from traffic control stays on the page. Answer it with **WILCO** (you will do it), **UNABLE** or **SAY AGAIN**. **REQ DOCK** and **REQ LEAVE** ask the controller for a port or for leave to go.

![The TRAFFIC page: the ship in the middle, a freighter coming in along the corridor, a pod, and a call from traffic control with its answer keys](../images/civ13-space-traffic-page.png)

## Freighters

When cargo from a [cargo freighter](Guide_to_Space_Stations.md#cargo-freighter-from-2013) reaches a station that has a free docking port on its main deck, and somebody is near the port, the freighter flies in, docks, passes her crate in through the hatch and leaves again after about 20 seconds. She answers traffic control by herself. Without a lit beacon at the port she comes in slowly.

She waits for people and things in her way. After four minutes she turns back and drops the crate beside your station's return hatch, where cargo also lands when no port is free.

## Tips

- Put the docking beacon on the airlock module's own deck, against a wall, so it is not in anyone's way to the hatch.
- One beacon serves one port. A station with two ports needs two.
- Keep trusses, parked pods and modules out of the 24 tiles in front of a port, or ships have to join the centre line closer in.
- Give waiting ships a **Hold** rather than **Keep clear** when you want them back: a held ship goes on when you clear her to dock.

## See also

- [Space Stations](Guide_to_Space_Stations.md)
- [Aircraft](Guide_to_Aircraft.md#control-tower)
- [HUD](Guide_to_HUD.md)
