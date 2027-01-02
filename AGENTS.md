# Kernal City: development manual

This manual is for an AI agent (and for a person) who continues the work on this project. Read all of it before
you change the code.

## 1. What this repository is

- `game/`: a Commodore 64 game in 6502 assembly language. One source file, `kernalcity.asm`, plus generated tables.
- `release/`: the built game (`.prg`, `.d64`, `.t64`, `.crt`). These files are committed. The web page embeds
  `release/kernalcity.crt`. **After a change of the game, build and commit `release/` again**: the page gets the
  fresh build from the workflow, but the download files in the repository do not.
- `web/KernalCity.Web/`: a Blazor WebAssembly page. It runs the Tedd.Commodore emulator and starts the cartridge.
- `.github/workflows/pages.yml`: at each push to `main` it builds the game from source, runs `game/check.sh`,
  compiles the page with the cartridge of that build and publishes it to GitHub Pages (see section 4).

The game is original. Do not turn it into a copy of an existing game (names, characters, art, levels).

## 2. Tools

| Tool | Necessary for | Install |
|---|---|---|
| .NET 11 SDK | all | https://dotnet.microsoft.com/download |
| `c64dev` (Tedd.Commodore.DevTools.Cli) | assemble, run, debug, profile, write media | see below |
| Python 3 | `game/gen.py`, `game/mkcart.py` | |
| workload `wasm-tools` | Release build of the page (ahead-of-time compilation) | `dotnet workload install wasm-tools` |

### 2.1 c64dev, the Commodore 64 with a debugger

`c64dev` is a headless, cycle-exact Commodore 64 that an agent controls through the Model Context Protocol (MCP)
or from a shell. Its full manual is https://tedd.no/Tedd.Commodore/ai-devtools.md (source:
`docs/AI-DEVTOOLS.md` in https://github.com/tedd/Tedd.Commodore). Read it; each tool also describes its arguments
in `tools/list` and in `c64dev tools`.

```
dotnet tool install -g Tedd.Commodore.DevTools.Cli
```

**Version.** Version 0.1.94 or later is necessary (tools `file_create` and `state`, option `--no-roms`, option
`"listing":false` of `assemble`, address arguments with an offset such as `"exh+6"`). Check with
`c64dev tools`: it must show `file_create`. Update with `dotnet tool update -g Tedd.Commodore.DevTools.Cli`.
The tool can also be built from source:

```
git clone https://github.com/tedd/Tedd.Commodore
dotnet build Tedd.Commodore/src/Tedd.Commodore.DevTools.Cli -c Release
# the command is then Tedd.Commodore/src/Tedd.Commodore.DevTools.Cli/bin/Release/net11.0/c64dev
```

**ROM images.** None are necessary. The game uses no ROM, and all scripts of this repository start `c64dev` with
`--no-roms` (a Commodore 64 with empty ROMs). Only a test on the emulated 1541 disk drive needs the original
Commodore ROMs (`--roms <directory>` or the environment variable `C64_ROMS`). Never commit a Commodore ROM to this
repository.

### 2.2 The MCP server

`.mcp.json` in the repository root registers the server for clients that read this file (Claude Code and others):

```json
{ "mcpServers": { "c64dev": { "command": "c64dev", "args": ["mcp", "--no-roms"] } } }
```

Manual registration: `claude mcp add c64dev -- c64dev mcp --no-roms`.

- `--no-roms`: a machine with empty ROMs. It does not run to the BASIC prompt and has no disk drive. The game is
  put into memory with `assemble` and started with `cpu_set`.
- To test `release/kernalcity.d64` on the emulated 1541, start `c64dev` with `--roms <directory>` (original ROMs)
  in place of `--no-roms`.
- If `c64dev` is not in the path, put the full path of the built command in `command`.
- A machine with a window (picture and sound, a person can play): start the SDL2 or WPF front-end of
  Tedd.Commodore with `--mcp-port 6464` and connect to `http://localhost:6464/mcp`.

The machine stands still between tool calls and all results are deterministic (same calls, same cycle counts).

The tools used most in this project:

