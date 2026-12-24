"""Fails if Godot reports any error or warning in the project's scripts.

Usage: python3 tools/check_scripts.py     (after tools/build.py; set GODOT if it is not on the path)

Only the editor produces GDScript warnings, so this starts one without a screen and asks its
language server about every script. The project has no warnings, so any warning fails. Which
warnings count is set under [debug] in project.godot. It works on a temporary copy with its own editor settings.
"""
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GODOT = os.environ.get("GODOT", "godot")
START_SECONDS = 120
REPLY_SECONDS = 60


class LanguageServer:
    """A minimal client for the editor's language server."""

    def __init__(self, port: int) -> None:
        self.socket = socket.create_connection(("127.0.0.1", port), timeout=5)
        self.buffer = b""

    def send(self, method: str, params: dict[str, object], number: int | None = None) -> None:
        message: dict[str, object] = {"jsonrpc": "2.0", "method": method, "params": params}
        if number is not None:
            message["id"] = number
        body = json.dumps(message).encode()
        self.socket.sendall(b"Content-Length: %d\r\n\r\n" % len(body) + body)

    def _fill(self) -> None:
        data = self.socket.recv(1 << 20)
        if not data:
            raise ConnectionError("The editor closed the connection.")
        self.buffer += data

    def receive(self) -> dict:
        """The next message. Its shape depends on the method, so it stays a plain dict."""
        while b"\r\n\r\n" not in self.buffer:
            self._fill()
        head, self.buffer = self.buffer.split(b"\r\n\r\n", 1)
        size = int(re.search(rb"Content-Length: *(\d+)", head, re.IGNORECASE)[1])
        while len(self.buffer) < size:
            self._fill()
        body, self.buffer = self.buffer[:size], self.buffer[size:]
        return json.loads(body)

    def diagnostics(self, uri: str) -> list[dict]:
        self.socket.settimeout(REPLY_SECONDS)
        while True:
            message = self.receive()
            if message.get("method") == "textDocument/publishDiagnostics" and message["params"]["uri"] == uri:
                return message["params"]["diagnostics"]


def connect(editor: subprocess.Popen, port: int) -> LanguageServer:
    end = time.monotonic() + START_SECONDS
    while time.monotonic() < end and editor.poll() is None:
        try:
            return LanguageServer(port)
        except OSError:
            time.sleep(.3)
    raise TimeoutError("The editor's language server did not start.")


def scan(project: Path, env: dict[str, str], log: Path) -> tuple[list[str], int]:
    """Returns every problem as a line of text, and the number of scripts checked."""
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
    scripts = sorted(script for script in project.rglob("*.gd") if ".godot" not in script.relative_to(project).parts)
    problems = []
    with log.open("w") as out:
        editor = subprocess.Popen([GODOT, "--headless", "--editor", "--path", str(project), "--lsp-port", str(port)],
                                  env=env, stdout=out, stderr=subprocess.STDOUT)
        try:
            server = connect(editor, port)
            server.send("initialize", {"processId": None, "rootUri": project.as_uri(), "capabilities": {}}, number=1)
            server.send("initialized", {})
            for script in scripts:
                uri = script.as_uri()
                server.send("textDocument/didOpen", {"textDocument": {
                    "uri": uri, "languageId": "gdscript", "version": 1, "text": script.read_text(encoding="utf-8")}})
                problems += [f"{script.relative_to(project)}:{found['range']['start']['line'] + 1}: {found['message']}"
                             for found in server.diagnostics(uri)]
        finally:
            editor.terminate()
            editor.wait(20)
    return problems, len(scripts)


def ignore_generated(folder: str, names: list[str]) -> set[str]:
    ignored = {".git", ".godot"}
    if Path(folder) == ROOT:
        ignored.add("build")
    return ignored.intersection(names)


def main() -> None:
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder).resolve()
        project = work / "project"
        shutil.copytree(ROOT, project, ignore=ignore_generated)
        env = os.environ | {f"XDG_{kind}_HOME": str(work / kind.lower()) for kind in ("DATA", "CONFIG", "CACHE")}
        if sys.platform == "darwin":
            env["HOME"] = str(work / "home")
        elif os.name == "nt":
            env.update(APPDATA=str(work / "appdata"), LOCALAPPDATA=str(work / "localappdata"))
        done = subprocess.run([GODOT, "--headless", "--path", str(project), "--import"], env=env, check=False,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        problems = [line for line in done.stdout.splitlines() if re.search(r"\b(ERROR|WARNING):", line)]
        if done.returncode != 0:
            problems.append(f"Import failed with exit code {done.returncode}.")
        found, count = scan(project, env, work / "editor.log")
        problems += found
    print("\n".join([*problems, f"Checked {count} scripts: {len(problems)} problems."]))
    if problems or count == 0:
        sys.exit(1)


main()
