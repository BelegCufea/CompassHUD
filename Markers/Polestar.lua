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

local type, pcall, tostring, tonumber, ipairs = type, pcall, tostring, tonumber, ipairs
local math = math

local GetTime = GetTime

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

local function validPlace(place)
    return type(place) == "table" and type(place.map) == "number"
        and type(place.x) == "number" and type(place.y) == "number"
end

local function stopTracking()
    local target = supertrackTargets[polestar]
    if target then
        target.track = false
        target.polestarArrived, target.polestarGlyph = nil, nil
        if target.frame then target.frame.ownDistance, target.frame.totalTime = nil, nil end
    end
    bearing = nil
    turnBearing, turnVelocity, turnAt = nil, nil, nil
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
    local hidden = state ~= nil and (NO_DIRECTION[state] or hiddenState(state)) or false
    target.polestarHidden = hidden
    target.polestarArrived = state ~= nil and ARRIVED_STATES[state] or nil
    target.polestarGlyph = state == "instruction" and Options.Pointers[questPointerIdent .. polestar].legIcons
        and legGlyph() or nil
    bearing = nil
    if angle and player.angle and (state == "travel" or state == "routing" or state == "instruction") then
        bearing = (player.angle + angle) % (2 * math.pi)
    end
    if target.frame then
        target.frame.ownDistance = (state and not hidden and distance) or nil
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
    local distance = frame.ownDistance or (player.x and pointerDistance(frame)) or 0
    local turn
    if Options.Pointers[frame.pointerType].freeRotate then
        turn = -(angle or 0)
    else
        turn = (frame.flipped and math.pi or 0) + (rotation or 0)
    end
    local ok = pcall(A.PaintDial, d, look, dialStyle(A), arrived and "arrived" or "travel", turn, distance)
    if not ok then return false end
    -- the arrival's animation
    if arrived then
        frame.polestarArrivedAt = frame.polestarArrivedAt or now
        if type(A.PulseDial) == "function" then pcall(A.PulseDial, d, now - frame.polestarArrivedAt) end
    else
        frame.polestarArrivedAt = nil
    end
    -- at a stop: the leg's glyph in the dial, as Polestar's arrow shows it
    if quest.polestarGlyph and not arrived and d.legIcon then
        for _, key in ipairs(ARROW_PARTS) do
            if d[key] then d[key]:Hide() end
        end
        local size = A.DIAL * (tonumber(A.LEG_ICON_SIZE) or 0.6)
        d.legIcon:SetSize(size, size)
        d.legIcon:SetTexture(quest.polestarGlyph)
        d.legIcon:SetTexCoord(0, 1, 0, 1)
        local r, g, b = navColor("arrow")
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
        local r, g, b = navColor("arrow")
        frame.texture:SetVertexColor(r or 1, g or 1, b or 1, 1)
    elseif frame.polestarGlyphShown then
        -- on the way again: the pointer's own texture, flipped and cropped as before
        frame.polestarGlyphShown = nil
        applyPointerTexture(quest)
        updatePointerFrame(frame)
        frame.texture:SetRotation(rotation or 0)
    end
end

-- The Polestar page under Tracking: the Arrow tab (the pointer: General with on/off, and the
-- pointer type's own Textures and Texts tabs, 'pointerOptions', built with the other pointer types
-- in Options.lua; they read and write Options.Pointers[pointerKey] themselves), then the pages of
-- the marker sources of Markers/PolestarIcons.lua: Leg end ('legPage') and Minimap icons ('iconsPage').
function polestarOptionsPage(pointerKey, pointerOptions, legPage, iconsPage)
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
    -- the style Polestar paints its arrow in (texture "Polestar's arrow"): the style names are
    -- Polestar's (Nav.arrow.StyleFor)
    textures.args.arrowStyle = {
        type = "select",
        order = 125, -- after the texture
        name = "Arrow style",
        desc = "How Polestar draws its arrow on the pointer. \"As Polestar's arrow\" follows Polestar's own arrow (its arrow settings' \"Style\", by default the one of its look). Only for the texture \"Polestar's arrow\".",
        values = {
            polestar = "As Polestar's arrow",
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
        desc = "The arrow turns to point where the target is, as Polestar's arrow does. Off: it points at the compass like the other pointers, and turns sideways at the compass edge with \"Edge rotation\". Only for the texture \"Polestar's arrow\".",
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
        desc = "At the flight master, dock, portal or inn where you travel on, the pointer turns into an icon of how you travel on (fly, boat, zeppelin, portal, hearth, ...) instead of the arrow, as Polestar's arrow does.",
        width = "full",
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
    }
    -- the marker sources' pages (Markers/PolestarIcons.lua) as tabs of their own
    legPage.order, legPage.name = 20, "Leg end"
    -- the leg end is shown at any distance: no scanning radius (it still fades with the distance)
    local legGeneral = legPage.args.Settings.args
    legGeneral.PolestarLegEndRadius = nil
    if legGeneral.PolestarLegEndOpacityDescription then
        legGeneral.PolestarLegEndOpacityDescription.name = "The leg end is shown at any distance; it fades from the maximum to the minimum opacity as it gets farther away."
    end
    iconsPage.order, iconsPage.name = 30, "Minimap icons"
    return {
        type = "group",
        order = 1100, -- with the marker sources (alphabetically)
        name = "Polestar",
        childGroups = "tab",
        hidden = function() return not polestarLoaded() end,
        -- (the sources' tabs keep the Tracking page's get and set)
        args = {
            Arrow = {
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
                },
            },
            LegEnd = legPage,
            Icons = iconsPage,
        },
    }
end
