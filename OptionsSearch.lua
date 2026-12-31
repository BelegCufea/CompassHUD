-- Search over the options table (Addon.Options), for the options window (OptionsWindow.lua): finds
-- pages, tabs and settings by name, section, choices, description and the words they had before.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, ipairs, type, pcall, unpack, tostring = pairs, ipairs, type, pcall, unpack, tostring
local table, math = table, math

-- Words for the same thing: typing one finds the others too. Holds the options' old names (HUD,
-- supertracker, TTA, ...), so they still lead to the renamed settings.
local SAME_WORDS = {
    { "tracked target", "supertracker", "supertracked", "supertrack" },
    { "arrival time", "time to arrive", "tta", "eta" },
    { "waypoint diamond", "re-texture supertracker", "retexture" },
    { "compass", "hud" },
    { "marker", "node" },
    { "icon", "texture" },
    { "name", "title" },
    { "color", "colour" },
    { "opacity", "transparency", "alpha" },
    { "size", "scale" },
    { "strata", "layer" },
    { "keybind", "keybinding", "hotkey" },
    { "speech", "voice", "tts" },
    { "meters", "metres", "yards" },
    { "gathering", "gathermate", "gatherlite", "herbs", "ores" },
}

local PATH_SEPARATOR = " > "

-- Text without the game's color, texture and atlas codes, on one line
local function plainText(text)
    if type(text) ~= "string" then return "" end
    text = text:gsub("|A.-|a", ""):gsub("|T.-|t", ""):gsub("|cn[%w_]+:", "")
        :gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+", " ")
    return (text:gsub("^ ", ""):gsub(" $", ""))
end

------------------------------------------------------------------------------------------------
-- Reading options by AceConfig's rules (also used by OptionsPage.lua)
------------------------------------------------------------------------------------------------

function isInlineGroup(group)
    return group.inline or group.guiInline or group.dialogInline
end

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

-- An option that can't be used now is left out, not greyed out
function isOptionLeftOut(option, path)
    return readOption("hidden", option, path) or readOption("disabled", option, path)
end

-- How many keys of a path lead to its page: the group a window shows with its tabs
function optionsPageDepth(path)
    if path[1] == "Tabs" or path[1] == "TrackingIntegrations" then return 2 end
    if path[1] == "Supertracker" and path[2] == "Pointers" and path[3] then return 3 end
    return 1
end

-- How many keys of the path lead to something shown now: #path = all of it
function visibleOptionDepth(path)
    local option = Addon.Options
    local shownPath = {}
    for i = 1, #path do
        option = option.args and option.args[path[i]]
        if not option then return i - 1 end
        shownPath[i] = path[i]
        if isOptionLeftOut(option, shownPath) then return i - 1 end
    end
    return #path
end

------------------------------------------------------------------------------------------------
-- Index: one entry per page, tab and setting, made on the first search
------------------------------------------------------------------------------------------------