| Tool | Use |
|---|---|
| `assemble` | `{"path":"game/kernalcity.asm","listing":false}` assembles into memory and makes the labels known as symbols. |
| `cpu_set` | `{"pc":"$0810"}` sets the start address of the game. |
| `run` | `{"frames":50}`, `{"until_pc":"frame_done"}`. Stops at 50 million cycles if `max_cycles` is not given. |
| `joystick`, `key` | Input: `{"port":2,"up":true,"fire":true}`; `{"key":"space","action":"press"}` / `"release"`. |
| `screenshot`, `screen_text` | The picture (PNG) and the text screen. Look at screenshots; do not assume. |
| `mem_read`, `mem_write` | Read and change memory, for example to put an enemy in front of the player. |
| `break_set`, `step`, `trace`, `disassemble` | Debugger. |
| `profile` | Cycles for each routine. Use it before and after each optimisation. |
| `measure` | Exact cycle count between two addresses. |
| `state` | Save and load a snapshot of the machine (fast return to a test situation). |
| `file_create` | Writes `.prg`, `.d64`, `.t64`, `.crt`. |

Without MCP the same tools run from a shell: `c64dev call <tool> '<json>'` (a new machine each time) and
`c64dev script <file>` (one machine, one line `<tool> <json>` for each call). The test scripts use `script`.

## 3. Work procedure

Run all commands from the repository root. Set `C64DEV` to the command if it is not `c64dev`.

1. Change `game/kernalcity.asm` (or `game/gen.py` for tables, the city map, sprite shapes and the font).
2. Test: `game/test.sh game/tests/start.txt`, then look at the pictures in `game/tests/out/`.
3. Function test: `game/test.sh game/tests/play.txt`. Compare the printed memory values with the expected values
   in the comments of the script (cash after shooting, the parked car and its dashboard, a car with a driver, the
   police, the beach, the last case, the boat, death and restart, the city and the traffic). `game/tests/cart.txt` starts the built cartridge (after step 6).
4. Speed: `game/test.sh game/tests/profile.txt`. The game shows its frame rate (`FPS`) and stores it at `$97`.
   The value at this time is `$0A` to `$0E` (10 to 14) while the player walks or drives (`profile.txt` gives `$0A`;
   the mean of its 300 frames is 12). It is higher (to 40) when
   the player stands or only turns, because `render` then casts only the rays that are necessary. Before the large
   city with streets and long views the value was 17 to 18; before the floor lines with a step of 2 screen lines
   and the wall-only rays (see "Rays" and "The floor") it was 13 to 15: these two cost about 16 %. Do not accept a change that makes it lower without a
   reason.
5. Automatic check: `game/check.sh` runs the function test and compares the values. Exit code 0 is a pass. The
   build pipeline runs the same check and stops the deployment if it fails. The last step of the script writes the
   map and the entities to `game/tests/out`; `game/tests/city.py` (run by `check.sh`) checks that each free cell
   of the city can be reached from the start and that the cars with a driver are on the road. When you add a function to the game,
   add a test for it to `game/tests/play.txt` and a line to `game/check.sh`.
6. Build the media: `game/build.sh "$C64DEV"`. This writes `release/` and `game/cartdata.inc`. The build is
   deterministic: the same source gives the same files.
7. Commit source, generated `.inc` files and `release/` together, then push. The workflow does the rest.

`game/test.sh` runs `gen.py` first, thus the generated files are always current.

### Interactive work through MCP

```
assemble {"path":"game/kernalcity.asm","listing":false}
cpu_set  {"pc":"$0810"}
run      {"frames":30}            the title
joystick {"port":2,"fire":true}   then run 5 frames, then release
run      {"frames":60}
state    {"action":"save","name":"start"}
```

From there: change memory, give input, `run`, `screenshot`. `state load` returns to the saved point.

## 4. Build details

`game/build.sh`:

1. `gen.py` writes `tables.inc` (mathematics tables, unrolled column code), `data.inc` (entities, font, sprite
   shapes, music) and `defs.inc` (constants). The city is not in a file: the game makes it at its start
   (`mkcity`) from a fixed seed, thus it is the same in each game.
