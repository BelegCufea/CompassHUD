-- Checks CompassHUD's options against the rules in docs/OPTIONS.md, outside the game.
--
--   luajit tools/check_options.lua            (from the repo's root; exit code 1 when something is wrong)
--
-- Loads the addon's real files with a stand-in for the game and reads the finished options, as a player
-- with no other addon, with each one alone and with all of them would have them, and with every on/off at
-- its default, on and off. It draws nothing: how a page looks still has to be seen in the game. What a
-- program can't judge (is it on the right page, is the text clear, does a button need to ask) isn't checked.

local ROOT = (arg[0]:gsub("\\", "/"):match("^(.*)/tools/[^/]*$") or ".") .. "/"

-- The addons CompassHUD works with: how each is named in texts (Lua patterns), and what it needs for
-- CompassHUD to see it as loaded
local function nothing() end
local function anyCall() return setmetatable({}, { __index = function() return nothing end }) end
local ADDONS = {
    TomTom = { names = { "TomTom", "[Cc]razy arrow" }, globals = function()
        return { TomTom = { waypoints = {}, profile = {}, GetKey = nothing } }
    end },
    Polestar = { names = { "Polestar" }, globals = function()
        return { Polestar = {
            Get = nothing, Set = nothing, Hidden = nothing, Pins = anyCall(), Compat = anyCall(), L = {},
            Nav = {
                API = { version = 1, minor = 1, Target = nothing, Follow = nothing },
                Sample = nothing, RGB = function() return 1, 1, 1 end,
                arrow = { BuildDial = nothing, PaintDial = nothing },
            },
        } }
    end },
    ShortestPathForever = { names = { "Shortest" }, globals = function()
        local api = anyCall()
        api.version, api.major, api.VERSION = 2, 2, 2
        return { ShortestPathForever = { API = api } }
    end },
    Questie = { names = { "Questie" }, globals = function()
        return { Questie = {}, QuestieLoader = { ImportModule = function() return { questIdFrames = {}, manualFrames = {} } end } }
    end },
    HandyNotes = { names = { "HandyNotes", "MapNotes" }, globals = function() return { HandyNotes = { plugins = { Example = {} } } } end },
    GatherMate2 = { names = { "GatherMate" }, globals = function() return { GatherMate2 = {} } end },
    GatherLite = { names = { "GatherLite" }, globals = function() return { GatherLite = {} } end },
    FarstriderLib = { names = { "Farstrider" }, globals = function() return { FarstriderLib_API = { FindTrailTo = nothing } } end },
    WaypointUI = { names = { "WaypointUI" }, globals = function() return {} end },
    WorldQuestTracker = { names = { "World Quest Tracker" }, globals = function() return { WorldQuestTrackerAddon = {} } end },
    ElvUI = { names = { "ElvUI" }, globals = function() return { ElvUI = { { db = { general = {} }, media = {} } } } end },
    EllesmereUI = { names = { "Ellesmere" }, globals = function() return { EllesmereUI = anyCall() } end },
}
-- Globals that are nil when their addon isn't loaded (everything else unknown gets a stand-in)
local ABSENT = {
    TomTomCrazyArrow = true, WaypointUIAPI = true, WUIWaypointFrame = true, WUIPinpointFrame = true,
    WUINavigatorFrame = true, DevTool = true, ViragDevTool = true, ViragDevTool_AddData = true,
    CompassHUDDB = true, LibStub = true, WOW_PROJECT_CAMELOT = true,
}
for _, addon in pairs(ADDONS) do
    for name in pairs(addon.globals()) do ABSENT[name] = true end
end

-- Settings no switch leads to, on purpose
local UNREACHABLE = {
    GroupPartyFullName = "only in WoW: Forever", GroupRaidFullName = "only in WoW: Forever",
    SampleMarkers = "only with Debug on",
}
-- Sliders whose default is outside them on purpose
local NOT_SET_YET = { Width = true, Height = true } -- 0 until the size is set in pixels
-- Settings of a border or background that matter without one too
local USED_WITHOUT_TEXTURE = { BorderThickness = true } -- part of the compass's size
local ARG_FIELDS = {
    switch = true, beside = true, whileOff = true, warning = true, wide = true, needs = true, shared = true,
    noSearch = true, findChoices = true, store = true, storeKey = true, section = true, flat = true,
    chooser = true, firstTab = true, pointer = true, opens = true, detail = true, caption = true,
    icons = true, center = true, offChoice = true,
}
local OPTION_TYPES = {
    toggle = true, range = true, select = true, multiselect = true, color = true, input = true,
    execute = true, keybinding = true, header = true, description = true, group = true,
}
-- Words of the code, or of another English, that players shouldn't read: { pattern, say instead }
local WORDS = {
    { "%f[%w]HUD%f[%W]", "compass" }, { "[Ss]uper%-?[Tt]rack", "tracked target, tracking key" },
    { "%f[%w]TTA%f[%W]", "arrival time" }, { "%f[%w]ETA%f[%W]", "arrival time" },
    { "%f[%w][Nn]odes? on the compass", "marker" }, { "[Cc]olour", "color" }, { "%f[%w][Gg]rey", "gray" },
}

------------------------------------------------------------------------------------------------
-- The stand-in for the game
------------------------------------------------------------------------------------------------

local function newFrame()
    return setmetatable({}, { __index = function(_, name)
        if type(name) ~= "string" or not name:find("^%u") then return nil end
        return function()
            if name:find("^Create") then return newFrame() end
            if name == "GetWidth" or name == "GetHeight" then return 100 end
        end
    end })
end

local function copyTable(source)
    local result = {}
    for k, v in pairs(source) do result[k] = type(v) == "table" and copyTable(v) or v end
    return result
end

-- The globals the addon sees: a table of their own, so each player starts afresh
local function newGame(loaded, forever, report)
    local game = {}
    for name, value in pairs(_G) do game[name] = value end
    game._G, game.arg = game, nil
    game.loadstring = function(...)
        local chunk, problem = loadstring(...)
        return chunk and setfenv(chunk, game), problem
    end

    game.strmatch, game.strfind, game.strsub, game.strlower = string.match, string.find, string.sub, string.lower
    game.strupper, game.format, game.gsub, game.floor = string.upper, string.format, string.gsub, math.floor
    game.tinsert, game.tremove, game.strlenutf8 = table.insert, table.remove, string.len
    game.strtrim = function(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
    game.strsplit = function(separator, text)
        local parts = {}
        for part in (text .. separator):gmatch("(.-)" .. separator) do parts[#parts + 1] = part end
        return unpack(parts)
    end
    game.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    game.CopyTable = copyTable
    game.securecallfunction = function(f, ...) return f(...) end
    game.hooksecurefunc = nothing
    game.geterrorhandler = function() return function(problem) report("an option's function failed: " .. tostring(problem)) end end

    local function media() return { None = "", Example = "Example" } end
    game.AceGUIWidgetLSMlists = { font = media(), statusbar = media(), border = media(), background = media(), sound = media() }
    game.Settings = {
        RegisterCanvasLayoutCategory = function() return { GetID = function() return 1 end } end,
        RegisterAddOnCategory = nothing, OpenToCategory = nothing,
    }
    game.CreateFrame = newFrame
    game.UIParent, game.WorldFrame, game.Minimap = newFrame(), newFrame(), newFrame()
    game.GetTime = function() return 1 end
    game.GetBuildInfo = function() return "1", "1", "1", 120107 end
    game.GetLocale = function() return "enUS" end
    game.GetRealmName = function() return "Realm" end
    game.GetCurrentRegion = function() return 3 end
    game.GetCurrentRegionName = function() return "EU" end
    game.UnitName = function() return "Tester" end
    game.UnitNameUnmodified = game.UnitName
    game.UnitClass = function() return "Mage", "MAGE", 8 end
    game.UnitRace = function() return "Human", "Human", 1 end
    game.UnitFactionGroup = function() return "Alliance", "Alliance" end
    game.IsLoggedIn = function() return true end
    game.StaticPopupDialogs, game.SlashCmdList, game.UISpecialFrames = {}, {}, {}
    game.FONT_COLOR_CODE_CLOSE, game.NORMAL_FONT_COLOR_CODE = "|r", "|cffffd200"
    game.RAID_CLASS_COLORS = setmetatable({}, { __index = function()
        return { r = 1, g = 1, b = 1, GetRGB = function() return 1, 1, 1 end }
    end })
    game.WOW_PROJECT_ID, game.WOW_PROJECT_MAINLINE = 1, 1
    if forever then game.WOW_PROJECT_CAMELOT = 1 end

    -- every constant has a number of its own
    local lastValue = 1000
    game.Enum = setmetatable({
        QuestClassification = {
            Important = 0, Legendary = 1, Campaign = 2, Calling = 3, Meta = 4, Recurring = 5, Questline = 6,
            Normal = 7, BonusObjective = 8, Threat = 9, WorldQuest = 10,
        },
        QuestFrequency = { Default = 0, Daily = 1, Weekly = 2, ResetByScheduler = 3 },
    }, { __index = function(enums, name)
        local enum = setmetatable({}, { __index = function(values, key)
            lastValue = lastValue + 1
            values[key] = lastValue
            return lastValue
        end })
        rawset(enums, name, enum)
        return enum
    end })
    local constants
    constants = setmetatable({}, { __index = function() return constants end })
    game.Constants = constants

    game.C_AddOns = {
        GetAddOnMetadata = function(_, field) return field == "Version" and "1" or "CompassHUD" end,
        IsAddOnLoaded = function(name) return loaded[name] or false end,
    }
    game.C_Timer = { After = nothing, NewTimer = newFrame, NewTicker = newFrame }
    game.C_VoiceChat = {
        SpeakText = nothing, StopSpeakingText = nothing,
        GetTtsVoices = function() return { { voiceID = 1, name = "Voice" } } end,
    }
    game.C_Minimap = setmetatable({ IsInsideQuestBlob = function() return false end }, { __index = function() return nothing end })
    game.C_Texture = {
        GetAtlasInfo = function(name)
            return { file = name, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1, width = 1, height = 1 }
        end,
        GetAtlasElementID = nothing,
    }
    for name in pairs(loaded) do
        for global, value in pairs(ADDONS[name].globals()) do game[global] = value end
    end

    return setmetatable(game, { __index = function(_, name)
        if type(name) ~= "string" or ABSENT[name] then return nil end
        if name:find("^C_") then
            local api = setmetatable({}, { __index = function() return nothing end })
            rawset(game, name, api)
            return api
        end
        -- NAMES_LIKE_THIS are texts and numbers, NamesLikeThis functions
        if name:find("^%u") and not name:find("^[%u%d_]+$") then return nothing end
    end })
end

-- Real libraries, except those that only draw, play or measure
local REAL_LIBRARIES = {
    "LibStub/LibStub", "CallbackHandler-1.0/CallbackHandler-1.0", "AceAddon-3.0/AceAddon-3.0",
    "AceEvent-3.0/AceEvent-3.0", "AceHook-3.0/AceHook-3.0", "AceConsole-3.0/AceConsole-3.0",
    "AceSerializer-3.0/AceSerializer-3.0", "AceDB-3.0/AceDB-3.0", "AceDBOptions-3.0/AceDBOptions-3.0",
    "AceConfig-3.0/AceConfigRegistry-3.0/AceConfigRegistry-3.0",
}

local function runFile(game, path, ...)
    return setfenv(assert(loadfile(ROOT .. path)), game)(...)
end

-- The addon, loaded in the order of the TOC up to where its options are complete
local function loadAddon(game)
    for _, library in ipairs(REAL_LIBRARIES) do runFile(game, "Libs/" .. library .. ".lua") end
    local real, standIns = game.LibStub, {}
    local function getLibrary(_, name)
        local library = real.libs[name]
        if library then return library, real.minors[name] end
        if not standIns[name] then
            standIns[name] = setmetatable({
                MediaType = { FONT = "font", STATUSBAR = "statusbar", BORDER = "border", BACKGROUND = "background" },
                Embed = nothing, IsValid = function() return true end, Fetch = function() return "x" end,
                HashTable = function() return {} end, List = function() return {} end,
            }, { __index = function() return newFrame end })
        end
        return standIns[name]
    end
    game.LibStub = setmetatable({ GetLibrary = getLibrary }, { __index = real, __call = getLibrary })
    getLibrary(nil, "AceConfig-3.0").RegisterOptionsTable = function(_, name, options)
        getLibrary(nil, "AceConfigRegistry-3.0"):RegisterOptionsTable(name, options)
    end

    local Addon = {}
    for line in io.lines(ROOT .. "CompassHUD.toc") do
        local path = line:gsub("\\", "/"):match("^([%w_/]+%.lua)%s*$")
        if path and path ~= "databroker.lua" then runFile(game, path, "CompassHUD", Addon) end
    end
    Addon:ConstructDefaultsAndOptions()
    Addon.env.Options = Addon.db.profile
    -- an addon that registers its markers late, as other addons do
    runFile(game, "docs/example/CompassHUDExample/CompassHUDExample.lua", "CompassHUDExample", {})
    return Addon
end

------------------------------------------------------------------------------------------------
-- The checks
------------------------------------------------------------------------------------------------

local function plain(text)
    if type(text) ~= "string" then return "" end
    return (text:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|cn[%w_]+:", "")
        :gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function argOf(option, field)
    return type(option.arg) == "table" and option.arg[field] or nil
end

-- Every option of the finished table: { option, path, at = path as text, key, group = its parent, name,
-- desc, isSetting }. Without the profiles page, which is Ace3's.
local function listOptions(Addon)
    local env, list = Addon.env, {}
    local function walk(group, path)
        for key, option in pairs(group.args) do
            path[#path + 1] = key
            if path[1] ~= "Profiles" then
                local kind = option.type
                list[#list + 1] = {
                    option = option, path = { unpack(path) }, at = table.concat(path, "/"), key = key, group = group,
                    name = plain(env.readOption("name", option, path)), desc = plain(env.readOption("desc", option, path)),
                    isSetting = kind ~= "group" and kind ~= "header" and kind ~= "description" and kind ~= "execute",
                }
                if option.args then walk(option, path) end
            end
            path[#path] = nil
        end
    end
    walk(Addon.Options, {})
    table.sort(list, function(a, b) return a.at < b.at end)
    return list
end

local function optionAt(Addon, path)
    local option = Addon.Options
    for _, key in ipairs(path) do option = option and option.args and option.args[key] end
    return option
end

-- Places, lists and 'arg'
local function checkStructure(Addon, list, report)
    local env, defaults = Addon.env, Addon.Defaults.profile
    for _, name in ipairs(env.forgottenOptions) do report(name .. ": has no line in the layout (OptionsLayout.lua)") end
    Addon.DEBUG.Info = function(_, title, text) report(plain(title) .. ": " .. tostring(text)) end
    env.checkLookSettings()

    for _, entry in ipairs(list) do
        local option, at = entry.option, entry.at
        if not OPTION_TYPES[option.type] then report(at .. ": our window can't draw the type " .. tostring(option.type)) end
        if option.disabled ~= nil then report(at .. ": 'disabled' wasn't turned into 'hidden'") end
        for field in pairs(type(option.arg) == "table" and option.arg or {}) do
            if not ARG_FIELDS[field] then report(at .. ": unknown arg." .. tostring(field)) end
        end
        for _, field in ipairs({ "switch", "beside", "shared" }) do
            local key = argOf(option, field)
            local args = option.type == "header" and entry.group.args or option.args
            if key and not (args and args[key]) then report(at .. ": arg." .. field .. " names no option: " .. key) end
        end
        local needs = argOf(option, "needs")
        if needs and not (type(needs) == "table" and optionAt(Addon, needs) or entry.group.args[needs]) then
            report(at .. ": arg.needs names no option: " .. (type(needs) == "table" and table.concat(needs, "/") or needs))
        end

        if entry.isSetting then
            -- its default: in the profile, or in its pointer type's settings
            local values, group = defaults, Addon.Options
            for _, key in ipairs(entry.path) do
                group = group.args[key]
                local pointer = defaults.Pointers[key] or defaults.Pointers[argOf(group, "pointer") or ""]
                if pointer then values = pointer end
            end
            local default = values[entry.key]
            if default == nil then default = defaults[entry.key] end
            if default == nil and not option.get and not argOf(option, "opens") then
                report(at .. ": has no default (Defaults.lua)")
            elseif option.type == "range" and type(default) == "number" and not NOT_SET_YET[entry.key]
                and (default < option.min or default > option.max) then
                report(at .. ": its default " .. default .. " is outside the slider")
            end
            if argOf(option, "warning") and option.type == "toggle" and default == true then
                report(at .. ": an experimental option is off by default")
            end
        end
    end
end

-- Names, tooltips and choices
local function checkTexts(Addon, list, report)
    local env = Addon.env
    local function checkWords(at, text)
        for _, word in ipairs(WORDS) do
            if text:find(word[1]) then report(at .. ": \"" .. text:match(word[1]) .. "\", say: " .. word[2]) end
        end
        if text:find("→", 1, true) then report(at .. ": write -> instead of the arrow character") end
    end
    for _, entry in ipairs(list) do
        local option, at, name, desc = entry.option, entry.at, entry.name, entry.desc
        checkWords(at, name)
        checkWords(at, desc)
        if entry.isSetting and name == "" then report(at .. ": has no name") end
        if option.type ~= "description" and name:find("[%.:]$") then report(at .. ": a name has no period or colon: " .. name) end
        if entry.isSetting and name:find("^Enable ") then report(at .. ": say what it does instead of \"Enable\": " .. name) end
        -- (a line that opens a page has a detail, not a tooltip)
        if desc ~= "" and not argOf(option, "opens") then
            if not desc:find("[%.%?!]$") then report(at .. ": a tooltip ends with a period: " .. desc) end
            if desc:lower():gsub("%.$", "") == name:lower() then report(at .. ": the tooltip only repeats the name") end
        end
        local marked, written = argOf(option, "warning") and true or false, desc:find("^Experimental%.") ~= nil
        if marked ~= written then
            report(at .. ": an experimental option has arg.warning and a tooltip that starts with \"Experimental.\"")
        end
        if option.type == "select" and not option.dialogControl then
            local choices = env.readOption("values", option, entry.path)
            for _, choice in pairs(type(choices) == "table" and choices or {}) do
                if plain(choice):find("^%l") then report(at .. ": a choice starts with a capital letter: " .. plain(choice)) end
            end
        end
    end
end

-- A setting's switch stands above it, and two settings under one title have different names
local function checkGroups(Addon, list, report)
    local env, groups = Addon.env, {}
    for _, entry in ipairs(list) do
        groups[entry.group] = groups[entry.group] or {}
        table.insert(groups[entry.group], entry)
    end
    for _, entries in pairs(groups) do
        table.sort(entries, function(a, b)
            local orderA, orderB = a.option.order or 100, b.option.order or 100
            if orderA == orderB then return a.name < b.name end
            return orderA < orderB
        end)
        local names = {}
        for i, entry in ipairs(entries) do
            local option = entry.option
            if option.type == "header" then
                names = {}
            elseif entry.isSetting then
                local name = (argOf(option, "section") or "") .. ": " .. entry.name
                if names[name] then report(entry.at .. ": same name as " .. names[name] .. " beside it: " .. entry.name) end
                names[name] = entry.key
                if env.isSwitchOption(option) and not argOf(option, "noSearch") then
                    for before = 1, i - 1 do
                        local other = entries[before]
                        if other.isSetting and env.switchEffect({ option = other.option, path = other.path }, { option = option, path = entry.path }) then
                            report(entry.at .. ": stands below " .. other.key .. ", which it shows or hides")
                        end
                    end
                end
            end
        end
    end
end

-- With a border or background "None", what belongs to it (BorderColor, ... of Border) is hidden
local function isFrameTexture(option)
    return option.dialogControl == "LSM30_Border" or option.dialogControl == "LSM30_Background"
end
local function checkNoTextures(Addon, list, report)
    for _, texture in ipairs(list) do
        if isFrameTexture(texture.option) then
            for _, entry in ipairs(list) do
                if entry.group == texture.group and entry ~= texture and entry.key:sub(1, #texture.key) == texture.key
                    and entry.isSetting and not USED_WITHOUT_TEXTURE[entry.key]
                    and Addon.env.visibleOptionDepth(entry.path) == #entry.path then
                    report(entry.at .. ": shows while " .. texture.key .. " is \"None\"")
                end
            end
        end
    end
end

-- Every shown setting is on a page, and (searchToo: only with all addons, since what belongs to a missing
-- one has no way to it, rightly) every hidden one is found by the search with a way to it
local function checkReach(Addon, list, searchToo, report)
    local env = Addon.env
    local drawn = {}
    local function noteItem(item)
        if item.kind == "setting" and item.path then drawn[table.concat(item.path, "/")] = true end
        for _, child in ipairs(item.children or {}) do noteItem(child) end
        if item.switch then noteItem(item.switch) end
    end
    local function noteLine(line)
        if not line then return end
        noteItem(line.switch)
        if line.beside then noteItem(line.beside) end
    end
    local function visible(entry) return env.visibleOptionDepth(entry.path) == #entry.path end
    for _, entry in ipairs(list) do
        if entry.option.type == "group" and #entry.path >= env.optionsPageDepth(entry.path) and visible(entry) then
            env.selectOptionTabs(entry.path)
            local strips, items, _, titleLine = env.readOptionsPage({ unpack(entry.path, 1, env.optionsPageDepth(entry.path)) })
            noteLine(titleLine)
            for _, strip in ipairs(strips) do noteLine(strip.line) end
            for _, item in ipairs(items) do
                noteItem(item)
                if item.strip then noteLine(item.strip.line) end
            end
        end
    end

    local found = {} -- [a name searched for] = { [path] = true }
    local function search(name)
        if not found[name] then
            found[name] = {}
            for _, result in ipairs((env.searchOptions(name, math.huge))) do
                for _, member in ipairs(result.entries) do found[name][table.concat(member.path, "/")] = true end
            end
        end
        return found[name]
    end
    for _, entry in ipairs(list) do
        if entry.isSetting then
            if visible(entry) then
                if not drawn[entry.at] then report(entry.at .. ": is shown on no page") end
            elseif searchToo and env.visibleOptionDepth(entry.path) >= env.optionsPageDepth(entry.path)
                and not argOf(entry.option, "noSearch") and not argOf(entry.option, "opens") and not UNREACHABLE[entry.key]
                and not search(entry.name)[entry.at] then
                report(entry.at .. ": hidden, and the search knows no way to it (arg.needs?): " .. entry.name)
            end
        end
    end
end

-- An addon that isn't loaded is mentioned nowhere: not in what is shown, nor in what the search finds
local function checkMentions(Addon, list, loaded, report)
    local env = Addon.env
    local function check(at, text)
        text = plain(text)
        for name, addon in pairs(ADDONS) do
            for _, pattern in ipairs(not loaded[name] and addon.names or {}) do
                if text:find(pattern) then report(at .. ": mentions " .. name .. ", which isn't loaded: " .. text:sub(1, 80)) end
            end
        end
    end
    local words = {}
    for _, entry in ipairs(list) do
        local option = entry.option
        if env.visibleOptionDepth(entry.path) == #entry.path then
            check(entry.at, entry.name)
            check(entry.at, entry.desc)
            check(entry.at, env.readOption("confirmText", option, entry.path))
            if option.type == "select" or option.type == "multiselect" then
                local choices = env.readOption("values", option, entry.path)
                for _, choice in pairs(type(choices) == "table" and choices or {}) do check(entry.at, choice) end
            end
        end
        for word in (entry.name .. " " .. entry.desc):lower():gmatch("%a%a%a+") do words[word] = true end
    end
    local checked = {}
    for word in pairs(words) do
        for _, result in ipairs((env.searchOptions(word, math.huge))) do
            for _, member in ipairs(result.entries) do
                if not checked[member] then
                    checked[member] = true
                    local at = "search: " .. table.concat(member.path, "/")
                    check(at, member.where .. " " .. member.section .. " " .. member.name)
                    check(at, env.readOption("desc", member.option, member.path))
                end
            end
        end
    end
end

------------------------------------------------------------------------------------------------
-- Every kind of player
------------------------------------------------------------------------------------------------

local function setSwitches(values, on)
    for key, value in pairs(copyTable(values)) do
        if type(value) == "boolean" then
            values[key] = on
        elseif type(value) == "table" then
            setSwitches(values[key], on)
        end
    end
end

local problems, where = {}, {} -- the problems in the order found; [problem] = the first player with it

-- addons = names; switches = "default", "on", "off" or NO_TEXTURES
local NO_TEXTURES = "on, borders and backgrounds None"
local function checkPlayer(addons, switches, forever)
    local loaded = {}
    for _, name in ipairs(addons) do loaded[name] = true end
    local player = (#addons == 0 and "no addons" or #addons == 1 and addons[1] or "all addons")
        .. ", switches " .. switches .. (forever and ", WoW: Forever" or "")
    local function report(problem)
        -- (the same for every pointer type: once)
        problem = problem:gsub("pointer_%-?%d+", "<type>")
        if not where[problem] then
            problems[#problems + 1] = problem
            where[problem] = player
        end
    end
    local ok, failure = xpcall(function()
        local Addon = loadAddon(newGame(loaded, forever, report))
        if switches ~= "default" then
            -- (the saved values are the defaults' until they are changed: set from the defaults' list)
            local profile = Addon.db.profile
            for key, value in pairs(Addon.Defaults.profile) do
                if type(value) == "boolean" then profile[key] = switches ~= "off" end
            end
            for _, pointer in pairs(profile.Pointers) do setSwitches(pointer, switches ~= "off") end
        end
        local list = listOptions(Addon)
        if switches == NO_TEXTURES then
            for _, entry in ipairs(list) do
                if isFrameTexture(entry.option) then Addon.db.profile[entry.key] = "None" end
            end
            checkNoTextures(Addon, list, report)
        end
        checkStructure(Addon, list, report)
        checkTexts(Addon, list, report)
        checkGroups(Addon, list, report)
        checkReach(Addon, list, #addons > 1, report)
        checkMentions(Addon, list, loaded, report)
    end, debug.traceback)
    if not ok then report("the check itself failed: " .. failure) end
end

-- Another addon's list that isn't there yet while it is hidden: searching for something beside it must not
-- count as the addon's error (five turn its markers off)
local function checkFailingList()
    local function report(problem)
        problems[#problems + 1] = problem
        where[problem] = "a source whose list fails while hidden"
    end
    local ok, failure = xpcall(function()
        local game = newGame({}, false, report)
        local Addon = loadAddon(game)
        local data = {} -- (data.choices never comes)
        local function notYet() return data.choices == nil end
        game.CompassHUD.RegisterMarkerSource({
            id = "CheckFailing", name = "Check", scan = nothing,
            options = {
                { key = "Pick", type = "select", name = "Pick one", default = "a", disabled = notYet,
                    values = function() return { a = data.choices.a } end },
                { key = "Zork", type = "toggle", name = "Zorkable", default = false, disabled = notYet },
            },
        })
        for _ = 1, 3 do Addon.env.searchOptions("zorkable", math.huge) end
        local found
        for _, source in ipairs(Addon.env.markerModules) do
            if source.prefix == "CheckFailing" then
                found = true
                if source.failed then report("searching turned the source off") end
            end
        end
        if not found then report("the check's source isn't registered") end
    end, debug.traceback)
    if not ok then report("the check itself failed: " .. failure) end
end

local names = {}
for name in pairs(ADDONS) do names[#names + 1] = name end
table.sort(names)
local players = 0
local function player(...)
    players = players + 1
    checkPlayer(...)
end
for _, switches in ipairs({ "default", "on", "off" }) do
    player({}, switches)
    player(names, switches)
end
player(names, NO_TEXTURES)
player({}, "on", true)
player(names, "on", true)
for _, name in ipairs(names) do player({ name }, "on") end
checkFailingList()

for _, problem in ipairs(problems) do print(problem .. "   [" .. where[problem] .. "]") end
print(("%d problems (%d combinations of addons and switches checked)"):format(#problems, players))
os.exit(#problems == 0 and 0 or 1)
