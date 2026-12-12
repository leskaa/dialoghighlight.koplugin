local Dialogue = require("dialoghighlight_text")
local Speakers = require("dialoghighlight_speakers")
local SpinWidget = require("ui/widget/spinwidget")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local T = require("ffi/util").template
local _ = require("gettext")

local SETTINGS_KEY = "dialoghighlight"
local DEFAULT_COLOR = "blue"
local DEFAULT_OPACITY = 70
local PRESETS = {
    { id = "blue",   text = _("Pastel blue"),   rgb = { 201, 224, 250 } },
    { id = "mint",   text = _("Pastel mint"),   rgb = { 195, 234, 215 } },
    { id = "lilac",  text = _("Pastel lilac"),  rgb = { 222, 207, 246 } },
    { id = "rose",   text = _("Pastel rose"),   rgb = { 250, 205, 218 } },
    { id = "peach",  text = _("Pastel peach"),  rgb = { 252, 219, 187 } },
    { id = "lemon",  text = _("Pastel lemon"),  rgb = { 241, 243, 164 } },
    { id = "silver", text = _("Light grey"),    rgb = { 221, 221, 221 } },
    { id = "grey",   text = _("Medium grey"),   rgb = { 187, 187, 187 } },
    { id = "slate",  text = _("Dark grey"),     rgb = { 145, 145, 145 } },
}

local presets_by_id = {}
local speaker_palette = {}
for i, preset in ipairs(PRESETS) do
    presets_by_id[preset.id] = preset
    if i <= Speakers.COLOR_COUNT then speaker_palette[i] = preset.rgb end
end

local DialogHighlight = WidgetContainer:extend{
    name = "dialoghighlight",
    is_doc_only = true,
}

function DialogHighlight:init()
    local saved = G_reader_settings:readSetting(SETTINGS_KEY)
    saved = type(saved) == "table" and saved or {}
    local opacity = tonumber(saved.opacity) or DEFAULT_OPACITY
    self.settings = {
        enabled = saved.enabled ~= false,
        color = presets_by_id[saved.color] and saved.color or DEFAULT_COLOR,
        opacity = math.floor(math.min(100, math.max(0, opacity)) + 0.5),
        speaker_distinction = saved.speaker_distinction == true,
    }
    self.ui.menu:registerToMainMenu(self)

    local view = self.ui.view
    if self.ui.rolling and view and self.ui.document.provider == "crengine" then
        local draw_saved = view.drawSavedHighlight
        view.drawSavedHighlight = function(reader_view, bb, x, y)
            local colorful = self:drawDialogue(bb, x, y)
            local saved_colorful = draw_saved(reader_view, bb, x, y)
            return colorful or saved_colorful
        end
    end
end

-- Slice the first pass across UI ticks. Until it finishes the reader keeps
-- using the local detector. The completed graph belongs to this reader only.
function DialogHighlight:advanceScan()
    local ok, result = coroutine.resume(self.scan)
    if not ok then
        self.scan, self.scan_failed = nil, true
        require("logger").warn("Dialogue scan failed", result)
    elseif result then
        self.scan, self.graph, self.cache = nil, result, nil
        UIManager:setDirty("all","partial")
    end
end

function DialogHighlight:startScan()
    local doc = self.ui.document
    self.scan = coroutine.create(function()
        local remaining, start = 32, os.clock()
        return Dialogue.scanBook(doc, function()
            remaining = remaining - 1
            if remaining == 0 then
                if os.clock() - start >= 0.006 then
                    coroutine.yield()
                    start = os.clock()
                end
                remaining = 32
            end
        end)
    end)
    local function step()
        if self.scan_step ~= step then return end
        self:advanceScan()
        if self.scan then UIManager:scheduleIn(0.01, step) end
    end
    self.scan_step = step
    UIManager:scheduleIn(0, step)
end

function DialogHighlight:onCloseDocument()
    self.scan_step, self.scan, self.graph, self.cache, self.scan_failed = nil, nil, nil, nil, nil
end

