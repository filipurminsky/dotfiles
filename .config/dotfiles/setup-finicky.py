#!/usr/bin/env python3
"""Install the per-user Finicky launcher after restoring the private rules."""
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile


def replace_file(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temp:
        temp.write(data)
    os.replace(temp.name, path)


def main():
    home = Path.home()
    directory = home / ".config/finicky"
    config = directory / "finicky.js"
    app = home / "Applications/Finicky.app"
    if not app.is_dir():
        sys.exit("Install Finicky using Brewfile.macos first.")
    if not config.is_file():
        sys.exit(f"Restore {config} from the private migration image, then rerun setup-finicky.py.")

    source = config.read_text()
    # Finicky bundles from its cache, so its router import must be absolute.
    router = directory / "router.js"
    if not router.is_file():
        sys.exit(f"Missing tracked router: {router}")
    source, count = re.subn(
        r'^import \{ braveRouter \} from "[^\n]+/router\.js";$',
        lambda _: f'import {{ braveRouter }} from {json.dumps(str(router))};',
        source, flags=re.MULTILINE,
    )
    if count != 1:
        sys.exit(f"Could not identify the router import in {config}.")

    # Private display names travel with the rules. Directory IDs are local
    # to each Brave installation and can differ with profile creation order.
    state = home / "Library/Application Support/BraveSoftware/Brave-Browser/Local State"
    if not state.is_file():
        sys.exit("Open Brave and create or restore the named profiles, then rerun setup-finicky.py.")
    profiles = json.loads(state.read_text())["profile"]["info_cache"]
    for role in ("workProfile", "personalProfile"):
        pattern = rf'^(  {role}: )"[^"\n]*",( // Brave name: (".*"))$'
        match = re.search(pattern, source, flags=re.MULTILINE)
        if not match:
            sys.exit(f"Missing Brave name annotation for {role} in {config}.")
        name = json.loads(match[3])
        ids = [key for key, profile in profiles.items() if profile.get("name") == name]
        if len(ids) != 1:
            sys.exit(f"Expected one Brave profile named {name!r}. Check Brave and rerun setup-finicky.py.")
        source = source[:match.start()] + match[1] + json.dumps(ids[0]) + "," + match[2] + source[match.end():]

    if source != config.read_text():
        with tempfile.NamedTemporaryFile(prefix=config.name + ".bak.", dir=directory, delete=False) as backup:
            shutil.copyfile(config, backup.name)
        replace_file(config, source.encode())

    label = "local.finicky.login"
    agent = home / "Library/LaunchAgents" / (label + ".plist")
    spec = dict(Label=label, KeepAlive=True, RunAtLoad=True, LimitLoadToSessionType="Aqua",
                ProgramArguments=["/usr/bin/open", "-W", "-gj",
                                  "--env", "HTTPS_PROXY=http://127.0.0.1:0",
                                  "--env", "HTTP_PROXY=http://127.0.0.1:0",
                                  "--env", "NO_PROXY=", "--env", "no_proxy=",
                                  "-a", str(app)])
    gui = f"gui/{os.getuid()}"
    if agent.exists() and plistlib.loads(agent.read_bytes()) != spec:
        sys.exit(f"Existing launcher differs from the expected settings. Review {agent} before rerunning.")
    if not agent.exists():
        agent.parent.mkdir(parents=True, exist_ok=True)
        replace_file(agent, plistlib.dumps(spec))
        manifest = home / ".local/state/dotfiles/bootstrap.manifest"
        manifest.parent.mkdir(parents=True, exist_ok=True)
        entry = "launchagent:" + label
        if not manifest.exists() or entry not in manifest.read_text().splitlines():
            with manifest.open("a") as out:
                print(entry, file=out)
    if subprocess.run(["launchctl", "print", gui + "/" + label],
                      stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode:
        if subprocess.run(["pgrep", "-x", "Finicky"], stdout=subprocess.DEVNULL).returncode == 0:
            sys.exit("Quit Finicky and rerun setup-finicky.py to apply the local-only launcher.")
        subprocess.run(["launchctl", "bootstrap", gui, str(agent)], check=True)
    print("Finicky login agent loaded. Select Finicky as the default web browser if macOS asks.")


if __name__ == "__main__":
    main()
