# Dora-SSR test programs

Run these tests through the engine checkout's `xmake test-suite` command. Set
`DORA_TEST_REPO` to this checkout while developing; CI fetches the latest published
default branch once per job and executes a revision snapshot.

`manifest.json` maps each test to its original source location, so relocated
programs can read current engine code and resolve production JS modules.
`suites.json` assigns runnable cases to suites. `ci-coverage.json` records the
previous CI coverage and manual acceptance exclusions; the contract audit catches
missing or duplicate cases and missing push/PR trigger inputs.

- `Engine/`: native HTTP/SQLite/shutdown, Lua services, platform and manual desktop checks.
- `Frontend/`: Web IDE unit/proxy/lifecycle tests and Studio source checks.
- `WebIDE/`, `BuildScripts/`, `DoraStudio/`: previously migrated acceptance and build tests.

From the engine root:

```sh
xmake test-suite --repo=/path/to/Dora-Example --suite=engine
xmake test-suite --repo=/path/to/Dora-Example --suite=ui
xmake test-suite --repo=/path/to/Dora-Example --suite=studio
xmake test-suite --repo=/path/to/Dora-Example --case=check_ci_test_coverage.test
xmake test-suite --repo=/path/to/Dora-Example --case=test_shutdown_watchdog -- --engine /absolute/path/Dora
xmake test-suite --repo=/path/to/Dora-Example --case=test_http_access_native -- --engine /absolute/path/Dora --require-lan
```

Graphical, paid-model, and project-specific acceptance programs remain manual,
with their required arguments and disposable-profile guards preserved. They are
listed in the CI coverage manifest instead of silently treated as automated CI.
Fixtures for browser/native HTTP acceptance are under `Engine/fixtures/`.

For Android lifecycle acceptance, open a continuously rendering scene in the
SDL3 QA app on an unlocked device with ADB enabled. The test presses Home and
reopens the existing task. Each cycle requires surface removal, the same PID
and new frames presented on the replacement SurfaceView. This requires a
device exposing BLAST layer names and SurfaceFlinger latency timestamps.

```sh
xmake test-suite --repo=/path/to/Dora-Example --case=test_android_resume -- 10
```

Select a device with `ANDROID_SERIAL`. A second argument may specify a different
installed Dora application ID using the same MainActivity.

The project-link parser and activation regression runs in Engine Tests. These
four Lua cases use xmake's Lua environment for process and fixture management.
Content launches a built Dora executable. Binary metadata and PBR use an already
running matching instance. Content and binary metadata require
`zip` or `7z`. Binary metadata and PBR require FFmpeg, including `ffprobe` for the
metadata case.

```sh
xmake test-suite --case=test_project_links
xmake test-suite --case=test_content_read -- /absolute/path/Dora
xmake test-suite --case=test_agent_binary_metadata -- /absolute/path/Dora
xmake test-suite --case=test_base_color_pbr -- --dora /absolute/path/Dora
```

Native Agent acceptance starts its own engine in a disposable user profile. Both
Content and Catalog tests work without a connected Web IDE. The lifecycle case
also checks cleanup after assertions, Lua failures, CLI/startup timeouts and an
unresponsive engine. Run the three cases sequentially (they use ports 8866/8868):

```sh
xmake test-suite --repo=/path/to/Dora-Example --suite=native-agent -- --engine /absolute/path/Dora
```

`--dora` remains an alias for `--engine`; both now launch an isolated service.
An occupied port is a prerequisite error; tests never attach to or stop an
existing service. macOS and Linux profile isolation is supported. On headless
Linux, provide Xvfb/Mesa and run the command under `xvfb-run -a`.
These cases remain explicit native acceptance, outside the lightweight CI suites;
no full engine build or graphical environment is added to ordinary Engine Tests.

The TypeScript compiler module inventory check runs in the contract suite. It
compares the checked-in configuration with Lua registrations and LÖVE preloads.
Run the native case with a current desktop build to check the exact module sets
in Dora and LÖVE before project code loads. Add `--dump` after the executable to
print the actual inventories when updating the configuration.

```sh
xmake test-suite --case=test_ts_compiler_modules
xmake test-suite --case=test_ts_compiler_modules_native -- /absolute/path/Dora
```

Godot integration tests, fixtures, source audits and manual acceptance tools live in
[`Godot/`](Godot/README.md); the original Metal probe is in `LibGodotMetalProbe/`.
Run `xmake test-suite --repo=/path/to/Dora-Example --suite=godot-contract` from
the engine root. Native test-host builds use `DORA_TEST_REPO` or
`--dora_test_repo=/path/to/Dora-Example`; normal runtime builds need no test checkout.

