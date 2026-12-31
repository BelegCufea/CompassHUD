-- Draws one page of the options (a group of Addon.Options) in the options window: its tabs, cards and
-- settings, with the controls of OptionsControls.lua. Reads the same AceConfig tables as Ace3's own
-- windows, by AceConfig's rules (inherited get/set/hidden, method names, info), but lays them out its
-- own way: a header or an inline group is a card, settings stand in two columns, the options' 'width'
-- is not used, and an option that can't be used now is left out.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local ipairs, type, pcall, unpack, select = ipairs, type, pcall, unpack, select
local math, table = math, table

local COLORS = FlatUI.colors
local ROW_HEIGHT = FlatUI.rowHeight
local PATH_KEY = "\001"

local TAB_HEIGHT = 30
local CARD_PADDING = 14
local CARD_GAP = 12
local COLUMN_GAP = 32
local TWO_COLUMNS_FROM = 620 -- a narrower page has one column
local SCROLL_ROOM = 12       -- kept free on the right for the scroll bar
local SMALL_PICTURE = 48     -- a bigger picture gets a line of its own

------------------------------------------------------------------------------------------------
-- Reading options (AceConfig's rules)
------------------------------------------------------------------------------------------------

-- What a group passes down to everything in it
local INHERITED = { get = true, set = true, func = true, confirm = true, validate = true, disabled = true, hidden = true }
-- Texts: a string is the value itself, for the others it is the name of the handler's method
local LITERAL = { name = true, desc = true, confirmText = true, usage = true, image = true, width = true, fontSize = true }

-- An option's member (name, get, hidden, ...) as AceConfig would read it: found up the tree,
-- called when it is a function or a method's name. An error is reported and counts as nothing.
function readOption(member, option, path, ...)
    local group = Addon.Options
    local handler = group.handler
    local value
    if INHERITED[member] then value = group[member] end
    for i = 1, #path do
        group = group.args[path[i]]
        handler = group.handler or handler
        if INHERITED[member] and group[member] ~= nil then value = group[member] end
    end
    if not INHERITED[member] then value = option[member] end

    local isMethod = type(value) == "string" and not LITERAL[member]
    if type(value) ~= "function" and not isMethod then return value end
    local info = { unpack(path) }
    info[0] = Addon.CONST.METADATA.NAME
    info.appName, info.options, info.option, info.type = info[0], Addon.Options, option, option.type
    info.arg, info.handler, info.uiType, info.uiName = option.arg, handler, "dialog", "CompassHUD"
    local results
    if isMethod then
        if not handler or not handler[value] then return nil end
        results = { pcall(handler[value], handler, info, ...) }
    else
        results = { pcall(value, info, ...) }
    end
    if not results[1] then
        geterrorhandler()(results[2])
        return nil
    end
    return unpack(results, 2, 6)
end

local function isLeftOut(option, path)
    return readOption("hidden", option, path) or readOption("disabled", option, path)
end

local function isInline(group)
    return group.inline or group.guiInline or group.dialogInline
end

local function pathKey(path)
    return table.concat(path, PATH_KEY)
end

-- A description's text: without the color the options give explanations (they are dim here), and
-- without the empty lines Ace3's windows need
local function explanation(text)
    if type(text) ~= "string" then return "" end
    text = text:gsub("|cnACCOUNT_WIDE_FONT_COLOR:(.-)|r", "%1")
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

------------------------------------------------------------------------------------------------
-- The page's list of items. Only data, no frames: what drawPage places from top to bottom.
--   { kind = "title", text }          starts a card
--   { kind = "subtitle", text }       a heading inside a card
--   { kind = "text", text }           an explanation
--   { kind = "image", texture, coords, width, height }
--   { kind = "break" }                the next setting starts a new line
--   { kind = "endCard" }
--   { kind = "setting", control, option, path, name, item (one choice of a multiselect) }
--   { kind = "link", path, name }     another page
------------------------------------------------------------------------------------------------

local CONTROL_TYPES = {
    toggle = true, range = true, select = true, color = true, input = true, execute = true, keybinding = true,
}

local function readPicture(option, path)
    local texture, width, height = readOption("image", option, path)
    if type(texture) ~= "string" and type(texture) ~= "number" then return end
    return {
        texture = texture,
        coords = readOption("imageCoords", option, path),
        width = width or option.imageWidth or 32,
        height = height or option.imageHeight or 32,
    }
end

-- boxes = how many titled boxes the group is in already; everything in a box is inline, as in Ace3
local function addItems(items, group, path, boxes, inBox)
    local keys = sortedOptionKeys(group.args, path)
    local picture -- a small picture without a text: goes with the setting after it
    local function placePicture()
        if picture then items[#items + 1] = { kind = "setting", control = "picture", name = "", picture = picture } end
        picture = nil
    end
    for _, key in ipairs(keys) do
        local option = group.args[key]
        local optionPath = { unpack(path) }
        optionPath[#optionPath + 1] = key
        if not isLeftOut(option, optionPath) then
            local name = readOption("name", option, optionPath)
            name = type(name) == "string" and name or ""
            local kind = option.type
            if kind == "group" then
                placePicture()
                if inBox or isInline(option) then
                    local titled = name ~= ""
                    if titled then
                        items[#items + 1] = { kind = boxes > 0 and "subtitle" or "title", text = name }
                    end
                    addItems(items, option, optionPath, boxes + (titled and 1 or 0), true)
                    if titled and boxes == 0 then items[#items + 1] = { kind = "endCard" } end
                elseif group.childGroups ~= "tab" then
                    items[#items + 1] = { kind = "link", name = name, path = optionPath }
                end
            elseif kind == "header" then
                placePicture()
                items[#items + 1] = { kind = boxes > 0 and "subtitle" or "title", text = name }
            elseif kind == "description" then
                local shown = readPicture(option, optionPath)
                local text = explanation(name)
                if shown and shown.width > SMALL_PICTURE then
                    placePicture()
                    items[#items + 1] = { kind = "image", picture = shown }
                    if text ~= "" then items[#items + 1] = { kind = "text", text = text } end
                elseif shown then
                    placePicture()
                    picture = shown
                    if text ~= "" then
                        items[#items + 1] = { kind = "setting", control = "picture", name = text, picture = shown }
                        picture = nil
                    end
                elseif text ~= "" then
                    placePicture()
                    items[#items + 1] = { kind = "text", text = text }
                else
                    items[#items + 1] = { kind = "break" }
                end
            elseif kind == "multiselect" then
                placePicture()
                items[#items + 1] = { kind = "subtitle", text = name }
                local values = readOption("values", option, optionPath)
                for _, choice in ipairs(FlatUI.listItems(type(values) == "table" and values or {}, readOption("sorting", option, optionPath))) do
                    items[#items + 1] = {
                        kind = "setting", control = "toggle", option = option, path = optionPath,
                        name = choice.text, choice = choice.value,
                    }
                end
            elseif CONTROL_TYPES[kind] then
                if picture and kind ~= "select" then placePicture() end
                items[#items + 1] = {
                    kind = "setting", control = kind, option = option, path = optionPath, name = name, picture = picture,
                }
                picture = nil
            end
        end
    end
    placePicture()
end

-- The visible tabs of a group: { { key, name } }, or nil if it has none
local function readTabs(group, path)
    if group.childGroups ~= "tab" and group.childGroups ~= "select" then return nil end
    local tabs = {}
    for _, key in ipairs((sortedOptionKeys(group.args, path))) do
        local option = group.args[key]
        if option.type == "group" and not isInline(option) then
            local tabPath = { unpack(path) }
            tabPath[#tabPath + 1] = key
            if not isLeftOut(option, tabPath) then
                tabs[#tabs + 1] = { key = key, name = readOption("name", option, tabPath) }
            end
        end
    end
    return #tabs > 0 and tabs or nil
end

local selectedTabs = {} -- [path of a group with tabs] = the tab's key

-- Chooses the tabs that lead to the option, for the next time its page is drawn
function selectOptionTabs(path)
    local group = Addon.Options
    local parentPath = {}
    for _, key in ipairs(path) do
        if group.childGroups == "tab" or group.childGroups == "select" then
            local child = group.args and group.args[key]
            if child and child.type == "group" and not isInline(child) then
                selectedTabs[pathKey(parentPath)] = key
            end
        end
        group = group.args and group.args[key]
        if not group then return end
        parentPath[#parentPath + 1] = key
    end
end

-- What the page shows now: its rows of tabs ({ path, tabs, selected }), its items, and the path of
-- the tab that is open
function readOptionsPage(path)
    local group = Addon.Options
    for _, key in ipairs(path) do group = group.args[key] end
    path = { unpack(path) }
    local strips, items = {}, {}
    while true do
        addItems(items, group, path, 0, false)
        local tabs = readTabs(group, path)
        if not tabs then break end
        local key = selectedTabs[pathKey(path)]
        local selected = tabs[1].key
        for _, tab in ipairs(tabs) do
            if tab.key == key then selected = key end
        end
        strips[#strips + 1] = { path = { unpack(path) }, tabs = tabs, selected = selected }
        path[#path + 1] = selected
        group = group.args[selected]
    end
    return strips, items, path
end

------------------------------------------------------------------------------------------------
-- Changing a setting
------------------------------------------------------------------------------------------------

local area, scroll, content -- the page's frame, its scroll frame, and what scrolls in it
local shownPath             -- the page
local redraw

-- Sets the option as AceConfig does: validate, confirm, set; then draws the page again
local function changeOption(item, ...)
    local option, path = item.option, item.path
    local count, values = select("#", ...), { ... }
    if item.choice ~= nil then
        table.insert(values, 1, item.choice)
        count = count + 1
    end
    if option.type ~= "execute" then
        local validate = readOption("validate", option, path, unpack(values, 1, count))
        if validate == false or type(validate) == "string" then
            FlatUI.ask(type(validate) == "string" and validate or option.usage or (item.name .. ": not a valid value."))
            return
        end
    end
    local function apply()
        readOption(option.type == "execute" and "func" or "set", option, path, unpack(values, 1, count))
        -- (a slider being dragged and an open color picker keep their controls: drawn again at the end)
        if option.type ~= "color" then redraw() end
    end
    local confirm = readOption("confirm", option, path, unpack(values, 1, count))
    if confirm then
        FlatUI.ask(type(confirm) == "string" and confirm or readOption("confirmText", option, path)
            or readOption("desc", option, path) or item.name, apply)
    else
        apply()
    end
end

-- The setting an item's control works with (OptionsControls.lua)
local function newSetting(item)
    local option, path = item.option, item.path
    if item.kind == "link" then
        return { name = item.name, set = function() FlatUI.openPath(item.path) end }
    end
    if not option then return { name = item.name, picture = item.picture } end
    local setting = {
        name = item.name,
        desc = readOption("desc", option, path),
        option = option,
        picture = item.picture,
        get = function()
            if item.choice ~= nil then return readOption("get", option, path, item.choice) end
            return readOption("get", option, path)
        end,
        set = function(...) changeOption(item, ...) end,
        done = function() redraw() end,
    }
    if type(setting.desc) ~= "string" then setting.desc = nil end
    if option.type == "select" then
        local values = readOption("values", option, path)
        setting.items = FlatUI.listItems(type(values) == "table" and values or {},
            readOption("sorting", option, path), option.dialogControl)
    elseif option.type == "color" then
        setting.hasAlpha = readOption("hasAlpha", option, path)
    end
    return setting
end

------------------------------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------------------------------

-- Frames are reused: WoW never frees them
local free, used = {}, {}

local creators = {
    card = function(parent)
        local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        FlatUI.backdrop(card, COLORS.card)
        return card
    end,
    title = function(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame.text = FlatUI.text(frame, 14, COLORS.gold)
        frame.text:SetPoint("LEFT")
        frame.text:SetPoint("RIGHT")
        return frame
    end,
    subtitle = function(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame.text = FlatUI.text(frame, 13, COLORS.gold)
        frame.text:SetPoint("BOTTOMLEFT", 0, 6)
        frame.text:SetPoint("BOTTOMRIGHT", 0, 6)
        return frame
    end,
    text = function(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame.text = FlatUI.text(frame, 13, COLORS.dim)
        frame.text:SetWordWrap(true)
        frame.text:SetSpacing(3)
        frame.text:SetPoint("TOPLEFT")
        return frame
    end,
    image = function(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame.texture = frame:CreateTexture(nil, "ARTWORK")
        frame.texture:SetAllPoints()
        return frame
    end,
    line = function(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame:SetHeight(1)
        FlatUI.fill(frame, "ARTWORK", COLORS.line, 0.6):SetAllPoints()
        return frame
    end,
    tab = function(parent)
        local tab = CreateFrame("Button", nil, parent)
        tab.text = FlatUI.text(tab, 13, COLORS.dim)
        tab.text:SetPoint("LEFT")
        tab.bar = FlatUI.fill(tab, "OVERLAY", COLORS.gold)
        tab.bar:SetPoint("BOTTOMLEFT")
        tab.bar:SetPoint("BOTTOMRIGHT")
        tab.bar:SetHeight(2)
        tab:SetScript("OnEnter", function() tab.text:SetTextColor(unpack(COLORS.text)) end)
        tab:SetScript("OnLeave", function()
            tab.text:SetTextColor(unpack(tab.isSelected and COLORS.text or COLORS.dim))
        end)
        return tab
    end,
}

local function acquire(kind, parent)
    free[kind] = free[kind] or {}
    local frame = table.remove(free[kind])
    if not frame then
        frame = (creators[kind] or FlatUI.controls[kind])(parent)
        frame.kind = kind
    end
    frame:SetParent(parent)
    frame:ClearAllPoints()
    frame:Show()
    used[#used + 1] = frame
    return frame
end

local function releaseAll()
    GameTooltip:Hide()
    for i = #used, 1, -1 do
        local frame = used[i]
        used[i] = nil
        frame.item = nil
        frame:Hide()
        table.insert(free[frame.kind], frame)
    end
end

local function placeTabs(strips)
    local top = 0
    local width = area:GetWidth() - SCROLL_ROOM
    for _, strip in ipairs(strips) do
        local left = 0
        for _, tab in ipairs(strip.tabs) do
            local button = acquire("tab", area)
            button.isSelected = tab.key == strip.selected
            button.text:SetText(tab.name)
            button.text:SetTextColor(unpack(button.isSelected and COLORS.text or COLORS.dim))
            button.bar:SetShown(button.isSelected)
            button:SetSize(button.text:GetStringWidth() + 2, TAB_HEIGHT)
            -- more tabs than fit in one line
            if left > 0 and left + button:GetWidth() > width then
                left, top = 0, top + TAB_HEIGHT
            end
            button:SetPoint("TOPLEFT", left, -top)
            button:SetScript("OnClick", function()
                selectedTabs[pathKey(strip.path)] = tab.key
                redraw()
            end)
            left = left + button:GetWidth() + 24
        end
        local line = acquire("line", area)
        line:SetPoint("TOPLEFT", 0, -top - TAB_HEIGHT)
        line:SetWidth(width)
        top = top + TAB_HEIGHT + 4
    end
    return top > 0 and top + 8 or 0
end

-- Places the items from top to bottom; returns the height they take
local function placeItems(items, width)
    local top = 0
    local card, cardTop, pendingTitle
    local columns = width >= TWO_COLUMNS_FROM and 2 or 1
    local innerWidth = width - 2 * CARD_PADDING
    local columnWidth = (innerWidth - (columns - 1) * COLUMN_GAP) / columns
    local column = 0        -- the next free one in the current line
    local buttonLeft        -- where the next button in a line of buttons goes
    local lineAbove = false -- the last thing in the card is a line of settings

    local function endLine()
        if column > 0 or buttonLeft then
            top = top + (buttonLeft and ROW_HEIGHT + 4 or ROW_HEIGHT)
            column, buttonLeft = 0, nil
        end
    end
    local function endCard()
        endLine()
        if card then
            top = top + CARD_PADDING - 4
            card:SetHeight(top - cardTop)
            top = top + CARD_GAP
            card = nil
        end
        lineAbove = false
    end
    -- a card is only made when something goes in it, so a title whose settings are all hidden leaves none
    local function needCard()
        if card then return end
        cardTop = top
        card = acquire("card", content)
        card:SetPoint("TOPLEFT", 0, -top)
        card:SetWidth(width)
        card:SetFrameLevel(content:GetFrameLevel() + 1)
        top = top + CARD_PADDING - 4
        if pendingTitle then
            local title = acquire("title", content)
            title.text:SetText(pendingTitle)
            title:SetPoint("TOPLEFT", CARD_PADDING, -top)
            title:SetSize(innerWidth, 26)
            title:SetFrameLevel(content:GetFrameLevel() + 2)
            top = top + 28
            pendingTitle = nil
        end
    end
    local pendingSubtitle
    local function needPlace()
        needCard()
        if pendingSubtitle then
            local subtitle = acquire("subtitle", content)
            subtitle.text:SetText(pendingSubtitle)
            subtitle:SetPoint("TOPLEFT", CARD_PADDING, -top)
            subtitle:SetSize(innerWidth, 34)
            subtitle:SetFrameLevel(content:GetFrameLevel() + 2)
            top = top + 34
            pendingSubtitle = nil
            lineAbove = false
        end
    end

    local function placeText(text)
        endLine()
        -- before the first card it stands on the page itself
        local inCard = card or pendingTitle or pendingSubtitle
        if inCard then needPlace() end
        local left = inCard and CARD_PADDING or 0
        local frame = acquire("text", content)
        frame:SetFrameLevel(content:GetFrameLevel() + 2)
        frame.text:SetWidth(width - 2 * left)
        frame.text:SetText(text)
        local height = frame.text:GetStringHeight()
        frame:SetSize(width - 2 * left, height)
        frame:SetPoint("TOPLEFT", left, -top - (inCard and 4 or 0))
        top = top + height + (inCard and 12 or CARD_GAP)
        lineAbove = false
    end

    local function placeImage(picture)
        endLine()
        needPlace()
        local frame = acquire("image", content)
        frame:SetFrameLevel(content:GetFrameLevel() + 2)
        frame.texture:SetTexture(picture.texture)
        if type(picture.coords) == "table" then
            frame.texture:SetTexCoord(unpack(picture.coords))
        else
            frame.texture:SetTexCoord(0, 1, 0, 1)
        end
        frame:SetSize(picture.width, picture.height)
        frame:SetPoint("TOPLEFT", CARD_PADDING, -top - 2)
        top = top + picture.height + 10
        lineAbove = false
    end

    local function placeSetting(item)
        local kind = item.kind == "link" and "link" or item.control
        if kind == "execute" then
            if column > 0 then endLine() end
        elseif buttonLeft then
            endLine()
        end
        needPlace()
        local row = acquire(kind, content)
        row:SetFrameLevel(content:GetFrameLevel() + 2)
        row.item = item
        row:Fill(newSetting(item))
        if kind == "execute" then
            local buttonWidth = row:GetWidth()
            if buttonLeft and buttonLeft + buttonWidth > innerWidth then endLine() end
            row:SetPoint("TOPLEFT", CARD_PADDING + (buttonLeft or 0), -top - 4)
            buttonLeft = (buttonLeft or 0) + buttonWidth + 8
            lineAbove = false
            return
        end
        -- a setting whose name doesn't fit in one column gets the whole line
        local wide = columns == 1 or row:NeededWidth() > columnWidth
        if wide and column > 0 then endLine() end
        if column == 0 and lineAbove then
            local line = acquire("line", content)
            line:SetFrameLevel(content:GetFrameLevel() + 2)
            line:SetPoint("TOPLEFT", CARD_PADDING, -top)
            line:SetWidth(innerWidth)
        end
        row:SetPoint("TOPLEFT", CARD_PADDING + column * (columnWidth + COLUMN_GAP), -top)
        row:SetWidth(wide and innerWidth or columnWidth)
        lineAbove = true
        column = column + 1
        if wide or column == columns then
            column = 1
            endLine()
        end
    end

    for _, item in ipairs(items) do
        local kind = item.kind
        if kind == "title" then
            endCard()
            pendingTitle, pendingSubtitle = item.text ~= "" and item.text or nil, nil
        elseif kind == "endCard" then
            endCard()
            pendingTitle, pendingSubtitle = nil, nil
        elseif kind == "subtitle" then
            endLine()
            pendingSubtitle = item.text ~= "" and item.text or nil
        elseif kind == "text" then
            placeText(item.text)
        elseif kind == "image" then
            placeImage(item.picture)
        elseif kind == "break" then
            endLine()
        else
            placeSetting(item)
        end
    end
    endCard()
    return top
end

local scrollPositions = {} -- [path of the open tab] = how far it is scrolled
local openTab

local function updateScrollBar()
    local view, total = scroll:GetHeight(), content:GetHeight()
    local bar = scroll.bar
    local room = total - view
    bar:SetShown(room > 1 and view > 0)
    if room > 1 and view > 0 then
        local height = math.max(24, view * view / total)
        bar.room, bar.travel = room, view - height
        bar:SetHeight(height)
        bar:ClearAllPoints()
        bar:SetPoint("TOPRIGHT", area, "BOTTOMRIGHT", 0, view - bar.travel * scroll:GetVerticalScroll() / room)
    end
end

local function scrollTo(position)
    local room = math.max(0, content:GetHeight() - scroll:GetHeight())
    position = math.max(0, math.min(room, position))
    scroll:SetVerticalScroll(position)
    if openTab then scrollPositions[openTab] = position end
    updateScrollBar()
end

local function createPage()
    scroll = CreateFrame("ScrollFrame", nil, area)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        FlatUI.closeList()
        scrollTo(scroll:GetVerticalScroll() - delta * ROW_HEIGHT * 2)
    end)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(100, 10)
    scroll:SetScrollChild(content)

    local bar = CreateFrame("Button", nil, area)
    bar:SetWidth(8)
    local thumb = FlatUI.fill(bar, "ARTWORK", COLORS.dim)
    thumb:SetAlpha(0.5)
    thumb:SetPoint("TOPRIGHT")
    thumb:SetPoint("BOTTOMRIGHT")
    thumb:SetWidth(4)
    local function cursor()
        local _, y = GetCursorPosition()
        return y / bar:GetEffectiveScale()
    end
    bar:SetScript("OnEnter", function() thumb:SetAlpha(1) end)
    bar:SetScript("OnLeave", function() thumb:SetAlpha(0.5) end)
    bar:SetScript("OnMouseDown", function()
        local from, position = cursor(), scroll:GetVerticalScroll()
        bar:SetScript("OnUpdate", function()
            if bar.travel > 0 then scrollTo(position + (from - cursor()) * bar.room / bar.travel) end
        end)
    end)
    local function letGo() bar:SetScript("OnUpdate", nil) end
    bar:SetScript("OnMouseUp", letGo)
    bar:SetScript("OnHide", letGo)
    scroll.bar = bar
end

-- Draws the page the path leads to in the frame, on its open tab, scrolled to where it was
function drawOptionsPage(frame, path)
    -- not under the mouse: the slider's end draws the page
    if FlatUI.dragging then return end
    area = frame
    if not scroll then createPage() end
    FlatUI.closeList()
    releaseAll()
    shownPath = path
    local strips, items, tabPath = readOptionsPage(path)
    local top = placeTabs(strips)
    openTab = pathKey(tabPath)
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", 0, -top)
    scroll:SetPoint("BOTTOMRIGHT", -SCROLL_ROOM, 0)
    local width = area:GetWidth() - SCROLL_ROOM
    content:SetWidth(width)
    content:SetHeight(math.max(1, placeItems(items, width)))
    scroll:UpdateScrollChildRect()
    scrollTo(scrollPositions[openTab] or 0)
end

function redraw()
    if shownPath and area and area:IsVisible() then refreshOptionsWindow() end
end

function releaseOptionsPage()
    FlatUI.dragging = false
    FlatUI.closeList()
    if scroll then releaseAll() end
    shownPath = nil
end

-- Scrolls to a setting; returns its row, or nil if it isn't on the page
function showOptionRow(option)
    for _, row in ipairs(used) do
        if row.item and row.item.option == option then
            local rowTop, contentTop = row:GetTop(), content:GetTop()
            if rowTop and contentTop then scrollTo(contentTop - rowTop - 60) end
            return row
        end
    end
end
