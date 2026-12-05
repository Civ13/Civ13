# Airship maintenance probe

Native probe for `code/modules/naval/air_maintenance.dm`: deck wear and mending,
airscrew wear and swaps, the Inspect airship window's sections and job ids, and
the wear carried across a region crossing.

```
pwsh -NoProfile -File tests/resource_extraction/run.ps1 -ByondBin <byond bin> -Probe tests/airship_maintenance/probe.dm
```
