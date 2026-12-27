# Slopwar agent instructions

## Engineering process

Before writing or reviewing code, read these items in this repo's Docket project.

- Policy: `slopwar:01a2a9619c4d79ee951549b566b7bb92`
- Language rules: `slopwar:01a2a961be9573fda9e08069244e18bc`
- Decision rubric: `slopwar:01a2a961d6a37e38b78b1f40617a274b`

Then follow the [contributor guide](CONTRIBUTOR.md) for the binary and test rules. If you cannot reach Docket, say so and stop before changing code. The contributor guide says how to set it up.

## This repo's mechanics

- Work is tracked in the Docket project `slopwar`, at `docs/slopwar.dct`. Create an item before each change, flush Docket before committing, and cite the item in the commit.
- Commits stay local until the owner approves a push. The repository is public.
- Before every commit, stage it and run `python3 tools/check_fast.py`. It also scans the commits that a push would send.
- `tools/check_scripts.py` asks Godot for every script warning. The project has none, so any warning fails.
- Drive the changed feature in a running scratch copy as well. In its `project.godot`, set `config/use_custom_user_dir=true` and give `config/custom_user_dir_name` a unique name under `[application]` to isolate saved controls on every system.
- Start every development run with `--audio-driver Dummy`, including runs under Xvfb and by subagents.
- Feed input inside the game with `Input.parse_input_event`. Never create simulated gamepads through `/dev/uinput`: every program on the desktop receives them.
- The owner plays from this checkout. Import, diagnose and build in a copy. Import here only to hand over a finished change, and only when the game is not running.

## The game

- Slopwar is an original homage to the 1985 Spacewar. Do not copy its code, art, sounds or manual text, and do not copy ships from films or shows.
- Time slows near the black hole for ships and torpedoes, never for light.
- Torpedoes are unguided.
