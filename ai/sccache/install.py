"""Install the pinned Sccache release and enable it in the user's Cargo config."""

import fcntl
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import socket
import subprocess
import sys
import tarfile
import tempfile
import time
import tomllib
from urllib.request import urlopen


VERSION = "0.21.0"
CACHE_LIMIT = 100_000_000_000
CHECKSUMS = {
    "x86_64": "178e37c0b0d48f8f95f72b6ea9e1f2c1327be93822dc98de36d25c851dc65c80",
    "aarch64": "3665b29aa28a6bf40eb13cbc559a0597822d3cf6c868015de1dacd8372266918",
}
HERE = Path(__file__).resolve().parent
HOME = Path.home()
CARGO = HOME / ".cargo"
DEV = HOME / "Development"
STORE = DEV / ".sccache"
CACHE = STORE / "cache"
SETTINGS = HOME / ".config/sccache"
SOCKET = SETTINGS / "server.sock"
BINARY = HOME / ".local/bin/sccache"
WRAPPER = HERE / "rustc-wrapper"
UNIT = HOME / ".config/systemd/user/sccache.service"
LINKS = {
    CARGO / "config.toml": HERE.parents[1] / "rust/cargo-config.toml",
    CARGO / "sccache.toml": HERE / "sccache.toml",
    SETTINGS / "config": HERE / "config",
    UNIT: HERE / UNIT.name,
}


def install_binary(binary, arch):
    if not binary.exists():
        release = f"sccache-v{VERSION}-{arch}-unknown-linux-musl"
        url = f"https://github.com/mozilla/sccache/releases/download/v{VERSION}/{release}.tar.gz"
        binary.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=binary.parent) as temporary:
            archive = Path(temporary) / "release.tar.gz"
            with urlopen(url, timeout=60) as response, archive.open("wb") as output:
                shutil.copyfileobj(response, output)
            with archive.open("rb") as source:
                if hashlib.file_digest(source, "sha256").hexdigest() != CHECKSUMS[arch]:
                    raise ValueError("Sccache release checksum mismatch")
            staged = Path(temporary) / "sccache"
            with tarfile.open(archive) as package:
                with package.extractfile(f"{release}/sccache") as source, staged.open("wb") as output:
                    shutil.copyfileobj(source, output)
            staged.chmod(0o755)
            os.link(staged, binary)
    version = subprocess.check_output([binary, "--version"], text=True).strip()
    if version != f"sccache {VERSION}":
        raise ValueError(f"{binary} reports {version}; expected sccache {VERSION}")
    return version


def check_disk():
    if not DEV.is_mount() or DEV.is_symlink():
        raise ValueError(f"Mount the development disk at {DEV} first")
    filesystem = subprocess.check_output(
        ["findmnt", "-n", "-o", "FSTYPE", "-T", DEV], text=True
    ).strip()
    if filesystem in ("tmpfs", "ramfs", "devtmpfs") or DEV.resolve().is_relative_to("/tmp"):
        raise ValueError(f"Expected persistent storage at {DEV}")
    if not CACHE.exists() and shutil.disk_usage(DEV).free < CACHE_LIMIT:
        raise ValueError(f"{DEV} needs 100 GB free for the new cache")


def check_path(path, private=False):
    stat = path.lstat()
    if path.is_symlink() or stat.st_uid != os.getuid() or stat.st_mode & 0o022:
        raise ValueError(f"Check ownership and permissions of {path}")
    if private and stat.st_mode & 0o077:
        raise ValueError(f"Expected private permissions on {path}")
    if not os.access(path, os.R_OK | os.W_OK):
        raise ValueError(f"Expected read/write access to {path}")


def check_cache():
    check_disk()
    for path in (STORE, CACHE, SETTINGS):
        check_path(path, private=True)
        if not path.is_dir() or not os.access(path, os.X_OK):
            raise ValueError(f"Expected directory {path}")
    if any(path.stat().st_dev != DEV.stat().st_dev for path in (STORE, CACHE)):
        raise ValueError(f"Cache must reside on {DEV}")
    if tomllib.loads((HERE / "config").read_text()) != {
        "cache": {"disk": {"dir": str(CACHE), "size": CACHE_LIMIT}}
    }:
        raise ValueError(f"Check disk settings in {SETTINGS / 'config'}")


def matches_source(target, contents):
    expected = LINKS[target].read_bytes()
    if contents == expected:
        return True
    # The previous installer pointed directly at the binary. Only migrate
    # that exact variant, preserving any user-edited configuration for review.
    return (target == CARGO / "sccache.toml"
            and contents == expected.replace(os.fsencode(WRAPPER), os.fsencode(BINARY)))


