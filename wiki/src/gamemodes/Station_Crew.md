# Station Crew

Station Crew is a round on a space station. You join a department, your department's head gives you a post, and the crew keeps the station running until the escape shuttle takes everyone home. Someone is always working against the station. Pick it in the **PvE** map vote.

## Joining

Pick a department job in the lobby. Each department has one head and a crew job:

| Department | Head | Posts the head hands out |
| --- | --- | --- |
| Command | Captain | Bridge Officer, Traffic Controller |
| Service | Head of Personnel | Bartender, Cook, Botanist, Janitor, Curator, Chaplain, Lawyer, Clown, Mime |
| Security | Head of Security | Security Officer, Warden, Detective |
| Engineering | Chief Engineer | Station Engineer, Reactor Operator, Atmospheric Technician |
| Medical | Chief Medical Officer | Medical Doctor, Paramedic, Chemist, Virologist, Coroner |
| Science | Research Director | Scientist, Roboticist, Xenobiologist |
| Supply | Quartermaster | Cargo Technician, Salvage Technician, Shaft Miner |

You arrive aboard the station shuttle with your department's clothes, an ID badge and a headset. If it is still out at its holding point, wait: in normal service it flies in within two minutes and docks at the Escape Shuttle Dock on Deck 3. Once it docks the hatches open for three minutes, so step off onto the station before it flies out again. While the escape shuttle is called, the station shuttle waits and flies in with the escape run instead.

## Finding your way

| Deck | What is there | Its halls |
| --- | --- | --- |
| 1 | The reactor, power, life support and engineering in the north, supply in the south, the cargo dock in the west | Bare plating and concrete |
| 2 | Security in the west, medical in the south, science in the east, the bar and kitchen in the middle | White marble and tile |
| 3 | The bridge in the middle, crew cabins in the north, recreation in the south, the station shuttle in the east | Wood and carpet |

The lines along a hall's walls show whose rooms are behind them: red for security, pale blue for medical, purple for science, yellow for engineering and brown for supply. On Deck 1 red marks the rooms that handle reactor fuel.

Turbolifts (TL on the maps below) and stairs (ST) join the decks at both sides of the middle block. Jefferies tubes (JT) are ladders between the decks and the maintenance levels that lie between them. Green squares are airlocks. Many rooms of one department also open into each other, so staff can go between them without using the hall.

**Deck 1**

![Map of Deck 1: engineering in the north, the reactor in the middle, supply in the south and west](../images/station_crew/deck_1.webp)

**Deck 2**

![Map of Deck 2: security in the west, the bar and kitchen in the middle, science in the east, medical in the south](../images/station_crew/deck_2.webp)

**Deck 3**

![Map of Deck 3: crew cabins in the north, the bridge in the middle, recreation in the south, the station shuttle in the east](../images/station_crew/deck_3.webp)

## Posts and tasks

Your head gives you a post and tasks from a department console. To say which posts you would like, open **Character Setup** and pick them on the **Crew posts** tab, best first, for as many departments as you want. Your choices are kept for later shifts, and you can change them while you wait for a post. Your head sees them on the console.

If nobody gives you a post within six minutes, the duty roster does: your best choice that nobody aboard holds, or else your first choice. Without a choice you get a post that is still free. When a head is missing, the Head of Personnel stands in, then the Captain. A head can do every job in their department.

Alarms put tasks on the Engineering board as well: a room with bad air, a reactor that runs too hot or has drained, a power surge. An air or reactor task goes away when the fault is over. Mark the surge task done once the power is back. While Engineering, Medical or Security has no crew aboard, a stand-in assistant covers its console when an alarm posts or wounded crew arrive, and steps aside as soon as a player joins that department.

## ID badges and doors

Doors with a card reader open for badges that carry the right access. Your badge gets your department's access, and heads get more. When your post changes, your badge is rewritten. The Head of Personnel and the Captain can write badges for anyone at an ID console; other heads write badges for their own department.

Your badge is also how people know you. While you wear it in the ID slot, everyone sees the name and job on it, hears that name when you speak or use a headset, and finds it on orders and records you make at a console. That holds with your face covered, and it holds when the badge is somebody else's, so check a badge against the crew manifest or the face if something seems off.

Without a badge in that slot, only people who know your face see your name. Others see what you look like, such as "young brown-haired man in a jumpsuit". You learn a face by looking at someone, or talking with them, while their badge and face both show. Someone with no badge and a covered face is a stranger to almost everyone, though a voice you know still gives them away.

## Headsets and computers

- Start a message with **;** to talk to the whole crew.
- Start it with **:** and a department's key to talk on that department's channel: **c** Command, **v** Service, **s** Security, **e** Engineering, **m** Medical, **n** Science, **u** Supply. You can only use your own department's channel. Heads also hear and use Command's channel, and the Captain uses every channel.
- Every crew computer runs **Crew Manifest** (every department, its head and its crew) and **Messenger** (short messages to anyone in the crew; the person you write to hears a beep). There are working computers in offices and work rooms on every deck.

## Air

The station is a set of sealed rooms in open space. Each room keeps its own air. A hole to space vents the room it opens, and fire doors shut on their own when a room's pressure drops too low. Use an airlock's panel to cycle it before you go outside, and wear a pressure suit.

