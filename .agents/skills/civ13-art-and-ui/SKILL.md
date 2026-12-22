---
name: civ13-art-and-ui
description: Rules and review steps for Civ13 art, sprites, icons, animations, visual effects and UI layout - who makes them, which tools, previews and the sprite-review job. Use for any .dmi or image change, new visuals, or any UI layout change.
---

# Art, sprites and UI

## Who makes it

- All art, sprites, animations, visual graphics and UI layout changes are
  handled by Opus 5.6 or newer, unless the maintainer names another model.
- Reuse and transform existing art assets where possible. Never use image
  generation tools (Stable Diffusion and similar). New art made from scratch
  uses appropriate graphic tools, such as scripted pixel or vector drawing.
- Keep the generator script for new sprites in the repository, so they can be
  regenerated: `tests/sprites/create_<name>.py` by default (most existing ones
  live there), or beside the feature's own tests in `tests/<area>/`.

## Review

- Attach a preview image of new or changed sprites to the PR when it is cheap
  to make.
- Worn sprites: check every direction on the base body before pushing, and
  the EAST and WEST side views most of all. The near arm must show as a whole
  sleeve from shoulder to wrist over the body's side arm, and the hands must
  stay visible (or be covered by the gloves) in all four directions; side
  views that chop the arm at the torso edge or hide the hand are a common
  mistake. Put all four directions in the preview.
- Held (in-hand) sprites must look like the player is holding the thing, in
  perspective. Check all four directions of both hands on the base body:
  - Decide the grip first: a handle in the fist with the thing hanging below,
    a grip with the fingers round it, or a lump cupped in the fingers. Nothing
    floats beside the hand or is pasted flat across it.
  - Leave empty every pixel something nearer to the viewer covers, so the skin,
    glove or sleeve shows there. Facing south the fingers cover the part they
    grip. Facing north the whole body covers the thing and only what reaches
    past its outline shows. Side on, the near hand and arm cover the thing;
    the far hand's thing shows only where it is held out past the body.
  - Side on, draw the thing from its side, not its front turned round: a flat
    coil shows its edge, a handset its thickness. From behind, leave out marks
    that are only on its front.
  - A thing too small to reach past the body from behind shows nothing there.
  `tests/sprites/create_chemistry_held.py` does the covering from the real hand
  and body pixels (`body_masks()`, `held_dirs()`); reuse it for new held art.
- The `Sprite review` workflow (`scripts/sprite_review.py`, byond-devtools
  `icon-diff`) posts before | after | heatmap pictures for every changed `.dmi`.
  Locally:
  `python3 scripts/sprite_review.py --base origin/master --devtools <byond-devtools checkout> --out sprite-review`.
- DMI format, metadata and audits: [Sprites guide](../../../docs/agent-guides/sprites/README.md).
- Game PRs with visible changes need real screenshots, never mock or
  generated evidence ([Verification guide](../../../docs/agent-guides/verification/README.md)).

## Outside references

Look-only references for design decisions. Nothing from them is copied into
the repository, and the rules above still decide who makes the art and how.

- UI layout: [Interface In Game](https://interfaceingame.com) collects UI
  screenshots from shipped games, filterable by element (menu, inventory,
  settings, skill tree). See how other games solved a layout before
  designing one.
- UI readability: check a UI change against the basic tier of the
  [Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/basic/):
  high contrast between text or UI and its background, a readable default
  font size, simple text formatting, and no essential information carried by
  a fixed color alone.
- Pixel art: [Lospec](https://lospec.com) has a searchable palette list,
  pixel art tutorials and small tools (scaler, palette quantizer).
