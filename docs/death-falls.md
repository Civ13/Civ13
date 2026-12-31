# Varied falls: how a body goes down and how it stays

Status: plan. Each stage below gets its own mark when it is built.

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
| Slumped | Sitting, or a wall behind them: down along it |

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
- It ends when the body is lifted, buckled, put in a box or a grave, laid out, or stands up. Dragging keeps it.
- Nobody near: no movement is played, and the body only gets its angle and side.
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

## Stages

1. Note the last blow, blasts included.
2. Choose and play the fall.
3. Keep the pose, and fit it to slopes and walls.
4. Measure 1, 50 and 200 bodies, on the server and in a client, and show pictures of varied deaths, one on a slope and one from a blast.
5. Player guide in `wiki/`.

## Limits

- The figure is flat with no wrist or ankle, seen from the front, the back or the side. A fall straight up or down the
  screen is drawn as a diagonal, or it would look like someone standing.
- On a map a player has turned, a body lies the same way on their screen as on everybody's, as bodies do today.
- Animals and Outbreak's dead keep their own falls.
