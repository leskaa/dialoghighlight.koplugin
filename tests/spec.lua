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
        equal(#pointers, #case[3])
        for i, name in ipairs(case[3]) do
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

test("five pastel slots preserve recurring speakers before assigning new ones", function()
    local function range(quote, name, box)
        return { quote, speaker = name, paragraph = box, first_box = box, last_box = box }
    end
    local previous = Speakers.colorize({ range("a", "mara", 1), range("b", "theo", 2) }, {})
    local boxes = {}
    local turns = { range("c", "new", 1), range("b", nil, 2), range("d", "mara", 3),
        range("e", "fourth", 4), range("f", "fifth", 5), range("g", "sixth", 6), range("h", nil, 7) }
    Speakers.infer(turns, previous)
    local history = Speakers.colorize(turns, boxes, previous)
    sameList(boxes.speaker_colors, { 3, 2, 1, 4, 5, 1 })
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

test("toggle and all eight radio choices persist and schedule a repaint", function()
    local p, items, settings = instance()
    local toggle, colors = items[1], items[2]
    equal(toggle.checked_func(), true)
    toggle.callback()
    equal(toggle.checked_func(), false)
    sameList(UI.dirty, { "all", "partial" })
    local ids = { "blue", "mint", "lilac", "rose", "peach", "silver", "grey", "slate" }
    equal(#colors.sub_item_table, #ids)
    for i, choice in ipairs(colors.sub_item_table) do
        equal(choice.radio, true)
        choice.callback()
        equal(p.settings.color, ids[i])
        equal(colors.text_func(), "Color: " .. choice.text)
        for j, other in ipairs(colors.sub_item_table) do equal(other.checked_func(), i == j) end
    end
    equal(settings.flushes, 9)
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
