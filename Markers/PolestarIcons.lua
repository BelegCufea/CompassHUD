-- Polestar icons: the icons Polestar places on the minimap (quest objectives, hand-ins, available
-- quests, rares and treasures, flight masters, docks, inns, services, the guide's target and spawn
-- spots, ...) as markers of their own module; the end of the travel leg under way (the flight
-- master, dock or portal Polestar's arrow leads to, from its public Nav.API.Target) and Polestar's
-- final target (its target pin) as sources of their own, so each can be turned on alone. The pages
-- are tabs of Tracking -> Polestar (polestarOptionsPage, Options.lua).
-- Which icons exist is left to Polestar's own settings: only its layers that it draws on the
-- minimap (and has not hidden) are read. Polestar draws all its map icons through Polestar.Pins,
-- whose layers say whether they show on the minimap only when they are set; so Pins.SetLayer and
-- Pins.ClearLayer are hooked (Polestar's modules set their layers from login on, after this file
-- loads). Icons and colors are Polestar's own (Pins.IconPath, Pins.PinColor), positions are turned
-- into map coordinates by Polestar (Compat.MapToWorld / WorldToMap). None of this is a public
-- interface of Polestar: everything is presence-checked and called in pcall.
-- Uses only the public interface for the marker source (CompassHUD.RegisterMarkerSource, API.lua).
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, type, pcall, tostring, setmetatable, hooksecurefunc = pairs, type, pcall, tostring, setmetatable, hooksecurefunc
local concat = table.concat

local IsAddOnLoaded = C_AddOns.IsAddOnLoaded

local TARGET_LAYER = "nav.target" -- Polestar's target pin: its final target (the destination)
local ROUTE_LAYER = "nav.route"   -- the trip's stops (world map only): set again when the route changes
local EDGE = { edge = true }      -- marker data of pins Polestar keeps at the minimap's rim
local LEG_END_KEY = "legEnd"      -- the leg end's marker (there is one)

local function ns()
    local polestar = _G.Polestar
    return type(polestar) == "table" and polestar or nil
end

local function pinsTable()
    local P = ns()
    local Pins = P and P.Pins
    return type(Pins) == "table" and Pins or nil
end

local function polestarIconsLoaded()
    return IsAddOnLoaded("Polestar") and pinsTable() ~= nil
end

-- Polestar's layers as they were last set: name -> { pins = { pin, ... }, minimap = bool, edge = bool }
local layers = {}
local source, legSource, destinationSource -- the registrations' handles (icons, leg end, destination)

-- A layer set or cleared: scan again what shows it (the target pin and the route: where the leg
-- ends and the destination; any other layer: the icons, and the leg end, which may take one over)
local function rescanFor(name)
    if name == TARGET_LAYER or name == ROUTE_LAYER then
        if legSource then legSource:Rescan() end
        if destinationSource then destinationSource:Rescan() end
    else
        if source then source:Rescan() end
        if legSource then legSource:Rescan() end
    end
end

local function hookLayers()
    local Pins = pinsTable()
    if not (Pins and type(Pins.SetLayer) == "function" and type(Pins.ClearLayer) == "function") then return end
    hooksecurefunc(Pins, "SetLayer", function(name, pins, opts)
        if type(name) ~= "string" then return end
        opts = type(opts) == "table" and opts or {}
        layers[name] = {
            pins = type(pins) == "table" and pins or {},
            minimap = opts.minimap ~= false,
            -- drawn at the minimap's rim when out of range: at any distance here too
            edge = opts.edge == true,
        }
        rescanFor(name)
    end)
    hooksecurefunc(Pins, "ClearLayer", function(name)
        if layers[name] then
            layers[name] = nil
            rescanFor(name)
        end
    end)
end
if IsAddOnLoaded("Polestar") then hookLayers() end

local function call(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
    Addon.DEBUG:Info("Polestar icons: " .. tostring(a))
end

-- A pin's name: its label, else the first line of its tooltip (a text, or a function that fills
-- a tooltip: called with a stand-in that keeps the first line it is given).
local captured
local function capture(_, text)
    if not captured and type(text) == "string" and text ~= "" then captured = text end
end
local function noop() end
local fakeTooltip = setmetatable({ SetText = capture, AddLine = capture, AddDoubleLine = capture },
    { __index = function() return noop end })

local function pinText(pin)
    if type(pin.label) == "string" and pin.label ~= "" then return pin.label end
    local tooltip = pin.tooltip
    if type(tooltip) == "string" and tooltip ~= "" then
        return tooltip:match("^[^\n]+") or tooltip
    end
    if type(tooltip) == "function" then
        captured = nil
        pcall(tooltip, fakeTooltip)
        local text = captured
        captured = nil
        return text
    end
end

-- The same with the quest and what to do on a line each, like the Polestar pointer's name.
local function pinName(pin)
    local text = pinText(pin)
    return text and splitQuestTitle(text)
end

-- A pin's icon and color as Polestar draws it: its icon file (a map mark's glyph), or the
-- Polestar pin's disc, tinted in the pin's color.
local function pinLook(Pins, pin)
    local texture = call(Pins.IconPath, pin.icon)
    if not texture then
        local look = type(Pins.look) == "table" and Pins.look
        texture = look and type(look.fillTex) == "string" and look.fillTex or nil
    end
    local r, g, b, a = call(Pins.PinColor, pin)
    local color = type(r) == "number" and { r = r, g = g or 1, b = b or 1, a = a or 1 } or nil
    return texture, color