local index       -- list of entries
local sharedSwitch -- [path of a source's page or tab] = its "Use shared marker settings" entry
local pageSwitch  -- [path of a page or tab] = the entry of its on/off (arg.switch)
local speechSwitch -- the Speech tab's on/off

local PATH_KEY = "\001"

-- A group's options in the order the window shows them (its keys, and their names as plain text)
function sortedOptionKeys(args, path)
    local keys, orders, names = {}, {}, {}
    for key, option in pairs(args) do
        keys[#keys + 1] = key
        orders[key] = type(option.order) == "number" and option.order or 100
        path[#path + 1] = key
        names[key] = plainText((readOption("name", option, path)))
        path[#path] = nil
    end
    table.sort(keys, function(a, b)
        local orderA, orderB = orders[a], orders[b]
        if orderA == orderB then
            if names[a] == names[b] then return tostring(a) < tostring(b) end
            return names[a]:upper() < names[b]:upper()
        end
        -- (negative orders come last)
        if (orderA < 0) ~= (orderB < 0) then return orderB < 0 end
        return orderA < orderB
    end)
    return keys, names
end

-- The choices of a dropdown as text (not of font, texture and border lists)
local function choicesText(option)
    local values = option.values
    if type(values) ~= "table" or option.dialogControl then return "" end
    local texts = {}
    for _, text in pairs(values) do
        if type(text) == "string" then texts[#texts + 1] = plainText(text) end
    end
    return table.concat(texts, " ")
end

local function addEntry(option, path, name, where, section)
    local entry = {
        option = option,
        path = { unpack(path) },
        name = name,
        where = where,     -- the pages and tabs leading to it, as shown
        section = section, -- the header or box it is under ("" = none)
        isGroup = option.type == "group",
        inName = name:lower(),
        inSection = section:lower(),
        inChoices = choicesText(option):lower(),
        inDescription = type(option.desc) == "string" and plainText(option.desc):lower() or "",
        inWhere = where:lower(),
    }
    index[#index + 1] = entry
    return entry
end

local function joinNames(a, b)
    if a == "" then return b end
    if b == "" then return a end
    return a .. PATH_SEPARATOR .. b
end

--   outer  for a box: the last on/off before the page's or tab's first header (it may hide the box)
local function indexGroup(group, path, where, section, outer)
    local keys, names = sortedOptionKeys(group.args, path)
    local boxSection = section
    local switch = outer -- the last on/off before a setting in its section: most often what shows or hides it
    local hasHeader = false
    for _, key in ipairs(keys) do
        local option, name = group.args[key], names[key]
        path[#path + 1] = key
        if option.type == "header" then
            section = joinNames(boxSection, name)
            switch, hasHeader = outer, true
        elseif option.type == "group" then
            if isInlineGroup(option) then
                indexGroup(option, path, where, joinNames(boxSection, name), outer)
            else
                local depth = optionsPageDepth(path)
                if #path >= depth then
                    addEntry(option, path, name, where, "")
                end
                -- ("Options", the name of the group with today's main tabs, tells nothing)
                indexGroup(option, path, path[1] == "Tabs" and #path == 1 and "" or joinNames(where, name), "")
            end
        elseif option.type ~= "description" and name ~= "" then
            local entry = addEntry(option, path, name, where, section)
            entry.switch = switch
            if option.type == "toggle" or option.type == "select" and not option.dialogControl then
                switch = entry
                if not hasHeader then outer = entry end
            end
            if type(group.arg) == "table" and group.arg.switch == key and not isInlineGroup(group) then
                pageSwitch[table.concat(path, PATH_KEY, 1, #path - 1)] = entry
            end
            if key == "SpeechEnabled" then
                speechSwitch = entry
            elseif type(key) == "string" and key:find("UseMinimapSettings$") then
                -- (the switch is above the tabs it shows: Markers and Texts, in the same group)
                sharedSwitch[table.concat(path, PATH_KEY, 1, #path - 1)] = entry
            end
        end
        path[#path] = nil
    end
end

local function buildIndex()
    index, sharedSwitch, pageSwitch, speechSwitch = {}, {}, {}, nil
    indexGroup(Addon.Options, {}, "", "")
end

-- The options changed (a source registered late): index them again on the next search
function dropOptionsIndex()
    index = nil
end

------------------------------------------------------------------------------------------------
-- Matching
------------------------------------------------------------------------------------------------

-- Where the text is found, and whether a word starts there. A synonym counts only at a word's start.
local function findWord(haystack, word, onlyStart)
    local position = haystack:find(word, 1, true)
    local found = position ~= nil and not onlyStart
    while position do
        if position == 1 or not haystack:sub(position - 1, position - 1):find("%w") then return true, true end
        position = haystack:find(word, position + 1, true)
    end
    return found, false
end

-- The query as a list of words, each with everything that counts as a match for it
local function queryWords(query)
    query = plainText(query):lower()
    local words = {}
    local function add(word, sameWords)
        local alternatives = { { text = word } }
        if #word >= 4 and word:sub(-1) == "s" then
            alternatives[2] = { text = word:sub(1, -2) }
        end
        for _, other in ipairs(sameWords or {}) do
            if other ~= word then alternatives[#alternatives + 1] = { text = other, synonym = true } end
        end
        words[#words + 1] = alternatives
    end
    -- phrases first ("time to arrive" is one word for us), then single words
    local rest = " " .. query .. " "
    for _, group in ipairs(SAME_WORDS) do
        for _, phrase in ipairs(group) do
            if phrase:find(" ", 1, true) then
                local first, last = rest:find(" " .. phrase .. " ", 1, true)
                if first then
                    add(phrase, group)
                    rest = rest:sub(1, first) .. rest:sub(last)
                end
            end
        end
    end
    for word in rest:gmatch("%S+") do
        local sameWords
        for _, group in ipairs(SAME_WORDS) do
            for _, other in ipairs(group) do
                if other == word or other .. "s" == word then sameWords = group end
            end
        end
        add(word, sameWords)
    end
    return words, query
end

-- field, its weight; the last one (the pages leading there) doesn't count as a match on its own,
-- or a page's name would list everything on the page
local FIELDS = {
    { "inName", 10 }, { "inSection", 7 }, { "inChoices", 5 }, { "inDescription", 3 }, { "inWhere", 2 },
}

local function scoreEntry(entry, words, query)
    local total, own = 0, false
    for _, alternatives in ipairs(words) do
        local best, bestField = 0, nil
        for _, alternative in ipairs(alternatives) do
            for _, field in ipairs(FIELDS) do
                local found, atStart = findWord(entry[field[1]], alternative.text, alternative.synonym)
                if found then
                    local score = field[2] * (atStart and 1 or 0.6) * (alternative.synonym and 0.8 or 1)
                    if score > best then best, bestField = score, field[1] end
                end
            end
        end
        if best == 0 then return nil end
        if bestField ~= "inWhere" then own = true end
        total = total + best
    end
    if not own then return nil end
    local score = total / #words
    if entry.inName == query then score = score + 5 end
    if entry.isGroup then score = score + 1.5 end
    return score
end

-- The same setting of every pointer type is one result
local function foldKey(entry)
    local path = entry.path
    if path[1] == "Supertracker" and path[2] == "Pointers" and #path > 3 then
        return table.concat(path, PATH_KEY, 4)
    end
end

-- Results for the text, best first: { entry, hidden = not shown now, entries = the same setting of
-- several pointer types, best first }. Also returns how many there are beyond the limit.
function searchOptions(text, limit)
    local words, query = queryWords(text)
    if #query < 2 or #words == 0 then return {}, 0 end
    if not index then buildIndex() end

    local found = {}
    for position, entry in ipairs(index) do
        local score = scoreEntry(entry, words, query)
        if score then
            local path = entry.path
            local visible = visibleOptionDepth(path)
            -- a page that isn't there (its addon isn't loaded) is no result
            if visible >= math.min(optionsPageDepth(path), #path) then
                local hidden = visible < #path
                found[#found + 1] = {
                    entry = entry,
                    hidden = hidden,
                    score = score - (hidden and 4 or 0),
                    position = position,
                }
            end
        end
    end
    table.sort(found, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.position < b.position
    end)

    local results, folded = {}, {}
    for _, result in ipairs(found) do
        local key = foldKey(result.entry)
        local first = key and folded[key]
        if first then
            first.entries[#first.entries + 1] = result.entry
        else
            result.entries = { result.entry }
            if key then folded[key] = result end
            results[#results + 1] = result
        end
    end
    -- a hidden setting that no switch shows is left out: most often its addon isn't loaded, and
    -- nothing about an addon that isn't there may be listed (the user's rule)
    local shown, more = {}, 0
    for _, result in ipairs(results) do
        if #shown == limit then
            more = more + 1
        elseif not result.hidden or shownOptionFor(result.entry) then
            shown[#shown + 1] = result
        end
    end
    return shown, more
end

local function isShown(entry)
    return visibleOptionDepth(entry.path) == #entry.path
end

-- Where a switch's value is kept: the table and the key in it (nil = not one of our plain settings).
-- A pointer type's settings are in Options.Pointers: under the key of its group, or, on the page of
-- another addon, the key in the group's 'arg'.
local function switchValue(entry)
    local path = entry.path
    local key = path[#path]
    local values = Options
    local pointers = Options.Pointers or {}
    local group = Addon.Options
    for i = 1, #path - 1 do
        group = group.args[path[i]]
        local pointer = pointers[path[i]] or type(group.arg) == "table" and pointers[group.arg.pointer or ""]
        if pointer then values = pointer end
    end
    -- (a setting of the profile itself, shown among a pointer's)
    if values[key] == nil then values = Options end
    if entry.option.type == "select" and type(values[key]) == "string" or type(values[key]) == "boolean" then
        return values, key
    end
end

-- Would the entry be shown with the switch the other way round (a list: with another choice), and
-- with a second one too? Turns them only for the question (nothing else runs in between, and hidden
-- functions only read).
local function shownWithSwitched(entry, first, second)
    local values, key = switchValue(first)
    if not values then return false end
    local function shown()
        if second then return shownWithSwitched(entry, second) end
        return isShown(entry)
    end
    local now = values[key]
    local result = false
    if type(now) == "boolean" then
        values[key] = not now
        result = shown()
    else
        local choices = readOption("values", first.option, first.path)
        for choice in pairs(type(choices) == "table" and choices or {}) do
            values[key] = choice
            result = result or shown()
        end
    end
    values[key] = now
    return result
end

-- Does the switch decide whether the entry is shown: "hides" = it is shown now and wouldn't be with the
-- switch turned (a list: with some other choice), "shows" = the other way round, nil = neither.
-- For the options window's page, which puts a setting under its switch (OptionsPage.lua). Entries here
-- are any { option, path }; the choices of a list are kept in the switch, so use it for one drawing only.
function switchEffect(entry, switch)
    if not isShown(entry) then
        return shownWithSwitched(entry, switch) and "shows" or nil
    end
    local values, key = switchValue(switch)
    if not values then return nil end
    local now = values[key]
    local hides = false
    if type(now) == "boolean" then
        values[key] = not now
        hides = not isShown(entry)
    else
        if not switch.choices then
            local choices = readOption("values", switch.option, switch.path)
            switch.choices = type(choices) == "table" and choices or {}
        end
        for choice in pairs(switch.choices) do
            values[key] = choice
            if not isShown(entry) then
                hides = true
                break
            end
        end
    end
    values[key] = now
    return hides and "hides" or nil
end

-- What to show for an entry: itself, or while it is hidden the switch that makes it appear (nil if
-- no switch near it does, e.g. because an addon isn't loaded)
function shownOptionFor(entry, depth)
    if isShown(entry) then return entry end
    depth = depth or 1 -- how many switches deep: one can be hidden by another
    if depth > 3 then return nil end
    local path = entry.path
    -- its page or tab is off: that on/off comes first, if the setting can be reached with it on
    for count = 1, #path - 1 do
        local page = pageSwitch[table.concat(path, PATH_KEY, 1, count)]
        if page and page ~= entry then
            local values, key = switchValue(page)
            if values and values[key] == false and isShown(page) then
                values[key] = true
                local found = shownOptionFor(entry, depth)
                values[key] = false
                return found and page or nil
            end
        end
    end
    -- the switches that could: the ones above it in its section, "Use shared marker settings" of its
    -- source, text to speech
    local switches = {}
    local function add(switch)
        if switch and switch ~= entry then switches[#switches + 1] = switch end
    end
    local switch = entry.switch
    while switch do
        add(switch)
        switch = switch.switch
    end
    for count = #path - 1, 1, -1 do
        switch = sharedSwitch[table.concat(path, PATH_KEY, 1, count)]
        if switch then
            add(switch)
            break
        end
    end
    add(speechSwitch)
    for _, candidate in ipairs(switches) do
        if shownWithSwitched(entry, candidate) then return shownOptionFor(candidate, depth + 1) end
    end
    -- two switches in the way: the one that can be reached now comes first
    for i, first in ipairs(switches) do
        for j, second in ipairs(switches) do
            if i ~= j and isShown(first) and shownWithSwitched(entry, first, second) then return first end
        end
    end
end
