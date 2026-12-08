-- Routes to a target through a route provider (optional, presence-checked): flight paths, boats,
-- zeppelins, portals, the tram. A supertracker pointer then aims at the start of the route's next
-- step (the flight master, the dock, the portal) and its name says what to do there ("Fly to
-- Auberdine"). Two pointers have a route of their own: the game's target ("game") and TomTom's
-- arrow ("tomtom").
-- Providers (Options.RouteProvider, the other one when it is not loaded): FarstriderLib
-- (FarstriderLib_API.FindTrailTo, answers at once) and Shortest Path Forever
-- (ShortestPathForever.API.PlanRoute, answers a moment later, refuses in combat). Each answer is
-- turned into the same list of steps: { id, text, action (done where you stand), start, finish
-- ({ map, x, y } uiMap places), flight }; the last step is reaching the target.
-- Experimental: FarstriderLib_API.FindTrailTo is documented, the edge list used to find where a
-- step starts is the library's internal data (every use is guarded).
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local type, pcall, ipairs, pairs, tostring = type, pcall, ipairs, pairs, tostring
local string = string

local HBD = LibStub("HereBeDragons-2.0")
local GetTime = GetTime
local After = C_Timer.After
local UnitOnTaxi = UnitOnTaxi
local GetBestMapForUnit = C_Map.GetBestMapForUnit

-- FarstriderLib's EdgeType values (FarstriderLib~Pathfinding.lua)
local EDGE_TRAVEL, EDGE_FLIGHTPATH = 1000, 1001
local EDGE_ITEM, EDGE_SPELL, EDGE_LEAVE_INSTANCE = 1005, 1006, 1007

-- this close to where a step ends, the route is planned again (from there)
local ROUTE_STEP_DONE_YARDS = 60
-- how often setSupertrackerPointers checks the steps
local ROUTE_CHECK_SECONDS = 1
-- a ridden step (flight, boat, zeppelin): been this close to its start, then this far away from it
local RIDE_NEAR_START_YARDS = 40
local RIDE_LEFT_START_YARDS = 100
-- the ride is over this close to its end (a boat docks a bit off), or after this long anyway
local RIDE_END_YARDS = 100
local RIDE_MAX_SECONDS = 15 * 60
-- a provider that can't plan right now (Shortest Path in combat) is asked again after this long
local RETRY_SECONDS = 3
-- an answer that takes longer than this (Shortest Path can take many seconds) puts
-- PLANNING_TEXT after the pointer's name until it comes; a quicker one shows nothing
local PLANNING_TEXT_DELAY = 1
local PLANNING_TEXT = "planning route..."

-- How each pointer's target is looked up again (on the next frame, not from within the update that
-- asked for it): the game's through the target lookup, TomTom's by applying its arrow again.
local refreshers = {
    game = function() if resolveSuperTrackedTarget then resolveSuperTrackedTarget("ROUTE") end end,
    tomtom = function() if reapplyTomTomTarget then reapplyTomTomTarget() end end,
}

-- Per pointer: the last planned route (key = target, player map, network version; target, steps,
-- edges), the step shown (current, its index, kind and start) and the ride (the step being ridden:
-- target, index (nil: a flight not on the route), taxi, since, its end).
local routes = { game = {}, tomtom = {} }
-- counts FarstriderLib's network rebuilds (a learned flight path, a level up): plan again
local routeGeneration = 0
local rebuildHooked = false
local nextRouteCheck = 0
-- the player's map at the last check: TomTom's arrow is not looked up again by the zone events
local lastPlayerMap = nil

local function refreshTarget(name)
    After(0, refreshers[name])
end

-- Plan a pointer's route again (from where the player is now).
function replanRoute(name)
    routes[name].key = nil
    refreshTarget(name)
end

-- Whether a pointer's routes are turned on: the game's target (Supertracker -> Navigation) and
-- TomTom's arrow (TomTom -> Crazy arrow) have a setting each.
local function routeWanted(name)
    if name == "tomtom" then return Options.TomTomRoute end
    return Options.OtherZonePointer == "ROUTE"
end

-- A step's place ({ map, x, y }, a uiMap and 0-1 coordinates) as HereBeDragons world coordinates.
local function worldFromPlace(place)
    if type(place) ~= "table" or not place.map or not place.x or not place.y then return end
    return HBD:GetWorldCoordinatesFromZone(place.x, place.y, place.map)
