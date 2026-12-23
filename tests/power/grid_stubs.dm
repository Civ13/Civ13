// The parts of the power grid (code/modules/1713/machinery/power_*.dm) and of
// the storeys, saves and vehicles that cables.dm asks about, for the small
// builds that compile its grid code alone. Everything runs on one kind of
// current at low voltage, wires lose nothing and have no rating, every cable
// lies on the ground, and there are no protection devices.
#define POWER_AC 1
#define POWER_DC 2
#define POWER_ANY 3
#define POWER_FOLLOW 4
#define POWER_TIER_LV 1
#define SET_LAZY(field, value) field = value
#define SET_LAZY_ON(owner, field, value) owner.field = value
#define LAZYADD(entries, item) if (!entries) { entries = list() } entries += item
#define QDELETED(X) (!(X)) // these builds have no deferred-deletion queue
#define get_turf(A) get_step(A,0)
#define SPAN_NOTICE(text) text
#define SPAN_WARNING(text) text
/obj/proc/supplied_current()
	return POWER_AC
/obj/proc/runs_on_current(kind)
	return TRUE
/obj/proc/cable_power_need()
	return powerneeded
/obj/proc/power_point_moved()
	return
/obj/var/power_current_need = POWER_ANY
/obj/var/storey_fitting = 0
/obj/var/aloft_in = null
/obj/structure/cable/var/voltage_tier = POWER_TIER_LV
/obj/structure/cable/var/grid_current = 0
/obj/structure/cable/var/grid_mixed_idle = 0
/obj/structure/cable/var/grid_storage_idle = 0
/obj/structure/cable/var/grid_rating = 0
/obj/structure/cable/var/grid_overload_since = 0
/obj/structure/cable/var/grid_frequency = 0
/obj/structure/cable/var/grid_inertia = 0
/obj/structure/cable/var/grid_sag_since = 0
/obj/structure/cable/var/grid_wire_loss = 0
/obj/structure/cable/proc/conducts()
	return TRUE
/obj/structure/cable/proc/cable_rating()
	return 0
/obj/structure/cable/proc/power_grid_ride_through(demand, capacity, inertia)
	return 0
/obj/structure/cable/var/obj/structure/vehicleparts/frame/wiring_frame
/obj/structure/vehicleparts/axis
	var/list/components = list()
/obj/structure/vehicleparts/frame
	var/obj/structure/vehicleparts/axis/axis
/obj/item/connector
	var/obj/structure/vehicleparts/frame/wiring_frame
/obj/item/connector/proc/forget_cable(obj/structure/cable/C)
	return
/obj/item/connector/proc/disconnect_cables()
	return
/obj/structure/power_protection
/proc/power_grid_protect(list/cables, list/devices, demand, rating, obj/structure/cable/weakest)
	return
/proc/power_grid_inertia(list/engines, list/generators)
	return 0
/proc/power_grid_frequency(identity, demand, capacity, inertia)
	return 50
/proc/power_grid_current(ac_capacity, dc_capacity, storage_capacity, follow_capacity, present, previous = 0)
	return POWER_AC
/proc/power_tier_loss(tier)
	return 0
/proc/power_current_line_factor(kind)
	return 0
var/list/cable_wire_materials = list()
/proc/cable_wire_loss(cable_color)
	return 0
/proc/cable_delivered(capacity, loss)
	return capacity
/proc/outbreak_powered(atom/A)
	return FALSE
/proc/storey_of(atom/A)
	return 0
/proc/storey_blocks(atom/A, atom/B)
	return FALSE
/proc/seabed_storeys_meet(turf/A, storey, turf/B, other_storey)
	return FALSE
/atom/movable/proc/craft_carrying()
	return FALSE
/datum/proc/persistence_map_rebuilt_var(key)
	return FALSE
