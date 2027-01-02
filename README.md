# Doom for the TI-84 Plus CE

Shareware Doom (Episode 1) as a flash app for the TI-84 Plus CE. Based on [Doom8088](https://github.com/FrenkelS/Doom8088).

<img src="images/title.png" width="270" alt="Title screen"> <img src="images/imps.png" width="270" alt="Fighting two imps"> <img src="images/imp.png" width="270" alt="Shooting an imp">

- All nine levels
- Saves at the start of each level
- Three detail levels, switched with <kbd>zoom</kbd>
- About 13-20 fps in high detail (measured in CEmu)

![High, low and lowest detail](images/detail.png)

## Installing

See [INSTALL.md](INSTALL.md). You need about 1.6 MB of free archive, arTIfiCE and Python. The game data is not included: a script downloads shareware Doom 1.9 and converts it.

Only tested on a TI-84 Plus CE Python with OS 5.8.0.

## Source

- `doom`: the game and the WAD converter
- `app-installer`: the installer
- `install`: prebuilt files

Build instructions are at the end of [INSTALL.md](INSTALL.md#building).

## Credits

- [Doom8088](https://github.com/FrenkelS/Doom8088) and [jWadUtil](https://github.com/FrenkelS/jWadUtil) by Frenkel Smeijers
- [CEaShell-Installer](https://github.com/RoccoLoxPrograms/CEaShell-Installer) by RoccoLox Programs
- [arTIfiCE](https://yvantt.github.io/arTIfiCE/)
- Doom by id Software

The game is [GPL-2.0](doom/LICENSE), the installer is [GPL-3.0](app-installer/LICENSE).
