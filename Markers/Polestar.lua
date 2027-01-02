-- Polestar: where its arrow points, as a supertracker pointer that behaves like that arrow. The
-- target (its name, the stop of the travel leg under way, "handed off") comes from Polestar's
-- public interface, Polestar.Nav.API (version 1 minor 1 or later: Target, Follow); the arrow's own
-- reading of the moment (state, direction along the walking path or the leg, distance) from
-- Polestar.Nav.Sample, which its arrow calls itself. Sample is not part of the interface: it is
-- presence-checked and called in pcall, and without it the pointer aims straight at the target
-- (or the leg's stop). The texture "Polestar's arrow" is Polestar's own arrow, built and painted by
-- Polestar (Nav.arrow.BuildDial / PaintDial, what its settings' previews use) in its style and
-- colors; nothing of its look is copied here (polestarLook).
-- While Polestar steps aside (handedOff: its hand-off to Shortest Path Forever, or a journey of
-- Shortest Path's that is not Polestar's), the pointer hides, as Polestar's arrow does.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local type, pcall, tostring, tonumber, ipairs, pairs = type, pcall, tostring, tonumber, ipairs, pairs
local math = math

local GetTime = GetTime
local hooksecurefunc = hooksecurefunc

local OWNER = "CompassHUD"
local POLL_SECONDS = 1            -- read the target again this often, also without a change notice
local SAMPLE_FAILURES = 5         -- errors from Sample before it is left alone until /reload
local LOOK_SECONDS = 1            -- read Polestar's arrow settings again this often

-- Polestar's states (Nav.Sample) without a direction, besides those in which its arrow shows
-- nothing at all (Nav.IsHiddenState): another continent, no position. The pointer hides then.
local NO_DIRECTION = { far = true, nopos = true }
-- arrived at the target ("you're there")
local ARRIVED_STATES = { arrived = true, search = true, ["arrived-underwater"] = true }

local following = false           -- registered with Follow
local followTried = false
local dirty = true                -- a change notice came: read the target again
local lastPoll = 0
local current                     -- Polestar's target (API.Target), or nil
local sampleFailures = 0
local last = {}                   -- what the pointer was set to
local bearing                     -- the direction the arrow shows (a map bearing), or nil: straight at the target
local turnBearing, turnVelocity, turnAt -- the shown direction, turned toward 'bearing' by Polestar's spring
local look, lookAt = {}, nil      -- Polestar's arrow settings (Nav.arrow.ReadLook)
local steadyBearing, steadyAt     -- the steadier direction (setting steady, a map bearing; steadied)
local CreateFrame = CreateFrame

local function nav()
    local polestar = _G.Polestar
    local N = type(polestar) == "table" and polestar.Nav
    return type(N) == "table" and N or nil
end

-- Polestar's navigation interface, or nil without Polestar (or before minor 1, which has no
-- Target). A later version is used as long as its calls are there (every call is presence-checked,
-- in pcall and its answer type-checked).
local function api()
    local N = nav()
    local API = N and N.API
    if type(API) ~= "table" or type(API.version) ~= "number" or API.version < 1
        or (API.version == 1 and (tonumber(API.minor) or 0) < 1)
        or type(API.Target) ~= "function" then return end
    return API
end

function polestarLoaded()
    return api() ~= nil
end

local function call(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    Addon.DEBUG:Info("Polestar: " .. tostring(a))
end

-- Polestar hidden (its minimap button, the addon compartment, /polestar hide): Polestar.Hidden,
-- also with Polestar's "Keep the arrow when hidden" (the user's wish: hidden means all of it).
local function polestarHidden()
    local P = _G.Polestar
    if type(P) ~= "table" then return false end
    return call(P.Hidden) and true or false
end

local function validPlace(place)
    return type(place) == "table" and type(place.map) == "number"
        and type(place.x) == "number" and type(place.y) == "number"
end

local function stopTracking()
    local target = supertrackTargets[polestar]
    if target then
        target.track = false
        target.polestarArrived, target.polestarGlyph, target.polestarRest, target.polestarNote = nil, nil, nil, nil
        if target.frame then
            target.frame.ownDistance, target.frame.totalTime = nil, nil
            target.frame.floorTexture, target.frame.ownNote = nil, nil
        end
    end
    bearing = nil
    turnBearing, turnVelocity, turnAt = nil, nil, nil
    steadyBearing, steadyAt = nil, nil
    last.key = nil
end

-- The arrow's reading of the moment: state, distance (yards; along the walk while there is one),
-- the direction as an angle from the player's facing (Polestar's: counter-clockwise), and whether
-- the distance is along a path.
local function sample()
    if sampleFailures >= SAMPLE_FAILURES then return end
    local N = nav()
    if not N or type(N.Sample) ~= "function" then return end
    local ok, state, distance, angle, dn, dw, measured = pcall(N.Sample)
    if not ok then
        sampleFailures = sampleFailures + 1
        Addon.DEBUG:Info("Polestar Sample: " .. tostring(state))
        return
    end
    if type(state) ~= "string" then return end
    return state, type(distance) == "number" and distance or nil, type(angle) == "number" and angle or nil,
        measured and true or false, type(dn) == "number" and dn or nil, type(dw) == "number" and dw or nil
end

------------------------------------------------------------------------------------------------
-- Experimental, off by default (pointer setting steady): a steadier direction. Polestar's path
-- follower (Nav.follow.Step, Polestar's Nav/Follow.lua) aims at single points: on open ground the
-- farthest point of the walk in sight, up to 150 yards ahead, looked for again every 2 yards. When
-- that point jumps, the arrow swings, also on a straight road. With the setting on:
-- * while Polestar guides along a walk, the direction is where the walk leads over the next
--   lookAhead yards (the weighted directions to places along it, as the Shortest Path pointer's
--   lookAheadBearing), on Polestar's own walk: Follow.Step is hooked (hooksecurefunc, once the
--   setting is first on; nothing of Polestar is changed) and its arguments kept: the walk's points
--   xs/ys (Polestar's world yards: x north, y west), left (yards from each point to the walk's
--   end), n, the follower's state S (S.idx = the end of the segment the player is on, S.along,
--   S.off) and the player's place px/py. Only what the Step of this very Sample gave is used.
-- * else (no walk, the player far off it, a route's other legs) Polestar's direction, with small
--   changes (under DEAD_BAND) followed only slowly (DRIFT), so a wobble doesn't show.
-- Polestar's turn spring (polestarAngle) still eases what comes out of either.
------------------------------------------------------------------------------------------------

local AHEAD_PARTS = { 0.25, 0.5, 0.75, 1 }  -- as Markers/ShortestPath.lua
local AHEAD_WEIGHTS = { 4, 3, 2, 1 }
local WALK_OFF = 25                          -- yards beside the walk: farther, Polestar's own aim (back to it)
local DEAD_BAND = math.rad(12)               -- smaller changes of Polestar's direction are a wobble ...
local DRIFT = 1.5                            -- ... followed this fast (per second)

local trail = {}                  -- Follow.Step's arguments, and fresh = given during this Sample
local trailHooked = false

local function hookFollow()
    if trailHooked then return end
    local N = nav()
    local F = N and N.follow
    if type(F) ~= "table" or type(F.Step) ~= "function" then return end
    trailHooked = true
    hooksecurefunc(F, "Step", function(xs, ys, _, left, n, S, px, py)
        trail.xs, trail.ys, trail.left, trail.n, trail.S, trail.px, trail.py = xs, ys, left, n, S, px, py
        trail.fresh = true
    end)
end

-- Where the walk leads from the player over 'yards' (Polestar's frame: atan2(west, north)), or nil.
-- Places past a turn of more than 90° from the player's segment, or past the walk's end, stay at
-- that corner, so a switchback is led round, not across. No tables: it runs on every update.
local function walkAngle(yards)
    local xs, ys, left, n, S, px, py = trail.xs, trail.ys, trail.left, trail.n, trail.S, trail.px, trail.py
    if type(xs) ~= "table" or type(ys) ~= "table" or type(left) ~= "table" or type(S) ~= "table"
        or type(n) ~= "number" or type(px) ~= "number" or type(py) ~= "number" then return end
    local idx, along, off, total = S.idx, S.along, S.off, left[1]
    if type(idx) ~= "number" or type(along) ~= "number" or type(off) ~= "number" or type(total) ~= "number"
        or idx < 2 or idx > n or off > WALK_OFF then return end
    local segment = idx - 1
    local ax, ay, bx, by = xs[segment], ys[segment], xs[idx], ys[idx]
    local refX, refY = bx - ax, by - ay
    local refLength = math.sqrt(refX * refX + refY * refY)
    if refLength == 0 then return end
    -- the player's place on the segment (S.along, in the walk's yards), and the rest of the segment
    local startAlong, endAlong = total - left[segment], total - left[idx]
    local t = endAlong > startAlong and (along - startAlong) / (endAlong - startAlong) or 0
    t = math.max(0, math.min(1, t))
    local fromX, fromY = ax + t * refX, ay + t * refY
    local segmentLeft = (1 - t) * refLength
    local walked = 0
    local sumX, sumY = 0, 0
    local stopped = false
    for k = 1, #AHEAD_PARTS do
        local want = AHEAD_PARTS[k] * yards
        while not stopped and walked + segmentLeft < want do
            walked = walked + segmentLeft
            local s, e = segment + 1, segment + 2
            fromX, fromY = xs[s], ys[s]
            if e > n then
                stopped = true
            else
                local dx, dy = xs[e] - xs[s], ys[e] - ys[s]
                if dx * refX + dy * refY < 0 then -- more than 90° from where the player walks
                    stopped = true
                else
                    segment, segmentLeft = s, math.sqrt(dx * dx + dy * dy)
                end
            end
        end
        local sx, sy = fromX, fromY
        if not stopped then
            local s, e = segment, segment + 1
            local dx, dy = xs[e] - xs[s], ys[e] - ys[s]
            local length = math.sqrt(dx * dx + dy * dy)
            if length > 0 then
                local part = (want - walked) / length
                sx, sy = fromX + dx * part, fromY + dy * part
            end
        end
        local dx, dy = sx - px, sy - py
        local distance = math.sqrt(dx * dx + dy * dy)
        if distance > 1 then
            local weight = AHEAD_WEIGHTS[k] / distance
            sumX, sumY = sumX + dx * weight, sumY + dy * weight
        end
    end
    if sumX == 0 and sumY == 0 then return end
    return math.atan2(sumY, sumX)
end

-- The steadier direction (a map bearing) for Polestar's direction 'polestarBearing', its aim (dn,
-- dw: north, west yards from the player) and state; see above.
local function steadied(polestarBearing, state, dn, dw, yards, walkWas)
    local now = GetTime()
    if walkWas and state == "travel" and dn and dw and yards and yards > 0 then
        local ok, ahead = pcall(walkAngle, yards)
        if ok and ahead then
            -- Polestar's angle to its aim is atan2(dw, dn) - facing: the walk's is that much turned
            local b = (polestarBearing + ahead - math.atan2(dw, dn)) % (2 * math.pi)
            steadyBearing, steadyAt = b, now
            return b
        end
    end
    local delta = steadyBearing and (polestarBearing - steadyBearing + math.pi) % (2 * math.pi) - math.pi
    if not delta or math.abs(delta) > DEAD_BAND or not steadyAt then
        steadyBearing = polestarBearing
    else
        steadyBearing = (steadyBearing + delta * (1 - math.exp(-DRIFT * (now - steadyAt)))) % (2 * math.pi)
    end
    steadyAt = now
    return steadyBearing
