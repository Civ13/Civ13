// Tank crew instruments (code/_onclick/hud/hud_tanks.dm,
// code/modules/1713/machinery/modular_vehicles/tank_crew_hud.dm).

// How far a turret's guns (not its cannon, which has its own maxrange) may be aimed.
#define TURRET_GUN_AIM_DISTANCE 30

// Crew stations that get a panel.
#define TANK_STATION_DRIVER "driver"
#define TANK_STATION_GUNNER "gunner"
#define TANK_STATION_LOADER "loader"
#define TANK_STATION_COMMANDER "commander"

// How long a turret waits before redrawing its crew's panels after a change.
#define TANK_HUD_POKE_DELAY 2