function DialogHighlight:drawDialogue(bb, x, y)
    if not self.settings.enabled or self.settings.opacity == 0 then return end
    local document, view = self.ui.document, self.ui.view
    if not document.been_rendered then return end

    local page = document:getCurrentPage(true)
    local pos = document:getCurrentPos()
    local pages = document:getVisiblePageCount()
    local layout = document:getDocumentRenderingHash(true)
    local distinguish = self.settings.speaker_distinction
    if distinguish and not self.graph and not self.scan and not self.scan_failed and document._document then
        self:startScan()
    end
    local cache = self.cache
    if not cache or cache.page ~= page or cache.pos ~= pos or cache.pages ~= pages
        or cache.layout ~= layout or cache.mode ~= view.view_mode
        or cache.width ~= view.visible_area.w or cache.height ~= view.visible_area.h
        or cache.distinguish ~= distinguish then
        local previous
        if cache and cache.layout == layout and math.abs(cache.page - page) <= math.max(cache.pages, pages) then
            previous = cache.speakers
        end
        local boxes, speakers = Dialogue.getBoxes(document, page, pages, distinguish, previous, self.graph)
        cache = {
            page = page, pos = pos, pages = pages, layout = layout, mode = view.view_mode,
            width = view.visible_area.w, height = view.visible_area.h,
            boxes = boxes, speakers = speakers, distinguish = distinguish,
        }
        self.cache = cache
    end
    return Dialogue.paint(bb, cache.boxes, x + view.state.offset.x, y + view.state.offset.y,
        presets_by_id[self.settings.color].rgb, self.settings.opacity, distinguish and speaker_palette)
end

function DialogHighlight:applySetting(key, value)
    self.settings[key] = value
    if not value and (key == "speaker_distinction" or key == "enabled") then self:onCloseDocument() end
    G_reader_settings:saveSetting(SETTINGS_KEY, self.settings)
    G_reader_settings:flush()
    UIManager:setDirty("all", "partial")
end
function DialogHighlight:showOpacityMenu(touchmenu)
    UIManager:show(SpinWidget:new{
        title_text = _("Highlight opacity"),
        unit = "%",
        value = self.settings.opacity,
        default_value = DEFAULT_OPACITY,
        value_min = 0,
        value_max = 100,
        value_step = 5,
        value_hold_step = 10,
        callback = function(spin)
            self:applySetting("opacity", spin.value)
            if touchmenu then touchmenu:updateItems() end
        end,
    })
end

function DialogHighlight:addToMainMenu(menu_items)
    local color_items = {}
    for _, preset in ipairs(PRESETS) do
        local id = preset.id
        color_items[#color_items + 1] = {
            text = preset.text,
            radio = true,
            checked_func = function() return self.settings.color == id end,
            callback = function() self:applySetting("color", id) end,
        }
    end
    menu_items.dialoghighlight = {
        text = _("Dialogue highlight"),
        sorting_hint = "more_tools",
        sub_item_table = {
            {
                text = _("Highlight dialogue"),
                checked_func = function() return self.settings.enabled end,
                callback = function() self:applySetting("enabled", not self.settings.enabled) end,
            },
            {
                text_func = function()
                    local label = self.settings.speaker_distinction and _("Fallback color: %1") or _("Color: %1")
                    return T(label, presets_by_id[self.settings.color].text)
                end,
                sub_item_table = color_items,
            },
            {
                text_func = function()
                    return T(_("Opacity: %1%"), self.settings.opacity)
                end,
                keep_menu_open = true,
                callback = function(touchmenu) self:showOpacityMenu(touchmenu) end,
            },
            {
                text = _("Speaker Distinction (Experimental)"),
                checked_func = function() return self.settings.speaker_distinction end,
                callback = function()
                    self:applySetting("speaker_distinction", not self.settings.speaker_distinction)
                end,
                help_text = _("Use six pastel colors for speakers identified during the book scan. "
                    .. "Unclear speakers use the fallback color."),
            },
        },
    }
end

return DialogHighlight
