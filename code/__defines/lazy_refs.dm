// States of a lazy reference (code/datums/lazy_ref.dm).
#define LAZY_REF_GONE 0 // destroyed for good, or never existed
#define LAZY_REF_LOADED 1 // a live object in this world
#define LAZY_REF_UNLOADED 2 // kept by the unloaded-object store, not in the world now
#define LAZY_REFS_INCLUDED
