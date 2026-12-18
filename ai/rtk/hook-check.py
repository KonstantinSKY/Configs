"""Probe the pinned RTK hook rules using its dry-run command."""

from pathlib import Path
import subprocess
import sys
import tomllib


MANIFEST = Path(__file__).with_name("hook-check.toml")
AGENTS = ("codex", "claude")


def check_hook(binary: str, agent: str, command: str) -> tuple[str, str]:
    result = subprocess.run(
        [binary, "hook", "check", "--agent", agent, "--", command],
        capture_output=True,
        text=True,
        timeout=10,
        check=False,
    )
    rewrite = result.stdout.strip()
    diagnostic = result.stderr.strip()
    if result.returncode == 0 and rewrite and rewrite != command:
        return "rewritten", rewrite
    if result.returncode == 1 and f"No rewrite for: {command}" in diagnostic.splitlines():
        return "unchanged", "unchanged"
    if result.returncode == 1 and diagnostic.startswith("Denied by a permission rule:"):
        return "denied", "denied by a permission rule"
    return "error", diagnostic or f"unexpected response (exit {result.returncode}): {rewrite}"


def main() -> int:
    binary = sys.argv[1]
    with MANIFEST.open("rb") as manifest:
        cases = tomllib.load(manifest)
    version = subprocess.check_output([binary, "--version"], text=True).strip()
    if version != f"rtk {cases['version']}":
        raise SystemExit(f"The hook cases cover RTK {cases['version']}, but found {version}")

    probes = [
        (f"{prefix} {variant}".rstrip(), "rewritten")
        for prefix, variants in cases["rewrite"].items()
        for variant in variants
    ]
    probes.extend((command, "rewritten") for command in cases["shell"]["rewrite"])
    probes.extend((command, "unchanged") for command in cases["shell"]["unchanged"])

    print(f"{version} hook checks for Codex and Claude Code")
    counts = dict.fromkeys(("rewritten", "unchanged", "denied", "error"), 0)
    failures = 0
    for command, expected in probes:
        outcomes = []
        for agent in AGENTS:
            status, info = check_hook(binary, agent, command)
            counts[status] += 1
            if status != expected:
                failures += 1
                info = f"{info} (expected {expected})"
            outcomes.append(info)
        if outcomes[0] == outcomes[1]:
            print(f"{command} -> {outcomes[0]}")
        else:
            print(f"{command} -> Codex: {outcomes[0]} | Claude: {outcomes[1]}")

    print(
        f"\n{len(probes)} command forms, {len(probes) * len(AGENTS)} hook checks"
        f" | {counts['rewritten']} rewritten | {counts['unchanged']} unchanged"
        f" | {failures} unexpected"
    )
    return int(failures > 0)


if __name__ == "__main__":
    raise SystemExit(main())
