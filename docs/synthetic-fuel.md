# Synthetic fuel

From 1943 (Industrial Plastics), a coal liquefaction plant can be built from 30 steel (`code/modules/1713/coal_liquefaction.dm`). It turns coal into crude petroleum, so a land with coal and no oil can still fuel its engines through the refinery.

- **Inputs:** use coal on it to fill the hopper (up to 100), and pour water into it (up to 500 units). Set an empty barrel, or one holding only petroleum, under the outlet.
- **Power:** wire it to a powered cable. While it runs it draws 200 power.
- **Running:** use it to start or shut it down. Every minute it turns 2 coal and 10 units of water into 10 units of crude petroleum in the barrel.
- **Stopping:** it shuts itself down when the coal, water, barrel room or power runs out, and says why.
- **Barrel:** the Take Out Barrel verb hands the barrel back and shuts the plant down. Taking the plant down also leaves the barrel.
- **Art:** it reuses the petroleum refinery's sprite.
- **Saving:** the coal, water and whether it runs are saved. The barrel stays inside it. The batch timer starts again after a load.

Tests: `tests/synthetic_fuel/probe.dm`.
