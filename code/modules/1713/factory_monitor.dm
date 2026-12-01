// Factory monitor (phase 4b of docs/factory-automation-design.md): a terminal
// that lists the arms, fabricators, belt drives and belts within its range,
// with each machine's state, items per minute and power draw, plus nearby pipe networks.
// Counters are runtime only
// and cost one addition per moved item; nothing is scanned until someone looks.

#define FACTORY_RATE_BUCKET 600 // deciseconds per counting bucket (one minute)
#define FACTORY_MONITOR_RANGE 7

// Items counted over the current minute and the one before it.
/datum/factory_rate
	var/start = 0
	var/current = 0
	var/previous = 0
	var/has_previous = FALSE

/datum/factory_rate/New()
	start = world.time

/// Rolls the rate window forward once the bucket time has elapsed.
/datum/factory_rate/proc/advance()
	var/elapsed = world.time - start
	if (elapsed < FACTORY_RATE_BUCKET)
		return
	if (elapsed < FACTORY_RATE_BUCKET * 2)
		previous = current
		start += FACTORY_RATE_BUCKET
	else
		previous = 0
		start = world.time
	current = 0
	has_previous = TRUE

/// Adds amount to the current rate window.
/datum/factory_rate/proc/add(amount)
	advance()
	current += amount

// Items per minute over up to the last two minutes.
/// Returns the average rate per minute over the current and previous windows.
/datum/factory_rate/proc/per_minute()
	advance()
	var/window = (world.time - start) + (has_previous ? FACTORY_RATE_BUCKET : 0)
	if (window <= 0)
		return current
	return round((current + previous) * FACTORY_RATE_BUCKET / window, 0.1)

/// Adds amount to the rate tracker held in D's variable var_name, creating it if needed.
/proc/factory_rate_add(datum/D, var_name, amount)
	var/datum/factory_rate/R = D.vars[var_name]
	if (!R)
		R = new
		D.vars[var_name] = R
	R.add(amount)

/// Returns the per minute rate of R, or 0 when R is null.
/proc/factory_rate_of(datum/factory_rate/R)
	return R ? R.per_minute() : 0

/obj/structure/factory_monitor
	name = "factory monitor"
	desc = "A terminal wired to the machines around it. It shows what each arm, fabricator and belt drive within seven tiles is doing, how many items it moves or makes a minute, and how much power it draws."
	icon = 'icons/obj/computers.dmi'
	icon_state = "terminal"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE

// Power units a machine has reserved on its grid right now.
/// Returns the power O has reserved from its power source, or 0.
/proc/factory_power_draw(obj/O)
	if (!O || !O.powersource)
		return 0
	var/reserved = O.powersource.power_consumers[O]
	return isnum(reserved) ? reserved : 0

// One row per machine: list(name, kind, x, y, state, rate, detail, power).
/// Returns a list of rows describing nearby factory machines for the monitor panel.
/obj/structure/factory_monitor/proc/report_rows()
	var/list/rows = list()
	var/belts = 0
	var/carrying = 0
	var/waiting = 0
	var/unpowered = 0
	var/turf/here = get_turf(src)
	if (!here)
		return rows
	for (var/obj/O in range(FACTORY_MONITOR_RANGE, here))
		if (istype(O, /obj/structure/factory_arm))
			var/obj/structure/factory_arm/A = O
			var/state = A.on ? (A.arm_status == "off" ? "starting" : A.arm_status) : "off"
			rows[++rows.len] = list(A.name, "arm", A.x, A.y, state, factory_rate_of(A.move_rate), A.filter_type ? "only [factory_filter_name(A.filter_type)]" : "", factory_power_draw(A))
		else if (istype(O, /obj/structure/factory_fabricator))
			var/obj/structure/factory_fabricator/F = O
			var/state = F.recipe_name ? F.fab_status : "no recipe"
			var/detail = ""
			var/datum/factory_recipe/R = F.current_recipe()
			if (R)
				detail = "[F.recipe_name], [round(100 * F.progress / F.cycle_time(R))]%"
			rows[++rows.len] = list(F.name, "fabricator", F.x, F.y, state, factory_rate_of(F.output_rate), detail, factory_power_draw(F))
		else if (istype(O, /obj/structure/factory_drive))
			var/obj/structure/factory_drive/D = O
			rows[++rows.len] = list(D.name, "drive", D.x, D.y, D.on ? (D.powered ? "running" : "no power") : "off", 0, "range [D.drive_range]", factory_power_draw(D))
		else if (istype(O, /obj/structure/factory_belt))
			var/obj/structure/factory_belt/B = O
			belts++
			var/loaded = FALSE
			for (var/obj/item/I in B.cargo)
				loaded = TRUE
				break
			if (loaded)
				carrying++
				if (!B.belt_powered(FALSE))
					unpowered++
				else if (B.next_poll > factory_belt_tick)
					waiting++
	if (belts)
		var/state = carrying ? "running" : "idle"
		if (unpowered)
			state = "[unpowered] no power"
			if (waiting)
				state += ", [waiting] blocked"
		else if (waiting)
			state = "[waiting] blocked"
		rows[++rows.len] = list("belts", "belts", null, null, state, 0, "[belts] belts, [carrying] carrying items", 0)
	return rows