end

-- A pin's place in Polestar's world coordinates (continent, yards), worked out once per pin
-- (a layer that changes is set again with new pin tables).
local placeOf = setmetatable({}, { __mode = "k" })
local function pinPlace(C, pin)
    local place = placeOf[pin]
    if place == nil then
        local c, wx, wy = pin.c, pin.wx, pin.wy
        if not (c and type(wx) == "number" and type(wy) == "number") then
            c, wx, wy = call(C.MapToWorld, pin.map, pin.x, pin.y, pin.f)
        end
        place = (c and type(wx) == "number" and type(wy) == "number") and { c, wx, wy } or false
        placeOf[pin] = place
    end
    return place or nil
end

-- A pin as a marker, on the player's map (Polestar turns its place into map coordinates), with
-- Polestar's icon, color and name. Kept while the pin is the same table.
local function addPin(scan, Pins, C, pin, place, data)
    if scan:Get(pin) then return end
    local x, y = call(C.WorldToMap, place[1], place[2], place[3], scan.uiMapID)
    if type(x) ~= "number" or type(y) ~= "number" then return end
    local texture, color = pinLook(Pins, pin)
    scan:Add(pin, {
        mapID = scan.uiMapID, mapX = x / 100, mapY = y / 100,
        name = pinName(pin),
        texture = texture,
        color = color,
        data = data,
    })
end

-- Polestar draws nothing while it is hidden
local function polestarHidden(P)
    return type(P.Hidden) == "function" and call(P.Hidden) and true or false
end

-- What scans need: Polestar, its Pins and Compat, the player's place in Polestar's world
-- coordinates; nil while any is missing or Polestar is hidden.
local function scanContext()
    local P = ns()
    local Pins = pinsTable()
    local C = P and type(P.Compat) == "table" and P.Compat
    if not (Pins and C) or polestarHidden(P) then return end
    local pc, px, py = call(C.GetPlayerWorldPosition)
    if not (pc and px and py) then return end
    return Pins, C, pc, px, py
end

-- Polestar's target pin (its final target, Nav.GetTarget: the destination) and its place, when
-- Polestar shows it on this continent.
local function targetPin(Pins, C, pc)
    local layer = layers[TARGET_LAYER]
    if not (layer and call(Pins.IsLayerVisible, TARGET_LAYER)) then return end
    for _, pin in pairs(layer.pins) do
        local place = type(pin) == "table" and pinPlace(C, pin)
        if place and place[1] == pc then return pin, place end
    end
end

local function navTable()
    local P = ns()
    local N = P and P.Nav
    return type(N) == "table" and N or nil
end

local function validPlace(place)
    return type(place) == "table" and type(place.map) == "number"
        and type(place.x) == "number" and type(place.y) == "number"
end

