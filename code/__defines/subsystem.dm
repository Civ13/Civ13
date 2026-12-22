// Process priorities (code/processes/___defines.dm). Timer and subsystem flags are the shared core's
// (core/core/__defines/scheduler.dm).
#define PROCESS_PRIORITY_VERY_HIGH 1
#define PROCESS_PRIORITY_HIGH 2
#define PROCESS_PRIORITY_MEDIUM 3
#define PROCESS_PRIORITY_LOW 4
#define PROCESS_PRIORITY_VERY_LOW 5
/// PROCESS_PRIORITY_IRRELEVANT: we don't process or don't use loops, meaning PROCESS_TICK_CHECK never happens
#define PROCESS_PRIORITY_IRRELEVANT 6
