local Device = require("device")
local Event = require("ui/event")
local PluginLoader = require("pluginloader")
local ReaderUI = require("apps/reader/readerui")
local UIManager = require("ui/uimanager")

local Screen = Device.screen
local output = assert(os.getenv("KO_TEST_OUTPUT"))

-- Use the document's native search to locate independent text ranges. The
-- test does not use the plugin's quote parser or its cached rectangles.
local function findRange(document, text)
    local results = assert(document:findAllText(text, false, 2, 10, false, 0x00ff),
        "Fixture text not found: " .. text)
    assert(#results == 1, "Expected one match for: " .. text)
    local match = results[1]
    return { text = text, first = assert(match.start), last = assert(match["end"]) }
end

local function visibleBoxes(document, range)
    return document:getScreenBoxesFromPositions(range.first, range.last, true)
end

local function rgbAt(buffer, x, y)
    local pixel = buffer:getPixel(x, y):getColorRGB32()
    if buffer:getInverse() == 1 then pixel = pixel:invert() end
    return pixel.r, pixel.g, pixel.b
end

local function inspect(reader, baseline, range, highlighted, night, expected_rgb)
    local actual = Screen.bb
    local boxes = visibleBoxes(reader.document, range)
    local offset = reader.view.state.offset
    local samples, changes, tinted_paper, ink = 0, 0, 0, 0
    for _, box in ipairs(boxes) do
        local left = math.max(0, box.x + offset.x)
        local top = math.max(0, box.y + offset.y)
        local right = math.min(actual:getWidth(), box.x + offset.x + box.w)
        local bottom = math.min(actual:getHeight(), box.y + offset.y + box.h)
        for y = top, bottom - 1 do
            for x = left, right - 1 do
                local r0, g0, b0 = rgbAt(baseline, x, y)
                local r, g, b = rgbAt(actual, x, y)
                local changed = r ~= r0 or g ~= g0 or b ~= b0
                samples = samples + 1
                if changed then changes = changes + 1 end
                if r0 == g0 and g0 == b0 then
                    local paper = (night and r0 <= 8) or (not night and r0 >= 247)
                    if paper and changed then
                        local matches = expected_rgb and math.abs(r - expected_rgb[1]) <= 1
                            and math.abs(g - expected_rgb[2]) <= 1 and math.abs(b - expected_rgb[3]) <= 1
                        if matches or (not expected_rgb and b >= r + 8 and
                            ((night and b >= b0 + 12) or (not night and r <= r0 - 12))) then
                            tinted_paper = tinted_paper + 1
                        end
                    end
                    if not changed and ((night and r0 == 255) or (not night and r0 == 0)) then
                        ink = ink + 1
                    end
                end
            end
        end
    end
    assert(samples >= 100, "Expected visible letters for " .. range.text)
    if highlighted then
        assert(tinted_paper >= samples * 0.1, ("Expected %s tint behind %q, got %d of %d pixels")
            :format(expected_rgb and table.concat(expected_rgb, ",") or "blue", range.text, tinted_paper, samples))
        assert(ink >= 5, "Expected unchanged foreground lettering in " .. range.text)
    else
        assert(changes == 0, ("Narration %q changed in %d pixels"):format(range.text, changes))
    end
end

local function turn(reader, direction, expected_page)
    reader:handleEvent(Event:new("GotoViewRel", direction))
    UIManager:forceRePaint()
    assert(reader:getCurrentPage() == expected_page, "Page turn did not reach page " .. expected_page)
end

local function run()
    local reader = assert(ReaderUI.instance, "KOReader did not open the sample EPUB")
    local plugin = assert(PluginLoader:getPluginInstance("dialoghighlight"), "Plugin did not load")
    local document = reader.document
    assert(document.provider == "crengine" and document.been_rendered, "Expected a rendered CREngine book")
    assert(Screen:isColorEnabled() and reader.view.view_mode == "page", "Expected paged rendering in color")
    assert(reader:getCurrentPage() == 1 and document:getPageCount() >= 2, "Expected a two-page fixture")
    assert(plugin.settings.enabled and plugin.settings.color == "blue" and plugin.settings.opacity == 70,
        "Unexpected plugin defaults")

    local opening = findRange(document, "Take the upper path")
    local continuation = findRange(document, "The keeper will be waiting")
    local spoken = findRange(document, "Keep the lantern low")
    local narration1 = findRange(document, "The river was quiet before dawn")
    local speech_tag = findRange(document, "Mara said quietly")
    local after_closing_quote = findRange(document, "She lowered the lantern")
    local narration2 = findRange(document, "Outside, the river ran quietly")
    local recurring_speaker = findRange(document, "We should hurry")
    local pronoun_speech = findRange(document, "Follow me")
    local action = findRange(document, "Theo nodded")
    local compound = findRange(document, "Mind the step")
    local listener = findRange(document, "Theo glanced at Mara")
    for _, mode in ipairs{ "light", "night" } do
        local night = mode == "night"
        reader:handleEvent(Event:new("SetNightMode", night))
        assert((not not Screen.night_mode) == night, "KOReader did not switch to " .. mode .. " mode")
        plugin:applySetting("enabled", false)
        UIManager:forceRePaint()
        assert(#visibleBoxes(document, continuation) == 0, "Expected the continuation only on page 2")
        local first_baseline = Screen.bb:copy()
        Screen:shot(output .. "/" .. mode .. "-page1-off.png")

        turn(reader, 1, 2)
        assert(#visibleBoxes(document, opening) == 0, "Expected the opening only on page 1")
        local second_baseline = Screen.bb:copy()
        Screen:shot(output .. "/" .. mode .. "-page2-off.png")
        turn(reader, -1, 1)

        plugin:applySetting("enabled", true)
        UIManager:forceRePaint()
        Screen:shot(output .. "/" .. mode .. "-page1-on.png")
        inspect(reader, first_baseline, opening, true, night)
        inspect(reader, first_baseline, spoken, true, night)
        inspect(reader, first_baseline, narration1, false, night)
        inspect(reader, first_baseline, speech_tag, false, night)

        turn(reader, 1, 2)
        Screen:shot(output .. "/" .. mode .. "-page2-on.png")
        inspect(reader, second_baseline, continuation, true, night)
        inspect(reader, second_baseline, after_closing_quote, false, night)
        inspect(reader, second_baseline, narration2, false, night)

        turn(reader, -1, 1)
        inspect(reader, first_baseline, opening, true, night)
        inspect(reader, first_baseline, speech_tag, false, night)

        plugin:applySetting("speaker_distinction", true)
        UIManager:forceRePaint()
        local blue = night and { 26, 31, 37 } or { 217, 233, 251 }
        local mint = night and { 25, 33, 29 } or { 213, 240, 227 }
        inspect(reader, first_baseline, spoken, true, night, blue)
        inspect(reader, first_baseline, opening, true, night, mint)
        inspect(reader, first_baseline, speech_tag, false, night)
        turn(reader, 1, 2)
        inspect(reader, second_baseline, continuation, true, night, mint)
        inspect(reader, second_baseline, recurring_speaker, true, night, blue)
        inspect(reader, second_baseline, pronoun_speech, true, night, mint)
        inspect(reader, second_baseline, action, false, night)
        inspect(reader, second_baseline, compound, true, night, mint)
        inspect(reader, second_baseline, listener, false, night)
        inspect(reader, second_baseline, after_closing_quote, false, night)
        turn(reader, -1, 1)
        inspect(reader, first_baseline, spoken, true, night, blue)
        inspect(reader, first_baseline, opening, true, night, mint)
        plugin:applySetting("speaker_distinction", false)

        first_baseline:free()
        second_baseline:free()
        print("PASS " .. mode .. " mode: quote survives both page turns and narration pixels are unchanged")
        print("PASS " .. mode .. " mode: speaker colors stay distinct across the page turn")
    end
    print("PASS Dialogue Highlight integration")
end

-- Let ReaderUI finish opening the document and dismiss startup messages.
UIManager:scheduleIn(6, function()
    local ok, err = xpcall(run, debug.traceback)
    if not ok then io.stderr:write(err .. "\n") end
    UIManager:quit(ok and 0 or 1)
end)
