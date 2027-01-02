-- Core: the HUD frame, update loop, super-tracked target resolution, events, TomTom hooks and the
-- addon lifecycle (OnInitialize/OnEnable/OnDisable). Marker types live in Markers/, settings in Options.lua.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

-- Lua built-ins used in update loops, local so they don't go through the shared environment
local pairs, ipairs, next, type = pairs, ipairs, next, type
local math = math

local LSM               = LibStub("LibSharedMedia-3.0")
local HBD               = LibStub("HereBeDragons-2.0")

local GetTitleForQuestID = C_QuestLog.GetTitleForQuestID
local GetQuestZoneID = C_TaskQuest.GetQuestZoneID
local GetQuestLocation = C_TaskQuest.GetQuestLocation
local GetWorldQuestsOnMap = C_TaskQuest.GetQuestsOnMap
local GetTaskQuestInfoByQuestID = C_TaskQuest.GetQuestInfoByQuestID
local GetAvailableQuestLines = C_QuestLine and C_QuestLine.GetAvailableQuestLines
local GetUserWaypoint = C_Map.GetUserWaypoint
local GetSuperTrackedQuestID = C_SuperTrack.GetSuperTrackedQuestID
local GetSuperTrackedMapPin = C_SuperTrack.GetSuperTrackedMapPin
local GetSuperTrackedVignette = C_SuperTrack.GetSuperTrackedVignette
local GetAreaPOIInfo = C_AreaPoiInfo.GetAreaPOIInfo
local GetTaxiNodesForMap = C_TaxiMap.GetTaxiNodesForMap
local GetVignettePosition = C_VignetteInfo.GetVignettePosition
local GetVignetteInfo = C_VignetteInfo.GetVignetteInfo
local IsInsideQuestBlob = C_Minimap and C_Minimap.IsInsideQuestBlob

function updateHeading()
    if HUD.heading and HUD.heading.text and player.angle then
        local heading = (360 - (player.angle * (180 / math.pi))) % 360
        if Options.HeadingDecimals >= 0 then
            local multiplier = 10^Options.HeadingDecimals
            heading = math.floor(heading * multiplier + 0.5) / multiplier
        else
            local multiplier = Options.HeadingDecimals * 5 * -1
            heading = math.floor((heading + multiplier/2) / multiplier) * multiplier
        end

        --Zee-ro fix
        if heading == 0 and Options.HeadingTrueNorth then
            heading = 360
        end

        HUD.heading.text:SetText(heading)
    end
end

-- Whether pointers and markers can be set up: turned on, and OnEnable has laid out the HUD (another
-- addon, a setting or a planned route may ask before that, or while the addon is turned off)
function hudReady()
    return Addon:IsEnabled() and HUD ~= nil and HUD.pointers ~= nil
end

function updateHUD(force)
    if not hudReady() then return end
    -- the looks' sample markers (Looks.lua): the compass is frozen at a fixed heading
    local facing = lookSamples and LOOK_SAMPLE_FACING or (readPlayerFacing() or 0)
    if force or facing ~= currentFacing then
        local coord = (facing < PI and 0.5 or 1) - (facing * ADJ_FACTOR)
        -- rotate the texture or letters (and their fade toward the edges)
        rotateCompassStrip(coord)
        currentFacing = facing
    end
    if lookSamples then
        drawLookSamples()
        return
    end
    updatePlayerCoords()
    updateHeading()
    followQuestPlace()
    setSupertrackerPointers()
    setGroupIcons()
    setAllMarkerSources()
    -- after all marker modules: texts only on the closest faced marker of all of them
    showFacedMarkerTexts()
    updateSpeech()
    updateGlow()
end

function onUpdate(_, elapsed)
    if player.inInstance then
        resetGlow()
        return
    end

    timer = timer + elapsed
    if timer < (1 / Options.Interval) then return end
    timer = 0
    groupThrottle = groupThrottle + 1
    tickMarkerSources()
    updateHUD(false)
end

-- TomTom's arrow target is set only when TomTom sets its arrow, and nothing gives it out later: so it is
-- remembered also while the addon or the TomTom pointer is off ({ uid, title }; nil = no target).
tomTomArrow = nil

-- The TomTom pointer onto the remembered target; without one, or with the pointer off, no pointer
local function showTomTomArrow()
    if not hudReady() or not TomTom then return end
    if tomTomArrow and TomTom.IsCrazyArrowEmpty and TomTom:IsCrazyArrowEmpty() then tomTomArrow = nil end
    if not tomTomArrow or not Options.Pointers[questPointerIdent .. tomTom].enabled then
        if supertrackTargets[tomTom] then supertrackTargets[tomTom].track = false end
        return
    end
    local uid, title = tomTomArrow.uid, tomTomArrow.title
    local questID = tomTom
    local questType = tomTom
    -- a quest ready to turn in: TomTom's quest objectives title it "Turn in: <quest>" (localized)
    local turnIn = TomTom.L and TomTom.L["Turn in: %s"]
    if type(turnIn) ~= "string" or not turnIn:find("%s", 1, true) then turnIn = "Turn in: %s" end
    -- the text around %s, matched literally (TomTom adds the route on a second line)
    local pattern = "^" .. turnIn:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%s", ".+")
    local completed = type(title) == "string" and title:match(pattern) ~= nil or false
    -- the arrow of TomTom's minimap theme, used with "Use TomTom's arrow" (worldmapTexture)
    setSupertrackTarget(questID, uid[2], uid[3], uid[1], questType, title, completed, nil, tomTomArrowIcon())
    supertrackTargets[tomTom].track = true
