# Test-only reference level

Everything under `dev/` exists only so Marcelo can compare the game with the
reference game side by side. It is temporary: delete the folder (and
`tools/rom/`) once the comparison is done. It must never ship:
- `dev/levels/` holds level files derived from the reference ROM and is
  git-ignored. Never commit them.
- When export presets are added, exclude `dev/*` from every preset.

## Make the level file
```sh
python3 tools/rom/dump_level.py "/path/to/rom.smc" 015
```
This writes `dev/levels/015.txt` (the first level of the second world, with
its midway point and goal) and the files of the rooms its pipes lead to
(`0FD`, `0E3`). Each file lists its screen exits (`exit SCREEN LEVEL [X Y
TYPE]`) and its entrance type (pipe exits 1-4). Map characters added for this
level: `V` vine block, `w` vine, `I` message block, `1`-`4` hidden 1-up points, `/` `\` wall-run triangles, `A` anteater egg block.

## Play it
Run the game (F5) and press F4 to switch between the test room and the
reference level. Sprites the game does not have yet are skipped; the console
lists them once.
