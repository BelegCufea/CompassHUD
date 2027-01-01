-- Draws one page of the options (a group of Addon.Options) in the options window: its tabs, cards and
-- settings, with the controls of OptionsControls.lua. Reads the same AceConfig tables as Ace3's own
-- windows, by AceConfig's rules (inherited get/set/hidden, method names, info), but lays them out its
-- own way: a header or an inline group is a card, settings stand in two columns, the options' 'width'
-- is not used, and an option that can't be used now is left out.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local ipairs, type, unpack, select = ipairs, type, unpack, select
local math, table = math, table

local COLORS = FlatUI.colors
local ROW_HEIGHT = FlatUI.rowHeight
local PATH_KEY = "\001"

local TAB_HEIGHT = 30
local TITLE_ABOVE_PAGE = 21 -- from the page's top up to the middle of its title (OptionsWindow.lua)
local CARD_PADDING = 14
local CARD_GAP = 12
local COLUMN_GAP = 32
local TWO_COLUMNS_FROM = 620 -- a narrower page has one column
local SCROLL_ROOM = 12       -- kept free on the right for the scroll bar
local SMALL_PICTURE = 48     -- a bigger picture gets a line of its own
local HALF_CARD_SETTINGS = 10 -- a card with more settings always has the page's whole width
local CHILD_INDENT = 18      -- settings under their switch
local CHILD_TEXT = { 0.663, 0.714, 0.780, 1 } -- #A9B6C7: their names

