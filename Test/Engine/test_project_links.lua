import("xmake_test", {rootdir = path.join(os.scriptdir(), "../support")})
import("core.base.process")

local source_code = [=[
#include "Source/Basic/ProjectLink.h"
#include "Source/Basic/GuiInstance.h"
#include <cassert>
#include <chrono>
#include <filesystem>
#include <thread>
#include <iostream>
int main(int argc, char** argv) {
    if (argc == 1) {
        const std::string expected = "https://github.com/IppClub/Dora-Example";
        assert(Dora::projectRepository("dora-ssr://open?repo=https%3A%2F%2Fgithub.com%2FIppClub%2FDora-Example.git") == expected);
        assert(Dora::projectRepository("dora-ssr://open/?repo=https://github.com/IppClub/Dora-Example/") == expected);
        for (auto host : {"atomgit.com", "gitee.com", "gitcode.com"})
            assert(!Dora::projectRepository(std::string("dora-ssr://open?repo=https://") + host + "/owner/project").empty());
        const std::string sha = "0123456789abcdef0123456789abcdef01234567";
        const std::string pinned = expected + "/commit/" + sha;
        const std::string open = "dora-ssr://open?repo=";
        assert(Dora::projectRepository(open + expected + ".git&commit=0123456789ABCDEF0123456789ABCDEF01234567") == pinned);
        assert(Dora::projectRepository(open + expected + "%2Fcommit%2F" + sha) == pinned);
        assert(Dora::projectRepository(open + expected + "/-/commit/" + sha + "/") == pinned);
        assert(Dora::projectRepository(open + expected + "/-/tree/" + sha) == pinned);
        for (auto invalid : {expected + "&commit=", expected + "&commit=0123456", expected + "&commit=" + sha + "&commit=" + sha,
             pinned + "&commit=" + sha, expected + "/commit/" + std::string(40, 'z')})
            assert(Dora::projectRepository(open + invalid).empty());
        for (auto bad : {"", "dora-ssr://open?asset=1", "dora-ssr://open?repo=http://github.com/a/b",
             "dora-ssr://open?repo=https://github.com/a/b&run=1", "dora-ssr://open?repo=https://github.com/a/b%00",
             "dora-ssr://open?repo=https://github.com/a/%2e%2e", "dora-ssr://open?repo=https://github.com/a/b%252fother",
             "dora-ssr://open?repo=https://github.com/a/b%", "dora-ssr://open?repo=https://github.com/a/b%0a",
             "dora-ssr://open?repo=https://github.com@localhost/a/b", "dora-ssr://open?repo=https://localhost/a/b",
             "dora-ssr://open?repo=https://github.com/a/b/tree/main", "dora-ssr://open?repo=https://github.com/a/.git"})
            assert(Dora::projectRepository(bad).empty());
        assert(Dora::projectRepository("dora-ssr://open?repo=" + std::string(2048, 'a')).empty());
        return 0;
    }
    Dora::GuiInstance instance(argv[1]);
    auto result = instance.acquire(argc == 3 ? argv[2] : "");
    if (result == Dora::GuiInstance::Result::Error) return 2;
    if (result != Dora::GuiInstance::Result::Primary) return 0;
    std::cout << "ready" << std::endl;
    auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(30);
    while (std::chrono::steady_clock::now() < deadline) {
        std::string value;
        if (instance.takeActivationRequest(value)) {
            std::cout << value << std::endl;
        }
        if (std::filesystem::exists(argv[3])) return 0;
        std::this_thread::sleep_for(std::chrono::milliseconds(5));
    }
    return 3;
}
]=]

function main()
    local engine = assert(os.getenv("DORA_ENGINE_ROOT"))
    xmake_test.temporary(function (directory)
        local source = path.join(directory, "links.cpp")
        local executable = path.join(directory, os.is_host("windows") and "links.exe" or "links")
        local compiler = os.getenv("CXX") or (os.is_host("windows") and "cl" or "c++")
        io.writefile(source, source_code)
        local arguments
        if path.basename(compiler):lower() == "cl" then
            arguments = {"/nologo", "/std:c++17", "/EHsc", "/I" .. engine, source, "/Fe:" .. executable,
                "user32.lib", "advapi32.lib"}
        else
            arguments = {"-std=c++17", "-Wall", "-Wextra", "-pthread", "-I", engine, source, "-o", executable}
            if os.is_host("windows") then
                table.join2(arguments, {"-luser32", "-ladvapi32"})
            end
        end
        os.vrunv(compiler, arguments, {curdir = directory})
        os.vrunv(executable, {})

        local name = "dora-project-link-test-" .. path.filename(directory)
        local output = path.join(directory, "owner.log")
        local stop = path.join(directory, "stop")
        local owner = process.openv(executable, {name, "", stop}, {outpath = output})
        try {
            function ()
                local function expect(expected)
                    assert(xmake_test.wait_until(function ()
                        return os.isfile(output) and io.readfile(output):gsub("\r\n", "\n") == expected
                    end, 5000), "Missing or unexpected activation:\n" .. (io.readfile(output) or ""))
                end
                local expected = "ready\n"
                expect(expected)
                local link = "dora-ssr://open?repo=https%3A%2F%2Fgithub.com%2FIppClub%2FDora-Example"
                for _, value in ipairs({link, link, link .. "&commit=" .. string.rep("a", 40), string.rep("x", 2048)}) do
                    xmake_test.finish(process.openv(executable, {name, value}), 5000)
                    expected = expected .. value .. "\n"
                    expect(expected)
                end
                os.sleep(50)
                expect(expected)
            end,
            finally {function (ok, failure)
                io.writefile(stop, "")
                xmake_test.finish(owner, 5000)
                assert(ok, failure)
            end}
        }
    end)
    print("PASS: project URL validation and repeated/full-size activation delivery")
end
