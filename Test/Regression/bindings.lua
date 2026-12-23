import("xmake_test", {rootdir = path.join(os.scriptdir(), "../support")})

-- Stage each program alongside the matching engine bindings.
function main(kind, binary)
    local engine = os.getenv("DORA_ENGINE_ROOT") or os.curdir()
    assert(kind == "dora-test" or kind == "dora-wa")
    xmake_test.temporary(function (root)
        local project = path.join(root, kind)
        os.cp(path.join(os.scriptdir(), kind), project)
        if kind == "dora-test" then
            local lib = path.join(root, "dora")
            os.mkdir(lib)
            for _, name in ipairs({"src", "Cargo.toml"}) do
                os.cp(path.join(engine, "Tools/dora-rust/dora", name), lib)
            end
            os.execv("cargo", {"build", "--locked", "--release", "--target", "wasm32-wasip1"},
                {curdir = project, envs = {CARGO_TARGET_DIR = path.join(project, "target")}})
        else
            for _, name in ipairs({"vendor", "wa.mod"}) do
                os.cp(path.join(engine, "Tools/dora-wa", name), project)
            end
            os.execv(binary or "Dora", {"cli", "build", "--lang", "wa", "-p", project})
        end
        local wasm = path.join(project, kind == "dora-test" and "target/wasm32-wasip1/release/init.wasm" or "init.wasm")
        assert(os.isfile(wasm) and xmake_test.read_binary(wasm):sub(1, 4) == "\0asm", "Missing WebAssembly module")
        local output = path.join(engine, "build/test-results", kind, "init.wasm")
        os.mkdir(path.directory(output))
        os.cp(wasm, output)
        print("Built %s", output)
    end)
end
