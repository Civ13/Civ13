---
name: civ13-art-and-ui
description: Rules and review steps for Civ13 art, sprites, icons, animations, visual effects and UI layout - who makes them, which tools, previews and the sprite-review job. Use for any .dmi or image change, new visuals, or any UI layout change.
---

# Art, sprites and UI

## Who makes it

- All art, sprites, animations, visual graphics and UI layout changes are
  handled by Fable 5.2 or newer. Another model may wire up code that uses the
  result, but never draws sprites or designs the layout itself.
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
