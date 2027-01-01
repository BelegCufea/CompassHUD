-- The options window's own color picker (FlatUI.pickColor): a square for saturation and brightness, a bar
-- for the hue and one for the opacity, the new and previous color, fields for both as text, and the
-- colors picked last. One frame, on the window (FlatUI.root); the setting changes while picking.
local ADDON_NAME, Addon = ...
-- shared environment of the addon's files (see Init.lua)
setfenv(1, Addon.env)

local ipairs, unpack, tonumber = ipairs, unpack, tonumber
local math, table = math, table
local CreateFrame, CreateColor = CreateFrame, CreateColor
local GetCursorPosition, IsMouseButtonDown = GetCursorPosition, IsMouseButtonDown

local COLORS = FlatUI.colors
local WHITE = [[Interface\Buttons\WHITE8X8]]

local PADDING = 16
local TOP = 44           -- the title's line
local SQUARE_WIDTH, SQUARE_HEIGHT = 220, 180
local BAR_WIDTH, BAR_GAP = 16, 12
local SIDE_WIDTH = 96    -- the column with the colors and fields
local CHECK = 8          -- a square of the checkerboard under transparent colors
local RECENT_COUNT, RECENT_SIZE = 12, 18
local RECENT_HEIGHT = 46 -- the line of recent colors with its title

------------------------------------------------------------------------------------------------
-- Colors as numbers: hue, saturation and value (brightness) 0-1
------------------------------------------------------------------------------------------------

local function hsvToRgb(h, s, v)
    local sector = (h % 1) * 6
    local i = math.floor(sector)
    local f = sector - i
    local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    if i == 0 then return v, t, p end
    if i == 1 then return q, v, p end
    if i == 2 then return p, v, t end
    if i == 3 then return p, q, v end
    if i == 4 then return t, p, v end
    return v, p, q
end

-- hue is nil for a gray, and saturation for black: they have none
local function rgbToHsv(r, g, b)
    local high, low = math.max(r, g, b), math.min(r, g, b)
    local span = high - low
    if high == 0 then return nil, nil, 0 end
    if span == 0 then return nil, 0, high end
    local h
    if high == r then
        h = (g - b) / span
    elseif high == g then
        h = (b - r) / span + 2
    else
        h = (r - g) / span + 4
    end
    return (h / 6) % 1, span / high, high
end