-- Where Polestar's arrow leads (its public Nav.API.Target, what the Polestar pointer reads): the
-- stop of the leg under way (its 'next': flight master, dock, portal) while more legs follow, else
-- the target. Returns that place (map, x, y in 0-1), its place in Polestar's world coordinates and
-- whether it is a stop; nil without a target, while Polestar steps aside (handedOff, as its arrow)
-- or on another continent.
local function legEnd(C, pc)
    local N = navTable()
    local API = N and N.API
    if type(API) ~= "table" or type(API.Target) ~= "function" then return end
    local t = call(API.Target)
    if not validPlace(t) or t.handedOff then return end
    local stop = validPlace(t.next) and t.next or nil
    local aim = stop or t
    local c, wx, wy = call(C.MapToWorld, aim.map, aim.x * 100, aim.y * 100)
    if c ~= pc or type(wx) ~= "number" or type(wy) ~= "number" then return end
    return aim, { c, wx, wy }, stop ~= nil
end

local POLESTAR_UI_MEDIA = "Interface\\AddOns\\Polestar\\Media\\UI\\"

-- Polestar's glyph for the way the trip goes on from the stop ahead (the flight, the boat, the
-- portal, ...: Media\UI\travel-*, its arrow's Nav.arrow.LegGlyph), the leg after the one under way
-- (found as API.Target finds the stop: legs to a point on the way are skipped). Nil when any of it
-- is missing; "icon-goto" for a walk.
local function stopGlyph()
    local N = navTable()
    if not N then return end
    local arrow = N.arrow
    if type(N.GetRoute) ~= "function" or type(arrow) ~= "table" or type(arrow.LegGlyph) ~= "function" then return end
    local legs, ci = call(N.GetRoute)
    if type(legs) ~= "table" or type(ci) ~= "number" then return end
    while ci < #legs and type(legs[ci]) == "table" and legs[ci].via do ci = ci + 1 end
    local after = legs[ci + 1]
    if type(after) ~= "table" then return end
    local name = call(arrow.LegGlyph, after)
    if type(name) == "string" and name:match("^[%w%-_]+$") then return POLESTAR_UI_MEDIA .. name end
end

-- Polestar's arrow color (Nav.RGB "arrow", what its target pin wears), or nil
local function arrowColor()
    local N = navTable()
    local r, g, b = call(N and N.RGB, "arrow")
    if type(r) == "number" then return { r = r, g = g or 1, b = b or 1, a = 1 } end
end

-- The icon Polestar shows on the minimap at the leg end (the flight master's, the dock's, ...):
-- the closest one within the leg end's "Take over icons within" (yards), or nil; none while
-- "Take over the icon at its place" is off.
local function legEndIcon(Pins, C, legPlace)
    if not legSource:GetSetting("TakeOver") then return end
    local near = legSource:GetSetting("TakeOverYards") or 0
    local best, bestDistance = nil, near * near
    for name, layer in pairs(layers) do
        if name ~= TARGET_LAYER and layer.minimap and call(Pins.IsLayerVisible, name) then
            for _, pin in pairs(layer.pins) do
                if type(pin) == "table" and not pin.areaOnly then
                    local place = pinPlace(C, pin)
                    if place and place[1] == legPlace[1] then
                        local dx, dy = place[2] - legPlace[2], place[3] - legPlace[3]
                        local distance = dx * dx + dy * dy
                        if distance <= bestDistance then best, bestDistance = pin, distance end
                    end
                end
            end
        end
    end
    return best
end

-- The leg end's look at a stop without an icon to take over: Polestar's glyph for the way on in
-- its arrow color, else its target mark.
local function stopLook(Pins)
    local glyph = stopGlyph()
    if glyph then return glyph, arrowColor() end
    return call(Pins.IconPath, "map:target"), arrowColor()
end

