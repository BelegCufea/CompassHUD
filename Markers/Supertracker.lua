-- The supertracker pointer: the one target the game tracks (quest, map pin, POI/vignette pin, user
-- waypoint) plus the TomTom arrow target. Not a marker module (Markers/Common.lua): one target at a
-- time, fed by events (setSupertrackTarget), with its own look per pointer type (Options.Pointers).
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, next, type, tostring, pcall = pairs, next, type, tostring, pcall
local math, table = math, table

local HBD               = LibStub("HereBeDragons-2.0")
local GetTitleForQuestID = C_QuestLog.GetTitleForQuestID
local IsTaskQuestActive = C_TaskQuest.IsActive
local GetBestMapForUnit = C_Map.GetBestMapForUnit
local GetSuperTrackedQuestID = C_SuperTrack.GetSuperTrackedQuestID
local GetSuperTrackedVignette = C_SuperTrack.GetSuperTrackedVignette
local ClearAllSuperTracked = C_SuperTrack.ClearAllSuperTracked
local GetHighestPrioritySuperTrackingType = C_SuperTrack.GetHighestPrioritySuperTrackingType
local GetNextWaypointForMapTracker = C_SuperTrack.GetNextWaypointForMap
local GetSuperTrackedMapPin = C_SuperTrack.GetSuperTrackedMapPin
local IsSuperTrackingUserWaypoint = C_SuperTrack.IsSuperTrackingUserWaypoint

-- The kind of target the game super-tracks (Enum.SuperTrackingType). The game's highest priority
-- type is not enough: while the player is dead it is the corpse, but a map pin, vignette or user
-- waypoint tracked before (or set then) stays tracked and is found by its own getter.
function gameSuperTrackingType()
    local stType = GetHighestPrioritySuperTrackingType()
    local types = Enum.SuperTrackingType
    if stType == types.Quest or stType == types.UserWaypoint or stType == types.MapPin or stType == types.Vignette then
        return stType
    end
    if GetSuperTrackedMapPin() then
        return types.MapPin
    elseif GetSuperTrackedVignette() then
        return types.Vignette
    elseif IsSuperTrackingUserWaypoint and IsSuperTrackingUserWaypoint() then
        return types.UserWaypoint
    end
    return stType
end

-- Stacks a pointer's texts: after its settings, its name or its note (frame.ownNote) changed.
function layoutPointerTexts(questPointer)
    local options = Options.Pointers[questPointer.pointerType]
    local target = supertrackTargets[questPointer.questID]
    local above = questPointer.position > 0
    local names = longNames(above)
    if target then
        setTextLines(questPointer.QuestText, names == "ONE" and target.text and oneLineName(target.text) or target.shownTitle or "")
    end
    -- the name wraps in the width set for all, else Polestar's pointer as Polestar's own arrow
    local width, lines
    if names == "WRAP" and (Options.PointerTitleMaxWidth or 0) == 0
        and questPointer.pointerType == questPointerIdent .. polestar then
        width, lines = polestarTitleLimits()
    end
    setTitleWidth(questPointer.QuestText, above, width, lines)
    -- a note in the arrival time's place has the same limits; the arrival time itself has none
    setTextLines(questPointer.TimeText, questPointer.ownNote or questPointer.TimeText:GetText() or "")
    if questPointer.ownNote then
        setTitleWidth(questPointer.TimeText, above, width, lines)
    else
        setTitleWidth(questPointer.TimeText, above, 0)
    end
    stackTexts(questPointer, questPointer.QuestText, above, POINTER_TEXT_GAPS,
        options.showDistance, options.showTTA, options.showQuest,
        options.distanceOffset, options.ttaOffset, options.questOffset)
    showTextLines(questPointer.TimeText, options.showTTA)
    showTextLines(questPointer.QuestText, options.showQuest)
end

