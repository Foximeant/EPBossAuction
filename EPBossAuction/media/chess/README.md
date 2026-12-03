# Chess piece textures

- `pieces.svg` is the editable 4x4 vector atlas.
- `pieces.tga` is the transparent 128x128 RGBA texture loaded by the chess UI.

GitHub Actions renders the SVG to a 32-bit RLE TGA when code is pushed to `feature/chess-test-mvp` or `main`. Cell order: white king/queen/rook, white bishop/knight/pawn, black king/queen/rook, black bishop/knight/pawn. The fourth column is intentionally blank.
