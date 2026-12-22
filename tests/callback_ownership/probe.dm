#define GLOBAL_PROC "global"
#define QDELETED(X) (!X || X.gc_destroyed)
var/failures = 0
/datum/var/gc_destroyed = null
/proc/global_receive(prefix, value)
    return "[prefix]-[value]"
/datum/target
    var/calls = 0
/datum/target/proc/receive(prefix, value)
    calls++
    return "[prefix]-[value]"
/datum/target/proc/delayed(prefix, value)
    sleep(2)
    calls++
    return "[prefix]-[value]"
/proc/check(condition, message)
    if(!condition)
        failures++
        world.log << "FAIL [message]"
/world/OpenPort(port)
    if(port == "none")
        return ..()
    return FALSE
/world/New()
    world.OpenPort("none")
    var/datum/target/first = new
    var/datum/target/second = new
    var/datum/callback/ordinary = new(first, "receive", "ordinary")
    check(ordinary.Invoke("call") == "ordinary-call" && ordinary.object == first, "ordinary reusable target preserved")
    check(ordinary.arguments.len == 1 && ordinary.arguments[1] == "ordinary", "stored args preserved")
    check(ordinary.Invoke("again") == "ordinary-again" && first.calls == 2, "a callback can be called again")
    var/datum/callback/stored = new(second, "receive", "only", "stored")
    check(stored.Invoke() == "only-stored" && second.calls == 1, "stored args are enough")
    var/datum/callback/plain = new(second, "receive")
    check(plain.Invoke("call", "args") == "call-args" && !plain.arguments, "call-time args are enough")
    var/datum/callback/global_callback = new(GLOBAL_PROC, /proc/global_receive, "global")
    check(global_callback.Invoke("call") == "global-call", "global proc callback")
    var/datum/callback/async_callback = new(first, "delayed", "async")
    async_callback.InvokeAsync("one")
    async_callback.InvokeAsync("two")
    check(first.calls == 2, "async calls return before the wait completes")
    sleep(4)
    check(first.calls == 4 && async_callback.object == first, "sleeping calls finish on their own target")
    // A destroyed target that something still holds.
    second.gc_destroyed = 1
    plain.Invoke("too", "late")
    check(second.calls == 2, "destroyed target is not called")
    plain.InvokeAsync("too", "late")
    check(second.calls == 2, "destroyed target is not called later")
    if(!failures)
        world.log << "PASS callback ownership"
    shutdown()