2. `file_create` assembles `kernalcity.asm` to `release/kernalcity.prg`.
3. `mkcart.py` packs the program from `$0810` to its end and writes `cartdata.inc` (the packed bytes and
   `cart_end`). The format is a simple LZ code; it is described at the top of `mkcart.py`.
4. `file_create` writes the `.d64` and `.t64` from the `.prg`, and assembles `cart.asm` to the `.crt`.

The cartridge is 16K (`$8000-$BFFF`). `cart.asm` unpacks the program to RAM at `$0810` and jumps to it. `mkcart.py`
prints the packed size and the free bytes, and stops the build if the packed program does not fit. At this time
the program is 25,740 bytes and the packed program 14,560: **there are about 1,570 bytes left.** The code must
end below `$3000` (sprite shapes; about 280 bytes are free: move data tables that are in the code part to the
data part when more room is necessary) and the data below `$7000` (`BSS`, the variables);
the source has an `.assert` for each limit.

The GitHub workflow (`.github/workflows/pages.yml`) installs `c64dev` from nuget.org, runs `game/build.sh` and
`game/check.sh`, then publishes the page with the cartridge of that build. It warns when the committed `release/`
differs from the build, and it keeps the media files as the artifact `kernalcity-media`.

## 5. The game code

`game/kernalcity.asm` is one file, in sections marked with `; ====` lines:

| Section | Content |
|---|---|
| system | `sysinit` (font and characters to `$3800`, sprites to `$3000`, interrupt), `irq` (raster split, clock `ticks`), `random`, `print` |
| title | `title`, `waitfire`, `gameover` |
| new game | `gameinit`: the city, entities (each finds a place on its floor type), status rows; `clrview`; `rand16` (16-bit xorshift); `mkcity` with `block`, `frect`, `mc_seg`; `lanedir` |
| control | `readjoy`, `control`, `turnamt`, `onfoot`, `driving`, `moveplayer`, `crash`, `usecar`, `entering`, `dashon`, `dashoff`, `leavecar` |
| arithmetic | `smul8`, `mul16s8` (tables of squares), `log16` |
| render | `render` (decides which columns need a ray), `turnview`, `mid4`, `derive`, `castcol` (DDA, also finds the changes of the floor), `gotlog`, `colshade`, `shade`, `drawcol` (wall), `floor`, `fillchar`, `fillcol` |
| entities | `entities`, `behave` with a jump table (`b_ped`, `b_gang`, `b_parked`, `b_traffic`, `b_case`, `b_medkit`, `b_polcar`, `b_boat`), `drive` (lanes), `runover`, `killed`, `addheat`, `respawn`, `emove`, `hurt`, `addcash`, `project`, `setcompass` |
| sprites | `sprites` (nearest first), `drawentity`, `hittest`, `setsprite` |
| status | `message`, `hud` |
| sound | `sfx` with its table (`sfx_gun`, `sfx_shot`, `sfx_pick`, `sfx_hurt`, `sfx_car`), `tune`, `musoff`, `sound` (called by the interrupt: the music player, the effect, the siren, the engine) |
| data | text, tables, includes |

Main loop: `mainloop` → `control` → `render` → `entities` → `sprites` → `hud` → `frame_done`. `dt` is the number
of 1/50 s ticks since the previous game frame; all movement is scaled with it.

Memory map:

| Range | Content |
|---|---|
| `$0010-$00F0` | Zero page variables (listed with comments at the top of the source) |
| `$0400`, `$D800` | Screen and colour RAM. Rows 0-19 are the 3D view (in a car rows 16-19 are the dashboard), rows 20-24 the status display |
| `$0801-$2FFF` | BASIC line (`SYS 2064`), code from `$0810` |
| `$3000-$37FF` | Sprite shapes (copied from `spritedata`) |
| `$3800-$3FFF` | Character set: 0-63 wall, floor and edge characters (40 in use; the view is in extended colour mode, thus it has these 64 only), 64-127 the font, 192-255 the font inverted |
| `$4000-$6FFF` | Tables and data (`tables.inc`, `data.inc` with the music) |
| `$7000-$75FF` | Variables without a start value (`BSS`): what is on the screen (`prev*`, `pf*`), the ray of each column (`c*`), the entities (`e*`). They are constants of the source, not labels: the test scripts use the numbers |
| `$8000-$CDFF` | The map in RAM, 96 x 78 cells: cell (x, y) at `$8000 + y*256 + x`. A free cell has its floor type (0 road, 1 crossing, 2 pavement, 3 grass, 4 sand, 5 pier); a wall has `$80` + the wall type, thus `bmi` tests for a wall |

