#!/usr/bin/env python3
"""Turn a level of the reference ROM into a text map for the test-only
reference level (see dev/README.md).

The output is derived from the ROM, so it is written under dev/levels/, which
is git-ignored: it must never be committed or shipped. Only the decoder lives
in the repo.

Usage:
    python3 tools/rom/dump_level.py ROM LEVEL [OUT]
    LEVEL is hex (015 = the first level of the second world); OUT defaults to
    dev/levels/<LEVEL>.txt.

What is decoded: the level header (time, length), the layer 1 objects the
target level uses, rebuilt into a grid of tile numbers like the original's
level loader (bank $0D) does, then reduced to the collision classes and blocks
the game knows. Sources (SMWDisX names):
- Pointer tables: layer 1 $05:E000 (3 bytes per level), sprites $05:EC00
  (2 bytes, bank $07). Header: $05:8000-area loader (TimerTable $05:8C??,
  byte 4 bits 6-7 -> 0/200/300/400). Entrances: $05:F000-F600 tables.
- Tile behavior ($00:EC8F-EE1D): page 0 tiles are not solid (coins, decor);
  $100-$110 stand on top only; $111-$16D solid; $16E-$1D7 slopes.
- Objects: OBJSingleRepTile, OBJLedge, OBJLongLedge, OBJLedgeEdges,
  OBJVerticalPipes, OBJRopeClouds, OBJHorizontalSkinny, OBJMidwayGoalPosts and
  the single-tile extended objects (ExtObjSingleTileIDs).
"""

import os
import sys

ROWS = 27  # horizontal levels are $1B tiles high
AIR = 0x25


class Rom:
    def __init__(self, path):
        data = open(path, "rb").read()
        self.data = data[512:] if len(data) % 0x8000 == 512 else data

    def offset(self, bank, addr):
        return (bank & 0x7F) * 0x8000 + (addr - 0x8000)

    def read(self, bank, addr, n=1):
        o = self.offset(bank, addr)
        return self.data[o:o + n]

    def byte(self, bank, addr):
        return self.data[self.offset(bank, addr)]


# Extended objects $10-$40 that place one tile (ExtObjSingleTileIDs, $0D:A???).
# Index = id - $10; ids $23 and up use page 1.
EXT_SINGLE = [
    0x1F, 0x22, 0x24, 0x42, 0x43, 0x27, 0x29, 0x25,
    0x6E, 0x6F, 0x70, 0x71, 0x72, 0x45, 0x46, 0x47,
    0x48, 0x36, 0x37, 0x11, 0x12, 0x14, 0x15, 0x16,
    0x17, 0x18, 0x19, 0x1A, 0x1B, 0x1C, 0x29, 0x1D,
    0x1F, 0x20, 0x21, 0x22, 0x23, 0x25, 0x26, 0x27,
    0x28, 0x2A, 0xDE, 0xE0, 0xE2, 0xE4, 0xEC, 0xED,
    0x2C, 0x25, 0x2D,
]
# OBJSingleRepTile tiles for objects $01-$0F (index = object - 1); objects $08+
# use page 1 (DATA_0DA8B4).
SINGLE_REP = [0x02, 0x21, 0x23, 0x2A, 0x2B, 0x3F, 0x03, 0x13,
              0x1E, 0x24, 0x2E, 0x2F, 0x30, 0x32, 0x65]
# OBJLedgeEdges tables (DATA_0DB039 / DB048 / DB057 / DB066), index = type.
EDGE_TOP = [0x40, 0x41, 0x06, 0x45, 0x4B, 0x48, 0x4C, 0x01,
            0x03, 0xB6, 0xB7, 0x45, 0x4B, 0x48, 0x4C]
EDGE_SECOND = [0x40, 0x41, 0x06, 0x4B, 0x4B, 0x4C, 0x4C, 0x40,
               0x41, 0x4B, 0x4C, 0x4B, 0x4B, 0x4C, 0x4C]
EDGE_BOTTOM = {0x0B: 0xE2, 0x0C: 0xE2, 0x0D: 0xE4, 0x0E: 0xE4}
# Pipe caps (DATA_0DAA12/17 top, DATA_0DAA1C/21 bottom), body $135/$136.
PIPE_TOP = [(0x33, 0x34), (0x37, 0x38), (0x39, 0x3A)]
PIPE_BOTTOM = {2: (0x39, 0x3A), 3: (0x33, 0x34), 4: (0x37, 0x38)}


class Level:
    def __init__(self, width):
        self.width = width
        self.grid = [[AIR] * width for _ in range(ROWS)]
        self.marks = {}  # (x, y) -> map char that overrides the tile class
        self.ledges = 0  # ledge objects drawn so far
        self.layer = {}  # (x, y) -> which ledge drew its fill (for shading)
        self.unknown = []

    def put(self, x, y, tile):
        if 0 <= x < self.width and 0 <= y < ROWS:
            self.grid[y][x] = tile

    def get(self, x, y):
        if 0 <= x < self.width and 0 <= y < ROWS:
            return self.grid[y][x]
        return AIR


