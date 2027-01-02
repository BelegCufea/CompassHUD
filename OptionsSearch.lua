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
    -- (before the groups with a part of it)
    { "track the marker you face", "toggle supertracking for minimap icon" },
    { "tracked target", "supertracker", "supertracked", "supertrack" },
    { "tracking key", "supertrack keybind", "supertracker keybinding" },
    { "track with the key", "use supertracker keybinding" },
    { "arrival time", "time to arrive", "tta", "eta" },
    { "waypoint diamond", "re-texture supertracker", "retexture" },
    { "map pin", "re-texture supertracker" },
    { "minimap button", "minimap icon" },
    { "text visibility angle", "texts visibility angle" },
    { "faced marker opacity", "opacity of visible texts" },
    { "fade starts at", "full opacity within" },
    { "dim after", "ease off after" },
    { "dim to", "ease down to" },
    { "decimal places", "decimal points" },
    { "degree interval", "degrees interval" },
    { "tick position", "ticks position" },
    { "show north as", "display north as" },
    { "text overlaps", "over other texts" },
    { "nearby icon", "take over" },
    { "directions", "custom hud" },
    { "arrow at the edge", "out-of-hud indicator", "out-of-hud" },
    { "edge", "stay on hud" },
    { "when the compass shows", "visibility state" },
    { "default marker font", "pointer font" },
    { "name width", "title width" },
    { "compass", "hud" },
    { "marker", "node" },
    { "icon", "texture" },
    { "name", "title" },
    { "color", "colour" },
    { "opacity", "transparency", "alpha" },
    { "size", "scale" },
    { "strata", "layer" },
    { "position", "move" },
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

-- True while a setting is changed only to ask what that would show (withValue)
optionProbe = false

function isInlineGroup(group)
    return group.inline or group.guiInline or group.dialogInline
end

-- What a group passes down to everything in it
local INHERITED = { get = true, set = true, func = true, confirm = true, validate = true, disabled = true, hidden = true }
-- Texts: a string is the value itself, for the others it is the name of the handler's method
local LITERAL = { name = true, desc = true, confirmText = true, usage = true, image = true, width = true, fontSize = true }

