# Installation guide

Installing takes four steps:

1. [Make the level files](#step-1-make-the-level-files) on your computer
2. [Install the app](#step-2-install-the-app) on the calculator
3. [Send the level files](#step-3-send-the-level-files)
4. [Play](#step-4-play)

Also here: [controls](#controls), [saving](#saving), [fixing problems](#fixing-problems), [updating](#updating), [removing](#removing) and [building it yourself](#building-it-yourself).

> [!WARNING]
> **Back up your calculator first.** The installer writes directly to the calculator's storage. It has only been used on a TI-84 Plus CE Python with OS 5.8.0, so other models and versions are untested. You install it at your own risk.

## Before you start

**On the calculator**

- A charged battery
- About **1.8 MB of free archive memory**. To check, press <kbd>2nd</kbd> <kbd>+</kbd> and choose **2**, then look at `ARC FREE`
- [arTIfiCE](https://yvantt.github.io/arTIfiCE/), which lets the calculator run the installer. Its site tells you which version fits your OS. You don't need it on OS 5.4 or earlier

**On the computer**

- TI Connect CE, free from [Texas Instruments](https://education.ti.com) (search the site for its name)
- [Python 3](https://www.python.org/downloads/)
- `DOOM1.WAD` from the shareware version of Doom, **version 1.9**
- This project: on its GitHub page, choose **Code**, then **Download ZIP**, and extract it
- [jWadUtil](https://github.com/FrenkelS/jWadUtil), downloaded and extracted the same way. It has some replacement pictures that the game needs

## Step 1: Make the level files

1. Put `DOOM1.WAD` in this project's main folder, next to this guide.
2. Open a terminal in that folder.
3. Run this command, replacing `path/to/jWadUtil` with the folder where you extracted jWadUtil:

   ```
   python doom/tools/convert.py DOOM1.WAD "path/to/jWadUtil/src/main/resources" levels
   ```

**It worked if** it prints `982 lumps, 24 appvars, 1539976 bytes`, and there is a new `levels` folder with 24 files, `DOOMD0.8xv` to `DOOMD23.8xv`.

## Step 2: Install the app

> [!IMPORTANT]
> Do this before you send the level files, because the installer needs the free space.

1. Connect the calculator to the computer and leave it on its home screen.
2. In TI Connect CE, send all five files from the `install` folder. Set the location to **Archive**.
3. On the calculator, tidy up the storage:
   1. Press <kbd>2nd</kbd> <kbd>0</kbd> to open the catalog, then <kbd>tan</kbd> to jump to G.
   2. Choose `GarbageCollect` and press <kbd>enter</kbd> twice.
   3. Choose **2: Yes** and wait for `Done`.
4. Start arTIfiCE and run `DOOMINST`. Keep the calculator on and plugged in while it works.
5. At `Delete installer files?`, choose **Yes**. **No** is selected at first.
6. Go back to the home screen and run `GarbageCollect` once more.

**It worked if** the installer said `Successfully installed` and `DOOMCE` is in the <kbd>apps</kbd> menu. Don't open it yet: it can't run without the level files.

## Step 3: Send the level files

1. In TI Connect CE, send all 24 files from the `levels` folder. Set the location to **Archive**.
2. Refresh the list of files on the calculator.

**It worked if** the list shows every file from `DOOMD0` to `DOOMD23`. If one is missing, send it again.

## Step 4: Play

Press <kbd>apps</kbd> and choose `DOOMCE`. You don't need arTIfiCE or the computer any more.

## Controls

| Key | In the game |
|---|---|
| Arrow keys | Move and turn |
| <kbd>2nd</kbd> | Fire |
| <kbd>alpha</kbd> or <kbd>enter</kbd> | Open doors, use switches |
| <kbd>stat</kbd> / <kbd>vars</kbd> | Step left / right |
| <kbd>y=</kbd> / <kbd>graph</kbd> | Change weapon |
| <kbd>trace</kbd> | Show the map |
| <kbd>X,T,θ,n</kbd> | Walk instead of run |
| <kbd>zoom</kbd> | Change detail: high, low, lowest |
| <kbd>mode</kbd> | Open or close the menu |
| <kbd>clear</kbd> | Quit |

| Key | In menus |
|---|---|
| Arrow keys | Move |
| <kbd>enter</kbd> | Choose, or answer yes |
| <kbd>2nd</kbd> | Go back, or answer no |

## Saving

The game saves by itself each time you reach a new level. There is one save, and it always holds the latest level.

- **Quit with <kbd>clear</kbd> or Quit Game.** That is when the save is stored permanently. If the calculator crashes or loses power first, you lose the progress since you last quit.
- **Load Game** takes you to the start of the saved level, with the health, armor, weapons and ammo you had there. Dying does the same.
- **Nothing is saved during the first level.** If you start a new game and finish its first level, it replaces your old save.

## Fixing problems

### On the computer

**`Expected the shareware DOOM1.WAD, version 1.9`**
Your `DOOM1.WAD` is a different version or has been changed. The right file has the MD5 checksum `f0cefca49926d00903cf57551d901abe`.

**TI Connect CE says the calculator is busy**
Close any program or error message on the calculator, go back to the home screen and refresh.

**A level file is missing after sending**
Run `GarbageCollect` on the calculator, then send that file again.

### In the installer

**`Out of archive space`**
Run `GarbageCollect` and try again. If that doesn't help, free some archive memory.

**`Already installed`**
Delete the old app first: press <kbd>2nd</kbd> <kbd>+</kbd>, choose **2**, then **Apps**, and delete `DOOMCE`.

**`Unsupported OS version`**
The installer doesn't support the calculator's OS.

**`ERROR: BAD ADDRESS` after choosing Yes**
The app is already installed at this point, so choose **Quit** and continue with step 2, number 6.

This can happen when space is tight: the installer overwrites one of its own files while writing the app, then can't delete it. A `DoomIn` file with a wrong size may stay in the file list. You can play with it there, but it has to go before you install a new version. In an emulator, resetting the RAM removed it. That also erases everything stored in RAM, so back it up first.

## Updating

1. In the game, press <kbd>clear</kbd> to store your progress. It is kept in a file called `DOOMSAV`.
2. Delete `DOOMCE` from the calculator.
3. Check that you have about 430 kB of free archive memory. If not, delete a few `DOOMD` files as well.
4. Follow [step 2](#step-2-install-the-app) with the new version's files.
5. Send back any `DOOMD` files you deleted.

## Removing

Press <kbd>2nd</kbd> <kbd>+</kbd> and choose **2**. Then delete:

- `DOOMCE`, under **Apps**
- `DOOMD0` to `DOOMD23` and `DOOMSAV`, under **AppVars**

## Building it yourself

You only need this if you want to change the game.

1. Install the [CE C/C++ toolchain, version 16.0](https://github.com/CE-Programming/toolchain/releases/tag/v16.0).
2. In the `doom` folder, build the app and split it into parts:

   ```
   make -j6
   convbin -j 8ek -i bin/DOOMCE.8ek -k 8xv-split --maxvarsize 65200 -o bin/DoomIn.8xv -n DoomIn
   ```

3. In the `app-installer` folder, build the installer. Use a Bash terminal, such as Git Bash, for this command:

   ```
   make NAME=DOOMINST APPVAR_PREFIX='"DoomIn"'
   ```

Send the four `DoomIn` files from `doom/bin` and `app-installer/bin/DOOMINST.8xp`. [`doom/README.md`](doom/README.md) has notes on the code and the speed test.
