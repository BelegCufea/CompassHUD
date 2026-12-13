-- Rounded corners and the soft shadow.
-- A frame with a corner radius (the compass, the heading box, the party/raid name plates) is not
-- drawn by its backdrop but by pieces of its own: the border as four straight strips and four
-- quarter rings (Media/Rounded/Ring*), the background inset by the border as a middle part, two
-- side parts and four corners cut round by a disc mask (Media/Rounded/Disc). The border is a plain
-- line in the border color: a border texture's own art has square corners.
-- A halo is a soft band around the compass, strongest at its edge and fading outward: the shadow,
-- and the quest-area glow (Glow.lua). Top and bottom are slices, so it can follow "Fade toward
-- the edges"; with rounded corners its corners follow the curve (Media/Rounded/Halo*).
-- The textures are made by tools/make_rounded.lua.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local math, ipairs, pairs, unpack = math, ipairs, pairs, unpack
local CreateColor = CreateColor
local CreateFrame = CreateFrame

local LSM = LibStub("LibSharedMedia-3.0")

local MEDIA = [[Interface\Addons\]] .. ADDON_NAME .. [[\Media\Rounded\]]
local WHITE = [[Interface\Buttons\WHITE8X8]]
local GLOW_CORNER = [[Interface\Addons\]] .. ADDON_NAME .. [[\Media\GlowCorner]]
local STEPS = 16 -- Ring0-15, Halo1-15: inner radius in sixteenths of the outer
local SHADOW_SLICES = 32

-- The quarter pieces have the arc's centre (their inner corner) at the bottom right; these
-- texture coordinates turn them to each corner of a frame.
CORNER_COORDS = {
    TOPLEFT = { 0, 1, 0, 1 }, TOPRIGHT = { 1, 0, 0, 1 },
    BOTTOMLEFT = { 0, 1, 1, 0 }, BOTTOMRIGHT = { 1, 0, 1, 0 },
}
local CORNERS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
-- from a frame's corner inward: x and y direction
local INWARD = {
    TOPLEFT = { 1, -1 }, TOPRIGHT = { -1, -1 },
    BOTTOMLEFT = { 1, 1 }, BOTTOMRIGHT = { -1, 1 },
}

local function step(k)
    return math.max(0, math.min(STEPS - 1, math.floor(k * STEPS + 0.5)))
end

------------------------------------------------------------------------------------------------
-- Rounded frames
------------------------------------------------------------------------------------------------

local function piece(frame, key, sublevel)
    local p = frame.rounded
    local tex = p.tex[key]
    if not tex then
        tex = frame:CreateTexture(nil, "BACKGROUND", nil, sublevel)
        p.tex[key] = tex
    end
    return tex
end

-- Shows or hides a piece; a piece "Fade toward the edges" replaced by slices stays hidden (Compass.lua).
local function showPiece(tex, shown)
    tex:SetShown(shown and not tex.compassFadeHidden)
end

