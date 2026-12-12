local UIManager = require("ui/uimanager")
local Reader = require("apps/reader/readerui")
local Loader = require("pluginloader")
local time = require("ui/time")
local function now() return time.monotonic() / 1000 end
-- Instrument the initial full load, excluding metadata-only requests.
local CreDocument = require("document/credocument")
local load = CreDocument.loadDocument
function CreDocument:loadDocument(full)
    if self._loaded or full == false then return load(self, full) end
    local start = now()
    local result = load(self, full)
    print(("PROFILE epub-load=%.2fms"):format(now() - start))
    return result
end

local function stats(label, values)
    table.sort(values)
    print(("PROFILE %s n=%d median=%.3fms p95=%.3fms"):format(label, #values,
        values[math.ceil(#values/2)], values[math.ceil(#values*0.95)]))
end
local function run()
    local reader = assert(Reader.instance)
    local plugin = assert(Loader:getPluginInstance("dialoghighlight"))
    local doc = reader.document
    local pages = doc:getPageCount()
    local night = os.getenv("PROFILE_NIGHT") == "1"
    if night then reader:handleEvent(require("ui/event"):new("SetNightMode", true)) end
    assert((not not require("device").screen.night_mode) == night)
    local verify = os.getenv("VERIFY_BOXES") == "1"
    local dialogue = require("dialoghighlight_text")
    plugin:applySetting("speaker_distinction", true)
    UIManager:forceRePaint()
    local graph = plugin.graph
    if plugin.scan then
        local start, active, slices = now(), 0, {}
        local advance = plugin.advanceScan
        function plugin:advanceScan()
            local t = now()
            advance(self)
            local duration = now() - t
            active = active + duration
            slices[#slices + 1] = duration
        end
        while plugin.scan do coroutine.yield() end
        graph = assert(plugin.graph)
        print(("PROFILE scan=%.2fms elapsed=%.2fms quotes=%d assigned=%d speakers=%d edges=%d"):format(
            active, now() - start, #graph.ranges, graph.assigned, #graph.order, graph.edges))
        stats("slice", slices)
    end
    if not os.getenv("PROFILE_PLUGIN") or verify then assert(graph, "missing book index") end
    local render, layer, seen = {}, {}, 0
    local slots = {}
    local draw = plugin.drawDialogue
    local elapsed
    plugin.drawDialogue = function(self, ...)
        local t = now()
        local result = draw(self, ...)
        elapsed = now() - t
        return result
    end
    for i = 1, pages do
        elapsed = nil
        local t = now()
        if i > 1 then reader.rolling:onGotoPage(i) end
        UIManager:setDirty("all", "full")
        UIManager:forceRePaint()
        render[i] = now() - t
        layer[i] = assert(elapsed, "missing paint on page " .. i)
        assert(reader:getCurrentPage() == i and plugin.cache.page == i, "wrong page " .. i)
        assert(plugin.graph == graph, "unexpected rescan")
        -- Compare against the original page-local detector outside the timer.
        if verify then
            local expected = dialogue.getBoxes(doc, i, doc:getVisiblePageCount(), false)
            local actual = plugin.cache.boxes
            assert(#expected == #actual, "rectangle count differs on page " .. i)
            for j, box in ipairs(expected) do
                local other = actual[j]
                assert(box.x == other.x and box.y == other.y and box.w == other.w and box.h == other.h,
                    "misplaced highlight on page " .. i)
            end
        end
        for name, slot in pairs(plugin.cache.speakers.names) do
            local counts = slots[name] or {}
            counts[slot] = (counts[slot] or 0) + 1
            slots[name] = counts
        end
        if #plugin.cache.boxes > 0 then seen = seen + 1 end
    end
    local stable, appearances = 0, 0
    for _, counts in pairs(slots) do
        local total, peak = 0, 0
        for _, count in pairs(counts) do
            total, peak = total + count, math.max(peak, count)
        end
        if total > 1 then
            stable = stable + peak
            appearances = appearances + total
        end
    end
    print(("PROFILE repeat speaker pages in modal color=%d/%d"):format(stable, appearances))
    assert(seen > 0)
    stats("turn", render)
    stats("highlight", layer)
    print("PROFILE pages with speech", seen)
    if verify then print("PASS all page rectangles match local detection") end
    print("PASS full render")
end

return run
