-- WaypointUI (optional): its icon for the tracked target gets the pointer's texture, the same one
-- "Re-texture SuperTracker" puts on the game's diamond (which WaypointUI hides while it shows its
-- own). Turned on and off on the Tracking → WaypointUI page (Options.WaypointUIEnabled); each
-- pointer type's "Re-texture SuperTracker" decides whether its texture is used.
--
-- WaypointUI draws the icon on three global frames: WUIWaypointFrame (in the world),
-- WUIPinpointFrame (the label above it) and WUINavigatorFrame (the arrow at the screen edge). It
-- sets the icon with frame:SetIcon(contextIcon) and tints it with frame:SetIconRecolor(flag). Both
-- are hooked (hooksecurefunc: WaypointUI's functions stay as they are): what WaypointUI sets is
-- remembered, and while CompassHUD's texture applies it is put back on the icon's texture
-- (desaturation and tint undone); a world quest's reward icon is made round with a ring, like on
-- the HUD and the game's diamond. When it no longer applies, WaypointUI's own icon is handed back
-- through its own SetIcon/SetIconRecolor. These frames are not WaypointUI's public API: every
-- part is checked, and without them nothing happens.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local pairs, ipairs, type, pcall = pairs, ipairs, type, pcall
local hooksecurefunc = hooksecurefunc
local IsAddOnLoaded = C_AddOns.IsAddOnLoaded

local FRAME_NAMES = { "WUIWaypointFrame", "WUIPinpointFrame", "WUINavigatorFrame" }

-- state: nil (not looked for yet), "ready" (frames hooked), "none" (WaypointUI or its frames missing)
local state
-- per frame: the icon's real texture object, and what WaypointUI last set (icon, recolor flag)
local iconTextures, wuiIcon, wuiRecolor = {}, {}, {}
-- CompassHUD's texture on the icons, if any; appliedCircle: round, with a ring (a reward icon)
local applied, appliedTexture, appliedAtlas, appliedCoords, appliedCircle = false, nil, nil, nil, false
-- per frame: the circle mask and the ring, made the first time a round icon is shown
local masks, rings, masked = {}, {}, {}

-- The texture object WaypointUI draws a frame's icon on (its UIKit wrapper's real texture)
local function iconTextureOf(frame)
    local contextIcon = frame.ContextIcon or (type(frame.Background) == "table" and frame.Background.ContextIcon)
    local image = type(contextIcon) == "table" and contextIcon.ImageTexture
    local getter = type(image) == "table" and image.GetTextureObject
    if type(getter) ~= "function" then return nil end
    local ok, texture = pcall(getter, image)
    if ok and type(texture) == "table" and texture.SetTexture and texture.SetAtlas then return texture end
    return nil
end

-- The ring shows only while the icon does (WaypointUI may hide or fade the icon on its own)
local function syncRing(frame)
    local ring, texture = rings[frame], iconTextures[frame]
    if not ring then return end
    ring:SetShown(masked[frame] and texture:IsShown())
    ring:SetAlpha(texture:GetAlpha())
end