end

-- The key of the waypoint TomTom's arrow points at, whether the pointer is on or not (nil: none)
function tomTomArrowKey()
    if not tomTomArrow or not TomTom or TomTom.IsCrazyArrowEmpty and TomTom:IsCrazyArrowEmpty() then return nil end
    return TomTom:GetKey(tomTomArrow.uid)
end

-- TomTom says itself what its arrow points at now (its callback ArrowTargetChanged; uid nil: nothing).
-- Older versions don't have it: until it has come once, the hooks below have to do.
local arrowCallback = false
local function onArrowTargetChanged(_, uid)
    arrowCallback = true
    tomTomArrow = type(uid) == "table" and { uid = uid, title = uid.title } or nil
    showTomTomArrow()
end

local function tomtomSetCrazyArrow(_, uid, _, title)
    if type(uid) ~= "table" then return end
    if arrowCallback then
        -- the callback came during this call, but without the title; a target TomTom refused isn't the arrow's
        if not tomTomArrow or tomTomArrow.uid ~= uid or title == nil or title == tomTomArrow.title then return end
    elseif tomTomArrow and tomTomArrow.uid.corpse and uid ~= tomTomArrow.uid and tomTomArrowKey()
        and TomTom.profile and TomTom.profile.arrow and TomTom.profile.arrow.stickycorpse then
        return -- (TomTom's arrow stays on the corpse)
    end
    tomTomArrow = { uid = uid, title = title }
    showTomTomArrow()
end

-- The arrow's waypoint again: its route (Markers/Route.lua) is planned again that way (map change,
-- after a ride), and the pointer catches up with what changed while it was off.
function reapplyTomTomTarget()
    showTomTomArrow()
end

local function tomtomClearWaypoint(_, uid)
    if arrowCallback or type(uid) ~= "table" or not tomTomArrow then return end
    local removed = TomTom:GetKey(uid)
    if removed and removed == TomTom:GetKey(tomTomArrow.uid) then
        tomTomArrow = nil
        if supertrackTargets[tomTom] then supertrackTargets[tomTom].track = false end
    end
end

-- Hooks TomTom, once (also while the addon is turned off, see tomTomArrow). Shortest Path Forever's
-- stand-in for a missing TomTom has no GetKey or crazy arrow (hooking a missing function is an error):
-- its waypoint is shown as a marker only. Not HideWaypoint: it hides the map icons, not the arrow.
local tomTomListener = {}
local hookedTomTom
local function hookTomTom()
    if not TomTom or TomTom == hookedTomTom or not TomTom.GetKey then return end
    hookedTomTom = TomTom
    for method, handler in pairs({ SetCrazyArrow = tomtomSetCrazyArrow, ClearWaypoint = tomtomClearWaypoint }) do
        if TomTom[method] then hooksecurefunc(TomTom, method, handler) end
    end
    if TomTom.callbacks and type(TomTom.RegisterCallback) == "function" then
        pcall(TomTom.RegisterCallback, tomTomListener, "ArrowTargetChanged", onArrowTargetChanged)
    end
end

-- NPC windows open now (auction house, merchant, bank, mailbox, ...), by interaction type: the
-- macro conditions of the Visibility State can't tell, so Options.HideAtNPC needs these events.
-- The events don't always come in pairs (gossip turning into a merchant window, ...), so a missed
-- hide must never keep the compass hidden: any hide forgets every window, then only those the game
-- still reports as open are kept, and while any is kept it is checked again every second.
local openInteractions = {}
local seenInteractions = {}
local interactionTicker
local IsInteractingWithNpcOfType = C_PlayerInteractionManager and C_PlayerInteractionManager.IsInteractingWithNpcOfType

-- Drops windows the game no longer reports as open; without the API only the hide event counts.
local function pruneInteractions()
    if IsInteractingWithNpcOfType then
        for interactionType in pairs(openInteractions) do
            local ok, open = pcall(IsInteractingWithNpcOfType, interactionType)
            if not (ok and open) then
                openInteractions[interactionType] = nil
            end
        end
    end
    if not next(openInteractions) and interactionTicker then
        interactionTicker:Cancel()
        interactionTicker = nil
    end
    Addon:SetVisibility(shouldShowHUD())
end

local function onInteractionShow(_, interactionType)
    interactionType = interactionType or 0
    openInteractions[interactionType] = true
    seenInteractions[interactionType] = true
    if IsInteractingWithNpcOfType and not interactionTicker then
        interactionTicker = C_Timer.NewTicker(1, pruneInteractions)
    end
    Addon:SetVisibility(shouldShowHUD())
end

local function onInteractionHide()
    wipe(openInteractions)
    if IsInteractingWithNpcOfType then
        for interactionType in pairs(seenInteractions) do
            local ok, open = pcall(IsInteractingWithNpcOfType, interactionType)
            if ok and open then openInteractions[interactionType] = true end
        end
    end
    pruneInteractions()
end

-- The addon is turned off: nothing is watched any more
function forgetInteractions()
    wipe(openInteractions)
    if interactionTicker then
        interactionTicker:Cancel()
        interactionTicker = nil
    end
end

