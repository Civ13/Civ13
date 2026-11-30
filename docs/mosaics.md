# Mosaics

Code: `code/modules/1713/mosaics.dm`. Home decoration plan, phase 4 (C4).

## Making one

Stone masonry gives four stone recipes (religious & decoration):

| Recipe | Stone | Size | Tesserae |
| --- | --- | --- | --- |
| tray of tesserae | 2 | 1 tile | 8x8 |
| tray of tesserae (2x2) | 4 | 2x2 tiles | 16x16 |
| tray of tesserae (3x3) | 8 | 3x3 tiles | 24x24 |
| crate of tesserae (5x5) | 16 | 5x5 tiles | 40x40 |

Use the tray in hand to open the painting editor: one pixel is one tessera.
The colours are mortar, six stone colours (no further research), four
marbles once the land knows **monuments**, and five glass colours once it
knows **glassworking**. No pigments are used.

## Laying it

Click a floor tile with the finished tray. The mosaic covers that tile and
the tiles to its east and north. Every tile must be an open floor (not water
or a wall) with no other mosaic on it. Setting it takes 3 seconds a tile edge,
at most 15. A crowbar lifts it back into its tray (6 seconds).

A laid mosaic draws each tessera 4 pixels square with grout lines and a
stone border. It covers the floor for a home's comfort and insulation, counts
as art for mood and homes, and like every finished picture counts toward the
land's picture cap (a quarter of a painting for one tile, up to one and a half
for 5x5).
