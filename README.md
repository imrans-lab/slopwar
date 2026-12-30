# Slopwar

Two ships, one keyboard or two gamepads, and a black hole that bends light, slows time and does
not give anything back.

![Two ships firing torpedoes past the black hole](docs/play.webp)

Slopwar is a vibe-coded homage to *Spacewar!* (MIT, PDP-1, 1962) and Bill Seiler's IBM PC *Spacewar* (1985).

It is a new game. It uses no code, art or sound from any earlier Spacewar.

## Download

Get an alpha build from [GitHub Releases](https://github.com/imrans-lab/slopwar/releases).

- **Linux x86-64:** Extract the archive and run `linux/slopwar.x86_64`.
- **Windows x86-64:** Extract the ZIP and run `windows/slopwar.exe`.
- **macOS:** Extract the ZIP and open `Slopwar.app`. If macOS blocks the unnotarized app, check Privacy & Security.
- **Web:** Extract the ZIP, serve the `web` folder over HTTP, and open `index.html` in a browser.
- **Android arm64:** Install the debug APK. Replacing a build signed with a different key requires uninstalling it first,
  which removes its saved settings and logs.

The game is played on Linux during development. The first alpha also ran on macOS, without checking sound or
controllers. Windows, Web and Android play are unverified.

## Play

Two players, one screen. On the start screen, use the D-pad, left stick or arrow keys to select
a ship. Move left or right to leave it open or pick a robot level. Press **A** on a gamepad
(or **E** or **numpad 9**) to take the selected open ship or the first open one. If your torpedo
key is an arrow, hold **Shift** with it to join. Press **B**
on your gamepad to give up your seat. When both ships are filled, press **Start** or **Enter**
to play.

Pick each ship's type and the map on the start screen. The two sides are called ship A and ship B, and either can
fly any type:

- **Lance** and **Bastion** look different and fly the same. They carry long-range beams and torpedoes in racks of eight.
- **Manta** is a living ship. It fires fast, short-lived seeds that turn slightly towards the target, and a short
  vine beam that keeps firing while you hold it. Its shields lose twice as much from each hit, and its energy
  comes back twice as fast.

The maps are **Black hole** and **Deep space**. Deep space has no hole, no gravity and no slowed time. A round there
is a draw if both ships are still alive after three minutes.

| | Gamepad | Keyboard, left | Keyboard, right |
|---|---|---|---|
| Turn | Left stick or D-pad | A D | Numpad 4 6 |
| Thrust | A | S | Numpad 5 |
| Torpedo | Right trigger | E | Numpad 9 |
| Beam | Left trigger | Q | Numpad 7 |
| Hyperspace | B | X | Numpad 2 |
| Energy to shield | Left bumper | C | Numpad 3 |
| Shield to energy | Right bumper | Z | Numpad 1 |
| Computer player | Y | F3: ship A | F4: ship B |
| Pause or resume | Start | Esc or P | |
| Options | Back | Tab | |
| Mark an odd moment in the log | Press the right stick | F12 | |

Open **Options** from the lobby or during a match. Opening it during play pauses the match.
Use the D-pad, left stick or arrow keys to move and change values. Press **A** or **Enter** to
choose, and **B**, **Back** or **Esc** to go back. Closing Options this way resumes a round that Options
paused. **Start** or **P** closes Options and resumes even if you paused first.

Choose Easy, Normal, Hard or Extreme for each ship's robot. Open **Controls** to change the
bindings. Move left or right to reach any of the three columns, and press **X** or **Delete** to
restore the defaults. Robot levels and bindings are saved. All gamepads share one layout.
Use **End match** or **Clear seats** to return to an empty lobby. Ending a match or quitting
requires a second confirmation.

- A hit with no shield left destroys you. So does touching the black hole.
- Tap once for one torpedo. From a Lance or Bastion, each costs 0.5 energy and does 2 damage. The eight marks beside each
  ship's bars show the rack. It refills two seconds after the last shot, on the ship's clock.
  Torpedoes leave along the nose and leave a ship-coloured trail as gravity bends their path.
  They can hit you too.
- Lance and Bastion beams cost 1 energy and do 2 damage. Gravity does not touch any beam.
- The Manta has no rack. Its torpedoes cost 0.25 energy and do 1.25 damage before its target's shield loss. Its beam
  costs 0.2 energy and does 0.65 damage per pulse, five pulses a second.
- Hyperspace costs 8 energy and brings you out in orbit at a new position.
- Thrust burns energy, and energy comes back slowly.
- Time runs slower near the hole: ships, torpedoes, engines, reloading and recharging. Light does not care.
- The alarm means a shield is below 16.
- Each ship has its own voice for low shields and low energy. Human pilots' warnings play first,
  and they also get a jump warning if their course would take them into the black hole.
  The voices work offline. Turn them off in Options under **Warning voices**.
  The game saves this choice.
- Turn on **Course line** in Options to show where human-flown ships will coast over the next
  three seconds. A red line ends at the black hole. This setting is off by default and is saved.

### Steam Controller

Keep Steam running. Steam presents the controller as a gamepad, and Slopwar switches on Godot's
support for that by itself, so the game does not have to be started from Steam.

### Game log

Each session writes a log of the match, for finding bugs. It stays on your computer and is never sent.
When something odd happens, mark the moment with **F12** or the right stick, and add the newest file
to your bug report. The logs are in `logs/sessions` in the game's data folder:

| System | Data folder |
|---|---|
| Linux | `~/.local/share/godot/app_userdata/Slopwar` |
| Windows | `%APPDATA%\Godot\app_userdata\Slopwar` |
| macOS | `~/Library/Application Support/Godot/app_userdata/Slopwar` |

The newest 20 sessions are kept, up to about 100 MB. Each line is one event in JSON.
For gameplay replays, use the build that recorded the log. The session's `order_fields` header
includes `torpedo_presses` in builds with the eight-shot rack. Earlier logs use the earlier firing rules.

### Agent access

On desktop, Agent access is off by default. Turn it on from the start screen or Options to let
an agent on the same computer read the match, seat robots on the start screen, and change robot
settings. A person must still start the match. Add the address shown on the start screen to
your client:

```sh
claude mcp add --transport http slopwar http://127.0.0.1:19620/mcp
codex mcp add slopwar --url http://127.0.0.1:19620/mcp
```

When you play against a robot, enable **Co-pilot A** or **Co-pilot B** on the start screen or in
Options for the ship you fly. Agent access must be on. An agent can then use `set_copilot` to
set a shield goal and an energy reserve, and set each weapon to `hold` or `when_likely_hit`.
The energy panel shows when standing orders are active. Your transfer buttons override the
co-pilot, your weapon triggers take priority, and you steer and jump. Permissions last until
you close the game.

## Build

Ship models, sound effects and the Steam helper library are built from source and are not in git.
Godot draws the torpedo and its trail with shaders.
You need [Godot 4.6.2](https://godotengine.org/download/archive/4.6.2-stable/), Blender 5.2, Python 3.12
and a C compiler. On Windows, put x86-64 MinGW-w64 GCC on your `PATH`.

```sh
python3 -m pip install -r tools/requirements.txt
python3 tools/build.py
godot --headless --path . --import
godot --path .
```

To change the game, read [CONTRIBUTOR.md](CONTRIBUTOR.md) first.

GitHub Actions builds Linux, Windows, macOS, Web, Android and iOS on pushes to `main` and pull requests.
A version tag also publishes the available downloads as a pre-release. The iOS CI archive contains an Xcode project
and an unsigned device build. To install it, set up signing for the project in Xcode and build it again.

## Layout

| Folder | Contents |
|---|---|
| `src/game` | The match, one round, and audio mixing |
| `src/ship` | Ships and torpedoes |
| `src/space` | The play field, gravity, slowed time and the black hole |
| `src/effects` | Hyperspace, explosions, red-shift and shields |
| `src/controls` | Gamepads, keyboard and the computer player |
| `src/hud` | Shield and energy bars |
| `src/steam_input` | The Steam controller helper (C) |
| `assets` | Music, and the scripts that make the models and sounds |
| `tools` | The build script and the checks |
| `docs` | The project's Docket file, which tracks its work |

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).

The hi-hat and crash in the music come from the FluidR3 GM SoundFont,
copyright 2000-2002, 2008 Frank Wen, used under the MIT license.
