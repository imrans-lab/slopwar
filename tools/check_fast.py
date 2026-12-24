"""Quick checks to run before every commit, on the staged files.

Usage: python3 tools/check_fast.py     (needs Godot, ruff and gitleaks)
"""
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MEDIA = {".ogg", ".png"}  # Original sounds and pictures are the only binaries allowed in git.
CHECKS = {
    "scripts": [sys.executable, "tools/check_scripts.py"],
    "python": [sys.executable, "-m", "ruff", "check"],
    "staged secrets": ["gitleaks", "git", "--staged", "--no-banner", "--redact", "."],
    "unpushed secrets": ["gitleaks", "git", "--log-opts=origin/main..HEAD", "--no-banner", "--redact", "."],
}


def run(command: list[str]) -> tuple[bool, str]:
    try:
        done = subprocess.run(command, cwd=ROOT, check=False, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    except OSError as error:
        return False, str(error)
    return done.returncode == 0, done.stdout


def foreign_binaries() -> tuple[bool, str]:
    """Git calls a file binary when it contains a zero byte. So does this."""
    listed = subprocess.run(["git", "ls-files", "-z"], cwd=ROOT, check=True, capture_output=True, text=True).stdout
    paths = [ROOT / name for name in listed.split("\0") if name]
    found = [str(path.relative_to(ROOT)) for path in paths
             if path.is_file() and path.suffix not in MEDIA and b"\0" in path.read_bytes()]
    return not found, "\n".join(found)


def main() -> None:
    started = time.monotonic()
    with ThreadPoolExecutor() as pool:
        waiting = {name: pool.submit(run, command) for name, command in CHECKS.items()}
        waiting["binaries"] = pool.submit(foreign_binaries)
        results = {name: job.result() for name, job in waiting.items()}
    for name, (passed, output) in results.items():
        print(f"{'PASS' if passed else 'FAIL'} {name}")
        if not passed:
            print(output)
    print(f"Took {time.monotonic() - started:.1f} s.")
    if not all(passed for passed, _ in results.values()):
        sys.exit(1)


main()