-- The end of the travel leg: where Polestar's arrow leads (legEnd: the flight master, dock or
-- portal of the leg under way, else the goal). (Polestar's target pin, layer nav.target, is always
-- the goal: that is the destination source below.) A source of its own, so it can be on without
-- the other icons; shown at any distance, also while Polestar's own minimap pins are off. It uses
-- the shared marker settings unless "Use shared marker settings" is off. It takes over the icon
-- Polestar shows at its place (legEndIcon: that icon's look, which the icons source then leaves
-- out); at a stop without one it shows Polestar's glyph for the way on (stopGlyph), at the goal
-- Polestar's target pin; larger and on a ring in Polestar's arrow color.
legSource = CompassHUD.RegisterMarkerSource({
    id = "PolestarLegEnd",
    name = "Polestar leg end",
    description = "A marker where Polestar's arrow leads: the flight master, dock or portal where the travel leg under way ends, else the goal. It is shown at any distance. Turn off \"Use shared marker settings\" to give it a look of its own.",
    enabledDesc = "Polestar has no public interface for its map pins, so a Polestar update may turn this off until CompassHUD is updated.",
    what = "leg end",
    isAvailable = polestarIconsLoaded,
    options = {
        {
            key = "TakeOver",
            type = "toggle",
            name = "Take over the icon at its place",
            desc = "When Polestar shows one of its minimap icons where the leg ends (the flight master, the dock, ...), the leg end shows that icon instead of Polestar's target mark, and the icon is not shown a second time.",
            default = true,
        },
        {
            key = "TakeOverYards",
            type = "range",
            name = "Take over icons within",
            desc = "Yards from the leg end: the closest of Polestar's icons this near is taken over.",
            min = 5, max = 60, step = 1,
            default = 20,
            disabled = function(handle) return not handle:GetSetting("TakeOver") end,
        },
        {
            key = "Size",
            type = "range",
            name = "Size",
            desc = "The leg end's icon size, relative to the other icons.",
            min = 0.5, max = 2.5, step = 0.05, isPercent = true,
            default = 1.3,
            look = true,
        },
        {
            key = "Ring",
            type = "toggle",
            name = "Ring",
            desc = "A ring in Polestar's arrow color behind the leg end, so it stands out among the other icons.",
            default = true,
            look = true,
        },
        {
            key = "StayOnHUD",
            type = "toggle",
            name = "Stay on HUD",
            desc = "When the leg end is outside the compass, it stays at the compass's edge on the side where it lies, like the pointers with \"Pointers stay on HUD\" (with the out-of-HUD indicator when Supertracker -> \"Pointer Out-of-HUD indicator\" is on).",
            default = true,
        },
    },
    speech = {
        default = false,
        name = "Polestar leg end",
        desc = "The leg end marker of Tracking -> Polestar -> Leg end (turn it on there).",
    },
    scan = function(scan)
        local Pins, C, pc = scanContext()
        if not Pins then return end
        local aim, place, isStop = legEnd(C, pc)
        if not aim then return end
        local icon = legEndIcon(Pins, C, place)
        local pin = not isStop and not icon and targetPin(Pins, C, pc) or nil
        local texture, color
        if icon or pin then
            texture, color = pinLook(Pins, icon or pin)
        else
            texture, color = stopLook(Pins)
        end
        local name = type(aim.title) == "string" and aim.title ~= "" and splitQuestTitle(aim.title, aim.quest)
            or (icon or pin) and pinName(icon or pin) or nil
        local size, showRing = legSource:GetSetting("Size") or 1, legSource:GetSetting("Ring") and true or false
        local ring = showRing and arrowColor() or nil
        -- added again only when something of it changed
        local look = concat({ aim.map, aim.x, aim.y, tostring(name), tostring(texture), size, tostring(showRing),
            color and (color.r .. "," .. color.g .. "," .. color.b) or "-",
            ring and (ring.r .. "," .. ring.g .. "," .. ring.b) or "-" }, ":")
        local node = scan:Get(LEG_END_KEY)
        if node and node.data and node.data.look == look then return end
        scan:Add(LEG_END_KEY, {
            mapID = aim.map, mapX = aim.x, mapY = aim.y,
            name = name,
            texture = texture,
            color = color,
            scale = size,
            ring = ring,
            data = { look = look },
        })
    end,
    bypassesRadius = function() return true end,
    -- held at the compass's edge when out of sight, like a pointer
    staysOnHUD = function() return legSource:GetSetting("StayOnHUD") end,
})

