# Tilted view (playable 2.5D)

`code/modules/free_view/tilt.dm` and `solid.dm` tilt the freely turned view (`free_view.dm`), so the player sees the land from
above at an angle and still plays on the real map. **Tilted View** (OOC tab) turns it on and off. It is off by default, and
sends nothing while it is off. A map with `tilted_view = TRUE` gives it to everybody who comes in (`tilt_first.dm`), and remembers for
the round who turned it off. `tilted_bearing` is what it starts with at the top of the screen: 45 on Outbreak, so streets run to
the corners. The small 2.5D window of the side view ([side-view.md](side-view.md)) is separate.

## The picture

- The ground's planes are turned, then squashed to `TILT_SQUASH` (0.625) of their height. With P for the two together, what
  stands gets the inverse of P about its foot, and a height is put in as the inverse of P times (0, height). It can't be a pixel
  offset, since the planes would turn and squash that too.
- A storey is 64 pixels (`TILT_STOREY`), two tiles, so a picture 64 pixels tall stays under the floor above.
  An upper floor shows the picture of what is laid on it (`floor_piece()`), and a door its own.
- Walls and roofs have one colour with a picture of what they are built of multiplied over it (`walls_raised.dm`): bricks, planks,
  shingles and so on, named by `tilt_texture()`. Windows come from the same icon, `icons/effects/tilt_walls.dmi`, which
  `tests/sprites/create_wall_sides.py` draws. A ground source can say in `wall_style()` what the walls at a place look like from
  outside and from a room, as Outbreak's towns do.
  That picture brightens whatever is behind a half see-through wall (the client adds it to what is there), so a covered piece keeps
  its light on a face of its own (`tilt_cover()`) and is drawn as one picture while it fades (`tilt_gather()`).
- A door that is open, or in a wall that is cut away for the player, stands by itself (`door_pieces()`). In a whole wall its
  frame is at the wall's outer face (`door_framed()`), beside a cut one in the middle of it. Over an open one the wall goes on.
  Its frame takes the place of the wall that was drawn round it, so whoever calls `solid_look()` takes the pictures in its
  list `gone` from the player's screen, or they stay there for good.
  A door that swings shut is drawn shut from the start (`door_looks_shut()`), and one that opens is drawn open in the tick that
  one can pass it (`door_show()`), not with the view's next look.
- Everything with a height is on `TILT_PLANE`, over the light and in order of depth (`tilt_layer()`). Walls, upper floors and
  roofs blend the light of their tile's corners (`piece_shade()`), so it runs on from tile to tile without a step. Furniture takes
  the mean light of its tile. What lies on a raised piece resets its colour, but BYOND still hands it the opacity row of the
  piece's colour matrix, so that row stays plain.
- `TILT_PLANE` itself is only moved, never turned or squashed (`straight.dm`), so a picture on it is resampled once and its
  pixels stay sharp at every bearing. Code still makes a picture's matrix as if the plane turned (the inverse of P, above), and
  hands it to `run_shown()` or `run_upright()`, which put it on the straight plane. A picture that is given its matrix any other
  way ends up in the wrong place. Leaning on a course and a deck carrying what stands on it keep the plane straight: the
  pieces are put in their new places through `run_shown()`, so sails and cabins stay sharp while she sails. Only while a
  vehicle comes about by a quarter turn (`swings`, `swing_tiles`) does the plane turn with the ground as before
  (`straight_hold()`).
- Move the client's own `pixel_x` and `pixel_y` over time with `client.free_view_pan()`, never with `animate()`. The ground turns
  about the middle of the window, so the plane has to move along or buildings slide off their ground. The client can also take two
  or three times as long over such an `animate()` as it was told, so the proc tells it anew each tick. A sudden change of the two
  needs nothing.
- The client swings a turning matrix round, but moves a picture in a straight line. So the ground is turned in short straight
  steps while the plane is straight (`free_view_between()`); otherwise things would slip over it. Each step costs the client
  time, which is why a slow tip has at most `TIP_PIECES` of them.
