// ============================================================
// Global per-tick dispatch budgeter (generalized from riscv_cpu.dm).
// Lazy global storage — never eagerly initialized.
// ============================================================

var/global/list/world_budget_tick = null
var/global/list/world_budget_used = null

/proc/world_budget_take(bucket, cap, cost = 1)
	if (!istext(bucket) || !isnum(cap) || cap <= 0 || !isnum(cost) || cost <= 0)
		return FALSE
	LAZYINITLIST(world_budget_tick)
	LAZYINITLIST(world_budget_used)
	if (world_budget_tick[bucket] != world.time)
		world_budget_tick[bucket] = world.time
		world_budget_used[bucket] = 0
	var/used = isnum(world_budget_used[bucket]) ? world_budget_used[bucket] : 0
	if (used + cost > cap)
		return FALSE
	world_budget_used[bucket] = used + cost
	return TRUE