-- Polestar's final target: its target pin (layer nav.target), as Polestar draws it, larger and on a
-- ring in its color. Not shown while the leg end is on and already there (on the last leg).
destinationSource = CompassHUD.RegisterMarkerSource({
    id = "PolestarDestination",
    name = "Polestar destination",
    description = "A marker at Polestar's final target, the goal of the whole trip, also while the trip goes on by flight master, boat or portal first. It is Polestar's own target pin, shown at any distance. On the last leg the leg end marker is the same place: then only the leg end is shown, while it is on. Turn off \"Use shared marker settings\" to give it a look of its own.",
    enabledDesc = "Polestar has no public interface for its map pins, so a Polestar update may turn this off until CompassHUD is updated.",
    what = "destination",
    isAvailable = polestarIconsLoaded,
    options = {
        {
            key = "Size",
            type = "range",
            name = "Size",
            desc = "The destination's icon size, relative to the other icons.",
            min = 0.5, max = 2.5, step = 0.05, isPercent = true,
            default = 1.3,
            look = true,
        },
        {
            key = "Ring",
            type = "toggle",
            name = "Ring",
            desc = "A ring in Polestar's arrow color behind the destination, so it stands out among the other icons.",
            default = true,
            look = true,
        },
        {
            key = "StayOnHUD",
            type = "toggle",
            name = "Stay on HUD",
            desc = "When the destination is outside the compass, it stays at the compass's edge on the side where it lies, like the pointers with \"Pointers stay on HUD\" (with the out-of-HUD indicator when Supertracker -> \"Pointer Out-of-HUD indicator\" is on).",
            default = true,
        },
    },
    speech = {
        default = false,
        name = "Polestar destination",
        desc = "The destination marker of Tracking -> Polestar -> Destination (turn it on there).",
    },
    scan = function(scan)
        local Pins, C, pc = scanContext()
        if not Pins then return end
        local pin, place = targetPin(Pins, C, pc)
        if not pin then return end
        if legSource:GetSetting("Enabled") then
            local aim, _, isStop = legEnd(C, pc)
            if aim and not isStop then return end -- (the leg end shows it)
        end
        local size, showRing = destinationSource:GetSetting("Size") or 1, destinationSource:GetSetting("Ring") and true or false
        local node = scan:Get(pin)
        local data = node and node.data
        if data and data.size == size and data.ring == showRing then return end
        local x, y = call(C.WorldToMap, place[1], place[2], place[3], scan.uiMapID)
        if type(x) ~= "number" or type(y) ~= "number" then return end
        local texture, color = pinLook(Pins, pin)
        scan:Add(pin, {
            mapID = scan.uiMapID, mapX = x / 100, mapY = y / 100,
            name = pinName(pin),
            texture = texture,
            color = color,
            scale = size,
            ring = showRing and color or nil,
            data = { size = size, ring = showRing },
        })
    end,
    bypassesRadius = function() return true end,
    staysOnHUD = function() return destinationSource:GetSetting("StayOnHUD") end,
})

source = CompassHUD.RegisterMarkerSource({
    id = "PolestarIcons",
    name = "Polestar icons",
    description = "Shows the icons Polestar places on the minimap: those Polestar's own settings show there. Its target pin is the Destination tab's.",
    enabledDesc = "Polestar has no public interface for its icons, so a Polestar update may turn this off until CompassHUD is updated.",
    what = "icon",
    isAvailable = polestarIconsLoaded,
    speech = {
        default = false,
        name = "Polestar icons",
        desc = "The icons shown by Tracking -> Polestar -> Minimap icons (turn them on there).",
    },

    -- icons Polestar no longer shows are not reported and are removed
    scan = function(scan)
        local Pins, C, pc, px, py = scanContext()
        if not Pins then return end
        local radius2 = scan.radius * scan.radius
        -- the icon the leg end takes over, while the leg end is on
        local legIcon
        if legSource:GetSetting("Enabled") and legSource:GetSetting("TakeOver") then
            local aim, legPlace = legEnd(C, pc)
            legIcon = aim and legEndIcon(Pins, C, legPlace)
        end
        for name, layer in pairs(layers) do
            -- (the target pin is the destination source's)
            if name ~= TARGET_LAYER and layer.minimap and call(Pins.IsLayerVisible, name) then
                for _, pin in pairs(layer.pins) do
                    if type(pin) == "table" and not pin.areaOnly and pin ~= legIcon then
                        local place = pinPlace(C, pin)
                        if place and place[1] == pc then
                            local dx, dy = place[2] - px, place[3] - py
                            if layer.edge or dx * dx + dy * dy <= radius2 then
                                addPin(scan, Pins, C, pin, place, layer.edge and EDGE or nil)
                            end
                        end
                    end
                end
            end
        end
    end,

    -- icons Polestar keeps at the minimap's rim (e.g. your corpse): at any distance
    bypassesRadius = function(node)
        return node.data and node.data.edge or false
    end,
})