- The order of depth changes for everything at once while the view turns. Sent as it changes, it is more than the client can
  take, so each picture has its layers for the whole leg of the turn in its own movement (`order.dm`). What is made in the middle
  of a leg goes through the rest of the same steps (`leg_rest()`): other steps would leave gaps and put floors over feet.
- A picture made while the view turns is late by whatever the server and the client are behind, so as few as possible are. A leg
  ends where other sides of things come to face the viewer (`leg_sides()`), and what those show and cut away is made before the
  next one begins. A tile that is read again keeps the pieces that are the same (`raised_keep()`).
- A look works out what is cut away (`look_cut()`) before it goes over the things in sight, since what stands on an upper floor
  is shown or left out with that floor.
- Somebody who walks is ordered by the nearer of the two tiles until they arrive (`order_slide_rows()`): an upper floor is in the
  same order, and the tile they leave would be drawn over their legs.
- A thing wider than its tile is ordered by the nearest tile it covers (`order_wide_rows()`), or that tile's raised floor would
  be drawn over it. The client hangs its pictures from the lower left corner on the screen of all the tiles it covers, which on a
  turned screen may be another tile than its own: `wide_corner()` is how far that is, and a picture made for its own tile is moved
  back by it.
- The client darkens the ground by itself as soon as a light changes. What stands gets its colour from `look_light()`, which the
  light system also calls when it is done (`tilt_lights_settled()`), so both change together. A lamp with a beam is put out by
  `light_out()`, and its beam goes when its light has.
- While no tile in sight is brighter than open ground, as by day, the plane of the light rests (`ground_light.dm`). The planes of
  the ground take the colour of the daylight, and tiles that are darker, or lit in a colour, get a picture that darkens them.
- Ceiling lights hang just under the floor above (`tilt_hang()`). One with `tilt_ceiling` is left out with the
  ceiling it hangs from (`ceiling_gone()`), and only its light stays. So far that is the concert's house light.
- `tip.dm` tips the view from flat to tilted in one movement: `client.tilt_tip(how_far, time, stay)`, with 0 flat and 1 tilted.
  With `stay` it can be held part of the way or go back and forth, for filming. The flat pictures of walls, roofs and
  furniture lie on the raised ones and fade by half way.
- Tables, beds, sofas, benches, boxes (lockers, machines), railings and ropes have a shape made from their own icon
  (`tilt_solid_types()`), so they turn with the ground. A structure defined elsewhere asks for one with `tilt_shape`.
- Sofas (`sofas.dm`) close only at the ends of a row, where the pieces with an arm have a solid one. A new sofa is listed in
  `tilt_sofa_kinds()` with the rows and columns of its picture that show its seat, back and arm.
- Lockers, vending machines, fridges, water coolers, bar shelves and other things with one picture, of their front, turn their
  back to the wall they stand at, and a row of them faces one way (`stand_way()`). Boxes have a plain back, but
  crates look the same from behind and racks are open on both sides. A new model with a front and no directions is listed in
  `tilt_one_front()`.
- A structure that runs on from tile to tile, such as a truss or a video wall, sets `tilt_shape = TILT_SHAPE_OWN` and lists its
  own upright and flat faces in `tilt_faces()`. They meet at every bearing; pictures from every side show steps between tiles.
- Things that flat faces don't suit, such as barrels and toilets, have pictures from all round (`models.dm`,
  `icons/effects/tilt_models.dmi`), and the one that suits the bearing is shown. A structure defined elsewhere sets `tilt_icon`
  and `tilt_state`. `tests/sprites/create_solid_models.py` draws them from solid models coloured by the 2D pictures. A thing
  with neither faces the viewer.
- Kilns, furnaces and boxes of earth have theirs in `icons/effects/tilt_furnaces.dmi` (`tests/sprites/create_furnace_models.py`).
  `tilt_one_sided` is for a thing with a front whose `dir` says nothing: it turns its back to the wall it stands at.
  `tilt_grown()` returns pictures that stand in it and face the viewer, such as a crop.
- Assembly benches, anvils, cookers, televisions, washing machines, filing cabinets, crates and steel barrels have theirs in
  `icons/effects/tilt_town.dmi` (`tests/sprites/create_town_models.py`), under the names of their 2D pictures. The name "=" in
  `tilt_models()` stands for the `icon_state` it shows, and one without such pictures faces the viewer. A new state of one of
  these goes in `THINGS` there.
