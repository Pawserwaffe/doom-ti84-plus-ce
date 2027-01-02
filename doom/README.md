# Doom on the TI-84 Plus CE

Doom8088 (GPL-2.0, see LICENSE) with a small calculator layer in `src/ce/`. Edits to its own files are marked `CE:`.

To install it, see `../INSTALL.md`.

1. `python tools/convert.py DOOM1.WAD path/to/jWadUtil/src/main/resources levels` makes the game data (shareware 1.9, Episode 1): 20 files, DOOMD0-DOOMD19. With DOOM.WAD (1.9) it makes Episode 2, or Episode 3 with a `3` at the end: 25 files each, only tested in the emulator.
2. `make -j6` makes `bin/DOOMCE.8ek`.
3. The calculator only accepts the app through `../app-installer`.

It starts on the title screen with the menu open: arrows and enter choose, 2nd goes back. The start of every level reached is saved (level, skill, health, armor, weapons and ammo), with the options, in the archived appvar DOOMSAV. It is written when the game quits; dying or Load Game goes back to it.

Keys: arrows move, 2nd fires, alpha or enter uses, X walk (running is the default, see Options), stat/vars strafe left/right (or hold del with the arrows), trace map, zoom high/low/lowest detail (lower is faster, but blockier), y=/graph weapons, mode menu, clear quits.
High detail draws enemies and the weapon in full, but walls with half the columns and rows (`simplewalls` in `src/r_draw.c`).

`python tools/bench.py` replays 200 frames of demo3 in the headless emulator (settings at the top of the file), prints the speed
in all three details, and in high detail with simple walls (the release default), checks the assembly math against C, and compares every frame with `tools/bench-reference.json`. Run it after changing drawing or math code.
Add `--profile` to see which functions take the time.

Speed in the emulator at lowest detail: 16-36 frames per second with demo3's keys played on each level, at most 35 because the game itself runs 35 steps per second.

While the player turns, the last view is shown again between two views, moved by half of the turn (`R_DrawInBetween`). The game runs at most 3 steps per frame (`D_BuildNewTiccmds`), so it slows down below 12 frames per second.
