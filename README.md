<div align="center">

# Doom for the TI-84 Plus CE

**The shareware episode of Doom, running on a graphing calculator in color and full screen.**

<img src="images/title.png" width="270" alt="Title screen with the main menu"> <img src="images/imps.png" width="270" alt="Two imps throwing fireballs at a player with a shotgun"> <img src="images/imp.png" width="270" alt="The player shooting an imp up close">

**[Install it](INSTALL.md)** · [Controls](INSTALL.md#controls) · [Fix a problem](INSTALL.md#fixing-problems) · [Build it](INSTALL.md#building-it-yourself)

</div>

## Features

- **The whole shareware episode**: all nine levels, with their enemies, weapons, secrets and map
- **Automatic saving** at the start of every level you reach
- **Three detail settings**, so you can choose between a sharper picture and a faster game
- **A normal calculator app**: once installed, it starts from the apps menu

There is no sound, because the calculator has no speaker.

## Requirements

| What | Details |
|---|---|
| **Calculator** | TI-84 Plus CE. Developed for the Python edition with OS 5.8.0; other models and versions are untested |
| **Free archive memory** | About 1.8 MB |
| **Computer** | TI Connect CE and Python 3 |
| **Game data** | `DOOM1.WAD` from shareware Doom 1.9 |

Doom's levels and artwork are not included. The [installation guide](INSTALL.md) shows how to make the level files from your own copy of the shareware game.

## Speed

Measured in an emulator set up to match the calculator's timing, in high detail:

| Situation | Frames per second |
|---|---|
| Standing at the start of the first level | about 13 |
| Walking through the first level | about 20 |

Press **zoom** while playing to change the detail. Lower settings are faster and blockier:

![The same view in high, low and lowest detail](images/detail.png)

## What's in this repository

| Folder | Contents |
|---|---|
| [`install`](install) | The ready-made app, split into parts, and its installer |
| [`doom`](doom) | The game's source code and the level converter |
| [`app-installer`](app-installer) | The installer's source code |

## Credits

- **[Doom8088](https://github.com/FrenkelS/Doom8088)** by Frenkel Smeijers is the game this port is based on. It builds on id Software's source release and PrBoom. License: [GPL-2.0](doom/LICENSE). Changes to its files are marked `CE:`.
- **[jWadUtil](https://github.com/FrenkelS/jWadUtil)**, also by Frenkel Smeijers, is the original of the level converter.
- **[CEaShell-Installer](https://github.com/RoccoLoxPrograms/CEaShell-Installer)** by RoccoLox Programs installs the app. License: [GPL-3.0](app-installer/LICENSE).
- **[arTIfiCE](https://yvantt.github.io/arTIfiCE/)** makes it possible to run the installer on recent calculators.

Doom is a trademark of id Software. This project is not affiliated with id Software or Texas Instruments.
