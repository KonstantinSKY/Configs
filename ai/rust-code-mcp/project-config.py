"""Install the shared Rust Code MCP entry without rewriting project settings."""
import argparse
import json
from pathlib import Path
import re
import stat
import tempfile
import tomllib

SERVER = "rust-code-mcp"
TEMPLATE = Path(__file__).resolve().with_name("project.toml").read_text()
CODEX_SERVER = tomllib.loads(TEMPLATE)["mcp_servers"][SERVER]
CLAUDE_SERVER = {"type": "stdio", "command": CODEX_SERVER["command"], "alwaysLoad": False}


def read(path):
    if path.is_symlink() or path.parent.is_symlink():
        raise ValueError(f"refusing to replace a symlink: {path}")
    return path.read_text() if path.exists() else ""


def write(path, original, updated):
    if original == updated:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    mode = stat.S_IMODE(path.stat().st_mode) if path.exists() else 0o644
    with tempfile.NamedTemporaryFile("w", dir=path.parent, prefix=".rust-code-mcp-", delete=False) as file:
        staged = Path(file.name)
        try:
            file.write(updated)
            file.flush()
            staged.chmod(mode)
            if read(path) != original:
                raise RuntimeError(f"config changed during update: {path}")
            staged.replace(path)
        finally:
            staged.unlink(missing_ok=True)
    print(path)


def codex(path):
    original = read(path)
    config = tomllib.loads(original)
    if SERVER in config.get("mcp_servers", {}):
        return
    updated = (original.rstrip("\n") + "\n\n" if original.strip() else "") + TEMPLATE
    config.setdefault("mcp_servers", {})[SERVER] = CODEX_SERVER
    if tomllib.loads(updated) != config:
        raise ValueError(f"unexpected TOML merge result: {path}")
    write(path, original, updated)


def claude(path):
    original = read(path)
    config = json.loads(original) if original.strip() else {}
    servers = config.get("mcpServers", {})
    if SERVER in servers:
        return
    entry = {SERVER: CLAUDE_SERVER}
    if "mcpServers" not in config:
        config["mcpServers"] = entry
        updated = json.dumps(config, indent=2) + "\n"
    else:
        # Insert only this entry so existing endpoint strings and formatting stay intact.
        match = re.search(r'"mcpServers"\s*:\s*\{', original)
        if not match:
            raise ValueError(f"cannot locate mcpServers object: {path}")
        lead = original[original.rfind("\n", 0, match.start()) + 1:match.start()]
        indent = re.match(r"[ \t]*", lead).group()
        block = "\n".join(indent + line for line in json.dumps(entry, indent=2).splitlines()[1:-1])
        rest = original[match.end():]
        tail = "" if rest.startswith("\n") else "\n" + indent
        updated = original[:match.end()] + "\n" + block + ("," if servers else "") + tail + rest
        servers.update(entry)
    if json.loads(updated) != config:
        raise ValueError(f"unexpected JSON merge result: {path}")
    write(path, original, updated)


def directories(root):
    for child in sorted(root.iterdir()):
        if child.name.startswith(".") or child.is_symlink() or not child.is_dir():
            continue
        if (child / ".git").exists():
            yield child
            continue
        for nested in sorted(child.iterdir()):
            if not nested.name.startswith(".") and not nested.is_symlink() and (nested / ".git").exists():
                yield nested


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    target = parser.add_mutually_exclusive_group(required=True)
    target.add_argument("--project", type=Path, help="apply both entries for a project setup")
    target.add_argument("--projects-root", type=Path, help="configure Codex and update existing Claude files in project roots")
    args = parser.parse_args()
    if args.project:
        project = args.project.resolve(strict=True)
        codex(project / ".codex/config.toml")
        claude(project / ".mcp.json")
        return
    for project in directories(args.projects_root.resolve(strict=True)):
        codex(project / ".codex/config.toml")
        path = project / ".mcp.json"
        if path.is_file():
            claude(path)


if __name__ == "__main__":
    main()
