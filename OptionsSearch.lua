-- Search over the options table (Addon.Options), for the options window (OptionsWindow.lua): finds
-- pages, tabs and settings by name, section, choices, description and the words they had before.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, ipairs, type, pcall, unpack = pairs, ipairs, type, pcall, unpack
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

local function isInline(group)
    return group.inline or group.guiInline or group.dialogInline
end

-- How many keys of a path lead to its page: the group a window shows with its tabs
function optionsPageDepth(path)
    if path[1] == "Tabs" or path[1] == "TrackingIntegrations" then return 2 end
    if path[1] == "Supertracker" and path[2] == "Pointers" and path[3] then return 3 end
    return 1
end

-- What AceConfig passes to an option's functions, as far as ours use it
local function optionInfo(path, count, option)
    local info = { unpack(path, 1, count) }
    info[0] = Addon.CONST.METADATA.NAME
    info.appName, info.options, info.option, info.type = info[0], Addon.Options, option, option.type
    return info
end

local function isHidden(option, path, count)
    local hidden = option.hidden
    if type(hidden) == "function" then
        local ok, result = pcall(hidden, optionInfo(path, count, option))
        return ok and result and true or false
    end
    return hidden == true
end

-- How many keys of the path lead to something shown now: #path = all of it
function visibleOptionDepth(path)
    local option = Addon.Options
    for i = 1, #path do
        option = option.args and option.args[path[i]]
        if not option or isHidden(option, path, i) then return i - 1 end
    end
    return #path
end

------------------------------------------------------------------------------------------------
-- Index: one entry per page, tab and setting, made on the first search
------------------------------------------------------------------------------------------------

local index       -- list of entries
local sharedSwitch -- [path of a source's page or tab] = its "Use shared marker settings" entry
local speechSwitch -- the Speech tab's on/off

local PATH_KEY = "\001"

-- A group's options in the order the window shows them (its keys, and their names as plain text)
function sortedOptionKeys(args, path)
    local keys, orders, names = {}, {}, {}
    for key, option in pairs(args) do
        keys[#keys + 1] = key
        orders[key] = type(option.order) == "number" and option.order or 100
        local name = option.name
        if type(name) == "function" then
            path[#path + 1] = key
            local ok, result = pcall(name, optionInfo(path, #path, option))
            path[#path] = nil
            name = ok and result
        end
        names[key] = plainText(name)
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

local function indexGroup(group, path, where, section)
    local keys, names = sortedOptionKeys(group.args, path)
    local boxSection = section
    local switch -- the last on/off before a setting in its section: most often what shows or hides it
    for _, key in ipairs(keys) do
        local option, name = group.args[key], names[key]
        path[#path + 1] = key
        if option.type == "header" then
            section = joinNames(boxSection, name)
            switch = nil
        elseif option.type == "group" then
            if isInline(option) then
                indexGroup(option, path, where, joinNames(boxSection, name))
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
            if option.type == "toggle" then switch = entry end
            if key == "SpeechEnabled" then
                speechSwitch = entry
            elseif type(key) == "string" and key:find("UseMinimapSettings$") then
                -- (the switch is on the source's General tab: the source is the group above it)
                sharedSwitch[table.concat(path, PATH_KEY, 1, #path - 2)] = entry
            end
        end
        path[#path] = nil
    end
end

local function buildIndex()
    index, sharedSwitch, speechSwitch = {}, {}, nil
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
    local more = math.max(0, #results - limit)
    for i = #results, limit + 1, -1 do results[i] = nil end
    return results, more
end

-- What to show for an entry: itself, or while it is hidden the switch that makes it appear (nil if
-- that isn't known)
function shownOptionFor(entry)
    if visibleOptionDepth(entry.path) == #entry.path then return entry end
    local path = entry.path
    local key = path[#path]
    local function shown(other)
        return other and visibleOptionDepth(other.path) == #other.path and other or nil
    end
    -- everything about speech is hidden while speech is off
    if type(key) == "string" and key:find("^Speech") and not Options.SpeechEnabled then
        return shown(speechSwitch)
    end
    -- a source's own settings are hidden while it uses the shared ones
    for count = #path - 1, 1, -1 do
        local switch = sharedSwitch[table.concat(path, PATH_KEY, 1, count)]
        if switch then
            if switch ~= entry and Options[switch.path[#switch.path]] then return shown(switch) end
            break
        end
    end
    local switch = entry.switch
    while switch do
        if shown(switch) then return switch end
        switch = switch.switch
    end
end
