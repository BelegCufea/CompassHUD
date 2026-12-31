-- Shortest Path Forever: its journey as a supertracker pointer that follows the walking path (the
-- dotted line on its maps) bend by bend, as its direction arrow does. Read through its public
-- interface, ShortestPathForever.API (version 2 or later): Guidance() gives the walk under way (waypoints),
-- Journey() the destination's name and the step under way, Subscribe() says when either changed.
-- Everything is presence-checked and called in pcall.
-- Where the player is on the walk is worked out here, on every update: the pointer's target is the
-- next bend ahead, and its distance is the rest of the walk along the path (frame.pathRest); the
-- direction it shows is where the walk leads over the next yards (lookAheadBearing).
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local type, pcall, tostring = type, pcall, tostring
local math, table = math, table

local HBD = LibStub("HereBeDragons-2.0")
local GetTime = GetTime

local POLL_SECONDS = 1            -- re-read the guidance this often, also without a change notice
local BEND_REACHED = 12           -- yards: a bend this close counts as passed, the pointer aims at the next
local SEARCH_BACK, SEARCH_AHEAD = 2, 12 -- segments around the last place on the walk looked at
local BACK_MARGIN = 4             -- yards an earlier segment must be closer by to step back to it
-- the shown direction: a weighted average of the directions to places along the walk, at these
-- parts of the "Look ahead" setting's yards (nearer ones count more), so it turns into a bend early
-- and ignores small zig-zags
local AHEAD_PARTS = { 0.25, 0.5, 0.75, 1 }
local AHEAD_WEIGHTS = { 4, 3, 2, 1 }
local EASE = 6                    -- how fast the shown direction follows the walk (per second)
local SNAP = math.pi / 2          -- a bigger change of direction (new walk, loading screen) is not eased

