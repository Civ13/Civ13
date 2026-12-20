# Integrated Circuits

An **integrated circuit** is a small programmable board. Inside it you place components such as adders, comparisons and text tools, and wire them together in a node editor. The **compact remote** is a handheld button that holds one integrated circuit. Pressing it sends a signal through whatever you have wired up.

## Getting one

- Research **Digital Computing** on your faction's [tech tree](Guide_to_Research.md).
- Craft an **integrated circuit** from 4 electronics, a **compact remote**, **mechanism port**, **vehicle port** or **turret mount** from 5 electronics each, or an **IFF badge** from 2 electronics. Both are in the electronics section of the crafting menu. Electronic circuits are made from copper; see [Crafting](Guide_to_Crafting.md).

## The editor

Use an integrated circuit in your hand to open its editor. For a circuit inside a compact remote, Alt-click the remote. You must be holding it, or standing next to it while it lies on the ground.

- **Add a component:** open the component menu and drag a component onto the board. Components are made in the editor and cost nothing extra. A circuit holds up to 64 of them.
- **Wire it up:** drag from an output (on the right of a component) to an input (on the left of another). An input takes one wire, while an output can feed many inputs. Right-click a port to remove its wires.
- **Set a value:** type into an input that has no wire. Inputs with a fixed set of choices, such as an arithmetic operation, show a dropdown instead.
- **Fire by hand:** click a signal input to send it a signal straight away.
- **Mark a person or object:** click an entity input to mark the item in your other hand, or yourself if that hand is empty. Marking the same thing again clears the input.
- **Read about a component:** the (i) button on a component explains what it does and lists its ports.
- **Variables:** the variable menu makes named values of a chosen type (up to 32 per circuit). Getter nodes read a variable and setter nodes write it.
- **Rename:** you can give the circuit a display name.

Port types are colour-coded: numbers green, text orange, true/false red, signals teal, lists white, entities (people and objects) purple, choices violet and "any" blue. A wire only joins ports whose types fit. An entity wired into a text input becomes its name.

## Components

| Category | Component | What it does |
| --- | --- | --- |
| Math | Arithmetic | Add, subtract, multiply, divide, modulo, power, minimum or maximum of A and B. |
| Math | Comparison | Equal, not equal, greater or less than (or equal). Outputs true or false. |
| Math | Logic | AND, OR or XOR of two values. |
| Math | Not | The opposite of a true/false value. |
| Math | Random | A random whole number between two bounds. |
| Math | Length | The length of a piece of text or a list. |
| String | String Concat | Joins two pieces of text. |
| String | String Contains | Whether one piece of text contains another. |
| String | String Replace | Replaces every match in a piece of text. |
| String | String Split | Splits text at a separator (a comma by default) into a list. |
| String | String Case | Converts text to upper or lower case. |
| String | String to Number | Reads a number out of text. |
| List | List Add | Adds a value to the end of a list. |
| List | List Remove | Removes a value from a list. |
| List | List Concat | Joins two lists. |
| List | List Index | The value at a position in a list, counting from 1. |
| Entity | Direction | The compass direction and distance in tiles to a marked person or object up to 7 tiles away on the same level. |
| Utility | Delay | Waits 1 to 600 seconds after its trigger, then sends a signal. A new trigger restarts the wait. |

Most components work out their output as soon as an input changes.

## The compact remote

A new compact remote is empty. Use an integrated circuit on it to put the circuit inside, and the remote adds its button component to that circuit. Use a screwdriver on the remote to take the circuit out again. The button stays with the remote and goes into the next circuit you insert.

Use the remote in your hand to press it. Its button component has two outputs:

- **Signal**, sent each time it is pressed.
- **User**, whoever pressed it. Wire it into a text input to get their visible name, or into Direction to find where they are.

For example, you can wire User into a String Concat and Signal into a Delay to build a message about who pressed the button.

## The mechanism port

A mechanism port (5 electronics) is a circuit holder that works the [cord mechanisms](Guide_to_Levers_and_Mechanisms.md). Insert a circuit and Alt-click it to edit, just as with the remote. Set it on the floor and use rope on it to tie cords to doors, gates, bells and the like within seven tiles. Its component has:

- **Pull**, an input. A signal here pulls every cord tied to the port, at most once every two seconds.
- **Mode**, an input. *toggle* works the cords like a pull cord, *throw* like a lever thrown over and *throw back* like a lever thrown back.
- **Pulled**, an output. It sends a signal when the cord of a lever or pressure plate tied to the port is pulled.
- **Thrown**, an output. It is true, or false when that cord came from a lever thrown back.

## The vehicle port

A vehicle port (5 electronics) is a circuit holder for a vehicle. Insert a circuit, set the port on the floor of a vehicle and Alt-click it to edit. It reads the vehicle and works the levers set up on its [lever board](Guide_to_Tanks.md#lever-board-and-crew-buttons). It never drives or steers. Its component has:

- **Read**, an input. A signal here fills the outputs below, then **Read Done** sends a signal.
- **Target**, an input: a person or object. **Distance** gives how many tiles away it is, or nothing when it is on another level or gone.
- **Speed** (the gear it is in), **Moving**, **Engine On**, **Heading** (a compass direction), **Fuel** and **Battery** (percentages) and **Riders** (living people aboard), outputs.
- **Lever** and **Action**, inputs, and **Work**, a signal. Work acts on the lever named in Lever, at most once a second: *on* opens or switches on its parts, *off* shuts or switches them off, and *throw* works it as a hand would. **Worked** says how many parts moved.

Off a vehicle its outputs are empty and Work does nothing.

## The turret mount

A turret mount (5 electronics) lets a circuit lay and fire a gun. Insert a circuit, set the mount on the tile of a loaded [gun rest](Guide_to_Levers_and_Mechanisms.md#gun-rests) or turret and Alt-click it to edit. Pick the target with other components, for example a view sensor. Its component has:

- **Target**, an input: a person or object.
- **Codes**, an input: a list of IFF codes the gun must spare.
- **Fire**, an input. A signal here turns the gun toward Target and fires one shot. When Target is more than ten tiles away, out of sight, or carries an IFF badge set to one of the Codes, the gun holds and **Held Fire** sends a signal instead. **Fired** sends a signal after a shot.
- **Check**, an input. A signal here fills **Ammo** with the live rounds left in the gun.

An aircraft whose transponder is set to one of the Codes is spared too. The gun never fires on barracks or other protected ground.

### IFF badges

An IFF badge (2 electronics) is a small radio badge. Use it in your hand to set its code, from 1 to 999. A turret mount spares whoever carries a badge with one of its codes, even in a bag. The turret checks only the badge, not who carries it: anyone holding the badge is spared, and someone who loses it gets shot.

## Limits

- Text on a wire is cut off at 5,000 characters, and lists hold up to 500 entries.
- A circuit that feeds back into itself, for example two components triggering each other forever, **overloads**. It goes quiet for about five seconds and warns whoever is holding it.
- A wire carries a person or object only as a mark. If the thing is destroyed, the mark clears. Lists hold only numbers and text.
- Circuits are not kept when the world is saved. Note down any design you want to keep.
