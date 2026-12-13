#!/usr/bin/env python3
"""Regress failed HTTP connections and late IOCP callbacks against production XRT.

Run from Dora-SSR with DORA_ENGINE_ROOT set, optionally passing --engine Dora.exe
to exercise the real CLI as well. This test never starts or stops a Dora service.
"""
import argparse
import json
import os
from pathlib import Path
import socket
import socketserver
import subprocess
import tempfile
import threading

ROOT = Path(os.environ.get("DORA_ENGINE_ROOT", Path.cwd())).resolve()
DRIVER = r'''
#include "Source/Http/XrtNetwork.c"
#include <assert.h>

static void late_connect_failure(void) {
    assert(DoraXrtHttpAttachRuntimeThread());
    xnetengine* engine = xrtNetSyncGetHiddenEngine();
    assert(engine);
    __xhttp_conn* connection = (__xhttp_conn*)XNET_ALLOC(sizeof(*connection));
    assert(connection);
    memset(connection, 0, sizeof(*connection));
    xnetstream* stream = xrtNetStreamCreate(engine, __xhttpClientEvents(), connection);
    assert(stream);
    connection->pStream = stream;
    /* No connection engine forces the existing synchronous-cleanup fallback.
       The hold models a connect completion already queued when close occurs. */
    __xnetStreamAddAsyncHold(stream);
    __xnetStreamFinishClose(stream, XRT_NET_TIMEOUT);
    xnetportevent event = {0};
    event.iType = XNET_PORT_EVENT_CONNECT;
    event.iStatus = XRT_NET_ERROR;
    event.pUserData = stream;
    __xnetStreamOnPortEvents(stream->pWorker, &event, 1);
    xrtThreadDetachCurrent();
}

int main(int argc, char** argv) {
    assert(argc == 3);
    late_connect_failure();
    for (int i = 0; i < 20; ++i) {
        DoraXrtHttpResponse response = {0};
        int status = DoraXrtHttpExecute("POST", argv[1], NULL, NULL, 0,
            "{}", 2, 100, 0, NULL, NULL, &response);
        assert(status != XRT_NET_OK && response.statusCode == 0);
        DoraXrtHttpResponseFree(&response);
    }
    for (int i = 0; i < 5; ++i) {
        DoraXrtHttpResponse response = {0};
        int status = DoraXrtHttpExecute("POST", argv[2], NULL, NULL, 0,
            "{}", 2, 3000, 0, NULL, NULL, &response);
        assert(status == XRT_NET_OK && response.statusCode == 200);
        assert(response.bodyLen == 2 && memcmp(response.body, "ok", 2) == 0);
        DoraXrtHttpResponseFree(&response);
    }
    puts("PASS: late connect error, 20 failed requests, 5 successful requests");
    return 0;
}
'''


class Handler(socketserver.StreamRequestHandler):
    def handle(self):
        self.rfile.readline()
        headers = {}
        while (line := self.rfile.readline()) not in (b"\r\n", b""):
            key, value = line.decode().split(":", 1)
            headers[key.lower()] = value.strip()
        self.rfile.read(int(headers.get("content-length", 0)))
        self.wfile.write(b"HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nok")


class Server(socketserver.ThreadingTCPServer):
    daemon_threads = True


