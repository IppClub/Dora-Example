import("lib.detect.find_tool")

function read_binary(file)
    return io.readfile(file, {encoding = "binary"})
end

function write_binary(file, data)
    io.writefile(file, data, {encoding = "binary"})
end

function sparse_file(file, prefix, size, suffix)
    write_binary(file, prefix)
    temporary(function (directory)
        local tail = path.join(directory, "tail")
        write_binary(tail, suffix)
        if os.is_host("windows") then
            os.vrunv("powershell", {"-NoProfile", "-NonInteractive", "-Command", [[
$ErrorActionPreference = 'Stop'
$bytes = [IO.File]::ReadAllBytes($env:DORA_TEST_TAIL)
$file = [IO.File]::OpenWrite($env:DORA_TEST_SPARSE)
try {
    $file.Position = [long]$env:DORA_TEST_OFFSET
    $file.Write($bytes, 0, $bytes.Length)
} finally {
    $file.Dispose()
}
]]}, {envs = {DORA_TEST_TAIL = tail, DORA_TEST_SPARSE = file, DORA_TEST_OFFSET = string.format("%.0f", size - #suffix)}})
        else
            os.runv("dd", {"if=" .. tail, "of=" .. file, "bs=1",
                "seek=" .. string.format("%.0f", size - #suffix), "conv=notrunc"})
        end
        assert(os.filesize(file) == size, "Wrong sparse fixture size: " .. file)
    end)
end

function zip(archive, files, level, directory)
    local tool = find_tool("zip")
    if tool then
        os.vrunv(tool.program, table.join({"-q", "-" .. level, archive}, files), {curdir = directory})
        return
    end
    tool = assert(find_tool("7z"), "Fixtures require zip or 7z")
    os.vrunv(tool.program, table.join({"a", "-tzip", "-y", "-mx" .. level, archive}, files), {curdir = directory})
end

function without_proxy()
    local result = {}
    for _, variable in ipairs({"http_proxy", "https_proxy", "all_proxy", "no_proxy"}) do
        result[variable] = ""
        result[variable:upper()] = ""
    end
    return result
end

function temporary(run)
    local directory = os.tmpfile()
    os.mkdir(directory)
    try {
        function () run(directory) end,
        finally {function (ok, failure)
            os.tryrm(directory)
            assert(ok, failure)
        end}
    }
end

function wait_until(predicate, milliseconds)
    local deadline = os.mclock() + milliseconds
    repeat
        if predicate() then return true end
        os.sleep(20)
    until os.mclock() >= deadline
    return false
end

function finish(child, milliseconds)
    local ready, code = child:wait(milliseconds)
    if ready == 0 then
        child:kill()
        child:wait(5000)
    end
    child:close()
    assert(ready == 1 and code == 0, ready == 0 and "Process timed out" or "Process exit status: " .. tostring(code))
end
