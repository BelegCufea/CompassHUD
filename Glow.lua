-- Glow around the compass while the player is inside a quest's area (the blob on the map).
-- Which quests count: the supertracked one, and optionally the other watched ones (the game only
-- tells for watched quests). The supertracked quest has its own look; the others share one (or use
-- the same, "Same as Supertracked"). After some seconds inside, the glow eases down to a weaker one. Follows "Fade toward the edges" (background and border) like the frame's border.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local math, pairs, unpack = math, pairs, unpack
local GetTime = GetTime
local CreateColor = CreateColor
-- presence-checked: not on every game version
local IsInsideQuestBlob = C_Minimap and C_Minimap.IsInsideQuestBlob
local GetSuperTrackedQuestID = C_SuperTrack.GetSuperTrackedQuestID
local GetNumQuestWatches = C_QuestLog.GetNumQuestWatches
local GetQuestIDForQuestWatchIndex = C_QuestLog.GetQuestIDForQuestWatchIndex

local CHECK_INTERVAL = 0.2 -- seconds between checks of the quest areas
local FADE_TIME = 0.3      -- seconds to fade the glow in or out
local PULSE_PERIOD = 1.6   -- seconds of one pulse
local SLICES = 32          -- pieces of the top and bottom glow, to fade it along the strip

local glow = {
    frame = nil,
    halo = nil,    -- the outer glow (newHalo, Rounded.lua)
    kind = nil,    -- "super" or "other": whose look is applied, nil when no quest area is entered
    styled = nil,  -- key of the look applied to the textures
    alpha = 0,     -- current fade, 0-1
    nextCheck = 0,
}

function glowAvailable()
    return IsInsideQuestBlob ~= nil
end

-- The look of 'kind': color, size in pixels, pulsing, intensity (0-1), inset in pixels.
local function glowStyle(kind)
    if kind == "other" and not Options.GlowOtherSame then
        return Options.GlowOtherColor, Options.GlowOtherSize, Options.GlowOtherPulse, Options.GlowOtherIntensity / 100, Options.GlowOtherInset
    end
    return Options.GlowSuperColor, Options.GlowSuperSize, Options.GlowSuperPulse, Options.GlowSuperIntensity / 100, Options.GlowSuperInset
end

local function createGlow()
    local frame = CreateFrame("Frame", nil, HUD)
    frame:SetAllPoints(HUD)
    frame:SetFrameLevel(math.max(HUD:GetFrameLevel() - 1, 0))
    frame:Hide()
    glow.halo = newHalo(frame, SLICES)
    -- the glow inside the compass (with an inset): the same strongest color at the edge, fading inward
    glow.innerTop, glow.innerBottom = {}, {}
    for i = 1, SLICES do
        glow.innerTop[i] = newRampStrip(frame)
        glow.innerBottom[i] = newRampStrip(frame)
    end
    glow.innerLeft = frame:CreateTexture(nil, "BACKGROUND")
    glow.innerRight = frame:CreateTexture(nil, "BACKGROUND")
    glow.innerLeft:SetColorTexture(1, 1, 1, 1)
    glow.innerRight:SetColorTexture(1, 1, 1, 1)
    -- with rounded corners: the inner glow's corners, following the curve (Rounded.lua)
    glow.innerCorners = {}
    for corner, coords in pairs(CORNER_COORDS) do
        local tex = frame:CreateTexture(nil, "BACKGROUND")
        tex:SetTexCoord(unpack(coords))
        glow.innerCorners[corner] = tex
    end
    frame:SetScript("OnUpdate", function(self, elapsed)
        -- eased off: still inside the area, so only weaker
        local target = glow.kind and (glow.eased and Options.GlowEaseTo / 100 or 1) or 0
        if glow.alpha ~= target then
            local step = elapsed / FADE_TIME
            glow.alpha = target > glow.alpha and math.min(glow.alpha + step, target) or math.max(glow.alpha - step, target)
        end
        if glow.alpha == 0 and not glow.kind then
            self:Hide()
            return
        end
        local _, _, pulse, intensity = glowStyle(glow.styledKind or "super")
        local factor = intensity
        if pulse and glow.kind then
            -- between 50% and 100% of the strength
            factor = factor * (0.75 + 0.25 * math.sin(GetTime() * 2 * math.pi / PULSE_PERIOD))
        end
        self:SetAlpha(glow.alpha * factor)
    end)
    glow.frame = frame
end

