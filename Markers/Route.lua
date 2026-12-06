-- Routes to a supertracked target on another map through FarstriderLib (optional, presence-checked):
-- flight paths, boats, zeppelins, portals, the tram. The supertracker pointer then aims at the start
-- of the route's next step (the flight master, the dock, the portal) and its name says what to do
-- there ("Fly to Auberdine"). Experimental: FarstriderLib_API.FindTrailTo is documented, the edge
-- list used to find where a step starts is the library's internal data (every use is guarded).
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local type, pcall, ipairs, tostring = type, pcall, ipairs, tostring
local string = string

local HBD = LibStub("HereBeDragons-2.0")
local GetTime = GetTime
local After = C_Timer.After

-- FarstriderLib's EdgeType values (FarstriderLib~Pathfinding.lua)
local EDGE_TRAVEL, EDGE_FLIGHTPATH = 1000, 1001
local EDGE_ITEM, EDGE_SPELL, EDGE_LEAVE_INSTANCE = 1005, 1006, 1007

-- this close to where a step ends, the route is planned again (from there)
local ROUTE_STEP_DONE_YARDS = 60
-- how often setSupertrackerPointers checks the step's end
local ROUTE_CHECK_SECONDS = 1

-- the last planned route: key (target, player map, network version), steps, edges
local routeCache = {}
-- counts FarstriderLib's network rebuilds (a learned flight path, a level up): plan again
local routeGeneration = 0
local rebuildHooked = false
local nextRouteCheck = 0

-- FarstriderLib's API table, when it is loaded and routes are turned on
function routeLibrary()
    local lib = _G.FarstriderLib_API
    if not Options.UseRoutes or type(lib) ~= "table" or type(lib.FindTrailTo) ~= "function" then
        return nil
    end
    if not rebuildHooked and type(lib.RegisterRebuildCallback) == "function" then
        rebuildHooked = true
        lib.RegisterRebuildCallback(function()
            routeGeneration = routeGeneration + 1
            Addon.DEBUG:Info("Route: FarstriderLib rebuilt its network, planning again")
            replanRoute()
        end)
    end
    return lib
end

-- Plan the route again on the next frame (not from within the update that noticed it).
function replanRoute()
    routeCache.key = nil
    After(0, function()
        if resolveSuperTrackedTarget then resolveSuperTrackedTarget("ROUTE") end
    end)
end

-- A FarstriderLib location ({ mapId, pos = {x, y}, isUI }) as HereBeDragons world coordinates.
local function worldFromLoc(loc)
    if type(loc) ~= "table" or not loc.isUI or type(loc.pos) ~= "table" or not loc.mapId then return end
    return HBD:GetWorldCoordinatesFromZone(loc.pos.x, loc.pos.y, loc.mapId)
end

local function nodeLocation(node)
    if type(node) ~= "table" or type(node.getLocation) ~= "function" then return end
    local ok, loc = pcall(node.getLocation, node)
    return ok and loc or nil
end

-- Where a step starts: the first flight master of a chain of flights, the dock, the portal.
-- From the edge list (internal data); nil when it can't be found.
local function stepStart(edges, step)
    if type(edges) ~= "table" or not step.id then return end
    local index
    for i, edge in ipairs(edges) do
        if type(edge) == "table" and type(edge.to) == "table" and edge.to.key == step.id then
            index = i
            break
        end
    end
    if not index then return end
    local edge = edges[index]
    while edge.locaId == EDGE_FLIGHTPATH and index > 1 and type(edges[index - 1]) == "table"
        and edges[index - 1].locaId == EDGE_FLIGHTPATH do
        index = index - 1
        edge = edges[index]
    end
    return nodeLocation(edge.from), edge.locaId
end

local function isActionStep(step, locaId)
    if locaId == EDGE_ITEM or locaId == EDGE_SPELL or locaId == EDGE_LEAVE_INSTANCE then return true end
    local action = type(step.actionOptions) == "table" and step.actionOptions[1]
    return type(action) == "table" and (action.type == "item" or action.type == "spell"
        or action.type == "leave_instance" or action.type == "housing")
end

-- The step of the route to (uiMapID, x, y) the pointer leads to: x, y, uiMap of the place to go
-- (nil for a step done where you stand, like the hearthstone) and the step's text. Nothing when
-- there is no route or the target is reached by just going there.
function routeStep(uiMapID, x, y, playerUiMapId)
    local lib = routeLibrary()
    if not lib or not (uiMapID and x and y and playerUiMapId) then return end
    local key = string.format("%d:%.4f:%.4f:%d:%d", uiMapID, x, y, playerUiMapId, routeGeneration)
    if routeCache.key ~= key then
        routeCache.key = key
        local ok, steps, _, edges = pcall(lib.FindTrailTo, uiMapID, x, y, 0)
        if ok and type(steps) == "table" then
            routeCache.steps, routeCache.edges = steps, edges
        else
            routeCache.steps, routeCache.edges = nil, nil
            if not ok then Addon.DEBUG:Info("Route: FarstriderLib error", tostring(steps)) end
        end
        if Addon.db.profile.Debug and routeCache.steps then
            for i, step in ipairs(routeCache.steps) do
                local loc = step.loc
                Addon.DEBUG:Info(string.format("Route step %d: %s (map %s %.3f %.3f)", i, tostring(step.loca),
                    tostring(loc and loc.mapId), loc and loc.pos and loc.pos.x or 0, loc and loc.pos and loc.pos.y or 0))
            end
        end
    end

    local steps = routeCache.steps
    -- one step (or none): just go there, the pointer aims at the target itself
    if not steps or #steps < 2 then
        routeCache.current = nil
        return
    end
    local step = steps[1]
    local start, locaId = stepStart(routeCache.edges, step)
    routeCache.current = step
    local text = type(step.loca) == "string" and step.loca or nil

    if isActionStep(step, locaId) then
        return nil, nil, nil, text
    end
    -- the start of the step, else where the library says to go
    local loc = (type(start) == "table" and start.isUI and locaId ~= EDGE_TRAVEL and start) or step.loc
    if type(loc) == "table" and loc.isUI and type(loc.pos) == "table" and loc.mapId then
        return loc.pos.x, loc.pos.y, loc.mapId, text
    end
    return nil, nil, nil, text
end

-- The game's target is reached without a route (same map, routes off): no step to watch.
function clearRouteStep()
    routeCache.current = nil
end

-- From setSupertrackerPointers: once the player reaches the end of the current step without a map
-- change (a flight inside the zone, a portal room), plan again from there. A map change re-plans
-- anyway (the zone events resolve the target again, with the player's new map in the key).
function checkRouteProgress()
    local step = routeCache.current
    if not step or not routeCache.key then return end
    local now = GetTime()
    if now < nextRouteCheck then return end
    nextRouteCheck = now + ROUTE_CHECK_SECONDS
    -- once per step: planning from here may give the same step again
    if routeCache.doneStep == step.id then return end
    local px, py, playerInstance = HBD:GetPlayerWorldPosition()
    local cx, cy, instance = worldFromLoc(step.completionLoc)
    if px and cx and instance == playerInstance then
        local distance = HBD:GetWorldDistance(instance, px, py, cx, cy)
        if distance and distance <= ROUTE_STEP_DONE_YARDS then
            routeCache.doneStep = step.id
            Addon.DEBUG:Info("Route: step done, planning again", tostring(step.loca))
            replanRoute()
        end
    end
end