- Junk heaps have theirs in `icons/effects/tilt_junk.dmi` (`tests/sprites/create_junk_models.py`), one for each of the ten
  different pictures. Their `dir` turns them, and each new one gets one at random. The flat view doesn't show it.
- Built railings and the boards over a window or door are put together from posts, rails and planks (`fittings.dm`). The
  boards lie on both sides of the wall, and on the door itself where that stands alone.
- What is put down is drawn on its table in the same tick (`passing.dm`), and not with the view's next look, or it would lie
  under the table for a moment.
- What isn't a structure returns such pictures from `tilt_own_model()`, a part of it that moves by itself, such as a rotor, from
  `tilt_over()`, and how high it is from `view_flies()`. With `view_overhead()` it is drawn over every roof and tree, and only a
  roof over the viewer hides it. Whatever turns it calls `turn_model()`. The helicopter of Outbreak does all of this
  (`tests/sprites/create_helicopter_sides.py`).
- Each model has 16, 32 or 64 such pictures, so that no part of it moves over 3 pixels from one to the next. The game counts
  them (`tilt_model_sides()`). A step of a turn is up to 15 degrees, so `run_model()` cuts it in parts and shows each picture.
- Chairs have such pictures too, named after the state of their 2D one. `tilt_look()` says which suits a chair as it is now, and
  `tilt_colour()` gives it the colour of its material or padding. Seen from behind, a chair is drawn over whoever sits in it
  (`standing_layer()`). A new kind of chair needs a model in `SEATS` in `create_solid_models.py`; until then it is a flat seat
  with a back, made from its own icon.
- A light keeps its own colour in the dark with `tilt_glows`. One whose colour keeps changing also returns an object from
  `tilt_shine()`: it hangs in each picture of the light, takes that picture's shape, and runs through the colours itself.
- What a thing hangs in its `vis_contents` is not replaced by the turned picture, so it comes twice (`view_beam()` in
  `beams.dm`): light across the floor, and, with `view_beam_stands()`, things in the air such as falling paper, which stay
  upright. Move those with `pixel_w` and `pixel_z`; `pixel_x` and `pixel_y` turn with the map.
- From an upper storey the middle of the screen shows ground farther back: `TILT_STOREY` pixels a storey (`tilt_behind()`).
  `tiles_round()` goes that much farther back, or lights there would still be drawn flat, over every floor.
- Stairs, ramps and ladders climb the way their `dir` points (`climb.dm`). Stairs that lead to no floor are drawn as low steps.
  A floor with `deck_height` set, such as a stage, stands that many pixels up. If its picture
  shows its front, too, `deck_top` names the state of its boards alone and `deck_front` the front's highest row: that part hangs
  down the south side, and its line of trim runs along the edge at every angle. Who and what is on any of these is lifted with it
  (`on_climb()`).
- A step's slide of a body without a player starts at the end of the tick (`turned_slide_pending`), so a diagonal, which is two moves
  in one tick, is drawn as one slide.
