# Installation

Back up your calculator first. The installer writes straight to flash and has only been used on a TI-84 Plus CE Python with OS 5.8.0.

## Requirements

- About 1.6 MB of free archive (<kbd>2nd</kbd> <kbd>+</kbd> <kbd>2</kbd>, `ARC FREE`)
- [arTIfiCE](https://yvantt.github.io/arTIfiCE/) (not needed on OS 5.4 and older)
- [TI Connect CE](https://education.ti.com)
- [Python 3](https://www.python.org/downloads/)
- This repository, downloaded as a ZIP and extracted

## 1. Make the level files

Open a terminal in the extracted folder and run:

```
python doom/tools/get_levels.py
```

This downloads shareware Doom 1.9 (from Debian) and a few pictures from [jWadUtil](https://github.com/FrenkelS/jWadUtil), and creates `DOOMD0.8xv` to `DOOMD19.8xv` in `levels`.

To use files you already have:

```
python doom/tools/convert.py DOOM1.WAD "path/to/jWadUtil/src/main/resources" levels
```

## 2. Install the app

Don't send the level files yet. The installer needs the space.

1. Connect the calculator, leave it on the home screen and open TI Connect CE. Drag in the five files from `install`, choose **Archive** as the destination and send them.
2. Run `GarbageCollect` from the catalog (<kbd>2nd</kbd> <kbd>0</kbd>).
3. Run `DOOMINST` from arTIfiCE. Don't turn the calculator off while it runs.
4. Choose **Yes** when it asks to delete the installer files.
5. Run `GarbageCollect` again. If you skip this, a level file can go missing in the next step.

## 3. Send the level files

Send all 20 files in `levels` to the archive the same way, then check that they are all in the calculator's file list. If one is missing, send it again.

Start `DOOMCE` from the <kbd>apps</kbd> menu.

## Controls

| Key | Action |
|---|---|
| Arrows | Move and turn |
| <kbd>2nd</kbd> | Fire, back in menus |
| <kbd>alpha</kbd> / <kbd>enter</kbd> | Use |
| <kbd>stat</kbd> / <kbd>vars</kbd> | Strafe left / right |
| <kbd>y=</kbd> / <kbd>graph</kbd> | Change weapon |
| <kbd>X,T,θ,n</kbd> | Walk |
| <kbd>trace</kbd> | Map |
| <kbd>zoom</kbd> | Detail |
| <kbd>mode</kbd> | Menu |
| <kbd>clear</kbd> | Quit |

For yes/no prompts, <kbd>enter</kbd> is yes and <kbd>2nd</kbd> is no.

## Saving

The game saves when you reach a new level. There is one save slot. Load Game and dying both put you back at the start of that level with what you had.

The save is only written to the archive when you quit with <kbd>clear</kbd> or Quit Game.

## Troubleshooting

| Problem | Fix |
|---|---|
| `Expected the shareware DOOM1.WAD, version 1.9` | Wrong WAD. The MD5 should be `f0cefca49926d00903cf57551d901abe`. |
| `Out of archive space` | Run `GarbageCollect`, or free some archive. |
| `Already installed` | Delete `DOOMCE` in <kbd>2nd</kbd> <kbd>+</kbd> <kbd>2</kbd>, under Apps. |
| `Unsupported OS version` | The installer doesn't support your OS. |
| `ERROR: BAD ADDRESS` after choosing Yes | The app is installed. Choose Quit and continue with step 2.5. See below before updating. |
| Calculator is busy | Go back to the home screen and refresh TI Connect CE. |

`BAD ADDRESS` means the installer overwrote one of its own files. A broken `DoomIn` file can stay in the file list and has to be cleared before you install another version. To clear it, archive anything in RAM you want to keep, then reset **All RAM** from <kbd>2nd</kbd> <kbd>+</kbd> <kbd>7</kbd> (tested in CEmu). This erases everything still in RAM. Don't choose a reset that includes the archive.

## Updating

Version 1.0 had other level files: delete all the `DOOMD` files and `DOOMCE`, and repeat steps 1 to 3.

Otherwise, delete `DOOMCE` and repeat step 2. This takes about 460 kB of free archive. If you don't have it, delete a few `DOOMD` files and send them again afterwards. Your save is in `DOOMSAV`.

## Uninstalling

Delete `DOOMCE`, `DOOMD0` to `DOOMD19` and `DOOMSAV`.

## Building

Install the [CE toolchain v16.0](https://github.com/CE-Programming/toolchain/releases/tag/v16.0). In `doom`:

```
make -j6
convbin -j 8ek -i bin/DOOMCE.8ek -k 8xv-split --maxvarsize 65200 -o bin/DoomIn.8xv -n DoomIn
```

In `app-installer`, from a Bash shell:

```
make NAME=DOOMINST APPVAR_PREFIX='"DoomIn"'
```