For the SDL3 native input regression, build the engine with
`xmake f --dora_native_tests=y --dora_test_repo=/absolute/path/to/Dora-Example`
and `xmake build Dora`. Run this Lua in that build, in a fresh process.

```lua
local app = Dora.App
local found = false
for _, name in ipairs(app.testNames) do
    if name == "SDL3InputCpp" then found = true end
end
assert(found, "SDL3 native test build required")
assert(app:runTest("SDL3InputCpp"))
```

This case drives the touch dispatcher, keyboard and controller directly. It
checks gesture geometry and swallowing, contact cancellation, Cocoa trackpad
events, extended key transitions and legacy gamepad platform mappings. It adds
a synthetic gamepad mapping for the life of the test process. SDL2 builds skip
registration of this case.

IME and Agent input regressions live in `WebIDE/test-ime-input.mjs` (included in
UI CI) and `WebIDE/test-agent-input-browser.mjs` (explicit browser acceptance).
The browser case uses disposable Chrome profiles and synthetic composition/key
events; it does not require an engine service or call an LLM. Set
`DORA_TEST_CHROME` if Chrome/Chromium is not at a standard install path. Reports
and screenshots are written to the engine's `build/agent-input-qa/` directory.
It covers draft clearing during delayed responses, failure without draft
restoration, continued typing, attachments, and immediate message-editor closure
on resend. System IME acceptance remains a separate manual check.

```sh
xmake test-suite --repo=/path/to/Dora-Example --suite=ui --case=test-ime-input
xmake test-suite --repo=/path/to/Dora-Example --suite=web-ide --case=test-agent-input-browser
```

## Desktop and binding regressions

Run these from the Dora-SSR checkout. The cases in `Test/Regression` use
`xmake lua` for host orchestration. The engine, compiler and device fixtures
remain in their native languages. They do not require Python.

```sh
export DORA_TEST_REPO=/path/to/Dora-Example
xmake test-suite --case=check_bindings
xmake test-suite --case=test_cli_help -- /absolute/path/to/packaged/Dora
xmake test-suite --case=device-capture -- /absolute/path/to/Dora
xmake test-suite --case=self-updater
xmake test-suite --case=agent-stability
xmake test-suite --case=rust-bindings
xmake test-suite --case=wa-bindings -- /absolute/path/to/Dora
```

The CLI test starts in a temporary directory containing a game and relies on
the executable's packaged CLI script. Capture uses SDL's dummy audio driver.
SelfUpdater uses the matching Lua interpreter (`DORA_LUA` or `lua`) for the
generated service and entrypoint. Agent stability uses Node and TypeScript
from the engine's Web IDE dependencies. Rust requires Cargo and wasm32-wasip1.
Wa requires a running engine. Both binding cases build against the current
engine sources and write `init.wasm` under `build/test-results/dora-test` or
`build/test-results/dora-wa` in Dora-SSR. Open the module in Dora to exercise
the interactive examples.

For runtime cases use a disposable running Dora instance with matching Assets.
Each invocation replaces the active project. Disable the embedded Web IDE and
disconnect external Web IDE clients for native input checks. Start a fresh
instance for each Go UI case to avoid stale system panels from earlier runs.
The driver waits for a fresh report and fails on failed assertions or timeout. The CLI path is optional when Dora is on PATH.

```sh
xmake test-suite --case=go-ui-feed -- /absolute/path/to/Dora
```

Other runtime cases include `go-ui-workspace`, `go-ui-revision`, `go-ui-motion`,
`go-ui-scroll`, `go-ui-gamepad`, `cache-diagnostics`, `device-io`, `input-environment`,
`project-entry-utf8` and `import-run-imgui`. The last case triggers the importer and
its Test run action through Agent commands. It does not clone a repository.

For Windows, build matching engine libraries before running the OpenGL case.
Both C++ tests build and run in temporary directories. Use a fresh output
directory for the D3D12 case. Add `--expect-unload-failure --hide-project-extension`
to test the optional lifecycle export on an isolated runtime copy.

```sh
xmake test-suite --case=opengl-texture-updates -- x86 debug
xmake test-suite --case=windows-restart -- x64 release
xmake test-suite --case=godot-d3d12-project-switch -- --binary Dora.exe --runtime-library dora_godot.dll --output switch-results
```
