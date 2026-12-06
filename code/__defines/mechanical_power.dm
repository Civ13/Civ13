// Shaft drive figures shared by mechanical_power.dm, transmission.dm and the
// machines that join a drive (see docs/mechanical-power.md).

#define MECHANICAL_KW_PER_STRENGTH 0.5 // a unit of mover strength or machine draw, in kW
#define MECHANICAL_TORQUE_PER_STRENGTH 800 // N.m a mover gives per unit of strength unless it sets drive_torque
#define MECHANICAL_TORQUE_PER_DRAW 400 // N.m a machine needs per unit of draw unless it sets drive_torque_min
#define MECHANICAL_WOOD_TORQUE 2500 // most a wooden shaft, clutch or gear box carries before it slips
#define MECHANICAL_ROPE_TORQUE 4000 // most a rope drive carries before the rope slips
#define MECHANICAL_IRON_TORQUE 12000 // most an iron line shaft carries
#define MECHANICAL_STEEL_TORQUE 40000 // most a steel line shaft carries
#define LINE_SHAFT_RPM 120 // the speed a belt pulley gears an engine down to
#define BELT_EFFICIENCY 0.9 // share of an engine's torque and power a belt pulley passes on
#define VEHICLE_PULL_FACTOR 2 // a land vehicle's engine pulls this many times its output...
#define VEHICLE_PULL_TORQUE_BASE 1.15 // ...times its torque rise over this (a four-stroke gasoline engine's)

// Indexes into the list mechanical_drive_load() returns.
#define DRIVE_LOAD_BEST 1 // best share of hand time among the turning movers
#define DRIVE_LOAD_POWER 2 // movers' summed strength
#define DRIVE_LOAD_DRAW 3 // summed draw of the machines that turn
#define DRIVE_LOAD_TOO_LONG 4 // TRUE when a joined line shaft is too long to turn
#define DRIVE_LOAD_TORQUE 5 // N.m the drive gives, after any slipping shaft
#define DRIVE_LOAD_TORQUE_USED 6 // N.m the turning machines take
#define DRIVE_LOAD_STALLED 7 // TRUE when the machine that asked gets too little torque to turn
#define DRIVE_LOAD_STALL_COUNT 8 // how many machines on the drive stand stalled
#define DRIVE_LOAD_SHAFT_LIMIT 9 // N.m the weakest shaft part carries, or 0 with no shaft
#define DRIVE_LOAD_FIELDS 9