local function toHex(r, g, b)
    return ("%02X%02X%02X"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- "#6CC5CF", "6cc5cf" or short "6cf"; nil for anything else
local function fromHex(text)
    local hex = text:gsub("[#%s]", "")
    if hex:find("%X") then return nil end
    if #hex == 3 then hex = hex:gsub("%x", "%0%0") end
    if #hex ~= 6 then return nil end
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

------------------------------------------------------------------------------------------------
-- The colors picked last: for all profiles and characters
------------------------------------------------------------------------------------------------

local function recentColors()
    local saved = Addon.db.global
    if type(saved.RecentColors) ~= "table" then saved.RecentColors = {} end
    return saved.RecentColors
end

local function rememberColor(r, g, b)
    local colors, hex = recentColors(), toHex(r, g, b)
    for i = #colors, 1, -1 do
        if colors[i] == hex then table.remove(colors, i) end
    end
    table.insert(colors, 1, hex)
    while #colors > RECENT_COUNT do table.remove(colors) end
end

------------------------------------------------------------------------------------------------
-- The picker
------------------------------------------------------------------------------------------------

local picker
-- The color being picked, and for which setting; nil while the picker is closed:
--   { h, s, v, a, r, g, b, old = { r, g, b, a }, setting, changed (function), touched }
local pick

local function showColor(typing)
    local r, g, b, a = pick.r, pick.g, pick.b, pick.a
    picker.square.hue:SetColorTexture(hsvToRgb(pick.h, 1, 1))
    picker.square.mark:SetPoint("CENTER", picker.square, "BOTTOMLEFT", pick.s * SQUARE_WIDTH, pick.v * SQUARE_HEIGHT)
    picker.hue.mark:SetPoint("CENTER", picker.hue, "TOP", 0, -pick.h * SQUARE_HEIGHT)
    picker.alpha.mark:SetPoint("CENTER", picker.alpha, "BOTTOM", 0, a * SQUARE_HEIGHT)
    picker.alpha.color:SetGradient("VERTICAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, 1))
    picker.new.color:SetColorTexture(r, g, b, a)
    -- (a field being typed in keeps its text)
    if typing ~= picker.hex then picker.hex:SetText("#" .. toHex(r, g, b)) end
    if typing ~= picker.opacity then picker.opacity:SetText(FlatUI.formatNumber(a, true)) end
end

-- The color has changed: shows it and changes the setting
local function apply(typing)
    pick.touched = true
    showColor(typing)
    local alpha = pick.setting.hasAlpha and pick.a or 1
    pick.setting.set(pick.r, pick.g, pick.b, alpha)
    if pick then pick.changed(pick.r, pick.g, pick.b, alpha) end
end

local function setHSV(h, s, v)
    if h == pick.h and s == pick.s and v == pick.v then return end
    pick.h, pick.s, pick.v = h, s, v
    pick.r, pick.g, pick.b = hsvToRgb(h, s, v)
    apply()
end

-- (a gray keeps the hue the bar is at, black the place in the square)
local function readRGB(r, g, b)
    local h, s, v = rgbToHsv(r, g, b)
    pick.h, pick.s, pick.v = h or pick.h or 0, s or pick.s or 0, v
    pick.r, pick.g, pick.b = r, g, b
end

local function setRGB(r, g, b, typing)
    readRGB(r, g, b)
    apply(typing)
end

local function setAlpha(a, typing)
    a = math.max(0, math.min(1, a))
    if a == pick.a then return end
    pick.a = a
    apply(typing)
end

-- Closes the picker and leaves the setting as it is now
--   remember  the color goes to the recent ones
local function close(remember)
    if not pick then return end
    if remember and pick.touched then rememberColor(pick.r, pick.g, pick.b) end
    pick = nil
    picker:Hide()
end

local function restore()
    local old = pick.old
    pick.a = old[4]
    setRGB(old[1], old[2], old[3])
end

local function cancel()
    if not pick then return end
    if pick.touched then restore() end
    close()
end

-- An area that follows the mouse while its button is held: moved(x, y) from its bottom left, 0-1
local function dragArea(width, moved)
    local area = CreateFrame("Frame", nil, picker)
    area:SetSize(width, SQUARE_HEIGHT)
    area:EnableMouse(true)
    local function follow()
        -- (released where the frame doesn't hear of it, or closed meanwhile)
        if not pick or not IsMouseButtonDown("LeftButton") then
            area:SetScript("OnUpdate", nil)
            return
        end
        local x, y = GetCursorPosition()
        local scale = area:GetEffectiveScale()
        x, y = (x / scale - area:GetLeft()) / width, (y / scale - area:GetBottom()) / SQUARE_HEIGHT
        moved(math.max(0, math.min(1, x)), math.max(0, math.min(1, y)))
    end
    area:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        picker.hex:ClearFocus()
        picker.opacity:ClearFocus()
        follow()
        area:SetScript("OnUpdate", follow)
    end)
    area:SetScript("OnMouseUp", function() area:SetScript("OnUpdate", nil) end)
    area:SetScript("OnHide", function() area:SetScript("OnUpdate", nil) end)
    return area
end

local function layer(parent, name, level)
    local texture = parent:CreateTexture(nil, name, nil, level)
    texture:SetTexture(WHITE)
    texture:SetAllPoints()
    return texture
end

-- A checkerboard behind a color that may be transparent
local function checkerboard(parent, width, height)
    layer(parent, "BACKGROUND", 0):SetVertexColor(0.55, 0.55, 0.55)
    for row = 0, math.ceil(height / CHECK) - 1 do
        for column = row % 2, math.ceil(width / CHECK) - 1, 2 do
            local square = parent:CreateTexture(nil, "BACKGROUND", nil, 1)
            square:SetColorTexture(0.3, 0.3, 0.3)
            square:SetPoint("TOPLEFT", column * CHECK, -row * CHECK)
            square:SetSize(math.min(CHECK, width - column * CHECK), math.min(CHECK, height - row * CHECK))
        end
    end
end

-- The mark on a bar: a light line with a dark edge, a little wider than the bar
local function barMark(bar)
    local mark = CreateFrame("Frame", nil, bar)
    mark:SetSize(BAR_WIDTH + 6, 5)
    FlatUI.fill(mark, "ARTWORK", COLORS.side):SetAllPoints()
    local light = FlatUI.fill(mark, "OVERLAY", COLORS.text)
    light:SetPoint("TOPLEFT", 1, -1)
    light:SetPoint("BOTTOMRIGHT", -1, 1)
    return mark
end

local function createSquare()
    -- the hue, over it white fading to the right, over that black fading upward
    local square = dragArea(SQUARE_WIDTH, function(x, y) setHSV(pick.h, x, y) end)
    square:SetPoint("TOPLEFT", PADDING, -TOP)
    square.hue = layer(square, "BACKGROUND")
    layer(square, "BORDER"):SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 0))
    layer(square, "ARTWORK"):SetGradient("VERTICAL", CreateColor(0, 0, 0, 1), CreateColor(0, 0, 0, 0))
    -- the mark: a light frame in a dark one, seen on every color
    square.mark = CreateFrame("Frame", nil, square, "BackdropTemplate")
    square.mark:SetSize(12, 12)
    square.mark:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
    square.mark:SetBackdropBorderColor(0, 0, 0, 1)
    local light = CreateFrame("Frame", nil, square.mark, "BackdropTemplate")
    light:SetPoint("TOPLEFT", 1, -1)
    light:SetPoint("BOTTOMRIGHT", -1, 1)
    light:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
    light:SetBackdropBorderColor(1, 1, 1, 1)
    picker.square = square