def standard_object(lv, num, x, y, size):
    if 0x01 <= num <= 0x0E:  # OBJSingleRepTile
        tile = SINGLE_REP[num - 1] | (0x100 if num >= 8 else 0)
        for dy in range((size >> 4) + 1):
            for dx in range((size & 0x0F) + 1):
                lv.put(x + dx, y + dy, tile)
    elif num == 0x0F:  # OBJVerticalPipes: size = height:type
        height, kind = size >> 4, size & 0x0F
        body = (0x135, 0x136)
        rows = []
        if kind < 3:
            rows.append(tuple(0x100 | t for t in PIPE_TOP[kind]))
            rows += [body] * (height - 1 if kind == 2 else height)
            if kind == 2:
                rows.append(tuple(0x100 | t for t in PIPE_BOTTOM[2]))
        else:
            rows += [body] * height
            rows.append(tuple(0x100 | t for t in PIPE_BOTTOM[kind]))
        for dy, (left, right) in enumerate(rows):
            lv.put(x, y + dy, left)
            lv.put(x + 1, y + dy, right)
    elif num == 0x13:  # OBJLedgeEdges: size = height:type
        height, kind = size >> 4, size & 0x0F
        top = EDGE_TOP[kind] | (0x100 if kind >= 3 else 0)
        if kind < 9 or kind >= 0x0B:
            under = lv.get(x, y)
            if under != AIR and top in (0x101, 0x103, 0x145, 0x148):
                top += 1  # corner variant drawn over something (CODE_0DB114)
        lv.put(x, y, top)
        body_page = 0x100 if (3 <= kind < 7 or kind >= 9) else 0
        for dy in range(1, height + 1):
            lv.put(x, y + dy, EDGE_SECOND[kind] | body_page)
        if kind in EDGE_BOTTOM:
            lv.put(x, y + height + 1, 0x100 | EDGE_BOTTOM[kind])
    elif num in (0x14, 0x21):  # OBJLedge / OBJLongLedge: top $100, fill $3F
        if num == 0x14:
            width, rows = (size & 0x0F) + 1, (size >> 4) + 1
        else:
            width, rows = size + 1, 3
        lv.ledges += 1
        for dy in range(rows):
            for dx in range(width):
                lv.put(x + dx, y + dy, 0x100 if dy == 0 else 0x3F)
                lv.layer[(x + dx, y + dy)] = lv.ledges
    elif num == 0x15:  # OBJMidwayGoalPosts: two posts (page 0 decor)
        for dy in range((size >> 4) + 1):
            lv.put(x, y + dy, 0x2F)
            lv.put(x + 2, y + dy, 0x31)
    elif num == 0x17:  # OBJRopeClouds: type 0 rope $105, type 1 cloud $106
        tile = 0x105 if (size >> 4) == 0 else 0x106
        for dx in range((size & 0x0F) + 1):
            lv.put(x + dx, y, tile)
    elif num == 0x20:  # OBJHorizontalSkinny: $156 then $157
        for dx in range((size & 0x0F) + 1):
            lv.put(x + dx, y, 0x156 if dx == 0 else 0x157)
    elif num == 0x3F:  # long bushes: background decoration only
        pass
    else:
        lv.unknown.append(("std", num, x, y, size))


def extended_object(lv, ext, x, y):
    if 0x10 <= ext <= 0x40 and ext != 0x17:
        index = ext - 0x10
        lv.put(x, y, EXT_SINGLE[index] | (0x100 if index >= 0x13 else 0))
    elif ext == 0x41:  # dragon coin: two tiles, top $2D, bottom $2E
        lv.put(x, y, 0x2D)
        lv.put(x, y + 1, 0x2E)
    elif ext == 0x46:  # midway tape: $35 left of the tape tile $38
        lv.put(x - 1, y, 0x35)
        lv.put(x, y, 0x38)
    elif ext in (0x87, 0x8E):
        # Switch palace blocks: dotted outlines (not solid) until the palace
        # switch is pressed. A fresh save has none pressed.
        lv.marks[(x, y)] = ":"
    elif ext in (0x44, 0x86):
        lv.unknown.append(("ext", ext, x, y, "decor/later batch"))
    else:
        lv.unknown.append(("ext", ext, x, y))


