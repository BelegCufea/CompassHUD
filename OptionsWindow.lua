-- The options in a window of our own (prototype, Shift-click on the minimap button): pages on the
-- left, a search over all settings above them. AceConfigDialog draws the page itself, from the same
-- options table as the other two places (the movable Ace3 window and the game's settings).
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local ipairs, unpack = ipairs, unpack
local math, table = math, table

local AceGUI            = LibStub("AceGUI-3.0")
local AceConfigDialog   = LibStub("AceConfigDialog-3.0")
local AceConfigRegistry = LibStub("AceConfigRegistry-3.0")

local APP_NAME = Addon.CONST.METADATA.NAME

local WIDTH, HEIGHT = 1060, 700
local SIDEBAR_WIDTH = 210
local HEADER_HEIGHT = 40
local ROW_HEIGHT = 24
local RESULT_HEIGHT = 36
local RESULT_COUNT = 12
local RESULTS_WIDTH = 520
local FLASH_SECONDS = 2.4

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

local function flatBackdrop(frame, r, g, b, a)
    frame:SetBackdrop({ bgFile = [[Interface\Buttons\WHITE8X8]], edgeFile = [[Interface\Buttons\WHITE8X8]], edgeSize = 1 })
    frame:SetBackdropColor(r, g, b, a)
    frame:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
end

local function addHighlight(button)
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)
    button.selected = button:CreateTexture(nil, "BACKGROUND")
    button.selected:SetAllPoints()
    button.selected:SetColorTexture(1, 0.82, 0, 0.18)
    button.selected:Hide()
end

local function createSidebar(parent)
    for i, item in ipairs(sidebar) do
        local row = CreateFrame(item.header and "Frame" or "Button", nil, parent)
        row:SetHeight(ROW_HEIGHT)
        local text = row:CreateFontString(nil, "OVERLAY", item.header and "GameFontNormalSmall" or "GameFontHighlight")
        text:SetPoint("LEFT", item.header and 4 or 12, 0)
        text:SetPoint("RIGHT", -4, 0)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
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
    flatBackdrop(frame, 0.09, 0.09, 0.1, 1)
    frame:SetPoint("TOPLEFT", search, "BOTTOMLEFT", -6, -4)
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
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("TOPLEFT", 6, -4)
        row.name:SetPoint("TOPRIGHT", -6, -4)
        row.where = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        row.where:SetPoint("BOTTOMLEFT", 6, 4)
        row.where:SetPoint("BOTTOMRIGHT", -6, 4)
        for _, text in ipairs({ row.name, row.where }) do
            text:SetJustifyH("LEFT")
            text:SetWordWrap(false)
        end
        row:SetScript("OnClick", function() pickResult(i) end)
        frame.rows[i] = row
    end
    frame.note = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    frame:Hide()
    return frame
end

local function createSearch(parent)
    local search = CreateFrame("EditBox", nil, parent, "SearchBoxTemplate")
    search:SetSize(SIDEBAR_WIDTH - 24, 22)
    search:SetPoint("TOPLEFT", 16, -HEADER_HEIGHT - 8)
    search:SetAutoFocus(false)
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
    flatBackdrop(window, 0.06, 0.06, 0.07, 0.95)
    table.insert(UISpecialFrames, "CompassHUDOptionsFrame") -- Escape closes it

    local header = CreateFrame("Frame", nil, window)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(HEADER_HEIGHT)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() window:StartMoving() end)
    header:SetScript("OnDragStop", function() window:StopMovingOrSizing() end)
    local name = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    name:SetPoint("LEFT", 14, 0)
    name:SetText(APP_NAME)
    window.title = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    window.title:SetPoint("LEFT", SIDEBAR_WIDTH + 14, 0)
    local close = CreateFrame("Button", nil, header, "UIPanelCloseButton")
    close:SetPoint("RIGHT", -6, 0)
    close:SetScript("OnClick", function() window:Hide() end)

    window.search = createSearch(window)
    window.results = createResults(window, window.search)

    local list = CreateFrame("Frame", nil, window)
    list:SetPoint("TOPLEFT", 8, -HEADER_HEIGHT - 42)
    list:SetPoint("BOTTOMLEFT", 8, 8)
    list:SetWidth(SIDEBAR_WIDTH - 8)
    createSidebar(list)

    window.pageArea = CreateFrame("Frame", nil, window)
    window.pageArea:SetPoint("TOPLEFT", SIDEBAR_WIDTH + 12, -HEADER_HEIGHT)
    window.pageArea:SetPoint("BOTTOMRIGHT", -12, 22)

    page = AceGUI:Create("SimpleGroup")
    -- AceConfigDialog gives a page without tabs no scroll bar in a "SimpleGroup". This one is never
    -- given back to AceGUI, so its type name is ours to change.
    page.type = "CompassHUDPage"
    page:SetAutoAdjustHeight(false)
    page.frame:SetParent(window.pageArea)
    page.frame:SetAllPoints(window.pageArea)
    page.frame:Show()

    local grip = CreateFrame("Button", nil, window)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetNormalTexture([[Interface\ChatFrame\UI-ChatIM-SizeGrabber-Up]])
    grip:SetHighlightTexture([[Interface\ChatFrame\UI-ChatIM-SizeGrabber-Highlight]])
    grip:SetPushedTexture([[Interface\ChatFrame\UI-ChatIM-SizeGrabber-Down]])
    grip:SetScript("OnMouseDown", function() window:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() window:StopMovingOrSizing() end)

    flash = CreateFrame("Frame", nil, window)
    flash:Hide()
    flash.texture = flash:CreateTexture(nil, "OVERLAY")
    flash.texture:SetAllPoints()
    flash.texture:SetColorTexture(1, 0.82, 0, 0.35)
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