-- The round look of the HUD's reward icons (Supertracker.lua: circle mask and portrait ring) on
-- one frame's icon, or taken off it
local function setRound(frame, round)
    local texture = iconTextures[frame]
    if round and not masks[frame] then
        local parent = texture:GetParent()
        if not (parent and parent.CreateMaskTexture) then return end
        local mask = parent:CreateMaskTexture()
        mask:SetTexture("Interface/Masks/CircleMaskScalable", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(texture)
        local ring = parent:CreateTexture(nil, "OVERLAY", nil, 7)
        ring:SetAtlas("ui-frame-genericplayerchoice-portrait-border")
        ring:SetAllPoints(texture)
        ring:Hide()
        masks[frame], rings[frame] = mask, ring
        for _, method in ipairs({ "Show", "Hide", "SetShown", "SetAlpha" }) do
            hooksecurefunc(texture, method, function() syncRing(frame) end)
        end
    end
    if not masks[frame] or (masked[frame] or false) == round then return end
    if round then
        texture:AddMaskTexture(masks[frame])
    else
        texture:RemoveMaskTexture(masks[frame])
    end
    masked[frame] = round
    syncRing(frame)
end

-- CompassHUD's texture onto one frame's icon
local function paint(frame)
    local texture = iconTextures[frame]
    if not texture then return end
    setRound(frame, appliedCircle)
    if appliedTexture then
        texture:SetTexture(appliedTexture)
        -- (a part of a texture sheet, e.g. a HandyNotes icon; else the whole file)
        local c = appliedCoords
        texture:SetTexCoord(c and c[1] or 0, c and c[2] or 1, c and c[3] or 0, c and c[4] or 1)
    else
        texture:SetAtlas(appliedAtlas)
    end
    -- WaypointUI tints its white glyphs: the pointer textures keep their own colors
    texture:SetDesaturated(false)
    texture:SetVertexColor(1, 1, 1, 1)
end

-- WaypointUI's own icon back onto one frame, through its own functions
local function handBack(frame)
    local texture = iconTextures[frame]
    if texture then setRound(frame, false) end
    -- (WaypointUI's SetTexture keeps the coordinates the texture had)
    if texture then texture:SetTexCoord(0, 1, 0, 1) end
    if wuiIcon[frame] then pcall(frame.SetIcon, frame, wuiIcon[frame]) end
    if wuiRecolor[frame] ~= nil then pcall(frame.SetIconRecolor, frame, wuiRecolor[frame]) end
end

-- Finds and hooks WaypointUI's frames, once. WaypointUI loads before the first HUD update
-- (OptionalDeps), so a missing frame then means it is not there.
local function ready()
    if state then return state == "ready" end
    state = "none"
    if not IsAddOnLoaded("WaypointUI") then return false end
    local frames = {}
    for _, name in ipairs(FRAME_NAMES) do
        local frame = _G[name]
        local texture = type(frame) == "table" and type(frame.SetIcon) == "function"
            and type(frame.SetIconRecolor) == "function" and iconTextureOf(frame)
        if not texture then
            Addon.DEBUG:Info("WaypointUI: frame not found", name)
            return false
        end
        frames[frame] = texture
    end
    for frame, texture in pairs(frames) do
        iconTextures[frame] = texture
        hooksecurefunc(frame, "SetIcon", function(self, icon)
            wuiIcon[self] = icon
            if applied then paint(self) end
        end)
        hooksecurefunc(frame, "SetIconRecolor", function(self, recolor)
            wuiRecolor[self] = recolor
            if applied then paint(self) end
        end)
    end
    state = "ready"
    return true
end

-- Called with the texture "Re-texture SuperTracker" puts on the game's diamond (texture or atlas,
-- texCoords, circle: a reward icon, shown round with a ring like on the HUD), or with nothing when
-- it does not apply (updateSuperTrackedTexture, every update): the icons change only when that
-- differs from what they have.
function updateWaypointUITexture(texture, atlas, texCoords, circle)
    local on = (texture or atlas) and Options.WaypointUIEnabled and ready()
    if not on then
        if applied then
            applied = false
            appliedTexture, appliedAtlas, appliedCoords, appliedCircle = nil, nil, nil, false
            for frame in pairs(iconTextures) do handBack(frame) end
        end
        return
    end
    circle = circle and true or false
    if applied and appliedTexture == texture and appliedAtlas == atlas and appliedCoords == texCoords
        and appliedCircle == circle then
        return
    end
    applied, appliedTexture, appliedAtlas, appliedCoords, appliedCircle = true, texture, atlas, texCoords, circle
    for frame in pairs(iconTextures) do paint(frame) end
end

-- Whether WaypointUI is loaded (the Tracking → WaypointUI page is shown only then)
function waypointUILoaded()
    return IsAddOnLoaded("WaypointUI") and true or false
end

-- The Tracking → WaypointUI page (Options.lua); Tracking's get/set write Options[key]
WaypointUIOptions = {
    type = "group",
    order = 1100, -- with the marker sources (alphabetically)
    name = "WaypointUI",
    hidden = function() return not waypointUILoaded() end,
    args = {
        ModuleDescription = {
            type = "description",
            order = 0,
            name = "|cnACCOUNT_WIDE_FONT_COLOR:WaypointUI replaces the game's diamond for your tracked target with its own marker in the world, a label above it and an arrow at the screen edge. With this on, their icon shows the same texture CompassHUD puts on the game's diamond: the pointer's texture, or the target's own icon (a world quest's reward, round with a ring; a map pin's icon). Only for pointer types with \"Re-texture SuperTracker\" on (Supertracker → Pointers → the pointer type → Textures; by default the map pin and world quest pointers, and the supertrack keybind's waypoints). WaypointUI keeps its own frame around the icon.|r\n",
            fontSize = "medium",
        },
        WaypointUIEnabled = {
            type = "toggle",
            order = 1,
            name = "Enable",
            desc = "WaypointUI's icon for your tracked target (in the world, above it and at the screen edge) shows the pointer's texture instead of WaypointUI's own icon. Only for pointer types with \"Re-texture SuperTracker\" on (Supertracker → Pointers → the pointer type → Textures).",
            width = "full",
        },
    },
}
