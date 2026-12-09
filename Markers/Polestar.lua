-- Polestar: where its arrow points, as a supertracker pointer that behaves like that arrow. The
-- target (its name, the stop of the travel leg under way, "handed off") comes from Polestar's
-- public interface, Polestar.Nav.API (version 1 minor 1 or later: Target, Follow); the arrow's own
-- reading of the moment (state, direction along the walking path or the leg, distance) from
-- Polestar.Nav.Sample, which its arrow calls itself. Sample is not part of the interface: it is
-- presence-checked and called in pcall, and without it the pointer aims straight at the target
-- (or the leg's stop). The textures can be Polestar's own arrow files (Data.lua), colored with its
-- arrow colors like its arrow (polestarLook).
-- While Polestar steps aside (handedOff: its hand-off to Shortest Path Forever, or a journey of
-- Shortest Path's that is not Polestar's), the pointer hides, as Polestar's arrow does.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local type, pcall, tostring, tonumber, ipairs = type, pcall, tostring, tonumber, ipairs
local math = math

local GetTime = GetTime

local OWNER = "CompassHUD"
local POLL_SECONDS = 1            -- read the target again this often, also without a change notice
local SAMPLE_FAILURES = 5         -- errors from Sample before it is left alone until /reload
local EASE = 6                    -- how fast the shown direction follows the arrow's (per second)
local SNAP = math.pi / 2          -- a bigger change of direction (new target, new leg) is not eased
-- the colors (polestarLook), as Polestar's arrow: the flat arrow fades from its far to its near
-- color over the near range (nav.arrowNearRange) from the target's radius, the darts switch within
-- 40 m (scaled with the range)
local CLOSE_RANGE = 250
local DART_NEAR = 43.7
local TARGET_RADIUS = 8

-- Polestar's states (Nav.Sample) in which its arrow shows nothing
local HIDDEN_STATES = { none = true, instance = true, taxi = true, unknown = true, nopos = true, far = true }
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
local smoothed, smoothedAt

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

local function validPlace(place)
    return type(place) == "table" and type(place.map) == "number"
        and type(place.x) == "number" and type(place.y) == "number"
end

local function stopTracking()
    local target = supertrackTargets[polestar]
    if target then
        target.track = false
        target.polestarArrived = nil
        if target.frame then target.frame.ownDistance, target.frame.totalTime = nil, nil end
    end
    bearing = nil
    smoothed, smoothedAt = nil, nil
    last.key = nil
end

-- The arrow's reading of the moment: state, distance (yards; along the walk while there is one),
-- the direction as an angle from the player's facing (Polestar's: counter-clockwise), and whether
-- the distance is along a path.
local function sample()
    if sampleFailures >= SAMPLE_FAILURES then return end
    local N = nav()
    if not N or type(N.Sample) ~= "function" then return end
    local ok, state, distance, angle, _, _, measured = pcall(N.Sample)
    if not ok then
        sampleFailures = sampleFailures + 1
        Addon.DEBUG:Info("Polestar Sample: " .. tostring(state))
        return
    end
    if type(state) ~= "string" then return end
    return state, type(distance) == "number" and distance or nil, type(angle) == "number" and angle or nil,
        measured and true or false
end

local function polestarSetting(path)
    local get = type(_G.Polestar) == "table" and _G.Polestar.Get
    if type(get) ~= "function" then return end
    local ok, value = pcall(get, path)
    if ok then return value end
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

-- The pointer's place on the compass (the angle to the player's facing, as getPlayerFacingAngle):
-- the arrow's direction, eased toward its new value; without it straight at the target. Only the
-- direction on the map is eased: turning the character moves the pointer with the compass at once.
function polestarAngle()
    if not bearing then return getPlayerFacingAngle(polestar) end
    local shown = bearing
    local now = GetTime()
    if smoothed and smoothedAt then
        local delta = (shown - smoothed + math.pi) % (2 * math.pi) - math.pi
        if math.abs(delta) < SNAP then
            shown = (smoothed + delta * (1 - math.exp(-EASE * (now - smoothedAt)))) % (2 * math.pi)
        end
    end
    smoothed, smoothedAt = shown, now
    return bearingAngle(shown)
end

-- Called on every update (setSupertrackerPointers): points the Polestar pointer where Polestar's
-- arrow points, or turns it off while Polestar has no target or steps aside.
function updatePolestarTarget()
    local API = api()
    if not API then return end
    local target = supertrackTargets[polestar]
    if not Options.Pointers[questPointerIdent .. polestar].enabled then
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
    -- legs follow, else the target; the name as Polestar's arrow says it
    local aim = validPlace(current.next) and current.next or current
    local title = type(current.title) == "string" and current.title ~= "" and current.title or "Polestar"
    if aim == current.next and type(aim.title) == "string" and aim.title ~= "" then
        title = title .. " (" .. aim.title .. ")"
    end
    local key = aim.map .. ":" .. aim.x .. ":" .. aim.y .. ":" .. title
    if not (target and target.frame and target.track and last.key == key) then
        last.key = key
        setSupertrackTarget(polestar, aim.x, aim.y, aim.map, polestar, title, false, nil, nil, { exactPlace = true })
        target = supertrackTargets[polestar]
        target.track = true
    end

    local state, distance, angle, measured = sample()
    target.polestarHidden = state ~= nil and HIDDEN_STATES[state] or false
    target.polestarArrived = state ~= nil and ARRIVED_STATES[state] or nil
    bearing = nil
    if angle and player.angle and (state == "travel" or state == "routing" or state == "instruction") then
        bearing = (player.angle + angle) % (2 * math.pi)
    end
    if target.frame then
        target.frame.ownDistance = (state and not HIDDEN_STATES[state] and distance) or nil
        -- (after the arrival time: Common.lua)
        target.frame.totalTime = tripSeconds(state, distance, measured)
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

