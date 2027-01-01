-- The flat controls of the options window (OptionsWindow.lua): switch, slider, dropdown, color,
-- text field, key, button. Drawn by CompassHUD alone, so Ace3's widgets, which other addons share
-- (and interface addons restyle), are not involved.
--
-- A control is a row: its name on the left, what you change on the right. It is filled with
-- row:Fill(setting), where setting has
--   name, desc    texts (desc = tooltip)
--   get(...), set(...)   read and change the value (as the option's get and set, without the info)
--   option        the AceConfig option (min, max, step, ...)
-- and row:NeededWidth() says how much room it needs without cutting its name off.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, ipairs, unpack, type, tonumber, tostring, pcall = pairs, ipairs, unpack, type, tonumber, tostring, pcall
local math, table = math, table

-- Everything the window's files share about its look
FlatUI = {}

-- The window's palette, "Night navy": gold marks titles and where you are, cyan what you can change.
-- Fixed, not taken from the compass's look: a bright or busy look would make the settings hard to read.
local COLORS = {
    window = { 0.078, 0.106, 0.149, 0.98 }, -- #141B26
    side   = { 0.063, 0.086, 0.122, 1 },    -- #10161F: header, sidebar, lists, fields
    card   = { 0.106, 0.141, 0.192, 1 },    -- #1B2431: cards, the selected row
    line   = { 0.173, 0.224, 0.294, 1 },    -- #2C394B
    text   = { 0.863, 0.890, 0.925, 1 },    -- #DCE3EC
    dim    = { 0.557, 0.612, 0.686, 1 },    -- #8E9CAF
    gold   = { 0.851, 0.706, 0.357, 1 },    -- #D9B45B
    cyan   = { 0.424, 0.773, 0.812, 1 },    -- #6CC5CF
}
FlatUI.colors = COLORS

local ROW_HEIGHT = 32
local TEXT_SIZE = 13
local SLIDER_WIDTH, VALUE_WIDTH = 130, 56
local FIELD_WIDTH = 190  -- dropdown, key
local FIELD_HEIGHT = 24
local WIDE_FIELD_LEFT = 180 -- where a field that fills its line starts (text fields, arg.wide)
local SWITCH_WIDTH, SWITCH_HEIGHT = 32, 16
local DISC = [[Interface\AddOns\]] .. ADDON_NAME .. [[\Media\Rounded\Disc]]
local LABEL_GAP = 14
local LIST_ROW = 24
local LIST_ROWS = 12
local LIST_FILTER_FROM = 16 -- lists with this many choices get a search field
FlatUI.rowHeight = ROW_HEIGHT

------------------------------------------------------------------------------------------------
-- Pieces
------------------------------------------------------------------------------------------------

function FlatUI.backdrop(frame, color, lineColor)
    frame:SetBackdrop({ bgFile = [[Interface\Buttons\WHITE8X8]], edgeFile = [[Interface\Buttons\WHITE8X8]], edgeSize = 1 })
    frame:SetBackdropColor(unpack(color))
    frame:SetBackdropBorderColor(unpack(lineColor or COLORS.line))
end

function FlatUI.fill(frame, layer, color, alpha)
    local texture = frame:CreateTexture(nil, layer)
    texture:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    return texture
end
local fill = FlatUI.fill

-- Text in the game's own font (so every language has its letters), without the shadow
function FlatUI.text(parent, size, color)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetFont(text:GetFont(), size, "")
    text:SetShadowOffset(0, 0)
    text:SetTextColor(unpack(color))
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end
local newText = FlatUI.text

-- Lines on a frame, each { from x, y, to x, y } from its center. Returns a function to color them.
function FlatUI.lines(frame, lines, thickness)
    local drawn = {}
    for i, points in ipairs(lines) do
        local line = frame:CreateLine(nil, "OVERLAY")
        line:SetThickness(thickness or 1.5)
        line:SetStartPoint("CENTER", frame, points[1], points[2])
        line:SetEndPoint("CENTER", frame, points[3], points[4])
        drawn[i] = line
    end
    return function(color)
        for _, line in ipairs(drawn) do line:SetColorTexture(unpack(color)) end
    end
end

-- A button drawn with lines, brighter under the mouse
function FlatUI.lineButton(parent, size, lines)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    local paint = FlatUI.lines(button, lines)
    paint(COLORS.dim)
    button:SetScript("OnEnter", function() paint(COLORS.gold) end)
    button:SetScript("OnLeave", function() paint(COLORS.dim) end)
    return button
end

-- How wide a text is in the controls' font
local measure
local function textWidth(text)
    if not measure then
        measure = newText(CreateFrame("Frame"), TEXT_SIZE, COLORS.text)
    end
    measure:SetText(text)
    return measure:GetStringWidth()
end

-- A field's border: cyan while the mouse is over it or it is being used
local function fieldBorder(frame)
    FlatUI.backdrop(frame, COLORS.side)
    frame:HookScript("OnEnter", function() frame:SetBackdropBorderColor(unpack(COLORS.cyan)) end)
    frame:HookScript("OnLeave", function()
        if not frame.inUse then frame:SetBackdropBorderColor(unpack(COLORS.line)) end
    end)
end

local function useField(frame, inUse)
    frame.inUse = inUse
    frame:SetBackdropBorderColor(unpack(inUse and COLORS.cyan or COLORS.line))
end
FlatUI.fieldBorder, FlatUI.useField = fieldBorder, useField

-- The description of the row, shown while the mouse is over the row or any part of it
local function showTooltip(row)
    local setting = row.setting
    if not setting or not setting.desc or setting.desc == "" then return end
    GameTooltip:SetOwner(row, "ANCHOR_TOPLEFT")
    GameTooltip:SetText(setting.title or setting.name,COLORS.gold[1], COLORS.gold[2], COLORS.gold[3], 1, true)
    GameTooltip:AddLine(setting.desc, 1, 1, 1, true)
    GameTooltip:Show()
end

local function addTooltip(row, part)
    part:HookScript("OnEnter", function() showTooltip(row) end)
    part:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function newRow(kind, parent)
    local row = CreateFrame(kind, nil, parent)
    row:SetHeight(ROW_HEIGHT)
    row:EnableMouse(true)
    row.label = newText(row, TEXT_SIZE, COLORS.text)
    addTooltip(row, row)
    return row
end

-- The name from the row's left to the control
local function placeLabel(row, control)
    row.label:SetPoint("LEFT")
    row.label:SetPoint("RIGHT", control, "LEFT", -8, 0)
end

------------------------------------------------------------------------------------------------
-- A dropdown's list and the question box: one of each, on the window (FlatUI.root)
------------------------------------------------------------------------------------------------

local list

local function closeList()
    if list then list:Hide() end
end
FlatUI.closeList = closeList

-- The game loads a font file the first time something asks for it, and until then the text would be
-- blank: asks for it, and says whether it is there (QuestLadder's way)
local fontProbe
local loadedFonts = {}
local function loadFont(path)
    if loadedFonts[path] then return true end
    if not fontProbe then
        fontProbe = UIParent:CreateFontString(nil, "BACKGROUND")
        fontProbe:Hide()
    end
    local ok, loaded = pcall(fontProbe.SetFont, fontProbe, path, TEXT_SIZE, "")
    if ok and loaded then loadedFonts[path] = true end
    return loadedFonts[path] or false
end

local drawList

-- Fonts of the list that weren't loaded yet: draw it again a moment later, a few times
local function retryFonts()
    if list.waiting or list.tries >= 10 then return end
    list.waiting = true
    list.tries = list.tries + 1
    C_Timer.After(0.15, function()
        list.waiting = false
        if list:IsShown() then drawList() end
    end)
end

-- list.marked = the number of the item Enter picks: always one that is in view
function drawList()
    local shown = list.shown
    list.first = math.max(1, math.min(list.first, #shown - list.count + 1))
    list.marked = math.max(list.first, math.min(list.marked, list.first + list.count - 1, #shown))
    list.nothing:SetShown(#shown == 0)
    for i, row in ipairs(list.rows) do
        local item = i <= list.count and shown[list.first + i - 1] or nil
        row:SetShown(item ~= nil)
        row.item = item
        row.mark:SetShown(item ~= nil and list.first + i - 1 == list.marked)
        if item then
            local fontReady = item.font and loadFont(item.font)
            row.text:SetFont(fontReady and item.font or list.font, TEXT_SIZE, "")
            if item.font and not fontReady then retryFonts() end
            row.text:SetText(item.text)
            row.text:SetTextColor(unpack(item.value == list.value and COLORS.gold or COLORS.text))
            row.picture:SetShown(item.texture ~= nil)
            if item.texture then row.picture:SetTexture(item.texture) end
            row.border:SetShown(item.border ~= nil)
            if item.border then
                row.border:SetBackdrop({ edgeFile = item.border, edgeSize = 8 })
            end
            -- (an icon this game version doesn't have: no picture)
            local icon = item.icon and getAtlasTexture(item.icon)
            row.icon:SetShown(icon ~= nil)
            if icon then
                row.icon:SetTexture(icon)
                row.icon:SetTexCoord(unpack(getAtlasCoords(item.icon)))
            end
            row.text:SetPoint("RIGHT", item.icon and -40 or -8, 0)
        end
    end
    local room = #shown - list.count
    list.thumb:SetShown(room > 0)
    if room > 0 then
        local height = list.count * LIST_ROW
        local thumbHeight = math.max(16, height * list.count / #shown)
        list.thumb:SetHeight(thumbHeight)
        list.thumb:SetPoint("TOPRIGHT", -2, -list.top - (height - thumbHeight) * (list.first - 1) / room)
    end
end

local function filterList()
    local query = strtrim(list.filter:GetText()):lower()
    list.shown = {}
    for _, item in ipairs(list.items) do
        if query == "" or item.text:lower():find(query, 1, true) then
            list.shown[#list.shown + 1] = item
        end
    end
    list.first, list.marked = 1, 1
    drawList()
end

-- Moves the mark, scrolling the list along
local function moveMark(step)
    list.marked = math.max(1, math.min(list.marked + step, #list.shown))
    if list.marked < list.first then
        list.first = list.marked
    elseif list.marked >= list.first + list.count then
        list.first = list.marked - list.count + 1
    end
    drawList()
end

local function createList()
    local root = FlatUI.root
    -- a click anywhere else closes the list
    local catcher = CreateFrame("Button", nil, root)
    catcher:SetAllPoints(UIParent)
    catcher:RegisterForClicks("AnyDown")
    catcher:SetScript("OnClick", closeList)
    catcher:Hide()

    list = CreateFrame("Frame", nil, root, "BackdropTemplate")
    FlatUI.backdrop(list, COLORS.side, COLORS.cyan)
    list:EnableMouse(true)
    list:EnableMouseWheel(true)
    list:SetClampedToScreen(true)
    list.catcher = catcher

    local filter = CreateFrame("EditBox", nil, list)
    filter:SetFont((GameFontHighlight:GetFont()), TEXT_SIZE, "")
    filter:SetTextColor(unpack(COLORS.text))
    filter:SetAutoFocus(false)
    filter:SetPoint("TOPLEFT", 10, -2)
    filter:SetPoint("TOPRIGHT", -10, -2)
    filter:SetHeight(LIST_ROW)
    filter.hint = newText(filter, TEXT_SIZE, COLORS.dim)
    filter.hint:SetPoint("LEFT")
    filter.hint:SetText("Type to search")
    filter:SetScript("OnTextChanged", function(_, byPlayer)
        filter.hint:SetShown(filter:GetText() == "")
        -- (not when the list is opened: it starts at the chosen item)
        if byPlayer then filterList() end
    end)
    filter:SetScript("OnEscapePressed", closeList)
    filter:SetScript("OnEnterPressed", function()
        local item = list.shown[list.marked]
        if item then
            local pick = list.pick
            closeList()
            pick(item.value)
        end
    end)
    filter:SetScript("OnArrowPressed", function(_, key)
        if key == "DOWN" then moveMark(1) elseif key == "UP" then moveMark(-1) end
    end)
    list.nothing = newText(list, TEXT_SIZE, COLORS.dim)
    list.nothing:SetPoint("TOPLEFT", filter, "BOTTOMLEFT", 0, -10)
    list.nothing:SetText("Nothing found.")
    list.filter = filter
    list.font = GameFontHighlight:GetFont()

    list.rows = {}
    for i = 1, LIST_ROWS do
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(LIST_ROW)
        fill(row, "HIGHLIGHT", COLORS.text, 0.08):SetAllPoints()
        row.mark = fill(row, "BACKGROUND", COLORS.line)
        row.mark:SetAllPoints()
        row.text = newText(row, TEXT_SIZE, COLORS.text)
        row.text:SetPoint("LEFT", 9, 0)
        row.text:SetPoint("RIGHT", -8, 0)
        row.picture = row:CreateTexture(nil, "ARTWORK")
        row.picture:SetSize(70, LIST_ROW - 6)
        row.picture:SetPoint("RIGHT", -10, 0)
        row.border = CreateFrame("Frame", nil, row, "BackdropTemplate")
        row.border:SetSize(70, LIST_ROW - 4)
        row.border:SetPoint("RIGHT", -10, 0)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(LIST_ROW - 2, LIST_ROW - 2)
        row.icon:SetPoint("RIGHT", -10, 0)
        row:SetScript("OnClick", function()
            local pick, value = list.pick, row.item.value
            closeList()
            pick(value)
        end)
        list.rows[i] = row
    end
    list.thumb = fill(list, "OVERLAY", COLORS.dim, 0.6)
    list.thumb:SetWidth(3)

    list:SetScript("OnMouseWheel", function(_, delta)
        list.first = list.first - delta * 3
        drawList()
    end)
    list:SetScript("OnHide", function()
        list:Hide() -- (also when the window was closed with the list open)
        catcher:Hide()
        filter:ClearFocus()
        if list.field then useField(list.field, false) end
        list.field = nil
    end)
end

-- Opens the list under a field. items = { { value, text, font / texture / border / icon = a preview } }
local function openList(field, items, value, pick)
    if not list then createList() end
    if list:IsShown() then
        local same = list.field == field
        closeList()
        if same then return end
    end
    list.items, list.value, list.pick, list.field = nil, value, pick, field
    local withFilter = #items >= LIST_FILTER_FROM
    list.top = withFilter and LIST_ROW + 6 or 3
    list.count = math.min(LIST_ROWS, #items)
    for i, row in ipairs(list.rows) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 1, -list.top - (i - 1) * LIST_ROW)
        row:SetPoint("TOPRIGHT", -6, -list.top - (i - 1) * LIST_ROW)
    end
    list.filter:SetShown(withFilter)
    list.filter:SetText("")
    list.items, list.shown, list.first, list.marked, list.tries = items, items, 1, 1, 0
    for i, item in ipairs(items) do
        if item.value == value then list.first, list.marked = i - math.floor(list.count / 2), i end
    end
    local wide = items[1] and (items[1].texture or items[1].border or items[1].font)
    local minWidth = wide and 300 or items[1] and items[1].icon and 240 or 0
    list:SetSize(math.max(field:GetWidth(), minWidth), list.top + math.max(1, list.count) * LIST_ROW + 3)
    list:ClearAllPoints()
    list:SetPoint("TOPRIGHT", field, "BOTTOMRIGHT", 0, -2)
    local level = FlatUI.root:GetFrameLevel()
    list.catcher:SetFrameLevel(level + 300)
    list:SetFrameLevel(level + 310)
    drawList()
    useField(field, true)
    list.catcher:Show()
    list:Show()
    if withFilter then list.filter:SetFocus() end
end

local question

-- A flat button with a text; its width follows the text
function FlatUI.button(parent)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetHeight(26)
    FlatUI.backdrop(button, COLORS.line)
    button.label = newText(button, TEXT_SIZE, COLORS.text)
    button.label:SetPoint("CENTER")
    button:SetScript("OnEnter", function() button:SetBackdropBorderColor(unpack(COLORS.cyan)) end)
    button:SetScript("OnLeave", function() button:SetBackdropBorderColor(unpack(COLORS.line)) end)
    function button:SetLabel(text)
        self.label:SetText(text)
        self:SetWidth(math.max(70, textWidth(text) + 28))
    end
    return button
end

-- Asks before something that can't be undone; without 'confirmed' it only says the text
--   choices  instead of 'confirmed': { { label, function }, ... }, a button for each next to Cancel
function FlatUI.ask(text, confirmed, choices)
    if not question then
        question = CreateFrame("Frame", nil, FlatUI.root)
        question:SetAllPoints()
        question:EnableMouse(true)
        fill(question, "BACKGROUND", { 0, 0, 0 }, 0.5):SetAllPoints()
        local box = CreateFrame("Frame", nil, question, "BackdropTemplate")
        FlatUI.backdrop(box, COLORS.card, COLORS.gold)
        box:SetPoint("CENTER")
        box:SetWidth(420)
        question.box = box
        question.text = newText(box, TEXT_SIZE, COLORS.text)
        question.text:SetWordWrap(true)
        question.text:SetPoint("TOPLEFT", 20, -20)
        question.text:SetWidth(380)
        question.yes = FlatUI.button(box)
        question.yes:SetPoint("BOTTOMRIGHT", box, "BOTTOM", -5, 14)
        question.no = FlatUI.button(box)
        question.no:SetScript("OnClick", function() question:Hide() end)
        question:SetScript("OnHide", function() question:Hide() end)
        question.choices = {}
    end
    question:SetFrameLevel(FlatUI.root:GetFrameLevel() + 400)
    question.text:SetText(text)
    question.yes:SetShown(confirmed ~= nil)
    question.yes:SetLabel("Yes")
    question.no:SetLabel((confirmed or choices) and "Cancel" or "OK")
    question.no:ClearAllPoints()
    for _, button in ipairs(question.choices) do button:Hide() end
    if choices then
        question.no:SetPoint("BOTTOMRIGHT", -20, 14)
        local left = 20
        for i, choice in ipairs(choices) do
            local button = question.choices[i] or FlatUI.button(question.box)
            question.choices[i] = button
            button:SetLabel(choice[1])
            button:ClearAllPoints()
            button:SetPoint("BOTTOMLEFT", left, 14)
            left = left + button:GetWidth() + 10
            button:SetScript("OnClick", function()
                question:Hide()
                choice[2]()
            end)
            button:Show()
        end
    elseif confirmed then
        question.no:SetPoint("BOTTOMLEFT", question.box, "BOTTOM", 5, 14)
    else
        question.no:SetPoint("BOTTOM", 0, 14)
    end
    question.yes:SetScript("OnClick", function()
        question:Hide()
        confirmed()
    end)
    question.box:SetHeight(question.text:GetStringHeight() + 74)
    question:Show()
end

------------------------------------------------------------------------------------------------
-- A frame that scrolls: the page, and the list of pages
------------------------------------------------------------------------------------------------

-- Returns the scroll frame; what scrolls goes in .content (give it its height, then call :ScrollTo).
-- step = how far one turn of the wheel goes; onScroll(position) is optional. The bar is on the
-- parent, barRight from the scroll frame's right edge.
function FlatUI.scrollFrame(parent, step, barRight, onScroll)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    scroll:EnableMouseWheel(true)
    scroll.content = CreateFrame("Frame", nil, scroll)
    scroll.content:SetSize(100, 10)
    scroll:SetScrollChild(scroll.content)

    local bar = CreateFrame("Button", nil, parent)
    bar:SetWidth(8)
    local thumb = fill(bar, "ARTWORK", COLORS.dim)
    thumb:SetAlpha(0.5)
    thumb:SetPoint("TOPRIGHT")
    thumb:SetPoint("BOTTOMRIGHT")
    thumb:SetWidth(4)
    local room, travel = 0, 0 -- how far the content and the bar can move

    function scroll:ScrollTo(position)
        local view, total = self:GetHeight(), self.content:GetHeight()
        room = math.max(0, total - view)
        position = math.max(0, math.min(room, position))
        self:SetVerticalScroll(position)
        local needed = room > 1 and view > 0
        bar:SetShown(needed)
        if needed then
            local height = math.max(24, view * view / total)
            travel = view - height
            bar:SetHeight(height)
            bar:ClearAllPoints()
            bar:SetPoint("TOPRIGHT", self, "TOPRIGHT", barRight, -travel * position / room)
        end
        if onScroll then onScroll(position) end
    end

    scroll:SetScript("OnMouseWheel", function(_, delta)
        closeList()
        scroll:ScrollTo(scroll:GetVerticalScroll() - delta * step)
    end)
    local function cursor()
        local _, y = GetCursorPosition()
        return y / bar:GetEffectiveScale()
    end
    bar:SetScript("OnEnter", function() thumb:SetAlpha(1) end)
    bar:SetScript("OnLeave", function() thumb:SetAlpha(0.5) end)
    bar:SetScript("OnMouseDown", function()
        local from, position = cursor(), scroll:GetVerticalScroll()
        bar:SetScript("OnUpdate", function()
            if travel > 0 then scroll:ScrollTo(position + (from - cursor()) * room / travel) end
        end)
    end)
    local function letGo() bar:SetScript("OnUpdate", nil) end
    bar:SetScript("OnMouseUp", letGo)
    bar:SetScript("OnHide", letGo)
    return scroll
end

------------------------------------------------------------------------------------------------
-- The controls
------------------------------------------------------------------------------------------------

local controls = {}
FlatUI.controls = controls

function controls.toggle(parent)
    local row = newRow("Button", parent)
    -- a switch: a round-ended track with a knob, on the right while it is on
    local track = CreateFrame("Frame", nil, row)
    track:SetSize(SWITCH_WIDTH, SWITCH_HEIGHT)
    track:SetPoint("RIGHT")
    local function disc(layer, size)
        local texture = track:CreateTexture(nil, layer)
        texture:SetTexture(DISC)
        texture:SetSize(size, size)
        return texture
    end
    local left, right = disc("BACKGROUND", SWITCH_HEIGHT), disc("BACKGROUND", SWITCH_HEIGHT)
    left:SetPoint("LEFT")
    right:SetPoint("RIGHT")
    local middle = track:CreateTexture(nil, "BACKGROUND")
    middle:SetTexture([[Interface\Buttons\WHITE8X8]])
    middle:SetPoint("TOPLEFT", SWITCH_HEIGHT / 2, 0)
    middle:SetPoint("BOTTOMRIGHT", -SWITCH_HEIGHT / 2, 0)
    local knob = disc("OVERLAY", SWITCH_HEIGHT - 4)
    placeLabel(row, track)

    local function paint(hovered)
        local on = row.value
        local color = on and COLORS.cyan or COLORS.line
        local light = hovered and 1.15 or 1
        for _, piece in ipairs({ left, middle, right }) do
            piece:SetVertexColor(math.min(1, color[1] * light), math.min(1, color[2] * light), math.min(1, color[3] * light))
        end
        knob:SetVertexColor(unpack(on and COLORS.side or COLORS.dim))
        knob:ClearAllPoints()
        knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
    end
    row:HookScript("OnEnter", function() paint(true) end)
    row:HookScript("OnLeave", function() paint(false) end)
    row:SetScript("OnClick", function() row.setting.set(not row.value) end)

    function row:Fill(setting)
        self.setting = setting
        self.value = setting.get() and true or false
        self.label:SetText(setting.name)
        paint(false)
    end
    function row:NeededWidth() return textWidth(self.setting.name) + LABEL_GAP + SWITCH_WIDTH end
    return row
end

-- A number as the slider shows it, and what was typed back as a number
function FlatUI.formatNumber(value, isPercent)
    if isPercent then
        return tostring(math.floor(value * 1000 + 0.5) / 10) .. "%"
    end
    return tostring(math.floor(value * 100 + 0.5) / 100)
end

function FlatUI.parseNumber(text, isPercent)
    local number = tonumber((text:gsub("%%", ""):gsub(",", "."):gsub("%s", "")))
    -- (typed "nan" or "inf" is a number to Lua)
    if not number or number ~= number or math.abs(number) == math.huge then return nil end
    return isPercent and number / 100 or number
end

-- The closest value the option allows
function FlatUI.fitNumber(value, option)
    local min, max, step = option.min, option.max, option.step
    if step and step > 0 then
        local from = min or 0
        value = math.floor((value - from) / step + 0.5) * step + from
    end
    if min then value = math.max(value, min) end
    if max then value = math.min(value, max) end
    return value
end

function controls.range(parent)
    local row = newRow("Frame", parent)
    local field = CreateFrame("EditBox", nil, row, "BackdropTemplate")
    field:SetSize(VALUE_WIDTH, FIELD_HEIGHT - 2)
    field:SetPoint("RIGHT")
    field:SetFont((GameFontHighlight:GetFont()), 12, "")
    field:SetTextColor(unpack(COLORS.text))
    field:SetJustifyH("CENTER")
    field:SetAutoFocus(false)
    fieldBorder(field)

    local slider = CreateFrame("Slider", nil, row)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(SLIDER_WIDTH, 18)
    slider:SetPoint("RIGHT", field, "LEFT", -10, 0)
    slider:SetObeyStepOnDrag(true)
    local track = fill(slider, "BACKGROUND", COLORS.line)
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(3)
    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(unpack(COLORS.cyan))
    thumb:SetSize(8, 14)
    slider:SetThumbTexture(thumb)
    local filled = fill(slider, "ARTWORK", COLORS.cyan, 0.7)
    filled:SetPoint("LEFT")
    filled:SetPoint("RIGHT", thumb, "CENTER")
    filled:SetHeight(3)
    placeLabel(row, slider)
    addTooltip(row, slider)
    addTooltip(row, field)

    local function showNumber(value)
        field:SetText(FlatUI.formatNumber(value, row.setting.option.isPercent))
        field:SetCursorPosition(0)
    end
    slider:SetScript("OnValueChanged", function(_, value, byPlayer)
        if not byPlayer or not row.setting then return end
        value = FlatUI.fitNumber(value, row.setting.option)
        if value == row.value then return end
        row.value = value
        showNumber(value)
        row.setting.set(value)
    end)
    -- the page is drawn again when the slider is let go, not while it is dragged
    slider:SetScript("OnMouseDown", function() FlatUI.dragging = true end)
    slider:SetScript("OnMouseUp", function()
        FlatUI.dragging = false
        row.setting.done()
    end)
    field:SetScript("OnEditFocusGained", function()
        useField(field, true)
        field:HighlightText()
    end)
    field:SetScript("OnEditFocusLost", function()
        useField(field, false)
        field:HighlightText(0, 0)
        if row.value then showNumber(row.value) end
    end)
    field:SetScript("OnEscapePressed", function() field:ClearFocus() end)
    field:SetScript("OnEnterPressed", function()
        local value = FlatUI.parseNumber(field:GetText(), row.setting.option.isPercent)
        if value then
            value = FlatUI.fitNumber(value, row.setting.option)
            row.value = value
        end
        field:ClearFocus()
        if value then row.setting.set(value) end
    end)

    function row:Fill(setting)
        local option = setting.option
        self.setting = setting
        local value = setting.get()
        self.value = type(value) == "number" and value or 0
        self.label:SetText(setting.name)
        slider:SetMinMaxValues(option.softMin or option.min or 0, option.softMax or option.max or 100)
        slider:SetValueStep(option.bigStep or option.step or 0.01)
        slider:SetValue(self.value)
        showNumber(self.value)
    end
    function row:NeededWidth()
        return textWidth(self.setting.name) + LABEL_GAP + SLIDER_WIDTH + 10 + VALUE_WIDTH
    end
    return row
end

local function isWide(setting)
    return type(setting.option.arg) == "table" and setting.option.arg.wide or false
end

-- setting.items = the choices (see openList), setting.picture = { texture, coords } of the chosen one
function controls.select(parent)
    local row = newRow("Frame", parent)
    local field = CreateFrame("Button", nil, row, "BackdropTemplate")
    field:SetHeight(FIELD_HEIGHT)
    fieldBorder(field)
    local chosen = newText(field, TEXT_SIZE, COLORS.text)
    chosen:SetPoint("LEFT", 8, 0)
    chosen:SetPoint("RIGHT", -22, 0)
    local arrow = CreateFrame("Frame", nil, field)
    arrow:SetSize(10, 10)
    arrow:SetPoint("RIGHT", -8, 0)
    FlatUI.lines(arrow, { { -4, 2, 0, -2 }, { 0, -2, 4, 2 } })(COLORS.cyan)
    local picture = row:CreateTexture(nil, "ARTWORK")
    picture:SetSize(22, 22)
    picture:SetPoint("RIGHT", field, "LEFT", -8, 0)
    placeLabel(row, field)
    addTooltip(row, field)
    field:SetScript("OnClick", function()
        GameTooltip:Hide()
        openList(field, row.setting.items, row.value, function(value) row.setting.set(value) end)
    end)

    function row:Fill(setting)
        self.setting = setting
        self.value = setting.get()
        self.label:SetText(setting.name)
        -- (arg.wide: a line of its own, and the field as wide as a text field's; so is its list)
        field:ClearAllPoints()
        field:SetPoint("RIGHT")
        if isWide(setting) then
            field:SetPoint("LEFT", row, "LEFT", WIDE_FIELD_LEFT, 0)
        else
            field:SetWidth(FIELD_WIDTH)
        end
        local text = ""
        for _, item in ipairs(setting.items) do
            if item.value == self.value then text = item.text end
        end
        chosen:SetText(text)
        local shown = setting.picture
        picture:SetShown(shown ~= nil)
        if shown then
            picture:SetTexture(shown.texture)
            if type(shown.coords) == "table" then
                picture:SetTexCoord(unpack(shown.coords))
            else
                picture:SetTexCoord(0, 1, 0, 1)
            end
        end
    end
    function row:NeededWidth()
        if isWide(self.setting) then return math.huge end
        return textWidth(self.setting.name) + LABEL_GAP + FIELD_WIDTH + (self.setting.picture and 30 or 0)
    end
    return row
end

-- A box with a long text, to copy or to paste (one for all, over the window like the question box)
--   spec  title, note   texts
--         text          a text to copy: selected, and typing doesn't change it
--         button, done  without 'text': the button's label and done(text) -> why it can't be used, or
--                       nil when it was
local textDialog
function FlatUI.textDialog(spec)
    if not textDialog then
        textDialog = CreateFrame("Frame", nil, FlatUI.root)
        textDialog:SetAllPoints()
        textDialog:EnableMouse(true)
        fill(textDialog, "BACKGROUND", { 0, 0, 0 }, 0.5):SetAllPoints()
        local box = CreateFrame("Frame", nil, textDialog, "BackdropTemplate")
        FlatUI.backdrop(box, COLORS.card, COLORS.gold)
        box:SetPoint("CENTER")
        box:SetSize(540, 320)
        textDialog.title = newText(box, 14, COLORS.gold)
        textDialog.title:SetPoint("TOPLEFT", 20, -16)
        textDialog.note = newText(box, 12, COLORS.dim)
        textDialog.note:SetWordWrap(true)
        textDialog.note:SetPoint("TOPLEFT", 20, -40)
        textDialog.note:SetWidth(500)

        local field = CreateFrame("Frame", nil, box, "BackdropTemplate")
        fieldBorder(field)
        field:SetPoint("TOPLEFT", 20, -78)
        field:SetPoint("BOTTOMRIGHT", -20, 54)
        field:EnableMouse(true)
        local scroll = FlatUI.scrollFrame(field, 40, 10)
        scroll:SetPoint("TOPLEFT", 8, -8)
        scroll:SetPoint("BOTTOMRIGHT", -18, 8)
        scroll.content:SetWidth(474)
        local edit = CreateFrame("EditBox", nil, scroll.content)
        edit:SetPoint("TOPLEFT")
        edit:SetWidth(474)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFont((GameFontHighlight:GetFont()), 12, "")
        edit:SetTextColor(unpack(COLORS.text))
        edit:SetScript("OnEscapePressed", function() textDialog:Hide() end)
        edit:SetScript("OnEditFocusGained", function() useField(field, true) end)
        edit:SetScript("OnEditFocusLost", function() useField(field, false) end)
        edit:SetScript("OnTextChanged", function(_, byPlayer)
            if byPlayer and textDialog.shownText then
                edit:SetText(textDialog.shownText)
                edit:HighlightText()
            end
        end)
        edit:SetScript("OnSizeChanged", function(_, _, height)
            scroll.content:SetHeight(math.max(1, height))
            scroll:UpdateScrollChildRect()
            scroll:ScrollTo(scroll:GetVerticalScroll())
        end)
        -- (y: the top of the cursor's line, below 0)
        edit:SetScript("OnCursorChanged", function(_, _, y, _, height)
            local top, view = scroll:GetVerticalScroll(), scroll:GetHeight()
            if -y < top then
                scroll:ScrollTo(-y)
            elseif -y + height > top + view then
                scroll:ScrollTo(-y + height - view)
            end
        end)
        field:SetScript("OnMouseDown", function() edit:SetFocus() end)
        textDialog.edit = edit

        textDialog.close = FlatUI.button(box)
        textDialog.close:SetPoint("BOTTOMRIGHT", -20, 14)
        textDialog.close:SetScript("OnClick", function() textDialog:Hide() end)
        textDialog.use = FlatUI.button(box)
        textDialog.use:SetPoint("RIGHT", textDialog.close, "LEFT", -8, 0)
        textDialog:SetScript("OnHide", function() textDialog:Hide() end)
    end
    textDialog:SetFrameLevel(FlatUI.root:GetFrameLevel() + 400)
    textDialog.title:SetText(spec.title)
    textDialog.note:SetText(spec.note)
    textDialog.shownText = spec.text
    textDialog.edit:SetText(spec.text or "")
    textDialog.close:SetLabel(spec.text and "Close" or "Cancel")
    textDialog.use:SetShown(spec.done ~= nil)
    if spec.done then
        textDialog.use:SetLabel(spec.button)
        textDialog.use:SetScript("OnClick", function()
            local problem = spec.done(textDialog.edit:GetText())
            if problem then
                textDialog.note:SetText(WARNING_COLOR .. problem .. "|r")
            else
                textDialog:Hide()
            end
        end)
    end
    textDialog:Show()
    textDialog.edit:SetFocus()
    if spec.text then textDialog.edit:HighlightText() end
end

-- Closes everything that would still change a setting later: when the profile changes (the answer
-- would go into the new profile) and when the window closes
function cancelOptionDialogs()
    FlatUI.closeColorPicker()
    if question then question:Hide() end
    if textDialog then textDialog:Hide() end
    closeList()
end

function controls.color(parent)
    local row = newRow("Button", parent)
    local field = CreateFrame("Frame", nil, row, "BackdropTemplate")
    field:SetSize(44, 18)
    field:SetPoint("RIGHT")
    FlatUI.backdrop(field, COLORS.side)
    local swatch = field:CreateTexture(nil, "ARTWORK")
    swatch:SetPoint("TOPLEFT", 2, -2)
    swatch:SetPoint("BOTTOMRIGHT", -2, 2)
    placeLabel(row, field)
    row:HookScript("OnEnter", function() field:SetBackdropBorderColor(unpack(COLORS.cyan)) end)
    row:HookScript("OnLeave", function() field:SetBackdropBorderColor(unpack(COLORS.line)) end)

    row:SetScript("OnClick", function()
        local setting = row.setting
        FlatUI.pickColor(setting, field, function(r, g, b, a) -- (OptionsColor.lua)
            -- (the row may show another setting by now, or this one as a new table)
            if row.setting and row.setting.option == setting.option then swatch:SetColorTexture(r, g, b, a) end
        end)
    end)

    function row:Fill(setting)
        self.setting = setting
        self.label:SetText(setting.name)
        local r, g, b, a = setting.get()
        swatch:SetColorTexture(r or 1, g or 1, b or 1, setting.hasAlpha and a or 1)
    end
    function row:NeededWidth() return textWidth(self.setting.name) + LABEL_GAP + 44 end
    return row
end

function controls.input(parent)
    local row = newRow("Frame", parent)
    local field = CreateFrame("EditBox", nil, row, "BackdropTemplate")
    field:SetHeight(FIELD_HEIGHT)
    field:SetPoint("RIGHT")
    field:SetPoint("LEFT", row, "LEFT", WIDE_FIELD_LEFT, 0)
    field:SetFont((GameFontHighlight:GetFont()), TEXT_SIZE, "")
    field:SetTextColor(unpack(COLORS.text))
    field:SetTextInsets(8, 100, 0, 0)
    field:SetAutoFocus(false)
    fieldBorder(field)
    placeLabel(row, field)
    addTooltip(row, field)
    local hint = newText(field, 11, COLORS.dim)
    hint:SetPoint("RIGHT", -8, 0)
    hint:SetText("Press Enter to apply")
    hint:Hide()

    field:SetScript("OnTextChanged", function(_, byPlayer) if byPlayer then hint:Show() end end)
    field:SetScript("OnEditFocusGained", function() useField(field, true) end)
    field:SetScript("OnEditFocusLost", function()
        useField(field, false)
        hint:Hide()
        field:SetText(row.value)
    end)
    field:SetScript("OnEscapePressed", function() field:ClearFocus() end)
    field:SetScript("OnEnterPressed", function()
        local text = field:GetText()
        field:ClearFocus()
        row.setting.set(text)
    end)

    function row:Fill(setting)
        self.setting = setting
        local value = setting.get()
        self.value = type(value) == "string" and value or ""
        self.label:SetText(setting.name)
        field:SetText(self.value)
        field:SetCursorPosition(0)
        hint:Hide()
    end
    function row:NeededWidth() return math.huge end
    return row
end

-- Keys that only go with another one
local MODIFIER_KEYS = {
    UNKNOWN = true, LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true,
}

function controls.keybinding(parent)
    local row = newRow("Frame", parent)
    local field = CreateFrame("Button", nil, row, "BackdropTemplate")
    field:SetSize(FIELD_WIDTH, FIELD_HEIGHT)
    field:SetPoint("RIGHT")
    field:RegisterForClicks("AnyUp")
    fieldBorder(field)
    local chosen = newText(field, TEXT_SIZE, COLORS.text)
    chosen:SetPoint("CENTER")
    placeLabel(row, field)
    addTooltip(row, field)

    -- takes the key away (Esc only cancels)
    local clear = FlatUI.lineButton(field, 20, { { -3, -3, 3, 3 }, { -3, 3, 3, -3 } })
    clear:SetPoint("RIGHT", -2, 0)
    clear:SetScript("OnClick", function() row.setting.set("") end)
    clear:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:SetText("Clear the key", unpack(COLORS.gold))
        GameTooltip:Show()
    end)
    clear:HookScript("OnLeave", function() GameTooltip:Hide() end)
    clear:HookScript("OnHide", function() GameTooltip:Hide() end)

    local function showKey()
        chosen:SetText(row.value ~= "" and row.value or "Not bound")
        chosen:SetTextColor(unpack(row.value ~= "" and COLORS.text or COLORS.dim))
    end
    local function wait(waiting)
        row.waiting = waiting
        field:EnableKeyboard(waiting)
        field:EnableMouseWheel(waiting)
        field:EnableGamePadButton(waiting)
        useField(field, waiting)
        clear:SetShown(not waiting and row.value ~= "")
        if waiting then
            chosen:SetText("Press a key (Esc cancels)")
            chosen:SetTextColor(unpack(COLORS.cyan))
        else
            showKey()
        end
    end
    local function bind(key)
        if MODIFIER_KEYS[key] then return end
        if key == "ESCAPE" then
            wait(false)
            return
        end
        if IsShiftKeyDown() then key = "SHIFT-" .. key end
        if IsControlKeyDown() then key = "CTRL-" .. key end
        if IsAltKeyDown() then key = "ALT-" .. key end
        wait(false)
        row.setting.set(key)
    end
    field:SetScript("OnKeyDown", function(_, key) if row.waiting then bind(key) end end)
    field:SetScript("OnGamePadButtonDown", function(_, key) if row.waiting then bind(key) end end)
    field:SetScript("OnMouseWheel", function(_, delta)
        if row.waiting then bind(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end
    end)
    field:SetScript("OnClick", function(_, button)
        if button == "LeftButton" or button == "RightButton" then
            wait(not row.waiting)
        elseif row.waiting then
            bind(button == "MiddleButton" and "BUTTON3" or button:upper())
        end
    end)
    field:SetScript("OnHide", function() if row.waiting then wait(false) end end)
    -- (setting the wheel's script turns the wheel on; off, it scrolls the page)
    field:EnableKeyboard(false)
    field:EnableMouseWheel(false)
    field:EnableGamePadButton(false)

    function row:Fill(setting)
        self.setting = setting
        self.value = setting.get() or ""
        self.label:SetText(setting.name)
        wait(false)
    end
    function row:NeededWidth() return textWidth(self.setting.name) + LABEL_GAP + FIELD_WIDTH end
    return row
end

function controls.execute(parent)
    local row = FlatUI.button(parent)
    addTooltip(row, row)
    row:SetScript("OnClick", function()
        GameTooltip:Hide()
        row.setting.set()
    end)
    function row:Fill(setting)
        self.setting = setting
        self:SetLabel(setting.name)
    end
    function row:NeededWidth() return self:GetWidth() end
    return row
end

-- A line leading to another page
function controls.link(parent)
    local row = newRow("Button", parent)
    fill(row, "HIGHLIGHT", COLORS.text, 0.06):SetAllPoints()
    local arrow = CreateFrame("Frame", nil, row)
    arrow:SetSize(10, 10)
    arrow:SetPoint("RIGHT", -8, 0)
    FlatUI.lines(arrow, { { -2, 4, 2, 0 }, { 2, 0, -2, -4 } })(COLORS.gold)
    row.label:SetPoint("LEFT", 6, 0)
    row.label:SetPoint("RIGHT", arrow, "LEFT", -8, 0)
    row:SetScript("OnClick", function() row.setting.set() end)
    function row:Fill(setting)
        self.setting = setting
        self.label:SetText(setting.name)
    end
    function row:NeededWidth() return textWidth(self.setting.name) + 40 end
    return row
end

-- A line leading to another page, with what it is about (setting.detail) and that page's on/off
-- (setting.hasSwitch): the switch turns it on and off, the rest of the line opens the page
function controls.feature(parent)
    local row = controls.link(parent)
    local switch = controls.toggle(row)
    switch:SetPoint("RIGHT", -34, 0)
    row:SetScript("OnClick", function()
        GameTooltip:Hide()
        row.setting.open()
    end)
    function row:Fill(setting)
        self.setting = setting
        self.text = setting.detail and ("%s   |cff8e9caf%s|r"):format(setting.name, setting.detail) or setting.name
        self.label:SetText(self.text)
        self.switchWidth = 0
        if setting.hasSwitch then
            switch:Fill({
                name = setting.caption or "", title = setting.name, desc = setting.desc, get = setting.get, set = setting.set,
            })
            switch.label:SetTextColor(unpack(COLORS.dim))
            self.switchWidth = switch:NeededWidth()
            switch:SetWidth(self.switchWidth)
        end
        switch:SetShown(setting.hasSwitch)
        self.label:SetPoint("RIGHT", -34 - self.switchWidth, 0)
    end
    function row:NeededWidth() return textWidth(self.text) + 40 + self.switchWidth end
    return row
end

-- A small picture with a text
function controls.picture(parent)
    local row = newRow("Frame", parent)
    local picture = row:CreateTexture(nil, "ARTWORK")
    picture:SetSize(24, 24)
    picture:SetPoint("LEFT")
    row.label:SetPoint("LEFT", picture, "RIGHT", 8, 0)
    row.label:SetPoint("RIGHT")
    function row:Fill(setting)
        self.setting = setting
        self.label:SetText(setting.name)
        picture:SetTexture(setting.picture.texture)
        if type(setting.picture.coords) == "table" then
            picture:SetTexCoord(unpack(setting.picture.coords))
        else
            picture:SetTexCoord(0, 1, 0, 1)
        end
    end
    function row:NeededWidth() return textWidth(self.setting.name) + 32 end
    return row
end

-- The choices of a select option as list items, in its order. Media lists (fonts, textures,
-- borders) show each choice as it looks; with 'icons' (arg.icons) the values are pointer textures,
-- shown too.
local MEDIA_PREVIEW = {
    LSM30_Font = "font", LSM30_Background = "texture", LSM30_Statusbar = "texture", LSM30_Border = "border",
}

function FlatUI.listItems(values, sorting, dialogControl, icons)
    local items = {}
    local preview = MEDIA_PREVIEW[dialogControl]
    local function add(value)
        local text = values[value]
        if text == nil then return end
        local item = { value = value, text = preview and tostring(value) or tostring(text) }
        if preview then item[preview] = text end
        if icons then item.icon = value end
        items[#items + 1] = item
    end
    if type(sorting) == "table" then
        for _, value in ipairs(sorting) do add(value) end
    else
        for value in pairs(values) do add(value) end
        table.sort(items, function(a, b) return a.text:lower() < b.text:lower() end)
    end
    return items
end
