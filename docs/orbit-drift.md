# Free heading and drift in orbit

Things floating free in orbit, such as module pods and satellites, can face
any angle and move any way by pixels instead of hopping whole tiles. The core
is `code/modules/space/orbit_drift.dm`; its probe is
`tests/orbit_world/drift_probe.dm`.

## Model

- **Heading**: whole degrees clockwise from north, `orbit_heading` on
  `/obj/structure` (saved). `set_orbit_heading()` normalises it and calls
  `orbit_heading_drawn()`, which turns the sprite; objects with their own
  transform override that hook.
- **Velocity**: `vel_x`, `vel_y` in pixels per second on a
  `/datum/vehicle_offset/drift` (`drift_body()` makes it). Space has no drag:
  a `push(px, heading)` keeps the body coasting until a `brake()`, a
  counter-push or a bump. `ORBIT_DRIFT_MAX_SPEED` caps it.
- **Spin**: degrees per second. `twist()` adds a free spin; `turn_by(deg,
  rate)` is an RCS turn that stops by itself on the asked heading.
  `ORBIT_DRIFT_MAX_SPIN` caps it.

## Movement

The drift is a `/datum/vehicle_offset` (see `docs/vehicle-offset.md`): each
step turns velocity into a pixel advance, `pulse()` writes the sub-tile
offset and runs the whole-tile step when the offset passes half a tile, so
tiles stay the truth for contents, saves, collisions and docking. A refused
tile (`can_cover()`) zeroes that axis of the velocity and calls
`orbit_drift_bumped(dir, speed)` on the body; bodies with a bigger footprint
(pods) override `can_cover()`.

It steps every tick while a player is within view range and once a second,
by the same distance, with nobody near. It stops stepping at rest and calls
`orbit_drift_stopped()`.

## Saves

Velocity and spin are runtime only. A save squares every drifter on its tile
(`vehicle_offset_snap_all()`); a drift caught by a save waits it out and goes
on. After a reload a body starts at rest, facing its saved heading.

## Helpers

`orbit_heading_normal()`, `orbit_heading_delta()` (short way round),
`orbit_heading_cardinal()` (square within `ORBIT_HEADING_SQUARE` degrees,
used for docking) and `orbit_heading_name()` (compass name).

## Module pods

`code/modules/space/orbit_pods.dm`. A pod drifts on a
`/datum/vehicle_offset/drift/pod`, whose `can_cover()` checks the whole 5x5
footprint (`orbit_pod_blocker()`). Its RCS menu (`orbit_pod_steer()`, at the
pod, an orbit console or the station steward) turns it to a heading, turns
45 degrees, pushes ahead or toward a heading, or brakes to a stop. Propellant:
one unit per `ORBIT_POD_DV_PER_UNIT` (16) px/s pushed or braked, one per
`ORBIT_POD_TURN_PER_UNIT` (45) degrees turned. A bump faster than
`ORBIT_POD_RAM_SPEED` (24 px/s) buckles its frame; slower ones just stop it
that way. Hard docking needs the pod at rest, square to a cardinal heading
(within 5 degrees) and within 4 px of its tile. The sprite is
`icons/obj/orbit_pod.dmi` (160 px, centred with `pixel_x/y = -64`).

## Magboots

- A person wearing magboots with the mag-pulse on can clamp onto a pod's hull
  (click the pod, or drag yourself onto it). They are buckled to it and
  carried by its drift; the movement keys fly it (`relaymove()`, routed from
  `mob_movement.dm`): forward pushes 8 px/s, back brakes 8 px/s, left and
  right turn 15 degrees, and Ctrl with the left or right arrow strafes 8 px/s
  sideways off the heading (`rider_face()`, hooked from `/mob/proc/facedir`),
  each at the same propellant rate as the menu (a fraction of a unit). Resist to let go. The rider faces the side nearest
  the pod's heading.