-- The color of a Polestar arrow texture at 'distance' yards, as Polestar's arrow has it; nil
-- without Polestar's colors.
local function tintColor(kind, distance)
    local ar, ag, ab = navColor("arrow")
    local nr, ng, nb = navColor("arrowNear")
    if not (ar and nr) then return end
    local range = tonumber(polestarSetting("nav.arrowNearRange")) or CLOSE_RANGE
    if kind == "dart" then
        if distance <= DART_NEAR * range / CLOSE_RANGE then return nr, ng, nb end
        return ar, ag, ab
    end
    local t
    if range > 0 then t = 1 - (distance - TARGET_RADIUS) / range else t = distance <= TARGET_RADIUS and 1 or 0 end
    t = math.max(0, math.min(1, t))
    t = t * t * (3 - 2 * t)
    return ar + (nr - ar) * t, ag + (ng - ag) * t, ab + (nb - ab) * t
end

-- After the pointer's place and turn are set (setSupertrackerPointers): Polestar's arrow textures
-- get its colors and their second layer (the flat arrow's facets, the darts' edge), turned and
-- flipped with the texture.
function polestarLook(quest, rotation)
    local frame = quest.frame
    local options = Options.Pointers[frame.pointerType]
    local info = infoFor(usablePointerAtlas(options.atlasID, frame.pointerType))
    local distance = frame.ownDistance or (player.x and pointerDistance(frame)) or 0
    if quest.polestarArrived then distance = 0 end
    if info and info.polestarTint then
        local r, g, b = tintColor(info.polestarTint, distance)
        if r then frame.texture:SetVertexColor(r, g, b, 1) end
        frame.polestarTinted = r ~= nil
    elseif frame.polestarTinted then
        frame.texture:SetVertexColor(1, 1, 1, 1)
        frame.polestarTinted = false
    end
    local overlay = frame.polestarOverlay
    if not (info and info.overlay) then
        if overlay then overlay:Hide() end
        return
    end
    if not overlay then
        overlay = frame:CreateTexture(nil, "ARTWORK", nil, 1)
        overlay:SetAllPoints(frame.texture)
        frame.polestarOverlay = overlay
    end
    if overlay.file ~= info.overlay then
        overlay.file = info.overlay
        overlay:SetTexture(info.overlay)
    end
    local c = info.overlayColor
    overlay:SetVertexColor(c and c.r or 1, c and c.g or 1, c and c.b or 1, 1)
    overlay:SetTexCoord(frame.texture:GetTexCoord())
    overlay:SetRotation(rotation or 0)
    overlay:Show()
end

-- The Polestar page under Tracking, laid out like the other addons' pages: General (on/off), and
-- the pointer type's own Textures and Texts tabs ('pointerOptions', built with the other pointer
-- types in Options.lua; they read and write Options.Pointers[pointerKey] themselves).
function polestarOptionsPage(pointerKey, pointerOptions)
    local textures = pointerOptions.args.Textures
    local texts = pointerOptions.args.Texts
    -- (on the General tab here; the SuperTracker diamond is the game's target's, not this one's)
    textures.args.enabled = nil
    textures.args.stRetexture = nil
    -- Polestar's target has no turn-in: only the progress pointer's texture
    for _, key in ipairs({ "headerTurnIn", "atlasAltIDPreview", "atlasAltID", "textureAltScale",
            "textureAltRotate", "atlasAltCustom" }) do
        textures.args[key] = nil
    end
    textures.args.headerProgress.name = "Pointer"
    textures.order, texts.order = 20, 30
    return {
        type = "group",
        order = 1100, -- with the marker sources (alphabetically)
        name = "Polestar",
        childGroups = "tab",
        hidden = function() return not polestarLoaded() end,
        get = function(info) return Options.Pointers[pointerKey][info[#info]] end,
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
                        name = "|cnACCOUNT_WIDE_FONT_COLOR:Where Polestar's arrow points, as a pointer on the compass: along the walking path, to the flight master, dock or portal of the trip under way, and to the guide's goal. It hides when Polestar's arrow does (on a flight, in an instance, while Polestar lets Shortest Path Forever guide). While a trip has more legs, the arrival time is followed by the whole trip's time, when Polestar's own arrival time is on.|r\n",
                        fontSize = "medium",
                    },
                    enabled = { type = "toggle", order = 10, name = "Enabled", width = 1.2 },
                    -- Polestar's own setting, read and written through Polestar (not a CompassHUD setting)
                    hidePolestarArrow = {
                        type = "toggle",
                        order = 20,
                        name = "Hide Polestar's arrow",
                        desc = "Hide Polestar's own arrow while this pointer shows the way. This is Polestar's setting \"Let a following addon show the way\" (Polestar settings: Guide, Arrow & routes): changing it here changes it there too.",
                        width = "full",
                        disabled = function() return not polestarSetter() end,
                        get = function() return polestarSetting("nav.arrowToFollower") and true or false end,
                        set = function(_, value)
                            local set = polestarSetter()
                            if set then pcall(set, "nav.arrowToFollower", value and true or false) end
                        end,
                    },
                },
            },
            Textures = textures,
            Texts = texts,
        },
    }
end