end

local function createBars()
    -- (the bottom is the first hue again: kept just below it, so the mark stays there)
    local hue = dragArea(BAR_WIDTH, function(_, y) setHSV(math.min(1 - y, 0.9999), pick.s, pick.v) end)
    hue:SetPoint("TOPLEFT", picker.square, "TOPRIGHT", BAR_GAP, 0)
    for i = 0, 5 do
        local part = hue:CreateTexture(nil, "ARTWORK")
        part:SetTexture(WHITE)
        part:SetPoint("TOPLEFT", 0, -i * SQUARE_HEIGHT / 6)
        part:SetSize(BAR_WIDTH, SQUARE_HEIGHT / 6)
        local topR, topG, topB = hsvToRgb(i / 6, 1, 1)
        local bottomR, bottomG, bottomB = hsvToRgb((i + 1) / 6, 1, 1)
        part:SetGradient("VERTICAL", CreateColor(bottomR, bottomG, bottomB, 1), CreateColor(topR, topG, topB, 1))
    end
    hue.mark = barMark(hue)
    picker.hue = hue

    local alpha = dragArea(BAR_WIDTH, function(_, y) setAlpha(math.floor(y * 100 + 0.5) / 100) end)
    alpha:SetPoint("TOPLEFT", hue, "TOPRIGHT", BAR_GAP, 0)
    checkerboard(alpha, BAR_WIDTH, SQUARE_HEIGHT)
    alpha.color = layer(alpha, "ARTWORK")
    alpha.mark = barMark(alpha)
    picker.alpha = alpha
end

local function smallText(text)
    local label = FlatUI.text(picker, 11, COLORS.dim)
    label:SetText(text)
    return label
end

-- A color to look at, on the checkerboard
local function colorField(kind, height)
    local field = CreateFrame(kind, nil, picker)
    field:SetSize(SIDE_WIDTH, height)
    checkerboard(field, SIDE_WIDTH, height)
    field.color = layer(field, "ARTWORK")
    return field
