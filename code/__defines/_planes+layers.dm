/*This file is a list of all preclaimed planes & layers

All planes & layers should be given a value here instead of using a magic/arbitrary number.

After fiddling with planes and layers for some time, I figured I may as well provide some documentation:

What are planes?
	Think of Planes as a sort of layer for a layer - if plane X is a larger number than plane Y, the highest number for a layer in X will be below the lowest
	number for a layer in Y.
	Planes also have the added bonus of having planesmasters.

What are Planesmasters?
	Planesmasters, when in the sight of a player, will have its appearance properties (for example, colour matrices, alpha, transform, etc)
	applied to all the other objects in the plane. This is all client sided.
	Usually you would want to add the planesmaster as an invisible image in the client's screen.

What can I do with Planesmasters?
	You can: Make certain players not see an entire plane,
	Make an entire plane have a certain colour matrices,
	Make an entire plane transform in a certain way,
	Make players see a plane which is hidden to normal players - I intend to implement this with the antag HUDs for example.
	Planesmasters can be used as a neater way to deal with client images or potentially to do some neat things

How do planes work?
	A plane can be any integer from -100 to 100. (If you want more, bug lummox.)
	All planes above 0, the 'base plane', are visible even when your character cannot 'see' them, for example, the HUD.
	All planes below 0, the 'base plane', are only visible when a character can see them.

How do I add a plane?
	Think of where you want the plane to appear, look through the pre-existing planes and find where it is above and where it is below
	Slot it in in that place, and change the pre-existing planes, making sure no plane shares a number.
	Add a description with a comment as to what the plane does.

How do I make something a planesmaster?
	Add the PLANE_MASTER appearance flag to the appearance_flags variable.

What is the naming convention for planes or layers?
	Make sure to use the name of your object before the _LAYER or _PLANE, eg: [NAME_OF_YOUR_OBJECT HERE]_LAYER or [NAME_OF_YOUR_OBJECT HERE]_PLANE
	Also, as it's a define, it is standard practice to use capital letters for the variable so people know this.

*/

/// The black backdrop under everything on the map (void_backdrop.dm). Lowest plane.
#define VOID_BACKDROP_PLANE -20

#define SPACE_PLANE	 -10

#define PARALLAX_PLANE  -9

#define OPENSPACE_PLANE -8

#define OVER_OPENSPACE_PLANE -7

// 13 is DESCENT_PLANE (landing_party.dm): what a crew sees on the way down.

#define CHAT_PLANE 14

#define HUD_PLANE 15

/// The black round the turned and 2.5D view, which is drawn wider than the player's own view. It must have no plane master (see free_view_edge_plane()).
#define VIEW_COVER_PLANE 16

#define LIGHTING_PLANE 3
// Production composition; compile-time opt-out remains available for rollback.
#ifndef LIGHTING_COMPOSITION_V2
#define LIGHTING_COMPOSITION_V2 1
#endif
#define LIGHTING_MASK_PLANE 4
/// Root composition replays the captured mask here, avoiding a source feedback loop.
#define ROOT_FLOOR_LIGHT_PLANE 5
#define ROOT_TREE_PLANE 6
/// Roofed areas draw the mask that keeps weather off them here; never shown itself.
#define WEATHER_ROOF_PLANE 7
#define ROOT_SCENE_PLANE 8
#define ROOT_ROOF_PLANE 9
#define ROOT_WEATHER_PLANE 10
/// The dark of a rock storey (storey_rock_sight.dm): over the world, its roofs and its weather, and never clicked, so a click goes to what is under it.
#define STOREY_DARK_PLANE 11

/// Beams of stage light (concert_gear.dm): added over the lit world, so that they show in a dark hall.
#define CONCERT_LIGHT_PLANE 12

#define ROOF_PLANE 2

#define GAME_PLANE 1

#define FLOOR_PLANE 0
/// Open water lies under all other ground, so that what it mirrors in the 2.5D view fits between them (FREE_VIEW_MIRROR_LAYER).
#define WATER_LAYER 1.95

/// In the 2.5D view the weather is drawn on GAME_PLANE, over all that lies on the ground, so that the client needs no
/// hidden picture for it and none for its roof mask. The black of unseen ground lies over it, and the roofs (11.1) over both.
#define GROUND_SHADOW_LAYER 10.4
#define GROUND_WEATHER_LAYER 10.5
#define GROUND_UNSEEN_LAYER 10.6

#define UNDERFLOOR_PLANE -1

/// PROTOTYPE (orbit_map_turn.dm): the module pod, and the rider on it, as that rider sees them while their map
/// turns - images for that client only, over the vacuum and under floors and everything on the game plane. It has
/// no plane master, so it never turns; nothing else is drawn here.
#define ORBIT_POD_UPRIGHT_PLANE -2

/// Ceiling light fixtures (light_fixtures.dm): drawn over people walking under them, and see-through so they read as overhead.
#define LIGHT_FIXTURE_CEILING_LAYER 5
#define LIGHT_FIXTURE_CEILING_ALPHA 170
/// Lights on the face of a wall (modern_items.dm): over the wall and under whatever stands in front of it.
#define WALL_LIGHT_LAYER 2.5