`$01` is `$35` during the game: all RAM plus I/O, no ROM. The interrupt vector is the hardware vector `$FFFE`.

Rules that keep the game correct:

- **No ROM.** Do not call KERNAL or BASIC and do not read the character ROM. The web page has no Commodore ROM.
- **Tricks.** All that works on an original Commodore 64 is permitted: undocumented opcodes, sprite
  multiplexing, timing tricks. None of these is in use at this time.
- **Delta drawing.** `drawcol` and `floor` write only cells that changed; the `prev*` and `pf*` arrays hold what
  is on the screen. Code that writes to rows 0-19 in a different way must call `clrview`, which clears the view,
  resets these arrays and sets `rdirty`.
- **Rays.** Each column keeps the result of its ray (`craw`, `ctype`, `ccl`, `cfl1-3`, `cTa`, `cTb`). The
  correction for the column (`fishc`) is applied when the column is drawn (`colshade`). When the player only
  turns, `turnview` moves these results sideways and casts rays for the new columns only. When the player moves,
  each fourth column gets a ray. A column in the middle of two rays that hit the same wall over the same floor is
  interpolated (`mid4`, `cok` = 0), else it gets a ray. An odd column is interpolated (`derive`; its floor changes also, when the two
  neighbours have the same floors). An odd column between two different walls is a copy of the neighbour with the
  wall that the column had before, else of the nearer one (`cok` = 0). When one of the two walls is nearer than
  9 cells (`NEARLOG`), such a column gets a wall-only ray in each second frame (`wonly`): the loop without
  the floor, and the ray ends a short distance behind the near wall (`foff`, table `capoff`); then the column
  has the wall of the other neighbour (`hf_w`). Thus the edge of a near building is correct to one column while
  the player moves. A column with `cok` = 0 gets its own ray in a later frame without movement.
  The DDA has two loops: `stepx`/`stepy` look for changes of the floor; `stepx2`/`stepy2` do not, and are used
  after the third change or beyond `FLOORFAR`. A ray ends after `FAR` (32) cells at the
  skyline (`W_FAR`).
- **The city.** `mkcity` makes it with `rand16` (seed `$4BC6`): streets with a pitch of 8 cells (in each
  direction: pavement, two lanes, pavement, then a block of 4 x 4 cells). A block is one or two buildings, a
  building with a small square, a park with trees, or a square with a tower. Some parts of streets get a building,
  thus the grid is not regular; a part next to a free cell of a block stays, thus each free cell can be reached
  (`game/tests/city.py` checks it). The floor is drawn by `floor` from the list of changes that the ray found
  (up to `FLOORFAR` cells, three changes for each column).
- **The floor.** The distance of a floor change has its own logarithm, twice as fine as that of the walls
  (`logF`, `fishf`; 56 steps for each octave). `fytab` gives the screen line of the change: always an odd
  line, thus a step is 2 lines. The cell with the change shows the two floors: the tables `fpbase` and `fpcol`
  (index near floor + 8 * far floor) give the character and the ink, and the number of upper lines with the far
  floor is added to the character (1-7 upper lines empty, 8-14 upper lines set, 26-32 and 33-39 the same for the
  stripes of a crossing). `floor` has three cases: nothing changed; each change is in the same row as before
  (only the character of each cell that moved is written, `eo_1`); else the floor of the column is drawn again
  (`fl_new`). Background colours: `$D021` sky, `$D022` road,
  `$D023` pavement, `$D024` black.
