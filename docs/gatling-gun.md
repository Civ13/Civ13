# Gatling gun

Code: `code/modules/1713/weapons/guns/mg/stationary/gatling.dm`. Tests:
`tests/gatling/` (native probe and source checks, CI suite `gatling`).

The **Gatling gun** is a hand-cranked battery gun of six barrels on a wheeled
field carriage, the machine gun of the 1860s-1880s before the Maxim.

- Forged at the anvil from 45 steel under "guns" (offered from the 1873
  era), Rifling research.
- Fires .45-70 Government (the handloaded rifle cartridge, also Rifling) from
  a **Gatling magazine**: 40 rounds, made from 2 iron, Rifling research,
  filled by hand. An empty magazine keeps its name and caliber. Like every
  emplaced gun it also takes a generic ammo belt (Cartridge Ammunition).
- Crewed like the other emplaced guns (`_stationary.dm`): stand behind the
  crank with both hands free and click where to fire; wrench to free it and
  push it elsewhere. One "cranking" fire mode, slower and less accurate than
  the Maxim.
- Guns and magazines made on a civilization map come unloaded.
