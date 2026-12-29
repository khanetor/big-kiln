# Cinderwick

A small 3D survival game about keeping a village alive in the snow. Feed the kiln, thaw out frozen villagers, build them a home, and outlast the last blizzard.

Written in [Zig](https://ziglang.org) with [raylib](https://www.raylib.com), through [raylib-zig](https://github.com/raylib-zig/raylib-zig). All sounds and music are synthesised at startup, so there are no audio files.

## Build and run

You need Zig 0.17.1. The first build downloads raylib.

```sh
git clone https://github.com/khanetor/whiteout-survival.git
cd whiteout-survival
zig build run
```

For an optimised build, which ends up at `zig-out/bin/cinderwick`:

```sh
zig build -Doptimize=fast
```

Build verified on macOS.

## Controls

| Key | Action |
|-----|--------|
| A / D or Left / Right | Choose a valley on the title screen |
| Enter or Space | Start or resume |
| WASD or arrow keys | Move |
| Mouse wheel | Zoom |
| 1 / 2 | Answer the village council |
| P or Esc | Pause |
| M | Sound on or off |
| F | Fullscreen |

There is no action button. Stand next to something to chop, mine, dig, craft, build, mend or thaw it. Follow the hint at the bottom of the screen for your next step.

## How to play

- **Keep the kiln burning.** It burns logs, and its light is what keeps you warm. Stray too far for too long and you pass out and lose your load.
- **Turn raw goods into useful ones.** The sawmill cuts logs into planks, the mason cuts rock into blocks, and the kettle cooks roots into soup.
- **Rescue all 12 villagers.** Each has a skill, and they gather, haul, craft and mend for you. They need warmth, a bed, and soup every nightfall.
- **Upgrade.** Better stations run themselves, ropeways haul goods, and lanterns and warmer cloaks let you go further out.
- **Prepare for blizzards.** They drain the kiln and break buildings, which stay out of action until someone mends them.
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