end

-- A state in which Polestar's arrow shows nothing (Polestar's own Nav.IsHiddenState: no target, in
-- an instance, on a flight, ...).
local function hiddenState(state)
    local N = nav()
    if not N or type(N.IsHiddenState) ~= "function" then return false end
    local ok, hidden = pcall(N.IsHiddenState, state)
    return ok and hidden and true or false
end

local function polestarSetting(path)
    local get = type(_G.Polestar) == "table" and _G.Polestar.Get
    if type(get) ~= "function" then return end
    local ok, value = pcall(get, path)
    if ok then return value end
end

-- Polestar sends a target's name as one text: these find its parts (composeName, Common.lua).
-- "Quest: what to do", when it starts with the name of its quest or of one in the quest log (a colon
-- alone is no sign: quest names have them too). Returns the quest, the colon as written, what to do.
local function cutAfter(text, questTitle)
    if type(questTitle) ~= "string" or questTitle == "" or text:sub(1, #questTitle) ~= questTitle then return end
    local rest = text:sub(#questTitle + 1)
    -- (the colon as the languages write it: ":", " :", the wide one)
    local colon, objective = rest:match("^(%s*:%s*)(%S.*)$")
    if not colon then colon, objective = rest:match("^(%s*\239\188\154%s*)(%S.*)$") end
    if colon then return questTitle, colon, objective end
end

local function cutQuest(text, questID)
    local quest, colon, objective
    if questID then quest, colon, objective = cutAfter(text, C_QuestLog.GetTitleForQuestID(questID)) end
    if quest then return quest, colon, objective end
    if not (text:find(":", 1, true) or text:find("\239\188\154", 1, true)) then return end
    for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader then quest, colon, objective = cutAfter(text, info.title) end
        if quest then return quest, colon, objective end
    end
end

-- The parts of a name: the quest, what to do, and what follows Polestar's " · ": what to do on the
-- way ("Collect X · kill Y as you meet them") or the zone. (Which of them it is, Polestar's text
-- doesn't tell in every language: one rule for both.)
-- (also for the names of Polestar's markers, PolestarIcons.lua)
local DOT = " \194\183 "
nameRules.PolestarQuest = "NameRulePolestarQuest"
nameRules.PolestarDot = "NameRulePolestarDot"
local NAME_RULES = {
    {
        setting = nameRules.PolestarQuest,
        name = "What to do for a quest",
        desc = "For example, \"Collect 5 crates\" below \"Lost Supplies\". Turned off: \"Lost Supplies: Collect 5 crates\".",
        default = true,
    },
    {
        setting = nameRules.PolestarDot,
        name = "What to do on the way, or the zone",
        desc = "What Polestar writes after a dot. For example, \"kill Saltstone Basilisk as you meet them\" below \"Collect Hardened Tortoise Shell\".",
        default = true,
    },
}
addNameRules("Polestar", "Polestar", 100, NAME_RULES, function() return not polestarLoaded() end)

function polestarName(text, questID)
    local parts = {}
    local quest, prefix, objective = cutQuest(text, questID)
    local rule
    if quest then
        parts[1] = { text = quest }
        text, rule = objective, "PolestarQuest"
    end
    local from = 1
    while true do
        local dot = text:find(DOT, from, true)
        parts[#parts + 1] = { text = text:sub(from, dot and dot - 1), prefix = prefix, rule = rule }
        if not dot then return parts end
        from, prefix, rule = dot + #DOT, DOT, "PolestarDot"
    end
end

-- How wide and in how many lines the pointer's name may run: as the label of Polestar's own arrow
-- (its settings; 0 lines hides its label, the pointer has its own switch for that).
function polestarTitleLimits()
    local width, lines = tonumber(polestarSetting("nav.arrowLabelWidth")), tonumber(polestarSetting("nav.arrowLabelLines"))
    return math.max(width or 300, 120), math.max(math.floor((lines or 2) + 0.5), 1)
end

------------------------------------------------------------------------------------------------
-- Experimental, off by default (Options.PolestarHidePin; moved here from CufeaTweaks): with
-- Polestar's "Blizzard waypoint" (or its ground trail's pin) Polestar sets the game's map pin at
-- its target or the leg's stop and tracks it; the Map Pin pointer would then show the same way as
-- the Polestar pointer. It is vetoed (pointerVetoes, as another addon's veto) while the pin is
-- Polestar's: Polestar.Nav.bridges.OwnsPin (its internals, not its Nav API: looked up on every
-- call, in pcall), true only for its own pin at the point it set; or WaypointUI's destination is
-- flagged as Polestar's (waypointUIPinIsPolestars). OwnsPin knows only this session: without
-- the flag, the pin found at login counts as Polestar's when it lies at Polestar's destination or
-- the leg's stop (API.Target: map, x, y and next), decided once Polestar has a target and given
-- up as soon as Polestar owns the pin again, the pin moves or goes, or it does not match.
------------------------------------------------------------------------------------------------

local GetUserWaypoint = C_Map.GetUserWaypoint
local PIN_SAME_POINT = 0.001   -- map fraction (about a yard on a zone map)
local PIN_RETRY_SECONDS = 0.5  -- between Target calls while Polestar has no target yet
local LOGIN_WINDOW_SECONDS = 15 -- a pin first seen later than this after loading is not the login pin

local loadedAt = GetTime()
-- the pin found at login: "pending" (not decided), true (Polestar's by its place) or false (not
-- Polestar's, or the check is over); its place, and when Target was last asked
local loginState = "pending"
local loginMap, loginX, loginY
local pinAskedAt

local function polestarOwnsPin()
    local N = nav()
    local bridges = N and N.bridges
    local owns = type(bridges) == "table" and bridges.OwnsPin
    if type(owns) ~= "function" then return false end
    local ok, result = pcall(owns)
    return ok and result == true
end

-- The game's map pin: uiMapID, x, y (0-1), or nil
local function userPin()
    local pin = GetUserWaypoint and GetUserWaypoint()
    local pos = pin and pin.position
    if not (pos and pin.uiMapID) then return end
    local x, y = pos.x, pos.y
    if pos.GetXY then x, y = pos:GetXY() end
    if type(x) ~= "number" or type(y) ~= "number" then return end
    return pin.uiMapID, x, y
end

local function samePlace(place, map, x, y)
    return validPlace(place) and place.map == map
        and math.abs(place.x - x) <= PIN_SAME_POINT and math.abs(place.y - y) <= PIN_SAME_POINT
end

-- Does the pin lie at Polestar's destination or the leg's stop? nil while Polestar has no target.
local function atPolestarPlace(map, x, y)
    local API = api()
    if not API then return false end
    local ok, target = pcall(API.Target)
    if not ok then return false end
    if type(target) ~= "table" then return nil end
    return samePlace(target, map, x, y) or samePlace(target.next, map, x, y)
end

local function loginPinIsPolestars()
    if loginState == false then return false end
    local map, x, y = userPin()
    if not loginMap then
        -- (the game may restore the pin a moment after login)
        if GetTime() - loadedAt > LOGIN_WINDOW_SECONDS then
            loginState = false
            return false
        end
        if not map then return false end
        loginMap, loginX, loginY = map, x, y
    end
    if map ~= loginMap or x ~= loginX or y ~= loginY then
        loginState = false -- a new pin: Polestar's own (OwnsPin) or the player's
        return false
    end
    if loginState == "pending" then
        local now = GetTime()
        if pinAskedAt and now - pinAskedAt < PIN_RETRY_SECONDS then return false end
        pinAskedAt = now
        local at = atPolestarPlace(map, x, y)
        if at == nil then return false end -- no target yet: ask again later
        loginState = at
    end
    return loginState == true
end

-- With WaypointUI, Polestar sets the pin through it, flagged "Polestar" (its public API;
-- WaypointUI saves the flag, so it can also be known right after a reload). WaypointUI leaves the
-- pin where it is when the new place is within its tolerance, which is wider than the one OwnsPin
-- compares with: OwnsPin then denies Polestar's own pin until it really moves. So: is WaypointUI's
-- destination flagged as Polestar's, and the game's pin there by WaypointUI's own tolerance?
local WUI_FLAG = "Polestar"
local WUI_SAME_POINT = 0.0005 -- WaypointUI's USER_WAYPOINT_TOLERANCE (map fraction)

local function waypointUIPinIsPolestars()
    local wui = _G.WaypointUIAPI
    local navigation = type(wui) == "table" and wui.Navigation
    local get = type(navigation) == "table" and navigation.GetUserNavigation
    if type(get) ~= "function" then return false end
    local ok, info = pcall(get)
    if not ok or type(info) ~= "table" or info.flags ~= WUI_FLAG then return false end
    local map, x, y = userPin()
    return map ~= nil and map == info.mapID and type(info.x) == "number" and type(info.y) == "number"
        and math.abs(info.x - x) < WUI_SAME_POINT and math.abs(info.y - y) < WUI_SAME_POINT
end

-- Whether the game's map pin is Polestar's (set by Polestar itself, or by WaypointUI for it)
local function pinIsPolestars()
    if polestarOwnsPin() then
        loginState = false -- Polestar has it again: the login check is over
        return true
    end
    return waypointUIPinIsPolestars() or loginPinIsPolestars()
end

-- The veto (asked once per update while the game tracks a target): only the map pin's pointer,
-- and only while the Polestar pointer is on (else Polestar's way would have no pointer at all)
local USER_WAYPOINT = Enum.SuperTrackingType.UserWaypoint
pointerVetoes[OWNER .. ": Polestar's map pin"] = { fn = function(stType)
    if stType ~= USER_WAYPOINT or not Options.PolestarHidePin then return false end
    local settings = Options.Pointers[questPointerIdent .. polestar]
    if not (settings and settings.enabled and api()) then return false end
    return pinIsPolestars()
end }

-- At a stop of the trip where the next leg starts (Polestar's "instruction": fly, take the boat,
-- hearth, ...), the glyph its arrow shows instead of the arrow: Polestar's own file for the leg's
-- way of travel (Nav.arrow.LegGlyph of Nav.travel.CurrentLeg(), Media\UI\travel-*). Nil when
-- either is missing.
local function legGlyph()
    local N = nav()
    local travel, arrow = N and N.travel, N and N.arrow
    if type(travel) ~= "table" or type(travel.CurrentLeg) ~= "function"
        or type(arrow) ~= "table" or type(arrow.LegGlyph) ~= "function" then return end
    local ok, leg = pcall(travel.CurrentLeg)
    if not ok then return end
    local name
    ok, name = pcall(arrow.LegGlyph, leg)
    if ok and type(name) == "string" and name:match("^[%w%-_]+$") then return POLESTAR_UI_MEDIA .. name end
end

-- Polestar's words in the player's language (Polestar.L gives the key itself when it has none).
local function polestarText(key)
    local L = type(_G.Polestar) == "table" and _G.Polestar.L
    local text = type(L) == "table" and L[key]
    return type(text) == "string" and text or key
end

-- Up or down to the target's floor, as Polestar's arrow shows it left of its distance
-- (Nav.FloorHint, read after Sample, while on the way): the chevron's file, or nil.
local function floorTexture(state)
    if state ~= "travel" and state ~= "unmapped" then return end
    local N = nav()
    if not N or type(N.FloorHint) ~= "function" then return end
    local ok, hint = pcall(N.FloorHint)
    if not ok then return end
    if hint == "up" then return POLESTAR_UI_MEDIA .. "chevron-up" end
    if hint == "down" then return POLESTAR_UI_MEDIA .. "chevron-down" end
end

-- Resting inside a gathering area of the guide's step (Polestar's "roam": the target's roam, the
-- state arrived): Polestar's two lines ("Roam Red Cloud Mesa for Copper Ore", "Veins show on your
-- minimap") and the profession's glyph (Media\UI\prof-*). The lines are put together as Polestar's
-- arrow does (Arrow.lua roamLines): the Engine's roam (Engine.AreaRoam), what the step gathers
-- (KindCraft.GatherObject) and the open ground's place name (KindCraft.AreaParts), handed to
-- Nav.arrow.RoamLines; on a copy, so Polestar's own table is left as it is. Nil when any is missing.
local function roamNote(t)
    local P = _G.Polestar
    local N = nav()
    local E, KC, A = type(P) == "table" and P.Engine, type(P) == "table" and P.KindCraft, N and N.arrow
    if not (type(E) == "table" and type(E.AreaRoam) == "function" and type(A) == "table"
        and type(A.RoamLines) == "function") then return end
    local ok, first, second, verb = pcall(function()
        local found = E.AreaRoam()
        if type(found) ~= "table" then return end
        local roam = {}
        for k, v in pairs(found) do roam[k] = v end
        local guide = t.stepIndex and type(E.GetGuide) == "function" and E.GetGuide()
        local step = type(guide) == "table" and type(guide.steps) == "table" and guide.steps[t.stepIndex]
        local goal = type(step) == "table" and type(step.goals) == "table" and step.goals[t.goalIndex]
        if type(KC) == "table" and type(goal) == "table" then
            if goal.t == "skill" and type(KC.GatherObject) == "function" then
                roam.what = KC.GatherObject({ index = t.stepIndex, title = step.title }, goal, nil, 2)
            end
            local c = roam.i and type(goal.candidates) == "table" and goal.candidates[roam.i]
            if type(c) == "table" and c.near and type(KC.AreaParts) == "function" then
                local place, zone, near = KC.AreaParts(c)
                if near then roam.place, roam.zone, roam.near = place, zone, true end
            end
        end
        local one, two = A.RoamLines(roam)
        return one, two, roam.verb
    end)
    if not ok then
        Addon.DEBUG:Info("Polestar roam: " .. tostring(first))
        return
    end
    if type(first) ~= "string" then return end
    local glyph
    if type(A.RoamGlyph) == "function" then
        local gok, name = pcall(A.RoamGlyph, verb)
        if gok and type(name) == "string" and name:match("^[%w%-_]+$") then glyph = POLESTAR_UI_MEDIA .. name end
    end
    return type(second) == "string" and (first .. "\n" .. second) or first, glyph
end

-- The escorted NPC in sight (the target's escort; Nav.escort, what Polestar's arrow asks): it
-- stops pointing (the game tells no NPC's place), shows its follow glyph (Media\UI\icon-group) and
-- says "Stay with her" (him, close). Nil otherwise.
local ESCORT_STATES = { travel = true, routing = true, arrived = true, unmapped = true }
local function escortNote(t, state)
    if not (t.escort and ESCORT_STATES[state]) then return end
    local N = nav()
    local E = N and N.escort
    if type(E) ~= "table" or type(E.InSight) ~= "function" then return end
    local ok, inSight = pcall(E.InSight, t.escort)
    if not (ok and inSight) then return end
    local sex
    if type(E.Sex) == "function" then
        local sok, value = pcall(E.Sex)
        sex = sok and value or nil
    end
    local stay = sex == 3 and polestarText("Stay with her") or sex == 2 and polestarText("Stay with him")
        or polestarText("Stay close")
    return stay, POLESTAR_UI_MEDIA .. "icon-group"
end

-- Polestar's own setter (Polestar.Set), for the one Polestar setting on our page, or nil.
local function polestarSetter()
    local set = type(_G.Polestar) == "table" and _G.Polestar.Set
    return type(set) == "function" and set or nil
end

-- The time to the end of the whole trip (seconds), as Polestar's arrow shows it: while a trip with
-- more legs is planned and Polestar's own arrival time is on (nav.arrowEta). Nil otherwise.
local function tripSeconds(state, distance, measured)
    if not (current and validPlace(current.next)) then return end
    if state ~= "travel" and state ~= "instruction" then return end
    if polestarSetting("nav.arrowEta") == false then return end
    local N = nav()
    local travel = N and N.travel
    if type(travel) ~= "table" or type(travel.Active) ~= "function" or type(travel.Remaining) ~= "function" then return end
    local ok, active = pcall(travel.Active)
    if not (ok and active) then return end
    local seconds
    ok, seconds = pcall(travel.Remaining, state == "travel" and distance or nil, measured)
    if ok and type(seconds) == "number" and seconds >= 0 and seconds < math.huge then return seconds end
end

-- Polestar's arrow (Nav.arrow): its painter, turn and look settings, or nil.
local function arrowTable()
    local N = nav()
    local A = N and N.arrow
    return type(A) == "table" and A or nil
end

-- Polestar's arrow settings (A.ReadLook into 'look'), read again once a second; false when they
-- can't be read.
local function readLook(A)
    local now = GetTime()
    if lookAt and now - lookAt < LOOK_SECONDS then return true end
    if type(A.ReadLook) ~= "function" or not pcall(A.ReadLook, look) then return false end
    lookAt = now
    return true
end

-- The pointer's place on the compass (the angle to the player's facing, as getPlayerFacingAngle):
-- the arrow's direction, turned toward its new value by Polestar's own spring (Nav.arrow.TurnStep at
-- the player's "Turn" setting, as its arrow turns); without it straight at the target. Only the
-- direction on the map is eased: turning the character moves the pointer with the compass at once.
function polestarAngle()
    if not bearing then
        turnBearing = nil
        return getPlayerFacingAngle(polestar)
    end
    local now = GetTime()
    local A = arrowTable()
    local turned = false
    if turnBearing and turnAt and A and type(A.TurnStep) == "function" and readLook(A) and type(look.turnRate) == "number" then
        local ok, b, v = pcall(A.TurnStep, turnBearing, turnVelocity or 0, bearing, now - turnAt, look.turnRate)
        if ok and type(b) == "number" and type(v) == "number" then
            turnBearing, turnVelocity, turned = b, v, true
        end
    end
    if not turned then turnBearing, turnVelocity = bearing, 0 end
    turnAt = now
    return bearingAngle(turnBearing)
end

-- Polestar's line and glyph for an escort (settings.escortHint) or a gathering area
-- (settings.roamHint), as its arrow shows them: note, glyph, "escort" / "roam"; nil otherwise.
-- Polestar's live target (Nav.GetTarget, its internals) has the escort and the roam. The roam's
-- line is put together again only every NOTE_SECONDS (it reads the guide's step).
local NOTE_SECONDS = 0.5
local roamCache = {}
local function notes(state, settings)
    if not (settings.escortHint or settings.roamHint) or not state then return end
    local N = nav()
    if not N or type(N.GetTarget) ~= "function" then return end
    local ok, t = pcall(N.GetTarget)
    if not (ok and type(t) == "table") then return end
    if settings.escortHint then
        local note, glyph = escortNote(t, state)
        if note then return note, glyph, "escort" end
    end
    if settings.roamHint and state == "arrived" and t.roam then
        local now = GetTime()
        if roamCache.target ~= t or now - (roamCache.at or 0) >= NOTE_SECONDS then
            roamCache.target, roamCache.at = t, now
            roamCache.note, roamCache.glyph = roamNote(t)
        end
        if roamCache.note then return roamCache.note, roamCache.glyph, "roam" end
    else
        roamCache.target = nil
    end
end

-- Called on every update (setSupertrackerPointers): points the Polestar pointer where Polestar's
-- arrow points, or turns it off while Polestar has no target or steps aside.
function updatePolestarTarget()
    local API = api()
    if not API then return end
    local target = supertrackTargets[polestar]
    -- off, or Polestar hidden: no pointer, and not following, so Polestar's walking router can
    -- rest while nothing of its way is shown (its Nav.Idle counts followers)
    if not Options.Pointers[questPointerIdent .. polestar].enabled or polestarHidden() then
        if following then
            call(API.Unfollow, OWNER)
            following, followTried = false, false
        end
        stopTracking()
        return
    end
    -- change notices; "shows": Polestar's arrow may step aside (its setting "Let a following addon
    -- show the way")
    if not followTried then
        followTried = true
        following = call(API.Follow, OWNER, function() dirty = true end, { shows = true }) and true or false
    end

    local now = GetTime()
    if dirty or now - lastPoll >= POLL_SECONDS then
        dirty = false
        lastPoll = now
        local t = call(API.Target)
        current = type(t) == "table" and validPlace(t) and t or nil
    end
    if not current or current.handedOff then
        stopTracking()
        return
    end

    -- where the pointer aims: the stop of the leg under way (flight master, dock, portal) while more
    -- legs follow, else the target; the target's name, and the stop's on a line of its own
    local aim = validPlace(current.next) and current.next or current
    local title = type(current.title) == "string" and current.title ~= "" and current.title or "Polestar"
    local stop = aim == current.next and type(aim.title) == "string" and aim.title ~= "" and aim.title or nil
    -- (once per answer of API.Target)
    if not current.nameParts then
        current.nameParts = polestarName(title, current.quest)
        if stop then current.nameParts[#current.nameParts + 1] = stepPart(stop) end
        -- (how many parts: the quest can be recognized later, once its name is known)
        current.nameKey = #current.nameParts .. ":" .. composeName(current.nameParts, true)
    end
    local key = aim.map .. ":" .. aim.x .. ":" .. aim.y .. ":" .. current.nameKey
    if not (target and target.frame and target.track and last.key == key) then
        last.key = key
        setSupertrackTarget(polestar, aim.x, aim.y, aim.map, polestar, current.nameParts, false, nil, nil, { exactPlace = true })
        target = supertrackTargets[polestar]
        target.track = true
    end

    local settings = Options.Pointers[questPointerIdent .. polestar]
    if settings.steady then hookFollow() end
    trail.fresh = false
    local state, distance, angle, measured, dn, dw = sample()
    -- (Nav.noWalk: Polestar found no walk there and points straight)
    local N = nav()
    local walkWas = trail.fresh and not (N and N.noWalk)
    local hidden = state ~= nil and (NO_DIRECTION[state] or hiddenState(state)) or false
    target.polestarHidden = hidden
    target.polestarArrived = state ~= nil and ARRIVED_STATES[state] or nil
    target.polestarGlyph = state == "instruction" and settings.legIcons and legGlyph() or nil
    -- an escort or a gathering area: Polestar's line in the arrival time's place, its glyph at rest
    local note, restGlyph, kind = notes(state, settings)
    target.polestarNote, target.polestarRest = note, restGlyph and true or nil
    if restGlyph then target.polestarGlyph = restGlyph end
    local escorting = kind == "escort"
    bearing = nil
    if escorting then
        -- (no direction to the escorted NPC: the pointer stays where it was, as Polestar's arrow)
        bearing = turnBearing
    elseif angle and player.angle and (state == "travel" or state == "routing" or state == "instruction") then
        bearing = (player.angle + angle) % (2 * math.pi)
        if settings.steady then bearing = steadied(bearing, state, dn, dw, settings.lookAhead, walkWas) end
    end
    if target.frame then
        target.frame.ownDistance = (state and not hidden and distance) or nil
        -- (after the arrival time: Common.lua)
        target.frame.totalTime = tripSeconds(state, distance, measured)
        -- (in front of the distance, and in the arrival time's place: Common.lua)
        target.frame.floorTexture = settings.floorHint and floorTexture(state) or nil
        target.frame.ownNote = note
    end
end

-- Texture entries by file (pointerTextures, Data.lua), for polestarLook
local textureInfo = {}
local function infoFor(atlasID)
    local info = textureInfo[atlasID]
    if info == nil then
        info = getPointerTextureByAtlasID(atlasID) or false
        textureInfo[atlasID] = info
    end
    return info or nil
end

local function navColor(name)
    local N = nav()
    if not N or type(N.RGB) ~= "function" then return end
    local ok, r, g, b = pcall(N.RGB, name)
    if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then return r, g, b end
end

-- Polestar's arrow painter: Nav.arrow's sandbox dials (what its settings' previews draw with), or
-- nil without them.
local function arrowPainter()
    local A = arrowTable()
    if not A or type(A.BuildDial) ~= "function" or type(A.PaintDial) ~= "function"
        or type(A.ReadLook) ~= "function" or type(A.StyleFor) ~= "function" or type(A.DIAL) ~= "number" then return end
    return A
end

-- the dials' texts go here: the pointer's texts are CompassHUD's own
local hiddenTexts
-- a dial's arrow parts, hidden while it shows a leg's glyph instead (as Polestar's own arrow does)
local ARROW_PARTS = { "body", "facet", "glow", "sheet", "sheet2", "sheetSpec", "sheetSpec2", "dart", "dartEdge" }

-- A Polestar dial on the pointer frame (A.BuildDial), the frame holding it as large as the dial
-- itself, so the dial fills it whichever edge Polestar anchors it to. False when it can't be built.
local function buildDial(frame, A)
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetSize(A.DIAL, A.DIAL)
    holder:SetPoint("CENTER")
    local ok, d = pcall(A.BuildDial, holder)
    if not (ok and type(d) == "table" and d.dial) then
        Addon.DEBUG:Info("Polestar BuildDial: " .. tostring(d))
        holder:Hide()
        return false
    end
    if not hiddenTexts then
        hiddenTexts = CreateFrame("Frame")
        hiddenTexts:Hide()
    end
    for _, key in ipairs({ "distText", "timerText", "labelText", "etaText", "backing" }) do
        local region = d[key]
        if type(region) == "table" and region.SetParent then region:SetParent(hiddenTexts) end
    end
    holder.dial = d
    return holder
end

-- The pointer is drawn over the game's target's pointer (the other pointers are one level above
-- the HUD), with its texts' background: where the two meet below the compass, its texts stay readable.
local POINTER_LEVEL = 2

-- The background behind each of the pointer's texts, as wide as that text (pointer setting
-- textBacking; not one box around them all): "veil" is Polestar's
-- soft veil (its Media\UI\veil-soft, through Polestar.Theme.Media: a 64 px texture whose 24 px edge
-- fades to clear, in nine slices), "plate" a flat plate as behind Polestar's own arrow text; both
-- in the setting textBackingColor (with its alpha; #181D2D at 80% by default, the window background of Polestar's default look, Dusk).
local VEIL_SLICE = 24 / 64
local VEIL_EDGE = 6    -- the soft edge, outside a text
local VEIL_PAD = 1     -- the solid middle's margin around a text
local PLATE_PAD = 2
local BACKED_TEXTS = { "DistanceText", "TimeText", "QuestText" }
-- the slices: texture coordinates (left, right, top, bottom) in thirds a/b
local VEIL_CELLS = {
    { 0, 1, 0, 1 }, { 1, 2, 0, 1 }, { 2, 3, 0, 1 },
    { 0, 1, 1, 2 }, { 1, 2, 1, 2 }, { 2, 3, 1, 2 },
    { 0, 1, 2, 3 }, { 1, 2, 2, 3 }, { 2, 3, 2, 3 },
}
local VEIL_COORDS = { 0, VEIL_SLICE, 1 - VEIL_SLICE, 1 }

local function veilTexture()
    local T = type(_G.Polestar) == "table" and _G.Polestar.Theme
    if type(T) ~= "table" or type(T.Media) ~= "function" then return end
    local ok, path = pcall(T.Media, "veil-soft")
    if ok and type(path) == "string" then return path end
end

-- The rectangle one shown text covers, relative to the pointer's center (the texts are centered
-- on it): half its width, top, bottom. Nil when it shows nothing (or has no place yet).
local function lineBounds(frame, fs)
    local text = fs and fs:IsShown() and fs:GetText()
    if not text or text == "" then return end
    local _, cy = frame:GetCenter()
    local top = fs:GetTop()
    if not (cy and top) then return end
    local width = fs:GetStringWidth() or 0
    local cap = fs:GetWidth() or 0
    if cap > 0 and width > cap then width = cap end -- a wrapped title is as wide as its set width
    return width / 2, top - cy, top - (fs:GetStringHeight() or 0) - cy
end

-- With textBackingOverlap (the default), the texts' backgrounds show only while one of the texts
-- overlaps another text on the HUD (then every text gets its own): another pointer's, a marker's
-- (minimap icons, gathering, ...), a party or raid name. Checked OVERLAP_SECONDS apart; they stay
-- OVERLAP_HOLD seconds after the overlap ends, so they don't flicker at the edge, and fade in and
-- out in FADE_SECONDS.
local OVERLAP_SECONDS = 0.1
local OVERLAP_HOLD = 0.4
local FADE_SECONDS = 0.15
local OVERLAP_MARGIN = 2  -- screen pixels: texts this close count as overlapping
local NODE_TEXTS = { "DistanceText", "TimeText", "Title" }

-- A shown text's rectangle in screen pixels (left, right, top, bottom), or nil. The texts are
-- centered on their anchor; the frames may have different scales (marker icons are scaled).
local function screenRect(fs)
    if not fs or not fs:IsVisible() then return end
    local text = fs:GetText()
    if not text or text == "" then return end
    local cx = fs:GetCenter()
    local top = fs:GetTop()
    if not (cx and top) then return end
    local width = fs:GetStringWidth() or 0
    local cap = fs:GetWidth() or 0
    if cap > 0 and width > cap then width = cap end
    local s = fs:GetEffectiveScale()
    return (cx - width / 2) * s, (cx + width / 2) * s, top * s, (top - (fs:GetStringHeight() or 0)) * s
end

local function crossesText(l, r, t, b, fs)
    local l2, r2, t2, b2 = screenRect(fs)
    return l2 and l - OVERLAP_MARGIN < r2 and l2 < r + OVERLAP_MARGIN
        and b - OVERLAP_MARGIN < t2 and b2 < t + OVERLAP_MARGIN
end

local function crossesFrameTexts(l, r, t, b, frame, keys)
    if not frame or not frame:IsVisible() then return false end
    for _, key in ipairs(keys) do
        local fs = frame[key]
        while fs do -- (every line of the text: setTextLines, Common.lua)
            if crossesText(l, r, t, b, fs) then return true end
            fs = fs.nextLine
        end
    end
    return false
end

-- Whether the text 'fs' of the pointer 'frame' overlaps another text on the HUD.
local function overlapsOtherText(frame, fs)
    local l, r, t, b = screenRect(fs)
    if not l then return false end
    for _, other in pairs(HUD.pointers or {}) do
        if other ~= frame and crossesFrameTexts(l, r, t, b, other, BACKED_TEXTS) then return true end
    end
    for _, module in ipairs(markerModules) do
        for _, node in pairs(module.nodes or {}) do
            if crossesFrameTexts(l, r, t, b, node.frame, NODE_TEXTS) then return true end
        end
    end
    for _, group in pairs(HUD.groups or {}) do
        local name = group.Name
        if name and name:IsVisible() and crossesText(l, r, t, b, name.text) then return true end
    end
    return false
end

local function anyLineOverlaps(frame)
    for _, key in ipairs(BACKED_TEXTS) do
        local fs = frame[key]
        while fs do
            if overlapsOtherText(frame, fs) then return true end
            fs = fs.nextLine
        end
    end
    return false
end

local function hideLine(parts)
    if not parts or not parts.shown then return end
    for i = 1, #VEIL_CELLS do parts[i]:Hide() end
    parts.shown, parts.layout = false, nil
end

local function hideBacking(frame)
    local lines = frame.polestarBacking
    if not lines then return end
    for _, parts in pairs(lines) do hideLine(parts) end
end

-- The pieces of one line's background (a set per font string 'fs': each line gets its own, as wide
-- as it is).
local function lineParts(frame, fs)
    local lines = frame.polestarBacking
    if not lines then
        lines = {}
        frame.polestarBacking = lines
    end
    local parts = lines[fs]
    if parts then return parts end
    parts = {}
    for i = 1, #VEIL_CELLS do
        -- under the texts (BACKGROUND, sublevel 0) and the pointer's texture
        parts[i] = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        parts[i]:Hide()
    end
    lines[fs] = parts
    return parts
end

-- Lays one text's background out around its rectangle (l, r, t, b; anchored to the pointer's
-- center, so it moves with it) in the style's pieces.
local function layoutBacking(frame, parts, style, l, r, t, b)
    local veil = style == "veil" and veilTexture()
    local edge = veil and VEIL_EDGE or 0
    local pad = veil and VEIL_PAD or PLATE_PAD
    l, r, t, b = l - pad, r + pad, t + pad, b - pad
    -- the slices' edges, outside in: x = left edge, left, right, right edge (likewise y, top down)
    local xs = { l - edge, l, r, r + edge }
    local ys = { t + edge, t, b, b - edge }
    for i, cell in ipairs(VEIL_CELLS) do
        local tex = parts[i]
        local middle = i == 5
        if veil or middle then
            if veil then
                tex:SetTexture(veil)
                tex:SetTexCoord(VEIL_COORDS[cell[1] + 1], VEIL_COORDS[cell[2] + 1], VEIL_COORDS[cell[3] + 1], VEIL_COORDS[cell[4] + 1])
            else
                tex:SetColorTexture(1, 1, 1, 1)
                tex:SetTexCoord(0, 1, 0, 1)
            end
            tex:ClearAllPoints()
            tex:SetPoint("TOPLEFT", frame, "CENTER", xs[cell[1] + 1], ys[cell[3] + 1])
            tex:SetPoint("BOTTOMRIGHT", frame, "CENTER", xs[cell[2] + 1], ys[cell[4] + 1])
            tex:Show()
        else
            tex:Hide()
        end
    end
end

-- The backgrounds behind the pointer's texts, one per shown text, after they are set (every
-- update: the distance and the arrival time change all the time; a text's background is laid out
-- again only when its rectangle changes).
local function updateTextBacking(frame)
    local options = Options.Pointers[frame.pointerType]
    local style = options.textBacking
    if style ~= "veil" and style ~= "plate" then return hideBacking(frame) end
    local color = options.textBackingColor or {}
    local cr, cg, cb = color.r or 0, color.g or 0, color.b or 0
    local alpha = tonumber(color.a) or 0.6
    local now = GetTime()
    -- shown: always, or while one of the texts overlaps another text (then all of them get it)
    local wanted = true
    if options.textBackingOverlap then
        if now >= (frame.polestarOverlapAt or 0) then
            frame.polestarOverlapAt = now + OVERLAP_SECONDS
            if anyLineOverlaps(frame) then
                frame.polestarOverlapUntil = now + OVERLAP_HOLD
            end
        end
        wanted = (frame.polestarOverlapUntil or 0) > now
    end
    -- eased in and out (FADE_SECONDS from nothing to full)
    local fade = frame.polestarBackingFade or 0
    -- (capped: after the pointer was hidden for a while it eases in again)
    local elapsed = math.min(now - (frame.polestarBackingAt or now), FADE_SECONDS / 3)
    frame.polestarBackingAt = now
    local step = elapsed / FADE_SECONDS
    fade = wanted and math.min(fade + step, 1) or math.max(fade - step, 0)
    frame.polestarBackingFade = fade
    if fade <= 0 then return hideBacking(frame) end
    alpha = alpha * fade * fade * (3 - 2 * fade) -- smoothstep
    for _, key in ipairs(BACKED_TEXTS) do
        local fs = frame[key]
        while fs do
            local half, t, b = lineBounds(frame, fs)
            if half then
                local parts = lineParts(frame, fs)
                local sr, st, sb = math.floor(half + 0.5), math.floor(t + 0.5), math.floor(b + 0.5)
                local layout = parts.layout
                if not layout or layout.style ~= style or layout.r ~= sr or layout.t ~= st or layout.b ~= sb then
                    parts.layout = { style = style, r = sr, t = st, b = sb }
                    layoutBacking(frame, parts, style, -sr, sr, st, sb)
                end
                for i = 1, #VEIL_CELLS do parts[i]:SetVertexColor(cr, cg, cb, alpha) end
                parts.shown = true
            else
                hideLine(frame.polestarBacking and frame.polestarBacking[fs])
            end
            fs = fs.nextLine
        end
    end
end

-- Above the other pointers (POINTER_LEVEL); Polestar's dial on it one level higher still.
local function raisePointer(frame)
    local level = HUD:GetFrameLevel() + POINTER_LEVEL
    if frame:GetFrameLevel() ~= level then frame:SetFrameLevel(level) end
    local holder = frame.polestarDial
    if holder and holder:GetFrameLevel() ~= level + 1 then holder:SetFrameLevel(level + 1) end
end

-- The style the pointer's dial is painted in: the pointer's own pick, or Polestar's arrow's.
local function dialStyle(A)
    local pick = Options.Pointers[questPointerIdent .. polestar].arrowStyle
    local ok, style = pcall(A.StyleFor, (pick and pick ~= "polestar") and pick or polestarSetting("nav.arrowStyle"))
    return ok and style or "flat"
end

-- Paints Polestar's arrow on the pointer (texture "Polestar's arrow"); false when it can't.
-- 'angle': the pointer's place on the compass (to the right is positive); Polestar's dial turns
-- the other way round (counter-clockwise), so with "Free rotation" it points where the target is,
-- as its arrow does. Without it, it turns like the other pointer textures: toward the compass
-- (pointing down when the pointer is above it, frame.flipped), and 'rotation' (the turn at the
-- compass edge with "Edge rotation", setSupertrackerPointers).
local function paintDial(quest, angle, rotation)
    local frame = quest.frame
    local A = arrowPainter()
    if not A then return false end
    local holder = frame.polestarDial
    if holder == nil then
        holder = buildDial(frame, A)
        frame.polestarDial = holder
    end
    if not holder then return false end
    if not readLook(A) then return false end
    local now = GetTime()
    local d = holder.dial
    local arrived = quest.polestarArrived
    -- an escort or a gathering area: the dial at rest, as on arrival, with the glyph on its ring
    local rest = quest.polestarRest and quest.polestarGlyph
    local distance = frame.ownDistance or (player.x and pointerDistance(frame)) or 0
    local turn
    if Options.Pointers[frame.pointerType].freeRotate then
        turn = -(angle or 0)
    else
        turn = (frame.flipped and math.pi or 0) + (rotation or 0)
    end
    local ok = pcall(A.PaintDial, d, look, dialStyle(A), (arrived or rest) and "arrived" or "travel", turn, distance)
    if not ok then return false end
    -- the arrival's animation
    if arrived or rest then
        frame.polestarArrivedAt = frame.polestarArrivedAt or now
        if type(A.PulseDial) == "function" then pcall(A.PulseDial, d, now - frame.polestarArrivedAt) end
    else
        frame.polestarArrivedAt = nil
    end
    -- at rest the ring alone (Polestar's arrived-ring, its glyph in the core's place) and no skin's
    -- check, as Polestar's arrow; the full ring again otherwise
    local N = nav()
    local media = N and type(N.MEDIA) == "string" and N.MEDIA
    if d.ring and media then
        if rest and not d.restRing then
            d.ring:SetTexture(media .. "arrived-ring")
            d.restRing = true
        elseif not rest and d.restRing then
            d.ring:SetTexture(media .. "arrived")
            d.restRing = nil
        end
    end
    if rest and d.skinCheck then d.skinCheck:Hide() end
    -- at a stop (or at rest): the glyph in the dial, as Polestar's arrow shows it
    if quest.polestarGlyph and (rest or not arrived) and d.legIcon then
        for _, key in ipairs(ARROW_PARTS) do
            if d[key] then d[key]:Hide() end
        end
        local share = rest and (tonumber(A.ROAM_GLYPH) or 0.44) or (tonumber(A.LEG_ICON_SIZE) or 0.6)
        local size = A.DIAL * share
        d.legIcon:SetSize(size, size)
        d.legIcon:SetTexture(quest.polestarGlyph)
        d.legIcon:SetTexCoord(0, 1, 0, 1)
        local r, g, b = navColor(rest and "arrowNear" or "arrow")
        d.legIcon:SetVertexColor(r or 1, g or 1, b or 1, 1)
        d.legIcon:Show()
    end
    holder:SetScale(math.max(frame:GetWidth(), 1) / A.DIAL)
    holder:Show()
    frame.texture:Hide()
    return true
end

-- After the pointer's place and turn are set (setSupertrackerPointers): with the texture
-- "Polestar's arrow", Polestar paints its own arrow on the pointer (paintDial); with another
-- texture, at a stop the texture is the leg's glyph instead, as on Polestar's arrow.
function polestarLook(quest, rotation, angle)
    local frame = quest.frame
    -- where the pointer is on the compass, for text to speech (Speech.lua: it faces the way, not
    -- the leg's stop)
    quest.shownAngle = angle
    raisePointer(frame)
    updateTextBacking(frame)
    local options = Options.Pointers[frame.pointerType]
    local info = infoFor(usablePointerAtlas(options.atlasID, frame.pointerType))
    if info and info.polestarDial and paintDial(quest, angle, rotation) then return end
    if frame.polestarDial then frame.polestarDial:Hide() end
    frame.texture:Show()
    -- at a stop: the leg's glyph, upright, in Polestar's arrow color (set on every update, so a
    -- settings change that sets the pointer's texture again does not leave it)
    if quest.polestarGlyph then
        frame.polestarGlyphShown = true
        frame.texture:SetTexture(quest.polestarGlyph)
        frame.texture:SetTexCoord(0, 1, 0, 1)
        frame.texture:SetRotation(0)
        local r, g, b = navColor(quest.polestarRest and "arrowNear" or "arrow")
        frame.texture:SetVertexColor(r or 1, g or 1, b or 1, 1)
    elseif frame.polestarGlyphShown then
        -- on the way again: the pointer's own texture, flipped and cropped as before
        frame.polestarGlyphShown = nil
        applyPointerTexture(quest)
        updatePointerFrame(frame)
        frame.texture:SetRotation(rotation or 0)
    end
end

------------------------------------------------------------------------------------------------
-- "Re-texture SuperTracker" for Polestar's map pin (the Polestar pointer's stRetexture, on by
-- default; it only matters with Polestar's "Blizzard waypoint" on, off by default): while the game
-- tracks the map pin and the pin is Polestar's (pinIsPolestars: set by Polestar itself or by
-- WaypointUI for it), the game's diamond and, with the WaypointUI integration, WaypointUI's icon
-- (updateSuperTrackedTexture, Common.lua) show Polestar's look, as its arrow shows it:
--   * at Polestar's destination (API.Target) Polestar's target pin icon (Pins.IconPath
--     "map:target") in its arrow color (Nav.RGB "arrow");
--   * at a stop of the route (any other place: the leg's stop is where Polestar puts the pin)
--     with stLegIcons the glyph of the way of travel that starts there (pinStopGlyph), with
--     stStopColor in Polestar's arrival color (Nav.RGB "arrowNear", the color of the glyph on its
--     arrow), else the target icon / the arrow color;
--   * with stTintWaypoint the color also goes on WaypointUI's whole waypoint (Markers/WaypointUI.lua).
-- Nav.GetRoute, Nav.arrow.LegGlyph, Nav.RGB and Pins.IconPath are Polestar's internals: presence-
-- checked and in pcall. (Moved here from CufeaTweaks, which dressed the pins Polestar sends to
-- WaypointUI; here the look also follows a pin already shown and the game's own diamond.)
------------------------------------------------------------------------------------------------

local IsSuperTrackingUserWaypoint = C_SuperTrack.IsSuperTrackingUserWaypoint
local PIN_LOOK_SECONDS = 0.25 -- read the pin's look again this often
local TARGET_ICON = "Interface\\AddOns\\Polestar\\Media\\Map\\icon-target"

local pinLookAt
local pinTexture
local pinColor = { r = 1, g = 1, b = 1, a = 1 }
local pinHasColor = false

-- The glyph of the way of travel at the route's stop (as Polestar's Travel.Stop picks the stop from
-- Nav.GetRoute: from the current leg, past legs to a point on the way; a walk's end wears the next
-- leg's glyph, a ride's boarding point the ride's own), or nil.
local function pinStopGlyph(N)
    local legs, ci = call(N.GetRoute)
    if type(legs) ~= "table" or type(ci) ~= "number" or #legs <= 1 or ci > #legs then return end
    local k = ci
    while k < #legs and type(legs[k]) == "table" and legs[k].via do k = k + 1 end
    local leg = legs[k]
    if type(leg) ~= "table" then return end
    if leg.kind == "walk" then
        if k == #legs then return end -- the last walk: the target itself
        leg = legs[k + 1]
    end
    local A = arrowTable()
    local name = A and call(A.LegGlyph, leg)
    if type(name) == "string" and name:match("^[%w%-_]+$") then return POLESTAR_UI_MEDIA .. name end
end

local function targetIcon()
    local P = _G.Polestar
    local Pins = type(P) == "table" and P.Pins
    local path = type(Pins) == "table" and call(Pins.IconPath, "map:target")
    return type(path) == "string" and path or TARGET_ICON
end

local function readPinLook(settings)
    pinTexture, pinHasColor = nil, false
    local N = nav()
    local API = api()
    if not (N and API and IsSuperTrackingUserWaypoint and IsSuperTrackingUserWaypoint()) then return end
    if not pinIsPolestars() then return end
    local map, x, y = userPin()
    if not map then return end
    local target = call(API.Target)
    local atStop = not (type(target) == "table" and samePlace(target, map, x, y))
    local r, g, b
    if atStop and settings.stStopColor then r, g, b = navColor("arrowNear") end
    if not r then r, g, b = navColor("arrow") end
    if r then
        pinColor.r, pinColor.g, pinColor.b = r, g, b
        pinHasColor = true
    end
    pinTexture = atStop and settings.stLegIcons and pinStopGlyph(N) or targetIcon()
end

-- Polestar's look for the game's tracked map pin while it is Polestar's and its "Re-texture
-- SuperTracker" is on: texture (a file), color ({ r, g, b, a }, the same table each time; nil
-- without Polestar's colors) and whether that color goes on WaypointUI's whole waypoint. Nil
-- otherwise. Asked on every HUD update, read again every 0.25 s.
function polestarPinLook()
    local settings = Options.Pointers[questPointerIdent .. polestar]
    if not (settings and settings.stRetexture and Addon:IsEnabled()) then
        pinTexture, pinLookAt = nil, nil
        return
    end
    local now = GetTime()
    if not pinLookAt or now - pinLookAt >= PIN_LOOK_SECONDS then
        pinLookAt = now
        readPinLook(settings)
    end
    if not pinTexture then return end
    return pinTexture, pinHasColor and pinColor or nil, settings.stTintWaypoint and pinHasColor
end

-- The Polestar page under Tracking: the Arrow tab (the pointer: its on/off, General, and the
-- pointer type's own Textures and Texts tabs, 'pointerOptions', built with the other pointer types
-- in Options.lua; they read and write Options.Pointers[pointerKey] themselves), then the pages of
-- the marker sources of Markers/PolestarIcons.lua: Leg end ('legPage'), Destination
-- ('destinationPage') and Minimap icons ('iconsPage'); before the icons, the Map pin tab.
function polestarOptionsPage(pointerKey, pointerOptions, legPage, destinationPage, iconsPage)
    local textures = pointerOptions.args.Textures
    local texts = pointerOptions.args.Texts
    -- (other addons are mentioned only while they are loaded: they are before CompassHUD, OptionalDeps)
    local withWaypointUI, withShortestPath = waypointUILoaded(), shortestPathLoaded()
    -- the Map pin tab: the game's diamond (and WaypointUI's icon) in Polestar's look while it marks
    -- Polestar's pin (polestarPinLook). A tab of its own, as it works without the pointer; its settings
    -- are the pointer's.
    textures.args.stRetexture = nil
    local pinPage = {
        type = "group",
        order = 27,
        name = "Map pin",
        arg = { switch = "stRetexture", pointer = pointerKey },
        get = function(info) return Options.Pointers[pointerKey][info[#info]] end,
        set = function(info, value)
            Options.Pointers[pointerKey][info[#info]] = value
            Addon:UpdateHUDSettings()
        end,
        args = {
            PinDescription = {
                type = "description",
                order = 0,
                name = "|cnACCOUNT_WIDE_FONT_COLOR:Polestar can set the game's map pin (its setting \"Blizzard waypoint\"). While the game tracks that pin, the waypoint diamond shows Polestar's target icon in Polestar's arrow color."
                    .. (withWaypointUI and " This includes pins WaypointUI sets for Polestar. WaypointUI's own icon changes too while the WaypointUI page is turned on." or "")
                    .. " This works even with the Arrow tab turned off.|r\n",
                fontSize = "medium",
            },
            stRetexture = {
                type = "toggle",
                order = 5,
                name = "Enabled",
                desc = "Use Polestar's pin icon on the waypoint diamond.",
                width = "full",
            },
            stLegIcons = {
                type = "toggle",
                order = 16,
                name = "Travel icons at stops",
                desc = "At each stop, show how to travel next, such as by boat, flight or portal. Turn this off to use Polestar's target icon at every pin.",
                width = "full",
            },
            stStopColor = {
                type = "toggle",
                order = 17,
                name = "Arrival color at stops",
                desc = "Use Polestar's arrival color at stops and its arrow color at the destination. Turn this off to use the arrow color everywhere. Choose both colors in Polestar.",
                width = "full",
            },
            stTintWaypoint = withWaypointUI and {
                type = "toggle",
                order = 18,
                name = "Color WaypointUI's whole waypoint",
                desc = "Apply the icon color to WaypointUI's beam, distance, arrival time and arrows as well. Turn this off to color only the icon.",
                arg = { needs = { "Addons", "WaypointUI", "WaypointUIEnabled" } },
                width = "full",
                disabled = function() return not Options.WaypointUIEnabled end,
            } or nil,
        },
    }
    textures.args.headerCombined.name = "Position"
    -- Polestar's arrow that points at the target does not turn at the edge (polestarLook)
    textures.args.textureRotate.disabled = function()
        local info = getPointerTextureByAtlasID(Options.Pointers[pointerKey].atlasID)
        return info and info.polestarDial and Options.Pointers[pointerKey].freeRotate
    end
    -- the style Polestar paints its arrow in (texture "Polestar's arrow"): the style names are
    -- Polestar's (Nav.arrow.StyleFor)
    textures.args.arrowStyle = {
        type = "select",
        order = 125, -- after the texture
        name = "Arrow style",
        desc = "\"Match Polestar\" follows the Style setting of Polestar's arrow. Choose another style to use it on the compass instead.",
        values = {
            polestar = "Match Polestar",
            ["3d"] = "3D",
            flat = "Flat",
            halo = "Halo dart",
            hearth = "Hearth dart",
        },
        sorting = { "polestar", "3d", "flat", "halo", "hearth" },
        disabled = function()
            local info = getPointerTextureByAtlasID(Options.Pointers[pointerKey].atlasID)
            return not (info and info.polestarDial)
        end,
    }
    textures.args.freeRotate = {
        type = "toggle",
        order = 125.5,
        name = "Free rotation",
        desc = "Point the arrow toward the target. Turn this off to point it toward the compass instead. Edge rotation can then turn it sideways at the edge.",
        width = "full",
        disabled = function()
            local info = getPointerTextureByAtlasID(Options.Pointers[pointerKey].atlasID)
            return not (info and info.polestarDial)
        end,
    }
    -- the leg's glyph instead of the arrow at a stop (polestarLook), with any texture
    textures.args.legIcons = {
        type = "toggle",
        order = 126,
        name = "Travel icons at stops",
        desc = "When you reach a stop, replace the pointer icon with Polestar's icon for the next leg, such as a flight, boat or portal.",
        width = "full",
    }
    -- a background behind each text (updateTextBacking), in Polestar's own looks; one row
    local function noBacking()
        local style = Options.Pointers[pointerKey].textBacking
        return style ~= "veil" and style ~= "plate"
    end
    texts.args.headerBacking = { type = "header", order = 10, name = "Background" }
    texts.args.textBacking = {
        type = "select",
        order = 11,
        name = "Text background",
        desc = "Give each line its own background so it's easier to read over other markers. Soft veil uses Polestar's soft shading. Plate matches the background behind Polestar's arrow text.",
        values = { none = "None", veil = "Soft veil", plate = "Plate" },
        sorting = { "none", "veil", "plate" },
    }
    texts.args.textBackingColor = {
        type = "color",
        order = 12,
        name = "Color",
        width = 1/2,
        hasAlpha = true,
        get = function()
            local color = Options.Pointers[pointerKey].textBackingColor
            return color.r, color.g, color.b, color.a
        end,
        set = function(_, r, g, b, a)
            local color = Options.Pointers[pointerKey].textBackingColor
            color.r, color.g, color.b, color.a = r, g, b, a
            Addon:UpdateHUDSettings()
        end,
        disabled = noBacking,
    }
    texts.args.textBackingOverlap = {
        type = "toggle",
        order = 13,
        name = "Only when text overlaps",
        desc = "If any line overlaps another marker's text, a background fades in behind each line. Turn this off to keep the backgrounds visible.",
        width = 1.2,
        disabled = noBacking,
    }
    textures.order, texts.order = 20, 30
    local general = {
        type = "group",
        order = 10,
        name = "General",
        args = {
            ModuleDescription = {
                type = "description",
                order = 0,
                name = "|cnACCOUNT_WIDE_FONT_COLOR:Follow Polestar's walking path, next travel stop or final destination on the compass. The pointer hides during flights, in instances and when you hide Polestar" .. (withShortestPath and ", or when Polestar hands guidance to Shortest Path Forever" or "") .. ". On trips with more stops, turn on Polestar's arrival time to see the time for the whole trip after the current leg's time.|r\n",
                fontSize = "medium",
            },
            -- Polestar's own setting, read and written through Polestar (not a CompassHUD setting)
            hidePolestarArrow = {
                type = "toggle",
                order = 20,
                name = "Hide Polestar's arrow",
                desc = "Hide Polestar's own arrow while this pointer shows the way. This changes Polestar's setting \"Let a following addon show the way\" (Guide -> Arrow & routes), which stays that way until you change it back.",
                width = "full",
                disabled = function() return not polestarSetter() end,
                get = function() return polestarSetting("nav.arrowToFollower") and true or false end,
                set = function(_, value)
                    local set = polestarSetter()
                    if set then pcall(set, "nav.arrowToFollower", value and true or false) end
                end,
            },
            PolestarHidePin = {
                type = "toggle",
                order = 25,
                name = "Hide the map pin's pointer",
                arg = { warning = true },
                desc = WARNING_COLOR .. "Experimental.|r Hide the User map pin pointer when Polestar sets a pin through \"Blizzard waypoint\" or its ground trail. After a reload, a pin at Polestar's destination or next stop may also count as Polestar's."
                    .. (withWaypointUI and " CompassHUD recognizes pins WaypointUI marks as Polestar's.\n\n" .. WARNING_COLOR .. "If you also use \"Track Polestar Waypoints\" under WaypointUI -> Extensions -> Polestar, you may still see duplicate pointers.|r" or ""),
                width = "full",
                get = function() return Options.PolestarHidePin end,
                set = function(_, value)
                    Options.PolestarHidePin = value
                    Addon:UpdateHUDSettings()
                end,
            },
            -- (steadied)
            headerDirection = { type = "header", order = 25.5, name = "Direction" },
            steady = {
                type = "toggle",
                order = 26,
                name = "Steadier direction",
                arg = { warning = true },
                desc = WARNING_COLOR .. "Experimental.|r Smooth out sudden changes in direction by looking farther along the walking path. Without a path, smooth out small movements of the pointer. Polestar's own arrow is unchanged.",
                width = "full",
            },
            lookAhead = {
                type = "range",
                order = 27,
                name = "Look ahead (yards)",
                desc = "Higher values anticipate bends and smooth out small turns. Lower values follow the path more closely. At sharp turns the pointer aims at the corner. Set to 0 for smoothing alone.",
                min = 0, max = 100, step = 5,
                width = "full",
                disabled = function() return not Options.Pointers[pointerKey].steady end,
            },
            -- what Polestar's arrow shows besides the way (updatePolestarTarget)
            headerHints = { type = "header", order = 40, name = "Polestar's hints" },
            floorHint = {
                type = "toggle",
                order = 41,
                name = "Floor hint",
                desc = "Show an up or down arrow before the distance when the target is on another floor.",
                width = "full",
            },
            roamHint = {
                type = "toggle",
                order = 42,
                name = "Gathering areas",
                desc = "In a gathering area, show the profession icon and replace Arrival time with Polestar's instructions, such as \"Roam Red Cloud Mesa for Copper Ore\".",
                width = "full",
            },
            escortHint = {
                type = "toggle",
                order = 43,
                name = "Escorts",
                desc = "While the character you're escorting is in sight, hold the pointer steady, show the escort icon and replace Arrival time with Polestar's reminder to stay close.",
                width = "full",
            },
            -- (also for the names of the other tabs' markers)
            NameRules = nameRulesBox("Own line for", 45, NAME_RULES),
            headerSpeech = {
                type = "header",
                order = 49,
                name = "Speech",
                hidden = function() return not speechOn() end,
            },
            SpeechPolestar = {
                type = "toggle",
                order = 50,
                name = "Use text to speech",
                desc = "Read the destination aloud when you face the pointer. Read it again if the destination changes.",
                width = "full",
                disabled = function() return not speechOn() end,
                get = function() return Options.SpeechPolestar end,
                set = function(_, value) Options.SpeechPolestar = value end,
            },
        },
    }
    -- the marker sources' pages (Markers/PolestarIcons.lua) as tabs of their own
    local function asTab(page, order, name)
        page.order, page.name = order, name
    end
    asTab(legPage, 20, "Leg end")
    asTab(destinationPage, 25, "Destination")
    -- the leg end and the destination are shown at any distance: no scanning radius (they still
    -- fade with the distance)
    local function anyDistance(page, prefix, what)
        local settings = page.args.Markers.args.Settings.args
        settings[prefix .. "Radius"] = nil
        if settings[prefix .. "OpacityDescription"] then
            settings[prefix .. "OpacityDescription"].name = "The " .. what .. " is shown at any distance; it fades from the maximum to the minimum opacity as it gets farther away."
        end
    end
    anyDistance(legPage, "PolestarLegEnd", "leg end")
    anyDistance(destinationPage, "PolestarDestination", "destination")
    asTab(iconsPage, 30, "Minimap icons")
    local arrowPage = {
        type = "group",
        order = 10,
        name = "Arrow",
        childGroups = "tab",
        get = function(info) return Options.Pointers[pointerKey][info[#info]] end,
        set = function(info, value)
            Options.Pointers[pointerKey][info[#info]] = value
            Addon:UpdateHUDSettings()
        end,
        args = {
            Settings = general,
            Textures = textures,
            Texts = texts,
            copyFrom = pointerOptions.args.copyFrom,
        },
    }
    addPageSwitch(arrowPage, "enabled", nil, pointerKey)
    return {
        type = "group",
        order = 1100, -- with the marker sources (alphabetically)
        name = "Polestar",
        childGroups = "tab",
        hidden = function() return not polestarLoaded() end,
        -- (the sources' tabs keep the Tracking page's get and set)
        args = {
            Arrow = arrowPage,
            LegEnd = legPage,
            Destination = destinationPage,
            MapPin = pinPage,
            Icons = iconsPage,
        },
    }
end
