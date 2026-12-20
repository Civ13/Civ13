// Standalone check of stat_coeff_text on the pinned DreamDaemon (run.py).
#include "stat_coeff_text.generated.dm"

/world/New()
	var/list/cases = list("3" = 3, "0.8" = 0.8, "1" = 1, "2.5" = 2.5, "1.15" = 1.15, "4.3125" = 4.3125, "0.999" = 0.999, "0" = 0, "5" = 5, "2.875" = 2.875)
	var/list/want = list("3" = "3.00", "0.8" = "0.80", "1" = "1.00", "2.5" = "2.50", "1.15" = "1.15", "4.3125" = "4.31", "0.999" = "1.00", "0" = "0.00", "5" = "5.00", "2.875" = "2.88")
	var/fails = 0
	for (var/k in cases)
		var/got = stat_coeff_text(cases[k])
		if (got != want[k])
			fails++
			world.log << "FAIL [k] -> [got], want [want[k]]"
	world.log << (fails ? "STAT_COEFF FAIL [fails]" : "STAT_COEFF PASS")
	del world
