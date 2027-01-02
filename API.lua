-- CompassHUD's public interface for other addons: the global table CompassHUD.
--
-- Only what is documented in docs/API.md is promised; within a major API version fields and
-- functions are only added, never changed or removed. CompassHUD's own files use the same calls,
-- so the interface cannot drift away from what the addon itself needs.
--
-- The HUD frame itself is CompassHUDFrame (not part of the promised interface).

local ADDON_NAME, Addon = ...
setfenv(1, Addon.env)

local pairs, ipairs, type, pcall, error, tostring = pairs, ipairs, type, pcall, error, tostring
local math, string = math, string

local HBD = LibStub("HereBeDragons-2.0")
local AceConfigRegistry = LibStub("AceConfigRegistry-3.0")

local API = {}
_G.CompassHUD = API

-- Raised only when something promised changes in a way that is not an addition.
API.API_VERSION = 1
-- Raised with every addition (docs/API.md lists them). Addons check API_VERSION == 1, so raising that
-- one for an addition would turn them off.
API.API_MINOR = 1

-- Keybinding "Toggle Supertracking for Minimap icon" (Bindings.xml, binding COMPASSHUD_SUPERTRACK):
-- supertracks the minimap icon (or other marker) the player faces, or stops tracking it.
function API.SupertrackMinimapIcon()
    supertrackPOITrack()
end