local subscribed = false
local dirty = true                -- a change notice came: read the destination and step again
local lastPoll = 0
local last = {}                   -- the destination's name, and what the pointer was set to
-- the walk under way: { key, places = { {map, x, y} }, world = { {x, y, instance} }, rest = { yards
-- from a waypoint to the walk's end }, progress = the segment the player is on }
local walk
local aheadBearing                -- the direction the walk leads in from the player (lookAheadBearing)

-- Shortest Path's interface, or nil without the addon (or with a version older than 2, which has no
-- Guidance). A later version is used as long as its calls are there: every call is presence-checked,
-- in pcall and its answer type-checked, so a changed call stops the pointer instead of breaking it,
-- and the pointer keeps working when a new version changes only calls it doesn't use.
local function api()
    local spf = _G.ShortestPathForever
    local API = type(spf) == "table" and spf.API
    if type(API) ~= "table" or type(API.version) ~= "number" or API.version < 2
        or type(API.Guidance) ~= "function" then return end
    return API
end

function shortestPathLoaded()
    return api() ~= nil
end

local function call(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    Addon.DEBUG:Info("Shortest Path: " .. tostring(a))
end

local function validPlace(place)
    return type(place) == "table" and type(place.map) == "number"
        and type(place.x) == "number" and type(place.y) == "number"
end

local function stopTracking()
    local target = supertrackTargets[shortestPath]
    if target then
        target.track = false
        if target.frame then target.frame.pathRest = nil end
    end
    walk = nil
    aheadBearing = nil
    last.aim = nil
end

local function placeKey(place)
    return place.map .. ":" .. math.floor(place.x * 100000) .. ":" .. math.floor(place.y * 100000)
end

-- The walk from the guidance read: its waypoints (the point alone if it gives none) in world
-- coordinates, and the yards from each to the walk's end. Kept while it is the same walk, so the
-- place on it is not looked for from the start again.
local function readWalk(guidance)
    local places = type(guidance.waypoints) == "table" and guidance.waypoints or {}
    local count = #places
    if count == 0 or not validPlace(places[1]) or not validPlace(places[count]) then
        places, count = { guidance.point }, 1
    end
    -- every bend is part of the key: a new walk may differ from the old one only in between
    local keys = {}
    for i = 1, count do
        if not validPlace(places[i]) then
            walk = nil
            return
        end
        keys[i] = placeKey(places[i])
    end
    local key = table.concat(keys, "|")
    if walk and walk.key == key then return end
    local world = {}
    for i = 1, count do
        local place = places[i]
        local x, y, instance = HBD:GetWorldCoordinatesFromZone(place.x, place.y, place.map)
        if not x then
            walk = nil
            return
        end
        world[i] = { x = x, y = y, instance = instance }
    end
    local rest = { [count] = 0 }
    for i = count - 1, 1, -1 do
        local a, b = world[i], world[i + 1]
        local step = a.instance == b.instance and math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2) or 0
        rest[i] = rest[i + 1] + step
    end
    walk = { key = key, places = places, world = world, rest = rest, progress = nil }
end

-- How far (squared yards) the player is from the segment from a to b.
local function segmentDistance(a, b, x, y)
    local dx, dy = b.x - a.x, b.y - a.y
    local length = dx * dx + dy * dy
    local t = length > 0 and math.max(0, math.min(1, ((x - a.x) * dx + (y - a.y) * dy) / length)) or 0
    return (a.x + t * dx - x) ^ 2 + (a.y + t * dy - y) ^ 2
end

-- The segment of the walk the player is on: the closest one near the last place (all of them the
-- first time), only segments on the player's continent. Nil while the player is on none of them.
local function findProgress(px, py, instance)
    local world = walk.world
    local count = #world
    if count < 2 then return 1 end
    local from, to = 1, count - 1
    if walk.progress then
        from = math.max(1, walk.progress - SEARCH_BACK)
        to = math.min(count - 1, walk.progress + SEARCH_AHEAD)
    end
    local best, bestDistance
    for i = from, to do
        local a, b = world[i], world[i + 1]
        if a.instance == instance and b.instance == instance then
            local distance = math.sqrt(segmentDistance(a, b, px, py))
            -- an earlier segment only when clearly closer, so the place on the walk does not swap
            -- back and forth where the path doubles back; ties go to the later segment (the
            -- player stands at a bend between two)
            if walk.progress and i < walk.progress then distance = distance + BACK_MARGIN end
            if not bestDistance or distance <= bestDistance then
                best, bestDistance = i, distance
            end
        end
    end
    return best or walk.progress
end

-- The waypoint the pointer aims at: the end of the segment the player is on, or a later one while
-- that bend is already within BEND_REACHED yards.
local function aimIndex(px, py, instance)
    local world = walk.world
    local count = #world
    local progress = findProgress(px, py, instance)
    walk.progress = progress
    if not progress then return 1 end
    local aim = math.min(count, progress + 1)
    while aim < count and world[aim].instance == instance
        and (world[aim].x - px) ^ 2 + (world[aim].y - py) ^ 2 <= BEND_REACHED ^ 2 do
        aim = aim + 1
    end
    return aim
end

-- The direction (HBD:GetWorldVector's angle) the walk leads in from the player: the weighted sum of
-- the directions to the places AHEAD_PARTS of 'yards' along the walk from the player's place on it. Places
-- past a sharp turn (the walk going more than 90° away from the segment the player is on), another
-- continent or the walk's end stay at that corner, so the pointer leads round a switchback instead
-- of across it. Nil while the player is on no segment. No tables: it runs on every update.
local function lookAheadBearing(px, py, instance, yards)
    if not yards or yards <= 0 then return end
    local world = walk.world
    local count = #world
    local progress = walk.progress
    if not progress or count < 2 or progress >= count then return end
    local a, b = world[progress], world[progress + 1]
    if a.instance ~= instance or b.instance ~= instance then return end
    local refX, refY = b.x - a.x, b.y - a.y
    local refLength = math.sqrt(refX * refX + refY * refY)
    if refLength == 0 then return end
    -- the player's place on the segment, and what is left of it
    local t = math.max(0, math.min(1, ((px - a.x) * refX + (py - a.y) * refY) / (refLength * refLength)))
    local fromX, fromY = a.x + t * refX, a.y + t * refY
    local segment = progress
    local segmentLeft = (1 - t) * refLength
    local walked = 0                -- yards along the walk to the start of the rest of the segment
    local sumX, sumY = 0, 0
    local stopped = false           -- the corner where the samples stay
    for sample = 1, #AHEAD_PARTS do
        local want = AHEAD_PARTS[sample] * yards
        -- move along the walk until the sample's place is on the segment (or the walk stops)
        while not stopped and walked + segmentLeft < want do
            walked = walked + segmentLeft
            local nextA, nextB = world[segment + 1], world[segment + 2]
            fromX, fromY = nextA.x, nextA.y
            if not nextB or nextB.instance ~= instance then
                stopped = true
            else
                local dx, dy = nextB.x - nextA.x, nextB.y - nextA.y
                local length = math.sqrt(dx * dx + dy * dy)
                if dx * refX + dy * refY < 0 then -- more than 90° from where the player walks
                    stopped = true
                else
                    segment, segmentLeft = segment + 1, length
                end
            end
        end
        local sx, sy = fromX, fromY
        if not stopped then
            local s = world[segment]
            local e = world[segment + 1]
            local length = math.sqrt((e.x - s.x) ^ 2 + (e.y - s.y) ^ 2)
            if length > 0 then
                local along = (want - walked) / length
                sx, sy = fromX + (e.x - s.x) * along, fromY + (e.y - s.y) * along
            end
        end
        local dx, dy = sx - px, sy - py
        local distance = math.sqrt(dx * dx + dy * dy)
        if distance > 1 then
            local weight = AHEAD_WEIGHTS[sample] / distance
            sumX, sumY = sumX + dx * weight, sumY + dy * weight
        end
    end
    if sumX == 0 and sumY == 0 then return end
    return (HBD:GetWorldVector(instance, px, py, px + sumX, py + sumY))
end

-- The pointer's place on the compass (the angle to the player's facing, as getPlayerFacingAngle):
-- the direction the walk leads in (lookAheadBearing; else the direction to the bend), eased toward
-- its new value, so the pointer glides instead of jumping. Only the direction on the map is eased:
-- turning the character moves the pointer with the compass at once.
local smoothed, smoothedAt
function shortestPathAngle(quest)
    if not (player.x and quest.x) then return end
    local bearing = aheadBearing or HBD:GetWorldVector(quest.instance, player.x, player.y, quest.x, quest.y)
    if not bearing then return end
    local now = GetTime()
    if smoothed and smoothedAt then
        local delta = (bearing - smoothed + math.pi) % (2 * math.pi) - math.pi
        if math.abs(delta) < SNAP then
            -- frame-rate independent, the shorter way round
            bearing = (smoothed + delta * (1 - math.exp(-EASE * (now - smoothedAt)))) % (2 * math.pi)
        end
    end
    smoothed, smoothedAt = bearing, now
    return bearingAngle(bearing)
end

-- Called on every update (setSupertrackerPointers): aims the Shortest Path pointer at the next bend
-- of the journey's walk, or turns it off while there is no journey to guide.
function updateShortestPathTarget()
    local API = api()
    if not API then return end
    if not Options.Pointers[questPointerIdent .. shortestPath].enabled then
        stopTracking()
        return
    end
    if not subscribed and type(API.Subscribe) == "function" then
        subscribed = true
        call(API.Subscribe, function() dirty = true end)
    end

    -- the guidance (the walk), the destination's name and the step: after a change notice, else
    -- once a second
    local now = GetTime()
    if dirty or now - lastPoll >= POLL_SECONDS or not walk then
        lastPoll = now
        local wasDirty = dirty
        dirty = false
        local guidance = call(API.Guidance)
        if type(guidance) ~= "table" or not validPlace(guidance.point) then
            stopTracking()
            return
        end
        local oldKey = walk and walk.key
        readWalk(guidance)
        if not walk then
            stopTracking()
            return
        end
        if wasDirty or walk.key ~= oldKey or not last.title then
            local journey = call(API.Journey)
            local goal = type(journey) == "table" and journey.goal
            local title = type(goal) == "table" and type(goal.title) == "string" and goal.title or "Shortest Path"
            local legs = type(journey) == "table" and journey.legs
            local leg = type(legs) == "table" and legs[1]
            if type(leg) == "table" and type(leg.text) == "string" and leg.text ~= "" then
                title = title .. " (" .. leg.text .. ")"
            end
            last.title = title
        end
    end
    if not walk or not player.x then return end

    local aim = aimIndex(player.x, player.y, player.instance)
    aheadBearing = lookAheadBearing(player.x, player.y, player.instance,
        Options.Pointers[questPointerIdent .. shortestPath].lookAhead)
    local target = supertrackTargets[shortestPath]
    if not (target and target.frame and target.track and last.aim == aim and last.aimKey == walk.key
        and last.shownTitle == last.title) then
        local place = walk.places[aim]
        last.aim, last.aimKey, last.shownTitle = aim, walk.key, last.title
        -- (the texture is the pointer type's: by default Shortest Path's pin, Data.lua)
        setSupertrackTarget(shortestPath, place.x, place.y, place.map, shortestPath, last.title, false, nil, nil, { exactPlace = true })
        target = supertrackTargets[shortestPath]
        target.track = true
    end
    -- the distance (and arrival time) is along the path: to the bend, then the rest of the walk
    if target.frame then target.frame.pathRest = walk.rest[aim] end
end

-- The Shortest Path page under Tracking, laid out like the other addons' pages: General
-- (on/off), and the pointer type's own Textures and Texts tabs ('pointerOptions', built with the
-- other pointer types in Options.lua; they read and write Options.Pointers[pointerKey] themselves).
function shortestPathOptionsPage(pointerKey, pointerOptions)
    local textures = pointerOptions.args.Textures
    local texts = pointerOptions.args.Texts
    -- (on the General tab here; the SuperTracker diamond is the game's target's, not this one's)
    textures.args.enabled = nil
    textures.args.stRetexture = nil
    -- a journey has no turn-in: only the progress pointer's texture
    for _, key in ipairs({ "headerTurnIn", "atlasAltIDPreview", "atlasAltID", "textureAltScale",
            "textureAltRotate", "atlasAltCustom" }) do
        textures.args[key] = nil
    end
    textures.args.headerProgress.name = "Pointer"
    -- for a texture that points down by itself (Shortest Path's pin, the default)
    textures.args.pointToCompass = {
        type = "toggle",
        order = 145, -- after "Edge rotation"
        name = "Point toward the compass",
        desc = "The pin points down while it is above the compass and up while it is below it. Off: it always points down. Only for Shortest Path's pin.",
        width = "full",
        disabled = function()
            local info = getPointerTextureByAtlasID(Options.Pointers[pointerKey].atlasID)
            return not (info and info.pointsDown)
        end,
    }
    textures.order, texts.order = 20, 30
    return {
        type = "group",
        order = 1100, -- with the marker sources (alphabetically)
        name = "Shortest Path",
        childGroups = "tab",
        hidden = function() return not shortestPathLoaded() end,
        arg = pointerKey, -- where the settings are kept (switchValue, OptionsSearch.lua)
        get =function(info) return Options.Pointers[pointerKey][info[#info]] end,
        set = function(info, value)
            Options.Pointers[pointerKey][info[#info]] = value
            Addon:UpdateHUDSettings()
        end,
        args = {
            Settings = {
                type = "group",
                order = 10,
                name = "General",
                args = {
                    ModuleDescription = {
                        type = "description",
                        order = 0,
                        name = "|cnACCOUNT_WIDE_FONT_COLOR:Shortest Path Forever's journey as a pointer that follows the walking path bend by bend, like its direction arrow.|r\n",
                        fontSize = "medium",
                    },
                    headerPointer = { type = "header", order = 5, name = "Shortest Path", arg = { switch = "enabled" } },
                    enabled = { type = "toggle", order = 10, name = "Enabled", width = "full" },
                    lookAhead = {
                        type = "range",
                        order = 20,
                        name = "Look ahead",
                        desc = "How far along the path (in yards) the pointer looks to find the way: farther turns earlier into bends and ignores more small wiggles, nearer follows the path more closely. Before a sharp turn it points at the corner. 0: it points at the next bend.",
                        min = 0, max = 100, step = 5,
                        width = "full",
                    },
                },
            },
            Textures = textures,
            Texts = texts,
        },
    }
end
