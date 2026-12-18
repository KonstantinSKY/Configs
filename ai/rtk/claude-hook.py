"""Apply RTK's Bash rewrite and leave the permission decision to Claude."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys


def rtk_enabled() -> bool:
    config_root = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    config_dir = config_root / "rtk"
    try:
        if (config_dir / "config.toml").samefile(Path(__file__).with_name("config.toml")):
            return True
    except FileNotFoundError:
        pass
    return (config_dir / "configs-claude-hook").is_file()


def main() -> None:
    if not rtk_enabled():
        return

    installed_rtk = Path.home() / ".local" / "bin" / "rtk"
    rtk = str(installed_rtk) if os.access(installed_rtk, os.X_OK) else shutil.which("rtk")
    if not rtk:
        return

    result = subprocess.run([rtk, "hook", "claude"], stdin=sys.stdin, capture_output=True)
    if result.returncode or not result.stdout.strip():
        return

    try:
        updated_input = json.loads(result.stdout)["hookSpecificOutput"]["updatedInput"]
    except (KeyError, TypeError, ValueError):
        return

    if isinstance(updated_input, dict) and isinstance(updated_input.get("command"), str):
        print(json.dumps({
            "hookSpecificOutput": {
                "hookEventName": "PreToolUse",
                "updatedInput": updated_input,
            },
        }))


if __name__ == "__main__":
    main()
