local Scenes = require("dialoghighlight_scenes")
local Blitbuffer = require("ffi/blitbuffer")
local Speakers = require("dialoghighlight_speakers")
local Graph = require("dialoghighlight_graph")
local Screen = require("device").screen

local Dialogue = {}

local closing_quote = {
    ["“"] = "”", ["‘"] = "’", ['"'] = '"', ["'"] = "'",
    ["«"] = "»", ["‹"] = "›", ["„"] = "“", ["‚"] = "‘",
    ["「"] = "」", ["『"] = "』",
}
local single_quote = { ["'"] = true, ["‘"] = true, ["’"] = true }

local block_tags = {
    p = true, div = true, li = true, blockquote = true, section = true,
    h1 = true, h2 = true, h3 = true, h4 = true, h5 = true, h6 = true,
    td = true, th = true, pre = true, subtitle = true, v = true, title = true,
}

local function paragraphPath(path)
    local parent = path:match("^(.*)/[^/]+$") or path
    local block = parent
    while block ~= "" do
        local tag = block:match("/([^/]+)$"):gsub("%[%d+%]$", "")
        if block_tags[tag] then return block end
        block = block:match("^(.*)/[^/]+$") or ""
    end
    return parent
end

local function isWordChar(char)
    return char and (char:match("^[%w_]$") or
        (#char > 1 and not closing_quote[char] and
            not ("”’»›」』—–…\u{00a0}\u{202f}\u{3000}"):find(char, 1, true)))
end

local function pointerAt(paragraph, index, after)
    for _, node in ipairs(paragraph.nodes) do
        if index <= node.last then
            return node.path .. "." .. (index - node.first + (after and 1 or 0))
        end
    end
end

