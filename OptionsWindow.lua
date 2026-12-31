-- The options in a window of our own (prototype, Shift-click on the minimap button): pages on the
-- left, a search over all settings above them. The page itself is drawn by OptionsPage.lua, from the
-- same options table as the other two places (the movable Ace3 window and the game's settings).
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, ipairs, unpack = pairs, ipairs, unpack
local math, table = math, table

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

-- (OptionsControls.lua)
local COLORS = FlatUI.colors
local fill, newText, lineButton, flatBackdrop = FlatUI.fill, FlatUI.text, FlatUI.lineButton, FlatUI.backdrop

-- The pages on the left. A page = the group keys leading to it; its tabs are the group's.
-- (The prototype has three; the search opens any page.)
local sidebar = {
    { header = "Markers" },
    { name = "World quest pointer", path = { "Supertracker", "Pointers", questPointerIdent .. Enum.QuestClassification.WorldQuest } },
    { header = "Addons" },
    { name = "Polestar", path = { "TrackingIntegrations", "Polestar" } },
    { name = "Questie", path = { "TrackingIntegrations", "Questie" } },
}

local window
local currentPath -- the page shown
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
        releaseOptionsPage()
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
    drawOptionsPage(window.pageArea, currentPath)
end

-- Opens the page the path leads to, on the path's tab
local function openPath(path)
    local depth = math.min(optionsPageDepth(path), #path)
    -- the groups below it on the way that aren't tabs are pages of their own
    local group = groupAt(path, depth)
    while group and depth < #path do
        local child = group.args[path[depth + 1]]
        if group.childGroups == "tab" or group.childGroups == "select"
            or not child or child.type ~= "group" or child.inline then
            break
        end
        group, depth = child, depth + 1
    end
    currentPath = { unpack(path, 1, depth) }
    selectOptionTabs(path)
    drawPage()
end
FlatUI.openPath = openPath

------------------------------------------------------------------------------------------------
-- Scrolling to a setting and flashing it
------------------------------------------------------------------------------------------------

local function stopFlash()
    flash:Hide()
    flash:ClearAllPoints()
    flash:SetParent(window)
    flash.row = nil
end

local function updateFlash(self, elapsed)
    self.elapsed = self.elapsed + elapsed
    -- (rows are reused: this one may show another setting by now)
    if self.elapsed > FLASH_SECONDS or not self.row.item or self.row.item.option ~= self.option then
        stopFlash()
        return
    end
    local fade = 1 - self.elapsed / FLASH_SECONDS
    self.texture:SetAlpha(fade * (0.6 + 0.4 * math.cos(self.elapsed * 8)))
end

local function showOption(option)
    local row = showOptionRow(option)
    if not row then return end
    stopFlash()
    -- in the scrolled content, so the flash is cut off with it
    flash:SetParent(row:GetParent())
    flash:SetFrameLevel(row:GetFrameLevel() + 10)
    flash:SetPoint("TOPLEFT", row, -6, 0)
    flash:SetPoint("BOTTOMRIGHT", row, 6, 0)
    flash.row, flash.option, flash.elapsed = row, option, 0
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
        -- (the page's positions settle on the next frame)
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
    FlatUI.root = window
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
    local close = lineButton(header, 28, { { -5, -5, 5, 5 }, { -5, 5, 5, -5 } })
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

    window.pageArea:SetScript("OnSizeChanged", function() refreshOptionsWindow() end)

    local grip = lineButton(window, 16, { { -5, -6, 6, 5 }, { 1, -6, 6, -1 } })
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
        releaseOptionsPage()
    end)
end

-- Draws the page again on the next frame: after a change made on it (OptionsPage.lua) or elsewhere (a
-- look tried, a source registered, another profile)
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
