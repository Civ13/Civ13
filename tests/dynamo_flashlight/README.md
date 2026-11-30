# Portable flashlight range

Cycling the Japanese dynamo flashlight's intensity updates its light at once
when lit and never makes an unlit flashlight glow (#6756). The Lights Out
flashlight stays dark until switched on and uses range 2.5 on each activation.
The ordinary modern flashlight still uses range 5 (#7965).

- Native: `python3 tests/ecology_spawning/run_linux.py . tests/dynamo_flashlight/probe.dm 300`
