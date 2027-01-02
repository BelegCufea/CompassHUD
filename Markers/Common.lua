-- Shared by all marker types: distance/arrival texts, pointer types, fonts, text layout, SuperTracker retexture.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, ipairs, tonumber = pairs, ipairs, tonumber
local math, string, table, wipe = math, string, table, wipe

local LSM               = LibStub("LibSharedMedia-3.0")
local HBD               = LibStub("HereBeDragons-2.0")
local GetLogIndexForQuestID = C_QuestLog.GetLogIndexForQuestID
local GetQuestInfo = C_QuestLog.GetInfo
local GetQuestRewardCurrencyInfo = C_QuestLog.GetQuestRewardCurrencyInfo
local RequestPreloadRewardData = C_TaskQuest.RequestPreloadRewardData
local GetQuestClassification = C_QuestInfoSystem.GetQuestClassification
local IsSuperTrackingAnything = C_SuperTrack.IsSuperTrackingAnything
local GetGlidingInfo = C_PlayerInfo.GetGlidingInfo
local GetNavigationDistance = C_Navigation.GetDistance

-- The game's own distance to its supertracked target (the number of its in-world arrow, height
-- included) for the pointer that shows that target, else nil (measured from the coordinates).
-- Not used when the game leads to a waypoint on the way that the pointer does not aim at.
-- C_Navigation.GetTargetState is no guide: it can be Invalid while the distance is right (e.g.
-- with WaypointUI replacing the game's arrow), so only a distance of 0 counts as none.
-- For a quest with an area the game measures to the edge of the area (how far until you are
-- there, in the direction of the quest's place the pointer shows). Inside the area its point
-- slides along with the player, so there the distance is to the quest's place.
local IsInsideQuestBlob = C_Minimap and C_Minimap.IsInsideQuestBlob
local AREA_CHECK_INTERVAL = 0.2 -- seconds; the texts are updated every frame

local function questInArea(frame)
    if not IsInsideQuestBlob then return false end
    local now = GetTime()
    if frame.areaQuestID ~= frame.questID or not frame.areaCheckAt or now >= frame.areaCheckAt then
        frame.areaQuestID = frame.questID
        frame.areaCheckAt = now + AREA_CHECK_INTERVAL
        frame.inArea = IsInsideQuestBlob(frame.questID) or false
    end
    return frame.inArea
end

local function gameDistance(frame)
    if not (shownGameTarget and shownGameTarget.frame == frame) or frame.gameRoutesElsewhere then return end
    if frame.questID and frame.questID > 0 and questInArea(frame) then return end
    local distance = GetNavigationDistance()
    if not distance or issecretvalue(distance) or distance <= 0 then return end
    return distance
end

-- The distance from the player to a supertracker pointer's target (also used for "you're there").
-- frame.pathRest: the yards after the target to where the pointer really leads (Shortest Path's
-- walk: the pointer aims at the next bend, the distance is along the whole path).
-- frame.ownDistance: a distance given with the target (Polestar's, along its walking path).
function pointerDistance(frame)
    if frame.ownDistance then return frame.ownDistance end
    local distance = gameDistance(frame) or HBD:GetWorldDistance(frame.instance, player.x, player.y, frame.x, frame.y)
    if distance and frame.pathRest then distance = distance + frame.pathRest end
    return distance
end

-- The arrival time's place while the target is reached (frame.here, set by Supertracker.lua)
local hereTextKeys = { near = "HereText", area = "HereAreaText" }

local function formatSeconds(seconds)
    return string.format("%d:%02.f", math.floor(seconds / 60), math.floor(seconds % 60))
end

local function formatTime(distance, speed)
    if not (distance and speed and speed > 0) then return "***" end
    return formatSeconds(math.abs(distance / speed))
end

-- The arrival time; frame.totalTime: the seconds to the end of a trip with more legs (Polestar's
-- trip time), shown after it.
local function setTimeText(frame, text)
    if frame.totalTime then
        text = text .. " (total " .. formatSeconds(frame.totalTime) .. ")"
    end
    frame.TimeText:SetText(text)
end

-- legacy arrival time (Options.StraightArrivalTime): as if going straight at the target
function setTime(frame, distance, speed)
    setTimeText(frame, formatTime(distance, speed))
end

-- Arrival time that counts in detours. Over the last DIRECT_WINDOW seconds, directness =
-- distance closed / distance moved (1 = straight at the target); the time is the distance divided
-- by speed * directness. While standing still the last moving speed is used.
-- So that the time doesn't stay far too long for the whole window (above all after a switch to
-- another target):
--   - a distance that changed by more than the player can have moved (the game still gave the old
--     target's distance, a quest area's edge, another path) starts the history again;
--   - once back on the way, the directness is measured from the farthest point in the window:
--     running the wrong way before turning round no longer counts.
local DIRECT_WINDOW = 45     -- seconds of path looked back over
local DIRECT_MIN_MOVED = 20  -- yards moved in the window before the directness is measured
local DIRECT_MIN = 0.3       -- lowest directness (moving away would make it 0 or less)
local DIRECT_JUMP = 20       -- yards the distance may change beyond twice the way moved

local function updateDirectTime(frame, speed)
    local now = GetTime()
    local history = frame.ttaHistory
    if not history then
        history = {}
        frame.ttaHistory = history
        frame.ttaMoved, frame.ttaDirectness, frame.ttaMovingSpeed = 0, nil, nil
    end
    local last = history[#history]
    local step, stepSpeed = 0, nil
    if last then
        if speed then
            step = speed * (now - last.time)
        elseif player.x and frame.ttaX then
            -- speed hidden by the game: how far the player moved on the map
            step = HBD:GetWorldDistance(player.instance, frame.ttaX, frame.ttaY, player.x, player.y) or 0
            stepSpeed = now > last.time and step / (now - last.time) or nil
        end
        frame.ttaMoved = frame.ttaMoved + step
        if math.abs(frame.distance - last.distance) > 2 * step + DIRECT_JUMP then
            wipe(history)
        end
    end
    frame.ttaX, frame.ttaY = player.x, player.y
    history[#history + 1] = { time = now, distance = frame.distance, moved = frame.ttaMoved }
    while history[2] and history[2].time <= now - DIRECT_WINDOW do
        table.remove(history, 1)
    end
    local from = history[1]
    for i = 2, #history do
        local point = history[i]
        if point.distance >= from.distance and frame.ttaMoved - point.moved >= DIRECT_MIN_MOVED then
            from = point
        end
    end
    local moved = frame.ttaMoved - from.moved
    if moved >= DIRECT_MIN_MOVED then
        local directness = (from.distance - frame.distance) / moved
        frame.ttaDirectness = math.min(math.max(directness, DIRECT_MIN), 1)
    end
    if speed and speed > 0.5 then
        frame.ttaMovingSpeed = speed
    elseif stepSpeed and stepSpeed > 0.5 then
        -- measured on the map: evened out over the last few seconds
        frame.ttaMovingSpeed = ((frame.ttaMovingSpeed or stepSpeed) + stepSpeed) / 2
    end
    local movingSpeed = frame.ttaMovingSpeed
    setTimeText(frame, formatTime(frame.distance, movingSpeed and movingSpeed * (frame.ttaDirectness or 1)))
end

-- The texts of a pointer or marker frame (its OnUpdate). It never shows the frame: that is decided
-- by setSupertrackerPointers / drawMarkerNodes alone (a frame dropped, pooled or vetoed in the
-- same OnUpdate pass would otherwise be shown again, frozen at its last place). It only hides a
-- frame with no distance; the next HUD update shows it again.
function questPointerSetTexts(frame, dt)
    -- a pointer frame no longer its target's (pooled): it has nothing to show
    if frame.pointerType then
        local id = frame.questID
        local owner = id and supertrackTargets[id]
        if not (owner and owner.frame == frame) then
            frame:Hide()
            return
        end
    end
    if player.inInstance then return end
    frame.elapsed = frame.elapsed + dt
    if frame.distanceHidden and frame.timeHidden then return end
    frame.distance = pointerDistance(frame)
    if not frame.distance then
        frame:Hide()
        return
    end
    if not frame.minDistance or frame.minDistance > frame.distance then
        frame.minDistance = frame.distance
    end
    local distance = frame.distance * (Options.UseMeters and 0.9144 or 1)
    if Options.RoundDistance then
        -- BreakUpLargeNumbers shows a decimal below 1000 for non-integer values
        distance = math.floor(distance + 0.5)
    end
    -- inside a quest's area the distance is to its place in the middle (gameDistance): a sign says so
    local glyph = frame.questID and frame.questID > 0 and questInArea(frame)
        and areaDistanceGlyphText(Options.AreaDistanceGlyph, frame.DistanceText:GetTextColor())
    -- frame.floorTexture: up or down to the target's floor (Polestar's chevron, 32 px), in the text's color
    if frame.floorTexture then
        local r, g, b = frame.DistanceText:GetTextColor()
        glyph = string.format("|T%s:0:0:0:0:32:32:0:32:0:32:%d:%d:%d|t", frame.floorTexture,
            math.floor((r or 1) * 255 + 0.5), math.floor((g or 1) * 255 + 0.5), math.floor((b or 1) * 255 + 0.5))
    end
    if glyph and glyph ~= "" then
        frame.DistanceText:SetText(glyph .. " " .. BreakUpLargeNumbers(distance))
    else
        frame.DistanceText:SetText(BreakUpLargeNumbers(distance))
    end
    if frame.timeHidden then return end
    -- frame.ownNote: a line given with the target (Polestar's escort or gathering area) in the
    -- arrival time's place
    -- (it can have more lines: the texts are stacked again when it comes, changes or goes)
    if frame.ownNote then
        if frame.laidNote ~= frame.ownNote then
            frame.laidNote = frame.ownNote
            layoutPointerTexts(frame) -- (sets the note)
        end
        return
    elseif frame.laidNote then
        frame.laidNote = nil
        frame.TimeText:SetText("")
        frame.elapsed = 1 -- the arrival time at once
        layoutPointerTexts(frame)
    end
    if frame.here then
        frame.TimeText:SetText(Options[hereTextKeys[frame.here]])
        return
    end
    if frame.elapsed >= 1 then
        frame.elapsed = 0
        local lastDistance = frame.ttaLastDistance
        frame.ttaLastDistance = frame.distance
        -- GetUnitSpeed returns 0 (truthy) when standing still, so "player or vehicle" never reached the vehicle
        local speed = GetUnitSpeed(UnitInVehicle("player") and "vehicle" or "player")
        -- GetUnitSpeed does not report skyriding speed; the gliding info does
        local isGliding, _, forwardSpeed = GetGlidingInfo()
        if isGliding and forwardSpeed and not issecretvalue(forwardSpeed) and forwardSpeed > 0 then
            speed = forwardSpeed
        end
        if not Options.StraightArrivalTime then
            -- a new target (lastDistance reset) starts a new history
            if not lastDistance then frame.ttaHistory = nil end
            updateDirectTime(frame, (speed and not issecretvalue(speed)) and (tonumber(speed) or 0) or nil)
            return
        end
        frame.ttaHistory = nil -- switching back to the detour time starts fresh
        -- Moving away from the target (distance grew since the last check): no arrival time,
        -- shown like standing still instead of a time that is never reached
        if lastDistance and frame.distance > lastDistance + 0.5 then
            setTime(frame, frame.distance, 0)
            return
        end

        -- NEW: Detect if speed is a secret value using 12.0 API
        if not speed or issecretvalue(speed) then
            -- Fallback: calculate speed from distance change (original delta method)
            -- each delayed check keeps its own start distance (a shared frame field could be
            -- overwritten by the next check before this one runs)
            local startDistance = frame.distance
            C_Timer.After(1, function()
                local currentDistance = pointerDistance(frame)
                local deltaSpeed = 0
                if currentDistance then
                    -- approach speed: positive when getting closer, else no arrival time
                    deltaSpeed = math.max(startDistance - currentDistance, 0)
                end
                setTime(frame, currentDistance, deltaSpeed)
            end)
        else
            -- Safe: speed is a normal number (or can be converted)
            local safeSpeed = tonumber(speed) or 0
            setTime(frame, frame.distance, safeSpeed)
        end
    end
end

function getPointerCategory(questID, questType)
    local category = questType or questUnknown
    if questType < 0 then
        return questPointers[category] and category or questUnknown
    end
    category = GetQuestClassification(questID) or questUnknown
    if category == Enum.QuestClassification.Recurring then
        local questIndex = GetLogIndexForQuestID(questID)
        if not questIndex then return questUnknown end
        local questInfo = GetQuestInfo(questIndex)
        category = (questInfo and questInfo.frequency and questInfo.frequency + 100) or category
        -- (repeatable without a fixed time: no pointer type of its own, shown as a quest)
        if not questPointers[category] then category = Enum.QuestClassification.Normal end
    end
    return category
end

function pointerTypeOfCategory(category)
    return questPointerIdent .. (questPointers[category] and category or questUnknown)
end

function getPointerType(questID, questType)
    return pointerTypeOfCategory(getPointerCategory(questID, questType))
end

function isTask(questID)
    local classification = GetQuestClassification(questID)
    return
        (classification == Enum.QuestClassification.BonusObjective)
        or (classification == Enum.QuestClassification.WorldQuest)
end

function getWQicon(questID)
    local icon
    RequestPreloadRewardData(questID)
    local reward = GetQuestRewardCurrencyInfo(questID, 1, false)
    local _, itemTexture = GetQuestLogRewardInfo(1, questID)
    local gold = GetQuestLogRewardMoney(questID)
    if gold > 0 then
        icon = [[Interface\Icons\INV_Misc_Coin_02]]
    else
        icon = itemTexture or (reward and reward.texture)
    end
    return icon
end

-- The game's SuperTracker icon (SuperTrackedFrame) is changed from one place only, for the active
-- Blizzard super-tracked target (quest, user waypoint, or POI/vignette pin). Other entries in
-- supertrackTargets (earlier targets, TomTom) never touch it. When retexturing does not apply,
-- the icon is handed back to the game once.
function updateSuperTrackedTexture(activeID)
    local questPoint = activeID and supertrackTargets[activeID]
    local frame = questPoint and questPoint.frame
    local options = frame and Options.Pointers[frame.pointerType]
    -- (a pointer type turned off keeps the frame it had, but changes nothing)
    if options and not options.enabled then options = nil end
    local moreArgs = questPoint and questPoint.moreArgs
    local icon = SuperTrackedFrame.Icon
    -- Polestar's map pin in Polestar's look (Markers/Polestar.lua): before the pointer's own
    -- texture, also while the Map Pin pointer is hidden for it
    local polestarTexture, polestarColor, polestarTint = polestarPinLook()

    if not polestarTexture and not (options and (options.stRetexture or (moreArgs and moreArgs.stRetexture)) and IsSuperTrackingAnything()) then
        if STtexture.applied then
            if STtexture.masked then
                icon:RemoveMaskTexture(STtexture.mask)
                STtexture.masked = false
            end
            if STtexture.mask then
                STtexture.mask:Hide()
            end
            if STtexture.border then
                STtexture.border:Hide()
            end
            icon:SetScale(1)
            icon:SetVertexColor(1, 1, 1, 1)
            if STtexture.iconSize then
                icon:SetSize(STtexture.iconSize, STtexture.iconSize)
            end
            -- let the game set its own icon again
            if SuperTrackedFrame.UpdateIcon then
                SuperTrackedFrame:UpdateIcon()
            end
            STtexture.applied = false
            STtexture.last.valid = false
        end
        -- WaypointUI's icon too (Markers/WaypointUI.lua)
        updateWaypointUITexture(nil)
        return
    end

    -- === Ensure mask and border exist ===
    if not STtexture.iconSize then
        STtexture.iconSize = icon:GetWidth()
    end

    if not STtexture.mask then
        STtexture.mask = SuperTrackedFrame:CreateMaskTexture()
        STtexture.mask:SetTexture("Interface/Masks/CircleMaskScalable", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        STtexture.mask:SetAllPoints(icon)
        STtexture.mask:Hide()
    end

    if not STtexture.border then
        STtexture.border = SuperTrackedFrame:CreateTexture(nil, "OVERLAY", nil, 1)
        STtexture.border:SetAtlas("ui-frame-genericplayerchoice-portrait-border")
        STtexture.border:SetAllPoints(icon)
        STtexture.border:Hide()
    end

    -- the game sets its own icon on its own events: forget what was applied, so it is applied again
    if not STtexture.hooked and SuperTrackedFrame.UpdateIcon then
        hooksecurefunc(SuperTrackedFrame, "UpdateIcon", function()
            STtexture.last.valid = false
        end)
        STtexture.hooked = true
    end

    -- === Texture or atlas, same choice as applyPointerTexture ===
    local texture, atlas, texCoords, scale, circle
    if polestarTexture then
        -- (the diamond's own size: the pointer's scale is made for Polestar's arrow)
        texture, scale, circle = polestarTexture, 1, false
    elseif questPoint.texture and (options.worldmapTexture or (moreArgs and moreArgs.worldmapTexture)) then
        texture = questPoint.texture
        -- a part of a texture sheet (e.g. a HandyNotes icon)
        texCoords = questPoint.iconTexCoords
    elseif questPoint.atlasName and (options.worldmapTexture or (moreArgs and moreArgs.worldmapTexture)) then
        atlas = questPoint.atlasName
    else
        atlas = usablePointerAtlas(questPoint.completed and options.atlasAltID or options.atlasID, frame.pointerType)
        -- a texture file in the pointer texture list (Shortest Path's pin)
        if isTexturePath(atlas) then texture, atlas = atlas, nil end
    end
    if not polestarTexture then
        scale = (questPoint.completed and options.textureAltScale or options.textureScale) * (frame.scaleMultiplier or 1)
        circle = questPoint.circle and true or false
    end
    -- the same texture on WaypointUI's icon, which hides the game's diamond (Markers/WaypointUI.lua)
    updateWaypointUITexture(texture, atlas, texCoords, circle, polestarColor, polestarTint)

    -- Runs on every HUD update: change the icon only when something differs from what was applied
    -- (or the game replaced it with its own atlas), so frames that watch it (Edit Mode, other
    -- addons) are not made to re-layout all the time.
    local last = STtexture.last
    local r, g, b = 1, 1, 1
    if polestarColor then r, g, b = polestarColor.r, polestarColor.g, polestarColor.b end
    if STtexture.applied and last.valid and last.texture == texture and last.atlas == atlas
        and last.scale == scale and last.circle == circle and last.texCoords == texCoords
        and last.r == r and last.g == g and last.b == b then
        -- with a texture applied the icon has no atlas; an atlas there means the game set its own
        if not icon.GetAtlas or icon:GetAtlas() == atlas then
            return
        end
    end
    last.valid, last.texture, last.atlas, last.scale, last.circle = true, texture, atlas, scale, circle
    last.texCoords, last.r, last.g, last.b = texCoords, r, g, b
    -- (Polestar's glyphs are white: its color tints them; every other texture keeps its own colors)
    icon:SetVertexColor(r, g, b, 1)

    if texture then
        icon:SetTexture(texture)
        -- (SetTexture keeps the coordinates the icon had, e.g. from the game's atlas)
        local c = texCoords
        icon:SetTexCoord(c and c[1] or 0, c and c[2] or 1, c and c[3] or 0, c and c[4] or 1)
    else
        icon:SetAtlas(atlas)
    end
    icon:SetSize(STtexture.iconSize, STtexture.iconSize)
    icon:SetScale(scale)

    -- === Apply or remove mask/border ===
    if circle then
        if not STtexture.masked then
            icon:AddMaskTexture(STtexture.mask)
            STtexture.masked = true
        end
        STtexture.mask:SetScale(scale)
        STtexture.border:SetScale(scale)
        STtexture.mask:Show()
        STtexture.border:Show()
    else
        if STtexture.masked then
            icon:RemoveMaskTexture(STtexture.mask)
            STtexture.masked = false
        end
        STtexture.mask:Hide()
        STtexture.border:Hide()
    end
    STtexture.applied = true
end

-- A marker's size can be 0, and the game refuses a font of height 0 with an error
local MIN_FONT_HEIGHT = 0.1

-- Applies font to a pointer text: its own custom font if enabled, else the global pointer font if enabled, else GameFontNormal.
-- Pass color = false to leave the text color untouched (caller sets it).
function setPointerFont(fontString, scale, custom, font, size, flags, color)
    if not custom then
        if Options.PointerFontCustom then
            font, size, flags, color = Options.PointerFont, Options.PointerFontSize, Options.PointerFontFlags, (color ~= false) and Options.PointerFontColor
        else
            local gameFont, gameSize, gameFlags = GameFontNormal:GetFont()
            fontString:SetFont(gameFont, math.max(gameSize * scale, MIN_FONT_HEIGHT), gameFlags)
            if color ~= false then
                fontString:SetTextColor(GameFontNormal:GetTextColor())
            end
            return
        end
    end
    fontString:SetFont(LSM:Fetch("font", font), math.max(size * scale, MIN_FONT_HEIGHT), flags)
    if color then
        fontString:SetTextColor(color.r, color.g, color.b, color.a)
    end
end

-- A text of more lines is one font string per line, like the distance and the time: the game cuts
-- off ("...") or wraps each by itself, and each has a background of its own (Polestar.lua). The
-- first one (frame.QuestText, ...) leads to the others through fontString.nextLine; they are made
-- the first time a text needs them, in the first one's font and color, and hidden while unused.
local WRAP_LINES = 2
local TEXT_BOX = 16 -- the height the texts are created with

local function addTextLine(first, last)
    local line = first:GetParent():CreateFontString(nil, "BACKGROUND", "GameFontNormal")
    line:SetJustifyV("TOP")
    line:SetSize(0, TEXT_BOX)
    last.nextLine = line
    return line
end

-- Sets a text with line breaks, a font string per line (its font already set: setPointerFont).
function setTextLines(first, text)
    local line
    for part in text:gmatch("[^\n]+") do
        if line then
            line = line.nextLine or addTextLine(first, line)
            line:SetFont(first:GetFont())
            line:SetTextColor(first:GetTextColor())
        else
            line = first
        end
        line.used = true
        line:SetText(part)
    end
    if not line then
        line = first
        first:SetText("")
    end
    line = line.nextLine
    while line do
        line.used = false
        line:SetText("")
        line:SetShown(false)
        line = line.nextLine
    end
end

function showTextLines(first, shown)
    first:SetShown(shown)
    local line = first.nextLine
    while line do
        line:SetShown(shown and line.used)
        line = line.nextLine
    end
end

-- How names are shown on this side of the compass (above it, or below): "ONE" line, separate "LINES",
-- or lines that "WRAP" too.
function longNames(above)
    if above then return Options.PointerLongNamesAbove end
    return Options.PointerLongNames
end

-- Names. Whoever provides a marker or a target knows what its texts mean, so it sends the name in
-- parts, one per line: a list of { text, prefix, suffix }. composeName joins them on one line with
-- their prefix and suffix, or puts each text on a line of its own without them. It never looks for
-- a pattern of some addon: a name that arrives already joined is cut by its provider (polestarName).
-- A name can also be a plain text: one part, or one per line of it.
-- A part can name its rule (addNameRules, Options.lua): the player's toggle whether it gets a line of its
-- own. Turned off, it is joined to the line before it.

-- The part for the next stop or route step: "Thelsamar (Fly to Ironforge)".
function stepPart(text)
    return { text = text, prefix = " (", suffix = ")", rule = "Step" }
end

-- The name as a new list of its parts that have a text, trimmed; setting = their rule's setting.
--   rules  the rules of a marker source, [rule] = setting (source.nameRules; optional)
function nameParts(name, rules)
    local parts = {}
    local function add(text, prefix, suffix, setting)
        text = tostring(text or ""):gsub("%s*\n%s*", " "):match("^%s*(.-)%s*$")
        if text ~= "" then parts[#parts + 1] = { text = text, prefix = prefix, suffix = suffix, setting = setting } end
    end
    if type(name) == "table" then
        for _, part in ipairs(name) do
            if type(part) == "table" then
                local rule = part.rule
                add(part.text, part.prefix, part.suffix,
                    part.setting or rule ~= nil and (rules and rules[rule] or nameRules[rule]) or nil)
            else
                add(part)
            end
        end
    else
        -- (another addon's name may be a number)
        for text in tostring(name or ""):gmatch("[^\n]+") do add(text) end
    end
    return parts
end

-- The player's own signs (Options.PointerNameSigns, separated by spaces) as a list.
local signs = { list = {} }
local function nameSigns()
    local setting = Options.PointerNameSigns or ""
    if signs.setting ~= setting then
        signs.setting, signs.list = setting, {}
        for sign in setting:gmatch("%S+") do signs.list[#signs.list + 1] = sign end
    end
    return signs.list
end

-- Adds the text to 'lines', cut at the sign number 'index' and the ones after it. A sign with a space
-- after it is replaced by the line break ("A - B", "A: B"); one with a space only before it starts
-- the new line ("A (B)"). Without a space it is part of a word ("12:30") and cuts nothing.
local function addCutText(lines, text, index)
    local sign = nameSigns()[index]
    if not sign then
        if text ~= "" then lines[#lines + 1] = text end
        return
    end
    local from = 1
    while true do
        local first, last = text:find(sign, from, true)
        if not first then break end
        local spaceAfter = text:find("^%s", last + 1)
        if first > 1 and (spaceAfter or text:find("^%s", first - 1)) then
            addCutText(lines, text:sub(1, first - 1):match("^(.-)%s*$"), index + 1)
            text = text:sub(spaceAfter and last + 1 or first):match("^%s*(.*)$")
            from = spaceAfter and 1 or #sign + 1
        else
            from = last + 1
        end
    end
    addCutText(lines, text, index + 1)
end

-- The name's text: on one line (also for speech and for comparing names), or with a line break
-- between its lines (setTextLines). The first part shown has nothing before it to be joined to.
function composeName(name, oneLine, rules)
    local joined = {}
    for i, part in ipairs(nameParts(name, rules)) do
        if i > 1 and (oneLine or part.setting and Options[part.setting] == false) then
            joined[#joined] = joined[#joined] .. tostring(part.prefix or ": ") .. part.text .. tostring(part.suffix or "")
        else
            joined[#joined + 1] = part.text
        end
    end
    if oneLine then return joined[1] or "" end
    local lines = {}
    for _, text in ipairs(joined) do addCutText(lines, text, 1) end
    return table.concat(lines, "\n")
end

-- Limits each line of a title to Options.PointerTitleMaxWidth (0 = no limit): cut off by the game
-- with "...", or with longNames(above) = "WRAP" wrapped to WRAP_LINES lines.
--   width, lines  optional limits instead (Polestar's label: polestarTitleLimits; 0 = none)
function setTitleWidth(first, above, width, lines)
    if not width then
        width = Options.PointerTitleMaxWidth or 0
        lines = longNames(above) == "WRAP" and WRAP_LINES or nil
    end
    local wraps = width > 0 and lines or nil
    local line = first
    while line do
        line:SetWidth(width)
        line:SetWordWrap(wraps and true or false)
        line:SetMaxLines(wraps or 0)
        line.wraps = wraps and true or false -- lineHeight measures it
        line = line.nextLine
    end
end

-- Line height of a pointer text, from the font actually applied by setPointerFont (size already includes scale).
-- Used to stack distance/time/title texts so they don't overlap whichever font is in effect.
function textLineHeight(fontString)
    local _, size = fontString:GetFont()
    return (size or 12) * 1.2
end

-- The height a font string takes in the stack: a line's, plus what wrapping really adds. A text of
-- one line keeps its fixed box; a wrapped one gets a box as high as it is. Its last line then lies
-- at the bottom of the box, a single line at the top of the fixed one: fontString.lift is the
-- difference, for texts anchored at their bottom (placeText).
local function lineHeight(fontString)
    local line = textLineHeight(fontString)
    fontString.lift = 0
    if fontString.wraps then
        fontString:SetHeight(0)
        local lines, height = fontString:GetNumLines() or 1, fontString:GetStringHeight() or 0
        if lines > 1 and height > 0 then
            fontString.lift = TEXT_BOX - height / lines
            return line + height - height / lines
        end
    end
    fontString:SetHeight(TEXT_BOX)
    return line
end

-- The height of all lines of a text.
local function textBlockHeight(first)
    local total, line = 0, first
    while line and (line == first or line.used) do
        line.stackHeight = lineHeight(line)
        total = total + line.stackHeight
        line = line.nextLine
    end
    return total
end

-- Places the lines of a text (height: textBlockHeight) from top to bottom: from y down below the
-- icon, or with the last one at y above it.
local function placeText(first, frame, above, y, height)
    local line, offset = first, 0
    while line and (line == first or line.used) do
        local own = line.stackHeight or 0
        line:ClearAllPoints()
        if above then
            line:SetPoint("BOTTOM", frame, "TOP", 0, y + math.max(height - offset - own, 0) + (line.lift or 0))
        else
            line:SetPoint("TOP", frame, "BOTTOM", 0, y - offset)
        end
        offset = offset + own
        line = line.nextLine
    end
end

-- The space around the texts: distance and time / title below the icon, the same above it, and
-- what a title above it adds to the texts over it.
POINTER_TEXT_GAPS = { below = 2, titleBelow = 4, above = -12, titleAbove = -6, overTitle = 0 }
local NODE_TEXT_GAPS = { below = 0, titleBelow = 0, above = -4, titleAbove = -4, overTitle = -4 }

-- Stacks a frame's distance, time and title texts (in this order from top to bottom) below its icon,
-- or above it. Texts of more lines push the ones farther from the icon away; an offset moves only
-- its own text, away from the icon. Used by all pointers and markers (and the Looks tab's samples).
function stackTexts(frame, title, above, gaps, showDistance, showTTA, showTitle, distanceOffset, ttaOffset, titleOffset)
    local distanceHeight = showDistance and textBlockHeight(frame.DistanceText) or 0
    local timeHeight = showTTA and textBlockHeight(frame.TimeText) or 0
    local titleHeight = showTitle and textBlockHeight(title) or 0
    if above then
        local base = gaps.above
        local text = title:GetText()
        if showTitle and text and text:match("%S") then
            base = base + titleHeight + gaps.overTitle
        end
        placeText(frame.DistanceText, frame, true, base + timeHeight + distanceOffset, distanceHeight)
        placeText(frame.TimeText, frame, true, base + ttaOffset, timeHeight)
        placeText(title, frame, true, gaps.titleAbove + titleOffset, titleHeight)
    else
        placeText(frame.DistanceText, frame, false, gaps.below - distanceOffset, distanceHeight)
        placeText(frame.TimeText, frame, false, gaps.below - distanceHeight - ttaOffset, timeHeight)
        placeText(title, frame, false, gaps.titleBelow - distanceHeight - timeHeight - titleOffset, titleHeight)
    end
end

-- The texts of a marker node: below the icon, or above it when the icon row is flipped (positive offset).
function layoutNodeTexts(frame, flipped, showDistance, showTTA, showTitle, distanceOffset, ttaOffset, titleOffset)
    -- (below the icon a marker's distance offset has always moved the text up, unlike the others)
    stackTexts(frame, frame.Title, flipped, NODE_TEXT_GAPS, showDistance, showTTA, showTitle,
        flipped and distanceOffset or -distanceOffset, ttaOffset, titleOffset)

    frame.DistanceText:SetShown(showDistance)
    frame.TimeText:SetShown(showTTA)
    showTextLines(frame.Title, showTitle)
end

------------------------------------------------------------------------------------------------
-- Marker modules (minimap icons, Questie, GatherMate2/GatherLite) share their settings, frames and
-- drawing. A module is a table:
--   prefix    option name prefix ("POITrack", "Questie", "GatherMate"); the integrations' settings
--             mirror the shared marker settings' (POITrack...) names, see markerSetting
--   settingsPrefix  optional prefix of its own settings when it has another (the minimap icons:
--             "MinimapIcon", since their POITrack... names became the shared settings)
--   nodes     its nodes by key: { frame, instance (uiMapID), x, y (world), name, angle, distance,
--             optional: scale (size factor), visible (false: filtered out, not drawn) }
--   framePool frames given back by released nodes (WoW never frees frames)
--   heading   node closest to the facing direction, set by drawMarkerNodes
--   title     optional function(node) -> the name (default node.name), a text or parts (composeName)
--   bypassesRadius  optional function(node) -> whether a node is drawn beyond the scanning radius
------------------------------------------------------------------------------------------------

-- The marker sources (minimap icons, gathering, Questie; see registerMarkerSource), for the update
-- loop and the features that look at all of them (supertrack keybinding, speech, faced texts).
markerModules = {}

-- The name of a module's text to speech setting: Speech<prefix>, or its own (speechOption).
function markerSpeechOption(module)
    return module.speechOption or ("Speech" .. module.prefix)
end

-- The node of a module closest to the facing direction, if the module is on and 'option'
-- (e.g. "Supertrack", or "Speech" for Speech<prefix>) is enabled for it.
function markerModuleHeading(module, option)
    local enabled = option == "Speech" and Options[markerSpeechOption(module)] or Options[module.prefix .. option]
    local node = Options[module.prefix .. "Enabled"] and enabled and module.heading
    if node and node.frame and node.angle and node.instance == player.uiMapID then
        return node
    end
end

-- A module setting: its own (<settingsPrefix or prefix><name>) or, with "Use shared marker
-- settings" (<prefix>UseMinimapSettings), the shared one (POITrack<name>: the shared marker
-- settings kept the minimap icons' older names, so no profile had to be converted).
function markerSetting(module, name)
    if Options[module.prefix .. "UseMinimapSettings"] then
        return Options["POITrack" .. name]
    end
    return Options[(module.settingsPrefix or module.prefix) .. name]
end

local function markerHideAtTarget(module)
    -- the shared setting has an older name
    if Options[module.prefix .. "UseMinimapSettings"] then
        return Options.HidePOIAtTarget
    end
    return Options[(module.settingsPrefix or module.prefix) .. "HideAtTarget"]
end

-- A node's name, a text or parts: for composeName.
function markerTitle(module, node)
    return module.title and module.title(node) or node.name or ""
end

-- A frame for a new node: from the module's pool, or a new one.
function acquireMarkerFrame(module)
    local frame = table.remove(module.framePool)
    if frame then
        return frame
    end
    frame = CreateFrame("FRAME", nil, HUD)
    frame:SetSize(iconSize, iconSize)
    frame:SetPoint("CENTER")
    frame.texture = frame:CreateTexture(nil, "ARTWORK")
    frame.texture:SetAllPoints(frame)
    frame:Hide()
    frame.DistanceText = frame:CreateFontString(nil, "BACKGROUND", "GameFontNormal")
    frame.DistanceText:SetJustifyV("TOP")
    frame.DistanceText:SetSize(0, 16)
    frame.TimeText = frame:CreateFontString(nil, "BACKGROUND", "GameFontNormal")
    frame.TimeText:SetJustifyV("TOP")
    frame.TimeText:SetSize(0, 16)
    frame.Title = frame:CreateFontString(nil, "BACKGROUND", "GameFontNormal")
    frame.Title:SetJustifyV("TOP")
    frame.Title:SetSize(0, 16)
    frame.type = module.prefix
    frame.elapsed = 0
    frame:SetScript("OnUpdate", questPointerSetTexts)
    return frame
end

-- Round icon with a border (e.g. world quests) or the plain icon; the mask and border are made
-- the first time a frame needs them, and a reused frame may have had them or not.
function setMarkerCircle(frame, circle)
    if circle and not frame.mask then
        frame.mask = frame:CreateMaskTexture()
        frame.mask:SetTexture("Interface/Masks/CircleMaskScalable", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        frame.mask:SetAllPoints(frame.texture)
        frame.border = frame:CreateTexture(nil, "OVERLAY", nil, 1)
        frame.border:SetAtlas("ui-frame-genericplayerchoice-portrait-border")
        frame.border:SetAllPoints(frame.texture)
    end
    if circle then
        if not frame.masked then
            frame.texture:AddMaskTexture(frame.mask)
            frame.masked = true
        end
        frame.border:Show()
    elseif frame.mask then
        if frame.masked then
            frame.texture:RemoveMaskTexture(frame.mask)
            frame.masked = false
        end
        frame.border:Hide()
    end
end

-- A ring behind the icon in the color 'ring' ({ r, g, b, a }), or none: emphasizes one marker (e.g.
-- the end of Polestar's travel leg). Made the first time a frame needs it; its size follows the
-- icon's (styleMarkerNode).
function setMarkerRing(frame, ring)
    if ring and not frame.ring then
        frame.ring = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
        frame.ring:SetTexture(HERE_RING_TEXTURE)
        frame.ring:SetPoint("CENTER")
    end
    if ring then
        frame.ring:SetVertexColor(ring.r or 1, ring.g or 1, ring.b or 1, ring.a or 1)
        frame.ring:Show()
    elseif frame.ring then
        frame.ring:Hide()
    end
end

-- The out-of-HUD indicator of a marker held at the HUD's edge (staysOnHUD): the look's
-- StayAtlasID beside the icon, pointing to 'side' (1 = right, -1 = left), as the pointers show it;
-- nil/false hides it. Made the first time a frame needs it.
function setMarkerStayArrow(frame, side)
    if not side then
        if frame.arrowTexture then frame.arrowTexture:Hide() end
        return
    end
    local arrow = frame.arrowTexture
    if not arrow then
        arrow = frame:CreateTexture(nil, "BACKGROUND")
        arrow:SetScale(0.75)
        frame.arrowTexture = arrow
    end
    local width, height = frame:GetSize()
    if arrow.atlas ~= Options.StayAtlasID then
        arrow:SetAtlas(Options.StayAtlasID)
        arrow.atlas = Options.StayAtlasID
    end
    arrow:ClearAllPoints()
    -- (the same place as the pointers' arrow, Supertracker.lua)
    arrow:SetPoint("CENTER", frame, "CENTER", side * (width * 0.75 + 3), 0)
    arrow:SetSize(width, height)
    arrow:SetRotation(math.pi / 2 * -side)
    arrow:Show()
end

-- Removes a node and gives its frame back to the module's pool. 'nodes' is the table holding it,
-- if not module.nodes (the minimap icons keep one table per map).
function releaseMarkerNode(module, key, nodes)
    nodes = nodes or module.nodes
    local node = nodes[key]
    nodes[key] = nil
    if node == module.heading then
        module.heading = nil
    end
    if node and node.frame then
        local frame = node.frame
        frame:Hide()
        -- per-target text state must not carry over to the next node using this frame
        frame.minDistance = nil
        frame.ttaLastDistance = nil
        table.insert(module.framePool, frame)
        node.frame = nil
    end
end

-- Whether a node's icon is shown round with a ring: the source asks for it (node.circle), or it is
-- a square game icon (an item, spell or reward, e.g. a world quest's reward or a HandyNotes
-- rare's loot) with "Round icons" on.
function roundMarkerIcon(module, node)
    if node.circle then return true end
    return not node.atlasName and markerSetting(module, "RoundIcons") and isSquareIcon(node.texture, node.texCoords) or false
end

-- Applies the module's size, fonts, text layout and round icon to a node (new node, or settings
-- changed).
function styleMarkerNode(module, node)
    local frame = node.frame
    setMarkerCircle(frame, roundMarkerIcon(module, node))
    local size = markerSetting(module, "Scale")
    local scale = Options.Scale * Options.IconScale * size
    -- node.scale: size of this kind of icon (e.g. flight points), texts keep the module's size
    local iconWidth = iconSize * size * (node.scale or 1)
    frame:SetSize(iconWidth, iconWidth)
    if frame.ring then frame.ring:SetSize(iconWidth * 1.6, iconWidth * 1.6) end
    for _, text in ipairs({ { frame.DistanceText, "Distance" }, { frame.TimeText, "Tta" }, { frame.Title, "Title" } }) do
        local key = text[2]
        setPointerFont(text[1], scale, markerSetting(module, key .. "CustomFont"), markerSetting(module, key .. "Font"),
            markerSetting(module, key .. "FontSize"), markerSetting(module, key .. "FontFlags"), markerSetting(module, key .. "FontColor"))
    end
    node.flipped = markerSetting(module, "Offset") > 0
    setTextLines(frame.Title, composeName(markerTitle(module, node), longNames(node.flipped) == "ONE", module.nameRules))
    setTitleWidth(frame.Title, node.flipped)

    -- which texts are shown is decided on every update (texts visibility angle)
    layoutNodeTexts(frame, node.flipped, markerSetting(module, "ShowDistance"), markerSetting(module, "ShowTTA"),
        markerSetting(module, "ShowTitle"), markerSetting(module, "DistanceOffset"), markerSetting(module, "TtaOffset"),
        markerSetting(module, "TitleOffset"))
end

-- The scanning radius; 0 (whole zone, minimap icons) is taken as the fading distance.
function markerRadius(module)
    local radius = markerSetting(module, "Radius")
    return radius > 0 and radius or markerSetting(module, "OpacityMaxRadius")
end

-- Shows the texts of a node (shown = true) or hides them all; hidden ones also skip their updates.
local function showMarkerTexts(module, frame, shown)
    local distance = shown and markerSetting(module, "ShowDistance")
    local tta = shown and markerSetting(module, "ShowTTA")
    frame.DistanceText:SetShown(distance)
    frame.distanceHidden = not distance
    frame.TimeText:SetShown(tta)
    frame.timeHidden = not tta
    showTextLines(frame.Title, shown and markerSetting(module, "ShowTitle"))
end

-- Places the module's nodes on the HUD (every update): position by angle, opacity by distance,
-- texts on all nodes or only the faced one (texts visibility angle), and module.heading.
function drawMarkerNodes(module)
    local minAngle = math.huge
    module.heading = nil
    local visible = math.rad(Options.Degrees) / 2
    local offset = markerSetting(module, "Offset")
    -- 0: texts on every node; else only on the node faced within this angle
    local textsDegrees = markerSetting(module, "TextsDegrees")
    -- opacity fades from OpacityMinRadius to the scanning radius; no span means no fade (not 0/0)
    local opacityMin, opacityMax = markerSetting(module, "OpacityMin"), markerSetting(module, "OpacityMax")
    local opacityMinRadius = markerSetting(module, "OpacityMinRadius")
    local fadeEnd = markerRadius(module)
    local fadeSpan = fadeEnd - opacityMinRadius
    local fadeFactor = fadeSpan > 0 and (opacityMin - opacityMax) / fadeSpan or 0
    -- the game's tracked target, if nodes at its place should be hidden (see shownGameTarget)
    local target = markerHideAtTarget(module) and shownGameTarget
    -- 0 = the whole zone
    local radius = markerSetting(module, "Radius")
    for _, node in pairs(module.nodes) do
        local shown = false
        local held = false -- out of the field of view, kept at the HUD's edge (staysOnHUD)
        local angle
        -- nodes out of the scanning radius are not drawn and cannot be the faced one
        if node.frame and player.angle then
            node.distance = HBD:GetWorldDistance(node.instance, player.x, player.y, node.x, node.y)
            if radius == 0 or (node.distance and node.distance <= radius)
                or (module.bypassesRadius and module.bypassesRadius(node)) then
                angle = relativeAngle(node.instance, node.x, node.y)
            end
        end
        node.angle = angle
        node.held = nil
        if angle then
            -- picked before the target check: the keybinding can still toggle its tracking off
            if math.abs(angle) < minAngle then
                minAngle = math.abs(angle)
                module.heading = node
            end
            local inView = angle < visible and angle > -visible
            -- like the pointers with "Pointers stay on HUD": held at the edge it lies beyond
            held = not inView and module.staysOnHUD and module.staysOnHUD(node) and true or false
            node.held = held or nil
            if inView or held then
                local x = held and (angle > 0 and visible or -visible) or angle
                node.frame:SetPoint("CENTER", HUD, "CENTER", texturePosition() * x, offset)
                shown = true
                -- hidden by its source (e.g. the crazy arrow's waypoint, shown as the TomTom pointer)
                if node.hidden then
                    shown = false
                -- already shown as the supertracker pointer: no second marker
                elseif target then
                    local distance = HBD:GetWorldDistance(node.instance, node.x, node.y, target.x, target.y)
                    if distance and distance <= SAME_POINT_YARDS then
                        shown = false
                    end
                end
            end
        end
        if shown then
            local distance = node.distance
            local opacity = opacityMax
            if distance and distance > opacityMinRadius then
                opacity = distance >= fadeEnd and opacityMin or opacityMax + (distance - opacityMinRadius) * fadeFactor
            end
            node.frame:SetAlpha(opacity * (held and edgeFadeHeld("EdgeFadeMarkers") or edgeFade("EdgeFadeMarkers", angle)))
            showMarkerTexts(module, node.frame, textsDegrees == 0)
        end
        if node.frame then
            setMarkerStayArrow(node.frame, shown and held and Options.StayArrow and (angle > 0 and 1 or -1))
            node.frame:SetShown(shown)
        end
    end

    -- texts only on the faced node: nominated here, shown by showFacedMarkerTexts if it is the
    -- closest faced marker of all modules
    local heading = module.heading
    module.textNode, module.textAngle = nil, nil
    if textsDegrees > 0 and heading and heading.frame:IsShown() and minAngle <= math.rad(textsDegrees) then
        module.textNode, module.textAngle = heading, minAngle
    end
end

-- Shows the texts of a module's nominated node, at its own opacity.
local function showModuleTexts(module, node)
    showMarkerTexts(module, node.frame, true)
    node.frame:SetAlpha(markerSetting(module, "OpacitySelected")
        * (node.held and edgeFadeHeld("EdgeFadeMarkers") or edgeFade("EdgeFadeMarkers", node.angle)))
end

-- With a texts visibility angle, only one marker shows its texts: the one closest to the facing
-- direction among the faced markers of the minimap icons and all marker modules. Called once per
-- update after every module has placed its nodes (updateHUD).
function showFacedMarkerTexts()
    local bestAngle, bestModule
    for _, module in ipairs(markerModules) do
        if Options[module.prefix .. "Enabled"] and module.textNode
            and module.textNode.frame and (not bestAngle or module.textAngle < bestAngle) then
            bestAngle, bestModule = module.textAngle, module
        end
    end
    if bestModule then
        showModuleTexts(bestModule, bestModule.textNode)
    end
end

-- Marker sources: a marker module that only says where its nodes come from. The source table has
--   prefix       option name prefix (<prefix>Enabled, <prefix>Interval, ...; see markerSetting)
--   isAvailable  function() -> whether the addon or game data it reads is there (optional)
--   scan         function(source, x, y, radius): reports the nodes around the player with
--                markerNode/newMarkerNode. x, y: player position on the current map (zone
--                coordinates), radius: the scanning radius in yards (markerRadius)
--   defaults     the source's setting defaults that differ from markerSourceDefaults, or that only
--                it has, by name without the prefix (e.g. { Radius = 150, Supertrack = false })
--   speech       { default, name, desc, order }: whether it can be read out, setting Speech<prefix>
--                or speechOption (optional). With a name its toggle is on the Speech page (What to
--                read out); those of other addons get it from API.lua, there and on their own page.
--   supertrack   function(node) -> true when it tracked the node its own way (optional; else the
--                supertrack keybinding uses the game's tracking, see supertrackPOITrack)
--   title, bypassesRadius, staysOnHUD  optional, see markerTitle and drawMarkerNodes
-- The shared code does the rest: scan throttle, frames and their pool, styling, drawing, nodes no
-- longer reported, settings changes, and the supertrack keybinding and speech (markerModules).
function registerMarkerSource(source)
    addMarkerSourceDefaults(source.prefix, source.defaults)
    local own = source.settingsPrefix
    if own then
        -- its own settings under the other prefix: the shared ones' names, without on/off
        addMarkerSourceDefaults(own, { HideAtTarget = true })
        Addon.Defaults.profile[own .. "Enabled"] = nil
    end
    local speech = source.speech
    if speech then
        local key = markerSpeechOption(source)
        Addon.Defaults.profile[key] = speech.default
        if speech.name then
            speechSourceArgs[key] = {
                type = "toggle",
                order = speech.order,
                name = speech.name,
                desc = speech.desc,
                width = 1,
            }
        end
    end
    source.nodes = source.nodes or {}
    source.framePool = source.framePool or {}
    source.seen = source.seen or {}
    source.throttle = 0 -- updates since the last scan
    table.insert(markerModules, source)
    return source
end

local function markerSourceOn(source)
    return Options[source.prefix .. "Enabled"] and not source.failed and (not source.isAvailable or source.isAvailable())
end

-- Is a marker source on whose markers can stay at the HUD's edge (staysOnHUD)?
function markersCanStay()
    for _, source in ipairs(markerModules) do
        if source.staysOnHUD and markerSourceOn(source) then return true end
    end
    return false
end

-- The node a scan reports under 'key', if it already has one; it is kept by this scan.
function markerNode(source, key)
    local node = source.nodes[key]
    if node then
        source.seen[key] = true
    end
    return node
end

-- Adds a node reported by a scan under 'key'. 'node' holds at least x, y (world coordinates, the
-- current map's instance unless node.instance) and the icon: atlasName or texture (a question mark
-- if neither); optional name, scale (icon size factor), circle (round icon with a border), ring
-- ({ r, g, b, a }: a ring of that color behind the icon),
-- texCoords ({ left, right, top, bottom } of the texture), color ({ r, g, b, a } tint),
-- waypointMapID (the map the node lies on, if it can be outside the current one: the supertrack
-- keybinding's waypoint is set there), hidden (not drawn, but can still be the faced node for the
-- supertrack keybinding; may be changed on every scan), and anything the source or the supertrack keybinding needs
-- (questID, areaPoiID, ...).
function newMarkerNode(source, key, node)
    node.instance = node.instance or player.uiMapID
    local frame = acquireMarkerFrame(source)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER")
    frame:Hide()
    if node.atlasName then
        frame.texture:SetAtlas(node.atlasName)
    else
        frame.texture:SetTexture(node.texture or 134400)
        -- (a frame from the pool may have had other ones; SetAtlas sets its own)
        local c = node.texCoords
        frame.texture:SetTexCoord(c and c[1] or 0, c and c[2] or 1, c and c[3] or 0, c and c[4] or 1)
    end
    local color = node.color
    frame.texture:SetVertexColor(color and color.r or 1, color and color.g or 1, color and color.b or 1, color and color.a or 1)
    -- (round or not: styleMarkerNode)
    setMarkerRing(frame, type(node.ring) == "table" and node.ring or nil)
    frame.elapsed = 0
    node.frame = frame
    moveMarkerNode(node, node.x, node.y)
    source.nodes[key] = node
    source.seen[key] = true
    styleMarkerNode(source, node)
    return node
end

-- A node's new place (world coordinates), e.g. a moving rare or a quest objective area.
function moveMarkerNode(node, x, y)
    node.x, node.y = x, y
    if node.frame then
        node.frame.instance, node.frame.x, node.frame.y = node.instance, x, y
    end
end

-- Settings changed: re-apply them to all nodes, or drop all when the source is off.
function restyleMarkerSource(source)
    local on = markerSourceOn(source)
    for key, node in pairs(source.nodes) do
        if not on then
            releaseMarkerNode(source, key)
        elseif node.frame then
            styleMarkerNode(source, node)
        end
    end
end

-- Scans the source when its interval has passed (nodes not reported again give their frame back),
-- then places its nodes on the HUD.
function setMarkerSourceNodes(source)
    if not markerSourceOn(source) then
        source.heading = nil -- (nothing of it can be faced)
        return
    end
    if source.throttle >= markerSetting(source, "Interval") then
        source.throttle = 0
        local x, y
        if player.x and player.y and player.uiMapID then
            x, y = HBD:GetZoneCoordinatesFromWorld(player.x, player.y, player.uiMapID, false)
        end
        if x and y then
            wipe(source.seen)
            source.scan(source, x, y, markerRadius(source))
            for key in pairs(source.nodes) do
                if not source.seen[key] then
                    releaseMarkerNode(source, key)
                end
            end
        end
    end
    drawMarkerNodes(source)
end

-- The marker sources' part of the HUD update loop (updateHUD), settings refresh and update tick.
function setAllMarkerSources()
    for _, source in ipairs(markerModules) do
        setMarkerSourceNodes(source)
    end
end

function restyleAllMarkerSources()
    for _, source in ipairs(markerModules) do
        restyleMarkerSource(source)
    end
end

function tickMarkerSources()
    for _, source in ipairs(markerModules) do
        source.throttle = source.throttle + 1
    end
end