Every room and hall has an **air alarm** on its wall. Click it to read the pressure and temperature and whether the room is losing air. It sounds and flashes red when the pressure gets dangerous or the air can no longer be breathed, and Engineering hears on its channel which room it is. It goes quiet once the room is sealed and its air is good again. An airlock that is being pumped out does not set it off.

The **room status boards** list the rooms that are losing air, short of air or freezing, with their pressure or temperature. A board shows up to twelve rooms and counts the rest. A space without a name of its own is listed by the nearest room. You can find the boards in Engineering and on the Bridge.

## Power

The station makes its own power on Deck 1. The reactor stands in a glazed cell in the middle of the Reactor Hall, and you can look in on it from the walks on either side.

- At the start of a shift the solar arrays and the battery bank in Power Storage carry the station. The batteries last about 20 minutes, so start the reactor before then.
- To start it, press **Fill core** on the reactor and draw its control rods. Steam from its generators turns the three turbines in the Turbine Hall, which give up to 600 kW together.
- The **reactor consoles** in the Reactor Control Room show the reactor's gauges and work the same controls from there.
- The **grid consoles** show how much power the grid they are wired to can supply and how much is in use. If the grid is cut in two, each console shows only its own side.
- Once the turbines run, click each battery until it is set to charge.
- The Electrical Substation steps the power up and sends it along the cables in the maintenance levels. Risers take it to a **distribution panel** on the wall of each room, which feeds the machines within five tiles that it can see.
- When power runs short, life support is the last thing to be cut.
- If a room goes dark, look for a burnt cable in the maintenance level above or below it. Cables under the deck floors are hidden: use wirecutters' **Trace hidden runs** to see them.
- Auxiliary Power on Deck 1 and the backup battery rooms in the maintenance levels start switched off. Switch on a room's batteries, inverter and transformer to feed the station from it.

## Departments at work

- **Engineering** runs the thorium reactor that powers the station. The [thorium reactor guide](../guides/Guide_to_Thorium_Reactors.md) explains its gauges and what to do when something goes wrong.
- **Supply** orders crates for the station's budget at the cargo console. A freighter brings them to the cargo pads, and goods left on the pads are sold.
- **Science** earns research points by analysing samples. Points unlock better cargo crates.
- **Security** keeps records at the security records console, holds prisoners with brig cell timers (one to thirty minutes), three cells in the Brig and four in the Prison Wing, watches the station's cameras from the camera console and carries stun batons.

## Alert levels

| Level | Meaning | Who sets it |
| --- | --- | --- |
| Green | All clear. Work as normal. | Any head |
| Blue | A known threat is aboard. Security may search people and rooms. | Any head |
| Red | An emergency. Stay in your department unless told otherwise; security may use force. | The Captain |

## Station goal and hazards

Each shift starts with a station goal, announced to everyone and scored in the end of shift report. It is one of:

- ship a number of semiconductor or gem crystals home on the freighter (each pays extra),
- reach research tier 2,
- end the shift with 6,000 credits in the budget.

Every eight to fifteen minutes something goes wrong:

| Hazard | Warning | What to do |
| --- | --- | --- |
| Debris | One minute, naming the deck | Suit up and keep out of the outer rooms. Point defences may shoot it down. On Deck 1 a hit leaves a girder in the hull: plate it back into a wall. On the upper decks it knocks the wall out: build a new one. |
| Power surge | None | A few cable runs burn through and breakers trip. Engineering rewires the cables and resets the breakers. |
| Radiation storm | One minute | Go down into a maintenance level, which is shielded, or wear a pressure suit, until the storm passes three minutes later. |

## Space traffic control

The **traffic control console** in Space Traffic Control on Deck 3 shows the station shuttle from her transponder: where she is, what her autopilot is doing and when she is due. It also shows a cargo freighter on its way.

- Bridge staff can hold the shuttle outside the station. If she is already flying in, she turns back to her holding point. She can't be held while she is docked.
- Clearing her brings her straight in if she is due. A hold ends by itself after five minutes, so new crew aboard are never left out there.
- The escape shuttle is never held.
- The **approach beacon** in the Escape Shuttle Dock guides her autopilot in. If it is switched off or destroyed, she still comes in, but three times slower.
- Anyone in her path is shoved ahead of her, or crushed if there is no room. If something built blocks her lane, she waits 20 seconds and then swings around it.

## The end of the shift

The shift ends when the escape shuttle leaves.

- Heads call or recall the shuttle at the **communications console**. The Captain can also make announcements there.
- The shuttle arrives ten minutes after it is called, or five on red alert. A head can recall it until it is halfway here.
- An hour into the shift the crew votes on calling the shuttle. At ninety minutes Central Command sends it, and that shuttle can't be recalled.
- Until then the station shuttle comes and goes: it docks for three minutes, then is away for two. Once the escape shuttle is called, the station shuttle stops running and comes back as the escape shuttle.
- The escape shuttle docks at the Escape Shuttle Dock on Deck 3 and opens its hatches. It leaves three minutes later. Everyone alive aboard escapes, except anyone who joined after it docked.

After it leaves, everyone sees the end of shift report: who escaped, who was left behind, who died, and how the traitors, raiders or wizard did.

## Threats

A few minutes into the shift, someone starts working against the station: traitors among the crew, raiders in a boat of their own, or a wizard. [Threats to the Station](Station_Crew_Threats.md) covers how to play each one and how the crew can stop them. The Captain holds an **arming key** that raiders are after, so guard it.