-- Sets the textures' size and color; the strongest color is at the compass, fading to nothing
-- outward. With "Fade toward the edges" for the background and border, the glow fades along the
-- strip like the border does: the top and bottom in slices, the sides and corners at the edge's opacity.
local function styleGlow(kind)
    local color, size, _, _, inset = glowStyle(kind)
    -- the glow also reaches 'inset' pixels into the compass
    inset = math.max(0, math.min(inset or 0, math.floor(HUD:GetHeight() / 2) - 1))
    local fade = Options.EdgeFade and Options.EdgeFadeFrame
    local radius = roundedRadius(HUD)
    local key = kind .. size .. "/" .. inset .. "/" .. radius .. color.r .. color.g .. color.b .. color.a
        .. (fade and (Options.EdgeFadeStart .. Options.EdgeFadeInner .. Options.EdgeFadeOuter .. Options.EdgeFadeCurve) or "")
        .. HUD:GetWidth() .. "x" .. HUD:GetHeight()
    if glow.styled == key then return end
    glow.styled = key
    -- below the compass (its level may have changed since), above the shadow and the preview background
    glow.frame:SetFrameLevel(math.max(HUD:GetFrameLevel() - 1, 0))
    local r, g, b, a = color.r, color.g, color.b, color.a
    local width = HUD:GetWidth()
    local sideAlpha = a * (fade and edgeFadeAt(1) or 1)

    -- outside: around the frame, its corners following rounded ones
    layoutHalo(glow.halo, HUD, color, size, radius, fade)

    -- inside: strips along the edges, stopping at the corners; each corner is one piece (else the
    -- strips would overlap there, twice as strong, and stick out past a rounded corner): along the
    -- curve with rounded corners, the stronger of the two edges in a square corner (Rounded.lua)
    local height = HUD:GetHeight()
    local corner = radius > 0 and radius or inset
    local innerWidth = (width - 2 * corner) / SLICES
    for i = 1, SLICES do
        local x0, x1 = corner + (i - 1) * innerWidth, corner + i * innerWidth
        -- the fade at the slice's two ends, the gradient between them (no steps between slices)
        local a0 = a * (fade and edgeFadeAcross(x0, width) or 1)
        local a1 = a * (fade and edgeFadeAcross(x1, width) or 1)
        local top, bottom = glow.innerTop[i], glow.innerBottom[i]
        top:ClearAllPoints()
        top:SetPoint("TOPLEFT", HUD, "TOPLEFT", x0, 0)
        top:SetPoint("TOPRIGHT", HUD, "TOPLEFT", x1, 0)
        top:SetHeight(math.max(inset, 1))
        setRampStrip(top, false, r, g, b, a0, a1)
        top:SetShown(inset > 0)
        bottom:ClearAllPoints()
        bottom:SetPoint("BOTTOMLEFT", HUD, "BOTTOMLEFT", x0, 0)
        bottom:SetPoint("BOTTOMRIGHT", HUD, "BOTTOMLEFT", x1, 0)
        bottom:SetHeight(math.max(inset, 1))
        setRampStrip(bottom, true, r, g, b, a0, a1)
        bottom:SetShown(inset > 0)
    end
    do
        local strong, none = CreateColor(r, g, b, sideAlpha), CreateColor(r, g, b, 0)
        glow.innerLeft:ClearAllPoints()
        glow.innerLeft:SetPoint("TOPLEFT", HUD, "TOPLEFT", 0, -corner)
        glow.innerLeft:SetPoint("BOTTOMLEFT", HUD, "BOTTOMLEFT", 0, corner)
        glow.innerLeft:SetWidth(math.max(inset, 1))
        glow.innerLeft:SetGradient("HORIZONTAL", strong, none)
        glow.innerLeft:SetShown(inset > 0 and height > 2 * corner)
        glow.innerRight:ClearAllPoints()
        glow.innerRight:SetPoint("TOPRIGHT", HUD, "TOPRIGHT", 0, -corner)
        glow.innerRight:SetPoint("BOTTOMRIGHT", HUD, "BOTTOMRIGHT", 0, corner)
        glow.innerRight:SetWidth(math.max(inset, 1))
        glow.innerRight:SetGradient("HORIZONTAL", none, strong)
        glow.innerRight:SetShown(inset > 0 and height > 2 * corner)
    end
    local file = inset > 0 and innerCornerTexture(radius, inset)
    for point, tex in pairs(glow.innerCorners) do
        if file then
            tex:SetTexture(file)
            tex:ClearAllPoints()
            tex:SetPoint(point, HUD, point, 0, 0)
            tex:SetSize(corner, corner)
            tex:SetVertexColor(r, g, b, sideAlpha)
        end
        tex:SetShown(file and true or false)
    end
