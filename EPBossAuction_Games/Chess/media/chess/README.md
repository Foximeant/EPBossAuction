# Chess piece textures

The chess board uses the transparent TGA atlas `pieces.tga` at runtime.

- `pieces.tga`: 256x256 RGBA atlas, 4x4 cells (64x64 each), loaded by `chess_ui.lua`.
- `white_*.tga` and `black_*.tga`: twelve individual transparent 128x128 piece images, included for alternate UI layouts and future skins.
- `preview.jpg`: visual reference sheet.
- `pieces.svg`: earlier editable vector draft; the shipped game texture is the TGA atlas.

Atlas cell order, from the top-left:
1. White king, queen, rook, blank
2. White bishop, knight, pawn, blank
3. Black king, queen, rook, blank
4. Black bishop, knight, pawn, blank

The atlas is loaded from `Interface\\AddOns\\EPBossAuction_Games\\Chess\\media\\chess\\pieces.tga`.
