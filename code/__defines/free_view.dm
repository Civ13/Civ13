// Civ13-specific plane numbers for the 2.5D view (core/core/__defines/free_view.dm holds the shared constants).

/// The plane of what stands on a tilted screen: over the light and the weather. The root tree compositor, which uses it otherwise, is off while a view is turned.
#define TILT_PLANE ROOT_SCENE_PLANE
/// The plane the height of the ground is drawn on, which bends the ground's own planes and is never seen itself (hills.dm).
#define TILT_HILL_PLANE -21
/// The shape of a bedsheet (bedsheets.dm), beside the TILT_SHAPE_... of the core.
#define TILT_SHAPE_SHEET 101
