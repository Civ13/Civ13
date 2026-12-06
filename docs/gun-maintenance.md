# Firearm maintenance and configuration

Unload the chamber and internal ammunition, remove the magazine even when empty,
and unload any attached grenade launcher before working. Hold the gun and carry the
part: in a hand, a worn slot, or a bag you hold or wear (`configuration_part_carried`).
Work takes 15 ticks and cancels if access, compatibility, tools or ammunition change.
A gun under work cannot fire or reload.

Optics and optic rails require a screwdriver in your inventory. Underbarrel grips
and launchers require an adjacent anchored firearm maintenance bench. Compatible
bayonets and suppressors use hand installation. Integrated iron sights stay
installed. Removed parts go to a free hand, then into a bag the user holds or
wears that takes them, and only then to the floor (`configuration_return_part`).
Remove an optic before removing its adapter.

### Inspect Weapon window

**Inspect Weapon** (also opened by **Field Strip** and **Gun Parts**) is the
`weapon_inspect.tmpl` screen (`tgui/src/interfaces/WeaponInspect.tsx`, designed
by Fable) fed by `weapon_inspect_data()` in
`code/modules/1713/weapons/weapon_inspect.dm`. It draws the gun's current
picture with a marker per socket (positions from `weapon_inspect_anchor()`,
overridable per type with `inspect_anchors`); players drag a carried part onto
its socket to fit it, or drag a fitted part to the tray to remove it, with
click and keyboard paths too. It shows the gun's status, what working on it needs, each attachment socket
(optic, rail adapter, muzzle, underbarrel) with a Remove button, every carried
attachment with Fit and either a stat preview or the reason it can't fit, and,
on modular guns, the internal parts. Reasons come from
`configuration_incompatible_reason` (fits this gun at all) and
`configuration_block_reason` (can this person fit it now);
`configuration_compatible` is `!configuration_incompatible_reason`. Previews use
`configuration_stats_for`, the same pure proc `recompute_configuration` uses,
so a preview always equals the result. Buttons are requests; the window's
`ui_act` re-checks and then calls `install_configuration`,
`remove_configuration` or `firearm_panel_act`.

The dovetail-to-Picatinny rail adapter provides one physical optic interface on a
gun with a native dovetail scope mount and no native Picatinny mount. It needs an
empty optic slot. It accepts one Picatinny optic, stored inside the rail; it adds
no second optic slot and cannot host another adapter. It does not change caliber,
magazines, ammunition, suppressor fit or underbarrel mounts.

Craft the rail from **2 steel**, using the existing **Tools** crafting menu after
**Gunsmithing**, in eras **6 through 8**. Crafting takes **120 ticks**. The icon is
hand-authored pixel art; the preview below uses those exact sprite pixels.

![Dovetail-to-Picatinny rail sprite](images/gun-rail.png)

Parts retain their existing ergonomics factors. Weight is the gun's baseline plus
the rail (0.15) and nonnegative part weights. Effective ergonomics are baseline
times the existing part factors, divided by `1 + added weight / max(1, base weight)`.
The existing firing dispersion calculation uses this ergonomics value. These are
game balance values, not real-world performance claims. Reassembly and load hooks
recompute from the saved baseline, preventing accumulated multiplication errors.

A cleaning kit works on projectile firearms other than bows from **50% condition
up to, but excluding, 80%**, restoring **80%** after 100 ticks. Worse damage needs
the firearm maintenance bench. The bench keeps its existing **25 condition** repair
and **1 maximum condition** cost, taking 180 ticks. Health must remain positive;
broken firearms are not resurrected. Damage during work cancels the repair.
Existing shot wear, jams and health checks continue to use native condition.

## Verification

`tests/gun_configuration/run.ps1 -ByondBin <516.1681-bin>` executes production
configuration, maintenance, firing dispersion and native save/load bodies in a
bounded temporary world. Startup, selected waits and inventory are fixture adapters;
the check does not establish human UI, live multiplayer or production crash behavior.
`-NegativeControl` omits completion ownership validation in a temporary source copy
and must be caught by the dropped-part regression. CI runs both checks on game changes.
The parts use gun-owned contents and bounded inventory scans, with no new timers.
