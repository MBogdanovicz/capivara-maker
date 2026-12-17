---
name: rom-lookup
description: Check a gameplay value (speed, timer, table, rule) in the reference SNES ROM and document it. Use before implementing or changing any mechanic that should match the original.
---

# ROM lookup

The ROM is the source of truth for game feel. It never goes into the repo
(`*.smc` is git-ignored). Values already verified are in `docs/PHYSICS.md`:
**read the matching section there first** and only open the ROM for what is
missing or marked "to verify".

## Get the ROM (cloud session)
Stage it from Marcelo's device folder `/home/marcelo/Documents/SMW` with
`device_stage_files` (file `Super Mario World (U) [!].smc`). It lands in
`/mnt/user-data/uploads/SMW/`, which the tool finds by default (or set `SMW_ROM`).
The same folder has the first study, `SMW-Fisica-Detalhada-ROM.md`; it took
the ice table for the normal one, so trust `docs/PHYSICS.md` over it.

## Tool
`python3 .claude/skills/rom-lookup/smwdis.py` (hex numbers, LoROM + 512-byte header):
- `dis BANK ADDR [N]` disassemble, `data BANK ADDR [N]` hex dump
- `find HEX [BANK]` byte pattern, e.g. `find A97F8D9714` = `LDA #$7F; STA $1497`
- `ptrs BANK ADDR N` read a pointer table

