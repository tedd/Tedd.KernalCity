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
   in the comments of the script (cash after shooting, in car, win state, health after death and after restart).
4. Speed: `game/test.sh game/tests/profile.txt`. The game shows its frame rate (`FPS`) and stores it at `$97`.
   The value at this time is `$11` to `$12` (17 to 18). Do not accept a change that makes it lower without a reason.
5. Automatic check: `game/check.sh` runs the function test and compares the values. Exit code 0 is a pass. The
   build pipeline runs the same check and stops the deployment if it fails. When you add a function to the game,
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

1. `gen.py` writes `tables.inc` (mathematics tables, unrolled column code), `city.inc` (map), `data.inc` (entities,
   font, sprite shapes) and `defs.inc` (constants). The generator uses a fixed random seed: the city is the same
   at each build.
2. `file_create` assembles `kernalcity.asm` to `release/kernalcity.prg`.
3. `mkcart.py` takes the two used ranges of the program (`$0810` and up, `$4000` and up) and writes
   `cartdata.inc`.
4. `file_create` writes the `.d64` and `.t64` from the `.prg`, and assembles `cart.asm` to the `.crt`.

The cartridge is 16K (`$8000-$BFFF`). `cart.asm` copies the program to RAM and jumps to `$0810`. The used size is
printed by the build (`CRT ... byte(s) of ROM`); the limit is 16,384. At this time it is 16,034: **there are
about 350 bytes left.** A larger game needs a different cartridge type (the tools write type 0 only) or
compression, or the page must load the `.prg` in a different way.

The GitHub workflow (`.github/workflows/pages.yml`) installs `c64dev` from nuget.org, runs `game/build.sh` and
`game/check.sh`, then publishes the page with the cartridge of that build. It warns when the committed `release/`
differs from the build, and it keeps the media files as the artifact `kernalcity-media`.

## 5. The game code

`game/kernalcity.asm` is one file, in sections marked with `; ====` lines:

| Section | Content |
|---|---|
| system | `sysinit` (font and characters to `$3800`, sprites to `$3000`, interrupt), `irq` (raster split, clock `ticks`), `random`, `print` |
| title | `title`, `waitfire`, `gameover` |
| new game | `gameinit`: the map to `$A000`, entities, status rows |
| control | `readjoy`, `control`, `onfoot`, `driving`, `moveplayer`, `crash`, `usecar`, `leavecar` |
| arithmetic | `smul8`, `mul16s8` (tables of squares), `log16` |
| render | `render` (two passes over the columns), `castcol` (DDA), `shade`, `drawcol`, `fillchar`, `fillcol` |
| entities | `entities`, `behave` with a jump table (`b_ped`, `b_gang`, `b_parked`, `b_traffic`, `b_case`, `b_medkit`), `runover`, `killed`, `respawn`, `emove`, `hurt`, `addcash`, `project`, `setcompass` |
| sprites | `sprites` (nearest first), `drawentity`, `hittest`, `setsprite` |
| status | `message`, `hud` |
| sound | `sfx_gun`, `sfx_shot`, `sfx_pick`, `sfx_hurt` |
| data | text, tables, includes |

Main loop: `mainloop` → `control` → `render` → `entities` → `sprites` → `hud` → `frame_done`. `dt` is the number
of 1/50 s ticks since the previous game frame; all movement is scaled with it.

Memory map:

| Range | Content |
|---|---|
| `$0010-$00AB` | Zero page variables (listed with comments at the top of the source) |
| `$0400`, `$D800` | Screen and colour RAM. Rows 0-21 are the 3D view, rows 22-24 the status display |
| `$0801-$2FFF` | BASIC line (`SYS 2064`), code from `$0810` |
| `$3000-$37FF` | Sprite shapes (copied from `spritedata`) |
| `$3800-$3FFF` | Character set: 0-63 wall and edge characters, 64-127 the font, 192-255 the font inverted |
| `$4000-` | Tables and data (`tables.inc`, `city.inc`, `data.inc`) |
| `$A000-$BFFF` | The map in RAM: cell (x, y) at `$A000 + y*256 + x`. 0 is free, other values are wall types |

`$01` is `$35` during the game: all RAM plus I/O, no ROM. The interrupt vector is the hardware vector `$FFFE`.

Rules that keep the game correct:

- **No ROM.** Do not call KERNAL or BASIC and do not read the character ROM. The web page has no Commodore ROM.
- **Delta drawing.** `drawcol` writes only cells that changed; the `prev*` arrays hold the previous frame. Code
  that writes to rows 0-21 in a different way must reset these arrays (see `gameinit`).
- **Entity tables** (`etype`, `exl/exh`, `eyl/eyh`, `ehp`, ...) have `NENT` entries; type 0 is a free entry.
  Entity numbers are fixed by `gen.py` (the cases start at entry 16).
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

- More speed: the DDA loop (`dda`, `stepx`, `stepy`) and `drawcol` take most of the time.
- The 6502 of a 1541 disk drive as a second processor.
- Music; more wall types; a larger city (the map format has room for 32 x 32 only with one-byte cell coordinates).
- A cassette image (`.tap`): the tools do not write it.
