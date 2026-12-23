// The 2.5D view (code/modules/free_view/tilt.dm).

/// Pixels from one storey's floor to the next on a tilted screen: two tiles, so a picture 64 pixels tall stays under the floor above.
#define TILT_STOREY 64
/// Of a tile's depth, how much is left on a tilted screen.
#define TILT_SQUASH 0.625
#define TILT_ROW 0.01 // layers from one row of tiles to the next
#define TILT_LEVEL 0.0015 // from one storey of a tile to the next
#define TILT_PART 0.0003 // from one part of a storey to the next
#define TILT_ROW_PARTS (TILT_ROW / TILT_PART)
#define TILT_FOOT 10 // how far a standing picture is raised, so its feet are on the middle of its tile
#define TILT_DRIFT 20 // rows the player walks before the middle of the order is moved to them
// What is drawn on one storey of a tile, back to front.
#define TILT_FACE 0
#define TILT_TOP 1
#define TILT_THINGS 2
#define TILT_CREATURES 3
/// The plane of what stands on a tilted screen: over the light and the weather. The root tree compositor, which uses it otherwise, is off while a view is turned.
#define TILT_PLANE ROOT_SCENE_PLANE
/// Pixels a tilted screen raises the ground for each level of terrain height (docs/terrain-height.md), and the most it does up or down.
#define TILT_HILL 12
#define TILT_HILL_MOST 127
/// The plane the height of the ground is drawn on, which bends the ground's own planes and is never seen itself (hills.dm).
#define TILT_HILL_PLANE -21
/// Deciseconds the view takes to tip from flat to tilted.
#define TIP_TIME 7
/// Straight parts in which what stands up on a turning vehicle is drawn coming round with it (code/modules/free_view/swinging.dm).
#define TILT_SWING_PARTS 6
// The shapes of furniture on a tilted screen (code/modules/free_view/solid.dm). A structure asks for one with var/tilt_shape.
#define TILT_SHAPE_TABLE 1 // a flat top on legs
#define TILT_SHAPE_BOX 2 // a front, a back, sides and a lid
#define TILT_SHAPE_FACE 3 // one upright face through the middle of the tile, along its neighbours
#define TILT_SHAPE_EDGE 4 // one upright face on the side of the tile it is turned to
#define TILT_SHAPE_SOFA 5 // a low front, a seat and a deep back
#define TILT_SHAPE_CLIMB 6 // stairs, ramps, ladders and raised floors (climb.dm)
#define TILT_SHAPE_CHAIR 7 // a sofa's shape as small as its picture, with a thin back
#define TILT_SHAPE_STOOL 8 // the same with a thick back, as a toilet has
#define TILT_SHAPE_PIT 9 // a trench: ground with its far sides in sight
#define TILT_SHAPE_OWN 10 // the faces that its tilt_faces() lists
#define TILT_SHAPE_CAR 12 // the box a car's frame makes (vehicles_raised.dm)
#define TILT_SHAPE_DOOR 11 // one upright face along the wall it is in, while no raised wall shows it
#define TILT_SHAPE_LIFT 13 // the car of a lift, a slab at the height of the floor (riding.dm)
#define TILT_DOOR 42 // pixels a door is tall
#define TILT_SEAT_UP 9 // pixels from the floor to a seat
// How a turned view draws a thing (way_drawn()).
#define FREE_VIEW_LIES 1
#define FREE_VIEW_STANDS 2
// The record of a picture this view sends, list(FREE_PIC_...).
#define FREE_PIC_IMAGE 1
#define FREE_PIC_LOOK 2 // the thing's appearance it was made from
#define FREE_PIC_NONE "none" // in place of that: nothing is drawn of it
#define FREE_PIC_DIR 3
#define FREE_PIC_STANDS 4
#define FREE_PIC_RISE 5 // pixels from the foot tile's middle up to the picture's middle
#define FREE_PIC_AT 7 // the tile it was last raised for, on hills
#define FREE_PIC_MODEL 6 // or, for a thing drawn from every side, its name in the icon and its facing (models.dm)