Cheapest path: `find` the store to the RAM address you care about
(`85xx` STA dp, `8Dxxxx` STA abs, `9Dxxxx` STA abs,x, `A9vv` LDA #imm before it),
then `dis` 20-40 instructions around the hit. Verify the code that indexes a
table, not just the table bytes.

## RAM map (player)
`$7B:$7A` X speed (whole:sub, 16-bit), `$7D` Y speed, `$94/$96` X/Y position,
`$76` facing, `$19` power (0 small, 1 big, 2 cape, 3 fire), `$71` animation
state, `$1496` animation timer, `$1497` invulnerability, `$9D` world freeze,
`$13E4` P-meter, `$140D` spin jump, `$72` air state, `$77` blocked sides.

## RAM map (objects)
Sprites (X = slot): `$9E` number, `$14C8` status, `$AA`/`$B6` Y/X speed,
`$D8`/`$E4` Y/X low, `$1540` timer, `$157C` direction, `$1588` blocked.
Extended sprites (fireballs): `$170B` number, `$1747`/`$173D` X/Y speed.
Bounce blocks: `$1699` type, `$16B1` Y speed, `$16C5` bounce timer, `$18CE` spin timer.
Coin pops: `$17D0`, Y speed `$17D8`.

## Entry points found so far
| What | Where |
|---|---|
| Pointer dispatcher (`JSL $0086DF`, word table follows) | everywhere |
| Sprite init / main pointer tables | `$01:817D` / `$01:85CC` (index = sprite number) |
| Extended sprite main table | `$02:9B2B`; fireball = type 5 at `$02:9FAF` |
| Bounce block table | `$02:9062`; spawn `$02:8840`; coin above -> invisible solid `$02:9265`-`$02:9350` |
| Hurt / kill player | `$00:F5B7` / `$00:F606` |
| Power-up collected | `$01:C540` (jump table at `$01:C554`) |
| Reserve box: store table / drop / falling item | `$01:C540` ItemBoxSprite / `$02:8008` (select `$00:C569`, hurt `$00:F5F3`) / `$01:C383` |
| Green bouncing flier / jumping plant / volcano plant + fire | GreenParaKoopa (`$01:8C8C-8CB7`) / `$02:E0CD` / `$02:DF93`, VolcanoLotusFire (bank $02 ext. sprite $0C) |
| Stomp on unstompable sprite / sprite becomes another on stomp | `$01:A8C9` / `$01:A998` (SpriteToSpawn) |
| Super Koopa main / feather spawn / sprite load | `$02:EB31` / `$02:EADA` / `$02:A7FC` |
| Grow/shrink animation end | `$00:D129-D15A` |
| Player block interaction | `$00:ED30-EF80` (head bonk `$00:ED3B`, spin break `$00:EE5C`) |
| Player clipping vs sprites | `$03:B664` (tables `$03:B65C`, `$03:B660`) |
| Player block points X / Y | `$00:E830` / `$00:E89C` (6 points per size) |
| Horizontal speed / jump / gravity | `$00:D5F2-D7A4`, tables in docs/PHYSICS.md |
| Sprite gravity / max fall | `$01:9030` / `$01:902E` |
| Player-enemy contact, stomp | `$01:A7DC-AA33` |
| Frame order: player / sprites / extended sprites | `$00:A2DF` / `$01:808C` / `$02:8AB1` |
| Player routine order: move, blocks, ..., speed, power actions | `$00:CD30` `DC2D`, `E92B`, ..., `D5F2`, `D062` |
| Fireball spawn / spin-jump auto fire | `$00:FEA8` / `$00:D081` |
| Skid index, P-meter update | `$00:D6F4-D73F`, `$00:D968` |
| Sprite status dispatch (09 stunned, 0A kicked, 0B carried) | `$01:8133` -> `$01:953C`, `$01:9913`, `$01:9F71` |
| Carried release (kick / up / drop) | `$01:A015-A0B0` |
| Stun timer and wake-up | `$01:965C-96D7` |
| Sprite vs sprite contact | `$01:A40D`, status matrix `$01:A4F2`, kill both `$01:A685` |
| Sprite tweaker tables ($1656, $1662, $166E, $167A, $1686, $190F) | `$07:F26C`, `F335`, `F3FE`, `F4C7`, `F590`, `F659` (+ sprite number) |
| Walker speed table / per-sprite flags | `$01:88EC` / `$01:88F0` |
| Shell-less walker main (slide, daze, enter shell) / shelled walker main | `$01:8904-8AD9` / `$01:8AFC` |
| Stunned occupant pushed out (stomp: timer 1, slide; wake: timer 3, hop) | `$01:96E1-9762` |
| Sliding shell (status 0A) / wall hit + block | `$01:9913` / `$01:999E` |
| Stomp outcome by tweakers (squash, shell, stop kicked) | `$01:A947-AA2F` |
| Walker enters an empty shell / sliding-koopa touch (kick away) | `$01:A6D9-A777` / `$01:B12A` |
| Bounce block hits a sprite (bump from below) | `$02:93AC-94C0` |
| Mount tongue: states / catch / tip tables / spit | `$01:F0A2` / `$01:F524` / `$01:F60A`, `$01:F61A` / `$01:F1F0` |
| Pipe entry (side / vertical) / pipe animations / pipe exit setup | `$00:F3C4` / `$00:F3E9` / `$00:D17B-D278` / `$00:A740` |
| Level entrance, secondary exits (tables `$05:F800-FE00`) | `$05:D7F0-D8F5` |
| Chuck main / own player contact / baseball | ChucksMain `$02:C1F5` (state table right after `$02:C32B`) / `$02:C79D` / Baseball `$02:A254` |
| Fireball vs sprites (5-hit counter $1528) / cape vs extended sprites | FireRtLoopStart (bank 02) / `$02:9631` |
| Sprite clipping tables / player clipping / overlap test | `$03:B56C..B620` / `$03:B664` / `$03:B72B` |
| Level data: layer 1 / sprite pointer tables, header loader, entrances | `$05:E000` / `$05:EC00` (bank 07) / `$05:D8xx` / `$05:F000-F600` |
| Level object routines (ledges, pipes, edges, extended single tiles) | bank `$0D` (SMWDisX bank_0D.asm), decoder `tools/rom/dump_level.py` |
| Block contents by tile ($111-$12D), item ids -> sprites | `$00:F160` IntBlk_* tables / `$02:88A3` SpriteInBlock |
| Midway tape, big coins (page 0 touch tiles) | `$00:F2D8`, `$00:F332` |
| Goal tape sprite $7B | `$01:C089` init, `$01:C09E` main |
| Climb start / climbing / growing vine | `$00:CD39` / `$00:DB17` / `$01:C183` |
| Wall run: start / move / collision / fall off; slope heights | `$00:F005` / `$00:DC2D` / `$00:EAE9` / `$00:EB48`; SlopeHeights, slope types `$00:E55E` |
| Page 0 blocks (hidden 1-up points; only the center point runs them) | `$00:F28C` |
| Mount (sprite $35): main, mount check, dismount, hit by enemies | `$01:EBCA`, `$01:ED10`, `$01:ED9E`, `$01:F622-F74B` |
| Egg ($2C): from block, landing, hatch | `$02:89D7`, `$01:9590`, `$01:F799-F86F` |
| Springboard ($2F): main, squash tables | `$01:E623`, `$01:E611` / `$01:E61A` |
| Sprite tweaker values by sprite (SMWDisX) | bank_07.asm `Sprite1656Vals` and the five tables after it |
| Community disassembly with labels (SMWDisX, bank_01.asm) | github.com/IsoFrieze/SMWDisX |

## After a lookup
Put the value in code with a comment citing the address, add a row to the
right table in `docs/PHYSICS.md` (source column `ROM $BB:AAAA`), and add any
new routine to the table above.
