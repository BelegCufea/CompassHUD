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
-- (desaturation and tint undone). When it no longer applies, WaypointUI's own icon is handed back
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
-- CompassHUD's texture on the icons, if any
local applied, appliedTexture, appliedAtlas, appliedCoords = false, nil, nil, nil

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

-- CompassHUD's texture onto one frame's icon
local function paint(frame)
    local texture = iconTextures[frame]
    if not texture then return end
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
-- texCoords), or with nothing when it does not apply (updateSuperTrackedTexture, every update):
-- the icons change only when that differs from what they have.
function updateWaypointUITexture(texture, atlas, texCoords)
    local on = (texture or atlas) and Options.WaypointUIEnabled and ready()
    if not on then
        if applied then
            applied = false
            appliedTexture, appliedAtlas, appliedCoords = nil, nil, nil
            for frame in pairs(iconTextures) do handBack(frame) end
        end
        return
    end
    if applied and appliedTexture == texture and appliedAtlas == atlas and appliedCoords == texCoords then
        return
    end
    applied, appliedTexture, appliedAtlas, appliedCoords = true, texture, atlas, texCoords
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
        WaypointUIEnabled = {
            type = "toggle",
            order = 1,
            name = "Enable",
            desc = "WaypointUI's icon for your tracked target (in the world, above it and at the screen edge) shows the pointer's texture instead of WaypointUI's own icon. Only for pointer types with \"Re-texture SuperTracker\" on (Supertracker → Pointers → the pointer type → Textures).",
            width = "full",
        },
    },
}