-- The second result of readOption("confirm") after an error: not the same as "don't ask"
READ_FAILED = {}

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
        if optionProbe then error(results[2], 0) end -- (to withValue: the answer isn't known)
        geterrorhandler()(results[2])
        return nil, member == "confirm" and READ_FAILED or nil
    end
    return unpack(results, 2, 6)
end

-- An option that can't be used now is left out, not greyed out
function isOptionLeftOut(option, path)
    return readOption("hidden", option, path) or readOption("disabled", option, path)
end

-- How many keys of a path lead to its page: the group a window shows with its tabs
function optionsPageDepth(path)
    return path[1] == "Addons" and 2 or 1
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
local entryAt     -- [path] = its entry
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
-- arg.findChoices: they are given by a function of ours, asked when the index is built
local function choicesText(option)
    local values = option.values
    if type(values) == "function" and type(option.arg) == "table" and option.arg.findChoices then
        local ok, list = pcall(values)
        values = ok and list
    end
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
    entryAt[table.concat(path, PATH_KEY)] = entry
    return entry
end

-- The gates with one more: a switch that has to be on (or, 'shared', off) for what is behind it to show
local function addGate(gates, path, key, shared)
    local more = { unpack(gates) }
    more[#more + 1] = { key = (#path > 0 and table.concat(path, PATH_KEY) .. PATH_KEY or "") .. key, shared = shared }
    return more
end

local function argOf(option, name)
    return type(option.arg) == "table" and option.arg[name] or nil
end

local function joinNames(a, b)
    if a == "" then return b end
    if b == "" then return a end
    return a .. PATH_SEPARATOR .. b
end

-- A border or background list: its color, thickness, ... are hidden with "None"
local function isFrameTexture(option)
    return option.dialogControl == "LSM30_Border" or option.dialogControl == "LSM30_Background"
end

-- Can other settings depend on this one (not on a font or another long list)?
function isSwitchOption(option)
    return option.type == "toggle" or option.type == "select" and (not option.dialogControl or isFrameTexture(option))
end

--   outer  for a box: the last on/off before the page's or tab's first header (it may hide the box)
--   gates  the known switches in the way, from the outside in: a page's, tab's, box's or header's on/off
--          (arg.switch), "Use shared marker settings" (arg.shared), and what an option names in
--          arg.needs: a setting next to it, or the path of one elsewhere (a box: always a path)
local function indexGroup(group, path, where, section, outer, gates)
    local groupPath = { unpack(path) }
    -- (a box may name a switch elsewhere, by its path: both quest glows do)
    if argOf(group, "needs") then gates = addGate(gates, {}, table.concat(group.arg.needs, PATH_KEY)) end
    if argOf(group, "switch") then gates = addGate(gates, groupPath, group.arg.switch) end
    local boxGates = gates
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
            gates = argOf(option, "switch") and addGate(boxGates, groupPath, option.arg.switch) or boxGates
        elseif option.type == "group" then
            if isInlineGroup(option) then
                indexGroup(option, path, where, joinNames(boxSection, name), outer, gates)
            else
                local depth = optionsPageDepth(path)
                local tabGates = argOf(group, "shared") and addGate(gates, groupPath, group.arg.shared, true) or gates
                if #path >= depth then
                    addEntry(option, path, name, where, "").gates = tabGates
                end
                indexGroup(option, path, joinNames(where, name), "", nil, tabGates)
            end
        elseif option.type ~= "description" and name ~= "" and not argOf(option, "noSearch") then
            -- (arg.section: what it belongs to, where the page shows that beside it)
            local entry = addEntry(option, path, name, where, joinNames(section, argOf(option, "section") or ""))
            entry.switch, entry.gates = switch, gates
            local needs = argOf(option, "needs")
            if type(needs) == "table" then
                entry.gates = addGate(gates, {}, table.concat(needs, PATH_KEY))
            elseif needs then
                entry.gates = addGate(gates, groupPath, needs)
            end
            if isSwitchOption(option) then
                switch = entry
                if not hasHeader then outer = entry end
            end
            if key == "SpeechEnabled" then speechSwitch = entry end
        end
        path[#path] = nil
    end
end

local function buildIndex()
    index, entryAt, speechSwitch = {}, {}, nil
    indexGroup(Addon.Options, {}, "", "", nil, {})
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
    if path[1] == "TrackedTarget" and path[2] == "Pointers" and #path > 3 then
        return table.concat(path, PATH_KEY, 4)
    end
end

-- Results for the text, best first: { entry, hidden = not shown now, entries = the same setting of
-- several pointer types, best first }. Also returns whether there are more than the limit. Only what can
-- be reached is listed or counted.
function searchOptions(text, limit)
    local words, query = queryWords(text)
    if #query < 2 or #words == 0 then return {}, false end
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
            first.members[#first.members + 1] = result
        else
            result.members = { result }
            if key then folded[key] = result end
            results[#results + 1] = result
        end
    end
    -- a hidden setting that no switch shows is left out: most often its addon isn't loaded, and
    -- nothing about an addon that isn't there may be listed (the user's rule)
    local shown = {}
    for _, result in ipairs(results) do
        local entries, best = {}, nil
        for _, member in ipairs(result.members) do
            if not member.hidden or shownOptionFor(member.entry) then
                if #shown == limit then return shown, true end
                best = best or member
                entries[#entries + 1] = member.entry
            end
        end
        if best then
            best.entries, best.members = entries, nil
            shown[#shown + 1] = best
        end
    end
    return shown, false
end

local function isShown(entry)
    return visibleOptionDepth(entry.path) == #entry.path
end

-- Where a switch's value is kept: the table and the key in it (nil = not one of our plain settings).
-- A pointer type's settings are in Options.Pointers: under the key of its group, or, on the page of
-- another addon, the key in the group's 'arg'.
local function switchValue(entry)
    -- (arg.store: in a table of its own, e.g. the minimap icons' filters)
    local store = argOf(entry.option, "store")
    if store then
        local values, storeKey = Options[store], entry.option.arg.storeKey
        if type(values[storeKey]) == "boolean" then return values, storeKey end
        return nil
    end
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
    local kind, valueType = entry.option.type, type(values[key])
    if kind == "toggle" and valueType == "boolean"
        or kind == "select" and (valueType == "string" or valueType == "number")
        or kind == "range" and valueType == "number" then
        return values, key
    end
end

-- Asks something with a setting changed: puts the value in, calls the function, and puts the old value
-- back whatever happens. Returns the function's result, nil if it failed (= not known). Nothing else runs
-- in between, but an option's 'hidden' may be another addon's function: it must only read, and with
-- optionProbe on its errors are neither reported nor counted (readOption, API.lua).
local function withValue(values, key, value, ask, ...)
    local now, probing = values[key], optionProbe
    values[key], optionProbe = value, true
    local ok, result = pcall(ask, ...)
    values[key], optionProbe = now, probing
    if ok then return result end
end

-- The choices of a list worth trying. Of borders and backgrounds "None" and one other: there can be
-- hundreds, and nothing depends on which one it is.
-- Only a question, also for a list that is hidden now (its choices may not be there yet): a function that
-- fails gives none, and it isn't counted against another addon's source (optionProbe, API.lua).
local function choicesToTry(list)
    local probing = optionProbe
    optionProbe = true
    local ok, choices = pcall(readOption, "values", list.option, list.path)
    optionProbe = probing
    if not ok or type(choices) ~= "table" then return {} end
    if not isFrameTexture(list.option) then return choices end
    local tried = { None = choices.None }
    for choice, text in pairs(choices) do
        if choice ~= "None" then
            tried[choice] = text
            break
        end
    end
    return tried
end

-- Would the entry be shown with the switch the other way round (a list: with another choice), and
-- with a second one too?
local function shownWithSwitched(entry, first, second)
    if first.option.type == "range" then return false end
    local values, key = switchValue(first)
    if not values then return false end
    local function shown()
        if second then return shownWithSwitched(entry, second) end
        return isShown(entry)
    end
    local now = values[key]
    if type(now) == "boolean" then return withValue(values, key, not now, shown) or false end
    for choice in pairs(choicesToTry(first)) do
        if withValue(values, key, choice, shown) then return true end
    end
    return false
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
    if type(values[key]) == "boolean" then
        return withValue(values, key, not values[key], isShown, entry) == false and "hides" or nil
    end
    switch.choices = switch.choices or choicesToTry(switch)
    for choice in pairs(switch.choices) do
        if withValue(values, key, choice, isShown, entry) == false then return "hides" end
    end
end

-- The switch near a hidden entry that shows it: one above it in its section, or text to speech; with
-- two in the way, the one that can be reached now
local function nearSwitchFor(entry)
    local switches = {}
    local function add(switch)
        if switch and switch ~= entry then switches[#switches + 1] = switch end
    end
    local switch = entry.switch
    while switch do
        add(switch)
        switch = switch.switch
    end
    add(speechSwitch)
    for _, candidate in ipairs(switches) do
        if shownWithSwitched(entry, candidate) then return candidate end
    end
    for i, first in ipairs(switches) do
        for j, second in ipairs(switches) do
            if i ~= j and isShown(first) and shownWithSwitched(entry, first, second) then return first end
        end
    end
end

-- The value that opens a gate, nil if it is open: a switch must be on ("Use shared marker settings": off),
-- a slider not 0, a list not on its "none" choice: the one stored as "", or arg.offChoice
local function openingValue(gate, value)
    if gate.shared then
        if value == true then return false end
    elseif value == false then
        return true
    elseif value == "" or value ~= nil and value == argOf(entryAt[gate.key].option, "offChoice") then
        for choice in pairs(choicesToTry(entryAt[gate.key])) do
            if choice ~= value then return choice end
        end
    elseif value == 0 then
        return entryAt[gate.key].option.max
    end
end

-- The one choice of a list that shows the entry, as text; nil if there are several or none
function openingChoice(entry, list)
    if isFrameTexture(list.option) then return nil end -- (any but "None")
    local values, key = switchValue(list)
    local opening
    for choice, text in pairs(values and choicesToTry(list) or {}) do
        if withValue(values, key, choice, isShown, entry) then
            if opening then return nil end
            opening = text
        end
    end
    return type(opening) == "string" and plainText(opening) or nil
end

-- What to show for an entry: itself, or while it is hidden the first switch to turn on the way to it
-- (nil if none leads there, e.g. because an addon isn't loaded)
function shownOptionFor(entry, depth)
    if isShown(entry) then return entry end
    depth = depth or 1 -- a switch can be hidden by another
    if depth > 3 then return nil end
    -- the known ones first, from the page's on/off inward: all opened at once, only for the question
    local first
    local function openFrom(i)
        local gate = entry.gates[i]
        if not gate then return isShown(entry) and entry or nearSwitchFor(entry) end
        local switch = entryAt[gate.key]
        local values, key
        if switch and switch ~= entry then values, key = switchValue(switch) end
        local value = values and openingValue(gate, values[key])
        if value == nil then return openFrom(i + 1) end
        first = first or switch
        return withValue(values, key, value, openFrom, i + 1)
    end
    local found = openFrom(1)
    if found then return shownOptionFor(first or found, depth + 1) end
end
