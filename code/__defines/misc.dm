#define DEBUG

//some colors
#define COLOR_RED	"#FF0000"
#define COLOR_GREEN  "#00FF00"
#define COLOR_BLUE   "#0000FF"
#define COLOR_CYAN   "#00FFFF"
#define COLOR_PINK   "#FF00FF"
#define COLOR_YELLOW "#FFFF00"
#define COLOR_ORANGE "#FF9900"
#define COLOR_WHITE  "#FFFFFF"
#define COLOR_BLACK  "#000000"
#define COLOR_LIME			 "#00ff00"
#define COLOR_LUMINOL		  "#66ffff"
#define COLOR_BEIGE			"#ceb689"
#define COLOR_BLUE_GRAY		"#6a97b0"
#define COLOR_BROWN			"#b19664"
#define COLOR_GREEN_GRAY	   "#8daf6a"
#define COLOR_RED_GRAY		 "#aa5f61"
#define COLOR_PALE_BLUE_GRAY   "#8bbbd5"
#define COLOR_PALE_RED_GRAY	"#cc9090"
#define COLOR_PALE_PURPLE_GRAY "#bda2ba"
#define COLOR_PURPLE_GRAY	  "#a2819e"

/*
//Area flags, possibly more to come
#define RAD_SHIELDED 1 //shielded from radiation, clearly
*/
// Custom layer definitions, supplementing the default TURF_LAYER, MOB_LAYER, etc.
#define DOOR_OPEN_LAYER 2.7		/// Under all objects if opened. 2.7 due to tables being at 2.6
#define DOOR_CLOSED_LAYER 3.1	/// Above most items if closed
/// A rider in the saddle: a hair over its mount, which stands on MOB_LAYER with every other creature. Creatures on one
/// layer draw nearest-on-screen in front, whichever way the camera is turned (tests/probe_support/draw_order_check.py).
#define RIDER_LAYER (MOB_LAYER + 0.01)
/// A creature whose sprite is taller or wider than a tile. Its spare height spills onto the tile behind it on screen
/// whichever way the camera is turned (client.dir), so it draws over ordinary creatures there; Dream Seeker would
/// otherwise sort one layer by world rows, which is wrong once the camera turns. Under RIDER_LAYER.
#define BIG_CREATURE_LAYER (MOB_LAYER + 0.005)
#define LIGHTING_LAYER 11
#define HUD_LAYER 20			/// Above lighting, but below obfuscation. For in-game HUD effects (whereas SCREEN_LAYER is for abstract/OOC things like inventory slots)
#define OBFUSCATION_LAYER 21	/// Where images covering the view for eyes are put
#define SCREEN_LAYER 22			/// Mob HUD/effects layer

// Convoluted setup so defines can be supplied by Bay12 main server compile script.
// Should still work fine for people jamming the icons into their repo.
#ifndef CUSTOM_ITEM_OBJ
#define CUSTOM_ITEM_OBJ 'icons/obj/custom_items_obj.dmi'
#endif
#ifndef CUSTOM_ITEM_MOB
#define CUSTOM_ITEM_MOB 'icons/mob/custom_items_mob.dmi'
#endif
#ifndef CUSTOM_ITEM_SYNTH
#define CUSTOM_ITEM_SYNTH 'icons/mob/custom_synthetic.dmi'
#endif

GLOBAL_LIST_INIT(bitflags, list((1<<0), (1<<1), (1<<2), (1<<3), (1<<4), (1<<5), (1<<6), (1<<7), (1<<8), (1<<9), (1<<10), (1<<11), (1<<12), (1<<13), (1<<14), (1<<15), (1<<16), (1<<17), (1<<18), (1<<19), (1<<20), (1<<21), (1<<22), (1<<23)))

#define BOMBCAP_DVSTN_RADIUS (max_explosion_range/4)
#define BOMBCAP_HEAVY_RADIUS (max_explosion_range/2)
#define BOMBCAP_LIGHT_RADIUS max_explosion_range
#define BOMBCAP_FLASH_RADIUS (max_explosion_range*1.5)

//HUD element hidings flags
#define F12_FLAG 1 // 0001
#define TOGGLE_INVENTORY_FLAG 2 //0010

#ifndef WINDOWS_HTTP_POST_DLL_LOCATION
#define WINDOWS_HTTP_POST_DLL_LOCATION "lib/byhttp.dll"
#endif

#ifndef UNIX_HTTP_POST_DLL_LOCATION
#define UNIX_HTTP_POST_DLL_LOCATION "lib/libbyhttp.so"
#endif

#ifndef HTTP_POST_DLL_LOCATION
#define HTTP_POST_DLL_LOCATION (world.system_type == MS_WINDOWS ? WINDOWS_HTTP_POST_DLL_LOCATION : UNIX_HTTP_POST_DLL_LOCATION)
#endif

//Fullscreen overlay resolution in tiles.
#define FULLSCREEN_OVERLAY_RESOLUTION_X 11
#define FULLSCREEN_OVERLAY_RESOLUTION_Y 11

#define SSnano GLOB.nanomanager