function updatePointerFrame(questPointer)
    local scale = Options.Scale * Options.IconScale
    local options = Options.Pointers[questPointer.pointerType]
    local pointer = supertrackTargets[questPointer.questID]
    local completed = pointer.completed
    questPointer.position = options.pointerOffset * textureHeight * -1
    local size = iconSize * (completed and options.textureAltScale or options.textureScale) * (questPointer.scaleMultiplier or 1.5)
    questPointer:SetSize(size, size)

    setPointerFont(questPointer.DistanceText, scale, options.distanceCustomFont, options.distanceFont, options.distanceFontSize, options.distanceFontFlags, options.distanceFontColor)
    setPointerFont(questPointer.TimeText, scale, options.ttaCustomFont, options.ttaFont, options.ttaFontSize, options.ttaFontFlags, options.ttaFontColor)
    setPointerFont(questPointer.QuestText, scale, options.questCustomFont, options.questFont, options.questFontSize, options.questFontFlags, options.questFontColor)
    layoutPointerTexts(questPointer)

    local cropX, cropY = pointer.crop / iconSize, pointer.crop / iconSize
    -- an icon that is a part of a texture sheet (applyPointerTexture) keeps its part, unflipped
    local iconCoords = pointer.iconTexCoords
    if iconCoords then
        questPointer.texture:SetTexCoord(iconCoords[1], iconCoords[2], iconCoords[3], iconCoords[4])
    else
        questPointer.texture:SetTexCoord(cropX, 1 - cropX, cropY, 1 - cropY)
    end
    -- flipped: the texture points down (the sign of the turn at the compass edge)
    questPointer.flipped = false
    if pointer.pinIcon then
        -- a texture that points down by itself (Shortest Path's pin): with "Point toward the
        -- compass" it is flipped below the compass, so it points up at it
        local above = questPointer.position > 0
        local flip = options.pointToCompass and not above
        if flip then
            questPointer.texture:SetTexCoord(cropX, 1 - cropX, 1 - cropY, cropY)
        end
        questPointer.flipped = not flip
    end
    if questPointer.position > 0 then
        if not pointer.pinIcon then questPointer.flipped = true end
        if not iconCoords and not pointer.pinIcon and (pointer.rotateIcon or (completed and (options.textureAltRotate == 1)) or (not completed and (options.textureRotate == 1))) then
            questPointer.texture:SetTexCoord(cropX, 1 - cropX, 1 - cropY, cropY)
        end
    end

    questPointer.DistanceText:SetShown(options.showDistance)
    -- lets questPointerSetTexts skip the speed/arrival work for a hidden time text. The distance is
    -- always computed for quest pointers (minDistance: arrival at a supertracked vignette).
    questPointer.timeHidden = not options.showTTA

    -- "you're there" effect: new size and color, or switched to another effect / off
    styleHereEffect(questPointer)
    showHereEffect(questPointer)

    if pointer.circle then
        questPointer.texture:AddMaskTexture(questPointer.mask)
        questPointer.mask:Show()
        questPointer.border:Show()
    else
        questPointer.texture:RemoveMaskTexture(questPointer.mask)
        questPointer.mask:Hide()
        questPointer.border:Hide()
    end
end

-- Frames of quest pointers whose quest is no longer tracked (see setSupertrackerPointers), for reuse:
-- WoW never frees frames.
pointerFramePool = {}

function createPointerFrame(questID, questType)
    local pointerType = getPointerType(questID, questType)
    if not Options.Pointers[pointerType] then
        return
    end
    if not Options.Pointers[pointerType].enabled then return end
    local questPointer = table.remove(pointerFramePool)
    if questPointer then
        -- a reused frame: everything else is set by setSupertrackTarget/updatePointerFrame
        HUD.pointers[questID] = questPointer
        questPointer.questID = questID
        questPointer.pointerType = pointerType
        questPointer:SetSize(iconSize, iconSize)
        questPointer:ClearAllPoints()
        questPointer:SetPoint("CENTER")
        questPointer:Hide()
        setPointerAtlas(questPointer.texture, Options.Pointers[pointerType].atlasID, pointerType)
        questPointer.arrowTexture:Hide()
        -- no arrival time (or "Arrived") left from the frame's last target: a new one at the next text update
        questPointer.TimeText:SetText("")
        questPointer.elapsed = 1
        questPointer.ownNote, questPointer.laidNote = nil, nil
        questPointer.ttaHistory = nil
        questPointer.here = nil
        showHereEffect(questPointer)
        updatePointerFrame(questPointer)
        return questPointer
    end
    questPointer = CreateFrame("FRAME", nil, HUD)
    HUD.pointers[questID] = questPointer
	questPointer.questID = questID
    questPointer.pointerType = pointerType
	questPointer:SetSize(iconSize, iconSize)
	questPointer:SetPoint("CENTER");
	questPointer:Hide()

    questPointer.texture = questPointer:CreateTexture(nil, "ARTWORK")
    questPointer.texture:SetAllPoints(questPointer)
    setPointerAtlas(questPointer.texture, Options.Pointers[pointerType].atlasID, pointerType)
    questPointer.mask = questPointer:CreateMaskTexture()
    questPointer.mask:SetTexture("Interface/Masks/CircleMaskScalable", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    questPointer.mask:SetAllPoints(questPointer.texture)
    questPointer.mask:Hide()
    questPointer.border = questPointer:CreateTexture(nil, "OVERLAY", nil, 1)
    questPointer.border:SetAtlas("ui-frame-genericplayerchoice-portrait-border")
    questPointer.border:SetAllPoints(questPointer.texture)
    questPointer.border:Hide()

    questPointer.arrowTexture = questPointer:CreateTexture(nil, "BACKGROUND")
    questPointer.arrowTexture:SetAllPoints(questPointer)
	questPointer.arrowTexture:SetAtlas(Options.StayAtlasID)
    questPointer.arrowTexture:Hide()

    questPointer.DistanceText = questPointer:CreateFontString(nil, "BACKGROUND", "GameFontNormal")
    questPointer.DistanceText:SetJustifyV("TOP")
    questPointer.DistanceText:SetSize(0, 16)
    questPointer.DistanceText:SetParent(questPointer)

    questPointer.TimeText = questPointer:CreateFontString(nil, "BACKGROUND", "GameFontNormal")
    questPointer.TimeText:SetJustifyV("TOP")
    questPointer.TimeText:SetSize(0, 16)
    questPointer.TimeText:SetParent(questPointer)

    questPointer.QuestText = questPointer:CreateFontString(nil, "BACKGROUND", "GameFontNormal")
    questPointer.QuestText:SetJustifyV("TOP")
    questPointer.QuestText:SetSize(0, 16)
    questPointer.QuestText:SetParent(questPointer)

    updatePointerFrame(questPointer)

    questPointer.elapsed = 0
    questPointer:SetScript("OnUpdate", questPointerSetTexts)
	return questPointer
end

-- Two targets closer than this are the same place (e.g. an addon's TomTom waypoint and its map pin copy)
SAME_POINT_YARDS = 10
-- The game's super-tracked target while its pointer is enabled and on the player's continent, else nil.
-- Set by setSupertrackerPointers on every update; other marker types use it to avoid a second marker there.
shownGameTarget = nil
-- The pointer type (key in Options.Pointers) of what the game tracks, nil while it tracks nothing
gameTargetPointerType = nil
-- Its key in supertrackTargets (a quest ID, mapPin or selectedPin), nil without one
activeGameTarget = nil

-- Other addons' vetoes on the game's target's pointer (CompassHUD.SetPointerVeto, API.lua):
-- owner -> { fn = function(superTrackingType, id, pinType) }, a true result hides that pointer.
-- An error counts as no veto and is reported once per owner.
pointerVetoes = {}

-- Whether any owner's veto hides the pointer of the game's target of 'stType' (Enum.SuperTrackingType)
-- with 'id' (questID, map pin ID, vignette GUID; nil for the user waypoint). Runs every update: no tables.
local function pointerVetoed(stType, id, pinType)
    for owner, veto in pairs(pointerVetoes) do
        local ok, hide = pcall(veto.fn, stType, id, pinType)
        if not ok then
            if not veto.reported then
                veto.reported = true
                Addon.DEBUG:Info("Pointer veto of " .. tostring(owner) .. " failed (counts as no veto, not reported again): " .. tostring(hide))
            end
        elseif hide then
            return true
        end
    end
    return false
end

local GetCorpseMapPosition = C_DeathInfo and C_DeathInfo.GetCorpseMapPosition
local GetMapInfo = C_Map.GetMapInfo
local GetTime = GetTime
local UnitIsGhost = UnitIsGhost

local CORPSE_MAX_PARENTS = 6
local CORPSE_RETRY_SECONDS = 1
local corpseLastTry = 0

-- The corpse's place: uiMapID, x, y on the player's map or the first map above it that has one
-- (the corpse can lie in the zone next door). Nil without a corpse to find.
local function corpsePlace()
    local uiMapID = player.uiMapID or GetBestMapForUnit("player")
    local depth = 0
    while uiMapID and uiMapID > 0 and depth < CORPSE_MAX_PARENTS do
        local position = GetCorpseMapPosition(uiMapID)
        if position then
            local x, y = position:GetXY()
            if x and y and (x ~= 0 or y ~= 0) then
                return uiMapID, x, y
            end
        end
        local info = GetMapInfo(uiMapID)
        uiMapID = info and info.parentMapID
        depth = depth + 1
    end
end

-- The corpse pointer: while the player is a ghost, the way to the corpse, shown like the game's
-- own tracked target (held at the edge of the compass when it is out of sight). The place is
-- kept (world coordinates) until the player is alive again; looked up again once a second while
-- it is missing (the game has it a moment after the death, or only on some maps).
function updateCorpseTarget()
    local target = supertrackTargets[corpse]
    if not GetCorpseMapPosition or not UnitIsGhost("player") then
        if target then target.track = false end
        return
    end
    if target and target.track and target.frame then return end
    local now = GetTime()
    if now - corpseLastTry < CORPSE_RETRY_SECONDS then return end
    corpseLastTry = now
    if not Options.Pointers[questPointerIdent .. corpse].enabled then return end
    local uiMapID, x, y = corpsePlace()
    if not uiMapID then return end
    setSupertrackTarget(corpse, x, y, uiMapID, corpse, CORPSE or "Corpse", false, nil, nil, { exactPlace = true })
    supertrackTargets[corpse].track = true
end

-- "You're there" (Options.HereShow): a target counts as reached within Options.HereYards, or for
-- the tracked quest while inside its area (as for the glow). Then the arrival time says so
-- (Common.lua), the optional effect shows (Options.HereEffect), and right at the target the
-- pointer stops jumping around the compass: its direction is kept from the moment of arrival.
-- Arriving counts at once; leaving only after being away for HERE_LEAVE_DELAY seconds in a row,
-- so walking along the edge of an area or the distance limit does not switch it on and off.
local IsInsideQuestBlob = C_Minimap and C_Minimap.IsInsideQuestBlob
local HERE_LEAVE_DELAY = 0.5    -- seconds away before "there" ends
local HERE_AREA_INTERVAL = 0.2  -- seconds between the quest area checks
local RING_TEXTURE = HERE_RING_TEXTURE
local CHECK_TEXTURE = [[Interface\RaidFrame\ReadyCheck-Ready]]

-- "near" within the distance, "area" inside the tracked quest's area, else nil.
local function hereState(questID, quest)
    if not Options.HereShow or player.inInstance or not player.x then return end
    -- Polestar's arrow says it has arrived (its own radius, a spawn area)
    if quest.polestarArrived then return "near" end
    -- a quest: to its place (the game's distance would be to the edge of its area, so "near" would
    -- show before the player is in the area)
    local frame = quest.frame
    local distance = questID > 0 and HBD:GetWorldDistance(frame.instance, player.x, player.y, frame.x, frame.y)
        or pointerDistance(frame)
    if distance and distance <= Options.HereYards then return "near" end
    if questID > 0 and IsInsideQuestBlob then
        local now = GetTime()
        if not quest.areaCheck or now >= quest.areaCheck then
            quest.areaCheck = now + HERE_AREA_INTERVAL
            quest.inArea = IsInsideQuestBlob(questID) or false
        end
        if quest.inArea then return "area" end
    end
end

local function createHereEffect(frame)
    local ring = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
    ring:SetTexture(RING_TEXTURE)
    ring:SetPoint("CENTER")
    ring:Hide()
    local pulse = ring:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local scale = pulse:CreateAnimation("Scale")
    scale:SetScaleFrom(0.85, 0.85)
    scale:SetScaleTo(1.15, 1.15)
    scale:SetDuration(0.8)
    scale:SetSmoothing("IN_OUT")
    local alpha = pulse:CreateAnimation("Alpha")
    alpha:SetFromAlpha(1)
    alpha:SetToAlpha(0.4)
    alpha:SetDuration(0.8)
    alpha:SetSmoothing("IN_OUT")
    frame.hereRing, frame.herePulse = ring, pulse

    local check = frame:CreateTexture(nil, "OVERLAY", nil, 2)
    check:SetTexture(CHECK_TEXTURE)
    check:Hide()
    frame.hereCheck = check
end

-- Size and color of the effect, after the pointer's size or the settings changed (updatePointerFrame).
function styleHereEffect(frame)
    if not frame.hereRing then return end
    local width, height = frame:GetSize()
    local size = math.max(width, height)
    frame.hereRing:SetSize(size * 1.5, size * 1.5)
    local c = Options.HereEffectColor
    frame.hereRing:SetVertexColor(c.r, c.g, c.b, c.a)
    local checkSize = size * 0.5
    frame.hereCheck:SetSize(checkSize, checkSize)
    frame.hereCheck:ClearAllPoints()
    frame.hereCheck:SetPoint("CENTER", frame, "BOTTOMRIGHT", -checkSize * 0.3, checkSize * 0.3)
end

function showHereEffect(frame)
    local kind = frame.here and Options.HereEffect or "NONE"
    if kind ~= "NONE" and not frame.hereRing then
        createHereEffect(frame)
        styleHereEffect(frame)
    end
    if not frame.hereRing then return end
    local ring = kind == "RING"
    frame.hereRing:SetShown(ring)
    if ring and not frame.herePulse:IsPlaying() then
        frame.herePulse:Play()
    elseif not ring then
        frame.herePulse:Stop()
    end
    frame.hereCheck:SetShown(kind == "CHECK")
end

-- The "there" state from this update's check, with the delay before leaving.
local function updateHere(quest, here)
    if here or not quest.here or not Options.HereShow then
        quest.hereLeaveAt = nil
        return here
    end
    local now = GetTime()
    if not quest.hereLeaveAt then
        quest.hereLeaveAt = now + HERE_LEAVE_DELAY
    end
    if now < quest.hereLeaveAt then return quest.here end
    quest.hereLeaveAt = nil
end

local function setHere(quest, here)
    if quest.here == here then return end
    local frame = quest.frame
    if here == "near" then
        quest.hereBearing = HBD:GetWorldVector(quest.instance, player.x, player.y, quest.x, quest.y)
    else
        quest.hereBearing = nil
    end
    local was = quest.here
    quest.here = here
    if frame then
        frame.here = here
        if was and not here then
            -- on the way again: the arrival time starts afresh at the next text update
            frame.ttaHistory, frame.ttaLastDistance = nil, nil
            frame.elapsed = 1
        end
        showHereEffect(frame)
    end
end

-- A pointer frame given back to the pool or to another target: not "there" any more.
local function clearHere(frame)
    frame.here = nil
    showHereEffect(frame)
end

function setSupertrackerPointers()
    updateCorpseTarget()
    updateShortestPathTarget()
    updatePolestarTarget()
    checkRouteProgress()
    local vignetteGUID = GetSuperTrackedVignette()
    local supertrackingType = gameSuperTrackingType()
    local isTrackingUserWaypoint = (supertrackingType == Enum.SuperTrackingType.UserWaypoint)
    local trackingTypes = {[Enum.SuperTrackingType.MapPin] = true, [Enum.SuperTrackingType.Vignette] = true}
    local isTrackingPOI = trackingTypes[supertrackingType]
    local trackedQuest = GetSuperTrackedQuestID()
    local _, _, playerInstance = HBD:GetPlayerWorldPosition()
    if trackedQuest and isTask(trackedQuest) and not IsTaskQuestActive(trackedQuest) then
        trackedQuest = 0
    end

    -- Another addon hides the pointer of a game target (e.g. a pin it set itself): that pointer is
    -- shown as if the target were not tracked. Asked once per tracked target.
    local questVetoed, waypointVetoed, poiVetoed = false, false, false
    if next(pointerVetoes) ~= nil then
        local types = Enum.SuperTrackingType
        if trackedQuest and trackedQuest > 0 then
            questVetoed = pointerVetoed(types.Quest, trackedQuest)
        end
        if isTrackingUserWaypoint then
            waypointVetoed = pointerVetoed(types.UserWaypoint)
        end
        if supertrackingType == types.Vignette then
            poiVetoed = pointerVetoed(types.Vignette, vignetteGUID)
        elseif supertrackingType == types.MapPin then
            local pinType, pinID = GetSuperTrackedMapPin()
            poiVetoed = pointerVetoed(types.MapPin, pinID, pinType)
        end
    end

    -- the game's own super-tracked target (TomTom is not one of them)
    local activeID = (trackedQuest and trackedQuest > 0 and trackedQuest)
        or (isTrackingUserWaypoint and mapPin)
        or (isTrackingPOI and selectedPin)
        or nil

    -- A TomTom waypoint at the game's target (addons often set both) is shown once, as the game's
    -- pointer, if that one is enabled. Checked on every update, so the TomTom pointer is back as
    -- soon as the game tracks something else.
    -- (a vetoed pointer is not shown: nothing is hidden or read out in its favour)
    local shownID = activeID
    if (questVetoed and activeID == trackedQuest) or (waypointVetoed and activeID == mapPin)
        or (poiVetoed and activeID == selectedPin) then
        shownID = nil
    end
    local target = shownID and supertrackTargets[shownID]
    shownGameTarget = target and target.x and target.y and target.frame and target.instance == playerInstance
        and Options.Pointers[target.frame.pointerType].enabled and target or nil
    -- (for the options' "Edit current target": also while that pointer type is off or vetoed)
    -- (a type that is off has no frame: from the target's category)
    activeGameTarget = activeID
    local tracked = activeID and supertrackTargets[activeID]
    local trackedType = tracked and (tracked.frame and tracked.frame.pointerType
        or tracked.category and pointerTypeOfCategory(tracked.category)) or nil
    if trackedType ~= gameTargetPointerType then
        gameTargetPointerType = trackedType
        refreshOptionsWindow()
    end

    local hideTomTom = false
    local tt = supertrackTargets[tomTom]
    -- The TomTom pointer follows TomTom's arrow: gone when the arrow has no waypoint any more
    -- (cleared or removed in any way, not all of which go through the hooked functions), hidden
    -- while TomTom hides its arrow (e.g. the waypoint is on another continent). With TomTom's
    -- arrow turned off in its settings, only the first applies.
    if tt and TomTom then
        if TomTom.IsCrazyArrowEmpty and TomTom:IsCrazyArrowEmpty() then
            tt.track = false
        end
        local arrowOn = TomTom.profile and TomTom.profile.arrow and TomTom.profile.arrow.enable
        -- (TomTom hides it for a waypoint on another continent: just where a route leads the way)
        tt.arrowHidden = arrowOn and TomTomCrazyArrow and not TomTomCrazyArrow:IsShown() and not routeActive("tomtom") or false
    end
    -- "Use TomTom's arrow": follow a change of TomTom's minimap theme (it sends no message for it)
    if tt and tt.frame and Options.Pointers[tt.frame.pointerType].worldmapTexture then
        local icon = tomTomArrowIcon()
        if icon ~= tt.texture then
            tt.texture = icon
            applyPointerTexture(tt)
            updatePointerFrame(tt.frame)
        end
    end
    -- compared where the two targets really are: with routes both pointers may aim at the same
    -- flight master on the way to different places
    if Options.HideTomTomAtTarget and tt and tt.track and tt.destX and target and target.destX
        and target.instance == tt.instance and target.destInstance == tt.destInstance
        and target.frame and Options.Pointers[target.frame.pointerType].enabled then
        local distance = HBD:GetWorldDistance(target.destInstance, tt.destX, tt.destY, target.destX, target.destY)
        hideTomTom = distance ~= nil and distance <= SAME_POINT_YARDS
    end

	for questID, quest in pairs(supertrackTargets) do
        -- A quest that is no longer the tracked one is dropped (it was tracked once and stayed for the
        -- session); its frame is reused. Tracking it again creates a new entry on the next event.
        if questID > 0 and questID ~= trackedQuest then
            supertrackTargets[questID] = nil
            if quest.frame then
                local frame = quest.frame
                frame:Hide()
                frame.minDistance = nil
                frame.ttaLastDistance = nil
                clearHere(frame)
                -- owned by no target now: its text update hides it (questPointerSetTexts)
                frame.questID = nil
                HUD.pointers[questID] = nil
                table.insert(pointerFramePool, frame)
            end
            quest = nil
        end
        -- (nil when dropped above)
        if quest then
        local questHide = ((questID == tomTom) and (hideTomTom or quest.arrowHidden))
            -- (Polestar's arrow shows nothing now: on a flight, in an instance, another continent)
            or ((questID == polestar) and quest.polestarHidden)
        if quest.moreArgs and quest.moreArgs.vignetteGUID and quest.moreArgs.vignetteGUID == vignetteGUID and quest.frame and quest.frame.minDistance and quest.frame.minDistance < 10 then
            questHide = true
            ClearAllSuperTracked()
        end
		if not questHide and ((not Options.HideFar or (quest.instance == playerInstance)) and ((questID == trackedQuest and not questVetoed) or (questID == mapPin and isTrackingUserWaypoint and not waypointVetoed) or (questID == selectedPin and isTrackingPOI and not poiVetoed) or ((questID == tomTom or questID == corpse or questID == shortestPath or questID == polestar) and quest.track))) then
            if quest.frame then setHere(quest, updateHere(quest, hereState(questID, quest))) end
            -- right at the target the direction to it swings around: keep the one from the arrival
            -- (not while leaving: then the pointer shows the way back again)
            local near = quest.here == "near" and quest.hereBearing ~= nil and not quest.hereLeaveAt
			local angle
            if near then
                angle = bearingAngle(quest.hereBearing)
            elseif questID == shortestPath then
                angle = shortestPathAngle(quest) -- eased (Markers/ShortestPath.lua)
            elseif questID == polestar then
                angle = polestarAngle() -- where Polestar's arrow points, eased (Markers/Polestar.lua)
            else
                angle = getPlayerFacingAngle(questID)
            end
			if quest.frame and angle then
                if Options.Pointers[quest.frame.pointerType].enabled then
                    local visible = math.rad(Options.Degrees)/2
                    local arrowShow = false
                    local pointerRotate = 0
                    if angle < visible and angle > -visible then
                        quest.frame:SetPoint("CENTER", HUD, "CENTER", texturePosition() * angle, quest.frame.position)
                        quest.frame:SetAlpha(edgeFade("EdgeFadePointers", angle))
                        quest.frame:Show()
                    elseif Options.PointerStay then
                        local side = math.abs(angle)/angle
                        local option = Options.Pointers[quest.frame.pointerType]
                        -- "a or b and not c" parsed as "a or (b and not c)": compute the flag once instead
                        local rotates = quest.rotateIcon or (quest.completed and option.textureAltRotate == 1) or (not quest.completed and option.textureRotate == 1)
                        if rotates and not quest.overrideRotation then
                            pointerRotate = (PI/2 * side * ((quest.frame.flipped and 1) or -1))
                        elseif Options.StayArrow then
                            local width, height = quest.frame.texture:GetSize()
                            local offsetX = side * (width * 0.75 + 3)
                            quest.frame.arrowTexture:ClearAllPoints()
                            quest.frame.arrowTexture:SetPoint("CENTER", quest.frame, "CENTER", offsetX, 0)
                            quest.frame.arrowTexture:SetSize(width, height)
                            quest.frame.arrowTexture:SetScale(0.75)
                            quest.frame.arrowTexture:SetRotation(PI/2 * side * -1)
                            arrowShow = true
                        end
                        quest.frame:SetPoint("CENTER", HUD, "CENTER", texturePosition() * side * visible, quest.frame.position)
                        quest.frame:SetAlpha(edgeFadeHeld("EdgeFadePointers"))
                        quest.frame:Show()
                    else
                        quest.frame:Hide()
                    end
                    quest.frame.arrowTexture:SetShown(arrowShow)
                    quest.frame.texture:SetRotation(pointerRotate)
                    -- Polestar's own arrow painted on the pointer, or a leg's glyph at a stop
                    if questID == polestar then polestarLook(quest, pointerRotate, angle) end
                else
                    quest.frame:Hide()
                end
            elseif quest.frame then
                -- no position or heading right now: hide instead of leaving the pointer frozen
                quest.frame:Hide()
            end
        else
            setHere(quest, nil)
            if quest.frame then
			    quest.frame:Hide()
            end
		end
        end -- not dropped
	end

    -- (a vetoed pointer re-textures nothing either: the game's diamond and WaypointUI's icon keep
    -- their own look, e.g. the one another addon gave its own pin)
    updateSuperTrackedTexture(shownID)
end

-- Sets a quest pointer's texture from its target data and pointer type settings:
-- the world map texture/atlas if enabled (per type, or per target via moreArgs), else the type's atlas.
-- Shared by setSupertrackTarget and updatePointerTextures so a settings change gives the same result as an event.
function applyPointerTexture(entry)
    local frame = entry.frame
    local options = Options.Pointers[frame.pointerType]
    local moreArgs = entry.moreArgs
    entry.overrideRotation = false
    entry.rotateIcon = false
    entry.pinIcon = false
    entry.iconTexCoords = nil
    entry.circle = entry.category == Enum.QuestClassification.WorldQuest
    frame.scaleMultiplier = 1.5
    local color = nil
    if entry.texture and (options.worldmapTexture or (moreArgs and moreArgs.worldmapTexture)) then
        frame.texture:SetTexture(entry.texture)
        frame.scaleMultiplier = 1
        -- a part of a texture sheet and its tint (e.g. a HandyNotes icon tracked with the keybinding);
        -- the coordinates are applied by updatePointerFrame
        entry.iconTexCoords = moreArgs and moreArgs.texCoords
        color = moreArgs and moreArgs.color
        -- the keybind's waypoint with a square game icon: round with a ring, like a world quest's
        -- reward (Tracking → Shared settings → Supertrack keybind → Round icons)
        if moreArgs and moreArgs.squareIcon and Options.POITrackWaypointRoundIcons then
            entry.circle = true
        end
        if frame.pointerType == questPointerIdent .. tomTom then
            -- TomTom's minimap arrow: turns like the rotating pointer textures (at the strip and,
            -- with "Pointers stay on the compass", sideways toward the target)
            entry.rotateIcon = true
        else
            entry.overrideRotation = true
        end
    elseif entry.atlasName and (options.worldmapTexture or (moreArgs and moreArgs.worldmapTexture)) then
        frame.texture:SetAtlas(entry.atlasName)
        entry.overrideRotation = true
        frame.scaleMultiplier = 1
    else
        -- (a texture file whose addon is not loaded: the type's default, usablePointerAtlas)
        local atlasID = usablePointerAtlas(entry.completed and options.atlasAltID or options.atlasID, frame.pointerType)
        setPointerAtlas(frame.texture, atlasID)
        entry.circle = false
        -- a texture that points down by itself (Shortest Path's pin, pointerTextures.pointsDown):
        -- flipped by "Point toward the compass", turned at the edge with "Edge rotation"
        -- (updatePointerFrame, setSupertrackerPointers); drawn at its own size
        local info = getPointerTextureByAtlasID(atlasID)
        entry.pinIcon = info and info.pointsDown or false
        frame.scaleMultiplier = info and info.scaleMultiplier or 1.5
    end
    frame.texture:SetVertexColor(color and color.r or 1, color and color.g or 1, color and color.b or 1, color and color.a or 1)
end

function updatePointerTextures()
    for _, v in pairs(supertrackTargets) do
        -- no frame: the pointer category is disabled
        if v.frame and Options.Pointers[v.frame.pointerType] then
            applyPointerTexture(v)
            updatePointerFrame(v.frame)
        end
    end
end

function setSupertrackTarget(questID, x, y, uiMapID, questType, title, completed, atlasName, texture, moreArgs)
    if type(supertrackTargets[questID]) ~= "table" then
        supertrackTargets[questID] = {}
    end
    title = title or GetTitleForQuestID(questID) or ""
    -- what the pointer aims at on the way to the target (a route's step, the game's exit, the stop
    -- of Polestar's leg: moreArgs.step)
    local step = moreArgs and moreArgs.step
    local HBDuiMapID = uiMapID

    -- The game leads to a target on another map through a waypoint (an exit, a portal) and measures
    -- its own distance to that waypoint. The pointer aims there too with "Use map transitions",
    -- else at the target itself: then the game's distance does not fit the pointer.
    local playerUiMapId = GetBestMapForUnit("player")
    local gameRoutesElsewhere = false
    -- where the target really is (the pointer may aim at a step on the way): "Hide TomTom at the target"
    local destX, destY, destInstance = HBD:GetWorldCoordinatesFromZone(x, y, uiMapID)
    -- The route provider's route (Markers/Route.lua): the game's target and TomTom's arrow have one
    -- each, also for a target in the player's zone (a flight can be quicker there too)
    local routed = false
    -- (none for the corpse, Shortest Path's step and Polestar's target: the place itself)
    local routeName = (questID == tomTom and "tomtom")
        or (questID ~= corpse and questID ~= shortestPath and questID ~= polestar and "game") or nil
    if routeName and playerUiMapId and not (moreArgs and moreArgs.exactPlace) then
        local rx, ry, rMap, stepText
        -- (the title finds Shortest Path's journey to the same quest: Route.lua)
        rx, ry, rMap, stepText = routeStep(routeName, uiMapID, x, y, playerUiMapId, title)
        if stepText or rx then
            routed = true
            if rx and ry and rMap then
                x, y, HBDuiMapID = rx, ry, rMap
                -- the game measures to its own target or waypoint, not to the step's start:
                -- the distance (and arrival time, "you're there") is measured to where the pointer aims
                gameRoutesElsewhere = true
            end
            step = stepText
        end
    end
    if routeName and not routed then clearRouteStep(routeName) end
    -- the provider has been planning for a while (Shortest Path can take many seconds): say so
    -- instead of the game's exit hint below
    local planning = routeName and not routed and routePlanningText(routeName)
    if planning then
        step = planning
    end
    -- The game's next waypoint is on the way to the game's own target: not for TomTom's arrow, which
    -- aims at its waypoint itself (or follows its route)
    if not routed and questID ~= tomTom and questID ~= shortestPath and questID ~= polestar and playerUiMapId and uiMapID ~= playerUiMapId then
        local mx, my, waypointDescription = GetNextWaypointForMapTracker(playerUiMapId)
        if Options.OtherZonePointer ~= "TARGET" and not (moreArgs and moreArgs.exactPlace) then
            -- the game's next exit or portal (also where a route is wanted but there is none)
            if mx and my then
                x, y, HBDuiMapID = mx, my, playerUiMapId
            end
            if waypointDescription and not planning then
                step = waypointDescription
            end
        else
            gameRoutesElsewhere = mx ~= nil and my ~= nil
        end
    end
    -- the step on a line of its own on the compass, in brackets where the name is read out (Speech.lua)
    -- (moreArgs.shownTitle: the name with line breaks of its own, Polestar's quest and objective)
    local shownTitle = moreArgs and moreArgs.shownTitle or title
    if step and step ~= "" then
        shownTitle = shownTitle:match("%S") and (shownTitle .. "\n" .. step) or step
        title = title .. " (" .. step .. ")"
    end

    local lx, ly, instance = HBD:GetWorldCoordinatesFromZone(x, y, HBDuiMapID)
    local old = supertrackTargets[questID]
    -- A target that moved to another place (a new map pin, a quest step elsewhere): "there" ends at
    -- once instead of after the leave delay, so "Arrived" does not stay up for the new place.
    if old.here and old.x and not (lx and old.instance == instance
            and HBD:GetWorldDistance(instance, old.x, old.y, lx, ly) <= SAME_POINT_YARDS) then
        old.hereLeaveAt = nil
        setHere(old, nil)
    end
    supertrackTargets[questID].x = lx
    supertrackTargets[questID].y = ly
    supertrackTargets[questID].destX = destX
    supertrackTargets[questID].destY = destY
    supertrackTargets[questID].destInstance = destInstance
    supertrackTargets[questID].uiMapID = uiMapID
    supertrackTargets[questID].instance = instance
    supertrackTargets[questID].text = title
    supertrackTargets[questID].shownTitle = shownTitle -- the same with a line per part (layoutPointerTexts)
    supertrackTargets[questID].completed = completed
    supertrackTargets[questID].atlasName = atlasName
    supertrackTargets[questID].texture = texture
    supertrackTargets[questID].moreArgs = moreArgs
    supertrackTargets[questID].overrideRotation = false
    supertrackTargets[questID].crop = 0
    supertrackTargets[questID].category = getPointerCategory(questID, questType)
    supertrackTargets[questID].circle = false


    if supertrackTargets[questID].category == Enum.QuestClassification.WorldQuest then
        supertrackTargets[questID].texture = getWQicon(questID)
        supertrackTargets[questID].circle = true
    end

    if not supertrackTargets[questID].frame then
        supertrackTargets[questID].frame = createPointerFrame(questID, questType)
    else
        -- The frame is reused for this quest ID: re-check its pointer type, which can change once
        -- classification or frequency data has loaded (it may have started as "Unknown pointer")
        local pointerType = getPointerType(questID, questType)
        if Options.Pointers[pointerType] then
            supertrackTargets[questID].frame.pointerType = pointerType
        end
    end
    -- Disabled pointer categories get no frame. The target data above is kept, and the frame
    -- is created by the next update after the category is enabled again.
    if not supertrackTargets[questID].frame then return end
    supertrackTargets[questID].frame.scaleMultiplier = 1.5
    supertrackTargets[questID].frame.minDistance = nil
    supertrackTargets[questID].frame.ttaLastDistance = nil -- new target: no "moving away" from the old one
    supertrackTargets[questID].frame.type = "Quest"
    supertrackTargets[questID].frame.instance = supertrackTargets[questID].instance
    supertrackTargets[questID].frame.x = supertrackTargets[questID].x
    supertrackTargets[questID].frame.y = supertrackTargets[questID].y
    supertrackTargets[questID].frame.gameRoutesElsewhere = gameRoutesElsewhere
    applyPointerTexture(supertrackTargets[questID])
    updatePointerFrame(supertrackTargets[questID].frame)
end
