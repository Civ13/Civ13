// Electric current kinds (machinery/power_current.dm). A grid carries direct
// or alternating current, decided by the sources that feed it; consumers
// take either, or only one of them.
#define POWER_DC 1
#define POWER_AC 2
#define POWER_ANY 3 // a consumer that runs on either kind
#define POWER_FOLLOW 0 // a source that adopts whatever its grid carries

#define POWER_CURRENT_NAME(kind) ((kind) == POWER_AC ? "AC" : ((kind) == POWER_DC ? "DC" : "none"))
