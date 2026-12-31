-- The options window (minimap button, addon compartment, Edit Mode, the button in the game's settings):
-- pages on the left, a search over all settings above them. The page itself is drawn by
-- OptionsPage.lua from the options table (Addon.Options).
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, ipairs, unpack = pairs, ipairs, unpack
local math, table = math, table

local AceConfigRegistry = LibStub("AceConfigRegistry-3.0")

local APP_NAME = Addon.CONST.METADATA.NAME

local WIDTH, HEIGHT = 1060, 700
local SIDEBAR_WIDTH = 210
local SIDEBAR_BAR_ROOM = 10 -- its scroll bar (8 wide) and the gap right of it
local HEADER_HEIGHT = 46
local ROW_HEIGHT = 26
local HIDDEN_NOTE_WIDTH = 90
local RESULT_ROWS = 12  -- in view (fewer in a low window)
local RESULT_COUNT = 40 -- found at most
local RESULTS_WIDTH = 520
local FLASH_SECONDS = 2.4
local VISITED_COUNT = 50 -- how far Back goes

-- (OptionsControls.lua)
local COLORS = FlatUI.colors
local fill, newText, lineButton, flatBackdrop = FlatUI.fill, FlatUI.text, FlatUI.lineButton, FlatUI.backdrop

-- The pages on the left, from the options' layout (optionsSidebar, OptionsLayout.lua): read again after
-- each change of the options table (an addon's page may have come). A page = the group keys leading to
-- it; its tabs are the group's.
local sidebar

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

local makeSidebarRow -- (below, with the other parts of the window)

local function refreshSidebar()
    local offset, count = 0, 0
    local selectedTop
    sidebar = sidebar or optionsSidebar()
    for i = #sidebar + 1, #rows do rows[i]:Hide() end
    for i, item in ipairs(sidebar) do
        local row = rows[i] or makeSidebarRow(window.sidebar.content, i)
        row:Fill(item)
        -- (a page whose addon isn't loaded is left out, and a header with no page under it)
        local shown = false
        if item.header then
            for j = i + 1, #sidebar do
                if sidebar[j].header then break end
                shown = shown or visibleOptionDepth(sidebar[j].path) == #sidebar[j].path
            end
        else
            shown = visibleOptionDepth(item.path) == #item.path
        end
        row:SetShown(shown and true or false)
        if shown then
            if item.header and count > 0 then offset = offset + 10 end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -offset)
            row:SetPoint("TOPRIGHT", 0, -offset)
            offset = offset + ROW_HEIGHT
            count = count + 1
            local selected = not item.header and samePath(item.path, currentPath)
            row.selected:SetShown(selected)
            if selected then selectedTop = offset - ROW_HEIGHT end
        end
    end
    -- keeps its position, unless another page was opened and its row is out of view
    local list = window.sidebar
    local position, view = list:GetVerticalScroll(), list:GetHeight()
    -- (the rows end before the scroll bar while there is one)
    local hasBar = view > 0 and offset - view > 1
    list.content:SetSize(SIDEBAR_WIDTH - (hasBar and SIDEBAR_BAR_ROOM or 0), math.max(1, offset))
    list:UpdateScrollChildRect()
    if selectedTop and list.shownPath ~= currentPath then
        position = math.max(selectedTop + ROW_HEIGHT - view, math.min(position, selectedTop))
        list.shownPath = currentPath
    end
    list:ScrollTo(position)
end

-- The path of the first page in the sidebar (Overview)
local function firstPage()
    sidebar = sidebar or optionsSidebar()
    for _, item in ipairs(sidebar) do
        if item.path then return { unpack(item.path) } end
    end
end

-- Draws the page again: after a change made elsewhere, and when the page is opened
local function drawPage()
    if not window or not window:IsShown() or not currentPath then return end
    -- the page may be gone (its addon's options are hidden now)
    if visibleOptionDepth(currentPath) < #currentPath then
        releaseOptionsPage()
        currentPath = firstPage()
    end
    window.title:SetText((readOption("name", groupAt(currentPath), currentPath)))
    refreshSidebar()
    drawOptionsPage(window.pageArea, currentPath, window.title)
end

-- Above the page: the line of the search under way (finding), then the Back button and the title
local visited = {} -- the tabs opened before this one (their paths), for Back
local finding      -- { entry = the setting looked for, step = the switch in the way now }

local function layoutTop()
    local top = -HEADER_HEIGHT
    local canGoBack = #visited > 0
    local line = window.finding
    line:SetShown(finding ~= nil)
    if finding then
        -- (its texts wrap in a narrow window)
        local width = window:GetWidth() - SIDEBAR_WIDTH - 28 - 44
        line.name:SetWidth(width)
        line.step:SetWidth(width)
        line:SetHeight(math.ceil(line.name:GetStringHeight() + line.step:GetStringHeight()) + 15)
        top = top - line:GetHeight() - 8
    end
    window.back:SetShown(canGoBack)
    window.back:ClearAllPoints()
    window.back:SetPoint("TOPLEFT", SIDEBAR_WIDTH + 12, top - 11)
    window.title:ClearAllPoints()
    window.title:SetPoint("TOPLEFT", SIDEBAR_WIDTH + (canGoBack and 42 or 18), top - 14)
    window.pageArea:ClearAllPoints()
    window.pageArea:SetPoint("TOPLEFT", SIDEBAR_WIDTH + 16, top - 44)
    window.pageArea:SetPoint("BOTTOMRIGHT", -12, 22)
end

-- Opens the page the path leads to, on the path's tab
local function openPath(path, isBack)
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
    local from = openOptionsTab()
    currentPath = { unpack(path, 1, depth) }
    selectOptionTabs(path)
    drawPage()
    local to = openOptionsTab()
    if from and to and not isBack and not samePath(from, to) then
        visited[#visited + 1] = from
        if #visited > VISITED_COUNT then table.remove(visited, 1) end
        layoutTop()
    end
end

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

-- Opens the page of a setting (an entry of the search) and flashes it there
local function openEntry(entry)
    openPath(entry.path)
    if entry.isGroup then return end
    -- (the page's positions settle on the next frame)
    C_Timer.After(0.05, function()
        if window:IsShown() then showOption(entry.option) end
    end)
end

------------------------------------------------------------------------------------------------
-- Finding a setting that is hidden now: a line above the page keeps saying what is looked for and which
-- switch is in the way. Once that is turned, the next one opens, and at last the setting itself.
------------------------------------------------------------------------------------------------

local function entryName(entry)
    return entry.section ~= "" and entry.section .. ": " .. entry.name or entry.name
end

-- What to do with the switch in the way
local function stepText(entry)
    local kind, what, value = entry.option.type, "Change", ""
    local name = entryName(entry)
    if kind == "toggle" then
        what = readOption("get", entry.option, entry.path) and "Turn off" or "Turn on"
        -- (a page's or tab's own switch is only called "Enabled": the page's name says more)
        if entry.section == "" and (entry.name == "Enabled" or entry.name == "Show") then
            name = entry.where:match("([^>]+)$"):gsub("^ ", "")
        end
    elseif kind == "range" then
        what, value = "Set", " above 0"
    elseif kind == "select" then
        local choice = finding and openingChoice(finding.entry, entry)
        if choice then what, value = "Set", " to \"" .. choice .. "\"" end
    end
    return ("%s \"%s\"%s (%s)"):format(what, name, value, entry.where)
end

local function stopFinding()
    if not finding then return end
    finding = nil
    layoutTop()
end

-- Looks up what is in the way now; true if a page was opened for it (another switch, or the setting)
local function followFinding()
    if not finding or FlatUI.dragging then return false end
    local step = shownOptionFor(finding.entry)
    if not step then
        stopFinding()
        return false
    end
    local found = samePath(step.path, finding.entry.path)
    local moved = found or not finding.step or not samePath(step.path, finding.step.path)
    finding.step = step
    window.finding.name:SetText("Finding: " .. entryName(finding.entry) .. "  (" .. finding.entry.where .. ")")
    window.finding.step:SetText(stepText(step))
    if found then finding = nil end
    layoutTop()
    if moved then openEntry(step) end
    return moved
end

-- Pages opened by hand end the search under way
local function openPage(path)
    stopFinding()
    openPath(path)
end
FlatUI.openPath = openPage

local function goBack()
    stopFinding()
    local from = openOptionsTab()
    while #visited > 0 do
        local path = table.remove(visited)
        -- (its page may be gone by now, or it leads to this same tab: a switch turned since shows it)
        if visibleOptionDepth(path) >= math.min(optionsPageDepth(path), #path) then
            openPath(path, true)
            if not samePath(from, openOptionsTab()) then break end
        end
    end
    layoutTop()
end

local function createTop()
    local line = CreateFrame("Button", nil, window, "BackdropTemplate")
    window.finding = line
    flatBackdrop(line, COLORS.card)
    line:SetPoint("TOPLEFT", SIDEBAR_WIDTH + 16, -HEADER_HEIGHT - 10)
    line:SetPoint("TOPRIGHT", -12, -HEADER_HEIGHT - 10)
    fill(line, "HIGHLIGHT", COLORS.text, 0.06):SetAllPoints()
    line.name = newText(line, 13, COLORS.gold)
    line.name:SetWordWrap(true)
    line.name:SetPoint("TOPLEFT", 10, -6)
    line.step = newText(line, 12, COLORS.text)
    line.step:SetWordWrap(true)
    line.step:SetPoint("TOPLEFT", line.name, "BOTTOMLEFT", 0, -3)
    -- back to the switch, after looking at another tab
    line:SetScript("OnClick", function() openEntry(finding.step) end)
    local stop = lineButton(line, 24, { { -4, -4, 4, 4 }, { -4, 4, 4, -4 } })
    stop:SetPoint("RIGHT", -6, 0)
    stop:SetScript("OnClick", stopFinding)

    window.back = lineButton(window, 24, { { 3, 6, -3, 0 }, { -3, 0, 3, -6 } })
    window.back:SetScript("OnClick", goBack)
    window.back:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:SetText("Back", unpack(COLORS.gold))
        GameTooltip:Show()
    end)
    window.back:HookScript("OnLeave", function() GameTooltip:Hide() end)
    window.back:HookScript("OnHide", function() GameTooltip:Hide() end)
end

------------------------------------------------------------------------------------------------
-- Search
------------------------------------------------------------------------------------------------

local results = {}
local resultsNote                       -- what to say below them
local selectedResult, firstResult = 1, 1 -- the one Enter picks, and the first one in view

-- Of the same setting on several pointer types, the one of the type that is open
local function entryOnThisPage(result)
    local open = openOptionsTab()
    if #result.entries < 2 or not open then return nil end
    for _, entry in ipairs(result.entries) do
        if samePath({ unpack(entry.path, 1, 3) }, { unpack(open, 1, 3) }) then return entry end
    end
end

-- Fills a row with a result; its height follows from the texts, which wrap
local function fillResultRow(row, result)
    local onThisPage = entryOnThisPage(result)
    local entry = onThisPage or result.entry
    local where = entry.where
    if #result.entries > 1 then
        -- "Tracked target > Pointers > <type> > Texts": the type is left out
        local tab = groupAt(entry.path, 4)
        tab = tab and tab.type == "group" and " > " .. tab.name or ""
        where = onThisPage and "This page" .. tab
            or #result.entries .. " pointer types" .. tab .. "  (choose one next)"
    end
    local hidden = result.hidden
    if onThisPage then hidden = visibleOptionDepth(entry.path) < #entry.path end
    local width = RESULTS_WIDTH - 24
    row.hidden:SetShown(hidden)
    row.name:SetWidth(hidden and width - HIDDEN_NOTE_WIDTH or width)
    row.name:SetText(entryName(entry))
    row.where:SetWidth(width)
    row.where:SetText(where)
    row:SetAlpha(hidden and 0.65 or 1)
    row:SetHeight(math.ceil(row.name:GetStringHeight() + row.where:GetStringHeight()) + 11)
end

-- Draws the results from the number firstResult on, as many as fit in the window
local function drawResults()
    local frame = window.results
    local room = window:GetHeight() - HEADER_HEIGHT - 50 - 28 -- (the note)
    selectedResult = math.max(1, math.min(selectedResult, #results))
    firstResult = math.max(1, math.min(firstResult, selectedResult))
    local count, height
    while true do
        count, height = 0, 0
        for i, row in ipairs(frame.rows) do
            local result = results[firstResult + i - 1]
            if not result then break end
            fillResultRow(row, result)
            if count > 0 and height + row:GetHeight() > room then break end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 4, -4 - height)
            row:SetPoint("TOPRIGHT", -4, -4 - height)
            row.selected:SetShown(firstResult + i - 1 == selectedResult)
            count, height = i, height + row:GetHeight()
        end
        -- the selected one is always in view
        if selectedResult < firstResult + count or count == 0 then break end
        firstResult = firstResult + 1
    end
    for i, row in ipairs(frame.rows) do row:SetShown(i <= count) end
    local note = resultsNote
    if #results == 0 then
        note = "Nothing found."
    elseif #results > count then
        note = ("%d-%d of %d"):format(firstResult, firstResult + count - 1, #results) .. (note and ", " .. note or "")
    end
    frame.note:SetText(note or "")
    frame.note:ClearAllPoints()
    frame.note:SetPoint("TOPLEFT", 10, -8 - height)
    frame:SetHeight(height + (note and 28 or 8))
    frame:Show()
end

local function closeResults()
    window.search:SetText("")
    window.search:ClearFocus()
    window.results:Hide()
end

local function pickResult(number)
    local result = results[number]
    if not result then return end
    local entry = entryOnThisPage(result) or result.entry
    if #result.entries > 1 and not entryOnThisPage(result) then
        -- which pointer type? One result for each
        local choices = {}
        for i, other in ipairs(result.entries) do
            choices[i] = { entry = other, entries = { other }, hidden = visibleOptionDepth(other.path) < #other.path }
        end
        table.sort(choices, function(a, b)
            if a.hidden ~= b.hidden then return b.hidden end
            return a.entry.where < b.entry.where
        end)
        results, resultsNote, selectedResult, firstResult = choices, "choose a pointer type.", 1, 1
        drawResults()
        window.search:SetFocus()
        return
    end
    closeResults()
    finding = { entry = entry }
    followFinding()
end

local function updateResults()
    local text = window.search:GetText()
    local more
    results, more = searchOptions(text, RESULT_COUNT)
    selectedResult, firstResult = 1, 1
    if #strtrim(text) < 2 then
        window.results:Hide()
        return
    end
    resultsNote = more and "There are more: type another word to narrow it down." or nil
    drawResults()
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

-- A line of the sidebar: a page's name, or a heading
function makeSidebarRow(parent, i)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_HEIGHT)
    local heading, name = newText(row, 11, COLORS.gold), newText(row, 13, COLORS.text)
    for _, text in ipairs({ heading, name }) do
        text:SetPoint("LEFT", 14, 0)
        text:SetPoint("RIGHT", -4, 0)
    end
    addHighlight(row)
    row:SetScript("OnClick", function(self)
        closeResults()
        openPage(self.path)
    end)
    function row:Fill(item)
        self.path = item.path
        self:EnableMouse(item.path ~= nil)
        heading:SetText(item.header or "")
        name:SetText(item.name or "")
    end
    rows[i] = row
    return row
end

local function createResults(parent, search)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    flatBackdrop(frame, COLORS.side)
    frame:SetPoint("TOPLEFT", search, "BOTTOMLEFT", -6, -6)
    frame:SetWidth(RESULTS_WIDTH)
    frame:SetFrameLevel(parent:GetFrameLevel() + 200) -- above the page's controls
    frame:EnableMouse(true)
    frame.rows = {}
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        selectedResult = selectedResult - delta
        drawResults()
    end)
    for i = 1, RESULT_ROWS do
        local row = CreateFrame("Button", nil, frame)
        addHighlight(row)
        row.name = newText(row, 13, COLORS.text)
        row.name:SetWordWrap(true)
        row.name:SetPoint("TOPLEFT", 8, -4)
        row.where = newText(row, 11, COLORS.dim)
        row.where:SetWordWrap(true)
        row.where:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
        row.hidden = newText(row, 11, COLORS.dim)
        row.hidden:SetPoint("TOPRIGHT", -8, -5)
        row.hidden:SetText("hidden now")
        row:SetScript("OnClick", function() pickResult(firstResult + i - 1) end)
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
            drawResults()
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
    createTop()

    window.search = createSearch(window)
    window.results = createResults(window, window.search)

    window.sidebar = FlatUI.scrollFrame(window, ROW_HEIGHT * 2, -2)
    window.sidebar:SetPoint("TOPLEFT", 1, -HEADER_HEIGHT - 48)
    window.sidebar:SetPoint("BOTTOMLEFT", 1, 8)
    window.sidebar:SetWidth(SIDEBAR_WIDTH)

    window.pageArea = CreateFrame("Frame", nil, window)
    layoutTop()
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
        stopFinding()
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
        if not window:IsShown() then return end
        if not followFinding() then drawPage() end
    end)
end
AceConfigRegistry.RegisterCallback("CompassHUDOptionsWindow", "ConfigTableChange", function(_, appName)
    if appName ~= APP_NAME then return end
    dropOptionsIndex()
    sidebar = nil
    redrawSoon()
    -- (the search under way: a source that came late may be a result now)
    if window and window.results:IsShown() then updateResults() end
end)
-- (Addon:RefreshConfig)
refreshOptionsWindow = redrawSoon

-- Another profile: its switches are other ones (Addon:RefreshConfig)
stopFindingOption = stopFinding

function isOptionsWindowShown()
    return window ~= nil and window:IsShown()
end

-- Opening the options (methods of Addon: databroker.lua is outside the shared environment)

-- pages other files open: name = the group keys leading to it
local optionsPages = {
    position = { "Size" },
}

-- Opens the window, on a page of optionsPages if given, else on the one shown last
function Addon:OpenOptions(page)
    if not window then createWindow() end
    window:Show()
    if optionsPages[page] then
        openPage(optionsPages[page])
    else
        openPath(currentPath or firstPage())
    end
end

-- Opens the window, or closes it when it is open
function Addon:ToggleOptions()
    if isOptionsWindowShown() then
        window:Hide()
    else
        self:OpenOptions()
    end
end

-- The addon's entry in the game's settings: only a button that opens the window
function Addon:AddToGameSettings()
    local frame = CreateFrame("Frame")
    frame:Hide()
    -- (the game's settings call these on every page)
    local function nothing() end
    frame.OnCommit, frame.OnDefault, frame.OnRefresh = nothing, nothing, nothing
    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(APP_NAME)
    local text = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
    text:SetText("The options are in a window of their own.")
    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(180, 26)
    button:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -14)
    button:SetText("Open the options")
    button:SetScript("OnClick", function()
        -- (in combat an addon can't close the game's settings: the window opens in front of them)
        if not InCombatLockdown() then HideUIPanel(SettingsPanel) end
        self:OpenOptions()
    end)
    Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(frame, APP_NAME))
end