end

-- A FarstriderLib location ({ mapId, pos = {x, y}, isUI }) as a step's place.
local function placeFromLoc(loc)
    if type(loc) ~= "table" or not loc.isUI or type(loc.pos) ~= "table" or not loc.mapId then return end
    return { map = loc.mapId, x = loc.pos.x, y = loc.pos.y }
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

-- FarstriderLib's steps and edges as the common steps: the place to go is the start of the step
-- (the first flight master of a chain of flights, the dock, the portal), else where the library
-- says to go.
local function farstriderSteps(steps, edges)
    local list = {}
    for i, step in ipairs(steps) do
        if type(step) ~= "table" then return end
        local start, locaId = stepStart(edges, step)
        local loc = (type(start) == "table" and start.isUI and locaId ~= EDGE_TRAVEL and start) or step.loc
        list[i] = {
            id = step.id,
            text = type(step.loca) == "string" and step.loca or nil,
            action = isActionStep(step, locaId),
            start = placeFromLoc(loc),
            finish = placeFromLoc(step.completionLoc),
            flight = locaId == EDGE_FLIGHTPATH,
        }
    end
    return list
end

-- Shortest Path's planned route (PlanRoute: legs with mode, text, from and to) as the common steps:
-- every leg that isn't walking (the walks lead to the next step's start), then reaching the target.
local function shortestPathSteps(planned, goal)
    if type(planned) ~= "table" or type(planned.legs) ~= "table" then return end
    local list = {}
    for _, leg in ipairs(planned.legs) do
        if type(leg) == "table" and leg.mode ~= "walk" then
            local from = type(leg.from) == "table" and leg.from or nil
            list[#list + 1] = {
                -- the same step again after planning from its end must keep its id ("step done")
                id = string.format("%s:%s:%.3f:%.3f", tostring(leg.mode), tostring(from and from.map),
                    from and from.x or 0, from and from.y or 0),
                text = type(leg.text) == "string" and leg.text or nil,
                action = leg.mode == "teleport", -- cast where you stand
                start = from,
                finish = type(leg.to) == "table" and leg.to or nil,
                flight = leg.mode == "flight",
            }
        end
    end
    list[#list + 1] = { id = "goal", start = goal, finish = goal }
    return list
end

-- Shortest Path's own journey, when it goes where the pointer's target is: its steps are the ones
-- in Shortest Path's tracker, and Shortest Path moves them on itself as you go (no planning of our
-- own, no waiting). The same place: within JOURNEY_SAME_YARDS, or the journey is titled after the
-- target ("Fragments of the Past (turn in)" for the quest "Fragments of the Past").
local JOURNEY_SAME_YARDS = 100
-- after a target change, the time Shortest Path gets to start its own journey to it, and how
-- often the wait for that journey checks whether Shortest Path is still planning it
local JOURNEY_GRACE_SECONDS = 0.5
local JOURNEY_CHECK_SECONDS = 3

local function shortestPathAPI()
    local spf = _G.ShortestPathForever
    local api = type(spf) == "table" and spf.API
    return type(api) == "table" and api or nil
end