local function layoutRounded(frame)
    local look, p = frame.roundedLook, frame.rounded
    local width, height = frame:GetWidth(), frame:GetHeight()
    if not look or not width or not height or width <= 0 or height <= 0 then return end
    local hasBorder = look.border ~= "None" and (look.thickness or 0) > 0
    local t = hasBorder and math.min(look.thickness, width / 2, height / 2) or 0
    local r = math.max(0, math.min(look.radius, width / 2, height / 2))
    p.radius = r
    local bc, gc = look.borderColor, look.backgroundColor
    p.wide, p.edge = {}, {}

    -- border: straight strips between the corners (their top left and bottom right point, each
    -- relative to a point of the frame), quarter rings in the corners
    local strips = {
        borderTop = { "TOPLEFT", r, 0, "TOPRIGHT", -r, -t },
        borderBottom = { "BOTTOMLEFT", r, t, "BOTTOMRIGHT", -r, 0 },
        borderLeft = { "TOPLEFT", 0, -r, "BOTTOMLEFT", t, r },
        borderRight = { "TOPRIGHT", -t, -r, "BOTTOMRIGHT", 0, r },
    }
    for key, s in pairs(strips) do
        local tex = piece(frame, key, -7)
        tex:SetTexture(WHITE)
        tex:SetTexCoord(0, 1, 0, 1)
        tex:SetVertexColor(bc.r, bc.g, bc.b, bc.a)
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", frame, s[1], s[2], s[3])
        tex:SetPoint("BOTTOMRIGHT", frame, s[4], s[5], s[6])
        showPiece(tex, hasBorder)
        if hasBorder then
            if key == "borderTop" or key == "borderBottom" then
                p.wide[#p.wide + 1] = { key = key, tex = tex, color = bc, wrap = "REPEAT" }
            else
                p.edge[#p.edge + 1] = { tex = tex, color = bc }
            end
        end
    end
    local ring = MEDIA .. "Ring" .. step(r > 0 and math.max(r - t, 0) / r or 0)
    for _, corner in ipairs(CORNERS) do
        local tex = piece(frame, "ring" .. corner, -7)
        tex:SetTexture(ring)
        tex:SetTexCoord(unpack(CORNER_COORDS[corner]))
        tex:SetVertexColor(bc.r, bc.g, bc.b, bc.a)
        tex:ClearAllPoints()
        tex:SetPoint(corner, frame, corner, 0, 0)
        tex:SetSize(math.max(r, 0.01), math.max(r, 0.01))
        showPiece(tex, hasBorder and r > 0)
        if hasBorder and r > 0 then p.edge[#p.edge + 1] = { tex = tex, color = bc } end
    end

    -- background: inside the border, its corners rounded with what is left of the radius
    local file = LSM:Fetch("background", look.background, true)
    local hasBackground = file ~= nil and look.background ~= "None"
    local innerWidth, innerHeight = width - 2 * t, height - 2 * t
    local ri = math.max(0, math.min(r - t, innerWidth / 2, innerHeight / 2))
    local u, v = innerWidth > 0 and ri / innerWidth or 0, innerHeight > 0 and ri / innerHeight or 0
    local function body(key, shown)
        local tex = piece(frame, key, -8)
        if hasBackground then tex:SetTexture(file) end
        tex:SetVertexColor(gc.r, gc.g, gc.b, gc.a)
        tex:ClearAllPoints()
        showPiece(tex, shown and hasBackground)
        return tex
    end
    local mid = body("bodyMiddle", true)
    mid:SetPoint("TOPLEFT", frame, "TOPLEFT", t + ri, -t)
    mid:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -t - ri, t)
    mid:SetTexCoord(u, 1 - u, 0, 1)
    if hasBackground then p.wide[#p.wide + 1] = { key = "bodyMiddle", tex = mid, color = gc, wrap = "CLAMP" } end
    local left = body("bodyLeft", ri > 0)
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", t, -t - ri)
    left:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", t + ri, t + ri)
    left:SetTexCoord(0, u, v, 1 - v)
    local right = body("bodyRight", ri > 0)
    right:SetPoint("TOPLEFT", frame, "TOPRIGHT", -t - ri, -t - ri)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -t, t + ri)
    right:SetTexCoord(1 - u, 1, v, 1 - v)
    if hasBackground and ri > 0 then
        p.edge[#p.edge + 1] = { tex = left, color = gc }
        p.edge[#p.edge + 1] = { tex = right, color = gc }
    end
    local coords = {
        TOPLEFT = { 0, u, 0, v }, TOPRIGHT = { 1 - u, 1, 0, v },
        BOTTOMLEFT = { 0, u, 1 - v, 1 }, BOTTOMRIGHT = { 1 - u, 1, 1 - v, 1 },
    }
    for _, corner in ipairs(CORNERS) do
        local tex = body("body" .. corner, ri > 0)
        local dir = INWARD[corner]
        tex:SetPoint(corner, frame, corner, dir[1] * t, dir[2] * t)
        tex:SetSize(math.max(ri, 0.01), math.max(ri, 0.01))
        tex:SetTexCoord(unpack(coords[corner]))
        -- a disc as large as the curve, centred on the arc's centre, cuts the corner round
        local mask = p.masks[corner]
        if not mask then
            mask = frame:CreateMaskTexture()
            mask:SetTexture(MEDIA .. "Disc", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            tex:AddMaskTexture(mask)
            p.masks[corner] = mask
        end
        mask:ClearAllPoints()
        mask:SetPoint("CENTER", frame, corner, dir[1] * (t + ri), dir[2] * (t + ri))
        mask:SetSize(math.max(2 * ri, 0.01), math.max(2 * ri, 0.01))
        if hasBackground and ri > 0 then p.edge[#p.edge + 1] = { tex = tex, color = gc } end
    end
end

local function hideRounded(frame)
    frame.roundedLook = nil
    local p = frame.rounded
    if not p then return end
    p.radius, p.wide, p.edge = 0, {}, {}
    for _, tex in pairs(p.tex) do tex:Hide() end
end

-- The frame's look: background and border (LibSharedMedia names), their colors ({ r, g, b, a }),
-- the border's thickness and the corner radius. Without a radius the frame's backdrop draws it;
-- with one, the pieces above (the frame needs the BackdropTemplate either way).
function setFrameBackdrop(frame, look)
    if (look.radius or 0) <= 0 then
        hideRounded(frame)
        frame:SetBackdrop({
            bgFile = LSM:Fetch("background", look.background),
            edgeFile = LSM:Fetch("border", look.border),
            edgeSize = look.thickness,
            insets = { left = 0, right = 0, top = 0, bottom = 0 },
        })
        local bg, bc = look.backgroundColor, look.borderColor
        frame:SetBackdropColor(bg.r, bg.g, bg.b, bg.a)
        frame:SetBackdropBorderColor(bc.r, bc.g, bc.b, bc.a)
        return
    end
    if frame.backdropInfo then frame:ClearBackdrop() end
    if not frame.rounded then
        frame.rounded = { tex = {}, masks = {}, wide = {}, edge = {}, radius = 0 }
        -- the pieces' texture coordinates and the radius's limit follow the size
        -- (afterRoundedLayout: what depends on the pieces, e.g. the compass's fade toward the edges)
        frame:HookScript("OnSizeChanged", function(self)
            if not self.roundedLook then return end
            layoutRounded(self)
            if self.afterRoundedLayout then self.afterRoundedLayout() end
        end)
    end
    frame.roundedLook = look
    layoutRounded(frame)
end

-- A quarter of a glow inside a corner (the quest-area glow's inset part): full at the edge,
-- fading to nothing 'depth' pixels inward, along a curve of 'radius' (0: a square corner).
function innerCornerTexture(radius, depth)
    if radius <= 0 then return MEDIA .. "InnerSquare" end
    return MEDIA .. "Inner" .. step(math.max(radius - depth, 0) / radius)
end

-- The corner radius a frame is drawn with (0: square).
function roundedRadius(frame)
    return frame.roundedLook and frame.rounded and frame.rounded.radius or 0
end

------------------------------------------------------------------------------------------------
-- Halo: the shadow, and the quest-area glow's outer part
------------------------------------------------------------------------------------------------

-- A strip along the compass's top or bottom (the halo's, the inner glow's): the falloff away from
-- the edge comes from the Ramp texture, so the gradient is free to follow "Fade toward the edges"
-- across the strip's width (from opacity 'a0' at its left end to 'a1' at its right end), without
-- steps between the slices. 'strongBelow': the strongest color is at the strip's bottom.
local RAMP = MEDIA .. "Ramp"

function newRampStrip(frame)
    local tex = frame:CreateTexture(nil, "BACKGROUND")
    tex:SetTexture(RAMP)
    return tex
end

function setRampStrip(tex, strongBelow, r, g, b, a0, a1)
    if strongBelow then
        tex:SetTexCoord(0, 1, 1, 0)
    else
        tex:SetTexCoord(0, 1, 0, 1)
    end
    tex:SetGradient("HORIZONTAL", CreateColor(r, g, b, a0), CreateColor(r, g, b, a1))
end

-- The fade at x pixels from the left of a strip 'width' wide (0 in the middle, 1 at the edges).
function edgeFadeAcross(x, width)
    return edgeFadeAt(math.min(math.abs(x - width / 2) / (width / 2), 1))
end

function newHalo(frame, slices)
    local halo = { top = {}, bottom = {}, corners = {} }
    local function texture()
        local tex = frame:CreateTexture(nil, "BACKGROUND")
        tex:SetColorTexture(1, 1, 1, 1)
        return tex
    end
    for i = 1, slices do
        halo.top[i] = newRampStrip(frame)
        halo.bottom[i] = newRampStrip(frame)
    end
    halo.left, halo.right = texture(), texture()
    for _, corner in ipairs(CORNERS) do
        local tex = frame:CreateTexture(nil, "BACKGROUND")
        tex:SetTexCoord(unpack(CORNER_COORDS[corner]))
        halo.corners[corner] = tex
    end
    return halo
end

-- Places the halo around 'anchor': 'size' pixels wide, 'color' at the edge fading to nothing
-- outward, around corners of 'radius'; with 'fade' it follows "Fade toward the edges".
function layoutHalo(halo, anchor, color, size, radius, fade)
    local r, g, b, a = color.r, color.g, color.b, color.a
    local width = anchor:GetWidth()
    local slices = #halo.top
    local sliceWidth = (width - 2 * radius) / slices
    local sideAlpha = a * (fade and edgeFadeAt(1) or 1)
    for i = 1, slices do
        local x0, x1 = radius + (i - 1) * sliceWidth, radius + i * sliceWidth
        -- the fade at the slice's two ends, the gradient between them
        local a0 = a * (fade and edgeFadeAcross(x0, width) or 1)
        local a1 = a * (fade and edgeFadeAcross(x1, width) or 1)
        local top, bottom = halo.top[i], halo.bottom[i]
        top:ClearAllPoints()
        top:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", x0, 0)
        top:SetPoint("BOTTOMRIGHT", anchor, "TOPLEFT", x1, 0)
        top:SetHeight(size)
        setRampStrip(top, true, r, g, b, a0, a1)
        bottom:ClearAllPoints()
        bottom:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x0, 0)
        bottom:SetPoint("TOPRIGHT", anchor, "BOTTOMLEFT", x1, 0)
        bottom:SetHeight(size)
        setRampStrip(bottom, false, r, g, b, a0, a1)
    end

    local strong, none = CreateColor(r, g, b, sideAlpha), CreateColor(r, g, b, 0)
    halo.left:ClearAllPoints()
    halo.left:SetPoint("TOPRIGHT", anchor, "TOPLEFT", 0, -radius)
    halo.left:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMLEFT", 0, radius)
    halo.left:SetWidth(size)
    halo.left:SetGradient("HORIZONTAL", none, strong)
    halo.right:ClearAllPoints()
    halo.right:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 0, -radius)
    halo.right:SetPoint("BOTTOMLEFT", anchor, "BOTTOMRIGHT", 0, radius)
    halo.right:SetWidth(size)
    halo.right:SetGradient("HORIZONTAL", strong, none)

    -- the corners: a quarter around the curve's centre, 'radius' inside the frame's corner
    local file = radius > 0 and step(radius / (radius + size)) > 0
        and MEDIA .. "Halo" .. step(radius / (radius + size)) or GLOW_CORNER
    for corner, tex in pairs(halo.corners) do
        local dir = INWARD[corner]
        -- the corner piece's inner corner sits on the curve's centre
        local opposite = (dir[2] < 0 and "BOTTOM" or "TOP") .. (dir[1] > 0 and "RIGHT" or "LEFT")
        tex:SetTexture(file)
        tex:ClearAllPoints()
        tex:SetPoint(opposite, anchor, corner, dir[1] * radius, dir[2] * radius)
        tex:SetSize(radius + size, radius + size)
        tex:SetVertexColor(r, g, b, sideAlpha)
    end
end

------------------------------------------------------------------------------------------------
-- The compass's shadow
------------------------------------------------------------------------------------------------

local shadow

-- After a settings change (UpdateHUDSettings): below the quest-area glow, which is one level below the compass.
function updateShadow()
    if not Options.Shadow then
        if shadow then shadow.frame:Hide() end
        return
    end
    if not shadow then
        local frame = CreateFrame("Frame", nil, HUD)
        frame:SetAllPoints(HUD)
        shadow = newHalo(frame, SHADOW_SLICES)
        shadow.frame = frame
    end
    shadow.frame:SetFrameLevel(math.max(HUD:GetFrameLevel() - 2, 0))
    layoutHalo(shadow, HUD, Options.ShadowColor, Options.ShadowSize, roundedRadius(HUD),
        Options.EdgeFade and Options.EdgeFadeFrame)
    shadow.frame:Show()
end
