// Shared by the side view (code/modules/1713/side_view.dm) and the 2.5D view (code/modules/1713/tilted_view.dm).

// Tiles that fit each side of the player in their own row, and the picture's width.
#define SIDE_VIEW_HALF 7
#define SIDE_VIEW_WIDE ((SIDE_VIEW_HALF * 2 + 1) * 32)
// Pixels from one storey's floor to the next, and to one height level.
#define SIDE_VIEW_STOREY 40
#define SIDE_VIEW_LEVEL (SIDE_VIEW_STOREY / STOREY_HEIGHT_LEVELS)
#define SIDE_VIEW_SLAB 5
// Layers kept for each row, so a nearer row always covers a farther one.
#define SIDE_VIEW_ROW 10
#define SIDE_VIEW_SKY "#7f97a3"
#define SIDE_VIEW_EARTH "#5b4a3a"
#define SIDE_VIEW_UNSEEN "#2a2622"