- **Traffic.** Cars drive on the right: the lane with x & 7 = 2 goes south, 3 north; y & 7 = 2 west, 3 east.
  `drive` chooses ahead, right or left at the centre of a cell. People stay on the pavement and the crossings
  (`ewalk`). An entity more than 18 cells from the player comes back near the player (`respawn`, table
  `recyc`), thus the large city is never empty. To save time, an entity more than 12 cells away is examined in
  each fourth frame only (table `slow`; the police always), people and cars more than 11 cells away do not move
  (`frz`), and `project` is called only for an entity in a sector of 45 degrees that touches the view
  (`sect32`). Cases and the boat stay; a car that the player left is removed when it is far.
- **Sprite sizes.** `drawentity` chooses the size of a person and of a car at the same distances (`logz` 121,
  147): 84, 42 and smaller pixel heights, thus a person and a car next to each other have the same scale. The
  near car is four sprites (`SH_CARB`), the near person two. A crossing is never the last floor of a column:
  beyond the list of floor changes `gotlog` draws road, else the stripes would go on to the wall.
- **The car.** SPACE works only next to a car (`nearcar`, less than 0.75 cell). `entering` moves the player to
  the car in 6 frames. In the car `vbot` is 16 and the interrupt starts the text mode 4 rows earlier
  (`splitln`): rows 16-19 are the dashboard (`dashon`; `hud` writes the speed and the gear). The driver of a
  taken car becomes a citizen in one of the police entries.
- **Entity tables** (`etype`, `exl/exh`, `eyl/eyh`, `ehp`, ...) have `NENT` (32) entries; type 0 is a free entry.
  Entity numbers are fixed by `gen.py` and the tests use them: people 0-5, gang 6-9, parked cars 10-12, cars with
  a driver 13-15, cases 16-23, medical kits 24-25, the boat 26. The last four entries are for the police only
  (`e3` in `entities`); `leavecar` uses the others, thus the car that the player leaves always has an entry.
- **Game rules.** Crimes (a citizen or an officer is hit, a car with a driver is taken) call `addheat`. While
  `heat` is not zero the police come (officers `T_POLICE`, cars `T_POLCAR`), the siren sounds and the chase tune
  plays. A police car rams the car of the player; next to a player on foot it becomes an officer, who can be shot. The heat goes down with time. The last case sets the heat to 3 and makes the boat (`b_boat`) the target;
  the game is won at the boat.
- **The beach** is the map from column `SANDX` (85) to the east, with palms, two huts and the pier (row `BOATY`)
  to the boat. `zone` is the floor type under the player. The sea is wall type 14 (`W_SEA`): `shade` draws it
  from the horizon down, thus it looks flat. `hud` rotates its character (22).
- **Sound.** SID voice 1 and 2 play the music, voice 3 has the effects. All sound registers are written by
  `sound` in the interrupt or by `sfx`; `sfx` sets `sfx3` first, which stops the writes of the interrupt to
  voice 3. A tune is two byte streams made by `gen.py` (notation in its comments). The interrupt saves A, X, Y
  and clears the decimal flag; code that it calls must not use the variables of the main program.
- **Text** is printed with `print`, which adds `txtor` (`$40` font, `$C0` inverted font). Only the 64 glyphs of
  `FONT` in `gen.py` exist: upper case letters, digits and basic punctuation.

### The assembler: known behaviour

The assembler is Tedd.Commodore.Assembler (inside `c64dev`). Points that cost time before:

- An anonymous label needs a colon or its own line: `-:  lda ...`. `-       lda` is an error.
- `bne --` is read as a decrement. For a branch across an anonymous label use a named label.
- A branch to `-` goes to the nearest earlier anonymous label of **any** kind, also a `+:`. Between a `-:` and its
  branch there must be no `+:`. In the same way `+` finds the next anonymous label, also a `-:`.
- A constant used in `.fill` or as an immediate value must be defined before its use (`defs.inc` is included
  first for this reason).
- Error line numbers can be wrong after an include or a macro, and "branch out of range" does not name the
  branch. Find it by assembling after each small change.
