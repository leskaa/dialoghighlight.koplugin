-- Run from the project root with LuaJIT. Optional argument selects a different plugin build.
package.path = (arg[1] or "dialoghighlight.koplugin") .. "/?.lua;" .. package.path
package.loaded.device = {screen = {}}
package.loaded["ffi/blitbuffer"] = {}
local Dialogue = require("dialoghighlight_text")
local cases = dofile("tests/speaker_cases.lua")
local docs, count = {}, 0
for _, case in ipairs(cases) do
    local lines = case[2]
    local function pointer(i) return "/body/p[" .. i .. "]/text().0" end
    local function index(p) return tonumber(p:match("%[(%d+)%]")) end
    local doc = { _document = {} }
    function doc._document:getPageXPointer(i) return i == 1 and pointer(1) or "" end
    function doc:getPrevVisibleChar() end
    function doc:getNextVisibleChar(p)
        local i = index(p)
        if i < #lines then return pointer(i + 1) end
    end
    function doc:getTextFromXPointer(p) return lines[index(p)] end
    function doc:getScreenBoxesFromPositions() return {{w=10, h=10}} end
    docs[#docs + 1] = doc
    count = count + #case[3]
end
local function run(enabled)
    for _, doc in ipairs(docs) do Dialogue.getBoxes(doc, 1, 1, enabled) end
end
for _, enabled in ipairs({false, true}) do
    for i = 1, 20 do run(enabled) end
    local samples = {}
    for i = 1, 5 do
        collectgarbage()
        local start = os.clock()
        for j = 1, 50 do run(enabled) end
        samples[i] = (os.clock() - start) * 1000 / 50
    end
    table.sort(samples)
    print(("speakers=%s, %d passages, %d quotes, median %.3f ms per corpus"):format(
        tostring(enabled), #docs, count, samples[3]))
end
