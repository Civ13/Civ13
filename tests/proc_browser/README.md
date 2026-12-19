# Proc browser, admin href tokens and the proc-call guard

Offline source contracts (description index generator, wiring, token and guard):

```bash
python3 tests/proc_browser/test_source.py
```

Native probe on the pinned BYOND (token, guarded call, report-only and enforced
link check; 37 checks):

```bash
python3 tests/ecology_spawning/run_linux.py . tests/proc_browser/probe.dm
```

The probe has no client, so it cannot raise the guard for a calling admin or click
a real link; those need an admin client. Without rust-g beside the build it reports
the marked weak token, which is the fallback the game uses when the library is missing.
