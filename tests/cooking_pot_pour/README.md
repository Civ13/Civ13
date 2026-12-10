# Cooking pot regressions

- `python3 -B -m unittest discover -s tests/cooking_pot_pour`
- `python3 tests/ecology_spawning/run_linux.py . tests/cooking_pot_pour/stew_serving.dm 150` uses pinned BYOND to serve ordinary stew with held bowls from a cooking pot and a field kitchen. It checks that the stew name persists while servings remain and that the final serving restores each empty vessel's name.
- `python3 tests/ecology_spawning/run_linux.py . tests/cooking_pot_pour/dissolved_pour.dm 120` uses a held beaker to partially fill both types of cooking vessel. It checks the water limit, salt, and the exact amounts of beer and ethanol in both vessels.