-- Effective HUD visibility: outside an instance and the Visibility macro condition says "show".
-- Both the zone handler and the attribute driver go through this, so neither overrides the other.
-- Before the driver has set the attribute (nil) the HUD counts as shown.
function shouldShowHUD()
    -- (the visibility driver, Edit Mode or a setting may ask while the addon is turned off)
    if not Addon:IsEnabled() then return false end
    -- always shown while the game's Edit Mode is open, so it can be found and moved (EditMode.lua)
    if editModeActive then return true end
    if Options.HideAtNPC and next(openInteractions) then return false end
    local state = HUD:GetAttribute("state-hudvisibility")
    return (state == nil or state == "show") and not player.inInstance
end

function createHUD()
    -- CompassHUD (the global) is the public interface (API.lua), the frame has a name of its own
    HUD = CreateFrame('Frame', "CompassHUDFrame", UIParent, "BackdropTemplate")
    HUD:SetPoint("CENTER")
    HUD:SetClampedToScreen(true)
    -- its position is ours to save: not in the game's own layout file, which is applied at login
    HUD:SetDontSavePosition(true)
    HUD:RegisterForDrag("LeftButton")

    HUD:SetScript("OnAttributeChanged", function(_, name)
        if name == "state-hudvisibility" then
            Addon:SetVisibility(shouldShowHUD())
        end
    end)
end

-- Title of the TomTom waypoint at the same place as a user map pin.
-- Some addons copy TomTom waypoints into a Blizzard user waypoint, which has no name.
-- This works for any addon that sets the TomTom waypoint (Questie, BtWQuests, ...).
tomTomTitleCache = {}
function getTomTomWaypointTitle(uiMapID, x, y)
    if not (TomTom and type(TomTom.waypoints) == "table" and uiMapID and x and y) then return end
    -- target lookups can still run several times a second: reuse the last result for the same pin for a moment
    local cache, now = tomTomTitleCache, GetTime()
    if cache.uiMapID == uiMapID and cache.x == x and cache.y == y and cache.expires and now < cache.expires then
        return cache.title
    end
    local bestTitle, bestDistance
    for _, mapWaypoints in pairs(TomTom.waypoints) do
        for _, uid in pairs(mapWaypoints) do
            local title = type(uid) == "table" and uid.title
            if title and title ~= "" and uid[1] and uid[2] and uid[3] then
                local distance = HBD:GetZoneDistance(uiMapID, x, y, uid[1], uid[2], uid[3])
                if distance and distance <= SAME_POINT_YARDS and (not bestDistance or distance < bestDistance) then
                    bestTitle, bestDistance = title, distance
                end
            end
        end
    end
    cache.uiMapID, cache.x, cache.y, cache.title, cache.expires = uiMapID, x, y, bestTitle, now + 1 -- reuse for one second
    return bestTitle
end

-- Name and position of an available quest ("!" quest offer pin).
-- GetTitleForQuestID is often empty for quests not in the quest log, so the
-- name comes from the world map pin, or from the data that the pin is built from.
questOfferCache = {}

-- The quest offer pin of 'questID' on the open world map: its name, position, map and icon.
-- The map's pins are read from its pin pools (WorldMapFrame:EnumerateAllPins no longer gives an
-- iterator on retail 12.x); every step is checked, and the whole lookup is protected, so a change
-- of the world map only means falling back to the other sources below.
local function findQuestOfferPin(questID)
    local pools = WorldMapFrame.pinPools
    if type(pools) ~= "table" then return end
    for _, pool in pairs(pools) do
        if type(pool) == "table" and type(pool.EnumerateActive) == "function" then
            local iterator, state, control = pool:EnumerateActive()
            if type(iterator) == "function" then
                for pin in iterator, state, control do
                    if type(pin) == "table" and pin.questID == questID and pin.questName and pin.GetPosition then
                        local x, y = pin:GetPosition()
                        if x and y then
                            local atlasName = type(pin.questIcon) == "string" and pin.questIcon or nil
                            return pin.questName, x, y, WorldMapFrame:GetMapID(), atlasName
                        end
                    end
                end
            end
        end
    end
end

function getQuestOfferInfo(questID, uiMapID)
    -- The pin on the open world map already holds the quest name and its position
    if WorldMapFrame:IsVisible() then
        local ok, name, x, y, mapID, atlasName = pcall(findQuestOfferPin, questID)
        if ok and name then
            return name, x, y, mapID, atlasName
        end
    end

    if not uiMapID then return end

    -- Quest givers
    if GetAvailableQuestLines then
        for _, info in ipairs(GetAvailableQuestLines(uiMapID) or {}) do
            if info.questID == questID and info.x and info.y then
                return info.questName, info.x, info.y, uiMapID
            end
        end
    end

    -- Bonus objectives and other task quests
    if GetWorldQuestsOnMap then
        for _, info in ipairs(GetWorldQuestsOnMap(uiMapID) or {}) do
            if info.questID == questID and info.x and info.y then
                local name = GetTaskQuestInfoByQuestID and GetTaskQuestInfoByQuestID(questID)
                return name, info.x, info.y, uiMapID
            end
        end
    end
end

-- The place of a super-tracked quest: map, x, y (0-1 on that map) and whether it is complete.
function lookupSuperTrackedQuest(questID)
    if isTask(questID) then
        local uiMapID = GetQuestZoneID(questID) or getMapId(questID)
        if uiMapID then
            local x, y = GetQuestLocation(questID, uiMapID)
            return uiMapID, x, y, false
        end
        return
    end
    return GetQuestPOIInfo(questID)
