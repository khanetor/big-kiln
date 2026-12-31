# Big Kiln

A small 3D survival game about keeping a village alive in the snow. Feed the kiln, thaw out frozen villagers, build them a home, and outlast the last blizzard.

![A finished village around the kiln, with ropeways running to the sawmill](docs/screenshots/village.webp)

| | |
|---|---|
| ![The player walking through the snow towards a frozen villager](docs/screenshots/rescue.webp) | ![The kiln lighting up the village at night](docs/screenshots/night.webp) |
| ![The last blizzard blowing over the village](docs/screenshots/blizzard.webp) | ![The village council asking how to fill the kettle](docs/screenshots/council.webp) |

Written in [Zig](https://ziglang.org) with [raylib](https://www.raylib.com), through [raylib-zig](https://github.com/raylib-zig/raylib-zig). All sounds and music are synthesised at startup, so there are no audio files.

## Download

Get the latest version from [Releases](https://github.com/khanetor/big-kiln/releases/latest):

| System | File | Needs |
|--------|------|-------|
| Windows | [big-kiln-windows-x86_64.zip](https://github.com/khanetor/big-kiln/releases/latest/download/big-kiln-windows-x86_64.zip) | 64-bit Intel or AMD |
| macOS | [big-kiln-macos-universal.zip](https://github.com/khanetor/big-kiln/releases/latest/download/big-kiln-macos-universal.zip) | macOS 13 or later, Apple silicon or Intel |
| Linux | [big-kiln-linux-x86_64.AppImage](https://github.com/khanetor/big-kiln/releases/latest/download/big-kiln-linux-x86_64.AppImage) | 64-bit Intel or AMD, glibc 2.36 or later (Debian 12, Ubuntu 24.04), and FUSE |

- **Windows:** Right-click the ZIP and select **Extract All**, then double-click `Big Kiln.exe`. If SmartScreen warns about the unsigned app, select **More info → Run anyway**.
- **macOS:** Unzip the download, drag **Big Kiln** to **Applications** and double-click it. If macOS blocks the app, approve it once:
  1. Dismiss the warning without moving the app to Trash.
  2. Open **System Settings → Privacy & Security** and scroll down to **Security**.
  3. Next to the message about Big Kiln, click **Open Anyway** and confirm. The button goes away after about an hour; double-click the game again to bring it back.
- **Linux:** Right-click the AppImage, open **Properties → Permissions**, and enable **Allow executing file as program** (wording varies by desktop). Then double-click it. If your system lacks FUSE, install it through your distro’s package manager first, or run the game without it from a terminal: `./big-kiln-linux-x86_64.AppImage --appimage-extract-and-run`.

## Build and run

You need Zig 0.17.1. The first build downloads raylib. On Debian or Ubuntu, first install `libgl-dev libx11-dev libxcursor-dev libxi-dev libxinerama-dev libxrandr-dev`.

```sh
git clone https://github.com/khanetor/big-kiln.git
cd big-kiln
zig build run
```

For an optimised build, which ends up at `zig-out/bin/big-kiln`:

```sh
zig build -Doptimize=fast
```

GitHub Actions tests and builds every push to `main` on all three systems. To publish a release, update `.version` in `build.zig.zon`, commit it, then push `main` and the matching version tag:

```sh
git tag v0.2.0
git push origin main v0.2.0
```

## Controls

| Key | Action |
|-----|--------|
| A / D or Left / Right | Choose a valley on the title screen |
| Enter or Space | Start or resume |
| WASD or arrow keys | Move |
| Mouse wheel | Zoom |
| 1 / 2 | Answer the village council |
| P or Esc | Pause |
| Q | Quit, while paused |
| M | Sound on or off |
| F | Fullscreen |

There is no action button. Stand next to something to chop, mine, dig, craft, build, mend or thaw it. Follow the hint at the bottom of the screen for your next step.

## How to play

- **Keep the kiln burning.** It burns logs, and its light is what keeps you warm. Stray too far for too long and you pass out and lose your load.
- **Turn raw goods into useful ones.** Build the warehouse before gathering rock or roots. The sawmill cuts logs into planks, the mason cuts rock into blocks, and the kettle cooks roots into soup.
- **Rescue all 12 villagers.** Each has a skill, and they gather, haul, craft and mend for you. They need warmth, a bed, and soup every nightfall.
- **Upgrade.** Better stations run themselves, ropeways haul goods, and lanterns and warmer cloaks let you go further out.
- **Prepare for blizzards.** They drain the kiln and break buildings. Damaged buildings stop working until mended, except the kiln, which stays lit as long as it has fuel but burns logs faster.
- **Settle council questions.** Each choice helps with one thing, costs another, and lasts for the whole run.
- **Look for relics.** Six are buried far from camp, each with a permanent bonus.

**You win** by rescuing everyone, raising the kiln to level 5, and then surviving the last blizzard with the kiln lit and in one piece.

**You lose** if you collapse from cold while the kiln is out, or if the village's spirit reaches zero.

There are four valleys to choose from, with different resources and weather, and the map is random each time. Progress is not saved between sessions.

## Code

| File | What it does |
|------|--------------|
| `src/root.zig` | The game simulation, which does not depend on raylib |
| `src/content.zig` | Council rules, skills, relics, storms and valleys |
| `src/hints.zig` | Works out the next useful step for the player |
| `src/scene.zig` | 3D drawing |
| `src/hud.zig` | On-screen text and menus |
| `src/sound.zig` | Sound and music synthesis |
| `src/main.zig` | Window, input and main loop |

Run the tests with `zig build test`. One of them plays the game by following its own hints and checks that this wins.

## License

[GNU General Public License v3.0](LICENSE).

The Titan One font in `src/assets` is by Rodrigo Fuenzalida and is under the [SIL Open Font License 1.1](src/assets/OFL.txt).
