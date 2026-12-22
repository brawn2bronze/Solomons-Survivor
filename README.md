# Solomon's Survivor

![Solomon's Survivor](docs/media/cover.png)

**The seals are breaking. Everything is getting out.**

A pixel-art survivor roguelite where standing still gets you killed. Pick a hero, carve through the horde, and evolve
your weapon into something ridiculous.

- **14 survivors:** 5 ready from the start, 9 to unlock by playing
- **224 evolutions** that change how you fight, not just your numbers
- **3 acts**, each ruled by a demon lord
- **More survivors coming** in future updates

## Play

| | |
| --- | --- |
| Browser | On the itch.io page |
| Android | [Download the latest APK](https://github.com/brawn2bronze/Solomons-Survivor/releases/latest/download/SolomonsSurvivor.apk) |
| All versions | [Releases](https://github.com/brawn2bronze/Solomons-Survivor/releases) and the [changelog](CHANGELOG.md) |

**Controls:** WASD or arrow keys to move, Esc to pause. Your weapons fire on their own. On a phone, use the on-screen stick.

![Fighting the horde](docs/media/screenshot_1.png)

![Character select](docs/media/screenshot_2.png)

## Found a bug?

[Open an issue](https://github.com/brawn2bronze/Solomons-Survivor/issues) with the version, your hero, and what happened.

## Build it yourself

1. Install [Godot 4.7.2](https://godotengine.org/download) (standard version, no C#).
2. Clone this repository and import `survivor/project.godot`. The first open takes a minute while Godot imports the art.
3. Press F5.

| Folder | What is in it |
| --- | --- |
| `survivor/src`, `survivor/autoload` | Game code (GDScript) |
| `survivor/data` | Heroes, weapons, enemies and acts, as Godot resources |
| `survivor/art`, `survivor/audio` | Sprites, music and sound |
| `survivor/tests`, `survivor/tools` | Checks and asset tools; see `survivor/tests/README.md` |
| `docs` | [How to release](docs/RELEASING.md) and the [itch.io page text](docs/ITCH_PAGE.md) |

## License

All rights reserved. You are welcome to read the source and play the game; please ask before reusing the code, art or music.