end

local function createField(typed)
    local field = CreateFrame("EditBox", nil, picker, "BackdropTemplate")
    field:SetSize(SIDE_WIDTH, 22)
    field:SetFont((GameFontHighlight:GetFont()), 12, "")
    field:SetTextColor(unpack(COLORS.text))
    field:SetJustifyH("CENTER")
    field:SetAutoFocus(false)
    field:SetMaxLetters(8)
    FlatUI.fieldBorder(field)
    -- applied while it is typed, as soon as it can be read
    field:SetScript("OnTextChanged", function(_, byPlayer)
        if byPlayer and pick then typed(field:GetText()) end
    end)
    field:SetScript("OnEditFocusGained", function()
        FlatUI.useField(field, true)
        field:HighlightText()
    end)
    field:SetScript("OnEditFocusLost", function()
        FlatUI.useField(field, false)
        field:HighlightText(0, 0)
        if pick then showColor() end
    end)
    field:SetScript("OnEnterPressed", function() field:ClearFocus() end)
    field:SetScript("OnEscapePressed", function() field:ClearFocus() end)
    return field
end

local function createSide()
    local side = CreateFrame("Frame", nil, picker)
    side:SetSize(SIDE_WIDTH, SQUARE_HEIGHT)
    picker.side = side

    local newLabel = smallText("New")
    newLabel:SetPoint("TOPLEFT", side)
    picker.new = colorField("Frame", 24)
    picker.new:SetPoint("TOPLEFT", side, 0, -15)
    picker.old = colorField("Button", 24)
    picker.old:SetPoint("TOPLEFT", picker.new, "BOTTOMLEFT")
    picker.old:SetScript("OnClick", restore)
    picker.old:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Click to go back to this color", 1, 1, 1)
        GameTooltip:Show()
    end)
    picker.old:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local oldLabel = smallText("Previous")
    oldLabel:SetPoint("TOPLEFT", picker.old, "BOTTOMLEFT", 0, -3)

    picker.hex = createField(function(text)
        local r, g, b = fromHex(text)
        if r then setRGB(r, g, b, picker.hex) end
    end)
    picker.hex:SetPoint("TOPLEFT", side, 0, -98)
    local hexLabel = smallText("Hex")
    hexLabel:SetPoint("BOTTOMLEFT", picker.hex, "TOPLEFT", 0, 3)

    picker.opacity = createField(function(text)
        local a = FlatUI.parseNumber(text, true)
        if a then setAlpha(a, picker.opacity) end
    end)
    picker.opacity:SetPoint("TOPLEFT", side, 0, -142)
    picker.opacityLabel = smallText("Opacity")
    picker.opacityLabel:SetPoint("BOTTOMLEFT", picker.opacity, "TOPLEFT", 0, 3)
end

local function createRecent()
    picker.recentLabel = smallText("Recent colors")
    picker.recentLabel:SetPoint("TOPLEFT", picker.square, "BOTTOMLEFT", 0, -12)
    picker.recent = {}
    for i = 1, RECENT_COUNT do
        local button = CreateFrame("Button", nil, picker, "BackdropTemplate")
        button:SetSize(RECENT_SIZE, RECENT_SIZE)
        button:SetPoint("TOPLEFT", picker.recentLabel, "BOTTOMLEFT", (i - 1) * (RECENT_SIZE + 6), -5)
        button:SetScript("OnClick", function()
            local r, g, b = fromHex(button.hex)
            if r then setRGB(r, g, b) end
        end)
        button:SetScript("OnEnter", function() button:SetBackdropBorderColor(unpack(COLORS.cyan)) end)
        button:SetScript("OnLeave", function() button:SetBackdropBorderColor(unpack(COLORS.line)) end)
        picker.recent[i] = button
    end
end

