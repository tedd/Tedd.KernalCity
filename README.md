# Kernal City

An original first-person city game for the Commodore 64 (PAL), written in 6502 assembly language.
It runs on the real machine, in an emulator, and in the browser.

**Play in the browser:** https://tedd.github.io/Tedd.KernalCity/ (the game starts at once; the first key or click
makes it full screen and starts the sound).

![Title](docs/title.png) ![On foot](docs/game.png) ![In a car](docs/driving.png)

## The game

Eight cases of cash are hidden in the yards of a city of 32 x 32 cells. Collect them all. Gang members shoot at
you. If you hit a citizen, the police come ("heat"). Parked cars can be taken: a car is fast and it runs over
enemies, but a collision with a wall costs health. Medical kits give health back. The bottom line of the status
display tells where the next case is.

| Commodore 64 | Browser | Function |
|---|---|---|
| Joystick in port 2, left / right | Arrow keys or A / D | Turn |
| Joystick up / down | Arrow keys or W / S | Walk or drive forward / backward |
| Fire | Shift, X or Enter | Shoot (on foot) |
| SPACE | Space | Get into the car in front of you / get out |
| | F | Full screen on / off |

On a telephone or tablet the page shows touch controls.

## Download

The directory [release](release) has the game for a Commodore 64 or an emulator:

| File | Use |
|---|---|
| `kernalcity.prg` | Program file. `LOAD"KERNALCITY",8` then `RUN`, or drop it on an emulator. |
| `kernalcity.d64` | Disk image for a 1541. `LOAD"*",8,1` then `RUN`. |
| `kernalcity.t64` | Tape container for emulators. |
| `kernalcity.crt` | 16K cartridge (CRT type 0). Starts at power-on. |

The game has its own font and uses no ROM routine, thus it needs no KERNAL, BASIC or character ROM after the start.

## Repository

| Path | Content |
|---|---|
| [game](game) | The source of the game: `kernalcity.asm`, the generators `gen.py` and `mkcart.py`, the cartridge loader `cart.asm`, the build script and the test scripts. |
| [release](release) | The built media files (committed; the page embeds `kernalcity.crt`). |
| [web/KernalCity.Web](web/KernalCity.Web) | The web page: the [Tedd.Commodore](https://github.com/tedd/Tedd.Commodore) emulator compiled to WebAssembly. |
| [.github/workflows/pages.yml](.github/workflows/pages.yml) | Builds and tests the game, compiles the page and puts it on GitHub Pages at each push to `main`. |
| [AGENTS.md](AGENTS.md) | The development manual: tools, MCP server, build, tests, structure of the code. Written for AI agents and for persons. |

## Technique

- Raycaster in character mode: 40 columns x 22 rows in extended colour mode. A raster interrupt changes to
  standard text mode for the status lines. Special edge characters give three height steps for each row, thus a
  wall has 66 height steps.
- One ray is cast for each even column (grid DDA, 8.8 fixed point, multiplication with tables of squares). An odd
  column is interpolated when its two neighbours hit the same wall at a similar distance.
- Logarithm tables replace the divisions (fisheye correction, wall height, sprite projection).
- Only the cells that changed since the previous frame are written to the screen.
- People, cars and pickups are multicolour sprites in three size classes, sorted by distance and hidden behind
  walls with the depth of each column.
- Speed: 17 to 18 game frames per second on a PAL machine.

## How it was made

The game was written by an AI agent (Claude) with the development tools of
[Tedd.Commodore](https://github.com/tedd/Tedd.Commodore): a cycle-exact Commodore 64 with an assembler, a
debugger, a profiler and media writers, served through the Model Context Protocol.

## Licence

GNU General Public License version 3, see [LICENSE](LICENSE).
