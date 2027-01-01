"""Call a local MCP tool and print its result without a model request."""
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import time

ROOT = Path(os.environ.get("PROJECT", Path.home() / "Development/Projects/aixdev")).resolve(strict=True)
LAUNCHER = Path(__file__).resolve().with_name("run.sh")


def send(stream, method, params, request_id=None):
    message = {"jsonrpc": "2.0", "method": method, "params": params}
    if request_id is not None:
        message["id"] = request_id
    stream.write(json.dumps(message).encode() + b"\n")
    stream.flush()
    if request_id is None:
        return None
    for line in stream:
        response = json.loads(line)
        if response.get("id") != request_id:
            continue
        if "error" in response:
            raise RuntimeError(response["error"]["message"])
        return response["result"]
    raise RuntimeError("Rust Code MCP closed the socket")


def main():
    tool = sys.argv[1] if len(sys.argv) > 1 else "runtime_status"
    parameters = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
    if tool not in {"runtime_status", "clear_runtime"}:
        parameters.setdefault("directory", str(ROOT))
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as client:
        client.settimeout(2700 if tool == "index_codebase" else 900)
        socket_path = subprocess.check_output([LAUNCHER, "socket"], text=True).strip()
        client.connect(socket_path)
        with client.makefile("rwb") as stream:
            send(stream, "initialize", {
                "protocolVersion": "2025-06-18", "capabilities": {},
                "clientInfo": {"name": "configs-rust-code-mcp", "version": "1"},
            }, 1)
            send(stream, "notifications/initialized", {})
            started = time.monotonic()
            result = send(stream, "tools/call", {"name": tool, "arguments": parameters}, 2)
    print(f"Elapsed: {time.monotonic() - started:.3f}s", file=sys.stderr)
    for part in result["content"]:
        if "text" in part:
            print(part["text"])
    return 1 if result.get("isError") else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, RuntimeError, ValueError) as error:
        sys.exit(str(error))