local function collectRanges(paragraph, ranges, distinguish_speakers, book)
    local chars = paragraph.chars
    local stack = {}

    local first = 1
    while chars[first] and (chars[first]:match("^%s$") or chars[first] == "\u{00a0}") do
        first = first + 1
    end
    local leader = chars[first]
    local completed = {}
    if leader == "—" or (leader == "–" and chars[first + 1] == " ") then
        completed[1] = { first = first, last = #chars }
    else
        for i = first, #chars do
            local char = chars[i]
            -- Only single quotes can be apostrophes. Avoid classifying two
            -- neighbors for every ordinary letter on the page.
            local single = single_quote[char]
            local previous_is_word = single and isWordChar(chars[i - 1])
            local next_is_word = single and isWordChar(chars[i + 1])
            local apostrophe = previous_is_word and next_is_word
            local open = stack[#stack]
            if open and char == open.close and not apostrophe
                and (not single_quote[char] or not next_is_word) then
                stack[#stack] = nil
                completed[#completed + 1] = { first = open.first, last = i }
            elseif closing_quote[char] and not apostrophe
                and (not single_quote[char] or (not previous_is_word and next_is_word)) then
                stack[#stack + 1] = { first = i, close = closing_quote[char] }
            end
        end
    end

    if #completed == 0 then return end
    -- Keep complete inner quotes if an outer opener was unmatched. Complete
    -- outer quotes absorb their inner quotes so those bands are painted once.
    if #completed > 1 then table.sort(completed, function(a, b) return a.first < b.first end) end
    local quotes, last = {}, 0
    for _, quote in ipairs(completed) do
        if quote.first > last and quote.last > quote.first + 1 then
            quotes[#quotes + 1] = quote
            last = quote.last
        end
    end
    local carried, carried_pronoun
    for i, quote in ipairs(quotes) do
        local range = { pointerAt(paragraph, quote.first), pointerAt(paragraph, quote.last, true) }
        if distinguish_speakers then
            local next_quote = quotes[i + 1]
            local left = quotes[i - 1] and quotes[i - 1].last + 1 or 1
            local right = next_quote and next_quote.first - 1 or #chars
            local before = table.concat(chars, "", math.max(left, quote.first - 96), quote.first - 1)
            local after = table.concat(chars, "", quote.last + 1, math.min(right, quote.last + 96))
            local split = chars[quote.last - 1] == ","
            local name, continuation, pronoun, next_pronoun = Speakers.attribute(before, after, next_quote ~= nil, split, book)
            range.speaker = name or carried
            range.pronoun = pronoun or carried_pronoun
            range.continued = carried_pronoun ~= nil and not name
            local complete_left = left >= quote.first - 96
            range.clean_start = quote.first == first
            local end_mark = chars[quote.last - 1]
            local standalone = i == 1 and right == #chars and right <= quote.last + 96
                and (end_mark == "." or end_mark == "!" or end_mark == "?") and after:match("^%s*$")
            Speakers.context(range, complete_left and before or "", after, standalone, i > 1, book)
            -- A colon or a comma after a finished line can introduce the
            -- next speaker instead of identifying the preceding one.
            if range.role and next_quote and after:match("[,:]%s*$") and not split then
                range.role = nil
            end
            if book then
                if not range.speaker and not range.pronoun and not range.role then
                    if after:match("^%s*$") and complete_left then
                        range.recovery_name = Speakers.introName(before)
                    elseif not (next_quote and after:match("[,:]%s*$") and not split) then
                        range.recovery_name = Speakers.invertedName(after) or Speakers.deliveryName(after)
                    end
                end
                range.lead = complete_left and before:match("^%s*([A-Z][%a'%-]+)%s+%l")
                range.blocked = i == 1 and (not complete_left or before:find("[.!?]%s+%u%l+%s+%l")
                    or before:find("%sbut%s") or before:find("%sand%s+%u") or before:find("%swho%s"))
                range.next_cue = before:match("[.]%s+(%u%l+)%s+%l")
                range.aside = before:match("^%s*[^.!?]+,%s*%l") and not before:find("[.!?]%s+%S")
                    and not before:find("hearing") and not before:find("listening")
                range.recipient = before:find("%sto%s") or before:find("%stold%s") or before:find("%stells%s")
                range.ends = after:match("^%s*$") ~= nil
                    and (end_mark == "!" or end_mark == "?" or end_mark == "." or end_mark == "…")
                range.later = i > 1
                range.join = i > 1 and complete_left and not before:find("[;:]")
                    and not before:find("%sbut%s") and not before:find("%sand%s+%u")
                Scenes.clues(range, before, after)
                range.question = end_mark == "?"
                if range.question or end_mark == "." or end_mark == "!" then
                    local ending = table.concat(chars, "", math.max(quote.first + 1, quote.last - 32), quote.last - 1)
                    range.trailing_address = ending:match(",%s*(%u[%a'%-]+)[.!?]$")
                end
                range.address = table.concat(chars, "", quote.first + 1, math.min(quote.last - 1, quote.first + 32)):match("^(%u%l+),")
            end
            range.paragraph = paragraph.index
            range.bare = #quotes == 1 and left >= quote.first - 96 and right <= quote.last + 96
                and before:match("^%s*$") and after:match("^%s*$")
            -- An interrupted address may be a third person joining in.
            if range.bare and (end_mark == "—" or end_mark == "–") then
                local fragment = table.concat(chars, "", math.max(quote.first + 1, quote.last - 48), quote.last - 2)
                if fragment:match(",%s*%u%l+$") then range.bare = false end
            end
            carried, carried_pronoun = continuation, next_pronoun
        end
        ranges[#ranges + 1] = range
    end
end

local function pagePointer(document, page)
    local pointer = document._document:getPageXPointer(page, true)
    return pointer ~= "" and pointer or nil
end

local function collect(document, start, limit, distinguish_speakers, tick, votes)
    local path = start:match("^(.*)%.%d+$")
    if path then
        -- A page may start midway through speech or an inline formatting tag.
        local paragraph = paragraphPath(path)
        start = path .. ".0"
        for _ = 1, 4096 do
            local previous = document:getPrevVisibleChar(start)
            local previous_path = previous and previous:match("^(.*)%.%d+$")
            if not previous_path or previous_path == path or paragraphPath(previous_path) ~= paragraph then break end
            path = previous_path
            start = path .. ".0"
        end
    end

    local ranges = {}
    local paragraph
    local paragraph_index = 0
    local pointer = start
    local leads, context = {}, {}
    local function finish()
        if not paragraph then return end
        if votes then
            local text = table.concat(paragraph.chars, "", 1, math.min(96, #paragraph.chars))
            Graph.narration(text, votes)
            Scenes.observe(text, context, paragraph.index, paragraph.path)
            if context[paragraph.index].boundary or context[paragraph.index].departing then
                leads[paragraph.index] = false
            else
                leads[paragraph.index] = text:match("^%s*([A-Z][%a'%-]+)%s+%l")
            end
        end
        collectRanges(paragraph, ranges, distinguish_speakers, votes ~= nil)
    end
    -- Walk visible text nodes only. The numeric suffix is a Unicode character offset.
    for _ = 1, tick and math.huge or 4096 do
        if tick then tick() end
        if not pointer or pointer == "" then break end
        local node_path = pointer:match("^(.*)%.%d+$")
        if node_path and node_path:match("/text%(") then
            local block = paragraphPath(node_path)
            if not paragraph or paragraph.path ~= block then
                finish()
                paragraph = nil
                if limit and (document:compareXPointers(limit, pointer) or 0) >= 0 then break end
                paragraph_index = paragraph_index + 1
                paragraph = { path = block, chars = {}, nodes = {}, index = paragraph_index }
            end
            local value = document:getTextFromXPointer(pointer) or ""
            local first = #paragraph.chars + 1
            local chars, offset = paragraph.chars, first
            for char in value:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
                chars[offset] = char
                offset = offset + 1
            end
            paragraph.nodes[#paragraph.nodes + 1] = {
                path = node_path,
                first = first,
                last = #paragraph.chars,
            }
            local following = document:getNextVisibleChar(node_path .. "." .. (#paragraph.chars - first + 1))
            if following == pointer then break end
            pointer = following
        else
            local following = document:getNextVisibleChar(pointer)
            if following == pointer then break end
            pointer = following
        end
    end
    finish()

    return ranges, leads, context
end

function Dialogue.scanBook(document, tick)
    local votes = {}
    local start = assert(pagePointer(document, 1), "Missing book start")
    local ranges, leads, context = collect(document, start, nil, true, tick, votes)
    return Graph.build(ranges, votes, tick, leads, context)
end

function Dialogue.getBoxes(document, page, visible_pages, distinguish_speakers, previous, graph)
    local start = pagePointer(document, math.max(1, page - 1))
    if not start then return {} end
    local limit = pagePointer(document, page + visible_pages + 1)
    local ranges, boxes, first = nil, {}, 1
    if graph then
        ranges, first = graph.ranges, Graph.firstRange(graph, document, start)
    else
        ranges = collect(document, start, limit, distinguish_speakers)
    end
    local visible, aliases
    if distinguish_speakers then
        if not graph then aliases = Speakers.infer(ranges, previous) end
        visible = {}
    end
    for i = first, #ranges do
        local range = ranges[i]
        if graph and limit and document:compareXPointers(limit, range[1]) >= 0 then break end
        local first_box = #boxes + 1
        for _, box in ipairs(document:getScreenBoxesFromPositions(range[1], range[2], true)) do
            if box.w > 0 and box.h > 0 then boxes[#boxes + 1] = box end
        end
        if visible and #boxes >= first_box then
            -- Keep page-specific box offsets out of the shared book index.
            if graph then range = {range[1], range[2], speaker = range.speaker} end
            range.first_box, range.last_box = first_box, #boxes
            visible[#visible + 1] = range
        end
    end
    if visible then return boxes, Speakers.colorize(visible, boxes, previous, aliases, graph and graph.colors) end
    return boxes
end

local function multiplyInvertedPixel(bb, x, y, color)
    local pixel = bb:getPixel(x, y):getColorRGB32()
    pixel:mul(color)
    bb:setPixel(x, y, pixel)
end

local function paintBand(bb, box, offset_x, offset_y, color, software_inverted)
    local x, y = box.x + offset_x, box.y + offset_y
    local w, h = box.w, box.h
    local gap = math.min(Screen:scaleBySize(1), math.floor(h / 10))
    y, h = y + gap, h - 2 * gap
    local function fill(left, top, width, height)
        if software_inverted then
            bb:paintRect(left, top, width, height, color, multiplyInvertedPixel)
        else
            bb:multiplyRectRGB(left, top, width, height, color)
        end
    end

    -- Shave the corners without extending the band into neighboring narration.
    local radius = math.min(Screen:scaleBySize(3), math.floor(w / 3), math.floor(h / 3))
    for row = 0, radius - 1 do
        local dy = radius - row - 0.5
        local inset = math.floor(radius - math.sqrt(radius * radius - dy * dy) + 0.5)
        fill(x + inset, y + row, w - 2 * inset, 1)
        fill(x + inset, y + h - row - 1, w - 2 * inset, 1)
    end
    fill(x, y + radius, w, h - 2 * radius)
end

function Dialogue.paint(bb, boxes, x, y, rgb, opacity, speaker_palette)
    if #boxes == 0 then return false end
    local color_enabled = Screen:isColorEnabled() and (not bb.isRGB or bb:isRGB())
    local amount = opacity / 100
    local function multiplier(channel)
        if Screen.night_mode then
            -- Invert the visual effect along with the page. The dark background
            -- picks up the preset hue and fully bright lettering stays bright.
            return 255 - math.floor((channel - 80) * 0.31 * amount + 0.5)
        end
        return 255 - math.floor((255 - channel) * amount + 0.5)
    end
    local colorful = false
    local function makeColor(preset)
        local r, g, b = multiplier(preset[1]), multiplier(preset[2]), multiplier(preset[3])
        if color_enabled then
            colorful = colorful or r ~= g or g ~= b
        else
            local grey = Blitbuffer.ColorRGB24(r, g, b):getColor8().a
            r, g, b = grey, grey, grey
        end
        return Blitbuffer.ColorRGB24(r, g, b)
    end
    local colors = {}
    local speaker_colors = speaker_palette and boxes.speaker_colors
    local software_inverted = bb:getInverse() == 1 and not os.getenv("IS_ANDROID")
    for i, box in ipairs(boxes) do
        local slot = speaker_colors and speaker_colors[i] or 0
        if not colors[slot] then
            colors[slot] = makeColor(slot ~= 0 and speaker_palette[slot] or rgb)
        end
        paintBand(bb, box, x, y, colors[slot], software_inverted)
    end
    return colorful
end

return Dialogue
