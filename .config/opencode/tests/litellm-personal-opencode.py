"""Verify the dotfiles provider against a local synthetic Responses server."""

import json
import os
import re
import struct
import subprocess
import sys
import tempfile
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread

ALIAS = "personal/gpt-6.2-sol"
CANARY = "tool output only found in fixture file"
CALL_ID = "call_fixture"


class Gateway(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def reply(self, body, content_type="application/json", status=200):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def stream(self, *events):
        records = [event if isinstance(event, str) else json.dumps(event) for event in events]
        self.reply("".join(f"data: {record}\n\n" for record in records).encode(), "text/event-stream")

    def do_GET(self):
        self.reply(b'{"data":[]}')

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        model = body.get("model")
        auth = self.headers.get("Authorization")
        self.server.requests.append((self.path, model, auth, body))
        if (self.path, model, auth) == ("/v1/chat/completions", "agent", "Bearer fixture-regular"):
            self.stream(
                {
                    "id": "chat-fixture",
                    "object": "chat.completion.chunk",
                    "created": 1,
                    "model": model,
                    "choices": [{"index": 0, "delta": {"content": "fixture-agent-ok"}, "finish_reason": "stop"}],
                },
                "[DONE]",
            )
            return
        if (self.path, model, auth) != ("/personal/v1/responses", ALIAS, "Bearer fixture-personal"):
            self.reply(b'{"error":{"message":"fixture rejected route or key"}}', status=403)
            return
        for item in body.get("input", []):
            if item.get("type") == "function_call_output" and item.get("call_id") == CALL_ID:
                if CANARY not in json.dumps(item.get("output")):
                    self.reply(b'{"error":{"message":"fixture read output missing"}}', status=400)
                    return
                message = {"type": "message", "role": "assistant", "id": "msg_fixture"}
                self.stream(
                    {"type": "response.output_item.added", "output_index": 0, "item": message},
                    {"type": "response.output_text.delta", "item_id": "msg_fixture", "output_index": 0, "delta": "fixture-personal-tool-ok"},
                    {"type": "response.output_item.done", "output_index": 0, "item": message},
                    {"type": "response.completed", "response": {"id": "resp_fixture_done"}},
                )
                return
        arguments = json.dumps({"path": str(self.server.fixture_path)})
        tool = {"type": "function_call", "id": "fc_fixture", "call_id": CALL_ID, "name": "read"}
        self.stream(
            {"type": "response.output_item.added", "output_index": 0, "item": {**tool, "arguments": ""}},
            {"type": "response.function_call_arguments.delta", "output_index": 0, "item_id": "fc_fixture", "delta": arguments},
            {"type": "response.output_item.done", "output_index": 0, "item": {**tool, "arguments": arguments}},
            {"type": "response.completed", "response": {"id": "resp_fixture_read"}},
        )


def png_chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def invoke(root, env, model, image=None):
    command = [
        "opencode",
        "--standalone",
        "run",
        "--archived",
        "--title",
        "local fixture",
        "--model",
        model,
        "--auto",
        "--format",
        "json",
    ]
    if image is not None:
        command.extend(["--file", str(image)])
    command.append("Run the read-only local fixture.")
    return subprocess.run(
        command,
        cwd=root,
        env=env,
        text=True,
        capture_output=True,
        timeout=60,
    )


def run(config_path):
    source = json.loads(re.sub(r"(?m)^\s*//[^\n]*\n", "", config_path.read_text()))
    provider = source["providers"]["litellm"]
    with tempfile.TemporaryDirectory() as tmp:
        home = Path(tmp)
        root = home / "project"
        root.mkdir()
        fixture_path = root / "fixture.txt"
        fixture_path.write_text(CANARY + "\n")
        image = root / "fixture.png"
        image.write_bytes(b"\x89PNG\r\n\x1a\n" + png_chunk(b"IHDR", struct.pack(">IIBBBBB", 16, 16, 8, 2, 0, 0, 0)) + png_chunk(b"IDAT", zlib.compress((b"\x00" + b"\xff\x00\x00" * 16) * 16)) + png_chunk(b"IEND", b""))
        keys = home / ".config/opencode/secrets"
        keys.mkdir(parents=True)
        (keys / "litellm-gateway-key").write_text("fixture-regular")
        (keys / "litellm-copilot-key").write_text("fixture-copilot")
        (keys / "litellm-personal-key").write_text("fixture-personal")
        with ThreadingHTTPServer(("127.0.0.1", 0), Gateway) as server:
            server.requests = []
            server.fixture_path = fixture_path
            Thread(target=server.serve_forever, daemon=True).start()
            provider["settings"]["baseURL"] = f"http://127.0.0.1:{server.server_port}/v1"
            provider["models"][ALIAS]["settings"]["baseURL"] = f"http://127.0.0.1:{server.server_port}/personal/v1"
            config = {"model": "litellm/agent", "providers": {"litellm": provider}, "policies": [{"action": "provider.use", "resource": "*", "effect": "deny"}, {"action": "provider.use", "resource": "litellm", "effect": "allow"}]}
            env = {"PATH": os.environ["PATH"], "HOME": tmp, "XDG_CONFIG_HOME": str(home / ".config"), "XDG_DATA_HOME": str(home / ".local/share"), "XDG_CACHE_HOME": str(home / ".cache"), "XDG_STATE_HOME": str(home / ".local/state"), "OPENCODE_CONFIG_CONTENT": json.dumps(config)}
            try:
                result = invoke(root, env, "litellm/agent")
                assert result.returncode == 0 and "fixture-agent-ok" in result.stdout, result.stderr[-2200:]
                print("PASS: original agent route", flush=True)
                result = invoke(root, env, f"litellm/{ALIAS}", image)
                assert result.returncode == 0 and "fixture-personal-tool-ok" in result.stdout, (result.stdout[-2200:], result.stderr[-1200:])
                personal_requests = [row[3] for row in server.requests if row[1] == ALIAS]
                assert len(personal_requests) >= 2
                for request in personal_requests:
                    assert any(part.get("type") == "input_image" for item in request.get("input", []) for part in item.get("content", []) if isinstance(part, dict)), "image disappeared from tool continuation"
                print("PASS: personal URL/key and image-bearing tool continuation", flush=True)
                (keys / "litellm-personal-key").unlink()
                requests_before = len(server.requests)
                result = invoke(root, env, f"litellm/{ALIAS}", image)
                assert result.returncode != 0 and '"type":"provider.auth"' in result.stdout, result.stdout[-2200:]
                assert len(server.requests) == requests_before, "missing key must fail before inference"
                print("PASS: missing personal key fails before inference", flush=True)
            finally:
                server.shutdown()


if __name__ == "__main__":
    run(Path(sys.argv[1]))
