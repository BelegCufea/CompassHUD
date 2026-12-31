-- The options in a window of our own (prototype, Shift-click on the minimap button): pages on the
-- left, a search over all settings above them. AceConfigDialog draws the page itself, from the same
-- options table as the other two places (the movable Ace3 window and the game's settings).
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, ipairs, unpack = pairs, ipairs, unpack
local math, table = math, table

local AceGUI            = LibStub("AceGUI-3.0")
local AceConfigDialog   = LibStub("AceConfigDialog-3.0")
local AceConfigRegistry = LibStub("AceConfigRegistry-3.0")

local APP_NAME = Addon.CONST.METADATA.NAME

local WIDTH, HEIGHT = 1060, 700
local SIDEBAR_WIDTH = 210
local HEADER_HEIGHT = 46
local ROW_HEIGHT = 26
local RESULT_HEIGHT = 36
local RESULT_COUNT = 12
local RESULTS_WIDTH = 520
local FLASH_SECONDS = 2.4

-- The window's palette, "Night navy": gold marks titles and where you are, cyan what you can change.
-- Fixed, not taken from the compass's look: a bright or busy look would make the settings hard to read.
local COLORS = {
    window = { 0.078, 0.106, 0.149, 0.98 }, -- #141B26
    side   = { 0.063, 0.086, 0.122, 1 },    -- #10161F: header, sidebar, search results
    card   = { 0.106, 0.141, 0.192, 1 },    -- #1B2431: the selected row
    line   = { 0.173, 0.224, 0.294, 1 },    -- #2C394B
    text   = { 0.863, 0.890, 0.925, 1 },    -- #DCE3EC
    dim    = { 0.557, 0.612, 0.686, 1 },    -- #8E9CAF
    gold   = { 0.851, 0.706, 0.357, 1 },    -- #D9B45B
    cyan   = { 0.424, 0.773, 0.812, 1 },    -- #6CC5CF
}

-- The pages on the left. A page = the group keys leading to it; its tabs are the group's.
-- (The prototype has three; the search opens any page.)
local sidebar = {
    { header = "Markers" },
    { name = "World quest pointer", path = { "Supertracker", "Pointers", questPointerIdent .. Enum.QuestClassification.WorldQuest } },
    { header = "Addons" },
    { name = "Polestar", path = { "TrackingIntegrations", "Polestar" } },
    { name = "Questie", path = { "TrackingIntegrations", "Questie" } },
}

local window, page -- the frame; the AceGUI container AceConfigDialog fills
local currentPath  -- the page shown
local rows = {}
local flash

local function samePath(a, b)
    if not a or not b or #a ~= #b then return false end
    for i = 1, #a do
        if a[i] ~= b[i] then return false end
    end
    return true
end

local function groupAt(path, count)
    local group = Addon.Options
    for i = 1, count or #path do
        group = group.args and group.args[path[i]]
        if not group then return nil end
    end
    return group
end

------------------------------------------------------------------------------------------------
-- Page
------------------------------------------------------------------------------------------------

local function refreshSidebar()
    local offset, count = 0, 0
    for i, item in ipairs(sidebar) do
        local row = rows[i]
        -- (a page whose addon isn't loaded is left out)
        local shown = item.header or visibleOptionDepth(item.path) == #item.path
        row:SetShown(shown and true or false)
        if shown then
            if item.header and count > 0 then offset = offset + 10 end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -offset)
            row:SetPoint("TOPRIGHT", 0, -offset)
            offset = offset + ROW_HEIGHT
            count = count + 1
            if not item.header then
                row.selected:SetShown(samePath(item.path, currentPath))
            end
        end
    end
end

-- Draws the page again: after a change made elsewhere, and when the page is opened
local function drawPage()
    if not window or not window:IsShown() or not currentPath then return end
    -- the page may be gone (its addon's options are hidden now)
    if visibleOptionDepth(currentPath) < #currentPath then
        page:ReleaseChildren()
        window.title:SetText(APP_NAME)
        refreshSidebar()
        return
    end
    local group = groupAt(currentPath)
    local title = group.name
    for _, item in ipairs(sidebar) do
        if item.path and samePath(item.path, currentPath) then title = item.name end
    end
    window.title:SetText(title)
    refreshSidebar()
    page:OnWidthSet(window.pageArea:GetWidth())
    page:OnHeightSet(window.pageArea:GetHeight())
    AceConfigDialog:Open(APP_NAME, page, unpack(currentPath))
end

-- Chooses the tabs (and tree entries) below the page that lead to the option
local function selectTabs(path, depth)
    local treeStatus, treeValue
    local parent = groupAt(path, depth)
    local parentPath = { unpack(path, 1, depth) }
    for i = depth + 1, #path do
        local key = path[i]
        local group = parent.args[key]
        if not group or group.type ~= "group" or group.inline then return end
        local function groupStatus()
            local status = AceConfigDialog:GetStatusTable(APP_NAME, parentPath)
            status.groups = status.groups or {}
            return status.groups
        end
        if parent.childGroups == "tab" or parent.childGroups == "select" then
            groupStatus().selected = key
            treeStatus = nil
        else
            if treeStatus then
                treeValue = treeValue .. "\001" .. key
            else
                treeStatus, treeValue = groupStatus(), key
            end
            treeStatus.groups = treeStatus.groups or {}
            treeStatus.groups[treeValue] = true
            treeStatus.selected = treeValue
        end
        parent = group
        parentPath[#parentPath + 1] = key
    end
end

-- Opens the page the path leads to, on the path's tab
local function openPath(path)
    local depth = math.min(optionsPageDepth(path), #path)
    currentPath = { unpack(path, 1, depth) }
    selectTabs(path, depth)
    drawPage()
end

------------------------------------------------------------------------------------------------
-- Scrolling to a setting and flashing it
------------------------------------------------------------------------------------------------

local function findWidget(container, option)
    for _, child in ipairs(container.children) do
        if child.userdata.option == option then return child end
        local found = child.children and findWidget(child, option)
        if found then return found end
    end
end

local function stopFlash()
    flash:Hide()
    flash:ClearAllPoints()
    flash:SetParent(window)
    flash.widget = nil
end

local function updateFlash(self, elapsed)
    self.elapsed = self.elapsed + elapsed
    -- (AceGUI reuses its widgets: this one may show another setting by now)
    if self.elapsed > FLASH_SECONDS or self.widget.userdata.option ~= self.option then
        stopFlash()
        return
    end
    local fade = 1 - self.elapsed / FLASH_SECONDS
    self.texture:SetAlpha(fade * (0.6 + 0.4 * math.cos(self.elapsed * 8)))
end

local function showOption(option)
    local widget = findWidget(page, option)
    if not widget then return end
    local scroll = widget.parent
    while scroll and scroll.type ~= "ScrollFrame" do scroll = scroll.parent end
    if scroll then
        local top, optionTop = scroll.content:GetTop(), widget.frame:GetTop()
        local room = scroll.content:GetHeight() - scroll.scrollframe:GetHeight()
        if top and optionTop and room > 0 then
            local value = math.max(0, math.min(1, (top - optionTop - 40) / room)) * 1000
            scroll:SetScroll(value)
            scroll.scrollbar:SetValue(value)
        end
    end
    stopFlash()
    -- in the scrolled content, so the flash is cut off with it
    flash:SetParent(widget.frame:GetParent())
    flash:SetFrameLevel(widget.frame:GetFrameLevel() + 10)
    flash:SetPoint("TOPLEFT", widget.frame, -3, 2)
    flash:SetPoint("BOTTOMRIGHT", widget.frame, 3, -2)
    flash.widget, flash.option, flash.elapsed = widget, option, 0
    flash:Show()
end

------------------------------------------------------------------------------------------------
-- Search
------------------------------------------------------------------------------------------------

local results = {}
local selectedResult = 1

local function markSelectedResult()
    for i, row in ipairs(window.results.rows) do
        row.selected:SetShown(i == selectedResult)
    end
end

local function closeResults()
    window.search:SetText("")
    window.search:ClearFocus()
    window.results:Hide()
end

local function pickResult(number)
    local result = results[number]
    if not result then return end
    -- of the same setting on several pointer types, the one on the page that is open
    local entry = result.entry
    for _, other in ipairs(result.entries) do
        if samePath({ unpack(other.path, 1, optionsPageDepth(other.path)) }, currentPath) then
            entry = other
            break
        end
    end
    closeResults()
    local shown = shownOptionFor(entry)
    openPath(shown and shown.path or { unpack(entry.path, 1, visibleOptionDepth(entry.path)) })
    if shown and not shown.isGroup then
        -- (the page's scroll frame settles on the next frame)
        C_Timer.After(0.05, function()
            if window:IsShown() then showOption(shown.option) end
        end)
    end
end

local function updateResults()
    local text = window.search:GetText()
    local more
    results, more = searchOptions(text, RESULT_COUNT)
    selectedResult = 1
    local frame = window.results
    if #strtrim(text) < 2 then
        frame:Hide()
        return
    end
    for i, row in ipairs(frame.rows) do
        local result = results[i]
        row:SetShown(result ~= nil)
        if result then
            local entry = result.entry
            local name, where = entry.name, entry.where
            if entry.section ~= "" then name = entry.section .. ": " .. name end
            if #result.entries > 1 then
                -- "Supertracker > Pointers > <type> > Texts": the type is left out
                local tab = groupAt(entry.path, 4)
                where = #result.entries .. " pointer types > " .. (tab and tab.type == "group" and tab.name or "")
            end
            if result.hidden then where = where .. "  (hidden now: opens the setting that shows it)" end
            row.name:SetText(name)
            row.where:SetText(where)
            row:SetAlpha(result.hidden and 0.65 or 1)
        end
    end
    local note
    if #results == 0 then
        note = "Nothing found."
    elseif more > 0 then
        note = more .. " more: type another word to narrow it down."
    end
    frame.note:SetText(note or "")
    frame.note:ClearAllPoints()
    frame.note:SetPoint("TOPLEFT", 10, -8 - #results * RESULT_HEIGHT)
    frame:SetHeight(#results * RESULT_HEIGHT + (note and 28 or 8))
    frame:Show()
    markSelectedResult()
end

------------------------------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------------------------------

local function flatBackdrop(frame, color)
    frame:SetBackdrop({ bgFile = [[Interface\Buttons\WHITE8X8]], edgeFile = [[Interface\Buttons\WHITE8X8]], edgeSize = 1 })
    frame:SetBackdropColor(unpack(color))
    frame:SetBackdropBorderColor(unpack(COLORS.line))
end

local function fill(frame, layer, color, alpha)
    local texture = frame:CreateTexture(nil, layer)
    texture:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    return texture
end

-- Text in the game's own font (so every language has its letters), without the shadow
local function newText(parent, size, color)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetFont(text:GetFont(), size, "")
    text:SetShadowOffset(0, 0)
    text:SetTextColor(unpack(color))
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end

-- A button's hover, and its .selected mark: a lighter row with a gold line on the left
local function addHighlight(button)
    fill(button, "HIGHLIGHT", COLORS.text, 0.06):SetAllPoints()
    local back = fill(button, "BACKGROUND", COLORS.card)
    back:SetAllPoints()
    local line = fill(button, "BORDER", COLORS.gold)
    line:SetPoint("TOPLEFT")
    line:SetPoint("BOTTOMLEFT")
    line:SetWidth(2)
    button.selected = {
        SetShown = function(_, shown)
            back:SetShown(shown)
            line:SetShown(shown)
        end,
    }
    button.selected:SetShown(false)
end

-- A button drawn with lines (each { from x, y, to x, y } from its center), brighter under the mouse
local function lineButton(parent, size, lines, hoverColor)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    local drawn = {}
    for i, points in ipairs(lines) do
        local line = button:CreateLine(nil, "ARTWORK")
        line:SetThickness(1.5)
        line:SetStartPoint("CENTER", button, points[1], points[2])
        line:SetEndPoint("CENTER", button, points[3], points[4])
        drawn[i] = line
    end
    local function paint(color)
        for _, line in ipairs(drawn) do line:SetColorTexture(unpack(color)) end
    end
    paint(COLORS.dim)
    button:SetScript("OnEnter", function() paint(hoverColor) end)
    button:SetScript("OnLeave", function() paint(COLORS.dim) end)
    return button
end

-- The compass strip in the header: turns with the player (north where the game gives no facing)
local STRIP_WIDTH = 440
local STRIP_DEGREE = 3 -- pixels
local STRIP_LETTERS = { [0] = "N", [45] = "NE", [90] = "E", [135] = "SE", [180] = "S", [225] = "SW", [270] = "W", [315] = "NW" }

local function createStrip(header)
    local strip = CreateFrame("Frame", nil, header)
    strip:SetSize(STRIP_WIDTH, HEADER_HEIGHT)
    strip:SetPoint("CENTER")
    local marks = {}
    for bearing = 0, 345, 15 do
        local letter = STRIP_LETTERS[bearing]
        local mark
        if letter then
            local main = #letter == 1
            mark = newText(strip, main and 17 or 13, main and COLORS.gold or COLORS.cyan)
            mark:SetText(letter)
        else
            mark = fill(strip, "ARTWORK", COLORS.dim)
            mark:SetSize(1, 10)
        end
        marks[bearing] = mark
    end
    local pointer = strip:CreateTexture(nil, "OVERLAY")
    pointer:SetTexture([[Interface\AddOns\]] .. ADDON_NAME .. [[\Media\FacingTriangle]])
    pointer:SetVertexColor(unpack(COLORS.gold))
    pointer:SetSize(12, 7)
    pointer:SetPoint("TOP", 0, -1)

    local shownFacing
    strip:SetScript("OnUpdate", function()
        local facing = readPlayerFacing() or 0
        if facing == shownFacing then return end
        shownFacing = facing
        for bearing, mark in pairs(marks) do
            -- (the facing is counter-clockwise, a bearing clockwise)
            local offset = ((bearing + math.deg(facing) + 180) % 360 - 180) * STRIP_DEGREE
            local distance = math.abs(offset) / (STRIP_WIDTH / 2)
            mark:SetShown(distance < 1)
            mark:SetAlpha(math.max(0, 1 - distance * distance))
            mark:ClearAllPoints()
            mark:SetPoint("CENTER", offset, -2)
        end
    end)
end

local function createSidebar(parent)
    for i, item in ipairs(sidebar) do
        local row = CreateFrame(item.header and "Frame" or "Button", nil, parent)
        row:SetHeight(ROW_HEIGHT)
        local text = newText(row, item.header and 11 or 13, item.header and COLORS.gold or COLORS.text)
        text:SetPoint("LEFT", 14, 0)
        text:SetPoint("RIGHT", -4, 0)
        text:SetText(item.header or item.name)
        if not item.header then
            addHighlight(row)
            row:SetScript("OnClick", function()
                closeResults()
                openPath(item.path)
            end)
        end
        rows[i] = row
    end
end

local function createResults(parent, search)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    flatBackdrop(frame, COLORS.side)
    frame:SetPoint("TOPLEFT", search, "BOTTOMLEFT", -6, -6)
    frame:SetWidth(RESULTS_WIDTH)
    frame:SetFrameLevel(parent:GetFrameLevel() + 200) -- above the page's controls
    frame:EnableMouse(true)
    frame.rows = {}
    for i = 1, RESULT_COUNT do
        local row = CreateFrame("Button", nil, frame)
        row:SetHeight(RESULT_HEIGHT)
        row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * RESULT_HEIGHT)
        row:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * RESULT_HEIGHT)
        addHighlight(row)
        row.name = newText(row, 13, COLORS.text)
        row.name:SetPoint("TOPLEFT", 8, -4)
        row.name:SetPoint("TOPRIGHT", -6, -4)
        row.where = newText(row, 11, COLORS.dim)
        row.where:SetPoint("BOTTOMLEFT", 8, 4)
        row.where:SetPoint("BOTTOMRIGHT", -6, 4)
        row:SetScript("OnClick", function() pickResult(i) end)
        frame.rows[i] = row
    end
    frame.note = newText(frame, 11, COLORS.dim)
    frame:Hide()
    return frame
end

local function createSearch(parent)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetSize(SIDEBAR_WIDTH - 20, 26)
    box:SetPoint("TOPLEFT", 10, -HEADER_HEIGHT - 10)
    flatBackdrop(box, COLORS.window)
    -- the game's search box (magnifier, hint, clear button) without its frame
    local search = CreateFrame("EditBox", nil, box, "SearchBoxTemplate")
    for _, piece in ipairs({ "Left", "Middle", "Right" }) do
        if search[piece] then search[piece]:Hide() end
    end
    search:SetPoint("TOPLEFT", 6, -2)
    search:SetPoint("BOTTOMRIGHT", -2, 2)
    search:SetAutoFocus(false)
    search:SetTextColor(unpack(COLORS.text))
    if search.Instructions then
        search.Instructions:SetText("Search settings")
        search.Instructions:SetTextColor(unpack(COLORS.dim))
    end
    search:HookScript("OnEditFocusGained", function() box:SetBackdropBorderColor(unpack(COLORS.cyan)) end)
    search:HookScript("OnEditFocusLost", function() box:SetBackdropBorderColor(unpack(COLORS.line)) end)
    search:HookScript("OnTextChanged", updateResults)
    search:SetScript("OnEnterPressed", function() pickResult(selectedResult) end)
    search:SetScript("OnEscapePressed", closeResults)
    search:SetScript("OnArrowPressed", function(_, key)
        local step = key == "DOWN" and 1 or key == "UP" and -1
        if step and #results > 0 then
            selectedResult = (selectedResult - 1 + step) % #results + 1
            markSelectedResult()
        end
    end)
    return search
end

local function createWindow()
    window = CreateFrame("Frame", "CompassHUDOptionsFrame", UIParent, "BackdropTemplate")
    window:Hide()
    -- (AceGUI's containers and dropdown lists are made for this strata)
    window:SetFrameStrata("FULLSCREEN_DIALOG")
    window:SetToplevel(true)
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:SetResizable(true)
    window:SetResizeBounds(800, 420)
    window:EnableMouse(true)
    flatBackdrop(window, COLORS.window)
    table.insert(UISpecialFrames, "CompassHUDOptionsFrame") -- Escape closes it

    local header = CreateFrame("Frame", nil, window)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(HEADER_HEIGHT)
    fill(header, "BACKGROUND", COLORS.side):SetAllPoints()
    local headerLine = fill(header, "BORDER", COLORS.gold, 0.6)
    headerLine:SetPoint("BOTTOMLEFT")
    headerLine:SetPoint("BOTTOMRIGHT")
    headerLine:SetHeight(1)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() window:StartMoving() end)
    header:SetScript("OnDragStop", function() window:StopMovingOrSizing() end)
    local name = newText(header, 16, COLORS.gold)
    name:SetPoint("LEFT", 14, 0)
    name:SetText(APP_NAME)
    createStrip(header)
    local close = lineButton(header, 28, { { -5, -5, 5, 5 }, { -5, 5, 5, -5 } }, COLORS.gold)
    close:SetPoint("RIGHT", -8, 0)
    close:SetScript("OnClick", function() window:Hide() end)

    local side = fill(window, "BORDER", COLORS.side)
    side:SetPoint("TOPLEFT", 1, -HEADER_HEIGHT - 1)
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(SIDEBAR_WIDTH)
    local sideLine = fill(window, "ARTWORK", COLORS.line)
    sideLine:SetPoint("TOPLEFT", side, "TOPRIGHT")
    sideLine:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT")
    sideLine:SetWidth(1)

    window.title = newText(window, 18, COLORS.text)
    window.title:SetPoint("TOPLEFT", SIDEBAR_WIDTH + 18, -HEADER_HEIGHT - 14)

    window.search = createSearch(window)
    window.results = createResults(window, window.search)

    local list = CreateFrame("Frame", nil, window)
    list:SetPoint("TOPLEFT", 1, -HEADER_HEIGHT - 48)
    list:SetPoint("BOTTOMLEFT", 1, 8)
    list:SetWidth(SIDEBAR_WIDTH)
    createSidebar(list)

    window.pageArea = CreateFrame("Frame", nil, window)
    window.pageArea:SetPoint("TOPLEFT", SIDEBAR_WIDTH + 16, -HEADER_HEIGHT - 44)
    window.pageArea:SetPoint("BOTTOMRIGHT", -12, 22)

    page = AceGUI:Create("SimpleGroup")
    -- AceConfigDialog gives a page without tabs no scroll bar in a "SimpleGroup". This one is never
    -- given back to AceGUI, so its type name is ours to change.
    page.type = "CompassHUDPage"
    page:SetAutoAdjustHeight(false)
    page.frame:SetParent(window.pageArea)
    page.frame:SetAllPoints(window.pageArea)
    page.frame:Show()

    local grip = lineButton(window, 16, { { -5, -6, 6, 5 }, { 1, -6, 6, -1 } }, COLORS.gold)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetScript("OnMouseDown", function() window:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() window:StopMovingOrSizing() end)

    flash = CreateFrame("Frame", nil, window)
    flash:Hide()
    flash.texture = fill(flash, "OVERLAY", COLORS.gold, 0.35)
    flash.texture:SetAllPoints()
    flash:SetScript("OnUpdate", updateFlash)

    window:SetScript("OnHide", function()
        window:StopMovingOrSizing()
        closeResults()
        stopFlash()
        page:ReleaseChildren()
    end)
end

-- AceConfigDialog redraws a page after a change made on it. A change from elsewhere (a look tried, a
-- source registered, another profile) only reaches its own windows, so listen for it here.
local redrawPending
local function redrawSoon()
    if redrawPending or not window or not window:IsShown() then return end
    redrawPending = true
    C_Timer.After(0, function()
        redrawPending = nil
        drawPage()
    end)
end
AceConfigRegistry.RegisterCallback("CompassHUDOptionsWindow", "ConfigTableChange", function(_, appName)
    if appName ~= APP_NAME then return end
    dropOptionsIndex()
    redrawSoon()
end)
-- (Addon:RefreshConfig)
refreshOptionsWindow = redrawSoon

-- (a method of Addon: databroker.lua is outside the shared environment)
function Addon:ToggleOptionsWindow()
    if window and window:IsShown() then
        window:Hide()
        return
    end
    if not window then createWindow() end
    window:Show()
    openPath(currentPath or sidebar[2].path)
end