-- The journey under way, guided, to the target (map, x, y, title); else nil.
local function matchingJourney(uiMapID, x, y, title)
    local api = shortestPathAPI()
    if not (api and type(api.Journey) == "function") then return end
    local ok, journey = pcall(api.Journey)
    local goal = ok and type(journey) == "table" and journey.guided and journey.goal
    if type(goal) ~= "table" or type(journey.legs) ~= "table" then return end
    if type(title) == "string" and title ~= "" and type(goal.title) == "string"
        and goal.title:sub(1, #title) == title then
        return journey
    end
    local gx, gy, gInstance = worldFromPlace(goal)
    local tx, ty, tInstance = HBD:GetWorldCoordinatesFromZone(x, y, uiMapID)
    if gx and tx and gInstance == tInstance then
        local distance = HBD:GetWorldDistance(tInstance, gx, gy, tx, ty)
        if distance and distance <= JOURNEY_SAME_YARDS then return journey end
    end
end

-- Whether Shortest Path is planning its journey right now (Journey() answers "loading" until its
-- first plan is ready).
local function journeyPlanning()
    local api = shortestPathAPI()
    if not (api and type(api.Journey) == "function") then return false end
    local ok, journey, why = pcall(api.Journey)
    return ok and journey == nil and why == "loading"
end

-- Whether the journey's current leg, a ride, is under way: on the flight, or away from its start
-- (the dock: Shortest Path makes the boat the current leg once you are at it). The pointer then
-- shows the step after it.
local function legUnderWay(leg)
    if type(leg) ~= "table" or leg.mode == "walk" then return false end
    if leg.mode == "flight" and UnitOnTaxi("player") then return true end
    local px, py, playerInstance = HBD:GetPlayerWorldPosition()
    local sx, sy, startInstance = worldFromPlace(leg.from)
    if not (px and sx) then return false end
    if startInstance ~= playerInstance then return true end
    local distance = HBD:GetWorldDistance(playerInstance, px, py, sx, sy)
    return distance ~= nil and distance >= RIDE_LEFT_START_YARDS
end

-- The journey's legs (from the current one on) as the common steps.
local function journeySteps(journey)
    local legs = journey.legs
    local first = legUnderWay(legs[1]) and 2 or 1
    local rest = {}
    for i = first, #legs do rest[#rest + 1] = legs[i] end
    return shortestPathSteps({ legs = rest }, journey.goal), legs[1], first == 2
end

-- What the steps are, to tell a changed journey from a notice that changes nothing here (Shortest
-- Path also says when its arrow passed a bend).
local function stepsSignature(steps)
    if not steps then return "" end
    local ids = {}
    for i, step in ipairs(steps) do ids[i] = tostring(step.id) end
    return table.concat(ids, "|")
end

-- The route providers. plan(name, uiMapID, x, y, done, title) calls done(steps) (nil: no route), at
-- once or later; it returns "retry" when the provider can't plan right now (combat, still loading),
-- "journey" when the steps are Shortest Path's journey (moved on by Shortest Path, see above).
local providers = {
    FARSTRIDER = {
        name = "FarstriderLib",
        available = function()
            local lib = _G.FarstriderLib_API
            return type(lib) == "table" and type(lib.FindTrailTo) == "function"
        end,
        plan = function(name, uiMapID, x, y, done)
            local lib = _G.FarstriderLib_API
            if not rebuildHooked and type(lib.RegisterRebuildCallback) == "function" then
                rebuildHooked = true
                lib.RegisterRebuildCallback(function()
                    routeGeneration = routeGeneration + 1
                    Addon.DEBUG:Info("Route: FarstriderLib rebuilt its network, planning again")
                    for pointer, route in pairs(routes) do
                        if not route.ride then replanRoute(pointer) end
                    end
                end)
            end
            local ok, steps, _, edges = pcall(lib.FindTrailTo, uiMapID, x, y, 0)
            if not ok then Addon.DEBUG:Info("Route (" .. name .. "): FarstriderLib error", tostring(steps)) end
            done(ok and type(steps) == "table" and farstriderSteps(steps, edges) or nil)
        end,
    },
    SPF = {
        name = "Shortest Path",
        available = function()
            local spf = _G.ShortestPathForever
            local api = type(spf) == "table" and spf.API
            return type(api) == "table" and type(api.PlanRoute) == "function"
        end,
        plan = function(name, uiMapID, x, y, done, title)
            local journey = matchingJourney(uiMapID, x, y, title)
            if journey then
                local steps, firstLeg, underWay = journeySteps(journey)
                local route = routes[name]
                route.journeyLeg, route.journeyUnderWay = firstLeg, underWay
                route.journeySignature = stepsSignature(steps)
                Addon.DEBUG:Info("Route (" .. name .. "): Shortest Path's journey,", tostring(steps and #steps), "steps")
                done(steps)
                return "journey"
            end
            -- No journey to the target (yet). Shortest Path may be starting one for the same quest
            -- switch ("Route to the focused quest"): planning a route of our own as well would make
            -- it work out the same route twice. So first a moment for it to react, then, while it
            -- is planning a journey, wait for it (watchJourney); else plan our own.
            local route, key = routes[name], routes[name].key
            local function current() return routes[name] == route and route.key == key end
            local goal = { map = uiMapID, x = x, y = y }
            local function planOwn()
                route.waitingForJourney = nil
                local asked = GetTime()
                local ok, cancel, reason = pcall(_G.ShortestPathForever.API.PlanRoute, ADDON_NAME .. "-" .. name, "player", goal,
                    function(planned, why)
                        Addon.DEBUG:Info(string.format("Route (%s): Shortest Path answered after %.1f s: %s legs, %s", name,
                            GetTime() - asked, tostring(type(planned) == "table" and type(planned.legs) == "table" and #planned.legs),
                            tostring(why)))
                        done(shortestPathSteps(planned, goal))
                    end)
                if ok and cancel then return end
                Addon.DEBUG:Info("Route (" .. name .. "): Shortest Path refused", tostring(cancel), tostring(reason))
                done(nil)
                -- can't plan now (in combat): try again in a while
                if ok and (reason == "combat" or reason == "loading") then
                    After(RETRY_SECONDS, function() if current() then replanRoute(name) end end)
                end
            end
            After(JOURNEY_GRACE_SECONDS, function()
                if not current() then return end
                if matchingJourney(uiMapID, x, y, title) then
                    replanRoute(name) -- started meanwhile: follow it
                elseif journeyPlanning() then
                    Addon.DEBUG:Info("Route (" .. name .. "): Shortest Path is planning its journey, waiting for it")
                    route.waitingForJourney = true
                    -- watchJourney hears when it's ready; this also checks every few seconds, in
                    -- case a notice is missed: wait as long as Shortest Path is planning, then
                    -- follow its journey, or plan our own if it went elsewhere
                    local function check()
                        if not (current() and route.waitingForJourney) then return end
                        if matchingJourney(uiMapID, x, y, title) then
                            replanRoute(name)
                        elseif journeyPlanning() then
                            After(JOURNEY_CHECK_SECONDS, check)
                        else
                            planOwn()
                        end
                    end
                    After(JOURNEY_CHECK_SECONDS, check)
                else
                    planOwn()
                end
            end)
        end,
    },
}
local PROVIDER_ORDER = { "FARSTRIDER", "SPF" }

-- The provider used: the chosen one, else the other one that is loaded; nil without any.
local function currentProvider()
    local chosen = providers[Options.RouteProvider]
    if chosen and chosen.available() then return chosen end
    for _, key in ipairs(PROVIDER_ORDER) do
        if providers[key].available() then return providers[key] end
    end
end

-- The route providers that are loaded, for the settings: { key = name }; nil without any.
function routeProviders()
    local list
    for _, key in ipairs(PROVIDER_ORDER) do
        if providers[key].available() then
            list = list or {}
            list[key] = providers[key].name
        end
    end
    return list
end

-- The provider when routes are turned on for the pointer (name: "game" or "tomtom"; nil: for either)
local function routeProvider(name)
    if name and not routeWanted(name) then return nil end
    if not name and not (routeWanted("game") or routeWanted("tomtom")) then return nil end
    return currentProvider()
end

-- Shortest Path says when its journey changed (started, a step taken, planned again, ended): a
-- route that follows the journey reads it again, and a route that doesn't checks whether a journey
-- to its target has just started.
local journeyWatched = false
function watchJourney()
    if journeyWatched then return end
    local api = shortestPathAPI()
    if not (api and type(api.Subscribe) == "function") then return end
    journeyWatched = true
    pcall(api.Subscribe, function()
        if currentProvider() ~= providers.SPF then return end
        for pointer, route in pairs(routes) do
            local goal = route.goal
            if routeWanted(pointer) and goal then
                local journey = matchingJourney(goal.map, goal.x, goal.y, goal.title)
                -- a journey started, ended, or its steps changed
                local changed
                if route.followsJourney then
                    changed = not journey or stepsSignature((journeySteps(journey))) ~= route.journeySignature
                elseif route.waitingForJourney then
                    -- its journey is ready: ours (follow it) or another target's (plan our own)
                    changed = journey ~= nil or not journeyPlanning()
                else
                    changed = journey ~= nil
                end
                if changed then
                    Addon.DEBUG:Info("Route (" .. pointer .. "): Shortest Path's journey changed, reading it again")
                    replanRoute(pointer)
                end
            end
        end
    end)
end

-- The step of a pointer's route (name: "game" or "tomtom") to (uiMapID, x, y) the pointer leads
-- to: x, y, uiMap of the place to go (nil for a step done where you stand, like the hearthstone)
-- and the step's text. Nothing when there is no route or the target is reached by just going there.
-- While riding (see checkRouteProgress) the route is not planned again (from the air or the sea it
-- would be nonsense, and the zones flown over change the player's map): the pointer shows the step
-- after the ride.
function routeStep(name, uiMapID, x, y, playerUiMapId, title)
    local route = routes[name]
    local provider = routeProvider(name)
    if not route or not provider or not (uiMapID and x and y and playerUiMapId) then return end
    if provider == providers.SPF then watchJourney() end
    route.goal = { map = uiMapID, x = x, y = y, title = title }
    local target = string.format("%d:%.4f:%.4f", uiMapID, x, y)
    if route.ride and route.ride.target ~= target then
        route.ride = nil -- another target: the ride is no longer part of its route
    end
    local key = provider.name .. ":" .. target .. ":" .. playerUiMapId .. ":" .. routeGeneration
    if not route.ride and route.key ~= key then
        route.key = key
        route.target = target
        route.steps = nil
        route.waitingForJourney = nil
        -- an answer that comes later looks the target up again; one for an older request is dropped
        local returned = false
        route.planningSince = GetTime()
        Addon.DEBUG:Info("Route (" .. name .. "): planning", key)
        local retry = provider.plan(name, uiMapID, x, y, function(steps)
            if routes[name] ~= route or route.key ~= key then
                Addon.DEBUG:Info("Route (" .. name .. "): answer for an older request dropped", key)
                return
            end
            route.planningSince = nil
            route.steps = steps
            if Addon.db.profile.Debug and steps then
                for i, step in ipairs(steps) do
                    local place = step.start
                    Addon.DEBUG:Info(string.format("Route (%s) step %d: %s (map %s %.3f %.3f)", name, i, tostring(step.text),
                        tostring(place and place.map), place and place.x or 0, place and place.y or 0))
                end
            end
            if returned then refreshTarget(name) end
        end, title)
        returned = true
        -- Shortest Path's journey: moved on by Shortest Path (watchJourney), not by checkRoute
        route.followsJourney = retry == "journey"
        -- still waiting for the answer after a while: show that it's being planned (routePlanningText)
        if route.planningSince then
            After(PLANNING_TEXT_DELAY + 0.1, function()
                if routes[name] == route and route.key == key and route.planningSince then refreshTarget(name) end
            end)
        end
        -- can't plan now (in combat): try again in a while
        if retry == "retry" then
            After(RETRY_SECONDS, function()
                if routes[name] == route and route.key == key then replanRoute(name) end
            end)
        end
    end

    local steps = route.steps
    -- the step to show: the first, or the one after the ride (a flight not on the route: none)
    local index = 1
    if route.ride then
        index = route.ride.index and route.ride.index + 1 or nil
    end
    -- nothing left but going to the target (or no route): the pointer aims at the target itself
    if not steps or not index or #steps - index < 1 then
        route.current = nil
        return
    end
    local step = steps[index]
    route.current, route.currentIndex = step, index
    route.startX, route.startY, route.startInstance = nil, nil, nil
    local text = step.text

    if step.action then
        return nil, nil, nil, text
    end
    local place = step.start
    if place and place.map and place.x and place.y then
        route.startX, route.startY, route.startInstance = worldFromPlace(place)
        return place.x, place.y, place.map, text
    end
    return nil, nil, nil, text
end

-- The text for the pointer's name while its route has been planned for more than
-- PLANNING_TEXT_DELAY seconds (the provider's answer has not come yet), else nil.
function routePlanningText(name)
    local route = routes[name]
    local since = route and route.planningSince
    if since and GetTime() - since >= PLANNING_TEXT_DELAY then return PLANNING_TEXT end
end

-- The pointer's target is reached without a route (same map, routes off): no step to watch.
function clearRouteStep(name)
    if routes[name] then routes[name].current = nil end
end

-- Whether a pointer follows a route right now (a step shown or a ride on the way).
function routeActive(name)
    local route = routes[name]
    return route ~= nil and (route.current ~= nil or route.ride ~= nil)
end

-- A pointer's routes turned off or on: forget its route.
function resetRoute(name)
    routes[name] = {}
end

-- On the way of a step that is ridden (flight, boat, zeppelin): the step is taken.
local function startRide(name, onTaxi, playerInstance)
    local route = routes[name]
    local step = route.current
    -- a flight the route does not have (taken on your own): no step until landing
    local onRoute = not onTaxi or step.flight
    local ex, ey, endInstance = worldFromPlace(step.finish)
    route.ride = {
        target = route.target,
        index = onRoute and route.currentIndex or nil,
        taxi = onTaxi,
        since = GetTime(),
        startInstance = playerInstance,
        endX = onRoute and ex or nil, endY = ey, endInstance = endInstance,
    }
    route.nearStart = nil
    Addon.DEBUG:Info("Route (" .. name .. "): on the way", onTaxi and "(flight)" or "(left the start)", tostring(step.text))
    refreshTarget(name)
end

-- One pointer's route, once a second:
-- * A ridden step is taken once you are on a flight (UnitOnTaxi), or once you were at the step's
--   start, are now away from it and closer to the step's end than its start is (works for flights,
--   boats and zeppelins alike; walking away from the flight master is not getting closer to where
--   the flight ends). The pointer then shows the next step, and nothing is planned during the ride.
-- * The ride ends on landing, near its end, on another continent (a loading screen) or after
--   RIDE_MAX_SECONDS: then the route is planned again from where you are.
-- * Without a ride: once you reach the end of the current step without a map change (a portal
--   room), plan again from there. A map change re-plans anyway (the target is looked up again with
--   the player's new map in the key).
local function checkRoute(name, now, px, py, playerInstance, onTaxi)
    local route = routes[name]
    -- Shortest Path's journey: Shortest Path moves its steps on (watchJourney); here only whether
    -- the current ride got under way (the pointer then shows the step after it)
    if route.followsJourney then
        if route.journeyLeg and legUnderWay(route.journeyLeg) ~= route.journeyUnderWay then
            replanRoute(name)
        end
        return
    end
    local ride = route.ride
    if ride then
        local arrived = (ride.taxi and not onTaxi)
            or (playerInstance and playerInstance ~= ride.startInstance)
            or now - ride.since > RIDE_MAX_SECONDS
        if not arrived and px and ride.endX and ride.endInstance == playerInstance then
            local distance = HBD:GetWorldDistance(playerInstance, px, py, ride.endX, ride.endY)
            arrived = distance ~= nil and distance <= RIDE_END_YARDS
        end
        if arrived then
            Addon.DEBUG:Info("Route (" .. name .. "): arrived, planning again")
            route.ride = nil
            replanRoute(name)
        end
        return
    end

    local step = route.current
    if not step or not route.key then return end
    if onTaxi then
        startRide(name, true, playerInstance)
        return
    end
    if not px then return end
    local cx, cy, endInstance = worldFromPlace(step.finish)
    local toEnd = cx and endInstance == playerInstance and HBD:GetWorldDistance(playerInstance, px, py, cx, cy)

    -- left the start, heading for the end
    local sx, sy = route.startX, route.startY
    if sx and route.startInstance == playerInstance then
        local toStart = HBD:GetWorldDistance(playerInstance, px, py, sx, sy)
        if toStart and toStart <= RIDE_NEAR_START_YARDS then
            route.nearStart = step.id
        elseif toStart and toStart >= RIDE_LEFT_START_YARDS and route.nearStart == step.id and toEnd then
            local startToEnd = HBD:GetWorldDistance(playerInstance, sx, sy, cx, cy)
            if startToEnd and toEnd < startToEnd then
                startRide(name, false, playerInstance)
                return
            end
        end
    end

    -- at the end of a step without a ride; once per step: planning from here may give it again
    if toEnd and toEnd <= ROUTE_STEP_DONE_YARDS and route.doneStep ~= step.id then
        route.doneStep = step.id
        Addon.DEBUG:Info("Route (" .. name .. "): step done, planning again", tostring(step.text))
        replanRoute(name)
    end
end

-- From setSupertrackerPointers: checks both pointers' routes once a second, and looks TomTom's
-- arrow up again when the player's map changed (the zone events only look up the game's target).
function checkRouteProgress()
    local now = GetTime()
    if now < nextRouteCheck then return end
    nextRouteCheck = now + ROUTE_CHECK_SECONDS
    if not routeProvider() then return end

    local playerMap = GetBestMapForUnit("player")
    if playerMap and playerMap ~= lastPlayerMap then
        local first = lastPlayerMap == nil
        lastPlayerMap = playerMap
        if not first and routeWanted("tomtom") and not routes.tomtom.ride then refreshTarget("tomtom") end
    end

    local px, py, playerInstance = HBD:GetPlayerWorldPosition()
    local onTaxi = UnitOnTaxi("player")
    for name in pairs(routes) do
        if routeWanted(name) then
            checkRoute(name, now, px, py, playerInstance, onTaxi)
        end
    end
end