local function createPicker()
    picker = CreateFrame("Frame", nil, FlatUI.root, "BackdropTemplate")
    FlatUI.backdrop(picker, COLORS.card, COLORS.gold)
    picker:EnableMouse(true)
    picker:SetMovable(true)
    picker:SetClampedToScreen(true)
    picker:Hide()

    -- moved by its title; it opens there again
    local title = CreateFrame("Frame", nil, picker)
    title:SetPoint("TOPLEFT")
    title:SetPoint("TOPRIGHT")
    title:SetHeight(TOP - 6)
    title:EnableMouse(true)
    title:RegisterForDrag("LeftButton")
    title:SetScript("OnDragStart", function() picker:StartMoving() end)
    title:SetScript("OnDragStop", function()
        picker:StopMovingOrSizing()
        picker.moved = true
    end)
    picker.title = FlatUI.text(title, 14, COLORS.gold)
    picker.title:SetPoint("LEFT", PADDING, 0)
    picker.title:SetPoint("RIGHT", -PADDING, 0)

    createSquare()
    createBars()
    createSide()
    createRecent()

    local cancelButton = FlatUI.button(picker)
    cancelButton:SetLabel("Cancel")
    cancelButton:SetPoint("BOTTOMRIGHT", -PADDING, 14)
    cancelButton:SetScript("OnClick", cancel)
    local okButton = FlatUI.button(picker)
    okButton:SetLabel("OK")
    okButton:SetPoint("RIGHT", cancelButton, "LEFT", -8, 0)
    okButton:SetScript("OnClick", function() close(true) end)
end

-- Shows what the setting has, and places the frame below the clicked color
local function layoutPicker(field)
    local setting = pick.setting
    picker.title:SetText(setting.title or setting.name)
    picker.old.color:SetColorTexture(unpack(pick.old))
    for _, part in ipairs({ picker.alpha, picker.opacity, picker.opacityLabel }) do
        part:SetShown(setting.hasAlpha and true or false)
    end
    picker.side:ClearAllPoints()
    picker.side:SetPoint("TOPLEFT", setting.hasAlpha and picker.alpha or picker.hue, "TOPRIGHT", BAR_GAP + 4, 0)

    local colors = recentColors()
    for i, button in ipairs(picker.recent) do
        button.hex = colors[i]
        local r, g, b = fromHex(colors[i] or "")
        button:SetShown(r ~= nil)
        if r then FlatUI.backdrop(button, { r, g, b, 1 }) end
    end
    picker.recentLabel:SetShown(#colors > 0)

    picker:SetSize(PADDING + SQUARE_WIDTH + (BAR_GAP + BAR_WIDTH) * (setting.hasAlpha and 2 or 1) + BAR_GAP + 4 + SIDE_WIDTH + PADDING,
        TOP + SQUARE_HEIGHT + (#colors > 0 and RECENT_HEIGHT or 0) + 56)
    picker:SetFrameLevel(FlatUI.root:GetFrameLevel() + 300)
    if not picker.moved then
        -- (a place on the window: the row is used for other settings when the page is drawn again)
        local root = FlatUI.root
        picker:ClearAllPoints()
        picker:SetPoint("TOPRIGHT", root, "BOTTOMLEFT", field:GetRight() - root:GetLeft(), field:GetBottom() - 8 - root:GetBottom())
    end
end

-- Opens the picker for a color setting (see newSetting, OptionsPage.lua)
--   field    the clicked color: the picker opens below it
--   changed  called with every new color (r, g, b, a), after the setting's own set
function FlatUI.pickColor(setting, field, changed)
    close(true) -- (one still open for another color: that one is kept)
    if not picker then createPicker() end
    local r, g, b, a = setting.get()
    r, g, b, a = r or 1, g or 1, b or 1, setting.hasAlpha and a or 1
    pick = { a = a, old = { r, g, b, a }, setting = setting, changed = changed }
    readRGB(r, g, b)
    layoutPicker(field)
    showColor()
    picker:Show()
end

-- Closes it without changing anything more (cancelOptionDialogs)
function FlatUI.closeColorPicker()
    close()
end