def compile_driver(directory):
    source = directory / "failure.c"
    source.write_text(DRIVER, encoding="utf-8")
    executable = directory / ("failure.exe" if os.name == "nt" else "failure")
    if os.name == "nt":
        vswhere = Path(os.environ["ProgramFiles(x86)"]) / "Microsoft Visual Studio/Installer/vswhere.exe"
        installation = subprocess.check_output([
            str(vswhere), "-latest", "-products", "*", "-requires",
            "Microsoft.VisualStudio.Component.VC.Tools.x86.x64", "-property", "installationPath",
        ], text=True).strip()
        if not installation:
            raise RuntimeError("MSVC x64 Build Tools are required")
        vcvars = Path(installation) / "VC/Auxiliary/Build/vcvars64.bat"
        command = ["cl", "/nologo", "/utf-8", "/std:clatest", "/MTd", "/Zi", "/w",
                   "/I" + str(ROOT), "/I" + str(ROOT / "Source"),
                   "/I" + str(ROOT / "Source/3rdParty"), str(source), "/Fe" + str(executable),
                   "/link", "ws2_32.lib", "iphlpapi.lib", "userenv.lib", "advapi32.lib", "crypt32.lib", "bcrypt.lib"]
        batch = directory / "compile.cmd"
        batch.write_text(f'@echo off\ncall "{vcvars}" >nul\nif errorlevel 1 exit /b 1\n'
                         + subprocess.list2cmdline(command) + "\n", encoding="utf-8")
        subprocess.run(["cmd.exe", "/d", "/c", str(batch)], cwd=directory, check=True)
    else:
        subprocess.run([os.environ.get("CC", "cc"), "-std=c11", "-pthread", "-w", "-g",
                        "-fsanitize=address,undefined", "-fno-omit-frame-pointer",
                        "-I" + str(ROOT), "-I" + str(ROOT / "Source"),
                        "-I" + str(ROOT / "Source/3rdParty"), str(source), "-lm", "-o", str(executable)], check=True)
    return executable


def check_cli(engine, directory, refused_url, success_url, env):
    project = directory / "project"
    project.mkdir()
    (project / "init.lua").write_text("-- HTTP failure regression project.\n", encoding="utf-8")
    script = directory / "failure.lua"
    script.write_text('''
for i = 1, 20 do
    local r = Dora.CLI.http("POST", REFUSED, {}, "{}", 0.1)
    assert(r.netStatus ~= 0 and r.statusCode == 0)
end
local r = Dora.CLI.http("POST", SUCCESS, {}, "{}", 3)
assert(r.netStatus == 0 and r.statusCode == 200 and r.body == "ok")
print("PASS: real CLI.http failure and success")
return 0
'''.replace("REFUSED", json.dumps(refused_url)).replace("SUCCESS", json.dumps(success_url)), encoding="utf-8")
    prefix = [str(engine.resolve()), "--asset", str(ROOT / "Assets"), "cli"]
    subprocess.run([*prefix, "--help"], env={**env, "DORA_CLI_SCRIPT": str(script)}, check=True, timeout=45)
    env = dict(env, DORA_CLI_SCRIPT=str(Path(__file__).resolve().parents[1] / "support/cli_loopback.lua"),
               DORA_TEST_CLI_PATH=str(ROOT / "Assets/Script/Dev/cli.lua"),
               DORA_TEST_CLI_PORT=refused_url.split(":")[2].split("/")[0])
    result = subprocess.run([*prefix, "status", "-p", str(project), "--timeout", "1", "--json"],
                            env=env, capture_output=True, text=True, timeout=15)
    assert result.returncode == 1, result
    assert json.loads(result.stdout)["code"] == "DORA_SERVICE_UNAVAILABLE", result.stdout
    result = subprocess.run([*prefix, "doctor", "-p", str(project), "--timeout", "1"],
                            env=env, capture_output=True, text=True, timeout=15)
    assert result.returncode == 0 and "Service error:" in result.stdout, result
    print("PASS: real CLI status and doctor report unavailable service")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", type=Path)
    args = parser.parse_args()
    env = {k: v for k, v in os.environ.items() if k.lower() not in
           ("http_proxy", "https_proxy", "all_proxy", "dora_cli_script")}
    env.update(NO_PROXY="127.0.0.1,localhost,::1", ASAN_OPTIONS="detect_leaks=0")
    with tempfile.TemporaryDirectory(prefix="dora-http-failure-") as tmp, \
            socket.socket() as refused, Server(("127.0.0.1", 0), Handler) as server:
        directory = Path(tmp)
        # Reserve a port without listening so no parallel service can claim it.
        refused.bind(("127.0.0.1", 0))
        refused_url = f"http://127.0.0.1:{refused.getsockname()[1]}/status"
        success_url = f"http://127.0.0.1:{server.server_address[1]}/status"
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            executable = compile_driver(directory)
            subprocess.run([str(executable), refused_url, success_url], env=env, check=True, timeout=45)
            if args.engine:
                check_cli(args.engine, directory, refused_url, success_url, env)
        finally:
            server.shutdown()
            thread.join()


if __name__ == "__main__":
    main()