end

-- "super" while inside the supertracked quest's area, "other" for another watched quest (with
-- with "Also glow for other watched quests"), nil for none. The supertracked quest comes first, so its look wins.
local function enteredQuestArea()
    local superID = GetSuperTrackedQuestID and GetSuperTrackedQuestID()
    if superID and superID ~= 0 and IsInsideQuestBlob(superID) then return "super" end
    if Options.GlowWatched and GetNumQuestWatches and GetQuestIDForQuestWatchIndex then
        for i = 1, GetNumQuestWatches() do
            local questID = GetQuestIDForQuestWatchIndex(i)
            if questID and questID ~= superID and IsInsideQuestBlob(questID) then return "other" end
        end
    end
end

-- Questie's icon themes "Questie" and "pfQuest" switch the game's own quest areas off (the setting
-- questPOI = 0), and then there is no area to be inside of. With the option GlowQuestieAreas the
-- setting is kept on while Questie is loaded and the glow is on. It is only written when Questie is
-- loaded, and only when the option or the glow is switched, at login and after Questie's theme is
-- changed (no polling), so the game's own menu can still switch it off in between. Switching the option
-- or the glow off puts back what
-- Questie itself would have: on for its "Blizzard" theme (objectives off), off otherwise.
local questieThemeHooked
local questieAreasOn = false

function glowQuestieAvailable()
    return C_AddOns.IsAddOnLoaded("Questie") and true or false
end

-- Wanted only for the glow: not while that is off
local function questieAreasWanted()
    return Addon:IsEnabled() and Options.GlowQuestieAreas and Options.GlowEnabled and glowAvailable() and true or false
end

local function applyQuestieAreas(restore)
    local want = "1"
    if restore then
        local profile = Questie and Questie.db and Questie.db.profile
        if type(profile) ~= "table" then return end
        want = profile.enableObjectives == false and "1" or "0"
    end
    if GetCVar("questPOI") ~= want then SetCVar("questPOI", want) end
    -- the theme being changed in Questie's options writes the setting again
    if not questieThemeHooked and QuestieLoader and QuestieLoader.ImportModule then
        local ok, utils = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieOptionsUtils")
        if ok and type(utils) == "table" and type(utils.ExecuteTheme) == "function" then
            questieThemeHooked = true
            hooksecurefunc(utils, "ExecuteTheme", function()
                questieAreasOn = false -- (so they are switched on again)
                updateQuestieAreas()
            end)
        end
    end
end

-- Switches the areas on or back when that changed: this option, the glow or the profile (called with
-- every change of a setting, Addon:UpdateHUDSettings, so also at login)
function updateQuestieAreas()
    local wanted = questieAreasWanted()
    if wanted == questieAreasOn or not glowQuestieAvailable() then return end
    -- quest trackers redraw at once when the game's setting changes, item buttons included: blocked in combat
    if InCombatLockdown() then
        waitForCombatEnd()
        return
    end
    questieAreasOn = wanted
    applyQuestieAreas(not wanted)
end

-- Called from updateHUD; the quest areas are checked a few times a second.
function updateGlow(force)
    if not IsInsideQuestBlob then return end
    local now = GetTime()
    if not force and now < glow.nextCheck then return end
    glow.nextCheck = now + CHECK_INTERVAL

    local kind = Options.GlowEnabled and enteredQuestArea() or nil
    if not glow.frame then
        if not kind then return end
        createGlow()
    end
    if kind then
        styleGlow(kind)
        glow.styledKind = kind -- kept while fading out
        glow.frame:Show()
        -- ease off after some seconds inside; a new entry starts the glow again
        glow.enteredAt = glow.enteredAt or now
        glow.eased = Options.GlowEaseAfter > 0 and now - glow.enteredAt >= Options.GlowEaseAfter
    else
        glow.enteredAt, glow.eased = nil, false
    end
    glow.kind = kind -- the frame's OnUpdate fades in or out, and hides itself when faded out
end

-- The compass is not updated (hidden in an instance): drop the glow so it is not still on when the compass shows again.
function resetGlow()
    if not glow.frame or (not glow.kind and glow.alpha == 0) then return end
    glow.kind, glow.alpha, glow.enteredAt, glow.eased = nil, 0, nil, false
    glow.frame:Hide()
end

-- After a settings change: apply the look again at once.
function refreshGlow()
    glow.styled = nil
    if glow.frame then updateGlow(true) end
end
