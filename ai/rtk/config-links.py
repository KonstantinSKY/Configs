"""Link RTK and agent settings from Configs into a user's home."""

import json
import os
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
from time import time_ns
import tomllib


RTK_DIR = Path(__file__).resolve().parent


def is_linked(source: Path, target: Path) -> bool:
    return target.is_symlink() and target.resolve() == source


def read_config(path: Path, suffix: str):
    parse = tomllib.loads if suffix == ".toml" else json.loads
    try:
        return parse(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        raise SystemExit(f"Could not read settings from {path}") from None


def check_target(source: Path, target: Path) -> None:
    if is_linked(source, target):
        return
    if not target.exists() and not target.is_symlink():
        return
    if not target.is_file() or read_config(target, source.suffix) != read_config(
        source, source.suffix
    ):
        raise SystemExit(f"Local settings differ from {source}: {target}")


def link_config(source: Path, target: Path) -> None:
    check_target(source, target)
    if is_linked(source, target):
        return

    target.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix=".configs-rtk-", dir=target.parent) as work:
        replacement = Path(work) / target.name
        replacement.symlink_to(source)
        if target.exists() or target.is_symlink():
            backup = target.with_name(f"{target.name}.backup.{time_ns()}")
            os.link(target, backup, follow_symlinks=False)
            print(f"Backed up {target} to {backup}")
        os.replace(replacement, target)
    print(f"Linked {target} to {source}")


def main() -> None:
    operation, home_arg = sys.argv[1:]
    home = Path(home_arg)
    rtk_config_dir = Path(os.environ.get("XDG_CONFIG_HOME") or home / ".config") / "rtk"
    codex_hooks = RTK_DIR / "codex-hooks.json"
    claude_settings = RTK_DIR.parent / "claude" / "shared" / "settings.json"
    links = [(RTK_DIR / "config.toml", rtk_config_dir / "config.toml")]
    links.extend(
        (codex_hooks, home / profile / "hooks.json")
        for profile in (".codex", ".codex-k", ".codex-m")
    )
    links.extend(
        (claude_settings, home / profile / "settings.json")
        for profile in (".claude", ".claude-k", ".claude-m", ".claude-s")
    )

    if operation == "verify":
        for source, target in links:
            if not source.is_file() or not is_linked(source, target):
                raise SystemExit(f"Expected {target} to link to {source}")
            print(f"Linked {target} to {source}")
        return

    for source, target in links:
        if not source.is_file():
            raise SystemExit(f"Missing shared settings: {source}")
        check_target(source, target)
    for source, target in links:
        link_config(source, target)

    legacy_marker = rtk_config_dir / "configs-claude-hook"
    if (
        not legacy_marker.is_symlink()
        and legacy_marker.is_file()
        and legacy_marker.stat().st_size == 0
    ):
        legacy_marker.unlink()


if __name__ == "__main__":
    main()