- On an orbit world a magbooted person never pushes off into space: a step
  whose destination has no handhold within reach is refused
  (`/turf/floor/space/orbit/Exit()` in `orbit_eva.dm`), so they walk along
  hulls and around corners instead. A pod's whole footprint counts as a
  handhold (`orbit_pod_hull_at()`).

## Satellites

- A satellite launched from a ground world (`satellites.dm`) is still
  recorded in its ground station, and with an orbit world in the shard group
  it also flies up as a freight payload with a `satellite` field and no cargo
  (`orbit_satellite_send_up()`, `orbit_freight.dm`). It arrives as
  `/obj/structure/orbit_satellite` in the arrival lot, facing 180 degrees
  (the world below). Survey orbiters stay ground-only.
- It points while its heading is within 20 degrees of 180 and it is not
  spinning. The orbit world's shard status carries `satellites` (id and
  `ok`); a ground station keeps each satellite's id in `sat_ids` and
  `talks_to(kind)` drops a satellite reported off pointing. With no word, a
  satellite counts as pointing.
- Anyone beside it can shove it; a drifting pod that bumps into it knocks it
  spinning. With its attitude hold on it corrects shortly after: 1969 kinds
  burn one unit of RCS propellant (40 unit tank, refilled with rocket
  propellant) and brake any drift; 2013 kinds (navigation, data relay) turn on
  gyroscopes for free but cannot brake. Only its party may switch the hold,
  point it or refill it.
- Saved: kind, id, home, party, heading, propellant, hold. Sprites in
  `icons/obj/orbit_satellites.dmi` (64 px, `pixel_x/y = -16`).

## Station attitude

- Each station has an attitude in the orbit registry (`attitude_error`,
  degrees off its proper facing; `attitude_rate`, degrees per minute; both
  plain numbers per party, next to `altitudes`), stepped with the hazard
  clock in `orbit_upkeep_step()` (`orbit_attitude.dm`).
- Knocks (`orbit_attitude_knock()`): a capsule docking at a berth (6), each
  reboost burn (8), a pod released or hard docked in the station's lot
  (4), debris through the hull (12), each in degrees per minute either way.
- Hold (on by default; switched only with the steward's "Attitude hold"
  button): powered control moment gyroscopes (2013) take off 6 deg/min of
  spin and 0.5 degrees of error per second each, for free; RCS jet clusters
  (1969) take off 30 deg/min and 2 degrees per second, at one unit of rocket
  propellant per 10 of either (100 unit tank).
- With nothing fitted, or nothing working, the station's own stiffness takes
  1 deg/min of spin off a second, so a knock ends in a station turned off its
  facing but steady rather than one turning for ever; and a station with no
  gear at all is never shut out of its own berths, since the jets and
  gyroscopes it needs have to come up through them.
- Penalties: fixed solar wings give `cos(error)` of their output, tracking
  arrays lose output only past 45 degrees (`orbit_sun_share()` hook in
  `modern_generation.dm`); a reboost climbs `cos(error)` of its 20 km (at
  least a quarter); past 15 degrees off, or turning faster than 10 deg/min,
  the station is badly off: its berths are not advertised, a capsule bound
  for one flies to open orbit, pods cannot hard dock, and the crew and the
  steward are warned. The steward reads it by voice ("steward, attitude").
- Sprites `rcs_jets`, `rcs_jets_firing`, `gyroscope`, `gyroscope_on` in
  `icons/obj/orbit_drift.dmi`. Probe: `orbit_attitude_checks()` in
  `tests/orbit_world/probe.dm`.

## Turning sky

`code/modules/space/orbit_sky.dm`. The map stays square on the screen; a
player reads a craft's turn from the sky behind it.

- **Reference** (`orbit_sky_reference()`): clamped to a pod, the pod's
  heading and the way it drifts; in a station's lot, the station's attitude
  error as a heading; anywhere else on the orbit world (out in open space),
  0. Off the orbit world there is no sky.
