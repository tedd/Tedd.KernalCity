# Kernal City

An original first-person city game for the Commodore 64 (PAL), written in 6502 assembly language.
It runs on the real machine, in an emulator, and in the browser.

**Play in the browser:** https://kernal.no/ (the game starts at once; the first key or click
makes it full screen and starts the sound).

![Title](docs/title.png) ![On foot](docs/game.png) ![In a car](docs/driving.png)

## The game

Eight cases of cash are hidden in a city of 96 x 78 cells and on its beach. The city has streets with lanes,
pavements and crossings, parks and squares; the game makes it at its start from a random seed (16-bit xorshift).
Collect all cases, then escape with the boat at the end of the pier. Gang members shoot at you. Walk to a parked
car and press SPACE to take it. A car with a driver drives in its lane and stops when you stand near it: then
you can hijack it. A car is fast and it runs over enemies, but a collision with a wall costs health.
If you hit a citizen or take a car with a driver, the police come ("heat"): officers on foot who shoot, and
police cars that follow you and ram your car. The heat goes down with time. The last case gives heat 3: the way to the
boat is a chase. Medical kits give health back. The bottom line of the status display tells where the next goal
is. The music has two tunes: one for the city and one for the chase.

| Commodore 64 | Browser | Function |
|---|---|---|
| Joystick in port 2, left / right | Arrow keys or A / D | Turn |
| Joystick up / down | Arrow keys or W / S | Walk or drive forward / backward |
| Fire | Shift, X or Enter | Shoot (on foot) |
| SPACE | Space | Take or hijack the car next to you / get out |
| | F | Full screen on / off |

On a telephone or tablet the page shows touch controls.

## Download

The directory [release](release) has the game for a Commodore 64 or an emulator:

| File | Use |
|---|---|
| `kernalcity.prg` | Program file. `LOAD"KERNALCITY",8` then `RUN`, or drop it on an emulator. |
| `kernalcity.d64` | Disk image for a 1541. `LOAD"*",8,1` then `RUN`. |
| `kernalcity.t64` | Tape container for emulators. |
| `kernalcity.crt` | 16K cartridge (CRT type 0). The program is packed; the loader unpacks it at power-on. |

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

- Raycaster in character mode: 40 columns x 20 rows in extended colour mode. A raster interrupt changes to
  standard text mode for the status lines. Special edge characters give three height steps for each row, thus a
  wall has 60 height steps.
- One ray is cast for each even column (grid DDA, 8.8 fixed point, multiplication with tables of squares). An odd
  column is interpolated when its two neighbours hit the same wall at a similar distance. Each column keeps the
  result of its ray: when the player only turns, the results move sideways and only the new columns get a ray.
- The ray also finds where the floor changes (road, crossing, pavement, grass, sand, pier). The floor is drawn
  with two of the four background colours and three characters.
- Logarithm tables replace the divisions (fisheye correction, wall height, sprite projection).
- Only the cells that changed since the previous frame are written to the screen.
- People, cars and pickups are multicolour sprites in three size classes, sorted by distance and hidden behind
  walls with the depth of each column.
- The sea is a wall type that is drawn from the horizon down, thus it looks like a flat surface.
- In a car the raster interrupt starts the text mode four rows earlier: these rows are the dashboard.
- Sound: a music player in the interrupt with two SID voices; the third voice has the effects, the siren and the
  engine.
- Speed: 10 to 14 game frames per second on a PAL machine while the player moves, more when the view stands still.

## How it was made

The game was written by an AI agent (Claude) with the development tools of
[Tedd.Commodore](https://github.com/tedd/Tedd.Commodore): a cycle-exact Commodore 64 with an assembler, a
debugger, a profiler and media writers, served through the Model Context Protocol.

## Licence

GNU General Public License version 3, see [LICENSE](LICENSE).
