// States of a lazy reference (code/datums/lazy_ref.dm).
#define LAZY_REF_GONE 0 // destroyed for good, or never existed
#define LAZY_REF_LOADED 1 // a live object in this world
#define LAZY_REF_UNLOADED 2 // kept by the unloaded-object store, not in the world now
#define LAZY_REFS_INCLUDED

// Lazy fields (code/datums/lazy_fields.dm).
/// Declares a field that points at something elsewhere in the world. Code reads `name` as usual;
/// `name` itself is not saved, `name_ref` (a /datum/lazy_ref) is, and brings the field back after a load.
#define LAZY_VAR(T, name) var{tmp##T/name = null; datum/lazy_ref/name##_ref = null}
/// Sets a LAZY_VAR field on src.
#define SET_LAZY(name, value) src.set_lazy_field(#name, value)
/// Sets a LAZY_VAR field on another datum.
#define SET_LAZY_ON(target, name, value) target.set_lazy_field(#name, value)
/// Sets a field that must let go when its target is destroyed.
#define SET_WEAK(name, value) src.set_weak_field(#name, value)
#define SET_WEAK_ON(target, name, value) target.set_weak_field(#name, value)