- **Backdrop**: stars and sun turn against the reference heading (a craft
  turned 30 degrees clockwise sees the sky 30 degrees anticlockwise); the
  edge of the world below stays at the bottom of the view and is never
  turned, so the sun sets behind it when the turn carries it down there. The
  sun shows only while `orbit_sunlit()`.
- **Compass**: at the top middle of the screen while clamped to a pod or on a
  station's lot. North on the dial is north on the map (for a station, its
  proper facing); the red needle is the heading and the green arrow the way a
  pod drifts (hidden under 1 px/s). It hides with the other controls while
  looking into the distance.
- **How it is drawn**: vacuum turfs (`/turf/floor/space/orbit`) are on
  `SPACE_PLANE`, under every other plane. A client with a sky holds two plane
  masters of its own (not `/obj/screen/plane_master` subtypes, so no other
  HUD gets them): one keeps `SPACE_PLANE` as the mask `orbit_space` (still
  drawn underneath and still clickable: a hidden `*` target or a plane master
  with no mouse opacity would leave open space unclickable), the other cuts
  the sky on `PARALLAX_PLANE` to that mask. The sky therefore covers exactly
  the vacuum the client is sent;
  hulls, floors and everything on them cover it, and line of sight and
  lighting treat it as they treated the space tile. A client without a sky
  sees the plain space tile as before. Anything drawn on a vacuum turf itself
  (a turf overlay) is hidden under the sky.
- **Past the edge of the map**: there are no turfs there, and near an edge
  (or with the map turned, wherever an edge came into the picture) that part
  of the pane was black: a strip along the side, a wedge past the limb (seen
  in Dream Seeker, 2026-12-07). Two things made it black, and each alone is
  enough. No vacuum is drawn there, so the sky's mask is empty. And no
  lighting overlay is drawn there: the light-only plane
  (`LIGHTING_MASK_PLANE`, `code/_onclick/hud/plane_master.dm`) turns every
  pixel that nothing covers opaque black and multiplies the picture by it.
  That rule keeps unseen turfs black; past the edge it blacked the sky out
  whatever the mask held, which is why carrying only the vacuum outward (the
  first try) changed nothing on the screen. So:
  - a client with a sky holds images on the edge turfs within 40 tiles of its
    eye (`orbit_sky_edge_images_near()`, from a table made once a level by
    `orbit_sky_edge_table()`), one a side, each a tile wide and 40 tiles
    outward (a 40-tile square at a corner), black on `SPACE_PLANE`, which is
    part of the mask, with no mouse. They are worked out again when the eye
    has moved 8 tiles; out in open space there are none (every client used to
    hold all 16,008 of the 2000x2000 plane, a light cell and a black one for
    each edge side);
  - the sky's vacuum light (`/obj/screen/orbit_sky/vacuum_light`) lays the
    cell a lighting overlay draws over open ground that no lamp reaches
    (`orbit_sky_edge_light()`: no light of its own, the daylight in the
    constant row, full alpha) on the light-only plane across the view, cut
    to the mask, so it lights the vacuum and the black past an edge alike.
    Open vacuum has no lighting overlay of its own since the flat orbit
    (`lighting_never`), so before it the whole sky and everything out in
    open space was black and only lit tiles showed (Dream Seeker,
    2026-12-19). The separate light cell past each edge side is gone. A
    client whose sky is off still sees open vacuum black.

  Both turn with the map where the map turns (both planes are among the
  turned ones). They are client images and screen objects: nothing is on the
  map and nothing is saved. A lamp by the edge does not light the sky past
  it. Not yet seen in a client: the sky over open vacuum after this fix.