- Only labels become symbols of the tools. Constants (`hp = $5b`) do not: use the number in tool calls.
- The scripts continue after a failed step. Read the full output of a script.

## 6. The web page

`web/KernalCity.Web` is a small Blazor WebAssembly application.

| File | Content |
|---|---|
| `App.razor` | The only component: canvas, key help, touch controls; makes the machine and starts the loop |
| `GameRoms.cs` | The ROM set of the page: empty BASIC and character ROM, and a KERNAL that is only a reset stub (`JMP ($8000)`) |
| `GameKeys.cs` | Keyboard to joystick 2 and SPACE |
| `Interop/*.cs`, `wwwroot/js/c64.js` | Canvas, sound (AudioWorklet), keyboard, animation frame loop, full screen |
| `wwwroot/index.html`, `wwwroot/css/app.css` | The page; the picture fills the window with sharp dots |

The emulator comes from the NuGet packages `Tedd.Commodore.Emulator` and `Tedd.Commodore.Hosting`.

Browser rules that cannot be changed: full screen and sound start only after a user gesture. Thus the game runs
at once in the full window, and the first key, click or touch makes it full screen and starts the sound.

The public address is https://kernal.no/ (custom domain of GitHub Pages, set in the repository settings). The
workflow reads the path of the site from GitHub and writes it into `<base href>`, thus the page works at the
domain root and at a sub-path.

Local test at a sub-path (this finds addresses that are wrongly absolute):

```
dotnet publish web/KernalCity.Web -c Release -o publish/web
mkdir -p publish/site/Tedd.KernalCity && cp -r publish/web/wwwroot/. publish/site/Tedd.KernalCity/
sed -i 's|<base href="/" */>|<base href="/Tedd.KernalCity/" />|' publish/site/Tedd.KernalCity/index.html
python -m http.server 8377 --directory publish/site      # open http://localhost:8377/Tedd.KernalCity/
```

A Debug build (`dotnet run --project web/KernalCity.Web`) is correct but too slow to play: it has no
ahead-of-time compilation.

Check after a change: the title shows text, fire starts the game, the keys move the player, the browser console
has no error.

Input detail: a short tap of a key or touch button is shorter than one game frame. `c64.js` (`MIN_KEY_MS`) and
`App.razor` (`MinPressMs`) hold each press for a minimum of 130 ms. Do not remove this.

Full screen detail: the request is made at each gesture until the browser accepts it one time; after that only
the key F and the button change it. A touch permits full screen at its end (`pointerup`), not at its start.
Safari on an iPhone has no full screen for page elements: there the game fills the browser window only.

GitHub Pages: repository Settings > Pages > Source must be "GitHub Actions".

## 7. Ideas that are not done

- More speed. A frame with movement costs about 80,000 cycles: 22,000 for the rays (20 in a frame, each about
  1,100 cycles), 4,000 for the results (`gotlog`), 10,000 for `colshade` and `shade`, 14,000 for the floor
  (about 110 cells with a floor change are written in a frame), 6,000 for the walls, 6,000 for `r_move` and
  `derive`, 8,000 for the entities, the rest for sprites, status and sound. No undocumented opcode is in use: no hot loop was found where one
  saves cycles.
- The 6502 of a 1541 disk drive as a second processor.
- A third music voice on the title; more tunes; more wall types (all 16 are in use: a type needs 4 bits in the
  tables `wcol0`, `wcol1`, `wchar`, `hlog` only, thus more types are possible with longer tables).
- A sprite multiplexer (more than 8 sprites), and sprites that are cut at the corner of a wall.
- Cars that do not drive through each other; traffic lights.
- Police cars that find a way around buildings (now they go straight toward the player).
- Smooth diagonal lines: a floor line or a roof line is one height for each column (8 dots), thus a steep line
  has steps. Characters with a slope (24 codes are free) can make these lines smooth.
- A wall-only ray for each column between two walls, in each frame (now: near walls, each second frame). All
  such columns in each frame cost 10 % of the frame rate.
- A cassette image (`.tap`): the tools do not write it.
