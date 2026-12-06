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
local UnitOnTaxi = UnitOnTaxi

-- FarstriderLib's EdgeType values (FarstriderLib~Pathfinding.lua)
local EDGE_TRAVEL, EDGE_FLIGHTPATH = 1000, 1001
local EDGE_ITEM, EDGE_SPELL, EDGE_LEAVE_INSTANCE = 1005, 1006, 1007

-- this close to where a step ends, the route is planned again (from there)
local ROUTE_STEP_DONE_YARDS = 60
-- how often setSupertrackerPointers checks the step's end
local ROUTE_CHECK_SECONDS = 1
-- a ridden step (flight, boat, zeppelin): been this close to its start, then this far away from it
local RIDE_NEAR_START_YARDS = 40
local RIDE_LEFT_START_YARDS = 100
-- the ride is over this close to its end (a boat docks a bit off), or after this long anyway
local RIDE_END_YARDS = 100
local RIDE_MAX_SECONDS = 15 * 60

-- the last planned route: key (target, player map, network version), target, steps, edges, the
-- step shown (current, its index, kind and start)
local routeCache = {}
-- the step being ridden: target, index (nil: a flight not on the route), taxi, since, its end
local ride = nil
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
-- While riding (ride, see checkRouteProgress) the route is not planned again (from the air or the
-- sea it would be nonsense, and the zones flown over change the player's map): the pointer shows
-- the step after the ride.
function routeStep(uiMapID, x, y, playerUiMapId)
    local lib = routeLibrary()
    if not lib or not (uiMapID and x and y and playerUiMapId) then return end
    local target = string.format("%d:%.4f:%.4f", uiMapID, x, y)
    if ride and ride.target ~= target then
        ride = nil -- another target: the ride is no longer part of its route
    end
    local key = target .. ":" .. playerUiMapId .. ":" .. routeGeneration
    if not ride and routeCache.key ~= key then
        routeCache.key = key
        routeCache.target = target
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
    -- the step to show: the first, or the one after the ride (a flight not on the route: none)
    local index = 1
    if ride then
        index = ride.index and ride.index + 1 or nil
    end
    -- nothing left but going to the target (or no route): the pointer aims at the target itself
    if not steps or not index or #steps - index < 1 then
        routeCache.current = nil
        return
    end
    local step = steps[index]
    local start, locaId = stepStart(routeCache.edges, step)
    routeCache.current, routeCache.currentIndex, routeCache.currentLocaId = step, index, locaId
    routeCache.startX, routeCache.startY, routeCache.startInstance = nil, nil, nil
    local text = type(step.loca) == "string" and step.loca or nil

    if isActionStep(step, locaId) then
        return nil, nil, nil, text
    end
    -- the start of the step, else where the library says to go
    local loc = (type(start) == "table" and start.isUI and locaId ~= EDGE_TRAVEL and start) or step.loc
    if type(loc) == "table" and loc.isUI and type(loc.pos) == "table" and loc.mapId then
        routeCache.startX, routeCache.startY, routeCache.startInstance = worldFromLoc(loc)
        return loc.pos.x, loc.pos.y, loc.mapId, text
    end
    return nil, nil, nil, text
end

-- The game's target is reached without a route (same map, routes off): no step to watch.
function clearRouteStep()
    routeCache.current = nil
end

-- Routes turned off or on: forget everything.
function resetRoute()
    routeCache = {}
    ride = nil
end

-- Show the step after the ride, without planning again (on the next frame, not from within the
-- update that noticed it).
local function refreshRouteTarget()
    After(0, function()
        if resolveSuperTrackedTarget then resolveSuperTrackedTarget("ROUTE") end
    end)
end

-- On the way of a step that is ridden (flight, boat, zeppelin): the step is taken.
local function startRide(onTaxi, playerInstance)
    local step = routeCache.current
    -- a flight the route does not have (taken on your own): no step until landing
    local onRoute = not onTaxi or routeCache.currentLocaId == EDGE_FLIGHTPATH
    local ex, ey, endInstance = worldFromLoc(step.completionLoc)
    ride = {
        target = routeCache.target,
        index = onRoute and routeCache.currentIndex or nil,
        taxi = onTaxi,
        since = GetTime(),
        startInstance = playerInstance,
        endX = onRoute and ex or nil, endY = ey, endInstance = endInstance,
    }
    routeCache.nearStart = nil
    Addon.DEBUG:Info("Route: on the way", onTaxi and "(flight)" or "(left the start)", tostring(step.loca))
    refreshRouteTarget()
end

-- From setSupertrackerPointers, once a second:
-- * A ridden step is taken once you are on a flight (UnitOnTaxi), or once you were at the step's
--   start, are now away from it and closer to the step's end than its start is (works for flights,
--   boats and zeppelins alike; walking away from the flight master is not getting closer to where
--   the flight ends). The pointer then shows the next step, and nothing is planned during the ride.
-- * The ride ends on landing, near its end, on another continent (a loading screen) or after
--   RIDE_MAX_SECONDS: then the route is planned again from where you are.
-- * Without a ride: once you reach the end of the current step without a map change (a portal
--   room), plan again from there. A map change re-plans anyway (the zone events resolve the target
--   again, with the player's new map in the key).
function checkRouteProgress()
    if not routeCache.key and not ride then return end
    local now = GetTime()
    if now < nextRouteCheck then return end
    nextRouteCheck = now + ROUTE_CHECK_SECONDS
    local px, py, playerInstance = HBD:GetPlayerWorldPosition()
    local onTaxi = UnitOnTaxi("player")

    if ride then
        local arrived = (ride.taxi and not onTaxi)
            or (playerInstance and playerInstance ~= ride.startInstance)
            or now - ride.since > RIDE_MAX_SECONDS
        if not arrived and px and ride.endX and ride.endInstance == playerInstance then
            local distance = HBD:GetWorldDistance(playerInstance, px, py, ride.endX, ride.endY)
            arrived = distance ~= nil and distance <= RIDE_END_YARDS
        end
        if arrived then
            Addon.DEBUG:Info("Route: arrived, planning again")
            ride = nil
            replanRoute()
        end
        return
    end

    local step = routeCache.current
    if not step then return end
    if onTaxi then
        startRide(true, playerInstance)
        return
    end
    if not px then return end
    local cx, cy, endInstance = worldFromLoc(step.completionLoc)
    local toEnd = cx and endInstance == playerInstance and HBD:GetWorldDistance(playerInstance, px, py, cx, cy)

    -- left the start, heading for the end
    local sx, sy = routeCache.startX, routeCache.startY
    if sx and routeCache.startInstance == playerInstance then
        local toStart = HBD:GetWorldDistance(playerInstance, px, py, sx, sy)
        if toStart and toStart <= RIDE_NEAR_START_YARDS then
            routeCache.nearStart = step.id
        elseif toStart and toStart >= RIDE_LEFT_START_YARDS and routeCache.nearStart == step.id and toEnd then
            local startToEnd = HBD:GetWorldDistance(playerInstance, sx, sy, cx, cy)
            if startToEnd and toEnd < startToEnd then
                startRide(false, playerInstance)
                return
            end
        end
    end

    -- at the end of a step without a ride; once per step: planning from here may give it again
    if toEnd and toEnd <= ROUTE_STEP_DONE_YARDS and routeCache.doneStep ~= step.id then
        routeCache.doneStep = step.id
        Addon.DEBUG:Info("Route: step done, planning again", tostring(step.loca))
        replanRoute()
    end
end