// Power for the listed machines: list(total PU drawn, list(list(used, capacity)) per grid).
// A grid's use covers everything on it, not only the machines listed here.
/// Returns text lines summarising the power use of the machines in rows, per power grid.
/obj/structure/factory_monitor/proc/power_summary(list/rows)
	var/total = 0
	for (var/list/row in rows)
		total += row[8]
	var/list/grids = list()
	var/turf/here = get_turf(src)
	if (here)
		for (var/obj/O in range(FACTORY_MONITOR_RANGE, here))
			if (!O.powersource || !(istype(O, /obj/structure/factory_arm) || istype(O, /obj/structure/factory_fabricator) || istype(O, /obj/structure/factory_drive)))
				continue
			var/obj/structure/cable/C = O.powersource
			var/key = "[C.component_id ? C.component_id : C.grid_identity()]"
			if (!grids[key])
				grids[key] = list(C.currentflow, C.powerflow)
	var/list/grid_list = list()
	for (var/key in grids)
		grid_list[++grid_list.len] = grids[key]
	return list(total, grid_list)

// One row per network reached by an open pipe within range. Read published
// topology only: opening a monitor never rebuilds, pumps, wakes or reserves power.
// Row: nearby pipe x/y, whole-network pipes, running pumps, all pumps, state, units.
/// Returns a list of rows describing the pipe networks near the monitor.
/obj/structure/factory_monitor/proc/pipe_network_rows()
	var/list/rows = list()
	var/turf/here = get_turf(src)
	if (!here || fluid_networks_dirty)
		return rows
	var/list/seen = list()
	for (var/obj/structure/fluid_pipe/P in range(FACTORY_MONITOR_RANGE, here))
		if (QDELETED(P) || !isturf(P.loc) || !P.fluid_open())
			continue
		var/datum/fluid_network/N = P.network
		if (!N || QDELETED(N) || !(N in fluid_networks) || !(P in N.pipes) || (N in seen))
			continue
		seen += N
		var/pumps = 0
		var/running = 0
		for (var/obj/structure/fluid_pump/pump in N.members)
			if (QDELETED(pump) || !isturf(pump.loc) || !pump.anchored)
				continue
			pumps++
			if (pump.on && pump.powered)
				running++
		var/state = "idle"
		var/moved = 0
		if (!N.idle_steps && N.last_moved > 0)
			state = "running"
			moved = round(N.last_moved, 0.1)
		rows[++rows.len] = list(P.x, P.y, N.pipes.len, running, pumps, state, moved)
	return rows

/// Builds the panel section showing nearby pipe networks.
/obj/structure/factory_monitor/proc/pipe_network_section()
	if (fluid_networks_dirty)
		return panel_section("Pipe networks", list("Pipe connections changed. Network information will update on the next fluid step."))
	var/list/rows = pipe_network_rows()
	if (!rows.len)
		return panel_section("Pipe networks", empty = "No connected pipes within [FACTORY_MONITOR_RANGE] tiles.")
	var/list/lines = list()
	for (var/list/row in rows)
		lines[++lines.len] = list("[row[1] - x], [row[2] - y]", row[3], "[row[4]] of [row[5]]", panel_cell(row[6], row[6] == "running" ? "good" : "muted"), row[7])
	return panel_section("Pipe networks",
		list("Nearby pipe is east, north of this monitor. Each network appears once. Counts and flow cover the whole connected network, including pipes beyond this monitor's range. Flow is the last fluid step, not units per minute. Use a pipe meter for individual machine details."),
		table = panel_table(list("Nearby pipe", "Pipes", "Pumps running", "State", "Units last step"), lines))

// The monitor's window: machines, power and pipe networks as panel sections.
/// Builds the list of panel sections shown by the monitor.
/obj/structure/factory_monitor/proc/report_sections()
	var/list/rows = report_rows()
	var/list/sections = list()
	if (!rows.len)
		sections += list(panel_section("Machines", empty = "No factory machines within [FACTORY_MONITOR_RANGE] tiles."))
	else
		var/list/lines = list()
		for (var/list/row in rows)
			var/where = isnull(row[3]) ? "" : "[row[3] - x], [row[4] - y]"
			var/state = row[5]
			var/tone = (state == "running") ? "good" : ((state in list("off", "idle", "waiting")) ? "muted" : "warn")
			lines[++lines.len] = list(row[1], where, panel_cell(state, tone), row[6], row[8], row[7])
		sections += list(panel_section("Machines", list("Where is east, north of this monitor. Rates cover the last two minutes."),
			table = panel_table(list("Machine", "Where", "State", "Items/min", "Power (kW)", "Notes"), lines)))
		var/list/power = power_summary(rows)
		var/list/power_rows = list(panel_row("These machines draw", power_text(power[1])))
		var/list/grids = power[2]
		for (var/list/grid in grids)
			var/used = grid[1]
			var/capacity = grid[2]
			var/tone = (capacity <= 0 || used > capacity) ? "warn" : (used >= capacity * 0.9 ? "progress" : "good")
			power_rows += list(panel_row("Power grid", "[power_text(used)] of [power_text(capacity)] in use", tone))
		sections += list(panel_section("Power", list("A grid's use counts everything on it."), power_rows))
	sections += list(pipe_network_section())
	return sections

/obj/structure/factory_monitor/ui_interact(mob/user, ui_key = "main", var/datum/nanoui/ui = null, var/force_open = TRUE)
	open_panel(user, name, 680, 560, report_sections(), ui = ui, force_open = force_open)

/obj/structure/factory_monitor/attack_hand(mob/user)
	if (!istype(user) || !user.Adjacent(src))
		return
	icon_state = "terminal_on"
	ui_interact(user)
	spawn(50)
		if (!QDELETED(src))
			icon_state = "terminal"

#undef FACTORY_RATE_BUCKET
#undef FACTORY_MONITOR_RANGE
