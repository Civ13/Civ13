// Which way the front of a thing people use faces (code/game/objects/furniture_use.dm).
// A single direction can stand in their place, for a thing drawn one way only.

/// No front: used from any side (stools, tables, barrels, campfires).
#define FRONT_NONE 0
/// The way it is turned.
#define FRONT_DIR -1
/// Away from the wall it hangs on, read from how far it is shifted towards that wall.
#define FRONT_WALL -2

/// How a type is touched with an empty hand: the way its front faces and the movement (core: limb_moves_furniture.dm, limb_moves_everyday.dm).
#define USED_AT(T, FRONT, ACT) T/use_front = FRONT; T/touch_act = ACT;

/// Tenths of a second somebody stays sat or stood at a toilet or a urinal, unless they walk off.
#define FIXTURE_TIME 30