- Whoever climbs steps rises from the edge of their tile on (`climb_share()` in the core's `straight.dm`), not from the start of
  the step.
- A step on an upper storey goes through `loft_storeys.dm` and not through `Move()`'s own path. It turns the body and calls the
  same hooks for the legs and the slide as a step on the ground, also for the dead, animals and whoever is dragged.
- Somebody who goes from one storey to another is on the other one at once on the server. What players see is a `/datum/storey_climb`
  (`multiz/storey_climbing.dm`; by hand, `multiz/hand_climbs.dm`): where along the way the body is at each moment. The tilted view
  raises the body by it and brings it from the row it leaves to the one it reaches (`rising.dm`), without a fade as long as the
  player sees both storeys. The flat map slides the body and fades it out and in. The load of a dumbwaiter goes the same way
  (`hauling.dm`). A climb that no player is near enough to see is over at once.
- A lift that rides through storeys (`multiz/storey_lifts.dm`) gives its car and all that is on it a ride each, a
  `/datum/storey_climb/lift` (`multiz/lift_rides.dm`). They stand on the storey they leave until at most a second before the end,
  and on the other from then on; each part of the ride goes on from where the last one has got to. `riding.dm` draws the car as a
  slab: at the ground by the lift itself, and up in the shaft by its floor (`/obj/structure/loft/lift_car`), among the floors of
  that storey. The flat map lets them drift a few pixels (`pixel_z`), which also moves their pictures in a tilted view, so
  `risen_matrices()` takes that off again. A player on it is shown each storey they pass (`seen_from()`, `own_storey()`): the one
  over them fades away on the way down, and the next one fades in on the way up, where the server lets them see it early
  (`lift_passes()`). Lifts between real levels and freight shafts still jump.
- A fade that follows another on the same thing ends that one first (`storey_climb_fade_run()`), or the client drops its last
  steps. A pose in a climb gives `x` and `y` as 0, since a change from nothing to 0 counts as a move of the whole body, and that
  stops the fade too.
- Whoever stands on top of a vehicle is drawn upright on its roof (`tilt_on_deck()`), in an order of their own
  (`creature_depth_band()`).
- A trench shows the sides that face the viewer (`pits.dm`), and who is in it stands that much lower.
- What flies or flashes by, such as shots, sparks, smoke and blasts, is gone before the next look. Whoever makes it calls
  `free_view_passing()`, which draws it at once for every turned view near it (`passing.dm`). `view_flies()` says how high.
- A mark over somebody, such as the bar of work in hand, goes on `map_mark_plane()`. `HUD_PLANE` isn't turned with the world, so
  a mark there would hang beside its person. The images of faction badges are shared by all players, so `badges()` copies them.
- Hills (`hills.dm`): a level of terrain height ([terrain-height.md](terrain-height.md)) is 12 pixels (`TILT_HILL`), counted from
  a level near the player's own. The heights are drawn, one ramp a tile, on a plane nobody sees (`TILT_HILL_PLANE`), and that
  picture bends the ground's planes with a displacement filter. So everything flat on the ground follows a hill without a
  picture of its own. What stands is raised by `ground_of()` in its matrix. The ground under a building is level.
- Where the ground drops by more than a tile's depth on the screen, the tile before the drop is drawn on `TILT_PLANE` too
  (`look_ledges()`), to hide the feet of what stands behind it. A tile with things lying on it is left out.
- The client's pointer goes by the unbent ground. For what lies on a hill, `hill_pointed()` works the tile out from the heights,
  for clicks, drags and the name label.
- Cars and trucks stand up (`vehicles_raised.dm`): a frame's lid is lifted to the height of the hood or the roof, and its outer
  walls are faces from `icons/effects/tilt_cars.dmi`, which `tests/sprites/create_car_sides.py` draws and the car's paint
  colours. A side without a wall is a gap, and an open door leaves its sill and posts and hangs out at its front edge
  (`car_door()`). Whoever sits in one sees it without roof and glass. A make that has pictures of its own there, named after
  its `body_make` (`lodge_glass`), is drawn with those. A car that isn't a vehicle yet
  (`outbreak/cars.dm`) answers `tilt_car_look()` with the same list.
- Under a standing car's roof (`tilt_car_over()`) people stand on `TILT_PLANE` like everywhere else, and the roof and the near
  side go over them by `CAR_PART_ROOF` and `CAR_PART_SIDE`. While one can see in (`tilt_seen_into()`) there are a floor and the
  insides of the far sides too, and the seats are models (`car_seat`, `driver_seat`). All of a car's roof has one colour
  (`tilt_roof()`).
  Whoever gets in or out goes by the tile that their feet are over (`order_sill()`), so they change places with the car's side
  at the sill. A door that opens or shuts draws its car anew at once (`tilt_show()`), and not with the view's next look.
- On one tile the creature nearer to the viewer is on top (`order_inside()`, in the flat view `creature_depth_inside()`).
- Car wrecks are pictures from every side (`models.dm`) made
  from their own by `tests/sprites/create_car_wrecks.py`.
- Any other vehicle lies on the ground like the pictures there, and so do its roof and turret (`vehicles.dm`). Seats, fuel tanks and
  crew under such a vehicle's roof lie with it, since `TILT_PLANE` would show them through the roof.
- A ship's wheel, her masts and her bowsprit have pictures from every side (`rigging.dm`), in icons of their own that
  `tests/sprites/create_ship_rig.py` draws. An entry of `tilt_models()` can name such an icon third. The `pixel_w` and `pixel_z`
  that centre a mast's flat picture are taken off again (`tilt_model_hung()`). Whoever has climbed a mast stands on its yard, or in
  its crow's nest (`tilt_aloft()`). A set sail that hides the player is seen through (`hiding_sails()`, `model_alpha()`).
  The Voyage ships' big sails, and all masts on the Discord page, still lie flat.
- A vehicle rolls by pixels between its tile steps. What it carries follows it every tick (`straight_loads()`), and takes its new
  place in the order as it comes to another tile (`rows_look()`).
- While a vehicle's turn is drawn (`craft/turn_swing.dm`), the solid things that turn with it are turned about their tile's
  middle by their foot only (`swinging.dm`), and so are those on a ship that leans on her course. The walls, upper decks
  and roofs of a ship's cabins hang on her deck and not on the tile, are kept with her from tile to tile, and turn and lean the
  same way (`carried.dm`).
- What a car's turn carries round goes by where it is drawn in the order, not by its tile, and her pieces are not made anew until it is
  over (`swing_rows()`). The client starts a new picture's `animate()` when it comes, so one made in mid-turn runs behind the rest.
- People whose limbs move (walking, dancing, work, blows) are drawn from a rig for each quarter some player near has turned to
  (`limb_views.dm` in the [shared core](../core/docs/limbs.md); Civ13's part is `code/game/mob/living/carbon/human/dance_views.dm`), so everybody sees the right side of the body. A side nobody has looked at
  for ten seconds goes. When the whole body is pushed, kicked back or leans a way on the map (`body_motion.dm`), `lean_views()` makes each
  rig go the way that is on its own screen: pass the direction as `way` to `body_motion_play()`. With 120 dancers, each further side costs about as much as the dancing itself.
- Between two quarters people are drawn at the angle the view has, to the nearest 22.5 degrees (45 while it turns quickly). `angled.dm` points
  each player's picture of a person at the one the shared core puts together for that bearing (`limb_between.dm`). Until those
  pictures are made, two or three seconds after such clothes are first seen at that angle, and for animals, people lying down and clothes
  that can't be cut into limbs, the nearest quarter shows. A crowd changes over in several ticks.
- The client leaves out a hidden thing together with its images, but still draws what hangs in the `vis_contents` of such an image. Limbs
  can hang there, so a player's picture of somebody on a storey or behind a wall they don't see is empty (`person_out()`) and is filled
  again when that person comes into sight (`person_back()`).
- The places of a group routine (`dance_crews.dm`) are offsets across the screen in each dancer's pose. They show in the flat view only: in a
  turned or tilted view everybody in the group dances on their own tile, so `limbs_can_direct()` says no to them.

## What is cut away

- A hull made of structures (the Kettle lander) is cut down to its foot on the player's side for whoever is inside
  (`lowered.dm`): its floor names the pieces round it with `tilt_walls()`, and each has pictures for that in `tilt_low`.
- A window or empty window frame in a wall cut low shows on top of the low wall: its sill, and the foot of the glass, the broken edge or nothing
  (`low_window_pieces()`, `icons/effects/tilt_low_windows.dmi`, drawn by `tests/sprites/create_low_windows.py`). A wall's pieces hang on
  the window in it, so whatever puts in, breaks or removes one calls `free_views_window_changed()`, or the wall has a gap until the next
  scan.
- `tilt_cut()` decides for whole straight walls, not tile by tile, so nothing ends in steps. In a building, a wall goes down when
  a room lies behind it. Outside, the building or wall that would hide the player goes down. What hangs on such a wall goes
  with it (`wall_gone()`).
- In an indoor hall that is open to its roof, what stands on the viewer's side of its open floor goes down, by whole rows
  (`hall_behind()`), and so does a corner between two such sides. The rooms and walls before its galleries go too, so that the
  whole front opens in one line and shows what is under them; `read_hall()` finds the floor there. The galleries themselves, and everything
  else that hides none of the open floor, show whole, with who and what is on them (`hall_look()`). Somebody under a walkway across the hall is still in it (`hall_tile()`); a room under a
  gallery is a room of its own.
- `hall_hide()` hides what is upstairs but not shown with empty override images. The client forgets those of things it has not been
  sent yet, and shows such a thing when it comes. So they are sent again when the galleries come into sight
  (`loft_under_sight_resend_soon()`).
- `hall_hide()` goes over everything only now and then. Whoever passes to another storey is hidden or shown at once by
  `hall_passed()`, for climbs at the moment they turn (`storey_climb_settle()`). On stairs from a storey that is cut away they come
  into sight half way down, and on the way up they fade out there (`climb_fade()`).
- A storey that is cut away, or comes back, fades in half a second with its people, lamps and furniture (`fade.dm`). What fades
  out stays in the list it was in until it is gone, and turns with the rest. A fade runs beside the picture's own movement, so a
  picture that is moved anew gets the rest of its fade again: always move one through `run_shown()`.
- Round such a hall, tiles out of sight between those the player sees show the storeys over them and a dark block in place of what is on the ground there
  (`unseen_pieces()`), or a cut-away storey would leave black holes in the building.
- What hangs in its own picture, such as a ceiling lamp and its beam, can't be ordered against each floor over it. It is
  left out when a floor or roof lies across the line from the viewer to it (`floor_hides()`).
- Windows and doors beside each other in a row are one wall: no side is drawn between two openings.
- A curtain over a window or on a door hangs on the room side of that wall, and from outside only what the panes show of it is
  drawn (`curtains.dm`). It goes away with a wall that is cut low, but stays on a door that stands there alone. Its pictures are in
  `icons/effects/tilt_curtains.dmi` (`tests/sprites/create_curtains.py`). A new kind of door with panes needs its own there, and a
  name for it in `pane_kind()`.
- What the line of sight hides stays hidden. A building partly in sight shows its whole roof, and never what is inside.

## Filming

- A view with one even and one odd side has its middle between two tiles one way only, and the client then jumps by half a tile
  when another quarter comes to the top. Use both even or both odd.
- A view larger than the map one way shows the whole map that way and doesn't follow the player.

## Water

Water mirrors what stands beside it (`core/core/modules/free_view/mirrors.dm`; Civ13's part is
`code/modules/free_view/mirrors.dm`). Each wall, window, car, plant or person near water gets a second image: its own
picture stood on its head from the ground down. A car shows its far side there. The mirrors lie on the plane of the ground
between `WATER_LAYER` and all other ground, so banks, decks and bridges cover them without a mask. New water needs that
layer. Ripples are moving pictures, made once for each look; people and plain walls have none. Players can turn the
reflections off in Settings.

## Cost

What the client draws, measured on a PC without a graphics card (516.1694, a busy Outbreak street in a full HD window):

- Every plane that is turned is a hidden picture larger than the screen, 8 to 10 ms each, also when it is empty. The planes of
  the weather, of the light and of overhead text rest until they have something to show (`rest()`, `ground_light.dm`,
  `text_plane.dm`). The plane of the buttons has a master only for a film camera (`plane_master/hud/wanted()`).
- Things outside the window but in the view are drawn too, and so is a thing with alpha 0 on the screen.
- The client computes every hidden `render_target` in view, also one that nothing shows. An `override` image on the mob
  stops that for the mob's own picture, so people are drawn once (`person_replaced()`).
- Each filter on a thing costs up to three small hidden pictures. Somebody in water has one for all they wear, not one each.
- A colour matrix on an area's image has every run of tiles drawn on its own. A plain colour and alpha don't.

What the server does:

Measured in the whole game with one player: 4 ms a look outdoors on a small map with a few houses, three looks a second. In the rave venue
candidate with 437 people it is about 40 ms. `tiles_round()` and `free_view_never()` keep it down: `range()` alone took 34 ms there.
In the empty hall, new light on all 672 raised pieces at once takes about 20 ms.
With hills on every tile in view (about 900) a look takes about 9 ms and the start of a turn 13 ms.
