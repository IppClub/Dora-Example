import("core.base.json")
import("xmake_test", {rootdir = path.join(os.scriptdir(), "../support")})

local commands = {
    "", "agent", "agent status", "agent reload", "agent preview", "agent command", "agent log",
    "doc", "doc search", "doc read", "ts", "ts install", "wa", "wa install",
    "rust", "rust build", "rust run", "rust upload", "doctor",
    "build", "buildrun", "run", "stop", "status", "log", "export",
    "export windows", "export android", "export html", "export http"
}

function main(binary)
    binary = path.absolute(assert(binary, "Pass the packaged Dora executable"))
    xmake_test.temporary(function (dir)
        os.mkdir(path.join(dir, "game"))
        io.writefile(path.join(dir, "game/init.lua"), 'error("help launched a game")')
        local output = path.join(dir, "stdout.log")
        local function run(...)
            os.tryrm(output)
            os.execv(binary, {...}, {curdir = dir, stdout = output,
                timeout = 10000, envs = {DORA_CLI_SCRIPT = ""}})
            return io.readfile(output):trim()
        end
        for _, flag in ipairs({"-h", "--help"}) do
            assert(run(flag):find("cli --help", 1, true))
            for _, command in ipairs(commands) do
                local args = table.join({"cli"}, command:split(" "), {flag})
                local expected = command:gsub("^export .*", "export")
                local text = run(table.unpack(args))
                assert(text:startswith(("Usage: dora cli " .. expected):trim()), command .. ": " .. text)
            end
            assert(run("cli", "agent", "preview", "-p", "missing", flag):find("--capture-at", 1, true))
            assert(run("cli", "doctor", "--fix", flag):startswith("Usage:"))
            for _, command in ipairs({"build", "buildrun", "run", "stop", "status", "log", "export"}) do
                local data = json.decode(run("cli", command, "--json", flag))
                assert(data.success and data.command == command and data.result.help, command)
            end
        end
        print("Desktop and CLI help checks passed.")
    end)
end
