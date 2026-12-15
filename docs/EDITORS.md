# Editors

Plan and decisions for the creation tools (agreed with Marcelo, Dec 13 2026).
The full proposal: https://claude.ai/artifact/9JBZWXdwgLmq3jWrVq6ugZ

## Goals
- Maximum creator freedom, with Lunar Magic concepts and names (Map16, ExGFX,
  objects, acts-like, extra bits, Tweaker), shown as friendly localized names
  with the Lunar Magic term next to them.
- Editors run inside the game: one UI for touch / mouse and keyboard, and a
  second one that does everything with a gamepad (PCs with no keyboard).
- Shared content never runs code: no scripting, no Godot resources in shared
  files, every file validated on load.

## Content model
- A **pack** (like a ROM hack) holds levels, an overworld, graphics, blocks,
  objects, sprites, power-ups, playable characters, bosses and music. A single
  shared level is a pack with one level. Every record has a namespaced id
  (`base:...` for the game's own content).
- Packs have **global flags** (switch palaces, overworld events). A level
  says which flags it reads; played on its own, the creator picks their start
  state.
- Any content (the game's own included) can be imported into an editor,
  tweaked or rebuilt, and shared. Every record keeps its author and what it was
  remixed from; authors can block remixes. A credits level after the last boss
  lists everything borrowed.
- Custom behavior comes in three layers: acts-like, Tweaker-style properties
  of the built-in behaviors, and event/action rules. Bosses are sprites with
  health and phases built from the same rules.
- Playable characters replace the capybara per level; they start with the
  original's physics values and the creator can change them.
- Deviations from the original are gameplay options (pack default, per-level
  override); the original's limits that glitches depend on are options too.
- Graphics: indexed pixel art with palettes, drawn only in the built-in pixel
  editor (no image import), with simple frame animation.
- Music: SNES-quality sequencer (piano roll + tracker view, 8 channels,
  sample instruments, our own S-DSP-like synth). Imports MIDI and AddMusicK
  MML (`.txt` + `.brr` samples); the original's default instruments map to
  ours. `.spc` files are not played (they hold the original's sound driver).
  Shared music and samples rely on a report button and takedowns.
- Creator text (names, messages) is one free text field in any language.

## Build order
1. Level file format and loader (done: `scripts/data/`, `levels/`).
2. Level editor MVP, in parts:
   - 2a (done): direct Map16 painting, sprites with extra, entrance, undo/redo,
     save/open (`user://levels/*.json`), playtest (F2 both ways).
   - 2b (done): box objects kept as objects in the file: terrain (ground
     over solid earth), hill (the reference level's ledge), platform; Box
     fill (B) for any block. Slopes and water need their physics first.
   - 2c (done): rooms (Room menu: switch, new, delete, size, start room),
     pipe links (Exits tool), level settings (name, time) and gameplay
     rules (`GameRules`, applied by the game to a copy of `PlayerPhysics`).
   - 2d: the gamepad-only interface.
3. Blocks editor (in progress): blocks drawn in the level, see below.
4. Sprite editor (properties, graphics, behavior rules), power-ups, characters.
5. Overworld editor.
6. Boss editor.
7. Music editor (can move earlier; it depends on nothing else).

## Level format (version 4)
`LevelFormat` reads and writes JSON; its header documents the layout. A level
has rooms (the original's sublevels); each room has a block palette, layer 1
as run-length palette indices, block properties (item in a block, message
text, flip, hidden point number), objects (pipes), sprites as
`{type, x, y, extra}`, entrance, midway entrance and screen exits; pipes carry their links and the level its time (version 3); the level's
palettes and drawn blocks (version 4). One block
id per kind of block: variations are properties (Marcelo, Dec 13: one message
block, one surprise and one spinner block that take any item, one ramp that
flips, one pipe that stretches). Version 1 files are converted on load. Block ids are in `BlockIds`
(text maps used by tests map one character to one id), sprite types in
`SpriteIds`; unknown ids, out-of-range sizes or damaged layers make the whole
file fail to load. Bump `LevelFormat.VERSION` and keep reading older versions
whenever the layout changes.

## Blocks editor
File menu > Blocks editor, or Draw under the palette (Lunar Magic: the Map16
editor with its graphics). Data in `BlockArt`, UI in `scripts/editor/block_editor.gd`.
- Blocks are 16 x 16 pixels drawn directly (Marcelo, Dec 14: not four 8 x 8
  pieces), up to 8 animation frames with a speed in game frames, and an
  acts-like block for the behavior. Kept in the level (`blocks`, ids
  `level:N`, at most 512); a drawn block is painted like any other block and
  is listed at the end of the palette.
- Colors work like the SNES: 8 level palettes of 15 colors (0 = transparent),
  channels 0..31. Changing a color recolors every block using that palette.
- The game's own blocks use the level palettes too (like the original editor):
  each of their colors is a slot of `BlockArt.DEFAULT_COLORS` (`BASE_USERS`
  lists the blocks per palette), so a yellow terrain is one color change. The
  palettes can be edited in the blocks editor with no drawn block. Final base
  art must keep drawing from these slots.
- Pixel art is only made in the app: images are never imported (Dec 13).
- Tools: pen (right button paints transparent), fill, pick a color; frames
  add (copies the shown one) / delete; every change is one undo step.
- Acts-like choices (`BlockArt.ACTS_LIKE`): the game's blocks plus two
  hazards, spikes (solid, hurt when touched; a rider is safe) and lava
  (passable, kills once the feet are in). In the game a drawn block is the
  acts-like tile with the drawn look (`AsciiLevel.use_level_art`); bumps,
  spins and ghosted cells keep the drawn look, a hit surprise block turns
  into the plain used block.
- A surprise/spinner block can take another drawn block's look once used
  ("When hit"). The canvas outlines the solid hitbox from acts-like. Like the
  custom blocks of ROM hacks (Marcelo, Dec 14), spikes, lava and coins can
  limit their touch effect to the drawn pixels ("Effect only on drawn
  pixels", `pixel_hitbox`; any frame's pixels count).
- Solidity per kind of thing (format v5): "Solid for the capybara" and
  "Solid for sprites" (as acts-like / solid / top only / passable) give
  sprite-only blocks, enemy walls and ghost floors. A block solid in two
  different ways puts its shapes on tile physics layers 1 (collision bit 8,
  capybara mask `AsciiLevel.PLAYER_MASK`) and 2 (bit 16, sprites
  `SPRITE_MASK`); point checks go through `AsciiLevel.solid_tile(cell,
  for_player)`.
- Rules, v2 (Marcelo, Dec 14: "creativity should be the only limit"; design
  doc "Block behaviors v2", step 1 of 5): up to 16 rules per block, each
  "when <trigger> <timing>, if <conditions>, do <actions>" (`BlockRules`,
  rule cards in blocks editor > Rules). Triggers come from the capybara's
  points like GPS block code, solid or passable blocks alike: feet on top
  (MarioAbove), head from below (MarioBelow; solid blocks start it on the
  head hit), side (MarioSide), body inside (MarioBody), head inside
  (MarioHead), any touch. Timing: when contact starts, every frame, when it
  ends. Up to 8 conditions (form, spinning, riding, carrying, on the ground,
  invulnerable, moving up/down, facing, button held/pressed, x/y speed above,
  random %; each can be negated). Up to 8 actions, run in order:
  - capybara (step 2): teleport (spot picked on the map, ring in the
    editor), bounce, push away, real jump (jump table, this frame's gravity
    included), set/add X speed (as written, away from the block, or where
    it faces), set/add Y speed, no gravity this frame (rules run after
    gravity, before the move), stop, hurt, kill, set form, invulnerable N
    frames, coins, lives +/-, enter like a pipe (the rest of the actions
    run once it is in, `PipeTravel.then`), message, shake the screen, end
    the level (normal/secret; both end it like the keyhole until there is
    an overworld);
  - world, on a cell at an offset from the block or the first free cell
    from there going up/right/down/left: give item, place block ("" =
    erase), bump, shatter.
  Version 4 rules (one event, one action) convert on load (spin landing =
  feet on top + spinning).
- Level state (step 3, format v6): `LevelData.state` defines named
  switches (start on/off), counters (start value) and timers, edited in the
  "Level state" window (only the last of a list can be removed, so rule
  indices keep their meaning). `LevelState` keeps them for one try: rooms
  keep it, dying or restarting resets it. Rules read them (conditions:
  switch on, counter =/</> N, timer running), change them (switch on/off/
  flip, counter set/add, timer start/stop) and react without contact
  (triggers: switch changed, counter changed, timer ran out, room loads,
  every N frames), running for every copy of the block in the room. Events
  are capped per frame (`BlockRules.MAX_EVENTS`) so blocks that set each
  other off cannot hang the game. Switch palaces and overworld events will
  add pack-wide flags next to it.
- Sprite contacts (step 4a): triggers sprite on top / from below / at a
  side / inside (GPS SpriteV/SpriteH), checked once a frame for every
  living sprite in the "enemies" group; conditions on the touching sprite
  (its type, kicked or thrown, carried) and actions on it (knock out, stun,
  bounce, turn around, turn into a coin). Sprites made by SpriteFactory
  carry their type as meta "sprite_type".
- Moving platforms (step 4b, `scripts/level/moving_platform.gd`): sprite
  `base:platform` with properties (format v7 sprite "props"): width, when it
  starts (always, when stood on, while stood on, when left), direction,
  start speed, acceleration, top speed, delay, and solid from below (off
  like the original's, which is passable from below: $190F bit 0).
  Also: comes back to its place, dip when landed on, restarts while moving.
  The boost presets follow a community sprite's behavior (boost_platform.asm,
  by Mandew; values only, nothing copied).
  Ready-made sets: the original's gray falling platform ($C4,
  `GreyFallingPlat`), sink then rise away, rise when left, move while
  stood on, boost (jumps up when left; gold: also in the air). Solid like the original's platform sprites (`InvisBlkMainRt`
  $01:B457). It goes through blocks and erases itself outside the room.
- Templates (step 5, `scripts/data/block_templates.gd`): the blocks editor's
  Template menu gives a drawn block a ready-made behavior built from normal
  rules (growing block, exit pipe, wall-jump wall, sticky ceiling,
  trampoline, conveyors, on/off switch, on/off block + its passable copy,
  gate opened carrying something). The look stays; acts-like, solidity and
  rules are replaced (one undo step). New action move_x (moves the capybara
  without changing its speed). Every-frame contact rules run once a frame
  per block kind, however many copies the capybara touches.
  Second pass (Marcelo's review): growing block grows up to 4 (search
  `limit`) and its "(grown)" copy goes away 300 frames after the last hit
  (a level timer per block); on/off switch and block both make their other
  state and follow the switch on change and on room load (start state);
  wall jump follows GreenHammerBro's walljump block (in the air, not
  riding/carrying, jump: Y -80, X 32 away, 24 frames without holding
  toward it, `lock_toward`; spin: -74). Unlike it (Marcelo): no
  direction needs holding, it works ducking, and either button keeps the
  kind of jump (a spin stays a spin, a normal jump stays normal);
  sticky ceiling follows the sticky ceiling block (rising with jump held:
  Y -92, so leaving it by the side throws the capybara up; rising kicked
  or stunned sprites keep -32). Head hits now run block code after the
  ceiling stopped the capybara (`BlockRules.bump`). Action `spring`
  (`scripts/level/note_bounce.gd`): the note block ($02:90DE: 8 frames
  held, launch 96, 2 px up) or the springboard ($01:E623: squashed 16
  frames by DATA_01E61A, launch 80, 128 with jump/spin held). While it
  bounces the cell is solid for sprites only (the capybara is held, and
  the original skips the invisible block's sides, $00:EC6F); top contact
  needs Y speed >= 0. Note blocks run before the capybara like the
  original's bounce blocks ($00:C585): a jump pressed while held is pulled
  back next frame, one on the launch frame escapes (frame-perfect spin);
  walking while held is free and the next note block takes over.
  Every bounce hits sprites around the block (SprBlkInteract $02:86ED):
  landing on a note block knocks out what stands on/next to it; hit from
  below it bumps like any block (rule below -> bump). The quake box
  (24 x 24, ROM $02:9404) now hits enemies too, not only items (not for
  broken blocks). Note block and wall jump block are built-in base blocks
  (base:note_block, base:wall_jump; `scripts/data/block_presets.gd`): a
  look plus template rules, added to the drawn atlas by
  AsciiLevel.use_level_art and never stored in the level. A drawn block can
  act like them (gets their solidity, and their rules when it has none),
  the same way every base block is customized.
  Acts-like and Template were merged into one Model menu (Marcelo):
  BlockTemplates.models() = the base blocks, then the templates; picking
  one sets acts-like and rules (base block: none) and is kept as the
  block's optional "model". Condition `carrying` takes a kind (anything, pill
  bug, jabuti shell, key, springboard). The carryable springboard is now a
  fixed sprite (`scripts/items/springboard.gd`); the "trampoline block"
  stays a template (`scripts/data/block_presets.gd`, own looks, added to the level on
  first pick, marked "preset"). Top contact rules see a landing the frame
  after it, one frame later than the original's block code.
  Not done yet: freeze input, spawning sprites, picking
  offsets on the map, platforms driven by block rules (paths, on/off).
- TODO (Marcelo, Dec 14): check the ROM for the original's hurt/lava tiles
  (the hazards above are simplified) and add the remaining acts-like
  behaviors: ice, P-switch blocks (coin/brown block swap), doors.
  Slopes and water wait for their physics.

## Sprites editor

Proposal and Marcelo's answers (Dec 14): drawn sprites work like drawn
blocks. Build order: 1 carryable springboard (fixed sprite, done), 2 format +
basic editor (done), 3 Tweaker-style properties (done), 4 sprite rules (the block
rules system, done), 5 sprites with no Model (rules only) and spawning sprites
(done).

- `scripts/data/sprite_art.gd` (SpriteArt): a drawn sprite is
  {name, model, width, height (8..32), colors (its own 15), box, states}.
  The Model (one of SpriteArt.MODELS, a fixed sprite) gives the behavior and
  the states (SpriteArt.STATES: walk/stunned, walk/shell, fly, idle,
  up/half/down...), each with up to 8 frames and a speed. Art faces right,
  bottom middle on the feet; a blank state shows the first one. Stored in the
  level as "sprite_art" (format version 8), ids "sprite:N"; placed like any
  sprite type.
- In game (`SpriteFactory.drawn`), a drawn sprite is its Model's node with
  `SpriteLook` drawing the art (the node's own drawing hidden by
  self_modulate, mirrored when facing left, upside down while dying) and the
  art's box as `PillBug.contact_box` (where it touches the capybara; body and
  sprite-sprite sizes still come from the Model).
- Editor: `scripts/editor/sprite_editor.gd` (File > Sprites editor, or Draw
  with the sprites tool): list, name, Model, size presets, hitbox (x, y, w,
  h), state, frames, speed, pencil/fill/picker, own colors. Drawn sprites
  are listed after the fixed ones in the level editor and show their art
  there (fixed sprites keep their letter markers until the redraw).
- Properties (`scripts/data/sprite_tweaks.gd`, SpriteTweaks; the
  Properties button opens `SpritePropsWindow`): like the original's Tweaker,
  each starts at the Model's value (read from a node made for the Model) and
  the sprite stores only those it changes ("props"). Yes/no ones go to
  `PillBug.tweaks` and are read through the public hooks (`can_be_stomped`,
  `ember_proof`, `faces_on_touch`, `ignores_sprites`, `is_carryable`,
  `is_bumpable`, goal coin); walk speed, gravity and max fall set the node's
  values. Each Model lists only the properties that change something for it
  (SpriteTweaks.USED); changing the Model drops the others.
- Rules (the Rules button; RulesWindow with `for_sprite`): the block rules
  system (BlockRules) with the sprite's own triggers: the capybara lands on
  it (the stomp test), touches its side, touches it (timed start/every/end,
  checked in the capybara's turn before the usual contact,
  `check_drawn_contacts`), and its own moments (lands, hits a wall,
  appears; `_check_drawn` in `tick`), plus the global triggers for every
  copy in the room. Sprite conditions/actions work on the sprite itself
  (new: on the ground, face the capybara, walk speed). Block-only actions
  (enter pipe, spring) are left out. The "Model contact" property off
  drops the Model's own contact with the capybara (no stomp, hurt or grab),
  so rules decide: e.g. a spiky sprite you bounce off with any jump.
- Model "None" (`base:none`, SpriteFactory.make_free): a plain body that
  stands still, with no Model contact, ember/bump-proof, ignoring sprites;
  its properties and rules make it what it is.
- Action "Make a sprite" (`spawn_sprite`, a world action: offset/search from
  the block or sprite): any fixed or drawn sprite type, facing the capybara,
  with an X speed toward it (negative: away) and a Y speed (projectiles).
  At most BlockRules.MAX_SPAWNED made by rules at once; off-screen ones are
  erased by the spawner like other strays.
- Not yet: the shell-less jabuti that leaves a stomped jabuti keeps the
  default look.

## Characters and power-ups editor

Proposal and Marcelo's answers (Dec 15): a level may play with a drawn
character instead of the capybara. It starts as an exact copy (the
original's physics and abilities). Build order: 1 character base (done),
2 ability toggles and presets (floating jump, double jump, charged jump; done),
3 forms (Model small/big/pepper/kite, damage-to form, form item; done), 4 form
abilities (shoot a drawn sprite with direction, speed, straight or
bouncing, limit; fly and glide; done), 5 character and form rules (done).

- `scripts/data/character_art.gd` (CharacterArt): stored like a drawn
  sprite (SpriteArt dictionary) with model `base:capybara`, states
  "<form>_<state>" (4 forms x 15 states) and props = the PlayerPhysics
  values it changes (CharacterArt.PHYSICS, ranges; jump tables 8 values).
  Level format version 9: "characters" (blank states left out) and the
  played "character" (LevelData.character, "" = the capybara).
- Physics presets (CharacterArt.PRESETS): capybara, fast, high jump,
  floaty, heavy. Applied after GameRules.physics_for in physics_test_room.
- In game, `CharacterLook` (child of the capybara) draws the art state for
  the form and state (CharacterArt.pick falls back: same state of the
  small/big form, then the form's standing, then small). With nothing drawn
  the capybara's own look stays. The level-cleared state shows after the
  goal or keyhole, where drawn. Hitbox: the small and big block bodies
  (Capybara.small_body/big_body, set_bodies; ducking uses the small one), the
  contact boxes change by the same amount; stored as "hitbox" [sw, sh, bw, bh].
- Editor: File > Characters editor (`SpriteEditor` with `for_character`):
  no Model, box or rules; "Play this level with it" and the physics window
  (`CharacterPhysicsWindow`: basic values, Advanced for the rest, ready-made
  sets, stores only differences).
- Abilities (step 2): PlayerPhysics `can_spin` (off: the spin button jumps,
  ExtraMoves.filter), `can_run` (walk cap, no P-meter; the button still
  carries), `can_duck`, `can_carry` (stunned things are kicked),
  `can_climb`, `can_wall_run`, `can_ride`; all on for the capybara. New
  moves (`scripts/player/extra_moves.gd`, `Capybara.moves`), all off for the
  capybara: `float_frames` (hold jump while falling: y speed 0, once per
  jump, letting go ends it), `air_jumps` (a press in the air jumps with the
  normal table, refilled on landing), `charge_frames` + `charge_jump_speed`
  (duck on the ground until charged, the look flashes, the next jump starts
  at that speed). Ready-made moves (CharacterArt.MOVE_PRESETS: float 90
  frames, double jump, charged jump 60 frames / 128) add to the values
  shown; they are presets for now, freer custom moves come later.
- Forms (step 3): `scripts/data/form_art.gd` (FormArt), level format
  version 11 "forms" (ids form:N, at most 8): name, Model (a Capybara.Power:
  it plays as that form), size (small or big body), the form it goes to when
  hurt (small, big, dies, or another drawn form) and props (PlayerPhysics
  changes over the character's). `scripts/player/forms.gd` (Forms,
  `Capybara.forms`) gives and takes them (set_power clears a drawn form) and
  holds the item and hurt code moved out of capybara.gd. Their look is drawn
  in the characters editor: states "<form id>_<state>" (CharacterArt.pick
  falls back to the Model's form). Editor: File > Forms editor (FormWindow).
- Form item: sprite Model `base:form_item` (PowerItem Kind.FORM), props
  `form` (the form it gives) and `item_moves` (walks like the guava, still
  like the pepper, or rises and floats like the kite). Dropping one on a
  surprise or spinner block in the level editor puts it inside (block
  content = the sprite id, AsciiLevel Content.DRAWN). Not yet: the reserve
  box does not keep form items.
- Form abilities (step 4): a form's "shot" (FormArt.SHOT, any Model; empty =
  none, then only a pepper Model spits the ember): the drawn sprite whose art
  and box it shows, speed X (toward the facing) and Y, gravity, max fall,
  bounce (0: the ground puts it out), on-screen limit, life in frames,
  through blocks, pierce, aim with the directional pad (Ember.Aim: none, up,
  up + up diagonals, all 8 ways = also down in the air and forward from a
  duck on the ground; on the run press only), spin shots, effect
  on enemies (coin like the ember, knock out, stun, nothing); stored as the
  values that differ from the ember's (Ember.DEFAULT_SHOT), ready-made in
  FormArt.SHOT_PRESETS. `scripts/player/shooting.gd` (Shooting) spawns it
  (moved out of capybara.gd); Ember runs any shot. Editor: Shot… in the
  forms editor (ShotWindow). Flying and gliding: PlayerPhysics
  kite_takeoff_frames (0 = glide only), kite_float_fall_speed,
  kite_flight_cap, kite_climb_speed, in the physics window's own section
  (characters and forms).
- Character and form rules (step 5): "rules" on characters and forms
  (format version 12), the BlockRules system with character triggers
  (BlockRules.CHARACTER_TRIGGERS: button pressed / let go, value = BUTTONS
  index; jumps, lands, hurt, stomps) plus the global ones (switch, counter,
  timer, room loads, every N). They run on the capybara (world actions at
  its cell); a form's only while it has the form; sprite and block-only
  actions are left out (NOT_CHARACTER_ACTIONS). BlockRules.load_character
  takes them; the capybara's jumped/landed/hurt/stomped signals fire them.
  Editor: Rules button next to Movement in the characters editor and in the
  forms editor (RulesWindow.for_character).

## Importing Lunar Magic graphics

Decided by Marcelo (Dec 15), replacing the Dec 13 "no image import" rule
for SNES graphics: a .bin is 16-color pixel art like what the editors draw,
and the report button covers misuse in both cases. The blocks, sprites and
characters editors have Import… (`GraphicsImportWindow`): open a graphics pack
(.zip), a GFX/ExGFX sheet (.bin, uncompressed 4 bits per pixel,
`SnesGraphics.decode_4bpp`) or a palette (.pal: 768-byte RGB or SNES
15-bit colors). The sheet shows 16 tiles wide in the chosen palette row;
drag over whole 8 x 8 tiles (up to the drawing's size), set X/Y, mirror,
optionally take the row's 15 colors (blocks: the block's level palette),
and paste into the shown frame (erased first unless "Keep drawing"; the
window stays open). UI text never names the third-party editor (Marcelo).
Nothing in the files is run, and asm patches are ignored.

Credits are required (Marcelo: SMW Central authors must be credited): Paste
works only with the credits field filled in. A credits/readme .txt in the
zip (or next to the .bin) fills it. The credit is stored with the drawing
("credits", format v10, LevelFormat.read_credits/add_credit, at most 8
lines), shown as the name field's tip, and is meant for the automatic
credits level.

## Overworld editor

Plan agreed with Marcelo on Dec 15 (proposal: "Editor de overworld: proposta").
SMW-style maps: a main map and up to 7 submaps, 16x16 tiles (default 32x32),
path walking from spot to spot, level spots, castles that turn into ruins,
switch palaces that set a pack flag, warp stars and pipes between maps, a
start house. Every level has up to 4 exits (normal + 3 secret); a spot is
yellow with 1 exit and red with 2 or more, and the HUD shows exits found over
the total. Each exit reveals its own painted tiles. Saving is SMW-style with a
"save after any level" pack option; lives as in SMW with an infinite option.

Build order: 1 pack format, 2 playable map, 3 map editor, 4 exit events,
5 special spots (submaps, castles, palaces), 6 save and options.

### Step 1: packs

`PackData` (scripts/data/pack_data.gd) holds levels (id -> whole `LevelData`,
in list order), `OverworldMap`s (scripts/data/overworld_map.gd: size, tile
cells, spots `{x, y, model, level?, target?}`, music), global flags with
their start values and pack options. `PackFormat` stores it as JSON
(`capivara-pack` version 1); each level is stored in the level format, so
`level_alone(id)` gives a copy that plays on its own. Limits: 128 levels,
8 maps, 32 flags, maps 8..128 tiles a side.

In the editor, File > Pack opens `PackWindow`: "Add this level" moves the
open level into the pack (a new pack when none is open); then "New level",
Edit, Remove and reordering. While a level of the pack is open, File > Save
saves the whole pack to `user://packs/<name>.json`; the pack keeps unsaved
changes of the other levels in memory (`EditorSession.pack_dirty`).
The pack keeps its own copy of each level: a level file added to a pack is
not linked to it. So File > Open lists, under the single levels, the levels
of every saved pack (one title per pack); picking one edits the pack's copy
(`PackWindow.open_pack`).

### Step 2: the playable map

`PackPlay` (scripts/overworld/pack_play.gd, static) is the pack being
played: map, cell, exits found per level, and what the capybara carries
between levels (lives, coins, form, reserve item, midway level). The editor's
pack window starts it ("Play"); F2 goes back to the editor.
`OverworldScreen` (scenes/overworld.tscn) draws the map (placeholder colors;
level spots yellow with one exit, red with two or more) and walks the
capybara with `OverworldWalker`: path cells and spots are walkable; it
follows bends and stops at spots, crossings and dead ends; from a level not
cleared yet only the way back is open. Speed $D0/256 px per frame
(ROM $04:9414). A main map without spots plays on a ready-made layout of the
levels (`OverworldMap.auto_layout`, not stored). Maps store paths since pack
format version 2.

In the level, the goal ends through exit 0 and the keyhole (or the end level
rule's secret option) through exit 1; then the game returns to the map
(step 4 lets each of them pick exit 0-3).
Losing a life follows the player's choice (`GameSettings.death_mode`, F7 until
a settings menu exists): RETRY (default, Marcelo) restarts the level or its
midway point, small; MAP goes back to the map. The last life always goes to
the map as a game over (lives start again; saving comes in step 6). A retry
prompt (modern ROM hack style) is planned as a third choice.

`ScreenTransition` (scripts/ui/screen_transition.gd) runs between map and
level, through pipes and after losing a life, with the game paused: MOSAIC
(ROM $00:9F37, 15 steps of 2 frames, brightness 15 -> 0 while the mosaic grows
to 16 px, then back; to and from the map it only fades, like GMTransitionFade),
FADE, IRIS or NONE (`GameSettings`, F6). The HUD shows "Exits found/total"
(total = the exits the level can end through, `PackPlay.exits_of`).

### Step 3: the map editor

Pack window > "Map…" opens `MapEditor` (scenes/editor/map_editor.tscn, panel
`MapEditorPanel`); F2 or "Levels" goes back to the level editor. Tools:
Terrain (ready-made tiles from `OverworldDraw`: grass, water, sand, dirt, rock,
forest, snow, lava; water/lava ripple), Path, Spots (level, castle, switch
palace, star, pipe, start; one start per map), Eraser (or right click).
Clicking a spot selects it: levels, castles and palaces pick a level of the
pack, stars and pipes pick another map. The Map menu switches maps, adds or
removes submaps (stars/pipes to a removed map lead nowhere), resizes and
saves the pack. Undo/redo per stroke. An empty main map starts from the
ready-made layout. In play, a star or pipe with a target takes the capybara
to the star/pipe leading back on that map (`PackPlay.travel`); a beaten
castle is drawn in ruins.

Part 2: "Draw tiles…" (Terrain tool) opens `MapTileWindow`: the pack's own
tiles (`PackData.map_tiles`, BlockArt pixels: 16x16, up to 8 frames, speed)
in one of the pack's 8 map palettes of 15 colors (`map_palettes`; the color
picker changes a palette color for every tile using it). A map cell holds
`OverworldDraw.READY_TILES` + the drawn tile's index; removing a drawn tile
turns its cells to grass and moves the later ones down. Drawn tiles are drawn
over grass (transparent pixels show it). Pack format version 3.

### Step 4: what each exit reveals

A level has up to 4 exits (`PackData.MAX_EXITS`): 0 normal, 1-3 secret.
The goal object and goal tape sprite have an "Exit" menu (Normal, Secret
1-3; goal stored as object "exit", tape as its extra), the keyhole's menu
picks secret 1-3 (its extra 0-2), chosen before placing; a click on a placed
one with the Select tool picks it (`PickedItem`, outlined) and the menu (or
the Extra number of any sprite) then changes it, and the "end level" rule action takes normal / secret 1-3.
`PackPlay.exits_of(level)` lists the exits a level can end through (the
HUD's total).

In the map editor, a selected level spot shows "Reveals: <exit> (n)": picking
an exit paints (click/drag adds, right click or Eraser removes) the cells it
reveals, numbered in order; another tool or spot stops painting. Painting a
spot also adds its paths: the way from the opening spot first, then the
paths beyond it up to a crossing or dead end (`OverworldMap.branches`); a
path to another spot that stays shown stays shown. Stored per
spot as `reveals` {exit: [cells]} (pack format 3). In play, those cells (path
and spot) stay hidden and unwalkable until the exit is found; then
`PackPlay.reveal_queue` shows them one at a time on the map: 14 frames each,
growing in over 10 in steps of 3 (measured on a video of the original, Dec
15; the ROM reading of ColorFadeTimer, $04:EAC9/$00:AFA3, suggested 6 and
did not match). The capybara waits meanwhile; 16 frames after the last cell
it walks by itself to the first spot revealed (shortest
walkable way, stopping at each spot or crossing like a normal walk).

### Step 5: switch palaces and pack flags

A level switch (LevelState) can be marked "Pack" in the level state window:
it is then a pack flag, shared by name between the levels of a pack. Played
in a pack, it starts as `PackPlay.flags` has it (which starts from
`PackData.flags`, else the level's own start); when the level is beaten its
pack switches are copied back (`LevelState.pack_flags`). Played alone, the
level starts it as set in the window (the Dec 13 rule: cross-level state
must not break standalone play).

Block templates "Palace switch" (stepped on: turns the pack switch "Palace"
on and ends the level) and "Palace block" (passable copy in the next palette
while the flag is off, solid while on, like the on/off block). A palace spot
on the map picks the flag it shows (`spot.flag`, from `PackData.flag_names`)
and is drawn pressed once that flag is on.

The template also makes a "(pressed)" copy; stepping on the switch turns it
into that copy (`BlockTemplates.palace_press`). The level editor list has a
built-in 2x2 object `base:palace_switch` (ROM Map16 $EC-$FB: four 16x16
tiles; only the top two react, $00:EE85). Pressing empties the top row and
flattens the bottom row (the ROM's flat switch sprite $60 does the same),
sets the switch, shakes 32 frames and ends the level with the end_level mode
"switch palace" ($00:C915 replaces the player routine while $1493 is set):
from the next frame the buttons stop (NoButtons), sprites lock ($9D,
$00:C948), and the capybara keeps moving only while in the air; standing,
it stays where it pressed the switch. 16 frames later ($1493 = 8, one step
every other frame) the palace message opens and freezes everything, so a
yump stops in the air.
A switch action naming no level switch sets a pack flag directly
(`LevelState.extra_flags`).

Top-contact rules count the capybara as standing when it is on the floor
even if it jumps that frame (the ROM runs block code with the frame's
position, before the jump lifts it). This makes the Kaizo "yump" possible:
jump on exactly the first frame after landing on the switch, pressing it and
leaving it at once (tests/palace_tests.gd).

### Step 6: save and options

`PackSave` (scripts/overworld/pack_save.gd) keeps one save per pack in
`user://saves/<pack name>.json` ("capivara-save" v1): map, cell, exits found,
pack flags and what the capybara carries (lives, coins, form, reserve item;
the original saved none of these). After the reveal of a beaten castle or
palace, or of any level that changed a pack flag, the map asks "Save the
game?" (`PackPlay.save_offer`); playing a pack that has a save asks to continue it
or start a new game. A game over goes back to the last save (or the start of
the pack), with the starting lives.

Pack options (`PackData.options`, check boxes in the pack window, off by
default as ROM deviations): `save_always` (every beaten level saves at once,
no question) and `infinite_lives` (no life is lost, no game over).

The player's death option (`GameSettings.death_mode`, F7 until there is a
menu) gains PROMPT: a `ChoicePrompt` (scripts/ui/choice_prompt.gd) asks
"Retry / Back to the map" (a life is lost either way). The last life always
goes to the map.

## Level editor controls
| Action | Mouse / keyboard | Touch |
|---|---|---|
| Paint | Left button (drag paints a line) | One finger |
| Erase | Right button, or Eraser (E) + left | Eraser + one finger |
| Move the view | Middle button or Space + left drag; arrows/WASD; stick | Two fingers |
| Zoom | Wheel, + / - | Pinch |
| Tools | 1 blocks, 2 sprites, 3 start, 4 select, 5 exits | Tool bar |
| Select | Select tool: drag a box (a pipe touching it comes whole); drag inside it to move; Esc drops it | Same |
| Copy / cut / paste / erase selection | Ctrl+C / Ctrl+X / Ctrl+V (follows the pointer until a click) / Delete | Buttons in the side panel |
| Undo / redo | Ctrl+Z / Ctrl+Y (Ctrl+Shift+Z) | Tool bar |
| Mirror a ramp or hill side | R (Flip) | Flip button |
| Pipe | Press at the mouth, drag to the length (it faces away from the drag); turn the drag to bend it (stays 2 wide), drag back to undo a bend | Same |
| Terrain / hill / platform | Drag a box from any corner (platform: width only); erased whole | Same |
| Box fill | Box (B, under the palette): a drag fills a box with the block, one undo step | Same |
| Goal / checkpoint | One palette entry each (posts + tape, the original's object $15): press where the left post stands, drag up for the height. Loose posts, midway tape and goal tape sprite are kept only for converted levels | Same |
| Item in a block | Sprites tool: pick the item, click (or drag it) onto a surprise or spinner block | Same |
| Message text | Asked when placing a message block; click it again to edit | Same |
| Rooms | Room menu (tool bar): switch, new, delete, start the level here | Same |
| Link pipes | Exits tool: press one pipe, then the other (any room; switch rooms in between), then choose two-way or one-way (first → second). A linked pipe must be unlinked first. Eraser on a linked pipe unlinks it; again erases it. Esc cancels | Same |
| Level settings / rules | File menu | Same |
| Playtest / back | F2 | Play button |

Pipe links work like the maker games, not like the original's screen exits
(Marcelo, Dec 14): links are always one to one, each with its own two-way or
one-way choice, and both pipes show the pair's letter. Pipes have ids unique
in the level; each linked pipe has `link` = {room, pipe: partner id, enter}
(enter = false on the way out of a one-way link) and `label`. A link whose
partner is gone counts as no link (`LevelData.partner`). Out of a pipe the
capybara starts inside the mouth (`RoomData.pipe_exit`) and walks out like
the original's pipe exit. Screen exits stay in the format for converted
levels and are used when the pipe entered has no link. A taller
room grows upward (its bottom rows stay). Every room and level change is one undo step (the level before and after).