def tile_char(tile):
    """Collision class / block for one tile number (see the module doc)."""
    if tile == AIR:
        return "."
    if tile < 0x100:
        # $40/$41: left/right side of a hill in front of the fill behind it.
        decor = {0x3F: ",", 0x40: "(", 0x41: ")"}
        return {0x2B: "o", 0x2D: "D", 0x38: "M", 0x2F: "|", 0x31: "|"}.get(tile, decor.get(tile, "."))
    if tile <= 0x104:
        return "_"  # ledge tops: stand on top only, drawn as ground
    if tile <= 0x110:
        return "="  # clouds, rope: stand on top only
    if tile == 0x11E:
        return "T"
    if tile in (0x11A, 0x11B, 0x11C, 0x11D):
        return "t"  # turn-block look, holds an item (coin for now)
    if 0x11F <= tile <= 0x128:
        return "?"  # TODO(reference level): item blocks other than coins
    if tile == 0x130:
        return "B"
    if tile == 0x132:
        return "U"
    if 0x133 <= tile <= 0x13A or tile in (0x156, 0x157):
        return "p"
    if tile < 0x16E or tile >= 0x1D8:
        return "#"
    return "#"  # slopes: not used by the target level


def decode(rom, level):
    lo = rom.read(0x05, 0xE000 + level * 3, 3)
    bank, addr = lo[2], lo[0] | lo[1] << 8
    header = rom.read(bank, addr, 5)
    screens = (header[0] & 0x1F) + 1
    time = [0, 200, 300, 400][header[3] >> 6]
    lv = Level(screens * 16)
    o = rom.offset(bank, addr) + 5
    data = rom.data
    screen = 0
    while data[o] != 0xFF:
        b1, b2, b3 = data[o], data[o + 1], data[o + 2]
        num = ((b1 >> 5) & 3) << 4 | (b2 >> 4)
        if num == 0 and b3 == 0:  # screen exit (4 bytes)
            o += 4
            continue
        if num == 0 and b3 == 1:  # screen jump
            screen = b1 & 0x1F
            o += 3
            continue
        if b1 & 0x80:
            screen += 1
        x, y = screen * 16 + (b2 & 0x0F), b1 & 0x1F
        if num == 0:
            extended_object(lv, b3, x, y)
        else:
            standard_object(lv, num, x, y, b3)
        o += 3
    # Entrances ($05:D9xx): Y from table $05:D730/D740, X from $05:D750/D758,
    # midway screen = high nibble of the $05:F400 byte.
    f = [rom.byte(0x05, 0xF000 + 0x200 * i + level) for i in range(4)]
    y_pos = rom.byte(0x05, 0xD730 + (f[0] & 0x0F)) | rom.byte(0x05, 0xD740 + (f[0] & 0x0F)) << 8
    x_low = rom.byte(0x05, 0xD750 + (f[1] & 0x07)) | rom.byte(0x05, 0xD758 + (f[1] & 0x07)) << 8
    feet_y = y_pos + 0x20  # feet are 32 px under the player position ($00:E89C)
    entrance = ((f[3] & 0x1F) * 256 + x_low + 8, feet_y)
    midway = ((f[2] >> 4) * 256 + x_low + 8, feet_y)
    # Sprites: header byte, then 3 bytes each (yyyyEEsY XXXXSSSS number).
    s = rom.read(0x05, 0xEC00 + level * 2, 2)
    o = rom.offset(0x07, s[0] | s[1] << 8) + 1
    sprites = []
    while data[o] != 0xFF:
        a, b, n = data[o], data[o + 1], data[o + 2]
        sx = ((a & 2) << 3 | (b & 0x0F)) * 16 + (b >> 4)
        sy = (a >> 4) | (a & 1) << 4
        sprites.append((n, sx, sy, (a >> 2) & 3))
        o += 3
    return lv, time, entrance, midway, sprites


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    rom = Rom(sys.argv[1])
    level = int(sys.argv[2], 16)
    out = sys.argv[3] if len(sys.argv) > 3 else os.path.join("dev", "levels", "%03X.txt" % level)
    lv, time, entrance, midway, sprites = decode(rom, level)
    rows = []
    for y in range(ROWS):
        row = []
        for x in range(lv.width):
            char = lv.marks.get((x, y)) or tile_char(lv.grid[y][x])
            # Hills drawn over others get the other fill shade, so a hill in
            # front of another one reads as such.
            if char == "," and lv.layer.get((x, y), 0) % 2 == 0:
                char = ";"
            row.append(char)
        rows.append("".join(row))
    os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
    with open(out, "w") as f:
        f.write("# Generated by tools/rom/dump_level.py from level %03X. Never commit.\n" % level)
        f.write("time %d\n" % time)
        f.write("entrance %d %d\n" % entrance)
        f.write("midway %d %d\n" % midway)
        for n, sx, sy, extra in sprites:
            f.write("sprite %02X %d %d %d\n" % (n, sx, sy, extra))
        f.write("map\n")
        f.write("\n".join(rows) + "\n")
    for item in lv.unknown:
        print("not decoded:", item)
    print("wrote", out)


if __name__ == "__main__":
    main()
