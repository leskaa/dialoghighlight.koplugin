local plugin_dir, stats_path, report_path = arg[1], arg[2], arg[3]
local coverage = require("luacov.runner")
local expected = {}
for i = 4, #arg do expected[arg[i]] = true end
coverage.init{
    statsfile = stats_path,
    reportfile = report_path,
    include = { "^dialoghighlight%.koplugin/.+$" },
}
package.path = plugin_dir .. "/?.lua;" .. package.path

local function equal(actual, want)
    if actual ~= want then
        error(("expected %s, got %s"):format(tostring(want), tostring(actual)), 2)
    end
end

local function sameList(actual, want)
    equal(#actual, #want)
    for i, item in ipairs(want) do equal(actual[i], item) end
end

local screen = { night_mode = false, color = true }
function screen:isColorEnabled() return self.color end
function screen:scaleBySize(size) return size end
local UI = {}
function UI:setDirty(widget, mode) self.dirty = { widget, mode } end
function UI:show(widget) self.shown = widget end
package.loaded["device"] = { screen = screen }
package.loaded["gettext"] = function(text) return text end
package.loaded["ui/uimanager"] = UI
package.loaded["ui/widget/spinwidget"] = { new = function(_, fields) return fields end }
package.loaded["ui/widget/container/widgetcontainer"] = {
    extend = function(_, fields) return fields end,
}
package.loaded["ffi/util"] = {
    template = function(s, value)
        return (s:gsub("%%1", function() return tostring(value) end))
    end,
}

local function color(r, g, b)
    local pixel = { r = r, g = g, b = b }
    pixel.getColorRGB32 = function(self) return color(self.r, self.g, self.b) end
    pixel.getColor8 = function(self)
        return { a = math.floor(0.299 * self.r + 0.587 * self.g + 0.114 * self.b) }
    end
    pixel.mul = function(self, multiplier)
        for _, channel in ipairs{ "r", "g", "b" } do
            self[channel] = math.floor(self[channel] * multiplier[channel] / 255 + 0.5)
        end
    end
    return pixel
end

package.loaded["ffi/blitbuffer"] = { ColorRGB24 = color }
local Dialogue = require("dialoghighlight_text")
local Speakers = require("dialoghighlight_speakers")
local Plugin = assert(loadfile(plugin_dir .. "/main.lua"))()
local meta = assert(loadfile(plugin_dir .. "/_meta.lua"))()

local function chars(text)
    local tokens = {}
    for token in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        tokens[#tokens + 1] = token
    end
    return tokens
end

local function textNode(index, text, inline)
    return { path = "/body/p[" .. index .. "]" .. (inline or "") .. "/text()", text = text }
end

-- Record the exact Unicode character ranges handed to the layout engine.
local function book(nodes, pages, rects)
    local index, ranges = {}, {}
    local d = { ranges = ranges, _document = {} }
    for i, node in ipairs(nodes) do
        index[node.path] = i
        node.chars = chars(node.text or "")
    end
    local function split(pointer)
        local path, offset = pointer:match("^(.*)%.(%d+)$")
        return index[path], tonumber(offset)
    end
    function d._document:getPageXPointer(page, internal)
        equal(internal, true)
        return pages[page] or ""
    end
    function d:getTextFromXPointer(pointer)
        local i = split(pointer)
        return nodes[i].text
    end
    function d:getPrevVisibleChar(pointer)
        local i, offset = split(pointer)
        if offset > 0 then return nodes[i].path .. "." .. (offset - 1) end
        local previous = nodes[i - 1]
        return previous and previous.path .. "." .. #previous.chars
    end
    function d:getNextVisibleChar(pointer)
        local i, offset = split(pointer)
        if not i then return nodes[1] and nodes[1].path .. ".0" end
        if offset < #nodes[i].chars then return nodes[i].path .. "." .. (offset + 1) end
        local next_node = nodes[i + 1]
        return next_node and next_node.path .. ".0"
    end
    function d:compareXPointers(first, last)
        local i, a = split(first)
        local j, b = split(last)
        local diff = i == j and b - a or j - i
        return diff == 0 and 0 or (diff > 0 and 1 or -1)
    end
    function d:getScreenBoxesFromPositions(first, last, segmented)
        equal(segmented, true)
        local i, a = split(first)
        local j, b = split(last)
        assert(i and j and a <= #nodes[i].chars and b <= #nodes[j].chars)
        local text = {}
        for k = i, j do
            local tokens = nodes[k].chars
            text[#text + 1] = table.concat(tokens, "", k == i and a + 1 or 1, k == j and b or #tokens)
        end
        ranges[#ranges + 1] = table.concat(text)
        return rects or { { x = 14, y = 24, w = 18, h = 20 } }
    end
    return d
end

local function readRanges(passages)
    local nodes = {}
    for i, passage in ipairs(passages) do nodes[i] = textNode(i, passage) end
    local d = book(nodes, { nodes[1].path .. ".0" })
    equal(#Dialogue.getBoxes(d, 1, 1), #d.ranges)
    return d.ranges
end

local tests = {}
local function test(name, run) tests[#tests + 1] = { name = name, run = run } end

for _, case in ipairs(dofile("tests/speaker_cases.lua")) do
    test("speaker passage: " .. case[1], function()
        local nodes = {}
        for i, line in ipairs(case[2]) do nodes[i] = textNode(i, line) end
        local doc = book(nodes, { nodes[1].path .. ".0" })
        local pointers = {}
        local getBoxes = doc.getScreenBoxesFromPositions
        function doc:getScreenBoxesFromPositions(first, ...)
            pointers[#pointers + 1] = first
            return getBoxes(self, first, ...)
        end
        local boxes, history = Dialogue.getBoxes(doc, 1, 1, true)
        local graph = Dialogue.scanBook(doc, function() end)
        equal(#graph.ranges, #case[3])
        equal(#pointers, #case[3])
        for i, name in ipairs(case[3]) do
            equal(graph.ranges[i].speaker or false, (case[4] or case[3])[i])
            local actual = history.quotes[pointers[i]]
            assert((actual or false) == name, ("%s expected %s, got %s"):format(
                doc.ranges[i], tostring(name), tostring(actual)))
            equal(boxes.speaker_colors[i], history.names[name])
        end
    end)
end

test("a cached gesture cannot turn a later two-person exchange into a crowd", function()
    local nodes = {}
    for i, text in ipairs({"Ada shrugged. ‘Maybe.’", "‘Why?’ Jo asked.", "‘It’s late,’ Eli said.", "‘So?’"}) do
        nodes[i] = textNode(i, text)
    end
    local doc = book(nodes, {nodes[1].path .. ".0", nodes[2].path .. ".0"})
    local _, history = Dialogue.getBoxes(doc, 1, 1, true)
    local boxes, next_history = Dialogue.getBoxes(doc, 2, 1, true, history)
    equal(history.names.ada, 1)
    equal(boxes.speaker_colors[1], history.names.ada)
    equal(next_history.quotes[nodes[4].path .. ".0"], "jo")
end)

test("short and full names keep the same slot across pages in either order", function()
    local history = { names = { mara = 4 }, quotes = {} }
    for i, line in ipairs({"“Hey,” Mara Vale said.", "“There,” Vale replied."}) do
        local node = textNode(i, line)
        local boxes
        boxes, history = Dialogue.getBoxes(book({node}, {node.path .. ".0"}), 1, 1, true, history)
        equal(boxes.speaker_colors[1], 4)
        equal(history.names["mara vale"], 4)
    end
end)

test("plugin metadata matches the install folder", function()
    equal(meta.name, "dialoghighlight")
    equal(meta.fullname, "Dialogue highlight")
    equal(Plugin.is_doc_only, true)
end)

test("spoken text stops before intervening narration", function()
    sameList(readRanges{ '“Wait,” Mara said. “Don’t go.”', [[He replied, "I won't."]] },
        { "“Wait,”", "“Don’t go.”", [["I won't."]] })
end)

test("single quotes and apostrophes use Unicode character offsets", function()
    sameList(readRanges{ "L’été, Mara’s boots, and the sisters’ coats. ‘Don’t go,’ she said.",
        [[He said 'I'm staying.' She didn't answer.]] },
        { "‘Don’t go,’", [['I'm staying.']] })
end)

test("nested and unmatched outer quotes never paint a completed inner quote twice", function()
    sameList(readRanges{ "“He said ‘wait’ and left.”", "“An unfinished outer line with ‘a complete quote’." },
        { "“He said ‘wait’ and left.”", "‘a complete quote’" })
end)

test("guillemets, German quotes and CJK quotes are supported", function()
    sameList(readRanges{ "« Reste ici », dit Zoé. „Bleib hier“, sagte sie.", "她说：「等一下。」他答：『好的。』" },
        { "« Reste ici »", "„Bleib hier“", "「等一下。」", "『好的。』" })
end)

test("leading dialogue dashes are shaded and inline dashes are ignored", function()
    sameList(readRanges{ "\u{00a0} — Hold on.", "– Stay there.", "–5 is below zero.", "She stopped — then walked on." },
        { "— Hold on.", "– Stay there." })
end)

test("lone quotes do not cross paragraph boundaries", function()
    sameList(readRanges{ "", "   ", "“Never closed", "narration only”", "“”", "5' 11\"", "Plain narration." }, {})
end)

test("speaker tags support named, inverted, and continued dialogue", function()
    equal(Speakers.attribute("Mara asked, ", "", false), "mara")
    equal(Speakers.attribute("", " said Theo.", false), "theo")
    equal(Speakers.attribute("", " Mara Vale whispered softly.", false), "mara vale")
    equal(Speakers.attribute("", " she said quietly.", false), nil)
    equal(Speakers.attribute("", " The guard said.", false), nil)
    equal(Speakers.attribute("", " Theo replied, ", true), nil)
    local name, continuation = Speakers.attribute("", " Mara said. ", true)
    equal(name, "mara")
    equal(continuation, "mara")
    equal(Speakers.attribute("The room was quiet. Theo said, ", " Mara answered.", false), "theo")
end)

test("speaker alternation is bounded and stops across narration", function()
    local turns = {
        { "q1", speaker = "mara", paragraph = 1 },
        { "q2", speaker = "theo", paragraph = 2 },
    }
    for i = 3, 7 do turns[i] = { "q" .. i, bare = true, paragraph = i } end
    turns[8] = { "q8", speaker = "mara", paragraph = 8 }
    turns[9] = { "q9", speaker = "theo", paragraph = 9 }
    turns[10] = { "q10", bare = true, paragraph = 11 }
    Speakers.infer(turns)
    for i = 3, 6 do equal(turns[i].speaker, i % 2 == 1 and "mara" or "theo") end
    equal(turns[7].speaker, nil)
    equal(turns[10].speaker, nil)
end)

test("six pastel slots preserve recurring speakers before assigning new ones", function()
    local function range(quote, name, box)
        return { quote, speaker = name, paragraph = box, first_box = box, last_box = box }
    end
    local previous = Speakers.colorize({ range("a", "mara", 1), range("b", "theo", 2) }, {})
    local boxes = {}
    local turns = { range("c", "new", 1), range("b", nil, 2), range("d", "mara", 3),
        range("e", "fourth", 4), range("f", "fifth", 5), range("g", "sixth", 6), range("h", nil, 7) }
    Speakers.infer(turns, previous)
    local history = Speakers.colorize(turns, boxes, previous)
    sameList(boxes.speaker_colors, { 3, 2, 1, 4, 5, 6 })
    equal(history.quotes.b, "theo")
    equal(history.quotes.h, nil)
end)

test("quote geometry assigns one speaker to wrapped and continued quotation fragments", function()
    local first = textNode(1, "“Wait,” Mara said. “Keep listening.”")
    local second = textNode(2, "Theo said, “Follow the ")
    local last = textNode(2, "river.”", "/em")
    local doc = book({ first, second, last }, {
        first.path .. ".0", last.path .. ".3",
    }, { { x = 1, y = 2, w = 18, h = 10 }, { x = 2, y = 12, w = 16, h = 10 } })
    local boxes, history = Dialogue.getBoxes(doc, 1, 1, true)
    sameList(boxes.speaker_colors, { 1, 1, 1, 1, 2, 2 })
    local next_boxes = Dialogue.getBoxes(doc, 2, 1, true, history)
    equal(next_boxes.speaker_colors[6], history.names.theo)
end)

test("inline markup and an opener on a preceding page stay in one range", function()
    local first = textNode(1, "“A long quote ")
    local middle = textNode(1, "runs over", "/em")
    local last = textNode(1, " the page.”", "/span")
    local tail = textNode(2, '“Outside the viewport.”')
    local boxes = { { x = 1, y = 2, w = 30, h = 10 }, { x = 2, y = 3, w = 0, h = 10 },
        { x = 3, y = 4, w = 10, h = 0 }, { x = 4, y = 5, w = 15, h = 10 } }
    local document = book({ first, middle, last, tail }, {
        first.path .. ".0", middle.path .. ".3", last.path .. ".3", nil, tail.path .. ".0",
    }, boxes)
    local actual = Dialogue.getBoxes(document, 3, 1)
    sameList(document.ranges, { "“A long quote runs over the page.”" })
    sameList(actual, { boxes[1], boxes[4] })
end)

test("two visible pages extend the scan limit and missing pages return no boxes", function()
    local a, b, c, d = textNode(1, "One."), textNode(2, '"Two."'), textNode(3, '"Three."'), textNode(4, '"Four."')
    local nodes = { a, b, c, d }
    local pages = { a.path .. ".0", b.path .. ".0", c.path .. ".0", d.path .. ".0" }
    local single, spread = book(nodes, pages), book(nodes, pages)
    equal(#Dialogue.getBoxes(single, 1, 1), 1)
    sameList(single.ranges, { '"Two."' })
    equal(#Dialogue.getBoxes(spread, 1, 2), 2)
    sameList(spread.ranges, { '"Two."', '"Three."' })
    equal(#Dialogue.getBoxes(book({}, {}), 1, 1), 0)
end)

test("an element bookmark can lead to a visible text node", function()
    local a = textNode(1, "“Hello.”")
    local d = book({ a }, { "/body" })
    equal(#Dialogue.getBoxes(d, 1, 1), 1)
    sameList(d.ranges, { "“Hello.”" })
end)

test("text directly inside unrecognized element types keeps its parent boundary", function()
    local nodes = {
        { path = "/body/custom[1]/text()", text = "“First.” “Unclosed" },
        { path = "/body/custom[2]/text()", text = "Narration.” “Second.”" },
    }
    local d = book(nodes, { nodes[1].path .. ".0" })
    equal(#Dialogue.getBoxes(d, 1, 1), 2)
    sameList(d.ranges, { "“First.”", "“Second.”" })
end)

local function buffer(inverse, is_rgb)
    local pixels, path = {}, {}
    local function key(x, y) return x .. "," .. y end
    local bb = { path = path }
    function bb:getPixel(x, y) return pixels[key(x, y)] or color(255, 255, 255) end
    function bb:setPixel(x, y, p) pixels[key(x, y)] = p end
    function bb:getInverse() return inverse end
    function bb:isRGB() return is_rgb end
    function bb:paintRect(x, y, w, h, multiplier, setter)
        path[#path + 1] = "pixel"
        for row = y, y + h - 1 do
            for col = x, x + w - 1 do setter(self, col, row, multiplier) end
        end
    end
    function bb:multiplyRectRGB(x, y, w, h, multiplier)
        path[#path + 1] = "multiply"
        for row = y, y + h - 1 do
            for col = x, x + w - 1 do
                local p = self:getPixel(col, row):getColorRGB32()
                p:mul(multiplier)
                self:setPixel(col, row, p)
            end
        end
    end
    return bb
end

local function checkPixel(bb, x, y, r, g, b)
    local pixel = bb:getPixel(x, y)
    sameList({ pixel.r, pixel.g, pixel.b }, { r, g, b })
end

local rect = { { x = 8, y = 5, w = 16, h = 20 } }
local blue = { 201, 224, 250 }

test("opacity changes paper color, preserves black text and respects box boundaries", function()
    local bb = buffer(0, true)
    bb:setPixel(15, 14, color(0, 0, 0))
    equal(Dialogue.paint(bb, rect, 3, 4, blue, 70), true)
    equal(bb.path[1], "multiply")
    checkPixel(bb, 15, 15, 217, 233, 251)
    checkPixel(bb, 15, 14, 0, 0, 0)
    checkPixel(bb, 10, 15, 255, 255, 255)
    checkPixel(bb, 11, 10, 255, 255, 255)
    checkPixel(bb, 15, 9, 255, 255, 255)
    local zero, full = buffer(0, true), buffer(0, true)
    Dialogue.paint(zero, rect, 0, 0, blue, 0)
    Dialogue.paint(full, rect, 0, 0, blue, 100)
    checkPixel(zero, 15, 15, 255, 255, 255)
    checkPixel(full, 15, 15, 201, 224, 250)
end)

test("grayscale output, neutral presets and empty geometry report no color", function()
    local bb = buffer(0, false)
    equal(Dialogue.paint(bb, {}, 0, 0, blue, 70), false)
    equal(#bb.path, 0)
    equal(Dialogue.paint(bb, rect, 0, 0, blue, 70), false)
    checkPixel(bb, 15, 15, 230, 230, 230)
    local rgb = buffer(0, true)
    equal(Dialogue.paint(rgb, rect, 0, 0, { 187, 187, 187 }, 100), false)
    checkPixel(rgb, 15, 15, 187, 187, 187)
    screen.color = false
    local painted = Dialogue.paint(buffer(0, true), rect, 0, 0, blue, 100)
    screen.color = true
    equal(painted, false)
end)

test("software inversion tints the night background and preserves bright text", function()
    local bb = buffer(1, true)
    bb:setPixel(15, 14, color(0, 0, 0))
    screen.night_mode = true
    local painted = Dialogue.paint(bb, rect, 0, 0, blue, 70)
    screen.night_mode = false
    equal(painted, true)
    equal(bb.path[1], "pixel")
    checkPixel(bb, 15, 15, 229, 224, 218) -- inverted by the display
    checkPixel(bb, 15, 14, 0, 0, 0)
end)

test("Android night mode uses the native multiply path", function()
    local getenv = os.getenv
    os.getenv = function(key)
        if key == "IS_ANDROID" then return "1" end
        return getenv(key)
    end
    local bb = buffer(1, true)
    screen.night_mode = true
    local ok, painted = pcall(Dialogue.paint, bb, rect, 0, 0, blue, 70)
    screen.night_mode = false
    os.getenv = getenv
    assert(ok, painted)
    equal(painted, true)
    equal(bb.path[1], "multiply")
    checkPixel(bb, 15, 15, 229, 224, 218)
end)

local function instance(saved, provider, rolling)
    local document = {
        provider = provider or "crengine", been_rendered = true,
        page = 1, pos = 0, pages = 1, layout = 100,
    }
    function document:getCurrentPage(internal) equal(internal, true); return self.page end
    function document:getCurrentPos() return self.pos end
    function document:getVisiblePageCount() return self.pages end
    function document:getDocumentRenderingHash(extended) equal(extended, true); return self.layout end
    local settings = { saved = saved, flushes = 0 }
    function settings:readSetting(key) equal(key, "dialoghighlight"); return self.saved end
    function settings:saveSetting(key, value) equal(key, "dialoghighlight"); self.saved = value end
    function settings:flush() self.flushes = self.flushes + 1 end
    G_reader_settings = settings
    local calls = {}
    local view = { visible_area = { w = 720, h = 960 }, state = { offset = { x = 2, y = 4 } },
        view_mode = "page", annotation_color = false }
    local function drawSaved(view_arg, bb, x, y)
        calls[#calls + 1] = { bb, x, y }
        equal(view_arg, view)
        return view.annotation_color
    end
    view.drawSavedHighlight = drawSaved
    local menu = {}
    function menu:registerToMainMenu(plugin) self.plugin = plugin end
    local plugin = setmetatable({ ui = { menu = menu, document = document, view = view,
        rolling = rolling ~= false } }, { __index = Plugin })
    plugin:init()
    equal(menu.plugin, plugin)
    local items = {}
    plugin:addToMainMenu(items)
    equal(items.dialoghighlight.sorting_hint, "more_tools")
    return plugin, items.dialoghighlight.sub_item_table, settings, calls, drawSaved
end

test("missing or invalid settings use defaults and saved values are restored", function()
    local p = instance("invalid")
    equal(p.settings.enabled, true)
    equal(p.settings.color, "blue")
    equal(p.settings.opacity, 70)
    p = instance{ enabled = false, color = "mint", opacity = "39.6" }
    equal(p.settings.enabled, false)
    equal(p.settings.color, "mint")
    equal(p.settings.opacity, 40)
    p = instance{ color = "unknown", opacity = 500 }
    equal(p.settings.color, "blue")
    equal(p.settings.opacity, 100)
    equal(instance({ opacity = -3 }).settings.opacity, 0)
    equal(instance({ opacity = "bad" }).settings.opacity, 70)
end)

test("toggle and all nine radio choices persist and schedule a repaint", function()
    local p, items, settings = instance()
    local toggle, colors = items[1], items[2]
    equal(toggle.checked_func(), true)
    toggle.callback()
    equal(toggle.checked_func(), false)
    sameList(UI.dirty, { "all", "partial" })
    local ids = { "blue", "mint", "lilac", "rose", "peach", "lemon", "silver", "grey", "slate" }
    equal(#colors.sub_item_table, #ids)
    for i, choice in ipairs(colors.sub_item_table) do
        equal(choice.radio, true)
        choice.callback()
        equal(p.settings.color, ids[i])
        equal(colors.text_func(), "Color: " .. choice.text)
        for j, other in ipairs(colors.sub_item_table) do equal(other.checked_func(), i == j) end
    end
    equal(settings.flushes, 10)
    local restored = instance(settings.saved)
    equal(restored.settings.color, "slate")
    equal(restored.settings.enabled, false)
end)

test("opacity controls save values and refresh visible labels", function()
    local p, items, settings = instance()
    local updates = 0
    local item = items[3]
    equal(item.text_func(), "Opacity: 70%")
    equal(item.keep_menu_open, true)
    item.callback{ updateItems = function() updates = updates + 1 end }
    local spin = UI.shown
    sameList({ spin.value_min, spin.value_max, spin.value_step, spin.value }, { 0, 100, 5, 70 })
    spin.value = 0
    spin.callback(spin)
    equal(item.text_func(), "Opacity: 0%")
    equal(settings.saved.opacity, 0)
    equal(updates, 1)
    p:showOpacityMenu()
    equal(UI.shown.value, 0)
    UI.shown.value = 100
    UI.shown.callback(UI.shown)
    equal(settings.saved.opacity, 100)
    equal(updates, 1)
end)

test("experimental toggle saves and switches between pastel speaker colors and the fallback", function()
    local p, items, settings = instance{ color = "slate" }
    local option = items[4]
    equal(option.text, "Speaker Distinction (Experimental)")
    equal(option.checked_func(), false)
    option.callback()
    equal(option.checked_func(), true)
    equal(settings.saved.speaker_distinction, true)
    equal(items[2].text_func(), "Fallback color: Dark grey")
    equal(instance(settings.saved).settings.speaker_distinction, true)

    local old_boxes = Dialogue.getBoxes
    local scans = {}
    local history = { names = { theo = 2 }, quotes = {} }
    Dialogue.getBoxes = function(_, page, _, enabled, previous)
        scans[#scans + 1] = { page = page, enabled = enabled, previous = previous }
        return {
            { x = 8, y = 5, w = 16, h = 20 }, { x = 32, y = 5, w = 16, h = 20 },
            speaker_colors = { 2 },
        }, enabled and history or nil
    end
    local ok, failure = xpcall(function()
        local bb = buffer(0, true)
        equal(p:drawDialogue(bb, 0, 0), true)
        checkPixel(bb, 15, 15, 213, 240, 227)
        checkPixel(bb, 40, 15, 178, 178, 178)
        p:drawDialogue(buffer(0, true), 0, 0)
        equal(#scans, 1)
        p.ui.document.page = 2
        p:drawDialogue(buffer(0, true), 0, 0)
        equal(scans[2].previous, history)
        p.ui.document.page = 40
        p:drawDialogue(buffer(0, true), 0, 0)
        equal(scans[3].previous, nil)
        option.callback()
        bb = buffer(0, true)
        equal(p:drawDialogue(bb, 0, 0), false)
        equal(scans[4].enabled, false)
        checkPixel(bb, 15, 15, 178, 178, 178)
        equal(items[2].text_func(), "Color: Dark grey")
    end, debug.traceback)
    Dialogue.getBoxes = old_boxes
    assert(ok, failure)
end)

test("non-CREngine books keep the original draw routine", function()
    local p, _, _, _, original = instance(nil, "mupdf", false)
    equal(p.ui.view.drawSavedHighlight, original)
    p, _, _, _, original = instance(nil, "other", true)
    equal(p.ui.view.drawSavedHighlight, original)
end)

test("reader skips inactive states, invalidates geometry on reflow and keeps saved highlights", function()
    local old_boxes = Dialogue.getBoxes
    local scans = 0
    Dialogue.getBoxes = function(_, page, pages)
        equal(type(page), "number")
        equal(type(pages), "number")
        scans = scans + 1
        return rect
    end
    local ok, failure = xpcall(function()
        local p, _, _, calls = instance()
        local view, doc = p.ui.view, p.ui.document
        p.settings.enabled = false
        view.annotation_color = true
        equal(view:drawSavedHighlight(buffer(0, true), 0, 0), true)
        p.settings.enabled, p.settings.opacity = true, 0
        equal(p:drawDialogue(buffer(0, true), 0, 0), nil)
        p.settings.opacity, doc.been_rendered = 70, false
        equal(p:drawDialogue(buffer(0, true), 0, 0), nil)
        equal(scans, 0)
        doc.been_rendered, view.annotation_color = true, false
        local bb = buffer(0, true)
        equal(view:drawSavedHighlight(bb, 3, 5), true)
        sameList(calls[2], { bb, 3, 5 })
        checkPixel(bb, 13, 23, 217, 233, 251)
        checkPixel(bb, 12, 23, 255, 255, 255)
        p:drawDialogue(buffer(0, true), 0, 0)
        equal(scans, 1)
        local changes = { { doc, "page", 2 }, { doc, "pos", 30 }, { doc, "pages", 2 }, { doc, "layout", 101 },
            { view, "view_mode", "scroll" }, { view.visible_area, "w", 600 }, { view.visible_area, "h", 900 } }
        for i, change in ipairs(changes) do
            change[1][change[2]] = change[3]
            p:drawDialogue(buffer(0, true), 0, 0)
            equal(scans, i + 1)
        end
    end, debug.traceback)
    Dialogue.getBoxes = old_boxes
    assert(ok, failure)
end)

local function indexed(lines)
    local nodes, pages = {}, {}
    for i, line in ipairs(lines) do
        nodes[i] = textNode(i, line)
        pages[i] = nodes[i].path .. ".0"
    end
    local doc = book(nodes, pages)
    return Dialogue.scanBook(doc, function() end), doc
end

test("inverted speech tags recover a known speaker before a delivery phrase", function()
    local graph = indexed{
        "“Here,” Mira Vale said.", "“Yes,” Mira Vale asked.",
        "“Wait,” said Mira Vale very quietly.",
        "“Go,” said Mira Vale as Jon called from the stairs.",
    }
    equal(graph.ranges[3].speaker, "mira vale")
    equal(graph.ranges[4].speaker, "mira vale")
end)

test("speech introductions preserve the subject through an intervening clause", function()
    local graph = indexed{
        "“Here,” Ana said.", "“Yes,” Ana asked.",
        "Ana, who held the map, said: “Wait.”",
        "When the rain stopped Ana said: “Now.”",
        "Ana put down the cup and said: “Ready?”",
    }
    for i = 3, 5 do equal(graph.ranges[i].speaker, "ana") end
end)

test("recovered tags reject listeners, uncorroborated names and action subjects that change", function()
    local graph = indexed{
        "“Here,” Ana said.", "“Yes,” Ana asked.",
        "“Ana, wait,” said Ana very quietly.",
        "“Wait,” said Zoey very quietly.",
        "Ana waited while the cook moved and said: “Now.”",
    }
    for i = 3, 5 do equal(graph.ranges[i].speaker, nil) end
end)

test("a tagged question can identify the speaker of an untagged reply", function()
    local graph = indexed{
        "“Hello,” Ana said.", "“Hello,” Max said.", "“Again,” Ana said.", "“Again,” Max said.",
        "***", "“Are you staying, Ana?” Max asked.", "“Until dawn.”",
    }
    equal(graph.ranges[6].speaker, "ana")
end)

test("an explicit address corroborates a matching pronoun in the next turn", function()
    local graph = indexed{
        "Ana nodded. She smiled.", "Ana paused. She looked around.",
        "Max stepped back. He shrugged.", "Max turned. He sighed.",
        "“Hello,” Ana said.", "“Hello,” Max said.", "“Again,” Ana said.", "“Again,” Max said.",
        "***", "“You look unwell, Ana.” Max said.", "“It's the heat,” she said faintly.",
    }
    equal(graph.ranges[6].speaker, "ana")
end)

test("a different pronoun or scene boundary blocks attribution from direct address", function()
    for _, target in ipairs({"“Until dawn,” he said.", "***"}) do
        local lines = {
            "Ana nodded. She smiled.", "Ana paused. She looked around.",
            "“Hello,” Ana said.", "“Hello,” Max said.", "“Again,” Ana said.", "“Again,” Max said.",
            "***", "“Are you staying, Ana?” Max asked.", target,
        }
        if target == "***" then lines[#lines + 1] = "“Until dawn.”" end
        local graph = indexed(lines)
        equal(graph.ranges[6].speaker, nil)
    end
end)

test("a long exchange uses the same two speakers across sparse tags", function()
    local lines = {
        "“Have you opened the box?” Ana asked.",
        "“Yes.”", "“What's inside?”", "“A map,” Max said. “It's folded.”",
        "“Can you read it?”", "“Some of it.”", "“What does it say?”",
        "“To turn back.”", "“Does it say why?”", "“No.”",
        "“Let's take another look,” Ana said.",
    }
    local graph = indexed(lines)
    equal(graph.ranges[2].speaker, "max")
    equal(graph.ranges[3].speaker, "ana")
end)

test("long exchanges stop at a scene break or an explicitly tagged third speaker", function()
    for _, interruption in ipairs({"***", "“Hold on,” Mira said."}) do
        local graph = indexed{
            "“Have you opened the box?” Ana asked.",
            "“Yes.”", "“What's inside?”", interruption,
            "“A map,” Max said.", "“Can you read it?”", "“Some of it.”",
            "“What does it say?”", "“To turn back.”", "“Does it say why?”",
            "“No.”", "“Let's take another look,” Ana said.",
        }
        equal(graph.ranges[2].speaker, nil)
    end
end)

test("indexed pages skip offscreen boxes and keep layout out of the book", function()
    local graph, doc = indexed{"“One,” Ana said.", "“Two,” Max said.", "“Three,” Ana said."}
    local original = doc.getScreenBoxesFromPositions
    function doc:getScreenBoxesFromPositions(first, ...)
        if first ~= graph.ranges[2][1] then return {} end
        return original(self, first, ...)
    end
    local boxes = Dialogue.getBoxes(doc, 2, 1, true, nil, graph)
    equal(#boxes, 1)
    equal(boxes.speaker_colors[1], graph.colors.max)
    for _, entry in ipairs(graph.ranges) do
        equal(entry.first_box, nil)
        equal(entry.last_box, nil)
    end
end)

test("book scan reaches late dialogue and survives repagination", function()
    local lines = {"“Here,” Ana said."}
    for i = 2, 4100 do lines[i] = "Only prose." end
    lines[4101] = "“Again,” Ana said."
    local graph, doc = indexed(lines)
    equal(#graph.ranges, 2)
    local first = graph.ranges[1][1]
    local last = graph.ranges[2][1]
    doc.getTextFromXPointer = function() error("unexpected rescan") end
    function doc._document:getPageXPointer(i)
        if i == 1 then return first end
        if i == 2 then return "/body/p[2000]/text().0" end
        if i == 3 then return last end
        return ""
    end
    local boxes, history = Dialogue.getBoxes(doc, 3, 1, true, nil, graph)
    equal(#boxes, 1)
    equal(history.quotes[last],"ana")
    equal(boxes.speaker_colors[1], graph.colors.ana)
end)

-- Train the profiles away from the exchange under test. The two names
-- recur together, and neither the order nor the text of a book is needed.
local function conversation(lines)
    local training = {
        "Nell raised her hand.", "Nell folded her arms.",
        "Max raised his hand.", "Max folded his arms.",
        "Ada raised her hand.", "Ada folded her arms.",
    }
    for _ = 1, 4 do
        training[#training + 1] = "“Where?” Nell asked."
        training[#training + 1] = "“Here,” Max said."
        training[#training + 1] = "“Good,” Ada said."
    end
    training[#training + 1] = "***"
    for _, line in ipairs(lines) do training[#training + 1] = line end
    local graph = indexed(training)
    local names = {}
    for i = 13, #graph.ranges do names[i - 12] = graph.ranges[i].speaker or false end
    return names
end

for _, case in ipairs({
    {"following pair establishes opening turn",
        {"“Ready?”", "“Almost,” Max replied.", "“Hurry,” Nell said."}, {"nell","max","nell"}},
    {"future turn cannot cross prose",
        {"“Ready?”", "The sun rose.", "“Almost,” Max replied.", "“Hurry,” Nell said."}, {false,"max","nell"}},
    {"direct address excludes that speaker",
        {"“Nell, ready?”", "“Almost,” Max replied.", "“Hurry,” Nell said."}, {false,"max","nell"}},
    {"matching nearby narrator subject",
        {"Nell opened the door.", "“Ready?” she whispered. “Let's leave.”"}, {"nell","nell"}},
    {"competing nearby subjects",
        {"Nell opened the door.", "“Ready?” she asked.", "Ada came inside."}, {false}},
    {"pronouns cannot cross a separator",
        {"Nell walked home.", "***", "“Who?” she asked."}, {false}},
    {"recurring actor with an unusual verb",
        {"Max polished the window. “Look!”"}, {"max"}},
    {"action with a subject change",
        {"Max sat down but Ada jumped. “Look!”"}, {false}},
    {"delivery aside within a paragraph",
        {"“Here,” Nell said, with a grin. “Catch!”"}, {"nell","nell"}},
    {"quoted term after action stays unresolved",
        {"Max polished the window. “Dusk”"}, {false}},
    {"recipient is not the narrator",
        {"“Here,” Max told Nell. She opened the box. “Look!”"}, {"max",false}},
}) do
    test("book context: " .. case[1], function()
        local names = conversation(case[2])
        equal(#names, #case[3])
        for i, expected in ipairs(case[3]) do equal(names[i], expected) end
    end)
end

local function firstPerson(lines)
    local story = {"“Stop,” I say.", "“Where?” I ask.", "“Here,” I say.", "“Now,” I say.", "“Yes,” I say."}
    for _, line in ipairs(lines) do story[#story+1] = line end
    return indexed(story).ranges
end

test("a first-person speaker can break a line with a gesture", function()
    local r = firstPerson{"“Enough.” I squint at the light. “Turn it off.”"}
    equal(r[6].speaker, "@narrator")
    equal(r[7].speaker, "@narrator")
end)

test("first-person exchanges use repeated independent pronoun cues", function()
    local r = firstPerson{
        "“Fine,” Ana says.", "“Maybe,” Ana says.", "Ana adjusts her scarf.", "Ana checks her watch.",
        "“Wait.” Her voice drops. “Look up.”", "“Quick!” She squints.",
    }
    equal(r[8].speaker, "ana")
    equal(r[9].speaker, "ana")
    equal(r[10].speaker, "ana")
end)

test("equally plausible speakers and direct addresses remain unresolved", function()
    local r = firstPerson{
        "“Fine,” Ana says.", "Ana adjusts her scarf.", "Ana checks her watch.",
        "“Ana, wait!” She squints.", "“Hi,” Bea says.", "Bea checks her watch.", "Bea adjusts her scarf.",
        "“Quick!” She squints.",
    }
    equal(r[7].speaker, nil)
    equal(r[9].speaker, nil)
end)

test("pronoun evidence cannot reach through a scene break", function()
    local r = firstPerson{
        "“Fine,” Ana says.", "Ana adjusts her scarf.", "Ana checks her watch.", "***",
        "I look around.", "I stand.", "I step forward.", "“Quick!” She squints.",
    }
    equal(r[7].speaker, nil)
end)

test("a recurring capitalized title survives gaps between exchanges", function()
    local r = firstPerson{
        "“Leave,” the Regent says.", "Rain falls.", "“Now,” the Regent says.",
        "Silence falls.", "“Go,” the Regent says.", "“Really?” The Regent squints.",
    }
    equal(r[6].speaker, "the regent")
    equal(r[9].speaker, "the regent")
end)

test("a named action joins two parts of the same turn", function()
    local r = firstPerson{
        "“Fine,” Ana says.", "“Maybe,” Ana says.", "“Wait.” Ana squints. “Look up.”",
    }
    equal(r[8].speaker, "ana")
    equal(r[9].speaker, "ana")
end)

test("first-person exchanges recover replies without changing the narrator", function()
    local r = firstPerson{
        "“Ready?” Ana asks.", "“Wait,” I say.", "“Now?” Ana asks.", "“Yes.”",
        "“Good,” Ana says.", "“Go,” I say.", "“Fine,” Ana says.",
    }
    equal(r[9].speaker, "@narrator")
end)

test("a recurring actor can interrupt a line with an unfamiliar action", function()
    local names = conversation{"“Not yet.” Nell adjusts the dial. “Now!”"}
    sameList(names, {"nell", "nell"})
end)

test("titles in a cast get local identities without merging unrelated guards", function()
    local names = conversation{
        "“Go,” Nell said.", "“Wait,” the guard said.", "The moon rose.", "“Stop,” the guard said.",
    }
    equal(names[2], "the guard#14")
    equal(names[3], "the guard#15")
end)

test("a colon can follow a delayed speech tag", function()
    local names = conversation{"After a pause, Nell, said: ‘Wait.’"}
    equal(names[1], "nell")
end)

test("a listener cannot claim a first-person exchange", function()
    local r = firstPerson{
        "“Go,” Ana says.", "“Why?” I ask.", "“Ana, stop!”", "“Sure,” I say.",
        "“Now?” Ana asks.", "“Soon,” Ana says.", "“Wait,” Ana says.",
    }
    assert(r[8].speaker ~= "ana")
end)

test("a narrator can introduce herself and a new chapter can change viewpoint", function()
    local graph = indexed{
        "My name is Ana.", "I open the door.", "I watch the street.", "I stand. “Ready?”",
        "“Yes,” I say.", "Chapter 2", "My name is Kai.", "“Go,” I say.",
        "Chapter 3", "“Where?” I ask.",
    }
    equal(graph.ranges[1].speaker, "ana")
    equal(graph.ranges[2].speaker, "ana")
    equal(graph.ranges[3].speaker, "kai")
    equal(graph.ranges[4].speaker, "@narrator")
end)

test("conflicting self introductions do not overwrite the narrator", function()
    local graph = indexed{"My name is Ana.", "My name is Kai.", "“Go,” I say."}
    equal(graph.ranges[1].speaker, "@narrator")
end)

test("scene aliases use a named apposition and stop at a scene break", function()
    local graph = indexed{
        "“Hello,” Ana said.", "Ana, the captain, arrived.", "“Go,” the captain said.",
        "***", "“Again,” the captain said.",
    }
    equal(graph.ranges[2].speaker, "ana")
    equal(graph.ranges[3].speaker, nil)
end)

test("family relationships need an owner with a confirmed cue", function()
    local graph = indexed{
        "Max raised his hand.", "Max folded his arms.", "“Come,” Max said.",
        "Max’s sister, Ana, came in.", "“Here,” his sister said.",
        "Max's sister, Jo, arrived.", "“Wait,” his sister said.",
    }
    equal(graph.ranges[2].speaker, nil)
    equal(graph.ranges[3].speaker, nil)
    local named = indexed{
        "Max raised his hand.", "Max folded his arms.", "“Here,” Max said.",
        "Max’s sister, Ana, arrived.", "“Yes,” his sister said.",
    }
    equal(named.ranges[2].speaker, "ana")
end)

test("extra pronoun evidence applies only inside the active scene", function()
    local lines = {
        "“Aye,” Ana said.", "“Hi,” Ana said.", "“Hey,” Ana said.", "“Go,” Ana said.",
        "Ana nodded. She laughed.", "Ana turned. She paused.", "***",
        "Ana entered.", "“Why?” she asked.", "***", "“What?” she asked.",
    }
    local graph = indexed(lines)
    equal(graph.nodes.ana.cue, "she")
    equal(graph.ranges[5].speaker, "ana")
    equal(graph.ranges[6].speaker, nil)
    lines[8] = "Ana left."
    local gone = indexed(lines)
    equal(gone.ranges[5].speaker, nil)
end)

test("a sequence can resolve an exchange from anchors on both ends", function()
    local names = conversation{"“One,” Nell said.", "“Two.”", "“Three.”", "“Four,” Max said."}
    sameList(names, {"nell","max","nell","max"})
end)

test("a single first-person action does not establish viewpoint", function()
    local graph = indexed{"I open a window. “Fine.”"}
    equal(graph.ranges[1].speaker, nil)
end)

test("a scene cannot carry a speaker through a chapter heading", function()
    local names = conversation{"Nell walked home.", "Chapter 3", "“Who?” she asked."}
    equal(names[1], false)
end)

test("an actor who moves to speak stays in the scene", function()
    local names = conversation{"Nell left the table and came closer.", "“Ready?” she asked."}
    equal(names[1], "nell")
end)

test("departures stop a previous subject from claiming a reply", function()
    local names = conversation{"Nell sat down.", "Nell left.", "“Wait,” she said."}
    equal(names[1], false)
end)

test("an unresolved third voice does not become an alternating guess", function()
    local names = conversation{"“Go,” Nell said.", "“Where?” they asked.", "“Up,” Max said."}
    equal(names[2], false)
end)

test("a pronoun recovered in the scene can carry a split line", function()
    local names = conversation{"Nell arrived.", "“Why,” she asked, “today?”"}
    sameList(names, {"nell","nell"})
end)

test("a named viewpoint cannot leak out of quoted prose", function()
    local graph = indexed{"“My name is Max,” Ana said.", "“What's yours?” I ask."}
    equal(graph.ranges[2].speaker, "@narrator")
end)

test("lookahead uses repeated partners but stops at a gap or third voice", function()
    for _, ending in ipairs({"pair", "crowd", "gap", "same"}) do
        local lines = {
            "Nell raises her hand.", "Nell folds her arms.",
            "Max raises his hand.", "Max folds his arms.",
            "“One,” Nell said.", "“Two,” Max said.", "Later.",
            "“Three,” Nell said.", "“Four,” Max said.", "Later.",
            "“Hello,” Nell says.", "“When?” he asks.",
        }
        if ending == "gap" then lines[#lines + 1] = "A week passes." end
        lines[#lines + 1] = ending == "same" and "“Soon,” Nell says." or "“Now,” Max says."
        if ending == "crowd" then lines[#lines + 1] = "“Who?” Jo asks." end
        local graph = indexed(lines)
        equal(graph.ranges[6].speaker, ending == "pair" and "max" or nil)
    end
end)

test("graph learns from distant narration and repeated conversations", function()
    local graph, doc = indexed{
        "Nell raised her hand.", "Nell folded her arms.", "Max raised his hand.", "Max folded his arms.",
        "“Hi,” Nell said.", "“Hey,” Max said.", "Later that day.", "“Back?” Nell asked.",
        "“Yes,” Max said.", "“Why?” she asked. “When?”", "“Tomorrow,” he said.",
    }
    equal(graph.edges, 1)
    equal(graph.nodes.nell.neighbors[graph.nodes.max], 2)
    equal(graph.ranges[5].speaker,"nell")
    equal(graph.ranges[6].speaker,"nell")
    equal(graph.ranges[7].speaker,"max")
    equal(graph.assigned, 7)
    doc.getTextFromXPointer = function() error("indexed render re-read text") end
    local boxes = Dialogue.getBoxes(doc, 10, 1, true, nil, graph)
    equal(boxes.speaker_colors[2], graph.colors.nell)
    equal(boxes.speaker_colors[3], graph.colors.nell)
    equal(boxes.speaker_colors[4], graph.colors.max)
    local earlier = Dialogue.getBoxes(doc, 5, 1, true, nil, graph)
    equal(earlier.speaker_colors[1], graph.colors.nell)
end)

test("graph does not resolve weak or shared pronoun evidence", function()
    for _, line in ipairs({"Nell folded his arms.", "Nell folded her arms.", "No clue."}) do
        local graph = indexed{"Nell raised her hand.", line,"Max raised her hand.","Max folded her arms.",
            "“Hi,” Nell said.", "“Hey,” Max said.", "Later.", "“Hi,” Nell said.", "“Hey,” Max said.",
            "“Why?” she asked."}
        equal(graph.ranges[5].speaker, nil)
    end
end)

test("unique aliases span scenes while shared surnames stay separate", function()
    local graph = indexed{"“Hi,” Jo Vale said.","Later.","“Hello,” Jo said.","Then.",
        "“Hey,” Max Vale said.","Again.","“Bye,” Vale said."}
    equal(graph.ranges[2].speaker,"jo vale")
    equal(graph.ranges[4].speaker,"vale")
end)

test("palette separates six voices and reuses colors deterministically", function()
    local lines = {}
    for _, name in ipairs({"Amy","Bo","Cal","Dee","Eli","Flo","Amy"}) do
        lines[#lines + 1] = "“Hi,” "..name.." said."
    end
    local graph = indexed(lines)
    local again = indexed(lines)
    for name, slot in pairs(graph.colors) do
        assert(slot >= 1 and slot <= 6)
        equal(slot, again.colors[name])
    end
    local boxes, visible = {}, {}
    for i, r in ipairs(graph.ranges) do
        visible[i] = {r[1], speaker = r.speaker, first_box = i, last_box = i}
    end
    local history = Speakers.colorize(visible, boxes, nil, nil, graph.colors)
    equal(boxes.speaker_colors[1], boxes.speaker_colors[7])
    equal(history.names.amy, graph.colors.amy)
    local used = {}
    for i = 1, 6 do
        local slot = boxes.speaker_colors[i]
        assert(slot and not used[slot])
        used[slot] = true
    end
    visible[8] = {"extra", speaker = "gina", first_box = 8, last_box = 8}
    graph.colors.gina = 6
    Speakers.colorize(visible, boxes, nil, nil, graph.colors)
    equal(boxes.speaker_colors[8], 6)
    local pair = {visible[1], visible[2]}
    local h = Speakers.colorize(pair, {}, nil, nil, {amy = 1, bo = 1})
    assert(h.names.amy ~= h.names.bo)
    local continued = Speakers.colorize(pair, {}, {names = {bo = 1}}, nil, {amy = 1, bo = 1})
    equal(continued.names.bo, 1)
    equal(continued.names.amy, 2)
end)

test("an extended exchange needs a confirming named turn", function()
    for _, last in ipairs({"Max","Nell"}) do
        local graph = indexed{
            "“Hi,” Nell said. She smiled.", "“Hey,” Max said.", "“Here,” Nell said.", "“Now,” Max said.",
            "“One.”","“Two.”","“Three.”","“Four.”","“Five.”","“Done,” "..last.." said.",
        }
        equal(graph.nodes.nell.she, 1)
        equal(graph.ranges[9].speaker, last == "Max" and "nell" or nil)
    end
end)

test("draw schedules a book scan that yields and replaces the local cache", function()
    local p = instance{speaker_distinction = true}
    local nodes = {}
    for i = 1, 75 do nodes[i] = textNode(i,"The room was empty.") end
    local doc = book(nodes, {nodes[1].path..".0"})
    for k, v in pairs(doc) do p.ui.document[k] = v end
    local queued
    function UI:scheduleIn(_, fn) queued = fn end
    p:drawDialogue(buffer(0, true), 0, 0)
    assert(p.scan and p.cache and queued)
    local clock, t = os.clock, 0
    os.clock = function() t = t + 1; return t end
    queued()
    os.clock = clock
    assert(p.scan and not p.graph)
    while p.scan do queued() end
    assert(p.graph and not p.cache)
    p:drawDialogue(buffer(0, true), 0, 0)
    assert(p.cache and not p.scan)
end)

test("empty index, scan cancellation, failure fallback and successful retry", function()
    local empty, doc = indexed{"Only prose."}
    equal(#empty.ranges, 0)
    local p = instance()
    local queued
    function UI:scheduleIn(_, fn) queued = fn end
    p.ui.document = doc
    p:startScan()
    p:onCloseDocument()
    queued()
    equal(p.graph, nil)
    local original = Dialogue.scanBook
    Dialogue.scanBook = function() coroutine.yield(); return empty end
    p:startScan()
    queued()
    assert(p.scan)
    queued()
    equal(p.graph, empty)
    package.loaded.logger = {warn = function() end}
    Dialogue.scanBook = function() error("bad pointer") end
    p:onCloseDocument()
    p:startScan()
    queued()
    equal(p.scan_failed, true)
    Dialogue.scanBook = original
    p:onCloseDocument()
    p:startScan()
    queued()
    assert(p.graph)
end)

local failures = 0
for _, case in ipairs(tests) do
    local ok, err = xpcall(case.run, debug.traceback)
    if ok then
        print("PASS " .. case.name)
    else
        failures = failures + 1
        io.stderr:write("FAIL " .. case.name .. "\n" .. err .. "\n")
    end
end

coverage.shutdown()
coverage.run_report(coverage.configuration)
local report = assert(io.open(report_path, "r"))
local summary = false
for line in report:lines() do
    if line == "Summary" then summary = true end
    if summary then
        print(line)
        -- Reject missing production files and apply the gate to each one.
        local file, hit, missed = line:match("^(.-)%s+(%d+)%s+(%d+)%s+[%d%.]+%%$")
        if file and expected[file] then
            expected[file] = nil
            hit, missed = tonumber(hit), tonumber(missed)
            if hit + missed == 0 or hit * 100 < (hit + missed) * 80 then
                failures = failures + 1
                io.stderr:write("Coverage below 80%: " .. file .. "\n")
            end
        end
    end
end
report:close()
for file in pairs(expected) do
    failures = failures + 1
    io.stderr:write("No coverage reported for " .. file .. "\n")
end
print(("%d tests, %d failures (including coverage checks)"):format(#tests, failures))
os.exit(failures == 0 and 0 or 1)