def check_configs():
    if os.environ.get("CARGO_HOME") and Path(os.environ["CARGO_HOME"]).resolve() != CARGO:
        raise ValueError(f"Expected CARGO_HOME={CARGO}")
    if os.path.lexists(CARGO / "config"):
        raise ValueError("Legacy ~/.cargo/config takes precedence")
    for target, source in LINKS.items():
        if not source.is_file() or source.is_symlink() or source.stat().st_uid != os.getuid():
            raise ValueError(f"Check canonical file {source}")
        if target.is_symlink():
            if target.resolve(strict=True) != source:
                raise ValueError(f"Review existing link {target}")
        elif target.exists():
            check_path(target)
            if not target.is_file() or not matches_source(target, target.read_bytes()):
                raise ValueError(f"Compare {target} with {source} before restoring")
    cargo = tomllib.loads(LINKS[CARGO / "config.toml"].read_text())
    includes = cargo.get("include", [])
    if not any((entry.get("path") if isinstance(entry, dict) else entry) == "sccache.toml"
               for entry in includes):
        raise ValueError("Cargo must include sccache.toml")
    wrapper = cargo.get("build", {}).get("rustc-wrapper")
    if wrapper is not None and wrapper != str(WRAPPER):
        raise ValueError("Review existing Cargo rustc-wrapper")
    client = tomllib.loads((HERE / "sccache.toml").read_text())
    if (client["build"]["rustc-wrapper"] != str(WRAPPER)
            or not os.access(WRAPPER, os.X_OK)
            or client["env"]["SCCACHE_CONF"] != str(SETTINGS / "config")
            or client["env"]["SCCACHE_SERVER_UDS"] != str(SOCKET)):
        raise ValueError("Check sccache.toml paths")


def link_configs():
    changed = False
    backup = None
    for target, source in LINKS.items():
        if target.is_symlink() and target.readlink() == source:
            continue
        if target.exists() and not target.is_symlink():
            if backup is None:
                backup = Path(tempfile.mkdtemp(prefix="cargo-", dir=HOME / ".local/state/configs"))
                print(f"Backups: {backup}")
            saved = backup / target.relative_to(HOME)
            saved.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
            shutil.copy2(target, saved)
            if not matches_source(target, saved.read_bytes()) or target.read_bytes() != saved.read_bytes():
                raise ValueError(f"Configuration changed during backup: {target}")
        with tempfile.TemporaryDirectory(dir=target.parent) as staging:
            link = Path(staging) / target.name
            link.symlink_to(source)
            link.replace(target)
        print(f"{target} -> {source}")
        changed = True
    return changed


def listening():
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(2)
        try:
            client.connect(str(SOCKET))
        except (FileNotFoundError, ConnectionRefusedError):
            return False
        return True


def start_service(changed):
    systemctl = ["systemctl", "--user"]
    loaded = subprocess.check_output(
        [*systemctl, "show", "-p", "FragmentPath", "--value", UNIT.name], text=True
    ).strip()
    if changed or not loaded:
        subprocess.run([*systemctl, "daemon-reload"], check=True)
    if subprocess.run([*systemctl, "is-enabled", "--quiet", UNIT.name]).returncode:
        subprocess.run([*systemctl, "enable", UNIT.name], check=True)
    active = not subprocess.run([*systemctl, "is-active", "--quiet", UNIT.name]).returncode
    if not active:
        if listening():
            print("Existing sccache is running. Preserving it until the next user service start.")
        else:
            subprocess.run([*systemctl, "start", UNIT.name], check=True)
    env = dict(os.environ, SCCACHE_CONF=str(SETTINGS / "config"), SCCACHE_SERVER_UDS=str(SOCKET))
    for _ in range(100):
        if listening():
            break
        time.sleep(0.1)
    else:
        raise ValueError(f"No sccache listener on {SOCKET}")
    stats = json.loads(subprocess.check_output(
        [BINARY, "--show-stats", "--stats-format", "json"], env=env
    ))
    if str(CACHE) not in stats["cache_location"] or stats["max_cache_size"] != CACHE_LIMIT:
        raise ValueError("Running daemon has different disk settings. Review before restarting it.")


def main():
    if os.geteuid() == 0 or HOME != Path("/home/sky"):
        raise ValueError("Run as sky on DEV")
    if HERE != HOME / "Work/Configs/ai/sccache":
        raise ValueError("Use the canonical Configs checkout")
    if sys.argv[1:] == ["--check"]:
        check_cache()
        if (SETTINGS / "config").resolve(strict=True) != HERE / "config":
            raise ValueError("Check the sccache config link")
        return
    if sys.argv[1:]:
        raise ValueError("Unexpected arguments")
    arch = platform.machine()
    if platform.system() != "Linux" or arch not in CHECKSUMS:
        raise ValueError("Sccache installer requires Linux x86_64 or aarch64")
    check_disk()
    for path in (CARGO, CARGO / "registry", CARGO / "git", HOME / ".config",
                 SETTINGS, UNIT.parent.parent, UNIT.parent, STORE, CACHE,
                 HOME / ".local", HOME / ".local/bin", HOME / ".local/state",
                 HOME / ".local/state/configs"):
        path.mkdir(mode=0o700, parents=True, exist_ok=True)
        check_path(path)
    with (HOME / ".local/state/configs/sccache.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        check_configs()
        check_cache()
        if BINARY.exists():
            check_path(BINARY)
        version = install_binary(BINARY, arch)
        changed = link_configs()
        start_service(changed)
    print(f"{version} · Cargo {CARGO / 'config.toml'} · cache {CACHE} (100 GB)")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        raise SystemExit(f"Sccache installation: {error}") from None