-- Hides the pointer of the game's tracked target while fn(superTrackingType, id, pinType) returns
-- true (see docs/API.md): one veto per owner (the caller's addon name), fn = nil removes it. Asked
-- once per update for each tracked target (pointerVetoes in Markers/Supertracker.lua).
function API.SetPointerVeto(owner, fn)
    if type(owner) ~= "string" or owner == "" then return false end
    if fn == nil then
        pointerVetoes[owner] = nil
        return true
    end
    if type(fn) ~= "function" then return false end
    pointerVetoes[owner] = { fn = fn }
    return true
end

-- Pointers IsPointerEnabled knows -> their setting's key, and what makes the pointer available
-- (nil: always). The game's targets by their Enum.SuperTrackingType (as SetPointerVeto), the
-- others by name. The quest pointer has a look per quest kind, so it has no single setting.
local POINTER_KINDS = {
    [Enum.SuperTrackingType.UserWaypoint] = { key = questPointerIdent .. mapPin },
    [Enum.SuperTrackingType.MapPin]       = { key = questPointerIdent .. selectedPin },
    [Enum.SuperTrackingType.Vignette]     = { key = questPointerIdent .. selectedPin },
    [Enum.SuperTrackingType.Corpse]       = { key = questPointerIdent .. corpse },
    tomtom       = { key = questPointerIdent .. tomTom, global = "TomTom" },
    shortestPath = { key = questPointerIdent .. shortestPath, global = "ShortestPathForever" },
    polestar     = { key = questPointerIdent .. polestar, global = "Polestar" },
}

-- Whether the pointer of 'kind' (an Enum.SuperTrackingType value or a name) is enabled in the
-- current profile (its setting, not whether it is shown now): true or false, nil for an unknown
-- kind or a pointer whose addon is not loaded.
function API.IsPointerEnabled(kind)
    local pointer = POINTER_KINDS[kind]
    if not pointer or not Options then return nil end
    if pointer.global and type(_G[pointer.global]) ~= "table" then return nil end
    local settings = Options.Pointers and Options.Pointers[pointer.key]
    if not settings then return nil end
    return settings.enabled and true or false
end

-- Updates the pointers now instead of on the next update (e.g. after a veto's answer changed).
function API.RefreshPointers()
    if not (HUD and HUD:IsShown() and HUD:GetScript("OnUpdate")) or player.inInstance then return end
    updateHUD(false)
end

-- Not promised, may change any time: the addon object (AceAddon), for inspecting CompassHUD in
-- DevTool/ViragDevTool. Its env field holds the state and functions shared by CompassHUD's files.
API.Debug = Addon

------------------------------------------------------------------------------------------------
-- Marker sources (see registerMarkerSource in Markers/Common.lua for the shared machinery)
------------------------------------------------------------------------------------------------

-- A source's function failing this many times turns the source off until the next /reload.
local MAX_ERRORS = 5

-- Settings every marker source has (<id><name>), which a source may give its own default in 'defaults'.
local SHARED_SETTINGS = {
    UseMinimapSettings = true, Supertrack = true, HideAtTarget = true,
}
for name in pairs(markerSourceDefaults) do SHARED_SETTINGS[name] = true end

-- Defaults of the shared settings a public source starts with, unless its 'defaults' say otherwise.
local SOURCE_DEFAULTS = {
    UseMinimapSettings = true, -- the shared marker settings' radius, look and texts
    Supertrack         = true,
    HideAtTarget       = true,
}

-- Calls a function of a source; an error goes to the game's error handler (BugGrabber shows it)
-- and counts towards turning the source off. Returns ok and the function's first result.
local function call(source, fn, ...)
    if source.failed then return false end
    local ok, result = pcall(fn, ...)
    if ok then return true, result end
    source.errors = source.errors + 1
    geterrorhandler()(result)
    if source.errors >= MAX_ERRORS and not source.failed then
        source.failed = true
        Addon:Print(string.format("CompassHUD turned off \"%s\" after repeated errors. Reload the UI to try again.", source.publicName))
        restyleMarkerSource(source)
    end
    return false
end

-- The source's function 'fn' wrapped in call() (nil stays nil).
local function protect(source, fn)
    if fn == nil then return nil end
    return function(...)
        local _, result = call(source, fn, ...)
        return result
    end
end

-- World position (on the player's continent) from x, y (world) or mapX, mapY on mapID (0-1).
-- Returns x, y and the map of map coordinates, or nil when the place is not on this continent.
local function worldPosition(x, y, mapID)
    if mapID then
        local xWorld, yWorld, instance = HBD:GetWorldCoordinatesFromZone(x, y, mapID)
        if xWorld and yWorld and instance == player.instance then
            return xWorld, yWorld, mapID
        end
        return nil
    end
    if type(x) == "number" and type(y) == "number" then
        return x, y
    end
end

-- The object a source's scan gets: where the player is, and the calls that report its markers.
local Scan = {}
Scan.__index = Scan

-- The marker reported under 'key' by an earlier scan (kept by this scan), or nil. A marker added
-- while the player was on another map is dropped: add it again.
function Scan:Get(key)
    local source = self.source
    local node = markerNode(source, key)
    if node and node.instance ~= player.uiMapID then
        releaseMarkerNode(source, key)
        return nil
    end
    return node
end

-- Adds the marker 'fields' under 'key' (replacing one with the same key). Place: x, y in world
-- coordinates, or mapX, mapY (0-1) on mapID. Returns the marker, or nil if its place is not on
-- the player's continent.
function Scan:Add(key, fields)
    local source = self.source
    if key == nil or type(fields) ~= "table" then
        error("CompassHUD: Add(key, fields) needs a key and a table", 2)
    end
    if source.nodes[key] then
        releaseMarkerNode(source, key)
    end
    local x, y, mapID
    if fields.mapID then
        x, y, mapID = worldPosition(fields.mapX, fields.mapY, fields.mapID)
    else
        x, y = worldPosition(fields.x, fields.y)
    end
    if not x then return nil end
    -- the marker table is the fields table; fields the shared code owns are set here
    fields.x, fields.y = x, y
    fields.instance, fields.frame, fields.angle, fields.distance = nil, nil, nil, nil
    fields.atlasName = fields.atlas
    fields.waypointMapID = mapID or fields.waypointMapID
    return newMarkerNode(source, key, fields)
end

-- Moves the marker under 'key': x, y in world coordinates, or map coordinates (0-1) on mapID.
-- Returns false if the new place is not on the player's continent (the marker stays).
function Scan:Move(key, x, y, mapID)
    local node = self.source.nodes[key]
    if not node then return false end
    local xWorld, yWorld, map = worldPosition(x, y, mapID)
    if not xWorld then return false end
    if map then
        node.mapX, node.mapY, node.mapID, node.waypointMapID = x, y, map, map
    end
    moveMarkerNode(node, xWorld, yWorld)
    return true
end

-- Removes the marker under 'key' now (markers not reported by a scan are removed anyway).
function Scan:Remove(key)
    releaseMarkerNode(self.source, key)
end

-- What RegisterMarkerSource returns: the source's settings and a rescan request.
local Handle = {}
Handle.__index = Handle

-- The source's setting 'name' (a shared one like "Radius", or one of its own 'options'). For a
-- multiselect option with 'item': whether that item is chosen (items never set use the option's default).
function Handle:GetSetting(name, item)
    local value = Options[self.id .. name]
    if item ~= nil and type(value) == "table" then
        local chosen = value[item]
        if chosen == nil then
            return self.multiDefaults[name] or false
        end
        return chosen
    end
    return value
end

-- Scan again on the next update (e.g. the source's data changed).
function Handle:Rescan()
    self.source.throttle = math.huge
end

local OPTION_TYPES = { toggle = true, select = true, multiselect = true, range = true }

-- AceConfig options for a source's own settings ('options' list), on the General tab after
-- "Enabled". Their defaults go into 'defaults'. An option with 'look' (not a multiselect) is part
-- of the looks (Looks.lua: shared, reset by a ready-made look): source.optionKeys[key] = "look", else
-- "other".
local function sourceOptionArgs(source, handle, options, defaults)
    local args = {}
    source.optionKeys = {}
    for index, option in ipairs(options) do
        local key, kind = option.key, option.type
        if type(key) ~= "string" or not OPTION_TYPES[kind] then
            error("CompassHUD: options[" .. index .. "] needs a key and a type (toggle, select, multiselect or range)", 3)
        end
        source.optionKeys[key] = (option.look and kind ~= "multiselect") and "look" or "other"
        local name = source.prefix .. key
        -- a heading above it; the options after it stay under it until the next one
        if type(option.section) == "string" then
            args["Header" .. name] = { type = "header", order = 13.995 + index / 100, name = option.section }
        end
        local onChange = protect(source, option.onChange)
        local function changed()
            handle:Rescan()
            if onChange then onChange(handle) end
            Addon:UpdateHUDSettings()
        end
        local values = option.values
        if type(values) == "function" then
            local counted = protect(source, values)
            values = function(...)
                -- (only a question, maybe while the list is hidden: like 'disabled' below)
                if optionProbe and not source.failed then return option.values(...) end
                return counted(...)
            end
        end
        local arg = {
            type = kind,
            order = 14 + index / 100,
            name = option.name or key,
            desc = option.desc,
            width = "full",
            values = values,
        }
        -- marked like CompassHUD's own experimental options (docs/OPTIONS.md)
        if option.experimental == true then
            arg.arg = { warning = true }
            arg.desc = WARNING_COLOR .. "Experimental.|r" .. (type(option.desc) == "string" and " " .. option.desc or "")
        end
        -- hidden while it returns true (e.g. a setting that only matters when another is on;
        -- hideUnusableOptions turns 'disabled' into 'hidden')
        local disabled = protect(source, option.disabled)
        if disabled then
            arg.disabled = function()
                -- asked with a setting changed only for the question (withValue, OptionsSearch.lua): an
                -- error says nothing about the source as it is, so it isn't counted
                if optionProbe and not source.failed then return option.disabled(handle) and true or false end
                return disabled(handle) and true or false
            end
        end
        if kind == "range" then
            local min = type(option.min) == "number" and option.min or 0
            local max = type(option.max) == "number" and option.max or 1
            arg.min, arg.max = min, max
            arg.step = type(option.step) == "number" and option.step or nil
            arg.isPercent = option.isPercent and true or nil
            arg.width = nil
            if type(option.default) ~= "number" then
                error("CompassHUD: options[" .. index .. "]: a range needs a number as its default", 3)
            end
        end
        if kind == "multiselect" then
            -- only the choices differing from the default are stored: new items start at the default
            local default = option.default and true or false
            handle.multiDefaults[key] = default
            defaults[key] = {}
            arg.get = function(_, item) return handle:GetSetting(key, item) end
            arg.set = function(_, item, value)
                if value == default then
                    Options[name][item] = nil
                else
                    Options[name][item] = value
                end
                changed()
            end
        else
            defaults[key] = option.default
            arg.set = function(_, value)
                Options[name] = value
                changed()
            end
        end
        args[name] = arg
    end
    return args
end

-- A source's 'nameRules' as addNameRules (Options.lua) wants them, and [key] = setting for its parts.
local function sourceNameRules(id, list, options)
    if type(list) ~= "table" or #list == 0 then return end
    local toggles = {}
    for _, option in ipairs(options) do
        if option.type == "toggle" then toggles[option.key] = true end
    end
    local rules, settings = {}, {}
    for index, def in ipairs(list) do
        if type(def) ~= "table" or type(def.key) ~= "string" then
            error("CompassHUD: nameRules[" .. index .. "] needs a key", 3)
        end
        if def.needs ~= nil and not toggles[def.needs] then
            error("CompassHUD: nameRules[" .. index .. "]: needs must be the key of a toggle in options", 3)
        end
        local setting = id .. "NameRule" .. def.key
        settings[def.key] = setting
        rules[index] = {
            setting = setting,
            name = type(def.name) == "string" and def.name or def.key,
            desc = type(def.desc) == "string" and def.desc or nil,
            default = def.default ~= false,
            needs = def.needs and id .. def.needs or nil,
            needsPath = def.needs and { "Addons", id, "Settings", id .. def.needs } or nil,
        }
    end
    return rules, settings
end

-- Registers a marker source; see docs/API.md. Returns a handle (GetSetting, Rescan).
function API.RegisterMarkerSource(def)
    if type(def) ~= "table" then
        error("CompassHUD: RegisterMarkerSource needs a table", 2)
    end
    local id = def.id
    if type(id) ~= "string" or not id:match("^%a%w*$") then
        error("CompassHUD: RegisterMarkerSource: id must be letters and digits, starting with a letter", 2)
    end
    local profile = Addon.Defaults.profile
    if profile[id .. "Enabled"] ~= nil or profile[id .. "Radius"] ~= nil or profile[id .. "TitleFont"] ~= nil then
        error("CompassHUD: RegisterMarkerSource: the id \"" .. id .. "\" is already in use", 2)
    end
    if type(def.scan) ~= "function" then
        error("CompassHUD: RegisterMarkerSource: scan must be a function", 2)
    end
    local name = type(def.name) == "string" and def.name or id
    local options = type(def.options) == "table" and def.options or {}
    for _, option in ipairs(options) do
        local key = type(option) == "table" and option.key
        if type(key) == "string" and (SHARED_SETTINGS[key] or profile[id .. key] ~= nil) then
            error("CompassHUD: RegisterMarkerSource: the option key \"" .. key .. "\" is already in use", 2)
        end
    end

    local source = { prefix = id, publicName = name, errors = 0 }
    local handle = setmetatable({ id = id, source = source, multiDefaults = {} }, Handle)
    local scan = setmetatable({ source = source }, Scan)

    local defaults = {}
    for setting, value in pairs(SOURCE_DEFAULTS) do defaults[setting] = value end
    for setting, value in pairs(type(def.defaults) == "table" and def.defaults or {}) do
        if SHARED_SETTINGS[setting] then
            defaults[setting] = value
        elseif Addon.db then
            -- (a newer API's setting on an older CompassHUD is ignored, not an error)
            Addon.DEBUG:Info("RegisterMarkerSource " .. id .. ": unknown setting in defaults: " .. tostring(setting))
        end
    end
    local extraArgs = sourceOptionArgs(source, handle, options, defaults)
    source.nameRuleList, source.nameRules = sourceNameRules(id, def.nameRules, options)

    local isAvailable = protect(source, def.isAvailable)
    source.isAvailable = function()
        return not source.failed and (not isAvailable or isAvailable() and true or false)
    end
    source.title = protect(source, def.title)
    source.supertrack = protect(source, def.supertrack)
    source.bypassesRadius = protect(source, def.bypassesRadius)
    source.staysOnHUD = protect(source, def.staysOnHUD)
    local userScan = def.scan
    source.scan = function(_, mapX, mapY, radius)
        scan.uiMapID, scan.instance = player.uiMapID, player.instance
        scan.x, scan.y = player.x, player.y
        scan.mapX, scan.mapY, scan.radius = mapX, mapY, radius
        if not call(source, userScan, scan) then
            -- a failed scan reported only part of the markers: keep the others until the next one
            for key in pairs(source.nodes) do source.seen[key] = true end
        end
    end
    source.defaults = defaults
    local speech = type(def.speech) == "table" and def.speech or {}
    -- (no name here: its toggles are made below)
    source.speech = { default = speech.default and true or false }

    registerMarkerSource(source)
    source.throttle = math.huge -- scan on the first update

    -- (not hidden when the source failed: its page may hold more, e.g. TomTom's crazy arrow tab)
    local function unavailable()
        if not def.isAvailable then return false end
        local ok, available = pcall(def.isAvailable)
        return ok and not available
    end
    local speechName = type(speech.name) == "string" and speech.name or nil
    local speechDesc = type(speech.desc) == "string" and speech.desc or nil
    source.optionsPage = markerModuleOptions(id, {
        name = name,
        order = 1100,
        description = type(def.description) == "string" and def.description or "",
        hidden = unavailable,
        enabledDesc = def.enabledDesc,
        what = type(def.what) == "string" and def.what or "marker",
        titleHeader = type(def.titleHeader) == "string" and def.titleHeader or "Name",
        extraArgs = extraArgs,
        nameRules = source.nameRuleList,
        speechName = speechName,
        speechDesc = speechDesc,
    })
    addAddonSpeech(markerSpeechOption(source), name .. (speechName and " (" .. speechName .. ")" or ""), speechDesc or "Read out these markers when you face them.", unavailable)
    if source.nameRuleList then addNameRules(id, name, 100, source.nameRuleList, unavailable) end

    -- registered after CompassHUD set up its settings (another addon): add them now
    if Addon.db then
        Addon.db:RegisterDefaults(Addon.Defaults)
        source.optionsPage.order = ADDON_PAGE_ORDER -- (OptionsLayout.lua: among the others, A to Z)
        TrackingOption.args[id] = source.optionsPage
        hideUnusableOptions(source.optionsPage) -- (Options.lua; the others got it at setup)
        if nameRuleArgs[id] then hideUnusableOptions(nameRuleArgs[id]) end
        AceConfigRegistry:NotifyChange(Addon.CONST.METADATA.NAME)
    end
    return handle
end
