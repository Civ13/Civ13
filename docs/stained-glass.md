# Stained glass

Code: `code/modules/1713/stained_glass.dm`. Home decoration plan, phase 4 (C5).

- **Glass cartoon:** 3 glass, glassworking (religious & decoration). Use it in
  hand to open the painting editor: five by five panes, one pixel to a pane,
  in eleven glass colours (clear, cobalt, sky, turquoise, green, gold, amber,
  ruby, rose, purple, smoke). No pigments are used.
- **Setting it:** use the finished cartoon on an empty window frame (5
  seconds). The frame becomes a stained glass window: a stone frame with the
  panes, lead came and a faint shine (art by Fable, `icons/obj/stained_glass.dmi`).
- **Glow:** from early morning to the afternoon, a stained window with open
  air on one side and a roofed room on the other casts light into the room
  (range 3) in the mean colour of its glass. It rechecks whenever the time of
  day changes.
- **Breaking:** shattered, the glass and its design are lost and the original
  frame is left. Dismantled with a hammer, the design drops intact.
- It counts as art for mood and homes, and toward the land's picture cap (a
  quarter of a painting).
