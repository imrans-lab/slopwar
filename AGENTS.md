# Slopwar agent instructions

## Engineering process

Before writing or reviewing code, read these Docket items. They apply here as they do in Minerva and Chalkatoon.

- Policy: `minerva:01a147ee08057a52ad61a4ba692c255a`
- Language rules: `minerva:01a147ee229d7787b8b5c4f905763b8d`
- The owner's decision rubric: `minerva:01a0b15a3cad`

Then follow the [contributor guide](CONTRIBUTOR.md) for the binary and test rules. If you cannot reach Docket, say so and stop before changing code.

## This repo's mechanics

- Work is tracked in the Docket project `slopwar`, at `docs/slopwar.dct`. Create an item before each change, flush Docket before committing, and cite the item in the commit.
- Commits stay local until the owner approves a push. The repository is public.
- Before every commit, stage it and run `python3 tools/check_fast.py`. It also scans the commits that a push would send.
- `tools/check_scripts.py` is this repo's GATE-W. The project has no warnings, so any warning fails.
- That check does not see faults that appear only when the game runs. Drive the changed feature in the running game as well, from a scratch copy, with its own `XDG_DATA_HOME` so the owner's saved controls survive.
- Feed input inside the game with `Input.parse_input_event`. Never create simulated gamepads through `/dev/uinput`: every program on the desktop receives them.
- The owner plays from this checkout. Import, diagnose and build in a copy. Import here only to hand over a finished change, and only when the game is not running.

## The game

- Slopwar is an original homage to the 1985 Spacewar. Do not copy its code, art, sounds or manual text, and do not copy ships from films or shows.
- Time slows near the black hole for ships and missiles, never for light.
- Missiles are unguided.
