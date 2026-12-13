-- The shipped CLI only talks to 127.0.0.1:8866. Route that origin to the
-- test's private loopback port without changing the parser or faking HTTP.
local cli = Dora.CLI
local http = cli.http
local port = assert(math.tointeger(os.getenv("DORA_TEST_CLI_PORT")))
assert(port > 0 and port <= 65535)
local origin = "http://127.0.0.1:8866/"
cli.http = function(method, url, ...)
	assert(url:sub(1, #origin) == origin, "unexpected CLI service URL")
	return http(method, "http://127.0.0.1:" .. port .. "/" .. url:sub(#origin + 1), ...)
end
cli.scriptPath = assert(os.getenv("DORA_TEST_CLI_PATH"))
return dofile(cli.scriptPath)
