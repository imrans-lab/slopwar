# Contributing to Slopwar

[README.md](README.md) explains how to build and run the game, and where things are.

## Docket

Work is tracked in [Docket](https://github.com/imrans-lab/docket), a free tracker for people and AI agents. Install it from its Releases page and open `docs/slopwar.dct`. It also serves the project to AI agents over MCP, and its README shows how to connect one.

These items explain how work is done here. Search for their titles:

- Slopwar engineering policy
- Slopwar language rules: GDScript, Python and C
- Slopwar decision rubric

Create an item before you start a change. Outside contributors work in a fork and open a pull request.

## Before a commit

```sh
python3 -m pip install ruff
git add ...
python3 tools/check_fast.py
```

You also need [gitleaks](https://github.com/gitleaks/gitleaks). The check takes a few seconds and looks for script errors and warnings, Python problems, binaries that do not belong in git, and secrets.

End the commit message with the Docket item, then `Rules: <rules applied>; exceptions: <none, or the reason>`.

## Binary policy

No foreign checked-in binaries. Git holds source and the scripts that build from it. Models, sound effects and the Steam helper library are built, and tools are fetched from their official source and verified. Only original pictures and sounds that cannot be rebuilt may be checked in, such as the music.

## Test policy

A test is one case with one starting situation and one observable outcome. It may take several steps. Scenarios that vary independently are separate cases, even when they share code or run in one parameterized loop.

- Use one end-to-end case per feature that a player can observe.
- A regression case names the defect and its symptom. Strengthen the feature's existing case instead when that can catch the failure.
- Unit and functional tests are forbidden.
- Every case needs the owner's approval in Docket before it is written, kept or run.
- No mutants by default. A few temporary, hand-picked ones may be used, each with the owner's approval in Docket. The proposal names the risk in the code, the fault, and what should make the end-to-end case fail. Remove the mutant after the check. There is no mutation score to reach.
- Each case stays within 250 lines, including its setup.
- The build never runs tests. Approved cases run against a finished build.

Linters, the script check and the secret scan are not tests.
