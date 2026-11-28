# rust_g native probe

`run.py` builds a small world from `probe.dm`, which includes only
`code/__defines/_rust_g.dm` and `code/datums/http.dm`. It then runs that world on the
pinned Dream Daemon against one rust_g build. The probe calls every rust_g export
Civ13 uses, with the same arguments the game passes:

- logging: `WRITE_LOG`, `WRITE_LOG_NO_FORMAT` and `rustg_log_close_all`
- HTTP: blocking and async GET, POST and PUT; headers; the `output_file` option;
  404 status; a refused connection; and the transfer agent's 200 refusal reply
- the dictionary's `setup_acreplace_with_options` and `acreplace` calls
- the faction symbol's `rustg_dmi_create_png`, loaded back as an icon
- `rustg_unix_timestamp`

When the checks finish, the probe shuts down with an HTTP request still in flight.
rust_g 3.0.0 panicked in exactly that state on Gaia.

```bash
# Windows, repository rust_g.dll
py -3 tests/rust_g_pin/native/run.py --byond-bin <BYOND>/bin --output <new dir>
# Linux, with the pinned i686 librust_g.so (see tests/native_sweep/README.md)
python3 tests/rust_g_pin/native/run.py --byond-bin ~/byond-516.1688/byond/bin --output <new dir> --rust-g ~/librust_g.so
```

The run fails on any failed check, any runtime error or panic in the Dream Daemon
output, a non-zero exit, or Dream Daemon not exiting by itself.

rust_g 4.0 and later use ureq. A 4xx or 5xx answer then comes back as an error ending
in `status code NNN`, and its body is dropped. `/datum/http_request/into_response`
keeps that status in `status_code`. Services the world reads must therefore put a
refusal in a 200 reply with `ok` false, as the transfer agent does. The 7.1.0 release
build reports its own version as 7.0.0, so the probe checks only the major version.
