// Standalone: includes production event registration and cleanup code, no game startup.

#define GLOBAL_LIST_EMPTY(NAME) /datum/test_globals/var/list/##NAME = list()
#define LAZYINITLIST(L) if (!L) L = list()
#define CRASH(message) throw message
var/global/datum/test_globals/GLOB = new
var/global/failures = 0
/datum/test_globals
    var/list/all_observable_events = list()
/decl
/proc/log_debug(message)
    return
/proc/error(message)
    world.log << message
#include "../../code/datums/observation/observation.dm"
#include "../../code/datums/observation/~cleanup.dm"
/datum/test_listener
    var/first_hits = 0
    var/second_hits = 0
/datum/test_listener/proc/first(source)
    first_hits++
/datum/test_listener/proc/second(source)
    second_hits++
/proc/check(condition, message)
    if (!condition)
        failures++
        world.log << "FAIL [message]"
/world/New()
    var/decl/observ/event = new
    var/decl/observ/other_event = new
    for (var/cycle = 1 to 100)
        var/datum/source = new
        var/datum/source2 = new
        var/datum/test_listener/listener = new
        var/datum/test_listener/other_listener = new
        var/datum/test_listener/third_listener = new
        var/datum/test_listener/fourth_listener = new
        check(!event.is_listening(1) && !event.unregister(1, listener) && !event.unregister_global(1), "numeric source or listener must not index empty assoc lists")
        check(event.raise_event(1), "numeric raise_event source must safely skip assoc lookup")
        cleanup_events(1)
        event.register(source, listener, /datum/test_listener/proc/first)
        event.register(source, listener, /datum/test_listener/proc/second)
        check(event.has_listeners(source) && event.is_listening(source, listener) && event.is_listening(source, listener, /datum/test_listener/proc/first), "is_listening must find registered callbacks")
        check(!event.is_listening(source, 1) && !event.is_listening(source, other_listener), "is_listening must reject unregistered or numeric listener")
        event.raise_event(source)
        check(listener.first_hits == 1 && listener.second_hits == 1, "registered callbacks must fire once")
        event.unregister(source, listener, /datum/test_listener/proc/first)
        check(GLOB.event_sources_count[source] == 1 && GLOB.event_listen_count[listener] == 1, "single removal must preserve remaining counts")
        check(islist(event.listener_sources[listener]) && event.listener_sources[listener][source], "single callback removal must retain reverse index while second callback remains")
        event.raise_event(source)
        check(listener.first_hits == 1 && listener.second_hits == 2, "single removal must preserve second callback")
        event.register(source, listener, /datum/test_listener/proc/first)
        check(GLOB.event_sources_count[source] == 2, "bulk removal setup must contain two callbacks")
        event.unregister(source, listener)
        check(!event.event_sources.len && !event.listener_sources.len, "source callbacks and reverse index removed")
        check(!GLOB.event_sources_count.len && !GLOB.event_listen_count.len, "bulk unregister retained source/listener keys")
        cleanup_events(source)
        cleanup_events(listener)
        event.register_global(listener, /datum/test_listener/proc/first)
        check(!event.register_global(listener, /datum/test_listener/proc/first), "duplicate global registration must return false")
        check(GLOB.global_listen_count[listener] == 1, "duplicate global registration inflated count")
        event.unregister_global(listener, /datum/test_listener/proc/first)
        check(!GLOB.global_listen_count.len, "single global unregister retained key")
        cleanup_events(listener)
        event.register_global(listener, /datum/test_listener/proc/first)
        event.register_global(listener, /datum/test_listener/proc/second)
        event.unregister_global(listener)
        check(!GLOB.global_listen_count.len, "bulk global unregister retained key")
        cleanup_events(listener)
        event.register(source, listener, /datum/test_listener/proc/first)
        event.register(source, listener, /datum/test_listener/proc/second)
        event.register(source, other_listener, /datum/test_listener/proc/first)
        event.register(source, third_listener, /datum/test_listener/proc/first)
        event.register(source, fourth_listener, /datum/test_listener/proc/first)
        other_event.register(source, listener, /datum/test_listener/proc/first)
        cleanup_events(source)
        check(!event.event_sources.len && !other_event.event_sources.len, "source cleanup skipped callbacks")
        check(!event.listener_sources.len && !other_event.listener_sources.len, "source cleanup retained reverse listener_sources entries")
        check(!GLOB.event_listen_count.len && !GLOB.event_sources_count.len, "source cleanup retained count keys")
        event.register(source, listener, /datum/test_listener/proc/first)
        event.register(source2, listener, /datum/test_listener/proc/second)
        other_event.register(source2, listener, /datum/test_listener/proc/first)
        event.register(source2, other_listener, /datum/test_listener/proc/first)
        cleanup_events(listener)
        check(!event.is_listening(source, listener) && !event.is_listening(source2, listener) && !other_event.is_listening(source2, listener), "listener cleanup must remove all reverse-indexed sources")
        check(!event.listener_sources[listener] && !other_event.listener_sources[listener], "listener cleanup retained reverse index key")
        check(event.is_listening(source2, other_listener) && GLOB.event_sources_count[source2] == 1 && GLOB.event_listen_count[other_listener] == 1, "listener cleanup must leave unrelated listeners intact")
        cleanup_events(source2)
        cleanup_events(other_listener)
        cleanup_events(third_listener)
        cleanup_events(fourth_listener)
        del(source)
        del(source2)
        del(listener)
        del(other_listener)
        del(third_listener)
        del(fourth_listener)
    if (failures)
        world.log << "FAILED observer bookkeeping: [failures] assertions"
    else
        world.log << "PASS observer bookkeeping: 100 cycles, duplicate and bulk unregister, source cleanup"
    del(world)
    return