- **Size**: the 480 px sprites are enlarged in whole steps to cover the
  view's diagonal (`orbit_sky_scale()`: 2 for the 21x15 and 15x15 views), so
  no turn shows an edge. The limb's sprite ends 162 px under the limb's top,
  which a wide view turned to its diagonal passes (35x25 by a few pixels),
  so the world's body goes on under it: the `body` state is the same ground
  drawn on for another 480 px, a screen object of its own whose transform
  is the limb's after a step of one sprite down (`orbit_sky_body_matrix()`).
  It is not an underlay: an underlay's `pixel_y` is not scaled or turned
  with its owner's transform, so it showed as a square of the world out in
  the stars once the sky turned. `orbit_sky_covers()` says
  whether a point of the view is covered, and the probe holds the edges of
  the 21x15, 15x15, 25x25, 29x29 and 35x25 views to it at every heading.
- **No border**: the client adds a border to the map for a large icon that
  reaches past the view, and it counts whole tiles and the icon's own size
  only - pixel offsets and transforms are left out (DM reference, "HUD /
  screen objects", "Outside the map"). The 480 px sprites are therefore
  placed at `CENTER-7,CENTER-7`, in tiles. Placed at `CENTER:-224,CENTER:-224`
  they were drawn in the same spot, but the client took them to reach 14
  tiles east and north of the middle tile and made the 21x15 view part of a
  25x22 map; stretched to fit, the picture then filled only the lower left
  of the pane (seen in Dream Seeker, 2026-12-07). `orbit_sky_spill()` works
  out the border a screen_loc makes, and the probe holds every part of the
  sky and compass to none. Nearly every screen object is `TILE_BOUND` (the
  default for atoms here) and counts as one tile whatever its icon, but its
  own tile past the view is a border all the same.
- **Cost**: `orbit_sky_tick()` runs once a second from a startup timer and
  returns at once off the orbit world. It reads each client's reference and
  sends new transforms only when the heading, drift, view or day changed; the
  client turns to them over the second with `animate()`. A turn longer than
  90 degrees goes by way of its middle. Clamping on or letting go updates at
  once (`orbit_sky_refresh()` from the pod's `post_buckle_mob()`).
- The "Turning sky and compass in orbit" preference turns it off for one
  player. Nothing is saved.
- Sprites: `icons/mob/screen/orbit_sky.dmi` (`stars`, `limb`, `body`) and
  `orbit_sky_small.dmi` (`sun`, `compass`, `compass_needle`,
  `compass_drift`). `tests/sprites/preview_orbit_sky.py <png>` lays them out
  as the HUD does, for review without a client. Probe: `orbit_sky_checks()`
  in `tests/orbit_world/probe.dm`.

## Map turn (prototype, off)

`code/modules/space/orbit_map_turn.dm`. Plan step 6, built to be judged, not
shipped: it is kept only if a click still hits what the player sees under the
pointer. No player has it. The debug verb "Orbit Map Turn (prototype)"
(`R_DEBUG`, orbit world only) switches it on for the client that used it;
nothing is saved and there is no preference. The same switch with no dialogs
is the verb `orbit-map-turn`, typed on the command line (also as an observer)
or in a macro: `orbit-map-turn heading 30`, `on`, `off`, `follow`,
`clicks auto|client|server`, `about tile|eye|scroll|middle`, `grow`,
`pod image|offset|off`, `rider`, `tell`, `report`, `pane`, `help`. The
operator API can call `orbit_map_turn_run("<command>")` on the client, which
returns what it told the player.

- **What turns**: clamped to a pod, the pod is drawn upright and the rest of
  the map turned against its heading about the pod
  (`orbit_map_turn_angle()`). Aboard a station the map already is the
  station, so only the sky turns. The verb's test heading stands in for a
  pod's heading anywhere on the orbit world (`orbit_sky_reference()` reads
  it), so clicks can be tried without a pod.
- **With the sky**: the stars already turn against the same heading in screen
  space, so map and stars turn as one world around an upright craft. The
  sky's own plane (`PARALLAX_PLANE`) is therefore not turned - turning it too
  would turn the stars twice - and the limb (the world below) turns with the
  stars.
  The vacuum mask on `SPACE_PLANE` is turned, so the sky is cut to the vacuum
  as it is drawn. The sky is laid out for the view the player sees
  (`client.shown_view()`), so it does not change size when the view grows.
- **How it is drawn**: one matrix on the plane master of every world plane
  (`orbit_map_turn_planes()`): the HUD's own masters where it has them, the
  sky's `space_mask`, and `/obj/screen/orbit_sky/map_plane` masters made for
  planes that have none. Not turned: the HUD (nothing at or over
  `HUD_PLANE`, which is where the compass is), the black backdrop, the sky's
  plane and hidden mask masters (`*` targets). While the root tree
  compositor holds the game plane (trees in view), or the HUD is being
  edited, the map stays square.
- **When it turns**: a pod's heading is drawn a whole degree at a time with
  no animation (`orbit_heading_drawn()` sets the sprite's transform), so the
  map must not animate either or the pod looks tilted until the map catches
  up. The pod calls `orbit_map_turn_follow()` each time its heading or its
  drift offset is drawn, and the rider's map and sky are set at once, in the
  same tick. Only clamping on, letting go and the test heading turn over
  time, as the sky does. Every other client's sky still follows once a
  second.
- **The pod, upright**: in a real client that was not enough. The pod was
  seen tilted for the length of every turn and square again after it, in
  every "Turn about" reading. The server sets the pod's transform and the
  masters' in the same tick with no animation on either, but they go to the
  client by different routes (an appearance on the map, an `animate()` on a
  screen object), and nothing makes it draw both in one frame. A pod that
  turns does so by a step every tick, so one of the two running a frame
  behind the other shows as a steady tilt of one step for as long as the
  turn lasts and none once it stops, which is what was seen; that is the
  likely cause, not a proven one. So the rider is no longer shown the turned
  sprite: while their map carries the pod's whole turn and no turn over time
  is in hand (`orbit_map_turn_shows_upright()`), `show_pod()` gives their
  client an image over the pod that replaces its sprite (`override`),
  ignores the pod's own transform (`RESET_TRANSFORM`) and is drawn on
  `ORBIT_POD_UPRIGHT_PLANE`, which has no master and so never turns. The pod
  is then upright in every frame whatever arrives when, and only the world
  turns. A turn over time (clamping on) is still drawn with the pod's own
  sprite, which is on the turning plane and turns with it; letting go takes
  the image away while the map still stands at the pod's heading, so the
  sprite takes over where the image stood. Everybody else sees the pod as
  before. A click on the image is a click on the pod and is never remapped.
- **The rider, upright**: the owner's test of that showed the pod upright
  and in the middle, and the rider not: on the game plane, they were drawn
  at the map's angle and up and left of the pod's middle (the plane turns
  about a point a few pixels from where the client draws them). So the rider
  is drawn with the pod and not with the world. For as long as the pod's
  image is shown, `show_rider()` gives the same client an image over its own
  mob: it replaces the mob's sprite (`override`, so nothing else has to hide
  it and nobody else sees a change), takes no transform (`RESET_TRANSFORM`
  and none of its own), is on `ORBIT_POD_UPRIGHT_PLANE` over the pod, stands
  on the pod's middle (`orbit_map_turn_rider_offset()`; the rider is on the
  pod's tile at the pod's drift offset, so only the mob's own pixel offsets
  are taken back) and faces north on the screen, the pod's forward, whatever
  side of the map the rider faces. Its look is the mob's appearance, copied
  when the image is made and again whenever the mob's appearance is another
  one: `rider_look_again()` compares the two every 2 deciseconds while the
  image is shown, which is one comparison and no copy while nothing changed,
  so clothes and things in hand follow within a fifth of a second. It goes
  with the pod's image: on letting go, during a turn over time, with "Upright
  pod: off", and when the prototype is switched off. "Upright rider: on/off"
  in the verb turns it off alone. A click on it is a click on the rider.
  The plane is under floors and the game plane: the rider stands on the pod
  as before, but a loose thing floating under the pod is drawn over it.
  The rider's own sprite is on the game plane and still turns with the
  world, as it did before. The verb's "Upright pod" choices are `image`
  (default), `image with its own offsets` (the image carries the pod's
  `pixel_x`/`pixel_y` itself, for a client that does not add the pod's) and
  `off` (the pod's own turned sprite, to compare).
- **About the pod**: the matrix is `orbit_map_turn_matrix(angle, pivot,
  back)`: the map is turned about the pod's drawn place, which is left
  `back` from the middle. Where the client draws the pod is the open
  question (see below), so the verb has four readings, "Turn about": `tile`
  (default: the camera stands on the middle of the rider's tile, so the pod
  is its drift offset `step_x`/`step_y` from the middle, and it is left
  there, because that is where the upright image is drawn), `eye` (the camera follows the rider's
  offset inside each plane, as the BYOND reference says of `client.eye`, so
  the pod is in the middle already), `scroll` (the camera follows the
  offset, but scrolls the planes after their masters have turned them) and
  `middle` (no pod: the middle of the view). A turn that moves the pod
  fades the shift in over the first 15 degrees (`orbit_map_turn_blend()`),
  so a square map is never shifted off its tiles; one that leaves the pod in
  place shifts nothing when square and is not faded
  (`orbit_map_turn_share()`). With rider and pod on the same offset, as
  they always are, `tile` and `scroll` now give the same matrix and differ
  only in where a click is taken to land, and `eye` gives the same matrix
  as `middle`.
- **The corners**: a turned picture needs tiles past the view's rectangle.
  For a whole ride (clamped to a pod, or with a test heading), at a square
  heading or not, `client.view` is grown to a square of the view's diagonal
  plus three tiles, each side as odd or even as the view's
  (`orbit_map_turn_view()`: 21x15 becomes 29x29, 15x15 becomes 25x25), and
  dropped back when the rider lets go and the map is square again
  (`wants_view()`). It used to drop at every square angle, and each drop and
  regrow moved the picture and the HUD. The three tiles: a pod is drawn up
  to half a tile off the middle each way, and a map turned about it there is
  carried up to twice that (46 px) off the middle; one spare tile left 19 px
  a side. A pane wider (or taller) than the view stretched to fit shows map
  past the view once the view grows at the fixed zoom, so the diagonal is
  the larger of view and pane each way (`orbit_map_turn_pane()` from the
  pane's size and the drawn tile size): a 25x15 view in a pane showing 30x17
  tiles grew to 33x33 and left black wedges in the corners when turned
  (Dream Seeker, 2026-12-19); it now grows to 39x39, again when the pane
  changes shape, and the sky is laid out for the 30x17 the pane shows
  (`seen_view()`). A grown view past 41 tiles a side is not made.
  View and zoom cannot be set in one step in BYOND: the view goes with the
  map, the zoom is a skin setting sent by `winset()`. They go in an order
  in which every frame between is the right size: the zoom is fixed and the
  client has answered a `winget()` sent after it (same picture), then the
  view is grown while the map is still square (same picture, more tiles),
  and a tick later the first turn is drawn (`view_pending()`, `waited()`).
  Three things keep the picture and the HUD where they were:
  - the map control's zoom is fixed, once, at the zoom it had stretched to
    (`winget` of `view-size`, `winset` of `zoom`): a map larger than the
    control is then cut off at the control's edges with its middle in the
    middle, and not shrunk to fit. A player who already uses a fixed icon
    size is left alone. The zoom is fixed again when the pane changes size
    and given back when the prototype is switched off;
  - `client.view_shown` holds the view the player still sees, and the HUD
    layout, storage windows, Fit Viewport and the sky lay themselves out for
    `client.shown_view()`;
  - every screen object whose `screen_loc` names an edge of the view
    (`WEST`, `EAST`, `SOUTH`, `NORTH`) is moved in by the tiles added on that
    side (`orbit_map_turn_loc_shift()`), by a sweep
    that runs when the HUD is laid out and every 0.2 s while the view is
    grown, and is put back when it drops. `CENTER` stays the middle. Plain
    tile numbers count from the lower left of the whole view, so the sweep
    leaves them alone (they come from the pointer, which already counts in
    the grown view), but they move with the view: by the added tiles when it
    grows and back, kept inside the smaller view, when it drops
    (`orbit_map_turn_loc_tiles()`). Left where it was, the hover label last
    written at the pointer lay past the east edge of the smaller view; the
    client added a border for it and the map, stretched to fit again, was
    drawn smaller with black down the right until the label next moved (seen
    in Dream Seeker, 2026-12-07, after every switch-off). The label is also
    cleared and put back at its own place at each change of view, and while
    the view is grown it is kept inside the part the player sees. A moved word keeps whole tiles as
    tiles (`NORTH-1:-6` becomes `NORTH-9:58`, a tile short with 32 to 63
    pixels to make it up, a form nothing else writes): written as pixels
    from the edge, an icon larger than a tile would count as reaching past
    the view and make a border, which slides the cut-off picture.
  The verb's "Report the map pane" prints the pane's size, the size the map
  is drawn at, the zoom and every screen object that makes a border; "Off"
  prints the same 1.5 s later, once the zoom is let go and the pane refitted,
  and dropping the view warns at once if anything on the screen lies past it.
- **Switching off**: `Destroy()` squares the masters, drops the view and puts
  the HUD back in the same tick (the zoom still fixed, so the picture does
  not change), lets go of the zoom 0.2 s later and refits the pane. It also
  clears the client's own reference, so a turn deleted directly leaves none
  behind. A turn whose reference was nulled without deleting it (an operator
  setting the var) still holds the view and the zoom; the client remembers
  the turn made for it (`orbit_map_turn_made`) and every sky update deletes
  one that is no longer its own (`orbit_map_turn_tidy()`), or, with no turn
  at all and the view still grown, drops the view back itself.
- **Clicks**: the server cannot see the picture, and whether Dream Seeker
  allows for a plane master's transform when it picks what is under the
  pointer is not known here. Every click on the map is therefore checked from
  its `screen-loc` against both readings: the tile there in the turned
  picture (`seen`, the point turned back about the pod) and
  the tile there in a square one (`flat`). The pointer counts pixels in the
  whole grown view, so the same sums hold in it. The verdict is `client` (the
  client followed the turned picture), `flat` (it read a square one), `same`
  or `neither`. Modes: `auto` sends a `flat` click to the top thing on the
  seen tile and leaves the rest alone; `client` never touches a click;
  `server` always remaps. A click in a corner that an ungrown view leaves
  empty goes to nothing. `icon-x`/`icon-y` of a moved click are the spot
  inside the
  seen tile. The same check runs for a mouse press and both ends of a drag.
  The verb says in chat what each click did and keeps counts. The hover label
  is left as the client reports it, so it names what the client itself takes
  to be under the pointer.
- **Limit of a server remap**: it knows the tile, not the pixel. It picks the
  top mouse-opaque thing on the seen tile (or a pod whose hull covers it), so
  a click beside a small item on the same tile hits the item, tall sprites
  that overlap a neighbouring tile are missed there, and things seen through
  open space on a lower deck are not reached. If the client reads a square
  picture, tiles can be made right but objects only roughly.
- **Seen in a real client** (Dream Seeker, 2026-12-07): the turn itself
  looks right. The picture did not fill the pane; that was the sky's border
  (see "No border" above), which is there with the prototype off too: the
  screenshot shows the 21x15 view at 45 px a tile in the lower left of a
  25x22 map, in a pane that fits 66 px a tile. Worked out from that, not
  seen: while the view was grown the same border made the map 28x28, a tile
  more than the view on the east and north, so the cut-off picture stood
  half a tile off the middle.
- **Seen in a recording of the same build, before the border fix**: the pod
  tilted during every turn (see "The pod, upright"); in `tile` the picture
  jumped at square headings (the view dropped and regrew; in the source only
  heading 0 does that, 90, 180 and 270 keep a turned map, so if those jumped
  too the cause is not found); `middle` showed one frame of a small picture
  when first applied (taken to be the grown view drawn before the fixed zoom
  was in place, hence the order above); `eye` and `scroll` left black areas.
  The border (fixed since, in the sky) accounts for black along the top and
  right in every reading, not for those two alone, and nothing in `eye` can
  add to it: for a rider `eye` sends the very matrix `middle` does, so black
  seen in one and not the other came from the state of the view at the time
  and not from the reading. `scroll` turns the map about a point off the
  middle and could by itself bare up to 26 px in a corner at some angles
  with one spare tile, more with the picture half a tile off the middle as
  the border left it; the three spare tiles now cover that. Neither
  reading's matrix was changed.
- **Not checked in a real client** (no Dream Seeker where this was written;
  the probe has no client):
  - that a map larger than its control at a fixed zoom is cut off evenly
    with the middle in the middle, and that the zoom read back matches the
    stretched one to the pixel (display scaling may differ). If not, the
    picture changes size or slides when the map starts to turn;
  - that the view, the moved HUD and the zoom reach the client together. A
    frame of HUD in the wrong place may show when the view grows or drops;
  - that the upright pod stands exactly where the pod's own sprite did. It
    rests on an image attached to an atom being placed as an overlay is,
    from the atom's own `pixel_x`/`pixel_y` (the image's are 0). If it is
    drawn 64 px up and right of the rider, images do not take the atom's
    offsets: choose "Upright pod: image with its own offsets";
  - that the override hides the turned sprite and that the image is upright
    through a whole turn;
  - the same for the rider: that they stand upright on the pod's middle
    through a turn and a drift, their back to the player, with no second,
    turned copy of them; that clothes, a thing taken in hand and a thing put
    down show on them within a moment; that a click on them reaches them;
    and that they are their own sprite again on letting go. A rider drawn
    off the middle by their own `pixel_x`/`pixel_y` means the client does not
    add a mob's offsets to an image over it, as it does a pod's;
  - which "Turn about" reading keeps the map from sliding under the pod;
  - that the pointer's `screen-loc` counts from the corner of the grown view
    when part of it is cut off;
  - why the first recording showed the compass inside the turned picture.
    It is on `HUD_PLANE`, which has never been turned, so nothing here
    explains it.
- **Known to break while turned**: movement keys still move by map
  directions; chat bubbles and other map text turn with the map; the
  upright pod and rider are not lit or darkened by the lighting plane, and a
  rider lying down or scaled is drawn standing at full size; screen effects
  drawn on world planes (weather fog, lightning) turn with the map; code that
  reads the pointer's raw screen position itself (football aim) is not
  remapped; a click made part way through a camera glide can be a tile out.
  In the grown view: HUD placed by tile number without the layout (vehicle
  dials, the bottom hover line) is not moved in and is cut off; a look into
  the distance or a scope sets its own view, which is grown from on the next
  sweep, and its camera shift is not allowed for in the corners; the Icons
  menu stretch setting flashes the picture small before the zoom is fixed
  again; a client that disconnects while the prototype is on keeps the fixed
  zoom in its saved skin (Icons > Stretch to fit puts it back). The view
  takes 2.7 times the tiles (841 for 315) for the whole ride.
- Probe: `orbit_map_turn_checks()` in `tests/orbit_world/probe.dm`.

## Plan

1. This core.
2. Module pods turn and thrust at any angle; magboots clamp a person to a
   pod's surface and keep them from stepping off any surface into space.
3. Satellites as objects in orbit whose pointing affects their ground link.
4. Station attitude hold: knocks, drift penalties, RCS jets and gyroscopes.
5. The sky turns around the crew aboard a turned craft, with a heading
   compass (the map itself stays square).
6. Prototype: turning nearby objects around the crew as well ("Map turn"
   above: built, off; a first look in a real client found empty corners, a
   pod off the middle and a late turn, which are answered above and wait
   for a second look).
