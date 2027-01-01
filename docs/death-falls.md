# Varied falls: how a body goes down and how it stays

Status: built and checked headless in the real game code (`tests/death_falls/`). Not yet seen in Dream Seeker.

![Bodies after different deaths](death-falls-preview.png)

The picture is drawn by byond-devtools from what the server says the bodies look like. It is not a capture of the game's own client.

## Before and after

Before: whoever is struck down plays one fall (`limb_fall_moves()`), whatever hit them, and ends up
flat on their back with the head to the right, like everybody else.

After: the fall follows what they were doing, what hit them, from where and how hard, and the ground they
fall on. The body stays as it landed until it is moved, laid out, or gets up again.

This is not physics. The server works the fall out once, from the blow and some chance, and sends it as one
movement. Nothing is simulated afterwards.

## What decides a fall

Most people who die are down before they are dead: a wound knocks them out, and they die lying. So the fall
belongs to being struck down, and death keeps the pose. Someone who drops dead on their feet falls the same way.

| What | Where it comes from | What it does |
| --- | --- | --- |
| Direction of the blow | A bullet's flight, the attacker's side, a thrown thing's flight, a vehicle's way, the blast's source turf | Which way the body goes |
| Kind of blow | Bullet, blade, blunt, fist, thrown thing, blast, vehicle, fire, a drop, or none | Which falls can be picked |
| Force | Damage, scaled for each kind | How far, how fast, whether they leave the ground |
| Where it hit | The struck body part | Head: it snaps back. Leg: that leg gives way. Arm: the body spins. Belly: it folds |
| What they were doing | Standing, walking, running, sprinting, sneaking, prone, sitting, aiming or working | Momentum is added to the blow; whoever crouches or sits has less far to go |
| Which way they faced | `dir` | On the back or on the face |
| Ground | `terrain_heights()` around them, and walls beside them | See "Ground" |
| Chance | Rolled once | Every joint, the angle of the body and the time vary a little |

No blow in the last 3 seconds (hunger, poison, bleeding out, sickness) means a collapse: the knees go and the body
sinks where it stands.

### The falls

| Fall | When |
| --- | --- |
| Thrown back | Struck from the front, hard: off the heels, arms trailing, onto the back |
| Pitched forward | Struck from behind, or running: onto the face, arms ahead or under the body |
| Spun | An arm or a shoulder struck from the side: half a turn on the way down |
| Folded | The belly: over the wound, onto the side, knees drawn up |
| Leg gone | A leg or foot: down on that side, the other leg out |
| Dropped | The head: everything lets go at once, straight down |
| Crumpled | No blow, or a weak one: knees, then hip, then shoulder |
| Tumbled | Sprinting or on a steep slope: over a shoulder, further along |
| Blown off the feet | A blast: up and away from its source, limbs loose, a bounce |
| Slumped | A wall behind them: down along it. Somebody who sat against one stays sitting; with nothing behind them they sink over, and a hard blow throws them like anybody else |

### Explosions

`/process/explosion` knows its source turf but tells the things it hits only a severity. It will note the source
on each person before their `ex_act()`, for the plain and for the recursive blast. Someone on the source turf
itself is thrown a random way. Damage does not change, and nobody is moved to another tile by this: the
flight is drawn inside the tile and the ones beside it. Whoever is blown to pieces has no body to pose.

### Ground

- Heights are read from the tiles around the body, so this works on every map that names a height file, Gaia
  among them, and costs nothing on flat ones. Floors and roads are level (`terrain_smoothed()`).
- The slope adds to the direction of the fall, so people tend to go down the hill, and a hard fall slides further that way.
- At rest the body turns to lie along the hillside, and arms and legs on the lower side hang further down.
- A wall or another solid thing in the way stops the body there, and it ends up slumped against it.

## Staying as it landed

Moving limbs are separate objects, about 14 for each person, which is too much for a field full of bodies.
So when the fall is over the pose is drawn onto the body itself as still overlays, one for each piece of the
outfit, and the moving pieces are deleted. Nothing is left that runs, waits or is animated, and every view that shows
the body's own picture (turned, tilted, examine) shows the pose.

- The pose is short text on the body (`fall_rest`), so a saved world keeps it.
- Taking clothes off or a new wound draws the pose again from the new outfit.
- It ends when the body is buckled to a bed or anything else, gets into water, starts to crawl or stands up. Dragging keeps it.
- The overlays come from an icon with only the side the body lies on, so they stay together on a map somebody has turned.
- Nobody near: no movement is played, and the body only gets its angle and side. Arms and legs are drawn when something next changes on it.
- What can't be one still picture, such as flames, leaves the body straight but still turned the way it fell.
- Server setting: on by default. `DEATH_FALLS 0` brings back the one old fall.

## Where the code goes

| Part | Repository | File |
| --- | --- | --- |
| Choosing a fall and writing its poses, from plain numbers | civ13-core | `core/modules/limbs/limb_falls.dm` |
| Drawing a pose as still overlays | civ13-core | `core/modules/limbs/limb_lay.dm` |
| Noting the last blow | Civ13 | `code/game/mob/living/carbon/human/death_blow.dm`, called where damage lands |
| Reading motion, ground and walls, and playing the fall | Civ13 | `code/game/mob/living/carbon/human/death_falls.dm` |
| Source turf of a blast | Civ13 | `code/processes/explosion.dm` |

The core part names nothing of Civ13, so PS13 can use it later.

## Cost

Measured headless on 516.1690 with everybody shot at once, dressed in one outfit:

| | One old fall, 50 bodies | Own falls, 50 bodies | Own falls, 200 bodies |
| --- | --- | --- | --- |
| Server time for each body, once | about 2 ms | about 4 ms | about 4 ms |
| Moving pieces left after the fall | 0 | 0 | 0 |
| Overlays on each body at rest | 6 | 12 | 12 |
| Server load at rest | 0.5% | 0.5% | 0.6% |

A new outfit is also cut once, about 50 ms spread over several ticks, as it is for walking. 200 deaths within one or two
seconds fill the server's ticks for that long. What it costs a player's own computer has not been measured.

## Limits

- The figure is flat with no wrist or ankle, seen from the front, the back or the side. A fall straight up or down the
  screen is drawn as a diagonal, or it would look like someone standing.
- On a map a player has turned, a body lies the same way on their screen as on everybody's, as bodies do today.
- Animals and Outbreak's dead keep their own falls.
