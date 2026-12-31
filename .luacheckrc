-- luacheck config: run `luacheck .` from the repo root.
--
-- The shared WoW config (Lua 5.1 dialect, ignore rules, WoW API names) lives one folder up, in
-- Programming/Lua/.luacheckrc. luacheck reads only one config, so this one loads the shared file
-- and appends CompassHUD's own names. A new WoW API name goes in the shared file; a name only
-- this addon writes or reads goes below.
local shared = {}
local chunk = loadfile("../.luacheckrc", "t", shared)
if chunk then
    chunk()
    for k, v in pairs(shared) do _ENV[k] = v end
else
    print("luacheck: ../.luacheckrc (shared WoW config) not found; using plain lua51")
    std = "lua51"
    max_line_length = false
end

local function Append(list, names)
    list = list or {}
    for _, name in ipairs(names) do list[#list + 1] = name end
    return list
end

-- (the shared config's exclusions are relative to its own folder)
exclude_files = { ".claude/**", "Libs/**" }

-- Every file starts with `local ADDON_NAME, Addon = ...` (CLAUDE.md), also where it uses only one.
ignore = Append(ignore, { "211/ADDON_NAME" })

-- Real globals this addon writes: the public API and the keybinding labels.
globals = Append(globals, {
    "CompassHUD",
    "BINDING_HEADER_COMPASSHUD", "BINDING_NAME_COMPASSHUD_SUPERTRACK",
})

-- Other addons' and libraries' globals this addon reads (all presence-checked).
read_globals = Append(read_globals, {
    "AceGUIWidgetLSMlists",
    "TomTom", "TomTomCrazyArrow", "QuestieLoader", "Questie", "HandyNotes", "WorldQuestTrackerAddon",
    "GatherMate2", "GatherLite", "ElvUI", "EllesmereUI", "DevTool", "ViragDevTool_AddData",
})

-- The shared environment (Init.lua): every file with `setfenv(1, Addon.env)` sees the top-level
-- names of all the others. They are read from the files here, so the list never goes stale: a
-- line starting with `function name(`, `name =` or `name, other =` (no indentation) defines one.
local SHARED_ENV_FILES = {
    "Init.lua", "Data.lua", "Defaults.lua", "Util.lua", "Rounded.lua", "Options.lua", "Looks.lua", "Compass.lua",
    "API.lua", "Markers/Common.lua", "Markers/Supertracker.lua", "Markers/Route.lua", "Markers/Group.lua",
    "Markers/Gathering.lua", "Markers/POI.lua", "Markers/Questie.lua", "Markers/TomTom.lua",
    "Markers/ShortestPath.lua", "Markers/Polestar.lua", "Markers/PolestarIcons.lua", "Markers/HandyNotes.lua", "Markers/WaypointUI.lua", "Speech.lua", "Glow.lua",
    "EditMode.lua", "CompassHUD.lua", "OptionsSearch.lua", "OptionsControls.lua", "OptionsPage.lua",
    "OptionsWindow.lua", "OptionsLayout.lua", "OptionsColor.lua",
}
local sharedNames, seen = { "Addon", "ADDON_NAME" }, {}
local function addName(name)
    if not seen[name] and name ~= "local" and name ~= "function" and name ~= "_G" then
        seen[name] = true
        sharedNames[#sharedNames + 1] = name
    end
end
for _, path in ipairs(SHARED_ENV_FILES) do
    local file = io.open(path, "r")
    if file then
        for line in file:lines() do
            local name = line:match("^function%s+([%a_][%w_]*)%s*%(")
            if name then
                addName(name)
            elseif not line:match("^local[%s(]") then
                local targets = line:match("^([%a_][%w_]*[%s,%w_]*)=[^=]")
                if targets then
                    for target in targets:gmatch("[%a_][%w_]*") do addName(target) end
                end
            end
        end
        file:close()
    end
end
for _, path in ipairs(SHARED_ENV_FILES) do
    files[path] = { globals = sharedNames }
end