-- (readOption, isOptionLeftOut, isInlineGroup, sortedOptionKeys: OptionsSearch.lua)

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
--   { kind = "title", text, switch, wide }  starts a card; switch = the on/off in its line (a setting
--                                     item), wide = never beside another card (a group's arg.wide)
--   { kind = "subtitle", text, switch }  a heading inside a card
--   { kind = "text", text }           an explanation
--   { kind = "image", texture, coords, width, height }
--   { kind = "break" }                the next setting starts a new line
--   { kind = "endCard" }
--   { kind = "setting", control, option, path, name, item (one choice of a multiselect) }
--   { kind = "link", path, name }     another page
--   { kind = "left", option, path }   a setting that is hidden now (nestItems takes it out)
-- A setting or text that a switch before it in its card shows or hides is in that switch's 'children'
-- instead of the list; 'more' = how many the switch hides now.
------------------------------------------------------------------------------------------------

local CONTROL_TYPES = {
    toggle = true, range = true, select = true, color = true, input = true, execute = true, keybinding = true,
}

-- The name of an experimental setting (arg.warning)
local function warningName(name)
    return WARNING_ICON .. " " .. WARNING_COLOR .. name .. "|r"
end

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

-- The on/off a header or titled box has in its line (arg = { switch = key }, hideSwitchedOff in
-- Options.lua), as a setting item named like the title; nil without one
local function titleSwitch(option, args, path, name)
    local key = type(option.arg) == "table" and option.arg.switch
    local switch = key and args[key]
    if not switch then return nil end
    local switchPath = { unpack(path) }
    switchPath[#switchPath + 1] = key
    if isOptionLeftOut(switch, switchPath) then return nil end
    return { kind = "setting", control = "toggle", option = switch, path = switchPath, name = name }
end

-- The title line of a page or tab with an on/off of its own (addPageSwitch in Options.lua):
-- { switch, beside }, beside = the setting on the right of it, if any; nil for a group without one
local function readTitleLine(group, path)
    local name = readOption("name", group, path)
    local switch = titleSwitch(group, group.args, path, type(name) == "string" and name or "")
    if not switch then return nil end
    local line = { switch = switch }
    local key = group.arg.beside
    local option = key and group.args[key]
    if option then
        local optionPath = { unpack(path) }
        optionPath[#optionPath + 1] = key
        if not isOptionLeftOut(option, optionPath) then
            line.beside = {
                kind = "setting", control = option.type, option = option, path = optionPath,
                name = readOption("name", option, optionPath),
            }
        end
    end
    return line
end

-- A hidden setting, or all of a hidden box's
local function addLeft(items, option, path)
    if CONTROL_TYPES[option.type] then
        if option.type == "execute" then return end -- (a button is no setting: not counted)
        items[#items + 1] = { kind = "left", option = option, path = path }
    elseif option.type == "group" and isInlineGroup(option) then
        for key, inner in pairs(option.args) do
            local innerPath = { unpack(path) }
            innerPath[#innerPath + 1] = key
            addLeft(items, inner, innerPath)
        end
    end
end

-- boxes = how many titled boxes the group is in already; everything in a box is inline, as in Ace3
local function addItems(items, group, path, boxes, inBox)
    local keys = sortedOptionKeys(group.args, path)
    local inTitle = {} -- the toggles that stand in a title's line
    if type(group.arg) == "table" and group.arg.switch then
        inTitle[group.arg.switch] = true
        if group.arg.beside then inTitle[group.arg.beside] = true end
    end
    for _, option in pairs(group.args) do
        if option.type == "header" and type(option.arg) == "table" and option.arg.switch then
            inTitle[option.arg.switch] = true
        end
    end
    local picture -- a small picture without a text: goes with the setting after it
    local function placePicture()
        if picture then items[#items + 1] = { kind = "setting", control = "picture", name = "", picture = picture } end
        picture = nil
    end
    for _, key in ipairs(keys) do
        local option = group.args[key]
        local optionPath = { unpack(path) }
        optionPath[#optionPath + 1] = key
        if inTitle[key] then
            placePicture()
        elseif isOptionLeftOut(option, optionPath) then
            addLeft(items, option, optionPath)
        else
            local name = readOption("name", option, optionPath)
            name = type(name) == "string" and name or ""
            local kind = option.type
            if kind == "group" then
                placePicture()
                if inBox or isInlineGroup(option) then
                    local titled = name ~= ""
                    if titled then
                        items[#items + 1] = {
                            kind = boxes > 0 and "subtitle" or "title", text = name,
                            switch = titleSwitch(option, option.args, optionPath, name),
                            wide = type(option.arg) == "table" and option.arg.wide or nil,
                            center = type(option.arg) == "table" and option.arg.center or nil,
                        }
                    end
                    addItems(items, option, optionPath, boxes + (titled and 1 or 0), true)
                    if titled and boxes == 0 then items[#items + 1] = { kind = "endCard" } end
                elseif group.childGroups ~= "tab" and group.childGroups ~= "select" then
                    items[#items + 1] = { kind = "link", name = name, path = optionPath }
                end
            elseif kind == "header" then
                placePicture()
                items[#items + 1] = {
                    kind = boxes > 0 and "subtitle" or "title", text = name,
                    switch = titleSwitch(option, group.args, path, name),
                }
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
                    items[#items + 1] = { kind = "text", text = text, option = option, path = optionPath }
                else
                    items[#items + 1] = { kind = "break" }
                end
            elseif kind == "multiselect" then
                placePicture()
                -- (the warning mark once, not on every choice)
                local warning = type(option.arg) == "table" and option.arg.warning
                items[#items + 1] = { kind = "subtitle", text = warning and warningName(name) or name }
                local values = readOption("values", option, optionPath)
                for _, choice in ipairs(FlatUI.listItems(type(values) == "table" and values or {}, readOption("sorting", option, optionPath))) do
                    items[#items + 1] = {
                        kind = "setting", control = "toggle", option = option, path = optionPath,
                        name = choice.text, choice = choice.value,
                    }
                end
            elseif CONTROL_TYPES[kind] then
                if picture and kind ~= "select" then placePicture() end
                -- (arg.opens: a line that opens another page, with or without that page's on/off)
                local opens = type(option.arg) == "table" and option.arg.opens
                items[#items + 1] = {
                    kind = "setting", control = opens and "feature" or kind, option = option, path = optionPath,
                    name = name, picture = picture, opens = opens or nil, wide = opens and true or nil,
                }
                picture = nil
            end
        end
    end
    placePicture()
end

-- Puts every setting that depends on a switch before it (an on/off or a list, in the same card) under
-- that switch, the nearest one if there are several. Returns the new list.
local function nestItems(items)
    local result = {}
    local switches = {} -- the ones in this card so far
    local pageSwitches = {} -- the ones in cards without a title
    local title         -- the card's title: counts its settings, shown or not ('size')
    local pendingBreak = false
    local function parentOf(item, effect)
        -- (only a function can depend on a switch)
        if not item.option or item.choice ~= nil then return nil end
        -- (arg.flat: stays beside its switch)
        if type(item.option.arg) == "table" and item.option.arg.flat then return nil end
        if type(item.option.hidden) ~= "function" and item.kind ~= "left" then return nil end
        for i = #switches, 1, -1 do
            if switchEffect(item, switches[i]) == effect then return switches[i] end
        end
        -- hidden with its whole card: by a switch in a card without a title, e.g. at the page's top
        if item.kind == "left" then
            for _, switch in ipairs(pageSwitches) do
                if switchEffect(item, switch) == effect then return switch end
            end
        end
    end
    for _, item in ipairs(items) do
        local kind = item.kind
        if kind == "title" or kind == "subtitle" or kind == "endCard" then
            switches, pendingBreak = {}, false
            if kind == "title" then
                title = item
                title.size = 0
            elseif kind == "endCard" then
                title = nil
            end
            result[#result + 1] = item
        elseif kind == "break" then
            pendingBreak = true
        elseif kind == "left" then
            if title then title.size = title.size + 1 end
            local parent = parentOf(item, "shows")
            if parent and parent.control == "toggle" then parent.more = (parent.more or 0) + 1 end
        else
            if title then title.size = title.size + 1 end
            local parent = (kind == "text" or kind == "setting" and item.control ~= "execute") and parentOf(item, "hides")
            if parent then
                parent.children = parent.children or {}
                table.insert(parent.children, item)
            else
                if pendingBreak then result[#result + 1] = { kind = "break" } end
                result[#result + 1] = item
            end
            pendingBreak = false
            if item.option and item.choice == nil and isSwitchOption(item.option) then
                switches[#switches + 1] = item
                if not title then pageSwitches[#pageSwitches + 1] = item end
            end
        end
    end
    return result
end

-- The visible tabs of a group: { { key, name } }, or nil if it has none
local function readTabs(group, path)
    if group.childGroups ~= "tab" and group.childGroups ~= "select" then return nil end
    local tabs = {}
    for _, key in ipairs((sortedOptionKeys(group.args, path))) do
        local option = group.args[key]
        if option.type == "group" and not isInlineGroup(option) then
            local tabPath = { unpack(path) }
            tabPath[#tabPath + 1] = key
            if not isOptionLeftOut(option, tabPath) then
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
            if child and child.type == "group" and not isInlineGroup(child) then
                selectedTabs[pathKey(parentPath)] = key
            end
        end
        group = group.args and group.args[key]
        if not group then return end
        parentPath[#parentPath + 1] = key
    end
end

-- The key of the tab that opens (or would, of a page not looked at yet) in the group the path leads to
function selectedOptionTab(path)
    local key = selectedTabs[pathKey(path)]
    if key then return key end
    local group = Addon.Options
    for _, step in ipairs(path) do
        group = group.args and group.args[step]
        if not group then return nil end
    end
    return type(group.arg) == "table" and group.arg.firstTab or nil
end

-- What the page shows now: its rows of tabs ({ path, tabs, selected }, or { line } = the title line of the
-- tab above it), its items, the path of the tab that is open, and the page's own title line
function readOptionsPage(path)
    local group = Addon.Options
    for _, key in ipairs(path) do group = group.args[key] end
    path = { unpack(path) }
    local strips, items = {}, {}
    local titleLine = readTitleLine(group, path)
    -- tabs and title lines below settings (e.g. the switch that shows them) scroll with the page
    local function addStrip(strip)
        for _, item in ipairs(items) do
            if item.kind ~= "left" and item.kind ~= "break" then
                items[#items + 1] = { kind = "endCard" }
                items[#items + 1] = { kind = "tabs", strip = strip }
                return
            end
        end
        strips[#strips + 1] = strip
    end
    local onPage = true
    while true do
        local line = not onPage and readTitleLine(group, path)
        if line then addStrip({ line = line }) end
        onPage = false
        addItems(items, group, path, 0, false)
        local tabs = readTabs(group, path)
        if not tabs then break end
        local key = selectedOptionTab(path)
        local selected = tabs[1].key
        for _, tab in ipairs(tabs) do
            if tab.key == key then selected = key end
        end
        -- (arg.chooser: a setting on the page chooses the group, instead of tabs)
        if not (type(group.arg) == "table" and group.arg.chooser) then
            addStrip({ path = { unpack(path) }, tabs = tabs, selected = selected })
        end
        path[#path + 1] = selected
        group = group.args[selected]
    end
    return strips, nestItems(items), path, titleLine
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
            FlatUI.ask(type(validate) == "string" and validate or option.usage or ("Enter a valid value for " .. item.name .. "."))
            return
        end
    end
    local function apply()
        readOption(option.type == "execute" and "func" or "set", option, path, unpack(values, 1, count))
        -- (a slider being dragged and an open color picker keep their controls: drawn again at the end)
        if option.type ~= "color" then redraw() end
    end
    local confirm, failed = readOption("confirm", option, path, unpack(values, 1, count))
    -- (whether to ask isn't known: nothing is changed)
    if failed == READ_FAILED then return end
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
    if item.opens then
        local detail = option.arg.detail
        setting.detail = type(detail) == "function" and detail() or detail
        setting.caption = option.arg.caption
        setting.open = function() FlatUI.openPath(item.opens) end
        setting.hasSwitch = option.type == "toggle"
        if not setting.hasSwitch then setting.desc = nil end -- (its detail says the same)
    end
    if item.unnamed then
        setting.title, setting.name = item.name, ""
    else
        local name = item.name
        -- (arg.warning: experimental, or worth a second thought; the tooltip says why)
        if type(option.arg) == "table" and option.arg.warning and item.choice == nil then
            name = warningName(name)
        end
        if item.more then
            name = ("%s   |cff8e9caf+%d %s|r"):format(name, item.more, item.more == 1 and "setting" or "settings")
        end
        if name ~= item.name then
            setting.title, setting.name = item.name, name -- (title = the tooltip's, only the name)
        end
    end
    if type(setting.desc) ~= "string" then setting.desc = nil end
    if option.type == "select" then
        local values = readOption("values", option, path)
        setting.items = FlatUI.listItems(type(values) == "table" and values or {},
            readOption("sorting", option, path), option.dialogControl, type(option.arg) == "table" and option.arg.icons)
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
    childLine = function(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame:SetWidth(2)
        FlatUI.fill(frame, "ARTWORK", COLORS.cyan, 0.7):SetAllPoints()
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

-- An item's row of controls, in the scrolled content or the 'parent'. The label of a setting under a
-- switch is a little dimmer.
local function newRow(item, isChild, parent)
    parent = parent or content
    local row = acquire(item.kind == "link" and "link" or item.control, parent)
    row:SetFrameLevel(parent:GetFrameLevel() + 2)
    row.item = item
    row:Fill(newSetting(item))
    if item.control ~= "execute" then
        row.label:SetTextColor(unpack(isChild and CHILD_TEXT or COLORS.text))
        row.label:SetFont((row.label:GetFont()), 13, "")
    end
    return row
end

-- The on/off and what is beside it, in the page's own title line
local function placePageLine(line, title)
    line.switch.unnamed = true -- the title is its name
    local row = newRow(line.switch, false, title:GetParent())
    row:SetPoint("LEFT", title, "RIGHT")
    row:SetWidth(row:NeededWidth())
    if line.beside then
        row = newRow(line.beside, false, title:GetParent())
        row:SetPoint("RIGHT", area, "TOPRIGHT", -SCROLL_ROOM, TITLE_ABOVE_PAGE)
        row:SetWidth(row:NeededWidth())
    end
end

-- The same for a tab: its name with the on/off, and what is beside it on the right
local function placeTabLine(line, parent, top, width)
    local row = newRow(line.switch, false, parent)
    row.label:SetTextColor(unpack(COLORS.gold))
    row.label:SetFont((row.label:GetFont()), 14, "")
    row:SetPoint("TOPLEFT", 0, -top)
    row:SetWidth(row:NeededWidth() + 12) -- (for the bigger letters)
    if line.beside then
        row = newRow(line.beside, false, parent)
        row:SetWidth(row:NeededWidth())
        row:SetPoint("TOPRIGHT", parent, "TOPLEFT", width, -top)
    end
end

-- Draws rows of tabs and title lines in the frame from 'top' down; returns where the next thing goes
local function placeTabs(strips, parent, top, width)
    for _, strip in ipairs(strips) do
        local left = 0
        if strip.line then
            placeTabLine(strip.line, parent, top + 2, width)
            top = top + ROW_HEIGHT + 4
        end
        for _, tab in ipairs(strip.tabs or {}) do
            local button = acquire("tab", parent)
            button:SetFrameLevel(parent:GetFrameLevel() + 2)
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
                stopFindingOption() -- (going elsewhere by hand, OptionsWindow.lua)
                selectedTabs[pathKey(strip.path)] = tab.key
                redraw()
            end)
            left = left + button:GetWidth() + 24
        end
        if strip.tabs then
            local line = acquire("line", parent)
            line:SetPoint("TOPLEFT", 0, -top - TAB_HEIGHT)
            line:SetWidth(width)
            top = top + TAB_HEIGHT + 4
        end
    end
    return #strips > 0 and top + 8 or top
end

-- The items as the page's blocks, from top to bottom:
--   { text }                              an explanation on the page itself (before the first card)
--   { strip }                             a row of tabs
--   { title, switch, size, items = {} }   a card
-- A card with nothing in it is left out, but a title with an on/off is a card of its own.
local function readBlocks(items)
    local blocks = {}
    local card
    local function finish()
        if card then
            local filled = card.switch
            for _, item in ipairs(card.items) do
                if item.kind ~= "subtitle" and item.kind ~= "break" or item.switch then filled = true end
            end
            if filled then blocks[#blocks + 1] = card end
        end
        card = nil
    end
    for _, item in ipairs(items) do
        local kind = item.kind
        if kind == "title" then
            finish()
            card = { title = item.text ~= "" and item.text or nil, switch = item.switch, size = item.size, wide = item.wide, center = item.center, items = {} }
        elseif kind == "endCard" then
            finish()
        elseif kind == "tabs" then
            finish()
            blocks[#blocks + 1] = { strip = item.strip }
        elseif kind == "text" and not card then
            blocks[#blocks + 1] = { text = item }
        else
            card = card or { items = {} }
            table.insert(card.items, item)
        end
    end
    finish()
    return blocks
end

-- Makes the rows of an item and of what is under it (item.row). Returns the width they need.
local function makeRows(item, isChild)
    if item.kind == "text" then return 0 end
    item.row = newRow(item, isChild)
    local needed = item.row:NeededWidth()
    for _, child in ipairs(item.children or {}) do
        needed = math.max(needed, makeRows(child, true) + CHILD_INDENT)
    end
    return needed
end

local function placeText(text, left, top, width, center)
    local frame = acquire("text", content)
    frame:SetFrameLevel(content:GetFrameLevel() + 2)
    frame.text:SetJustifyH(center and "CENTER" or "LEFT")
    frame.text:SetWidth(width)
    frame.text:SetText(text)
    local height = frame.text:GetStringHeight()
    frame:SetSize(width, height)
    frame:SetPoint("TOPLEFT", left, -top)
    return height
end

-- A setting with the ones under it, on a cyan line from its name down. Returns the height.
local function placeRows(item, left, top, width)
    if item.kind == "text" then return placeText(item.text, left, top + 4, width) + 12 end
    item.row:SetPoint("TOPLEFT", left, -top)
    item.row:SetWidth(width)
    if not item.children then return ROW_HEIGHT end
    local height = ROW_HEIGHT
    for _, child in ipairs(item.children) do
        height = height + placeRows(child, left + CHILD_INDENT, top + height, width - CHILD_INDENT)
    end
    local line = acquire("childLine", content)
    line:SetFrameLevel(content:GetFrameLevel() + 2)
    line:SetPoint("TOPLEFT", left + 4, -top - ROW_HEIGHT + 2)
    line:SetHeight(height - ROW_HEIGHT - 4)
    return height + 6
end

-- A title or subtitle with its on/off: the whole line is the switch
local function placeTitleSwitch(switch, size, left, top, width)
    local row = newRow(switch)
    row.label:SetTextColor(unpack(COLORS.gold))
    row.label:SetFont((row.label:GetFont()), size, "")
    row:SetPoint("TOPLEFT", left, -top)
    row:SetWidth(width)
end

-- Makes a card's rows, and decides whether it can stand beside another one: it has a title, not too
-- many settings (the hidden ones count, so a switch doesn't move the cards), and each fits.
local function makeCard(card, halfWidth)
    local fits = card.title ~= nil and not card.wide and (card.size or 0) <= HALF_CARD_SETTINGS
    for _, item in ipairs(card.items) do
        if item.kind == "setting" or item.kind == "link" then
            item.needed = makeRows(item)
            if item.wide or item.needed > halfWidth - 2 * CARD_PADDING then fits = false end
        elseif item.kind == "image" and item.picture.width > halfWidth - 2 * CARD_PADDING then
            fits = false
        end
    end
    card.fitsHalf = fits
end

-- Draws a card; returns its height
local function placeCard(card, cardLeft, cardTop, width, columns)
    local top = cardTop + CARD_PADDING - 4
    local left = cardLeft + CARD_PADDING
    local innerWidth = width - 2 * CARD_PADDING
    local columnWidth = (innerWidth - (columns - 1) * COLUMN_GAP) / columns
    local column, lineHeight = 0, 0 -- the next free one in the current line, and the line's height
    local buttonLeft                -- where the next button in a line of buttons goes
    local lineAbove = false         -- the last thing in the card is a line of settings
    local pendingSubtitle           -- a subtitle whose settings are all hidden isn't shown

    local buttons = {}              -- the buttons in the current line: { row, x, y }

    local function endLine()
        if card.center and buttonLeft then
            -- (known only now: how wide the line of buttons is; 8 = the gap after the last one)
            local indent = math.floor((innerWidth - (buttonLeft - 8)) / 2)
            for _, button in ipairs(buttons) do
                button.row:SetPoint("TOPLEFT", button.x + indent, button.y)
            end
        end
        buttons = {}
        if column > 0 or buttonLeft then
            top = top + (buttonLeft and ROW_HEIGHT + 4 or lineHeight)
            column, lineHeight, buttonLeft = 0, 0, nil
        end
    end
    local function placeSubtitle()
        if not pendingSubtitle then return end
        local subtitle = acquire("subtitle", content)
        subtitle.text:SetText(pendingSubtitle)
        subtitle:SetPoint("TOPLEFT", left, -top)
        subtitle:SetSize(innerWidth, 34)
        subtitle:SetFrameLevel(content:GetFrameLevel() + 2)
        top = top + 34
        pendingSubtitle, lineAbove = nil, false
    end

    if card.switch then
        placeTitleSwitch(card.switch, 14, left, top - 3, innerWidth)
        top = top + 28
    elseif card.title then
        local title = acquire("title", content)
        title.text:SetText(card.title)
        title.text:SetJustifyH(card.center and "CENTER" or "LEFT")
        title:SetPoint("TOPLEFT", left, -top)
        title:SetSize(innerWidth, 26)
        title:SetFrameLevel(content:GetFrameLevel() + 2)
        top = top + 28
    end

    for _, item in ipairs(card.items) do
        local kind = item.kind
        if kind == "subtitle" then
            endLine()
            pendingSubtitle = item.text ~= "" and item.text or nil
            if item.switch then
                placeTitleSwitch(item.switch, 13, left, top + 4, innerWidth)
                top = top + 38
                pendingSubtitle, lineAbove = nil, false
            end
        elseif kind == "break" then
            endLine()
        elseif kind == "text" then
            endLine()
            placeSubtitle()
            top = top + placeText(item.text, left, top + 4, innerWidth, card.center) + 12
            lineAbove = false
        elseif kind == "image" then
            endLine()
            placeSubtitle()
            local picture = item.picture
            local frame = acquire("image", content)
            frame:SetFrameLevel(content:GetFrameLevel() + 2)
            frame.texture:SetTexture(picture.texture)
            if type(picture.coords) == "table" then
                frame.texture:SetTexCoord(unpack(picture.coords))
            else
                frame.texture:SetTexCoord(0, 1, 0, 1)
            end
            -- (a picture wider than the card, in a narrow window, is made smaller)
            local pictureScale = math.min(1, innerWidth / picture.width)
            local pictureHeight = picture.height * pictureScale
            local pictureWidth = picture.width * pictureScale
            frame:SetSize(pictureWidth, pictureHeight)
            -- (whole pixels, or a centered picture looks blurred)
            local indent = card.center and math.floor((innerWidth - pictureWidth) / 2) or 0
            frame:SetPoint("TOPLEFT", left + indent, -top - 2)
            top = top + pictureHeight + 10
            lineAbove = false
        elseif item.control == "execute" then
            if column > 0 then endLine() end
            placeSubtitle()
            local buttonWidth = item.row:GetWidth()
            if buttonLeft and buttonLeft + buttonWidth > innerWidth then endLine() end
            item.row:SetPoint("TOPLEFT", left + (buttonLeft or 0), -top - 4)
            buttons[#buttons + 1] = { row = item.row, x = left + (buttonLeft or 0), y = -top - 4 }
            buttonLeft = (buttonLeft or 0) + buttonWidth + 8
            lineAbove = false
        else
            if buttonLeft then endLine() end
            placeSubtitle()
            -- a setting whose name doesn't fit in one column gets the whole line
            local wide = columns == 1 or item.wide or item.needed > columnWidth
            if wide and column > 0 then endLine() end
            if column == 0 and lineAbove then
                local line = acquire("line", content)
                line:SetFrameLevel(content:GetFrameLevel() + 2)
                line:SetPoint("TOPLEFT", left, -top)
                line:SetWidth(innerWidth)
            end
            local height = placeRows(item, left + column * (columnWidth + COLUMN_GAP), top,
                wide and innerWidth or columnWidth)
            lineHeight = math.max(lineHeight, height)
            lineAbove = true
            column = column + 1
            if wide or column == columns then endLine() end
        end
    end
    endLine()
    top = top + CARD_PADDING - 4

    local frame = acquire("card", content)
    frame:SetPoint("TOPLEFT", cardLeft, -cardTop)
    frame:SetSize(width, top - cardTop)
    frame:SetFrameLevel(content:GetFrameLevel() + 1)
    return top - cardTop
end

-- Places the items from top to bottom; returns the height they take. Small cards that follow each
-- other stand in two columns, the first left, the second right, and so on.
local function placeItems(items, width)
    local top = 0
    local columns = width >= TWO_COLUMNS_FROM and 2 or 1
    local halfWidth = (width - CARD_GAP) / 2
    local blocks = readBlocks(items)
    for _, block in ipairs(blocks) do
        if block.items then makeCard(block, columns == 2 and halfWidth or 0) end
    end
    local i = 1
    while i <= #blocks do
        local block = blocks[i]
        if block.text then
            top = top + placeText(block.text.text, 0, top, width) + CARD_GAP
        elseif block.strip then
            top = placeTabs({ block.strip }, content, top, width)
        elseif block.fitsHalf and blocks[i + 1] and blocks[i + 1].fitsHalf then
            local tops = { top, top }
            local side = 1
            while blocks[i] and blocks[i].fitsHalf do
                local left = side == 1 and 0 or halfWidth + CARD_GAP
                tops[side] = tops[side] + placeCard(blocks[i], left, tops[side], halfWidth, 1) + CARD_GAP
                side = 3 - side
                i = i + 1
            end
            top = math.max(tops[1], tops[2])
            i = i - 1
        else
            top = top + placeCard(block, 0, top, width, columns) + CARD_GAP
        end
        i = i + 1
    end
    return top
end

local scrollPositions = {} -- [path of the open tab] = how far it is scrolled
local openTab
local openTabPath

-- The path of the open tab (or of the page, without tabs); nil while no page is drawn
function openOptionsTab()
    return shownPath and openTabPath
end

local function createPage()
    scroll = FlatUI.scrollFrame(area, ROW_HEIGHT * 2, SCROLL_ROOM, function(position)
        if openTab then scrollPositions[openTab] = position end
    end)
    content = scroll.content
end

-- Draws the page the path leads to in the frame, on its open tab, scrolled to where it was
--   title  the font string with the page's name, above the frame: the page's on/off goes next to it
function drawOptionsPage(frame, path, title)
    -- not under the mouse: the slider's end draws the page
    if FlatUI.dragging then return end
    area = frame
    if not scroll then createPage() end
    FlatUI.closeList()
    releaseAll()
    shownPath = path
    local strips, items, tabPath, titleLine = readOptionsPage(path)
    local width = area:GetWidth() - SCROLL_ROOM
    if titleLine then placePageLine(titleLine, title) end
    local top = placeTabs(strips, area, 0, width)
    openTab, openTabPath = pathKey(tabPath), { unpack(tabPath) }
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", 0, -top)
    scroll:SetPoint("BOTTOMRIGHT", -SCROLL_ROOM, 0)
    content:SetWidth(width)
    content:SetHeight(math.max(1, placeItems(items, width)))
    scroll:UpdateScrollChildRect()
    scroll:ScrollTo(scrollPositions[openTab] or 0)
end

function redraw()
    if shownPath and area and area:IsVisible() then refreshOptionsWindow() end
end

function releaseOptionsPage()
    FlatUI.dragging = false
    cancelOptionDialogs()
    if scroll then releaseAll() end
    shownPath = nil
end

-- Scrolls to a setting; returns its row, or nil if it isn't on the page
function showOptionRow(option)
    for _, row in ipairs(used) do
        if row.item and row.item.option == option then
            local rowTop, contentTop = row:GetTop(), content:GetTop()
            -- (one in a title line is always in view)
            if rowTop and contentTop and row:GetParent() == content then scroll:ScrollTo(contentTop - rowTop - 60) end
            return row
        end
    end
end