end

-- The quest place the pointer shows (as the game gave it, before setSupertrackTarget converts it).
questPlace = {}

function resolveSuperTrackedTarget(event)
    if not hudReady() then return end
    -- (the TomTom pointer follows TomTom's arrow on every update: setSupertrackerPointers)
    local questID = GetSuperTrackedQuestID()
    local completed = false
    if questID and questID > 0 then
        local uiMapID, x, y
        uiMapID, x, y, completed = lookupSuperTrackedQuest(questID)
        completed = completed or false
        if x and y and uiMapID then
            -- Inside the quest's area the game's navigation point slides along with the player, and
            -- the events are frequent there (QUEST_LOG_UPDATE, SUPER_TRACKING_PATH_UPDATED). The
            -- pointer must not follow any of it (also not the waypoint "Use map transitions" aims
            -- at), so inside the area it is left as it is, until the quest is complete (the turn-in)
            -- or the player has left the area.
            local target = supertrackTargets[questID]
            local inside = questPlace.questID == questID and questPlace.completed == completed
                and target and target.frame and IsInsideQuestBlob and IsInsideQuestBlob(questID)
            if not inside then
                questPlace.questID, questPlace.uiMapID, questPlace.x, questPlace.y = questID, uiMapID, x, y
                questPlace.completed = completed
                setSupertrackTarget(questID, x, y, uiMapID, 0, nil, completed)
            end
        end
    else
        local superTrackingType = gameSuperTrackingType()
        if superTrackingType == Enum.SuperTrackingType.UserWaypoint then
            local point = GetUserWaypoint()
            if point then
                -- a waypoint set by the supertrack keybinding for a minimap icon: its name and look
                local poiTracked = poiNodes.tracked
                local name
                if isTrackedWaypoint(point, poiTracked) then
                    name = poiTracked.name
                    setSupertrackTarget(mapPin, point.position.x, point.position.y, point.uiMapID, mapPin, name, completed, poiTracked.atlasName, poiTracked.texture, {
                        ["stRetexture"] = Options.POITrackSTRetexture,
                        ["worldmapTexture"] = Options.POITrackWorldmapTexture,
                        ["texCoords"] = poiTracked.texCoords,
                        ["color"] = poiTracked.color,
                        -- a square game icon: round with "Round icons" (applyPointerTexture)
                        ["squareIcon"] = not poiTracked.atlasName and isSquareIcon(poiTracked.texture, poiTracked.texCoords),
                    })
                else
                    name = getTomTomWaypointTitle(point.uiMapID, point.position.x, point.position.y)
                    setSupertrackTarget(mapPin, point.position.x, point.position.y, point.uiMapID, mapPin, name, completed)
                end
            end
        end
        local uiMapID = WorldMapFrame:IsVisible() and WorldMapFrame:GetMapID() or player.uiMapID
        if superTrackingType == Enum.SuperTrackingType.MapPin then
            local STtype, STtypeID = GetSuperTrackedMapPin()
            local poiInfo
            local title

            local moreArgs = {
                ["STtype"] = STtype,
                ["STtypeID"] = STtypeID
            }

            -- the pointer already shows this pin (from an earlier event)
            local samePin = supertrackTargets[selectedPin] and supertrackTargets[selectedPin].moreArgs and supertrackTargets[selectedPin].moreArgs.STtype == moreArgs.STtype and supertrackTargets[selectedPin].moreArgs.STtypeID == moreArgs.STtypeID

            -- try to get corrent uiMapID
            if samePin then
                uiMapID = supertrackTargets[selectedPin].uiMapID
            elseif STtype == 0 and STtypeID and (not uiMapID or not poiCache[STtypeID] or not poiCache[STtypeID][uiMapID]) then
                -- poiCache is keyed by areaPoiID: only area POIs (STtype 0) can be looked up there,
                -- quest offer (1) and taxi node (2) IDs would match unrelated area POIs
                -- any map that has it
                uiMapID = next(poiCache[STtypeID] or {}) or uiMapID
            end

            -- POI
            if (STtype == 0) and uiMapID then
                poiInfo = GetAreaPOIInfo(uiMapID, STtypeID)
            end

            -- Offer
            if STtype == 1 then
                -- A found offer does not move: reuse it until another pin is supertracked,
                -- instead of scanning all map pins again on every QUEST_LOG_UPDATE
                local cached = questOfferCache.questID == STtypeID and questOfferCache
                local name, x, y, mapID, atlasName
                if cached then
                    name, x, y, mapID, atlasName = cached.name, cached.x, cached.y, cached.mapID, cached.atlasName
                else
                    name, x, y, mapID, atlasName = getQuestOfferInfo(STtypeID, uiMapID)
                    if x and y and mapID then
                        questOfferCache = { questID = STtypeID, name = name, x = x, y = y, mapID = mapID, atlasName = atlasName }
                    end
                end
                title = name or GetTitleForQuestID(STtypeID)
                if x and y and mapID then
                    uiMapID = mapID
                    poiInfo = { name = title, position = CreateVector2D(x, y), atlasName = atlasName }
                end
            end

            -- Taxi
            if (STtype == 2) and uiMapID then
                local taxis = GetTaxiNodesForMap(uiMapID)
                if taxis then
                    for _,v in pairs(taxis) do
                        if v.nodeID == STtypeID then
                            poiInfo = v
                            break
                        end
                    end
                end
            end

            if poiInfo then
                setSupertrackTarget(selectedPin, poiInfo.position.x, poiInfo.position.y, uiMapID, selectedPin, poiInfo.name, completed, poiInfo.atlasName, nil, moreArgs)
            elseif WorldMapFrame:IsVisible() and event == "SUPER_TRACKING_CHANGED" and not samePin then
                -- No position from the game: approximate it with the cursor, but only right when the pin
                -- was clicked. Later events (QUEST_LOG_UPDATE, ...) keep that position instead of
                -- moving the target to wherever the cursor is then.
                local x, y = WorldMapFrame:GetNormalizedCursorPosition()
                if uiMapID and x and y then
                    setSupertrackTarget(selectedPin, x, y, uiMapID, selectedPin, title, completed, nil, nil, moreArgs)
                end
            end
        end
        if (superTrackingType == Enum.SuperTrackingType.Vignette) and uiMapID then
            local vignetteGUID = GetSuperTrackedVignette()
            if vignetteGUID then
                local vignettePosition = GetVignettePosition(vignetteGUID, uiMapID)
                local vignetteInfo = GetVignetteInfo(vignetteGUID)
                if vignettePosition and vignetteInfo then
                    local x, y = vignettePosition:GetXY()
                    if x and y then
                        setSupertrackTarget(selectedPin, x, y, uiMapID, selectedPin, vignetteInfo.name, false, vignetteInfo.atlasName, nil, vignetteInfo)
                    end
                end
            end
        end
    end
    setSupertrackerPointers()
end

-- Events that can fire many times in a row (QUEST_LOG_UPDATE comes in bursts). They are merged
-- into one target lookup shortly after the burst. Everything else, especially SUPER_TRACKING_CHANGED
-- (the map pin cursor fallback needs the moment of the click), is handled right away.
burst = {
    delay = 0.2,
    pending = false,
}
burst.events = {
    QUEST_LOG_UPDATE = true,
    QUEST_POI_UPDATE = true,
    SUPER_TRACKING_PATH_UPDATED = true,
}

-- A quest with several areas on the map: the game points to the one nearest the player and switches
-- to another as the player moves, often without an event this addon listens to (or before the new
-- place can be read). So about once a second the tracked quest's place is read again, and the
-- pointer is moved when it changed by more than `minYards` (switching to another area is a big
-- jump; small slides of the game's place are not worth a moving pointer). Not inside the quest's
-- area: there the place is kept (resolveSuperTrackedTarget).
questPlaceCheck = {
    interval = 1,
    nextCheck = 0,
    minYards = 30,
}

-- Whether the place (uiMapID, x, y) is more than minYards away from the place the pointer shows.
local function questPlaceMoved(uiMapID, x, y)
    if questPlace.uiMapID ~= uiMapID then return true end
    local ax, ay, aInstance = HBD:GetWorldCoordinatesFromZone(questPlace.x, questPlace.y, uiMapID)
    local bx, by, bInstance = HBD:GetWorldCoordinatesFromZone(x, y, uiMapID)
    if not (ax and bx) or aInstance ~= bInstance then
        -- no world coordinates for this map: compare on the map
        return math.abs(questPlace.x - x) >= 1e-3 or math.abs(questPlace.y - y) >= 1e-3
    end
    local distance = HBD:GetWorldDistance(aInstance, ax, ay, bx, by)
    return distance == nil or distance > questPlaceCheck.minYards
end

function followQuestPlace()
    local now = GetTime()
    if now < questPlaceCheck.nextCheck then return end
    questPlaceCheck.nextCheck = now + questPlaceCheck.interval

    local questID = GetSuperTrackedQuestID()
    if not (questID and questID > 0) then return end
    local uiMapID, x, y = lookupSuperTrackedQuest(questID)
    if not (uiMapID and x and y) then return end
    -- the same quest: follow only a real move, and not from inside its area. (Another quest: its
    -- place could not be read when it was tracked, so it is set now.)
    if questPlace.questID == questID then
        if IsInsideQuestBlob and IsInsideQuestBlob(questID) then return end
        if not questPlaceMoved(uiMapID, x, y) then return end
    end
    resolveSuperTrackedTarget("QUEST_PLACE_CHANGED")
end

function OnEvent(event, ...)
    if not burst.events[event] then
        resolveSuperTrackedTarget(event, ...)
        return
    end
    if burst.pending then return end
    burst.pending = true
    C_Timer.After(burst.delay, function()
        burst.pending = false
        resolveSuperTrackedTarget(event)
    end)
end

-- Re-applies all pointer fonts once. A pointer can be created before its font is usable: TomTom
-- restores a saved waypoint at login, possibly before the addon that registers the chosen font with
-- LibSharedMedia has done so (LSM:Fetch then returns the default font). Called when a font is
-- registered and after a loading screen; a burst of calls is merged into one refresh on the next frame.
fontRefreshPending = false
function schedulePointerFontRefresh()
    if fontRefreshPending then return end
    fontRefreshPending = true
    C_Timer.After(0, function()
        fontRefreshPending = false
        if not hudReady() then return end -- (OnEnable sets every font)
        for _, quest in pairs(supertrackTargets) do
            if quest.frame then
                updatePointerFrame(quest.frame)
            end
        end
        updateGroupTexts()
        restyleAllMarkerSources()
    end)
end

function onMediaRegistered(_, mediatype)
    if mediatype == "font" then
        schedulePointerFontRefresh()
    end
end

function OnGroup()
    local groupType = (IsInRaid() and "raid") or  (IsInGroup() and "party") or "none"
    if groupType ~= (player.groupType or "") then Addon:HideGroupIcons() end
    player.groupType = groupType
end

-- The HUD is hidden in instances where the game gives no player facing (dungeons, raids): the
-- compass cannot turn there. Other instances, e.g. housing neighborhoods, keep it if the facing
-- is available. player.inInstance means "hidden because of the instance".
-- Returns whether the player is in an instance at all.
function updateInstanceState()
    local inInstance = IsInInstance()
    player.inInstance = (inInstance and not readPlayerFacing()) and true or false
    Addon:SetVisibility(shouldShowHUD())
    return inInstance
end

function OnZoneChange(event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        schedulePointerFontRefresh()
        -- a window can't stay open across a loading screen; don't wait for a hide event that never came
        wipe(openInteractions)
    end
    cachePOIs()
    if updateInstanceState() and player.inInstance then
        -- the facing may only be given a moment after the loading screen: look once more
        C_Timer.After(2, updateInstanceState)
    end
    OnGroup(event, ...)
    OnEvent(event, ...)
end

function Addon:HideGroupIcons()
    for _,v in pairs(groupPointsTable) do
        if v.frame then v.frame:Hide() end
        v.active = false
    end
end

function Addon:SetVisibility(visible)
    if visible then
        HUD:Show()
        HUD:SetScript('OnUpdate', onUpdate)
    else
        HUD:Hide()
        HUD:SetScript('OnUpdate',nil)
    end
end

-- What the game blocks in combat is done once the fight is over
local afterCombat = CreateFrame("Frame")
afterCombat:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    updateVisibilityDriver()
    updateQuestieAreas() -- (Glow.lua)
end)

function waitForCombatEnd()
    afterCombat:RegisterEvent("PLAYER_REGEN_ENABLED")
end

-- The game's visibility driver gets the Visibility condition (none while the addon is off), only when it
-- changed.
local driverCondition

function updateVisibilityDriver()
    local condition = Addon:IsEnabled() and Options.Visibility or nil
    if condition == driverCondition then return end
    if InCombatLockdown() then
        waitForCombatEnd()
        return
    end
    if driverCondition then UnregisterAttributeDriver(HUD, "state-hudvisibility") end
    if condition then RegisterAttributeDriver(HUD, "state-hudvisibility", condition) end
    driverCondition = condition
end

-- Saves where the HUD is now, only after the player moved it. Never at login or when settings are
-- applied: the game keeps the HUD inside the screen and reports that place, and until other addons
-- have set the UI scale the screen can be smaller, so a good position would be overwritten.
-- GetLeft/GetBottom are nil while the frame has no resolved position yet; saving nil would bring back
-- the default (-1: never placed). A HUD at the left or bottom edge can report a tiny negative value
-- (float noise), which would also count as "never placed".
function saveHUDPosition()
    local left, bottom = HUD:GetLeft(), HUD:GetBottom()
    if not (left and bottom) then return end
    Options.PositionX = math.max(left, 0)
    Options.PositionY = math.max(bottom, 0)
end

-- Width and height of the compass by the settings, border included. (The HUD frame may still have
-- another size: at login, turned off, or right after a change of the profile.)
function compassSize()
    return Options.Degrees / 720 * defaultTextureWidth * Options.HorizontalScale + Options.BorderThickness * 2,
        defaultTextureHeight * Options.VerticalScale + Options.BorderThickness * 2
end

function Addon:ResetPosition(resetX, resetY)
    local width, height = compassSize()
    -- (never placed: it has no saved position to keep the other half of)
    if Options.PositionX < 0 then resetX, resetY = true, true end
    if resetX then
        Options.PositionX = math.max((UIParent:GetWidth() / Options.Scale - width) / 2, 0)
    end
    if resetY then
        Options.PositionY = math.max((UIParent:GetHeight() - height - 64) / Options.Scale, 0)
    end
    HUD:ClearAllPoints()
    HUD:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", Options.PositionX, Options.PositionY)
end

-- One-time profile updates. Called for every profile that becomes active (login, switch, copy, reset).
function migrateProfile()
    if Options.SizeVersion < 1 then
        -- markers used to be sized by the compass height; keep their size now that it is separate
        Options.IconScale = Options.VerticalScale
        Options.SizeVersion = 1
    end
    -- the "only ready to turn in" quest filter became Filter tab -> Quests -> Progress. Only a true
    -- value was ever saved (false was the default, which AceDB does not store).
    local filter = Options.POITrackFilter
    if filter and filter[poiTypeEnum.QUEST .. "_complete"] ~= nil then
        if filter[poiTypeEnum.QUEST .. "_complete"] == true then
            Options.POITrackQuestWhich = "complete"
        end
        filter[poiTypeEnum.QUEST .. "_complete"] = nil
    end
    -- "Use map transitions" became Supertracker -> Navigation -> "Targets in another zone"
    -- (OtherZonePointer). Only false was ever saved (true was the default). UseRoutes was a toggle
    -- of FarstriderLib test builds.
    if Options.UseCurrentMap ~= nil then
        if Options.UseCurrentMap == false then
            Options.OtherZonePointer = "TARGET"
        end
        Options.UseCurrentMap = nil
    end
    Options.UseRoutes = nil
    dropCompassPicture() -- (Looks.lua)
end

-- Size by pixels: the scales follow from the wanted HUD size (border included), so everything
-- else keeps working with HorizontalScale/VerticalScale, and switching back to scales keeps the size.
local function applyPixelSize()
    local border = Options.BorderThickness * 2
    local innerWidth = math.max(Options.Width - border, 1)
    local innerHeight = math.max(Options.Height - border, 1)
    Options.HorizontalScale = innerWidth * 720 / (Options.Degrees * defaultTextureWidth)
    Options.VerticalScale = innerHeight / defaultTextureHeight
end

-- A kind of target that was off when its target was set has no pointer (Supertracker.lua): once it is
-- turned on, the target is looked up again now, not only when the game or TomTom next says something.
local function setMissingPointers()
    local target = activeGameTarget and supertrackTargets[activeGameTarget]
    if target and not target.frame and target.category
        and Options.Pointers[pointerTypeOfCategory(target.category)].enabled then
        resolveSuperTrackedTarget("OPTIONS")
    end
    local arrow = supertrackTargets[tomTom]
    local shown = arrow and arrow.track and arrow.frame and true or false
    -- (turned off: its waypoint is an ordinary marker again, Markers/TomTom.lua)
    if tomTomArrow and shown ~= Options.Pointers[questPointerIdent .. tomTom].enabled then reapplyTomTomTarget() end
end

-- The width and scale the HUD was last given; nil at login and after a change of the profile. (Not asked
-- from the frame: at login the game can already have given it a size from its own layout file.)
local placedWidth, placedScale

-- The compass's size, scale and position by the settings. Changes the saved position only when the size
-- or scale was changed since the last time.
local function placeHUD()
    if Options.SizeMode == "PIXELS" and Options.Width > 0 and Options.Height > 0 then
        applyPixelSize()
    end
    local width, height = compassSize()
    HUD:ClearAllPoints()
    if Options.PositionX < 0 then
        -- never placed: at the top centre (as ResetPosition), and nothing is saved until the player moves it
        HUD:SetPoint("TOP", UIParent, "TOP", 0, height - (height + 64) / Options.Scale)
    else
        -- a resize keeps the centre in place; at login, and of a new profile, the position is taken as saved
        if placedWidth and (placedWidth ~= width or placedScale ~= Options.Scale) then
            local center = (Options.PositionX + placedWidth / 2) * placedScale / Options.Scale
            -- (below 0 would count as never placed)
            Options.PositionX = math.max(center - width / 2, 0)
            Options.PositionY = Options.PositionY * placedScale / Options.Scale
        end
        HUD:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", Options.PositionX, Options.PositionY)
    end
    placedWidth, placedScale = width, Options.Scale

    HUD:SetSize(width, height)
    HUD:SetScale(Options.Scale)
end

function Addon:UpdateHUDSettings()
    -- Turned off: OnEnable applies the settings when it is turned on again. Only size and position follow
    -- each change also now, or a later one ("Reset position") would start from an old size.
    if not Addon:IsEnabled() then
        placeHUD()
        return
    end
    placeHUD()
    textureWidth = defaultTextureWidth * Options.HorizontalScale
    textureHeight = defaultTextureHeight * Options.VerticalScale
    iconSize = defaultTextureHeight * Options.IconScale
    local width, height = compassSize()
    adjCoord = Options.Degrees / 1440

    HUD:EnableMouse(not Options.Lock)
    HUD:SetMovable(not Options.Lock)
	if Options.Lock then
		HUD:SetScript('OnDragStart', nil)
		HUD:SetScript('OnDragStop', nil)
		HUD:StopMovingOrSizing()
	else
		HUD:SetScript('OnDragStart', function()
            HUD:StartMoving()
        end)
		HUD:SetScript('OnDragStop', function ()
            HUD:StopMovingOrSizing()
            saveHUDPosition()
        end)
	end

	HUD:SetFrameStrata(Options.Strata)
	HUD:SetFrameLevel(Options.Level)
    HUD:SetAlpha(Options.Transparency)

    -- the frame: backdrop, or rounded corners (Rounded.lua)
    setFrameBackdrop(HUD, {
        background = Options.Background, backgroundColor = Options.BackgroundColor,
        border = Options.Border, borderColor = Options.BorderColor,
        thickness = Options.BorderThickness, radius = Options.CornerRadius,
    })
    -- fade toward the edges: the background and border (Compass.lua); the shadow around it
    fadeHUDFrame()
    updateShadow()
    HUD.afterRoundedLayout = function()
        fadeHUDFrame()
        updateShadow()
        refreshGlow()
    end

    updateCompassHUD()

    HUD.compassCustom:SetSize(width, height)
    for _, quest in pairs(supertrackTargets) do
        if quest.frame then
            updatePointerFrame(quest.frame)
        end
    end
    updateHUD(true)
    refreshGlow()
    updateQuestieAreas()
    updatePointerTextures()
    setMissingPointers()
    updateGroupTexts()
    restyleAllMarkerSources()
    updateVisibilityDriver()
    -- the driver only reports a change; HideAtNPC (or a new profile) may change visibility by itself
    if Addon:IsEnabled() then
        Addon:SetVisibility(shouldShowHUD())
    end
end

function Addon:RefreshConfig()
    Options = self.db.profile
    placedWidth, placedScale = nil, nil
    migrateProfile()
    -- a look being tried belonged to the previous profile (Looks.lua), as did a color being picked
    -- or a question waiting for its answer (OptionsControls.lua)
    dropLookTry()
    cancelOptionDialogs()
    self:UpdateDataBroker()
    -- setGroupIcons stops early when the new profile hides party/raid markers, so hide the
    -- current ones here; it shows them again on its next pass if they are enabled
    self:HideGroupIcons()
    self:ApplyEnabled()
    self:UpdateHUDSettings()
    stopFindingOption() -- (OptionsWindow.lua)
    refreshOptionsWindow()
end

function Addon:OnEnable()
    Addon:InitializeDataBroker()
    player.name = UnitName("player")
    player.realm = GetRealmName()

    self:UpdateHUDSettings()
    -- also needed after a runtime re-enable: the visibility driver only fires on a change,
    -- and OnDisable hid the HUD
    self:SetVisibility(shouldShowHUD())

    registerEditMode()
    checkLookSettings() -- (Debug) settings not sorted as look or not look (Looks.lua)
    checkOptionsLayout() -- (Debug) settings without a place in the options (OptionsLayout.lua)
    self:RegisterEvent("PLAYER_ENTERING_WORLD", OnZoneChange)
    self:RegisterEvent("PLAYER_MAP_CHANGED", OnZoneChange)
    self:RegisterEvent("ZONE_CHANGED_NEW_AREA", OnZoneChange)
    self:RegisterEvent("GROUP_ROSTER_UPDATE", OnGroup)
    self:RegisterEvent("ZONE_CHANGED", OnEvent)
    self:RegisterEvent("QUEST_ACCEPTED", OnEvent)
    self:RegisterEvent("QUEST_LOG_UPDATE", OnEvent)
    self:RegisterEvent("QUEST_POI_UPDATE", OnEvent)
    self:RegisterEvent("QUEST_TURNED_IN", OnEvent)
    self:RegisterEvent("USER_WAYPOINT_UPDATED", OnEvent)
    self:RegisterEvent("WAYPOINT_UPDATE", OnEvent)
    self:RegisterEvent("SUPER_TRACKING_CHANGED", OnEvent)
    self:RegisterEvent("SUPER_TRACKING_PATH_UPDATED", OnEvent)
    -- NPC windows for "Hide while an NPC window is open" (checked: not every client may have them)
    if not (C_EventUtils and C_EventUtils.IsEventValid)
        or C_EventUtils.IsEventValid("PLAYER_INTERACTION_MANAGER_FRAME_SHOW") then
        self:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", onInteractionShow)
        self:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", onInteractionHide)
    end

    -- (a stand-in for TomTom may only come at login; what the arrow pointed at before this)
    hookTomTom()
    reapplyTomTomTarget()

    LSM.RegisterCallback(self, "LibSharedMedia_Registered", onMediaRegistered)
    self:RegisterProfileCallbacks()
end

-- AceEvent and AceHook drop their own registrations on disable; this cleans up what the addon owns.
function Addon:OnDisable()
    -- stop the visibility driver first, or its next change would show the HUD again
    updateVisibilityDriver()
    -- hiding the HUD also stops the OnUpdate scripts of all marker frames (they are its children)
    self:SetVisibility(false)
    leaveEditMode() -- (EditMode.lua)
    forgetInteractions()
    -- the looks' preview background and sample markers (Looks.lua)
    dropLookPreview()
    -- planned routes, and answers still to come (Markers/Route.lua)
    resetRoute("game")
    resetRoute("tomtom")
    activeGameTarget, gameTargetPointerType = nil, nil
    if supertrackTargets[tomTom] then supertrackTargets[tomTom].track = false end
    -- hand the SuperTracker icon back to the game (and WaypointUI's to WaypointUI)
    updateSuperTrackedTexture(nil)
    resetGlow()
    -- and the quest areas back to Questie (Glow.lua)
    updateQuestieAreas()
end

function Addon:OnInitialize()
    addToLSM() -- (also while turned off: the options list them)
    Addon:ConstructDefaultsAndOptions()
    Options = self.db.profile
    migrateProfile()
    createHUD()
    hookTomTom()
    listenToWaypointUI() -- (Markers/WaypointUI.lua)
    if not Options.Enabled then
        self:SetEnabledState(false) -- (AceAddon then doesn't call OnEnable at login)
        -- what is needed to turn it on again: the minimap button and a change of the profile
        self:InitializeDataBroker()
        self:RegisterProfileCallbacks()
    end
end

function Addon:RegisterProfileCallbacks()
    self.db.RegisterCallback(self, "OnProfileChanged", "RefreshConfig")
    self.db.RegisterCallback(self, "OnProfileCopied", "RefreshConfig")
    self.db.RegisterCallback(self, "OnProfileReset", "RefreshConfig")
end

-- Turns the addon on or off as the profile says (Overview's switch, or another profile)
function Addon:ApplyEnabled()
    if Options.Enabled == self:IsEnabled() then return end
    if Options.Enabled then
        self:Enable()
        -- the zone, group and tracked target may have changed meanwhile, and no event tells
        OnZoneChange("PLAYER_ENTERING_WORLD")
    else
        self:Disable()
    end
end
