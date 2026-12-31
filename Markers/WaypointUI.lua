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
--
-- Polestar's map pin (Markers/Polestar.lua, polestarPinLook) comes with a color: its glyph is
-- tinted with it, and with the tint flag the whole waypoint wears it, as WaypointUI does for a pin
-- sent with a color: WaypointUI colors them with frame:SetTint(color) (the icon's background, the
-- texts below the waypoint, the label's arrow, the edge arrow) and WUIWaypointFrame:SetBeamTint
-- (the beam). Those are hooked the same way: what WaypointUI sets is remembered, Polestar's color
-- is put on after it (through the same functions, guarded against our own calls) and WaypointUI's
-- own handed back when it no longer applies. The edge arrow only while it points at the
-- destination (its mode 1): with its route mode WaypointUI colors it itself, as for any pin.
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
-- the icon's color (Polestar's pin; nil: white), and the color on the whole waypoint (or nil)
local appliedColor, appliedTint = nil, nil
-- per frame: WaypointUI's last tint and beam tint; tinting: our own SetTint calls are running
local wuiTint, wuiBeam = {}, {}
local tinting = false
local NAVIGATOR_DESTINATION = 1 -- WaypointUI's NavigatorMode.Destination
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
    -- WaypointUI tints its white glyphs: the pointer textures keep their own colors (Polestar's
    -- glyphs, white too, take Polestar's color)
    texture:SetDesaturated(false)
    local c = appliedColor
    texture:SetVertexColor(c and c.r or 1, c and c.g or 1, c and c.b or 1, 1)
end

-- Whether the whole waypoint of this frame takes our color now
local function tinted(frame)
    if not appliedTint then return false end
    return frame ~= _G.WUINavigatorFrame or frame.mode == NAVIGATOR_DESTINATION
end

-- Our color (or WaypointUI's again) on one frame's tint and beam, through WaypointUI's functions
local function tint(frame)
    local color = tinted(frame) and appliedTint or wuiTint[frame]
    local beam = tinted(frame) and appliedTint or wuiBeam[frame]
    tinting = true
    if color and type(frame.SetTint) == "function" then pcall(frame.SetTint, frame, color) end
    if beam and type(frame.SetBeamTint) == "function" then pcall(frame.SetBeamTint, frame, beam) end
    tinting = false
end

-- WaypointUI's own icon back onto one frame, through its own functions
local function handBack(frame)
    local texture = iconTextures[frame]
    if texture then setRound(frame, false) end
    tint(frame)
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
        if type(frame.SetTint) == "function" then
            hooksecurefunc(frame, "SetTint", function(self, color)
                if tinting then return end
                wuiTint[self] = color
                if tinted(self) then tint(self) end
            end)
        end
        if type(frame.SetBeamTint) == "function" then
            hooksecurefunc(frame, "SetBeamTint", function(self, color)
                if tinting then return end
                wuiBeam[self] = color
                if tinted(self) then tint(self) end
            end)
        end
    end
    state = "ready"
    return true
end

local function sameColor(a, b)
    if a == nil or b == nil then return a == b end
    return a.r == b.r and a.g == b.g and a.b == b.b
end

-- Called with the texture "Re-texture SuperTracker" puts on the game's diamond (texture or atlas,
-- texCoords, circle: a reward icon, shown round with a ring like on the HUD; color: the icon's
-- color, { r, g, b }, nil = its own; tintWaypoint: that color on the whole waypoint too), or with
-- nothing when it does not apply (updateSuperTrackedTexture, every update): the icons change only
-- when that differs from what they have.
function updateWaypointUITexture(texture, atlas, texCoords, circle, color, tintWaypoint)
    local on = (texture or atlas) and Options.WaypointUIEnabled and ready()
    if not on then
        if applied then
            applied = false
            appliedTexture, appliedAtlas, appliedCoords, appliedCircle = nil, nil, nil, false
            appliedColor, appliedTint = nil, nil
            for frame in pairs(iconTextures) do handBack(frame) end
        end
        return
    end
    circle = circle and true or false
    local tintColor = tintWaypoint and color or nil
    if applied and appliedTexture == texture and appliedAtlas == atlas and appliedCoords == texCoords
        and appliedCircle == circle and sameColor(appliedColor, color) and sameColor(appliedTint, tintColor) then
        return
    end
    local tintChanged = not sameColor(appliedTint, tintColor)
    applied, appliedTexture, appliedAtlas, appliedCoords, appliedCircle = true, texture, atlas, texCoords, circle
    -- (copies: the caller may change its table)
    appliedColor = color and { r = color.r, g = color.g, b = color.b, a = 1 } or nil
    appliedTint = tintColor and appliedColor or nil
    for frame in pairs(iconTextures) do
        if tintChanged then tint(frame) end
        paint(frame)
    end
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
    arg = { switch = "WaypointUIEnabled" },
    hidden = function() return not waypointUILoaded() end,
    args = {
        ModuleDescription = {
            type = "description",
            order = 0,
            name = "|cnACCOUNT_WIDE_FONT_COLOR:WaypointUI replaces the game's diamond for your tracked target with its own marker in the world, a label above it and an arrow at the screen edge. With this on, their icon shows the same texture CompassHUD puts on the game's diamond: the pointer's texture, or the target's own icon (a world quest's reward, round with a ring; a map pin's icon). Only for pointer types with \"Re-texture SuperTracker\" on (Supertracker → Pointers → the pointer type → Textures; by default the map pin and world quest pointers, and the supertrack keybind's waypoints). WaypointUI keeps its own frame around the icon."
                .. (polestarLoaded() and " A map pin Polestar set gets Polestar's look instead: its icons and colors (Tracking → Polestar → Arrow → Textures)." or "") .. "|r\n",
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
