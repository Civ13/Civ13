# Script dispatch

Run with the pinned BYOND version (`tools/byond/version.json`) and a verified Python executable:

```powershell
<python> tests/script_dispatch/run.py --byond-bin <bin> --output <evidence>
<python> tests/script_dispatch/run.py --byond-bin <bin> --output <dispatch-control> --negative-control dispatch
```

The fixture extracts the production `/process/python` dispatch body and runs it
with a counted shell adapter, without executing a real script. The dispatch
negative control removes the cooldown check and proves the fixture notices the
extra script run.
