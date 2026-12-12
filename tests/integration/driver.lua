local UIManager = require("ui/uimanager")
local path = assert(os.getenv("KO_TEST_OUTPUT")) .. "/test.lua"
local test = coroutine.create(dofile(path))
local function step()
    local ok, err = coroutine.resume(test)
    if not ok then
        io.stderr:write(debug.traceback(test, err) .. "\n")
        UIManager:quit(1)
    elseif coroutine.status(test) == "dead" then
        UIManager:quit(0)
    else
        -- Give the plugin the normal KOReader event loop between checks.
        UIManager:scheduleIn(0.01, step)
    end
end
UIManager:scheduleIn(6, step)
